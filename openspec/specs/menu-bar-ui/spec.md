# menu-bar-ui Specification

## Purpose
Provide the menu bar window that shows the current wallpaper, lets the user navigate, favorite, dislike, refresh, and quit.

## Requirements
### Requirement: Menu bar window contents
The app SHALL present a menu bar window containing either the main wallpaper card or the favorites panel, followed by a toolbar. The main card SHALL show the current image preview with the image title and copyright as a caption; while there is no image and a load is in progress it SHALL show a loading indicator, otherwise a placeholder. If an error message is set, the caption SHALL show the error instead of the title and copyright.

#### Scenario: Image loaded
- **WHEN** an image is being shown
- **THEN** the card displays its preview with the title and copyright as the caption

#### Scenario: Loading
- **WHEN** there is no image yet and a load is in progress
- **THEN** the card shows a loading indicator

#### Scenario: Error
- **WHEN** the manager has an error message
- **THEN** the caption shows the error instead of the title and copyright

#### Scenario: Favorites panel active
- **WHEN** the favorites panel is open
- **THEN** the window shows the favorites panel in place of the main card

### Requirement: Hover controls and navigation
Controls on the card SHALL be revealed only while the pointer is over the card. Navigation arrows SHALL move to the older image (previous) and newer image (next) when available, and SHALL be hidden when not available. Corner actions for dislike and favorite SHALL be disabled and hidden while the image list is empty.

#### Scenario: Pointer over card
- **WHEN** the pointer enters the card
- **THEN** the available navigation arrows and enabled corner buttons are shown

#### Scenario: At the ends of the list
- **WHEN** the newest image is shown, the next arrow is hidden; when the oldest image is shown, the previous arrow is hidden
- **THEN** only arrows with a destination are clickable

#### Scenario: No images loaded
- **WHEN** the image list is empty
- **THEN** the dislike and favorite buttons do nothing and are hidden

#### Scenario: Click the main image
- **WHEN** the user clicks the main card and the current image is not disliked
- **THEN** that image is applied as the wallpaper

#### Scenario: Click a disliked main image
- **WHEN** the user clicks the main card while showing a disliked image
- **THEN** no wallpaper is applied

### Requirement: Favorites panel controls
The favorites panel SHALL show the current favorite's preview with its title and date as caption, or an empty state when there are no favorites. While hovering, it SHALL offer navigation between favorites and a button to remove the shown favorite. Clicking the image SHALL apply it.

#### Scenario: Favorites panel with favorites
- **WHEN** the favorites panel shows a favorite
- **THEN** the preview displays with its title and formatted date

#### Scenario: Favorites panel empty
- **WHEN** there are no favorites
- **THEN** the panel shows an empty state

#### Scenario: Favorites navigation arrows
- **WHEN** the newest or oldest favorite is shown
- **THEN** the arrow with no destination is hidden

#### Scenario: Click a favorite
- **WHEN** the user clicks the favorite preview
- **THEN** that favorite is applied

### Requirement: Toolbar layout
The toolbar SHALL contain, from left to right: version or update control, favorites toggle, refresh, launch-at-login toggle, and quit.

#### Scenario: Toolbar shown
- **WHEN** the menu bar window is open
- **THEN** the toolbar shows those five controls in that order

### Requirement: Version and update control
When no update is available, the version control SHALL copy the app's `CFBundleShortVersionString` (or `unknown`) to the clipboard and briefly show a copied confirmation. When an update is available, it SHALL show the update control for the current update state: ready to start, downloading with progress, installing, or failed and clickable to open the release page.

#### Scenario: Copy version
- **WHEN** the user clicks the version control with no update available
- **THEN** the version string is copied to the clipboard and a copied confirmation shows for about 1.5 seconds

#### Scenario: Update available
- **WHEN** an update is available
- **THEN** the version control is replaced by the update control for the current update state

### Requirement: Toolbar actions
The favorites button SHALL toggle the favorites panel when the manager is not loading, and SHALL be ignored while a load, navigation apply, or favorites action is in progress. The refresh button SHALL trigger a wallpaper refresh and an update check, and SHALL be disabled while a load is in progress. The quit button SHALL terminate the app.

#### Scenario: Toggle favorites panel
- **WHEN** the user clicks the favorites toolbar button and no load is in progress
- **THEN** the favorites panel opens if closed, or closes and restores the desktop if open

#### Scenario: Toggle favorites panel while loading
- **WHEN** the user clicks the favorites toolbar button while a load, navigation apply, or favorites action is in progress
- **THEN** the click is ignored and the panel state does not change

#### Scenario: Manual refresh
- **WHEN** the user clicks the refresh button
- **THEN** a wallpaper refresh and an update check both run

#### Scenario: Refresh while loading
- **WHEN** a manage operation is already loading
- **THEN** the refresh button is disabled

#### Scenario: Quit
- **WHEN** the user clicks the quit button
- **THEN** the app terminates
