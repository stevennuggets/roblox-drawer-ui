-- Rows, controls above the tabs, collapsing, dialogs, presets, tooltips and the window's own methods: lune run tests/controls
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local luau = require("@lune/luau")
local env, services, root, bound, input, gui, files, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.genv
local key, click, is = h.key, h.click, h.is
local Enum = roblox.Enum

local SCRIPT = [[
local DrawerUI = loadstring(game:HttpGet("x"))()
local G = getgenv()
G.changes, G.toggles, G.runs = {}, {}, 0
local Window
Window = DrawerUI:CreateWindow({
	Title = "T: 1/2", Version = "3.1", Status = "Ready", Store = DrawerUI.FileStore("t"), Search = true, Pages = false,
	Radius = 6, TabNames = true, Width = 400, Opacity = 50, ReduceMotion = false, PadFocus = "Outline", TabSize = "Fixed", TabHeight = 60,
	OnChange = function(key, value) table.insert(G.changes, key .. "=" .. tostring(value)) end,
	OnToggle = function(open) table.insert(G.toggles, open) end,
})
Window:AddToggle({ Name = "Master", Flag = "master", Default = true })
G.Window = Window
local One = Window:AddTab({ Name = "One", Open = true })
local Row = One:AddRow({ Disabled = function() return not Window:Get("master") end })
Row:AddToggle({ Name = "Left", Flag = "left" })
Row:AddButton({ Name = "Right", Info = "About right", Callback = function() G.runs += 1 end })
One:AddSlider({ Name = "Speed", Min = 0.5, Max = 3, Increment = 0.25, Flag = "speed", Format = function(v) return v .. "x" end, Presets = { 1, 1.5 }, Info = "How fast" })
One:AddDropdown({ Name = "Mode", Options = { { 1, "First" }, { 2, "Second" } }, Placeholder = "Pick one", Flag = "mode" })
One:AddMultiDropdown({ Name = "Many", Options = { { "a", "Aa" }, { "b", "Bb" } }, Flag = "many" })
One:AddTextbox({ Name = "Notes", Rows = 4, Live = false, Flag = "notes" })
One:AddBox({ Name = "Output", Text = function() return "Notes: " .. Window:Get("notes") end })
One:AddButton({ Name = "Ask", Confirm = "Sure?", Callback = function() G.runs += 100 end })
One:AddToggle({ Name = "Never", Disabled = true })
One:AddKeybind({ Name = "Uses Q", Default = "Q", Pressed = function() G.runs += 1000 end })
local Two = Window:AddTab({ Name = "Two" })
Two:AddLabel("In two")
Two:AddLog()
Window:AddLogsTab()
Window:AddLayoutTab()
Window:AddSettingsTab()
]]

h.test(function()
	local function start()
		luau.load(SCRIPT, { environment = env })()
		task.wait(0.05)
		return root:find("DrawerUI_T: 1/2")
	end
	local screen = start()
	local scroll, drawer = screen:find("Scroll"), screen:find("Drawer")
	local function card(name)
		for _, child in scroll.children do if child.Name == name then return child end end
		return nil
	end
	local PANEL = "DrawerUI/T: 1/2/Panel"

	-- Roblox lets clicks through anything but a button, and behind the panel is what closes it
	is(drawer:IsA("GuiButton"), true, "the panel stops clicks")

	-- first-run options
	click(screen:find("Handle"))
	is(genv.toggles[1], true, "OnToggle")
	is(drawer.Size.X.Offset, 400, "Width")
	is(screen:find("Tabs"):find("One").Size.Y.Offset, 60, "TabSize and TabHeight")
	is(screen:find("Tabs"):find("One").Text, "One", "TabNames")
	is(screen:find("Ring").BackgroundTransparency, 1, "PadFocus")
	is(screen:find("Status").Text, "Ready", "status line")
	is(screen:find("Search").Position.Y.Offset, 58, "makes the header taller")
	genv.Window:SetStatus(nil)
	is(screen:find("Search").Position.Y.Offset, 48, "and shorter again")

	-- above the tabs, and in a row
	local one = card("One")
	local top = card("Top")
	is(top.Visible, true, "controls above the tabs")
	is(top.LayoutOrder < one.LayoutOrder, true, "first in the list")
	local left = one:find("Left"):find("Left")
	local row = left.Parent.Parent
	is(row.Name, "Row", "side by side")
	is(row:find("Right") ~= nil, true, "both in it")
	click(left)
	is(genv.Window:Get("left"), true, "a control in a row works")
	is(genv.changes[#genv.changes], "left=true", "OnChange")
	click(top:find("Master"):find("Master"))
	is(row.Parent:find("Disabled") ~= nil, true, "row has a cover")
	local cover
	for _, child in row.Parent.children do if child.Name == "Disabled" then cover = child end end
	is(cover.Visible, true, "a whole row greyed out")
	click(top:find("Master"):find("Master"))
	is(cover.Visible, false, "and back")
	is(one:find("Never"):find("Disabled").Visible, true, "Disabled = true")

	-- slider text and presets
	local speed = one:find("Speed")
	is(speed:find("Value").Text, "0.5x", "no Default: the minimum, through Format")
	click(speed:find("1.5x"))
	is(genv.Window:Get("speed"), 1.5, "preset")
	speed:find("Value").Text = "2.25x"
	speed:find("Value").FocusLost:Fire()
	is(genv.Window:Get("speed"), 2.25, "typed")

	-- values with their own text
	local mode = one:find("Mode")
	is(mode:find("Current").Text, "Pick one  ▼", "placeholder")
	is(genv.Window:Get("mode"), "", "its value")
	click(h.open(mode):find("Second"))
	is(genv.Window:Get("mode"), 2, "a number, not its text")
	click(one:find("Many"):find("Bb"))
	is(genv.Window:Get("many")[1], "b", "multi-select value")

	-- several lines, applied on leaving
	local notes = one:find("Notes"):find("Box")
	is(notes.MultiLine, true, "several lines")
	notes.Text = "a\nb"
	task.wait(0.05)
	is(genv.Window:Get("notes"), "", "not while typing")
	notes.FocusLost:Fire()
	is(genv.Window:Get("notes"), "a\nb", "but when left")
	is(one:find("Output"):find("Content").Text, "Notes: a\nb", "box follows")

	-- dialogs
	local ask = one:find("Ask"):find("Action")
	click(ask)
	click(ask)
	local dialog = screen:find("Dialog")
	is(dialog:find("Question").Text, "Sure?", "asks")
	is(dialog:find("Box"):IsA("GuiButton"), true, "its box stops clicks")
	click(dialog:find("Cancel"))
	is(genv.runs, 0, "Cancel")
	is(screen:find("Dialog"), nil, "one question for two presses")
	click(ask)
	gui.MenuOpened:Fire()
	task.wait(0.05)
	is(screen:find("Dialog") == nil and drawer.Visible, true, "Escape cancels the question, not the panel")
	click(ask)
	click(screen:find("Dialog"):find("OK"))
	is(genv.runs, 100, "OK")
	local answer
	task.spawn(function() answer = genv.Window:Confirm("Second?") end)
	click(screen:find("Dialog"))
	is(answer, false, "a click outside is a no")
	task.spawn(function() answer = genv.Window:Confirm("Third?") end)
	genv.Window:Close()
	is(answer == false and screen:find("Dialog") == nil, true, "closing the panel answers no")
	task.wait(0.05)
	is(genv.toggles[#genv.toggles], false, "OnToggle on closing")
	genv.Window:Open()

	-- a gamepad stays inside the question, and starts on Cancel
	local function pad(code)
		bound[PANEL].fn("", Enum.UserInputState.Begin, { KeyCode = code, Position = roblox.Vector3.new(0, 0, 0) })
		h.frame:Fire(0.016)
		task.wait(0.05)
	end
	pad(Enum.KeyCode.DPadUp)
	bound[PANEL].fn("", Enum.UserInputState.End, { KeyCode = Enum.KeyCode.DPadUp, Position = roblox.Vector3.new(0, 0, 0) })
	task.spawn(function() answer = genv.Window:Confirm("Pad?") end)
	is(screen:find("Ring").Parent, screen:find("Dialog"), "highlight moves onto the question")
	answer = nil
	pad(Enum.KeyCode.ButtonA)
	is(answer, false, "A right away is Cancel")
	is(screen:find("Ring").Parent, drawer, "highlight back in the panel")
	task.spawn(function() answer = genv.Window:Confirm("Pad?") end)
	pad(Enum.KeyCode.ButtonB)
	is(answer == false and drawer.Visible, true, "B cancels, the panel stays")
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None }, false)

	-- a keybind control's key isn't used for tabs
	local event = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Q }
	is(bound[PANEL].fn("", Enum.UserInputState.Begin, event), Enum.ContextActionResult.Pass, "Q is the script's")
	input.InputBegan:Fire(event, false)
	is(genv.runs, 1100, "and runs its keybind")

	-- collapsing, in one long list
	local two = card("Two")
	local label = two:find("Text")
	is(two.Visible and not label.Visible, true, "collapsed at first")
	is(two:find("Arrow").Text, "▷", "arrow")
	click(two:find("Heading"))
	is(label.Visible, true, "expanded")
	click(two:find("Heading"))
	is(label.Visible, false, "collapsed")
	screen:find("Query").Text = "in two"
	task.wait(0.05)
	is(label.Visible, true, "the search looks inside")
	is(top.Visible or one.Visible, false, "and hides the rest")
	screen:find("Query").Text = "right"
	task.wait(0.05)
	is(row.Parent.Visible, true, "a row shows if anything in it matches")
	screen:find("Query").Text = ""
	task.wait(0.05)
	is(label.Visible, false, "collapsed again")
	click(screen:find("Tabs"):find("Two"))
	is(label.Visible, true, "its tab expands it")

	-- tooltips
	local slot = one:find("Speed")
	is(slot:find("Label").Text, "Speed  (i)", "marked")
	slot.MouseEnter:Fire()
	is(screen:find("Tip").Visible, false, "not at once")
	task.wait(0.45)
	is(screen:find("Tip").Visible and screen:find("Tip").Text, "How fast", "tooltip")
	slot.MouseLeave:Fire()
	is(screen:find("Tip").Visible, false, "gone")
	slot.MouseEnter:Fire()
	slot.MouseLeave:Fire()
	task.wait(0.45)
	is(screen:find("Tip").Visible, false, "just passing over shows none")

	-- logs in two places
	genv.Window:Log("hello")
	is(two:find("Lines"):find("Line") ~= nil and card("Logs"):find("Lines"):find("Line") ~= nil, true, "both logs")
	is(string.find(two:find("Version").Text, "T: 1/2 v3.1 · drawer-ui v", 1, true), 1, "versions")

	-- import from code; reset; storage
	local settings = card("Settings")
	is(genv.Window:ImportSettings({ speed = 1, mode = "nope", other = 1 }), 1, "counts what fits")
	is(pcall(genv.Window.ImportSettings, genv.Window, { 1, 2 }), false, "a list is not an export")
	genv.Window:ResetPosition()
	is(drawer.Size.X.Offset, 400, "back to the script's own width")
	click(settings:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(genv.Window:Get("speed"), 0.5, "reset")
	is(label.Visible, false, "sections as at first")
	local storage = luau.load('return loadstring(game:HttpGet("x"))().Storage', { environment = env })()
	is(storage.Get("k", 5), 5, "storage default")
	storage.Set("k", { a = 1 })
	is(storage.Get("k").a, 1, "stored")
	storage.Remove("k")
	is(storage.Get("k"), nil, "removed")

	-- side by side: the controls above the tabs get a pane too; Ctrl + wheel goes sideways
	click(screen:find("Full"))
	is(genv.Window:Columns(), true, "Columns()")
	is(screen:find("Top pane").Visible and top.Parent == screen:find("Top pane"), true, "own pane")
	is(label.Visible, true, "panes don't collapse")
	drawer.MouseEnter:Fire()
	input.held = { [Enum.KeyCode.LeftControl] = true }
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.LeftControl }, false)
	is(screen:find("One pane").ScrollingEnabled, false, "panes hold still")
	input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseWheel, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(0, 0, -1) })
	is(scroll.CanvasPosition.X, 120, "scrolled sideways")
	input.held = {}
	input.InputEnded:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.LeftControl })
	is(screen:find("One pane").ScrollingEnabled, true, "and scroll again")

	-- a second run, with everything optional turned off
	click(screen:find("Full"))
	click(two:find("Heading"))
	task.wait(0.6)
	screen = start()
	scroll = screen:find("Scroll")
	is(card("Two"):find("Text").Visible, true, "expanded state restored")
	genv.DrawerUIWindows["T: 1/2"]:Destroy()
	luau.load([[
		local W = loadstring(game:HttpGet("x"))():CreateWindow({ Title = "Bare", TabKeys = false, Gamepad = false, Hints = false, Handle = false, Columns = true })
		W:AddTab({ Name = "A" }):AddToggle({ Name = "B" })
		W:AddTab({ Name = "C" })
		W:Open()
	]], { environment = env })()
	screen = root:find("DrawerUI_Bare")
	is(screen:find("Handle").Visible, false, "Handle = false")
	is(screen:find("Hints").Visible, false, "Hints = false")
	is(bound["DrawerUI/Bare/Panel"], nil, "TabKeys and Gamepad = false: no panel keys")
	is(screen:find("A pane").Visible, true, "Columns = true")
	genv.DrawerUIWindows.Bare:Destroy()
	is(#root.children, 0, "destroyed")
	is(input.InputChanged.Count(), 0, "disconnected")
	is(genv.Window:Confirm("Too late?"), false, "a removed window doesn't keep a script waiting")

	-- a slider without steps
	local Smooth = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "smooth" })
		return W:AddTab({ Name = "t" }):AddSlider({ Name = "s", Min = 0, Max = 2, Increment = 0, Default = 0.5 })]])()
	is(Smooth:Get(), 0.5, "Increment 0: starts at its default")
	Smooth:Set(0.123)
	is(Smooth:Get(), 0.123, "takes any number")
	genv.DrawerUIWindows.smooth:Open()
	for _ = 1, 2 do -- the first press only shows where the gamepad is
		for _, state in { "Begin", "End" } do
			input.held[Enum.KeyCode.DPadRight] = state == "Begin"
			bound["DrawerUI/smooth/Panel"].fn("", Enum.UserInputState[state], { KeyCode = Enum.KeyCode.DPadRight, Position = roblox.Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
			h.frame:Fire(0.016)
		end
	end
	is(Smooth:Get(), 0.143, "a gamepad moves it by a hundredth")
	Smooth:Set(5)
	is(Smooth:Get(), 2, "up to Max")

	-- resizing asks a script's functions again, but not more often than it has to
	genv.asked = 0
	env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "resize", Mode = "Floating", Open = true })
		W:AddTab({ Name = "t" }):AddLabel(function() getgenv().asked += 1 return "x" end) W:AddLayoutTab()]])()
	task.wait(0.05)
	local other = root:find("DrawerUI_resize")
	local function at(kind, x) return { UserInputType = Enum.UserInputType[kind], KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(x, x, 0) } end
	other:find("Corner").InputBegan:Fire(at("MouseButton1", 0))
	genv.asked = 0
	input.InputChanged:Fire(at("MouseMovement", 10))
	is(genv.asked, 2, "for the changed sliders, and the new layout")
	is(`{other:find("Drawer").Size.X.Offset} {other:find("Width"):find("Value").Text}`, "350 350px", "both follow")

	-- a floating window opens as a box, and then what is in it fades in
	env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "box", Mode = "Floating" })
		W:AddTab({ Name = "t" }) W:AddSettingsTab() getgenv().box = W]])()
	task.wait(0.05)
	local tweens, create = {}, services.TweenService.Create
	services.TweenService.Create = function(self, target, info, goal)
		if target.Name == "Veil" or target.Name == "Drawer" or goal.Scale then
			local now = if goal.Scale then target.Scale elseif goal.AnchorPoint then target.AnchorPoint.X else target.BackgroundTransparency
			tweens[if goal.Scale then "Scale" else target.Name] = { now = now, time = info[1], delay = info[6], goal = goal }
		end
		return create(self, target, info, goal)
	end
	local box = root:find("DrawerUI_box"):find("Drawer")
	genv.box:Open()
	is(`{math.round(tweens.Scale.now * 100)} {tweens.Scale.goal.Scale} {tweens.Drawer.goal.AnchorPoint}`, "88 1 0, 0", "the box grows")
	-- its left edge is at -AnchorPoint * scale of its width: as far in as its right edge
	is(math.abs(-tweens.Drawer.now * 0.88 - 0.06) < 0.0001, true, "from its middle")
	is(`{tweens.Veil.now} {tweens.Veil.goal.BackgroundTransparency}`, "0 1", "with everything in it covered, and then not")
	is(tweens.Veil.delay >= tweens.Scale.time * 0.8, true, "once the box is there")
	is(`{box:find("Veil").BackgroundTransparency} {box:find("Veil").ClassName}`, "1 Frame", "it doesn't stay, and lets clicks through")
	genv.box:Close()
	genv.box:Set("uiReduceMotion", true)
	genv.box:Open()
	is(`{tweens.Scale.time} {tweens.Veil.time} {tweens.Veil.delay}`, "0 0 nil", "at once with reduced motion")
	genv.box:Set("uiReduceMotion", false)
	services.TweenService.Create = create
	genv.box:Destroy()

	-- picking from a dropdown with a gamepad. The options are made last, after the controls below them
	env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "picks", Open = true })
		local T = W:AddTab({ Name = "Main" })
		T:AddToggle({ Name = "above" })
		T:AddDropdown({ Name = "Style", Options = { "one", "two", "three" }, Slider = { Name = "loud", Min = 0, Max = 9 } })
		T:AddToggle({ Name = "below" }) ]])()
	local shell = root:find("DrawerUI_picks")
	shell:find("Drawer").fake.AbsoluteSize = roblox.Vector2.new(340, 700) -- as wide as its Size, so not scaled
	local style = shell:find("Style")
	local function at(object, y) object.fake.AbsolutePosition = roblox.Vector2.new(100, y) end
	at(shell:find("above"):find("above"), 0) at(style:find("Hit"), 40) at(style:find("Current"), 80) at(shell:find("below"):find("below"), 300)
	local function tap(name)
		for _, state in { "Begin", "End" } do
			local code = Enum.KeyCode[name]
			input.held = { [code] = state == "Begin" }
			bound["DrawerUI/picks/Panel"].fn("", Enum.UserInputState[state], { KeyCode = code, Position = roblox.Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
			h.frame:Fire()
			task.wait(0.02)
		end
		return shell:find("Ring").Position.Y.Offset
	end
	tap("DPadDown")
	for _ = 1, 4 do if tap("DPadDown") == 80 then break end end
	is(tap("ButtonA"), 80, "on the dropdown, which opens")
	for index, name in { "one", "two", "three" } do at(style:find("Menu"):find(name), 90 + index * 30) end
	tap("DPadDown") tap("DPadDown")
	is(tap("DPadDown"), 180, "the last option")
	is(`{tap("ButtonA")} {string.find(style:find("Current").Text, "three") ~= nil}`, "80 true", "picked, and back on the dropdown")
	genv.DrawerUIWindows.picks:Destroy()
end)
