## Why

In 「排列圖示」 a user puts icons that macOS still shows in the menu bar into the bottom row and presses 「套用」. Nothing at the top of the screen changes (MacHelpdesk/mac-underbar#35). Underbar only stores its own list, and an icon that stays in the top row does not appear in the bottom row either.

## What Changes

- 「套用」 changes the order of the menu bar icons so that the icons assigned to the bottom row are collapsed by macOS. Underbar writes the order that macOS keeps in its own preferences file. It does not move the pointer.
- The user selects that file once in an open panel. Without it, the bottom row is stored as before and the window says what is missing.
- Underbar keeps the values it replaced, restores them, and leaves values alone that something else has changed.
- After the change the menu bar is read again, and the window says how many icons are still in the top row and why.
- This reverses the statement of the README that Underbar never changes the order of the menu bar. The user chose this on the issue.

## Non-Goals

- Icons that macOS shows because there is room for them are not forced out.
- No icon is hidden, quit or switched off, and the clock and Control Center stay where they are.
- The order inside the collapsed icons does not follow the bottom row.
- Why 「目前找不到」 counts icons that are running is MacHelpdesk/mac-underbar#36.

## Capabilities

### New Capabilities

- `top-row-order`: how applying an arrangement changes, restores and checks the order of the icons in the macOS menu bar

### Modified Capabilities

(none)

## Impact

- Affected specs: top-row-order (new)
- Affected code:
  - New: Sources/Underbar/MenuOrder.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/TopRowMover.swift, Tests/UnderbarTests/MenuOrderTests.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift
  - Modified: Sources/Underbar/ArrangementEditor.swift, Sources/Underbar/MenuAccess.swift, Sources/Underbar/MenuInventory.swift, Sources/Underbar/Welcome.swift, Tests/UnderbarTests/MenuInventoryTests.swift, README.md, CHANGELOG.md, Resources/Info.plist, .gitignore
  - Removed: none
