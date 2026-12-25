## 1. Tests first

- [x] 1.1 Requirement "The expanded list is closed after use": the logic of a press and of a watched list moves into `NativeList` with its old behaviour, and the tests for `two quick clicks on an open list`, `a click on the arrow of another display`, `a click on another display before the first list expands`, `a reading from before the press`, `one reading without the arrow does not end the wait` and `a menu bar that stays unreadable is given up` drive it with fixed readings; verification: these six tests fail on the old behaviour and carry their markers.
- [x] 1.2 [after: 1.1] The tests for `a long press is followed until the list expands`, `leaving closes and returning keeps the list`, `a closed list is no longer followed` and `the menu of an item closes` use the readings of their Examples; verification: each fails when its rule is removed from the code (the button that is down, the arrow that is not an item, the list that is dropped when it closes, the item that was used), and carries its marker.
- [x] 1.3 Requirement "The panel shows the bottom row or one message": the test for `the message below the arrow` uses the invented display positions, and the test of the texts also reads `Resources/Info.plist` and looks for the Option sign; verification: both tests pass, and no test contains the old positions.

## 2. Implementation

- [x] 2.1 [after: 1.2] Every press starts a wait of its own, one task reads the menu bar for the press and for the watched list, and a press on another display closes the earlier list; verification: the tests of 1.1 and 1.2 pass and `swift build` reports no warning.
- [x] 2.2 [after: 2.1] The README, the change log and the project context of Spectra match the behaviour and the measurements; verification: a content review, and `scripts/check-privacy.sh` passes.

## 3. Checks

- [ ] 3.1 [after: 2.1, 2.2] All tests pass and the app and its installer build; verification: `swift test`, `scripts/build-app.sh` and `scripts/build-installer.sh` exit 0.
- [ ] 3.2 [after: 3.1] On macOS 27.4 the clicks measured before still work, and two quick clicks on an open list leave it closed or followed; verification: readings of the menu bar's state while the test build runs, and the result in the README.
