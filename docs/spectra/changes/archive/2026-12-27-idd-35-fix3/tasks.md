## 1. The record

- [x] 1.1 Requirement "The previous order can be restored": one rule settles the stored numbers after each write and each restore; verification: a test for the new example in Tests/UnderbarTests/MenuOrderStoreTests.swift.

## 2. Applying

- [x] 2.1 [after: 1.1] Requirement "The result is read from the menu bar": icons that are not listed, no collapsed icon, the display that is gone; verification: a test for each new example in Tests/UnderbarTests/TopRowMoverTests.swift, and applying and restoring the real menu bar of macOS 27.4 twice from a terminal with the code of the app.
- [x] 2.2 [after: 2.1] The README describes the rule for the stored numbers; verification: a content review.

## 3. Checks

- [x] 3.1 [after: 2.2] All tests pass; verification: `swift test` exits 0.
