-- A name that is cut off fades out after a second, and slides by. In the stand-in, a letter is 10 wide and a control 200.
local h = require("./harness")
local task = require("@lune/task")
local env, root, is = h.env, h.root, h.is

h.test(function()
	env.G = h.genv
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "t", Open = true, Store = false, TextOutlineSize = 1, TextOutlineOpacity = 80 })
		local T = W:AddTab({ Name = "Main" })
		G.long = T:AddButton({ Name = "A name that is much too long", Callback = print })
		T:AddButton({ Name = "short", Callback = print })
		G.pick = T:AddDropdown({ Name = "A dropdown with a long name of its own", Options = { "An option that is too long too", "b" },
			Slider = { Name = "v", Min = 0, Max = 9 } })
		T:AddGroup({ Name = "A group with a name too long for it" }):AddToggle({ Name = "x" })
		return W]])()
	task.wait(0.05)
	local main = root:find("DrawerUI_t"):find("Scroll"):find("Main")
	local function buttonOf(name)
		for _, object in main:GetDescendants() do
			if object:IsA("TextButton") and object.Text == name then return object end
		end
		error(`no button {name}`)
	end
	local long, short = buttonOf("A name that is much too long"), buttonOf("short")
	local function whole(text) return text:find("Whole") end

	long.MouseEnter:Fire()
	short.MouseEnter:Fire()
	task.wait(0.8)
	is(`{whole(long)} {long.TextTransparency}`, "nil 0", "not before a second")
	task.wait(0.35)
	is(long.TextTransparency, 1, "then it fades out")
	is(math.round(long:FindFirstChild("TextOutline").Transparency * 10), 10, "with its outline")
	is(whole(long).TextTransparency, 1, "the one that slides isn't there yet")
	is(whole(long):find("TextOutline") ~= nil, true, "it has an outline too")
	is(whole(short), nil, "a name that fits stays")
	is(whole(long):GetAttribute("TextColor3"), "Text", "in the text's color")
	is(short.TextTransparency, 0, "in sight")
	task.wait(0.35)
	is(`{whole(long).Text} {whole(long).TextTransparency}`, "A name that is much too long 0", "it fades in")
	is(math.round(whole(long).Position.X.Scale * 100), -40, "and slides until its end shows: 280 in 200")
	long.MouseLeave:Fire()
	is(`{whole(long)} {long.TextTransparency} {math.round(long:FindFirstChild("TextOutline").Transparency * 10)}`, "nil 0 2", "all as before once the mouse leaves")
	task.wait(1.2)
	is(whole(long), nil, "for good")

	-- another text while it slides, or another color
	long.MouseEnter:Fire()
	task.wait(1.5)
	long.Text = "Another one that is also too long"
	task.wait(0.05)
	is(`{whole(long)} {long.TextTransparency}`, "nil 0", "a new text shows at once")
	task.wait(1.5)
	is(whole(long).Text, "Another one that is also too long", "and slides too")
	long.MouseLeave:Fire()

	-- colored letters: a rainbow writes the same text again and again
	long.RichText = true
	long.fake.ContentText = "The words without their colors, too long"
	long.MouseEnter:Fire()
	for index = 1, 15 do
		long.Text = `<font color="#00000{index % 10}">The</font>`
		task.wait(0.1)
	end
	is(whole(long).Text, "The words without their colors, too long", "that doesn't start it again")
	long:Destroy()
	task.wait(0.05)

	-- a dropdown's name, over its whole row; a group; with a gamepad
	local row = main:find("A dropdown with a long name of its own"):find("A dropdown with a long name of its own")
	local name, current = row:find("Label"), row:find("Current")
	is(`{name.TextWrapped} {name.AutomaticSize.Name}`, "false None", "one line")
	row.MouseEnter:Fire()
	task.wait(1.5)
	is(`{whole(name) ~= nil} {whole(current)}`, "true nil", "the mouse on a dropdown slides its name")
	current.MouseEnter:Fire()
	task.wait(1.5)
	is(whole(current) ~= nil, true, "on its button, also what is picked")
	h.click(current)
	local picked = row:find("Menu"):find("An option that is too long too")
	picked.MouseEnter:Fire()
	task.wait(1.2)
	is(whole(picked):GetAttribute("TextColor3"), "OnAccent", "the picked option has another color, and so does its copy")
	h.click(current)
	current.MouseLeave:Fire()
	row.MouseLeave:Fire()
	is(`{whole(name)} {whole(current)}`, "nil nil", "both stop")

	-- a gamepad: the dropdown's button is what it can be on, not its row
	local Key, V3 = env.Enum.KeyCode, env.Vector3
	local function send(state, code)
		h.input.held[code] = state == "Begin"
		h.bound["DrawerUI/t/Panel"].fn("", env.Enum.UserInputState[state], { KeyCode = code, Position = V3.zero, UserInputType = env.Enum.UserInputType.Gamepad1 })
		h.frame:Fire(0.01)
	end
	local function down() send("Begin", Key.DPadDown) send("End", Key.DPadDown) end
	local heading = main:find("A group with a name too long for it"):find("Heading")
	for index, object in { short, current, heading } do -- one below the other
		object.fake.AbsolutePosition = env.Vector2.new(100, index * 50)
	end
	down()
	for _ = 1, 9 do
		if name:FindFirstChild("Sliding") then break end
		down()
		task.wait(1.4)
	end
	is(`{whole(name) ~= nil} {whole(current) ~= nil}`, "true true", "a gamepad on it slides both")
	down()
	is(`{whole(name)} {whole(current)}`, "nil nil", "until it moves on")
	task.wait(1.5)
	is(whole(heading) ~= nil, true, "to the group")
	W:Close()
	task.wait(0.05)
	is(whole(heading), nil, "a closed panel has nothing going on")

	-- the panel is gone before it starts
	short.Text = "short, but not any more at all"
	short.MouseEnter:Fire()
	task.wait(0.5)
	W:Destroy()
	task.wait(0.8)
	is(short:find("Sliding"), nil, "nothing goes on in a panel that is gone")
end)
