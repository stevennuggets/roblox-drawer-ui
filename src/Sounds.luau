--!strict
-- The sound effects, and which sound each one is: one from the list below, a Roblox sound ID, or a file of the user's.
local HttpService = game:GetService("HttpService")

local Config = require("./Config")

local Theme = Config.Theme

local Sounds = {}

Sounds.MaxVolume = 200 -- of one effect, in percent

-- What makes a sound, in the order of the Sounds tab
Sounds.Effects = {
	{ key = "Open", name = "Panel opens", sound = "Sweep" },
	{ key = "Close", name = "Panel closes", sound = "Swipe" },
	{ key = "Click", name = "Button", sound = "Click" },
	{ key = "Tab", name = "Tab", sound = "Soft click" },
	{ key = "On", name = "Switch on", sound = "Bright click" },
	{ key = "Off", name = "Switch off", sound = "Switch" },
	{ key = "Slide", name = "Slider moves", sound = "Tick" },
	{ key = "Hover", name = "Hovering over a control", sound = "None" },
	{ key = "Message", name = "Message or question", sound = "Notification" },
	{ key = "Ok", name = "Question: OK", sound = "Select" },
	{ key = "Cancel", name = "Question: Cancel", sound = "Switch" },
	{ key = "Error", name = "Warning or error", sound = "Low notification" },
}

local names: { string } = {}
for _, effect in Sounds.Effects do
	table.insert(names, effect.key)
end
Sounds.Names = table.concat(names, ", ")

-- An effect's key, from a name in any case
local function effectOf(name: string): string?
	for _, key in names do
		if string.lower(key) == string.lower(name) then
			return key
		end
	end
	return nil
end

-- All uploaded by Roblox itself, so they play in every game
local BUILT_IN: { { any } } = {
	{ "Click", 15675032796 },
	{ "Soft click", 16480550292 },
	{ "Bright click", 15675059323 },
	{ "Metal click", 16480551554 },
	{ "Switch", 12222170 },
	{ "Tick", 17208348006 },
	{ "Select", 17208396156 },
	{ "Pop", 15675055424 },
	{ "Whistle", 15675062723 },
	{ "Snap", 12222140 },
	{ "Ping", 12221990 },
	{ "Sweep", 15675046931 },
	{ "Swipe", 17208405682 },
	{ "Paper", 15675037413 },
	{ "Whoosh", 15675012262 },
	{ "Delete", 15675075163 },
	{ "Notification", 17208361335 },
	{ "Low notification", 17208372272 },
}
local IDS: { [string]: number } = {}
local ROBLOXS: { [string]: boolean } = {} -- their SoundIds
for _, sound in BUILT_IN do
	IDS[sound[1]] = sound[2]
	ROBLOXS[`rbxassetid://{sound[2]}`] = true
end

-- The user's own sounds get about as loud as this one
local MEASURE = `rbxassetid://{IDS["Bright click"]}`
local LEVEL = 0.6 -- of it: most files need less than Volume's limit of 10 then
local MOST = 20 -- times louder or quieter

-- nil without the functions that files need
Sounds.Folder = if listfiles and getcustomasset and isfolder and makefolder then Config.SoundFolder else nil :: string?

-- Sounds: on or off. SoundEven: plays the user's own sounds equally loud. OwnSounds: the user's list. SoundPack: a folder's name, or "". Sound<key>: what is picked for an effect, "" for its default. Volume<key>: percent.
export type Settings = { [string]: any }
function Sounds.Defaults(): Settings
	local settings: Settings = { Sounds = true, SoundVolume = 50, OwnSounds = "", SoundPack = "", SoundEven = true }
	for _, effect in Sounds.Effects do
		settings[`Sound{effect.key}`] = ""
		settings[`Volume{effect.key}`] = 100
	end
	return settings
end

local function isFile(name: string): boolean
	if string.find(name, "^rbxasset") then
		return false -- one that comes with Roblox
	end
	local ending = string.match(string.lower(name), "%.(%w+)$")
	return ending == "mp3" or ending == "ogg" or ending == "wav"
end

local assets: { [string]: string } = {} -- of files, until a pack is loaded: asking the executor can be slow

-- For Sound.SoundId: "" is silent, nil isn't a sound
local function assetOf(value: any): string?
	local text = tostring(value)
	if text == "None" then
		return ""
	elseif IDS[text] then
		return `rbxassetid://{IDS[text]}`
	elseif string.find(text, "^rbxasset") then
		return text
	elseif isFile(text) then
		if not assets[text] then
			pcall(function() -- fails if it is gone, or this executor can't
				assets[text] = getcustomasset(`{Config.SoundFolder}/{text}`)
			end)
		end
		return assets[text]
	end
	local id = string.match(text, "%d%d%d%d%d+") -- also in a link
	return if id then `rbxassetid://{id}` else nil
end

-- The names of what is in a folder
local function namesIn(folder: string): { string }
	local found: { string } = {}
	local ok, paths = pcall(function()
		return listfiles(folder)
	end)
	for _, path in if ok then paths else {} do
		local name = string.match(path, "[^/\\]+$") -- some executors return whole paths
		if name then
			table.insert(found, name)
		end
	end
	return found
end

-- A pack is a folder in the sounds folder. Its pack.json has a sound for each effect: { "Click": "pop.mp3", "Open": 123456789 }
-- Or with a volume in percent: "Click": { "Sound": "pop.mp3", "Volume": 80 }. What isn't in it is silent. Without one, files named after the effects count: Click.mp3
function Sounds.Packs(): { string }
	local packs: { string } = {}
	for _, name in if Sounds.Folder then namesIn(Sounds.Folder) else {} do
		if not isFile(name) and isfolder(`{Config.SoundFolder}/{name}`) then
			table.insert(packs, name)
		end
	end
	return packs
end

-- One per line: an ID or a link, with a name before it if the user likes. Also returns the first line without an ID.
local function readOwn(text: string): ({ { string } }, string?)
	local own: { { string } } = {}
	local bad: string? = nil
	for line in string.gmatch(text, "[^\r\n]+") do
		local name, rest = string.match(line, "^%s*(.-)%s*=%s*(.+)$")
		if name == nil or name == "" or string.find(name, "://", 1, true) then -- a link can have a = too
			name, rest = nil, line
		end
		local id = string.match(rest :: string, "%d%d%d%d%d+")
		if id then
			table.insert(own, { id, name or id })
		elseif string.find(line, "%S") then
			bad = bad or line
		end
	end
	return own, bad
end

-- What an effect can be: the pack's files, or else the sounds from Roblox, and the user's own.
-- Also returns the first line of the user's list that has no ID.
function Sounds.Choices(ownText: string, pack: string): ({ any }, string?)
	local choices: { any } = { "None" }
	for _, name in if Sounds.Folder and pack ~= "" then namesIn(`{Sounds.Folder}/{pack}`) else {} do
		if isFile(name) then
			table.insert(choices, { `{pack}/{name}`, name })
		end
	end
	if #choices == 1 then
		for _, sound in BUILT_IN do
			table.insert(choices, sound[1])
		end
	end
	local own, bad = readOwn(ownText)
	table.move(own, 1, #own, #choices + 1, choices)
	for _, name in if Sounds.Folder then namesIn(Sounds.Folder) else {} do
		if isFile(name) then
			table.insert(choices, name)
		end
	end
	return choices, bad
end

-- Whether a picked sound is one of Roblox's or from a pack, and still there: it stays when another pack is picked
function Sounds.Stays(value: any): boolean
	return type(value) == "string" and (IDS[value] ~= nil or (string.find(value, "/", 1, true) ~= nil and assetOf(value) ~= nil))
end

-- What plays for a script's own sound: what the user picked ("" for the default), or if that is gone the next best
function Sounds.Usable(picked: string, default: string): string
	return if assetOf(picked) then picked elseif assetOf(default) then default else "Ping"
end

function Sounds.IsSound(value: any): boolean
	return isFile(tostring(value)) or assetOf(value) ~= nil
end

function Sounds.NotLoaded(name: string): string
	return `The sound for "{name}" didn't load. It may be private or removed: try another one.`
end

export type Sounds = {
	Play: (effect: string, always: boolean?) -> (), -- always: for trying it out, just this one and never held back
	DefaultName: (effect: string) -> string, -- what plays while nothing is picked for it
	PackVolume: (effect: string) -> number, -- in percent
	SavePack: () -> (), -- writes what plays now, and how loud, to the pack's pack.json. Errors if it can't.
	LoadPack: () -> string?, -- the one in the settings. Returns what is wrong with it.
	Preview: (effect: string, failed: () -> ()) -> (), -- failed: runs if the sound hasn't loaded after a while
	-- A script's own sounds. The switch and the volume of the panel's sounds don't count for them. volume: percent
	Script: {
		Prepare: (name: string, sound: string) -> (), -- loads and measures it, so that the first one heard is in time
		Play: (name: string, sound: string, volume: number) -> (),
		Preview: (name: string, sound: () -> string, volume: number, failed: () -> ()) -> (),
	},
	Lists: { (choices: { any }) -> () }, -- run when there are other sounds to choose from
}

-- own: the script's sounds, by effect
function Sounds.New(parent: Instance, settings: Settings, own: { [string]: string | number }): Sounds
	local builtIn: { [string]: string | number } = {}
	for _, effect in Sounds.Effects do
		builtIn[effect.key] = effect.sound
	end
	local defaults = table.clone(builtIn)
	for key, value in own do
		assert(defaults[key], `DrawerUI: Sounds has no "{key}"`)
		assert(Sounds.IsSound(value), `DrawerUI: Sounds.{key} is a sound's name, ID or file, not "{value}"`)
		defaults[key] = value
	end
	local pack: { [string]: string | number } = {} -- its sounds, by effect
	local packVolumes: { [string]: number } = {}
	if Sounds.Folder and settings.SoundPack ~= "" and not isfolder(`{Sounds.Folder}/{settings.SoundPack}`) then
		settings.SoundPack = "" -- deleted since the last run
	end
	local function loadPack(): string?
		table.clear(assets)
		table.clear(pack)
		table.clear(packVolumes)
		local folder = settings.SoundPack
		if not Sounds.Folder or folder == "" then
			return nil
		end
		for _, name in namesIn(`{Sounds.Folder}/{folder}`) do
			local effect = if isFile(name) then effectOf(string.match(name, "^(.*)%.") :: string) else nil
			if effect then
				pack[effect] = `{folder}/{name}`
			end
		end
		local _, list = pcall(Config.ReadJson, `{Sounds.Folder}/{folder}/pack.json`) -- nil without one, text if it failed
		local problem: string? = nil
		if list ~= nil and type(list) ~= "table" then
			problem = "its pack.json can't be read. Check the quotes, commas and brackets."
			list = nil
		elseif list then
			for _, effect in Sounds.Effects do
				pack[effect.key] = "None" -- what it doesn't have is silent
			end
		end
		for key, value in (list or {}) :: { [any]: any } do
			local effect = effectOf(tostring(key))
			local volume: number? = 100
			if type(value) == "table" then
				volume = Config.CleanNumber(value.Volume or value.volume or 100, 0, Sounds.MaxVolume, 5)
				value = value.Sound or value.sound
			end
			local sound = if type(value) == "string" and isFile(value) then `{folder}/{value}` else value
			if not effect then
				problem = problem or `"{key}" in its pack.json isn't one of {Sounds.Names}`
			elseif (type(sound) == "string" or type(sound) == "number") and assetOf(sound) then
				pack[effect] = sound
				packVolumes[effect] = volume
				if not volume then
					problem = problem or `the volume for "{key}" in its pack.json isn't a number`
				end
			else
				problem = problem or `the sound for "{key}" in its pack.json isn't there: {value}`
			end
		end
		return problem or if next(pack) then nil else `it has no pack.json, and no sound files called {Sounds.Names}`
	end
	loadPack()

	local function defaultOf(effect: string): string | number
		for _, sound in { pack[effect] or "", defaults[effect] } do
			if assetOf(sound) then
				return sound
			end
		end
		return builtIn[effect]
	end
	local function soundOf(effect: string): string | number
		local picked = settings[`Sound{effect}`]
		return if assetOf(picked) then picked else defaultOf(effect)
	end
	local function idOf(effect: string): string
		return assetOf(soundOf(effect)) or ""
	end

	local function savePack()
		local folder = `{Config.SoundFolder}/{settings.SoundPack}`
		local list = `{folder}/pack.json`
		if not pcall(Config.ReadJson, list) then
			error("The pack's pack.json can't be read. Repair or delete it first, so nothing in it gets lost.", 0)
		end
		local lines: { string } = {}
		for _, effect in Sounds.Effects do
			local sound = tostring(soundOf(effect.key))
			if isFile(sound) then
				local name = string.match(sound, "[^/]+$") :: string
				if sound ~= `{settings.SoundPack}/{name}` then -- from elsewhere: the pack gets its own copy
					local data = readfile(`{Config.SoundFolder}/{sound}`)
					local plain, count = name, 1
					while isfile(`{folder}/{name}`) and readfile(`{folder}/{name}`) ~= data do
						count += 1
						name = `{count} {plain}`
					end
					writefile(`{folder}/{name}`, data)
				end
				sound = name
			end
			local volume = settings[`Volume{effect.key}`]
			local entry: any = if volume == 100 then sound else { Sound = sound, Volume = volume }
			table.insert(lines, `\t"{effect.key}": {HttpService:JSONEncode(entry)}`) -- a line each, as people edit it
		end
		writefile(list, `\{\n{table.concat(lines, ",\n")}\n\}\n`)
	end

	local loudness: { [string]: number } = {} -- by SoundId; 0 while it is measured, nil again if it didn't load
	-- Plays it once, too quiet to hear. Every sound is measured at the same volume, so it doesn't matter
	-- whether PlaybackLoudness counts the volume in: Roblox doesn't say.
	local function measure(id: string)
		if loudness[id] then
			return
		end
		loudness[id] = 0
		task.spawn(function()
			local probe = Instance.new("Sound")
			probe.Name = "Probe"
			probe.SoundId = id
			probe.Volume = Theme.ProbeVolume
			probe.Parent = parent
			local from = os.clock()
			while not probe.IsLoaded and os.clock() - from < Theme.SoundWait do
				task.wait()
			end
			local loudest = 0
			if probe.IsLoaded then
				probe:Play()
				from = os.clock()
				while os.clock() - from < Theme.ProbeTime do
					task.wait()
					loudest = math.max(loudest, probe.PlaybackLoudness)
				end
			end
			loudness[id] = if probe.IsLoaded then loudest else nil :: any
			probe:Destroy()
		end)
	end
	-- What makes a sound of the user as loud as the others. Roblox's own already fit together.
	local function gainOf(effect: string, id: string): number
		if not settings.SoundEven or id == "" or ROBLOXS[id] then
			return 1
		end
		measure(MEASURE)
		measure(id)
		local wanted, is = loudness[MEASURE] * LEVEL, loudness[id]
		if wanted == 0 or is == 0 then
			return 1
		end
		local quiet = if effect == "Slide" or effect == "Hover" then 0.3 else 1 -- these play all the time
		return math.clamp(wanted / is, 1 / MOST, MOST) * quiet
	end
	-- Ahead of time, so that the first one heard is right too
	local function measureAll()
		if settings.Sounds then
			for _, effect in Sounds.Effects do
				gainOf(effect.key, idOf(effect.key))
			end
		end
	end
	measureAll()

	local players: { [string]: Sound } = {}
	local pending: (() -> ())? = nil
	local playedAt = -math.huge
	local function playerOf(name: string, id: string): Sound
		local player = players[name]
		if not player then
			player = Instance.new("Sound")
			player.Name = `Sound{name}`
			player.Parent = parent
			players[name] = player
		end
		if player.SoundId ~= id then
			player.SoundId = id
		end
		return player
	end
	-- volume: 1 is Roblox's normal one
	local function playNow(name: string, id: string, volume: number)
		if id ~= "" then
			local player = playerOf(name, id)
			player.Volume = math.min(volume * gainOf(name, id), 10)
			player:Play()
		end
	end
	local function start(effect: string)
		local id = if settings.Sounds then idOf(effect) else ""
		if id ~= "" then
			playNow(effect, id, math.clamp(settings.SoundVolume, 0, 100) / 100 * settings[`Volume{effect}`] / 100)
			playedAt = os.clock()
		end
	end
	-- One press can mean several things: a button that closes the panel, or shows a message. Only the last one is heard.
	local function flush()
		local run = pending :: () -> ()
		pending = nil
		run()
	end
	local function queue(run: () -> ())
		if not pending then
			task.defer(flush)
		end
		pending = run
	end
	-- get: asked again at the end, as another sound may be picked by then
	local function watch(name: string, get: () -> string?, failed: () -> ())
		local id = get()
		task.delay(Theme.SoundWait, function()
			local player = players[name]
			if player and player.Parent and player.SoundId == id and get() == id and not player.IsLoaded then
				failed()
			end
		end)
	end
	local function play(effect: string, always: boolean?)
		-- These come in a stream, and must not replace the others
		if not always and (effect == "Slide" or effect == "Hover") and (pending or os.clock() - playedAt < Theme.SoundGap) then
			return
		end
		if not always and (effect == "Ok" or effect == "Cancel") then
			start(effect) -- what the answer leads to often has a sound too, and must not replace it
			return
		end
		queue(function()
			start(effect)
		end)
	end
	local function scriptName(name: string): string
		return `Script: {name}` -- never the same as an effect's
	end

	return {
		Play = play,
		DefaultName = function(effect)
			return tostring(defaultOf(effect))
		end,
		PackVolume = function(effect)
			return packVolumes[effect] or 100
		end,
		SavePack = savePack,
		LoadPack = function()
			local problem = loadPack()
			measureAll()
			return problem
		end,
		Preview = function(effect, failed)
			play(effect, true)
			watch(effect, function()
				return idOf(effect)
			end, failed)
		end,
		Script = {
			Prepare = function(name, sound)
				local id = assetOf(sound) or ""
				if id ~= "" then
					playerOf(scriptName(name), id)
					gainOf(scriptName(name), id)
				end
			end,
			Play = function(name, sound, volume)
				playNow(scriptName(name), assetOf(sound) or "", volume / 100)
			end,
			Preview = function(name, sound, volume, failed)
				queue(function() -- instead of the press that picked it
					playNow(scriptName(name), assetOf(sound()) or "", volume / 100)
				end)
				watch(scriptName(name), function()
					return assetOf(sound())
				end, failed)
			end,
		},
		Lists = {},
	}
end

return Sounds
