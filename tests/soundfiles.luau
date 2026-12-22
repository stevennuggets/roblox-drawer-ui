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

local warned = {}
env.warn = function(text) table.insert(warned, text) end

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
	local function row(name) return h.open(screen:find("Scroll"):find(name)) end
	local function press(name) click(row(name):find("Action")) end

	local folder = { "DrawerUI/sounds/boop.mp3", "C:\\x\\DrawerUI\\sounds\\Zap.OGG", "DrawerUI/sounds/notes.txt" }
	local packs = {
		["DrawerUI/sounds/Retro"] = { "C:\\x\\DrawerUI\\sounds\\Retro\\click.MP3", "DrawerUI/sounds/Retro/Slide.ogg", "DrawerUI/sounds/Retro/readme.txt", "DrawerUI/sounds/Retro/other.mp3" },
		["DrawerUI/sounds/Junk"] = { "DrawerUI/sounds/Junk/a.mp3" },
	}
	env.isfolder = function(path) return path == "DrawerUI" or path == "DrawerUI/sounds" or packs[path] ~= nil end
	env.listfiles = function(path) return packs[path] or folder end
	env.getcustomasset = function(path)
		assert(string.find(path, "boop") or string.find(path, "Mine/") or string.find(path, "Retro/") or string.find(path, "Junk/a.mp3") or string.find(path, "Zap"), "no such file")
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
	press("Look for new packs and files")
	is(row("Tab"):find("boop2.wav").Visible, true, "new files show up")
	heard()

	-- packs
	is(row("Sound pack"):find("Retro"), nil, "no packs yet")
	table.insert(folder, "DrawerUI/sounds/Retro")
	table.insert(folder, "DrawerUI/sounds/Junk")
	press("Look for new packs and files")
	is(row("Sound pack"):find("notes.txt"), nil, "a file isn't a pack")
	heard()
	click(row("Sound pack"):find("Retro"))
	is(heard(), "Click:click.MP3", "a pack counts at once, whatever the case of its names")
	is(row("Button"):find("Default - Retro/click.MP3") ~= nil, true, "and the list says so")
	is(row("Tab"):find("Default - 96158989044754") ~= nil, true, "what it doesn't have stays the default")
	-- what a list shows, without its first two: Default and None
	local function listed(name)
		local texts = {}
		for index, child in row(name):find("Menu").children do
			if index > 3 and child.Visible then table.insert(texts, child.Text) end
		end
		return table.concat(texts, ", ")
	end
	local LOOSE = "boop.mp3, Zap.OGG, boop2.wav"
	is(listed("Tab"), `click.MP3, Slide.ogg, other.mp3, {LOOSE}`, "the lists show its files instead of the built-in sounds")
	click(row("Tab"):find("other.mp3"))
	is(heard(), "Tab:other.mp3", "which can be picked")
	W:Set("uiSoundPack", "")
	W:Set("uiSoundClick", "Pop")
	task.wait(0.05)
	is(string.find(listed("Panel closes"), "^Click, Soft click.*boop2.wav$") ~= nil, true, "without a pack, the built-in ones")
	is(`{W:Get("uiSoundTab")} {string.match(listed("Tab"), "[^ ]+$")}`, "Retro/other.mp3 Retro/other.mp3", "a pack's file that was picked stays")
	W:Set("uiSoundPack", "Retro")
	task.wait(0.05)
	is(listed("Button"), `click.MP3, Slide.ogg, other.mp3, {LOOSE}, Pop`, "and so does a built-in one")
	W:Set("uiSoundTab", "")
	heard()
	press("btn")
	is(heard(), "Click:15675055424", "a picked sound comes first")
	press("Set them all to Default")
	is(heard(), "Click:click.MP3", "until all are set back")
	table.insert(packs["DrawerUI/sounds/Retro"], "DrawerUI/sounds/Retro/Tab.wav")
	press("Look for new packs and files")
	heard()
	click(screen:find("Tabs"):find("Sounds"))
	is(heard(), "Tab:Tab.wav", "a new file in the pack")
	W:Set("uiSoundPack", "Junk")
	task.wait(0.05)
	is(string.find(screen:find("Toast"):find("Message").Text, `Sound pack "Junk": it has no pack.json`, 1, true) ~= nil, true, "a pack with other names is reported")

	-- pack.json
	local list = "DrawerUI/sounds/Junk/pack.json"
	local function problem(json)
		for _, toast in screen:find("Toasts"):GetChildren() do if toast.Name == "Toast" then toast:Destroy() end end
		h.files[list] = json
		press("Look for new packs and files")
		local toast = screen:find("Toast")
		return if toast then toast:find("Message").Text else ""
	end
	local function default(name) return string.match(row(name):find("Menu").children[2].Text, "^Default %- (.*)$") end
	is(problem('{ "click": "a.mp3", "Open": 123456789, "Tab": "None", "On": "Pop" }'), "", "a good one")
	is(`{default("Button")}, {default("Panel opens")}, {default("Tab")}, {default("Switch on")}`, "Junk/a.mp3, 123456789, None, Pop", "files with any name, IDs, and sounds from the list")
	heard()
	press("btn")
	is(heard(), "Click:a.mp3", "plays its file")
	click(screen:find("Tabs"):find("Sounds"))
	is(heard(), "", "can silence something")
	is(string.find(problem('{ "Click": "a.mp3", "Open": "typo.mp3" }'), 'the sound for "Open"', 1, true) ~= nil, true, "a missing file is reported")
	is(`{default("Button")}, {default("Switch on")}, {default("Switch off")}`, "Junk/a.mp3, None, None", "the rest works, and what isn't in it is silent")
	is(string.find(problem('{ "Click": "a.mp3", "Close": "typo.mp3" }'), 'the sound for "Close"', 1, true) ~= nil and default("Panel closes"), "None", "so is what can't be found")
	is(string.find(problem('{ "Clik": "a.mp3" }'), '"Clik" in its pack.json', 1, true) ~= nil, true, "a wrong name")
	is(string.find(problem('{ "Click": [12345678] }'), 'the sound for "Click"', 1, true) ~= nil, true, "a wrong kind of value")
	is(string.find(problem('{ "Click": '), "can't be read", 1, true) ~= nil, true, "a broken file")
	is(`{default("Button")}, {default("Switch on")}`, "boop.mp3, Bright click", "which leaves the defaults")
	is(string.find(problem('5'), "can't be read", 1, true) ~= nil, true, "or something else")
	h.files["DrawerUI/sounds/Retro/pack.json"] = '{ "Slide": "other.mp3" }'
	W:Set("uiSoundPack", "Retro")
	task.wait(0.05)
	is(`{default("Button")}, {default("Slider moves")}`, "None, Retro/other.mp3", "with a pack.json, the files' own names don't count")
	h.files["DrawerUI/sounds/Retro/pack.json"] = nil
	W:Close()
	task.wait(0.6)
	start()
	is(W:Get("uiSoundPack"), "Retro", "the pack is kept")
	heard()
	press("btn")
	is(heard(), "Click:click.MP3", "and used in the next run")
	table.remove(folder, table.find(folder, "DrawerUI/sounds/Retro"))
	packs["DrawerUI/sounds/Retro"] = nil
	press("Look for new packs and files")
	heard()
	press("btn")
	is(heard(), plain("Click"), "a removed pack leaves the defaults")

	-- volumes, and saving to pack.json
	local mine = "DrawerUI/sounds/Mine/pack.json"
	packs["DrawerUI/sounds/Mine"] = { "DrawerUI/sounds/Mine/boop.mp3" }
	table.insert(folder, "DrawerUI/sounds/Mine")
	h.files["DrawerUI/sounds/Mine/boop.mp3"], h.files["DrawerUI/sounds/boop.mp3"], h.files["DrawerUI/sounds/Zap.OGG"] = "MINE", "LOOSE", "ZAP"
	h.files[mine] = '{ "Click": { "Sound": "boop.mp3", "Volume": 80 }, "Tab": 123456789 }'
	local save = row("Save to the pack's pack.json")
	is(save:find("Disabled").Visible, true, "nothing to save to without a pack")
	press("Look for new packs and files")
	heard()
	W:Set("uiVolumeTab", 60)
	is(heard(), plain("Tab"), "a volume plays its sound")
	click(row("Sound pack"):find("Mine"))
	is(heard(), "Click:boop.mp3", "only the press is heard")
	is(`{W:Get("uiVolumeClick")} {W:Get("uiVolumeTab")} {W:Get("uiVolumeOn")}`, "80 60 100", "the pack's volumes, but not over the user's")
	press("btn")
	is(math.abs(played[#played][3] - 0.4) < 1e-6, true, "80% of 50%")
	W:Set("uiVolumeSlide", 150)
	W:Set("uiSoundOn", "Zap.OGG")
	W:Set("uiSoundOff", "boop.mp3") -- the loose one, not the pack's
	local function saveIt()
		press("Save to the pack's pack.json")
		click(screen:find("Dialog"):find("OK"))
	end
	saveIt()
	is(h.files[mine], [[{
	"Open": "None",
	"Close": "None",
	"Click": {"Sound":"boop.mp3","Volume":80},
	"Tab": {"Sound":"123456789","Volume":60},
	"On": "Zap.OGG",
	"Off": "2 boop.mp3",
	"Slide": {"Sound":"None","Volume":150},
	"Hover": "None",
	"Message": "None",
	"Ok": "None",
	"Cancel": "None",
	"Error": "None"
}
]], "everything as it is now, a line each")
	is(`{h.files["DrawerUI/sounds/Mine/boop.mp3"]} {h.files["DrawerUI/sounds/Mine/2 boop.mp3"]} {h.files["DrawerUI/sounds/Mine/Zap.OGG"]}`, "MINE LOOSE ZAP", "files are copied, not over others")
	is(`{W:Get("uiSoundOn")}|{default("Switch on")}|{default("Switch off")}|{default("Tab")}`, "|Mine/Zap.OGG|Mine/2 boop.mp3|123456789", "and are the pack's now")
	local was = h.files[mine]
	saveIt()
	is(h.files[mine], was, "saving again changes nothing")
	is(h.files["DrawerUI/sounds/Mine/3 boop.mp3"], nil, "nor makes more copies")
	W:Set("uiVolumeClick", 10)
	press("Set them all to Default")
	is(W:Get("uiVolumeClick"), 80, "Default is the pack's volume")
	W:Set("uiVolumeOn", 10)
	heard()
	press("Set them all to Default")
	is(heard(), "Click:boop.mp3", "and only the press is heard")
	h.files[mine] = '{ "Click": "boop.mp3", '
	saveIt()
	is(table.concat(warned), `DrawerUI: "Save to the pack's pack.json" failed: The pack's pack.json can't be read. Repair or delete it first, so nothing in it gets lost.`, "says why")
	is(h.files[mine], '{ "Click": "boop.mp3", ', "one that can't be read isn't overwritten")
	h.files[mine] = '{ "Click": { "Sound": "boop.mp3", "Volume": "loud" } }'
	press("Look for new packs and files")
	is(W:Get("uiVolumeClick"), 100, "a volume that isn't one")
	W:Set("uiSoundPack", "")
	is(W:Get("uiVolumeTab"), 100, "without the pack, its volumes go")
	W:Set("uiVolumeTab", 60)
	heard()

	W:Set("uiSoundClose", "Zap.OGG")
	is(heard(), "Close:Zap.OGG", "a file")
	for _, toast in screen:find("Toasts"):GetChildren() do if toast.Name == "Toast" then toast:Destroy() end end
	task.wait(5.1)
	is(string.find(screen:find("Toast"):find("Message").Text, `"Panel closes" didn't load`, 1, true) ~= nil, true, "one that doesn't load is reported")
	is(heard(), plain("Error"), "with the sound of a warning")
	W:Destroy()

	-- between runs
	local function pack(volume) return `\{ "Click": \{ "Sound": "boop.mp3", "Volume": {volume} }, "Slide": "boop.mp3", "Tab": "rbxasset://sounds/tab.wav" }` end
	h.files["DrawerUI/snd.json"] = nil
	h.files[mine] = pack(80)
	start(', Sounds = { Tab = "rbxasset://sounds/tab.wav" }')
	for _, toast in screen:find("Toasts"):GetChildren() do if toast.Name == "Toast" then toast:Destroy() end end
	W:Set("uiSoundPack", "Mine")
	is(screen:find("Toast"), nil, "a sound that comes with Roblox is fine in a pack")
	is(default("Tab"), "rbxasset://sounds/tab.wav", "and is used")
	W:Set("uiVolumeTab", 60)
	saveIt()
	is(string.find(h.files[mine], '"Sound":"rbxasset://sounds/tab.wav","Volume":60', 1, true) ~= nil, true, "and saved as it is")
	W:Set("uiVolumeSlide", 40)
	task.wait(0.6)
	h.files[mine] = pack(30)
	start()
	is(`{W:Get("uiVolumeClick")} {W:Get("uiVolumeTab")} {W:Get("uiVolumeSlide")}`, "30 100 40", "an edited pack.json counts in the next run, but not over the user's")
	local asked, get = 0, env.getcustomasset
	env.getcustomasset = function(path) asked += 1 return get(path) end
	start()
	asked = 0
	for _ = 1, 5 do press("btn") end
	is(asked, 0, "a file is only looked up once")
	env.getcustomasset = get
	local kept, at = packs["DrawerUI/sounds/Mine"], table.find(folder, "DrawerUI/sounds/Mine")
	packs["DrawerUI/sounds/Mine"] = nil
	table.remove(folder, at)
	start()
	is(row("Save to the pack's pack.json"):find("Disabled").Visible, true, "a deleted pack can't be saved to")
	press("Look for new packs and files")
	is(screen:find("Toast"), nil, "and isn't missed")
	packs["DrawerUI/sounds/Mine"] = kept
	table.insert(folder, "DrawerUI/sounds/Mine")
	press("Look for new packs and files")
	is(`{W:Get("uiSoundPack")} {W:Get("uiVolumeClick")}`, "Mine 30", "until it is back")
	W:Destroy()

	-- the first run, where the outer folder has to be there first
	local made = {}
	env.isfolder = function(path) return made[path] == true end
	env.makefolder = function(path)
		assert(path == "DrawerUI" or made.DrawerUI, "no outer folder")
		made[path] = true
	end
	table.clear(folder)
	table.clear(h.files)
	start()
	is(made["DrawerUI/sounds"], true, "the folder for sounds is made")
	W:Destroy()
end)
