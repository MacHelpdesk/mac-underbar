# unlisted-icons Specification

## Purpose

macOS 27 lists the icons of the menu bar for other apps only as far as they fit. The icons with the largest numbers in the order file of macOS are at the left end, and they are dropped first. This capability covers how Underbar finds the apps whose icons were dropped, and how it tells the user.

## Requirements

### Requirement: Apps whose icons may not fit are found

An app SHALL be found when it is running, none of its icons is in the inventory, and the order table has an entry of it whose number is not smaller than the number of the leftmost listed icon. An entry belongs to an app when its name is the bundle ID or the name of the executable of the app. Each app SHALL be found once, in the order of these numbers.

The number of the leftmost listed icon SHALL be the largest number that a collapsed icon of the previewed display has for certain: the number of its entry when the entry is known, and otherwise the smallest number among the entries of its app. When no collapsed icon has a number for certain, the result SHALL be unknown. When nothing is collapsed, everything fits, and no app SHALL be found.

#### Scenario: the list is full

- **WHEN** macOS collapses icons and does not list all of them
- **THEN** the running apps that have an entry at the left end and no listed icon are found

##### Example: entries at the left end

- **GIVEN** the collapsed icons A(100) B(200), and the entries C(150) D(200) E(250) F(300) of apps without a listed icon, of which C, D and E are running
- **WHEN** the apps are looked for
- **THEN** D and E are found, in this order

##### Example: several entries of one app

- **GIVEN** the collapsed icon A(100), and two entries C(150) C(250) of a running app without a listed icon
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

##### Example: a listed icon without a known entry

- **GIVEN** the collapsed icons A(100) and B, whose app has the entries 300 and 400 that both fit, and the entry C(200) of a running app without a listed icon
- **WHEN** the apps are looked for
- **THEN** no app is found, because the number of B is at least 300

##### Example: nothing is certain

- **GIVEN** one collapsed icon whose app has no entry, and the entry C(200) of a running app without a listed icon
- **WHEN** the apps are looked for
- **THEN** the result is unknown

##### Example: nothing is collapsed

- **GIVEN** the top row T(10) without a collapsed icon, and the entry C(200) of a running app
- **WHEN** the apps are looked for
- **THEN** no app is found

---
### Requirement: The order file is read only after it was selected

Underbar SHALL read the order table for this only when the user selected the order file before, and SHALL NOT write it. Without that selection the result SHALL be that the file is needed. When nothing is collapsed, the file SHALL be neither read nor needed. When the table cannot be read, the result SHALL be unknown.

#### Scenario: the arrangement window reads the icons

- **WHEN** the arrangement window has read the menu bar
- **THEN** the order table is read only with the permission of the user

##### Example: the file was not selected

- **GIVEN** a collapsed icon and no selected file
- **WHEN** the apps are looked for
- **THEN** the result is that the file is needed, and the table was not read

##### Example: nothing to look for

- **GIVEN** no collapsed icon and no selected file
- **WHEN** the apps are looked for
- **THEN** no app is found, and the table was not read

##### Example: the table cannot be read

- **GIVEN** a collapsed icon, a selected file, and a table that cannot be read
- **WHEN** the apps are looked for
- **THEN** the result is unknown

---
### Requirement: The arrangement window names the apps

The arrangement window SHALL show the icon and the name of each app that was found, say that its icons may not fit and that Underbar cannot open them, and say that ending an app with an icon that is not needed makes room. When the file is needed, it SHALL offer to select it and SHALL NOT say whether icons are missing. When the result is unknown, it SHALL say that it cannot tell. When no app was found, it SHALL show nothing for this.

No executable check: the row is a view, and the three results that it shows are covered by the other requirements.

#### Scenario: apps were found

- **WHEN** apps were found and the arrangement window is open
- **THEN** the window names them and explains why they are missing
