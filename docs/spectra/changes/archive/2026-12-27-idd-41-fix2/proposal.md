## Why

The second verification of MacHelpdesk/mac-underbar#41 did not pass. Running copies of one app, programs without a bundle ID and the icons of macOS could still give a wrong result, and the requirements did not state everything that the window does.

## What Changes

- All running copies with one bundle ID are looked at together. A program without a bundle ID is told apart by its process.
- The order file is read from the disk, in a way that cannot write it.
- The requirements state the message after each selection, and the content of the row for each result. The icons beside the button are gone.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `unlisted-icons`: all three requirements

## Impact

- Affected specs: unlisted-icons (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/UnlistedApps.swift, Sources/Underbar/ArrangementEditor.swift, Sources/Underbar/MenuOrderStore.swift, Tests/UnderbarTests/UnlistedAppsTests.swift, README.md, CHANGELOG.md, Resources/Info.plist
  - Removed: none
