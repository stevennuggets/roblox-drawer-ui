-- Even volume for the user's own sounds: lune run tests/soundeven
local h = require("./harness")
local task = require("@lune/task")
local env, root, played, loudness = h.env, h.root, h.played, h.loudness
local is = h.is

h.test(function()
	local BRIGHT = "rbxassetid://15675059323"
	local W
	-- the volume an effect plays at, by picking its sound again
	local function volume(effect, sound)
		table.clear(played)
		W:Set(`uiSound{effect}`, "None")
		W:Set(`uiSound{effect}`, sound)
		task.wait(0.05)
		is(played[#played][1], `Sound{effect}`, "it played")
		return math.round(played[#played][3] * 1000) / 1000
	end
	local own = "111111\n222222\n333333\n444444"
	local function start()
		W = env.loadstring([[local D = loadstring(game:HttpGet(""))() local W = D:CreateWindow({ Title = "even" }) W:AddSoundsTab() W:AddSettingsTab() return W]])()
		W:Set("uiOwnSounds", own)
		task.wait(0.05)
	end
	local function measured() -- each is played once before its volume is known
		for _, id in { "111111", "222222", "333333", "444444" } do volume("Click", id) end
		task.wait(1.7)
	end

	loudness[BRIGHT] = 200
	loudness["rbxassetid://111111"] = 60 -- 444444 doesn't load
	loudness["rbxassetid://222222"] = 240
	loudness["rbxassetid://333333"] = 1
	local Late = env.loadstring([[return loadstring(game:HttpGet(""))():CreateWindow({ Title = "late", Sounds = { Open = 555555 } })]])()
	local lateFrom = os.clock()
	for _, counts in { false, true } do
		loudness.countsVolume = counts
		local how = if counts then ", if loudness counts the volume" else ""
		start()
		is(volume("Click", "111111"), 0.5, "not measured yet" .. how)
		measured()
		is(volume("Click", "111111"), 1, "a quiet one gets louder" .. how)
		is(volume("Click", "222222"), 0.25, "a loud one quieter" .. how)
		W:Set("uiSoundVolume", 100)
		is(volume("Click", "333333"), 10, "up to Roblox's limit" .. how)
		W:Set("uiSoundVolume", 5)
		is(volume("Click", "333333"), 1, "and at most 20 times" .. how)
		W:Set("uiSoundVolume", 50)
		is(volume("Click", "444444"), 0.5, "one that can't be measured stays" .. how)
		is(volume("Slide", "111111"), 0.3, "ticks stay quieter" .. how)
		is(volume("Click", "Ping"), 0.5, "Roblox's own are left alone" .. how)
		W:Set("uiSoundVolume", 20)
		is(volume("Click", "111111"), 0.4, "with the volume slider" .. how)
		W:Set("uiSoundEven", false)
		is(volume("Click", "111111"), 0.2, "and it can be turned off" .. how)
		W:Destroy()
	end

	-- a script's or a pack's sound is measured before it is heard
	W = env.loadstring([[local D = loadstring(game:HttpGet(""))() local W = D:CreateWindow({ Title = "even", Sounds = { Open = 111111 } }) return W]])()
	task.wait(1.7)
	is(root:find("DrawerUI_even"):find("Probe"), nil, "cleaned up")
	table.clear(played)
	W:Open()
	task.wait(0.05)
	is(played[1][3], 1, "right the first time")
	W:Destroy()

	-- one that took too long to load is measured when it plays
	task.wait(5.2 - (os.clock() - lateFrom))
	loudness.countsVolume = false -- as when this window measured the one it compares with
	loudness["rbxassetid://555555"] = 60
	Late:Open()
	task.wait(1.7)
	Late:Close()
	table.clear(played)
	Late:Open()
	task.wait(0.05)
	is(played[1][3], 1, "loaded late")
	Late:Destroy()
end)
