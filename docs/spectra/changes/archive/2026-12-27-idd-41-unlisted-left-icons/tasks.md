## 1. Finding the apps

- [x] 1.1 Requirement "Apps whose icons may not fit are found": a pure function of the list, the order table and the running apps; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.

## 2. The arrangement window

- [x] 2.1 [after: 1.1] Requirement "The order file is read only after it was selected": the lookup and its three results; verification: a test for each example in Tests/UnderbarTests/UnlistedAppsTests.swift.
- [x] 2.2 [after: 2.1] Requirement "The arrangement window names the apps": the row in the window, and the button that selects the file; verification: a content review of the view, and the window of a signed test build on macOS 27.4.
- [x] 2.3 [after: 2.2] README, CHANGELOG and the build number; verification: a content review.

## 3. Checks

- [x] 3.1 [after: 2.3] All tests pass; verification: `swift test` exits 0.
- [x] 3.2 [after: 2.1] The result is right on the real menu bar of macOS 27.4; verification: the found apps are compared with the list after their entries were moved into it, and the order is restored.
