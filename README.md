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

`CreateWindow` options: `Title`, `ToggleKey` (default RightControl), `Store`, `Open` (open on the first run), `Parent`.
Methods: `AddTab({ Name, Icon })`, `Open()`, `Close()`, `Toggle()`, `IsOpen()`, `Destroy()`.

Opens with the key or the button at the top right. Closes with the key, ✕, a click outside, gamepad B, or Escape. Q / E and LB / RB switch tabs.
Scripts can't take Escape over, so it opens the Roblox menu as well as closing the drawer.

Running a script again replaces its window (matched by `Title`). The window stays through respawns.

## Controls

| Method | Options, besides `Name` |
|---|---|
| `AddToggle` | `Default` |
| `AddSlider` | `Min`, `Max`, `Default`, `Increment`, `Suffix` |
| `AddDropdown` | `Options`, `Default` |
| `AddMultiDropdown` | `Options`, `Default` (a list) |
| `AddTextbox` | `Default`, `Placeholder`, `MaxLength` |
| `AddButton` | `Callback` (may yield: shows … then ✓ or ✕) |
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

- `src/Config.luau`: theme tokens, stores, value checks
- `src/Builder.luau`: builds the instances
- `src/Controller.luau`: the API, tweens, input, saving, cleanup

`node build.mjs` bundles them into `dist/DrawerUI.lua`. Test with `lune run tests/smoke`. Type-check with `luau-lsp analyze --definitions=globalTypes.d.luau --definitions=executor.d.luau src` ([globalTypes.d.luau](https://github.com/JohnnyMorganz/luau-lsp/blob/main/scripts/globalTypes.d.luau)).
