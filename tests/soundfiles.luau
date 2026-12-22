-- Sound files, and sounds that don't load: lune run tests/soundfiles
local h = require("./harness")
local task = require("@lune/task")
local env, root, played = h.env, h.root, h.played
local click, is = h.click, h.is

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W W = DrawerUI:CreateWindow({ Title = "snd", Store = DrawerUI.FileStore("snd") OPTIONS })
	local T = W:AddTab({ Name = "Main" })
	T:AddToggle({ Name = "tog", Flag = "tog" })
	T:AddSlider({ Name = "sli", Min = 0, Max = 100, Increment = 10, Flag = "sli" })
	T:AddButton({ Name = "btn", Callback = function() end })
	T:AddButton({ Name = "say", Callback = function() W:Toast("hi") end })
	T:AddButton({ Name = "bad", Callback = function() W:Toast("no", "Error") end })
	W:AddSoundsTab() W:AddSettingsTab() return W]]

h.test(function()
	local toneOf = { Open = 15675046931, Close = 17208405682, Click = 15675032796, Tab = 16480550292, On = 15675059323, Off = 12222170, Slide = 17208348006, Message = 17208361335, Error = 17208372272 }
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
	local function row(name) return screen:find("Scroll"):find(name) end
	local function press(name) click(row(name):find("Action")) end

	local folder = { "DrawerUI/sounds/boop.mp3", "C:\\x\\DrawerUI\\sounds\\Zap.OGG", "DrawerUI/sounds/notes.txt" }
	env.listfiles = function() return folder end
	env.getcustomasset = function(path)
		assert(string.find(path, "boop") or string.find(path, "Zap"), "no such file")
		return `rbxasset://custom/{string.match(path, "[^/]+$")}`
	end
	start(', Sounds = { Click = "boop.mp3", Tab = 96158989044754, Close = "gone.wav", Open = "None" }')
	is(row("Button"):find("notes.txt"), nil, "only sound files")
	is(row("Button"):find("Default - boop.mp3") ~= nil, true, "the list names a script's default")
	is(row("Panel closes"):find("Default - Swipe") ~= nil, true, "or what plays instead of a missing file")
	W:Open()
	is(heard(), "", "a script can silence one")
	press("btn")
	is(heard(), "Click:boop.mp3", "a script's file")
	click(screen:find("Tabs"):find("Sounds"))
	is(heard(), "Tab:96158989044754", "a script's long ID")
	W:Close()
	is(heard(), plain("Close"), "a missing file falls back")
	W:Open()
	table.insert(folder, "DrawerUI/sounds/boop2.wav")
	press("Look for new sound files")
	is(row("Tab"):find("boop2.wav").Visible, true, "new files show up")
	heard()
	W:Set("uiSoundOn", "Zap.OGG")
	is(heard(), "On:Zap.OGG", "a file")
	for _, toast in screen:find("Toasts"):GetChildren() do if toast.Name == "Toast" then toast:Destroy() end end
	task.wait(5.1)
	is(string.find(screen:find("Toast"):find("Message").Text, `"Switch on" didn't load`, 1, true) ~= nil, true, "one that doesn't load is reported")
	is(heard(), plain("Error"), "with the sound of a warning")
	W:Destroy()
end)
