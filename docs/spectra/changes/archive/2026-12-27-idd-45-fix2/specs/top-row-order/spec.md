## MODIFIED Requirements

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

After the previous order was written, Underbar SHALL read the menu bar again until the icons of apps have the order of the table, for at least 2 seconds, also when the order is restored before a new selection is applied. Only when every icon is in its place SHALL the restore count as done. The icons that the menu bar has now SHALL be compared with the table as it is now. Icons without a certain entry cannot be compared, and the icons of one app are not told apart. As long as a change that was written is not confirmed, applying again in the same window SHALL first compare again, and SHALL compute new numbers only after the icons agree with the table. It SHALL still count the icons that kept their place, and the assigned icons that were listed before the change SHALL be listed again before it counts as done.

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
