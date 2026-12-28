# Changelog

All notable changes to KaitUI are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions
follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.5] - 2026-12-28

### Fixed

- NaN numeric options (`MaxRows`, `Lines`, `MaxLength`, `Height`, `Points`, `Decimals`, `UpdateRate`, `SearchAfter`, `RowHeight`, `Step`) now fall back to their defaults instead of disabling caps and sizing, and a string `SearchAfter` is converted like other numeric options instead of crashing the dropdown constructor. `Dropdown:SetOptions` with a non-table warns and keeps the current options instead of corrupting the element. NaN also falls back in `SetCornerRadius`, `SetUIScale` (and the `UIScale` window option), weather density and speed, toast `Duration` and `Progress`, graph `SetRange` ends, and `SetUpdateRate`; `SetSize` with a NaN component is ignored.
- A closed toast ignores `SetTitle` and `SetContent` like it already ignored `SetProgress`, instead of writing to destroyed labels.
- Renaming a Button or a ButtonRow entry updates the name window search finds, like the other elements already did.
- The tab empty prompt returns after the last groupbox or tabbox is destroyed.
- `SelectSubTab` ignores a table that is not one of the tab's own sub tabs instead of erroring and leaving the tab stuck.
- Configs: a one-shot `OnConfigChanged` handler disconnecting itself no longer skips the next handler; `RenameConfig` reports failure when the old file cannot be deleted instead of reporting success with both files left behind; clearing the autoload or the default theme reports failure when the file cannot be removed.
- The demo now shows a Label, a Divider and a ButtonRow, so the Elements tab really has one of every element.

## [1.0.4] - 2026-12-21

### Fixed

- Configs and themes: creating folders no longer throws when a file sits where a folder should be, so `SaveConfig` and `SaveTheme` keep their `ok, err` contract; `ClearWorkspace` also drops pending flag values and lets a fresh autoload run; autoload names are trimmed when written and read, and switching autoload mode with nothing to move no longer wakes a leftover file in the new mode; `ListThemes` survives a failing `listfiles` like `ListConfigs` already did.
- Elements: an Input `Set` with the text the player typed but has not committed yet now reports the change instead of swallowing it; a Log follows new lines at any UI scale and a NaN `MaxEntries` no longer disables its cap; a Progress with a NaN `Default` starts at zero; the table cell picker closes on `AddRow`, `Sort` and `SetSearch` instead of floating over another row, and NaN row positions and `MaxRows` are ignored; a dropdown whose options shrink below `SearchAfter` drops its old search filter, and its marquee stops when Performance Mode is switched on; Section and Divider take `Tooltip`, `Disabled` and `DependsOn` like every other element; dragging a colour picker against a clamped edge no longer re-fires the callback with the same colour; a pinned Badge keeps its tone colour on the island; renaming a status, table, log, image or textarea updates the name window search finds; the order list auto-scroll zones no longer overlap on a one-row list.
- Window and groupboxes: the minimize island counts only its own window's toggles; a destroyed "Minimize UI on Start" toggle no longer blocks creating a new one; the search flash stops tweening after a re-flash or destroy removed it.
- Guards: a keybind rejects EnumItems from other enums and `KeyCode.Unknown`; NaN slider and stepper increments, ranges and bounds fall back instead of poisoning the value.
- The README and `llms.txt` now count twenty-four elements, list every flagged element type, and describe the test runner as it is.

## [1.0.3] - 2026-12-14

### Fixed

- Theme names are validated in `LoadTheme`, `DeleteTheme` and `SetDefaultTheme` like they already were in `SaveTheme`, so a name with path separators can no longer read or delete JSON files outside the themes folder.
- Manager toggles (Auto Load Config, Dim, Transparent, Adaptive Size, Performance Mode) keep their state when the window closes even when the manager lives in a user groupbox, instead of being switched off during unload and clearing the autoload or Performance Mode. `ThemeManager({ Flag = false })` now really leaves the theme out of configs, and the hidden `__Theme` and `__WindowSize` flags are dropped with their window instead of staying registered for the next one.
- Destroy and unload safety: a PlayerPicker disconnects from `Players` once its window is destroyed instead of rebuilding and calling back from a dead window on every join and leave; `Dropdown:SetOpen(true)` on a destroyed, hidden or disabled dropdown does nothing instead of erroring or floating the popup; a Status `Update` that yields no longer renders after the element was destroyed meanwhile; stepper, segmented, slider and table no longer tween after a callback destroyed their own element; input and render dispatch stops when a handler destroys the window; the theme manager colour picker debounce does nothing after the window is gone; teleport attempts remove their connection entry instead of leaving a dead one per attempt.
- The search results no longer reopen a moment after Escape, an outside click or a minimize closed them, when a typed update was still debouncing. A dialog whose `OnCancel` opens another dialog is replaced cleanly instead of orphaning the new one on screen. The floating toggle button is clamped back on screen after a resize or rotation in the default setup, where it was previously skipped.
- `SetSize` no longer throws when `MaxSize` was lowered below `MinSize`, a negative `MaxNotifications` no longer errors inside `Notify`, and wrong-typed nested `Loading` options (`Duration`, `Steps`) are converted or ignored instead of throwing halfway through `CreateWindow`. When parenting into CoreGui is refused, the window now falls back to PlayerGui as documented.
- Configs: a failed autoload (missing or broken file) no longer spends the one shot, so fixing the file and calling `LoadAutoload` again works; `SaveConfig` refreshes an open config manager like load, delete, rename and import already did.
- Elements: `Dropdown:Set` with the value it already holds no longer fires the callback, matching Toggle and ColorPicker; a Segmented pending value is dropped by a manual pick or `Set(nil)` instead of overriding the player later, and configs save the pending value; a keybind hidden by `DependsOn` (the default Hide mode) no longer fires or flips its linked toggle; a Graph with one fixed end keeps that end fixed when the data sits outside it; numeric inputs accept `10kg/s`; table cells format very large whole numbers without overflowing into negative values; a StatusList with an erroring `Update` warns once instead of flooding.
- Web background cache files are keyed by a hash of the whole URL, so cache-busting URLs such as `bg.png?v=2` no longer serve the previous version's cached image. Tooltip and notification fields set to `false` hide instead of rendering empty slots.
- The README now matches the table behaviour: `AddRow`, `UpdateRow` and `RemoveRow` do run `OnChanged`.

## [1.0.2] - 2026-12-07

### Fixed

- Delayed cosmetic tweens no longer error when their element or window is destroyed meanwhile: the toggle knob restore, slider settle and bounce, segmented and stepper stroke restores, order list row restore, table row flash restore, flash stroke restore, hold button release, intro finish and prompt card tweens, toast dismiss collapse, and the minimize island layer fade, hover expansion, settle and ghost dissolve all skip when the target is gone.
- Calling `SetProgress` on a dismissed toast does nothing instead of erroring, so a script that keeps reporting progress after `Close` stays quiet.

## [1.0.1] - 2026-12-05

### Fixed

- Element teardown no longer aborts when a cleanup listener throws: the remaining listeners still disconnect, the flag is removed and the frame is destroyed.
- An invalid `Range` option is now actually ignored, as its warning says, instead of silently applying the half that parsed.
- Theme presets now carry the standard Warning, Success and Error colours, so switching presets also resets tone colours that a previously loaded saved theme changed.
- `Library:LoadFont` no longer builds font faces for weights whose download failed and which are not in the generated font family.
- Lucide icons and the game name are retried after a transient fetch failure instead of staying unavailable for the whole session (icon retries are cooldown limited).
- Destroying a window now dismisses its notifications, so toast handles report closed and their closures are released with the window.
- Delayed callbacks (minimize island, background clearing, dropdown and colour picker popups, server hop results) no longer act on a window or element that has been destroyed meanwhile.
- The tab empty state returns after the last groupbox is destroyed; the permanent Columns holder no longer counts as content.
- A groupbox header drag released off the header no longer eats the next real click, and tabbox `SelectTab` picks the first page with a matching title instead of the last.
- Config: element types missing from the loading order load with the other values instead of before all of them, `ResetConfig` goes through the same ordered, deferred queue as a load, `LoadAutoload` called before an autoload was set no longer spends its one shot, and `RenameConfig` refuses to proceed when the old file cannot be deleted.
- Config manager: creating over an existing config asks first, loading a config by name selects it in the list, and deleting a config no longer clears a different config's selection.
- Themes: a saved theme file with no usable colour is refused instead of reporting success, a theme named in a config is applied even when the config carries no colours, and the default theme name is validated when set and trimmed when read.
- Coloured text tags emit balanced markup: a stray closing tag is dropped and unclosed tags are closed at the end of the string.
- Table: the cell dropdown picker closes when rows are replaced or removed instead of writing the pick into an orphaned row, `AddRow` and `UpdateRow` no longer alias the caller's row table in editable tables, and `AddRow`, `UpdateRow` and `RemoveRow` fire `OnChanged` like the in-cell editors do.
- Status (Bar style): a value with no fraction (a bare number over 1 with no Max, or plain text) empties the bar instead of leaving the previous fill on screen.
- Image: a rejected source no longer becomes the element's value, so `Get` and config saves keep the source actually shown.
- Dropdown: Select all and Clear all no longer fire the callback when nothing changed.
- Slider: hiding or disabling the slider mid-edit cancels the value chip edit instead of committing the half-typed text.
- Input: losing focus without changing the text no longer re-fires the callback.
- Colour picker: setting the colour it already holds no longer re-fires the callback.
- Keybind: setting an invalid key warns, like the constructor does, instead of silently clearing the binding, and setting the key already held no longer re-fires `OnChanged`.
- The open pill's drag threshold now works on slow drags, so releasing a slow drag no longer toggles the window.
- The intro animation no longer overrides a transparent window's lighter shadow, and its percentage connection is released on destroy like the window's other connections.
- The resize grip honours `MaxSize` changes made after creation, like `SetSize` does.
- Home stats: listing both Session and Uptime updates both figures instead of leaving one stuck.

## [1.0.0] - 2026-12-05

Initial public release.

### Added

- Windows, tabs, sub tabs and collapsible groupboxes, with 18 elements and Lucide icons.
- A live theme engine with 28 presets, a player-facing theme manager, saved themes and per-player defaults.
- Configs with flags, autoload and share codes, plus a built-in config manager.
- Eased motion throughout, a Dynamic Island minimize, window-wide search, and adaptive sizing for PC and touch.
- A single-file build (`dist/KaitUI.luau`) loaded directly from GitHub, a full API reference in the README, runnable examples, a headless test suite, and an `llms.txt` for AI assistants.
