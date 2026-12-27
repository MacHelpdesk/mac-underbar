## Why

The first verification of MacHelpdesk/mac-underbar#35 found cases at the edges in which Underbar could lose the previous order, change the entry of another icon, or report a result it had not seen.

## What Changes

- The previous numbers are kept until the table shows that they are not needed, and a damaged record is reported.
- Numbers are written only to the table they were computed from.
- Icons whose entry is not certain are placed by every number they can have. Equal numbers and missing entries are not guessed.
- The icons of one app keep their order, so the bottom row does not point to another icon.
- The outcome says how many icons are left, that nothing moved, or that it could not be read, and the same arrangement can be applied again.
- The table is read only after the user has selected the file. Going on with the bottom row counts for that time only.

## Non-Goals

- macOS has no way to write the table only when it is unchanged. A change by another program in the moment between the last check and the write can still be lost.
- An icon to the right of an icon of the same app that is not assigned does not leave the top row alone.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: uncertain entries, icons of one app, the stored previous numbers, the outcome, and the selected file

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/MenuOrder.swift, Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/TopRowMover.swift, Sources/Underbar/ArrangementEditor.swift, Sources/Underbar/BoardInput.swift, Tests/UnderbarTests/MenuOrderTests.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift, README.md, CHANGELOG.md, .gitignore
  - Removed: none
