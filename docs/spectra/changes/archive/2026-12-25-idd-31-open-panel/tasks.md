## 1. Test first

- [x] 1.1 Requirement "The installer names an open panel as the reason": the test for `the message about an open panel` runs an installation whose old version does not quit; verification: it fails on the unchanged message and carries its spectra-scenario marker.

## 2. Implementation

- [x] 2.1 [after: 1.1] The message, the README and the change log say to close the panel and to install again; verification: the test of 1.1 passes, and a content review.

## 3. Checks

- [x] 3.1 [after: 2.1] All tests pass; verification: `swift test` exits 0.
