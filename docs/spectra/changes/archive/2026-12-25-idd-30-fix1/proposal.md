## Problem

The first version of the fix for MacHelpdesk/mac-underbar#30 stops the installation when the new version contains a read-only item, even when the item carries no download mark. The installer of 0.5.0 installs such a version. No released version contains a read-only item.

The specification also says that macOS always runs a marked app from a temporary place, which is more than was shown.

## Root Cause

For an item that cannot be changed, macOS answers a request to remove an attribute with a missing permission, even when the attribute is not there. The installer took every answer other than "no such attribute" as a mark that it could not remove.

## Proposed Solution

- When the removal fails, the installer asks whether the item carries the mark. Only the answer that it does not lets the installation go on.
- The specification says that macOS can run a marked app from a temporary place.
- The README says what the test on a real Mac did not cover, and that the check before a release needs an older installed version.

## Non-Goals

- A staging folder that stays behind when the new version contains a marked read-only folder. No released version contains a read-only folder.

## Success Criteria

- The new test fails before the change and passes after it, and the test of a marked read-only file still passes.
- `spectra validate idd-30-fix1` and all tests pass.

## Impact

- Affected specs: installer
- Affected code:
  - Modified: Sources/UnderbarInstaller/Installation.swift, Tests/UnderbarInstallerTests/InstallationTests.swift, README.md
  - New: none
  - Removed: none
