# top-row-order Specification

## Purpose

macOS 27 shows the icons on the right side of the menu bar from right to left until the space is used up, and collapses the rest behind the double arrow. Their order is a table of numbers in a preferences file of macOS, where a smaller number is further to the right. This capability covers how applying an arrangement changes that table, so that icons assigned to the bottom row leave the top row.

## Requirements

### Requirement: Assigned icons are ordered behind the icons that are not assigned

When a selection is applied, Underbar SHALL compute new numbers for the display that is previewed. From right to left the order SHALL be: the icons of the top row that are not assigned, the collapsed icons that are not assigned, the widest assigned icon, the other assigned icons of the top row, the other assigned icons that were collapsed. Each group SHALL keep its order. An icon SHALL keep its number when that number already fits this order, and an icon that needs a new one SHALL get it directly behind its neighbour on the right, in front of the next entry of the table, whether or not that entry belongs to a known icon. When the entry of an icon is not known, every number that it can have SHALL count: a collapsed assigned icon SHALL be to the left of the widest assigned icon, and an icon that is not assigned and stays in the top row SHALL be to the right of it. A collapsed icon that is not assigned and has no known entry SHALL keep its number, and this order does not include it. When no number meets this, or when no number fits between two entries, nothing SHALL be changed. No icon SHALL be placed behind an entry of the table that was behind every collapsed icon with a known entry, because macOS lists a limited number of icons and drops the ones with the largest numbers.

The icons of one app SHALL keep their order from left to right, because the bottom row tells them apart by it. An assigned icon SHALL therefore stay in the top row while an icon of the same app to the left of it is there and is not assigned, the collapsed icons of an app SHALL be placed behind the boundary together when one of its icons is, or when one of them is assigned, and when the widest assigned icon has an icon of its app to the right of it, the next widest SHALL be at the boundary.

Nothing SHALL be computed when no assigned icon is in the top row, or when macOS collapses nothing. The numbers of the clock and Control Center SHALL never be changed.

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

##### Example: no certain collapsed icon

- **GIVEN** the top row A(10) B(20), one collapsed icon U, two entries 30 and 40 that both fit U, and the selection A, U
- **WHEN** the numbers are computed
- **THEN** the number of A is between 20 and 30, and only A has a new number

##### Example: two icons of one app

- **GIVEN** from right to left two icons of the app S in the top row and the collapsed icon C
- **WHEN** the numbers are computed for a selection with the right icon of S, the left one, and both
- **THEN** nothing changes for the right one alone, only the left one moves for the left one, and both are behind C in their order for both

##### Example: an uncertain icon of the same app

- **GIVEN** from right to left S, B, S in the top row and the collapsed icon C, the entries S(10) B(15) S(20) S(30) C(40), and a selection with both icons of S and B
- **WHEN** the numbers are computed
- **THEN** only B has a new number

##### Example: a collapsed icon follows its app

- **GIVEN** the top row A(10, the widest) B(20), the collapsed icons S(30) S(40), and the selection A and the left icon of S
- **WHEN** the numbers are computed
- **THEN** the order from right to left is B A S S, with the icons of S in their order

##### Example: Control Center keeps its number

- **GIVEN** the top row A(10) B(20), the collapsed icons D(30, the widest) E(40) and Control Center(50), and the selection A, D, E
- **WHEN** the numbers are computed
- **THEN** only A has a new number

##### Example: no change without a reason

- **GIVEN** a selection whose icons are all collapsed, a display without collapsed icons, and a selection that contains only the clock
- **WHEN** the numbers are computed for each of them
- **THEN** there is no new number

##### Example: random menu bars keep the order

- **GIVEN** 500 menu bars made from a fixed seed, with random widths, numbers, equal numbers, apps with several icons, entries without an icon and selections
- **WHEN** the numbers are computed
- **THEN** each result has the complete order that this requirement describes, and no number is larger than that of the first entry behind the collapsed icons

---
### Requirement: An icon is changed only when its entry is certain

Underbar SHALL match an icon with an entry of the table by the bundle identifier of its app, or by the name of the system item. When the app has as many entries as icons and their numbers differ, they SHALL be matched in order. When the app has more entries than icons, or equal numbers, Underbar SHALL use the entry whose number lies between the numbers of the icons next to it, system items of the top row included, and only when there is exactly one that no other icon of the app can have. When the app has fewer entries than icons, when only another display lists one of its icons, or when one of its icons has no certain entry, none of its icons SHALL have an entry. An icon without a certain entry SHALL keep its place and SHALL NOT stop the others.

#### Scenario: an app has several entries

- **WHEN** the table has more entries of an app than the app has icons
- **THEN** the entry between the neighbours is used, or none

##### Example: the neighbours decide

- **GIVEN** the icons A(10), B and C(30) from right to left, and the entries 20 and 90 of B
- **WHEN** the icons are matched
- **THEN** B has the entry 20

##### Example: a system icon as the neighbour

- **GIVEN** the icons A(10), B and the battery(30) in the top row from right to left, and the entries 20 and 90 of B
- **WHEN** the icons are matched
- **THEN** B has the entry 20

##### Example: an icon that only another display lists

- **GIVEN** an app with two icons, of which only one is on this display, and one entry or two
- **WHEN** the icons are matched
- **THEN** no icon of the app has an entry

##### Example: equal numbers and missing entries

- **GIVEN** two icons of the app S, and either two entries of S with the same number or one entry
- **WHEN** the icons are matched
- **THEN** no icon of S has an entry, and the other icons keep theirs

##### Example: two entries fit

- **GIVEN** the icons A(10), B and C(30) from right to left, and the entries 15 and 20 of B
- **WHEN** the icons are matched
- **THEN** B has no entry, and A and C keep theirs

---
### Requirement: The previous order can be restored

Before it writes, Underbar SHALL store the previous number and the new number of each entry it changes in its own settings folder. It SHALL change only these entries and SHALL keep every other entry as it finds it. It SHALL write only when the table is the one that the numbers were computed from. Otherwise it SHALL leave its stored numbers as they were, and SHALL read the icons and the table again before it computes new numbers. After writing it SHALL read the table again, and when the new numbers are not there it SHALL report that the change was refused. After a refused write, Underbar SHALL drop the stored numbers of every entry that does not have the number it wrote, and SHALL keep all of them when the table cannot be read. After a restore that wrote only some numbers, it SHALL keep the stored numbers of the entries that it was going to write and that still have the number from before this restore, and drop the others.

Before a restore writes, the table SHALL be read again. When it is not the one that the numbers were computed from, they SHALL be computed again, up to three times. When the table changes every time, nothing SHALL be written, and the outcome SHALL be that something else is changing the order.

Underbar SHALL restore the previous order before it computes a new one, when 「還原預設」 or 「上排以外全部」 is applied, and when the user switches off changing the top row and applies.

macOS numbers the icons of all running apps again whenever one icon is moved, so a number does not say who wrote it. Underbar SHALL therefore also store the whole table as it was before and after its change, and SHALL restore by order. It SHALL compare the order of the entries after its change with their order now. When entries that Underbar did not change have other numbers now, only these and the changed entries SHALL be compared, because apps that are not running keep old numbers. The changed entries that are part of the longest common order, or that still have the number that Underbar wrote, SHALL be put back between the entries that were next to them before the change, with their previous number when it fits there. Every other changed entry was moved afterwards and SHALL keep its place, and so SHALL an entry for which no number fits between its neighbours. The outcome SHALL say how many entries keep their place. An entry that is not in the table any more SHALL NOT count. No other entry SHALL be changed. When two results are equally long, the one that treats fewer of the other entries as moved SHALL be used.

A record that has no whole table SHALL restore the entries that still have the number Underbar wrote, and the others SHALL keep their place and count. The file of the record SHALL be readable only by the user from the moment it is written, and the whole tables SHALL be deleted from it when nothing is left to restore. When its own settings cannot be read, the window SHALL say so when it opens, and applying SHALL NOT report that there was nothing to restore. A table that macOS could not synchronize SHALL count as not readable.

#### Scenario: the order is restored

- **WHEN** previous numbers are stored and the default is applied
- **THEN** each icon that Underbar moved is between its previous neighbours again

##### Example: other entries survive

- **GIVEN** the table A(10) B(20) and a stored change of A to 25, after which something else changed B to 30
- **WHEN** the order is restored
- **THEN** the table is A(10) B(30)

##### Example: a later change by something else is kept

- **GIVEN** the table A(10) B(20) C(30) and a stored change of A to 25, after which something else changed A to 35
- **WHEN** the order is restored
- **THEN** A has the number 35, the outcome is that one was moved afterwards, and no previous number is stored any more

##### Example: macOS numbered the icons again

- **GIVEN** the table A(10) B(20) X(25) C(30) D(40) E(50), where the app of X is not running, a stored change of A to 43 and C to 46, and then the table D(150.5) B(170.5) A(190.5) C(210.5) E(230.5) with X(25)
- **WHEN** the order is restored
- **THEN** the order of A, B, C and E is A B C E, and B, D, E and X keep their numbers

##### Example: one of the icons was moved afterwards

- **GIVEN** the table A(10) B(20) C(30) D(40) E(50), a stored change of A to 43 and B to 46, and then the table A(150.5) C(170.5) D(190.5) B(210.5) E(230.5)
- **WHEN** the order is restored
- **THEN** A keeps its number, B is to the right of C, and the outcome is that one was moved afterwards

##### Example: a record of an earlier version

- **GIVEN** a record without the whole tables with a change of A from 10 to 25 and of B from 20 to 35, after which B has the number 99
- **WHEN** the order is restored
- **THEN** the table is A(10) B(99), and the outcome is that one was moved afterwards

##### Example: no number fits between the neighbours

- **GIVEN** the table A(10) X(20) B(30), a stored change of X to 40, and then the table A(20) B(20) X(50)
- **WHEN** the order is restored
- **THEN** nothing is written, and the outcome is that one keeps its place

##### Example: something else writes during a refused restore

- **GIVEN** the table A(10) B(20) C(30) D(40) and a stored change of A to 35 and B to 45, and a restore that writes only A while something else changes B to 5
- **WHEN** the order is restored again
- **THEN** B keeps the number 5

##### Example: random changes

- **GIVEN** 500 tables made from a fixed seed, in which some entries were changed, some apps are not running, and macOS then numbered the running ones again
- **WHEN** the order is restored
- **THEN** the running apps have the order from before the change, and no other entry was changed

##### Example: a restore that takes only one number

- **GIVEN** stored changes of A and B, and a table that takes only the previous number of A
- **WHEN** the order is restored, something else writes A, and the order is restored again
- **THEN** the first restore is reported as refused, the second changes only B, and no previous number is stored any more

##### Example: a write that cannot be confirmed keeps the record

- **GIVEN** a table that takes a write and cannot be read afterwards, and a table that takes only one of two numbers
- **WHEN** a change is applied to each of them, and restored once the table can be read
- **THEN** both are reported as refused, and the tables have their previous numbers again

##### Example: the table changed after the numbers were computed

- **GIVEN** numbers computed from a table in which something else has changed an entry since, also when it wrote the number that Underbar was going to write
- **WHEN** they are applied
- **THEN** nothing is written, no previous number is stored, and restoring leaves the table as it is

##### Example: the record cannot be read

- **GIVEN** a damaged file of previous numbers
- **WHEN** the window opens with the default or with a selection, and the default is applied
- **THEN** the window says that the record cannot be read, and the outcome is that it is unavailable, not that nothing had to be restored

##### Example: the folder of the record cannot be read

- **GIVEN** a path of the record that leads through a file instead of a folder
- **WHEN** the record is read
- **THEN** it is an error, not an empty record

##### Example: a refused write is reported

- **GIVEN** a table that ignores what is written
- **WHEN** a change is applied
- **THEN** it is reported as refused, and no previous number is stored

---
### Requirement: The result is read from the menu bar

After the numbers are written, Underbar SHALL read the menu bar again until every assigned icon that was listed on the display before is listed as collapsed, for at least 2 seconds. An icon that is not listed any more SHALL NOT count as done, also when it was collapsed before and when the same arrangement is applied again in the same window. When some are left, the window SHALL stay open and say how many, and 「套用」 SHALL stay available for the same arrangement until the change is finished, also when an earlier change of another selection has not been restored. The other icons SHALL also have the order of the table, and when the table can be read this SHALL be compared also when a selection is applied that needs no new number. When every assigned icon is collapsed and this order is different, the window SHALL say how many icons are out of place. It SHALL distinguish the cases that the icons kept their order, that some are left, that some are not listed, and that the menu bar could not be read. An icon that comes or goes and was not to be moved SHALL NOT decide whether the icons kept their order. While a change is applied, the window SHALL NOT read the icons again or change the arrangement.

When no icon is collapsed, Underbar SHALL NOT ask for the file. Restoring SHALL NOT need the previewed display, but when that display is gone the result SHALL be reported as not confirmed. Any other change SHALL then be reported as not made.

Underbar SHALL read and write the table only after the user has selected the file, even when the process could read it without that. When the file was not selected, the table cannot be read, or a write is refused, Underbar SHALL keep the stored arrangement, SHALL say that the order file has to be selected once, and SHALL offer to go on with the bottom row only this time, without switching the top row off for later. When the selected file could be used but the permission could not be stored, the window SHALL say that the file has to be selected again next time.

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

##### Example: another icon is out of place

- **GIVEN** a menu bar that collapses every assigned icon and shows two other icons in the wrong order
- **WHEN** the selection is applied, applied again, and applied a third time after these icons have the right order
- **THEN** the outcome is twice that one icon is out of place, and then that nothing is left to do

##### Example: nothing was written before

- **GIVEN** a file that was not selected, and a first attempt that could not read the menu bar
- **WHEN** a selection of collapsed icons is applied again, and then the default
- **THEN** nothing is left to do both times, and the file is not asked for

##### Example: macOS does not follow

- **GIVEN** a menu bar that does not change, and one that only loses an icon that was not to be moved
- **WHEN** a selection with two icons of the top row is applied
- **THEN** the outcome is that macOS did not follow the new order

##### Example: the file was not selected

- **GIVEN** a table that cannot be read, and a table that could be read although the file was not selected
- **WHEN** a selection with an icon of the top row is applied
- **THEN** the outcome is that access is needed, and nothing is written

##### Example: the menu bar cannot be read afterwards

- **GIVEN** a menu bar that cannot be read after the numbers were written
- **WHEN** a selection is applied
- **THEN** the outcome is that it is unconfirmed, and the previous numbers are stored

##### Example: an icon that is no longer listed

- **GIVEN** three assigned icons, one of which is not listed any more after the change
- **WHEN** the selection is applied, and applied again
- **THEN** the outcome is both times that none is left in the top row and that this icon is not listed

##### Example: a collapsed icon is no longer listed

- **GIVEN** an assigned icon that was collapsed before and is not listed after the change
- **WHEN** the selection is applied, and applied again after the icon is back
- **THEN** the outcome is first that this icon is not listed, and then that nothing is left to do

##### Example: nothing is collapsed

- **GIVEN** a menu bar with room for every icon, and a file that was not selected
- **WHEN** a selection with an icon of the top row is applied
- **THEN** the outcome is that one is left, and the file is not asked for

##### Example: the previewed display is gone

- **GIVEN** a stored change and a window whose previewed display is not there any more
- **WHEN** a selection is applied, and the default is applied
- **THEN** the selection is reported as not made and changes nothing, and the default restores the order and is reported as not confirmed

##### Example: the same arrangement can be applied again

- **GIVEN** a stored arrangement with an icon that is still in the top row
- **WHEN** the icons are read again
- **THEN** 「套用」 is available

##### Example: an unfinished change can be applied again

- **GIVEN** a stored arrangement whose icon is not listed after the change, and one whose earlier change was not restored
- **WHEN** the window shows them
- **THEN** 「套用」 is available for both, and is not any more once the change is finished

##### Example: an earlier change is undone first

- **GIVEN** an earlier selection that moved A, and a new selection that contains B and not A
- **WHEN** the new selection is applied
- **THEN** A has its previous number, and B is behind the collapsed icons that are not assigned

---
### Requirement: A restored order is confirmed

After the previous order was written, Underbar SHALL read the menu bar again until the icons of apps have the order of the table, for at least 2 seconds, also when the order is restored before a new selection is applied. Only when every icon is in its place SHALL the restore count as done. The icons that the menu bar has now SHALL be compared with the table as it is now. Icons without a certain entry cannot be compared, and the icons of one app are not told apart. As long as a change that was written is not confirmed, applying again in the same window SHALL compare again, also after a restore that wrote only a part, and SHALL compute new numbers only after the icons agree with the table. A restore SHALL NOT wait for this, because it needs only the table, so the user can always go back. It SHALL still count the icons that kept their place, and the assigned icons that were listed before the change SHALL be listed and collapsed in the same reading of the menu bar in which the order agrees before it counts as done. Icons with equal numbers agree in either order.

When icons are out of place, the window SHALL stay open and say how many. When the menu bar could not be read, it SHALL say that the result could not be confirmed. When icons kept their place and are not in the new selection, it SHALL stay open and say how many, also after a new selection was applied. While the window stays open after a change that was written, it SHALL show the places that the menu bar has now, when it can be read.

#### Scenario: a restored order is confirmed

- **WHEN** the default is applied after a selection
- **THEN** the window closes only when every icon is in the place that the table gives it

##### Example: every icon is in its place

- **GIVEN** a selection with A, B and E that was applied, after which D was moved by hand and macOS numbered the icons again
- **WHEN** the default is applied, and applied again
- **THEN** the other icons have the order from before the selection, the outcome is that the order was restored, and then that nothing is left to do

##### Example: an icon that was moved afterwards

- **GIVEN** a selection with A, B and E that was applied, after which A was moved by hand to the right end
- **WHEN** the default is applied
- **THEN** the outcome is that one keeps its place, the window says so, and 「套用」 is not available

##### Example: macOS does not follow the restored order

- **GIVEN** a menu bar that keeps the order C D F E A B, or that cannot be read, after the order A B C D E F was restored
- **WHEN** the default is applied, applied again, and then a selection is applied
- **THEN** the outcome of the default is both times that three icons are out of place, or that it is not confirmed, the selection writes nothing, and only after the menu bar follows nothing is left to do

##### Example: kept icons are reported once the order is confirmed

- **GIVEN** an icon that keeps its place, and a menu bar that cannot be read when the default is applied
- **WHEN** the default is applied again and the menu bar can be read
- **THEN** the outcome is that one keeps its place

##### Example: kept icons are reported with a new selection

- **GIVEN** a selection with A, B and E that was applied, after which A was moved by hand to the right end
- **WHEN** a selection with B and E is applied
- **THEN** B is collapsed, and the outcome is that one keeps its place

##### Example: a selection leaves another icon behind

- **GIVEN** a selection with A, B and E that was applied, after which macOS numbered the icons again
- **WHEN** a selection with B and E is applied
- **THEN** A is to the right of C again, and the outcome is that all were moved

##### Example: an assigned icon disappears while it is confirmed

- **GIVEN** a selection that was applied and not confirmed, and an assigned icon that only the first reading still lists
- **WHEN** the selection is applied again
- **THEN** the outcome is that this icon is not listed

##### Example: a restore that wrote only a part

- **GIVEN** a restore of which the table took only one number
- **WHEN** the default is applied again and the table takes the rest
- **THEN** the outcome is that the order was restored, after the icons were compared
