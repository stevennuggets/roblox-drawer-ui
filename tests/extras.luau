-- Gamepad, search, logs, toasts, overlays and palettes: lune run tests/extras
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, services, root, bound, input, gui, files, printed, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.printed, h.genv
local run, key, click, is = h.run, h.key, h.click, h.is
local Enum = roblox.Enum

h.test(function()
	local V2 = roblox.Vector2
	run("playground.lua")
	local screen = root:find("DrawerUI_drawer-ui playground")
	local drawer, scroll, tabs, pages, ring = screen:find("Drawer"), screen:find("Scroll"), screen:find("Tabs"), screen:find("Pages"), screen:find("Ring")
	local ALIAS = "DrawerUI/drawer-ui playground/"
	local Window = genv.DrawerUIWindows["drawer-ui playground"]
	local function pick(tab, name, option) click(h.open(pages:find(tab):find(name)):find(option)) end

	-- toasts
	local toasts = screen:find("Toasts")
	local function messages()
		local list = {}
		for _, child in toasts.children do
			if child.Name == "Toast" then table.insert(list, child:find("Message").Text) end
		end
		return table.concat(list, ",")
	end
	for i = 1, 7 do Window:Toast(`t{i}`) end
	is(messages(), "t3,t4,t5,t6,t7", "at most five, oldest go first")
	click(toasts:find("Toast"))
	is(messages(), "t4,t5,t6,t7", "a click dismisses")
	Window:Toast("stays", "Error", 0)
	is(toasts.children[#toasts.children]:find("Bar").Visible, false, "0 seconds: no timer")
	for _, child in table.clone(toasts.children) do if child.Name == "Toast" then child:Destroy() end end

	-- logs
	local logs = pages:find("Logs"):find("Lines")
	local function lines()
		local n = 0
		for _, child in logs.children do if child.Name == "Line" and child.Visible then n += 1 end end
		return n
	end
	is(lines(), 2, "logged at the start, and the error toast")
	Window:Log("a <b> & c", "Warn")
	is(string.find(logs.children[#logs.children].Text, "a &lt;b&gt; &amp; c", 1, true) ~= nil, true, "markup is shown, not parsed")
	Window:Log("other")
	pages:find("Logs"):find("Filter").Text = "warn"
	task.wait(0.05)
	is(lines(), 1, "filter by level")
	click(pages:find("Logs"):find("Copy"))
	is(string.find(env.clipboard, "WARN a <b> & c", 1, true) ~= nil and string.find(env.clipboard, "INFO other", 1, true) ~= nil, true, "copy takes every line, as plain text")
	pages:find("Logs"):find("Filter").Text = ""
	for i = 1, 510 do Window:Log(i) end
	task.wait(0.05)
	is(lines(), 500, "at most 500 lines")
	click(pages:find("Logs"):find("Clear"))
	is(lines(), 0, "cleared")

	-- search
	click(screen:find("Handle"))
	local query = screen:find("Query")
	query.Text = " DROPDOWN "
	task.wait(0.05)
	is(pages:find("Controls").Visible, true, "section with a match shows")
	is(pages:find("Dropdown").Visible, true, "matching control shows")
	is(pages:find("Row").Visible, false, "others don't")
	is(pages:find("Settings").Visible, false, "nor sections without a match")
	query.Text = "settings"
	task.wait(0.05)
	is(pages:find("Settings"):find("Theme").Visible, true, "a section's name matches all its controls")
	query.Text = "zzz"
	task.wait(0.05)
	is(screen:find("NoMatches").Visible, true, "no matches")
	click(tabs:find("Text"))
	is(query.Text, "", "picking a tab ends the search")
	is(pages:find("Row").Visible and not pages:find("Controls").Visible, true, "back to one page")

	-- overlays
	local mine, fps = screen:find("My overlay"), screen:find("Performance")
	is(mine.Visible and not mine:find("Controls").Visible, true, "shows with the panel, without its buttons")
	mine.MouseEnter:Fire()
	is(mine:find("Controls").Visible, true, "until the mouse is on it")
	is(mine:find("Text").Text, "Hello from my script\nCounted to 0", "overlay text")
	pages:find("Overlay demo"):find("Box").Text = "New"
	task.wait(0.05)
	is(mine:find("Text").Text, "New\nCounted to 0", "follows a change at once")
	local pinSwitch
	for _, row in pages:find("Overlays"):find("Show and pin"):GetDescendants() do -- one for each overlay
		if row.Name == "Row" and row:find("My overlay") then pinSwitch = row:find("Pinned") end
	end
	local unpinned, off = mine:find("Pin").TextColor3, pinSwitch:find("Knob").Position.X.Offset
	click(mine:find("Pin"))
	local pinned = mine:find("Pin").TextColor3
	click(pinSwitch:find("Pinned"))
	is(pinned ~= unpinned and mine:find("Pin").TextColor3 == unpinned, true, "its button follows the switch")
	click(mine:find("Pin"))
	is(pinSwitch:find("Knob").Position.X.Offset > off, true, "the switch in the Overlays tab follows")
	click(screen:find("Close"))
	is(mine.Visible, true, "pinned: stays when the panel closes")
	is(mine:find("Controls").Visible or mine.Active, false, "without buttons, and clicks go through")
	is(fps.Visible, false, "unpinned: goes")
	is(h.frame.Count(), 1, "nothing measured while hidden")
	click(screen:find("Handle"))
	is(h.frame.Count(), 3, "measuring while shown, and the cursor is kept visible")
	for _ = 1, 9 do h.frame:Fire(0.01) end
	h.frame:Fire(0.11)
	task.wait(1.1)
	is(fps:find("Text").Text, "FPS: 50\nFrame: 20.0 ms\nSlowest: 110.0 ms\nMemory: 1234 MB", "frame times")
	mine.fake.AbsolutePosition = V2.new(12, 12)
	mine.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(20, 20, 0) })
	input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(320, 220, 0) })
	input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	is(mine.Position, roblox.UDim2.fromOffset(308, 212), "dragged, and snapped to the side of the other one")
	screen:find("Dim").Activated:Fire({ Position = roblox.Vector3.new(900, 600, 0) })
	is(drawer.Visible, true, "letting go of a dragged overlay doesn't close the panel")
	task.wait(0.3) -- a click right after a drag is ignored
	screen:find("Dim").Activated:Fire({ Position = roblox.Vector3.new(20, 20, 0) })
	task.wait(0.05)
	is(drawer.Visible, true, "nor does a click on one")
	click(fps:find("Hide"))
	is(fps.Visible, false, "hidden with its own button")
	is(h.frame.Count(), 2, "and not measured any more")

	-- palette
	local palette = pages:find("Palette (click a swatch to edit, × removes, + adds)")
	local function swatches()
		local list = {}
		for _, child in palette:find("Swatches").children do if child.Name == "Swatch" then table.insert(list, child) end end
		return list
	end
	is(#swatches(), 3, "three colors")
	click(palette:find("+"))
	is(#swatches(), 4, "one added")
	is(palette:find("Picker").Visible, true, "and open for editing")
	palette:find("Value").Text = "#102030"
	palette:find("Value").FocusLost:Fire()
	is(swatches()[4].BackgroundColor3, roblox.Color3.fromHex("#102030"), "edited")
	click(swatches()[1])
	click(palette:find("Remove"))
	is(#swatches(), 3, "removed")
	is(swatches()[3].BackgroundColor3, roblox.Color3.fromHex("#102030"), "the right one")
	is(palette:find("Picker").Visible, false, "picker closes")

	-- all of it comes back
	task.wait(0.6)
	run("playground.lua")
	screen = root:find("DrawerUI_drawer-ui playground")
	drawer, scroll, tabs, pages, ring = screen:find("Drawer"), screen:find("Scroll"), screen:find("Tabs"), screen:find("Pages"), screen:find("Ring")
	palette = pages:find("Palette (click a swatch to edit, × removes, + adds)")
	is(#swatches(), 3, "palette restored")
	local restored
	for _, child in screen:find("Root").children do if child.Name == "My overlay" then restored = child end end
	is(restored.Position, roblox.UDim2.fromOffset(308, 212), "overlay position restored")
	is(screen:find("Performance").Visible, false, "hidden overlay stays hidden")

	-- gamepad. The stand-in has no layout, so give the controls places: one row each.
	click(screen:find("Close"))
	is(gui.GuiNavigationEnabled, true, "Roblox's navigation left alone while closed")
	local function pad(action, code, state, x, y)
		local on = bound[ALIAS .. action]
		if action == "Panel" then input.held[code] = state ~= Enum.UserInputState.End end
		return on and on.fn("", state or Enum.UserInputState.Begin, { KeyCode = code, Position = roblox.Vector3.new(x or 0, y or 0, 0), UserInputType = Enum.UserInputType.Gamepad1 })
	end
	local function tap(code)
		pad("Panel", code)
		h.frame:Fire(0.016)
		pad("Panel", code, Enum.UserInputState.End)
		h.frame:Fire(0.016)
		task.wait(0.05)
	end
	click(tabs:find("Controls"))
	local controls = pages:find("Controls")
	local function spot(object, x, y, width, height)
		object.fake.AbsolutePosition, object.fake.AbsoluteSize = V2.new(x, y), V2.new(width, height)
	end
	drawer.fake.AbsolutePosition, drawer.fake.AbsoluteSize = V2.new(660, 0), V2.new(340, 700)
	scroll.fake.AbsolutePosition, scroll.fake.AbsoluteSize = V2.new(712, 98), V2.new(288, 570)
	local switch = controls:find("A switch"):find("A switch")
	local slider = controls:find("Slider (greyed out while the switch is off)"):find("Slider (greyed out while the switch is off)")
	local dropdown = controls:find("Dropdown"):find("Current")
	spot(switch, 720, 200, 260, 40)
	spot(slider, 720, 240, 260, 60)
	spot(dropdown, 720, 320, 260, 34)
	for index, name in { "X", "Y", "Z" } do spot(controls:find("Multi-select (also needs the switch)"):find(name), 720 + index * 40, 400, 30, 28) end
	spot(controls:find("Next to it"):find("Action"), 880, 200, 100, 34)
	local presets = controls:find("Slider with presets")
	spot(presets:find("Hit"), 720, 500, 260, 20)
	spot(controls:find("Range"):find("Range"), 720, 560, 260, 40)
	for index, name in { "1x", "1.5x", "2x" } do spot(presets:find(name), 720 + index * 40, 530, 30, 28) end
	local flips = controls:find("With a shortcut")
	spot(flips:find("Switch"), 720, 430, 182, 30)
	spot(flips:find("Key"), 902, 431, 64, 28)
	spot(controls:find("Shortcut (click to rebind)"):find("Key"), 860, 460, 116, 28)
	spot(controls:find("More options (click to unfold)"):find("Heading"), 720, 610, 260, 34)
	for _, object in controls:find("Long names that slide"):GetDescendants() do if object:IsA("GuiObject") then spot(object, 720, 660, 260, 34) end end
	for index, name in { "Minimize", "Fade", "Full", "Close" } do spot(screen:find(name), 840 + index * 32, 10, 28, 28) end
	spot(screen:find("Query"), 670, 56, 320, 34)
	for index, button in tabs.children do if button.ClassName == "TextButton" then spot(button, 666, 60 + index * 40, 40, 38) end end
	local function on(object) return ring.Position.X.Offset == object.AbsolutePosition.X - 660 and ring.Position.Y.Offset == object.AbsolutePosition.Y and ring.Visible end

	is(table.find(bound[ALIAS .. "Pad"].keys, Enum.KeyCode.ButtonSelect), nil, "View is left to Roblox's navigation")
	is(pad("Pad", Enum.KeyCode.DPadDown), Enum.ContextActionResult.Pass, "D-pad down alone is the game's")
	is(drawer.Visible, false, "and doesn't open")
	input.held = { [Enum.KeyCode.DPadDown] = true }
	is(pad("Pad", Enum.KeyCode.ButtonR3), Enum.ContextActionResult.Sink, "with R3 it is the panel's")
	input.held = {}
	h.frame:Fire(0.016)
	is(drawer.Visible, true, "D-pad down + R3 opens")
	is(string.find(h.hintsIn(screen:find("Hints")), "D-pad down + R3", 1, true) ~= nil, true, "hint names the combination")
	is(gui.GuiNavigationEnabled, false, "Roblox's navigation off while open")
	is(on(switch), true, "starts on the page's first control")
	is(string.find(h.hintsIn(screen:find("Hints")), "LB / RB", 1, true) ~= nil, true, "hints name the gamepad's buttons")
	tap(Enum.KeyCode.ButtonA)
	is(slider.Parent:find("Disabled").Visible, true, "A flips the switch")
	tap(Enum.KeyCode.DPadDown)
	is(on(dropdown), true, "down skips the greyed out slider")
	tap(Enum.KeyCode.DPadUp)
	tap(Enum.KeyCode.ButtonA)
	tap(Enum.KeyCode.DPadDown)
	is(on(slider), true, "down")
	local before = slider:find("Value").Text
	tap(Enum.KeyCode.DPadRight)
	is(tonumber(string.match(slider:find("Value").Text, "%d+")), tonumber(string.match(before, "%d+")) + 5, "right moves the slider a step")
	is(on(slider), true, "and stays on it")
	pad("Panel", Enum.KeyCode.DPadLeft)
	h.frame:Fire(0.016)
	task.wait(0.45)
	h.frame:Fire(0.016)
	task.wait(0.1)
	h.frame:Fire(0.016)
	pad("Panel", Enum.KeyCode.DPadLeft, Enum.UserInputState.End)
	h.frame:Fire(0.016)
	is(tonumber(string.match(slider:find("Value").Text, "%d+")), tonumber(string.match(before, "%d+")) - 10, "holding repeats")
	pad("Panel", Enum.KeyCode.Thumbstick1, Enum.UserInputState.Change, 0.1, -0.9)
	h.frame:Fire(0.016)
	pad("Panel", Enum.KeyCode.Thumbstick1, Enum.UserInputState.Change, 0, 0)
	h.frame:Fire(0.016)
	is(on(dropdown), true, "the stick moves too")
	tap(Enum.KeyCode.DPadRight)
	is(dropdown.Text, "Option C  ▼", "right on a dropdown: next option")
	tap(Enum.KeyCode.DPadDown)
	is(on(controls:find("X")), true, "chips")
	tap(Enum.KeyCode.DPadRight)
	is(on(controls:find("Y")), true, "right goes to the next chip")
	tap(Enum.KeyCode.DPadDown)
	is(on(flips:find("Switch")), true, "a switch with a shortcut")
	tap(Enum.KeyCode.DPadRight)
	is(on(flips:find("Key")), true, "right goes to the shortcut")
	tap(Enum.KeyCode.DPadLeft)
	is(on(flips:find("Switch")), true, "and left back")
	tap(Enum.KeyCode.DPadUp)
	for _ = 1, 4 do tap(Enum.KeyCode.DPadUp) end
	is(on(screen:find("Query")), true, "up from the page: the search box, not the tab bar")
	tap(Enum.KeyCode.ButtonR1)
	is(pages:find("Text").Visible, true, "RB: next tab")
	tap(Enum.KeyCode.ButtonL1)
	is(on(switch), true, "LB: back, on its first control")
	is(pad("Panel", Enum.KeyCode.ButtonR2), Enum.ContextActionResult.Pass, "the triggers are the game's")
	pad("Panel", Enum.KeyCode.ButtonR2, Enum.UserInputState.End)
	pick("Settings", "Gamepad buttons that switch tabs", "LT / RT (L2 / R2)")
	is(string.find(h.hintsIn(screen:find("Hints")), "LT / RT", 1, true) ~= nil, true, "unless they switch tabs: the hints say so")
	click(tabs:find("Controls"))
	is(pad("Panel", Enum.KeyCode.ButtonR2), Enum.ContextActionResult.Sink, "then they are the panel's")
	pad("Panel", Enum.KeyCode.ButtonR2, Enum.UserInputState.End)
	is(pages:find("Text").Visible, true, "RT: next tab")
	tap(Enum.KeyCode.ButtonR1)
	is(pages:find("Text").Visible, true, "RB does nothing")
	tap(Enum.KeyCode.ButtonL2)
	is(on(switch), true, "LT: back")
	pick("Settings", "Gamepad buttons that switch tabs", "LB / RB (L1 / R1)")
	click(tabs:find("Controls"))
	tap(Enum.KeyCode.DPadLeft)
	is(on(switch), true, "left doesn't reach the tabs by default")
	click(pages:find("Settings"):find("Gamepad can move onto the tabs"):find("Gamepad can move onto the tabs"))
	tap(Enum.KeyCode.DPadLeft)
	is(ring.Position.X.Offset, 6, "but does with the setting on")
	pick("Settings", "Gamepad highlight", "White outline")
	is(ring.BackgroundTransparency, 1, "outline highlight")
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None }, false)
	is(ring.Visible, false, "the mouse takes over")
	tap(Enum.KeyCode.ButtonB)
	is(drawer.Visible, false, "B closes")
	is(gui.GuiNavigationEnabled, true, "Roblox's navigation back on")

	-- over a floating window the buttons are the game's, unless the gamepad opened it
	pick("Layout", "Panel", "Floating window")
	click(screen:find("Handle"))
	is(pad("Panel", Enum.KeyCode.ButtonA), Enum.ContextActionResult.Pass, "opened with the mouse: A is the game's")
	click(screen:find("Close"))
	input.held = { [Enum.KeyCode.ButtonR3] = true }
	pad("Pad", Enum.KeyCode.DPadDown) -- the other order
	input.held = {}
	is(pad("Panel", Enum.KeyCode.ButtonA), Enum.ContextActionResult.Sink, "opened with the gamepad: A is the panel's")

	-- choosing other buttons
	local choose = pages:find("Settings"):find("Open / close"):find("Key")
	local up = Enum.UserInputState.End
	local function record(...)
		click(choose)
		pad("Record", Enum.KeyCode.ButtonA, up) -- the A that started it is let go
		for _, code in { ... } do pad("Record", code) end
		pad("Record", (...), up)
	end
	is(choose.Text, "D-pad down + R3", "shown in Settings")
	record(Enum.KeyCode.DPadDown)
	is(choose.Text, "D-pad down + R3", "a lone button the panel uses is refused")
	record(Enum.KeyCode.ButtonL3, Enum.KeyCode.ButtonR3)
	is(choose.Text, "L3 + R3", "new buttons")
	is(bound[ALIAS .. "Record"], nil, "done recording")
	is(#bound[ALIAS .. "Pad"].keys, 2, "bound")
	is(table.find(bound[ALIAS .. "Pad"].keys, Enum.KeyCode.ButtonL3) ~= nil, true, "to the new ones")
	record(Enum.KeyCode.ButtonY)
	is(choose.Text, "Y", "one free button is enough")
	is(drawer.Visible, true, "still open")
	local function reopen()
		pad("Pad", Enum.KeyCode.ButtonY)
		is(drawer.Visible, false, "and it closes")
		pad("Pad", Enum.KeyCode.ButtonY)
		is(choose.Text, "Y", "the gamepad's again")
	end
	click(choose)
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, true)
	is(bound[ALIAS .. "Record"], nil, "a click elsewhere cancels")
	is(choose.Text, "Insert", "and with the mouse the box shows the key")
	reopen()
	click(choose)
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Backspace }, false)
	is(genv.DrawerUIWindows["drawer-ui playground"]:Get("uiPadToggle"), "None", "Backspace clears")
	is(choose.Text, "Insert", "but not the key")
	is(bound[ALIAS .. "Pad"], nil, "nothing bound")
	Window = genv.DrawerUIWindows["drawer-ui playground"]
	Window:Destroy()
	is(next(bound), nil, "keys unbound")
	is(h.frame.Count(), 0, "no frame loop left")
	is(gui.GuiNavigationEnabled, true, "navigation restored")
end)
