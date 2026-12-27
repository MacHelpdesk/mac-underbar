## 1. The order

- [x] 1.1 Requirements "Assigned icons are ordered behind the icons that are not assigned" and "An icon is changed only when its entry is certain": the function that matches icons with entries and computes the new numbers, written after its tests; verification: a test for each of their seven examples in Tests/UnderbarTests/MenuOrderTests.swift fails first and passes after, each with its spectra-scenario marker.
- [x] 1.2 The inventory keeps the width and the place of each icon on the previewed display, and marks icons that are listed only on another display; verification: a test in Tests/UnderbarTests/MenuInventoryTests.swift.

## 2. The table

- [x] 2.1 Requirement "The previous order can be restored": reading, writing, storing and restoring the numbers; verification: a test for each of its three examples in Tests/UnderbarTests/MenuOrderStoreTests.swift, and one that writes a scratch preferences file through CFPreferences.

## 3. Applying

- [x] 3.1 [after: 1.1, 2.1] Requirement "The result is read from the menu bar": restore, read, compute, write, read again; verification: a test for each of its five examples in Tests/UnderbarTests/TopRowMoverTests.swift.
- [x] 3.2 [after: 1.2, 3.1] 「排列圖示」 has the switch for the top row, explains the file once and lets the user select it, and shows the outcome; verification: the tests of the editor model, an offscreen picture of the window, and applying and restoring the real menu bar of macOS 27.4 with the code of the app, run from a terminal. Selecting the file in the open panel and the buttons of the window were not operated; the README says so.
- [x] 3.3 [after: 3.2] The README, the change log and the version describe the new behaviour, with what was tested and what was not; verification: a content review, and the version check of the repository.

## 4. Checks

- [x] 4.1 [after: 3.3] All tests pass; verification: `swift test` exits 0.
