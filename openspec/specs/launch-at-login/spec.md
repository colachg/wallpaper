# launch-at-login Specification

## Purpose
Let the user start the app automatically when logging in to the Mac, using the system login item for the main app.

## Requirements
### Requirement: Toggle launch at login
The toolbar SHALL provide a launch-at-login control. Clicking it SHALL unregister the main app as a login item when it is currently enabled, and register it when it is not. After every click, the displayed state SHALL be re-read from `SMAppService.mainApp.status == .enabled`.

#### Scenario: Enable launch at login
- **WHEN** the login item is disabled and the user clicks the control
- **THEN** the main app is registered as a login item
- **AND** the control shows the enabled state

#### Scenario: Disable launch at login
- **WHEN** the login item is enabled and the user clicks the control
- **THEN** the main app is unregistered as a login item
- **AND** the control shows the disabled state

#### Scenario: Registration fails
- **WHEN** registering the login item throws an error
- **THEN** the error is ignored, the app keeps running, and the control shows whatever `SMAppService.mainApp.status` reports

#### Scenario: Unregistration fails
- **WHEN** unregistering the login item throws an error
- **THEN** the error is ignored, the app keeps running, and the control shows whatever `SMAppService.mainApp.status` reports

### Requirement: State reflects the real login item
The displayed state SHALL come from `SMAppService.mainApp.status == .enabled` at launch and SHALL be re-read every time the menu bar window opens, so changes made outside the app (in System Settings) are picked up.

#### Scenario: Launched with login item enabled
- **WHEN** the app launches while the login item is enabled
- **THEN** the control shows the enabled state

#### Scenario: Changed in System Settings while running
- **WHEN** the login item is toggled in System Settings while the app is running and the user opens the window
- **THEN** the control shows the new state
