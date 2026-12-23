-- Arranging the overlays with a gamepad: lune run tests/arrange
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input = h.env, h.root, h.bound, h.input
local click, is = h.click, h.is
local Enum, V2, V3 = roblox.Enum, roblox.Vector2, roblox.Vector3
local Key = Enum.KeyCode

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "p", Store = DrawerUI.FileStore("p") })
	local Main = W:AddTab({ Name = "Main" })
	Main:AddKeybind({ Name = "bind", Pad = "ButtonX", Pressed = function() G.shots = (G.shots or 0) + 1 end })
	Main:AddButton({ Name = "ask", Confirm = "Sure?" })
	W:AddOverlaysTab()
	W:AddOverlay({ Name = "Gone", Text = "g", Show = false })
	W:AddOverlay({ Name = "A", Text = "a" })
	W:AddOverlay({ Name = "B", Text = "b", Pinned = true })
	return W]]

h.test(function()
	local W, screen, drawer, tab
	local function start()
		W = env.loadstring(make)()
		screen = root:find("DrawerUI_p")
		drawer, tab = screen:find("Drawer"), screen:find("Scroll"):find("Overlays")
		task.wait(0.05)
	end
	env.G = h.genv
	local function window(name)
		for _, object in screen:GetDescendants() do
			if object.Name == name and object:FindFirstChild("Controls") then return object end
		end
		error(name)
	end
	-- As in Roblox: the action, then everyone hears of it unless they asked not to
	local function send(state, code, x, y)
		local event = { KeyCode = code, Position = V3.new(x or 0, y or 0, 0), UserInputType = Enum.UserInputType.Gamepad1 }
		if state ~= "Change" then input.held[code] = state == "Begin" end
		local panel = bound["DrawerUI/p/Panel"]
		local result = if panel then panel.fn("", Enum.UserInputState[state], event) else Enum.ContextActionResult.Pass
		if state == "Begin" then input.InputBegan:Fire(event, false) elseif state == "End" then input.InputEnded:Fire(event) end
		return result
	end
	local function tap(name)
		local result = send("Begin", Key[name])
		send("End", Key[name])
		task.wait(0.05)
		return result
	end
	local function push(stick, x, y, seconds)
		send("Change", stick, x, y)
		h.frame:Fire(seconds)
	end
	local function rest(stick) push(stick, 0, 0, 0.01) end
	local left, right = Key.Thumbstick1, Key.Thumbstick2
	local function open()
		bound["DrawerUI/p/Pad"].fn("", Enum.UserInputState.Begin, { KeyCode = Key.ButtonR3, UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero })
		task.wait(0.05)
	end
	local function toggleWith() input.held = { [Key.DPadDown] = true } open() input.held = {} h.frame:Fire(0.01) end
	local function at(name) local object = window(name) return `{object.Position.X.Offset} {object.Position.Y.Offset}` end
	local function title() local bar = screen:find("ArrangeBar") return if bar then bar:find("Title").Text else nil end
	local function hints() return h.hintsIn(screen:find("ArrangeBar"):find("Hints")) end
	local button

	start()
	button = tab:find("Arrange with the gamepad")
	W:Open()
	is(button.Visible, false, "nothing for a mouse, which can drag them")
	click(button:find("Action"))
	is(title(), nil, "nor does it start without a gamepad")
	W:Close()
	task.wait(0.05)
	toggleWith()
	is(button.Visible, true, "but it is there for a gamepad")
	is(tap("ButtonX"), Enum.ContextActionResult.Pass, "X is still the game's")
	is(h.genv.shots, 1, "or the script's")

	-- starting
	local home = `{drawer.AnchorPoint}`
	click(button:find("Action"))
	is(title(), "A  ·  2 of 3  ·  Shows with the menu", "starts on the first one that shows")
	is(`{drawer.AnchorPoint}`, "0, 0", "with the panel out of the way")
	h.frame:Fire(0.01)
	is(screen:find("Ring").Visible, false, "and its own highlight off")
	local ring = screen:find("ArrangeRing")
	is(`{ring.Position.X.Offset} {ring.Size.X.Offset}`, "100 200", "a ring around it")

	-- moving. The harness has them at 100, 0, 200 by 20, on a screen of 1000 by 700
	W:Set("uiSnapOverlays", false)
	push(left, 1, 0, 0.1)
	is(at("A"), "170 0", "the left stick: 700 pixels a second")
	push(left, 0.5, 0, 0.1)
	is(at("A"), "187 0", "a light push is slower")
	push(left, 0.1, 0.1, 0.1)
	is(at("A"), "187 0", "a stick that isn't quite in the middle does nothing")
	push(left, 0, -1, 0.5)
	is(at("A"), "187 350", "down is down")
	push(left, 1, 0, 9)
	is(at("A"), "800 350", "not off the screen")
	push(left, -1, 0, 0.1)
	is(at("A"), "730 350", "and back at once")
	rest(left)
	is(tap("DPadLeft"), Enum.ContextActionResult.Sink, "the game hears nothing of it")
	is(at("A"), "729 350", "the D-pad: one pixel")
	send("Begin", Key.DPadUp)
	h.frame:Fire(0.01)
	is(at("A"), "729 349", "one, however long the frame")
	task.wait(0.45)
	h.frame:Fire(0.01)
	h.frame:Fire(0.01)
	is(at("A"), "729 345", "held, it goes on")
	send("End", Key.DPadUp)
	task.wait(0.12)
	h.frame:Fire(0.01)
	is(at("A"), "729 345", "until it is let go")

	-- snapping, with its line
	W:Set("uiSnapOverlays", true)
	local guideX = screen:find("GuideX")
	push(left, 1, 0, 0.1) -- to 799
	is(`{at("A")} {guideX.Visible}`, "800 340 true", "the edge, and the middle")
	rest(left)
	is(guideX.Visible, false, "the line goes when the stick is let go")
	for _ = 1, 3 do push(left, -0.5, 0, 0.04) end -- 7 pixels each
	is(at("A"), "779 340", "a slow push gets away from the edge")
	rest(left)
	W:Set("uiSnapOverlays", false)

	-- the bar never lies over it
	local bar = screen:find("ArrangeBar")
	is(bar.AnchorPoint.Y, 1, "at the bottom")
	window("A").fake.AbsolutePosition = V2.new(100, 600)
	h.frame:Fire(0.01)
	is(bar.AnchorPoint.Y, 0, "or at the top")
	window("A").fake.AbsolutePosition = nil

	-- resizing
	local function size(name) local object = window(name) return `{object.Size.X.Offset} {object:find("UISizeConstraint").MinSize.Y}` end
	window("A").fake.AbsoluteSize = V2.new(200, 60) -- three lines
	push(right, 1, 0.1, 0.1)
	window("A").fake.AbsoluteSize = nil
	rest(right)
	is(size("A"), "270 28", "the right stick: wider, and its height still fits the text")
	push(right, 0, -1, 0.1)
	is(size("A"), "200 90", "taller")
	push(right, -1, 0, 9)
	push(right, 1, 0, 0.1)
	is(size("A"), "170 90", "not too small, and back at once")
	rest(right)

	-- the buttons
	is(tap("ButtonA"), Enum.ContextActionResult.Sink, "A")
	is(title(), "A  ·  2 of 3  ·  Pinned", "pins it")
	is(string.find(hints(), "Unpin", 1, true) ~= nil, true, "and would unpin it now")
	is(tap("ButtonX"), Enum.ContextActionResult.Sink, "X is the panel's now")
	is(h.genv.shots, 1, "not the script's")
	is(`{title()} {window("A").Visible}`, "A  ·  2 of 3  ·  Hidden true", "hides it, but it can be seen while it is picked")
	tap("ButtonR1")
	is(`{title()} {window("A").Visible}`, "B  ·  3 of 3  ·  Pinned false", "the next one")
	tap("ButtonR1")
	is(`{title()} {window("Gone").Visible}`, "Gone  ·  1 of 3  ·  Hidden true", "then the first, which was hidden all along")
	tap("ButtonX")
	is(title(), "Gone  ·  1 of 3  ·  Shows with the menu", "X shows it")
	tap("ButtonL1") tap("ButtonL1")
	tap("ButtonY")
	is(`{size("A")} {window("A").Parent.Name}`, "200 28 Overlays", "Y: back in line, at its own size")

	-- done, with a stick held
	push(left, 0, -1, 0.01)
	tap("ButtonB")
	is(`{title()} {screen:find("ArrangeRing")} {drawer.AnchorPoint}`, `nil nil {home}`, "B: the panel is back")
	is(`{window("Gone").Visible} {window("A").Visible} {guideX.Visible}`, "true false false", "and what is hidden is hidden")
	is(screen:find("Ring") ~= nil and screen:find("Ring").Parent == drawer, true, "its highlight too")
	is(drawer.Visible, true, "still open")
	send("Change", left, 0, 0)
	h.frame:Fire(0.01)

	-- again: on the one from before
	click(button:find("Action"))
	is(string.sub(title(), 1, 1), "A", "still picked")
	-- what else ends it
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = V3.zero }, false)
	task.wait(0.05)
	is(`{title()} {drawer.AnchorPoint} {button.Visible}`, `nil {home} false`, "the mouse took over")
	tap("ButtonL3") tap("DPadUp")
	click(button:find("Action"))
	is(title() ~= nil, true, "on again")
	task.spawn(function() click(screen:find("ask"):find("Action")) end)
	task.wait(0.05)
	is(`{title()} {screen:find("Dialog") ~= nil}`, "nil true", "a question comes first")
	is(screen:find("Ring").Parent.Name, "Dialog", "and the gamepad can answer it")
	tap("ButtonB")
	is(`{screen:find("Dialog")} {drawer.Visible}`, "nil true", "no")
	click(button:find("Action"))
	toggleWith()
	is(`{title()} {drawer.Visible}`, "nil false", "closing the menu ends it")
	toggleWith()
	is(`{drawer.AnchorPoint}`, home, "and it opens as always")

	-- kept
	click(button:find("Action"))
	push(left, 0, -1, 0.5)
	rest(left)
	tap("ButtonB")
	task.wait(0.6)
	W:Destroy()
	start()
	is(at("A"), "100 357", "its place is saved, with the 7 pixels from before")

	-- a direction that was held as it started and is let go meanwhile
	tap("ButtonR1") -- to the Overlays tab, onto the button
	button = tab:find("Arrange with the gamepad"):find("Action")
	local switch = tab:find("Snap into place"):find("Snap into place")
	button.fake.AbsolutePosition, switch.fake.AbsolutePosition = V2.new(100, 100), V2.new(100, 400)
	h.frame:Fire(0.01)
	local on = screen:find("Ring").Position.Y.Offset
	send("Begin", Key.DPadDown)
	click(button)
	send("End", Key.DPadDown)
	tap("ButtonB")
	task.wait(0.45)
	h.frame:Fire(0.01)
	is(screen:find("Ring").Position.Y.Offset, on, "doesn't go on when the panel is back")
	send("Begin", Key.DPadDown)
	h.frame:Fire(0.01)
	is(screen:find("Ring").Position.Y.Offset > on, true, "it would move otherwise")
	send("End", Key.DPadDown)
	h.frame:Fire(0.01)

	-- the end of the script while it is on. The menu is open already, as it was before
	tap("DPadUp")
	click(tab:find("Arrange with the gamepad"):find("Action"))
	is(title() ~= nil, true, "on")
	W:Destroy()
	is(#root.children, 0, "all gone")

	-- none to arrange
	W = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "p" }) W:AddOverlaysTab() return W]])()
	screen = root:find("DrawerUI_p")
	toggleWith()
	is(screen:find("Arrange with the gamepad").Visible, false, "without overlays there is no button")
	W:Destroy()
end)
