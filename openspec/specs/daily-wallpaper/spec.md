# daily-wallpaper Specification

## Purpose
Fetch the Bing daily wallpaper archive, download and cache UHD images, apply them to every screen, and keep the desktop on a current image.

## Requirements
### Requirement: Fetch archive
The app SHALL fetch the last 10 days from the Bing HPImageArchive API in two 5-item calls (`idx=0` and `idx=5`, `n=5`, `format=js`), passing the current system locale as `mkt` with `_` replaced by `-`, and SHALL bypass the local HTTP cache.

#### Scenario: Fetch ten days
- **WHEN** the app loads its image list
- **THEN** it makes two requests, one for `idx=0` and one for `idx=5`, each asking for 5 images
- **AND** combines them newest-first

#### Scenario: System locale is sent as market
- **WHEN** the system locale is `en_US`
- **THEN** the requests use `mkt=en-US`

#### Scenario: No images returned
- **WHEN** the combined result contains no images
- **THEN** the load fails with the "No images found" error

#### Scenario: Request or decode failure
- **WHEN** either request fails or the JSON cannot be decoded
- **THEN** the error message is surfaced to the UI and the app keeps running

### Requirement: Download and cache UHD images
The app SHALL download `https://www.bing.com{urlbase}_UHD.jpg` into `~/Library/Caches/BingWallpaper/` and apply it to every connected screen. Downloads SHALL skip the network when the file already exists. The cache filename SHALL be derived from the image `startdate` and the sanitized tail of `urlbase`, so it does not depend on the current locale.

#### Scenario: First download
- **WHEN** an image is applied and no cache file exists
- **THEN** it is downloaded, written to the cache directory, and set on every screen

#### Scenario: Already cached
- **WHEN** the cache file exists
- **THEN** no network request is made for the image

#### Scenario: Empty download body
- **WHEN** an image download returns no bytes
- **THEN** the apply fails with a download error

#### Scenario: Older favorite cached under another market
- **WHEN** the system locale changes after an image was cached
- **THEN** the cached file for that image is still found

### Requirement: Initial selection
On startup, the app SHALL load the image list and apply the newest image that is not disliked. If every image is disliked, it SHALL apply the newest image.

#### Scenario: Newest is not disliked
- **WHEN** the image list loads
- **THEN** the newest image is applied and shown

#### Scenario: Newest is disliked
- **WHEN** the newest image is disliked
- **THEN** the first non-disliked image in the list is applied

#### Scenario: All images are disliked
- **WHEN** every image in the list is disliked
- **THEN** the newest image is applied

### Requirement: Refresh schedule
The app SHALL refresh the wallpaper every hour, SHALL refresh 15 seconds after system wake and screen wake, and SHALL reapply the last image written to the desktop when display parameters change.

#### Scenario: Hourly tick
- **WHEN** the hourly timer fires
- **THEN** the app performs a refresh

#### Scenario: After wake
- **WHEN** the system or a screen wakes
- **THEN** the app waits 15 seconds and performs a refresh

#### Scenario: Displays change
- **WHEN** the set or resolution of connected screens changes
- **THEN** the image already on the desktop is applied to every screen again

#### Scenario: Displays change during a disliked preview
- **WHEN** screens change while a disliked image is only being previewed
- **THEN** the disliked image is not put on the desktop

### Requirement: Refresh only applies newer images
A refresh SHALL fetch only the latest image (`idx=0`, `n=1`). It SHALL insert the image only when its `startdate` is strictly newer than the current head, SHALL keep at most 10 images, and SHALL shift the navigation index with the current image, clamped to the last index. When the newer image is auto-applied (favorites panel closed and latest image not disliked), refresh SHALL select and apply index 0. Otherwise the shifted, clamped index remains.

#### Scenario: New day available
- **WHEN** the latest `startdate` is newer than the head, the favorites panel is closed, and the latest image is not disliked
- **THEN** the image is inserted at the front, the oldest is dropped beyond 10, the index becomes 0, and the newest image is applied

#### Scenario: Viewing the oldest image when a newer one arrives while favorites are open
- **WHEN** the user is viewing the oldest of 10 images, the favorites panel is open, and a newer image is inserted
- **THEN** the index shifts with the current image and clamps to the last index, which now selects the image previously second-oldest

#### Scenario: Same day
- **WHEN** the latest `startdate` is not newer than the head
- **THEN** the list is unchanged

#### Scenario: Older entry at the head
- **WHEN** the API returns an older date than the head
- **THEN** the list keeps its descending order and is unchanged

#### Scenario: Initial load failed, then refresh runs
- **WHEN** the list is empty and the favorites panel is not open
- **THEN** refresh fetches the full 10-day history instead of a single image

#### Scenario: Initial load failed while favorites panel is open
- **WHEN** the list is empty and the favorites panel is open
- **THEN** refresh does nothing and a later refresh retries

### Requirement: Refresh preserves the user's desktop
A refresh SHALL NOT change the desktop while the favorites panel is open, SHALL NOT auto-apply a disliked image, and SHALL NOT replace an image the user deliberately browsed to or applied from favorites unless a newer image arrived.

#### Scenario: Favorites panel open
- **WHEN** a refresh finds a newer image while the favorites panel is open
- **THEN** the image list updates but the desktop is untouched

#### Scenario: Latest is disliked
- **WHEN** the latest image is disliked
- **THEN** it is not applied automatically

#### Scenario: User browsed to an older image
- **WHEN** no newer image arrived and the current image is not index 0
- **THEN** the desktop stays on the image the user chose

#### Scenario: Failed download at index 0 is retried
- **WHEN** no newer image arrived, the current index is 0, and the image is in the loaded list
- **THEN** refresh applies it again, retrying a failed download

### Requirement: Cache cleanup
The app SHALL delete cached image files older than 10 days after a successful load, and when a refresh inserts a newer image, except files for favorited images. Cache dates SHALL be parsed as Gregorian `yyyyMMdd` in UTC.

#### Scenario: Old non-favorite file
- **WHEN** a cached file's date prefix is more than 10 days old and is not a favorite
- **THEN** the file is removed

#### Scenario: Old favorite file
- **WHEN** a cached file's date belongs to a favorite and is older than 10 days
- **THEN** the file is kept

#### Scenario: Unrecognized filename
- **WHEN** a cache file does not start with a valid 8-digit date
- **THEN** it is left alone
