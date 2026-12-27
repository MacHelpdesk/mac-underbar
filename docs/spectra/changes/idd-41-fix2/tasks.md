## 1. Fixes

- [x] 1.1 Requirement "Apps whose icons may not fit are found": copies, programs without a bundle ID, the icons of macOS; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.2 [after: 1.1] Requirement "The order file is read only after it was selected": the saved file, a running reading, the messages; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.3 [after: 1.2] Requirement "The arrangement window names the apps": the content of the row; verification: a test for the example in Tests/UnderbarTests/UnlistedAppsTests.swift, and the window drawn in its states.
- [x] 1.4 [after: 1.3] README, CHANGELOG and the version, which the checks of the repository require for a change of the app; verification: scripts/check-version-bump.sh exits 0.

## 2. Checks

- [x] 2.1 [after: 1.4] All tests pass, and the result is right on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the found apps are compared with the list after their entries were moved into it.
