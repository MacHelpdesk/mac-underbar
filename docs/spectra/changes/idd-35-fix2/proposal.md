## Why

The second verification of MacHelpdesk/mac-underbar#35 found cases at the edges that the first fixes left open. The user decided to fix them and to verify once more.

## What Changes

- Nothing was written: the stored previous numbers stay as they were, whatever the table shows.
- The icons are read again before new numbers are computed.
- An app moves only when every one of its icons has a certain entry, and its collapsed icons go together.
- The numbers of the clock and Control Center are not changed.
- The outcome tells icons in the top row from icons that are not listed, and does not depend on other icons.
- An unfinished change can be applied again, and a record or permission that cannot be read or stored is reported.

## Non-Goals

- A collapsed icon that is not assigned and has no certain entry keeps its place. Assigned icons can end up to the right of it, and both stay collapsed.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: icons of one app, fixed icons, the stored previous numbers, and the outcome

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/MenuOrder.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/TopRowMover.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/MenuOrderTests.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift, README.md
  - Removed: none
