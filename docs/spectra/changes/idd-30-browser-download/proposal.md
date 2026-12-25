## Problem

A copy of the installer that was downloaded with a browser cannot install or update Underbar (MacHelpdesk/mac-underbar#30). It reports that the new version could not be started and puts the old version back.

## Root Cause

A browser marks what it downloads with the attribute `com.apple.quarantine`, and unpacking the archive marks every item in it. The installer copies the app with its attributes, so the copy in the Applications folder is marked too. macOS runs a marked app from a temporary read-only place. The installer takes an app that runs from there for a copy started from the download, ends it, and then finds no app running from the installed place.

The release checks did not see it, because they used files built on the same Mac or downloaded with a command that adds no mark.

## Proposed Solution

- After the copy has passed the signature check, the installer removes `com.apple.quarantine` from every item of the copy, before the old version is asked to quit. The check asks for a Developer ID signature of the same team as the installer.
- The downloaded files keep their mark, and other attributes are left alone.
- When a mark cannot be removed, the installer stops and the old version stays as it was.
- The release steps in the README include one installation with a marked installer.

## Non-Goals

- An installed app of the same version that carries the mark itself is still only started, not replaced.
- The text about an app that does not quit is MacHelpdesk/mac-underbar#31.

## Success Criteria

- The new tests fail before the change, with real attributes on real files, and pass after it.
- `spectra validate idd-30-browser-download` and all tests pass.

## Impact

- Affected specs: installer (new)
- Affected code:
  - Modified: Sources/UnderbarInstaller/Installation.swift, Tests/UnderbarInstallerTests/InstallationTests.swift, Resources/Info.plist, README.md, CHANGELOG.md
  - New: none
  - Removed: none
