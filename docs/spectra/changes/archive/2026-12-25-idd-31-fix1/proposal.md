## Problem

The new message of MacHelpdesk/mac-underbar#31 only says what to do when a panel is open. A user whose Underbar does not quit for another reason is not told to quit it. The message also speaks of an old version, although the same text appears when the same version is started again.

## Root Cause

The advice to quit the app was replaced by the advice about the panel instead of being kept next to it.

## Proposed Solution

The message says to close 「排列圖示」 or another open panel, to quit Underbar, and to install again. It no longer calls the app an old version. The specification speaks of a modal sheet, which is what the system log showed.

## Non-Goals

Underbar does not quit by itself while a panel is open.

## Success Criteria

- The test of the message fails before the change and passes after it.
- `spectra validate idd-31-fix1` and all tests pass.

## Impact

- Affected specs: installer
- Affected code:
  - Modified: Sources/UnderbarInstaller/Installation.swift, Tests/UnderbarInstallerTests/InstallationTests.swift
  - New: none
  - Removed: none
