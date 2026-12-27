# top-row-order Specification

## Purpose

macOS 27 shows the icons on the right side of the menu bar from right to left until the space is used up, and collapses the rest behind the double arrow. Their order is a table of numbers in a preferences file of macOS, where a smaller number is further to the right. This capability covers how applying an arrangement changes that table, so that icons assigned to the bottom row leave the top row.

## Requirements

### Requirement: Assigned icons are ordered behind the icons that are not assigned

When a selection is applied, Underbar SHALL compute new numbers for the display that is previewed. From right to left the order SHALL be: the icons of the top row that are not assigned, the collapsed icons that are not assigned, the widest assigned icon, the other assigned icons of the top row, the other assigned icons that were collapsed. Each group SHALL keep its order. An icon SHALL keep its number when that number already fits this order, and an icon that needs a new one SHALL get it directly behind its neighbour on the right, in front of the next entry of the table, whether or not that entry belongs to a known icon. When the entry of a collapsed assigned icon is not known, the icons that are not assigned and the widest assigned icon SHALL be placed to the right of it. No icon SHALL be placed behind an entry of the table that was behind every collapsed icon, because macOS lists a limited number of icons and drops the ones with the largest numbers.

Nothing SHALL be computed when no assigned icon is in the top row, or when macOS collapses nothing. The clock and Control Center SHALL never be moved.

#### Scenario: assigned icons are in the top row

- **WHEN** the user applies a selection that contains icons of the top row
- **THEN** the numbers of these icons place them behind the collapsed icons that are not assigned

##### Example: the widest assigned icon is at the boundary

- **GIVEN** from right to left the top row A(10) B(20) C(30), the collapsed icons D(40, 60 points wide) E(50, 70 points wide) F(60, 20 points wide), and the selection A, E
- **WHEN** the numbers are computed
- **THEN** the order from right to left is B C D F E A

##### Example: nothing is placed behind the last collapsed icon

- **GIVEN** the top row A(10) B(20), the collapsed icon C(30), an entry X(40) of the table without an icon on the display, and the selection A
- **WHEN** the numbers are computed
- **THEN** the number of A is between 30 and 40, and only A has a new number

##### Example: an uncertain entry stays behind the boundary

- **GIVEN** the top row A(10), the collapsed icons C(20), U, E(50) and D(60, the widest), two entries 30 and 40 that both fit U, and the selection A, D, U
- **WHEN** the numbers are computed
- **THEN** the numbers of E, D and A are between 20 and 30 and increase in this order, and the entries of U keep theirs

##### Example: no change without a reason

- **GIVEN** a selection whose icons are all collapsed, a display without collapsed icons, and a selection that contains only the clock
- **WHEN** the numbers are computed for each of them
- **THEN** there is no new number

##### Example: random menu bars keep the order

- **GIVEN** 500 menu bars made from a fixed seed, with random widths, numbers, equal numbers and selections
- **WHEN** the numbers are computed
- **THEN** each result has the order that this requirement describes, and no number is larger than that of the first entry behind the collapsed icons

---
### Requirement: An icon is changed only when its entry is certain

Underbar SHALL match an icon with an entry of the table by the bundle identifier of its app, or by the name of the system item. When the app has more entries than icons, Underbar SHALL use the entry whose number lies between the numbers of the icons next to it, and only when there is exactly one. An icon without a certain entry SHALL keep its place and SHALL NOT stop the others.

#### Scenario: an app has several entries

- **WHEN** the table has more entries of an app than the app has icons
- **THEN** the entry between the neighbours is used, or none

##### Example: the neighbours decide

- **GIVEN** the icons A(10), B and C(30) from right to left, and the entries 20 and 90 of B
- **WHEN** the icons are matched
- **THEN** B has the entry 20

##### Example: two entries fit

- **GIVEN** the icons A(10), B and C(30) from right to left, and the entries 15 and 20 of B
- **WHEN** the icons are matched
- **THEN** B has no entry, and A and C keep theirs

---
### Requirement: The previous order can be restored

Before it writes, Underbar SHALL store the previous number and the new number of each entry it changes in its own settings folder. It SHALL change only these entries and SHALL keep every other entry as it finds it. After writing it SHALL read the table again, and when the new numbers are not there it SHALL report that the change was refused.

Underbar SHALL restore the previous numbers before it computes a new order, when 「還原預設」 or 「上排以外全部」 is applied, and when the user switches off changing the top row and applies. It SHALL restore only entries that still have the number it wrote.

#### Scenario: the order is restored

- **WHEN** previous numbers are stored and the default is applied
- **THEN** each entry that Underbar wrote has its previous number again

##### Example: other entries survive

- **GIVEN** the table A(10) B(20) and a stored change of A to 25, after which something else changed B to 30
- **WHEN** the order is restored
- **THEN** the table is A(10) B(30)

##### Example: a later change by something else is kept

- **GIVEN** a stored change of A from 10 to 25, after which something else changed A to 27
- **WHEN** the order is restored
- **THEN** A has the number 27, and no previous number is stored any more

##### Example: a refused write is reported

- **GIVEN** a table that ignores what is written
- **WHEN** a change is applied
- **THEN** it is reported as refused, and no previous number is stored

---
### Requirement: The result is read from the menu bar

After the numbers are written, Underbar SHALL read the menu bar again until no assigned icon is in the top row, for at least 2 seconds. When some are left, the window SHALL stay open and say how many. It SHALL distinguish the case that no icon moved from the case that some are left.

When the table cannot be read, or a write is refused, Underbar SHALL keep the stored arrangement, SHALL say that the order file has to be selected once, and SHALL offer to go on with the bottom row only.

#### Scenario: a selection is applied

- **WHEN** the user presses 「套用」 while assigned icons are in the top row
- **THEN** the arrangement is stored, the order is changed, and the outcome is shown

##### Example: every assigned icon left

- **GIVEN** a menu bar that follows the table
- **WHEN** a selection with two icons of the top row is applied
- **THEN** the outcome is that all were moved

##### Example: there is room for one

- **GIVEN** a menu bar that still shows one assigned icon after the change
- **WHEN** the selection is applied
- **THEN** the outcome is that one is left

##### Example: macOS does not follow

- **GIVEN** a menu bar that does not change
- **WHEN** a selection with two icons of the top row is applied
- **THEN** the outcome is that macOS did not follow the new order

##### Example: the file was not selected

- **GIVEN** a table that cannot be read
- **WHEN** a selection with an icon of the top row is applied
- **THEN** the outcome is that access is needed, and nothing is written

##### Example: an earlier change is undone first

- **GIVEN** an earlier selection that moved A, and a new selection that contains B and not A
- **WHEN** the new selection is applied
- **THEN** A has its previous number, and B is behind the collapsed icons that are not assigned
