--!strict
-- The pictures on the tabs, and for keys and the gamepad's buttons. A theme of them is one of the library's sheets, which is
-- downloaded the first time it is used, or a folder of the user's.
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local Builder = require("./Builder")
local Config = require("./Config")
local Images = require("./Images")
local VR = require("./VR")

local Icons = {}

-- nil without the functions that files need: then there are only emoji and text
Icons.Folder = if Images.Folder then Config.IconFolder else nil :: string?

export type Picture = {
	image: string,
	from: Vector2, -- its part of a sheet, or zeros for a whole image
	size: Vector2,
	aspect: number, -- width / height
	tint: boolean, -- white, to be colored like the text next to it
}
type Theme = { [string]: Picture }
-- says: what a gamepad calls its buttons, if not as on an Xbox one
type Words = { [string]: string }
type Sheet = { file: string, cell: number, tint: boolean, widths: { number }?, says: Words?, vr: boolean? }
type Kind = { folder: string, sheets: { [string]: Sheet }, names: { { string } } }

local XBOX: Words = { ButtonL1 = "LB", ButtonR1 = "RB", ButtonL2 = "LT", ButtonR2 = "RT" }
local PLAYSTATION: Words = { ButtonA = "Cross", ButtonB = "Circle", ButtonX = "Square", ButtonY = "Triangle" }
local SWITCH: Words = { ButtonL1 = "L", ButtonR1 = "R", ButtonL2 = "ZL", ButtonR2 = "ZR" }
local STEAM: Words = {} -- L1 and so on
local VIVE: Words = {
	ButtonL1 = "Left grip", ButtonR1 = "Right grip", ButtonL2 = "Left trigger", ButtonR2 = "Right trigger",
	ButtonL3 = "Left pad press", ButtonR3 = "Right pad press", Thumbstick1 = "Left pad", Thumbstick2 = "Right pad", DPad = "Left pad",
}

local CELL = 48 -- how high the pictures in a sheet are, in rows of 8

local KEY_WIDTHS = {
	50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50,
	50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50,
	50, 50, 50, 50, 70, 70, 70, 50, 52, 76, 70, 70, 70, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50,
	50, 50, 50, 50, 50, 50, 50, 50, 30, 50, 50, 38, 38, 38,
}

-- names: of each picture in a sheet, in that order. The first is what it is found by, the others mean the same.
-- A sheet that changes needs another file name: it is only downloaded once.
local KINDS: { [string]: Kind } = {
	Buttons = {
		folder = "buttons",
		names = {
			{ "ButtonA", "a", "cross" },
			{ "ButtonB", "b", "circle" },
			{ "ButtonX", "x", "square" },
			{ "ButtonY", "y", "triangle" },
			{ "DPadUp", "up" },
			{ "DPadDown", "down" },
			{ "DPadLeft", "left" },
			{ "DPadRight", "right" },
			{ "DPad" },
			{ "ButtonL1", "lb", "l1" },
			{ "ButtonR1", "rb", "r1" },
			{ "ButtonL2", "lt", "l2" },
			{ "ButtonR2", "rt", "r2" },
			{ "ButtonL3", "l3", "ls" },
			{ "ButtonR3", "r3", "rs" },
			{ "Thumbstick1", "leftstick" },
			{ "Thumbstick2", "rightstick" },
		},
		sheets = {
			["Xbox One"] = { file = "xbox-one", cell = 96, tint = true, widths = { 48, 48, 48, 48, 42, 42, 48, 48, 42, 60, 60, 46, 46, 60, 60, 64, 64 } },
			["Xbox 360"] = { file = "xbox-360", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 78, 78, 36, 36, 48, 48, 48, 48 } },
			["PlayStation 4"] = { file = "playstation-4", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 62, 62, 46, 46, 48, 48, 48, 48 }, says = PLAYSTATION },
			["Xbox Series"] = { file = "xbox-series", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 68, 68, 44, 44, 48, 48, 48, 48 } },
			["PlayStation 5"] = { file = "playstation-5", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 62, 62, 42, 42, 48, 48, 48, 48 }, says = PLAYSTATION },
			["PlayStation 3"] = { file = "playstation-3", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 68, 68, 56, 56, 48, 48, 48, 48 }, says = PLAYSTATION },
			["Switch"] = { file = "switch", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 50, 50, 54, 54, 48, 48, 48, 48 }, says = SWITCH },
			["Steam Deck"] = { file = "steam-deck", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 62, 62, 42, 42, 48, 48, 48, 48 }, says = STEAM },
			["Quest"] = { file = "quest", cell = 96, tint = false, widths = { 48, 48, 48, 48, 0, 0, 0, 0, 48, 58, 58, 50, 50, 48, 48, 48, 48 }, says = VR.Names, vr = true },
			["Vive"] = { file = "vive", cell = 96, tint = false, widths = { 0, 0, 0, 0, 48, 48, 48, 48, 48, 44, 44, 50, 50, 48, 48, 48, 48 }, says = VIVE, vr = true },
			["Xbox One (Xelu)"] = { file = "xelu-xbox-one", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 68, 68, 42, 42, 48, 48, 48, 48 } },
			["Xbox 360 (Xelu)"] = { file = "xelu-xbox-360", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 68, 68, 42, 42, 48, 48, 48, 48 } },
			["PlayStation 4 (Xelu)"] = { file = "xelu-playstation-4", cell = 96, tint = false, widths = { 48, 48, 48, 48, 48, 48, 48, 48, 48, 66, 66, 44, 44, 48, 48, 48, 48 }, says = PLAYSTATION },
		},
	},
	Keys = {
		folder = "keys", -- of the keyboard, and the mouse's buttons
		names = {
			{ "Zero", "0" }, { "One", "1" }, { "Two", "2" }, { "Three", "3" }, { "Four", "4" }, { "Five", "5" }, { "Six", "6" },
			{ "Seven", "7" }, { "Eight", "8" }, { "Nine", "9" }, { "A" }, { "B" }, { "C" }, { "D" }, { "E" }, { "F" }, { "G" },
			{ "H" }, { "I" }, { "J" }, { "K" }, { "L" }, { "M" }, { "N" }, { "O" }, { "P" }, { "Q" }, { "R" }, { "S" }, { "T" },
			{ "U" }, { "V" }, { "W" }, { "X" }, { "Y" }, { "Z" }, { "F1" }, { "F2" }, { "F3" }, { "F4" }, { "F5" }, { "F6" },
			{ "F7" }, { "F8" }, { "F9" }, { "F10" }, { "F11" }, { "F12" }, { "Up" }, { "Down" }, { "Left" }, { "Right" },
			{ "Ctrl", "LeftControl", "RightControl" }, { "Alt", "LeftAlt", "RightAlt" }, { "Shift", "LeftShift", "RightShift" },
			{ "Esc", "Escape" }, { "Return", "Enter", "KeypadEnter" }, { "Space" }, { "Tab" }, { "Backspace" }, { "CapsLock" },
			{ "NumLock" }, { "Insert", "Ins" }, { "Delete", "Del" }, { "Home" }, { "End" }, { "PageUp" }, { "PageDown" },
			{ "Print", "PrintScreen" }, { "LeftBracket" }, { "RightBracket" }, { "Semicolon" }, { "Quote" }, { "Comma" },
			{ "Period" }, { "Slash" }, { "BackSlash" }, { "Backquote" }, { "Minus", "KeypadMinus" }, { "Equals", "Plus" },
			{ "KeypadPlus" }, { "KeypadMultiply" }, { "LeftSuper", "RightSuper", "Win" }, { "MouseButton1", "LeftClick" },
			{ "MouseButton2", "RightClick" }, { "MouseButton3", "MiddleClick" },
		},
		sheets = {
			Dark = { file = "keys-dark", cell = 96, tint = false, widths = KEY_WIDTHS },
			Light = { file = "keys-light", cell = 96, tint = false, widths = KEY_WIDTHS },
		},
	},
	Tabs = {
		folder = "tabs",
		names = {
			{ "home", "main", "general", "🏠" },
			{ "favorites", "⭐" },
			{ "settings", "config", "options", "🛠" },
			{ "overlays", "stats", "📊" },
			{ "logs", "console", "📜" },
			{ "profiles", "configs", "👤" },
			{ "sounds", "audio", "music", "🔊" },
			{ "layout", "🧩" },
			{ "controls", "🎛" },
			{ "colors", "theme", "themes", "🎨" },
			{ "text", "notes", "📝" },
			{ "feedback", "notifications", "🔔" },
			{ "hud", "overlaydemo", "🔲" },
			{ "pins", "📌" },
			{ "visuals", "visual", "esp", "render" },
			{ "combat", "pvp", "fight" },
			{ "aimbot", "aim" },
			{ "movement", "speed" },
			{ "teleport", "teleports", "locations" },
			{ "world", "map", "environment" },
			{ "farm", "farming", "autofarm" },
			{ "items", "inventory", "backpack" },
			{ "shop", "store" },
			{ "vehicle", "vehicles", "cars" },
			{ "misc", "other", "extra" },
			{ "info", "about", "credits" },
			{ "player", "character", "localplayer" },
			{ "players" },
			{ "tools", "utility", "utilities" },
			{ "game", "games", "🎮" },
			{ "executor", "terminal", "code", "⌨" },
			{ "scripthub", "scripts", "hub" },
		},
		sheets = {
			Outline = { file = "tabs-outline-2", cell = CELL, tint = true },
			Filled = { file = "tabs-filled-2", cell = CELL, tint = true },
			["Tabler outline"] = { file = "tabs-tabler-outline-2", cell = CELL, tint = true },
			["Tabler filled"] = { file = "tabs-tabler-filled-2", cell = CELL, tint = true },
		},
	},
}

local function plain(name: string): string
	return (string.gsub(string.lower(name), "[%s%p]", "")) -- keeps the letters of every language
end

local SIDED: { [string]: boolean } = { Ctrl = true, Shift = true, Alt = true }
local MEANS: { [string]: { [string]: string } } = {} -- by kind: another name -> the first one
for kind, info in KINDS do
	MEANS[kind] = {}
	for _, names in info.names do
		for _, name in names do
			MEANS[kind][name], MEANS[kind][plain(name)] = names[1], names[1]
		end
	end
end

-- Emoji that other scripts give their tabs. As codes, because Roblox may not have all of them
local EMOJI: { [string]: string } = {
	settings = "\u{2699} \u{1F527} \u{1F528}",
	home = "\u{1F3E1}",
	overlays = "\u{1F4C8}",
	logs = "\u{1F4C4} \u{1F4CB}",
	profiles = "\u{1F4BE} \u{1F4C1}",
	sounds = "\u{1F3B5} \u{1F3B6}",
	visuals = "\u{1F441} \u{1F440}",
	combat = "\u{2694} \u{1F5E1} \u{1F52B}",
	aimbot = "\u{1F3AF}",
	movement = "\u{1F3C3} \u{26A1}",
	teleport = "\u{1F4CD} \u{1F300}",
	world = "\u{1F30D} \u{1F30E} \u{1F30F} \u{1F310} \u{1F5FA}",
	farm = "\u{1F33E} \u{1F331} \u{1F33F}",
	items = "\u{1F392}",
	shop = "\u{1F6D2} \u{1F6CD} \u{1F4B0}",
	vehicle = "\u{1F697} \u{1F699} \u{1F3CE}",
	misc = "\u{1F4E6}",
	info = "\u{2139} \u{2753}",
	players = "\u{1F465}",
	game = "\u{1F579}",
	executor = "\u{1F4BB}",
}
for name, all in EMOJI do
	for emoji in string.gmatch(all, "%S+") do
		MEANS.Tabs[emoji] = name
	end
end

local WORDS: { [string]: string } = {
	DPadUp = "D-pad up", DPadDown = "D-pad down", DPadLeft = "D-pad left", DPadRight = "D-pad right", DPad = "D-pad",
	Thumbstick1 = "Left stick", Thumbstick2 = "Right stick",
}

local function isPlayStation(): boolean
	local ok, name = pcall(function()
		return UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA) -- as on the gamepad that is connected
	end)
	return ok and name == "ButtonCross"
end

local function isPng(data: string): boolean
	return string.sub(data, 2, 4) == "PNG" and string.find(data, "IEND", -8, true) ~= nil -- the end: all of it arrived
end

local function readSheet(kind: string, sheet: Sheet): Theme
	local folder = `{Config.IconFolder}/built-in`
	local path = `{folder}/{sheet.file}.png`
	if not isfile(path) or not isPng(readfile(path)) then
		local data = (game :: any):HttpGet(`{Config.Source}/icons/{sheet.file}.png`)
		if not isPng(data) then
			error("the download isn't a picture", 0)
		end
		Config.MakeFolder(folder)
		writefile(path, data)
	end
	local image = getcustomasset(path)
	local theme: Theme = {}
	for index, names in KINDS[kind].names do
		local width = if sheet.widths then sheet.widths[index] else CELL
		if width and width > 0 then -- else there is none in this theme
			local left, top = (index - 1) % 8 * sheet.cell, (index - 1) // 8 * CELL
			theme[names[1]] = {
				image = image,
				from = Vector2.new(left + (sheet.cell - width) // 2, top),
				size = Vector2.new(width, CELL),
				aspect = width / CELL,
				tint = sheet.tint,
			}
		end
	end
	return theme
end

-- Files named after what they are for: A.png, Settings.png. Its pack.json can name other ones, or Roblox image IDs:
-- { "A": "cross.png", "Settings": 123456789 }, and with "Tint": true they get the color of the text.
-- Also returns the first thing that is wrong with it.
local function readFolder(kind: string, name: string): (Theme, string?)
	local folder = `{Config.IconFolder}/{KINDS[kind].folder}/{name}`
	if not isfolder(folder) then
		error(`there is no folder {folder}`, 0)
	end
	local sources: { [string]: any } = {}
	for _, file in Config.NamesIn(folder) do
		if Images.IsFile(file) then
			sources[string.match(file, "^(.*)%.") :: string] = file
		end
	end
	local _, list = pcall(Config.ReadJson, `{folder}/pack.json`) -- nil without one, text if it failed
	local problem: string? = nil
	if list ~= nil and type(list) ~= "table" then
		problem = "its pack.json can't be read. Check the quotes, commas and brackets."
		list = nil
	end
	local tint = false
	for key, value in (list or {}) :: { [any]: any } do
		if plain(tostring(key)) == "tint" then
			tint = value == true
		else
			sources[tostring(key)] = value
		end
	end
	local theme: Theme = {}
	for key, source in sources do
		local means = MEANS[kind][plain(key)]
		local value = Images.Clean(source)
		local contents = if value and value ~= "" then Images.Contents(value, folder) else {}
		if #contents == 0 then
			problem = problem or `the picture for "{key}" isn't there: {source}`
		elseif kind ~= "Tabs" and not means then
			problem = problem or `"{key}" isn't a {if kind == "Keys" then "key" else "button"}. The README has their names.`
		else
			local aspect = 1
			if Images.IsFile(value :: string) then
				local data = readfile(`{folder}/{value}`)
				if isPng(data) then
					local width, height = string.unpack(">I4I4", data, 17)
					aspect = math.clamp((width :: any) / math.max(1, height :: any), 0.5, 3)
				end
			end
			theme[if kind == "Tabs" then plain(key) else means] = {
				image = contents[#contents], -- of an ID the thumbnail, which also works for a decal's
				from = Vector2.zero,
				size = Vector2.zero,
				aspect = aspect,
				tint = tint,
			}
		end
	end
	if not next(theme) then
		problem = problem or "it has no .png or .jpg files, and no pack.json"
	end
	return theme, problem
end

-- For a dropdown: first is what comes before the library's own themes
function Icons.Choices(kind: string, first: { any }): { any }
	local choices, own = table.clone(first), {} :: { any }
	for name in KINDS[kind].sheets do
		table.insert(own, name)
	end
	table.sort(own, function(a: any, b: any)
		return a > b
	end)
	if Icons.Folder then
		local folder = `{Icons.Folder}/{KINDS[kind].folder}`
		Config.MakeFolder(folder)
		for _, name in Config.NamesIn(folder) do
			if isfolder(`{folder}/{name}`) and not KINDS[kind].sheets[name] and not Images.IsFile(name) then
				table.insert(own, name)
			end
		end
	end
	table.move(own, 1, #own, #choices + 1, choices)
	return choices
end

-- Puts a picture in a label. color: the theme's, for one that is tinted; the caller fills it in
function Icons.Show(label: ImageLabel, picture: Picture?, height: number, color: string?)
	label.Visible = picture ~= nil
	if picture then
		label.Image = picture.image
		label.ImageRectOffset, label.ImageRectSize = picture.from, picture.size
		label.Size = UDim2.fromOffset(math.round(height * picture.aspect), height)
		label:SetAttribute("ImageColor3", if picture.tint then color else nil)
		if not picture.tint then
			label.ImageColor3 = Color3.new(1, 1, 1)
		end
	end
end

-- keys: by their KeyCode's name, or other text, with spaces between: "ButtonL1 / ButtonR1", "Q / E", "Ctrl + T"
export type Hint = { keys: string, does: string?, faint: boolean? }
export type Context = {
	look: { TabIcons: string, ButtonIcons: string, KeyIcons: string },
	changed: () -> (), -- there are other pictures now
	skin: (root: Instance) -> (),
	toast: (message: string, level: string?) -> (),
}
export type Icons = {
	Tab: (name: string, icon: string?) -> Picture?, -- nil: the script's own icon
	Say: (keys: string) -> string, -- in words, as on the gamepad: "D-pad down + R3"
	-- Returns what draws hints in a row. That returns whether there is a picture in them.
	Row: (row: Frame, height: number) -> (hints: { Hint }) -> boolean,
	Reload: () -> (), -- files may have changed
}

function Icons.New(context: Context): Icons
	local look = context.look
	-- By kind and name. false: not there yet, or it can't be used
	local themes: { [string]: Theme | false } = {}

	-- Read later, as it can take a while and this is asked while the panel is drawn
	local function themeOf(kind: string, name: string, quiet: boolean?): Theme?
		local key = `{kind}/{name}`
		local theme = themes[key]
		if theme == nil and Icons.Folder then
			themes[key] = false
			task.defer(function()
				local sheet = KINDS[kind].sheets[name]
				local ok, result, problem = pcall(function(): (Theme, string?)
					if sheet then
						return readSheet(kind, sheet), nil
					end
					return readFolder(kind, name)
				end)
				if ok then
					themes[key] = result
					context.changed()
				end
				if not quiet and (problem or not ok) then
					context.toast(`Icon theme "{name}": {problem or result}`, "Warn")
				end
			end)
		end
		return theme or nil
	end

	local function buttonTheme(): string -- one of the sheets, for Auto and for what a folder doesn't have
		local picked = look.ButtonIcons
		return if KINDS.Buttons.sheets[picked] then picked elseif VR.On() then "Quest" elseif isPlayStation() then "PlayStation 4" else "Xbox One"
	end
	local function pictureOf(key: string): Picture?
		local button = MEANS.Buttons[key]
		if not button then
			local means = MEANS.Keys[key]
			local theme = if means and look.KeyIcons ~= "Text" then themeOf("Keys", look.KeyIcons) else nil
			return if theme and means then theme[means] else nil
		end
		local picked = look.ButtonIcons
		if picked == "Text" then
			return nil
		end
		local sheet, name = KINDS.Buttons.sheets[picked], buttonTheme()
		local named = VR.Name(button) ~= nil -- a gamepad's picture would say something else, such as LB for a grip
		if named and not KINDS.Buttons.sheets[name].vr then
			return nil
		end
		local own = if picked == "Auto" or sheet or named then nil else themeOf("Buttons", picked)
		if own and own[button] then
			return own[button]
		end
		local theme = themeOf("Buttons", name, picked == "Auto")
		return if theme then theme[button] else nil
	end
	local function sayOne(button: string): string
		local sheet = KINDS.Buttons.sheets[buttonTheme()]
		return (not sheet.vr and VR.Name(button)) or (sheet.says or XBOX)[button] or WORDS[button] or (string.gsub(button, "^Button", ""))
	end

	return {
		Tab = function(name, icon)
			local theme = if look.TabIcons == "Emoji" then nil else themeOf("Tabs", look.TabIcons)
			if not theme then
				return nil
			end
			local means = MEANS.Tabs
			local emoji = string.gsub(icon or "", "\u{FE0F}", "") -- which only says that it is a colored one
			return theme[plain(name)] or theme[means[plain(name)] or ""] or theme[means[emoji] or ""]
		end,
		Say = function(keys)
			return (string.gsub(string.gsub(keys, "%w+", sayOne), "%+", " + "))
		end,
		Row = function(row, height)
			local drawn = ""
			local found = false
			return function(hints: { Hint }): boolean
				-- What it will show, as text: it is asked for at every step of a resize
				local parts: { { Picture | string } } = {}
				local all: { any } = {}
				local any = false
				for _, hint in hints do
					local keys: { Picture | string } = {}
					for key in string.gmatch(hint.keys, "%S+") do
						local picture = pictureOf(key)
						any = any or picture ~= nil
						local side = string.match(key, "^(Left)%u") or string.match(key, "^(Right)%u")
						if side and picture and SIDED[MEANS.Keys[key]] then -- its picture doesn't tell
							table.insert(keys, side)
						end
						table.insert(keys, picture or (if MEANS.Buttons[key] then sayOne(key) else key))
						table.insert(all, if picture then { picture.image, picture.from.X, picture.from.Y } else keys[#keys])
					end
					table.insert(parts, keys)
					table.insert(all, { hint.does or "", hint.faint == true })
				end
				local new = HttpService:JSONEncode(all)
				if new == drawn then
					return found
				end
				drawn, found = new, any
				for _, child in row:GetChildren() do
					if child:IsA("GuiObject") then
						child:Destroy()
					end
				end
				for index, hint in hints do
					local fade = if hint.faint then 0.6 else 0
					local group = Builder.Hint()
					group.LayoutOrder = index
					for order, key in parts[index] do
						local item: any
						if type(key) == "string" then
							item = Builder.Word(key, "Text")
							item.TextTransparency = fade
						else
							item = Builder.Picture()
							Icons.Show(item, key, height, "Text")
							item.ImageTransparency = fade
						end
						item.LayoutOrder = order
						item.Parent = group
					end
					if hint.does then
						local word = Builder.Word(hint.does, "Muted")
						word.TextTransparency = fade
						word.LayoutOrder = 100
						word.Parent = group
					end
					context.skin(group)
					group.Parent = row
				end
				return found
			end
		end,
		Reload = function()
			table.clear(themes)
			context.changed()
		end,
	}
end

return Icons
