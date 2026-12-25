## Problem

The first verification of MacHelpdesk/mac-underbar#19 found presses on the double arrow that Underbar does not follow, so that the expanded list stays open until the user clicks the arrow again. While it is open, the bottom row does not open on hover either. The main case is a second click while the list of an earlier click is still being watched: two quick clicks on an open list, or a click on the arrow of another display.

## Root Cause

`BarController` followed a press with one task and watched the expanded list with another, and a press started the first task only when nothing was being watched. The second task notices up to 160 ms later that the list has closed, so a press in that time was given to a list that no longer existed. Presses during the opening of another app's menu returned before either task. `NativeClick` also took a menu bar read without its arrow for a press beside the arrow, had no limit while the menu bar could not be read and the button was down, and used the time at the end of a reading.

## Proposed Solution

- One value, `NativeList`, holds the display, the press that is waiting and the list that is watched. Every press starts a wait of its own. One task reads the menu bar for it.
- A press on another display closes the list that was watched before.
- A reading without the arrow counts as one that failed. Until a reading has confirmed the press on the arrow, the wait ends after 0.6 seconds, also with the button down.
- A reading counts from the moment it began, and one that began before the latest press is not used.
- The Examples use invented display positions, and the project context of Spectra says that no personal environment goes into the artifacts.
- The README and the change log say what is read before the list expands, which clicks 0.4.x missed, and what was measured. Over all measurements the list expanded 28 to 94 ms after the button was released. The archived proposal of idd-19-native-left says 60 to 95 ms.

## Non-Goals

Faults that were there before MacHelpdesk/mac-underbar#19 have issues of their own: a failed reading or a failed closing ends the watching (#21), a change of the desktop or the displays ends it (#22), an item clicked before the list is taken over (#23), an app menu that opens late (#24), the pointer's position at the time of handling (#25), the message on a display without an arrow (#26), and the owner of the arrow (#27).

## Success Criteria

- The tests of the new Examples fail on the commit that was verified, or on the extracted logic with its old behaviour, and pass after the change.
- On macOS 27.4 two quick clicks on an open list leave it followed and closed after use.
- `spectra validate idd-19-fix1` and all tests pass.

## Impact

- Affected specs: native-menu-list
- Affected code:
  - Modified: Sources/Underbar/BarController.swift, Sources/Underbar/Layout.swift, Tests/UnderbarTests/NativeListTests.swift, Tests/UnderbarTests/LayoutTests.swift, Tests/UnderbarTests/ExclusiveRowsTests.swift, README.md, CHANGELOG.md, docs/spectra/config.yaml
  - New: none
  - Removed: none
