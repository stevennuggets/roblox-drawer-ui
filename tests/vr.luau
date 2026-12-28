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
	gui.ReducedMotionEnabled = true -- without animations at first

	local W, screen
	h.genv.float = false -- on Roblox's board first
	local function start()
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "v", Mode = "Drawer", Store = false, LookDelay = 0, ButtonIcons = "Text", PadToggle = "DPadUp+ButtonR3", FloatInVR = G.float })
			local T = W:AddTab({ Name = "Main" })
			T:AddToggle({ Name = "switch", Flag = "switch" })
			T:AddKeybind({ Name = "bind", Default = "T", Pad = "ButtonL1+ButtonX", Flag = "bind", Pressed = function() G.fired += 1 end })
			W:AddTab({ Name = "Two" }) W:AddOverlaysTab()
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

	-- no highlight for who uses the laser
	is(screen:find("Ring").Visible, false, "nothing is highlighted as it opens")
	tap(Key.ButtonA)
	is(`{W:Get("switch")} {screen:find("Ring").Visible}`, "false true", "a button shows it first, and presses nothing unseen")
	tap(Key.ButtonL3) tap(Key.ButtonR3)
	send("Begin", Key.ButtonB) send("End", Key.ButtonB)
	is(W:IsOpen(), false, "B closes it")
	send("Begin", Key.ButtonL3) send("Begin", Key.ButtonR3) send("End", Key.ButtonL3) send("End", Key.ButtonR3)
	is(screen:find("Ring").Visible, false, "opened again: none")
	bound["DrawerUI/v/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = Key.Thumbstick1, Position = env.Vector3.new(0, -1, 0), UserInputType = Enum.UserInputType.Gamepad1 })
	h.frame:Fire(0.01)
	is(screen:find("Ring").Visible, true, "until the stick is used")
	bound["DrawerUI/v/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = Key.Thumbstick1, Position = env.Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
	h.frame:Fire(0.01)
	task.wait(0.15) -- as above: what brings the board back is selected for a moment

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
	is(`{W:Get("bind.vr")} {W:Get("bind.pad")} {W:Get("bind")}`, "ButtonR1+ButtonY ButtonL1+ButtonX T", "and takes both that are held, only for VR")
	input.InputEnded:Fire({ KeyCode = Key.ButtonR1, UserInputType = Enum.UserInputType.Gamepad1 })
	W:Set("bind.pad", "None") -- not what counts here
	W:Set("bind.vr", "ButtonL1+ButtonX")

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
	is(state(), "true false Pointer false true", "opened as always")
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
	W:Destroy()
	task.wait(0.05)
	root.fake.UserGuiRenderingChanged = nil

	-- --- on a board of its own ---
	local CF, V3, V2, camera = env.CFrame, env.Vector3, env.Vector2, h.camera
	local function frames(count) for _ = 1, count do h.frame:Fire(0.02) end end
	local function near(a, b) return (a - b).Magnitude < 0.01 end
	vr.hands.Head = CF.new(0, 5, 0)
	h.genv.float = nil -- it is so by default
	start()
	is(root:find("DrawerUI_v_VR"), nil, "not without a headset")
	local setting = screen:find("Separate from Roblox's menus")
	is(setting.Visible, false, "nor a setting for it")
	W:Set("uiHandle", true)
	is(screen:find("Handle").Visible, true, "but the button that opens it")
	W:AddOverlay({ Name = "Clock", Text = "12:00", Pinned = true })
	vr.VREnabled = true
	vr.changed:Fire()
	frames(1)
	task.wait(0.05)
	local own, board = root:find("DrawerUI_v_VR"), camera:find("DrawerUI_v_VR")
	is(`{own.ClassName} {own.Parent == screen.Parent} {own.Adornee == board} {own.AlwaysOnTop}`, "SurfaceGui true true true", "with one, there is a board")
	is(`{own:find("Drawer") ~= nil} {root:find("DrawerUI_v_VR_View"):find("Clock").Visible} {own:find("Toasts") ~= nil} {#screen.children}`, "true true true 0", "with all of it, messages too, and one for the overlays")
	is(setting.Visible, true, "and one setting for that")
	is(`{own:find("Handle").Visible} {board.CanQuery} {board.CanCollide}`, "false false false", "nothing on it is in the way while the panel is closed")
	is(near(board.Position, V3.new(0, 5, -2.325)), true, "in front of the eyes")
	is(board.CFrame.LookVector.Z > 0.99, true, "facing them")

	-- closed: fixed to the view
	local function inView() -- the middle of the board is straight ahead, and it isn't tilted
		local eyes = camera.CFrame * vr.hands.Head
		return near(board.Position, eyes * V3.new(0, 0, -2.325)) and near(board.CFrame.UpVector, eyes.UpVector) and near(board.CFrame.LookVector, -eyes.LookVector)
	end
	for _, turn in { CF.Angles(0, 0.3, 0), CF.Angles(0.7, 2, 0), CF.Angles(-0.5, -3, 0.4) } do
		vr.hands.Head = CF.new(0.2, 5, 0.1) * turn
		camera.CFrame = CF.new(100, 0, 7) * CF.Angles(0, 1, 0)
		frames(20)
		is(inView(), true, "straight ahead, wherever one looks")
		vr.hands.Head *= CF.Angles(0.05, 0.1, 0)
		frames(1)
		is(inView(), true, "at once, without lagging behind")
	end
	camera.CFrame = CF.new()
	vr.hands.Head = CF.new(0, 5, 0)

	-- open: something to point at, so it goes with the player, but with the head only once it is out of view
	W:Open()
	frames(1)
	camera.CFrame = CF.new(100, 0, 0)
	frames(1)
	is(near(board.Position, V3.new(100, 5, -2.325)), true, "walks along")
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(25), 0)
	frames(50)
	is(near(board.Position, V3.new(100, 5, -2.325)), true, "one can look at its edge")
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(90), 0)
	frames(1)
	is(board.Position.X < 100 and board.Position.X > 98.5, true, "looking away: it follows")
	frames(100)
	is((board.Position - V3.new(97.675, 5, 0)).Magnitude < 0.1, true, "until it is in front again")
	camera.HeadScale = 2
	frames(1)
	is(`{math.round(board.Size.X * 10)} {math.round(board.Position.X)} {math.round(board.Position.Y)}`, "50 95 10", "as large and as far away for a large player")
	camera.HeadScale = 1
	camera.HeadLocked = false
	camera.CFrame = CF.new(100, 0, 0) * vr.hands.Head
	frames(1)
	is((board.Position - V3.new(97.675, 5, 0)).Magnitude < 0.1, true, "also where the game moves the camera with the head")
	camera.HeadLocked, camera.CFrame = true, CF.new()
	vr.hands.Head = CF.new(0, 5, 0)
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(-0.6, 0, 0.2)
	W:Close()
	W:Open()
	frames(1)
	is(near(board.Position, V3.new(0, 5, -2.325)), true, "opens upright, also while one looks down")
	W:Close()
	frames(1)
	is(inView() or near(board.Position, V3.new(0, 5, -2.325)), false, "closed: on its way to being fixed")
	frames(20)
	is(inView(), true, "until it is")

	-- other places for it, while the panel is closed
	local ways = own:find("In VR, show overlays")
	is(ways.Visible, true, "a choice in the Overlays tab")
	local straight = CF.new(0, 5, 0)
	local function pick(way)
		W:Set("uiVROverlays", way)
		vr.hands.Head = straight
		camera.CFrame = CF.new()
		W:Open()
		frames(1)
		W:Close()
		frames(40)
	end
	local ahead = V3.new(0, 5, -2.325)
	pick("Smooth")
	vr.hands.Head = straight * CF.Angles(0, 0.5, 0)
	frames(1)
	is(inView() or near(board.Position, ahead), false, "gliding: a bit behind")
	frames(100)
	is(inView(), true, "and there soon")
	pick("Away")
	vr.hands.Head = straight * CF.Angles(0, 0.4, 0)
	frames(40)
	is(near(board.Position, ahead), true, "holding still")
	vr.hands.Head = straight * CF.Angles(0, 1.5, 0)
	frames(200)
	is((board.Position - straight * CF.Angles(0, 1.5, 0) * V3.new(0, 0, -2.325)).Magnitude < 0.1, true, "until one looks away")
	pick("Front")
	vr.hands.Head = straight * CF.Angles(0, 1.5, 0)
	camera.CFrame = CF.new(30, 0, 0)
	frames(40)
	is(near(board.Position, ahead + V3.new(30, 0, 0)), true, "in front: goes along, but not with the head")
	pick("World")
	vr.hands.Head = straight * CF.Angles(0, 1.5, 0)
	camera.CFrame = CF.new(30, 0, 0)
	frames(40)
	is(near(board.Position, ahead), true, "in the game: stays there")
	W:Open()
	frames(1)
	is(near(board.Position, camera.CFrame * vr.hands.Head * V3.new(0, 0, -2.325)), true, "until the panel opens elsewhere")
	W:Close()
	frames(1)
	camera.CFrame = CF.new()
	frames(1)
	is(math.round(board.Position.X), 28, "and is left there")
	W:Set("uiHandSize", 40)
	W:Set("uiArmSize", 30)
	pick("LeftHand")
	is(inView(), true, "no such controller: in the view")
	vr.hands.LeftHand = CF.new(-1, 4, -1)
	frames(40)
	is((board.Position - V3.new(-1, 4.5, -1.1)).Magnitude < 0.05, true, "above the hand")
	is(`{math.round(board.Size.X * 100)} {board.CFrame.LookVector.Y > 0.4} {board.CFrame.LookVector.Z > 0.8}`, "100 true true", "small, and leaning back to the eyes")
	vr.hands.LeftHand = CF.new(-1, 3, -1)
	frames(1)
	is((board.Position - V3.new(-1, 3.5, -1.1)).Magnitude < 0.05, true, "goes with it")
	local function sizes() return `{own:find("Size on your hand").Visible} {own:find("Size on your arm").Visible}` end
	is(sizes(), "true false", "a size for it")
	local low = board.CFrame * V3.new(0, -board.Size.Y / 2, 0)
	W:Set("uiHandSize", 100)
	frames(1)
	is(`{math.round(board.Size.X * 100)} {near(board.CFrame * V3.new(0, -board.Size.Y / 2, 0), low)}`, "250 true", "larger: it grows up from the hand, not over it")
	W:Set("uiHandSize", 40)
	frames(1)
	-- only while it is parallel to the view
	is(own.Enabled, true, "faces the eyes: shows")
	local function turn(degrees) -- its face, up from the view; it is off to the side
		vr.hands.LeftHand = CF.new(-3, 4, -1) * CF.Angles(math.rad(30 + degrees), 0, 0)
		frames(1)
		return own.Enabled
	end
	is(`{turn(0)} {turn(30)} {turn(39)} {turn(50)}`, "true true true false", "turned away: gone")
	is(`{turn(39)} {turn(30)}`, "false true", "and no flicker at the edge")
	turn(90)
	local held = vr.hands.LeftHand
	vr.hands.Head = CF.lookAt(straight.Position, (held * CF.new(0, 0.5, -0.1)).Position)
	frames(1)
	is(own.Enabled, false, "looked right at from the side: still gone")
	vr.hands.LeftHand = CF.new(held.Position) * vr.hands.Head * CF.Angles(math.rad(30), 0, 0)
	frames(1)
	is(own.Enabled, true, "until it is turned to the view")
	vr.hands.Head = straight * CF.Angles(0, -2, 0)
	frames(1)
	is(own.Enabled, false, "looked away from: gone")
	local switch = own:find("Hide unless facing you")
	is(switch.Visible, true, "a switch for that")
	W:Set("uiLookToShow", false)
	frames(1)
	is(own.Enabled, true, "off: it always shows")
	W:Set("uiLookToShow", true)
	W:Open()
	frames(1)
	is(own.Enabled, true, "the panel always shows")
	W:Close()
	frames(40)
	is(own.Enabled, false, "closed: it doesn't")
	W:Set("uiVROverlays", "View")
	frames(1)
	is(own.Enabled, true, "and so do overlays elsewhere")
	is(switch.Visible, false, "which need no switch")

	-- it fades
	vr.hands.LeftHand = CF.new(-3, 4, -1) * CF.Angles(math.rad(30), 0, 0) -- faces the view
	pick("LeftHand")
	gui.ReducedMotionEnabled = false
	local surface = root:find("DrawerUI_v_VR_LeftHand")
	local fader, clock = surface:find("BoardFader"), surface:find("Clock")
	local function faded() return `{surface.Enabled} {math.round(fader.GroupTransparency * 100)} {clock:IsDescendantOf(fader)}` end
	is(faded(), "true 0 false", "there: not in the group, which can blur it")
	vr.hands.LeftHand *= CF.Angles(math.rad(90), 0, 0)
	frames(5)
	is(faded(), "true 40 true", "turned away: fading out")
	vr.hands.LeftHand *= CF.Angles(math.rad(-90), 0, 0)
	frames(2)
	is(faded(), "true 24 true", "back meanwhile: it turns around there")
	frames(4)
	is(faded(), "true 0 false", "and is there again")
	vr.hands.LeftHand *= CF.Angles(math.rad(90), 0, 0)
	frames(13)
	is(surface.Enabled, false, "away for long enough: gone")
	-- how long it takes, and how far it can be turned
	W:Set("uiLookDelay", 2)
	vr.hands.LeftHand *= CF.Angles(math.rad(-90), 0, 0)
	frames(95)
	is(surface.Enabled, false, "not before two seconds")
	vr.hands.LeftHand *= CF.Angles(math.rad(90), 0, 0)
	frames(1)
	vr.hands.LeftHand *= CF.Angles(math.rad(-90), 0, 0)
	frames(95)
	is(surface.Enabled, false, "which start again after looking away")
	frames(10)
	is(surface.Enabled, true, "then it does")
	frames(20)
	vr.hands.LeftHand *= CF.Angles(math.rad(90), 0, 0)
	frames(5)
	vr.hands.LeftHand *= CF.Angles(math.rad(-90), 0, 0)
	frames(10)
	is(faded(), "true 0 false", "turned back before it was gone: no wait")
	W:Set("uiLookDelay", 0)
	vr.hands.LeftHand *= CF.Angles(math.rad(50), 0, 0)
	frames(20)
	is(surface.Enabled, false, "50 degrees is too far")
	W:Set("uiLookAngle", 60)
	frames(20)
	is(surface.Enabled, true, "until it may be")
	local function sliders() return `{own:find("Sensitivity").Visible} {own:find("Delay before they show").Visible}` end
	is(sliders(), "true true", "sliders for both")
	W:Set("uiLookToShow", false)
	task.wait(0.05)
	is(sliders(), "false false", "which do nothing when it always shows")
	W:Set("uiLookToShow", true)
	W:Set("uiLookAngle", 35)
	W:Open()
	frames(1)
	is(`{own.Enabled} {own:find("BoardFader").GroupTransparency}`, "true 0", "the panel is there at once")
	W:Close()
	gui.ReducedMotionEnabled = true

	-- a watch: the arm across the chest, the back of the hand up, and the eyes on it
	for _, side in { { "Left", 1 }, { "Right", -1 } } do
		local right = V3.new(side[2], 0, 0) -- where that hand points
		pick(`{side[1]}Arm`)
		vr.hands[`{side[1]}Hand`] = CF.fromMatrix(V3.new(0, 4, -1), V3.new(0, -side[2], 0), V3.zAxis, -right)
		vr.hands.Head = CF.lookAt(straight.Position, V3.new(0, 4, -1))
		frames(40)
		local face = board.CFrame
		is(sizes(), "false true", "a size of its own")
		is(near(face.LookVector, V3.yAxis), true, "it faces up")
		is(near(-face.RightVector, V3.xAxis), true, "its text runs to the right")
		is(near(face.UpVector, -V3.zAxis), true, "and its top is away from the chest")
		is((board.Position - V3.new(-0.45 * side[2], 4.2, -1)).Magnitude < 0.05, true, "on top of the wrist, behind the hand")
		is(`{math.round(board.Size.X * 100)} {own.Enabled}`, "75 false", "small, and gone while it is seen from the side")
		vr.hands.Head = straight * CF.Angles(-1.1, 0, 0)
		frames(1)
		is(own.Enabled, true, "shows when parallel to the view")
		vr.hands.Head = straight
		frames(1)
		is(own.Enabled, false, "gone when one looks up")
	end
	vr.hands.RightHand = nil
	vr.hands.LeftHand = CF.new(-1, 3, -1)
	pick("LeftHand")
	W:Open()
	frames(1)
	is(`{math.round(board.Size.X * 100)} {near(board.Position, ahead)}`, "250 true", "the panel is large and in front")
	W:Close()
	vr.hands.LeftHand = nil
	pick("View")
	task.wait(0.2)
	vr.hands.Head = CF.new(0, 5, 0)

	-- open
	both()
	frames(1)
	is(near(board.Position, V3.new(0, 5, -2.325)), true, "opens in front of the player")
	is(`{board.CanQuery} {gui.SelectedCoreObject} {screen:find("Dim")} {own:find("Dim").Visible}`, "true nil nil false", "for the laser, without Roblox's board and without darkening the world")
	local ring = own:find("Ring")
	local function has() return `{taken(Key.Thumbstick1)} {vr.LaserPointer.Name} {W:IsOpen()}` end
	is(has(), "true Pointer true", "the panel has the controls")
	tap(Key.ButtonSelect)
	is(has(), "true Pointer true", "the menu button hides Roblox's menus, not this one")
	tap(Key.ButtonSelect)

	-- the laser: its direction counts, as positions on a screen mean nothing here
	-- aims the right hand, 1 stud to the right of the head, at a pixel of the board
	local function aim(x, y)
		local to = V3.new((x / 1024 - 0.5) * 2.5, 5 + (0.5 - y / 768) * 1.875, -2.3)
		vr.hands.RightHand = CF.lookAt(V3.new(1, 5, 0), to)
	end
	local grip, drawer = own:find("Grip"), own:find("Drawer")
	local press = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Key.None, Position = V3.new(-900, 9, 0) }
	local wide = drawer.Size.X.Offset
	aim(684, 300)
	grip.InputBegan:Fire(press)
	frames(1)
	is(drawer.Size.X.Offset, wide, "pressed, nothing moved yet")
	aim(604, 330)
	input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = V3.new(5, 5, 0) })
	is(drawer.Size.X.Offset, wide, "not by the mouse")
	frames(1)
	is(drawer.Size.X.Offset, wide + 80, "dragged by the laser")
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(90), 0)
	frames(20)
	is(near(board.Position, V3.new(0, 5, -2.325)), true, "the board holds still for that")
	vr.hands.Head = CF.new(0, 5, 0)
	vr.hands.RightHand = CF.new(1, 5, 0) * CF.Angles(0, math.pi, 0)
	frames(1)
	is(drawer.Size.X.Offset, wide + 80, "pointing away changes nothing")
	input.InputEnded:Fire(press)
	aim(500, 300)
	frames(1)
	is(drawer.Size.X.Offset, wide + 80, "let go")

	-- typing
	input.GetFocusedTextBox = function() return screen end
	frames(1)
	is(`{board.CanQuery} {board.Position.Y > 0}`, "true true", "it stays: Roblox has no keyboard in VR to make room for")
	input.GetFocusedTextBox = function() return nil end

	-- what a game may do
	board:Destroy()
	frames(1)
	board = camera:find("DrawerUI_v_VR")
	is(own.Adornee == board and board.CanQuery, true, "a camera that was cleared: a new part")
	gui.MenuOpened:Fire()
	is(W:IsOpen(), false, "Roblox's own menu is behind it, so it closes")
	frames(1)
	is(board.CanQuery, false, "and lets the laser through")
	task.spawn(function() W:Confirm("sure?") end)
	frames(1)
	is(`{board.CanQuery} {own:find("Dialog") ~= nil}`, "true true", "a question is on the board too")
	tap(Key.ButtonB)
	is(W:IsOpen(), false, "and closes with its answer")

	-- without buttons that open it, there is the one on the screen
	W:Set("uiPadToggle", "None")
	task.wait(0.05)
	frames(1)
	is(`{own:find("Handle").Visible} {board.CanQuery}`, "true true", "the button shows if there is no other way in")
	W:Set("uiPadToggle", "DPadUp+ButtonR3")
	task.wait(0.05)
	W:Set("uiIgnoreSticks", "Both")
	task.wait(0.05)
	is(string.find(h.hintsIn(own:find("Hints")), "Left stick Move", 1, true), nil, "disabled in the menu: no hint that the stick moves something")
	is(string.find(h.hintsIn(own:find("Hints")), "Trigger + drag Scroll", 1, true) ~= nil, true, "but how to go on without")
	W:Set("uiIgnoreSticks", "None")
	task.wait(0.05)

	-- the laser scrolls: the page follows it while the trigger is held
	W:Open()
	click(own:find("Tabs"):find("Main"))
	frames(1)
	local page = own:find("Scroll")
	for _, at in { own:find("Drawer"), page } do at.fake.AbsolutePosition, at.fake.AbsoluteSize = V2.new(500, 0), V2.new(500, 700) end
	page.fake.AbsoluteCanvasSize, page.fake.AbsoluteWindowSize = V2.new(500, 1700), V2.new(500, 700)
	local PRESS = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Key.None, Position = V3.zero }
	local row, before = own:find("switch"):find("switch"), W:Get("switch")
	local function y() return math.round(page.CanvasPosition.Y) end
	local function scrolls(where, press, move)
		page.CanvasPosition = V2.new(0, 100)
		press(300)
		move(290)
		is(y(), 100, `{where}: a shaking hand doesn't scroll`)
		move(250)
		move(150)
		is(y(), 200, `{where}: up brings what is further down`)
		is(own:find("Veil").Active, true, `{where}: nothing under it is pressed`)
		move(699)
		is(y(), 0, `{where}: not past the start`)
		input.InputEnded:Fire(PRESS)
		row.Activated:Fire()
		is(`{W:Get("switch") == before} {own:find("Veil").Active}`, "true false", `{where}: nor by letting go`)
		task.wait(0.3)
	end
	local function point(to) -- the laser at x = 750 on the board, from far away so that it is almost straight
		local on = board.CFrame * V3.new(-(750 / 1024 - 0.5) * 2.5, (0.5 - to / 768) * 1.875, 0)
		local flat = camera.CFrame:Inverse() * on
		vr.hands.RightHand = CF.new(flat + V3.new(0, 0, 1))
		frames(1)
	end
	vr.GuiInputUserCFrame = Enum.UserCFrame.RightHand
	scrolls("own board", function(to) point(to) input.InputBegan:Fire(PRESS, true) end, point)
	point(300)
	input.InputBegan:Fire(PRESS, true)
	input.InputEnded:Fire(PRESS)
	row.Activated:Fire()
	task.wait(0.05)
	is(W:Get("switch") ~= before, true, "a click is still one")
	before = W:Get("switch")
	local hit = own:find("Size on your hand"):find("Hit") -- any slider
	for _, sliderFirst in { true, false } do
		page.CanvasPosition = V2.new(0, 100)
		point(300)
		if sliderFirst then hit.InputBegan:Fire(PRESS) end
		input.InputBegan:Fire(PRESS, true)
		if not sliderFirst then hit.InputBegan:Fire(PRESS) end
		point(150)
		input.InputEnded:Fire(PRESS)
		is(y(), 100, "a slider moves by itself, not the page")
	end

	-- the right stick scrolls it too, though the game doesn't get it
	local function right(x, y) return bound["DrawerUI/v/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = Key.Thumbstick2, Position = V3.new(x, y, 0), UserInputType = Enum.UserInputType.Gamepad1 }) end
	local function sticks(where)
		page.CanvasPosition = V2.new(0, 100)
		right(0, 0)
		is(right(0, -1) == Enum.ContextActionResult.Sink, true, `{where}: the game doesn't get the right stick`)
		frames(5) -- 0.1 s
		is(y(), 220, `{where}: down scrolls down`)
		right(0, 1)
		frames(50)
		is(y(), 0, `{where}: up scrolls up, not past the start`)
		right(0, 0)
		page.CanvasPosition = V2.new(0, 100)
		frames(5)
		is(y(), 100, `{where}: let go`)
		W:Set("uiIgnoreSticks", "Both")
		right(0, -1)
		frames(5)
		is(y(), 100, `{where}: not if the sticks are off for the menu`)
		W:Set("uiIgnoreSticks", "None")
		right(0, -1)
		W:Close()
		frames(5)
		W:Open()
		frames(5)
		is(y(), 100, `{where}: closing it stops that`)
	end
	sticks("own board")
	local dot = own:find("Dot")
	local folder, cursor, theirs = env.Instance.new("Folder"), env.Instance.new("Part"), env.Instance.new("SurfaceGui")
	folder.Name, cursor.Name, theirs.Enabled = "VRCoreEffectParts", "Cursor", true
	folder.Parent, cursor.Parent, theirs.Parent = camera, folder, cursor
	local beam = env.Instance.new("ParabolaAdornment")
	beam.Name, beam.Range, beam.Parent = "LaserPointerParabola", 50, root
	point(300)
	is(theirs.Enabled, false, "Roblox's own dot is gone meanwhile")
	local far = beam.Range
	is(far > 0.9 and far < 1.1, true, "and its laser ends at the board")
	beam.Range = 0.5
	frames(1)
	is(beam.Range, 0.5, "but it doesn't get longer")
	camera.HeadScale, beam.Range = 2, 50
	frames(1)
	is(math.abs(beam.Range - far * 2) < 0.01, true, "also for a player of another size")
	-- a game lends its camera to the gun until the next frame, when clicks are looked for
	local usual, seen = camera.CFrame, camera.CFrame:ToObjectSpace(board.CFrame)
	local function stands(origin) local now = origin:ToObjectSpace(board.CFrame) return near(now.Position, seen.Position) and near(now.LookVector, seen.LookVector) and near(now.UpVector, seen.UpVector) end
	camera.CFrame = usual * CF.new(3, 1, -2) * CF.Angles(0, 0.5, 0)
	is(stands(camera.CFrame), false, "the camera is away")
	h.beat:Fire(0.02)
	is(stands(camera.CFrame), true, "the board went along, so the laser hits the same spot")
	local eyes = vr.hands.Head
	camera.HeadLocked, camera.CFrame = false, usual * (eyes.Rotation + eyes.Position * 2)
	h.beat:Fire(0.02)
	is(stands(usual), true, "also if the game adds the head's movements itself")
	camera.HeadLocked, camera.CFrame = true, usual
	frames(1)
	is(stands(usual), true, "and it is drawn where it was")
	camera.HeadScale, beam.Range = 1, 50
	is(`{dot.Visible} {math.round(dot.Position.X.Offset)} {math.round(dot.Position.Y.Offset)}`, "true 750 300", "a dot where the laser points at")
	vr.hands.RightHand = CF.new(1, 5, 0) * CF.Angles(0, math.pi, 0)
	frames(1)
	is(`{dot.Visible} {theirs.Enabled} {beam.Range}`, "false true 50", "not while it points away: Roblox's is back")
	beam:Destroy()
	point(300)
	W:Close()
	frames(1)
	is(`{dot.Visible} {theirs.Enabled}`, "false true", "nor while the panel is closed")
	theirs.Enabled = false
	W:Open()
	frames(1)
	W:Close()
	frames(1)
	is(theirs.Enabled, false, "one that Roblox hides itself stays hidden")
	theirs.Enabled = true
	W:Open()
	frames(1)
	is(theirs.Enabled, false, "hidden again")

	-- off and on
	click(setting:find("Separate from Roblox's menus"))
	is(`{root:find("DrawerUI_v_VR")} {root:find("DrawerUI_v_VR_View")} {camera:find("DrawerUI_v_VR_View")} {camera:find("DrawerUI_v_VR")} {screen:find("Drawer") ~= nil} {screen:find("Clock") ~= nil}`, "nil nil nil nil true true", "switched off: all is on Roblox's board")
	is(theirs.Enabled, true, "with Roblox's dot")
	h.beat:Fire(0.02)
	folder:Destroy()
	is(W:IsOpen(), true, "still open")
	own = screen
	sticks("Roblox's board")
	tap(Key.DPadDown)
	tap(Key.ButtonSelect)
	tap(Key.ButtonSelect)
	is(screen:find("Ring").Visible, true, "the gamepad goes on where it was")
	input.InputBegan:Fire(PRESS, true)
	input.InputEnded:Fire(PRESS)
	W:Set("uiFloatInVR", true)
	W:Set("uiFloatInVR", false)
	task.wait(0.05)
	h.frame:Fire(0.01)
	is(screen:find("Ring").Visible, false, "but not again after the laser took over")
	scrolls("Roblox's board", function(to)
		input.InputBegan:Fire({ UserInputType = PRESS.UserInputType, KeyCode = Key.None, Position = V3.new(750, to, 0) }, true)
	end, function(to)
		input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, KeyCode = Key.None, Position = V3.new(750, to, 0) })
	end)
	tap(Key.ButtonSelect)
	is(taken(Key.ButtonA), false, "which the menu button hides")
	W:Set("uiFloatInVR", true)
	task.wait(0.05)
	is(taken(Key.ButtonA), true, "switched on while that is hidden: in sight again")
	frames(1)
	W:Destroy()
	task.wait(0.05)
	is(`{#root.children} {#camera.children} {next(h.steps)}`, "0 0 nil", "nothing is left behind")

	-- each game remembers where its overlays are
	local function join(id)
		if W then W:Destroy() end
		env.game.GameId = id
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "g", Store = DrawerUI.FileStore("g") }) W:AddOverlaysTab() W:AddSettingsTab() return W]])()
		task.wait(0.05)
		return W:Get("uiVROverlays")
	end
	local function choose(way) W:Set("uiVROverlays", way) task.wait(0.05) end
	W = nil
	is(join(1), "View", "the default")
	choose("LeftHand")
	is(join(2), "LeftHand", "another game starts with the last one picked")
	is(join(1), "LeftHand", "and the first one keeps it")
	choose("World")
	is(join(2), "World", "also when it was only visited, nothing picked")
	choose("Smooth")
	is(`{join(1)} {join(2)} {join(3)}`, "World Smooth Smooth", "each its own")
	W:Set("uiScale", 125)
	is(`{join(1)} {join(3)} {W:Get("uiScale")}`, "World Smooth 125", "and the other settings are the same everywhere")
	join(2)
	choose("View")
	is(`{join(1)} {join(2)}`, "World View", "back to the default counts too")
	W:Open()
	click(root:find("Reset everything to defaults"):find("Action"))
	click(root:find("Dialog"):find("OK"))
	is(`{join(1)} {join(2)} {join(3)}`, "View View View", "reset everywhere")
	W:Destroy()

	-- moving it on the hand, with the other one
	h.genv.gamepad = true
	local function again()
		if W then W:Destroy() end
		vr.hands = { Head = straight }
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "v", Mode = "Drawer", Store = DrawerUI.FileStore("a"), ButtonIcons = "Text", Gamepad = G.gamepad }) W:AddOverlaysTab() W:AddSettingsTab()
			W:AddOverlay({ Name = "A", Text = "a", Pinned = true }) W:AddOverlay({ Name = "B", Text = "b", Pinned = true }) return W]])()
		task.wait(0.05)
		own = root:find("DrawerUI_v_VR")
		frames(1)
		board = camera:find("DrawerUI_v_VR")
	end
	local function hand() board = camera:find("DrawerUI_v_VR_LeftHand") return root:find("DrawerUI_v_VR_LeftHand") end
	W = nil
	again()
	W:Set("uiVROverlays", "LeftHand")
	vr.hands.LeftHand, vr.hands.RightHand = CF.new(-1, 4, -1), CF.new(0, 4, -1)
	W:Open()
	frames(1)
	local button = own:find("Arrange with the VR controllers")
	is(`{button.Visible} {own:find("Arrange with the gamepad").Visible}`, "true false", "for the laser too, before a button was pressed")
	click(button:find("Action"))
	frames(30)
	hand()
	local function bar() local object = own:find("ArrangeBar") return if object then `{object:find("Title").Text} | {h.hintsIn(object:find("Hints"))}` else nil end
	is(bar(), "A  ·  1 of 2  ·  Pinned | Trigger + drag Move, or resize at the corner    Right grip Hold to move and tilt all that is there    Left grip Next overlay    Left stick Move    Right stick Resize    A Unpin    X Hide    Y Reset place and size    B Done", "what each button does")
	local function middle() return board.CFrame * CF.Angles(0, math.pi, 0) * CF.new(0, 0, 0.025) end -- it looks away from the player
	local first = middle()
	is(`{math.round(board.Size.X * 1000)} {board.CanQuery} {(first.Position - V3.new(-1, 4.703, -1.215)).Magnitude < 0.01}`, "1625 true true", "it is on the hand, though the panel is open")
	vr.hands.Head = straight * CF.Angles(0, 3, 0)
	frames(1)
	is(root:find("DrawerUI_v_VR_LeftHand").Enabled, true, "and shows from any side")
	vr.hands.Head = straight
	local function stick(code, x, y)
		bound["DrawerUI/v/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = code, Position = V3.new(x, y, 0), UserInputType = Enum.UserInputType.Gamepad1 })
	end
	stick(Key.Thumbstick1, 0, 0)
	stick(Key.Thumbstick2, 0, 0)
	vr.hands.RightHand = CF.new(0.5, 4, -1)
	frames(1)
	is(near(middle().Position, first.Position), true, "the other hand alone moves nothing")
	send("Begin", Key.ButtonR1)
	is(bar(), "Move your hand, then let go | Right stick Larger / smaller    Y Reset place and size", "held")
	is(near(middle().Position, first.Position), true, "nor does the grip")
	local turned = vr.hands.RightHand:Inverse() * first
	vr.hands.RightHand = CF.new(0.8, 4.3, -1.2) * CF.Angles(0.3, 0.2, 0.1)
	frames(1)
	local wanted = vr.hands.RightHand * turned
	is(near(middle().Position, wanted.Position) and near(middle().UpVector, wanted.UpVector) and near(middle().LookVector, wanted.LookVector), true, "both: it goes and turns with that hand")
	local a = root:find("DrawerUI_v_VR_LeftHand"):find("A")
	local where = a.Position
	stick(Key.Thumbstick1, 1, 0)
	stick(Key.Thumbstick2, 0, 1)
	frames(10) -- 0.2 s
	is(`{W:Get("uiHandSize")} {a.Position == where}`, "80 true", "the right stick up: larger, 70% a second. The overlay in it stays")
	stick(Key.Thumbstick1, 0, 0)
	stick(Key.Thumbstick2, 0, 0)
	frames(1)
	is(near(middle().Position, wanted.Position), true, "around its middle")
	send("End", Key.ButtonR1)
	vr.hands.RightHand = CF.new(3, 3, 3)
	frames(1)
	is(near(middle().Position, wanted.Position), true, "let go: stays on the hand")
	local from = vr.hands.LeftHand:Inverse() * wanted
	vr.hands.LeftHand = CF.new(-1, 3, -1) * CF.Angles(0.1, 0.2, 0.3)
	frames(1)
	is(near(middle().Position, (vr.hands.LeftHand * from).Position), true, "and goes with it")
	is(string.sub(bar(), 1, 1), "A", "the overlays' buttons again")
	send("Begin", Key.ButtonL1)
	send("End", Key.ButtonL1)
	is(string.sub(bar(), 1, 1), "B", "the grip of that hand: the next overlay")
	send("Begin", Key.ButtonB)
	send("End", Key.ButtonB)
	frames(1)
	is(board.CanQuery, false, "the laser goes through the overlays again")
	board = camera:find("DrawerUI_v_VR")
	is(`{bar()} {W:IsOpen()} {board.CanQuery} {math.round(board.Size.X * 100)} {(board.Position - ahead).Magnitude < 0.1}`, "nil true true 250 true", "done: the panel is back in front")

	local function reset()
		click(own:find("Reset everything to defaults"):find("Action"))
		click(own:find("Dialog"):find("OK"))
	end

	-- the next run, and what a damaged file may hold
	task.wait(0.6)
	again()
	W:Close()
	vr.hands.LeftHand = CF.new(-1, 4, -1)
	frames(30)
	is(near(middle().Position, (vr.hands.LeftHand * from).Position), true, "kept")
	local function begin()
		W:Open()
		frames(1)
		vr.hands.LeftHand, vr.hands.RightHand = CF.new(-1, 4, -1), CF.new(0, 4, -1)
		click(own:find("Arrange with the VR controllers"):find("Action"))
		hand()
		frames(30)
	end
	begin()
	task.wait(0.6)
	send("Begin", Key.ButtonR1)
	vr.hands.RightHand = CF.new(0, 4.5, -1)
	frames(1)
	local moved = middle().Position
	send("End", Key.ButtonR1)
	task.wait(0.6)
	again()
	begin()
	is(near(middle().Position, moved) and not near(moved, first.Position), true, "saved when it is let go")
	send("Begin", Key.ButtonR1)
	send("Begin", Key.ButtonY)
	send("End", Key.ButtonY)
	vr.hands.RightHand = CF.new(2, 4, -1)
	frames(30)
	is(`{(middle().Position - first.Position).Magnitude < 0.01} {W:Get("uiHandSize")}`, "true 65", "Y: as it was at first, and out of the other hand")
	send("End", Key.ButtonR1)
	W:Close()
	frames(1)
	is(`{bar()} {own.Enabled ~= nil}`, "nil true", "closing the menu ends it")
	W:Set("uiVROverlays", "View")
	W:Open()
	frames(1)
	click(own:find("Arrange with the VR controllers"):find("Action"))
	frames(1)
	is(string.find(bar(), "Right grip Hold", 1, true) ~= nil and string.find(bar(), "Left grip Next overlay", 1, true) ~= nil, true, "not on a hand: the right one grabs it")
	task.wait(0.6)
	local name = "DrawerUI/a.json"
	for _, bad in { '"x"', "[1,2,3]", '[1,2,3,4,5,"6"]', "[1,2,3,4,5,1e9]" } do
		h.files[name] = string.gsub(h.files[name], '"worn":%b{}', function() return `"worn":\{"LeftHand":{bad}}` end)
		again()
		W:Close()
		W:Set("uiVROverlays", "LeftHand")
		vr.hands.LeftHand = CF.new(-1, 4, -1)
		frames(30)
		is((middle().Position - first.Position).Magnitude < 0.01, true, "a place that can't be: as at first")
	end
	h.files[name] = string.gsub(h.files[name], '"worn":%b{}', '"worn":{"LeftHand":[1,2,3,0,0,0]}')
	again()
	W:Open()
	reset()
	W:Set("uiVROverlays", "LeftHand")
	W:Close()
	vr.hands.LeftHand = CF.new(-1, 4, -1)
	frames(30)
	is((middle().Position - first.Position).Magnitude < 0.01, true, "reset everything: this too")
	h.genv.gamepad = false
	again()
	W:Open()
	click(own:find("Arrange with the VR controllers"):find("Action"))
	frames(1)
	is(bar(), "A  ·  1 of 2  ·  Pinned | Trigger + drag Move, or resize at the corner    Trigger Here: done", "with the laser alone, where the script allows no gamepad")
	own:find("ArrangeBar").fake.AbsolutePosition = V2.new(400, 740)
	vr.GuiInputUserCFrame = Enum.UserCFrame.RightHand
	aim(500, 750)
	input.InputBegan:Fire(PRESS, true)
	input.InputEnded:Fire(PRESS)
	task.wait(0.05)
	frames(2)
	is(`{bar()} {own:find("Ring").Visible}`, "nil false", "a click on the bar ends it")
	W:Destroy()

	-- the overlays apart from the panel, and from each other
	h.genv.gamepad = true
	h.files["DrawerUI/a.json"] = nil
	env.game.GameId = 5
	W = nil
	again()
	vr.GuiInputUserCFrame = Enum.UserCFrame.RightHand
	local function on(way) return root:find(`DrawerUI_v_VR_{way}`) end
	local function boardOf(way) board = camera:find(`DrawerUI_v_VR_{way}`) return middle() end
	local view = V3.new(0, 5, -2.35)
	frames(40)
	is(`{on("View"):find("A").Position.Y.Offset} {on("View"):find("B").Position.Y.Offset} {near(boardOf("View").Position, view)}`, "12 40 true", "below each other, in the view")
	W:Open()
	frames(1)
	vr.hands.Head = straight * CF.Angles(0.3, 0.6, 0)
	frames(1)
	is(near(boardOf("View").Position, (vr.hands.Head * CF.new(0, 0, -2.35)).Position), true, "also while the panel is open")
	board = camera:find("DrawerUI_v_VR")
	is(near(middle().Position, V3.new(0, 5, -2.3)), true, "which stays where it is")
	is(`{camera:find("DrawerUI_v_VR_View").CanQuery}`, "false", "and gets the laser")
	vr.hands.Head = straight
	local group = own:find("In VR, one by one")
	is(group.Visible, true, "a list to choose for each")
	local function menuOf(name) -- the dropdown in that list, not the switch to show it
		for _, object in own:GetDescendants() do
			if object.Name == name and object:FindFirstChild("Menu", true) then return object end
		end
	end
	click(h.open(menuOf("A")):find("On your left hand"))
	task.wait(0.7)
	is(`{on("LeftHand"):find("A") ~= nil} {on("View"):find("A")} {on("View"):find("B") ~= nil} {W:Get("uiVROverlays")}`, "true nil true View", "one is put on the hand, the other stays")
	env.game.GameId = 6
	again()
	is(on("LeftHand"):find("A") ~= nil, true, "another game starts with the last one picked")
	W:Open()
	click(h.open(menuOf("A")):find("Like the others"))
	is(on("View"):find("A") ~= nil, true, "back with the others")
	task.wait(0.7)
	env.game.GameId = 5
	again()
	is(on("LeftHand"):find("A") ~= nil, true, "but not in the first game")
	W:Destroy()
	W = nil
	h.files["DrawerUI/a.json"] = [[{"vrOverlays":{"5":"Front","5/A":"LeftHand","/B":"World","5/C":"nowhere"}}]]
	again()
	vr.hands.LeftHand, vr.hands.RightHand = CF.new(-1, 4, -1), CF.new(0, 5, 0)
	W:AddOverlay({ Name = "C", Text = "c", Pinned = true })
	W:Open()
	frames(40)
	is(`{on("LeftHand"):find("A") ~= nil} {on("World"):find("B") ~= nil} {on("Front"):find("C") ~= nil}`, "true true true", "each where it was put, the rest where all are")
	is(`{on("LeftHand"):find("A").Position.Y.Offset} {on("World"):find("B").Position.Y.Offset} {on("Front"):find("C").Position.Y.Offset}`, "12 12 40", "the boards ahead can be at one place, so they don't cover each other")
	is(own:find("Size on your hand").Visible and own:find("Hide unless facing you").Visible, true, "the settings for a hand, as one of them is there")
	is(near(boardOf("LeftHand").Position, V3.new(-1, 4.703, -1.215)), true, "on the hand")
	camera.CFrame = CF.new(3, 0, 0)
	frames(20)
	is(`{near(boardOf("World").Position, view)} {near(boardOf("Front").Position, view + V3.new(3, 0, 0))}`, "true true", "one stays in the game, one goes along")
	W:Close()
	W:Open()
	frames(1)
	is(near(boardOf("World").Position, view), true, "opening the panel doesn't move it")
	camera.CFrame = CF.new(30, 0, 0)
	W:Close()
	frames(1)
	is(near(boardOf("World").Position, view), true, "nor walking away")
	W:Open()
	frames(1)
	is(near(boardOf("World").Position, view + V3.new(30, 0, 0)), true, "but opening it far away does")
	camera.CFrame = CF.new()
	W:Close()
	W:Open()
	frames(1)
	W:Set("uiTheme", "Light")
	task.wait(0.05)
	local light, corner = on("Front"):find("C").BackgroundColor3, on("Front"):find("C"):find("Resize").BackgroundColor3
	W:Set("uiTheme", "Dark")
	task.wait(0.05)
	is(`{on("Front"):find("C").BackgroundColor3 ~= light} {on("Front"):find("C"):find("Resize").BackgroundColor3 ~= corner}`, "true true", "they follow the theme")

	-- the laser drags them, on any board
	for _, name in { "A", "B", "C" } do
		local way = if name == "A" then "LeftHand" elseif name == "B" then "World" else "Front"
		on(way):find(name).fake.AbsolutePosition = V2.new(100, if name == "C" then 300 else 100) -- B and C are ahead, at the same place
	end
	local function at(way, x, y) -- the laser points at a pixel of that board
		local face, wide = boardOf(way), board.Size
		local to = face * V3.new((x / 1024 - 0.5) * wide.X, (0.5 - y / 768) * wide.Y, 0)
		vr.hands.RightHand = CF.new(face * V3.new((x / 1024 - 0.5) * wide.X, (0.5 - y / 768) * wide.Y, 0.3), to)
		frames(1)
	end
	click(own:find("Arrange with the VR controllers"):find("Action"))
	frames(30)
	is(string.sub(bar(), 1, 1), "A", "the first one")
	local LASER = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Key.None, Position = V3.zero }
	local TRIGGER = { UserInputType = Enum.UserInputType.Gamepad1, KeyCode = Key.ButtonR2, Position = V3.zero }
	for _, drag in { { "B", "World", LASER }, { "C", "Front", LASER }, { "A", "LeftHand", LASER }, { "B", "World", TRIGGER } } do
		local name, way, press = drag[1], drag[2], drag[3]
		W:Set("uiSnapOverlays", false)
		local object = on(way):find(name)
		local y = object.AbsolutePosition.Y
		at(way, 150, y + 10)
		local before = object.Position
		input.InputBegan:Fire(press, true)
		is(string.sub(bar() or "closed", 1, 1), name, `{name}: the trigger picks it, and arranging goes on`)
		at(way, 153, y + 13)
		is(object.Position == before, true, `{name}: a shaking hand moves nothing`)
		at(way, 250, y + 60)
		is(`{math.round(object.Position.X.Offset - before.X.Offset)} {math.round(object.Position.Y.Offset - before.Y.Offset)}`, "100 50", `{name}: it goes with the laser`)
		is(`{on(way):find("Dot").Visible} {own:find("Dot").Visible}`, "true false", `{name}: the dot is on it`)
		is(own:find("ArrangeRing"), nil, "the ring isn't on the panel's board")
		is(on(way):find("ArrangeRing") ~= nil, true, `{name}: but on its own`)
		input.InputEnded:Fire(press)
		at(way, 400, 400)
		is(math.round(object.Position.X.Offset - before.X.Offset), 100, `{name}: let go`)
		is(bar() ~= nil, true, `{name}: and still arranging`)
	end
	at("Front", 295, 315)
	input.InputBegan:Fire(LASER, true)
	at("Front", 345, 315)
	input.InputEnded:Fire(LASER)
	is(on("Front"):find("C").Size.X.Offset, 250, "its corner: resized")
	at("Front", 900, 700)
	input.InputBegan:Fire(LASER, true)
	at("Front", 800, 700)
	input.InputEnded:Fire(LASER)
	is(string.sub(bar(), 1, 1), "C", "next to them: nothing")

	-- a grip moves and tilts the board of the picked one
	vr.hands.RightHand = CF.new(0, 5, 0)
	send("Begin", Key.ButtonR1)
	is(string.find(bar(), "Right stick Nearer / farther", 1, true) ~= nil, true, "what else it can do")
	vr.hands.RightHand = CF.new(0, 5, 0) * CF.Angles(0.3, 0, 0)
	frames(1)
	is(near(boardOf("Front").Position, (vr.hands.RightHand * CF.new(0, 0, -2.35)).Position) and near(middle().UpVector, vr.hands.RightHand.UpVector), true, "with the hand")
	is(near(boardOf("World").Position, view), true, "the others stay")
	stick(Key.Thumbstick2, 0, 1)
	frames(10)
	stick(Key.Thumbstick2, 0, 0)
	local far = (boardOf("Front").Position - V3.new(0, 5, 0)).Magnitude
	is(far > 2.5 and far < 3.2, true, "the stick up: farther")
	send("End", Key.ButtonR1)
	local there = boardOf("Front")
	vr.hands.RightHand = CF.new(2, 5, 0)
	frames(5)
	is(near(boardOf("Front").Position, there.Position), true, "let go: it stays")
	send("Begin", Key.ButtonB)
	send("End", Key.ButtonB)
	is(bar(), nil, "done")
	task.wait(0.7)
	again()
	W:AddOverlay({ Name = "C", Text = "c", Pinned = true })
	frames(2)
	is(near(boardOf("Front").Position, there.Position) and near(middle().UpVector, there.UpVector), true, "the next time too")
	W:Open()
	reset()
	task.wait(0.05)
	frames(40)
	is(`{on("View"):find("A") ~= nil} {on("View"):find("B") ~= nil} {on("View"):find("C") ~= nil}`, "true true true", "reset everything: all together again")
	h.genv.gamepad = false
	W:Destroy()
	is(#camera.children, 0, "no board is left behind")

	-- places of overlays from a large screen, on the smaller board. Then each has its own
	vr.GuiInputUserCFrame = Enum.UserCFrame.RightHand
	vr.hands = { Head = CF.new(0, 5, 0) }
	camera.CFrame = CF.new()
	h.files["DrawerUI/p.json"] = [[{"values":{"uiMode":"Floating","uiWidth":340,"uiHeight":600},"window":{"x":1500,"y":600},"handle":{"x":7,"y":8},"overlays":{"Clock":{"x":1700,"y":1000}},"vrSpots":3}]]
	local clock, frame_
	local function run(size)
		if W then W:Destroy() end
		h.genv.size = size
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "p", Store = DrawerUI.FileStore("p"), HandSize = G.size })
			W:AddOverlay({ Name = "Clock", Text = "12:00", Pinned = true }) W:AddLayoutTab() W:AddOverlaysTab() return W]])()
		task.wait(0.05)
		own = root:find(if vr.VREnabled then "DrawerUI_p_VR" else "DrawerUI_p")
		clock, frame_ = (root:find("DrawerUI_p_VR_View") or own):find("Clock"), own:find("Drawer")
		clock.fake.AbsoluteSize = V2.new(200, 100)
		W:Open()
		task.wait(0.05)
	end
	local function at(object) return `{object.Position.X.Offset} {object.Position.Y.Offset}` end
	run(5000)
	is(`{at(clock)} {at(frame_)}`, "824 668 684 56", "all of them is on the board, with room for the bar below the window")
	clock.fake.AbsoluteSize = V2.new(200, 300)
	clock:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	is(at(clock), "824 468", "also when its text gets longer")
	clock.fake.AbsoluteSize = V2.new(200, 100)
	clock:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	is(at(clock), "824 668", "and it goes back when that is short again")
	local function drag(object, x, y)
		local arranges = object == clock
		if arranges then click(own:find("Arrange with the VR controllers"):find("Action")) end
		frames(1)
		aim(850, 680)
		if arranges then input.InputBegan:Fire(PRESS, true) else object.InputBegan:Fire(PRESS) end
		frames(1)
		aim(850 + x, 680 + y)
		frames(1)
		input.InputEnded:Fire(PRESS)
		if arranges then W:Close() W:Open() frames(1) end
	end
	clock.fake.AbsolutePosition, clock.fake.AbsoluteSize = V2.new(824, 668), V2.new(200, 100)
	frame_.fake.AbsolutePosition = V2.new(684 + 512, 168 + 384) -- a window's board goes on that much around the root
	drag(clock, -300, -200)
	drag(own:find("Header"), -100, -100)
	task.wait(0.7)
	is(`{at(clock)} {at(frame_)}`, "517 464 584 68", "moved in VR. The overlays are a bit behind the panel, so it goes a bit further")
	run()
	is(`{at(clock)} {at(frame_)}`, "517 464 584 68", "and still there the next time")

	-- a window can be a lot larger than what was there before
	frames(1)
	local panel = camera:find("DrawerUI_p_VR")
	local function size() return `{frame_.Size.X.Offset}x{frame_.Size.Y.Offset} {at(frame_)}` end
	is(`{own.CanvasSize.X}x{own.CanvasSize.Y} {panel.Size.X}x{panel.Size.Y}`, "2048x1536 5x3.75", "its board is twice as large, with as many pixels for each stud")
	is(`{own:find("Root").AbsoluteSize.X} {camera:find("DrawerUI_p_VR_View").Size.X}`, "1024 2.5", "but not for all the rest")
	aim(850, 680)
	own:find("Corner").InputBegan:Fire(PRESS)
	frames(1)
	aim(850 + 500, 680 + 380)
	frames(1)
	input.InputEnded:Fire(PRESS)
	is(size(), "840x980 584 68", "its corner follows the laser past the old edge")
	W:Set("uiWidth", 1600)
	W:Set("uiHeight", 1600)
	is(size(), "1600x1500 -64 -384", "the largest one is all on the board, with the bar below it")
	is(`{own:find("Mover").Position.X.Offset} {own:find("Mover").Position.Y.Offset}`, "736 1116", "which is there too")
	click(own:find("Full"))
	is(size(), "2048x1500 -512 -384", "fullscreen: all of the board")
	click(own:find("Full"))
	W:Set("uiWidth", 340)
	W:Set("uiHeight", 600)
	frame_.fake.AbsolutePosition, frame_.fake.AbsoluteSize = V2.new(1536, 400), V2.new(340, 600)
	own:find("Mover").fake.AbsolutePosition = V2.new(1600, 1000)
	local function hits(x, y)
		aim(x, y)
		frames(1)
		return `{panel.CanQuery} {own:find("Dot").Visible}`
	end
	is(hits(1100, 100), "true true", "the laser stops at the window")
	is(hits(1100, 700), "false false", "and goes on next to it")
	is(hits(500, 100), "true true", "where the board always was, it doesn't")
	click(own:find("Fade"))
	local fader = own:find("Fader")
	is(`{fader:find("Drawer") ~= nil} {fader.Size.X.Scale} {fader.Position.X.Scale} {fader:FindFirstChildOfClass("UIPadding").PaddingLeft.Scale}`, "true 2 -0.5 0.25", "what fades it doesn't cut it off")
	click(own:find("Fade"))
	W:Set("uiMode", "Drawer")
	frames(1)
	is(`{own.CanvasSize.X} {panel.Size.X}`, "1024 2.5", "a drawer has the board it had")
	W:Set("uiMode", "Floating")
	W:Close()
	task.wait(0.05)
	frames(1)
	is(panel.Size.X, 2.5, "also while the window is closed")
	W:Open()
	frames(1)
	vr.VREnabled = false
	vr.changed:Fire()
	task.wait(0.05)
	own = root:find("DrawerUI_p")
	own.fake.AbsoluteSize = V2.new(1920, 1080)
	W:SetStatus("a")
	is(`{at(clock)} {at(frame_)}`, "1700 1000 1500 600", "without the headset: where they were on the screen")
	vr.VREnabled = true
	vr.changed:Fire()
	W:ResetPosition()
	task.wait(0.7)
	local kept = h.files["DrawerUI/p.json"]
	local function has(what) return string.find(kept, what, 1, true) ~= nil end
	is(`{has("vrX")} {has("584")} {has("1700")} {has("1500")}`, "false false true true", "a reset is only for VR, while it is on")
	is(string.find(tostring(select(2, pcall(run, "big"))), "HandSize is a number", 1, true) ~= nil, true, "a size that isn't a number")

	-- a window like a headset's own: the laser holds the bar below it, and it goes and tilts with the hand
	h.genv.gamepad = true
	local mover
	local function window(content)
		if W then W:Destroy() end
		vr.hands = { Head = CF.new(0, 5, 0), RightHand = CF.new(0, 5, 0) }
		if content then h.files["DrawerUI/m.json"] = content end
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "m", Store = DrawerUI.FileStore("m"), Mode = "Drawer", ButtonIcons = "Text", Gamepad = G.gamepad }) W:AddLayoutTab() W:AddOverlaysTab() W:AddSettingsTab()
			W:AddOverlay({ Name = "A", Text = "a", Pinned = true }) return W]])()
		task.wait(0.05)
		own = root:find("DrawerUI_m_VR")
		mover = own:find("Mover")
		frames(1)
		board = camera:find("DrawerUI_m_VR")
	end
	W = nil
	window()
	is(mover.Visible, false, "closed: no bar")
	W:Open()
	frames(1)
	local function below()
		local size, bar = own:find("Drawer").Size, mover.Position
		return `{mover.Visible} {bar.X.Offset} {bar.Y.Offset} {size.X.Offset}x{size.Y.Offset}`
	end
	is(below(), "true 854 732 340x732", "open: it is below the drawer")
	for _, side in { { "Left", "true 170 732 340x732" }, { "Top", "true 512 480 1024x480" }, { "Bottom", "true 512 732 1024x480" } } do
		W:Set("uiEdge", side[1])
		is(below(), side[2], `also at the {side[1]}`)
	end
	is(own:find("Drawer").Position.Y.Offset, -36, "which is above it at the bottom")
	W:Set("uiEdge", "Right")

	-- opening and closing
	gui.ReducedMotionEnabled = false
	local moving, there = own:find("Drawer"), board.Position
	local out = moving.AnchorPoint.X
	W:Close()
	frames(3)
	local part = moving.AnchorPoint.X
	is(`{moving.Visible} {mover.Visible} {part < out} {part > out - 1}`, "true false true true", "the drawer slides out")
	W:Open()
	is(math.abs(moving.AnchorPoint.X - part) < 0.01, true, "opened meanwhile: it turns around there")
	is(mover.Visible, false, "the bar waits for it")
	frames(30)
	is(`{moving.Visible} {moving.AnchorPoint.X == out} {mover.Visible}`, "true true true", "it is in")
	W:Close()
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, 1, 0)
	frames(5)
	is(`{moving.Visible} {near(board.Position, there)}`, "true true", "looking away meanwhile: it closes where it is")
	vr.hands.Head = CF.new(0, 5, 0)
	frames(30)
	is(moving.Visible, false, "and out")
	W:Set("uiMode", "Floating")
	local veil = own:find("Veil")
	W:Open()
	h.frame:Fire(2) -- a slow one
	is(`{board.Size.X < 3} {veil.BackgroundTransparency}`, "true 0", "a window starts small and empty, even if that took long")
	local function centre() -- of the window, seen from the player
		local at, size = moving.Position, moving.Size
		local wide, x, y = board.Size / 2, (at.X.Offset + size.X.Offset / 2) / 1024 - 0.5, 0.5 - (at.Y.Offset + size.Y.Offset / 2) / 768
		return middle() * V3.new(x * wide.X, y * wide.Y, 0)
	end
	local early = centre()
	frames(12)
	is(`{board.Size.X > 4.8} {veil.BackgroundTransparency < 0.5}`, "true true", "then it is large, and what is in it fades in")
	frames(20)
	is(`{board.Size.X} {veil.BackgroundTransparency}`, "5 1", "all there")
	local late = centre()
	is(math.abs(early.X - late.X) < 0.01 and math.abs(early.Y - late.Y) < 0.01 and early.Z < late.Z - 0.1, true, "it came from behind its own middle")
	is(near(board.Position, there), true, "where it always is")
	W:Close()
	frames(8)
	is(`{moving.Visible} {board.Size.X < 5}`, "true true", "it empties, then shrinks")
	W:Set("uiFloatInVR", false)
	is(`{moving.Visible} {veil.BackgroundTransparency}`, "false 1", "without its board meanwhile: closed at once")
	W:Set("uiFloatInVR", true)
	gui.ReducedMotionEnabled = true
	W:Set("uiMode", "Drawer")
	W:Open()
	frames(1)
	own = root:find("DrawerUI_m_VR")
	mover, board = own:find("Mover"), camera:find("DrawerUI_m_VR")
	is(`{board.Size.X} {below()}`, "2.5 true 854 732 340x732", "at once with reduced motion")
	local start = middle()
	local function push(key, x, y)
		bound["DrawerUI/m/Panel"].fn("", Enum.UserInputState.Change, { KeyCode = key, Position = V3.new(x, y, 0), UserInputType = Enum.UserInputType.Gamepad1 })
	end
	push(Key.Thumbstick1, 0, 0)
	push(Key.Thumbstick2, 0, 0)
	local function hold(run)
		task.wait(0.4) -- not a double press
		mover.InputBegan:Fire(PRESS)
		run()
		input.InputEnded:Fire(PRESS)
		frames(1)
	end
	hold(function()
		vr.hands.RightHand = CF.new(0, 5.01, 0)
		frames(30)
	end)
	is(near(middle().Position, start.Position), true, "a click with a shaking hand moves nothing")
	is(string.find(h.files["DrawerUI/m.json"] or "", "Panel", 1, true), nil, "and isn't kept")
	vr.hands.RightHand = CF.new(0, 5, 0)
	hold(function()
		is(h.hintsIn(own:find("Hints")), "Left stick Tilt / turn    Right stick Nearer / farther / tilt", "what the sticks do meanwhile")
		vr.hands.RightHand = CF.new(0, 5, 0) * CF.Angles(math.rad(20), 0, math.rad(8))
		frames(1)
		is(middle().Position.Y > start.Position.Y and middle().Position.Y < 5.7, true, "smoothly")
		frames(60)
		is((middle().Position - CF.Angles(math.rad(20), 0, 0) * V3.new(0, 0, -2.3) - V3.new(0, 5, 0)).Magnitude < 0.01, true, "up, as the hand points up")
		is(`{math.round(math.deg((middle():ToOrientation())))} {math.round(math.deg(select(3, middle():ToOrientation())))}`, "20 0", "it looks down at the player, and stays upright")
	end)
	is(h.hintsIn(own:find("Hints")) ~= "Left stick Tilt / turn    Right stick Nearer / farther / tilt", true, "the usual hints again")
	local placed = middle()
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(120), 0)
	frames(60)
	is(near(middle().Position, placed.Position), true, "it stays there, also when one looks away")
	W:Close()
	W:Open()
	frames(1)
	is(near(middle().Position, CF.Angles(0, math.rad(120), 0) * (placed.Position - V3.new(0, 5, 0)) + V3.new(0, 5, 0)), true, "opened again: in front, as high and as far away")
	is(math.round(math.deg((middle():ToOrientation()))), 20, "and tilted the same")
	task.wait(0.7)
	window()
	W:Open()
	frames(1)
	is(near(middle().Position, placed.Position) and near(middle().LookVector, placed.LookVector), true, "also the next time the script runs")

	-- the sticks
	vr.hands.RightHand = CF.new(0, 5, 0)
	push(Key.Thumbstick1, 0, 0)
	push(Key.Thumbstick2, 0, 0)
	hold(function()
		local far = placed.Position.Z
		push(Key.Thumbstick2, 0, 1)
		frames(25) -- half a second
		push(Key.Thumbstick2, 0, 0)
		frames(60)
		is(math.round((middle().Position - V3.new(0, 5, 0)).Magnitude * 10), 33, "the right stick up: farther")
		is(middle().Position.Z < far, true, "in the same direction")
		push(Key.Thumbstick2, 0, -1)
		frames(300)
		push(Key.Thumbstick2, 0, 0)
		is(math.round((middle().Position - V3.new(0, 5, 0)).Magnitude * 10), 8, "down: nearer, but not into the hand")
		local at = middle().Position
		push(Key.Thumbstick1, 0, 1)
		frames(10)
		push(Key.Thumbstick1, 0, 0)
		frames(60)
		is(`{math.round(math.deg((middle():ToOrientation())))} {near(middle().Position, at)}`, "6 true", "the left stick up: its top leans away, around its middle")
		push(Key.Thumbstick1, 1, 0)
		frames(500)
		push(Key.Thumbstick1, 0, 0)
		local seen = middle().LookVector:Dot((middle().Position - V3.new(0, 5, 0)).Unit)
		is(seen > 0.2 and seen < 0.35, true, "it turns, but never shows its back")
	end)
	W:Set("uiBlockSticks", "None")
	hold(function()
		push(Key.Thumbstick2, 0, 0)
		push(Key.Thumbstick2, 0, 1)
		frames(25)
		push(Key.Thumbstick2, 0, 0)
		frames(60)
		is(math.round((middle().Position - V3.new(0, 5, 0)).Magnitude * 10), 18, "also while the game may have the sticks")
	end)

	-- back to where it was at first
	mover.InputBegan:Fire(PRESS)
	input.InputEnded:Fire(PRESS)
	mover.InputBegan:Fire(PRESS)
	input.InputEnded:Fire(PRESS)
	frames(1)
	is(near(middle().Position, V3.new(0, 5, -2.3)), true, "pressed twice: in front again")
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(90), 0)
	frames(100)
	is((middle().Position - V3.new(-2.3, 5, 0)).Magnitude < 0.1, true, "and it follows again")
	task.wait(0.7)
	is(string.find(h.files["DrawerUI/m.json"] or "", "Panel", 1, true), nil, "kept nowhere")
	vr.hands.Head = CF.new(0, 5, 0)
	W:Close()
	W:Open()
	frames(1)
	hold(function() vr.hands.RightHand = CF.new(1, 5, 0) frames(60) end)
	W:Close()
	W:Open()
	frames(1)
	is(near(middle().Position, V3.new(0, 5, -math.sqrt(1 + 2.3 ^ 2))), true, "put at the side, it opens in front too")
	W:Set("uiVROverlays", "Away")
	W:Close()
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(90), 0)
	frames(100)
	is((middle().Position - V3.new(-2.3, 5, 0)).Magnitude < 0.1, true, "closed: overlays go where they are to go")
	vr.hands.Head = CF.new(0, 5, 0)
	W:Open()
	W:ResetPosition()
	frames(1)
	is(near(middle().Position, V3.new(0, 5, -2.3)), true, "resetting the position does the same")

	-- the grip does it anywhere on the panel
	local function grip(state, code)
		local event = { KeyCode = code, Position = V3.zero, UserInputType = Enum.UserInputType.Gamepad1 }
		local sunk = bound["DrawerUI/m/Panel"].fn("", Enum.UserInputState[state], event) == Enum.ContextActionResult.Sink
		if state == "Begin" then input.InputBegan:Fire(event, sunk) else input.InputEnded:Fire(event) end
		return sunk
	end
	local function tab() -- the one that is shown
		for _, child in own:find("Tabs").children do
			if child.ClassName == "TextButton" and child:find("Mark") and child:find("Mark").BackgroundTransparency == 0 then return child.Name end
		end
		return "none"
	end
	local panel, kept = own:find("Drawer"), middle()
	panel.fake.AbsolutePosition, panel.fake.AbsoluteSize = V2.zero, V2.new(1024, 768)
	vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), kept.Position)
	for _, floating in { false, true } do
		W:Set("uiMode", if floating then "Floating" else "Drawer")
		frames(1)
		kept = middle()
		input.InputBegan:Fire(PRESS, true) -- the laser is used, not the buttons
		input.InputEnded:Fire(PRESS)
		local on = tab()
		is(grip("Begin", Key.ButtonR1), true, "the panel takes the grip")
		is(h.hintsIn(own:find("Hints")), "Left stick Tilt / turn    Right stick Nearer / farther / tilt    Left grip + Right grip Stretch", "and is held")
		vr.hands.RightHand *= CF.Angles(0, 0.3, 0)
		frames(60)
		local moved = middle()
		is((moved.Position - kept.Position).Magnitude > 0.4, true, "it goes with the hand")
		grip("End", Key.ButtonR1)
		vr.hands.RightHand *= CF.Angles(0, -0.05, 0)
		frames(10)
		is(near(middle().Position, moved.Position), true, "let go: it stays")
		is(tab(), on, "on the same tab, however fast that was")
		vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), moved.Position)
	end
	task.wait(0.4) -- not a double press
	grip("Begin", Key.ButtonR1)
	mover.InputBegan:Fire(PRESS) -- and the trigger
	grip("End", Key.ButtonR1)
	is(string.find(h.hintsIn(own:find("Hints")), "Tilt", 1, true) ~= nil, true, "the trigger goes on with it")
	input.InputEnded:Fire(PRESS)
	frames(1)
	kept = middle()
	vr.hands.RightHand *= CF.Angles(0, 0.2, 0)
	frames(30)
	is(near(middle().Position, kept.Position), true, "with the trigger too: nothing holds on to it")
	vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), kept.Position)
	grip("Begin", Key.ButtonR1)
	own:find("Grip").InputBegan:Fire(PRESS) -- drags something else meanwhile
	grip("End", Key.ButtonR1)
	input.InputEnded:Fire(PRESS)
	frames(1)
	kept = middle()
	vr.hands.RightHand *= CF.Angles(0, 0.2, 0)
	frames(30)
	is(near(middle().Position, kept.Position), true, "nor if the trigger drags something else")
	vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), kept.Position)
	grip("Begin", Key.ButtonR1)
	W:Close()
	W:Open()
	frames(1)
	kept = middle()
	vr.hands.RightHand *= CF.Angles(0, 0.2, 0)
	frames(30)
	is(near(middle().Position, kept.Position), true, "nor after it was closed meanwhile")
	grip("End", Key.ButtonR1)

	-- the other hand too, and neither switches tabs
	W:Set("uiBlockSticks", "Both")
	W:Set("uiMode", "Floating")
	frames(1)
	local function hint(text) return string.find(h.hintsIn(own:find("Hints")), text, 1, true) ~= nil end
	is(`{hint("Left grip / Right grip Hold to move")} {hint("Switch tab")}`, "true false", "the bar says so")
	local first = tab()
	kept = middle()
	vr.hands.RightHand = CF.new(0, 5, 0) * CF.Angles(0, math.pi, 0) -- points away
	vr.hands.LeftHand = CF.lookAt(V3.new(0, 5, 0), kept.Position)
	is(grip("Begin", Key.ButtonL1), true, "the hand without the laser")
	vr.hands.LeftHand *= CF.Angles(0, 0.3, 0)
	frames(60)
	is((middle().Position - kept.Position).Magnitude > 0.4, true, "moves it as well")
	is(grip("Begin", Key.ButtonR1), false, "while the other points away: the game's")
	grip("End", Key.ButtonR1)
	grip("End", Key.ButtonL1)
	is(tab(), first, "a grip never switches tabs")
	vr.hands.LeftHand = CF.lookAt(V3.new(0, 5, 0), middle().Position)
	panel.fake.AbsoluteSize = V2.new(300, 768)
	is(grip("Begin", Key.ButtonL1), false, "next to the window: the game's")
	grip("End", Key.ButtonL1)
	local function used(key) -- as a gamepad
		bound["DrawerUI/m/Panel"].fn("", Enum.UserInputState.Begin, { KeyCode = key, Position = V3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
		bound["DrawerUI/m/Panel"].fn("", Enum.UserInputState.End, { KeyCode = key, Position = V3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
	end
	push(Key.Thumbstick1, 0, 0)
	push(Key.Thumbstick1, 1, 0)
	push(Key.Thumbstick1, 0, 0)
	frames(1)
	kept = middle()
	is(grip("Begin", Key.ButtonL1), true, "but the panel's, once the stick is used on it")
	vr.hands.LeftHand *= CF.Angles(0, 0.3, 0)
	frames(60)
	grip("End", Key.ButtonL1)
	is(`{(middle().Position - kept.Position).Magnitude > 0.4} {tab() == first}`, "true true", "then it moves from anywhere, instead of switching tabs")

	-- as other headsets do it: down before it is told, and its pressure all the time
	local function squeeze(state)
		local event = { KeyCode = Key.ButtonL1, Position = V3.new(0, 0, 0.5), UserInputType = Enum.UserInputType.Gamepad1 }
		return bound["DrawerUI/m/Panel"].fn("", Enum.UserInputState[state], event) == Enum.ContextActionResult.Sink
	end
	panel.fake.AbsoluteSize = V2.new(1024, 768)
	vr.hands.LeftHand = CF.lookAt(V3.new(0, 5, 0), middle().Position)
	kept = middle()
	local without, never = input.GetConnectedGamepads, input.IsGamepadButtonDown
	input.GetConnectedGamepads = function() return { Enum.UserInputType.Gamepad1 } end
	input.IsGamepadButtonDown = function(_, _, code) return input.held[code] == true end
	input.held = { [Key.ButtonL1] = true }
	frames(1)
	squeeze("Change")
	squeeze("Begin")
	frames(2)
	is(squeeze("Change"), true, "the game doesn't get the pressure either")
	vr.hands.LeftHand *= CF.Angles(0, 0.3, 0)
	frames(60)
	is((middle().Position - kept.Position).Magnitude > 0.4, true, "squeezing harder isn't letting go")
	input.held = {}
	squeeze("Change")
	squeeze("End")
	kept = middle()
	vr.hands.LeftHand *= CF.Angles(0, 0.3, 0)
	frames(60)
	is(near(middle().Position, kept.Position), true, "letting go is")
	input.GetConnectedGamepads, input.IsGamepadButtonDown = without, never

	-- a stick that drifts, off in the menu
	panel.fake.AbsoluteSize = V2.new(1024, 768)
	vr.hands.LeftHand = CF.lookAt(V3.new(0, 5, 0), middle().Position)
	W:Set("uiIgnoreSticks", "Left")
	task.wait(0.05)
	is(`{hint("Right stick Scroll")} {hint("Left stick Move")}`, "true false", "the right one still scrolls")
	grip("Begin", Key.ButtonL1)
	is(h.hintsIn(own:find("Hints")), "Right stick Nearer / farther / tilt    Left grip + Right grip Stretch", "and moves it away")
	frames(60)
	kept = middle()
	push(Key.Thumbstick1, 1, 0)
	frames(30)
	is((middle().LookVector - kept.LookVector).Magnitude < 0.01, true, "the left one doesn't turn it")
	push(Key.Thumbstick2, 0, 0)
	push(Key.Thumbstick2, 0, 1)
	frames(20)
	is((middle().Position - V3.new(0, 5, 0)).Magnitude > (kept.Position - V3.new(0, 5, 0)).Magnitude + 0.2, true, "the right one does its part")
	push(Key.Thumbstick1, 0, 0)
	push(Key.Thumbstick2, 0, 0)
	grip("End", Key.ButtonL1)
	W:Set("uiIgnoreSticks", "None")

	-- both hands stretch it
	W:Close() W:ResetPosition() W:Open()
	W:Set("uiMode", "Floating")
	W:Set("uiWidth", 400)
	W:Set("uiHeight", 500)
	frames(2)
	panel.fake.AbsolutePosition, panel.fake.AbsoluteSize = V2.zero, V2.new(2048, 1536)
	local face = middle()
	local function points(hand, x, y) -- straight at that far from the middle of the board, in its pixels
		vr.hands[hand] = face * CF.new(x / 1024 * 2.5, -y / 768 * 1.875, 1)
	end
	local function window() return `{panel.Size.X.Offset}x{panel.Size.Y.Offset} {panel.Position.X.Offset} {panel.Position.Y.Offset}` end
	is(window(), "400x500 624 56", "as it was reset")
	points("LeftHand", -100, 50)
	points("RightHand", 100, -50)
	is(`{grip("Begin", Key.ButtonL1)} {grip("Begin", Key.ButtonR1)}`, "true true", "both grips are the panel's")
	frames(2)
	is(window(), "400x500 624 56", "nothing jumps")
	points("LeftHand", -200, 100)
	points("RightHand", 200, -100)
	frames(2)
	is(window(), "600x600 524 6", "apart: larger, around the same middle")
	is(near(middle().Position, face.Position), true, "the board stays meanwhile")
	points("LeftHand", -100, 150)
	points("RightHand", 300, -50)
	frames(2)
	is(window(), "600x600 624 56", "both to the side: it goes along")
	points("LeftHand", 90, 50)
	points("RightHand", 110, 50)
	frames(2)
	is(window(), "240x400 804 156", "together: smaller, but not too small")
	points("LeftHand", -2000, 1500)
	points("RightHand", 2000, -1500)
	frames(2)
	is(window(), "1600x1500 -64 -384", "nor larger than it can be")
	points("LeftHand", -100, 50)
	points("RightHand", 100, -50)
	frames(2)
	grip("End", Key.ButtonL1)
	is(window(), "400x500 624 56", "and back")
	vr.hands.RightHand *= CF.Angles(0, 0.2, 0)
	frames(60)
	is(near(middle().Position, face.Position), false, "one let go: the other one moves it")
	is(window(), "400x500 624 56", "without stretching it")
	grip("End", Key.ButtonR1)
	face = middle()
	vr.hands.RightHand *= CF.Angles(0, 0.2, 0)
	frames(30)
	is(near(middle().Position, face.Position), true, "both let go: it stays")
	points("LeftHand", -100, 0)
	points("RightHand", 100, 0)
	grip("Begin", Key.ButtonL1)
	grip("Begin", Key.ButtonR1)
	frames(1)
	grip("End", Key.ButtonR1)
	points("RightHand", 300, 0)
	vr.hands.LeftHand *= CF.Angles(0, 0.2, 0)
	frames(60)
	is(`{near(middle().Position, face.Position)} {window()}`, "false 400x500 624 56", "the second one let go: the first goes on moving it")
	grip("End", Key.ButtonL1)
	W:Set("uiMode", "Drawer")
	frames(1)
	face = middle()
	points("LeftHand", -100, 0)
	points("RightHand", 100, 0)
	grip("Begin", Key.ButtonL1)
	grip("Begin", Key.ButtonR1)
	frames(1)
	points("RightHand", 200, 100)
	frames(1)
	is(`{panel.Size.X.Offset} {W:Get("uiHeight")}`, "500 500", "a drawer only gets wider")
	W:Close()
	points("RightHand", 300, 100)
	frames(1)
	is(W:Get("uiWidth"), 500, "closed: done")
	for _, code in { Key.ButtonL1, Key.ButtonR1 } do -- the panel doesn't listen now
		input.InputEnded:Fire({ KeyCode = code, Position = V3.zero, UserInputType = Enum.UserInputType.Gamepad1 })
	end
	W:ResetPosition()
	W:Open()
	W:Set("uiMode", "Floating")
	frames(1)
	vr.hands.LeftHand, vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), middle().Position), CF.lookAt(V3.new(0, 5, 0), middle().Position)
	push(Key.Thumbstick1, 0, 0) -- in use again, or a window leaves the grips to the game
	push(Key.Thumbstick1, 1, 0)
	push(Key.Thumbstick1, 0, 0)

	-- the old way
	W:Set("uiGripMoves", false)
	task.wait(0.05)
	is(`{hint("Left grip / Right grip Switch tab")} {hint("Hold to move")}`, "true false", "turned off: the bar says so")
	kept = middle()
	used(Key.ButtonR1)
	frames(5)
	is(`{tab() ~= first} {near(middle().Position, kept.Position)}`, "true true", "and they switch tabs")
	W:Set("uiGripMoves", true)
	vr.hands.LeftHand = nil
	vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), middle().Position)
	W:Set("uiMode", "Drawer")
	W:Set("uiEdge", "Bottom")
	click(own:find("Arrange with the VR controllers"):find("Action"))
	is(`{mover.Visible} {math.round(own:find("Drawer").AnchorPoint.Y * 1000)}`, "false -75", "gone while the overlays are arranged, and so is all of the drawer")
	W:Close()
	W:Open()
	frames(1)
	hold(function()
		vr.hands.RightHand = CF.new(3, 5, 0)
		frames(5)
		W:Close()
	end)
	is(mover.Visible, false, "closed while it was held")
	W:Set("uiFloatInVR", false)
	W:Open()
	task.wait(0.05)
	is(root:find("DrawerUI_m"):find("Mover").Visible, false, "on Roblox's board there is none")
	h.genv.gamepad = false

	-- which one it is while nobody picked one
	local function usual(mode)
		if W then W:Destroy() end
		h.genv.mode = mode
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "u", Mode = G.mode, Store = DrawerUI.FileStore("u") }) W:AddLayoutTab() W:AddSettingsTab() return W]])()
		task.wait(0.05)
		return W:Get("uiMode")
	end
	local function headset(on)
		vr.VREnabled = on
		vr.changed:Fire()
		task.wait(0.05)
		return W:Get("uiMode")
	end
	is(usual(), "Floating", "separate from Roblox's menus: a window")
	W:Open()
	frames(1)
	is(root:find("DrawerUI_u_VR"):find("Corner").Visible, true, "it is shown as one")
	W:Set("uiFloatInVR", false)
	task.wait(0.05)
	is(W:Get("uiMode"), "Drawer", "on Roblox's board: a drawer")
	W:Set("uiFloatInVR", true)
	task.wait(0.05)
	is(`{W:Get("uiMode")} {headset(false)} {headset(true)}`, "Floating Drawer Floating", "it follows the setting and the headset")
	task.wait(0.7)
	is(string.find(h.files["DrawerUI/u.json"] or "", "uiMode", 1, true), nil, "which isn't saved as picked")
	W:Set("uiMode", "Drawer")
	task.wait(0.7)
	is(`{headset(false)} {headset(true)} {usual()}`, "Drawer Drawer Drawer", "the user picked a drawer: it stays one, the next time too")
	click(root:find("DrawerUI_u_VR"):find("Reset everything to defaults"):find("Action"))
	task.wait(0.05)
	click(root:find("DrawerUI_u_VR"):find("Dialog"):find("OK"))
	task.wait(0.7)
	is(`{W:Get("uiMode")} {usual()}`, "Floating Floating", "until everything is reset")
	is(usual("Drawer"), "Drawer", "the script's own comes first")
	W:Destroy()
end)
