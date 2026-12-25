## MODIFIED Requirements

### Requirement: The installed copy carries no download mark

macOS can run an app that carries the attribute `com.apple.quarantine` from a temporary place instead of the place it was installed in. The installer SHALL remove this attribute from every item of the copy it installs. It SHALL do so after the copy has passed the signature check and before it asks the old version to quit. It SHALL NOT remove the attribute from the downloaded files, and SHALL NOT remove any other attribute. When an item carries the attribute and it cannot be removed, the installer SHALL stop, and the installed version SHALL stay as it was. An item that can be read and does not carry the attribute SHALL NOT make this removal fail, even when the item is read-only.

#### Scenario: the installer was downloaded with a browser

- **WHEN** the user opens an installer whose files carry the download mark
- **THEN** the new version is installed without the mark and runs from the installed place

##### Example: a marked download is installed without the mark

- **GIVEN** build 5 is installed, and the app in the installer has build 6 and carries the mark on the bundle, on a folder in it and on a file in that folder, next to another attribute on the file
- **WHEN** the installer runs
- **THEN** no item of the installed app carries the mark when it is started, the other attribute is still there, and the three items in the installer still carry the mark

##### Example: a first installation from a marked download

- **GIVEN** no version is installed, and the app in the installer carries the mark
- **WHEN** the installer runs
- **THEN** no item of the installed app carries the mark when it is started

#### Scenario: the copy does not pass the signature check

- **WHEN** the signature of the copy is checked
- **THEN** the copy still carries the mark, and a copy that fails the check is not installed

##### Example: the mark stays until the signature is checked

- **GIVEN** an app in the installer that carries the mark
- **WHEN** the signature of the copy is checked and the check fails
- **THEN** the copy carried the mark during the check, nothing was started, and the installed version is unchanged

#### Scenario: a mark cannot be removed

- **WHEN** macOS refuses to remove the mark from an item of the copy
- **THEN** the installer stops before it asks the old version to quit

##### Example: a file that cannot be changed

- **GIVEN** build 5 is installed, and a file in the app of the installer carries the mark and is read-only
- **WHEN** the installer runs
- **THEN** it reports that it could not write, the old version was not asked to quit, and build 5 is still installed

#### Scenario: a read-only item carries no mark

- **WHEN** the copy contains a read-only file without the mark
- **THEN** the installation goes on

##### Example: a read-only file without the mark

- **GIVEN** build 5 is installed, and the app in the installer has build 6, carries no mark and contains a read-only file
- **WHEN** the installer runs
- **THEN** build 6 is installed and started, and the file is still read-only
