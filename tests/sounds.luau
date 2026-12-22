-- Sound effects, and picking other sounds: lune run tests/sounds
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, files, input, played = h.env, h.root, h.files, h.input, h.played
local click, is = h.click, h.is
local Enum = roblox.Enum

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W W = DrawerUI:CreateWindow({ Title = "snd", Store = DrawerUI.FileStore("snd") OPTIONS })
	local T = W:AddTab({ Name = "Main" })
	T:AddToggle({ Name = "tog", Flag = "tog" })
	T:AddSlider({ Name = "sli", Min = 0, Max = 100, Increment = 10, Flag = "sli" })
	T:AddButton({ Name = "btn", Callback = function() end })
	T:AddButton({ Name = "say", Callback = function() W:Toast("hi") end })
	T:AddButton({ Name = "ask", Confirm = "Sure?", Callback = function() W:Toast("done") end })
	T:AddButton({ Name = "bad", Callback = function() W:Toast("no", "Error") end })
	W:AddSoundsTab() W:AddSettingsTab() return W]]

local frozen = nil -- a time at which the clock stands still
env.os = setmetatable({ clock = function() return frozen or os.clock() end }, { __index = os })

h.test(function()
	local toneOf = { Open = 15675046931, Close = 17208405682, Click = 15675032796, Tab = 16480550292, On = 15675059323, Off = 12222170, Slide = 17208348006, Message = 17208361335, Ok = 17208396156, Cancel = 12222170, Error = 17208372272 }
	local W, screen
	local function start(options)
		W = env.loadstring(string.gsub(make, "OPTIONS", options or ""))()
		screen = root:find("DrawerUI_snd")
		task.wait(0.1)
	end
	-- what was heard since the last time, as "effect:id:volume"
	local function heard()
		task.wait(0.05)
		local list = {}
		for index, sound in played do list[index] = `{string.gsub(sound[1], "^Sound", "")}:{string.match(sound[2], "[^/]+$")}` end
		table.clear(played)
		return table.concat(list, " ")
	end
	local function plain(effect) return `{effect}:{toneOf[effect]}` end
	local function row(name) return h.open(screen:find("Scroll"):find(name)) end
	local function press(name) click(row(name):find("Action")) end

	-- each effect, and one sound per press
	start()
	is(heard(), "", "silent until something happens")
	is(row("Button"):find("Default - Click") ~= nil, true, "the list names the default")
	W:Open()
	is(heard(), plain("Open"), "opens")
	click(row("tog"):find("tog"))
	is(heard(), plain("On"), "switch on, without the button's click")
	click(row("tog"):find("tog"))
	is(heard(), plain("Off"), "switch off")
	W:Set("tog", true)
	is(heard(), "", "not when a script changes it")
	press("btn")
	is(heard(), plain("Click"), "button")
	press("say")
	is(heard(), plain("Message"), "a button that shows a message")
	press("bad")
	is(heard(), plain("Error"), "or an error")
	press("ask")
	is(heard(), plain("Message"), "a question")
	click(screen:find("Dialog"):find("Cancel"))
	is(heard(), plain("Cancel"), "answered with Cancel")
	press("ask")
	heard()
	click(screen:find("Dialog"):find("OK"))
	is(heard(), `{plain("Ok")} {plain("Message")}`, "or OK, which is heard besides the message that follows")
	click(screen:find("Tabs"):find("Sounds"))
	is(heard(), plain("Tab"), "tab")
	local function mouse(kind, x) return { UserInputType = Enum.UserInputType[kind], KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(x, 0, 0) } end
	row("sli"):find("Hit").InputBegan:Fire(mouse("MouseButton1", 200))
	is(heard(), plain("Slide"), "slider")
	input.InputChanged:Fire(mouse("MouseMovement", 201))
	is(heard(), "", "not for the same value")
	task.wait(0.06)
	for x = 220, 300, 20 do input.InputChanged:Fire(mouse("MouseMovement", x)) end
	is(heard(), plain("Slide"), "one tick for a fast move")
	input.InputEnded:Fire(mouse("MouseButton1", 300))
	row("btn"):find("Action").MouseEnter:Fire()
	is(heard(), "", "the mouse over a control is silent at first")
	click(screen:find("Close"))
	is(heard(), plain("Close"), "closes")

	-- the volume is in the same row as the sound
	local button = row("Button")
	button:find("Hit").InputBegan:Fire(mouse("MouseButton1", 250))
	is(`{button:find("Value").Text} {W:Get("uiVolumeClick")}`, "150% 100", "shown while it is dragged")
	heard()
	input.InputEnded:Fire(mouse("MouseButton1", 250))
	task.wait(0.05)
	is(played[1] and math.round(played[1][3] * 100), 75, "heard at the new volume when let go")
	is(W:Get("uiVolumeClick"), 150, "and kept")
	is(row("Button: volume"), nil, "no row of its own")
	W:Set("uiVolumeClick", 100)
	heard()

	-- picking
	W:Set("uiSoundHover", "Pop")
	is(heard(), "Hover:15675055424", "a picked sound plays")
	click(row("Hovering over a control"):find("Whistle"))
	is(heard(), "Hover:15675062723", "also one that is held back otherwise, instead of the click")
	for _, name in { "Hovering over a control", "Question: OK", "Question: Cancel", "Button", "Tab" } do
		for _ = 1, 2 do
			click(row(name):find("Paper"))
			is(string.match(heard(), "^%a+:15675037413$") ~= nil, true, `only the picked sound, also when it is picked again: {name}`)
		end
		click(row(name):find("None"))
		is(heard(), "", `and nothing for None: {name}`)
	end
	press("Set them all to Default")
	W:Set("uiSoundHover", "Pop")
	heard()
	task.wait(0.06)
	row("btn"):find("Action").MouseEnter:Fire()
	is(heard(), "Hover:15675055424", "and is used")
	-- streams: with the clock standing still, so it can't depend on how fast the test runs
	frozen = os.clock() + 1
	row("btn"):find("Action").Activated:Fire()
	row("btn"):find("Action").MouseEnter:Fire()
	is(heard(), plain("Click"), "a stream doesn't replace another sound")
	row("btn"):find("Action").MouseEnter:Fire()
	is(heard(), "", "nor follows right after one")
	frozen += 0.06
	row("btn"):find("Action").MouseEnter:Fire()
	is(heard(), "Hover:15675055424", "a moment later it does")
	frozen = nil
	W:Set("uiSoundHover", "None")
	local own = row("Your own sounds"):find("Box")
	own.Text = "My boom = 111222333\nhttps://www.roblox.com/library?id=444555666\n\n  777888999 "
	own.FocusLost:Fire()
	task.wait(0.05)
	for _, option in { "My boom", "444555666", "777888999" } do
		is(row("Button"):find(option).Visible, true, `{option} can be picked`)
	end
	heard()
	click(row("Button"):find("My boom"))
	is(heard(), "Click:111222333", "an own sound, by its name")
	W:Open() -- and it stays open for the next run
	W:Set("uiSoundVolume", 20)
	W:Set("uiSoundOpen", "777888999")
	task.wait(0.05)
	is(math.abs(played[#played][3] - 0.2) < 1e-6, true, "volume")
	task.wait(0.6)
	heard()

	-- the next run: also what plays before the tabs exist
	start(", Open = true")
	is(W:Get("uiSoundClick"), "111222333", "kept")
	is(heard(), "Open:777888999", "the picked sound at the start, and nothing else")
	is(math.abs(screen:find("SoundOpen").Volume - 0.2) < 1e-6, true, "at the picked volume")
	own = row("Your own sounds"):find("Box")
	own.Text = "oops"
	own.FocusLost:Fire()
	task.wait(0.05)
	is(string.find(screen:find("Toast"):find("Message").Text, `no sound ID in "oops"`, 1, true) ~= nil, true, "says what it can't read")
	is(`{W:Get("uiSoundClick")}{W:Get("uiSoundOpen")}`, "", "a removed sound goes back to the default")
	heard()
	press("btn")
	is(heard(), plain("Click"), "which plays")

	-- off
	click(row("Sound effects"):find("Sound effects"))
	press("btn")
	is(heard(), "", "off is silent, at once")
	is(row("Button"):find("Disabled").Visible, true, "and the choices are grey")
	task.wait(0.6)
	start(", Open = true")
	is(heard(), "", "still off, from the first moment")
	click(row("Sound effects"):find("Sound effects"))
	is(heard(), plain("On"), "on again")

	-- resetting
	W:Set("uiSoundError", "Ping")
	W:Set("uiVolumeOff", 50)
	heard()
	press("Reset everything to defaults")
	heard()
	click(screen:find("Dialog"):find("OK"))
	is(heard(), plain("Ok"), "a reset doesn't play what it changes")
	is(`{W:Get("uiSoundError")}{W:Get("uiVolumeOff")}`, "100", "but changes it")
	W:Destroy()
	table.clear(files)

	start(", Sounds = false")
	W:Open()
	is(heard(), "", "a script can start with sounds off")
	W:Destroy()
	for _, wrong in { '{ Clik = "Pop" }', '{ Click = "Popp" }' } do
		is(pcall(start, `, Sounds = {wrong}`), false, `mistake reported: {wrong}`)
	end
end)
