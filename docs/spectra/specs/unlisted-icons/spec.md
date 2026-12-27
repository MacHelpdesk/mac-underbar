# unlisted-icons Specification

## Purpose

macOS 27 lists the icons of the menu bar for other apps only as far as they fit. The icons with the largest numbers in the order file of macOS are at the left end, and they are dropped first. This capability covers how Underbar finds the apps whose icons were dropped, and how it tells the user.

## Requirements

### Requirement: Apps whose icons may not fit are found

An app SHALL be found when it is running, none of its icons is in the inventory, and the order table has an entry of it whose number is not smaller than the number at the left end of the list. Running copies with the same bundle ID are one app, and each app SHALL be found once, in the order of the smallest of these numbers.

An entry belongs to an app when its name is the bundle ID of the app. It also belongs to it when its name is the name of the executable of the app and no other running app has this name as its bundle ID or executable. An entry without a name belongs to no app, and SHALL change nothing.

The number at the left end SHALL be the largest of these: for each running app with a collapsed icon on the previewed display, the n-th smallest number among its entries, where n is the number of its icons that this display lists. Whichever entries these icons have, one of them has at least this number. An app with fewer entries than listed icons gives no number, and neither do the icons of macOS itself. When no app gives a number, the result SHALL be unknown. When nothing is collapsed, everything fits, and no app SHALL be found.

#### Scenario: the list is full

- **WHEN** macOS collapses icons and does not list all of them
- **THEN** the running apps that have an entry at the left end and no listed icon are found

##### Example: entries at the left end

- **GIVEN** the collapsed icons A(100) B(200), and the entries C(150) D(200) E(250) F(300) of apps without a listed icon, of which C, D and E are running
- **WHEN** the apps are looked for
- **THEN** D and E are found, in this order

##### Example: several entries of one app

- **GIVEN** the collapsed icon A(100), two entries C(150) C(250) of a running app without a listed icon, and two running copies of it
- **WHEN** the apps are looked for
- **THEN** C is found once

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

##### Example: nothing is certain

- **GIVEN** a collapsed icon of macOS itself, a collapsed icon whose app has no entry, and the entry C(200) of a running app without a listed icon
- **WHEN** the apps are looked for
- **THEN** the result is unknown

##### Example: nothing is collapsed

- **GIVEN** the top row T(10) without a collapsed icon, and the entry C(200) of a running app
- **WHEN** the apps are looked for
- **THEN** no app is found

---
### Requirement: The order file is read only after it was selected

Underbar SHALL read the order table for this only with the selection of the user, and SHALL NOT write it. Without a selection, or when macOS does not accept the stored one, the result SHALL be that the file is needed. When nothing is collapsed, the file SHALL be neither read nor needed. When the table cannot be read, the result SHALL be unknown. The running apps SHALL be read only after the table was read.

The selection is the same one that adjusting the top row uses, and it is stored for both. The panel in which the file is selected SHALL say so. After the selection the icons SHALL be read again. When that fails, the window SHALL show why. When it succeeds and the file is still needed, the window SHALL say that macOS did not open the file. Otherwise, when the selection was not stored, it SHALL say that the file has to be selected again after the next start.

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

##### Example: the table cannot be read

- **GIVEN** a collapsed icon, a selected file, and a table that cannot be read
- **WHEN** the apps are looked for
- **THEN** the result is unknown, and the running apps were not read

#### Scenario: the file is selected

- **WHEN** the user selected the order file in this window
- **THEN** the window says what happened, unless the apps can be named and the selection was stored

##### Example: messages after the selection

- **GIVEN** these results after the selection
- **WHEN** the message is chosen
- **THEN** it is the one in the table

| icons read again | result | selection stored | message |
| ---------------- | ------ | ---------------- | ------- |
| no | the file is needed | yes | the reason of the failed reading stays |
| yes | the file is needed | yes | macOS did not open the file |
| yes | no app found | no | select it again after the next start |
| yes | no app found | yes | none |

---
### Requirement: The arrangement window names the apps

When apps were found, the arrangement window SHALL say how many apps may have icons that do not fit, and SHALL have a button that opens an explanation. The explanation SHALL list each of these apps with its icon and name, say that macOS does not list icons that do not fit and that Underbar cannot use them, and say that ending an app with an icon that is not needed makes room. When the file is needed, the window SHALL offer to select it and SHALL NOT say that icons are missing. When the result is unknown, it SHALL say that it cannot tell. When no app was found, it SHALL show nothing for this.

#### Scenario: the window shows the result

- **WHEN** the arrangement window has looked for the apps
- **THEN** it shows the text for the result

##### Example: the text of each result

- **GIVEN** the results two apps, no app, the file is needed, and unknown
- **WHEN** the window is shown
- **THEN** the first text has the number 2, the second result has no text, and only the third one has the button that selects the file
