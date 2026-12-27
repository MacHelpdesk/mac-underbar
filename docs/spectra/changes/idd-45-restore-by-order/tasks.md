## 1. Restoring

- [x] 1.1 Requirement "The previous order can be restored": restore by order; verification: a test for each example in Tests/UnderbarTests/MenuOrderStoreTests.swift.
- [x] 1.2 [after: 1.1] Requirement "A restored order is confirmed" and requirement "The result is read from the menu bar": compare every icon with the table; verification: a test for each example in Tests/UnderbarTests/TopRowMoverTests.swift.

## 2. Checks

- [x] 2.1 [after: 1.2] All tests pass, and a restore and an apply are confirmed on the real menu bar of macOS 27.4; verification: `swift test` exits 0, and the order of the real icons is compared with the table before and after.
