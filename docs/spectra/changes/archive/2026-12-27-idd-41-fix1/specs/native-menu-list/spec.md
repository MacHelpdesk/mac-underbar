## MODIFIED Requirements

### Requirement: Clicks on the double arrow are left to macOS

Underbar SHALL NOT take a click on the double arrow away from macOS: it SHALL create no event tap, with or without a modifier key held. Every text of the app that mentions the double arrow SHALL describe the plain click and SHALL NOT ask for the Option key.

#### Scenario: a plain click on the arrow

- **WHEN** the user clicks the double arrow without a modifier key
- **THEN** macOS expands the collapsed items that fit to the left, the ones assigned to the bottom row included

##### Example: no event tap in the sources

- **GIVEN** the Swift files of the app target
- **WHEN** they are searched for `tapCreate`
- **THEN** no file contains it

##### Example: no text asks for the Option key

- **GIVEN** the Swift files of the app target
- **WHEN** the lines that contain `雙箭頭` are read
- **THEN** there is at least one, and none contains `Option`
