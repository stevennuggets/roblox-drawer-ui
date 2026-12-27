--!strict
-- Theme tokens, saved-state types and value checks. Nothing in here touches the UI.
local HttpService = game:GetService("HttpService")

local Shades = require("./Shades")

local Config = { Version = "1.90.0" }

local function palette(hex: { [string]: string }): { [string]: Color3 }
	local colors = {}
	for name, value in hex do
		colors[name] = Color3.fromHex(value)
	end
	return colors
end

-- The accent color is separate, see WindowOptions
Config.Palettes = {
	Midnight = palette({
		Background = "#000000", Card = "#0b0e12", Input = "#0b0e12", Border = "#1e252e", Hover = "#161c24", Track = "#1e252e",
		Text = "#dcdedf", Muted = "#8a93a3", OnAccent = "#ffffff", Dim = "#000000",
	}),
	Dark = palette({
		Background = "#0e141b", Card = "#1a2029", Input = "#1a2029", Border = "#2a3441", Hover = "#232c38", Track = "#2a3441",
		Text = "#dcdedf", Muted = "#8b929a", OnAccent = "#ffffff", Dim = "#000000",
	}),
	Light = palette({
		Background = "#f3f5f7", Card = "#ffffff", Input = "#ffffff", Border = "#cfd5dc", Hover = "#e4e9ef", Track = "#c6ccd6",
		Text = "#15181e", Muted = "#5d6675", OnAccent = "#ffffff", Dim = "#000000",
	}),
} :: { [string]: { [string]: Color3 } }

Config.Theme = {
	Accent = Color3.fromHex("#1a9fff"),
	Levels = {
		Info = Color3.fromHex("#1a9fff"),
		Warn = Color3.fromHex("#f5b942"),
		Error = Color3.fromHex("#ff5c5c"),
		Success = Color3.fromHex("#59bf40"),
	} :: { [string]: Color3 },
	-- dark blue in every theme
	Log = { Background = Color3.fromHex("#0f2138"), Text = Color3.fromHex("#dcdedf"), Time = "#8b929a" },
	DimTransparency = 0.45,
	PadTransparency = 0.7, -- of the accent color over the control a gamepad is on
	DisabledTransparency = 0.4, -- of the card-colored cover over a disabled control

	Font = Enum.Font.BuilderSans,
	FontBold = Enum.Font.BuilderSansBold,
	FontMono = Enum.Font.RobotoMono,
	TextSize = { Body = 16, Title = 18, Small = 13, Icon = 18, Star = 10, Key = 20, Clock = 24 },

	Size = {
		Width = 340,
		Height = 480, -- of a floating window or a top / bottom drawer
		Header = 48,
		StatusHeader = 58, -- with a status line under the title
		RowItem = 110, -- controls side by side wrap below this width
		Tip = 260,
		Dialog = 300,
		TextLine = 18, -- of a text box with several lines
		Hints = 28,
		HintPicture = 18,
		TabPicture = 20,
		NamedPicture = 16, -- of a tab that shows its name
		Search = 50,
		Log = 300,
		Toast = 300,
		ToastMargin = 16,
		Overlay = 200,
		ArrangeBar = 860, -- at most
		Ring = 2,
		TabBar = 52,
		NamedTab = 116, -- a tab's width on a side bar while names are shown
		NameFits = 96, -- a tab on a top or bottom bar shows its name from this width
		Grip = 10,
		GripLine = 2,
		Corner = 14, -- fits beside the hints, inside their margin
		Tab = Vector2.new(40, 38),
		TabMark = 2,
		CloseButton = 28,
		Control = 34,
		Switch = Vector2.new(40, 20),
		Knob = 14,
		SliderHit = 20,
		SliderTrack = 4,
		SliderThumb = Vector2.new(10, 18),
		ValueBox = Vector2.new(76, 24),
		SideSlider = 70, -- on the line with a dropdown's name
		SideValue = 46, -- its number
		RangeBox = 58, -- one of the two of a range slider
		Scrollbar = 4,
		Handle = 32,
		HandleMargin = 12,
		Dot = 12, -- where the laser points at
		Mover = 36, -- the bar below the panel in VR
		MoverLine = Vector2.new(160, 8),
		BoxFrom = 0.88, -- of its size, a floating window opens from there
		FloatTop = 56, -- where a floating window first appears
		ImageTile = 128, -- of a background image that repeats
		Keyboard = Vector2.new(960, 356), -- on the screen: at most as wide
		KeyboardMargin = 16,
		Dashboard = Vector2.new(640, 72),
		App = Vector2.new(84, 56), -- on that bar
		DashboardEnds = 150, -- for the time, and as much on the other side
		KeyText = 44, -- the line with what was typed
		KeyGap = 4,
		Snap = 8, -- an overlay jumps to an edge from this close
		DragStart = 5, -- a press that moves less than this is a click
		PullStart = 24, -- the same for scrolling with VR's laser, as pulling the trigger shakes it
	},
	Space = { Tiny = 4, Small = 8, Page = 10, Row = 14 },
	Radius = 2, -- controls; cards are 1.5 times as round

	BoardOpens = 0.45, -- seconds, in VR
	BoardCloses = 0.25,
	BoardFades = 0.25, -- on a hand or arm, as it is turned to the eyes or away
	Tween = {
		Slide = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		-- A floating window: first the box, then what is in it
		Box = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		Contents = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.2),
		Dark = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), -- around the menu in VR
		Fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Flash = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	},
	SaveDelay = 0.5, -- changes within this many seconds are saved together
	ResultTime = 1.2, -- how long a button shows how it went
	DoubleClick = 0.35,
	PadDelay = 0.4, -- a held direction repeats after this
	PadRepeat = 0.09, -- and then this often
	PadDeadzone = 0.5,
	PadDrift = 0.2, -- a stick that moves an overlay counts from here
	PadScroll = 1200, -- the same for the page, with the right stick
	PadSpeed = 700, -- pixels a second, for an overlay and a stick pushed all the way
	ToastTime = 4,
	ToastMax = 5,
	LogMax = 500, -- lines, in memory only
	TipDelay = 0.4,
	SoundGap = 0.05, -- between two ticks of a slider
	SoundWait = 5, -- a picked sound that hasn't loaded by then counts as broken
	ProbeVolume = 0.02, -- of a sound that is played to measure it
	ProbeTime = 1.5, -- how much of it is measured
	WheelStep = 120, -- pixels per notch when Ctrl + wheel scrolls panes sideways
}

Config.DefaultProfile = "Default" -- always there

-- Smallest and largest drawer, in pixels before scaling
Config.Limits = { Width = NumberRange.new(240, 1600), Height = NumberRange.new(160, 1600) }

export type Point = { x: number, y: number }
export type AppSpot = { x: number, y: number, width: number }
-- As in Games.luau
export type Visited = { universe: number, place: number, name: string }
-- Also what the user changed of its look, by the names in Config.OverlayLook. Colors as hex text.
-- vrX, vrY: where it is in VR, once it was moved there. The board there is smaller than most screens.
export type OverlayState = { show: boolean?, pin: boolean?, x: number?, y: number?, vrX: number?, vrY: number?, [string]: any }
-- What the panel has of its own in VR and on a screen
export type Own = {
	values: { [string]: any }, -- of the Layout, Settings and Sounds tabs, by flag
	full: boolean,
	panes: boolean?, -- side by side: nil until the user picks, which is only in fullscreen
	minimized: boolean, -- this and fade: only while floating
	fade: boolean,
}
-- window, handle: where the user dragged them
export type Saved = Own & {
	vr: Own, -- the rest of that is for a screen
	page: string?,
	open: boolean?,
	window: Point?,
	handle: Point?,
	app: AppSpot?, -- the window with Roblox's main menu
	appStill: boolean, -- no moving world behind it
	appMusic: number, -- how loud that is in it, in percent
	appSounds: number, -- the same for its sounds
	visited: { Visited }, -- the games this ran in, the last one first
	vrSpots: { window: Point?, handle: Point?, app: AppSpot? }, -- the same in VR, once they were dragged there
	overlays: { [string]: OverlayState }, -- by name
	overlayLook: OverlayState, -- of all of them
	vrOverlays: { [string]: string }, -- the VROverlays picked in each game, by its GameId. In others, the last one picked counts.
	-- "id/name": of one overlay, "" if it is like the others. "/name": the last one picked for it
	sections: { [string]: boolean }, -- open or collapsed, by tab name, or "tab/group"
	favorites: { [string]: boolean }, -- by "tab/control" or "tab/group/control"
	worn: { [string]: { number } }, -- in VR, where the user put the panel, and the overlays on a hand or arm. See VR.Context
	profile: string, -- the one in use
	profiles: { [string]: { [string]: any } }, -- the values of the script's own controls, by flag
}

-- Both may yield. If Load errors, the window runs on defaults and never calls Save, so it can't overwrite good data.
export type Store = {
	Load: () -> any, -- a Saved table, or nil the first time
	Save: (saved: Saved) -> (),
}

local FOLDER = "DrawerUI"
Config.SoundFolder = `{FOLDER}/sounds`
Config.ImageFolder = `{FOLDER}/images`
Config.IconFolder = `{FOLDER}/icons`
Config.ScriptFolder = `{FOLDER}/scripts`
Config.ConsoleFolder = `{FOLDER}/xbox`
Config.Source = `https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v{Config.Version}` -- this version's files

-- One by one: not every executor makes the outer ones too
function Config.MakeFolder(path: string)
	for at in string.gmatch(`{path}/`, "()/") do
		local folder = string.sub(path, 1, (at :: any) - 1)
		if not isfolder(folder) then
			makefolder(folder)
		end
	end
end

local function writeJson(path: string, value: any)
	Config.MakeFolder(FOLDER)
	writefile(path, HttpService:JSONEncode(value))
end

local function readJson(path: string): any
	return if isfile(path) then HttpService:JSONDecode(readfile(path)) else nil
end

-- The names of what is in a folder
function Config.NamesIn(folder: string): { string }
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

-- What went wrong. A window puts its log in here too.
function Config.Report(problem: string)
	warn(`DrawerUI: {problem}`)
end

-- For the library's own files. One that was cut off, by a crash while it was written, would fail at every start:
-- it is put aside, and an empty one takes its place.
local function readOwn(path: string): any
	local ok, value = pcall(readJson, path)
	if ok then
		return value
	end
	local aside = string.gsub(path, "%.json$", ".broken.json")
	writefile(aside, readfile(path))
	writefile(path, "null") -- else every start would say this again
	Config.Report(`{path} is damaged. It was copied to {aside}, and a new one was made.`)
	return nil
end

local function fileName(name: string): string
	return (string.gsub(name, '[<>:"/\\|?*%c]', "_")) -- what Windows doesn't allow in one
end
Config.FileName = fileName

-- Where the Profiles tab exports to and imports from
function Config.ExportPath(title: string): string
	return `{FOLDER}/{fileName(title)} settings.json`
end
Config.WriteJson = writeJson
Config.ReadJson = readJson

-- For a script's own data, shared by every script that uses this library
local STORAGE = `{FOLDER}/storage.data.json`
Config.Storage = {
	Get = function(key: string, default: any): any
		local value = (readOwn(STORAGE) or {})[key]
		return if value == nil then default else value
	end,
	Set = function(key: string, value: any)
		local all = readOwn(STORAGE) or {}
		all[key] = value
		writeJson(STORAGE, all)
	end,
	Remove = function(key: string)
		local all = readOwn(STORAGE) or {}
		all[key] = nil
		writeJson(STORAGE, all)
	end,
}

-- Keeps everything as JSON in the executor's workspace folder: DrawerUI/<name>.json
function Config.FileStore(name: string): Store
	assert(readfile and writefile and isfile and isfolder and makefolder, "DrawerUI: this executor has no file functions, use another Store")
	local path = `{FOLDER}/{fileName(name)}.json`
	return {
		Load = function(): any
			return readOwn(path)
		end,
		Save = function(saved: Saved)
			writeJson(path, saved)
		end,
	}
end

-- Keeps everything as JSON in one attribute. Set from a client it survives respawns, not rejoining.
function Config.AttributeStore(instance: Instance, attribute: string): Store
	return {
		Load = function(): any
			local json = instance:GetAttribute(attribute)
			return if type(json) == "string" then HttpService:JSONDecode(json) else nil
		end,
		Save = function(saved: Saved)
			instance:SetAttribute(attribute, HttpService:JSONEncode(saved))
		end,
	}
end

local function cleanPoint(raw: any): Point?
	if type(raw) == "table" and type(raw.x) == "number" and type(raw.y) == "number" then
		return { x = raw.x, y = raw.y }
	end
	return nil
end
local function cleanAppSpot(raw: any): AppSpot?
	local point = cleanPoint(raw)
	return if point and type(raw.width) == "number" then { x = point.x, y = point.y, width = raw.width } else nil
end
local function cleanVisited(raw: any): { Visited }
	local visited: { Visited } = {}
	for _, one in if type(raw) == "table" then raw else {} do
		if type(one) == "table" and type(one.universe) == "number" and type(one.place) == "number" and type(one.name) == "string" then
			table.insert(visited, { universe = one.universe, place = one.place, name = one.name })
		end
	end
	return visited
end

-- Whatever a store returned, in the right shape
function Config.CleanSaved(raw: any): Saved
	local saved: any = if type(raw) == "table" then raw else {}
	local function keepLook(from: { [string]: any }, into: OverlayState)
		for _, key in Config.OverlayLook do
			into[key] = Config.Encode(Config.CleanOverlay(key, from[key]))
		end
	end
	local overlayLook: OverlayState = {}
	if type(saved.overlayLook) == "table" then
		keepLook(saved.overlayLook, overlayLook)
		overlayLook.Lines = nil -- only one overlay has them
	end
	local once = type(saved.vr) ~= "table" -- before 1.80, VR had most of what a screen had
	local overlays: { [string]: OverlayState } = {}
	for name, state in if type(saved.overlays) == "table" then saved.overlays else {} do
		if type(name) == "string" and type(state) == "table" then
			local point, inVR = cleanPoint(state), cleanPoint({ x = state.vrX, y = state.vrY })
			inVR = inVR or (if once then point else nil)
			local kept: OverlayState = {
				show = Config.CleanBoolean(state.show),
				pin = Config.CleanBoolean(state.pin),
				x = if point then point.x else nil,
				y = if point then point.y else nil,
				vrX = if inVR then inVR.x else nil,
				vrY = if inVR then inVR.y else nil,
			}
			keepLook(state, kept)
			overlays[name] = kept
		end
	end
	local function switches(from: any): { [string]: boolean }
		local clean: { [string]: boolean } = {}
		for name, on in if type(from) == "table" then from else {} do
			if type(name) == "string" and type(on) == "boolean" then
				clean[name] = on
			end
		end
		return clean
	end
	local vrOverlays: { [string]: string } = {}
	for id, way in if type(saved.vrOverlays) == "table" then saved.vrOverlays else {} do
		if type(id) == "string" and type(way) == "string" then
			vrOverlays[id] = way
		end
	end
	local worn: { [string]: { number } } = {}
	for way, numbers in if type(saved.worn) == "table" then saved.worn else {} do
		local fits = type(way) == "string" and type(numbers) == "table"
		for index = 1, if fits then 6 else 0 do
			fits = fits and type(numbers[index]) == "number" and math.abs(numbers[index]) <= 10 -- studs or radians
		end
		if fits then
			worn[way] = table.clone(numbers)
		end
	end
	local spots = if type(saved.vrSpots) == "table" then saved.vrSpots else {}
	local profiles: { [string]: { [string]: any } } = {}
	for name, values in if type(saved.profiles) == "table" then saved.profiles else {} do
		if type(name) == "string" and type(values) == "table" then
			profiles[name] = table.clone(values)
		end
	end
	local profile = if type(saved.profile) == "string" then saved.profile else Config.DefaultProfile
	for _, name in { profile, Config.DefaultProfile } do
		profiles[name] = profiles[name] or {}
	end
	local function ownOf(from: any): Own
		return {
			values = if type(from.values) == "table" then table.clone(from.values) else {},
			full = from.full == true,
			panes = Config.CleanBoolean(from.panes),
			minimized = from.minimized == true,
			fade = from.fade == true,
		}
	end
	local screen = ownOf(saved)
	return {
		values = screen.values,
		full = screen.full,
		panes = screen.panes,
		minimized = screen.minimized,
		fade = screen.fade,
		vr = ownOf(if once then saved else saved.vr),
		page = if type(saved.page) == "string" then saved.page else nil,
		open = if type(saved.open) == "boolean" then saved.open else nil,
		window = cleanPoint(saved.window),
		handle = cleanPoint(saved.handle),
		app = cleanAppSpot(saved.app),
		appStill = saved.appStill == true,
		appMusic = Config.CleanNumber(saved.appMusic, 0, 100, 5) or 50,
		appSounds = Config.CleanNumber(saved.appSounds, 0, 100, 5) or 50,
		visited = cleanVisited(saved.visited),
		vrSpots = { app = cleanAppSpot(spots.app), window = cleanPoint(spots.window), handle = cleanPoint(spots.handle) or (if once then cleanPoint(saved.handle) else nil) },
		overlays = overlays,
		overlayLook = overlayLook,
		vrOverlays = vrOverlays,
		worn = worn,
		sections = switches(saved.sections),
		favorites = switches(saved.favorites),
		profile = profile,
		profiles = profiles,
	}
end

-- The width of each of count tabs or panes that fill a space together, but never get smaller than min
function Config.Share(space: number, count: number, gap: number, min: number): number
	return math.max(min, math.floor((space - gap * (count - 1)) / count))
end

-- A deep copy of plain data
function Config.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = Config.Copy(item)
	end
	return copy
end

-- Whether two values hold the same, also inside tables
function Config.Same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, item in a do
		if not Config.Same(item, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Puts what changed between base and mine into theirs, and returns it. Lists are replaced whole.
function Config.Merge(theirs: any, base: any, mine: any): any
	local keys = table.clone(base)
	for key in mine do
		keys[key] = true
	end
	for key in keys do
		local old, new, other = base[key], mine[key], theirs[key]
		local all = type(old) == "table" and type(new) == "table" and type(other) == "table"
		if all and #old == 0 and #new == 0 and #other == 0 then
			Config.Merge(other, old, new)
		elseif not Config.Same(old, new) then
			theirs[key] = Config.Copy(new)
		end
	end
	return theirs
end

-- A script's text, or what its function returns. If that errors, the error: one broken text must not stop the rest.
function Config.TextOf(source: string | () -> string, failed: (problem: any) -> ()): string
	if type(source) == "string" then
		return source
	end
	local ok, result = pcall(source)
	if not ok then
		failed(result)
	end
	return if ok then tostring(result) else `⚠ {result}`
end

-- Each Clean function returns a value the control can hold, or nil if the input doesn't fit it.

function Config.CleanBoolean(value: any): boolean?
	return if type(value) == "boolean" then value else nil
end

Config.Sticks = { { "None", "Neither" }, { "Left", "Left stick" }, { "Right", "Right stick" }, { "Both", "Both sticks" } }
function Config.CleanSticks(value: any): string?
	if type(value) == "boolean" then -- before 1.70 it was both or none
		return if value then "Both" else "None"
	end
	for _, choice in Config.Sticks do
		if choice[1] == value then
			return value
		end
	end
	return nil
end
-- key: a stick, or the press of one
function Config.HasStick(sticks: string, key: Enum.KeyCode): boolean
	local left = key == Enum.KeyCode.Thumbstick1 or key == Enum.KeyCode.ButtonL3
	return sticks == "Both" or sticks == (if left then "Left" else "Right")
end

-- step: 0 for any number in between
function Config.CleanNumber(value: any, min: number, max: number, step: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local clamped = math.clamp(value, min, max)
	if max - clamped < step * 1e-6 then
		return max -- also when the steps from min don't end there
	end
	local snapped = if step == 0 then clamped else min + math.round((clamped - min) / step) * step
	-- %.10g: 0.1 steps would otherwise show as 0.30000000000000004
	return math.clamp(tonumber(string.format("%.10g", snapped)) :: number, min, max)
end

export type Choice = { value: any, text: string }

-- Options are values ("a", 5), or pairs of a value and the text to show ({ "a", "Option A" })
function Config.Choices(options: { any }, placeholder: string?): { Choice }
	local choices: { Choice } = {}
	if placeholder then
		table.insert(choices, { value = "", text = placeholder })
	end
	for _, option in options do
		local pair = if type(option) == "table" then option else { option, option }
		table.insert(choices, { value = pair[1], text = tostring(pair[2]) })
	end
	return choices
end

function Config.CleanChoice(value: any, choices: { Choice }): any
	for _, choice in choices do
		if choice.value == value then
			return value
		end
	end
	return nil
end

function Config.CleanChoices(value: any, choices: { Choice }): { any }?
	if type(value) ~= "table" then
		return nil
	end
	local picked: { any } = {}
	for _, choice in choices do
		if table.find(value, choice.value) then
			table.insert(picked, choice.value)
		end
	end
	return picked
end

function Config.CleanText(value: any, maxLength: number?): string?
	if type(value) ~= "string" or not utf8.len(value) then
		return nil
	end
	local cut = if maxLength then utf8.offset(value, maxLength + 1) else nil
	return if cut then string.sub(value, 1, cut - 1) else value
end

-- A Color3, or the hex text it is saved as
function Config.CleanColor(value: any): Color3?
	if typeof(value) == "Color3" then
		return value
	end
	local hex = if type(value) == "string" then string.match(value, "^%s*#?(%x+)%s*$") else nil
	return if hex and (#hex == 3 or #hex == 6) then Color3.fromHex(hex) else nil
end

-- What can be changed about an overlay's look. Lines: only of the performance overlay.
-- A style is one of Shades.Styles; the color with a 2 is the other end of a gradient.
Config.OverlayLook = {
	"TextSize", "Width", "Height", "Align", "Bold", "Title", "Lines",
	"TextStyle", "TextLetters", "TextColor", "TextColor2",
	"TextOutline", "TextOutlineOpacity", "TextOutlineStyle", "TextOutlineColor", "TextOutlineColor2",
	"Opacity", "BackgroundStyle", "Background", "Background2",
	"Border", "BorderOpacity", "BorderStyle", "BorderColor", "BorderColor2",
}
Config.OverlayNumbers = {
	TextSize = { Min = 8, Max = 40, Increment = 1 },
	Width = { Min = 100, Max = 600, Increment = 5 },
	Height = { Min = 0, Max = 600, Increment = 5 }, -- at least: it always fits its text
	Opacity = { Min = 0, Max = 100, Increment = 5 },
	BorderOpacity = { Min = 0, Max = 100, Increment = 5 },
	TextOutline = { Min = 0, Max = 4, Increment = 0.5 }, -- pixels
	TextOutlineOpacity = { Min = 0, Max = 100, Increment = 5 },
} :: { [string]: { Min: number, Max: number, Increment: number } }
Config.OverlayAligns = { "Left", "Center", "Right" }
Config.OverlayLines = { "FPS", "Frame", "Slowest", "Memory", "Ping" }
function Config.CleanOverlay(key: string, value: any): any
	local number = Config.OverlayNumbers[key]
	if number then
		return Config.CleanNumber(value, number.Min, number.Max, number.Increment)
	elseif string.find(key, "Color") or string.find(key, "^Background2?$") then
		return Config.CleanColor(value)
	elseif string.find(key, "Style$") then
		return if table.find(Shades.Styles, value) then value else nil
	elseif key == "Align" then
		return if table.find(Config.OverlayAligns, value) then value else nil
	elseif key == "Lines" then
		return Config.CleanChoices(value, Config.Choices(Config.OverlayLines))
	end
	return Config.CleanBoolean(value)
end

-- { low, high }, in either order
function Config.CleanRange(value: any, min: number, max: number, step: number): { number }?
	if type(value) ~= "table" or #value ~= 2 then
		return nil
	end
	local a, b = Config.CleanNumber(value[1], min, max, step), Config.CleanNumber(value[2], min, max, step)
	return if a and b then { math.min(a, b), math.max(a, b) } else nil
end

function Config.CleanColors(value: any, max: number): { Color3 }?
	if type(value) ~= "table" then
		return nil
	end
	local colors: { Color3 } = {}
	for _, raw in value do
		local color = Config.CleanColor(raw)
		if color and #colors < max then
			table.insert(colors, color)
		end
	end
	return colors
end

-- Key combinations are text: "None", "T", "RightControl", "Ctrl+Shift+T". The modifiers come first, in this order.
Config.Modifiers = {
	{ name = "Ctrl", keys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl } },
	{ name = "Alt", keys = { Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt } },
	{ name = "Shift", keys = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift } },
}

-- The key at the end of a combination
function Config.KeyOf(combo: string): Enum.KeyCode?
	local last = string.match(combo, "[^+]+$")
	for _, key in Enum.KeyCode:GetEnumItems() do
		if key.Name == last then
			return key
		end
	end
	return nil
end

-- From a combination in any order, or a KeyCode
function Config.CleanKey(value: any): string?
	if typeof(value) == "EnumItem" and value.EnumType == Enum.KeyCode then
		return value.Name
	end
	local key = if type(value) == "string" then Config.KeyOf(value) else nil
	if not key then
		return nil
	end
	local held: { [string]: boolean } = {}
	for part in string.gmatch(value, "([^+]+)%+") do
		held[part] = true
	end
	local combo = ""
	for _, modifier in Config.Modifiers do
		if held[modifier.name] then
			combo ..= `{modifier.name}+`
			held[modifier.name] = nil
		end
	end
	return if next(held) then nil else combo .. key.Name
end

-- A key combination, or a mouse button such as "MouseButton2" or "Ctrl+MouseButton3"
function Config.CleanShortcut(value: any): string?
	local text = if typeof(value) == "EnumItem" then value.Name else value
	if type(text) ~= "string" then
		return nil
	end
	local before, button = string.match(text, "^(.-)(MouseButton[123])$")
	if not before or not button then
		return Config.CleanKey(value)
	end
	local keys = Config.CleanKey(before .. "None") -- checks and orders the modifiers
	return if keys then string.gsub(keys, "None$", "") .. button else nil
end

-- The buttons that can open the panel. Not View (ButtonSelect), which starts Roblox's own navigation, nor Menu.
-- alone: may do it without a second button. The panel itself uses the others.
local PAD_BUTTONS: { { key: Enum.KeyCode, alone: boolean } } = {
	{ key = Enum.KeyCode.ButtonA, alone = false },
	{ key = Enum.KeyCode.ButtonB, alone = false },
	{ key = Enum.KeyCode.ButtonL1, alone = false },
	{ key = Enum.KeyCode.ButtonR1, alone = false },
	{ key = Enum.KeyCode.DPadUp, alone = false },
	{ key = Enum.KeyCode.DPadDown, alone = false },
	{ key = Enum.KeyCode.DPadLeft, alone = false },
	{ key = Enum.KeyCode.DPadRight, alone = false },
	{ key = Enum.KeyCode.ButtonX, alone = true },
	{ key = Enum.KeyCode.ButtonY, alone = true },
	{ key = Enum.KeyCode.ButtonL2, alone = true },
	{ key = Enum.KeyCode.ButtonR2, alone = true },
	{ key = Enum.KeyCode.ButtonL3, alone = true },
	{ key = Enum.KeyCode.ButtonR3, alone = true },
}
Config.PadButtons = {} :: { Enum.KeyCode }
for _, button in PAD_BUTTONS do
	table.insert(Config.PadButtons, button.key)
end

-- The buttons of a combination like "DPadDown+ButtonR3"
function Config.PadButtonsOf(combo: string): { Enum.KeyCode }
	local buttons: { Enum.KeyCode } = {}
	for name in string.gmatch(combo, "[^+]+") do
		for _, button in Config.PadButtons do
			if button.Name == name then
				table.insert(buttons, button)
			end
		end
	end
	return buttons
end

-- lone: also accept one button that the panel uses itself
function Config.CleanPadKey(value: any, lone: boolean?): string?
	local combo = if typeof(value) == "EnumItem" then value.Name else value
	if type(combo) ~= "string" then
		return nil
	elseif combo == "None" then
		return combo
	end
	local names: { string } = {}
	for _, button in Config.PadButtonsOf(combo) do
		if table.find(names, button.Name) then
			return nil
		end
		table.insert(names, button.Name)
	end
	if table.concat(names, "+") ~= combo then
		return nil -- something in it isn't one of the buttons
	end
	if #names == 1 and not lone then
		for _, button in PAD_BUTTONS do
			if button.key.Name == combo and not button.alone then
				return nil
			end
		end
	end
	return if #names > 0 then combo else nil
end

-- A value in the form it is saved in
function Config.Encode(value: any): any -- colors become hex text
	if typeof(value) == "Color3" then
		return `#{(value :: Color3):ToHex()}`
	end
	if type(value) == "table" then
		local list = {}
		for index, item in value do
			list[index] = Config.Encode(item)
		end
		return list
	end
	return value
end

return Config
