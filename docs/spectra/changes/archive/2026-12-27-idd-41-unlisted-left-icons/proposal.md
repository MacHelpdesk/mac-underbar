## Why

The space behind the double arrow of the macOS 27 menu bar is limited. Icons that do not fit are not in the list that macOS gives to other apps, so Underbar neither shows them nor says that some are missing. The user reported a pile of icons on the left that was not detected (MacHelpdesk/mac-underbar#41).

## What Changes

- The arrangement window names the running apps whose icons may not fit, and says why they cannot be used.
- They are found with the order file of macOS, which is read only after the user selected it. Without it the window offers to select it, and does not claim that something is or is not missing.

## Non-Goals

- Underbar has no button for these icons, so they are not in the bottom row and cannot be assigned here. Changing the order so that they fit is MacHelpdesk/mac-underbar#42.
- An app with one icon in the list and another one that does not fit is not named.
- An app that is running and has turned its icon off can still have an entry in the file. The text therefore says that the icons may not fit.

## Capabilities

### New Capabilities

- `unlisted-icons`: naming the apps whose icons macOS does not list

### Modified Capabilities

(none)

## Impact

- Affected specs: unlisted-icons (new)
- Affected code:
  - New: Sources/Underbar/UnlistedApps.swift, Tests/UnderbarTests/UnlistedAppsTests.swift
  - Modified: Sources/Underbar/ArrangementEditor.swift, README.md, CHANGELOG.md, Resources/Info.plist
  - Removed: none
