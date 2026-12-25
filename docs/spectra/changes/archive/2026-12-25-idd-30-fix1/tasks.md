## 1. Test first

- [x] 1.1 Requirement "The installed copy carries no download mark": the test for `a read-only file without the mark` installs a version with a read-only file; verification: it fails on the unchanged installer with the error about writing, and carries its spectra-scenario marker.

## 2. Implementation

- [x] 2.1 [after: 1.1] When a removal fails, the installer goes on only when the item carries no mark; verification: the test of 1.1 and the test for `a file that cannot be changed` pass.
- [x] 2.2 [after: 2.1] The README says that the installer itself carried no mark in the test on a real Mac, and that the check before a release needs an older installed version; verification: `scripts/check-privacy.sh` passes, and a content review.

## 3. Checks

- [x] 3.1 [after: 2.1, 2.2] All tests pass and the app and its installer build; verification: `swift test --parallel`, `scripts/build-app.sh` and `scripts/build-installer.sh` exit 0.
