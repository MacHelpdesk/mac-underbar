## Why

The third verification of MacHelpdesk/mac-underbar#35 did not pass. The user decided to fix the four points that can matter in use and to try a test build. The stored previous numbers had findings in three rounds in a row, so they get one rule instead of another special case.

## What Changes

- An assigned icon that is not listed after the change is not taken for done, also when the same arrangement is applied again.
- An entry counts as written by Underbar as long as it has the stored number. The record is settled by this rule after each write and each restore.
- Restoring works without the previewed display, and any other change says that it was not made.
- The file is not asked for when no icon is collapsed.

## Non-Goals

- When something else writes exactly the number that Underbar stored, restoring replaces it.
- The other findings of the third verification are tracked in an issue of their own.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `top-row-order`: the stored previous numbers, icons that are not listed, the previewed display, and the selected file

## Impact

- Affected specs: top-row-order (modified)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/MenuOrderStore.swift, Sources/Underbar/TopRowMover.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/MenuOrderStoreTests.swift, Tests/UnderbarTests/TopRowMoverTests.swift, README.md
  - Removed: none
