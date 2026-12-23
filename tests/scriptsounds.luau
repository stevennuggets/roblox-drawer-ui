-- A script's own sounds, with AddSound: lune run tests/scriptsounds
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, input, played, loudness, genv = h.env, h.root, h.input, h.played, h.loudness, h.genv
local click, is = h.click, h.is
local Enum = roblox.Enum

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "hit", Store = DrawerUI.FileStore("hit") })
	local T = W:AddTab({ Name = "Main" })
	local Hit = T:AddSound({ Name = "Hit sound", Flag = "hit", Disabled = function() return G.off end OPTIONS })
	W:AddProfilesTab() W:AddSoundsTab() W:AddSettingsTab() return W, Hit]]

h.test(function()
	env.G = genv
	local folder = { "DrawerUI/sounds/Guns" }
	env.isfolder = function(path) return path == "DrawerUI" or path == "DrawerUI/sounds" or path == "DrawerUI/sounds/Guns" end
	env.listfiles = function(path) return if path == "DrawerUI/sounds/Guns" then { "DrawerUI/sounds/Guns/hit.mp3" } else folder end
	env.getcustomasset = function(path)
		assert(string.find(path, "Guns/hit.mp3", 1, true), "no such file")
		return "rbxasset://custom/hit.mp3"
	end
	local W, Hit, screen
	local function start(options)
		W, Hit = env.loadstring(string.gsub(make, "OPTIONS", options or ""))()
		screen = root:find("DrawerUI_hit")
		task.wait(0.1)
	end
	-- what was heard since the last time, as "sound at volume"
	local function heard()
		task.wait(0.05)
		local list = {}
		for index, sound in played do list[index] = `{string.match(sound[2], "[^/]+$")} at {math.round(sound[3] * 100)}` end
		table.clear(played)
		return table.concat(list, ", ")
	end
	local function row(name) return h.open(screen:find("Scroll"):find(name)) end
	local function playIt() Hit:Play() return heard() end
	local PING, POP = "12221990", "15675055424"

	start()
	is(heard(), "", "silent until it is played")
	is(screen:find("SoundScript: hit 0").SoundId, `rbxassetid://{PING}`, "but loaded")
	is(row("Hit sound"):find("Default - Ping") ~= nil, true, "in a list")
	is(playIt(), `{PING} at 100`, "plays")
	Hit:Play()
	is(playIt(), `{PING} at 100, {PING} at 100`, "every time")
	W:Set("uiSounds", false)
	W:Set("uiSoundVolume", 10)
	is(playIt(), `{PING} at 100`, "also with the panel's sounds off")
	W:Set("uiSounds", true)
	W:Set("uiSoundVolume", 50)
	genv.off = true
	is(playIt(), "", "not while it is greyed out")
	genv.off = false

	-- picking
	heard()
	for _ = 1, 2 do
		click(row("Hit sound"):find("Pop"))
		is(heard(), `{POP} at 100`, "a pick is heard, also of the same one, and without the button's click")
	end
	is(`{Hit:Get()} {W:Get("hit")}`, "Pop Pop", "its value")
	local hit = row("Hit sound"):find("Hit")
	local function mouse(x) return { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.None, Position = roblox.Vector3.new(x, 0, 0) } end
	hit.InputBegan:Fire(mouse(150))
	heard()
	input.InputEnded:Fire(mouse(150))
	is(heard(), `{POP} at 50`, "so is a new volume")
	is(W:Get("hit.volume"), 50, "kept with the flag")
	Hit:Set("Whistle")
	is(heard(), "", "not when a script changes it")
	Hit:Set("nonsense")
	is(Hit:Get(), "Whistle", "nor to something that isn't a sound")
	Hit:Set("Pop")

	-- packs and the user's own, in a list that follows the Sounds tab
	W:Set("uiSoundPack", "Guns")
	task.wait(0.05)
	heard()
	is(`{Hit:Get()} {row("Hit sound"):find("Whistle")}`, "Pop nil", "a pack changes the list, not what was picked")
	click(row("Hit sound"):find("hit.mp3"))
	is(heard(), "hit.mp3 at 50", "a pack's file")
	W:CreateProfile("other")
	W:Set("uiSoundPack", "")
	W:Set("uiOwnSounds", "Boom = 111222333")
	task.wait(0.05)
	is(Hit:Get(), "Guns/hit.mp3", "stays without the pack")
	Hit:Set("111222333")
	heard()
	W:SetProfile("Default")
	is(heard(), "", "switching profiles is silent")
	is(Hit:Get(), "Guns/hit.mp3", "and each has its own, also from a pack that isn't picked")
	W:SetProfile("other")
	task.wait(0.05)
	is(playIt(), "111222333 at 50", "an ID of the user")
	task.wait(0.6)
	W:Destroy()
	is(playIt(), "", "silent once the window is gone")

	-- the next run
	loudness["rbxassetid://15675059323"], loudness["rbxassetid://111222333"] = 200, 60 -- half as loud as wanted
	start()
	is(heard(), "", "restoring is silent")
	task.wait(1.7)
	is(playIt(), "111222333 at 100", "kept, and as loud as the others from the first one on")
	W:Set("uiOwnSounds", "")
	task.wait(0.05)
	is(Hit:Get(), "", "a removed one goes back to the default")
	is(playIt(), `{PING} at 50`, "which plays")
	W:Destroy()

	h.files["DrawerUI/hit.json"] = nil
	start(", Default = 555666777, Volume = 150")
	is(playIt(), "555666777 at 150", "a script's ID and volume")
	click(row("Hit sound"):find("None"))
	heard()
	is(playIt(), "", "None is silent")
	click(row("Hit sound"):find("Whistle"))
	click(row("Hit sound"):find("Paper"))
	task.wait(5.1)
	local toasts = 0
	for _, toast in screen:find("Toasts"):GetChildren() do
		if toast.Name == "Toast" then
			toasts += 1
			is(string.find(toast:find("Message").Text, `"Hit sound" didn't load`, 1, true) ~= nil, true, "one that doesn't load is reported")
		end
	end
	is(toasts, 1, "once, not for the ones picked before it")
	heard()
	W:Destroy()
	h.files["DrawerUI/hit.json"] = nil
	start(', Default = "gone.mp3"')
	is(playIt(), `{PING} at 100`, "a missing file has a stand-in")
	is(row("Hit sound"):find("Default - Ping") ~= nil, true, "which the list names")
	W:Destroy()
	is(pcall(start, ', Default = "Popp"'), false, "mistake reported")
	-- two sounds with one name, and no Flag
	local pistol, rifle = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "two" })
		return W:AddTab({ Name = "Pistol" }):AddSound({ Name = "Hit" }), W:AddTab({ Name = "Rifle" }):AddSound({ Name = "Hit", Default = "Pop" })]])()
	pistol:Play() rifle:Play()
	local ids = {}
	for _, object in root:find("DrawerUI_two"):GetDescendants() do
		if object.ClassName == "Sound" then table.insert(ids, (string.match(object.SoundId, "%d+"))) end
	end
	table.sort(ids)
	is(table.concat(ids, " "), `{PING} {POP}`, "each has its own player")
end)
