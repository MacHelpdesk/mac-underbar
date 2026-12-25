## Problem

When a panel of Underbar such as 「排列圖示」 is open, the installer cannot update it (MacHelpdesk/mac-underbar#31). Its message only says that the old version has not quit, and does not name the panel as the reason.

## Root Cause

macOS refuses a request to quit while a panel is attached to a window of the app. The installer waits six seconds and then shows a message that was written for any app that does not quit.

## Proposed Solution

The message says to close 「排列圖示」 or another open panel and to install again. The README says the same.

## Non-Goals

Underbar does not quit by itself while a panel is open. An arrangement that was not applied yet would be lost, and versions that are already installed would not change.

## Success Criteria

- The test of the message fails before the change and passes after it.
- `spectra validate idd-31-open-panel` and all tests pass.

## Impact

- Affected specs: installer
- Affected code:
  - Modified: Sources/UnderbarInstaller/Installation.swift, Tests/UnderbarInstallerTests/InstallationTests.swift, README.md, CHANGELOG.md
  - New: none
  - Removed: none
