## MODIFIED Requirements

### Requirement: The previous order can be restored

Before it writes, Underbar SHALL store the previous number and the new number of each entry it changes in its own settings folder. It SHALL change only these entries and SHALL keep every other entry as it finds it. It SHALL write only when the table is the one that the numbers were computed from. Otherwise it SHALL leave its stored numbers as they were, and SHALL read the icons and the table again before it computes new numbers. After writing it SHALL read the table again, and when the new numbers are not there it SHALL report that the change was refused. An entry SHALL count as written by Underbar as long as it has the number that Underbar stored for it, also when something else wrote the same number. After each write and each restore, Underbar SHALL drop the stored numbers of every entry that does not count any more, and SHALL keep all of them when the table cannot be read.

Underbar SHALL restore the previous numbers before it computes a new order, when 「還原預設」 or 「上排以外全部」 is applied, and when the user switches off changing the top row and applies. It SHALL restore only entries that still have the number it wrote. When its own settings cannot be read, the window SHALL say so when it opens, and applying SHALL NOT report that there was nothing to restore. A table that macOS could not synchronize SHALL count as not readable.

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

### Requirement: The result is read from the menu bar

After the numbers are written, Underbar SHALL read the menu bar again until every assigned icon that was listed on the display before is listed as collapsed, for at least 2 seconds. An icon that is not listed any more SHALL NOT count as done, also when it was collapsed before and when the same arrangement is applied again in the same window. When some are left, the window SHALL stay open and say how many, and 「套用」 SHALL stay available for the same arrangement until the change is finished, also when an earlier change of another selection has not been restored. It SHALL distinguish the cases that the icons kept their order, that some are left, that some are not listed, and that the menu bar could not be read. An icon that comes or goes and was not to be moved SHALL NOT change which case it is. While a change is applied, the window SHALL NOT read the icons again or change the arrangement.

When no icon is collapsed, Underbar SHALL NOT ask for the file. Restoring SHALL NOT need the previewed display. When that display is gone, any other change SHALL be reported as not made.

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
- **THEN** the selection is reported as not made and changes nothing, and the default restores the order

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
