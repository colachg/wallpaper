# skip-dislikes Specification

## Purpose
Let the user hide a wallpaper they do not want so it is never set automatically, while still allowing it to be previewed explicitly.

## Requirements
### Requirement: Dislike and undo
The app SHALL record a dislike by the current image's `startdate` and SHALL remove that image from favorites when disliked. Undoing the dislike SHALL remove the dislike and re-apply the current wallpaper.

#### Scenario: Dislike an image
- **WHEN** the user clicks the thumbs-down on an image that is not disliked
- **THEN** the date is added to disliked dates
- **AND** the image is removed from favorites if it was there
- **AND** the button shows the filled state

#### Scenario: Undo dislike
- **WHEN** the user clicks the thumbs-down on an already disliked image
- **THEN** the date is removed from disliked dates
- **AND** the current image is applied to the desktop

#### Scenario: Dislike with no image
- **WHEN** the image list is empty
- **THEN** dislike actions are disabled and do nothing

### Requirement: Disliked images are never set automatically
The app SHALL skip disliked images when choosing the image to apply at startup and during refresh, and SHALL treat a disliked image as ineligible when restoring the desktop after closing the favorites panel.

#### Scenario: Startup
- **WHEN** the newest image is disliked
- **THEN** the first non-disliked image from the list is applied

#### Scenario: Refresh
- **WHEN** the latest image is disliked
- **THEN** refresh does not apply it

#### Scenario: Restore after favorites
- **WHEN** the desktop should be restored to an image that is now disliked
- **THEN** the most recent non-disliked image is applied instead

### Requirement: Disliked images preview only
Navigating to a disliked image SHALL download it and show it in the preview without setting it as the desktop wallpaper. Clicking the preview while it shows a disliked image SHALL do nothing.

#### Scenario: Navigate onto disliked image
- **WHEN** the user moves to a disliked image with the navigation arrows
- **THEN** the image is shown in the preview but the desktop wallpaper is unchanged

#### Scenario: Click disliked preview
- **WHEN** the user clicks the preview while it shows a disliked image
- **THEN** no wallpaper is set

#### Scenario: Display change during disliked preview
- **WHEN** screens change while a disliked image is previewed
- **THEN** the desktop reapplies the last image actually written to the desktop, not the disliked preview

### Requirement: Dislikes persist
Disliked dates SHALL be stored in the preferences file alongside favorites, using the same atomic write and corrupt-file recovery rules.

#### Scenario: Reload after restart
- **WHEN** the app relaunches after a dislike was recorded
- **THEN** that image is still treated as disliked
