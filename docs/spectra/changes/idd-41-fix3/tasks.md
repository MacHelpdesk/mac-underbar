## 1. Fixes

- [x] 1.1 Requirement "Apps whose icons may not fit are found": the icons of macOS and damaged entries; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.2 [after: 1.1] Requirement "The order file is read only after it was selected": the messages; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.3 [after: 1.2] Requirement "The arrangement window names the apps": the text for the file; verification: a test for the example in Tests/UnderbarTests/UnlistedAppsTests.swift.

## 2. Checks

- [x] 2.1 [after: 1.3] All tests pass, and the result is right on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the found apps are compared with the list after their entries were moved into it.
