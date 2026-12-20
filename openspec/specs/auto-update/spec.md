# auto-update Specification

## Purpose
Check GitHub releases for a newer app version and update the installed app in place, falling back to the release page when an in-place update is not possible.

## Requirements
### Requirement: Check for updates
The app SHALL check `https://api.github.com/repos/colachg/wallpaper/releases/latest` at launch and every 24 hours, and again when the user clicks refresh. The request SHALL send `Accept: application/vnd.github+json` and ignore the local HTTP cache. The remote `tag_name` with a leading `v` removed SHALL be compared with `CFBundleShortVersionString`. Errors and non-200 responses SHALL be ignored silently.

#### Scenario: Newer release exists
- **WHEN** the remote version is newer than the installed version
- **THEN** an update is offered, and the release page URL and the first asset named `Wallpaper.app.zip` are remembered

#### Scenario: Up to date
- **WHEN** the remote version is not newer
- **THEN** no update is offered

#### Scenario: Network error or bad status
- **WHEN** the request fails or returns a status other than 200
- **THEN** the check is ignored and the app keeps running

#### Scenario: Manual refresh
- **WHEN** the user clicks refresh in the toolbar
- **THEN** an update check runs in addition to the wallpaper refresh

### Requirement: Version comparison
Version comparison SHALL compare numeric components from left to right, treating missing trailing components as 0. A trailing pre-release suffix on a component (such as `3-rc1`) SHALL be tolerated. If any component has no leading digits, the comparison SHALL report "not newer".

#### Scenario: Numeric comparison
- **WHEN** remote is `1.2.4` and current is `1.2.3`
- **THEN** remote is newer

#### Scenario: Shorter version
- **WHEN** remote is `1.2` and current is `1.2.0`
- **THEN** remote is not newer

#### Scenario: Pre-release suffix
- **WHEN** remote is `1.2.3-rc1` and current is `1.2.2`
- **THEN** remote is newer

#### Scenario: Unparseable component
- **WHEN** remote is `1.beta.5` and current is `1.0.0`
- **THEN** remote is not newer

### Requirement: In-place update
When an update is offered and the app is running from a `.app` bundle with a downloadable zip asset, clicking update SHALL download the zip with progress, extract it with `ditto -x -k`, locate the `.app` inside, verify the parent directory of the current app is writable, move the current app aside, move the new app into place, delete the backup and temp files, relaunch the new copy, and terminate the old one. If the move fails, the original app SHALL be restored.

#### Scenario: Successful update
- **WHEN** the user starts an update and all steps succeed
- **THEN** the new app replaces the old one, the new copy launches, and the old process terminates

#### Scenario: Not running from a bundle
- **WHEN** the app is not running from a `.app` bundle
- **THEN** the release page is opened instead of installing

#### Scenario: No zip asset found
- **WHEN** the latest release has no asset named `Wallpaper.app.zip`
- **THEN** the release page is opened instead of installing

#### Scenario: Extract finds no app
- **WHEN** the extracted archive contains no `.app`
- **THEN** the update fails

#### Scenario: No write permission
- **WHEN** the current app's parent directory is not writable
- **THEN** the update fails without replacing the app

#### Scenario: Replace fails
- **WHEN** moving the new app into place fails after the old one was moved aside
- **THEN** the old app is moved back to its original location

### Requirement: Update failure fallback
A failed in-place update SHALL set the update state to failed, delete the temporary directory, wait 2 seconds, open the release page, and reset the state.

#### Scenario: Download or extract fails
- **WHEN** any step of the in-place update fails
- **THEN** temp files are removed, the release page opens after 2 seconds, and the toolbar returns to its idle state

#### Scenario: Clicking the failed indicator
- **WHEN** the update state is failed and the user clicks the red icon
- **THEN** the release page opens
