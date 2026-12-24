-- With a VR headset: lune run tests/vr
local h = require("./harness")
local task = require("@lune/task")
local env, root, bound, input, vr, gui = h.env, h.root, h.bound, h.input, h.vr, h.gui
local click, is = h.click, h.is
local Enum = env.Enum
local Key, Pointer, PASS = Enum.KeyCode, Enum.VRLaserPointerMode, Enum.ContextActionResult.Pass

h.test(function()
	env.G = h.genv
	h.genv.fired = 0
	-- As some headsets do it: the events come, but nothing counts as held down
	input.GetConnectedGamepads = function() return {} end
	input.IsGamepadButtonDown = function() return false end
	vr.VREnabled, vr.LaserPointer = true, Pointer.Disabled

	local W, screen
	local function start()
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "v", Store = false, ButtonIcons = "Text", PadToggle = "DPadUp+ButtonR3" })
			local T = W:AddTab({ Name = "Main" })
			T:AddToggle({ Name = "switch", Flag = "switch" })
			T:AddKeybind({ Name = "bind", Default = "T", Pad = "ButtonL1+ButtonX", Flag = "bind", Pressed = function() G.fired += 1 end })
			W:AddTab({ Name = "Two" })
			W:AddSettingsTab() return W]])()
		task.wait(0.05)
		screen = root:find("DrawerUI_v")
	end
	start()
	local function send(state, code)
		local event = { KeyCode = code, Position = env.Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 }
		local result = PASS
		for _, name in { "Pad", "Panel" } do -- the one that opens it is above the panel's
			local action = bound[`DrawerUI/v/{name}`]
			if result == PASS and action and table.find(action.keys, code) then
				result = action.fn("", Enum.UserInputState[state], event)
			end
		end
		if state == "Begin" then input.InputBegan:Fire(event, result ~= PASS) else input.InputEnded:Fire(event) end
		for _ = 1, 3 do h.frame:Fire(0.01) end
	end
	local function tap(code) send("Begin", code) send("End", code) task.wait(0.05) end
	local function hints() return h.hintsIn(screen:find("Hints")) end

	-- opening
	tap(Key.ButtonR3)
	is(W:IsOpen(), false, "one stick alone is the game's")
	send("Begin", Key.ButtonL3)
	send("Begin", Key.ButtonR3)
	is(W:IsOpen(), true, "both sticks open it, instead of a D-pad that isn't there")
	is(vr.LaserPointer, Pointer.Pointer, "with the laser, which this game hides")
	is(gui.SelectedCoreObject ~= nil, true, "and brings the board back")
	send("End", Key.ButtonL3)
	send("End", Key.ButtonR3)
	is(W:IsOpen(), true, "once")
	task.wait(0.15)
	is(gui.SelectedCoreObject, nil, "without leaving something selected")
	is(hints(), "Left stick Move    A Select    Left grip / Right grip Switch tab    B Close    Left stick press + Right stick press Open / close", "the names on the controllers")

	-- a button that is held is one press
	send("Begin", Key.ButtonA)
	task.wait(0.05)
	is(W:Get("switch"), true, "A flips the switch")
	for _ = 1, 5 do h.frame:Fire(0.01) end
	send("End", Key.ButtonA)
	task.wait(0.05)
	is(W:Get("switch"), true, "once, however long it is held")

	-- the laser clicks like a mouse
	input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Key.None, Position = env.Vector3.zero }, true)
	input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Key.None, Position = env.Vector3.zero })
	is(string.find(hints(), "Esc", 1, true), nil, "still no keys of a keyboard")
	local box = screen:find("bind"):find("Key")
	is(box.Text, "Left grip + X", "nor on a shortcut")
	local own = screen:find("Scroll"):find("Settings"):find("Open / close"):find("Key")
	is(own.Text, "Left stick press + Right stick press", "the settings show what opens it here")
	click(box)
	is(box.Text, "Press buttons…", "a click on it asks for buttons")
	local function record(state, code)
		local event = { KeyCode = code, UserInputType = Enum.UserInputType.Gamepad1, Position = env.Vector3.zero }
		bound["DrawerUI/v/Record"].fn("", Enum.UserInputState[state], event)
		if state == "Begin" then input.InputBegan:Fire(event, true) else input.InputEnded:Fire(event) end
		h.frame:Fire(0.01)
	end
	record("Begin", Key.ButtonR1)
	record("Begin", Key.ButtonY)
	record("End", Key.ButtonY)
	is(W:Get("bind.pad"), "ButtonR1+ButtonY", "and takes both that are held")
	input.InputEnded:Fire({ KeyCode = Key.ButtonR1, UserInputType = Enum.UserInputType.Gamepad1 })
	W:Set("bind.pad", "ButtonL1+ButtonX")

	-- the menu button folds the board away: the panel can't be seen, so the game has its controls
	local function taken(code)
		local action = bound["DrawerUI/v/Panel"]
		return action ~= nil and table.find(action.keys, code) ~= nil
	end
	local function state() return `{taken(Key.Thumbstick1)} {screen:find("Ring").Visible} {vr.LaserPointer.Name} {gui.GuiNavigationEnabled} {W:IsOpen()}` end
	tap(Key.DPadDown) -- the gamepad is in use
	is(state(), "true true Pointer false true", "taken while it is in sight")
	tap(Key.ButtonSelect)
	is(state(), "false false Disabled true true", "folded away: all is the game's, and the panel is still open")
	tap(Key.ButtonA)
	tap(Key.ButtonB)
	is(`{W:Get("switch")} {W:IsOpen()}`, "true true", "no button does something to what can't be seen")
	send("Begin", Key.ButtonL1)
	send("Begin", Key.ButtonX)
	is(h.genv.fired, 1, "the script's shortcuts go on")
	send("End", Key.ButtonL1)
	send("End", Key.ButtonX)
	h.genv.fired = 0
	tap(Key.ButtonSelect)
	is(state(), "true true Pointer false true", "and back")
	send("Begin", Key.ButtonSelect)
	task.wait(1.1)
	send("End", Key.ButtonSelect)
	is(taken(Key.ButtonA), true, "a long press does something else")
	tap(Key.ButtonSelect)
	local function both() send("Begin", Key.ButtonL3) send("Begin", Key.ButtonR3) send("End", Key.ButtonL3) send("End", Key.ButtonR3) end
	both()
	is(`{gui.SelectedCoreObject ~= nil} {state()}`, "true true true Pointer false true", "what opens it brings the board back, and doesn't close it")
	task.wait(0.15)
	tap(Key.ButtonSelect)
	tap(Key.ButtonStart)
	is(taken(Key.ButtonA), true, "Roblox's own menu brings it back too")

	-- where Roblox tells about the board, that counts
	W:Destroy()
	task.wait(0.05)
	local rendering = h.signal()
	root.fake.UserGuiRenderingChanged = rendering
	start()
	both()
	task.wait(0.15)
	rendering:Fire(true, nil)
	is(state(), "false false Disabled true true", "hidden")
	tap(Key.ButtonSelect)
	is(taken(Key.ButtonA), false, "the menu button isn't counted twice")
	both()
	is(taken(Key.ButtonA), false, "not before it is really back")
	rendering:Fire(true, screen)
	is(taken(Key.ButtonA), true, "now it is")
	input.GetFocusedTextBox = function() return screen end
	rendering:Fire(true, nil)
	is(taken(Key.ButtonA), true, "Roblox's keyboard instead of the board: still in use")
	input.GetFocusedTextBox = function() return nil end
	rendering:Fire(true, screen)
	task.wait(0.15)

	-- closed while folded, and opened again later
	rendering:Fire(true, nil)
	W:Close()
	rendering:Fire(true, screen)
	is(taken(Key.ButtonA), false, "a closed panel takes nothing when the board comes back")
	both()
	is(state(), "true true Pointer false true", "opened as always")
	task.wait(0.15)

	-- closing
	tap(Key.ButtonB)
	is(W:IsOpen(), false, "B closes it")
	is(vr.LaserPointer, Pointer.Disabled, "the laser is the game's again")

	-- the script's own shortcuts
	send("Begin", Key.ButtonL1)
	send("Begin", Key.ButtonX)
	is(h.genv.fired, 1, "two buttons at once")
	send("End", Key.ButtonL1)
	send("End", Key.ButtonX)
	tap(Key.ButtonX)
	is(h.genv.fired, 1, "not one of them")
	send("Begin", Key.ButtonL1)
	input.WindowFocusReleased:Fire()
	send("Begin", Key.ButtonX)
	is(h.genv.fired, 1, "what was let go outside of Roblox isn't held any more")

	-- the headset comes off
	vr.VREnabled = false
	vr.changed:Fire()
	is(table.find(bound["DrawerUI/v/Pad"].keys, Key.DPadUp) ~= nil, true, "the usual buttons are back")
	W:Open()
	is(gui.SelectedCoreObject, nil, "nothing to bring back on a screen")
	is(string.find(hints(), "Esc", 1, true) ~= nil, true, "and the keyboard's keys")
end)
