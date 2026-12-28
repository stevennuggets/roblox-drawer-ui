-- Failing functions, several windows and clients, and what callbacks see: lune run tests/robust
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local luau = require("@lune/luau")
local env, services, root, bound, input, gui, files, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.genv
local Enum, is, click = roblox.Enum, h.is, h.click
local function run(code)
	return luau.load('local DrawerUI = loadstring(game:HttpGet("x"))() local G = getgenv() ' .. code, { environment = env })()
end
local function key(code)
	return { UserInputType = Enum.UserInputType.Keyboard, KeyCode = code }
end

h.test(function()
	-- a function that errors stops nothing else
	local warnings = {}
	local realWarn = env.warn
	env.warn = function(text) table.insert(warnings, text) end
	genv.bad = true
	local W, S = run([[local W = DrawerUI:CreateWindow({ Title = "a" }) local T = W:AddTab({ Name = "t" })
		local function broken() if G.bad then error("no character", 0) end return "fine" end
		local S = T:AddToggle({ Name = "s" })
		T:AddLabel(broken)
		T:AddSlider({ Name = "f", Min = 0, Max = 9, Format = broken })
		T:AddToggle({ Name = "gated", Disabled = function() broken() return false end })
		return W, S]])
	W:Open()
	local screen = root:find("DrawerUI_a")
	is(bound["DrawerUI/a/Panel"] ~= nil, true, "opened completely")
	S:Set(true)
	is(S:Get(), true, "and controls work")
	local texts = {}
	for _, object in screen:GetDescendants() do
		if object.ClassName == "TextLabel" then texts[object.Text] = true end
	end
	is(texts["⚠ no character"], true, "the label shows the error")
	is(screen:find("gated"):find("Disabled").Visible, true, "a broken Disabled greys out")
	is(#warnings, 3, "with one warning for each, not one per change")
	genv.bad = false
	W:Refresh()
	is(screen:find("gated"):find("Disabled").Visible, false, "and it recovers")
	env.warn = realWarn
	W:Destroy()

	-- a slider's box can be left without changing a formatted value
	local P, K
	W, P, K = run([[local W = DrawerUI:CreateWindow({ Title = "b" }) local T = W:AddTab({ Name = "t" })
		return W, T:AddSlider({ Name = "p", Min = 0, Max = 1, Increment = 0.05, Default = 0.5, Format = function(v) return math.round(v * 100) .. "%" end }),
			T:AddSlider({ Name = "k", Min = 0, Max = 10000, Increment = 100, Default = 1500, Format = function(v) return v / 1000 .. "k" end })]])
	screen = root:find("DrawerUI_b")
	for _, name in { "p", "k" } do
		local box = screen:find("Pages"):find(name):find("Value")
		box:CaptureFocus()
		box:ReleaseFocus()
	end
	is(P:Get(), 0.5, "percent kept")
	is(K:Get(), 1500, "thousands kept")
	local box = screen:find("Pages"):find("k"):find("Value")
	box:CaptureFocus()
	is(box.Text, "1500", "plain while edited")
	box.Text = "2000"
	box:ReleaseFocus()
	is(K:Get(), 2000, "typed value taken")
	is(box.Text, "2k", "formatted again")
	W:Destroy()

	-- Roblox's gamepad navigation comes back after the last window, in any order
	gui.GuiNavigationEnabled = true
	local A, B = run([[return DrawerUI:CreateWindow({ Title = "A" }), DrawerUI:CreateWindow({ Title = "B" })]])
	A:Open() B:Open() A:Close()
	is(gui.GuiNavigationEnabled, false, "off while one is open")
	B:Destroy()
	is(gui.GuiNavigationEnabled, true, "back after the last")
	is(A:IsOpen(), false, "IsOpen")
	A:Destroy()

	-- the cursor, in a first-person game
	local Lock = Enum.MouseBehavior
	local function cursor() return `{input.MouseIconEnabled} {input.MouseIcon} {input.MouseBehavior.Name}` end
	local function hide() input.MouseIconEnabled, input.MouseIcon, input.MouseBehavior = false, "crosshair", Lock.LockCenter end
	A, B = run([[return DrawerUI:CreateWindow({ Title = "A" }), DrawerUI:CreateWindow({ Title = "B" })]])
	hide()
	is(cursor(), "false crosshair LockCenter", "the game's while closed")
	A:Open()
	is(cursor(), "true  Default", "shown and free while open")
	hide()
	is(input.MouseBehavior, Lock.Default, "free at once when the game locks it again")
	h.frame:Fire(0.016)
	is(cursor(), "true  Default", "also when the game sets it every frame")
	local Override = Enum.OverrideMouseIconBehavior
	is(input.OverrideMouseIconBehavior, Override.ForceShow, "and shown whatever the game does")
	input.OverrideMouseIconBehavior = Override.ForceHide
	h.frame:Fire(0.016)
	is(input.OverrideMouseIconBehavior, Override.ForceHide, "but Roblox may hide it for a gamepad")
	input.OverrideMouseIconBehavior = Override.None
	h.frame:Fire(0.016)
	is(input.OverrideMouseIconBehavior, Override.ForceShow, "until the mouse is back")
	input.MouseBehavior = Lock.LockCurrentPosition
	is(input.MouseBehavior, Lock.LockCurrentPosition, "the right button still turns the camera")
	input.MouseBehavior = Lock.Default
	B:Open()
	A:Close()
	h.frame:Fire(0.016)
	is(cursor(), "true  Default", "still, for the other window")
	is(input.OverrideMouseIconBehavior, Override.ForceShow, "in every way")
	B:Destroy()
	is(input.OverrideMouseIconBehavior, Override.None, "that too is given back")
	is(cursor(), "false crosshair LockCenter", "given back after the last one")
	A:Open()
	A:Destroy()
	is(cursor(), "false crosshair LockCenter", "and when destroyed while open")
	input.MouseIconEnabled, input.MouseIcon, input.MouseBehavior = true, "", Lock.Default

	-- a game's menu has the gamepad: something is selected, and scripts get no button events at all
	local function hold(...)
		input.held = {}
		for _, code in { ... } do input.held[code] = true end
		h.frame:Fire(0.016)
	end
	local item = { IsDescendantOf = function() return true end }
	W = run([[local W = DrawerUI:CreateWindow({ Title = "nav", ToggleKey = "F6" }) local T = W:AddTab({ Name = "t" })
		T:AddToggle({ Name = "s", Flag = "s" }) T:AddKeybind({ Name = "k", Flag = "k" }) T:AddKeybind({ Name = "x", Default = "Ctrl+F6" }) return W]])
	B = run([[return DrawerUI:CreateWindow({ Title = "nav2", ToggleKey = "F7", PadToggle = "ButtonL3" })]])
	gui.SelectedObject = item
	hold(Enum.KeyCode.DPadDown)
	is(W:IsOpen(), false, "one button isn't enough")
	hold(Enum.KeyCode.DPadDown, Enum.KeyCode.ButtonR3)
	hold(Enum.KeyCode.DPadDown, Enum.KeyCode.ButtonR3)
	is(`{W:IsOpen()} {B:IsOpen()}`, "true false", "opened, once, and only the right window")
	is(`{gui.SelectedObject} {gui.GuiNavigationEnabled}`, "nil false", "the game's selection is cleared")
	gui.SelectedObject, gui.GuiNavigationEnabled = item, true -- a game that insists
	hold()
	is(gui.GuiNavigationEnabled, false, "kept off")
	hold(Enum.KeyCode.ButtonA)
	hold(Enum.KeyCode.ButtonA)
	is(W:Get("s"), true, "A presses once, though never sent")
	bound["DrawerUI/nav/Panel"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.ButtonA, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.new(0, 0, 0) })
	is(W:Get("s"), true, "and not again if it is sent late")
	hold()
	click(root:find("DrawerUI_nav"):find("k"):find("Key"))
	hold(Enum.KeyCode.ButtonL1)
	hold(Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonX)
	hold()
	is(W:Get("k.pad"), "ButtonL1+ButtonX", "buttons can be recorded too")
	B:Open()
	bound["DrawerUI/nav2/Panel"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.ButtonB, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.new(0, 0, 0) })
	hold(Enum.KeyCode.ButtonB)
	is(`{W:IsOpen()} {B:IsOpen()}`, "true false", "with two open, one press is for one")
	hold()
	hold(Enum.KeyCode.ButtonB)
	is(W:IsOpen(), false, "B closes")
	is(gui.SelectedObject, item, "the game's menu goes on where it was")
	is(gui.GuiNavigationEnabled, true, "with its navigation")
	hold()
	hold(Enum.KeyCode.F6)
	is(W:IsOpen(), true, "the key opens too")
	hold(Enum.KeyCode.F6)
	bound["DrawerUI/nav/Toggle"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.F6 })
	is(W:IsOpen(), true, "once")
	hold()
	hold(Enum.KeyCode.F6)
	is(W:IsOpen(), false, "and closes")
	hold()
	hold(Enum.KeyCode.LeftControl, Enum.KeyCode.F6)
	hold(Enum.KeyCode.F6)
	is(W:IsOpen(), false, "Ctrl let go first doesn't make it F6")
	hold()
	gui.MenuIsOpen = true
	hold(Enum.KeyCode.F6)
	is(W:IsOpen(), false, "not over Roblox's own menu")
	gui.MenuIsOpen, gui.SelectedObject = nil, nil
	hold()
	W:Destroy()
	B:Destroy()

	-- the sticks are the panel's while it is open
	W = run([[return DrawerUI:CreateWindow({ Title = "sticks" })]])
	local function stick(code, x) return { KeyCode = code, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.new(x, 0, 0) } end
	local left, right = Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2
	local function push(code, x)
		return bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.Change, stick(code, x)).Name
	end
	W:Open()
	is(`{push(left, 1)} {push(right, 1)} {push(right, 0)}`, "Sink Sink Sink", "neither walks nor turns the camera")
	is(bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.Begin, stick(Enum.KeyCode.ButtonR3, 0)).Name, "Sink", "nor does pressing one")
	W:Close()
	is(bound["DrawerUI/sticks/Panel"], nil, "the game's again when closed")
	input.stick = { stick(right, 0.8) } -- turning the camera while it opens
	W:Open()
	is(`{push(left, 1)} {push(right, 0.5)} {push(right, 0)} {push(right, 1)}`, "Sink Pass Pass Sink", "the game hears it let go, then it is blocked")
	input.stick = {}
	W:Destroy()

	-- also over a window that the mouse opened, and there is a setting for it
	W = run([[local W = DrawerUI:CreateWindow({ Title = "sticks", Mode = "Floating", Store = false }) W:AddTab({ Name = "t" }):AddToggle({ Name = "x" }) W:AddSettingsTab() return W]])
	local ring = root:find("DrawerUI_sticks"):find("Ring")
	local function press(code)
		local result = bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.Begin, stick(code, 0)).Name
		bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.End, stick(code, 0))
		input.InputEnded:Fire(stick(code, 0))
		return result
	end
	W:Open()
	is(`{press(Enum.KeyCode.ButtonA)} {press(Enum.KeyCode.ButtonR3)} {push(right, 1)} {push(left, 0.05)} {ring.Visible}`, "Pass Sink Sink Sink false", "a floating window leaves the buttons to the game, not the sticks")
	local used = push(left, 1)
	h.frame:Fire(0.016)
	is(`{used} {ring.Visible} {press(Enum.KeyCode.ButtonA)}`, "Sink true Sink", "until the left one is used on it")
	push(left, 0)
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.zero }, true)
	is(ring.Visible, false, "a click takes over")
	W:Set("uiBlockSticks", "None")
	task.wait(0.05)
	used = `{push(left, 1)} {push(right, 1)} {press(Enum.KeyCode.ButtonL3)}`
	h.frame:Fire(0.016)
	is(`{used} {ring.Visible}`, "Pass Pass Pass false", "switched off: both are the game's, and move nothing next to it")
	W:Set("uiBlockSticks", "Both")
	task.wait(0.05)
	is(`{push(left, 0.9)} {push(left, 0)} {push(left, 1)}`, "Pass Pass Sink", "on again while walking: the game hears it let go first")
	push(left, 0)
	W:Set("uiBlockSticks", "None")
	task.spawn(function() W:Confirm("sure?") end)
	is(push(left, 1), "Sink", "a question needs an answer")
	W:Destroy()

	-- the right stick scrolls, without VR too
	W = run([[local W = DrawerUI:CreateWindow({ Title = "sticks", Store = false }) W:AddTab({ Name = "t" }):AddToggle({ Name = "x" }) W:AddSettingsTab() return W]])
	W:Open()
	local page = root:find("DrawerUI_sticks"):find("Scroll")
	page.fake.AbsoluteSize, page.fake.AbsoluteWindowSize, page.fake.AbsoluteCanvasSize = roblox.Vector2.new(300, 700), roblox.Vector2.new(300, 700), roblox.Vector2.new(300, 1700)
	root:find("DrawerUI_sticks"):find("Drawer").fake.AbsoluteSize = roblox.Vector2.new(300, 700)
	local function down(y)
		return bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = right, Position = roblox.Vector3.new(0, y, 0), UserInputType = Enum.UserInputType.Gamepad1 }).Name
	end
	down(0)
	down(-1)
	h.frame:Fire(0.1)
	is(math.round(page.CanvasPosition.Y), 120, "the right stick scrolls")
	down(-0.1)
	h.frame:Fire(0.1)
	is(math.round(page.CanvasPosition.Y), 120, "a drifting one doesn't")
	down(-1)
	W:Set("uiBlockSticks", "None") -- while it is pushed
	is(down(-1), "Pass", "with the game: only the camera")
	h.frame:Fire(0.1)
	is(math.round(page.CanvasPosition.Y), 120, "as it would do both")
	W:Destroy()

	-- panes side by side, one with a scroll bar under the mouse: Roblox counts the 5 px of the bar as more to see sideways
	W = run([[local W = DrawerUI:CreateWindow({ Title = "sticks", Store = false, Columns = true }) W:AddTab({ Name = "t" }):AddToggle({ Name = "x" }) W:AddSettingsTab() return W]])
	W:Open()
	local row = root:find("DrawerUI_sticks"):find("Scroll")
	local pane = row:find("t pane")
	local V2 = roblox.Vector2
	for _, list in { row, pane } do list.fake.AbsolutePosition = V2.zero end
	row.fake.AbsoluteSize, row.fake.AbsoluteWindowSize, row.fake.AbsoluteCanvasSize = V2.new(1205, 651), V2.new(1205, 646), V2.new(4935, 651)
	pane.fake.AbsoluteSize, pane.fake.AbsoluteWindowSize, pane.fake.AbsoluteCanvasSize = V2.new(400, 626), V2.new(395, 626), V2.new(400, 1924)
	local function pushed(x, y)
		row.CanvasPosition, pane.CanvasPosition = V2.zero, V2.zero
		bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = right, Position = roblox.Vector3.new(x, y, 0), UserInputType = Enum.UserInputType.Gamepad1 })
		h.frame:Fire(0.1)
		return `{math.round(row.CanvasPosition.X)},{math.round(row.CanvasPosition.Y)} {math.round(pane.CanvasPosition.X)},{math.round(pane.CanvasPosition.Y)}`
	end
	pushed(0, 0)
	is(pushed(1, 0), "120,0 0,0", "sideways moves the row of panes, also on a pane")
	is(pushed(0, -1), "0,0 0,120", "down moves the pane")
	pane.fake.AbsoluteWindowSize, pane.fake.AbsoluteCanvasSize = V2.new(400, 626), V2.new(400, 626)
	is(pushed(0, -1), "0,0 0,0", "a pane that shows everything: nothing moves, not the row by its bar either")
	W:Destroy()

	-- saved, and given by a script, before there was one for each stick
	h.files["DrawerUI/old.json"] = [[{"values":{"uiIgnoreSticks":true,"uiBlockSticks":false}}]]
	W = run([[local W = DrawerUI:CreateWindow({ Title = "old", Store = DrawerUI.FileStore("old") }) W:AddTab({ Name = "t" }) W:AddSettingsTab() return W]])
	is(`{W:Get("uiBlockSticks")} {W:Get("uiIgnoreSticks")}`, "None Both", "an old file still counts")
	W:Destroy()
	W = run([[local W = DrawerUI:CreateWindow({ Title = "old", Store = false, BlockSticks = false, IgnoreSticks = true }) W:AddTab({ Name = "t" }) W:AddSettingsTab() return W]])
	is(`{W:Get("uiBlockSticks")} {W:Get("uiIgnoreSticks")}`, "None Both", "and an old script")
	W:Destroy()

	-- the other way around: not in the panel
	W = run([[local W = DrawerUI:CreateWindow({ Title = "sticks", Store = false }) local T = W:AddTab({ Name = "t" })
		T:AddSlider({ Name = "s", Min = 0, Max = 1000, Flag = "s" }) W:AddSettingsTab() return W]])
	ring = root:find("DrawerUI_sticks"):find("Ring")
	W:Open()
	local function set(game, menu)
		W:Set("uiBlockSticks", if game == true then "Both" else game or "None")
		W:Set("uiIgnoreSticks", if menu == true then "Both" else menu or "None")
		task.wait(0.05)
	end
	set(false, false)
	is(push(left, 1), "Pass", "disabled nowhere: walks")
	h.frame:Fire(0.016)
	is(ring.Visible, true, "and moves here")
	push(left, 0)
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.zero }, true)
	set(false, true)
	is(push(left, 1), "Pass", "disabled in the menu: walks")
	h.frame:Fire(0.016)
	is(ring.Visible, false, "and moves nothing here")
	push(left, 0)
	set(true, true)
	is(`{push(left, 1)} {push(right, 1)}`, "Sink Sink", "disabled in both")
	push(left, 0)
	push(right, 0)
	set("Left", "Left")
	is(`{push(left, 1)} {push(right, 1)}`, "Sink Pass", "only the left one")
	h.frame:Fire(0.016)
	is(ring.Visible, false, "which moves nothing here either")
	push(left, 0)
	push(right, 0)
	set("Right", "Right")
	is(`{push(left, 1)} {push(right, 1)}`, "Pass Sink", "only the right one")
	h.frame:Fire(0.016)
	is(ring.Visible, true, "the left one goes on here")
	push(left, 0)
	push(right, 0)
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.zero }, true)
	set(true, true)
	push(left, 1)
	h.frame:Fire(0.016)
	is(ring.Visible, false, "does nothing at all")
	local function down(state) input.held = { [Enum.KeyCode.DPadDown] = state == "Begin" } bound["DrawerUI/sticks/Panel"].fn("", Enum.UserInputState[state], stick(Enum.KeyCode.DPadDown, 0)) h.frame:Fire(0.016) end
	down("Begin")
	is(ring.Visible, true, "the D-pad still moves over the controls")
	down("End")
	input.InputEnded:Fire(stick(Enum.KeyCode.DPadDown, 0))
	push(left, 0)
	local function moves() -- how far the slider goes meanwhile
		local before = W:Get("s")
		for _ = 1, 12 do h.frame:Fire(0.05) task.wait(0.05) end -- it repeats by the clock
		return W:Get("s") - before
	end
	set(true, false)
	push(left, 1)
	is(moves() > 1, true, "held to the side, it goes on moving the slider")
	set(true, true)
	push(left, 0.9)
	is(moves(), 0, "until it is disabled")
	push(left, 0)
	set(false, false)
	push(left, 1)
	is(moves() > 1, true, "walking and moving the slider")
	set(true, false)
	push(left, 0.9)
	is(moves(), 0, "the game's until it is let go, so it moves nothing here")
	push(left, 0)
	W:Destroy()

	-- a slider with two ends
	local R
	genv.calls = 0
	W, R = run([[local W = DrawerUI:CreateWindow({ Title = "range", Store = DrawerUI.FileStore("range") }) local T = W:AddTab({ Name = "t" })
		return W, T:AddRangeSlider({ Name = "r", Min = 0, Max = 100, Increment = 5, Suffix = "%", Default = { 80, 20 }, Flag = "r", Callback = function() G.calls += 1 end })]])
	screen = root:find("DrawerUI_range")
	local row = screen:find("Pages"):find("r")
	local hit, from, to = row:find("Hit"), row:find("From"), row:find("To")
	local function now() return table.concat(R:Get(), "-") end
	local press1 = Enum.UserInputType.MouseButton1
	local function drag(...) -- the bar is at x 100, 200 wide: 2 pixels are 1
		for index, x in { ... } do
			local at = { UserInputType = if index == 1 then press1 else Enum.UserInputType.MouseMovement, Position = { X = 100 + x * 2 } };
			(if index == 1 then hit.InputBegan else input.InputChanged):Fire(at)
		end
		input.InputEnded:Fire({ UserInputType = press1 })
	end
	is(now(), "20-80", "sorted")
	is(`{from.Text} {to.Text}`, "20% 80%", "both shown")
	drag(30)
	is(now(), "30-80", "the closer end moves")
	drag(70, 90)
	is(now(), "30-90", "the other one")
	drag(30, 100)
	is(now(), "90-90", "an end stops at the other")
	drag(90, 60)
	is(now(), "60-90", "on top of each other, dragged left: the low one")
	drag(60, 95)
	drag(90, 100)
	is(now(), "90-100", "dragged right: the high one")
	from:CaptureFocus()
	is(from.Text, "90", "plain while edited")
	from.Text = "12"
	from:ReleaseFocus()
	is(now(), "10-100", "typed, and on a step")
	to:CaptureFocus()
	to.Text = "abc"
	to:ReleaseFocus()
	is(`{now()} {to.Text}`, "10-100 100%", "not a number: stays")
	local calls = genv.calls
	R:Set({ 10, 100 })
	R:Set({ 10 })
	R:Set("x")
	is(`{now()} {genv.calls - calls}`, "10-100 0", "the same or a wrong value does nothing")
	W:Destroy()
	W, R = run([[local W = DrawerUI:CreateWindow({ Title = "range", Store = DrawerUI.FileStore("range") }) local T = W:AddTab({ Name = "t" })
		return W, T:AddRangeSlider({ Name = "r", Min = 0, Max = 100, Increment = 5, Live = false, Flag = "r" })]])
	is(now(), "10-100", "saved")
	row = root:find("DrawerUI_range"):find("Pages"):find("r")
	hit = row:find("Hit")
	hit.InputBegan:Fire({ UserInputType = press1, Position = { X = 140 } })
	is(`{now()} {row:find("From").Text}`, "10-100 20", "Live = false: only shown while held")
	input.InputEnded:Fire({ UserInputType = press1 })
	is(now(), "20-100", "applied when let go")
	-- on a gamepad: left and right move an end, A changes which
	local function tap(code)
		input.held = { [code] = true }
		h.frame:Fire(0.016)
		input.held = {}
		h.frame:Fire(0.016)
		h.frame:Fire(0.016)
	end
	W:Open()
	tap(Enum.KeyCode.ButtonA) -- onto the slider
	tap(Enum.KeyCode.DPadRight)
	is(now(), "25-100", "the low end")
	tap(Enum.KeyCode.ButtonA)
	is(row:find("Thumb").BackgroundTransparency > 0.5, true, "the other one is faded")
	tap(Enum.KeyCode.DPadLeft)
	is(now(), "25-95", "the high end")
	W:Destroy()

	-- shortcuts while sprinting
	genv.ran = {}
	W, K = run([[local W = DrawerUI:CreateWindow({ Title = "c", ToggleKey = "F6" }) local T = W:AddTab({ Name = "t" })
		local K = T:AddKeybind({ Name = "plain", Default = "T", Pressed = function() table.insert(G.ran, "T") end })
		T:AddKeybind({ Name = "exact", Default = "Ctrl+T", Pressed = function() table.insert(G.ran, "Ctrl+T") end })
		T:AddTextbox({ Name = "x" })
		return W, K]])
	input.held = { [Enum.KeyCode.LeftShift] = true }
	input.InputBegan:Fire(key(Enum.KeyCode.T), false)
	bound["DrawerUI/c/Toggle"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.F6 })
	is(W:IsOpen(), true, "the panel's key works with Shift held")
	input.held = { [Enum.KeyCode.LeftControl] = true }
	input.InputBegan:Fire(key(Enum.KeyCode.T), false)
	input.held = {}
	is(table.concat(genv.ran, " "), "T Ctrl+T", "plain with Shift held, but the exact one wins")
	-- a click elsewhere ends recording
	click(root:find("DrawerUI_c"):find("plain"):find("Key"))
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(600, 400, 0) }, true)
	input.InputBegan:Fire(key(Enum.KeyCode.H), true)
	input.InputEnded:Fire(key(Enum.KeyCode.H))
	is(K:Get(), "T", "typing afterwards isn't recorded")
	W:Destroy()

	-- mouse buttons, and holding
	genv.ran, genv.off = {}, false
	W, K = run([[local W = DrawerUI:CreateWindow({ Title = "m" }) local T = W:AddTab({ Name = "t" }) W:AddSettingsTab()
		return W, T:AddKeybind({ Name = "aim", Default = Enum.UserInputType.MouseButton2, Disabled = function() return G.off end,
			Pressed = function() table.insert(G.ran, "down") end, Released = function() table.insert(G.ran, "up") end })]])
	local away, onBox = roblox.Vector3.new(600, 400, 0), roblox.Vector3.new(150, 10, 0)
	local right = { UserInputType = Enum.UserInputType.MouseButton2, KeyCode = Enum.KeyCode.None, Position = away }
	is(K:Get(), "MouseButton2", "an old script's enum works")
	input.InputBegan:Fire(right, true)
	is(K:IsHeld(), true, "held, also when the game uses the button too")
	input.InputEnded:Fire(key(Enum.KeyCode.T))
	is(K:IsHeld(), true, "another key let go")
	genv.off = true
	is(K:IsHeld(), false, "not while disabled")
	genv.off = false
	input.InputEnded:Fire(right)
	is(K:IsHeld(), false, "let go")
	input.InputBegan:Fire(right, false)
	input.WindowFocusReleased:Fire()
	is(K:IsHeld(), false, "switched to another program")
	W:Open()
	input.InputBegan:Fire(right, true)
	is(K:IsHeld(), false, "a click on the open panel doesn't count")
	is(table.concat(genv.ran, " "), "down up down up", "Pressed and Released")
	screen = root:find("DrawerUI_m")
	local middle = { UserInputType = Enum.UserInputType.MouseButton3, KeyCode = Enum.KeyCode.None }
	input.held = { [Enum.KeyCode.LeftControl] = true }
	click(screen:find("aim"):find("Key"))
	input.InputBegan:Fire(middle, true)
	input.InputEnded:Fire(middle)
	input.held = {}
	is(K:Get(), "Ctrl+MouseButton3", "recorded")
	-- the left button: a second click on the box. Roblox may tell of the box's click before or after the button's end.
	local aim = screen:find("aim"):find("Key")
	local function left(position) return { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = position } end
	for _, clickFirst in { true, false } do
		K:Set("None")
		click(aim)
		is(aim.Text, "Press a key…", "waits")
		input.InputBegan:Fire(left(onBox), true)
		if clickFirst then click(aim) end
		input.InputEnded:Fire(left(onBox))
		if not clickFirst then click(aim) end
		is(`{K:Get()} {aim.Text}`, "MouseButton1 MouseButton1", "the left button, and it doesn't wait again")
	end
	click(aim)
	input.InputBegan:Fire(left(away), true)
	input.InputEnded:Fire(left(away))
	is(aim.Text, "MouseButton1", "a click elsewhere only cancels")
	genv.ran = {}
	W:Set("uiHandle", true)
	W:Close()
	input.InputBegan:Fire(left(onBox), true) -- where the open button is, too
	input.InputEnded:Fire(left(onBox))
	is(#genv.ran, 0, "not by a click on the open button")
	input.InputBegan:Fire(left(away), true)
	input.InputEnded:Fire(left(away))
	is(table.concat(genv.ran, " "), "down up", "but anywhere else")
	W:Open()
	local open = screen:find("Open / close"):find("Key")
	click(open)
	input.InputBegan:Fire(middle, true)
	input.InputEnded:Fire(middle)
	is(open.Text, "RightControl", "the panel's own key stays a key")
	K:Set("LeftAlt")
	input.InputBegan:Fire(key(Enum.KeyCode.LeftAlt), false)
	is(K:IsHeld(), true, "keys can be held too")
	W:Destroy()
	is(K:IsHeld(), false, "let go when destroyed")
	is(genv.ran[#genv.ran], "up", "with Released")

	-- the same shortcuts on a gamepad
	genv.ran = {}
	local X
	W, K, X = run([[local W = DrawerUI:CreateWindow({ Title = "p", Store = DrawerUI.FileStore("p") }) local T = W:AddTab({ Name = "t" })
		local function log(text) return function() table.insert(G.ran, text) end end
		return W, T:AddKeybind({ Name = "both", Default = "T", Pad = "ButtonL1+ButtonX", Flag = "both", Pressed = log("both"), Released = log("up") }),
			T:AddKeybind({ Name = "one", Pad = Enum.KeyCode.ButtonX, Flag = "one", Pressed = log("one") }) ]])
	local function button(code) return { UserInputType = Enum.UserInputType.Gamepad1, KeyCode = code, Position = roblox.Vector3.new(0, 0, 0) } end
	local L1, ButtonX, B1 = button(Enum.KeyCode.ButtonL1), button(Enum.KeyCode.ButtonX), button(Enum.KeyCode.ButtonB)
	input.InputBegan:Fire(ButtonX, true)
	input.InputEnded:Fire(ButtonX)
	input.InputBegan:Fire(L1, false)
	input.held = { [Enum.KeyCode.ButtonL1] = true }
	input.InputBegan:Fire(ButtonX, true)
	is(`{K:IsHeld()} {X:IsHeld()}`, "true false", "held on the gamepad, the longer one only")
	input.InputEnded:Fire(L1)
	input.held = {}
	is(K:IsHeld(), false, "any of its buttons let go")
	input.InputEnded:Fire(ButtonX)
	input.InputBegan:Fire(key(Enum.KeyCode.T), false)
	input.InputEnded:Fire(key(Enum.KeyCode.T))
	is(table.concat(genv.ran, " "), "one both up both up", "the key works too")
	screen = root:find("DrawerUI_p")
	local box = screen:find("one"):find("Key")
	local function record(...)
		click(box)
		local on = bound["DrawerUI/p/Record"].fn
		for _, one in { ... } do
			on("", Enum.UserInputState.Begin, one)
			input.InputBegan:Fire(one, true)
		end
		on("", Enum.UserInputState.End, (...))
		for _, one in { ... } do input.InputEnded:Fire(one) end
	end
	W:Open()
	is(box.Text, "None", "opened with the mouse: the key")
	W:Close()
	input.held = { [Enum.KeyCode.DPadDown] = true }
	bound["DrawerUI/p/Pad"].fn("", Enum.UserInputState.Begin, button(Enum.KeyCode.ButtonR3))
	input.held = {}
	is(box.Text, "X", "opened with the gamepad: its button")
	genv.ran = {}
	record(B1)
	is(box.Text, "B", "a single button, also one the panel uses")
	is(W:Get("one"), "None", "the key is separate")
	bound["DrawerUI/p/Panel"].fn("", Enum.UserInputState.Begin, B1)
	input.InputBegan:Fire(B1, true)
	input.InputEnded:Fire(B1)
	is(W:IsOpen(), false, "B closes the panel")
	is(#genv.ran, 0, "and isn't the shortcut then, nor while recording")
	input.InputBegan:Fire(B1, false)
	is(genv.ran[1], "one", "but is with the panel closed")
	input.GamepadDisconnected:Fire(Enum.UserInputType.Gamepad1)
	is(X:IsHeld(), false, "gamepad gone")
	W:Destroy()
	W = run([[local W = DrawerUI:CreateWindow({ Title = "p", Store = DrawerUI.FileStore("p") })
		W:AddTab({ Name = "t" }):AddKeybind({ Name = "one", Flag = "one" }) return W]])
	is(W:Get("one.pad"), "ButtonB", "saved")
	W:Destroy()
	W = run([[local W = DrawerUI:CreateWindow({ Title = "p", Gamepad = false }) W:AddTab({ Name = "t" }):AddKeybind({ Name = "one", Flag = "one" }) W:AddSettingsTab() return W]])
	is(pcall(W.Get, W, "one.pad"), false, "none with Gamepad = false")
	W:Destroy()

	-- callbacks see all of a profile, and only for what changed
	genv.seen, genv.lists = {}, 0
	W = run([[local W = DrawerUI:CreateWindow({ Title = "d" }) local T = W:AddTab({ Name = "t" }) local a, b
		local function apply() table.insert(G.seen, `{a:Get()}/{b:Get()}`) end
		a = T:AddToggle({ Name = "on", Flag = "on", Callback = apply })
		b = T:AddSlider({ Name = "sp", Min = 0, Max = 100, Default = 100, Flag = "sp", Callback = apply })
		T:AddMultiDropdown({ Name = "m", Options = { "x", "y" }, Default = { "x" }, Flag = "m", Callback = function() G.lists += 1 end })
		W:AddProfilesTab()
		W:CreateProfile("P") a:Set(true) b:Set(16)
		return W]])
	genv.seen = {}
	W:SetProfile("Default")
	W:SetProfile("P")
	W:ImportSettings({ on = false, sp = 3 })
	is(table.concat(genv.seen, " "), "false/100 false/100 true/16 true/16 false/3 false/3", "never a mix")
	is(genv.lists, 0, "an equal list isn't a change")
	local list = W:Get("m")
	table.insert(list, "y")
	is(#W:Get("m"), 1, "changing the list a script got changes nothing")
	W:RenameProfile("Q")
	is(table.concat(W:GetProfiles(), " "), "Default Q", "renamed")
	W:DeleteProfile("Q")
	is(`{W:GetProfile()} {W:Get("on")} {W:Get("sp")}`, "Default false 100", "deleted, back on the default")
	-- a config without a name
	screen = root:find("DrawerUI_d")
	screen:find("Import config"):find("Box").Text = '{"name":"  ","values":{"on":true}}'
	task.wait(0.05)
	click(screen:find("Import pasted config"):find("Action"))
	is(W:GetProfile(), "Imported", "blank name replaced")
	W:Destroy()

	-- two clients, one file
	local client = [[local W = DrawerUI:CreateWindow({ Title = "e", Store = DrawerUI.FileStore("e") }) local T = W:AddTab({ Name = "t" })
		T:AddSlider({ Name = "v", Min = 0, Max = 9, Flag = "v" }) T:AddSlider({ Name = "w", Min = 0, Max = 9, Flag = "w" }) return W]]
	A = run(client)
	genv.DrawerUIWindows = nil -- a client of its own
	B = run(client)
	A:Set("v", 3)
	task.wait(0.6)
	B:Set("w", 5)
	task.wait(0.6)
	A:CreateProfile("FromA")
	task.wait(0.6)
	B:Set("w", 6)
	task.wait(0.6)
	is(table.concat(B:GetProfiles(), " "), "Default FromA", "the other client's profile shows up")
	A:Destroy()
	B:Destroy()
	W = run(client)
	is(W:GetProfile(), "FromA", "kept")
	is(W:Get("v"), 3, "copied")
	W:SetProfile("Default")
	is(`{W:Get("v")} {W:Get("w")}`, "3 6", "both clients' changes to one profile")
	W:Destroy()

	-- a file from before 1.7, with the current profile's values next to the panel's
	files["DrawerUI/e.json"] = '{"values":{"v":7,"uiWidth":400},"profile":"Old","profiles":{"Old":{"v":1},"Default":{"v":2}}}'
	W = run(client)
	is(W:Get("v"), 7, "current values, not the profile's old copy")
	W:SetProfile("Default")
	is(W:Get("v"), 2, "other profile")
	W:SetProfile("Old")
	is(W:Get("v"), 7, "and back")
	W:Destroy()

	-- without file functions
	local json
	genv.holder = { GetAttribute = function() return json end, SetAttribute = function(_, _, value) json = value end }
	local attribute = [[local W = DrawerUI:CreateWindow({ Title = "h", Store = DrawerUI.AttributeStore(G.holder, "x") })
		W:AddTab({ Name = "t" }):AddToggle({ Name = "s", Flag = "s" }) return W]]
	W = run(attribute)
	W:Set("s", true)
	W:Destroy()
	W = run(attribute)
	is(W:Get("s"), true, "AttributeStore restores")
	W:Destroy()

	-- cleaning up comes before the new window
	genv.order = {}
	local again = [[table.insert(G.order, "run") return DrawerUI:CreateWindow({ Title = "i", OnDestroy = function() table.insert(G.order, "clean") end })]]
	run(again)
	W = run(again .. ', table.insert(G.order, "made")')
	W:Destroy()
	is(table.concat(genv.order, " "), "run run clean made clean", "OnDestroy runs at once, and once per window")

	-- the log
	W = run([[local W = DrawerUI:CreateWindow({ Title = "j" }) W:AddLogsTab() W:Log("one") return W]])
	W:ClearLog()
	is(root:find("DrawerUI_j"):find("Lines"):find("Line"), nil, "ClearLog")
	W:Destroy()

	-- dragging a bar that restyles the panel repaints once a frame, not once per movement
	W = run([[local W = DrawerUI:CreateWindow({ Title = "k" }) W:AddSettingsTab() W:Open() return W]])
	screen = root:find("DrawerUI_k")
	local radius = screen:find("Corner radius"):find("Hit")
	local count, create = 0, services.TweenService.Create
	services.TweenService.Create = function(...) count += 1 return create(...) end
	local mouse = Enum.UserInputType
	radius.InputBegan:Fire({ UserInputType = mouse.MouseButton1, Position = { X = 1 } })
	local first = count
	for x = 1, 40 do
		input.InputChanged:Fire({ UserInputType = mouse.MouseMovement, Position = { X = x * 5 } })
	end
	local during = count
	task.wait(0.1)
	input.InputEnded:Fire({ UserInputType = mouse.MouseButton1 })
	services.TweenService.Create = create
	is(during - first < first, true, "40 movements in one frame cost less than one repaint")
	is(count > during, true, "and the last one is applied")
	W:Destroy()

	-- the open key, typed in Roblox's own chat box
	local function saved(name) return services.HttpService:JSONDecode(files[`DrawerUI/{name}.json`]) end
	W = run([[local W = DrawerUI:CreateWindow({ Title = "chat", ToggleKey = "M" }) W:AddTab({ Name = "t" }) return W]])
	h.chat.IsFocused = true
	hold(Enum.KeyCode.M)
	is(W:IsOpen(), false, "typing doesn't open it")
	h.chat.IsFocused = false
	hold(Enum.KeyCode.M)
	is(W:IsOpen(), false, "nor leaving the chat with the key still down")
	hold()
	hold(Enum.KeyCode.M)
	is(W:IsOpen(), true, "a real press does")
	hold()
	W:Destroy()

	-- a script that switches everything off when it is unloaded
	local unload = [[local E local W = DrawerUI:CreateWindow({ Title = "off", Store = DrawerUI.FileStore("off"), OnDestroy = function() E:Set(false) end })
		E = W:AddTab({ Name = "t" }):AddToggle({ Name = "s", Flag = "s" }) return W]]
	W = run(unload)
	W:Set("s", true)
	W = run(unload)
	is(W:Get("s"), true, "keeps the user's settings, also ones changed just before")
	W:Destroy()
	task.wait(0.6)
	is(saved("off").profiles.Default.s, true, "and nothing is saved afterwards")

	-- a dropdown whose options come later
	files["DrawerUI/late.json"] = '{"profiles":{"Default":{"who":"Bob"},"P":{"who":"Cy"}},"profile":"Default"}'
	local D
	W, D = run([[local W = DrawerUI:CreateWindow({ Title = "late", Store = DrawerUI.FileStore("late") })
		return W, W:AddTab({ Name = "t" }):AddDropdown({ Name = "who", Options = { "Loading" }, Flag = "who" })]])
	W:SetProfile("P")
	W:SetProfile("Default")
	D:SetOptions({ "Ann", "Bob", "Cy" })
	is(D:Get(), "Bob", "gets its saved value")
	W:SetProfile("P")
	is(D:Get(), "Cy", "in every profile")
	D:Set("Ann")
	D:SetOptions({ "Cy", "Ann" })
	is(D:Get(), "Ann", "and keeps what is picked after that")
	D:SetOptions({ "Loading", "Ann" })
	W:SetProfile("Default")
	is(D:Get(), "Loading", "a profile's value that isn't there now")
	D:SetOptions({ "Ann", "Bob" })
	is(D:Get(), "Bob", "isn't lost by switching to it")
	W:Destroy()

	-- no key and no button would be no way in
	W = run([[local W = DrawerUI:CreateWindow({ Title = "locked", Handle = false }) W:AddSettingsTab() return W]])
	local handle = root:find("DrawerUI_locked"):find("Handle")
	is(handle.Visible, false, "no button while there is a key")
	W:Set("uiToggleKey", "None")
	is(handle.Visible, true, "a button without one")
	W:Open()
	is(handle.Visible, false, "not over the open panel")
	W:Destroy()
	W = run([[local W = DrawerUI:CreateWindow({ Title = "locked" }) W:AddSettingsTab() return W]])
	handle = root:find("DrawerUI_locked"):find("Handle")
	is(handle.Visible, false, "no button unless one asks for it")
	W:Set("uiHandle", true)
	is(handle.Visible, true, "as the user can")
	W:Destroy()
	input.KeyboardEnabled = false
	W = run([[return DrawerUI:CreateWindow({ Title = "locked" })]])
	is(root:find("DrawerUI_locked"):find("Handle").Visible, true, "on a phone it is the only way in")
	input.KeyboardEnabled = true
	W:Destroy()

	-- a shortcut next to a switch
	W = run([[local W = DrawerUI:CreateWindow({ Title = "beside" }) W:AddTab({ Name = "t" }):AddToggle({ Name = "fly", Flag = "fly",
		Shortcut = { Default = "F", Pad = "ButtonL1+ButtonX", VR = "ButtonY" }, Disabled = function() return G.grounded end }) return W]])
	local fly = root:find("DrawerUI_beside"):find("fly")
	is(`{W:Get("fly.key")} {W:Get("fly.key.pad")} {W:Get("fly.key.vr")} {fly:find("Key").Text}`, "F ButtonL1+ButtonX ButtonY F", "saved under the switch's name")
	local function tapF()
		input.InputBegan:Fire(key(Enum.KeyCode.F), false)
		input.InputEnded:Fire(key(Enum.KeyCode.F))
	end
	tapF()
	is(W:Get("fly"), true, "its key flips the switch")
	click(fly:find("Key"))
	is(`{W:Get("fly")} {fly:find("Key").Text}`, "true Press…", "a click on the box doesn't")
	input.InputBegan:Fire(key(Enum.KeyCode.G), false)
	input.InputEnded:Fire(key(Enum.KeyCode.G))
	is(`{W:Get("fly.key")} {W:Get("fly")}`, "G true", "but picks another key")
	click(fly:find("Switch"))
	is(W:Get("fly"), false, "a click on the switch does")
	W:Set("fly.key", "F")
	genv.grounded = true
	tapF()
	is(W:Get("fly"), false, "not while it is greyed out")
	genv.grounded = nil
	W:Destroy()

	-- a store that takes long: an older save must not end up over a newer one
	local disk: any, wait = nil, 0.9
	genv.Slow = { Load = function() return disk end, Save = function(all)
		local takes = wait
		wait = 0
		if takes > 0 then task.wait(takes) end
		disk = all
	end }
	W = run([[local W = DrawerUI:CreateWindow({ Title = "slow", Store = G.Slow })
		local T = W:AddTab({ Name = "t" }) T:AddToggle({ Name = "a", Flag = "a" }) T:AddToggle({ Name = "b", Flag = "b" }) return W]])
	W:Set("a", true)
	task.wait(0.6) -- it is being saved
	W:Set("b", true)
	W:Destroy()
	is(disk, nil, "the first save goes on")
	task.wait(1)
	is(`{disk.profiles.Default.a} {disk.profiles.Default.b}`, "true true", "then what changed since, also when the window is gone")

	-- files that were cut off by a crash
	warnings = {}
	env.warn = function(text) table.insert(warnings, text) end
	files["DrawerUI/storage.data.json"], files["DrawerUI/cut.json"] = '{"x":1,"y', '{"prof'
	is(run([[DrawerUI.Storage.Set("mine", 5) return DrawerUI.Storage.Get("mine")]]), 5, "storage works again")
	is(files["DrawerUI/storage.data.broken.json"], '{"x":1,"y', "what was left is kept")
	W = run([[local W = DrawerUI:CreateWindow({ Title = "cut", Store = DrawerUI.FileStore("cut") })
		W:AddTab({ Name = "t" }):AddToggle({ Name = "s", Flag = "s" }) W:Set("s", true) return W]])
	W:Destroy()
	is(saved("cut").profiles.Default.s, true, "settings are saved again")
	is(files["DrawerUI/cut.broken.json"], '{"prof', "and the old ones kept")
	is(#warnings, 2, "with a warning for each, once")
	env.warn = realWarn
	run([[DrawerUI.FileStore("a/b: c?").Save({})]])
	is(files["DrawerUI/a_b_ c_.json"] ~= nil, true, "a name that can't be a file")

	-- a status that changes while the window is held
	local function mouse(kind, x, y) return { UserInputType = Enum.UserInputType[kind], KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(x, y, 0) } end
	W = run([[local W = DrawerUI:CreateWindow({ Title = "held", Mode = "Floating", Status = "1" }) W:AddTab({ Name = "t" }) W:Open() return W]])
	screen = root:find("DrawerUI_held")
	for by, text in { "2", "" } do -- the second one makes a new layout
		screen:find("Header").InputBegan:Fire(mouse("MouseButton1", 0, 0))
		input.InputChanged:Fire(mouse("MouseMovement", -10 * by, 90))
		W:SetStatus(text)
		input.InputEnded:Fire(mouse("MouseButton1", -10 * by, 90))
		is(tostring(screen:find("Drawer").Position), tostring(roblox.UDim2.fromOffset(100 - 10 * by, 90)), `stays where it is let go, status "{text}"`)
	end
	W:SetStatus("3")
	is(screen:find("Status").Text, "3", "and the status shows")

	-- a question while the panel is closed, in a first-person game
	W:Close()
	hide()
	local function ask()
		local got = {}
		task.spawn(function() got.answer = W:Confirm("Sure?") end)
		return got
	end
	local first, second = ask(), ask()
	is(`{first.answer} {second.answer}`, "false nil", "a second question answers the first")
	is(cursor(), "true  Default", "the mouse is free")
	local function button(code)
		bound["DrawerUI/held/Panel"].fn("", Enum.UserInputState.Begin, { KeyCode = code, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.new(0, 0, 0) })
		task.wait(0.05)
	end
	button(Enum.KeyCode.ButtonA) -- goes to Cancel
	button(Enum.KeyCode.ButtonA)
	is(second.answer, false, "a gamepad can answer, also over a floating window")
	is(`{W:IsOpen()} {cursor()}`, "false false crosshair LockCenter", "closed again after it")
	input.MouseIconEnabled, input.MouseIcon, input.MouseBehavior = true, "", Lock.Default
	W:Destroy()

	-- controls added to a collapsed section while the panel is open
	W = run([[local W = DrawerUI:CreateWindow({ Title = "fold", Pages = false, Open = true }) W:AddTab({ Name = "A" }):AddToggle({ Name = "a1" }) return W]])
	is(root:find("DrawerUI_fold"):find("Scroll"):find("a1").Visible, false, "stay hidden")
	W:Destroy()

	-- steps that don't end at Max; and a gamepad that disconnects with its stick held
	W = run([[local W = DrawerUI:CreateWindow({ Title = "end" }) W:AddTab({ Name = "t" })
		:AddSlider({ Name = "s", Min = 16, Max = 500, Increment = 10, Default = 500, Flag = "s" }) return W]])
	is(W:Get("s"), 500, "Max can be reached")
	W:Set("s", 200)
	is(W:Get("s"), 196, "steps count from Min")
	W:Open()
	bound["DrawerUI/end/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = Enum.KeyCode.Thumbstick1, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.new(1, 0, 0) })
	hold() -- goes to the slider first
	task.wait(0.45)
	hold()
	is(W:Get("s"), 206, "the stick moves it")
	input.GamepadDisconnected:Fire(Enum.UserInputType.Gamepad1)
	task.wait(0.5)
	hold()
	is(W:Get("s"), 206, "not after the gamepad is gone")
	W:Destroy()

	-- running again after a teleport
	local teleport = services.Players.LocalPlayer.OnTeleport
	local State = Enum.TeleportState
	local queue = {}
	local function make(title, source)
		return run(`local W = DrawerUI:CreateWindow(\{ Title = "{title}", Store = DrawerUI.FileStore("{title}"), AutoLoad = {source} }) `
			.. [[W:AddTab({ Name = "t" }):AddToggle({ Name = "s", Flag = "s" }) W:AddSettingsTab() return W]])
	end
	local NAME = "Auto load after a teleport"
	W = make("tp", '"https://x.y/s.lua"')
	is(root:find("DrawerUI_tp"):find(NAME):find("Disabled").Visible, true, "greyed out if the executor can't")
	W:Destroy()
	env.queue_on_teleport = function(code) table.insert(queue, code) end
	W = make("tp", '"https://x.y/s.lua"')
	is(root:find("DrawerUI_tp"):find(NAME):find("Disabled").Visible, false, "else not")
	teleport:Fire(State.Started)
	is(#queue, 0, "off at first")
	W:Set("uiRunAgain", true)
	W:Set("s", true)
	teleport:Fire(State.Failed)
	is(#queue, 0, "a failed teleport doesn't count")
	teleport:Fire(State.Started)
	teleport:Fire(State.InProgress)
	is(#queue, 1, "queued once")
	is(saved("tp").profiles.Default.s, true, "changes are saved before leaving")
	local ran = 0
	local waited = false
	local after = setmetatable({
		game = { IsLoaded = function() return false end, Loaded = { Wait = function() waited = true end }, HttpGet = function(_, link) return link end },
		loadstring = function(link) is(link, "https://x.y/s.lua", "the link") return function() ran += 1 end end,
	}, { __index = env })
	luau.load(queue[1], { environment = after })()
	is(`{ran} {waited}`, "1 true", "the queued code runs the link, once the game has loaded")
	W = make("tp", '"https://x.y/s.lua"') -- run again: the old window must not queue too
	task.wait(0.05)
	teleport:Fire(State.Started)
	is(#queue, 2, "still on after running again, and only the new window queues")
	W:Destroy()
	teleport:Fire(State.Started)
	is(#queue, 2, "not once it is destroyed")
	W = make("tp2", "'print(1)'")
	W:Set("uiRunAgain", true)
	teleport:Fire(State.Started)
	is(string.match(queue[3], "\n(.*)"), "print(1)", "code is taken as it is")
	W:Destroy()
	W = make("tp3", "nil")
	is(root:find("DrawerUI_tp3"):find(NAME), nil, "no switch without AutoLoad")
	W:Destroy()
	env.queue_on_teleport = nil
	-- a keybind on the left button, and a click in another script's menu
	genv.hits = 0
	local pair = { env.loadstring([[local D = loadstring(game:HttpGet(""))()
		local A = D:CreateWindow({ Title = "A", Handle = true })
		A:AddTab({ Name = "Main" }):AddKeybind({ Name = "k", Default = "MouseButton1", Pressed = function() getgenv().hits += 1 end })
		return A, D:CreateWindow({ Title = "B", ToggleKey = "Insert", Handle = true })]])() }
	local function clickAt(x, y)
		input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(x, y, 0) }, true)
		task.wait(0.05)
		return genv.hits
	end
	is(clickAt(500, 400), 1, "it works in a game that uses the button too")
	pair[1].Gui:find("Handle").Visible = false
	is(clickAt(150, 5), 1, "not on the button that opens the other menu")
	pair[2]:Open()
	is(clickAt(500, 400), 1, "nor in that menu")
	pair[2]:Destroy()
	is(clickAt(500, 400), 2, "once it is gone it does again")
	pair[1]:Destroy()
end)
