# roblox-drawer-ui

A slide-in settings drawer for Roblox scripts, ported from [userscript-drawer-ui](https://github.com/stevennuggets/userscript-drawer-ui). One file, loaded with `loadstring`.

```lua
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v1.95.0/dist/DrawerUI.lua"))()

local Window = DrawerUI:CreateWindow({ Title = "My menu", Store = DrawerUI.FileStore("my-menu") })
local Main = Window:AddTab({ Name = "Main", Icon = "🏠" })

local Speed = Main:AddSlider({
	Name = "Speed", Min = 0, Max = 100, Default = 50, Flag = "speed",
	Callback = function(value) print(value) end,
})
Speed:Set(75)
```

To make a script, start from the [starter template](#starter-template): it has all the built-in tabs. To let an AI write it, update it, or move it from another UI library, use one of the [prompts](#for-ai-assistants). [example.lua](example.lua) is a smaller script.

## Playground

Try every control. It changes nothing in the game and writes each change to its Logs tab. Press Insert to open it.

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
| `OnDestroy()` | the window goes away, or the script was run again: clean up here |
| `AutoLoad` | a link to your script, or code that runs it: see [Auto load](#auto-load) |
| `Columns` | `true` / `false`: always / never show every section side by side, without the switch for it |
| `Gamepad`, `TabKeys`, `Hints` | `false` turns off the gamepad, Q / E, or the bar with the keys |
| `Parent` | see [Executor or Studio](#executor-or-studio) |

These are first-run values, which the user can change in the built-in tabs:

| Option | Values, default first |
|---|---|
| `Handle` | `false`; `true` shows a button on the screen that opens the panel. It always shows where there is no other way in: without a keyboard, as on a phone, or when the user clears the open key |
| `ToggleKey` | RightControl; any `Enum.KeyCode`, or text like `"Ctrl+Shift+M"` |
| `Mode` | `"Drawer"`, `"Floating"`; in VR, separate from Roblox's menus, `"Floating"` is the default |
| `Edge` | `"Right"`, `"Left"`, `"Top"`, `"Bottom"`: where the drawer slides in from |
| `Tabs` | `"Left"`, `"Right"`, `"Top"`, `"Bottom"`: where the tab bar is |
| `TabSize` | `"Fill"`, `"Fixed"`: with `TabWidth` (48) on a top or bottom bar, `TabHeight` (38) on a side one |
| `TabNames` | `false`; `true` shows names next to the icons where they fit |
| `Pages` | `true`; `false` puts every section in one list, where each can be collapsed |
| `PaneWidth`, `PaneMin`, `Follow` | 320, 280, `false`: side-by-side panes; `Follow` makes them as wide as their tabs |
| `Width`, `Height` | 340, 480 |
| `Theme` | `"Midnight"`, `"Dark"`, `"Light"` |
| `Accent` | a `Color3` |
| `AccentStyle`, `TextStyle`, `TextOutlineStyle`, `OutlineStyle`, `BackgroundStyle`, `CardStyle` | `"Solid"`; or a style from the table below |
| `AccentTo`, and `TextFrom`, `TextTo` and so on | the two colors of each gradient. The accent's starts at `Accent` |
| `TextLetters` | `false`; `true` colors each letter, so the colors fit the text, also on buttons |
| `TextOutlineSize`, `TextOutlineOpacity` | 0 (pixels; up to 4), 100 (%). Its solid color is `TextOutlineFrom`, black |
| `RainbowColors` | `"Rainbow"`, `"Pastel"`, `"Sunset"`, `"Fire"`, `"Ocean"`, `"Candy"` |
| `GradientAngle`, `RainbowSpeed`, `OutlineOpacity` | 0 (left to right), 100 (%, of everything that moves), 100 (%) |
| `BackgroundImage` | none; a Roblox image ID or link, or the name of a `.png` or `.jpg` file in `DrawerUI/images` |
| `BackgroundImageOpacity`, `CardOpacity` | 100, 60 (%). `CardOpacity`: of the cards over the image |
| `BackgroundImageFit` | `"Fill"`, `"Fit"`, `"Stretch"`, `"Tile"` |
| `ShowOverlays` | `true`; `false`: no overlay shows until the user turns them on in the Overlays tab |
| `OverlaysKey` | `"None"`; the shortcut that turns all overlays on or off, like `ToggleKey`. Needs the Overlays tab |
| `SnapOverlays` | `true` |
| `FloatInVR` | `true`; `false`: on the board with Roblox's menus, see [VR](#vr) |
| `Dashboard`, `DashboardDark`, `DashboardCurve` | `false`, 85 (%), 50 (%): in VR, the game goes dark while the panel is open, and how much the windows beside it turn to the player, see [VR](#vr) |
| `VROverlays` | `"View"`, `"Smooth"`, `"Away"`, `"Front"`, `"World"`, `"LeftHand"`, `"RightHand"`, `"LeftArm"`, `"RightArm"`, see [VR](#vr) |
| `LookToShow` | `true`: on a hand or arm, overlays and messages only show while they are turned to face the view |
| `LookAngle`, `LookDelay` | 35 (degrees they can be turned away and still show; 10 to 80), 2 (seconds they have to face the view first; 0 to 5) |
| `HandSize`, `ArmSize` | 65, 50 (%): how large they are on a hand or arm; 20 to 200. 100 is as large as the panel's board |
| `TabIcons` | `"Emoji"` (each tab's own `Icon`), `"Outline"`, `"Filled"`, `"Tabler outline"`, `"Tabler filled"`, or the name of a folder, see [Icons](#icons) |
| `KeyIcons` | `"Text"`, `"Dark"`, `"Light"`, or the name of a folder |
| `ButtonIcons` | `"Auto"`, `"Text"`, another one from [the list](#icons), or the name of a folder |
| `Scale`, `Radius`, `Opacity` | 100 (%), 2, 35 (%, of a faded window) |
| `ReduceMotion` | `false` |
| `PadToggle` | `"DPadDown+ButtonR3"`; any gamepad buttons joined with `+`, or one the panel doesn't use, such as `"ButtonR3"` |
| `PadFocus`, `PadTabs` | `"Fill"` or `"Outline"`; `false` |
| `PadTabButtons` | `"Bumpers"`, `"Triggers"`: LB / RB or LT / RT switch tabs. Not in VR |
| `BlockSticks` | `"Both"`: the game doesn't get the sticks while the panel is open, but a script that [reads the controller itself](#rules) does; or `"Left"`, `"Right"`, `"None"` |
| `IgnoreSticks` | `"None"`; the sticks that do nothing in the panel: `"Left"`, `"Right"` or `"Both"` |
| `Keyboard` | `true`: with a gamepad or in VR, a [keyboard](#keyboard) opens for text boxes, also the game's |
| `ChatKey` | `"None"`; the shortcut that opens it to write in the chat, like `ToggleKey`. Needs the Settings tab |
| `GripMoves` | `true`: in VR, holding a grip moves the panel; `false`: the grips switch tabs |
| `Sounds`, `SoundVolume` | on, 50 (%): see [Sounds](#sounds) |

| Style | Looks like |
|---|---|
| `"Solid"` | one color |
| `"Gradient"` | from one color to another |
| `"Moving gradient"` | the same, flowing along |
| `"Shine"` | one color, with a streak of the other going by |
| `"Pulse"` | all of it fades between two colors |
| `"Rainbow"` | a rainbow, flowing along |
| `"Still rainbow"` | a rainbow that stands still |
| `"Rainbow fade"` | all of it goes through the rainbow, one color at a time |

Methods:

- `AddTab({ Name, Icon, Open, Side, App })`: `Open = true` starts the section expanded when `Pages` is off. `Side = "Left"` or `"Right"` gives it a window of its own in [VR](#vr), `App = true` makes it an app of the launcher there
- `AddFavoritesTab()`, `AddLayoutTab()`, `AddOverlaysTab()`, `AddLogsTab()`, `AddProfilesTab()`, `AddSoundsTab()`, `AddSettingsTab()`, `AddExecutorTab()`, `AddScriptHubTab()`
- `AddApp({ Name, Icon, Shape, New })`: an app that draws itself, in a window of its own, see [below](#an-app-in-its-own-window)
- every `Add…` from [Controls](#controls): on the window itself, the control goes above the tabs' own
- `Open()`, `Close()`, `Toggle()`, `IsOpen()`, `Destroy()`
- `Confirm(question)`: asks in the panel's style, waits, and returns `true` or `false`. A closed panel opens for it and closes again.
- `Toast(…)`, `Log(…)`, `ClearLog()`, `AddOverlay(…)`, `AddPerformanceOverlay()`: see [below](#messages-and-overlays)
- `SetStatus(text)`
- `Get(flag)`, `Set(flag, value)`: a control's value by its `Flag`
- `GetProfile()`, `GetProfiles()`, `SetProfile(name)`, `CreateProfile(name)`, `RenameProfile(name)`, `DeleteProfile(name)`: see [Profiles](#profiles)
- `ImportSettings(data)`: sets controls in the current profile from a config, or `{ flag = value }`. Returns how many fit.
- `ResetPosition()`: everything back in its place and size
- `Refresh()`: runs label, box, overlay, `Disabled` and `Hidden` functions again now, after something else changed
- `Columns()`: whether sections are side by side right now

`Window.Gui` is the ScreenGui. In VR, what is in it is on a SurfaceGui next to it, and hiding or moving the ScreenGui counts for both.

Call `AddFavoritesTab` before your own tabs and the other built-in tabs last:

- **Favorites:** the controls the user gave a star, all in one place. With this tab, a ⭐ shows at the left edge of the control, row or group the mouse is on. A click on it adds it, and another one removes it. With a gamepad, that is X. A group comes along with everything in it. While the Favorites tab shows, they are in there instead of in their own tab, also when all sections show at once. They are saved by tab, group and name, so renaming one of those loses the star. "Reset everything to defaults" clears them.
- **Executor:** a box to write code in, "Run", and what that code prints. Code can be saved under a name, and the scripts in the `DrawerUI/scripts` folder of the executor's workspace can be run, changed and deleted. In [VR](#vr) it is an app. With "Scripts in windows", what a script draws goes in a window as large as that, see [below](#scripts-in-windows).
- **Script hub:** the free scripts that players share on [scriptblox.com](https://scriptblox.com), with pictures: for this game or all of them, by views, likes or date, with a search. Each can be run, saved for the Executor, or copied. See [below](#script-hub).
- **Logs:** what `Window:Log` wrote, and what went wrong: warnings and errors shown with `Window:Toast`, errors in the functions you give the library (`Callback`, `Pressed`, `Text` and so on), and settings that couldn't be loaded or saved. With a filter, copy and clear.
- **Overlays:** a switch for all of them, with a shortcut for keyboard and gamepad, switches to show and pin each overlay, snapping, and one set of controls for the look of all of them, or of the one you pick: text, text outline, background, outline and size. A look can be saved under a name, and used in every script. For the performance overlay also what it shows.
- **Layout:** drawer or floating window, edge, tab bar side, tab sizes and names, one page per tab or one long list, pane sizes, width and height, faded opacity.
- **Profiles:** switch between sets of settings; make, rename, delete, export and import them.
- **Sounds:** pick a sound pack, or the sound of each effect, from a list or your own.
- **Settings:** theme, accent color, gradients, rainbows and text outline, a [background image](#background-image), [icons](#icons), saving all of that as a theme for every script (Default is the look your script starts with), size, corner radius, reduce motion, sound effects and their volume, the open / close key and gamepad buttons, gamepad highlight, the [keyboard](#keyboard) on the screen and writing in the chat, auto load and reset.

Opens with the key, or with a button at the top right if the user turns that on in Settings (`Handle`). Closes with the key, ×, a click outside, or Escape. Q / E switch tabs.
Scripts can't take Escape over, so it opens the Roblox menu as well as closing the drawer.

While the panel is open, the mouse cursor is shown and free, also in first-person games that hide or lock it. Closing the panel gives the mouse back to the game.

Running a script again replaces its window (matched by `Title`). The window stays through respawns.

Drag the drawer's inner edge, or a floating window's corner, to resize it; double-click there for the default size. ■ is fullscreen. A floating window moves by its header, – minimizes it, and ◊ fades it while the mouse is elsewhere. The open button can be dragged too.

A top or bottom drawer, and fullscreen, show every section side by side, each scrolling on its own. When a window or a side drawer is wide enough for two, it has a switch for that: `||`. It counts for fullscreen too. Ctrl + wheel scrolls them sideways.

Over a floating window, Q / E, B and Escape only count while the mouse is on it, so the game keeps its keys.

### Gamepad

D-pad down + a press of the right stick (R3) opens and closes the panel. To choose other buttons, open Settings with the gamepad and press A on Open / close. With several scripts running, they open the one started last, so give each its own. The D-pad or left stick moves, A selects, B closes, and LB / RB switch tabs, or LT / RT if the user picks those in Settings. That helps where a game's own menu reads the controller directly, and switches its tabs along with the panel's: a script can't keep the buttons from it. B also cancels a question, and clears the messages that stay before it closes the panel. Y (Triangle) removes the gamepad button of the shortcut it is on, except the one that opens the panel. While you choose new buttons, Y is one of them. On a sound, Y plays it. Left and right change a slider or dropdown; on a range slider, A switches between its two ends. Neither stick moves the character or the camera meanwhile, unless the user turns off "Disable the sticks in the game" in Settings. "Disable the sticks in this menu" is the other way around: only the D-pad moves over the controls then. Questions and arranging the overlays always take the sticks. Roblox's own gamepad navigation is off while the panel is open, and goes on where it was afterwards. The key and the buttons that open the panel also work while a game's menu uses that navigation.

A floating window that was opened with the mouse leaves the gamepad's buttons to the game. Push the left stick to control it, or open it with the gamepad.

### Keyboard

With a gamepad or in VR, a keyboard laid out like Steam's opens as soon as a text box gets the cursor: one of the panel, or one of the game, also while the panel is closed. The line above the keys shows the text. With a mouse it stays away.

| On a gamepad | Does |
|---|---|
| D-pad or left stick, A | pick a key, press it |
| X, Y | Backspace, space |
| Left trigger, left stick press | Shift while it is held, Caps |
| Right trigger | Enter |
| LB / RB | move the cursor in the text |
| B | close it. The text stays in the box |

In VR it is on a board of its own below the panel, and in front of it: where the two overlap, it comes nearer, and the laser is for the keyboard. Hold the bar below it with the trigger to move it. The sticks tilt it and move it nearer or farther meanwhile, and with "Grips move this menu" on, a grip holds it too while the menu is open. It opens there from then on, in front of the player. Press the bar twice to put it back. Point at a key and pull the trigger, or press A. X, Y, B and the left stick press do the same as above. A click next to it closes it.

A press of A on a slider types its number. On the keyboard, 😀 shows emoji: all that Roblox can draw, without skin tones. The row above the space bar has a tab for each group there, such as animals or flags, and 🕒 for the ones typed last. The keys at its ends turn the page (left stick press, left trigger). Paste needs an executor with `getclipboard`: in others, that key is called Clear and empties the text.

"Write in the chat" in Settings, or the shortcut below it (`ChatKey`), opens the keyboard to send a chat message, also in games that show no chat in VR. It goes to the channel that Roblox's chat box is set to, usually everyone. "On-screen keyboard" in Settings turns the keyboard off for text boxes.

### VR

Nothing to set up. The panel and the messages float on a board of their own in front of the player, and the overlays on others. While the panel is open, the board holds still to be pointed at: it goes along when the player walks, and follows the head only when one looks away from it. The menu button hides Roblox's menus and not this. The laser works on it like a mouse. The button that opens the panel doesn't show on that board, unless `PadToggle` is off.

VR has its own settings: what the user changes in the Settings, Layout and Sounds tabs with the headset on only counts there, and the same without it. So do places, fullscreen, minimized, side by side and fading. Putting the headset on or off switches between them, also while the script runs. "Reset everything to defaults" and "Reset position" only change those of the panel that are in use. The values of the script's own controls, profiles, favorites, and the look of the overlays are the same in both. Only the buttons of its shortcuts are not: a keyboard, a gamepad and the VR controllers each have their own.

The open panel can be moved and tilted like a headset's own windows. Point a hand at it, hold its grip and move the hand, or do so with the laser and the trigger on the bar below it: the panel goes and turns with it. Meanwhile, the left stick tilts and turns it, and the right stick moves it nearer or farther, or tilts it when pushed to a side. With the grips of both hands, it is stretched: moving the hands apart makes it larger, to the sides, up and down, or both. After that it stays there and doesn't follow any more, and the next time it opens in front of the player, as high, as far away and tilted the same. Pressing the bar twice, or "Reset position" in the Layout tab, puts it back in front, following again.

The overlays don't go where the panel goes. They are where the user picks in the Overlays tab, or `VROverlays` says, also while the panel is open. While it is closed, so are the messages:

| Value | Where |
|---|---|
| `"View"` | fixed to the view |
| `"Smooth"` | gliding after the view |
| `"Away"` | holding still, until one looks away |
| `"Front"` | in front of the player, not following the head |
| `"World"` | at one spot in the game. If they are far away when the panel opens, they come along |
| `"LeftHand"`, `"RightHand"` | small, above that controller |
| `"LeftArm"`, `"RightArm"` | smaller, on the back of that wrist, like a watch |

On a hand or an arm, they only show while it is turned to face the view: looking at it from the side is not enough. They have to face it for 2 seconds first, and fade in and out, except with reduced motion. Sliders for how far they can be turned (`LookAngle`) and for how long it takes (`LookDelay`) are in the Overlays tab. "Hide unless facing you" in the Overlays tab, or `LookToShow`, turns that off. While that controller is off, they are in the view.

"In VR, one by one" in the Overlays tab puts a single overlay somewhere else than the others: one on the left hand, one in the view, one at a spot in the game. Those in the same place share a board.

To move them, the Overlays tab has a button "Arrange with the VR controllers". The panel goes out of the way, and all of them show. Point the laser at one, hold the trigger and drag it, or its lower right corner to resize it. The sticks and buttons do what [they do with a gamepad](#messages-and-overlays). Hold a grip to move and tilt all that is in the same place: the other hand's for overlays on a hand or arm, else the right one. Meanwhile, the right stick makes it larger or smaller on a hand or arm, and moves it nearer or farther elsewhere, and Y puts it back as it was at first. The other grip picks the next overlay. The places and sizes are the same in all games. If the script allows no gamepad, the laser does it alone, and a click on the bar with the hints ends it.

The window and the overlays have their own places in VR, never over the edge of the board. A floating window can be dragged and resized far past that edge, to twice the board's width and height.

Which place each overlay has is remembered for each game. A game where nothing was picked yet starts with the last one picked in another.

"Dark around this menu" in Settings (`Dashboard`) makes it like the menu of the headset itself: while the panel is open, the game goes dark, the game's own UI is hidden, and a bar with the time, the date and a button to close is under the panel. The bar below that one moves all of it at once, with the trigger or, with "Grips move this menu" on, a grip. The one right below the panel moves only the panel: near its place above the time, it snaps back to it. "How dark" goes from 0 to 100% (`DashboardDark`). Closing the panel brings the game's UI back. Roblox's own menus, and signs in the game world that always show on top, stay. It needs "Separate from Roblox's menus".

With that, a script can also have a window on each side of the panel, turned toward the player like three monitors. All tabs stay in the panel, except one that is made for a side:

```lua
local Map = Window:AddTab({ Name = "Map", Side = "Left" }) -- or "Right", one tab each
Map:AddToggle({ Name = "Show players", Flag = "mapPlayers", Default = true })
```

It takes the same controls as any tab. Without a headset, with "Dark around this menu" off, or in full screen, it is a tab in the panel like the others. The laser works on all of the windows, the highlight of a gamepad only on the panel. They are as large as the panel.

The bar is also a launcher. A tab with `App = true` isn't in the panel then, but has a button on the bar. That opens it in a window beside the panel, and closes it again:

```lua
Window:AddExecutorTab() -- the first app: write code and run it
Window:AddScriptHubTab() -- the next: scripts of other players
local Radio = Window:AddTab({ Name = "Radio", Icon = "🔊", App = true })
Radio:AddSlider({ Name = "Volume", Flag = "radioVolume", Min = 0, Max = 100, Default = 50 })
```

Two windows fit beside the panel. One more app takes the place of the one opened first, or of a tab with a `Side`, which is in the panel until that app is closed. Everywhere else, apps are tabs like the others.

The windows are on a dome around the player. "Curve of the windows" in Settings (`DashboardCurve`) goes from 0%, a flat wall, to 100%, where all are as far away and turned to the player. Each one moves by itself, with a grip or with the trigger on the bar below it, and snaps to the others: beside, above or below them. Meanwhile, the right stick makes the dome smaller or larger, and the left stick, or the right one to a side, tilts that window. With the lowest bar, that tilts all of them as one piece, around the panel. They stay there the next time too. Pressing the bar below one twice puts it back beside the panel, or the panel back above the time. Twice on the lowest bar brings all of it in front of the player, "Reset position" in the Layout tab also puts each back.

The setting "Separate from Roblox's menus" switches that off, for all of it at once. Then it is on the board with Roblox's and the game's menus, and goes away with them.

The controllers work like a gamepad: a press of both sticks at once opens and closes the panel, as they have no D-pad for the usual buttons. The left stick moves, the right stick scrolls what the laser points at, A selects, B closes, and holding a grip moves the panel. The laser switches tabs. With "Grips move this menu" off in the settings (`GripMoves = false`), and while the panel is on Roblox's board, the grips switch tabs instead. With the laser, hold the trigger and drag to scroll, like a finger on a phone. While the panel is on Roblox's board and that is hidden, the game has all controls, also if the panel is open. Pressing both sticks then asks Roblox to bring the board back. If a game hides the laser, it shows while the panel is open.

A `PadToggle` with a D-pad button in it also becomes both sticks in VR. The triggers click with the laser, so don't use them for a `Pad`.

### An app in its own window

```lua
local tab, open = Window:AddApp({ Name = "Counter", Icon = "🧩", New = function(context)
	local button, count = Instance.new("TextButton"), 0
	context.press(button, function() -- mouse, finger, gamepad and laser
		count += 1
		button.Text = tostring(count)
	end)
	return { Content = button }
end })
tab:AddButton({ Name = "Open the counter", Callback = open })
```

The script draws what is in the window, and the library does the rest: the header moves it, the corner resizes it, and it comes and goes with the menu. In VR with "Dark around this menu" it is an app on the bar, and opens beside the menu. `Shape` is the width to height of its content, by default `Vector2.new(16, 9)`. A window can have one such app.

`New` returns a table. Only `Content` is needed. The others are functions: `Fit(width)` when the size changes (else `Content` gets that size), `Start()` when it is opened for the first time, `Back()` for B on a gamepad (return `true` after going a page back, `false` closes the window), `Step(by)` for the shoulder buttons, `Hint(key)` for what `"ButtonX"` and `"ButtonY"` do (`{ does = "Search", run = function() end }` or `nil`), `Focused(object)`, `Turn(by)` for the right stick, `Sound(effect)` (return `true` if it played its own) and `Destroy()`. What `context` has is in `AppContext` in `src/Controller.luau`.

[roblox-xbox-menu](https://github.com/stevennuggets/roblox-xbox-menu) is made with it: Roblox's main menu as it was on the Xbox One.

### Scripts in windows

With `AddExecutorTab()` or `AddScriptHubTab()`, a script that is run there gets its own window: Infinite Yield becomes a small one, a large hub a large one. The window follows when the script grows, folds or hides its menu. What pops up beside that gets room once it rests, so a tooltip doesn't shake the window. Drag the header to move it. × puts it away, and "Show closed windows" in the Executor tab brings it back. It stays when the panel closes.

In VR each script floats on a board of its own, beside the panel. Hold the trigger on the bar below it, or a grip on the window, to move it. Press the bar twice to get it back in front of you.

"Scripts in windows" is on in VR and off on a flat screen, until the user changes it. Each remembers its own choice. It counts for the next script that is run.

- It takes what the script puts in `gethui()` or `CoreGui` in the minute after "Run", or after it closed a window that asks for a key. What is put in `PlayerGui` stays there, as the game's own UI is there too. So do windows of this library, which float by themselves.
- Many scripts have a title of their own that drags them. On a flat screen, that moves the window. In VR it does nothing: move the board instead.
- In VR, hold the trigger and drag to scroll a script's list, also while the panel is closed.
- What is in the script's `ScreenGui` moves out of it. A script that looks something up there later (`gui.Main`) doesn't find it. If one breaks, switch it off and run that again.

### Script hub

`AddScriptHubTab()` adds a tab to look through [scriptblox.com](https://scriptblox.com), a site where players share scripts. In [VR](#vr) it is an app. It starts with the most viewed scripts for the game one is in, and ones that work in every game. If the site has none for that game, it shows only the latter. "Filters" has all games, another order, only verified ones and only ones without a key. Paid scripts, and ones marked as broken, don't show.

- The first time a script is run, the user is asked. Strangers wrote these scripts, and neither this library nor "Verified" makes them safe: a script can do anything the executor can.
- "Save" puts a script in `DrawerUI/scripts`, where the Executor tab has it. Most are one line that loads the newest version from the site.
- It asks the site for nothing until the tab is opened. Then the site gets the search text and the game's place ID.
- Pictures are kept in `DrawerUI/hub`, and deleted once there are more than 100. Some scripts have one that Roblox can't show (`.webp`).

### Messages and overlays

```lua
Window:Toast("Saved", "Success") -- level: "Info", "Success", "Warn", "Error"; third argument: seconds, 0 stays until clicked, or until B is pressed on a gamepad
Window:Log("Loaded 12 items") -- same levels; the last 500 lines, in memory only
Window:AddPerformanceOverlay() -- FPS, frame times, memory
Window:AddOverlay({ Name = "Clock", Text = function() return os.date("%X") end, Pinned = true })
```

An overlay is a small window over the game. Its text function runs once a second and after every change. Overlays show while the panel is open, and pinned ones (📌) stay when it closes. `Show = false` starts one hidden; `AddPerformanceOverlay` takes everything but `Name` and `Text` too.

While the panel is open, the user drags an overlay to move it (in VR, see [there](#vr)). The panel slides out of the way until it is let go. The overlay snaps to the edges and the middle of the screen, and to other overlays, with a line that shows what it is lined up with. With the mouse on it, it shows its buttons and a corner that resizes it (double-click there for its own size). The buttons lie over the text, so nothing moves when the panel opens or closes.

With a gamepad, the Overlays tab has a button "Arrange with the gamepad". The panel slides away, a ring shows the picked overlay, and a bar shows the buttons: LB / RB picks another overlay, also a hidden one, the left stick moves it, the D-pad moves it a bit, the right stick resizes it, A pins, X hides or shows, Y resets its place and size, and B goes back to the panel.

In the Overlays tab, the user changes the look of all overlays at once, also of ones the script adds later, or of the one picked at "Change the look of". The last change counts. Saved looks are the same in all scripts. What an overlay starts with:

| Option | Default |
|---|---|
| `TextSize` | 13; 8 to 40 |
| `Width`, `Height` | 200, 0 (pixels); up to 600. It is always tall enough for its text |
| `Opacity` | 90 (%), of the background; 0 shows only the text |
| `TextColor`, `Background`, `BorderColor` | the theme's; a `Color3` |
| `TextStyle`, `TextOutlineStyle`, `BackgroundStyle`, `BorderStyle` | `"Solid"`; or another style, as for `CreateWindow` |
| `TextColor2`, `TextOutlineColor2`, `Background2`, `BorderColor2` | the second color of a style |
| `TextLetters` | `false`; `true` colors each letter |
| `TextOutline`, `TextOutlineOpacity`, `TextOutlineColor` | 0 (pixels; up to 4), 100 (%), black |
| `BorderOpacity` | 100 (%) |
| `Align` | `"Left"`, `"Center"`, `"Right"` |
| `Bold`, `Border`, `Title` | `false`, `true`, `false`. `Title`: its name also shows while the panel is closed |
| `Lines` | performance overlay only: `{ "FPS", "Frame", "Slowest", "Memory" }`; there is also `"Ping"` |

### Background image

In Settings, under Background image, the user picks a picture for behind the controls: a `.png` or `.jpg` file from `DrawerUI/images` in the executor's workspace folder, or one from Roblox by its ID or link. Files need an executor with `listfiles` and `getcustomasset`.

Some IDs are of a decal, not of the image in it. Those show as Roblox's thumbnail, which is at most 420 by 420 pixels. A file, or the image's own ID, looks sharper.

### Icons

In Settings, under Icons, the user picks pictures for three things:

- **Tabs:** Emoji shows each tab's own `Icon`. Outline and Filled (from Phosphor), and Tabler outline and Tabler filled, are plain pictures in the color of the text. They go by the tab's name, or else by its emoji, see [which ones they know](#icons-that-work-in-every-theme). A tab they have no picture for keeps its emoji.
- **Keyboard and mouse:** in the bar at the bottom, and on shortcuts. Text shows words, Dark and Light show pictures of the keys.
- **Gamepad buttons:** in the bar at the bottom, on gamepad shortcuts, and while arranging overlays. `Text` shows words. `Auto` takes the Quest ones in VR, the PlayStation 4 ones for a PlayStation gamepad and the Xbox One ones for the rest. The others are `Xbox Series`, `Xbox One`, `Xbox 360`, `PlayStation 5`, `PlayStation 4`, `PlayStation 3`, `Switch`, `Steam Deck`, `Quest` and `Vive`, and a second set from another artist for three of them: `Xbox One (Xelu)`, `Xbox 360 (Xelu)` and `PlayStation 4 (Xelu)`.

The first time a theme is used, its pictures are downloaded from this repository to `DrawerUI/icons/built-in`.

#### Icons that work in every theme

A script picks its tabs' names and emoji, the user picks the theme. A tab gets a picture in all of them if either its `Name` or its `Icon` is in this list. Otherwise it keeps its emoji, which stands out next to the others.

| Names | Emoji |
| --- | --- |
| Home, Main, General | 🏠 🏡 |
| Favorites | ⭐ |
| Settings, Config, Options | 🛠 ⚙️ 🔧 🔨 |
| Overlays, Stats | 📊 📈 |
| Logs, Console | 📜 📄 📋 |
| Profiles, Configs | 👤 💾 📁 |
| Sounds, Audio, Music | 🔊 🎵 🎶 |
| Layout | 🧩 |
| Controls | 🎛 |
| Colors, Theme, Themes | 🎨 |
| Text, Notes | 📝 |
| Feedback, Notifications | 🔔 |
| HUD, Overlay demo | 🔲 |
| Pins | 📌 |
| Visuals, Visual, ESP, Render | 👁️ 👀 |
| Combat, PvP, Fight | ⚔️ 🗡️ 🔫 |
| Aimbot, Aim | 🎯 |
| Movement, Speed | 🏃 ⚡ |
| Teleport, Teleports, Locations | 📍 🌀 |
| World, Map, Environment | 🌍 🌎 🌏 🌐 🗺️ |
| Farm, Farming, Auto farm | 🌾 🌱 🌿 |
| Items, Inventory, Backpack | 🎒 |
| Shop, Store | 🛒 🛍️ 💰 |
| Vehicle, Vehicles, Cars | 🚗 🚙 🏎️ |
| Misc, Other, Extra | 📦 |
| Info, About, Credits | ℹ️ ❓ |
| Player, Character, LocalPlayer |  |
| Players | 👥 |
| Tools, Utility, Utilities |  |
| Game, Games | 🎮 🕹️ |
| Executor, Terminal, Code | ⌨ 💻 |
| Script hub, Scripts, Hub |  |

Capitals, spaces and punctuation in the name don't matter. If your tab's name isn't there, choose the emoji of the closest one:

```lua
Window:AddTab({ Name = "Gun mods", Icon = "🎯" }) -- not in the list, but its emoji is: the picture of Aimbot
```

The same goes for the apps on the bar in [VR](#vr). An `Icon` is always one emoji. Image IDs don't work there; the user can add pictures of their own as a theme.

#### Your own icons

To make your own theme, make a folder in the executor's workspace folder with `.png` or `.jpg` files in it, then press "Look for new icons":

- `DrawerUI/icons/tabs/My theme`: files named after tabs, such as `Settings.png` and `Combat.png`. `Home.png` also counts for every tab with 🏠.
- `DrawerUI/icons/keys/My theme`: files named after keys, such as `Q.png`, `5.png`, `F1.png`, `Ctrl.png`, `Shift.png`, `Alt.png`, `Esc.png`, `Enter.png`, `Up.png`, `PageUp.png`, `LeftBracket.png` and `Backquote.png`: the names in Roblox's `Enum.KeyCode`. The mouse's buttons are `LeftClick`, `RightClick` and `MiddleClick`. A key that isn't there shows as a word.
- `DrawerUI/icons/buttons/My theme`: `A`, `B`, `X`, `Y` (or `Cross`, `Circle`, `Square`, `Triangle`), `LB`, `RB`, `LT`, `RT` (or `L1`, `R1`, `L2`, `R2`), `L3`, `R3`, `Up`, `Down`, `Left`, `Right`, `D-pad`, `Left stick`, `Right stick`. The ones that aren't there come from the Automatic theme.

A `pack.json` in the folder is only needed for files with other names, Roblox image IDs, or white pictures that should get the color of the text:

```json
{
	"A": "my cross.png",
	"B": 123456789,
	"Tint": true
}
```

Pictures need an executor with `listfiles` and `getcustomasset`. Without them there are emoji and words.

### Sounds

The panel makes a sound when it opens and closes, for buttons, tabs, switches and sliders, and for toasts and questions. The user turns them off or changes the volume in the Settings tab, and picks another sound for each effect in the Sounds tab: one from the list, `None`, or their own. The 🔊 button next to a volume slider plays the picked sound, and the one on each sound in an open list plays that one without picking it. On a gamepad, Y (Triangle) does. Their own are Roblox sound IDs or links pasted there, or `.mp3`, `.ogg` and `.wav` files in `DrawerUI/sounds` in the executor's workspace folder. A private sound from someone else's account doesn't play; the panel says so.

A sound pack changes all of them at once. It is a folder in `DrawerUI/sounds` with a `pack.json` that says which sound is for what, such as `DrawerUI/sounds/My pack/pack.json`:

```json
{
	"Click": "pop.mp3",
	"Open": "whoosh long.ogg",
	"Error": 123456789,
	"Message": "Ping",
	"Tab": "None"
}
```

Each is a file in the pack's folder, a Roblox sound ID, a name from the list, or `None`. To give one its own volume, 0 to 200 percent, write `"Click": { "Sound": "pop.mp3", "Volume": 80 }`. A pack with only IDs and names needs no sound files. What isn't in the `pack.json`, or can't be found, is silent. Without a `pack.json`, files named after the effects count (`Click.mp3`, `Open.ogg`), and the other effects keep their defaults.

The user picks it at the top of the Sounds tab. The lists below it then show the pack's files instead of the built-in sounds. An effect the user picked a sound for keeps that. To share a pack, share the folder.

Every effect has a volume slider too, on top of the volume of everything in Settings. It follows the pack's volume until you move it. **Save to the pack's pack.json** writes the sounds and volumes as they are now into the pack that is picked, and copies files from elsewhere into it. It asks first, and doesn't touch a `pack.json` that it can't read.

**Even volume**, a switch in the same tab that is on at first, makes packs and the user's own sounds equally loud, however loud their files are. It plays each new sound once, too quiet to hear, to measure it. Slider ticks and `Hover` stay quieter than the rest, and the sounds from the list are left as they are.

Packs and files need an executor with `listfiles` and `getcustomasset`.

A script can start with other sounds, or with none:

```lua
Sounds = { Open = 123456789, Click = "Pop", Tab = "None" } -- an ID, a name from the list, or a file in DrawerUI/sounds
Sounds = false -- off until the user turns them on
```

The effects are `Open`, `Close`, `Click`, `Tab`, `On`, `Off`, `Slide`, `Hover` (the mouse or the gamepad moves onto a control; silent if left out), `Message` (also when a question shows up), `Ok` and `Cancel` (its answer), and `Error`.

#### Sounds of your script

`AddSound` is for sounds your script plays itself, such as a hitmarker:

```lua
local HitSound = Main:AddSound({ Name = "Hit sound", Default = "Ping", Flag = "hitSound" })
HitSound:Play() -- where your script notices a hit
```

It puts a list of sounds with a volume slider in your tab, and plays what the user picks. It has the 🔊 buttons too. The list has the same sounds as the Sounds tab: the built-in ones or the files of the sound pack that is picked, and the user's own. `Volume` is what the slider starts at, in percent (100). The switch and the volume of the panel's sounds don't change it, so the user can turn off the clicks and still hear hits. Calling `Play` again starts the sound over. `pack.json` is only for the panel's own effects.

The built-in sounds are `Click`, `Soft click`, `Bright click`, `Metal click`, `Switch`, `Tick`, `Select`, `Pop`, `Whistle`, `Snap`, `Ping`, `Sweep`, `Swipe`, `Paper`, `Whoosh`, `Delete`, `Notification` and `Low notification`.

## Controls

| Method | Options, besides `Name` |
|---|---|
| `AddToggle` | `Default`, `Shortcut` (a box next to the switch, with a key that flips it: `{ Default, Pad, VR }`, as for `AddKeybind`, or `{}` to start without any. Saved as `<Flag>.key`) |
| `AddSlider` | `Min`, `Max`, `Default`, `Increment` (default 1; `0`: no steps, best with a `Format` that rounds what is shown), `Suffix`, `Format(value)` (returns the text to show; the plain number shows while it is edited), `Presets` (a list of one-click values), `Live` (`false`: applies when let go) |
| `AddRangeSlider` | a slider with two ends. Its value is a list, `{ low, high }`. `Min`, `Max`, `Default` (`{ 20, 80 }`; all of it if left out), `Increment`, `Suffix`, `Format`, `Live` |
| `AddDropdown` | `Options`, `Default`, `Placeholder` (adds a first choice whose value is `""`) |
| `AddMultiDropdown` | `Options`, `Default` (a list) |
| `AddTextbox` | `Default`, `Placeholder`, `MaxLength`, `Rows` (several lines), `Live` (`false`: applies on Enter or when left), `Code` (`true`: in a font where all characters are as wide) |
| `AddColorPicker` | `Default` (a `Color3`) |
| `AddPalette` | `Default` (a list of `Color3`), `Max` (12) |
| `AddKeybind` | `Default` (an `Enum.KeyCode`, `Enum.UserInputType.MouseButton2`, or text like `"Alt+Shift+T"`, `"MouseButton2"` or `"None"`), `Pad` (gamepad buttons that do the same, such as `"ButtonL2"` or `"ButtonL1+ButtonX"`; `"None"` if left out), `VR` (the same for the VR controllers; `Pad` if left out), `Pressed` and `Released` (run when it goes down and up). Its value is the text. `:IsHeld()` tells whether it is down now, on any of them. Keyboard, gamepad and VR controllers are separate, and the box shows and sets the one in use: VR's with a headset on, the gamepad's while the panel is used with one, else the key. To set the left mouse button, click the box, then click it again. The buttons are saved as `<Flag>.pad` and `<Flag>.vr`. A key without Shift, Ctrl or Alt also works while one of those is held. |
| `AddSound` | `Default` (a name from the [built-in sounds](#sounds-of-your-script), a Roblox sound ID, or a file in `DrawerUI/sounds`; `"Ping"` if left out), `Volume` (percent, 0 to 200; 100 if left out). `:Play()` plays it, unless it is greyed out. Its value is what the user picked, or `""` for the default. The volume is saved as `<Flag>.volume`. |
| `AddButton` | `Callback` (may yield: shows a spinner, then ✅ or ❌), `Progress` (`true`: a bar and a percentage instead of the spinner; `Callback` gets a function that sets them, from 0 to 1), `Confirm` (a question to answer first) |
| `AddBox` | `Text`: a dark box for longer text, or a function returning it. `End = true`: scrolls to its end when it gets longer |
| `AddLabel(text, options)` | text, or a function returning it |
| `AddLog()` | the log viewer, if you want it outside its own tab |
| `AddRow(options)` | returns a row; controls added to it go side by side, and wrap when it is too narrow |
| `AddGroup` | `Open` (`true`: starts unfolded). Returns a group with the same `Add…` methods: a click on its name folds its controls away or shows them again. It stays as the user left it. The search looks inside too. `Disabled` greys out all of it, and `Hidden` hides it. It can be in another group, but not in a row. |

`Options` are values (text or numbers), or `{ value, text }` pairs: `Options = { { "a", "Option A" }, { "b", "Option B" } }`.

Everything but the log takes `Info` (a tooltip, marked with (i)) and `Disabled` (`true`, or a function that greys the control out while it returns true). `Hidden` works the same way, but takes the control away. The ones with a value take:

- `Callback(value)`: runs on every change, and once at the start if a saved value replaced the default.
- `Flag`: the name to save the value under. Without it the value isn't saved.

They return an object with `:Get()` and `:Set(value)`.

A dropdown's options can change later, for a player list for example: `Dropdown:SetOptions({ "a", "b" }, value)`. It picks `value` if you give one, else the saved or current value, or takes the first option if that isn't in the list.

## Profiles

`Window:AddProfilesTab()` lets the user keep several sets of settings and switch between them. A new profile starts as a copy of the current one. Every change is saved to the profile in use, so there is no save button. Switching changes every control first, then runs the `Callback` of each one whose value changed.

A profile holds every control with a `Flag`. The panel's own theme, size, sounds and layout, and the overlays, are the same in all of them. Reset works on the current profile, and on the panel's look. The one called Default is always there, and holds the settings from before you added profiles.

The tab also exports the current profile as a config, to the clipboard or to `DrawerUI/<title> settings.json` (over the last export). Importing one adds it as a new profile and switches to it, so nothing is overwritten. A config from another script is refused.

## Saving

A store is `{ Load = () -> saved?, Save = (saved) -> () }`, and both may yield. `Load` also runs before each save: with two Roblox windows open, each adds its own changes to what the other saved. Two are included: `DrawerUI.FileStore(name)` writes `DrawerUI/<name>.json` in the executor's workspace folder, and `DrawerUI.AttributeStore(instance, attribute)` needs no executor. A file that was cut off by a crash is copied to `DrawerUI/<name>.broken.json`, and a new one is made.

For your script's own data, `DrawerUI.Storage.Get(key, default)`, `.Set(key, value)` and `.Remove(key)` keep JSON values in `DrawerUI/storage.data.json`. Every script using this library shares that file, so start your keys with your script's name.

## Auto load

With `AutoLoad`, the Settings tab gets a switch that runs your script again when the game teleports the player to another place or server. It is off until the user turns it on, and greyed out in an executor without `queue_on_teleport`. Give it the link your script is loaded from, or code that runs a file in the executor's workspace folder:

```lua
AutoLoad = "https://example.com/my-script.lua"
AutoLoad = 'loadstring(readfile("my-script.lua"))()'
```

It doesn't start the script when the player joins a game themselves. For that, put the script in the executor's autoexec folder, if it has one. The last used profile and all settings load by themselves either way.

## Executor or Studio

The window goes in `gethui()`, or `CoreGui` if the executor has no `gethui`. Neither is open to a normal LocalScript. To use it in Studio, put `dist/DrawerUI.lua` in a ModuleScript, `require` it, and pass `Parent = Players.LocalPlayer.PlayerGui` and an `AttributeStore`.

## For AI assistants

### A prompt to give your AI: new script

Copy this into your AI chat and fill in the last three lines. If your AI can't open links, paste this whole README after the prompt.

```text
Write a Roblox script (for an executor) that uses the roblox-drawer-ui library for its menu.
First read https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/README.md, mainly the "For AI assistants" section.
- Start from its starter template and keep the loadstring line exactly as the template has it.
- Keep all the built-in tabs from the template (Favorites, Layout, Overlays, Logs, Profiles, Sounds, Settings). They already let me collect my favorite controls in one tab, change the panel's shape, theme, gradients and rainbows, background image, icons, size, sounds and key, save themes, move, resize and restyle the overlays, choose where they are in VR and how large, and save several sets of settings, so don't build your own versions of those.
- Follow every rule in its Rules list: its own Title, FileStore name and ToggleKey, a Flag on every setting, grey out what a switch turns off with Disabled, hide the options of a mode that isn't picked with Hidden, call apply() at startup and on change, clean up when the window is destroyed.
- Put every option the script has in the panel, each with a sensible default. In a long tab, put what belongs together in an AddGroup.
- Make every key the script uses an AddKeybind, and give each a gamepad button too with Pad, so I can play with either. VR controllers count as a gamepad without a D-pad.
- The menu and the overlays already work in VR. Don't build a VR version of them, nor anything that blocks the game's sticks while the menu is open. Only the script's own code that reads the sticks, for example to turn the camera, must do nothing while Window:IsOpen() is true.
- If the script plays sounds, such as a hit sound, make each one an AddSound, so I can pick another one.
- If there is something worth seeing while playing (a counter, a status), show it in an overlay.
- If I give the script's link or file below, set AutoLoad in CreateWindow the way the README's "Auto load" section shows, else leave AutoLoad out.
- Give me the whole script in one code block.

The game, and whether I play it in VR: <name or link, VR or not>
It should: <what you want it to do>
The script's link, or its file in my executor's workspace folder: <link, file name, or none>
```

### A prompt to give your AI: update an old script

For a script that already uses this library. Copy this into your AI chat, fill in the link if there is one, and paste your whole script after it. If your AI can't open links, paste this README too.

```text
Update my Roblox script below to the newest version of the roblox-drawer-ui library.
First read https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/README.md, mainly the "For AI assistants" section.
- Change the line that loads the library to exactly the one in the README's starter template. If the library is pasted into the script instead, replace that copy with the line.
- Go through the README's "Changes that need edits" list and fix everything in it that applies.
- Don't lose my saved settings: keep the FileStore name, and every Flag and Default, as they are.
- Don't combine separate minimum and maximum sliders into an AddRangeSlider, as that loses their saved values. List them at the end, so I can decide.
- Add the built-in tabs it doesn't have yet, where the template has them: Favorites before the script's own tabs, then last Layout, Overlays, Logs, Profiles, Sounds, Settings.
- If the script has its own controls for the panel's theme, rainbow, background image, icons, size, position or key, or for the look or place of an overlay, its own config or profile saving, or its own FPS counter, status window, on-screen keyboard, menu sounds, VR menu or hand menu, or code that blocks the game's sticks while the menu is open, replace them with the built-in tabs and overlays. Tell me which saved values that loses, if any.
- If the script reads the sticks itself, for example to turn the camera, keep that, but make it do nothing while Window:IsOpen() is true.
- Give every setting a Flag, or profiles and saving will skip it.
- In a tab with more than about eight controls, put what belongs together in an AddGroup, with Open = true for what is needed often. Keep the names of groups it already has.
- Where options only make sense for one mode or choice, hide them the rest of the time with Hidden. Keep Disabled for what a switch nearby turns off.
- Add gamepad support: give every AddKeybind a Pad. If the script reads keys, mouse buttons or gamepad buttons itself, make those AddKeybinds too, with the old key as Default and the old gamepad button as Pad.
- If a Pad uses the D-pad, list it at the end with a suggestion that also works on VR controllers, which have none. Don't change its Default: I may be used to it.
- If the script plays sounds in the game, such as a hit sound, make each one an AddSound with the old sound ID as its Default, and remove its own Sound object, sound list and volume slider. Tell me which saved values that loses, if any.
- Use the library's default look: remove Mode, Edge, Tabs, TabSize, Theme, PadFocus, PadTabs, PadTabButtons and any gradient, rainbow, text outline, background image, icon, stick or VR option from CreateWindow if the script sets them.
- Fix anything that breaks the README's Rules list.
- If I give the script's link or file below, set AutoLoad in CreateWindow the way the README's "Auto load" section shows, else leave AutoLoad out.
- If the script calls queue_on_teleport itself to start again, remove that when you set AutoLoad.
- Don't change what the script does in the game.
- Give me the whole script in one code block, then a short list of what you changed, the gamepad button of each keybind, and anything I have to set again.

The script's link, or its file in my executor's workspace folder: <link, file name, or none>
My script:
<paste the whole script here>
```

### A prompt to give your AI: move a script from another UI library

For a script that uses a different menu, or one it draws itself. Copy this into your AI chat, fill in the link if there is one, and paste your whole script after it. If your AI can't open links, paste this README too.

```text
Move my Roblox script below from its current UI to the roblox-drawer-ui library.
First read https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/README.md, mainly the "For AI assistants" section and its "Moving from another library" table.
- First list every control the old menu has (name, type, default, range or options, what it does). Then make sure each one is in the new menu.
- Start from the README's starter template and keep its loadstring line exactly. Remove the old UI library, its loadstring line and any UI the script draws itself.
- Keep every key the script uses for its features, also mouse buttons and keys you hold, as an AddKeybind with the old key as its Default, and the old gamepad button as its Pad. If it had no gamepad button, pick one that VR controllers have too, so not the D-pad. Only the key that opened the old menu goes.
- Keep all the built-in tabs from the template (Favorites, Layout, Overlays, Logs, Profiles, Sounds, Settings). They replace the old menu's favorites, theme, saved themes, rainbow, background image, icon themes, menu key, menu sounds, config and profile pages, its settings for a watermark's look or place, and its VR or hand version of the menu, so don't port those.
- Make every sound the script plays in the game, such as a hit sound, an AddSound with the old sound ID as its Default. It replaces the old menu's list of sounds and volume slider for it.
- Move on-screen counters, watermarks and status text into overlays, notifications into Window:Toast, and useful print() lines into Window:Log.
- Turn the old menu's sections and group boxes into an AddGroup each, with Open = true unless it was folded.
- Controls that the old menu only showed for some choice or switch get a Hidden function that does the same. Ones it greyed out get Disabled.
- Keep the old names, defaults, ranges, increments and options. If the old library had flags, keep the same names.
- The one exception: combine a minimum and a maximum slider for the same thing into one AddRangeSlider, with the old two defaults as its Default. Make sure the script reads both ends from it.
- Follow every rule in the README's Rules list.
- If I give the script's link or file below, set AutoLoad in CreateWindow the way the README's "Auto load" section shows, else leave AutoLoad out.
- If the script calls queue_on_teleport itself to start again, remove that when you set AutoLoad.
- Don't change what the script does in the game.
- Give me the whole script in one code block, then the list of controls with where each one went, the gamepad button of each keybind, and anything that has no match.

The script's link, or its file in my executor's workspace folder: <link, file name, or none>
My script:
<paste the whole script here>
```

### Starter template

Every built-in tab, with one control as an example. Fill in the tabs in the middle.

```lua
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v1.95.0/dist/DrawerUI.lua"))()

local Window = DrawerUI:CreateWindow({
	Title = "My script", -- unique per script: running it again replaces the window with this title
	Version = "1.0",
	ToggleKey = "F6", -- pick one no other script uses
	Search = true,
	Store = DrawerUI.FileStore("my-script"), -- unique per script
	-- AutoLoad = "https://…", -- the link this script is loaded from, if it has one
	OnDestroy = function()
		-- The window is gone, or the script was run again: stop loops, disconnect events, undo changes to the game
	end,
})

local Enabled, Every
local function apply()
	-- Do the script's work from the controls' values. Runs at the start and after every change.
	Window:Log(if Enabled:Get() then `On, every {Every:Get()} s` else "Off")
end

Window:AddFavoritesTab() -- the controls the user gives a star

local Main = Window:AddTab({ Name = "Main", Icon = "🏠", Open = true })
Enabled = Main:AddToggle({ Name = "Enabled", Default = false, Flag = "enabled", Callback = apply })
Every = Main:AddSlider({
	Name = "Every", Min = 0.5, Max = 10, Increment = 0.5, Suffix = " s", Default = 1, Flag = "every", Callback = apply,
	Disabled = function() return not Enabled:Get() end, -- greyed out while the switch is off
})

Window:AddPerformanceOverlay({ Show = false }) -- the user can turn it on in the Overlays tab
Window:AddOverlay({ Name = "My script", Show = false, Text = function() return if Enabled:Get() then "On" else "Off" end })

-- The other built-in tabs, last
Window:AddLayoutTab() -- drawer or floating window, tab bar, sizes
Window:AddOverlaysTab() -- show and pin the overlays, and where they are in VR
Window:AddLogsTab()
Window:AddProfilesTab() -- several sets of settings: switch, export, import
Window:AddSoundsTab() -- pick the sound of each effect
Window:AddSettingsTab() -- theme, size, sounds on or off, key, reset

apply() -- once at the start
```

### Every control in one line

`Main` is a tab. A row, and the window itself, have the same methods.

```lua
local Switch = Main:AddToggle({ Name = "Switch", Default = true, Flag = "switch" })                    -- true / false
Main:AddToggle({ Name = "Fly", Flag = "fly", Shortcut = { Default = "F", Pad = "ButtonL1+ButtonY" } })  -- with a key next to it that flips it
Main:AddSlider({ Name = "Amount", Min = 0, Max = 100, Increment = 5, Suffix = "%", Default = 40, Flag = "amount" })
Main:AddSlider({ Name = "Speed", Min = 0.5, Max = 3, Increment = 0.25, Default = 1, Flag = "speed", Format = function(v) return v .. "x" end, Presets = { 1, 1.5, 2 } })
local Distance = Main:AddRangeSlider({ Name = "Distance", Min = 0, Max = 500, Increment = 10, Default = { 50, 200 }, Flag = "distance" }) -- Distance:Get()[1] and [2]
local Mode = Main:AddDropdown({ Name = "Mode", Options = { { "a", "Option A" }, { "b", "Option B" } }, Default = "a", Flag = "mode" }) -- "a" or "b"
Main:AddMultiDropdown({ Name = "Pick any", Options = { "x", "y", "z" }, Default = { "x" }, Flag = "picks" }) -- a list
Main:AddColorPicker({ Name = "Highlight", Default = Color3.fromHex("#ff6b6b"), Flag = "highlight" })   -- a Color3
Main:AddPalette({ Name = "Palette", Max = 8, Default = { Color3.new(1, 1, 1) }, Flag = "palette" })    -- a list of Color3
Main:AddKeybind({ Name = "Run key", Default = "Alt+Shift+R", Flag = "runKey", Pressed = function() Window:Toast("Pressed") end }) -- text
local Hold = Main:AddKeybind({ Name = "Hold to run", Default = "MouseButton2", Pad = "ButtonL2", Flag = "holdKey" }) -- Hold:IsHeld() in a loop is true while it is down
local HitSound = Main:AddSound({ Name = "Hit sound", Default = "Ping", Volume = 100, Flag = "hitSound" })  -- HitSound:Play() when it should be heard
Main:AddTextbox({ Name = "Name", Placeholder = "Anyone", MaxLength = 40, Flag = "name" })              -- text; Rows = 4 for several lines
Main:AddButton({ Name = "Run now", Callback = function() task.wait(1) Window:Toast("Done", "Success") end }) -- a spinner while it runs
Main:AddButton({ Name = "Collect all", Progress = true, Callback = function(progress) for i = 1, 10 do task.wait(0.2) progress(i / 10) end end }) -- a progress bar
Main:AddButton({ Name = "Clear", Confirm = "Really clear everything?", Callback = function() end })
Main:AddBox({ Name = "Result", Text = function() return "Any longer text" end })
Main:AddLabel(function() return if Switch:Get() then "It is on" else "It is off" end)
local Row = Main:AddRow() -- side by side
Row:AddToggle({ Name = "Left", Flag = "left" })
Row:AddToggle({ Name = "Right", Flag = "right", Info = "A tooltip", Disabled = function() return not Switch:Get() end })
local More = Main:AddGroup({ Name = "More options" }) -- folded until it is clicked; Open = true starts it unfolded
More:AddToggle({ Name = "Rarely used", Flag = "rare" })
Mode:SetOptions({ "c", "d" }) -- change a dropdown's options later
```

### Rules

- Load the library with the template's line. Don't paste the library into the script.
- Every script gets its own `Title`, `FileStore` name and `ToggleKey`. Two scripts with one title replace each other's window. Don't use `\` as the key (Roblox uses it), nor Escape (scripts can't take it over).
- Add all seven built-in tabs to every script: Favorites before its own tabs, the others after them. Leave one out only if the user asks. Don't build your own theme, menu key, menu size, menu sounds, config, profile or log page, and don't draw your own HUD: use `AddOverlay`.
- Leave `Mode`, `Edge`, `Tabs`, `TabSize`, `Theme`, `PadFocus`, `PadTabs`, `PadTabButtons` and the gradient, rainbow, text outline, background image and icon options out of `CreateWindow` unless the user asks for another look. Also `Handle`, `BlockSticks`, `IgnoreSticks`, `Keyboard`, `ChatKey`, `GripMoves`, `FloatInVR`, `Dashboard`, `DashboardDark`, `DashboardCurve`, `VROverlays`, `LookToShow`, `LookAngle`, `LookDelay`, `ShowOverlays`, `OverlaysKey`, `HandSize` and `ArmSize`: the user changes them in the menu.
- Give every setting a `Flag`, unique in the script. Without one it isn't saved, exported or part of a profile. Flags starting with `ui` belong to the panel.
- Use one `AddRangeSlider` for a minimum and a maximum of the same thing, not two sliders. In a script that already uses this library, leave an existing pair as it is unless the user agrees: combining it loses both saved values.
- Read the script's keys, mouse buttons and gamepad buttons only through `AddKeybind`, with `Pressed`, `Released` or `:IsHeld()`, or the `Shortcut` of an `AddToggle`, so the user can change them. Don't read them from `UserInputService` or `ContextActionService`.
- Give every `AddKeybind` a `Pad`, unique in the script. Games use most single buttons, and both would happen, so prefer two together, such as `"ButtonL1+ButtonX"`. For something held while aiming or moving, use one button that fits it, such as `"ButtonL2"`. Not `"DPadDown+ButtonR3"`, which opens the panel, nor `ButtonSelect` and `ButtonStart`, which are Roblox's. VR controllers have no D-pad, their triggers (`ButtonL2`, `ButtonR2`) click with the laser, and `"ButtonL3+ButtonR3"` opens the panel there. So where `Pad` has one of these, and the game is played in VR, give it other buttons there with `VR`. The `Shortcut` of a toggle takes the same.
- VR needs nothing from the script: the panel, overlays and messages show there, and the panel keeps the sticks from the game while it is open. Don't draw a menu or HUD on a part or a hand, and don't block the sticks for the menu. The one exception is a script that reads a stick itself, with `GetGamepadState` or `InputChanged`, for example to turn the camera: the panel can't keep that from it, so do nothing with the stick while `Window:IsOpen()`. Don't put anything of your own into `Window.Gui`: in VR, what shows isn't in it.
- If a feature needs to know where the player looks, use `workspace.CurrentCamera:GetRenderCFrame()`. In VR, the camera's `CFrame` leaves out the head's movements.
- Set `AutoLoad` only to a link or file the user gave you: don't make one up. With it, don't call `queue_on_teleport` yourself, or the script runs twice.
- Leave `Sounds` and `SoundVolume` out of `CreateWindow` unless the user asks for other sounds: don't make up sound IDs.
- Play the script's own sounds only through `AddSound` and `:Play()`, so the user can change them. Don't create `Sound` objects. As `Default`, use a name from the built-in sounds, or an ID the user or the old script has: don't make one up.
- In a tab with more than about eight controls, put the ones that belong together in an `AddGroup`. Use `Open = true` for what is needed often. Don't rename a group in an update: it would forget whether it was folded.
- Leave an overlay's look (`TextSize`, `Width`, colors and so on) at its defaults unless the user asks or the old script's differs. The user changes it in the Overlays tab, so don't add controls for it.
- Leave `PadToggle` out of `CreateWindow` unless the user asks for other buttons.
- Never rename a `Flag` or the `FileStore` name in an update: the user's saved value would be lost.
- A `Callback` runs on a change, and once shortly after the start if a saved value replaced the default. It doesn't run for a value that is still the default, so also call `apply()` once at the end of the script.
- Switching profiles, importing and reset run the `Callback` of every control that changes. So `apply()` must be safe to run many times: set things from the values, don't add to what is there, and don't start a second loop.
- Read values with `:Get()` when you need them, so a profile switch reaches running loops too. Don't keep copies.
- Saved and imported values are already checked against each control. Do check anything the script reads from the game.
- Clean up in the window's `OnDestroy`: loops, connections, highlights, changed properties. The library only removes its own. Don't use `Window.Gui.Destroying`: in many games it fires late, after the script's next run has started.
- Roblox shows its logo instead of a character that its fonts don't have. Common emoji work in names, icons and texts, but not the newest ones, nor symbols such as ✓, ✕, ▾ and ⓘ.
- Give every tab and app an `Icon`, and take its `Name` or its `Icon` from [the list of icons that work in every theme](#icons-that-work-in-every-theme). The user can pick another icon theme, and a tab that isn't in the list keeps its emoji there.
- If a `Text` function errors, its label shows ⚠ and the error. If a `Disabled` function errors, its control is greyed out. If a `Hidden` function errors, its control shows.
- Use `Disabled` for what the user can turn on again nearby, and `Hidden` for what makes no sense right now, such as the options of a mode that isn't picked.
- Keep `Text`, `Disabled`, `Hidden` and `Format` functions quick and without waiting. They run after every change, and an overlay's text also once a second.
- A button's `Callback` may wait or error: the button shows a spinner, and an error goes to a toast and the log. Errors in the other functions you give the library go to the log. So does a toast with the level `Warn` or `Error`: don't also write it with `Window:Log`. An error in the script's own loops and connections isn't noticed: catch it there with `pcall`, and show it with `Window:Toast(message, "Error")`. If a button's `Callback` takes several seconds and its steps can be counted, set `Progress = true` and call `progress(done / total)` after each step.
- Add `AddExecutorTab`, `AddScriptHubTab`, `AddApp`, `App` and `Side` only if the user asks for them.
- Don't use a textbox for passwords or keys: values are saved as plain text.

### Moving from another library

| There | Here |
|---|---|
| Window, tab | `CreateWindow`, `AddTab` |
| Section, group box | `AddGroup`, or a tab of its own |
| Toggle, checkbox | `AddToggle` |
| Slider | `AddSlider` |
| Range slider, or separate minimum and maximum sliders for one thing | `AddRangeSlider` |
| Dropdown; one with several choices | `AddDropdown`; `AddMultiDropdown` |
| Refreshing a dropdown's options | `Dropdown:SetOptions(options)` |
| Input | `AddTextbox` |
| Keybind | `AddKeybind`: its value is text like `"Ctrl+T"`, `"MouseButton2"` or `"MouseButton3"`, and `Pressed` runs once per press. |
| Gamepad button, VR controller button | `Pad` and `VR` of the same `AddKeybind` |
| VR menu, hand menu, HUD on a part, blocking the game's sticks while the menu is open | nothing to do: the panel and `AddOverlay` do that in VR, and the user moves and resizes it there. If the script itself reads a stick, skip that while `Window:IsOpen()` |
| Keybind in hold mode | the same, with `:IsHeld()` in the loop, or `Pressed` and `Released` |
| Keybind in toggle mode, or a key that switches a feature | `Shortcut` of its `AddToggle`. Only the key that opened the old menu is replaced by `ToggleKey`; if both used the same key, give `ToggleKey` another one. |
| Color picker | `AddColorPicker`. There is no transparency: add a slider for it. |
| Button, paragraph | `AddButton`, `AddLabel` or `AddBox` |
| Two columns | `AddRow` |
| Dependency box, or a control that shows only for some choice | `Hidden` on the group or control, a function that returns true while it shouldn't show |
| Notification | `Window:Toast(message, level, seconds)` |
| Watermark, FPS counter, keybind list | `AddOverlay`, `AddPerformanceOverlay` |
| Config or save manager | `Store` and `AddProfilesTab`, which also exports and imports |
| Auto load config | nothing to do: the last used profile loads by itself |
| `queue_on_teleport` for the script itself | `AutoLoad` |
| Theme manager, saved themes, background image, menu key, rainbow or gradient menu colors | `AddSettingsTab` |
| Menu sounds | nothing to do: the panel has its own, and `AddSoundsTab` changes them |
| Hit sound, kill sound and the like, with their list and volume | `AddSound`, and `:Play()` where the script plays it |
| A flags or options table (`Flags.x.Value`) | the control's `:Get()`, or `Window:Get("x")` |
| Unload, destroy | `Window:Destroy()`, and clean up in `OnDestroy` |

Settings saved by the other library aren't read. The user sets them once more, or you can pass them to `Window:ImportSettings({ flag = value })`.

### Changes that need edits

A script keeps the version in its loadstring line until you change that line. From 1.6 or older, that line has `main` in it and always loads the newest version: replace it with the template's. When you update, check these:

- **1.95:** none. New: tabs for the emoji on the keyboard, with one for those typed last.
- **1.94:** none, but the button that opens the panel no longer shows by itself: the user turns it on in Settings, or the script with `Handle = true`. Shortcuts have their own buttons for VR controllers, which start as the gamepad's (`VR` in `AddKeybind`). New: `PadTabButtons`, to switch tabs with LT / RT. `Shortcut` in `AddToggle`, for a key next to a switch. Replace an `AddKeybind` that only flips a switch with it, with `Flag = "<the keybind's Flag>"` in it to keep the saved key. The keyboard on the screen has all emoji.
- **1.93:** none, but check your tabs against the [icons that work in every theme](#icons-that-work-in-every-theme). New: `AddScriptHubTab`, to look through scripts and run them. Script windows: dragging a script by its own title works, their lists scroll in VR while the panel is closed, and they no longer stop the settings. 1.93.1 has pictures for the Executor and the Script hub in every icon theme, also on the bar in VR, and knows more emoji.
- **1.92:** none. New: the Executor tab puts what a script draws in a window of that size. 1.92.1 fixes the flickering with scripts that have tooltips.
- **1.91:** `AddRobloxTab` is gone. Roblox's main menu is a script of its own now, [roblox-xbox-menu](https://github.com/stevennuggets/roblox-xbox-menu): replace that line with `loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-xbox-menu/v1.0.0/dist/XboxMenu.lua"))().AddTo(Window)`. New: `AddApp`, for windows of your own.
- **1.90:** none. The main menu of `AddRobloxTab` has the layout, colors, times and camera of the old one. `City.rbxm` and `Space.rbxm` have to be made again: their trains and rings move in another way.
- **1.89:** none. The main menu of `AddRobloxTab` uses the old app's sounds instead of the panel's, from files.
- **1.88:** none. The main menu has all friends, favorites, ratings, settings and music, and its worlds have their terrain and their blue. `City.rbxm` and `Space.rbxm` need the skies as `.jpg` files now.
- **1.87:** none. The main menu of `AddRobloxTab` moves like the old one: pages, tiles and the camera. It can show the old worlds and the old avatar room, from files.
- **1.86:** none. New: `AddRobloxTab`, Roblox's main menu with other games, friends and the avatar editor.
- **1.85:** none. The lowest bar in VR tilts all windows together, not only the bar with the time.
- **1.84:** none. With "Dark around this menu", each window and the bar with the time can be tilted.
- **1.83:** none. With "Dark around this menu", a bar below the time moves all windows. The one below the panel moves only that.
- **1.82:** none. In VR, the [keyboard](#keyboard) can be moved, and is always in front of the windows.
- **1.81:** none. New: `DashboardCurve`, how much the windows in VR turn to the player. They do so less than before.
- **1.80:** none. The panel has its own settings in [VR](#vr). Both start with what was saved before.
- **1.79:** none. New: in VR with "Dark around this menu", the bar opens apps: tabs with `App = true` in `AddTab`. The first one is `AddExecutorTab`. Also `Code` for `AddTextbox` and `End` for `AddBox`.
- **1.78:** none. All tabs are in the panel again in VR. New: `Side` in `AddTab`, for a tab that gets a window of its own beside it. With "Dark around this menu", the windows are on a dome around the player, where each one can be moved and snaps to the others. `DashboardWindows` from 1.77 is gone.
- **1.77:** none. In VR with "Dark around this menu", windows beside the panel.
- **1.76:** none. New: in VR, "Dark around this menu" darkens the game and hides its UI while the panel is open. Options: `Dashboard`, `DashboardDark`.
- **1.75:** none. New: a [keyboard](#keyboard) on the screen for a gamepad and VR, for every text box and the chat. Options: `Keyboard`, `ChatKey`.
- **1.74:** none. New: a switch in the header, `||`, shows the tabs side by side in any window that is wide enough.
- **1.73:** none. In VR, a panel that is separate from Roblox's menus is a floating window unless the script or the user picked a `Mode`.
- **1.72:** none. New: in VR, holding the panel with both grips stretches it.
- **1.71:** none. New: in VR, a floating window that is separate from Roblox's menus can be up to twice as wide and high.
- **1.70:** none; `true` and `false` still work for `BlockSticks` and `IgnoreSticks`. New: they can be for one stick, `"Left"` or `"Right"`. In VR, the grip of either hand moves the panel, and no longer switches tabs, unless `GripMoves` is `false`.
- **1.69:** none, but overlays on a hand or arm now have to face the view for 2 seconds before they show. `LookDelay = 0` is as before. New: sliders for that, and for how far they can be turned away (`LookAngle`).
- **1.68:** none. Overlays on a hand or arm fade in and out as they are turned to the view and away.
- **1.67:** none. New: "Show overlays" in the Overlays tab turns all of them off, also with a shortcut. Options: `ShowOverlays`, `OverlaysKey`.
- **1.66:** none. Overlays on a hand or arm only show while turned to face the view, no longer when looked at from the side. The switch for it (`LookToShow`) is now called "Hide unless facing you".
- **1.65:** none. New: in VR, holding the grip while the laser is on the panel moves it.
- **1.64:** none. New: button pictures for the Quest and Vive controllers. In VR, `Auto` shows the Quest ones.
- **1.63.1:** none. In VR, clicks land where the dot is, also in a game that moves its camera between two frames.
- **1.63:** none. In VR, a panel separate from Roblox's menus opens and closes with an animation, and the laser stops at it.
- **1.62.1:** none. In VR, only one dot shows where the laser points at, not Roblox's too.
- **1.62:** none. New: the right stick scrolls the page, unless the game has the sticks too (`BlockSticks = false`) or they are off for the panel (`IgnoreSticks = true`). In VR, a dot shows where the laser points at.
- **1.61:** none. In VR, the overlays stay in their places while the panel is open, instead of being next to it. New: a place for each overlay, dragging them with the laser while arranging, and moving and tilting any of their boards.
- **1.60:** none. New: in VR, a bar below the panel to move and tilt it with the laser.
- **1.59:** none. New: "Hide unless looked at" (`LookToShow`) for overlays on a hand or arm. In VR, nothing hangs over the edge of the board any more, and what is moved there stays where it was on the screen.
- **1.58:** none. New: in VR, holding the trigger and dragging scrolls the page.
- **1.57:** none. New: in VR, the size of overlays on a hand or arm (`HandSize`, `ArmSize`; they start larger than before), and moving them there with the other hand. A floating window opens with an animation.
- **1.56:** none. In VR, overlays on a hand only show while one looks at it. New: on an arm, like a watch.
- **1.55:** none. Each game remembers its own place for pinned overlays in VR.
- **1.54:** none. New: a choice in the Overlays tab for where pinned overlays are in VR, and the option `VROverlays`.
- **1.53:** none. In VR, pinned overlays are fixed to the view while the panel is closed.
- **1.52:** `BlockSticks = false` alone no longer keeps the left stick from moving over the panel's controls: add `IgnoreSticks = true` for that. It has a setting too.
- **1.51:** none. The sticks are also kept from the game over a floating window that was opened with the mouse or the laser. New: a setting for that, and the option `BlockSticks`.
- **1.50:** none. New: in VR, the panel, the overlays and the messages float on a board of their own, so they stay when the menu button hides Roblox's menus. The user can switch that off in Settings; `FloatInVR = false` starts without it.
- **1.49.1:** none. Fix: in VR, an open panel kept the controls from the game while the board with the menus was folded away.
- **1.49:** none. New: works in [VR](#vr). Both sticks pressed at once open it there.
- **1.48:** none. New: a name that is cut off (`…`) slides by after a second with the mouse or a gamepad on it.
- **1.47:** none. The 🔊 button of a sound is next to its volume slider.
- **1.46:** none. Fixes: errors in a `Callback` that runs at the start, and in `OnToggle`, are in the log too; a store that takes long to save can't put older settings over newer ones.
- **1.45:** none. New: 🔊 buttons that play a sound without picking it, or Y on a gamepad.
- **1.44:** none, but toasts with the level `Warn` or `Error` are now also in the log: remove a `Window:Log` that wrote the same. New: errors in the script's functions are in the log.
- **1.43:** none. New: a button can show a progress bar (`Progress = true`), and B on a gamepad clears messages that stay.
- **1.42:** none. New: Y removes a gamepad shortcut. The menu keeps Y from the game while the gamepad is on a shortcut that has one.
- **1.41:** none. New: more icon themes, also for keys and the mouse.
- **1.40:** none. New: icon themes for the tabs and the gamepad's buttons. The buttons now show as pictures; Settings, Icons has Text for the words from before.
- **1.39:** none. New: favorites. Add `Window:AddFavoritesTab()` before the script's first `AddTab`.
- **1.38:** none. New: moving, resizing, pinning and hiding overlays with a gamepad. The menu keeps X and Y from the game while that is on.
- **1.37.1:** none. New: a saved theme called Default, which is the usual look.
- **1.37:** none. New: a background image for the panel, and saved themes that work in every script.
- **1.36.3:** none. Fix: after picking from a dropdown, a gamepad stays on it.
- **1.36.2:** none. Fixes: a click in one script's open panel no longer runs another script's left-click keybind, and names with `Info` stay readable with colored letters.
- **1.36.1:** none. The middle that overlays snap to is that of the whole screen, with Roblox's top bar.
- **1.36:** none. New: lines that show what a dragged overlay is lined up with.
- **1.35:** none. New: the panel slides out of the way while an overlay is dragged.
- **1.34:** none. New: `Hidden`, for controls that only show when they matter. The Overlays tab has one set of controls for all looks, and looks can be saved for every script.
- **1.33:** none. New: one look for all overlays at once, in the Overlays tab.
- **1.32:** none. New: moving gradients, shine, pulse, more rainbows, colors for each letter, and text outlines. An overlay's name now has the look of its text.
- **1.31:** none. New: gradients and a rainbow for the panel and for overlays, off at first. Overlays snap, can be resized with the mouse, and show their buttons only with the mouse on them.
- **1.30:** none. New: the user can change each overlay's look in the Overlays tab, and a script can set how it starts.
- **1.29:** none. New: `AddGroup`, for controls that fold away under a name.
- **1.28:** none. New: `AddSound`, for sounds the script plays itself.
- **1.27:** none. New: the left mouse button can be set for a keybind, with a second click on its box.
- **1.26:** none. A config exported to a file keeps the letters and signs of the script's title in its name now. If the title has any besides A to Z, 0 to 9, `-` and `_`, rename the old file to import it.
- **1.25:** none. New: `Ok` and `Cancel` sounds for the answer to a question. They are silent with a `pack.json` that doesn't have them yet.
- **1.24:** none. New: a volume for each sound effect, and saving them to a sound pack.
- **1.23:** none. With a sound pack, the lists in the Sounds tab show its files.
- **1.22:** none. The user's own sounds and packs play equally loud. The user can turn that off.
- **1.21:** none. What a `pack.json` leaves out is silent now, not the default sound.
- **1.20:** none. New: a sound pack can have a `pack.json`.
- **1.19:** none. New: sound packs in the Sounds tab.
- **1.18:** none. The panel makes sounds now, which the user can turn off in Settings. New: `AddSoundsTab`; add it before `AddSettingsTab`.
- **1.17:** none. New: `AutoLoad`. If the script calls `queue_on_teleport` to start itself again, use this instead.
- **1.16:** none. Controls that `OnDestroy` changes are no longer saved. `Confirm` opens a closed panel while it asks.
- **1.15:** none. New: `AddRangeSlider`.
- **1.14:** none. While the panel is open, both sticks are kept from the game.
- **1.13:** none. The panel opens and works while Roblox's own gamepad or `\` navigation is on.
- **1.11, 1.12:** none. New: every keybind also has gamepad buttons, with `Pad` as the default. Its box shows them while a gamepad is used.
- **1.10:** none. New: keybinds take mouse buttons, `Released` and `:IsHeld()`.
- **1.9:** none. The panel shows and frees the mouse cursor itself: remove code of your own that does so.
- **1.8:** none. The gamepad opens the panel with D-pad down + R3 instead of View, which Roblox uses for its own navigation. New: `PadToggle`.
- **1.7:** clean up in the `OnDestroy` option of `CreateWindow` instead of `Window.Gui.Destroying`. Switching profiles, importing and reset now change every control first and run the callbacks after, so a callback sees only new values.
- **1.6:** export and import moved from the Settings tab to the Profiles tab: add `Window:AddProfilesTab()` if the script doesn't have it.
- **1.5:** none. New: `AddProfilesTab`, `SetOptions`.
- **1.4:** a button's `Confirm` is the question shown in a dialog, not the button's text for a second press. Change "Press again to reset" to "Really reset?". With `Pages = false`, sections start collapsed: add `Open = true` to a tab to start it expanded.
- **1.3:** a keybind's value is text such as `"T"` or `"Ctrl+T"`, not an `Enum.KeyCode`: use `:Get()` without `.Name`.

## Source

- `src/Config.luau`: theme tokens, palettes, stores, value checks
- `src/Sounds.luau`: the sound effects, and finding the sound of each
- `src/Images.luau`: finding the background image
- `src/Icons.luau`: the pictures on the tabs, and for keys and the gamepad's buttons
- `icons/`: those pictures, see [its credits](icons/CREDITS.md)
- `src/Builder.luau`: builds the instances
- `src/BuiltinTabs.luau`: the Layout, Overlays, Profiles, Sounds and Settings tabs
- `src/VR.luau`: what is different with a VR headset
- `src/Favorites.luau`: the Favorites tab and the stars
- `src/LongText.luau`: text that is cut off slides by
- `src/Cursor.luau`: shows and frees the mouse while a panel is open
- `src/Gamepad.luau`: moving over the controls with a gamepad
- `src/Keys.luau`: what opens the panel, what it keeps from the game, keybinds and recording them
- `src/Dome.luau`: where the windows in VR are around the player, and what they snap to
- `src/Shades.luau`: gradients, rainbows and text outlines
- `src/Overlays.luau`: the small windows over the game
- `src/Arrange.luau`: arranging them with a gamepad
- `src/Messages.luau`: toasts and questions
- `src/Logs.luau`: the log and its viewers
- `src/Profiles.luau`: switching, export and import
- `src/AutoLoad.luau`: running the script again after a teleport
- `src/Controller.luau`: the API, tweens, input, saving, cleanup

`node check.mjs` bundles them into `dist/DrawerUI.lua`, then runs every test and type check. It needs [lune](https://github.com/lune-org/lune), [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) and `luau-compile` from [luau](https://github.com/luau-lang/luau) on the PATH. GitHub runs it on every push.

To release: raise `Version` in `src/Config.luau`, run `node check.mjs` (it also puts the version in the download lines), commit, then push the commit together with a tag `v<version>`.
