## 1. The order

- [x] 1.1 Requirements "Assigned icons are ordered behind the icons that are not assigned" and "An icon is changed only when its entry is certain": ranges for uncertain entries, icons of one app, numbers that do not fit; verification: a test for each new example in Tests/UnderbarTests/MenuOrderTests.swift, and the random menu bars compared with the complete order.

## 2. The table

- [x] 2.1 Requirement "The previous order can be restored": the record is kept until it is not needed, the table is compared before the write; verification: a test for each new example in Tests/UnderbarTests/MenuOrderStoreTests.swift and Tests/UnderbarTests/TopRowMoverTests.swift.

## 3. Applying

- [x] 3.1 [after: 1.1, 2.1] Requirement "The result is read from the menu bar": the outcomes, applying again, the selected file; verification: a test for each new example in Tests/UnderbarTests/TopRowMoverTests.swift, and applying and restoring the real menu bar of macOS 27.4 from a terminal with the code of the app.
- [x] 3.2 [after: 3.1] The README and the change log describe the behaviour; verification: a content review.

## 4. Checks

- [x] 4.1 [after: 3.2] All tests pass; verification: `swift test` exits 0.
