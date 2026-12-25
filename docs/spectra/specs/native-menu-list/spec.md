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

After a press on the double arrow, Underbar SHALL read the menu bar until the list is expanded. It SHALL keep reading while the mouse button is down, and for 0.6 seconds after the first reading that finds the button released. A reading that fails counts as not expanded. When the press was not on the arrow of that menu bar, it SHALL stop at the first reading that succeeds. Once the list is expanded, Underbar SHALL close it when no menu is open and the pointer has been outside the menu bar for at least 0.32 seconds, or when an item was used and its menu has been closed for as long.

#### Scenario: the button is held longer than a tap

- **WHEN** the user holds the mouse button on the arrow and releases it later
- **THEN** the list that expands after the release is watched and closed after use

##### Example: a long press is followed until the list expands

- **GIVEN** a press on the centre of the arrow
- **WHEN** the readings are collapsed with the button down at 0.13 s and 0.43 s, collapsed with the button up at 0.47 s, and expanded at 0.55 s
- **THEN** the first three say to wait and the last says to watch the list

##### Example: a press that expands nothing ends

- **GIVEN** a press on the centre of the arrow
- **WHEN** the readings are collapsed with the button up at 0.13 s, 0.70 s and 0.74 s
- **THEN** the first two say to wait and the last says to stop, and the same holds when the readings fail

##### Example: a press on another icon ends at once

- **GIVEN** a press 60 points to the right of the arrow
- **WHEN** the first reading arrives, collapsed or expanded, with the button down
- **THEN** it says to stop

#### Scenario: the pointer leaves the expanded list

- **WHEN** the pointer leaves the menu bar and no menu is open
- **THEN** the list is closed

##### Example: leaving closes and returning keeps the list

- **GIVEN** an expanded list opened by a click on the arrow
- **WHEN** the pointer is outside at 1.0 s, back on the arrow at 1.2 s, and outside again at 2.0 s and 2.5 s
- **THEN** the list is kept at the first three readings and closed at 2.5 s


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

- **GIVEN** screens of 1080 by 900 points at the origins (0, 0), (-1080, -1400) and (1728, -1435), with the arrow 350 points and, on the first screen, also 20 points from the left edge
- **WHEN** the message is laid out
- **THEN** its frame is within the screen each time, 4 points below the menu bar, and ends 6 points past the arrow in the 350-point cases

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