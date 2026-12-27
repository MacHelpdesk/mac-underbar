## Why

The first verification of MacHelpdesk/mac-underbar#41 did not pass. A damaged entry of the order file could end Underbar, apps that share the name of their executable hid each other, and the number at the left end of the list was not always a safe one.

## What Changes

- An app is told apart by its bundle ID. An entry without a name belongs to no app.
- The number at the left end follows from the number of listed icons of an app, without matching icons with entries.
- The running apps are read only when they are needed. After the file was selected, the window says what happened.
- The window says how many apps there are, and a button opens the list with the names and the reason. The texts have tests.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `unlisted-icons`: all three requirements
- `native-menu-list`: the double arrow expands the items that fit

## Impact

- Affected specs: unlisted-icons (modified), native-menu-list (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/UnlistedApps.swift, Sources/Underbar/ArrangementEditor.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/Welcome.swift, Tests/UnderbarTests/UnlistedAppsTests.swift, README.md, Resources/Info.plist
  - Removed: none
