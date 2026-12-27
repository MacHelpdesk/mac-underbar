# unlisted-icons Specification

## Purpose

macOS 27 lists the icons of the menu bar for other apps only as far as they fit. The icons with the largest numbers in the order file of macOS are at the left end, and they are dropped first. This capability covers how Underbar finds the apps whose icons were dropped, and how it tells the user.

## Requirements

### Requirement: Apps whose icons may not fit are found

An app SHALL be found when it is running, none of its icons is in the inventory, and the order table has an entry of it whose number is not smaller than the number at the left end of the list. Each app SHALL be found once, in the order of the smallest of these numbers.

All running copies with the same bundle ID are one app: their icons and the names of their executables count together. Each running program without a bundle ID is an app of its own. `com.apple.MenuBarAgent`, which owns the icons of macOS itself, is not an app here, so its icons and entries change nothing, also when they are the only collapsed icons.

An entry belongs to an app when its name is the bundle ID of the app. It also belongs to it when its name is the name of an executable of the app and no other app has this name as its bundle ID or executable. An entry without a name, or with a value that is not a finite number, belongs to no app, and SHALL change nothing.

The number at the left end SHALL be the largest of these: for each app with a collapsed icon on the previewed display, the n-th smallest number among its entries, where n is the number of its icons that this display lists. Whichever entries these icons have, one of them has at least this number. An app with fewer entries than listed icons gives no number. When no app gives a number, the result SHALL be unknown. When no icon of an app is collapsed, everything fits, and no app SHALL be found.

#### Scenario: the list is full

- **WHEN** macOS collapses icons and does not list all of them
- **THEN** the running apps that have an entry at the left end and no listed icon are found

##### Example: entries at the left end

- **GIVEN** the collapsed icons A(100) B(200), and the entries C(150) D(200) E(250) F(300) of apps without a listed icon, of which C, D and E are running
- **WHEN** the apps are looked for
- **THEN** D and E are found, in this order

##### Example: running copies of one app

- **GIVEN** a copy of A with the executable `a-old` and a collapsed icon, a copy of A with the executable `a-new` and no icon, two copies of C with the executables `c-old` and `c-new` and no listed icon, the running app D without a listed icon, and the entries `a-new`(100) `c-new`(150) C(250) D(90)
- **WHEN** the apps are looked for
- **THEN** only C is found, once

##### Example: an app with a listed icon

- **GIVEN** the top row T(10), the collapsed icon A(100), an icon X that only another display lists, and further entries T(150) A(160) X(170)
- **WHEN** the apps are looked for
- **THEN** no app is found

##### Example: the name of the executable

- **GIVEN** the collapsed icon A(100), and the entry `tool`(150) of a running app with the bundle ID `org.example.tool-app` and the executable `tool`
- **WHEN** the apps are looked for
- **THEN** that app is found

##### Example: two apps with the same executable name

- **GIVEN** the collapsed icon A(100), the running apps A, B and C with the executable `helper`, and the entries B(200) and `helper`(300)
- **WHEN** the apps are looked for
- **THEN** only B is found

##### Example: programs without a bundle ID

- **GIVEN** the collapsed icon A(100), two running programs without a bundle ID with the executable `helper`, one with the executable `tool`, and the entries `helper`(200) and `tool`(300)
- **WHEN** the apps are looked for
- **THEN** only the program `tool` is found

##### Example: a listed icon without a known entry

- **GIVEN** the collapsed icon A(100), the collapsed icon B with the entries 300 and 400 and the entry `b-tool`(250) under the name of its executable, and the entries C(200) and D(270) of running apps without a listed icon
- **WHEN** the apps are looked for
- **THEN** only D is found, because the number of B is at least 250

##### Example: two listed icons of one app

- **GIVEN** one icon of A in the top row and one collapsed, the entries A(50) A(100) A(300), and the entries B(80) and C(120) of running apps without a listed icon
- **WHEN** the apps are looked for
- **THEN** only C is found

##### Example: damaged entries

- **GIVEN** the collapsed icon A(100), the entry C(150) of a running app without a listed icon, and the keys `status::Item-0`, `status:`, `status::`, `::` and an empty key, each with the number 500
- **WHEN** the apps are looked for
- **THEN** only C is found

##### Example: the icons of macOS

- **GIVEN** a collapsed icon of `com.apple.MenuBarAgent`, which has the entry 300, the collapsed icon A(100), and the entry C(200) of a running app without a listed icon
- **WHEN** the apps are looked for
- **THEN** only C is found

##### Example: nothing is certain

- **GIVEN** a collapsed icon whose app has no entry, and the entry C(200) of a running app without a listed icon
- **WHEN** the apps are looked for
- **THEN** the result is unknown

##### Example: nothing is collapsed

- **GIVEN** the top row T(10) without a collapsed icon, and the entry C(200) of a running app
- **WHEN** the apps are looked for
- **THEN** no app is found

---
### Requirement: The order file is read only after it was selected

Underbar SHALL read the order file for this only with the selection of the user. It SHALL read the file that is on the disk, and SHALL NOT write it or send changes to the system that keeps it. Without a selection, or when macOS does not accept the stored one, the result SHALL be that the file is needed. When no icon of an app is collapsed, the file SHALL be neither read nor needed. The file can be selected while the icons are read. When the file cannot be read, the result SHALL be unknown. The running apps SHALL be read only after the file was read.

The selection is the same one that adjusting the top row uses, and it is stored for both. The panel in which the file is selected SHALL say so. When another file is selected, the window SHALL say that it is not the order file. After the right file was selected, the icons SHALL be read again, as with the button 「重新讀取」, which also clears the current selection of icons. When a reading is already running, Underbar SHALL wait until it has ended and then read again. When the reading fails, its reason SHALL stay in the window. A message of a successful reading SHALL stay as well, in front of the following ones. When the reading succeeds and the file is still needed, the window SHALL say that macOS did not open the file, and to start Underbar again. Otherwise, when the selection was not stored, it SHALL say that the file has to be selected again after the next start.

#### Scenario: the arrangement window reads the icons

- **WHEN** the arrangement window has read the menu bar
- **THEN** the order table is read only with the permission of the user

##### Example: the file was not selected

- **GIVEN** a collapsed icon and no usable selection
- **WHEN** the apps are looked for
- **THEN** the result is that the file is needed, and neither the table nor the running apps were read

##### Example: nothing to look for

- **GIVEN** no collapsed icon and no selected file
- **WHEN** the apps are looked for
- **THEN** no app is found, and neither the table nor the running apps were read

##### Example: only icons of macOS are collapsed

- **GIVEN** a collapsed icon of `com.apple.MenuBarAgent`, an icon of an app in the top row, and the file selected or not
- **WHEN** the apps are looked for
- **THEN** no app is found, and neither the table nor the running apps were read

##### Example: the table cannot be read

- **GIVEN** a collapsed icon, a selected file, and a table that cannot be read
- **WHEN** the apps are looked for
- **THEN** the result is unknown, and the running apps were not read

##### Example: the saved file

- **GIVEN** an order file with the entry A(100), an entry of B and an entry without a name whose values are texts
- **WHEN** the file is read for this, and read again after its content was damaged
- **THEN** the first result is only A(100) and the bytes of the file are the same as before, and the second result is that it cannot be read

#### Scenario: the file is selected

- **WHEN** the user selected the order file in this window
- **THEN** the window says what happened, unless the apps can be named and the selection was stored

##### Example: messages after the selection

- **GIVEN** an earlier message in the window, and these results of the selection
- **WHEN** the selection has ended
- **THEN** the window has the message in the table

| selection | icons read again | result | message |
| --------- | ---------------- | ------ | ------- |
| cancelled | not read | the file is needed | the earlier message |
| another file | not read | the file is needed | it is not the order file |
| stored | failed | the file is needed | the reason of the failed reading |
| stored | yes | the file is needed | macOS did not open the file, start Underbar again |
| not stored | yes | no app found | select it again after the next start |
| not stored | yes, with a message | no app found | that message, then select it again after the next start |
| stored | yes | no app found | none |

##### Example: a reading is already running

- **GIVEN** a reading of the icons that is still running when the right file was selected
- **WHEN** that reading ends
- **THEN** the icons are read again once, and not before

---
### Requirement: The arrangement window names the apps

The arrangement window SHALL show one row for the result, or none when no app was found. When apps were found, the row SHALL say how many apps may have icons that do not fit, and SHALL have a button that opens an explanation. The explanation SHALL list each of these apps with its icon and name, say that macOS does not list icons that do not fit and that Underbar cannot use them, and say that ending an app with an icon that is not needed makes room, and say that an app whose icon was turned off can be in the list. When the file is needed, the row SHALL have a button that selects it, and SHALL NOT say that icons are missing. When the result is unknown, the row SHALL say that Underbar cannot tell, and SHALL have no button.

#### Scenario: the window shows the result

- **WHEN** the arrangement window has looked for the apps
- **THEN** it shows the row for the result

##### Example: the row for each result

- **GIVEN** the results two apps, no app, the file is needed, and unknown
- **WHEN** the content of the row is made
- **THEN** it is the one in the table

| result | text | button |
| ------ | ---- | ------ |
| two apps | 可能有 2 個 App 的圖示排不下 | opens the explanation with both apps |
| no app | no row | no row |
| the file is needed | 少了圖示？macOS 不會列出排不下的圖示。 | selects the file |
| unknown | 無法確定有沒有排不下的圖示。 | none |
