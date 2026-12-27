## 1. Fixes

- [x] 1.1 Requirement "Apps whose icons may not fit are found": app identity, damaged entries, the number at the left end; verification: a test for each example and a test with random tables in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.2 [after: 1.1] Requirement "The order file is read only after it was selected": what is read, and the message after selecting; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 1.3 [after: 1.2] Requirement "The arrangement window names the apps": the texts; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift, and the window drawn in its states.
- [x] 1.4 [after: 1.3] README and the help text; the build number is left to the release; verification: a content review.

## 2. Checks

- [x] 2.1 [after: 1.4] All tests pass, and the result is right on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the found apps are compared with the list after their entries were moved into it.
