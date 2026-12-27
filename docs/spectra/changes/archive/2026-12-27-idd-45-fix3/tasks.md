## 1. Fixes

- [x] 1.1 Requirement "A restored order is confirmed": one reading for every check; verification: a test for each example in Tests/UnderbarTests/TopRowMoverTests.swift.

## 2. Checks

- [x] 2.1 [after: 1.1] All tests pass, and restoring, applying and applying again are confirmed on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the real icons are compared with the table after each step.
