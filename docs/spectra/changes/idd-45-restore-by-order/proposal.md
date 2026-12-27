## Why

Restoring the order of the menu bar recognised the changes of Underbar by their numbers. macOS numbers all running icons again whenever one icon is moved, so after that nothing was restored, the record was dropped, and the window closed as if everything had worked (MacHelpdesk/mac-underbar#45).

## What Changes

- The whole table before and after a change is stored, and the order is restored by comparing orders, not numbers.
- Icons that were moved after the change keep their place, and the window says how many.
- After every change, also a restore, the menu bar is read again and every icon is compared with the table. The window closes only when all of them are in their place.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: restoring the previous order, the confirmation of the result

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: Sources/Underbar/MenuOrderRestore.swift
  - Modified: Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/MenuOrder.swift, Sources/Underbar/TopRowMover.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/MenuOrderTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift, Resources/Info.plist, CHANGELOG.md
  - Removed: none
