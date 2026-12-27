## Why

The last verification of MacHelpdesk/mac-underbar#45 found rare cases in which a change counted as confirmed from two different readings of the menu bar, or was not compared after a restore that wrote only a part.

## What Changes

- The assigned icons and the order are checked in the same reading.
- A restore that wrote only a part is compared too, and equal numbers agree in either order.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: the confirmation of a restored order

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/TopRowMover.swift, Sources/Underbar/MenuOrder.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/TopRowMoverTests.swift
  - Removed: none
