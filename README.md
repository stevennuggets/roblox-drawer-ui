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

`CreateWindow` options: `Title`, `Store`, `Open` (open on the first run), `Parent`, `Search` (`true` adds a box that filters controls by name), `Gamepad` (`false` turns it off), and these, which the user can change in the built-in tabs:

| Option | Values, default first |
|---|---|
| `ToggleKey` | RightControl; any `Enum.KeyCode`, or text like `"Ctrl+Shift+M"` |
| `Mode` | `"Drawer"`, `"Floating"` |
| `Edge` | `"Right"`, `"Left"`, `"Top"`, `"Bottom"`: where the drawer slides in from |
| `Tabs` | `"Left"`, `"Right"`, `"Top"`, `"Bottom"`: where the tab bar is |
| `Theme` | `"Midnight"`, `"Dark"`, `"Light"` |
| `Accent` | a `Color3` |

Methods: `AddTab({ Name, Icon })`, `AddLogsTab()`, `AddOverlaysTab()`, `AddLayoutTab()`, `AddSettingsTab()`, `AddOverlay(…)`, `AddPerformanceOverlay()`, `Toast(…)`, `Log(…)`, `ClearLog()`, `Open()`, `Close()`, `Toggle()`, `IsOpen()`, `Destroy()`.

Call the built-in tabs last, so they come after your own:

- **Logs:** what `Window:Log` wrote, with a filter, copy and clear.
- **Overlays:** switches to show and pin each overlay.
- **Layout:** drawer or floating window, edge, tab bar side, tab sizes and names, one page per tab or one long list, pane sizes, width and height, faded opacity.
- **Settings:** theme, accent color, size, corner radius, reduce motion, the open / close key, gamepad highlight, copy, import and reset.

Opens with the key or the button at the top right. Closes with the key, ✕, a click outside, or Escape. Q / E switch tabs.
Scripts can't take Escape over, so it opens the Roblox menu as well as closing the drawer.

Running a script again replaces its window (matched by `Title`). The window stays through respawns.

Drag the drawer's inner edge, or a floating window's corner, to resize it; double-click there for the default size. ⛶ is fullscreen. A floating window moves by its header, – minimizes it, and ◐ fades it while the mouse is elsewhere. The open button can be dragged too.

A top or bottom drawer, and fullscreen, show every section side by side, each scrolling on its own.

Over a floating window, Q / E, B and Escape only count while the mouse is on it, so the game keeps its keys.

### Gamepad

View opens and closes the panel, the D-pad or left stick moves, A selects, B closes, and LB / RB switch tabs. Left and right change a slider or dropdown. Roblox's own gamepad navigation is off while the panel is open.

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
| `AddSlider` | `Min`, `Max`, `Default`, `Increment`, `Suffix`, `Live` (`false`: applies when let go) |
| `AddDropdown` | `Options`, `Default` |
| `AddMultiDropdown` | `Options`, `Default` (a list) |
| `AddTextbox` | `Default`, `Placeholder`, `MaxLength` |
| `AddColorPicker` | `Default` (a `Color3`) |
| `AddPalette` | `Default` (a list of `Color3`), `Max` (12) |
| `AddKeybind` | `Default` (an `Enum.KeyCode`, or text like `"Alt+Shift+T"` or `"None"`), `Pressed` (runs when the keys are pressed). Its value is the text. |
| `AddButton` | `Callback` (may yield: shows … then ✓ or ✕), `Confirm` (text to show until a second press) |
| `AddLabel(text)` | text, or a function returning it |

All but the label also take `Disabled`, a function that greys the control out while it returns true. The ones with a value take:

- `Callback(value)`: runs on every change, and once at the start if a saved value replaced the default.
- `Flag`: the name to save the value under. Without it the value isn't saved.

They return an object with `:Get()` and `:Set(value)`.

## Saving

A store is `{ Load = () -> saved?, Save = (saved) -> () }`, and both may yield. Two are included: `DrawerUI.FileStore(name)` writes `DrawerUI/<name>.json` in the executor's workspace folder, and `DrawerUI.AttributeStore(instance, attribute)` needs no executor.

## Executor or Studio

The window goes in `gethui()`, or `CoreGui` if the executor has no `gethui`. Neither is open to a normal LocalScript. To use it in Studio, put `dist/DrawerUI.lua` in a ModuleScript, `require` it, and pass `Parent = Players.LocalPlayer.PlayerGui` and an `AttributeStore`.

## Source

- `src/Config.luau`: theme tokens, palettes, stores, value checks
- `src/Builder.luau`: builds the instances
- `src/BuiltinTabs.luau`: the Layout and Settings tabs
- `src/Gamepad.luau`: moving over the controls with a gamepad
- `src/Overlays.luau`: the small windows over the game
- `src/Controller.luau`: the API, tweens, input, saving, cleanup

`node build.mjs` bundles them into `dist/DrawerUI.lua`. Test with `lune run tests/smoke`, and the same for `playground`, `layout` and `extras`. Type-check with `luau-lsp analyze --definitions=globalTypes.d.luau --definitions=executor.d.luau src` ([globalTypes.d.luau](https://github.com/JohnnyMorganz/luau-lsp/blob/main/scripts/globalTypes.d.luau)).
