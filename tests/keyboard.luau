-- The keyboard on the screen, with a gamepad and in VR: lune run tests/keyboard
local h = require("./harness")
local task = require("@lune/task")
local env, root, bound, input, vr, gui, chat = h.env, h.root, h.bound, h.input, h.vr, h.gui, h.chat
local is = h.is
local Enum, V2, V3, CF = env.Enum, env.Vector2, env.Vector3, env.CFrame
local Key, State, Input = Enum.KeyCode, Enum.UserInputState, Enum.UserInputType

h.test(function()
	gui.ReducedMotionEnabled = true
	env.G = h.genv
	local function window(title, toggle)
		env.G.title, env.G.key = title, toggle
		return env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = G.title, ToggleKey = G.key, Store = false, ButtonIcons = "Text" })
			local T = W:AddTab({ Name = "Main" })
			T:AddSlider({ Name = "speed", Min = 0, Max = 100, Flag = "speed", Default = 50 })
			T:AddTextbox({ Name = "name", Flag = "name" })
			W:AddSettingsTab() return W]])()
	end
	local W = window("k")
	task.wait(0.05)
	local screen = root:find("DrawerUI_k")
	-- One of the game's: what its script hears
	local heard, box = {}, env.Instance.new("TextBox")
	box.Parent = root
	box.FocusLost:Connect(function(enter) table.insert(heard, `{box.Text} {enter}`) end)
	local function keys() return root:find("Keyboard") end
	local function shows() local all = keys() return all ~= nil and all.Visible end
	local function cap(name) return keys():find(name) end
	local function line() return keys():find("Text").Text end

	local function send(state, code, position)
		local event = { KeyCode = code, Position = position or V3.zero, UserInputType = Input.Gamepad1 }
		if state ~= State.Change then input.held[code] = state == State.Begin or nil end
		local action = bound["DrawerUI/k/Type"]
		local result = if action and table.find(action.keys, code) then action.fn("", state, event).Name else "Pass"
		return result
	end
	local function tap(code)
		local result = send(State.Begin, code)
		send(State.End, code)
		return result
	end

	local function click(which)
		local press = { UserInputType = Input.MouseButton1, KeyCode = Key.None, Position = V3.zero }
		cap(which).InputBegan:Fire(press)
		input.InputEnded:Fire(press)
	end

	-- not for a mouse and keyboard
	box:CaptureFocus()
	is(shows(), false, "with a mouse, one types on a real keyboard")
	box:ReleaseFocus()
	input.last = Input.Gamepad1
	W:Set("uiKeyboard", false)
	box:CaptureFocus()
	is(shows(), false, "switched off")
	box:ReleaseFocus()
	W:Set("uiKeyboard", true)
	table.clear(heard)

	-- a gamepad, for a text box of the game, with the panel closed
	box.Text = "ab"
	box:CaptureFocus()
	is(`{shows()} {W:IsOpen()} {line()} {gui.GuiNavigationEnabled}`, "true false ab| false", "opens with the text that is there")
	is(`{tap(Key.ButtonA)} {box.Text}`, "Sink abg", "starts on G, and the game doesn't get the buttons")
	tap(Key.DPadRight) tap(Key.ButtonA)
	tap(Key.DPadUp) tap(Key.ButtonA)
	is(box.Text, "abghy", "moves right, and up to the key above")
	send(State.Change, Key.Thumbstick1, V3.new(-1, 0, 0)) -- the stick too
	send(State.Change, Key.Thumbstick1, V3.zero)
	tap(Key.ButtonA)
	is(box.Text, "abghyt", "the stick moves too")
	tap(Key.ButtonX) tap(Key.ButtonY)
	is(box.Text, "abghy ", "X deletes, Y is the space bar")
	send(State.Begin, Key.ButtonL2)
	is(`{cap("t"):find("Main").Text} {cap("1"):find("Main").Text}`, "T !", "Shift shows what it writes")
	tap(Key.ButtonA) tap(Key.ButtonA)
	send(State.End, Key.ButtonL2)
	tap(Key.ButtonA)
	is(box.Text, "abghy TTt", "while the left trigger is held")
	tap(Key.ButtonL3) tap(Key.ButtonA)
	is(`{box.Text} {cap("1"):find("Main").Text}`, "abghy TTtT 1", "Caps: only letters")
	tap(Key.ButtonL3)
	tap(Key.ButtonL1) tap(Key.ButtonL1) tap(Key.ButtonX)
	is(line(), "abghy T|tT", "the shoulder buttons move the cursor")
	send(State.Begin, Key.ButtonX)
	for _ = 1, 3 do task.wait(0.21) h.frame:Fire(0.016) end
	send(State.End, Key.ButtonX)
	local left = line()
	is(#left < #"abghy |tT", true, "held, it goes on deleting")
	task.wait(0.2)
	h.frame:Fire(0.016)
	is(line(), left, "until it is let go")
	is(tap(Key.ButtonR2), "Sink", "the right trigger is Enter")
	is(`{shows()} {#heard} {string.match(heard[1], "%a+$")} {gui.GuiNavigationEnabled} {bound["DrawerUI/k/Type"] == nil}`, "false 1 true true true", "the box hears one Enter, and the game has its buttons back")
	table.clear(heard)

	-- B, characters of several bytes, a box with several lines, one that can't be edited
	box.Text = "é😀"
	box:CaptureFocus()
	tap(Key.ButtonL1) tap(Key.ButtonL1) tap(Key.ButtonR1)
	is(line(), "é|😀", "moves over whole characters")
	tap(Key.ButtonX)
	is(box.Text, "😀", "and deletes them")
	is(`{tap(Key.ButtonB)} {shows()} {table.concat(heard, ",")}`, "Sink false 😀 false", "B closes it, without Enter")
	box.MultiLine, box.Text = true, "a"
	box:CaptureFocus()
	tap(Key.ButtonR2)
	is(`{shows()} {box.Text == "a\n"}`, "true true", "Enter begins a new line")
	tap(Key.ButtonB)
	box.MultiLine, box.TextEditable = false, false
	box:CaptureFocus()
	is(shows(), false, "not for one that only shows text")
	box:ReleaseFocus()
	box.TextEditable = true

	-- the real keyboard next to it
	box.Text = "a"
	box:CaptureFocus()
	box.CursorPosition = 4
	box.Text = "abc"
	task.wait(0.05)
	is(line(), "abc|", "what is typed on a real one shows")
	box:ReleaseFocus(true, { UserInputType = Input.Keyboard, KeyCode = Key.Return })
	is(shows(), false, "and its Enter counts")
	box:CaptureFocus()
	box:Destroy()
	h.frame:Fire(0.016)
	is(shows(), false, "gone with its box")

	-- the panel's own, moving over it with the gamepad
	W:Open()
	local slider = screen:find("speed"):find("Value")
	slider:CaptureFocus()
	tap(Key.ButtonX) tap(Key.ButtonX)
	for _, name in { "2", "5" } do click(name) end
	is(W:Get("speed"), 50, "not before Enter")
	tap(Key.ButtonR2)
	is(`{W:Get("speed")} {W:IsOpen()}`, "25 true", "a slider's number")
	slider:CaptureFocus()
	W:Close()
	is(shows(), false, "goes with the panel")

	-- emoji, and Clear where the clipboard can't be read
	W:Open()
	local name = screen:find("name"):find("Box") or screen:find("name").children[#screen:find("name").children]
	name:CaptureFocus()
	click("Emoji") click("`")
	is(name.Text, "😀", "emoji")
	local function firstKey() return cap("`"):find("Main").Text end
	local function open() -- the tabs that are filled
		local found = {}
		for letter in string.gmatch("zxcvbnm,./", ".") do
			if cap(letter):GetAttribute("BackgroundColor3") == "Accent" then table.insert(found, letter) end
		end
		return table.concat(found, " ")
	end
	is(open(), "x", "the tab of the group is lit")
	click("Back") click("/")
	is(`{firstKey()} {open()} "{name.Text}"`, '🏁 / ""', "a tab goes to its group, and types nothing")
	click("c")
	is(`{firstKey()} {open()}`, "👋 c", "another one")
	tap(Key.ButtonL3)
	is(`{firstKey() ~= "😀"} {open()}`, "true x", "a page back is the last one of the group before")
	tap(Key.ButtonL2)
	is(`{firstKey()} {open()}`, "👋 c", "and a page on")
	click("`") click("x") click("`") click("1")
	local second = cap("1"):find("Main").Text
	click("z")
	is(`{firstKey()} {cap("1"):find("Main").Text} {cap("2"):find("Main").Text} {open()}`, `{second} 😀 👋 z`, "the ones typed last, the newest first")
	click("2")
	is(cap("2"):find("Main").Text, "👋", "they stay in place while one types")
	click("z")
	is(`{firstKey()} {cap("1"):find("Main").Text} {cap("3"):find("Main").Text}`, `👋 {second} `, "each once")
	click("Shift")
	is(`{open()} "{cap("'"):find("Main").Text}"`, '/ ""', "before the first page is the last, which isn't full")
	local was = name.Text
	click("'")
	is(name.Text, was, "a key without one writes nothing")
	tap(Key.ButtonL2) tap(Key.ButtonL2)
	is(`{firstKey()} {open()}`, "😀 x", "and after it the first")
	-- The gamepad's place on a tab isn't mistaken for the open one
	tap(Key.DPadDown)
	local rings = 0
	for letter in string.gmatch("zxcvbnm,./", ".") do if cap(letter):FindFirstChildOfClass("UIStroke").Enabled then rings += 1 end end
	is(`{rings} {open()}`, "1 x", "the gamepad's place has a ring")
	tap(Key.DPadUp)
	for _ = 1, 5 do click("Back") end
	click("`")
	click("Emoji")
	is(`{cap("Shift"):find("Main").Text} {cap("z"):find("Main").Text} {open()}`, "Shift z ", "letters again")
	click("Shift") click("a") click("a")
	is(name.Text, "😀Aa", "Shift counts for one character")
	is(cap("Paste"):find("Main").Text, "Clear", "nothing to paste from")
	click("Paste")
	is(name.Text, "", "clears")
	click("Hide")
	is(shows(), false, "the key that hides it")
	W:Close()

	-- the chat
	local function chatKey() return root:find("Write in the chat"):find("Action") end
	local open = chatKey()
	open.Activated:Fire()
	is(`{shows()} {line()}`, "true | Write in the chat", "for the chat")
	tap(Key.ButtonA)
	tap(Key.ButtonR2)
	is(`{shows()} {table.concat(chat.sent, ",")}`, "false g", "Enter sends")
	open.Activated:Fire()
	tap(Key.ButtonY) tap(Key.ButtonR2)
	is(#chat.sent, 1, "not an empty message")
	open.Activated:Fire()
	tap(Key.ButtonA) tap(Key.ButtonB)
	is(#chat.sent, 1, "nor with B")
	chat.status = "Floodchecked"
	open.Activated:Fire()
	tap(Key.ButtonA) tap(Key.ButtonR2)
	local told = screen:find("Toasts"):find("Toast")
	is(told ~= nil, true, "says if it wasn't sent")
	chat.status = "Success"
	chat.TextBox = env.Instance.new("TextBox")
	chat.TextBox.Parent = root
	chat.TextBox.Text = ""
	table.clear(chat.sent)
	local quiet = chat.TextBox
	chat.IsFocused = true
	chat.changed:Fire()
	tap(Key.ButtonA) tap(Key.ButtonR2)
	is(`{table.concat(chat.sent, ",")} "{quiet.Text}"`, 'g ""', "Roblox's own chat box")
	chat.IsFocused = false
	quiet:Destroy()

	-- two scripts: one keyboard
	local other = window("k2", "F7")
	task.wait(0.05)
	box = env.Instance.new("TextBox")
	box.Parent = root
	box:CaptureFocus()
	local count = 0
	for _, object in root:GetDescendants() do if object.Name == "Keyboard" and object.Visible and object:FindFirstChild("Keys") then count += 1 end end
	is(count, 1, "one keyboard")
	box:ReleaseFocus()
	other:Destroy()
	W:Destroy()
	is(input.TextBoxFocused:Count(), 0, "listens no more")

	-- VR: a pull of the trigger first takes the cursor out of the box, then comes as a click and as a button
	input.last = Input.MouseButton1
	vr.VREnabled = true
	vr.hands.Head, vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0.3, 4.6, 0)
	W = window("k")
	task.wait(0.05)
	screen = root:find("DrawerUI_k")
	table.clear(heard)
	box:Destroy()
	box = env.Instance.new("TextBox")
	box.Parent = root
	box.Text = "50%"
	box.Focused:Connect(function() box.Text = "50" end) -- as the panel's own do
	box.FocusLost:Connect(function(enter) table.insert(heard, `{box.Text} {enter}`) box.Text = "50%" end)
	local CLICK = { UserInputType = Input.MouseButton1, KeyCode = Key.None, Position = V3.zero }
	box:CaptureFocus()
	task.wait(0.05)
	h.frame:Fire(0.016)
	local boardGui = root:find("DrawerUI_k_VR_Keyboard")
	is(`{shows()} {boardGui.Enabled} {line()}`, "true true 50|", "on a board of its own")
	local board = boardGui.Adornee
	is(board.Position.Y < 5 and board.Position.Z < -1 and board.CFrame.UpVector.Y > 0.7, true, "below the eyes, in front")
	keys().fake.AbsolutePosition, keys().fake.AbsoluteSize = V2.new(32, 206), V2.new(960, 356)
	local function point(x, y) -- the laser at that place on the board
		local on = board.CFrame * V3.new(-(x / 1024 - 0.5) * 2.5, (0.5 - y / 768) * 1.875, 0)
		vr.hands.RightHand = CF.lookAt(V3.new(0.3, 4.6, 0), on)
		h.frame:Fire(0.016)
	end
	local function pull(button)
		if box:IsFocused() then box:ReleaseFocus(false, CLICK) end
		if button then button.InputBegan:Fire(CLICK) end
		input.InputBegan:Fire(CLICK, button ~= nil)
		local result = send(State.Begin, Key.ButtonR2)
		input.InputEnded:Fire(CLICK)
		send(State.End, Key.ButtonR2)
		return result
	end
	point(500, 400)
	is(board.CanQuery, true, "the laser stops at it")
	table.clear(heard)
	cap("7").MouseEnter:Fire()
	is(`{pull(cap("7"))} {shows()} {line()}`, "Sink true 507|", "a click types, though the box lost the cursor, and the gun doesn't shoot")
	is(tap(Key.ButtonA), "Sink", "A does too")
	is(line(), "5077|", "on what the laser is on")
	-- held, it can come again and again, for the key or as a whole
	cap("7").InputBegan:Fire(CLICK)
	send(State.Begin, Key.ButtonR2)
	for _ = 1, 5 do cap("7").InputBegan:Fire(CLICK) end
	is(line(), "50777|", "one pull is one character")
	input.InputEnded:Fire(CLICK)
	cap("7").InputBegan:Fire(CLICK)
	is(line(), "50777|", "until the trigger is let go too")
	input.InputEnded:Fire(CLICK)
	send(State.End, Key.ButtonR2)
	pull(cap("7"))
	is(line(), "507777|", "then the next one counts")
	for _ = 1, 2 do tap(Key.ButtonX) end
	cap("7").MouseLeave:Fire()
	tap(Key.ButtonX)
	pull(cap("Enter"))
	task.wait(0.05)
	is(`{shows()} {heard[#heard]}`, "false 507 true", "at the end the box gets the text and Enter, as if typed there")

	box:CaptureFocus()
	task.wait(0.05)
	point(500, 400)
	pull(cap("1"))
	table.clear(heard)
	point(500, 20)
	is(board.CanQuery, false, "next to it the laser goes on")
	is(`{pull(nil)} {send(State.Change, Key.Thumbstick1, V3.new(1, 0, 0))}`, "Pass Pass", "there the trigger and the stick are the game's")
	task.wait(0.05)
	is(`{shows()} {table.concat(heard, ",")}`, "false 501 false", "a click elsewhere closes it, and keeps the text without Enter")

	open = chatKey()
	open.Activated:Fire()
	h.frame:Fire(0.016)
	pull(nil)
	is(shows(), true, "a shot doesn't lose a chat message")

	-- the bar below it moves it
	local mover = boardGui:find("Mover")
	mover.fake.AbsolutePosition, mover.fake.AbsoluteSize = V2.new(414, 562), V2.new(196, 36)
	local eyes = V3.new(0, 5, 0)
	local function frames() for _ = 1, 40 do h.frame:Fire(0.05) end end
	local function away(a, b) return (a - b).Magnitude end
	point(500, 580)
	is(board.CanQuery, true, "the laser stops at the bar")
	is(pull(nil), "Sink", "a pull there doesn't shoot")
	is(shows(), true, "nor close it")
	local before = board.Position
	local function grab()
		mover.InputBegan:Fire(CLICK)
		input.InputBegan:Fire(CLICK, true)
		h.frame:Fire(0.016)
	end
	local function drop() input.InputEnded:Fire(CLICK) frames() task.wait(0.5) end -- the next press isn't a second one
	grab()
	is(send(State.Change, Key.Thumbstick2, V3.new(0, 0, 0)), "Sink", "the sticks are for it then")
	vr.hands.RightHand = vr.hands.RightHand * CF.Angles(0, math.rad(40), 0)
	frames()
	local there = board.Position
	is(away(there, before) > 0.7, true, "it goes with the hand")
	drop()
	is(away(board.Position, there) < 0.01, true, "and stays there")
	is(send(State.Change, Key.Thumbstick2, V3.new(0, 0, 0)), "Pass", "the sticks are the game's again")
	vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, math.rad(-100), 0)
	frames()
	is(away(board.Position, there) < 0.01, true, "also when one looks away")
	vr.hands.Head = CF.new(0, 5, 0)
	local far = away(there, eyes)
	send(State.Begin, Key.ButtonB)
	send(State.End, Key.ButtonB)
	is(`{shows()} {mover.Visible}`, "false false", "closed, with its bar")
	open.Activated:Fire()
	frames()
	is(`{shows()} {math.abs(away(board.Position, eyes) - far) < 0.01} {math.abs(board.Position.X) < 0.01} {math.abs(board.Position.Y - there.Y) < 0.01}`, "true true true true", "the next time it is as far and as high, in front of the player")
	point(500, 580)
	grab() input.InputEnded:Fire(CLICK) grab() drop()
	is(away(board.Position, before) < 0.02, true, "pressed twice it is back where it was at first")

	-- in front of a window that is nearer
	local panel
	W:Open()
	frames()
	for _, part in h.camera:GetChildren() do if part.Name == "DrawerUI_k_VR" then panel = part end end
	local drawer = root:find("DrawerUI_k_VR"):find("Drawer")
	drawer.fake.AbsolutePosition, drawer.fake.AbsoluteSize = V2.new(100, 100), V2.new(1848, 1336) -- behind all of it
	frames()
	is(away(board.Position, before) < 0.02, true, "it stays while it is in front anyway")
	local wide = board.Size.X
	-- away with the stick, until it is farther than the window
	point(500, 580)
	grab()
	send(State.Change, Key.Thumbstick2, V3.new(0, 1, 0))
	for _ = 1, 40 do h.frame:Fire(0.05) end
	send(State.Change, Key.Thumbstick2, V3.zero)
	drop()
	is(away(board.Position, eyes) < away(panel.Position, eyes), true, "it can't get behind the window")
	is(board.Size.X < wide * 0.9, true, "it is smaller instead, as if it was that far away")
	vr.hands.RightHand = CF.lookAt(V3.new(0.3, 4.6, 0), board.Position)
	h.frame:Fire(0.016)
	is(`{board.CanQuery} {panel.CanQuery} {boardGui:find("Dot").Visible}`, "true false true", "the laser is only for the keyboard")
	vr.hands.RightHand = CF.lookAt(V3.new(0.3, 4.6, 0), panel.Position + V3.new(0, 1.2, 0))
	h.frame:Fire(0.016)
	is(`{board.CanQuery} {panel.CanQuery}`, "false true", "and next to it for the window")
	W:ResetPosition()
	frames()
	is(away(board.Position, before) < 0.02, true, "Reset position is for it too")
	W:Set("uiGripMoves", true)
	local function grip(state)
		return bound["DrawerUI/k/Panel"].fn("", state, { KeyCode = Key.ButtonR1, Position = V3.zero, UserInputType = Input.Gamepad1 }).Name
	end
	local menu = panel.Position
	point(500, 400)
	is(grip(State.Begin), "Sink", "a grip holds it")
	vr.hands.RightHand = vr.hands.RightHand * CF.Angles(0, math.rad(40), 0)
	frames()
	is(`{away(board.Position, before) > 0.5} {away(panel.Position, menu) < 0.01}`, "true true", "and moves it, not the menu behind it")
	grip(State.End)
	W:Set("uiGripMoves", false)
	W:Destroy()
	is(shows(), false, "gone with the window")
end)
