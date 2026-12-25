## MODIFIED Requirements

### Requirement: The installer names an open panel as the reason

macOS does not end Underbar while a modal sheet such as 「排列圖示」 is open. When Underbar has not quit six seconds after it was asked to, the installer SHALL stop and leave the installed version as it was. Its message SHALL say to close 「排列圖示」 or another open panel, to quit Underbar, and to install again.

#### Scenario: a panel of the old version is open

- **WHEN** the installer asks the old version to quit while a panel is open
- **THEN** the old version keeps running, nothing is replaced, and the message names the panel

##### Example: the message about an open panel

- **GIVEN** build 5 is installed and does not quit
- **WHEN** the installer runs
- **THEN** build 5 is still installed, and the message contains `「排列圖示」`, `關閉面板`, `結束 Underbar` and `重新安裝`
