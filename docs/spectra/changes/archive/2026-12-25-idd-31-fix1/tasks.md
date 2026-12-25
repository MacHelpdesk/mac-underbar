## 1. Test first

- [x] 1.1 Requirement "The installer names an open panel as the reason": the test for `the message about an open panel` also asks for the advice to quit Underbar; verification: it fails on the unchanged message.

## 2. Implementation

- [x] 2.1 [after: 1.1] The message says to close the panel, to quit Underbar and to install again; verification: the test of 1.1 passes, and a content review.

## 3. Checks

- [x] 3.1 [after: 2.1] All tests pass; verification: `swift test --parallel` exits 0.
