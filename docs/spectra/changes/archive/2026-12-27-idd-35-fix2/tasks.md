## 1. The order

- [x] 1.1 Requirements "Assigned icons are ordered behind the icons that are not assigned" and "An icon is changed only when its entry is certain": an app moves as a whole or not at all, fixed icons keep their numbers; verification: a test for each new example in Tests/UnderbarTests/MenuOrderTests.swift, and the random menu bars checked with the true entries of every icon of an app.

## 2. The table

- [x] 2.1 Requirement "The previous order can be restored": the record after a write that did not happen, and a record or table that cannot be read; verification: a test for each new example in Tests/UnderbarTests/MenuOrderStoreTests.swift.

## 3. Applying

- [x] 3.1 [after: 1.1, 2.1] Requirement "The result is read from the menu bar": the outcomes and applying again; verification: a test for each new example in Tests/UnderbarTests/TopRowMoverTests.swift, and applying and restoring the real menu bar of macOS 27.4 from a terminal with the code of the app. That a permission could not be stored is tested without the open panel.
- [x] 3.2 [after: 3.1] The README describes the behaviour; verification: a content review.

## 4. Checks

- [x] 4.1 [after: 3.2] All tests pass; verification: `swift test` exits 0.
