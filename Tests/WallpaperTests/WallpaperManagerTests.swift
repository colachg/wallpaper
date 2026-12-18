import Foundation
import Testing

@testable import Wallpaper

/// Stands in for bing.com: answers the feed and image requests the manager makes.
private actor FakeBing {
    /// Newest first, as Bing returns them
    var feed: [BingImage]

    private var heldDate: String?
    private var gate: CheckedContinuation<Void, Never>?

    init(feed: [BingImage]) { self.feed = feed }

    func publish(_ image: BingImage) { feed.insert(image, at: 0) }

    /// Make the download of this date's image hang until `release()`, to simulate a slow network
    func hold(_ date: String) { heldDate = date }
    var isHolding: Bool { gate != nil }
    func release() {
        heldDate = nil
        gate?.resume()
        gate = nil
    }

    func respond(to request: URLRequest) async throws -> Data {
        let url = try #require(request.url)
        guard url.path.hasSuffix("HPImageArchive.aspx") else {
            if let heldDate, url.absoluteString.contains(heldDate) {
                await withCheckedContinuation { gate = $0 }
            }
            return Data([0xFF])  // image bytes; content is never inspected
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func int(_ name: String) -> Int { query.first { $0.name == name }?.value.flatMap(Int.init) ?? 0 }
        let page = feed.dropFirst(int("idx")).prefix(int("n"))
        return try JSONEncoder().encode(BingResponse(images: Array(page)))
    }
}

/// Records what the manager put on the desktop, as startdates in order.
@MainActor
private final class Desktop {
    var dates: [String] = []
}

@MainActor
private struct Harness {
    let bing: FakeBing
    let desktop = Desktop()
    let store: PreferencesStore
    let manager: WallpaperManager

    init(feed: [BingImage]) {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let bing = FakeBing(feed: feed)
        let store = PreferencesStore(fileURL: dir.appending(path: "preferences.json"))
        self.bing = bing
        self.store = store
        manager = WallpaperManager(
            fetch: { try await bing.respond(to: $0) },
            cacheDir: dir.appending(path: "cache"),
            setDesktopImage: { [desktop] in desktop.dates.append(String($0.lastPathComponent.prefix(8))) },
            store: store
        )
    }
}

private func image(_ date: String) -> BingImage {
    BingImage(startdate: date, urlbase: "/img/\(date)", copyright: "c", title: "title \(date)")
}

// Dates are far in the past on purpose: results must not depend on today's date.
private let day1 = image("20200101")
private let day2 = image("20200102")
private let day3 = image("20200103")
private let day4 = image("20200104")
private let oldFavorite = image("20190101")

@Suite("WallpaperManager")
@MainActor
struct WallpaperManagerTests {
    @Test("initial load applies the first non-disliked wallpaper")
    func loadSkipsDisliked() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addDislike(day3.startdate)

        await h.manager.loadAll()

        #expect(h.manager.images == [day3, day2, day1])
        #expect(h.manager.currentIndex == 1)
        #expect(h.desktop.dates == [day2.startdate])
        #expect(h.manager.errorMessage == nil)
    }

    @Test("refresh inserts a newer wallpaper and applies it")
    func refreshAppliesNewer() async {
        let h = Harness(feed: [day3, day2, day1])
        await h.manager.loadAll()
        await h.bing.publish(day4)

        await h.manager.refresh()

        #expect(h.manager.images.first == day4)
        #expect(h.manager.currentIndex == 0)
        #expect(h.desktop.dates.last == day4.startdate)
    }

    @Test("refresh shifts currentIndex so it keeps pointing at the same wallpaper")
    func refreshShiftsIndex() async {
        let h = Harness(feed: [day3, day2, day1])
        await h.manager.loadAll()
        await h.manager.previous()  // now on day2
        h.store.addDislike(day4.startdate)  // so the newcomer is not auto-applied
        await h.bing.publish(day4)

        await h.manager.refresh()

        #expect(h.manager.images.first == day4)
        #expect(h.manager.images[h.manager.currentIndex] == day2)
        #expect(h.desktop.dates.last == day2.startdate)
    }

    @Test("refresh with nothing new keeps a wallpaper the user browsed to")
    func refreshNothingNewKeepsBrowsed() async {
        let h = Harness(feed: [day3, day2, day1])
        await h.manager.loadAll()
        await h.manager.previous()  // now on day2

        await h.manager.refresh()

        #expect(h.manager.images[h.manager.currentIndex] == day2)
        #expect(h.desktop.dates.last == day2.startdate)
    }

    @Test("refresh with nothing new keeps an applied favorite older than the list")
    func refreshNothingNewKeepsOldFavorite() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addFavorite(oldFavorite)
        await h.manager.loadAll()
        await h.manager.applyFavorite(oldFavorite)

        await h.manager.refresh()

        #expect(h.desktop.dates.last == oldFavorite.startdate)
    }

    @Test("refresh after a failed initial load fetches the full history")
    func refreshRetriesFailedLoad() async {
        let h = Harness(feed: [])  // empty feed: initial load fails, as when offline at login
        await h.manager.loadAll()
        #expect(h.manager.images.isEmpty)
        for day in [day1, day2, day3] { await h.bing.publish(day) }

        await h.manager.refresh()

        #expect(h.manager.images == [day3, day2, day1])
        #expect(h.desktop.dates.last == day3.startdate)
    }

    @Test("refresh after a failed initial load waits while favorites are open")
    func refreshRetryWaitsForFavorites() async {
        let h = Harness(feed: [])
        h.store.addFavorite(oldFavorite)
        await h.manager.loadAll()
        await h.manager.showFavorites()
        for day in [day1, day2, day3] { await h.bing.publish(day) }

        await h.manager.refresh()

        #expect(h.manager.images.isEmpty)
        #expect(h.desktop.dates.last == oldFavorite.startdate)
    }

    @Test("refresh leaves the desktop alone while favorites are open")
    func refreshDuringFavorites() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addFavorite(oldFavorite)
        await h.manager.loadAll()
        await h.manager.showFavorites()
        let applied = h.desktop.dates
        await h.bing.publish(day4)

        await h.manager.refresh()

        #expect(h.manager.images.first == day4)
        #expect(h.desktop.dates == applied)
        #expect(applied.last == oldFavorite.startdate)
    }

    @Test("navigating onto a disliked wallpaper previews it without applying")
    func dislikedIsPreviewOnly() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addDislike(day2.startdate)
        await h.manager.loadAll()

        await h.manager.previous()

        #expect(h.manager.currentIndex == 1)
        #expect(h.manager.currentTitle == day2.title)
        #expect(h.desktop.dates == [day3.startdate])
    }

    @Test("closing favorites restores the wallpaper that was on the desktop")
    func hideFavoritesRestores() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addFavorite(oldFavorite)
        await h.manager.loadAll()

        await h.manager.showFavorites()
        await h.manager.hideFavorites()

        #expect(h.desktop.dates == [day3.startdate, oldFavorite.startdate, day3.startdate])
        #expect(h.manager.showingFavorites == false)
    }

    // MARK: - Screen change

    @Test("screen change keeps the favorite being browsed on the desktop")
    func screenChangeDuringFavorites() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addFavorite(oldFavorite)
        await h.manager.loadAll()
        await h.manager.showFavorites()

        await h.manager.reapplyDesktop()

        #expect(h.desktop.dates.last == oldFavorite.startdate)
    }

    @Test("screen change never applies a disliked wallpaper that is only being previewed")
    func screenChangeDuringDislikedPreview() async {
        let h = Harness(feed: [day3, day2, day1])
        h.store.addDislike(day2.startdate)
        await h.manager.loadAll()
        await h.manager.previous()  // previewing day2, desktop still day3

        await h.manager.reapplyDesktop()

        #expect(h.desktop.dates == [day3.startdate, day3.startdate])
    }

    // MARK: - Overlapping actions

    @Test("favorites actions are ignored while a wallpaper is still being applied")
    func favoritesActionsDroppedWhileApplying() async {
        let newest = image("20190103"), middle = image("20190102"), oldest = image("20190101")
        let h = Harness(feed: [])
        for favorite in [newest, middle, oldest] { h.store.addFavorite(favorite) }
        await h.manager.showFavorites()  // on newest

        await h.bing.hold(middle.startdate)
        let slowClick = Task { await h.manager.previousFavorite() }  // to middle, download hangs
        while await !h.bing.isHolding { await Task.yield() }

        await h.manager.previousFavorite()  // second click, must not overtake the first
        await h.manager.hideFavorites()  // nor may closing the panel race the pending apply

        await h.bing.release()
        await slowClick.value

        #expect(h.manager.showingFavorites)
        #expect(h.manager.currentFavorite == middle)
        #expect(h.desktop.dates == [newest.startdate, middle.startdate])
    }
}
