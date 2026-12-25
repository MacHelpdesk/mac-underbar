## Problem

The specification of the installer says that an item without the download mark never stops an installation, even when it is read-only. When the app folder itself is read-only, the installation stops later, when the folder is moved into place. The installer of 0.5.0 does the same, and no released version has such a folder.

## Root Cause

The sentence speaks of the whole installation, although only the removal of the mark was meant and tested.

## Proposed Solution

The sentence speaks only of the removal, and only of items that can be read. The README and the change log no longer present planned tests and inferences as facts, and the check before a release says when to stop.

## Non-Goals

No change of the program.

## Success Criteria

- `spectra validate idd-30-fix2` passes, and the test of the read-only file still carries its marker and passes.

## Impact

- Affected specs: installer
- Affected code:
  - Modified: README.md, CHANGELOG.md
  - New: none
  - Removed: none
