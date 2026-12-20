# favorites Specification

## Purpose
Let the user save wallpapers beyond the 10-day window, browse and apply them from a favorites panel, and persist favorites and dislikes safely on disk.

## Requirements
### Requirement: Toggle favorite
The app SHALL add or remove the current image from favorites by its `startdate`, storing the full image metadata (`startdate`, `urlbase`, `copyright`, `title`) so it can be re-downloaded later. Adding a favorite SHALL remove any dislike for that image.

#### Scenario: Add favorite
- **WHEN** the user clicks the star on an unfavorited image
- **THEN** the image is added to favorites with its metadata
- **AND** the star fills

#### Scenario: Remove favorite
- **WHEN** the user clicks the star on a favorited image
- **THEN** the image is removed from favorites

#### Scenario: Favorite a disliked image
- **WHEN** the user favorites an image that was disliked
- **THEN** the dislike is removed

#### Scenario: Add the same favorite twice
- **WHEN** an image already in favorites is added again
- **THEN** favorites is unchanged

### Requirement: Favorites are sorted newest-first
Favorites SHALL be ordered by `startdate` descending, newest first, and the order SHALL be kept in sync on every add or remove.

#### Scenario: Favorites listed
- **WHEN** the favorites panel shows favorites added in any order
- **THEN** they appear newest-first by image date, not by when they were favorited

### Requirement: Browse favorites
Opening the favorites panel SHALL start at the newest favorite and immediately preview it on the desktop (applied to every screen). Moving between favorites SHALL apply the newly shown favorite to the desktop. Removing the shown favorite SHALL move to the next available favorite or close the panel if none remain.

#### Scenario: Open favorites panel
- **WHEN** the user opens favorites and favorites are not empty
- **THEN** the newest favorite is shown and applied to every screen

#### Scenario: Open favorites with none
- **WHEN** the user opens favorites and there are no favorites
- **THEN** the panel shows an empty state and the desktop is unchanged

#### Scenario: Browse to an older or newer favorite
- **WHEN** the user navigates within the panel
- **THEN** the selected favorite is previewed and applied to the desktop

#### Scenario: Remove the shown favorite
- **WHEN** the user removes the currently shown favorite and others remain
- **THEN** the index clamps to the nearest remaining favorite and it is applied

#### Scenario: Remove the last favorite
- **WHEN** the user removes the last favorite
- **THEN** the panel closes and the desktop is restored

#### Scenario: Favorites actions while an apply is in flight
- **WHEN** a favorite action runs while another apply is still loading
- **THEN** the action is ignored

#### Scenario: Download fails while previewing a favorite
- **WHEN** the preview of a favorite fails to download or apply
- **THEN** the error is recorded and shown on the main card after leaving favorites
- **AND** the cached image is displayed if available

### Requirement: Leave or apply from favorites
Closing the favorites panel without applying an image SHALL restore the desktop image that was set before the panel opened, unless that image is now disliked or there was no saved pre-panel image; in that case it SHALL apply the most recent non-disliked image in the loaded list. Clicking an image inside the panel SHALL apply it, close the panel, and NOT restore the previous desktop image.

#### Scenario: Close favorites
- **WHEN** the user leaves the favorites panel without clicking an image
- **THEN** the desktop returns to the image from before the panel opened, if not disliked

#### Scenario: Saved image was disliked during browsing
- **WHEN** the pre-panel image is disliked by the time the panel closes
- **THEN** the most recent non-disliked image in the loaded list is applied

#### Scenario: No saved pre-panel image
- **WHEN** there was no saved pre-panel image
- **THEN** the most recent non-disliked image in the loaded list is applied

#### Scenario: Apply a favorite directly
- **WHEN** the user clicks a favorite in the panel
- **THEN** it becomes the desktop image, the panel closes, and the pre-panel image is not restored

### Requirement: Favorites survive the 10-day window
Favorited images SHALL be kept in the cache when it is cleaned and SHALL be re-downloadable from their stored metadata after they leave the 10-day API window.

#### Scenario: Favorite older than 10 days
- **WHEN** cache cleanup runs and a favorite's date is older than 10 days
- **THEN** its cached file is kept

#### Scenario: Favorite not in cache
- **WHEN** a favorite's cached file is missing
- **THEN** it is downloaded again from its stored `urlbase`

### Requirement: Persist preferences safely
The app SHALL store disliked dates and favorites as JSON at `~/Library/Application Support/BingWallpaper/preferences.json`, writing atomically. If the file cannot be decoded, the app SHALL move it to `preferences.json.corrupt` and start with empty preferences instead of overwriting it.

#### Scenario: Save
- **WHEN** a favorite or dislike changes
- **THEN** the JSON file is written atomically, creating the directory if needed

#### Scenario: Corrupt preferences file
- **WHEN** the preferences file exists but cannot be decoded
- **THEN** it is moved to `preferences.json.corrupt` and the app starts with empty favorites and dislikes

#### Scenario: Write failure
- **WHEN** writing preferences fails
- **THEN** the failure is ignored and the app keeps running

#### Scenario: Pre-existing backup when file is corrupt
- **WHEN** an old `preferences.json.corrupt` exists and the file is corrupt again
- **THEN** the old backup is replaced by the newly corrupt file
