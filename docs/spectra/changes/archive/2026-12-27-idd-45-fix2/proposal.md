## Why

The second verification of MacHelpdesk/mac-underbar#45 found that a change that was written and not confirmed was not remembered as such: applying again could compute new numbers from a menu bar that had not followed yet, or leave out how many icons kept their place.

## What Changes

- The window remembers a change that was written until the menu bar confirms it, and finishes this first.
- The record is private from the moment it is written.
- The order is compared also when a selection needs no new number, because the user asked that the window and the menu bar always agree.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: restoring, and the confirmation of every change

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/TopRowMover.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/MenuOrderRestore.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift
  - Removed: none
