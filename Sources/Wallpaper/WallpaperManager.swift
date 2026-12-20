import AppKit

@MainActor @Observable
class WallpaperManager {
    // SwiftUI runs App.init() on transient App structs whose @State is discarded,
    // so the started instance must be shared rather than created inline by the App.
    static let shared = WallpaperManager()

    var currentTitle = ""
    var currentCopyright = "colachg"
    var errorMessage: String?
    var isLoading = false
    var currentIndex = 0
    var previewImage: NSImage?
    var showingFavorites = false
    var favoriteIndex = 0
    var favoritePreviewImage: NSImage?
    private(set) var images: [BingImage] = []

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var activityToken: NSObjectProtocol?

    /// The image last written to the desktop, and the one that was there before the
    /// favorites panel was opened, so browsing favorites can be undone.
    private var desktopImage: BingImage?
    private var preFavoritesDesktopImage: BingImage?

    // Everything that leaves the process is passed in, so tests drive the manager
    // through the same interface the view uses.
    private let fetch: @Sendable (URLRequest) async throws -> Data
    let cacheDir: URL
    private let setDesktopImage: @MainActor (URL) throws -> Void
    private let store: PreferencesStore

    private static let maxImages = 10

    init(
        fetch: @escaping @Sendable (URLRequest) async throws -> Data = {
            try await URLSession.shared.data(for: $0).0
        },
        cacheDir: URL = .cachesDirectory.appending(path: "BingWallpaper"),
        setDesktopImage: @escaping @MainActor (URL) throws -> Void = { url in
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen)
            }
        },
        store: PreferencesStore = .shared
    ) {
        self.fetch = fetch
        self.cacheDir = cacheDir
        self.setDesktopImage = setDesktopImage
        self.store = store
    }

    var locale: String {
        Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
    }

    var hasPrevious: Bool { !images.isEmpty && currentIndex < images.count - 1 }
    var hasNext: Bool { currentIndex > 0 }

    private var currentImage: BingImage? {
        images.indices.contains(currentIndex) ? images[currentIndex] : nil
    }

    // MARK: - Like/Dislike/Favorite Computed Properties

    var isCurrentDisliked: Bool { currentImage.map { store.isDisliked($0.startdate) } ?? false }
    var isCurrentFavorited: Bool { currentImage.map { store.isFavorited($0.startdate) } ?? false }

    /// Newest-first; the store keeps this sorted so the view can read it every render pass
    var favoriteImages: [BingImage] { store.sortedFavorites }

    var currentFavorite: BingImage? {
        let favs = favoriteImages
        return favs.indices.contains(favoriteIndex) ? favs[favoriteIndex] : nil
    }

    var hasPreviousFavorite: Bool { favoriteIndex < favoriteImages.count - 1 }
    var hasNextFavorite: Bool { favoriteIndex > 0 }

    // Every favorites action is dropped while another apply is in flight: two overlapping
    // downloads can finish out of order and leave the desktop on a different image than the panel.

    func showFavorites() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        showingFavorites = true
        favoriteIndex = 0
        preFavoritesDesktopImage = desktopImage
        await applyFavoriteAtIndex()
    }

    func hideFavorites() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        showingFavorites = false
        favoritePreviewImage = nil
        await restoreDesktopAfterFavorites()
    }

    func previousFavorite() async {
        guard !isLoading, hasPreviousFavorite else { return }
        isLoading = true
        defer { isLoading = false }
        favoriteIndex += 1
        await applyFavoriteAtIndex()
    }

    func nextFavorite() async {
        guard !isLoading, hasNextFavorite else { return }
        isLoading = true
        defer { isLoading = false }
        favoriteIndex -= 1
        await applyFavoriteAtIndex()
    }

    func removeCurrentFavorite() async {
        guard !isLoading, let fav = currentFavorite else { return }
        isLoading = true
        defer { isLoading = false }
        store.removeFavorite(fav)
        if favoriteImages.isEmpty {
            showingFavorites = false
            favoritePreviewImage = nil
            await restoreDesktopAfterFavorites()
        } else {
            favoriteIndex = min(favoriteIndex, favoriteImages.count - 1)
            await applyFavoriteAtIndex()
        }
    }

    /// Put back the wallpaper that was on the desktop before favorites were browsed.
    /// Falls back to the most recent non-disliked image if that one is gone or now disliked.
    private func restoreDesktopAfterFavorites() async {
        let saved = preFavoritesDesktopImage
        preFavoritesDesktopImage = nil

        do {
            if let saved, !store.isDisliked(saved.startdate) {
                // Preview state already describes currentIndex, so only the desktop needs fixing
                try await setDesktop(saved)
            } else if let idx = images.firstIndex(where: { !store.isDisliked($0.startdate) }) {
                currentIndex = idx
                try await applyWallpaper(at: idx)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Download favorite at current index (if needed), apply to all screens, update preview
    private func applyFavoriteAtIndex() async {
        guard let fav = currentFavorite else {
            favoritePreviewImage = nil
            return
        }
        do {
            let localURL = try await setDesktop(fav)
            favoritePreviewImage = NSImage(contentsOf: localURL)
        } catch {
            errorMessage = error.localizedDescription
            favoritePreviewImage = cachedImage(for: fav)
        }
    }

    // MARK: - Lifecycle

    /// Start the manager: fetch all images and schedule refresh every hour + on wake
    func start() {
        guard timer == nil else { return }
        store.load()
        Task { await loadAll() }

        // Prevent App Nap from deferring the refresh timer
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Periodic wallpaper refresh"
        )

        // Hourly, not 6h: Timer doesn't count time asleep, and a failed or too-early wake
        // refresh would otherwise wait 6 awake hours. refresh() is a single n=1 API call.
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }

        // On Apple Silicon, screen wake is more reliable than system wake for lid open
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task {
                    // Wi-Fi is usually still reconnecting at wake; an immediate fetch fails offline
                    try? await Task.sleep(for: .seconds(15))
                    await self?.refresh()
                }
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { await self?.reapplyDesktop() }
        })
    }

    // MARK: - Fetching

    /// Initial load: fetch the last 10 days of wallpapers (2 API calls)
    func loadAll() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        do {
            var allImages: [BingImage] = []
            for idx in stride(from: 0, to: Self.maxImages, by: 5) {
                let fetched = try await fetchImages(idx: idx, count: 5)
                allImages.append(contentsOf: fetched)
            }
            guard !allImages.isEmpty else { throw WallpaperError.noImages }
            images = allImages
            // Apply first non-disliked wallpaper
            currentIndex = allImages.firstIndex(where: { !store.isDisliked($0.startdate) }) ?? 0
            try await applyWallpaper(at: currentIndex)
            cleanOldCache()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Refresh: check for the latest image only, insert if new, then apply it
    func refresh() async {
        // Initial load failed (e.g. offline at login): fetch the full history, not one image.
        // Before the isLoading guard, since loadAll() has its own. Skipped while the favorites
        // panel is open, because loadAll() would change the desktop under it; the next check retries.
        if images.isEmpty {
            if !showingFavorites { await loadAll() }
            return
        }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        do {
            guard let latest = try await fetchImages(idx: 0, count: 1).first else { return }

            // Only accept a strictly newer date — an older entry at the head would break
            // the descending order that navigation and "first non-disliked" rely on.
            let isNewer = images.first.map { latest.startdate > $0.startdate } ?? true
            if isNewer {
                images.insert(latest, at: 0)
                // Every existing entry shifted down by one, so currentIndex must follow
                currentIndex += 1
                if images.count > Self.maxImages {
                    images.removeLast(images.count - Self.maxImages)
                }
                currentIndex = min(currentIndex, images.count - 1)
                cleanOldCache()
            }

            // Don't yank the desktop out from under the favorites panel, never
            // auto-apply a disliked wallpaper, and with nothing new keep an older one the
            // user browsed to or an old favorite they applied. Index 0 with a listed image
            // on the desktop still re-applies, retrying a failed download.
            let desktopInList = desktopImage.map { d in images.contains { $0.startdate == d.startdate } } ?? true
            guard isNewer || (currentIndex == 0 && desktopInList),
                !showingFavorites, !store.isDisliked(latest.startdate),
                let idx = images.firstIndex(where: { $0.startdate == latest.startdate })
            else { return }
            currentIndex = idx
            try await applyWallpaper(at: idx)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Fetch images from Bing API, bypassing HTTP cache
    private func fetchImages(idx: Int, count: Int) async throws -> [BingImage] {
        var components = URLComponents(string: "https://www.bing.com/HPImageArchive.aspx")
        components?.queryItems = [
            URLQueryItem(name: "format", value: "js"),
            URLQueryItem(name: "idx", value: String(idx)),
            URLQueryItem(name: "n", value: String(count)),
            URLQueryItem(name: "mkt", value: locale),
        ]
        guard let url = components?.url else { throw WallpaperError.invalidURL }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try JSONDecoder().decode(BingResponse.self, from: try await fetch(request)).images
    }

    // MARK: - Navigation

    func previous() async {
        guard !isLoading, hasPrevious else { return }
        isLoading = true
        defer { isLoading = false }
        currentIndex += 1
        await showOrApply(at: currentIndex)
    }

    func next() async {
        guard !isLoading, hasNext else { return }
        isLoading = true
        defer { isLoading = false }
        currentIndex -= 1
        await showOrApply(at: currentIndex)
    }

    /// Preview-only if disliked, otherwise apply as wallpaper
    private func showOrApply(at index: Int) async {
        guard images.indices.contains(index) else { return }
        let image = images[index]
        do {
            let localURL = store.isDisliked(image.startdate)
                ? try await downloadImage(image)
                : try await setDesktop(image)
            showPreview(image, from: localURL)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Like/Dislike/Favorite Actions

    func dislike() {
        guard let image = currentImage else { return }
        store.addDislike(image.startdate)
        // Remove from favorites if present
        store.removeFavorite(image)
    }

    func undoDislike() async {
        guard let image = currentImage else { return }
        store.removeDislike(image.startdate)
        await applyCurrentWallpaper()
    }

    func toggleFavorite() {
        guard let image = currentImage else { return }
        if store.isFavorited(image.startdate) {
            store.removeFavorite(image)
        } else {
            store.addFavorite(image)
            // Remove dislike if adding to favorites
            store.removeDislike(image.startdate)
        }
    }

    func applyFavorite(_ image: BingImage) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        do {
            showPreview(image, from: try await setDesktop(image))
            // If image is in our loaded list, update currentIndex
            if let idx = images.firstIndex(where: { $0.startdate == image.startdate }) {
                currentIndex = idx
            }
            // Deliberate choice — nothing to restore when the panel closes
            preFavoritesDesktopImage = nil
            favoritePreviewImage = nil
            showingFavorites = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cachedImage(for image: BingImage) -> NSImage? {
        NSImage(contentsOf: cacheURL(for: image))
    }

    // MARK: - Wallpaper

    /// Download the image (if not cached) and set it as wallpaper on all screens
    func applyCurrentWallpaper() async {
        do { try await applyWallpaper(at: currentIndex) }
        catch { errorMessage = error.localizedDescription }
    }

    /// Screens changed: put the image already on the desktop onto every screen.
    /// Not `images[currentIndex]` — that may be a disliked preview, or sit behind the favorites panel.
    func reapplyDesktop() async {
        guard let desktopImage else { return }
        do { try await setDesktop(desktopImage) }
        catch { errorMessage = error.localizedDescription }
    }

    private func applyWallpaper(at index: Int) async throws {
        guard images.indices.contains(index) else { return }
        let image = images[index]
        showPreview(image, from: try await setDesktop(image))
    }

    private func showPreview(_ image: BingImage, from localURL: URL) {
        currentTitle = image.title
        currentCopyright = image.copyright
        previewImage = NSImage(contentsOf: localURL)
    }

    /// Download (if needed) and set the image on every screen. Leaves preview state alone.
    @discardableResult
    private func setDesktop(_ image: BingImage) async throws -> URL {
        let localURL = try await downloadImage(image)
        try setDesktopImage(localURL)
        desktopImage = image
        return localURL
    }

    /// Keyed by the image's own URL rather than the current locale, so a region change
    /// never orphans a cached favorite that was saved under a different market.
    private func cacheURL(for image: BingImage) -> URL {
        let token = String(image.urlbase.filter { $0.isLetter || $0.isNumber }.suffix(80))
        return cacheDir.appending(path: "\(image.startdate)_\(token)_UHD.jpg")
    }

    /// Download UHD image to cache, skip if already exists
    private func downloadImage(_ image: BingImage) async throws -> URL {
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let localURL = cacheURL(for: image)
        if FileManager.default.fileExists(atPath: localURL.path) { return localURL }

        guard let url = URL(string: "https://www.bing.com\(image.urlbase)_UHD.jpg") else {
            throw WallpaperError.invalidURL
        }
        let data = try await fetch(URLRequest(url: url))
        guard !data.isEmpty else { throw WallpaperError.downloadFailed }

        try data.write(to: localURL)
        return localURL
    }

    // MARK: - Cache

    /// Remove cached images older than 10 days, but keep favorites
    private func cleanOldCache() {
        let fm = FileManager.default
        // Filenames are always Gregorian yyyyMMdd — never parse them with the user's calendar
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyyMMdd"

        let favDates = store.favoriteDates()
        guard let cutoff = calendar.date(byAdding: .day, value: -Self.maxImages, to: Date()),
            let files = try? fm.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)
        else { return }
        for file in files {
            let name = file.lastPathComponent
            let dateString = String(name.prefix(8))
            if favDates.contains(dateString) { continue }
            if let fileDate = formatter.date(from: dateString), fileDate < cutoff {
                try? fm.removeItem(at: file)
            }
        }
    }
}
