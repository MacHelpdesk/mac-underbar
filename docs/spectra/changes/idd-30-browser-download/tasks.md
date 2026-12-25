## 1. Tests first

- [x] 1.1 Requirement "The installed copy carries no download mark": tests for `a marked download is installed without the mark`, `a first installation from a marked download`, `the mark stays until the signature is checked` and `a file that cannot be changed` put real `com.apple.quarantine` attributes on the files of the test installer; verification: the first, the second and the fourth fail on the unchanged installer, the third passes before and after, and all four carry their spectra-scenario markers.

## 2. Implementation

- [x] 2.1 [after: 1.1] The installer removes the mark from every item of the checked copy before the old version is asked to quit, and stops when it cannot; verification: the tests of 1.1 pass and `swift build` reports no warning.
- [x] 2.2 [after: 2.1] Version 0.5.1, the change log and the README describe the fix, and the release steps in the README include an installation with a marked installer; verification: `scripts/check-version-bump.sh origin/main`, `scripts/check-privacy.sh` and `plutil -lint Resources/Info.plist` pass, and a content review.

## 3. Checks

- [x] 3.1 [after: 2.1, 2.2] All tests pass and the app and its installer build; verification: `swift test`, `scripts/build-app.sh` and `scripts/build-installer.sh` exit 0.
