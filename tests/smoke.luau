-- Opening, tabs, controls, saving and cleanup, through example.lua: lune run tests/smoke
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, services, root, bound, input, gui, files, printed, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.printed, h.genv
local run, key, click, is = h.run, h.key, h.click, h.is
local Enum = roblox.Enum

h.test(function()
	local TOGGLE, PANEL = "DrawerUI/Example/Toggle", "DrawerUI/Example/Panel"

	run("example.lua")
	local screen = root:find("DrawerUI_Example")
	local drawer, dim, handle = screen:find("Drawer"), screen:find("Dim"), screen:find("Handle")
	local pages = screen:find("Pages")

	-- open and close: button, key, outside click, Escape's menu, close button
	is(drawer.Visible, false, "closed at first")
	click(handle)
	is(drawer.Visible, true, "handle opens")
	is(drawer.AnchorPoint.X, 1, "slid in")
	is(handle.Visible, false, "handle hides")
	click(dim)
	is(drawer.Visible, false, "outside click closes")
	is(bound[PANEL], nil, "panel keys released when closed")
	key(TOGGLE, Enum.KeyCode.RightControl)
	is(drawer.Visible, true, "key opens")
	gui.MenuOpened:Fire()
	task.wait(0.05)
	is(drawer.Visible, false, "Roblox menu closes")
	click(handle)
	click(drawer:find("Close"))
	is(drawer.Visible, false, "close button closes")
	bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {}) -- twice before any tween ends
	bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {})
	bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {})
	task.wait(0.05)
	is(drawer.Visible, true, "still open after quick toggles")

	-- tabs
	is(pages:find("Main").Visible, true, "first tab selected")
	key(PANEL, Enum.KeyCode.E)
	is(pages:find("Visuals").Visible, true, "E: next tab")
	is(pages:find("Main").Visible, false, "old page hidden")
	key(PANEL, Enum.KeyCode.E)
	is(pages:find("Main").Visible, true, "wraps around")
	click(screen:find("Tabs"):find("Visuals"))

	-- controls
	local visuals = pages:find("Visuals")
	local row = visuals:find("Custom time of day")
	local toggle = row:find("Custom time of day")
	is(visuals:find("Time"):find("Disabled").Visible, true, "slider greyed out")
	click(toggle)
	is(visuals:find("Time"):find("Disabled").Visible, false, "switch enables slider")
	local hit = visuals:find("Time"):find("Hit")
	local press = { UserInputType = Enum.UserInputType.MouseButton1, Position = { X = 200 } }
	hit.InputBegan:Fire(press)
	is(services.Lighting.ClockTime, 12, "slider press")
	is(screen:find("Scroll").ScrollingEnabled, false, "page holds still during a drag")
	input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = { X = 999 } })
	is(services.Lighting.ClockTime, 24, "drag clamps")
	input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = { X = 100 } })
	is(services.Lighting.ClockTime, 24, "released")
	is(screen:find("Scroll").ScrollingEnabled, true, "page scrolls again")
	local value = visuals:find("Time"):find("Value")
	value.Text = "7.3h"
	value.FocusLost:Fire()
	is(value.Text, "7.5h", "typed value snaps")
	value.Text = "nonsense"
	value.FocusLost:Fire()
	is(value.Text, "7.5h", "bad text is put back")
	local quality = visuals:find("Quality")
	is(quality:find("High"), nil, "a dropdown's options are made when it opens")
	click(quality:find("Current"))
	is(quality:find("Menu").Visible, true, "dropdown opens")
	click(quality:find("High"))
	is(quality:find("Menu").Visible, false, "dropdown closes on a pick")
	is(printed[#printed], "Quality: High", "dropdown callback")
	click(visuals:find("Show"):find("Health"))
	is(printed[#printed], "Show: Names, Health", "chips callback")
	local box = visuals:find("Nickname"):find("Box")
	box.Text = string.rep("é", 25)
	task.wait(0.05)
	is(utf8.len(box.Text), 20, "text cut at MaxLength characters")
	local action = pages:find("Main"):find("Action")
	click(action)
	is(action:find("Spinner").Visible, true, "button busy")
	local before = #printed
	click(action)
	task.wait(0.6)
	is(#printed, before + 1, "a busy button ignores presses")
	is(action:find("Mark").Text, "✅", "button done")
	is(action:find("Spinner").Visible, false, "spinner gone")

	-- running it again: the old window goes, settings and state come back
	local oldConnections = input.InputChanged.Count()
	run("example.lua")
	is(#root.children, 1, "one window after a second run")
	is(input.InputChanged.Count(), oldConnections, "old connections gone")
	is(services.Lighting.ClockTime, 7.5, "callback gets the saved value")
	screen = root:find("DrawerUI_Example")
	is(screen:find("Drawer").Visible, true, "open state restored")
	is(screen:find("Pages"):find("Visuals").Visible, true, "tab restored")
	is(screen:find("Pages"):find("Quality"):find("Current").Text, "High  ▼", "dropdown restored")

	-- a store that fails to load must not be overwritten
	files["DrawerUI/example.json"] = "{broken"
	genv.DrawerUIWindows.Example:Destroy()
	files["DrawerUI/example.json"] = "{broken"
	local readfile = env.readfile
	env.readfile = function() error("in use") end
	local warned = 0
	env.warn = function() warned += 1 end
	run("example.lua")
	key(TOGGLE, Enum.KeyCode.RightControl)
	task.wait(0.7)
	is(files["DrawerUI/example.json"], "{broken", "unreadable file left alone")
	is(warned, 1, "and the user is told")
	env.readfile = readfile

	genv.DrawerUIWindows.Example:Destroy()
	is(#root.children, 0, "destroyed")
	is(next(bound), nil, "keys unbound")
	is(input.InputChanged.Count(), 0, "disconnected")
end)
