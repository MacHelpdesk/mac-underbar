## Why

The third verification of MacHelpdesk/mac-underbar#41 found five small gaps: collapsed icons of macOS alone led to a question for the file, one damaged value hid the whole order file, and three statements were missing or wrong.

## What Changes

- The icons of macOS are left out before anything else is decided.
- Damaged entries of the order file are skipped one by one.
- A message about the selection is added to the message of the reading and does not replace it. The file can be selected at any time.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `unlisted-icons`: all three requirements

## Impact

- Affected specs: unlisted-icons (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/UnlistedApps.swift, Sources/Underbar/MenuAccess.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/UnlistedAppsTests.swift, Resources/Info.plist
  - Removed: none
