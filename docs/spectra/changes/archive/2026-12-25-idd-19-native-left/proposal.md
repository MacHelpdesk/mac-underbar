## Why

macOS 27 expands the collapsed menu bar items to the left when its double arrow is clicked. Since 0.4.0 Underbar takes that click away from macOS and lists only the items that are not in its bottom row (MacHelpdesk/mac-underbar#19). In the default mode that list is always empty, so a click shows one line of text and nothing else.

## What Changes

- **BREAKING**: a plain click on the double arrow goes to macOS again and expands every collapsed item, the ones in the bottom row included. Underbar no longer creates an event tap. Option with a click does the same as a plain click.
- The panel that listed the remaining items is removed. Underbar's panel shows the bottom row or one line of text.
- Underbar closes the native list after use, however long the mouse button was held. Measured on macOS 27.4: the list expands 60 to 95 ms after the button is released. The old check read the menu bar once, 130 ms after the press, so a click held for 460 ms was missed and the list stayed open. macOS itself does not expand the list when the button is held for a second or longer.
- The texts of the app, the README and the screenshot of the settings window name the plain click.
- Version 0.5.0.

## Non-Goals

- Expanding the native list for the user after an item could not be opened. Underbar keeps the one-line message; MacHelpdesk/mac-underbar#20 covers the unused code for it.
- Keeping the interception and pressing the arrow through accessibility. It adds an event tap and its timing for the result macOS gives on its own.
- The grouping of items, the saved arrangement, spacing and hover delay.
- Publishing the release.

## Capabilities

### New Capabilities

- `native-menu-list`: what Underbar does, and leaves to macOS, when the double arrow of the menu bar is clicked.

### Modified Capabilities

(none)

## Impact

- Affected specs: native-menu-list (new)
- Affected code:
  - New: none
  - Modified: Sources/Underbar/BarController.swift, Sources/Underbar/Layout.swift, Sources/Underbar/RowPanel.swift, Sources/Underbar/MenuAccess.swift, Sources/Underbar/Underbar.swift, Sources/Underbar/Welcome.swift, Sources/Underbar/ArrangementEditor.swift, Tests/UnderbarTests/ExclusiveRowsTests.swift, Tests/UnderbarTests/LayoutTests.swift, Resources/Info.plist, README.md, CHANGELOG.md, docs/underbar.png
  - Removed: Sources/Underbar/IndicatorClick.swift
