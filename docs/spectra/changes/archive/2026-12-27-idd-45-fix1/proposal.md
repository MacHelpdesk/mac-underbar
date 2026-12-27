## Why

The first verification of MacHelpdesk/mac-underbar#45 found that applying again skipped the comparison after a result that was not confirmed, and that a failed restore could take over numbers that something else had written.

## What Changes

- The icons are compared with the table as both are now, on every attempt, until they agree.
- A failed restore keeps only what is certainly its own, and numbers are computed again when the table changed.
- A new selection also says how many icons keep their place.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: restoring, and the confirmation of every change

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/MenuOrderRestore.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/MenuOrder.swift, Sources/Underbar/TopRowMover.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/MenuOrderTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift
  - Removed: none
