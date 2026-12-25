# native-menu-list Specification

## Purpose

The double arrow in the macOS 27 menu bar expands the collapsed items to the left. This capability covers what Underbar leaves to macOS when the arrow is clicked, how it closes the expanded list after use, and what its own panel shows.

## Requirements

### Requirement: Clicks on the double arrow are left to macOS

Underbar SHALL NOT take a click on the double arrow away from macOS: it SHALL create no event tap, with or without a modifier key held. Every text of the app that mentions the double arrow SHALL describe the plain click and SHALL NOT ask for the Option key.

#### Scenario: a plain click on the arrow

- **WHEN** the user clicks the double arrow without a modifier key
- **THEN** macOS expands every collapsed item to the left, the ones assigned to the bottom row included

##### Example: no event tap in the sources

- **GIVEN** the Swift files of the app target
- **WHEN** they are searched for `tapCreate`
- **THEN** no file contains it

##### Example: no text asks for the Option key

- **GIVEN** the Swift files of the app target
- **WHEN** the lines that contain `雙箭頭` are read
- **THEN** there is at least one, and none contains `Option`


<!-- @trace
source: idd-19-native-left
updated: 2026-12-25
code:
  - CHANGELOG.md
  - README.md
  - Resources/Info.plist
  - Sources/Underbar/ArrangementEditor.swift
  - Sources/Underbar/BarController.swift
  - Sources/Underbar/IndicatorClick.swift
  - Sources/Underbar/Layout.swift
  - Sources/Underbar/MenuAccess.swift
  - Sources/Underbar/RowPanel.swift
  - Sources/Underbar/Underbar.swift
  - Sources/Underbar/Welcome.swift
  - Tests/UnderbarTests/ExclusiveRowsTests.swift
  - Tests/UnderbarTests/LayoutTests.swift
  - Tests/UnderbarTests/NativeListTests.swift
  - docs/underbar.png
-->

---
### Requirement: The expanded list is closed after use

After every press of the left mouse button in the menu bar, Underbar SHALL read that menu bar until the list is expanded, also while the list of an earlier press is still being watched and while Underbar is opening the menu of another app. Once a reading has found the press on the arrow, Underbar SHALL keep reading while the button is down and for 0.6 seconds after the first reading that finds it released. As long as no reading has found that, it SHALL stop 0.6 seconds after the first reading. A reading that fails or that finds no arrow counts as not expanded. A reading that began before the latest press SHALL NOT be used. When a reading finds the arrow and the press was not on it, Underbar SHALL stop waiting. When the press is on another display than the list being watched or waited for, Underbar SHALL close that list if it is expanded.

Once the list is expanded, Underbar SHALL close it when no menu is open and the pointer has been outside the menu bar for at least 0.32 seconds, or when an item was used and no menu has been open for as long. A press on the arrow is not the use of an item. A reading that fails or finds the list collapsed ends the watching.

#### Scenario: the button is held longer than a tap

- **WHEN** the user holds the mouse button on the arrow and releases it later
- **THEN** the list that expands after the release is watched and closed after use

##### Example: a long press is followed until the list expands

- **GIVEN** a press on the centre of the arrow
- **WHEN** the readings are collapsed with the button down at 0.13 s and 0.80 s, collapsed with the button up at 0.84 s, and expanded at 0.92 s
- **THEN** the first three say to wait and the last says to watch the list

##### Example: a press that expands nothing ends

- **GIVEN** a press on the centre of the arrow
- **WHEN** the readings are collapsed with the button up at 0.13 s, 0.70 s and 0.74 s
- **THEN** the first two say to wait and the last says to stop, and the same holds when the readings fail

##### Example: a press on another icon ends at once

- **GIVEN** a press 60 points to the right of the arrow
- **WHEN** the first reading arrives, collapsed or expanded, with the button down
- **THEN** it says to stop

#### Scenario: the menu bar cannot be read completely

- **WHEN** a reading after a press fails or finds no arrow
- **THEN** Underbar reads again for a limited time

##### Example: one reading without the arrow does not end the wait

- **GIVEN** a press on the centre of the arrow
- **WHEN** the readings find no arrow with the button down at 0.13 s, the list collapsed with the button up at 0.20 s, and the list expanded at 0.30 s
- **THEN** the first two say to wait and the last says to watch the list

##### Example: a menu bar that stays unreadable is given up

- **GIVEN** a press in the menu bar and the button held down
- **WHEN** the readings at 0.13 s, 0.70 s and 0.74 s all fail, or all find no arrow
- **THEN** the first two say to wait and the last says to stop

#### Scenario: another press while a list is open

- **WHEN** the user presses the arrow again before Underbar has noticed that the list closed
- **THEN** the list that expands after that press is watched and closed after use

##### Example: two quick clicks on an open list

- **GIVEN** an expanded list that is being watched
- **WHEN** the arrow is pressed at 1.00 s and 1.20 s, the readings begun at 1.25 s and 1.35 s find the list collapsed and then expanded, and the pointer is outside the menu bar in the readings begun at 1.50 s and 1.90 s
- **THEN** the list is still followed after each of the first three readings, and the last one says to close it

##### Example: a click on the arrow of another display

- **GIVEN** an expanded list that is being watched on one display
- **WHEN** the arrow of a second display is pressed at 1.00 s and a reading begun at 1.10 s finds the list of the second display expanded
- **THEN** the press says to close the list of the first display, and the list of the second display is watched

##### Example: a click on another display before the first list expands

- **GIVEN** a press on the arrow of one display at 1.00 s, with no reading yet
- **WHEN** the arrow of a second display is pressed at 1.10 s
- **THEN** the press says to close the list of the first display, and the wait is for the second display

##### Example: a reading from before the press

- **GIVEN** an expanded list that is being watched
- **WHEN** the arrow is pressed at 1.00 s and a reading begun at 0.95 s arrives after it with the list expanded and the button up
- **THEN** the reading is not used and the press is still waiting

#### Scenario: the pointer leaves the expanded list

- **WHEN** the pointer leaves the menu bar and no menu is open
- **THEN** the list is closed

##### Example: leaving closes and returning keeps the list

- **GIVEN** an expanded list and a click on the arrow
- **WHEN** the pointer is on the arrow at 0 s, outside at 1.0 s, back on the arrow at 1.2 s, and outside again at 2.0 s and 2.5 s
- **THEN** the list is kept at the first four readings and closed at 2.5 s

#### Scenario: the user closes the expanded list

- **WHEN** the user clicks the arrow of an expanded list
- **THEN** Underbar stops following it, so that the bottom row can open again

##### Example: a closed list is no longer followed

- **GIVEN** an expanded list that is being watched
- **WHEN** a reading finds the list collapsed, or fails
- **THEN** nothing is closed and the list is no longer followed

#### Scenario: an item of the expanded list is used

- **WHEN** the user clicks an item of the expanded list and its menu closes
- **THEN** the list is closed

##### Example: the menu of an item closes

- **GIVEN** an expanded list with the pointer on one of its items since 0 s
- **WHEN** the item is clicked after the reading at 10 s, no menu is open at 11 s, its menu is open at 12 s, and no menu is open at 20 s and 20.4 s
- **THEN** the list is kept until 20 s and closed at 20.4 s


<!-- @trace
source: idd-19-fix1
updated: 2026-12-25
code:
  - CHANGELOG.md
  - README.md
  - Sources/Underbar/BarController.swift
  - Sources/Underbar/Layout.swift
  - Tests/UnderbarTests/LayoutTests.swift
  - Tests/UnderbarTests/NativeListTests.swift
-->

---
### Requirement: The panel shows the bottom row or one message

Underbar's panel SHALL show either the items of the bottom row with their number, or one line of text and no items. It SHALL NOT list the collapsed items that are not in the bottom row. A line of text SHALL be placed below the menu bar with its right edge 6 points past the right edge of the arrow when the arrow is on that screen and there is room for it, and SHALL stay within the screen in every case.

#### Scenario: an item cannot be opened

- **WHEN** an item of the bottom row cannot be pressed
- **THEN** the panel shows one line that says to click the double arrow, and no items

##### Example: the row and the message

- **GIVEN** a panel
- **WHEN** it is filled with 7 items, and then with no items and the message `請點雙箭頭，使用原選單`
- **THEN** its label reads `下排 7` with 7 buttons, and then the message with no buttons and the scroll area hidden

##### Example: the message below the arrow

- **GIVEN** screens of 1080 by 900 points at the origins (0, 0), (-1200, -900) and (1500, -600), with the arrow 350 points and, on the first screen, also 20 points from the left edge
- **WHEN** the message is laid out
- **THEN** its frame is within the screen each time, 4 points below the menu bar, and ends 6 points past the arrow in the 350-point cases

<!-- @trace
source: idd-19-fix1
updated: 2026-12-25
code:
  - CHANGELOG.md
  - README.md
  - Sources/Underbar/BarController.swift
  - Sources/Underbar/Layout.swift
  - Tests/UnderbarTests/LayoutTests.swift
  - Tests/UnderbarTests/NativeListTests.swift
-->