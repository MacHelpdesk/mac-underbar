## 1. Fixes

- [x] 1.1 Requirement "The previous order can be restored": failed restores and changed tables; verification: a test for each example in Tests/UnderbarTests/MenuOrderStoreTests.swift.
- [x] 1.2 [after: 1.1] Requirement "A restored order is confirmed" and requirement "The result is read from the menu bar": compare on every attempt; verification: a test for each example in Tests/UnderbarTests/TopRowMoverTests.swift.

## 2. Checks

- [x] 2.1 [after: 1.2] All tests pass, and restoring, applying and applying again are confirmed on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the real icons are compared with the table after each step.
