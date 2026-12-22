# roblox-drawer-ui

A slide-in settings drawer for Roblox scripts, ported from [userscript-drawer-ui](https://github.com/stevennuggets/userscript-drawer-ui). One file, loaded with `loadstring`.

```lua
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/dist/DrawerUI.lua"))()

local Window = DrawerUI:CreateWindow({ Title = "My menu", Store = DrawerUI.FileStore("my-menu") })
local Main = Window:AddTab({ Name = "Main", Icon = "🏠" })

local Speed = Main:AddSlider({
	Name = "Speed", Min = 0, Max = 100, Default = 50, Flag = "speed",
	Callback = function(value) print(value) end,
})
Speed:Set(75)
```

See [example.lua](example.lua) for a small script to start from.

## Playground

Try every control. It changes nothing in the game and writes each change to its Logs tab. Press Insert or click the button at the top right.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua"))()
```

## Window

`CreateWindow` options:

| Option | |
|---|---|
| `Title` | required |
| `Store` | where settings are saved, see [Saving](#saving) |
| `Open` | `true`: open on the first run |
| `Search` | `true`: a box that filters controls by name |
| `Status` | a grey line under the title; change it with `SetStatus` |
| `Version` | your script's, shown above the log and in what its Copy button copies |
| `OnChange(key, value)` | any control changed. `key` is its `Flag`, or its `Name` without one |
| `OnToggle(open)` | the panel opened or closed |
| `Columns` | `true` / `false`: always / never show every section side by side |
| `Gamepad`, `TabKeys`, `Hints`, `Handle` | `false` turns off the gamepad, Q / E, the bar with the keys, or the button that opens the panel |
| `Parent` | see [Executor or Studio](#executor-or-studio) |

These are first-run values, which the user can change in the built-in tabs:

| Option | Values, default first |
|---|---|
| `ToggleKey` | RightControl; any `Enum.KeyCode`, or text like `"Ctrl+Shift+M"` |
| `Mode` | `"Drawer"`, `"Floating"` |
| `Edge` | `"Right"`, `"Left"`, `"Top"`, `"Bottom"`: where the drawer slides in from |
| `Tabs` | `"Left"`, `"Right"`, `"Top"`, `"Bottom"`: where the tab bar is |
| `TabSize` | `"Fill"`, `"Fixed"`: with `TabWidth` (48) on a top or bottom bar, `TabHeight` (38) on a side one |
| `TabNames` | `false`; `true` shows names next to the icons where they fit |
| `Pages` | `true`; `false` puts every section in one list, where each can be collapsed |
| `PaneWidth`, `PaneMin`, `Follow` | 320, 280, `false`: side-by-side panes; `Follow` makes them as wide as their tabs |
| `Width`, `Height` | 340, 480 |
| `Theme` | `"Midnight"`, `"Dark"`, `"Light"` |
| `Accent` | a `Color3` |
| `Scale`, `Radius`, `Opacity` | 100 (%), 2, 35 (%, of a faded window) |
| `ReduceMotion` | `false` |
| `PadFocus`, `PadTabs` | `"Fill"` or `"Outline"`; `false` |

Methods:

- `AddTab({ Name, Icon, Open })`: `Open = true` starts the section expanded when `Pages` is off
- `AddLayoutTab()`, `AddOverlaysTab()`, `AddLogsTab()`, `AddProfilesTab()`, `AddSettingsTab()`
- every `Add…` from [Controls](#controls): on the window itself, the control goes above the tabs' own
- `Open()`, `Close()`, `Toggle()`, `IsOpen()`, `Destroy()`
- `Confirm(question)`: asks in the panel's style, waits, and returns `true` or `false`
- `Toast(…)`, `Log(…)`, `ClearLog()`, `AddOverlay(…)`, `AddPerformanceOverlay()`: see [below](#messages-and-overlays)
- `SetStatus(text)`
- `Get(flag)`, `Set(flag, value)`: a control's value by its `Flag`
- `GetProfile()`, `GetProfiles()`, `SetProfile(name)`, `CreateProfile(name)`, `RenameProfile(name)`, `DeleteProfile(name)`: see [Profiles](#profiles)
- `ImportSettings(data)`: an export, or `{ flag = value }`. Returns how many fit.
- `ResetPosition()`: everything back in its place and size
- `Refresh()`: runs label, box, overlay and `Disabled` functions again now, after something else changed
- `Columns()`: whether sections are side by side right now

`Window.Gui` is the ScreenGui.

Call the built-in tabs last, so they come after your own:

- **Logs:** what `Window:Log` wrote, with a filter, copy and clear.
- **Overlays:** switches to show and pin each overlay.
- **Layout:** drawer or floating window, edge, tab bar side, tab sizes and names, one page per tab or one long list, pane sizes, width and height, faded opacity.
- **Profiles:** switch between sets of settings, and make, rename or delete them.
- **Settings:** theme, accent color, size, corner radius, reduce motion, the open / close key, gamepad highlight, export and import (a file or the clipboard) and reset.

Opens with the key or the button at the top right. Closes with the key, ✕, a click outside, or Escape. Q / E switch tabs.
Scripts can't take Escape over, so it opens the Roblox menu as well as closing the drawer.

Running a script again replaces its window (matched by `Title`). The window stays through respawns.

Drag the drawer's inner edge, or a floating window's corner, to resize it; double-click there for the default size. ⛶ is fullscreen. A floating window moves by its header, – minimizes it, and ◐ fades it while the mouse is elsewhere. The open button can be dragged too.

A top or bottom drawer, and fullscreen, show every section side by side, each scrolling on its own. Ctrl + wheel scrolls them sideways.

Over a floating window, Q / E, B and Escape only count while the mouse is on it, so the game keeps its keys.

### Gamepad

View opens and closes the panel, the D-pad or left stick moves, A selects, B closes, and LB / RB switch tabs. B also cancels a question. Left and right change a slider or dropdown. Roblox's own gamepad navigation is off while the panel is open.

A floating window that was opened with the mouse leaves the gamepad to the game. Open it with View to control it.

### Messages and overlays

```lua
Window:Toast("Saved", "Success") -- level: "Info", "Success", "Warn", "Error"; third argument: seconds, 0 stays until clicked
Window:Log("Loaded 12 items") -- same levels; the last 500 lines, in memory only
Window:AddPerformanceOverlay() -- FPS, frame times, memory
Window:AddOverlay({ Name = "Clock", Text = function() return os.date("%X") end, Pinned = true })
```

An overlay is a small window over the game. Its text function runs once a second and after every change. Overlays show while the panel is open, and pinned ones (📌) stay when it closes. `Show = false` starts one hidden.

## Controls

| Method | Options, besides `Name` |
|---|---|
| `AddToggle` | `Default` |
| `AddSlider` | `Min`, `Max`, `Default`, `Increment`, `Suffix`, `Format(value)` (returns the text to show), `Presets` (a list of one-click values), `Live` (`false`: applies when let go) |
| `AddDropdown` | `Options`, `Default`, `Placeholder` (adds a first choice whose value is `""`) |
| `AddMultiDropdown` | `Options`, `Default` (a list) |
| `AddTextbox` | `Default`, `Placeholder`, `MaxLength`, `Rows` (several lines), `Live` (`false`: applies on Enter or when left) |
| `AddColorPicker` | `Default` (a `Color3`) |
| `AddPalette` | `Default` (a list of `Color3`), `Max` (12) |
| `AddKeybind` | `Default` (an `Enum.KeyCode`, or text like `"Alt+Shift+T"` or `"None"`), `Pressed` (runs when the keys are pressed). Its value is the text. |
| `AddButton` | `Callback` (may yield: shows a spinner, then ✓ or ✕), `Confirm` (a question to answer first) |
| `AddBox` | `Text`: a dark box for longer text, or a function returning it |
| `AddLabel(text, options)` | text, or a function returning it |
| `AddLog()` | the log viewer, if you want it outside its own tab |
| `AddRow(options)` | returns a row; controls added to it go side by side, and wrap when it is too narrow |

`Options` are values (text or numbers), or `{ value, text }` pairs: `Options = { { "a", "Option A" }, { "b", "Option B" } }`.

Everything but the log takes `Info` (an ⓘ tooltip) and `Disabled` (`true`, or a function that greys the control out while it returns true). The ones with a value take:

- `Callback(value)`: runs on every change, and once at the start if a saved value replaced the default.
- `Flag`: the name to save the value under. Without it the value isn't saved.

They return an object with `:Get()` and `:Set(value)`.

A dropdown's options can change later, for a player list for example: `Dropdown:SetOptions({ "a", "b" }, value)`. It picks `value` if you give one, else keeps its value, or takes the first option if that is gone.

## Profiles

`Window:AddProfilesTab()` lets the user keep several sets of settings and switch between them. A new profile starts as a copy of the current one. Every change is saved to the profile in use, so there is no save button. Switching runs the `Callback` of each control whose value changes.

A profile holds every control with a `Flag`. The panel's own theme, size and layout, and the overlays, are the same in all of them. Export, import and reset work on the current profile. The one called Default is always there, and holds the settings from before you added profiles.

## Saving

A store is `{ Load = () -> saved?, Save = (saved) -> () }`, and both may yield. Two are included: `DrawerUI.FileStore(name)` writes `DrawerUI/<name>.json` in the executor's workspace folder, and `DrawerUI.AttributeStore(instance, attribute)` needs no executor.

For your script's own data, `DrawerUI.Storage.Get(key, default)`, `.Set(key, value)` and `.Remove(key)` keep JSON values in `DrawerUI/storage.data.json`. Every script using this library shares that file, so start your keys with your script's name.

## Executor or Studio

The window goes in `gethui()`, or `CoreGui` if the executor has no `gethui`. Neither is open to a normal LocalScript. To use it in Studio, put `dist/DrawerUI.lua` in a ModuleScript, `require` it, and pass `Parent = Players.LocalPlayer.PlayerGui` and an `AttributeStore`.

## Source

- `src/Config.luau`: theme tokens, palettes, stores, value checks
- `src/Builder.luau`: builds the instances
- `src/BuiltinTabs.luau`: the Layout and Settings tabs
- `src/Gamepad.luau`: moving over the controls with a gamepad
- `src/Overlays.luau`: the small windows over the game
- `src/Controller.luau`: the API, tweens, input, saving, cleanup

`node build.mjs` bundles them into `dist/DrawerUI.lua`. Test with `lune run tests/smoke`, and the same for `playground`, `layout`, `extras`, `controls` and `profiles`. Type-check with `luau-lsp analyze --definitions=globalTypes.d.luau --definitions=executor.d.luau src` ([globalTypes.d.luau](https://github.com/JohnnyMorganz/luau-lsp/blob/main/scripts/globalTypes.d.luau)).
