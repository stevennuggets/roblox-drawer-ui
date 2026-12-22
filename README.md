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

Try every control. It changes nothing in the game and prints each change to the console (F9). Press `\` or click the button at the top right.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua"))()
```

## Window

`CreateWindow` options: `Title`, `Store`, `Open` (open on the first run), `Parent`, and these, which the user can change in the built-in tabs:

| Option | Values, default first |
|---|---|
| `ToggleKey` | any `Enum.KeyCode`, RightControl |
| `Mode` | `"Drawer"`, `"Floating"` |
| `Edge` | `"Right"`, `"Left"`, `"Top"`, `"Bottom"`: where the drawer slides in from |
| `Tabs` | `"Left"`, `"Right"`, `"Top"`, `"Bottom"`: where the tab bar is |
| `Theme` | `"Midnight"`, `"Dark"`, `"Light"` |
| `Accent` | a `Color3` |

Methods: `AddTab({ Name, Icon })`, `AddLayoutTab()`, `AddSettingsTab()`, `Open()`, `Close()`, `Toggle()`, `IsOpen()`, `Destroy()`.

Call the two built-in tabs last, so they come after your own:

- **Layout:** drawer or floating window, edge, tab bar side, tab sizes and names, one page per tab or one long list, pane sizes, width and height, faded opacity.
- **Settings:** theme, accent color, size, corner radius, reduce motion, the open / close key, copy, import and reset.

Opens with the key or the button at the top right. Closes with the key, ✕, a click outside, gamepad B, or Escape. Q / E and LB / RB switch tabs.
Scripts can't take Escape over, so it opens the Roblox menu as well as closing the drawer.

Running a script again replaces its window (matched by `Title`). The window stays through respawns.

Drag the drawer's inner edge, or a floating window's corner, to resize it; double-click there for the default size. ⛶ is fullscreen. A floating window moves by its header, – minimizes it, and ◐ fades it while the mouse is elsewhere. The open button can be dragged too.

A top or bottom drawer, and fullscreen, show every section side by side, each scrolling on its own.

Over a floating window, Q / E, B and Escape only count while the mouse is on it, so the game keeps its keys.

## Controls

| Method | Options, besides `Name` |
|---|---|
| `AddToggle` | `Default` |
| `AddSlider` | `Min`, `Max`, `Default`, `Increment`, `Suffix`, `Live` (`false`: applies when let go) |
| `AddDropdown` | `Options`, `Default` |
| `AddMultiDropdown` | `Options`, `Default` (a list) |
| `AddTextbox` | `Default`, `Placeholder`, `MaxLength` |
| `AddColorPicker` | `Default` (a `Color3`) |
| `AddKeybind` | `Default` (an `Enum.KeyCode`, `None` for no key), `Pressed` (runs when the key is pressed) |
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
- `src/Controller.luau`: the API, tweens, input, saving, cleanup

`node build.mjs` bundles them into `dist/DrawerUI.lua`. Test with `lune run tests/smoke`, `lune run tests/playground` and `lune run tests/layout`. Type-check with `luau-lsp analyze --definitions=globalTypes.d.luau --definitions=executor.d.luau src` ([globalTypes.d.luau](https://github.com/JohnnyMorganz/luau-lsp/blob/main/scripts/globalTypes.d.luau)).
