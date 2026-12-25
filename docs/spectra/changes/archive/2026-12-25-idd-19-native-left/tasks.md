## 1. Tests first

- [x] 1.1 Requirement "Clicks on the double arrow are left to macOS": tests for `no event tap in the sources` and `no text asks for the Option key` read the Swift files of the app target; verification: both fail on the unchanged sources, and carry their spectra-scenario markers.
- [x] 1.2 Requirement "The expanded list is closed after use": tests for `a long press is followed until the list expands`, `a press that expands nothing ends` and `a press on another icon ends at once` drive the click watcher with fixed readings; verification: they fail before the watcher exists, and carry their markers.
- [x] 1.3 Requirement "The panel shows the bottom row or one message": tests for `the row and the message` and `the message below the arrow` replace the tests of the panel on the left; verification: the second fails before the panel changes, the first keeps passing, and both carry their markers.
- [x] 1.4 The existing test of leaving and returning covers `leaving closes and returning keeps the list` with the readings of the Example; verification: it passes before and after the change, and carries its marker.

## 2. Implementation

- [x] 2.1 [after: 1.1] A plain click on the arrow reaches macOS: the event tap and the list of remaining items are gone from the app; verification: the test of 1.1 on the event tap passes and `swift build` reports no warning.
- [x] 2.2 [after: 1.2, 2.1] A press on the arrow is followed until the list expands, and the list is closed after use; verification: the tests of 1.2 and 1.4 pass.
- [x] 2.3 [after: 1.3, 2.1] The panel shows the bottom row or one message below the arrow; verification: the tests of 1.3 pass.
- [x] 2.4 [after: 2.3] The messages, the tool tip, the settings window and the arrangement window name the plain click, and the warning about the missing interception is gone; verification: the test of 1.1 on the texts passes, and a content review of each changed text.
- [x] 2.5 [after: 2.4] The README, the change log, the permission text and version 0.5.0 describe the new behaviour; verification: `scripts/check-version-bump.sh origin/main`, `scripts/check-privacy.sh` and `plutil -lint Resources/Info.plist` pass, and a content review finds no sentence of the old behaviour outside the history.
- [x] 2.6 [after: 2.4] `docs/underbar.png` shows the settings window with the new text; verification: a visual check of the picture.

## 3. Checks

- [x] 3.1 [after: 2.2, 2.3, 2.4] All tests pass and the app and its installer build; verification: `swift test`, `scripts/build-app.sh` and `scripts/build-installer.sh` exit 0.
- [x] 3.2 [after: 3.1] On macOS 27.4 a short and a long plain click on the arrow expand the native list and the list closes after the pointer leaves, a second click closes it, and the bottom row still opens on hover; verification: readings of the menu bar's state recorded while the test build runs, and the result in the README.
