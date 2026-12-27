## MODIFIED Requirements

### Requirement: A restored order is confirmed

After the previous order was written, Underbar SHALL read the menu bar again until the icons of apps have the order of the table, for at least 2 seconds, also when the order is restored before a new selection is applied. Only when every icon is in its place SHALL the restore count as done. The icons that the menu bar has now SHALL be compared with the table as it is now. Icons without a certain entry cannot be compared, and the icons of one app are not told apart. As long as a change that was written is not confirmed, applying again in the same window SHALL compare again, also after a restore that wrote only a part, and SHALL compute new numbers only after the icons agree with the table. A restore SHALL NOT wait for this, because it needs only the table, so the user can always go back. It SHALL still count the icons that kept their place, and the assigned icons that were listed before the change SHALL be listed and collapsed in the same reading of the menu bar in which the order agrees before it counts as done. Icons with equal numbers agree in either order.

When icons are out of place, the window SHALL stay open and say how many. When the menu bar could not be read, it SHALL say that the result could not be confirmed. When icons kept their place and are not in the new selection, it SHALL stay open and say how many, also after a new selection was applied. While the window stays open after a change that was written, it SHALL show the places that the menu bar has now, when it can be read.

#### Scenario: a restored order is confirmed

- **WHEN** the default is applied after a selection
- **THEN** the window closes only when every icon is in the place that the table gives it

##### Example: every icon is in its place

- **GIVEN** a selection with A, B and E that was applied, after which D was moved by hand and macOS numbered the icons again
- **WHEN** the default is applied, and applied again
- **THEN** the other icons have the order from before the selection, the outcome is that the order was restored, and then that nothing is left to do

##### Example: an icon that was moved afterwards

- **GIVEN** a selection with A, B and E that was applied, after which A was moved by hand to the right end
- **WHEN** the default is applied
- **THEN** the outcome is that one keeps its place, the window says so, and 「套用」 is not available

##### Example: macOS does not follow the restored order

- **GIVEN** a menu bar that keeps the order C D F E A B, or that cannot be read, after the order A B C D E F was restored
- **WHEN** the default is applied, applied again, and then a selection is applied
- **THEN** the outcome of the default is both times that three icons are out of place, or that it is not confirmed, the selection writes nothing, and only after the menu bar follows nothing is left to do

##### Example: kept icons are reported once the order is confirmed

- **GIVEN** an icon that keeps its place, and a menu bar that cannot be read when the default is applied
- **WHEN** the default is applied again and the menu bar can be read
- **THEN** the outcome is that one keeps its place

##### Example: kept icons are reported with a new selection

- **GIVEN** a selection with A, B and E that was applied, after which A was moved by hand to the right end
- **WHEN** a selection with B and E is applied
- **THEN** B is collapsed, and the outcome is that one keeps its place

##### Example: a selection leaves another icon behind

- **GIVEN** a selection with A, B and E that was applied, after which macOS numbered the icons again
- **WHEN** a selection with B and E is applied
- **THEN** A is to the right of C again, and the outcome is that all were moved

##### Example: an assigned icon disappears while it is confirmed

- **GIVEN** a selection that was applied and not confirmed, and an assigned icon that only the first reading still lists
- **WHEN** the selection is applied again
- **THEN** the outcome is that this icon is not listed

##### Example: a restore that wrote only a part

- **GIVEN** a restore of which the table took only one number
- **WHEN** the default is applied again and the table takes the rest
- **THEN** the outcome is that the order was restored, after the icons were compared
