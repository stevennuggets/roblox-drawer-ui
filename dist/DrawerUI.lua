-- Generated from src/ by build.mjs, don't edit
local Shades = (function()
-- Gradients and rainbows, for anything that has a color, and outlines around text.
local RunService = game:GetService("RunService")

local Shades = {}

-- Along something and over time. at: 0 to 1, from its start to its end; time: 0 to 1, over and over
type Kind = {
	two: boolean, -- between two colors, else through the rainbow's
	moves: boolean,
	whole: boolean, -- all of it has one color at a time
	place: (at: number, time: number) -> number, -- which color: 0 to 1
}

local function wave(value: number): number -- 0 to 1 and back, without an edge
	return (1 - math.cos(value * math.pi * 2)) / 2
end

local KINDS: { [string]: Kind } = {
	Gradient = { two = true, moves = false, whole = false, place = function(at)
		return at
	end },
	["Moving gradient"] = { two = true, moves = true, whole = false, place = function(at, time)
		return wave(at - time)
	end },
	Shine = { two = true, moves = true, whole = false, place = function(at, time) -- a streak of the second color goes by, twice
		return math.max(0, 1 - math.abs(at + 0.3 - time * 2 % 1 * 1.6) / 0.2)
	end },
	Pulse = { two = true, moves = true, whole = true, place = function(_, time)
		return wave(time)
	end },
	Rainbow = { two = false, moves = true, whole = false, place = function(at, time)
		return at - time
	end },
	["Still rainbow"] = { two = false, moves = false, whole = false, place = function(at)
		return at
	end },
	["Rainbow fade"] = { two = false, moves = true, whole = true, place = function(_, time)
		return time
	end },
}
Shades.Styles = { "Solid", "Gradient", "Moving gradient", "Shine", "Pulse", "Rainbow", "Still rainbow", "Rainbow fade" }

-- The hues a rainbow goes through, from and to, and how strong its colors are. All but a full circle go there and back.
local PALETTES: { [string]: { number } } = {
	Rainbow = { 0, 1, 1 },
	Pastel = { 0, 1, 0.55 },
	Sunset = { 0.75, 1.1, 1 },
	Fire = { 0, 0.14, 1.2 },
	Ocean = { 0.45, 0.66, 1 },
	Candy = { 0.53, 0.92, 0.75 },
}
Shades.Rainbows = { "Rainbow", "Pastel", "Sunset", "Fire", "Ocean", "Candy" }

-- Whether a style goes between two colors that can be picked
function Shades.HasColors(style: string): boolean
	return KINDS[style] ~= nil and KINDS[style].two
end

type Spec = { kind: Kind, role: string, from: Color3, to: Color3 }
-- How something got its colors. "Gradient": a UIGradient, which multiplies the color of what it is on, so that has to
-- be white. "Letters": each letter its own, as rich text. "Follow": all of it goes through the colors, set from here.
type Medium = "Gradient" | "Letters" | "Follow"
type Outline = { size: number, opacity: number, color: Color3, spec: Spec? } -- pixels, percent
type Context = {
	light: () -> boolean, -- the theme
	still: () -> boolean, -- the user asked for no motion
	angle: () -> number,
	speed: () -> number, -- percent
	rainbow: () -> string, -- one of Shades.Rainbows
	shown: () -> boolean, -- the panel
}
type Shades = {
	-- nil for "Solid". role: the name of a theme color, for how bright a rainbow is
	Spec: (style: string, role: string, from: Color3, to: Color3) -> Spec?,
	-- Gives a property its colors, or takes them away. Returns how, and how it was before. nil: a solid color, which is
	-- the caller's to set. shown: whether it can be seen, else the panel's. letters: color each one, if it is text
	Set: (target: Instance, property: string, spec: Spec?, letters: boolean, shown: (() -> boolean)?) -> (Medium?, Medium?),
	-- Around text. No size: none
	Outline: (target: Instance, outline: Outline, shown: (() -> boolean)?) -> (),
	Destroy: () -> (),
}

local STEP = 1 / 30 -- seconds between two changes. Letters change every second time.
local TURN = 5 -- seconds for all colors at normal speed
local MAX_LETTERS = 200 -- a longer text has several letters in one color
local WHITE = Color3.new(1, 1, 1)

type Run = { text: string, at: number? } -- at: nil for what has no color, such as a space

-- The parts of a text that get a color, as rich text. Lines count from the same start.
-- ends: the last letter is at 1, else just before it, for colors that start over there
local function split(text: string, ends: boolean): { Run }
	local function escape(part: string): string
		return (string.gsub(part, "[&<>]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }))
	end
	if not utf8.len(text) then
		return { { text = escape(text) } }
	end
	local lines: { { string } } = {}
	local total, longest = 0, 0
	for _, line in string.split(text, "\n") do
		local letters: { string } = {}
		for first, last in utf8.graphemes(line) do
			table.insert(letters, string.sub(line, first, last))
		end
		table.insert(lines, letters)
		total += #letters
		longest = math.max(longest, #letters)
	end
	local each = math.max(1, math.ceil(total / MAX_LETTERS))
	local length = math.max(1, if ends then longest - 1 else longest)
	local runs: { Run } = {}
	for index, letters in lines do
		if index > 1 then
			table.insert(runs, { text = "\n" })
		end
		for first = 1, #letters, each do
			local part = table.concat(letters, "", first, math.min(first + each - 1, #letters))
			table.insert(runs, { text = escape(part), at = if string.find(part, "%S") then (first - 1) / length else nil })
		end
	end
	return runs
end

-- A gradient colors an object's background and its text alike, so one that has both can't have one
local function holdsGradient(object: any, property: string): boolean
	if object:IsA("TextLabel") then
		return property == "TextColor3" and object.BackgroundTransparency == 1
	elseif object:IsA("TextButton") then
		return property == "BackgroundColor3" and object.Text == ""
	end
	return object:IsA("UIStroke") or (object:IsA("Frame") and property == "BackgroundColor3")
end

-- Whether any of it can be on the screen
local function onScreen(instance: Instance): boolean
	local target = (if instance:IsA("GuiObject") then instance else instance.Parent) :: GuiObject -- an outline's box or text
	local object: Instance? = target
	while object and object:IsA("GuiObject") do
		if not object.Visible then
			return false
		end
		object = object.Parent
	end
	if not object or not object:IsA("LayerCollector") then
		return false
	end
	local margin = 100 -- more than Roblox's top bar, by which positions can be off
	local top = target.AbsolutePosition.Y
	return top + target.AbsoluteSize.Y > -margin and top < object.AbsoluteSize.Y + margin
end

function Shades.New(context: Context): Shades
	type Entry = {
		medium: Medium,
		spec: Spec,
		shown: () -> boolean,
		gradient: UIGradient?,
		-- letters
		plain: string,
		written: string?, -- anything else in Text is new
		runs: { Run },
		ends: boolean?, -- what they were split with
		changed: RBXScriptConnection?,
	}
	local entries: { [Instance]: { [string]: Entry } } = {} -- by property
	local frames: RBXScriptConnection? = nil
	local steppedAt = 0
	local lettersNext = false

	local function timeNow(): number
		return if context.still() then 0 else os.clock() * context.speed() / 100 / TURN % 1
	end
	-- Text has to stay readable on the background, and on a rainbow one
	local function toneOf(role: string): (number, number)
		local light = context.light()
		if role == "Background" or role == "Card" then
			return if light then 0.2 else 0.7, if light then 1 else 0.25
		elseif role == "Text" then
			return if light then 1 else 0.55, if light then 0.6 else 1
		end
		return 0.8, 0.9
	end
	local function colorAt(spec: Spec, at: number, time: number): Color3
		local place = spec.kind.place(at, time)
		if spec.kind.two then
			return spec.from:Lerp(spec.to, place)
		end
		local palette = PALETTES[context.rainbow()]
		local from, to = palette[1], palette[2]
		local hue = if to - from == 1 then place else from + (to - from) * wave(place)
		local saturation, value = toneOf(spec.role)
		return Color3.fromHSV(hue % 1, math.min(1, saturation * palette[3]), value)
	end
	local function sequence(spec: Spec, time: number): ColorSequence
		local points: { ColorSequenceKeypoint } = {}
		local last = if spec.kind == KINDS.Gradient then 1 else 18 -- Roblox takes up to 20 points
		for index = 0, last do
			table.insert(points, ColorSequenceKeypoint.new(index / last, colorAt(spec, index / last, time)))
		end
		return ColorSequence.new(points)
	end
	local function follow(target: any, property: string, spec: Spec, time: number)
		local color = colorAt(spec, 0, time)
		if spec.role == "Accent" and not spec.kind.two and target:IsA("TextButton") then
			color = color:Lerp(Color3.new(), 0.15) -- dark enough for the white text on it
		end
		target[property] = color
	end
	local function writeLetters(target: any, entry: Entry, time: number)
		local new, ends = target.Text ~= entry.written, entry.spec.kind == KINDS.Gradient
		if new then
			entry.plain = target.Text
		end
		if new or entry.ends ~= ends then
			entry.runs, entry.ends = split(entry.plain, ends), ends
		end
		local parts: { string } = {}
		for _, run in entry.runs do
			table.insert(
				parts,
				if run.at then `<font color="#{colorAt(entry.spec, run.at, time):ToHex()}">{run.text}</font>` else run.text
			)
		end
		entry.written = table.concat(parts)
		target.Text = entry.written
	end

	local function step()
		if os.clock() - steppedAt < STEP then
			return
		end
		steppedAt = os.clock()
		lettersNext = not lettersNext
		local any = false
		local time, still = timeNow(), context.still()
		local colors: { [Spec]: ColorSequence } = {}
		for target, properties in entries do
			for property, entry in properties do
				local spec = entry.spec
				if not spec.kind.moves then
					continue
				end
				any = true
				local isLetters = entry.medium == "Letters"
				if still or (isLetters and not lettersNext) or not entry.shown() or not onScreen(target) then
					continue
				elseif entry.gradient then
					colors[spec] = colors[spec] or sequence(spec, time)
					entry.gradient.Color = colors[spec]
				elseif entry.medium == "Follow" then
					follow(target, property, spec, time)
				else
					writeLetters(target, entry, time)
				end
			end
		end
		if not any and frames then
			frames:Disconnect()
			frames = nil
		end
	end

	local function mediumFor(target: any, property: string, spec: Spec, letters: boolean, before: Entry?): Medium?
		local isText = property == "TextColor3" and (target:IsA("TextLabel") or target:IsA("TextButton"))
		if spec.kind.whole then
			return "Follow"
		elseif letters and isText and (not target.RichText or (before ~= nil and before.medium == "Letters")) then
			return "Letters"
		elseif holdsGradient(target, property) then
			return "Gradient"
		end
		return if spec.kind.moves then "Follow" else nil
	end
	local function undo(target: any, entry: Entry)
		if entry.gradient then
			entry.gradient:Destroy()
		elseif entry.changed then
			entry.changed:Disconnect()
			target.RichText = false
			if target.Text == entry.written then
				target.Text = entry.plain
			end
		end
	end

	local function set(target: Instance, property: string, spec: Spec?, letters: boolean, shown: (() -> boolean)?): (Medium?, Medium?)
		local properties = entries[target]
		local before = if properties then properties[property] else nil
		local medium = if spec then mediumFor(target, property, spec, letters, before) else nil
		if before and before.medium ~= medium then
			undo(target, before)
			properties[property] = nil
		end
		if not spec or not medium then
			return nil, if before then before.medium else nil
		end
		if not properties then
			target.Destroying:Connect(function()
				entries[target] = nil
			end)
		end
		properties = properties or {}
		entries[target] = properties
		local entry: Entry = properties[property] or { medium = medium, spec = spec, shown = context.shown, plain = "", runs = {} }
		properties[property] = entry
		entry.spec, entry.shown = spec, shown or context.shown
		if medium == "Gradient" then
			local gradient = entry.gradient or Instance.new("UIGradient")
			gradient.Name = "Shade"
			gradient.Color = sequence(spec, timeNow())
			gradient.Rotation = context.angle()
			gradient.Parent = target
			entry.gradient = gradient
		elseif medium == "Follow" then
			follow(target, property, spec, timeNow())
		else
			local text = target :: any
			if not entry.changed then
				text.RichText = true
				entry.changed = text:GetPropertyChangedSignal("Text"):Connect(function()
					if text.Text ~= entry.written then
						writeLetters(target, entry, timeNow())
					end
				end)
			end
			writeLetters(target, entry, timeNow())
		end
		if spec.kind.moves then
			frames = frames or RunService.RenderStepped:Connect(step)
		end
		return medium, if before then before.medium else nil
	end

	return {
		Spec = function(style, role, from, to)
			local kind = KINDS[style]
			return if kind then { kind = kind, role = role, from = from, to = to } else nil
		end,
		Set = set,
		Outline = function(target, outline, shown)
			local stroke = target:FindFirstChild("TextOutline") :: UIStroke?
			if outline.size == 0 then
				if stroke then
					stroke:Destroy()
				end
				return
			end
			local new = stroke or Instance.new("UIStroke")
			new.Name = "TextOutline"
			new.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual -- around the text, not the box
			new.Thickness = outline.size
			new.Transparency = 1 - outline.opacity / 100
			local medium = set(new, "Color", outline.spec, false, shown)
			if medium ~= "Follow" then
				new.Color = if medium == "Gradient" then WHITE else outline.color
			end
			new.Parent = target
		end,
		Destroy = function()
			if frames then
				frames:Disconnect()
				frames = nil
			end
		end,
	}
end

return Shades
end)()

local Config = (function()
-- Theme tokens, saved-state types and value checks. Nothing in here touches the UI.
local HttpService = game:GetService("HttpService")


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

type Point = { x: number, y: number }
type AppSpot = { x: number, y: number, width: number }
-- As in Games.luau
type Visited = { universe: number, place: number, name: string }
-- Also what the user changed of its look, by the names in Config.OverlayLook. Colors as hex text.
-- vrX, vrY: where it is in VR, once it was moved there. The board there is smaller than most screens.
type OverlayState = { show: boolean?, pin: boolean?, x: number?, y: number?, vrX: number?, vrY: number?, [string]: any }
-- What the panel has of its own in VR and on a screen
type Own = {
	values: { [string]: any }, -- of the Layout, Settings and Sounds tabs, by flag
	full: boolean,
	panes: boolean?, -- side by side: nil until the user picks, which is only in fullscreen
	minimized: boolean, -- this and fade: only while floating
	fade: boolean,
}
-- window, handle: where the user dragged them
type Saved = Own & {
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
type Store = {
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

type Choice = { value: any, text: string }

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
end)()

local Dome = (function()
-- The windows in VR are on a dome around the player, turned to its middle. Where one is there is told as angles in radians,
-- from straight ahead: X to the right, Y up. The less it is curved, the farther its middle is behind the player.
local Dome = {}

-- frame: its middle, upright, and turned to what is straight ahead. curve: 1 if the player is in the middle, near 0 if it
-- is almost a flat wall
type Dome = { frame: CFrame, radius: number, curve: number }
-- What a window takes up. at: its middle. The bar that moves it counts too, so down can be more than up
type Area = { at: Vector2, wide: number, up: number, down: number } -- wide: half of it

Dome.Snap = 0.16 -- studs
local GAP = 0.06
local LOW, HIGH = math.rad(-50), math.rad(75) -- further, it would be under the feet or behind the head

-- The same direction, as less than half a turn
function Dome.Turn(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

function Dome.Angles(dome: Dome, position: Vector3): Vector2
	local from = dome.frame:PointToObjectSpace(position)
	return Vector2.new(math.atan2(from.X, -from.Z), math.atan2(from.Y, math.sqrt(from.X ^ 2 + from.Z ^ 2)))
end

function Dome.At(dome: Dome, at: Vector2): CFrame
	return dome.frame * CFrame.Angles(0, -at.X, 0) * CFrame.Angles(at.Y, 0, 0) * CFrame.new(0, 0, -dome.radius)
end

function Dome.Height(dome: Dome, angle: number): number
	return math.clamp(angle, LOW * dome.curve, HIGH * dome.curve)
end

-- As large as that around the player, who is not in its middle
function Dome.Resize(dome: Dome, eyes: Vector3, distance: number)
	local by = distance / (dome.radius * dome.curve)
	dome.frame = dome.frame.Rotation + eyes + (dome.frame.Position - eyes) * by
	dome.radius *= by
end

-- Where a hand points at on it, from the inside
function Dome.Hit(dome: Dome, hand: CFrame): Vector2
	local from, along = hand.Position - dome.frame.Position, hand.LookVector
	local back = from:Dot(along)
	local far = -back + math.sqrt(math.max(0, back ^ 2 - from:Dot(from) + dome.radius ^ 2))
	return Dome.Angles(dome, hand.Position + along * math.max(0, far))
end

-- size: in studs. under: how much more there is below it
function Dome.Area(dome: Dome, at: Vector2, size: Vector2, under: number): Area
	local up = math.atan(size.Y / 2 / dome.radius)
	return {
		at = at,
		wide = math.atan(size.X / 2 / dome.radius) / math.cos(at.Y), -- higher up, there is less dome around
		up = up,
		down = up + math.atan(under / dome.radius),
	}
end

-- The angles for one next to another. side: -1 to its left, 1 to its right
function Dome.Beside(dome: Dome, area: Area, other: Area, side: number): Vector2
	return Vector2.new(other.at.X + side * (other.wide + GAP / dome.radius + area.wide), other.at.Y)
end

-- Lines it up with the nearest of the others: next to it, above it or below it
function Dome.SnapTo(dome: Dome, area: Area, others: { Area }): Vector2
	local at, best, nearest = area.at, area.at, math.huge
	local gap, snap = GAP / dome.radius, Dome.Snap / dome.radius
	local function near(value: number, to: number): number
		return if math.abs(value - to) < snap then to else value
	end
	for _, other in others do
		for _, side in { -1, 1 } do
			local x = Dome.Beside(dome, area, other, side).X
			local off = math.abs(at.X - x)
			if off < snap and off < nearest and at.Y - area.down < other.at.Y + other.up and at.Y + area.up > other.at.Y - other.down then
				best, nearest = Vector2.new(x, near(at.Y, other.at.Y)), off
			end
			local y = if side == 1 then other.at.Y + other.up + gap + area.down else other.at.Y - other.down - gap - area.up
			off = math.abs(at.Y - y)
			if off < snap and off < nearest and math.abs(at.X - other.at.X) < area.wide + other.wide then
				best, nearest = Vector2.new(near(at.X, other.at.X), y), off
			end
		end
	end
	return best
end

return Dome
end)()

local VR = (function()
-- What is different with a VR headset. Roblox shows every menu on one board that floats in front of the player, and its
-- laser works there like a mouse. The controllers send the buttons of a gamepad. The player can fold that board away with
-- everything on it, so the panel and the messages can also be on one of their own. The overlays then have more of them:
-- one for each of VR.Ways that is in use, so that they don't go where the panel goes.
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")


local VR = {}

-- What they are on the controllers. A, B, X and Y have their names on them.
VR.Names = {
	ButtonL1 = "Left grip",
	ButtonR1 = "Right grip",
	ButtonL2 = "Left trigger",
	ButtonR2 = "Right trigger",
	ButtonL3 = "Left stick press",
	ButtonR3 = "Right stick press",
	DPad = "Left stick", -- moves over the controls too
} :: { [string]: string }

function VR.On(): boolean
	return VRService.VREnabled
end

function VR.Name(button: string): string?
	return if VR.On() then VR.Names[button] else nil
end

-- The hand that a grip is of
function VR.HandOf(grip: Enum.KeyCode): Enum.UserCFrame
	return if grip == Enum.KeyCode.ButtonL1 then Enum.UserCFrame.LeftHand else Enum.UserCFrame.RightHand
end

-- The buttons that open the panel. The controllers have no D-pad.
function VR.PadToggle(combo: string): string
	return if VR.On() and string.find(combo, "DPad", 1, true) then "ButtonL3+ButtonR3" else combo
end

type Context = {
	gui: ScreenGui,
	root: Frame, -- what is in it, and goes to the board of its own
	solid: () -> boolean, -- there is something to click on that board
	wide: () -> boolean, -- it is VR.Wide times as large, around the same middle: for a window, which can go past the root
	-- There is something at that point of the board of VR.Keyboard, or of one that hangs on the panel. Else the laser goes on
	on: (way: string, at: Vector3) -> boolean,
	shows: (way: string) -> boolean, -- one that hangs on the panel
	window: (way: string?) -> (Vector2, Vector2), -- where the panel is on its board, and how large, in pixels
	covers: (at: Vector3) -> boolean, -- while it is, whether there is something at that point. Else the laser goes on
	how: () -> string, -- one of VR.Ways: where it is while there is not. That is for the messages.
	size: (key: string) -> number, -- HandSize or ArmSize, in percent of the board in front of the player
	resize: (key: string, percent: number?) -> (), -- nil: as it was at first
	-- On a hand or arm, it only shows while it is mostly parallel to the view. LookAngle: up to how many degrees off that
	-- is. LookDelay: for how many seconds it has to be, first
	look: { LookToShow: boolean, LookAngle: number, LookDelay: number, Dashboard: boolean, DashboardCurve: number },
	still: () -> boolean, -- without animations
	open: () -> boolean, -- the panel is
	-- Where the user put it, by way: position and orientation from the controller. "Panel": where the open panel is, from
	-- a player who looks straight at it. The other ways: from the head. VR.Left and VR.Right: its angles on the dome, see
	-- Dome.luau, from the panel's, as if the curve was 1; nil: right beside it. "Dome": how far away that is.
	-- VR.Bar: from the panel; nil: right below it. "Tilt" and a way: how the user tilted that one with Dashboard,
	-- and with VR.All: all of them as one piece, from the panel.
	-- VR.Keyboard: as the panel. Saved
	worn: { [string]: { number } },
	save: () -> (),
	dragging: () -> boolean,
	drag: (to: Vector3) -> (),
	changed: () -> (),
}
-- The panel opens or closes. at: from 0, closed, to 1
type Motion = {
	seconds: number,
	run: (at: number) -> number?, -- draws it that far, and returns how large the board is then, if it grows too
	middle: () -> Vector2, -- where it grows from, in pixels
	done: () -> (),
}
type Board = {
	Folded: () -> boolean, -- Roblox's is, and all of it is on there
	Show: (object: GuiObject) -> (), -- brings Roblox's back. object: any on it
	Float: (on: boolean) -> (), -- in VR, use a board of its own
	Floats: () -> boolean,
	Animate: (open: boolean, motion: Motion) -> (), -- only with a board of its own
	Front: () -> (), -- puts that one in front of the player
	-- For the overlays that go one of VR.Ways. nil without boards of its own: they are with the panel then
	Layer: (way: string) -> Frame?,
	Arrange: (on: boolean) -> (), -- they are being moved: all of them show, for the laser too
	-- Where the laser, or that hand, points at on that board or the panel's, and how far away that is
	Aim: (way: string?, hand: Enum.UserCFrame?) -> (Vector3?, number),
	Grip: (way: string) -> string?, -- the button of the hand that can grab that board
	Grab: (way: string, on: boolean) -> (),
	Grow: (way: string, by: number) -> (), -- percent. While it is grabbed, one that isn't on a hand or arm comes nearer
	Reset: (way: string) -> (), -- its place, and its size on a hand or arm. VR.Panel: back above the bar
	Again: (way: string) -> (), -- it goes in front of where the player looks now, as the user put it
	-- A hand holds all of it, to move it. Then it stays there. hand: nil for the one with the laser. way: nil for the
	-- panel, or a window beside it, or VR.Keyboard, or VR.All of them. With Dashboard, they move over the dome one by one, and snap to each other
	Hold: (on: boolean, hand: Enum.UserCFrame?, way: string?) -> (),
	Held: () -> boolean,
	-- Until it is nil: tells every frame what each hand points at on the panel's board, while both do
	Stretch: (move: ((left: Vector3, right: Vector3) -> ())?) -> (),
	Push: (stick: Enum.KeyCode, by: Vector3) -> (), -- while it does
	Home: () -> (), -- in front of the player again, and following when they look away
	At: (input: InputObject) -> Vector3, -- where it is, as AbsolutePosition counts
	Pointed: () -> string?, -- the way of the board that At is on. nil: the panel's
	Destroy: () -> (),
}

local AWAY = 0.35 -- studs; a window comes from that much farther away
local LONG_PRESS = 1 -- seconds; that one does something else

-- The board of its own, in studs as the player's own size makes them. Roblox's is 2.66 x 2, at 2.5: this is just in front.
local SIZE = Vector2.new(2.5, 1.875)
local DISTANCE = 2.3
local PIXELS = Vector2.new(1024, 768)
VR.Wide = 2
VR.Keyboard = "Keyboard" -- the way of the board for Keyboard.luau
-- Below the panel and nearer, leaning back to be looked down at
local KEYS_AT = CFrame.new(0, -0.8, -1.7) * CFrame.Angles(math.rad(-25), 0, 0)
-- Those for Dashboard.luau hang on the panel and go where it goes: a window on each side, and a bar below
VR.Left, VR.Right, VR.Bar = "SideLeft", "SideRight", "Bar"
VR.Panel, VR.All = "Panel", "All" -- no boards of these names: for Hold and Reset
local HANGS: { [string]: boolean } = { [VR.Left] = true, [VR.Right] = true, [VR.Bar] = true }
local CLOSEST = 1.2 -- studs from the player to the dome
local STILL = 0.046 -- studs; less was a click
local IN_FRONT = 0.9 -- how far away the keyboard is at most, compared with a window behind it
local IN_FACE = 0.5 -- studs; it doesn't get nearer than that for it
local FLAT = 0.02 -- the least curve: its middle has to be somewhere
local BEHIND = 0.05 -- the overlays are that much farther away than the panel, which has to be in front
local THICK = 0.05
local LOST = 10 -- farther away than this, what stays in the game comes back when the panel opens
local LAG = 1.6 -- how far from the middle of the view it may get before "Away" follows: about 40 degrees
local SETTLE = 0.25 -- seconds to get to the view or the hand
-- On a hand: above the controller, and leaning back. On an arm: on the back of the wrist, readable with the arm held
-- across the chest. A controller points along its -Z, with the thumb on its +Y, so the back of the left hand is its -X.
-- stands: "at" is the middle of its lower edge, so that a larger one doesn't reach down over the hand
type Worn = { hand: Enum.UserCFrame, other: Enum.UserCFrame, grip: string, size: string, stands: boolean, at: CFrame }
local LEFT, RIGHT = Enum.UserCFrame.LeftHand, Enum.UserCFrame.RightHand
local ON_HAND = CFrame.new(0, 0.175, 0.09) * CFrame.Angles(math.rad(-30), 0, 0)
local ON_LEFT_ARM = CFrame.fromMatrix(Vector3.new(-0.2, 0, 0.45), -Vector3.zAxis, -Vector3.yAxis, -Vector3.xAxis)
local ON_RIGHT_ARM = CFrame.fromMatrix(Vector3.new(0.2, 0, 0.45), Vector3.zAxis, -Vector3.yAxis, Vector3.xAxis)
local WORN: { [string]: Worn } = {
	LeftHand = { hand = LEFT, other = RIGHT, grip = "ButtonR1", size = "HandSize", stands = true, at = ON_HAND },
	RightHand = { hand = RIGHT, other = LEFT, grip = "ButtonL1", size = "HandSize", stands = true, at = ON_HAND },
	LeftArm = { hand = LEFT, other = RIGHT, grip = "ButtonR1", size = "ArmSize", stands = false, at = ON_LEFT_ARM },
	RightArm = { hand = RIGHT, other = LEFT, grip = "ButtonL1", size = "ArmSize", stands = false, at = ON_RIGHT_ARM },
}
VR.WornSize = { Min = 20, Max = 200, Increment = 5 } -- percent

-- HandSize or ArmSize, for a way that has one
function VR.SizeOf(way: string): string?
	local worn = WORN[way]
	return if worn then worn.size else nil
end

VR.Curve = { Min = 0, Max = 100, Increment = 5 } -- percent
VR.Dark = { Min = 0, Max = 100, Increment = 5 } -- percent
VR.LookAngle = { Min = 10, Max = 80, Increment = 5 } -- degrees
VR.LookDelay = { Min = 0, Max = 5, Increment = 0.25 } -- seconds
local SLACK = 5 -- degrees more to go away again, or it would flicker at the edge

-- Held by the laser it is as if on a stick: it turns with the hand. The sticks do the rest.
local NEAR, FAR = 0.8, 6 -- studs from the hand
local REACH = 2 -- studs a second
local LEAN = math.rad(70) -- a second
local LEANS = math.rad(60) -- at most, on the dome
local LEVEL = math.rad(10) -- turned to its side less than this, it is upright
local STEEP = 0.25 -- as the cosine: 75 degrees from the player. Its back shows nothing
local MOVED = 0.05 -- studs; less was a click

local function facing(at: CFrame, eyes: Vector3): number
	return (at.Position - eyes).Unit:Dot(at.LookVector)
end
local function numbersOf(at: CFrame): { number }
	return { at.X, at.Y, at.Z, at:ToOrientation() }
end
local function placeOf(numbers: { number }): CFrame
	return CFrame.new(numbers[1], numbers[2], numbers[3]) * CFrame.fromOrientation(numbers[4], numbers[5], numbers[6])
end

-- While there is something to point at, it is always "Away", or where the user put the panel
VR.Ways = {
	{ "View", "Fixed to your view" },
	{ "Smooth", "Glide after your view" },
	{ "Away", "Follow when you look away" },
	{ "Front", "Stay in front, don't follow your head" },
	{ "World", "Stay at one spot in the game" },
	{ "LeftHand", "On your left hand" },
	{ "RightHand", "On your right hand" },
	{ "LeftArm", "On your left arm, like a watch" },
	{ "RightArm", "On your right arm, like a watch" },
}

-- A board in the world, and what is on it
type Layer = {
	way: string?, -- nil: the panel's
	root: Frame,
	surface: SurfaceGui,
	fader: CanvasGroup, -- holds the root only while it fades, because it can blur text on low graphics settings
	dot: Frame, -- Roblox's own doesn't follow the laser there
	part: Part?,
	place: CFrame?, -- of the board, from where the headset's positions count from. It looks away from the player.
	rest: CFrame?, -- where it would be if it wasn't tilted, or for the keyboard, if no window was in its way
	stands: CFrame?, -- the board as it is drawn, from there
	size: number, -- 1: as large as the panel's
	factor: number, -- how many times more there is on it than PIXELS
	following: boolean,
	fixed: number, -- 0 to 1: how far it is on its way to the view or the hand
	spot: CFrame?, -- where it stays in the game
	seen: boolean, -- on a hand or arm: it is parallel to the view
	faced: number, -- for how many seconds it has been
	shown: number, -- 0 to 1: how far it has faded in there
	recall: boolean, -- if it is lost, it comes back
	grabbed: CFrame?, -- where it is, from the hand that holds it
}

function VR.Board(context: Context): Board
	local look = context.look
	local folded = false
	local told = false -- by Roblox. Else the menu button is all there is to go by.
	local pressedAt = 0
	local connections: { RBXScriptConnection } = {}
	local following: RBXScriptConnection? = nil
	local panel: Layer? = nil
	local layers: { [string]: Layer } = {} -- the overlays', by way
	local arranging = false
	local held: CFrame? = nil -- where the panel is, from the hand that holds it
	local heldOn: Layer? = nil -- or that is where the keyboard is
	local heldBy = RIGHT -- that hand
	local heldFrom = CFrame.identity -- where it was when that began
	-- bar: where VR.Bar stays, while only the panel moves
	-- whole: how all of them are tilted as one piece. The rest here is as if they weren't
	-- On the dome instead: hit is where the hand pointed at first, start where the window was. spots: of all of them, by way
	type Slide = { way: string, dome: Dome.Dome, eyes: CFrame, hit: Vector2, start: Vector2, spots: { [string]: Vector2 }, moved: boolean, turned: boolean, bar: CFrame?, whole: CFrame? }
	local slid: Slide? = nil
	local pushes: { [Enum.KeyCode]: Vector3 } = {}
	local stretch: ((left: Vector3, right: Vector3) -> ())? = nil
	local growing: number? = nil -- a size without rounding, while that changes
	local pointed = Vector3.zero
	local pointer: Layer? = nil -- the board that is on
	local motion: Motion? = nil
	local moved, opens = 0, false -- how far that is, and which way
	local step = `{context.gui.Name}/Board`

	local function set(value: boolean)
		if folded ~= value then
			folded = value
			context.changed()
		end
	end
	pcall(function() -- not every executor may
		local signal: RBXScriptSignal = (CoreGui :: any).UserGuiRenderingChanged
		table.insert(connections, signal:Connect(function(_: boolean, board: Instance?)
			told = true
			-- Also gone while Roblox's keyboard is up: the panel is still in use then
			set(board == nil and UserInputService:GetFocusedTextBox() == nil)
		end))
	end)
	table.insert(connections, UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonSelect then
			pressedAt = os.clock()
		elseif input.KeyCode == Enum.KeyCode.ButtonStart and VR.On() and not told then
			set(false) -- opens Roblox's own menu, which is on the board too
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonSelect and VR.On() and not told and os.clock() - pressedAt < LONG_PRESS then
			set(not folded)
		end
	end))

	-- In front of a player who looks at it from there
	local function before(head: CFrame, at: Vector3): CFrame
		local by = at - head.Position
		local _, turn = head:ToOrientation()
		if Vector2.new(by.X, by.Z).Magnitude > 0.1 then -- else it is right above or below
			turn = math.atan2(-by.X, -by.Z)
		end
		return CFrame.new(head.Position) * CFrame.Angles(0, turn, 0)
	end

	local function restOf(layer: Layer): CFrame?
		return layer.rest or layer.place
	end
	local STUD = SIZE.X / PIXELS.X -- of a pixel
	local function keptPanel(): CFrame -- from the player
		local kept: { number }? = context.worn.Panel
		return if kept then placeOf(kept) else CFrame.new(0, 0, -DISTANCE)
	end
	-- The one that the panel is on, turned to its middle
	local function domeOf(place: CFrame): Dome.Dome
		local size: { number }? = context.worn.Dome
		local curve = math.max(FLAT, look.DashboardCurve / 100)
		local radius = math.max(CLOSEST, if size then size[1] else keptPanel().Position.Magnitude) / curve
		return { frame = before(place * CFrame.new(0, 0, radius), place.Position), radius = radius, curve = curve }
	end
	-- The middle of the window from that of its board, and half of its size, in studs
	local function windowOn(factor: number, way: string?): (Vector2, Vector2)
		local from, large = context.window(way)
		return (from + large / 2 - PIXELS * factor / 2) * STUD, large / 2 * STUD
	end
	local function panelArea(dome: Dome.Dome, place: CFrame): Dome.Area
		local at, half = windowOn(if panel then panel.factor else 1)
		local function edge(x: number, y: number): Vector2
			return Dome.Angles(dome, place * Vector3.new(at.X + x * half.X, -at.Y + y * half.Y, 0))
		end
		local left, high, low = edge(-1, 0).X, edge(0, 1).Y, edge(0, -1).Y
		local wide, up = Dome.Turn(edge(1, 0).X - left) / 2, (high - low) / 2
		local size = Config.Theme.Size
		local under = (size.Mover * 2 + Config.Theme.Space.Small * 2 + size.Dashboard.Y) * STUD -- what moves it, and the bar with its own
		return { at = Vector2.new(left + wide, low + up), wide = wide, up = up, down = up + math.atan(under / dome.radius) }
	end
	local function sideArea(dome: Dome.Dome, at: Vector2, way: string): Dome.Area
		local _, half = windowOn(1, way)
		return Dome.Area(dome, at, half * 2, Config.Theme.Size.Mover * STUD)
	end
	-- Right beside the panel, where nobody moved it
	local function besidePanel(way: string, dome: Dome.Dome, place: CFrame): Vector2
		local main = panelArea(dome, place)
		return Dome.Beside(dome, sideArea(dome, main.at, way), main, if way == VR.Left then -1 else 1)
	end
	local function spotOf(way: string, dome: Dome.Dome, place: CFrame): Vector2
		local kept: { number }? = context.worn[way]
		return if kept
			then Dome.Angles(dome, place.Position) + Vector2.new(kept[1], kept[2]) * dome.curve
			else besidePanel(way, dome, place)
	end
	-- Where the bar is, right below the panel: past what moves that
	local function below(place: CFrame): CFrame
		local size = Config.Theme.Size
		local at, half = windowOn(if panel then panel.factor else 1)
		local under = size.Mover + Config.Theme.Space.Small + size.Dashboard.Y / 2
		return place * CFrame.new(at.X, -at.Y - half.Y - under * STUD, 0.05) * CFrame.Angles(math.rad(-15), 0, 0)
	end
	local function hang(way: string, place: CFrame): CFrame
		if way == VR.Bar then
			local kept: { number }? = context.worn[way]
			return if slid and slid.bar then slid.bar elseif kept then place * placeOf(kept) else below(place)
		elseif slid then
			return Dome.At(slid.dome, slid.spots[way])
		end
		local dome = domeOf(place)
		return Dome.At(dome, spotOf(way, dome, place))
	end

	-- What tilts all of them as one piece. place: where the panel would be without
	local function wholeOf(place: CFrame): CFrame?
		local kept: { number }? = context.worn[`Tilt{VR.All}`]
		return if slid then slid.whole elseif kept then place * placeOf(kept) * place:Inverse() else nil
	end
	-- The middle of a window, from that of its board
	local function middleOf(way: string): CFrame
		local at = if way == VR.Panel and panel then windowOn(panel.factor) else Vector2.zero
		return CFrame.new(at.X, -at.Y, 0)
	end
	-- One as the user tilted it, by itself and with the others
	local function tilted(way: string, rest: CFrame, whole: CFrame?): CFrame
		local own: { number }? = if way ~= VR.Bar then context.worn[`Tilt{way}`] else nil
		local around = middleOf(way)
		local at = if own then rest * around * placeOf(own) * around:Inverse() else rest
		return if whole then whole * at else at
	end

	-- Where a line meets a board, and how many times as long as "direction" it is until there
	local function meet(layer: Layer, start: Vector3, direction: Vector3): (Vector3?, number)
		local place = layer.place
		if place then
			local from, along = place:PointToObjectSpace(start), place:VectorToObjectSpace(direction)
			if from.Z > 0 and along.Z < 0 then -- else it points away
				local far = -from.Z / along.Z
				local hit = (from + along * far) / layer.size
				local middle = PIXELS * layer.factor / 2
				return Vector3.new(middle.X + hit.X / SIZE.X * PIXELS.X, middle.Y - hit.Y / SIZE.Y * PIXELS.Y, 0), far
			end
		end
		return nil, math.huge
	end
	-- What the laser points at, and how far away that is. Roblox tells positions on the screen, which there is none of here.
	local function aim(layer: Layer, by: Enum.UserCFrame?): (Vector3?, number)
		local hand = VRService:GetUserCFrame(by or VRService.GuiInputUserCFrame)
		return meet(layer, hand.Position, hand.LookVector)
	end
	-- How much nearer to the eyes the keyboard has to be, to be in front of the windows. As much smaller, it looks as before.
	-- Roblox draws the board last whose middle is the nearest, so that counts too.
	local function nearer(rest: CFrame, eyes: Vector3): number
		local half, best = Config.Theme.Size.Keyboard * STUD / 2, math.huge
		local function against(layer: Layer, covers: (at: Vector3) -> boolean)
			for x = -1, 1 do
				for y = -1, 1 do
					local at, far = meet(layer, eyes, rest * Vector3.new(x * half.X, y * half.Y, 0) - eyes)
					if at and layer.place and covers(at) then
						best = math.min(best, far, (layer.place.Position - eyes).Magnitude / (rest.Position - eyes).Magnitude)
					end
				end
			end
		end
		if panel and context.open() then
			local low, size = context.window()
			against(panel, function(at)
				return at.X >= low.X and at.Y >= low.Y and at.X <= low.X + size.X and at.Y <= low.Y + size.Y
			end)
		end
		for way, layer in layers do
			if HANGS[way] then
				against(layer, function(at)
					return context.on(way, at)
				end)
			end
		end
		return math.clamp(best * IN_FRONT, math.min(1, IN_FACE / (rest.Position - eyes).Magnitude), 1)
	end
	-- On the panel or a window beside it. What is dragged stays on the one it is on.
	local function point(): Vector3
		if panel then
			if not context.dragging() then
				pointer = panel
				for way, layer in layers do
					local at = if HANGS[way] then aim(layer) else nil
					if at and context.on(way, at) then
						pointer = layer
					end
				end
			end
			pointed = aim(pointer or panel) or pointed
		end
		return pointed
	end

	-- nil if it isn't for a hand or arm, or that controller is off
	local function wornOf(way: string): Worn?
		local worn: Worn? = WORN[way]
		return if worn and VRService:GetUserCFrameEnabled(worn.hand) then worn else nil
	end
	-- The hand that can grab the board of a way
	local function grabber(way: string): Enum.UserCFrame
		local worn = wornOf(way)
		return if worn then worn.other else RIGHT
	end
	-- From "at" to the middle of the board
	local function middle(worn: Worn): CFrame
		return CFrame.new(0, if worn.stands then SIZE.Y * context.size(worn.size) / 200 else 0, 0)
	end
	local function letGo()
		growing = nil
		for _, layer in layers do
			if layer.grabbed then
				layer.grabbed = nil
				context.save()
			end
		end
	end
	local function recall()
		for _, layer in layers do
			layer.recall = true
		end
	end

	local function pushed(stick: Enum.KeyCode, passed: number): Vector3
		local push = pushes[stick] or Vector3.zero
		return if push.Magnitude < Config.Theme.PadDrift then Vector3.zero else push * passed
	end
	-- What the sticks do to the window that is held: how far it goes away, and how far it leans back and turns. The right one
	-- does either of the first two, for when the left one is off.
	local function steer(passed: number): (number, number, number)
		local left, right = pushed(Enum.KeyCode.Thumbstick1, passed), pushed(Enum.KeyCode.Thumbstick2, passed)
		local sideways = math.abs(right.X) > math.abs(right.Y)
		return if sideways then 0 else right.Y * REACH, (left.Y + if sideways then right.X else 0) * LEAN, left.X * LEAN
	end
	-- As if nothing was tilted: one that moves by itself stays under the laser
	local function handOn(way: string, whole: CFrame?, hand: CFrame): CFrame
		return if whole and way ~= VR.All then whole:Inverse() * hand else hand
	end
	-- Not so far that a window shows its back or is in the player's face
	local function lean(now: Slide, back: number, turn: number)
		local rest = Dome.At(now.dome, now.spots.Panel)
		local function places(): { [string]: CFrame }
			local all = { [VR.Panel] = tilted(VR.Panel, rest, now.whole), [VR.Bar] = tilted(VR.Bar, hang(VR.Bar, rest), now.whole) }
			for _, way in { VR.Left, VR.Right } do
				if context.shows(way) then
					all[way] = tilted(way, Dome.At(now.dome, now.spots[way]), now.whole)
				end
			end
			return all
		end
		local function further(angle: number, by: number): number
			return math.clamp(angle + by, math.min(-LEANS, angle), math.max(LEANS, angle))
		end
		local name = `Tilt{now.way}`
		local whole, own, was_ = now.whole, context.worn[name], places()
		if now.way == VR.All then
			local from = rest:Inverse() * (whole or CFrame.identity) * rest
			local x, y, z = from:ToOrientation()
			local to = CFrame.fromOrientation(further(x, -back), further(y, turn), z)
			local around = middleOf(VR.Panel).Position
			now.whole = rest * (to + (from * around - to * around)) * rest:Inverse()
		else
			local tilt: { number } = own or { 0, 0, 0, 0, 0, 0 }
			context.worn[name] = { 0, 0, 0, further(tilt[4], -back), further(tilt[5], turn), 0 }
		end
		local eyes = VRService:GetUserCFrame(Enum.UserCFrame.Head).Position
		for way, at in places() do
			local was = was_[way]
			local faces, far = facing(at, eyes), (at.Position - eyes).Magnitude
			if (faces < STEEP and faces < facing(was, eyes)) or (far < NEAR and far < (was.Position - eyes).Magnitude) then
				now.whole, context.worn[name] = whole, own
				return
			end
		end
	end
	-- Goes along with the laser over the dome. The right stick makes that larger or smaller, for all of them.
	local function slide(now: Slide, passed: number)
		local dome, hand = now.dome, VRService:GetUserCFrame(heldBy)
		local hit = Dome.Hit(dome, handOn(now.way, now.whole, hand))
		local by = Vector2.new(Dome.Turn(hit.X - now.hit.X), hit.Y - now.hit.Y)
		local push, back, turn = steer(passed)
		if back ~= 0 or turn ~= 0 then
			now.moved = true
			lean(now, back, turn)
		end
		if not now.moved and by.Magnitude * dome.radius < STILL and push == 0 then
			return
		end
		now.moved = true
		now.turned = now.turned or push ~= 0 or now.way == VR.Panel or now.way == VR.All
		if push ~= 0 then
			local from, radius = Dome.At(dome, now.spots.Panel), dome.radius
			Dome.Resize(dome, now.eyes.Position, math.clamp(dome.radius * dome.curve + push, CLOSEST, FAR))
			if now.whole then
				local eyes = CFrame.new(now.eyes.Position)
				local whole = eyes:Inverse() * now.whole * eyes
				now.whole = eyes * (whole.Rotation + whole.Position * (dome.radius / radius)) * eyes:Inverse()
			end
			now.hit = Dome.Hit(dome, handOn(now.way, now.whole, hand)) - by
			if now.bar then -- that isn't on it, but goes along
				now.bar = Dome.At(dome, now.spots.Panel) * from:ToObjectSpace(now.bar)
			end
		end
		local at = Vector2.new(now.start.X + by.X, Dome.Height(dome, now.start.Y + by.Y))
		if now.way == VR.All then
			local off, from = at - now.spots.Panel, Dome.At(dome, now.spots.Panel)
			for way, spot in now.spots do
				now.spots[way] = spot + off
			end
			if now.whole then
				local goes = Dome.At(dome, now.spots.Panel) * from:Inverse()
				now.whole = goes * now.whole * goes:Inverse()
			end
			return
		end
		local function area(way: string, spot: Vector2): Dome.Area
			return if way == "Panel" then panelArea(dome, Dome.At(dome, spot)) else sideArea(dome, spot, way)
		end
		local others = {}
		for way, spot in now.spots do
			if way ~= now.way and (way == "Panel" or context.shows(way)) then
				table.insert(others, area(way, spot))
			end
		end
		local own = area(now.way, at)
		now.spots[now.way] = at + Dome.SnapTo(dome, own, others) - own.at -- the panel can be off the middle of its board
		if now.bar then
			local under = below(Dome.At(dome, now.spots.Panel)).Position
			if (now.bar.Position - under).Magnitude < Dome.Snap then
				now.spots.Panel += Dome.Angles(dome, now.bar.Position) - Dome.Angles(dome, under)
			end
		end
	end
	-- hand: that holds the window
	local function newSlide(way: string, place: CFrame, hand: CFrame): Slide
		local dome = domeOf(place)
		local spots = { Panel = Dome.Angles(dome, place.Position) }
		for _, side in { VR.Left, VR.Right } do
			spots[side] = spotOf(side, dome, place)
		end
		local bar: Layer?, whole = layers[VR.Bar], wholeOf(place)
		return {
			way = way,
			dome = dome,
			eyes = place * keptPanel():Inverse(),
			hit = Dome.Hit(dome, handOn(way, whole, hand)),
			start = if way == VR.All then spots.Panel else spots[way],
			spots = spots,
			moved = false,
			turned = false,
			bar = if way == VR.Panel and bar then restOf(bar) else nil,
			whole = whole,
		}
	end
	-- Let go: keeps where they are, from the panel
	local function endSlide(now: Slide)
		slid = nil
		local main = panel
		local place = if main then restOf(main) else nil
		if not now.moved or not main or not place then
			return
		end
		if now.turned then
			place = Dome.At(now.dome, now.spots.Panel)
			main.place, main.rest = place, nil
			context.worn.Panel = numbersOf(before(now.eyes, place.Position):ToObjectSpace(place))
			context.worn.Dome = { now.dome.radius * now.dome.curve, 0, 0, 0, 0, 0 }
		end
		context.worn[`Tilt{VR.All}`] = if now.whole then numbersOf(place:Inverse() * now.whole * place) else nil :: any
		if now.bar then
			local off = (below(place).Position - now.bar.Position).Magnitude
			context.worn[VR.Bar] = if off < 0.03 then nil :: any else numbersOf(place:ToObjectSpace(now.bar))
		end
		local dome = domeOf(place)
		for _, way in { VR.Left, VR.Right } do
			if context.shows(way) then
				local off = now.spots[way] - now.spots.Panel
				off = Vector2.new(Dome.Turn(off.X), off.Y)
				local beside = besidePanel(way, dome, place) - Dome.Angles(dome, place.Position)
				local stays = (off - beside).Magnitude * dome.radius < 0.02 -- right beside it, also when the panel is resized
				off /= dome.curve
				context.worn[way] = if stays then nil :: any else { off.X, off.Y, 0, 0, 0, 0 }
			end
		end
		context.save()
	end

	-- Goes along with the laser. passed: seconds
	local function carry(from: CFrame, at: CFrame, head: CFrame, passed: number): CFrame
		local hand = VRService:GetUserCFrame(heldBy)
		local push, back, turn = steer(passed)
		local leaned = from * CFrame.Angles(-back, turn, 0)
		local faces = facing(hand * leaned, head.Position)
		if faces > STEEP or faces > facing(hand * from, head.Position) then
			from = leaned
		end
		local away = from.Position
		local reach = math.clamp(away.Magnitude + push, NEAR, FAR)
		from = from.Rotation + away.Unit * reach
		held = from
		local to = hand * from
		local up, turn, side = to:ToOrientation()
		if math.abs(side) < LEVEL then
			to = CFrame.new(to.Position) * CFrame.fromOrientation(up, turn, 0)
		end
		return at:Lerp(to, 1 - math.exp(-20 * passed)) -- a hand shakes
	end

	-- Where the headset's positions count from, in the game
	local function originOf(camera: Camera): CFrame
		if camera.HeadLocked then
			return camera.CFrame
		end
		local head = VRService:GetUserCFrame(Enum.UserCFrame.Head) -- the game adds its movements itself
		return camera.CFrame * (head.Rotation + head.Position * camera.HeadScale):Inverse()
	end
	-- Roblox finds out what a click hits before the next frame is drawn. A game may have moved its camera until then, for
	-- example to the gun, and the laser with it: then the boards go along, or the click would land next to the dot.
	local function follow()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local origin = originOf(camera)
		local function move(layer: Layer?)
			if layer and layer.part and layer.stands then
				layer.part.CFrame = origin * layer.stands
			end
		end
		move(panel)
		for _, layer in layers do
			move(layer)
		end
	end

	local function draw(layer: Layer, camera: Camera, passed: number)
		local gui = layer.surface
		gui.Parent = context.gui.Parent
		local isPanel = layer == panel
		local real = VRService:GetUserCFrame(Enum.UserCFrame.Head)
		local solid = isPanel and (context.solid() or motion ~= nil) -- it closes where it is
		local how = layer.way or context.how()
		local worn = wornOf(how)
		if solid then
			how, worn = "Away", nil
		elseif WORN[how] and not worn then
			how = "View"
		end
		local head = real
		local isKeyboard, hangs = how == VR.Keyboard, HANGS[how] == true
		if isKeyboard or how == "Away" or how == "Front" or how == "World" then -- upright, whichever way the head is tilted
			local _, turn = head:ToOrientation()
			head = CFrame.new(head.Position) * CFrame.Angles(0, turn, 0)
		end
		local scale = camera.HeadScale
		local origin = originOf(camera)

		local kept: { number }? = context.worn[how]
		if solid then
			kept = if context.open() then context.worn.Panel else nil
		end
		local home = head * (if isKeyboard and not kept then KEYS_AT elseif kept and not worn then placeOf(kept) else CFrame.new(0, 0, -DISTANCE - (if isPanel then 0 else BEHIND)))
		local at = layer.rest or layer.place or home
		if how == "World" and layer.spot then
			local from = origin:ToObjectSpace(layer.spot)
			at = from.Rotation + from.Position / scale
		else
			layer.spot = nil
		end
		if layer.recall then
			layer.recall = false
			if (how == "Front" or how == "World") and (at.Position - home.Position).Magnitude > (if how == "World" then LOST else LAG) then
				at, layer.spot = home, nil
			end
		end

		local grabbed = layer.grabbed
		if isPanel and slid then
			slide(slid, passed)
			at = if slid.turned then Dome.At(slid.dome, slid.spots.Panel) else at
		elseif held and layer == heldOn then
			at = carry(held, at, head, passed)
		elseif hangs and panel and panel.place then
			at = hang(how, restOf(panel) :: CFrame)
		elseif grabbed then
			at = VRService:GetUserCFrame(grabber(how)) * grabbed
			context.worn[how] = numbersOf(if worn
				then VRService:GetUserCFrame(worn.hand):ToObjectSpace(at) * middle(worn):Inverse()
				else head:ToObjectSpace(at))
			layer.fixed, layer.spot = 1, nil
		elseif how == "Smooth" then
			at = at:Lerp(home, 1 - math.exp(-6 * passed))
		elseif (how == "Away" or isKeyboard) and not ((solid or isKeyboard) and kept) and not (isPanel and motion) then
			local off = (at.Position - home.Position).Magnitude
			layer.following = off > LAG or (layer.following and off > 0.05)
			if layer.following and not (isPanel and context.dragging()) then
				at = at:Lerp(home, 1 - math.exp(-8 * passed))
			end
		end
		if how == "View" or worn then
			layer.fixed = math.min(1, layer.fixed + passed / SETTLE)
			if not grabbed then
				local to = home
				if worn then
					to = VRService:GetUserCFrame(worn.hand) * (if kept then placeOf(kept) else worn.at) * middle(worn)
				end
				at = at:Lerp(to, layer.fixed)
			end
		else
			layer.fixed = 0
		end
		if isKeyboard then
			local by, eyes = nearer(at, head.Position), head.Position
			layer.size = if layer.rest then layer.size + (by - layer.size) * (1 - math.exp(-12 * passed)) else by
			layer.rest = at
			at = at.Rotation + eyes + (at.Position - eyes) * layer.size
		else
			layer.size = if worn then 1 + (context.size(worn.size) / 100 - 1) * layer.fixed else 1
			local main = if solid then at elseif hangs and panel then restOf(panel) else nil
			if main and look.Dashboard and (hangs or motion or context.open()) then
				layer.rest = at
				at = tilted(if solid then VR.Panel else how, at, wholeOf(main))
			else
				layer.rest = nil
			end
		end
		layer.place = at
		if worn then
			local off = math.deg(math.acos(math.clamp(at.LookVector:Dot(head.LookVector), -1, 1)))
			layer.seen = off < look.LookAngle + (if layer.seen then SLACK else 0)
			layer.faced = if layer.seen then layer.faced + passed else 0
		end
		local waited = layer.shown > 0 or layer.faced >= look.LookDelay -- turned back while it fades out: no need to wait again
		local shows = not worn or (layer.seen and waited) or not look.LookToShow or (arranging and not isPanel)
		if hangs then
			shows = context.shows(how)
		end
		local by = if (worn or hangs) and not context.still() then math.min(passed, 1 / 30) / Config.Theme.BoardFades else 1
		layer.shown = math.clamp(layer.shown + (if shows then by else -by), 0, 1)
		gui.Enabled = context.gui.Enabled and layer.shown > 0
		layer.fader.GroupTransparency = 1 - layer.shown
		local holder: Instance = if layer.shown > 0 and layer.shown < 1 then layer.fader else gui
		if layer.root.Parent ~= holder then
			layer.root.Parent = holder
		end

		local board = layer.part
		if not board or board.Parent ~= camera then -- the game may replace its camera, or clear it
			if board then
				board:Destroy()
			end
			local new = Instance.new("Part")
			new.Name = gui.Name
			new.Anchored, new.CanCollide, new.CanTouch, new.CastShadow = true, false, false, false
			new.Transparency = 1
			new.Parent = camera
			layer.part, board, gui.Adornee = new, new, new
		end
		assert(board)
		-- The laser goes by what can be found by a ray, and so may the game's weapons
		board.CanQuery = if isPanel then context.solid() and not arranging else arranging or isKeyboard or hangs
		local shown, large = at, layer.size
		if isPanel and motion then
			local part = motion.run(moved)
			if part then
				local from = motion.middle() / PIXELS
				local off = Vector3.new((from.X - 0.5) * SIZE.X, (0.5 - from.Y) * SIZE.Y, 0)
				shown *= CFrame.new(off * (1 - part)) * CFrame.new(0, 0, -AWAY * (1 - part))
				large *= math.max(part, 0.01)
			end
		end
		local factor = if (isPanel or how == VR.Left or how == VR.Right) and context.wide() then VR.Wide else 1
		if layer.factor ~= factor then
			layer.factor = factor
			gui.CanvasSize = PIXELS * factor
		end
		local size = SIZE * scale * large * factor
		board.Size = Vector3.new(size.X, size.Y, THICK)
		local now = origin * (shown.Rotation + shown.Position * scale)
		if how == "World" then
			layer.spot = now
		end
		board.CFrame = now * CFrame.new(0, 0, -THICK / 2) * CFrame.Angles(0, math.pi, 0)
		layer.stands = origin:ToObjectSpace(board.CFrame)
	end
	-- Roblox measures its laser at another time of the frame, when the camera can be somewhere else. Then it goes through
	-- the board, and its dot hangs somewhere behind, and shows through it. far: where the board is, in studs
	local hiddenDot: SurfaceGui? = nil
	local function stopLaser(far: number?)
		local hide = far ~= nil
		pcall(function() -- not every executor may
			local laser = if far then CoreGui:FindFirstChild("LaserPointerParabola") :: any else nil
			if laser and laser.Range > far then
				laser.Range = far
			end
		end)
		pcall(function()
			local camera = workspace.CurrentCamera
			local parts = if camera and hide then camera:FindFirstChild("VRCoreEffectParts") else nil
			local cursor = if parts then parts:FindFirstChild("Cursor") else nil
			local gui = if cursor then cursor:FindFirstChildOfClass("SurfaceGui") else nil
			if gui and gui.Enabled then
				gui.Enabled = false
				hiddenDot = gui
			elseif not hide and hiddenDot then
				hiddenDot.Enabled = true
				hiddenDot = nil
			end
		end)
	end

	local function endMotion()
		local ended = motion
		if ended then
			motion = nil
			ended.run(if opens then 1 else 0)
			ended.done()
		end
	end

	local function update(passed: number)
		local camera, main = workspace.CurrentCamera, panel
		if not camera or not main then
			return
		end
		if motion then
			-- Not by the clock: opening it can take longer than a frame, and that would skip most of it
			local by = math.min(passed, 1 / 30) / motion.seconds
			moved = math.clamp(moved + (if opens then by else -by), 0, 1)
			if moved == (if opens then 1 else 0) then
				endMotion()
			end
		end
		draw(main, camera, passed)
		for _, layer in layers do
			draw(layer, camera, passed)
		end
		-- The dot is on what the laser stops at. On all of them, if several are there: one could cover the other's.
		local hits: { [Layer]: number }, nearest = {}, math.huge
		-- The keyboard has it for itself, whatever is before or behind it
		local typing = layers[VR.Keyboard]
		local key = if typing and not context.dragging() then aim(typing) else nil
		local first = if key and context.on(VR.Keyboard, key) then typing else nil
		local function touch(layer: Layer)
			local at, far = aim(layer)
			local part, size = layer.part, PIXELS * layer.factor
			local past = layer == main and layer.factor > 1 and not (at and context.covers(at)) and not context.dragging()
			if part and (past or (first and layer ~= first) or (layer.way and (layer.way == VR.Keyboard or HANGS[layer.way]) and not (at and context.on(layer.way, at)))) then
				part.CanQuery = false -- next to a window, the keyboard or the bar it isn't in the way of the game
			end
			local stops = part ~= nil and part.CanQuery and layer.surface.Enabled
			if stops and at and at.X >= 0 and at.X <= size.X and at.Y >= 0 and at.Y <= size.Y then
				hits[layer], nearest = far, math.min(nearest, far)
				layer.dot.Position = UDim2.fromOffset(at.X, at.Y)
			end
			layer.dot.Visible = false
		end
		touch(main)
		for _, layer in layers do
			touch(layer)
		end
		for layer, far in hits do
			layer.dot.Visible = far < nearest + BEHIND
		end
		stopLaser(if nearest < math.huge then nearest * camera.HeadScale else nil)
		if stretch then
			local left, right = aim(main, LEFT), aim(main, RIGHT)
			if left and right then
				stretch(left, right)
			end
		end
		local before = pointed
		if point() ~= before and context.dragging() then -- always, so that a drag starts on the board it is on
			context.drag(pointed)
		end
	end

	local function newLayer(root: Frame, way: string?): Layer
		local new = Instance.new("SurfaceGui")
		new.Name = `{context.gui.Name}_VR{if way then `_{way}` else ""}`
		new.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		new.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		new.CanvasSize = PIXELS
		new.AlwaysOnTop = true
		new.ClipsDescendants = true -- the drawer slides in from its edge, not from next to it
		new.ToolPunchThroughDistance = 1000 -- a click on it doesn't also use the tool in the player's hand
		new.Parent = context.gui.Parent
		root.Parent = new
		local fader = Instance.new("CanvasGroup")
		fader.Name = "BoardFader"
		fader.Size = UDim2.fromScale(1, 1)
		fader.BackgroundTransparency = 1
		fader.Parent = new
		local dot, round, edge = Instance.new("Frame"), Instance.new("UICorner"), Instance.new("UIStroke")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = UDim2.fromOffset(Config.Theme.Size.Dot, Config.Theme.Size.Dot)
		dot.BackgroundColor3 = Color3.fromRGB(0, 220, 90)
		dot.BorderSizePixel = 0
		dot.ZIndex = 100
		dot.Visible = false
		round.CornerRadius = UDim.new(1, 0)
		edge.Thickness, edge.Color = 1.5, Color3.new() -- seen on any color
		round.Parent, edge.Parent, dot.Parent = dot, dot, new
		return {
			way = way,
			root = root,
			surface = new,
			fader = fader,
			dot = dot,
			part = nil,
			place = nil,
			rest = nil,
			size = 1,
			factor = 1,
			following = false,
			fixed = 0,
			spot = nil,
			seen = false,
			faced = 0,
			shown = 0,
			recall = false,
			grabbed = nil,
		}
	end
	local function remove(layer: Layer)
		layer.surface:Destroy()
		if layer.part then
			layer.part:Destroy()
		end
	end

	local function float(on: boolean)
		on = on and VR.On()
		if on == (panel ~= nil) then
			return
		end
		if on then
			local root, middle = context.root, Vector2.new(0.5, 0.5)
			root.Size, root.Position, root.AnchorPoint = UDim2.fromOffset(PIXELS.X, PIXELS.Y), UDim2.fromScale(0.5, 0.5), middle
			panel = newLayer(root, nil)
			-- After everything that moves the camera, or it would shake, and after Roblox's laser: it was done at 5000
			RunService:BindToRenderStep(step, 5000, update)
			following = RunService.Heartbeat:Connect(follow)
		else
			RunService:UnbindFromRenderStep(step)
			if following then
				following:Disconnect()
			end
			stopLaser(nil)
			endMotion()
			local root = context.root
			root.Size, root.Position, root.AnchorPoint = UDim2.fromScale(1, 1), UDim2.new(), Vector2.zero
			root.Parent = context.gui
			for way, layer in layers do
				for _, child in layer.root:GetChildren() do
					child.Parent = context.root -- until the overlays are laid out again
				end
				remove(layer)
				layers[way] = nil
			end
			if panel then
				remove(panel)
				panel, pointer = nil, nil
			end
		end
		context.changed()
	end

	return {
		Folded = function()
			return folded and VR.On() and not panel
		end,
		Show = function(object)
			if not VR.On() or panel then
				return
			end
			-- Roblox's own script (VR/UserGui) unfolds it once something is selected
			local service = GuiService :: any
			local ok = pcall(function() -- not every executor may
				service.SelectedCoreObject = object
				task.delay(0.1, function()
					if service.SelectedCoreObject == object then
						service.SelectedCoreObject = nil
					end
				end)
			end)
			if ok and not told then
				set(false)
			end
		end,
		Float = float,
		Floats = function()
			return panel ~= nil
		end,
		Animate = function(open, new)
			if not motion then
				moved = if open then 0 else 1 -- else it turns around where it is
			end
			motion, opens = new, open
			new.run(moved)
		end,
		Front = function()
			if panel then
				panel.place, panel.rest = nil, nil
			end
			recall()
		end,
		Layer = function(way)
			if not panel then
				return nil
			end
			local layer = layers[way]
			if not layer then
				local root = Instance.new("Frame")
				root.Name = "Root"
				root.Size = UDim2.fromScale(1, 1)
				root.BackgroundTransparency = 1
				layer = newLayer(root, way)
				layers[way] = layer
			end
			return layer.root
		end,
		Arrange = function(on)
			arranging = on
			letGo()
			recall()
		end,
		Aim = function(way, hand)
			local layer = if way then layers[way] else panel
			if layer then
				return aim(layer, hand)
			end
			return nil, math.huge
		end,
		Grip = function(way)
			if not panel or not VRService:GetUserCFrameEnabled(grabber(way)) then
				return nil
			end
			local worn = wornOf(way)
			return if worn then worn.grip else "ButtonR1"
		end,
		Grab = function(way, on)
			letGo()
			local layer, hand = layers[way], grabber(way)
			local at = if layer then layer.place else nil
			if on and at and VRService:GetUserCFrameEnabled(hand) then
				layer.grabbed = VRService:GetUserCFrame(hand):ToObjectSpace(at)
			end
		end,
		Grow = function(way, by)
			local worn, layer = wornOf(way), layers[way]
			local grabbed = if layer then layer.grabbed else nil
			if worn then
				local limit = VR.WornSize
				local new = math.clamp((growing or context.size(worn.size)) + by, limit.Min, limit.Max)
				growing = new
				context.resize(worn.size, new)
			elseif grabbed then
				local reach = math.clamp(grabbed.Position.Magnitude * (1 - by / 100), NEAR, FAR)
				layer.grabbed = grabbed.Rotation + grabbed.Position.Unit * reach
			end
		end,
		Reset = function(way)
			local bar: Layer? = layers[VR.Bar]
			context.worn[`Tilt{way}`] = nil
			if way == VR.Panel then
				local place = if panel then restOf(panel) else nil
				local under = if bar then restOf(bar) else nil
				if place and under and context.worn[VR.Bar] then
					local back = newSlide(way, place, CFrame.identity)
					back.spots.Panel += Dome.Angles(back.dome, under.Position) - Dome.Angles(back.dome, below(place).Position)
					back.moved, back.turned = true, true
					endSlide(back)
					context.worn[VR.Bar] = nil
				end
				context.save()
				return
			end
			local worn, layer = wornOf(way), layers[way]
			letGo()
			context.worn[way] = nil
			if worn then
				context.resize(worn.size, nil)
			elseif layer then
				layer.place, layer.spot, layer.rest = nil, nil, nil
			end
			context.save()
		end,
		Again = function(way)
			local layer = layers[way]
			if layer then
				layer.place, layer.rest = nil, nil
			end
		end,
		Hold = function(on, hand, way)
			if slid then
				endSlide(slid)
			end
			local typing = way == VR.Keyboard
			local layer = if not on then heldOn elseif typing then layers[VR.Keyboard] else panel
			local at = if layer then layer.rest or layer.place else nil
			if on and at and context.look.Dashboard and not typing then
				table.clear(pushes)
				heldBy = hand or VRService.GuiInputUserCFrame
				slid = newSlide(way or VR.Panel, at, VRService:GetUserCFrame(heldBy))
			elseif on and at then
				table.clear(pushes)
				heldBy = hand or VRService.GuiInputUserCFrame
				held, heldFrom, heldOn = VRService:GetUserCFrame(heldBy):ToObjectSpace(at), at, layer
			elseif held then
				held, heldOn = nil, nil
				if at and ((at.Position - heldFrom.Position).Magnitude > MOVED or at.LookVector:Dot(heldFrom.LookVector) < 0.999) then
					local name = if layer == panel then "Panel" else VR.Keyboard
					if layer == panel then
						context.worn.Dome = nil
					end
					context.worn[name] = numbersOf(before(VRService:GetUserCFrame(Enum.UserCFrame.Head), at.Position):ToObjectSpace(at))
					context.save()
				elseif layer and layer.rest then
					layer.rest = heldFrom
				elseif layer then
					layer.place = heldFrom
				end
			end
		end,
		Held = function()
			return held ~= nil or slid ~= nil
		end,
		Stretch = function(move)
			stretch = move
		end,
		Push = function(stick, by)
			pushes[stick] = by
		end,
		Home = function()
			context.worn.Panel, context.worn.Dome, context.worn[`Tilt{VR.All}`] = nil, nil, nil
			held, slid = nil, nil
			if panel then
				panel.place, panel.rest = nil, nil
			end
			context.save()
		end,
		At = function(input)
			return if panel then point() else input.Position
		end,
		Pointed = function()
			point()
			return if pointer then pointer.way else nil
		end,
		Destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			float(false)
		end,
	}
end

return VR
end)()

local Sounds = (function()
-- The sound effects, and which sound each one is: one from the list below, a Roblox sound ID, or a file of the user's.
local HttpService = game:GetService("HttpService")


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
type Settings = { [string]: any }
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

-- A pack is a folder in the sounds folder. Its pack.json has a sound for each effect: { "Click": "pop.mp3", "Open": 123456789 }
-- Or with a volume in percent: "Click": { "Sound": "pop.mp3", "Volume": 80 }. What isn't in it is silent. Without one, files named after the effects count: Click.mp3
function Sounds.Packs(): { string }
	local packs: { string } = {}
	for _, name in if Sounds.Folder then Config.NamesIn(Sounds.Folder) else {} do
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
	for _, name in if Sounds.Folder and pack ~= "" then Config.NamesIn(`{Sounds.Folder}/{pack}`) else {} do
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
	for _, name in if Sounds.Folder then Config.NamesIn(Sounds.Folder) else {} do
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

type Sounds = {
	Play: (effect: string, always: boolean?) -> (), -- always: for trying it out, just this one and never held back
	DefaultName: (effect: string) -> string, -- what plays while nothing is picked for it
	PackVolume: (effect: string) -> number, -- in percent
	SavePack: () -> (), -- writes what plays now, and how loud, to the pack's pack.json. Errors if it can't.
	LoadPack: () -> string?, -- the one in the settings. Returns what is wrong with it.
	-- failed: runs if the sound hasn't loaded after a while. sound: one that isn't picked
	Preview: (effect: string, failed: () -> (), sound: string?) -> (),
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
		for _, name in Config.NamesIn(`{Sounds.Folder}/{folder}`) do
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
	local function start(effect: string, other: string?)
		local id = if settings.Sounds then other or idOf(effect) else ""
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
		Preview = function(effect, failed, sound)
			local function id(): string
				return if sound then assetOf(sound) or assetOf(defaultOf(effect)) or "" else idOf(effect)
			end
			queue(function()
				start(effect, id())
			end)
			watch(effect, id, failed)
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
end)()

local Images = (function()
-- The picture behind the controls: one from Roblox by its ID, or a file of the user's.

local Images = {}

-- nil without the functions that files need
Images.Folder = if listfiles and getcustomasset and isfolder and makefolder then Config.ImageFolder else nil :: string?
Images.Fits = { "Fill", "Fit", "Stretch", "Tile" }

function Images.IsFile(name: string): boolean
	local ending = string.match(string.lower(name), "%.(%w+)$")
	return ending == "png" or ending == "jpg" or ending == "jpeg"
end

-- "" for none, a file's name, or the ID in a link. nil if it is none of these. The file may be gone.
function Images.Clean(value: any): string?
	local text = tostring(value)
	if text == "" or (Images.IsFile(text) and not string.find(text, "://", 1, true)) then
		return text
	end
	return string.match(text, "%d%d%d%d%d+")
end

function Images.Files(): { string }
	local files: { string } = {}
	for _, name in if Images.Folder then Config.NamesIn(Images.Folder) else {} do
		if Images.IsFile(name) then
			table.insert(files, name)
		end
	end
	return files
end

-- What to show for a clean value, the best one first. None if it is a file that isn't there.
function Images.Contents(value: string, folder: string?): { string }
	if Images.IsFile(value) then
		local ok, asset = pcall(function()
			return getcustomasset(`{folder or Config.ImageFolder}/{value}`)
		end)
		return if ok and asset then { asset } else {}
	end
	-- The number in a link is often that of a decal, which only the thumbnail works with. It is smaller.
	return { `rbxassetid://{value}`, `rbxthumb://type=Asset&id={value}&w=420&h=420` }
end

return Images
end)()

local Games = (function()
-- Roblox's lists of games and the player's friends, for Console.luau, and joining them.
-- All of it but Join waits for an answer, and errors with a text for the user.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local TeleportService = game:GetService("TeleportService")

local Games = {}

-- universe: what Roblox counts as the game. place: the one that is joined.
type Game = { universe: number, place: number, name: string, playing: number?, liked: number? } -- liked: percent
type Row = { name: string, games: { Game } }
type Details = {
	game: Game,
	about: string,
	by: string,
	visits: number,
	favorites: number,
	most: number, -- players on a server
	pictures: { string },
	up: number, -- votes
	down: number,
	created: string, -- days
	updated: string,
}
type Badge = { id: number, name: string, owned: boolean }
-- place, server: where they play, if they let others follow
-- user: the name that can't be changed as often
type Friend = { id: number, name: string, user: string, status: string, online: boolean, place: number?, server: string? }

Games.Failed = "Could not connect to ROBLOX. Please try again later."
local KEPT = 300 -- seconds, for the lists

local function get(url: string): any
	local ok, answer = pcall(function()
		return HttpService:JSONDecode((game :: any):HttpGet(url))
	end)
	if not ok or type(answer) ~= "table" then
		error(Games.Failed, 0)
	end
	return answer
end

local function likedOf(up: any, down: any): number?
	if type(up) ~= "number" or type(down) ~= "number" or up + down == 0 then
		return nil
	end
	return math.floor(up / (up + down) * 100 + 0.5)
end
local function gamesIn(list: any): { Game }
	local games: { Game } = {}
	for _, raw in if type(list) == "table" then list else {} do
		if type(raw) == "table" and type(raw.universeId) == "number" and type(raw.rootPlaceId) == "number" then
			table.insert(games, {
				universe = raw.universeId,
				place = raw.rootPlaceId,
				name = tostring(raw.name),
				playing = tonumber(raw.playerCount),
				liked = likedOf(raw.totalUpVotes, raw.totalDownVotes),
			})
		end
	end
	return games
end

local rows: { Row }, readAt = {}, -math.huge
function Games.Rows(): { Row }
	if os.clock() - readAt > KEPT then
		local new: { Row } = {}
		local answer = get("https://apis.roblox.com/explore-api/v1/get-sorts?sessionId=1&device=computer&country=all")
		for _, sort in if type(answer.sorts) == "table" then answer.sorts else {} do
			local games = gamesIn(sort.games)
			if #games > 0 then
				table.insert(new, { name = tostring(sort.sortDisplayName), games = games })
			end
		end
		rows, readAt = new, os.clock()
	end
	return rows
end

function Games.Search(text: string): { Game }
	local found: { Game } = {}
	local answer = get(`https://apis.roblox.com/search-api/omni-search?searchQuery={HttpService:UrlEncode(text)}&sessionId=1&pageType=all`)
	for _, group in if type(answer.searchResults) == "table" then answer.searchResults else {} do
		if group.contentGroupType == "Game" then
			local games = gamesIn(group.contents)
			table.move(games, 1, #games, #found + 1, found)
		end
	end
	return found
end

-- Only what others may see of them, too
function Games.Favorites(): { Game }
	local found: { Game } = {}
	local answer = get(`https://games.roblox.com/v2/users/{(Players.LocalPlayer :: Player).UserId}/favorite/games?limit=50`)
	for _, raw in if type(answer.data) == "table" then answer.data else {} do
		local place = if type(raw.rootPlace) == "table" then raw.rootPlace.id else nil
		if type(raw.id) == "number" and type(place) == "number" then
			table.insert(found, { universe = raw.id, place = place, name = tostring(raw.name) })
		end
	end
	return found
end

function Games.UniverseOf(place: number): number
	local universe = get(`https://apis.roblox.com/universes/v1/places/{place}/universe`).universeId
	if type(universe) ~= "number" then
		error(Games.Failed, 0)
	end
	return universe
end

-- "2022-03-08T08:32:52.703Z": "3/8/2022"
local function dayOf(raw: any): string
	local year, month, day = string.match(tostring(raw), "^(%d+)-(%d+)-(%d+)")
	return if year then `{tonumber(month)}/{tonumber(day)}/{year}` else "?"
end

function Games.Details(universe: number): Details
	local answer = get(`https://games.roblox.com/v1/games?universeIds={universe}`)
	local raw = if type(answer.data) == "table" then answer.data[1] else nil
	if type(raw) ~= "table" or type(raw.rootPlaceId) ~= "number" then
		error(Games.Failed, 0)
	end
	-- The rest is only decoration: without it, the page still works
	local liked: number? = nil
	local up, down = 0, 0
	pcall(function()
		local votes = get(`https://games.roblox.com/v1/games/votes?universeIds={universe}`).data[1]
		liked = likedOf(votes.upVotes, votes.downVotes)
		up, down = tonumber(votes.upVotes) or 0, tonumber(votes.downVotes) or 0
	end)
	local pictures = {}
	pcall(function()
		for _, picture in get(`https://games.roblox.com/v2/games/{universe}/media`).data do
			if type(picture.imageId) == "number" then
				table.insert(pictures, `rbxassetid://{picture.imageId}`)
			end
		end
	end)
	return {
		game = { universe = universe, place = raw.rootPlaceId, name = tostring(raw.name), playing = tonumber(raw.playing), liked = liked },
		about = if type(raw.description) == "string" then raw.description else "",
		by = if type(raw.creator) == "table" then tostring(raw.creator.name) else "",
		visits = tonumber(raw.visits) or 0,
		favorites = tonumber(raw.favoritedCount) or 0,
		most = tonumber(raw.maxPlayers) or 0,
		pictures = pictures,
		up = up,
		down = down,
		created = dayOf(raw.created),
		updated = dayOf(raw.updated),
	}
end

-- The first four of a game, and how many of its first ten there are
function Games.Badges(universe: number): ({ Badge }, number)
	local badges: { Badge } = {}
	local list = get(`https://badges.roblox.com/v1/universes/{universe}/badges?limit=10&sortOrder=Asc`).data
	local ids = {}
	for index = 1, math.min(4, #list) do
		local raw = list[index]
		table.insert(badges, { id = raw.id, name = tostring(raw.displayName or raw.name), owned = false })
		table.insert(ids, raw.id)
	end
	if #ids > 0 then
		pcall(function() -- without an answer, none looks owned
			local me = (Players.LocalPlayer :: Player).UserId
			for _, got in get(`https://badges.roblox.com/v1/users/{me}/badges/awarded-dates?badgeIds={table.concat(ids, ",")}`).data do
				for _, badge in badges do
					badge.owned = badge.owned or badge.id == got.badgeId
				end
			end
		end)
	end
	return badges, #list
end

-- All of them: first those who play something, then the others who are online. online: only these
function Games.Friends(online: boolean?): { Friend }
	local me = Players.LocalPlayer :: Player
	local ok, list = pcall(function()
		return me:GetFriendsOnlineAsync(200)
	end)
	if not ok then
		error(Games.Failed, 0)
	end
	local friends: { Friend } = {}
	local known: { [number]: boolean } = {}
	for _, raw: any in list do
		local place = tonumber(raw.PlaceId)
		known[raw.VisitorId] = true
		table.insert(friends, {
			id = raw.VisitorId,
			name = if raw.DisplayName and raw.DisplayName ~= "" then raw.DisplayName else tostring(raw.UserName),
			user = tostring(raw.UserName),
			status = if raw.LastLocation and raw.LastLocation ~= "" then raw.LastLocation else "Online",
			online = true,
			place = place,
			server = if place and type(raw.GameId) == "string" then raw.GameId else nil,
		})
	end
	pcall(function() -- without an answer, those who are online are better than nothing
		if online then
			return
		end
		local pages = Players:GetFriendsAsync(me.UserId)
		while true do
			for _, raw: any in pages:GetCurrentPage() do
				if not known[raw.Id] then
					known[raw.Id] = true
					local name = if raw.DisplayName and raw.DisplayName ~= "" then raw.DisplayName else tostring(raw.Username)
					table.insert(friends, { id = raw.Id, name = name, user = tostring(raw.Username), status = "Offline", online = false })
				end
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	table.sort(friends, function(a, b)
		if (a.place ~= nil) ~= (b.place ~= nil) then
			return a.place ~= nil
		elseif a.online ~= b.online then
			return a.online
		end
		return string.lower(a.name) < string.lower(b.name)
	end)
	return friends
end

-- Roblox asks for a like or a dislike of the game this runs in. There is no way to rate another one.
-- Returns whether the player did it
function Games.Rate(): boolean
	local result = (SocialService :: any):PromptRateExperienceAsync().Name
	if result == "NotAllowed" or result == "Failed" then
		error("Roblox doesn't let you rate this game now", 0)
	end
	return result == "Completed"
end

-- size: 150, 256 or 512
function Games.Icon(universe: number, size: number): string
	return `rbxthumb://type=GameIcon&id={universe}&w={size}&h={size}`
end
function Games.Face(user: number): string
	return `rbxthumb://type=AvatarHeadShot&id={user}&w=150&h=150`
end

-- 1234567: "1,234,567"
function Games.Long(number: number): string
	local text, changed = string.format("%d", number), 1
	while changed > 0 do
		text, changed = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return text
end
-- 1234567: "1.2M"
function Games.Short(number: number): string
	for _, step in { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } :: { { any } } do
		if number >= step[1] then
			local text = string.format("%.1f", math.floor(number / step[1] * 10) / 10)
			return string.gsub(text, "%.0$", "") .. step[2]
		end
	end
	return tostring(number)
end

-- Leaves this game for another. failed: it stays here, and why
function Games.Join(place: number, server: string?, failed: (why: string) -> ())
	local me = Players.LocalPlayer :: Player
	local connection: RBXScriptConnection
	connection = TeleportService.TeleportInitFailed:Connect(function(player, _, message)
		if player == me then
			connection:Disconnect()
			failed(message)
		end
	end)
	local ok, problem = pcall(function()
		if server then
			TeleportService:TeleportToPlaceInstance(place, server, me)
		else
			TeleportService:Teleport(place, me)
		end
	end)
	if not ok then
		connection:Disconnect()
		failed(tostring(problem))
	end
end

return Games
end)()

local Avatar = (function()
-- What the player's avatar wears, for the editor in Console.luau. Nothing is saved before Roblox has asked the player.
local AvatarEditorService = game:GetService("AvatarEditorService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Avatar = {}

type Item = { id: number, name: string, kind: string } -- kind: of Enum.AvatarAssetType
-- kinds: what is in the inventory. special: something else to pick from
-- look: how high the camera looks, and from how far
type Look = { high: number, far: number }
type Page = { name: string, kinds: { string }?, special: string?, look: Look? }
type Category = { name: string, icon: string, pages: { Page } }

-- In a HumanoidDescription, by kind. The other kinds are accessories.
local PROPERTIES: { [string]: string } = {
	Shirt = "Shirt", Pants = "Pants", TShirt = "GraphicTShirt", Face = "Face", Head = "Head", DynamicHead = "Head",
	Torso = "Torso", LeftArm = "LeftArm", RightArm = "RightArm", LeftLeg = "LeftLeg", RightLeg = "RightLeg",
	IdleAnimation = "IdleAnimation", WalkAnimation = "WalkAnimation", RunAnimation = "RunAnimation", JumpAnimation = "JumpAnimation",
	FallAnimation = "FallAnimation", ClimbAnimation = "ClimbAnimation", SwimAnimation = "SwimAnimation",
}
-- Clothes that fit any body
local LAYERED = {
	"TShirtAccessory", "ShirtAccessory", "SweaterAccessory", "JacketAccessory", "PantsAccessory", "ShortsAccessory",
	"DressSkirtAccessory", "LeftShoeAccessory", "RightShoeAccessory",
}
local HATS = 3 -- at most

local HAIR, FACE, NECK, CHEST = { high = 4.5, far = 7.5 }, { high = 4.5, far = 4.5 }, { high = 3.9, far = 6.5 }, { high = 3.2, far = 7.5 }
local HIP, LEGS = { high = 2.2, far = 6.5 }, { high = 1.6, far = 7.5 }
local LOOKS: { [string]: Look } = {
	Hats = HAIR, Hair = HAIR, Face = FACE, Faces = FACE, Heads = FACE, Neck = NECK, Shoulder = NECK, Waist = HIP,
	Front = CHEST, Back = CHEST, Shirts = CHEST, Jackets = CHEST, ["T-Shirts"] = CHEST, Torsos = CHEST, ["Left Arms"] = CHEST, ["Right Arms"] = CHEST,
	Pants = LEGS, Shoes = LEGS, ["Left Legs"] = LEGS, ["Right Legs"] = LEGS,
}
local function page(name: string, ...: string): Page
	return { name = name, kinds = { ... }, look = LOOKS[name] }
end
Avatar.Categories = {
	{ name = "Recent", icon = "recent", pages = {
		page("Recent", "Hat", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShoulderAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
			"Shirt", "Pants", "TShirt", "Face", "DynamicHead", table.unpack(LAYERED)),
	} },
	{ name = "Clothing", icon = "clothing", pages = {
		page("Hats", "Hat"),
		page("Hair", "HairAccessory"),
		page("Face", "FaceAccessory"),
		page("Neck", "NeckAccessory"),
		page("Shoulder", "ShoulderAccessory"),
		page("Front", "FrontAccessory"),
		page("Back", "BackAccessory"),
		page("Waist", "WaistAccessory"),
		page("Shirts", "Shirt", "TShirtAccessory", "ShirtAccessory"),
		page("Jackets", "JacketAccessory", "SweaterAccessory"),
		page("T-Shirts", "TShirt"),
		page("Pants", "Pants", "PantsAccessory", "ShortsAccessory", "DressSkirtAccessory"),
		page("Shoes", "LeftShoeAccessory", "RightShoeAccessory"),
	} },
	{ name = "Body", icon = "body", pages = {
		{ name = "Skin Tone", special = "Skin" },
		{ name = "Scale", special = "Scale" },
		page("Faces", "Face"),
		page("Heads", "Head", "DynamicHead"),
		page("Torsos", "Torso"),
		page("Left Arms", "LeftArm"),
		page("Right Arms", "RightArm"),
		page("Left Legs", "LeftLeg"),
		page("Right Legs", "RightLeg"),
	} },
	{ name = "Animation", icon = "animation", pages = {
		page("Idle", "IdleAnimation"),
		page("Walk", "WalkAnimation"),
		page("Run", "RunAnimation"),
		page("Jump", "JumpAnimation"),
		page("Fall", "FallAnimation"),
		page("Climb", "ClimbAnimation"),
		page("Swim", "SwimAnimation"),
	} },
	{ name = "Outfits", icon = "costume", pages = { { name = "Outfits", special = "Outfits" } } },
} :: { Category }

Avatar.Scales = { -- key: in Roblox's rules. The limits are for when those can't be read
	{ name = "Height", key = "Height", property = "HeightScale", min = 0.9, max = 1.05 },
	{ name = "Width", key = "Width", property = "WidthScale", min = 0.7, max = 1 },
	{ name = "Head", key = "Head", property = "HeadScale", min = 0.95, max = 1 },
	{ name = "Proportions", key = "Proportion", property = "ProportionScale", min = 0, max = 1 },
	{ name = "Body Type", key = "BodyType", property = "BodyTypeScale", min = 0, max = 1 },
}

function Avatar.Wears(description: HumanoidDescription, item: Item): boolean
	local property = PROPERTIES[item.kind]
	if property then
		return (description :: any)[property] == item.id
	end
	for _, accessory: any in description:GetAccessories(true) do
		if accessory.AssetId == item.id then
			return true
		end
	end
	return false
end

-- Puts it on, instead of what doesn't go with it, or takes it off
function Avatar.Toggle(description: HumanoidDescription, item: Item)
	local worn = Avatar.Wears(description, item)
	local property = PROPERTIES[item.kind]
	if property then
		(description :: any)[property] = if worn then 0 else item.id
		return
	end
	local kind = AvatarEditorService:GetAccessoryType((Enum.AvatarAssetType :: any)[item.kind])
	local list: { any } = {}
	local same, top = 0, 0
	for _, accessory: any in description:GetAccessories(true) do
		if accessory.AssetId ~= item.id then
			table.insert(list, accessory)
			same += if accessory.AccessoryType == kind then 1 else 0
			top = math.max(top, accessory.Order or 0)
		end
	end
	if not worn then
		local most = if item.kind == "Hat" then HATS else 1
		for index = 1, #list do
			if same >= most and list[index].AccessoryType == kind then -- the one it has the longest
				table.remove(list, index)
				break
			end
		end
		local layered = table.find(LAYERED, item.kind) ~= nil
		table.insert(list, { AssetId = item.id, AccessoryType = kind, IsLayered = layered, Order = if layered then top + 1 else nil })
	end
	description:SetAccessories(list, true)
end

function Avatar.Skin(description: HumanoidDescription, color: Color3)
	for _, part in { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" } do
		(description :: any)[`{part}Color`] = color
	end
end
function Avatar.Scale(description: HumanoidDescription, property: string, value: number)
	(description :: any)[property] = value
	if property == "WidthScale" then
		description.DepthScale = 1 - (1 - value) / 2 -- as Roblox's own editor does
	end
end

-- --- these wait for an answer ---
function Avatar.Load(): HumanoidDescription
	return Players:GetHumanoidDescriptionFromUserIdAsync((Players.LocalPlayer :: Player).UserId)
end

-- R6 or R15. It is saved with the rest, so a wrong one would change the avatar: this errors instead of guessing
function Avatar.Rig(): Enum.HumanoidRigType
	local user = (Players.LocalPlayer :: Player).UserId
	local answer = HttpService:JSONDecode((game :: any):HttpGet(`https://avatar.roblox.com/v1/users/{user}/avatar`))
	return if answer.playerAvatarType == "R6" then Enum.HumanoidRigType.R6
		elseif answer.playerAvatarType == "R15" then Enum.HumanoidRigType.R15
		else error("Roblox didn't say if it is R6 or R15", 0)
end

local rules: any = nil
-- The colors to pick from, and the limits of a scale by its key
function Avatar.Rules(): any
	rules = rules or AvatarEditorService:GetAvatarRulesAsync()
	return rules
end

-- Roblox asks the player first. Returns whether it was done
local function ask(completed: any, prompt: () -> ()): boolean
	local asker = coroutine.running()
	local connection = completed:Once(function(result: Enum.AvatarPromptResult)
		task.spawn(asker, result == Enum.AvatarPromptResult.Success)
	end)
	local ok, problem = pcall(prompt)
	if not ok then
		connection:Disconnect()
		error(problem, 0)
	end
	return coroutine.yield()
end

-- Whether that game is one of the player's favorites. Roblox keeps them with those for avatar items. place: its first one
function Avatar.Favorite(place: number): boolean
	return AvatarEditorService:GetFavoriteAsync(place, Enum.AvatarItemType.Asset)
end
function Avatar.SetFavorite(place: number, on: boolean): boolean
	return ask(AvatarEditorService.PromptSetFavoriteCompleted, function()
		AvatarEditorService:PromptSetFavorite(place, Enum.AvatarItemType.Asset, on)
	end)
end

-- Some executors may read the inventory right away, else the player is asked
local function allowed<T>(read: () -> T): T
	local ok, result = pcall(read)
	if ok then
		return result
	end
	ask(AvatarEditorService.PromptAllowInventoryReadAccessCompleted, function()
		AvatarEditorService:PromptAllowInventoryReadAccess()
	end)
	return read() -- after a no, that errors
end

-- more: reads the next ones, nil if there are none
type List = { items: { Item }, more: (() -> List)? }
local function listOf(pages: any): List
	local items: { Item } = {}
	for _, raw in pages:GetCurrentPage() do
		table.insert(items, { id = raw.AssetId or raw.Id, name = raw.Name, kind = raw.AssetType or "Outfit" })
	end
	return {
		items = items,
		more = if pages.IsFinished then nil else function()
			pages:AdvanceToNextPageAsync()
			return listOf(pages)
		end,
	}
end
function Avatar.Inventory(kinds: { string }): List
	local types = {}
	for _, kind in kinds do
		table.insert(types, (Enum.AvatarAssetType :: any)[kind])
	end
	return allowed(function()
		return listOf(AvatarEditorService:GetInventoryAsync(types))
	end)
end
function Avatar.Outfits(): List
	return allowed(function()
		return listOf(AvatarEditorService:GetOutfitsAsync(Enum.OutfitSource.Created, Enum.OutfitType.Avatar))
	end)
end
-- The same as anybody may see them: Roblox doesn't ask the player
function Avatar.Closet(): { Item }
	local items: { Item } = {}
	local answer = HttpService:JSONDecode((game :: any):HttpGet(`https://avatar.roblox.com/v2/avatar/users/{(Players.LocalPlayer :: Player).UserId}/outfits?page=1&itemsPerPage=50&isEditable=true`))
	for _, raw in answer.data do
		table.insert(items, { id = raw.id, name = tostring(raw.name), kind = "Outfit" })
	end
	return items
end
function Avatar.Outfit(id: number): HumanoidDescription
	return Players:GetHumanoidDescriptionFromOutfitIdAsync(id)
end

function Avatar.Model(description: HumanoidDescription, rig: Enum.HumanoidRigType): Model
	return Players:CreateHumanoidModelFromDescriptionAsync(description, rig)
end

function Avatar.Save(description: HumanoidDescription, rig: Enum.HumanoidRigType): boolean
	return ask(AvatarEditorService.PromptSaveAvatarCompleted, function()
		AvatarEditorService:PromptSaveAvatar(description, rig)
	end)
end
function Avatar.SaveOutfit(description: HumanoidDescription, rig: Enum.HumanoidRigType): boolean
	return ask(AvatarEditorService.PromptCreateOutfitCompleted, function()
		(AvatarEditorService :: any):PromptCreateOutfit(description, rig)
	end)
end

return Avatar
end)()

local Scenery = (function()
-- The moving worlds behind Roblox's old main menu, and the room of its avatar editor, for Console.luau.
-- They belong to Roblox and aren't part of this library: it shows them if they are in Config.ConsoleFolder.
-- What moves in a world, and the camera's ways through it, are attributes in its file.
local RunService = game:GetService("RunService")


local Scenery = {}

local WORLDS = { "City", "Space", "Volcano" }
local STAY = 60 -- seconds in each of them
local FIRST, FADE = 4, 1.7 -- seconds from the night: the first time, and between them
local FAR = 1000 -- studs to the sky
-- Roblox showed the worlds in one blue, and faded to a darker one. Their files are grey
local BLUE, NIGHT = Color3.fromRGB(30, 64, 90), Color3.fromRGB(16, 34, 48)

type World = { Frame: Frame, Destroy: () -> () }

-- What Roblox can load that file by, or nil if it isn't there
function Scenery.File(name: string): string?
	local ok, asset = pcall(function(): string?
		local path = `{Config.ConsoleFolder}/{name}`
		return if isfile(path) then getcustomasset(path) else nil
	end)
	return if ok then asset else nil
end

-- A copy of that scene, or nil. Waits for the file.
function Scenery.Load(name: string): Model?
	local ok, found = pcall(function(): any
		local asset = Scenery.File(`{name}.rbxm`)
		if not asset then
			return nil
		end
		if getobjects then
			return getobjects(asset)[1]
		end
		local place: any = game
		return place:GetObjects(asset)[1]
	end)
	local model: any = found
	return if ok and model and model:IsA("Model") then model else nil
end
function Scenery.Has(name: string): boolean
	local ok, there = pcall(function()
		return getcustomasset ~= nil and isfile(`{Config.ConsoleFolder}/{name}.rbxm`)
	end)
	return ok and there
end

local function view(parent: Instance, ambient: Color3, light: Color3): (ViewportFrame, Camera)
	local frame = Instance.new("ViewportFrame")
	frame.Size, frame.BackgroundTransparency, frame.BorderSizePixel = UDim2.fromScale(1, 1), 1, 0
	frame.Ambient, frame.LightColor, frame.LightDirection = ambient, light, Vector3.new(-0.5, -1, -0.35)
	frame.ImageColor3 = BLUE
	local camera = Instance.new("Camera")
	camera.FieldOfView = 70
	camera.VRTiltAndRollEnabled = true -- else it can't look up or down in VR
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	return frame, camera
end

-- Roblox draws no sky in a ViewportFrame. The pictures fit together in this order: turning right, Ft Lf Bk Rt
local SKY = {
	{ "Ft", -Vector3.zAxis, Vector3.yAxis }, { "Lf", Vector3.xAxis, Vector3.yAxis },
	{ "Bk", Vector3.zAxis, Vector3.yAxis }, { "Rt", -Vector3.xAxis, Vector3.yAxis },
	{ "Up", Vector3.yAxis, Vector3.xAxis }, { "Dn", -Vector3.yAxis, -Vector3.xAxis },
} :: { { any } }
local function sky(model: Model, parent: Instance)
	for _, side in SKY do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Color = true, Color3.new()
		wall.Size = Vector3.new(FAR * 2, FAR * 2, 1)
		wall.CFrame = CFrame.lookAt(side[2] * FAR, Vector3.zero, side[3])
		local picture = Instance.new("Decal")
		picture.Face = Enum.NormalId.Front
		picture.Texture = Scenery.File(`{model:GetAttribute(`Sky{side[1]}`)}.jpg`) or ""
		picture.Parent = wall
		wall.Parent = parent
	end
end

-- Roblox draws no terrain in a ViewportFrame either: it is in files of its own, as meshes
local function terrain(model: Model)
	for _, mesh in model:GetDescendants() do
		local part = mesh.Parent :: Instance
		local shape, ground = part:GetAttribute("Mesh"), part:GetAttribute("Ground")
		if shape and mesh:IsA("SpecialMesh") then
			mesh.MeshId = Scenery.File(`{shape}.mesh`) or ""
			mesh.TextureId = if ground then Scenery.File(`ground-{ground}.png`) or "" else ""
		end
	end
end

-- Everything in it that has a motion: at(seconds) puts it where it is then
local function motions(model: Model): { (at: number) -> () }
	local list: { (at: number) -> () } = {}
	for _, object: any in model:GetDescendants() do
		local half, slide, spin = object:GetAttribute("BlinkHalf"), object:GetAttribute("Slide"), object:GetAttribute("Spin")
		if half then
			local rest, by = object.Transparency, object:GetAttribute("BlinkBy")
			local period, start = object:GetAttribute("BlinkPeriod"), object:GetAttribute("BlinkAt")
			table.insert(list, function(at)
				local part = (at - start) % period / half
				object.Transparency = math.min(1, rest + by * math.max(0, if part < 1 then part else 2 - part))
			end)
		elseif slide then
			-- It is on its way for a part of the time, then waits at the end
			local rest, every = object:GetPivot(), object:GetAttribute("SlideTime")
			local start, long = object:GetAttribute("SlideAt") or 0, object:GetAttribute("SlideFor") or every
			table.insert(list, function(at)
				object:PivotTo(rest + slide * math.min(1, (at - start) % every / long))
			end)
		elseif spin then
			local middle = object:GetAttribute("SpinAt") :: CFrame
			local bob = object:GetAttribute("Bob") or Vector3.zero -- how far up and down, how fast, and from where
			local rest = middle:Inverse() * object:GetPivot()
			table.insert(list, function(at)
				object:PivotTo(middle * CFrame.Angles(spin.X * at, spin.Y * at, spin.Z * at) * CFrame.new(0, bob.X * math.sin(bob.Y * at + bob.Z), 0) * rest)
			end)
		end
	end
	return list
end

type Place = { frame: Frame, look: (at: CFrame) -> (), motions: { (at: number) -> () }, way: { CFrame } }

-- One smooth way past all of them, from the first to the last. part: 0 to 1
local function along(way: { CFrame }, part: number): CFrame
	local points = table.clone(way)
	for last = #points - 1, 1, -1 do
		for index = 1, last do
			points[index] = points[index]:Lerp(points[index + 1], part)
		end
	end
	return points[1]
end

-- shown: it only moves then. still: for those who want no motion
function Scenery.World(shown: () -> boolean, still: () -> boolean): World
	local whole = Instance.new("Frame")
	whole.Name, whole.Size, whole.BackgroundTransparency = "World", UDim2.fromScale(1, 1), 1
	local black = Instance.new("Frame")
	black.Name, black.Size, black.ZIndex = "Black", UDim2.fromScale(1, 1), 2
	black.BackgroundColor3, black.BorderSizePixel = NIGHT, 0
	black.Parent = whole

	local places: { Place } = {}
	local at, now = 0, 1 -- seconds, in all and in which place
	local connection: RBXScriptConnection? = nil
	local gone = false
	local function draw()
		local place = places[now]
		if not place then
			return
		end
		for _, other in places do
			other.frame.Visible = other == place
		end
		local part = at % STAY
		place.look(along(place.way, part / STAY))
		local light = math.min(part / (if at < STAY then FIRST else FADE), (STAY - part) / FADE, 1)
		black.BackgroundTransparency = if still() then 1 else light * light * (3 - 2 * light)
	end
	task.spawn(function()
		for _, name in WORLDS do
			local model = Scenery.Load(name)
			if gone then
				return
			elseif not model then
				continue
			end
			local frame = Instance.new("Frame")
			frame.Name, frame.Size, frame.BackgroundTransparency, frame.Visible = name, UDim2.fromScale(1, 1), 1, false
			local behind, behindCamera = view(frame, Color3.new(1, 1, 1), Color3.new())
			sky(model, behind)
			terrain(model)
			local ambient = model:GetAttribute("Ambient") :: Color3
			local front, camera = view(frame, ambient:Lerp(Color3.new(1, 1, 1), 0.35), Color3.fromRGB(235, 225, 210))
			front.ZIndex = 2
			local way = {}
			while model:GetAttribute(`From{#way / 2 + 1}`) do
				local index = #way / 2 + 1
				table.insert(way, model:GetAttribute(`From{index}`) :: CFrame)
				table.insert(way, model:GetAttribute(`To{index}`) :: CFrame)
			end
			table.insert(places, {
				frame = frame,
				look = function(place)
					camera.CFrame, behindCamera.CFrame = place, place.Rotation
				end,
				motions = motions(model),
				way = way,
			})
			model.Parent = front
			frame.Parent = whole
			draw()
		end
		if #places == 0 then
			whole.Visible = false
			return
		end
		connection = RunService.RenderStepped:Connect(function(seconds)
			if not shown() or not whole.Visible or still() then
				return
			end
			local before = at // STAY
			at += seconds
			if at // STAY ~= before then
				now = now % #places + 1
			end
			for _, move in places[now].motions do
				move(at)
			end
			draw()
		end)
	end)
	return {
		Frame = whole,
		Destroy = function()
			gone = true
			if connection then
				connection:Disconnect()
			end
		end,
	}
end

return Scenery
end)()

local Console = (function()
-- Roblox's main menu as it was on the Xbox One in 2019: home, games, friends and the avatar editor, in a window.
-- Drawn for a screen of 1920 x 1080 and scaled to the window. It has its own colors, whatever the theme.
-- The pictures of that app aren't part of this library. With a copy of them in Config.ConsoleFolder, it uses those.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")


local Console = {}

Console.Size = Vector2.new(1920, 1080)
Console.Tabs = { "Home", "Avatar", "Games", "Friends" }

type Context = {
	press: (button: TextButton, run: () -> (), adjust: ((by: number) -> ())?) -> (), -- with the mouse, the laser or a gamepad
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	isPress: (input: InputObject) -> boolean,
	startDrag: (input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?) -> (),
	at: (input: InputObject) -> Vector3,
	focus: (within: Instance) -> (), -- the gamepad goes on in there
	covered: { [Instance]: GuiObject }, -- it doesn't find what is in there while that is visible
	toast: (message: string, level: string?, seconds: number?) -> (),
	visited: { Games.Game }, -- the last one first
	tween: (object: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween, -- at once for those who want no motion
	still: () -> boolean, -- they do
	shown: () -> boolean, -- the user sees it
	moving: () -> boolean, -- with the world behind it, if that is there
	setMoving: (on: boolean) -> (),
	music: () -> number, -- how loud, in percent
	setMusic: (percent: number) -> (),
	sounds: () -> number,
	setSounds: (percent: number) -> (),
}
type Console = {
	Content: Frame, -- goes into a window
	Fit: (width: number) -> (), -- of that window
	Go: (tab: string) -> (), -- "Editor": that of the avatar
	Step: (by: number) -> (), -- to another tab
	Back: () -> boolean, -- one page. false: it is on the first one
	Focused: (object: GuiObject?) -> (), -- by the gamepad
	Hint: (key: string) -> { does: string, run: () -> () }?, -- what that gamepad button does on this page
	Sound: (effect: string) -> boolean, -- one of EFFECTS. false: its file isn't there
	Turn: (by: number) -> boolean, -- the avatar, in radians. false: there is none here
	Destroy: () -> (),
}
type Hint = { does: string, run: () -> () }
type Screen = {
	frame: Frame,
	hints: { [string]: Hint }, -- by gamepad button
	title: string?,
	over: GuiObject?, -- it lies over the page below: what comes in from its side
	back: (() -> boolean)?, -- it went back inside of it
	left: (() -> ())?, -- it is closed for good
	turn: ((by: number) -> ())?,
}

-- As the app had them, all of it at 1920 x 1080
local WHITE = Color3.new(1, 1, 1)
local NAVY = Color3.fromRGB(8, 28, 43)
local PANEL = Color3.fromRGB(26, 57, 76)
local BLUE = Color3.fromRGB(50, 181, 255) -- what has the focus
local FAINT = Color3.fromRGB(0, 116, 189) -- the tabs that aren't picked
local CARD = Color3.fromRGB(39, 69, 82) -- behind pictures of avatars
local OWNED = Color3.fromRGB(45, 96, 128)
local GRAY = Color3.fromRGB(78, 84, 96) -- buttons, and tiles without a picture
local PLAY, PLAY_HOT = Color3.fromRGB(2, 163, 77), Color3.fromRGB(63, 198, 121)
local GREEN, RED = Color3.fromRGB(2, 183, 87), Color3.fromRGB(216, 104, 104)
local LIGHT = Color3.fromRGB(184, 184, 184)
local LINE = Color3.fromRGB(78, 78, 78)
local DARK = Color3.fromRGB(25, 25, 25)
local THIN, BOLD = Enum.Font.SourceSansLight, Enum.Font.SourceSansBold
local CENTER = Enum.TextXAlignment.Center

-- The app's sounds, by what the panel calls them
local EFFECTS: { [string]: string } = {
	Click = "ButtonPress", Hover = "MoveSelection", Error = "Error", Message = "PopUp", Success = "PurchaseSuccess",
	Page = "ScreenChange", Settings = "SideMenuSlideIn", Open = "OverlayOpen",
}

local LEFT, WIDE = 100, 1720 -- what is on every TV
local TOP = 254 -- where the pages start, below the tabs
local PER_ROW = 24 -- games in a row of the list. More would be slow to draw

local function eased(seconds: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): TweenInfo
	return TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
end
local PAGE = eased(0.5)
local POPUP = eased(0.3)
local FOCUS = eased(0.2)
local SIDE = eased(0.25, nil, Enum.EasingDirection.InOut)
local TOOLS = eased(0.2, nil, Enum.EasingDirection.InOut) -- of the avatar editor
local CAMERA = eased(0.5, nil, Enum.EasingDirection.InOut)

local pictures: { [string]: string } = {}
-- One of the app's own pictures, or nil
local function art(name: string): string?
	if Images.Folder and not pictures[name] then
		local path = `{Config.ConsoleFolder}/{name}.png`
		local ok, asset = pcall(function()
			return if isfile(path) then getcustomasset(path) else ""
		end)
		pictures[name] = if ok then asset else ""
	end
	local found = pictures[name]
	return if found and found ~= "" then found else nil
end

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(class :: any)
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	for name, value in props do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end
local function frame(parent: Instance?, x: number, y: number, wide: number, high: number, props: { [string]: any }?): Frame
	local new = make("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1 })
	for name, value in props or {} do
		new[name] = value
	end
	new.Parent = parent
	return new
end
local function filled(parent: Instance?, x: number, y: number, wide: number, high: number, color: Color3, clear: number?): Frame
	return frame(parent, x, y, wide, high, { BackgroundTransparency = clear or 0, BackgroundColor3 = color })
end
local function round(object: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, object)
end
local function text(parent: Instance?, words: string, size: number, x: number, y: number, wide: number, high: number, props: { [string]: any }?): TextLabel
	local label = make("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1,
		Font = Enum.Font.SourceSans, Text = words, TextSize = size, TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	for name, value in props or {} do
		label[name] = value
	end
	label.Parent = parent
	return label
end
local function image(parent: Instance?, content: string, x: number, y: number, wide: number, high: number, props: { [string]: any }?): ImageLabel
	local label = make("ImageLabel", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1, Image = content })
	for name, value in props or {} do
		label[name] = value
	end
	label.Parent = parent
	return label
end
local function button(parent: Instance?, name: string, x: number, y: number, wide: number, high: number): TextButton
	return make("TextButton", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundColor3 = GRAY,
		AutoButtonColor = false, Text = "", Font = Enum.Font.SourceSans, TextSize = 36, TextColor3 = WHITE,
	}, parent)
end
-- As large as what is put in it: its CanvasSize is set by hand, as Roblox's own way to is off with a UIScale
local function scroller(parent: Instance?, x: number, y: number, wide: number, high: number, across: boolean): ScrollingFrame
	return make("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = if across then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
		ScrollBarThickness = if across then 0 else 8, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.6, Selectable = false,
	}, parent)
end
local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		child:Destroy()
	end
end
local function measure(words: string, size: number, font: Enum.Font?, within: number?): Vector2
	return TextService:GetTextSize(words, size, font or Enum.Font.SourceSans, Vector2.new(within or 1e4, 1e4))
end

function Console.New(context: Context): Console
	local content = frame(nil, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Console", ClipsDescendants = true, BackgroundTransparency = 0, BackgroundColor3 = NAVY })
	local canvas = frame(content, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Canvas" })
	local scale = make("UIScale", {}, canvas)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 130, 150)) }, content)
	local world: Scenery.World? = nil
	local worldHidden = false -- the room of the avatar editor is in front of it
	local function paintWorld()
		if context.moving() and not world and Scenery.Has("City") then
			local new = Scenery.World(context.shown, context.still)
			new.Frame.ZIndex, new.Frame.Parent = 0, canvas
			world = new
		end
		if world then
			world.Frame.Visible = context.moving() and not worldHidden
		end
	end
	-- The old music, while the user sees the menu
	local tune = Scenery.File("music.ogg")
	local listening: RBXScriptConnection? = nil
	local function startMusic(id: string)
		local sound = make("Sound", { Name = "Music", SoundId = id, Looped = true }, content) :: Sound
		local playing = false
		listening = RunService.Heartbeat:Connect(function()
			local percent = context.music()
			sound.Volume = percent / 100
			local wanted = percent > 0 and context.shown()
			if wanted ~= playing then
				playing = wanted
				if wanted then
					sound:Resume()
				else
					sound:Pause()
				end
			end
		end)
	end
	local effects: { [string]: Sound } = {}
	local waiting: Sound? = nil
	local playedAt = -math.huge
	-- One press can mean several things: only the last one is heard, as in Sounds.luau
	local function play(name: string): boolean
		local effect = effects[name]
		if not effect then
			return false
		elseif name == "Hover" and (waiting or os.clock() - playedAt < 0.1) then
			return true -- a new page came under the mouse
		end
		if not waiting then
			task.defer(function()
				local last = waiting :: Sound
				waiting, playedAt = nil, os.clock()
				last.Volume = context.sounds() / 100 * (if last == effects.Hover then 0.35 else 1)
				last:Play()
			end)
		end
		waiting = effect
		return true
	end
	local background = art("background")
	if background then
		image(canvas, background, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Background", ZIndex = -1 })
	end

	-- Every page comes in from the right and fades in. In a CanvasGroup only meanwhile: that can blur text
	local function enter(page: Frame, home: Instance)
		if context.still() then
			return
		end
		local veil = make("CanvasGroup", {
			Name = "Veil", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(258, 0), BackgroundTransparency = 1, GroupTransparency = 1,
		}, home)
		page.Parent = veil
		context.tween(veil, PAGE, { GroupTransparency = 0, Position = UDim2.new() }).Completed:Connect(function()
			if page.Parent == veil then
				page.Parent = home
			end
			veil:Destroy()
		end)
	end
	local function fadeIn(picture: ImageLabel)
		picture.ImageTransparency = 1
		context.tween(picture, PAGE, { ImageTransparency = 0 })
	end

	local screens: { Screen } = {}
	local lights: { [GuiObject]: (on: boolean) -> () } = {}
	local lit: GuiObject? = nil
	local currentTab = ""
	local onTabs = false -- a gamepad is on the tabs: they switch the page, and it stays there
	local body: Frame -- the page below the tabs
	local paintTabs: () -> ()
	local onTabsChanged: (() -> ())? = nil -- for the page
	local go: (tab: string) -> ()
	local openGame: (universe: number, name: string) -> ()
	local openList: (title: string, read: () -> { Games.Game }) -> ()
	local openEditor: () -> ()

	local function arrive(within: Instance)
		if not onTabs then
			context.focus(within)
		end
	end

	-- What can be pressed gets a white frame with a blue glow under the mouse, the laser or the gamepad
	-- hot: draws it in another way, too. pad: it is the gamepad. bare: without the frame
	local function pressable(object: TextButton, radius: number, run: () -> (), hot: ((on: boolean, pad: boolean) -> ())?, adjust: ((by: number) -> ())?, bare: boolean?)
		local light: GuiObject? = nil
		if not bare then
			local glow = art("selector")
			local around = if glow then 7 else 4
			local new: GuiObject = if glow
				then image(object, glow, -around, -around, 0, 0, { ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(31, 31, 63, 63) })
				else frame(object, -around, -around, 0, 0)
			new.Name, new.Visible, new.ZIndex = "Light", false, 5
			new.Size = UDim2.new(1, around * 2, 1, around * 2)
			if not glow then
				round(new, radius + around)
				make("UIStroke", { Color = WHITE, Thickness = 4 }, new)
			end
			light = new
		end
		local function paint(on: boolean, pad: boolean)
			if light then
				light.Visible = on
			end
			if hot then
				hot(on, pad)
			end
		end
		lights[object] = function(on)
			paint(on, true)
		end
		object.Destroying:Connect(function()
			lights[object] = nil
		end)
		context.onHover(object, function(on)
			if on then
				play("Hover")
			end
			paint(on, false)
		end)
		context.press(object, run, adjust)
	end
	-- A button with words, that changes its color. Returns its label, too
	local function action(parent: Instance, words: string, x: number, y: number, wide: number, high: number, color: Color3, hot: Color3, run: () -> ()): (TextButton, TextLabel)
		local new = button(parent, words, x, y, wide, high)
		new.BackgroundColor3 = color
		round(new, 4)
		local label = text(new, words, 36, 0, 0, wide, high, { TextXAlignment = CENTER })
		pressable(new, 4, run, function(on)
			new.BackgroundColor3, label.TextColor3 = if on then hot else color, if on then DARK else WHITE
		end, nil, true)
		return new, label
	end

	-- A bar with a knob, its name and value above it. get: nil if there is none yet. amount: shows the value instead.
	-- Returns what draws it again
	local function slider(parent: Instance, name: string, x: number, y: number, wide: number, low: number, high: number, step: number, get: () -> number?, set: (value: number) -> (), say: (value: number) -> string, amount: TextLabel?): () -> ()
		if not amount then
			text(parent, name, 28, x, y, wide - 200, 30)
		end
		local value_ = amount or text(parent, "", 28, x + wide - 200, y, 200, 30, { Name = "Amount", TextXAlignment = Enum.TextXAlignment.Right })
		local bar = button(parent, name, x, y + 42, wide, 48)
		bar.BackgroundTransparency = 1
		local track = filled(bar, 0, 18, wide, 12, WHITE, 0.5)
		round(track, 6)
		local fill = filled(track, 0, 0, 0, 12, BLUE)
		round(fill, 6)
		local knob = frame(bar, 0, 0, 48, 48, { BackgroundTransparency = 0, BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 0) })
		round(knob, 24)
		local function paint()
			local value = get()
			if value then
				local part = math.clamp((value - low) / (high - low), 0, 1)
				value_.Text = say(value)
				fill.Size, knob.Position = UDim2.new(part, 0, 1, 0), UDim2.fromScale(part, 0)
			end
		end
		local function change(value: number)
			if get() then
				local near = math.floor(value / step + 0.5) * step
				set(math.clamp(math.floor(near * 100 + 0.5) / 100, low, high)) -- 0.7, not 0.7000000000000001
				paint()
			end
		end
		paint()
		pressable(bar, 24, function() end, function(on)
			knob.BackgroundColor3 = if on then BLUE else WHITE
		end, function(by)
			change((get() or low) + by * step)
		end)
		bar.InputBegan:Connect(function(input)
			if context.isPress(input) then
				local function follow(position: Vector3)
					change(low + (high - low) * math.clamp((position.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X), 0, 1))
				end
				follow(context.at(input))
				context.startDrag(input, follow)
			end
		end)
		return paint
	end

	-- Shows something that has to be waited for, or why it isn't there
	local function fetch(parent: GuiObject, read: () -> any, show: (result: any) -> ())
		local size = parent.Size
		local note = text(parent, "Loading…", 36, 0, 0, 0, 0, {
			Name = "Note", Size = UDim2.new(1, 0, 0, math.min(size.Y.Offset, 600)), TextColor3 = LIGHT, TextWrapped = true, TextXAlignment = CENTER,
		})
		local wheel = art("spinner")
		if wheel then
			note.Text = ""
			local round_ = image(note, wheel, 0, 0, 100, 100, { Name = "Wheel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
			context.tween(round_, TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = 360 })
		end
		task.spawn(function()
			local ok, result = pcall(read)
			if note.Parent == nil then
				return -- the user went on meanwhile
			end
			clear(note)
			if ok then
				note:Destroy()
				show(result)
			else
				note.Text = tostring(result)
			end
		end)
	end

	-- --- pages on top of each other ---
	local function back(quick: boolean?): boolean
		local top = screens[#screens]
		if top and top.back and top.back() then
			return true
		elseif #screens < 2 then
			return false
		end
		table.remove(screens)
		if top.left then
			top.left()
		end
		local below, over = screens[#screens].frame, top.over
		context.covered[below] = nil
		if over and not quick then
			play("Message")
			top.frame.Name = "Gone"
			if over.Name == "SideBar" then
				context.tween(over, SIDE, { Position = UDim2.fromOffset(Console.Size.X, 0) })
			else
				over.Visible = false
			end
			context.tween(top.frame, SIDE, { BackgroundTransparency = 1 }).Completed:Connect(function()
				top.frame:Destroy()
			end)
		else
			top.frame:Destroy()
			below.Visible = true
			if not over then
				play("Page")
				if not quick then
					enter(below, canvas)
				end
			end
		end
		context.focus(below)
		return true
	end
	local function push(): Screen
		local new: Screen = {
			frame = frame(canvas, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Screen" }),
			hints = {}, title = nil, over = nil, back = nil, left = nil, turn = nil,
		}
		table.insert(screens, new)
		return new
	end
	-- At the bottom: X on the right, Y on the left. They can be pressed, too
	local function hint(screen: Screen, key: string, does: string, run: () -> ())
		screen.hints[key] = { does = does, run = run }
		local wide = 83 + 8 + measure(does, 42).X + 6
		local new = button(screen.frame, does, if key == "ButtonX" then LEFT + WIDE - wide else LEFT, 957, wide, 83)
		new.BackgroundTransparency, new.ZIndex = 1, 3
		local picture = art(if key == "ButtonX" then "button-x" else "button-y")
		if picture then
			image(new, picture, 0, 0, 83, 83)
		else
			local ring = text(new, string.sub(key, -1), 42, 12, 12, 60, 60, { TextXAlignment = CENTER })
			round(ring, 30)
			make("UIStroke", { Color = WHITE, Thickness = 3 }, ring)
		end
		text(new, does, 42, 91, 0, wide - 91, 83, { TextTruncate = Enum.TextTruncate.None })
		pressable(new, 8, run)
	end
	-- stays: it moves its parts itself
	local function open(title: string, stays: boolean?): Screen
		play("Page")
		local below = screens[#screens]
		below.frame.Visible = false
		local new = push()
		new.title = title
		local from = below.title or currentTab
		local way = button(new.frame, "Back", LEFT, 36, 56 + measure(from, 36).X + 10, 56)
		way.BackgroundTransparency = 1
		local arrow = art("back")
		if arrow then
			image(way, arrow, 0, 4, 48, 48)
		else
			local ring = text(way, "◀", 22, 0, 4, 48, 48, { TextXAlignment = CENTER })
			round(ring, 24)
			make("UIStroke", { Color = WHITE, Thickness = 3 }, ring)
		end
		text(way, from, 36, 56, 0, measure(from, 36).X + 10, 56)
		text(new.frame, title, 60, LEFT + 16, 162, 1500, 64, { Name = "Title", Font = THIN })
		pressable(way, 8, function()
			back()
		end)
		if not stays then
			enter(new.frame, canvas)
		end
		return new
	end
	-- Something over the page, which gets darker. over: what doesn't close it when it is pressed
	local function cover(effect: string, build: (screen: Screen) -> GuiObject)
		local below = screens[#screens].frame
		local new = push()
		play(effect)
		local shade = new.frame
		shade.BackgroundColor3, shade.Active, shade.ZIndex = Color3.new(), true, 10
		context.covered[below] = shade -- a gamepad doesn't find what is below
		local over = build(new)
		new.over = over
		context.tween(shade, SIDE, { BackgroundTransparency = 0.3 })
		shade.InputBegan:Connect(function(input)
			if context.isPress(input) and screens[#screens] == new then
				local at = context.at(input)
				local low, high = over.AbsolutePosition, over.AbsolutePosition + over.AbsoluteSize
				if at.X < low.X or at.X > high.X or at.Y < low.Y or at.Y > high.Y then
					back()
				end
			end
		end)
		context.focus(shade)
	end
	-- The menu that comes in from the right. words: if there is nothing to pick
	local function sideBar(entries: { Hint }, words: string)
		cover("Settings", function(screen)
			local bar = filled(screen.frame, Console.Size.X, 0, 576, Console.Size.Y, PANEL)
			bar.Name = "SideBar"
			for index, entry in entries do
				local new = button(bar, entry.does, 0, 156 + (index - 1) * 75, 576, 75)
				new.BackgroundColor3, new.BackgroundTransparency = BLUE, 1
				local label = text(new, entry.does, 48, 65, 0, 500, 75)
				pressable(new, 0, function()
					back()
					entry.run()
				end, function(on)
					new.BackgroundTransparency, label.TextColor3 = if on then 0 else 1, if on then DARK else WHITE
				end, nil, true)
			end
			if #entries == 0 then
				text(bar, words, 32, 65, 156, 411, 400, { TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top })
			end
			context.tween(bar, SIDE, { Position = UDim2.fromOffset(Console.Size.X - 576, 0) })
			return bar
		end)
	end

	-- --- games ---
	local known: { [number]: Games.Details } = {}
	local function detailsOf(universe: number): Games.Details
		local found = known[universe] or Games.Details(universe)
		known[universe] = found
		return found
	end
	local function join(place: number, server: string?)
		context.toast("Joining…")
		Games.Join(place, server, function(why)
			-- Many games don't let anything send players to someone else's game
			local link = `https://www.roblox.com/games/{place}`
			local copied = setclipboard ~= nil and pcall(setclipboard, link)
			context.toast(`Roblox didn't allow it: {why}\n{if copied then "The link to the game is copied, open it in a browser." else link}`, "Error", 0)
		end)
	end
	-- How many like it: green, then red. Grey without any votes
	local function rating(parent: Instance, x: number, y: number, up: number, down: number)
		local bar = frame(parent, x, y, 203, 16, { Name = "Rating" })
		local shape = art("rating")
		local function paint(within: Instance, color: Color3)
			if shape then
				image(within, shape, 0, 0, 203, 16, { ImageColor3 = color })
			else
				filled(within, 0, 0, 203, 16, color)
			end
		end
		paint(bar, if up + down > 0 then RED else GRAY)
		if up > 0 then
			paint(frame(bar, 0, 0, 0, 0, { Name = "Liked", Size = UDim2.fromScale(up / (up + down), 1), ClipsDescendants = true }), GREEN)
		end
	end
	-- One line: the rating, and who made it
	local function factsOf(parent: Instance, y: number, found: Games.Details)
		local line = frame(parent, 0, y, 900, 30, { Name = "Facts" })
		local function icon(name: string, x: number, size: number)
			local picture = art(name)
			if picture then
				image(line, picture, x, 15 - size / 2, size, size)
			end
		end
		icon("up", 0, 28)
		rating(line, 38, 7, found.up, found.down)
		icon("down", 251, 28)
		icon("dot", 303, 10)
		icon("roblox", 337, 24)
		text(line, found.by, 30, 369, 0, 530, 30)
	end
	local function card(parent: Instance, one: Games.Game, x: number, y: number, size: number, hot: ((on: boolean, pad: boolean) -> ())?): (TextButton, Frame)
		local new = button(parent, one.name, x, y, size, size)
		local inside = frame(new, 0, 0, 0, 0, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true })
		text(inside, one.name, 28, 16, 0, 0, 0, { Size = UDim2.new(1, -32, 1, 0), TextWrapped = true, TextColor3 = LIGHT, TextXAlignment = CENTER })
		fadeIn(image(inside, Games.Icon(one.universe, if size > 256 then 512 else 256), 0, 0, 0, 0, { Name = "Picture", Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop }))
		pressable(new, 0, function()
			openGame(one.universe, one.name)
		end, hot)
		return new, inside
	end
	-- Its name comes up from its lower edge while it has the focus. inside: where the rest of it is
	local function popup(inside: Frame, words: string, size: number): (on: boolean, pad: boolean) -> ()
		local high = math.min(measure(words, 42, THIN, size - 32).Y + 14, size * 0.75)
		local box = filled(inside, 0, 0, size, high, Color3.new(), 0.3)
		box.Name, box.Position = "Popup", UDim2.fromScale(0, 1)
		text(box, words, 42, 16, 6, size - 32, high - 12, { Font = THIN, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		return function(on, _)
			context.tween(box, POPUP, { Position = UDim2.new(0, 0, 1, if on then -high else 0) })
		end
	end
	local function tile(parent: Instance, one: Games.Game, x: number, y: number, size: number)
		local rise: (on: boolean, pad: boolean) -> ()
		local _, inside = card(parent, one, x, y, size, function(on, pad)
			rise(on, pad)
		end)
		rise = popup(inside, one.name, size)
	end
	-- One tile that has the focus is larger, and the others give way. For a gamepad, it is also the first one on the left.
	-- stays: it stays the larger one. picked: is told about it. Returns what makes one the larger one
	local function carousel(row: ScrollingFrame, games: { Games.Game }, small: number, big: number, gap: number, stays: boolean, picked: (index: number?, pad: boolean) -> ()): (index: number) -> ()
		local cards: { TextButton } = {}
		local now: number? = nil
		local pitch, extra = small + gap, (big - small) / 2
		local function place(index: number?, info: TweenInfo)
			now = index
			for at, one in cards do
				local shift = if not index or at == index then 0 elseif at < index then -extra else extra
				local size = if at == index then big else small
				context.tween(one, info, {
					Position = UDim2.fromOffset(LEFT + extra + (at - 1) * pitch + small / 2 + shift, row.Size.Y.Offset / 2), Size = UDim2.fromOffset(size, size),
				})
			end
		end
		for index = 1, #games do
			local new = card(row, games[index], 0, 0, big, function(on, pad)
				if on then
					place(index, FOCUS)
					if pad then
						context.tween(row, FOCUS, { CanvasPosition = Vector2.new((index - 1) * pitch * scale.Scale, 0) })
					end
					picked(index, pad)
				elseif now == index and not stays then
					place(nil, FOCUS)
					picked(nil, pad)
				end
			end)
			new.AnchorPoint = Vector2.new(0.5, 0.5)
			table.insert(cards, new)
		end
		row.CanvasSize = UDim2.fromOffset(LEFT * 2 + extra * 2 + #games * pitch - gap, 0)
		place(nil, eased(0))
		return function(index)
			place(index, eased(0))
		end
	end

	-- Adds a game to the player's favorites, or takes it from them. Returns what tells it which game it is for
	local function favoriteButton(parent: Instance, x: number, y: number): (place: number) -> ()
		local current = 0
		local favorite, asking = false, false
		local paint: () -> ()
		local new, label = action(parent, "Favorite", x, y, 228, 72, GRAY, BLUE, function()
			if asking then
				return
			end
			asking = true
			local place = current
			local ok, done = pcall(Avatar.SetFavorite, place, not favorite)
			asking = false
			if not ok then
				context.toast(`Couldn't change your favorites: {done}`, "Error")
			elseif done then
				context.toast(if favorite then "Removed from your favorites." else "Added to your favorites.", "Success")
				if place == current then
					favorite = not favorite
					paint()
				end
			end
		end)
		local star = art("favorite")
		local mark = if star then image(new, star, 16, 20, 32, 31) else nil
		function paint()
			if new.Parent then
				label.Text = if favorite then "Favorited" else "Favorite"
				label.Position = UDim2.fromOffset(if favorite and mark then 24 else 0, 0)
				if mark then
					mark.Visible = favorite
				end
			end
		end
		paint()
		return function(place)
			current, favorite = place, false
			paint()
			task.spawn(function()
				local ok, on = pcall(Avatar.Favorite, place)
				if ok and place == current then
					favorite = on
					paint()
				end
			end)
		end
	end

	-- One picture after the other, in front of the page
	local function openPictures(list: { string }, index: number)
		cover("Open", function(screen)
			local strip = filled(screen.frame, 0, 226, Console.Size.X, 668, PANEL)
			strip.Name, strip.ClipsDescendants = "Pictures", true
			local picture = image(strip, list[index], 445, 44, 1030, 580, { Name = "Picture", ScaleType = Enum.ScaleType.Fit })
			local count = text(strip, "", 36, 0, 624, Console.Size.X, 44, { TextXAlignment = CENTER })
			local function say()
				count.Text = `{index}/{#list}`
			end
			say()
			for _, way in if #list > 1 then { -1, 1 } else {} do
				local new = button(strip, if way < 0 then "Previous" else "Next", if way < 0 then 300 else 1540, 274, 80, 120)
				new.BackgroundTransparency, new.Text = 1, if way < 0 then "◀" else "▶"
				pressable(new, 4, function()
					index = (index - 1 + way) % #list + 1
					picture.Image = list[index]
					picture.Position = UDim2.fromOffset(445 + way * Console.Size.X, 44)
					context.tween(picture, SIDE, { Position = UDim2.fromOffset(445, 44) })
					say()
				end)
			end
			return strip
		end)
	end

	function openGame(universe: number, name: string)
		local screen = open(name)
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Game" })
		local row = scroller(page, 0, 250, Console.Size.X, 690, true)
		row.Name = "Row"
		fetch(row, function()
			return detailsOf(universe)
		end, function(found: Games.Details)
			local start = LEFT + 8
			image(row, Games.Icon(universe, 512), start, 28, 566, 566, { Name = "Icon", BackgroundTransparency = 0, BackgroundColor3 = GRAY })
			local x = start + 566 + 38
			local function column(title: string, wide: number): Frame
				local new = frame(row, x, 0, wide, 640, { Name = title })
				text(new, title, 28, 0, 0, wide, 33)
				x += wide
				return new
			end
			local function line()
				filled(row, x + 32, 33, 2, 566, LINE)
				x += 32 + 2 + 52
			end

			local about = column("Rating & Description", 394)
			local votes = found.up + found.down
			rating(about, 96, 74, found.up, found.down)
			local words = text(about, if votes == 0 then "Be the first to rate it" else "", 28, 0, 112, 394, 30, { TextXAlignment = CENTER, Font = BOLD })
			if votes > 0 then
				text(about, Games.Long(found.up), 28, 0, 112, 180, 30, { TextColor3 = GREEN })
				text(about, Games.Long(found.down), 28, 214, 112, 180, 30, { TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Right })
			end
			local function rate()
				if universe ~= game.GameId then
					context.toast("Roblox only lets you rate the game you are in. Join this one, then press it there.")
					return
				end
				local ok, done = pcall(Games.Rate)
				if not ok then
					context.toast(`Couldn't rate it: {done}`, "Error")
				elseif done then
					context.toast("Roblox has your rating.", "Success")
					if words.Parent then
						words.Text = ""
					end
				end
			end
			for _, thumb in { "Like", "Dislike" } do
				local new = button(about, thumb, if thumb == "Like" then 18 else 311, 43, 66, 66)
				new.BackgroundTransparency = 1
				local off, on_ = art(string.lower(thumb)), art(`{string.lower(thumb)}-on`)
				local picture = if off then image(new, off, 9, 9, 48, 48) else nil
				if not picture then
					new.Text, new.TextSize = thumb, 24
				end
				pressable(new, 4, rate, function(on)
					if picture then
						picture.Image = (if on then on_ else nil) or off or ""
					end
				end)
			end
			filled(about, 0, 147, 362, 2, LINE)
			local box = scroller(about, 0, 169, 394, 430, false)
			local long = text(box, found.about, 28, 0, 0, 380, 0, {
				Name = "About", TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y,
			})
			local function fit()
				box.CanvasSize = UDim2.fromOffset(0, long.AbsoluteSize.Y / math.max(scale.Scale, 0.01))
			end
			long:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			fit()
			line()

			if #found.pictures > 2 then
				local images = column("Game Images", 630)
				for index, spot in { { 0, 33, 630, 374 }, { 0, 415, 310, 184 }, { 320, 415, 310, 184 } } do
					local new = button(images, `Picture {index}`, spot[1], spot[2], spot[3], spot[4])
					fadeIn(image(new, found.pictures[index], 0, 0, spot[3], spot[4], { Name = "Picture", ScaleType = Enum.ScaleType.Crop }))
					pressable(new, 0, function()
						openPictures(found.pictures, index)
					end)
				end
				x += 52
			end

			local badges = frame(row, x, 0, 568, 640, { Name = "Badges", Visible = false })
			local more = frame(row, 0, 0, 386, 640, { Name = "More Details" })
			text(more, "More Details", 28, 0, 0, 386, 33)
			for index, one in {
				{ "Last updated", found.updated }, { "Created", found.created }, { "Max players", tostring(found.most) }, { "Created by", found.by },
				{ "Playing", Games.Long(found.game.playing or 0) }, { "Visits", Games.Short(found.visits) },
			} do
				text(more, one[1], 24, 0, 70 + (index - 1) * 92, 386, 26, { TextColor3 = LIGHT })
				text(more, one[2], 42, 0, 98 + (index - 1) * 92, 386, 46, { Font = THIN })
			end
			local function settle(at: number) -- where the last column is
				more.Position = UDim2.fromOffset(at, 0)
				row.CanvasSize = UDim2.fromOffset(at + 386 + LEFT, 0)
			end
			settle(x)
			task.spawn(function()
				local ok, list = pcall(Games.Badges, universe)
				if not ok or #list == 0 or badges.Parent == nil then
					return
				end
				badges.Visible = true
				text(badges, "Badges", 28, 0, 0, 568, 33)
				for index, badge in list do
					local new = button(badges, badge.name, (index - 1) % 2 * 291, 33 + (index - 1) // 2 * 291, 277, 277)
					new.BackgroundColor3, new.BackgroundTransparency = if badge.owned then OWNED else Color3.fromRGB(13, 28, 38), if badge.owned then 0 else 0.5
					local inside = frame(new, 0, 0, 277, 277, { ClipsDescendants = true })
					image(inside, `rbxthumb://type=BadgeIcon&id={badge.id}&w=150&h=150`, 24, 24, 228, 228)
					local check = art("check")
					if badge.owned and check then
						image(inside, check, 234, 8, 35, 35)
					end
					pressable(new, 0, function() end, popup(inside, badge.name, 277))
				end
				settle(x + 568 + 86)
				filled(row, x + 568 + 32, 33, 2, 566, LINE)
			end)

			local start_ = action(page, "Play", LEFT, 963, 228, 72, PLAY, PLAY_HOT, function()
				join(found.game.place)
			end)
			favoriteButton(page, LEFT + 238, 963)(found.game.place)
			context.focus(start_.Parent :: Instance)
		end)
	end

	-- A field for the name of a game
	local function askSearch()
		local box: TextBox
		cover("Open", function(screen)
			local field = button(screen.frame, "Field", 510, 420, 900, 100)
			field.BackgroundColor3 = PANEL
			round(field, 8)
			box = make("TextBox", {
				Name = "Box", Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -64, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.SourceSans, TextSize = 42,
				TextColor3 = WHITE, PlaceholderText = "Search for a game", PlaceholderColor3 = LIGHT, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
			}, field)
			pressable(field, 8, function()
				box:CaptureFocus()
			end)
			box.FocusLost:Connect(function(enter_: boolean)
				local words = string.match(box.Text, "^%s*(.-)%s*$") or ""
				if enter_ and words ~= "" then
					back()
					openList(`Searching for "{words}"`, function()
						return Games.Search(words)
					end)
				end
			end)
			return field
		end)
		box:CaptureFocus()
	end

	-- Games in one row, the one with the focus larger, and what it is below that
	function openList(title: string, read: () -> { Games.Game })
		local screen = open(title)
		hint(screen, "ButtonX", "Search", askSearch)
		local page = screen.frame
		local row = scroller(page, 0, 265, Console.Size.X, 480, true)
		row.Name = "Rows"
		fetch(row, read, function(found: { Games.Game })
			if #found == 0 then
				text(row, "No games found.", 48, 0, 0, Console.Size.X, 480, { TextColor3 = LIGHT, TextXAlignment = CENTER })
				return
			end
			local list = table.move(found, 1, math.min(60, #found), 1, {})
			local name = text(page, "", 60, LEFT + 18, 742, 1500, 62, { Name = "Name", Font = THIN })
			local facts = frame(page, LEFT + 18, 804, 1500, 120)
			local current = 0
			action(page, "Play", LEFT + 18, 950, 228, 72, PLAY, PLAY_HOT, function()
				join(list[current].place)
			end)
			local favor = favoriteButton(page, LEFT + 256, 950)
			local function pick(index: number)
				if index == current then
					return
				end
				current = index
				local one = list[index]
				name.Text = one.name
				clear(facts)
				task.delay(0.2, function() -- not for those that are only passed
					if current ~= index or page.Parent == nil then
						return
					end
					favor(one.place)
					local ok, details = pcall(detailsOf, one.universe)
					if ok and current == index and facts.Parent then
						factsOf(facts, 0, details)
						text(facts, details.about, 32, 0, 50, 850, 68, { Font = THIN, TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
					end
				end)
			end
			local start = carousel(row, list, 300, 450, 18, true, function(index)
				if index then
					pick(index)
				end
			end)
			start(1)
			pick(1)
			context.focus(row)
		end)
	end
	local function moreButton(parent: Instance, title: string, games: { Games.Game }, x: number, y: number)
		local new = button(parent, "More", x, y, 108, 50)
		local off, on_ = art("more"), art("more-on")
		local picture = if off then image(new, off, 0, 0, 108, 50) else nil
		if picture then
			new.BackgroundTransparency = 1
		else
			new.Text = "…"
			round(new, 4)
		end
		pressable(new, 4, function()
			openList(title, function()
				return games
			end)
		end, function(on)
			if picture then
				picture.Image = (if on then on_ else nil) or off or ""
			else
				new.BackgroundColor3, new.TextColor3 = if on then BLUE else GRAY, if on then DARK else WHITE
			end
		end, nil, true)
	end

	-- --- the pages of the tabs ---
	local function friendMenu(friend: Games.Friend)
		local entries: { Hint } = {}
		local place = friend.place
		if place then
			table.insert(entries, { does = "Join Game", run = function()
				join(place, friend.server)
			end })
			table.insert(entries, { does = "View Game Details", run = function()
				local ok, universe = pcall(Games.UniverseOf, place)
				if ok then
					openGame(universe, friend.status)
				else
					context.toast(tostring(universe), "Error")
				end
			end })
		end
		sideBar(entries, `{friend.name} isn't in a game that you can join.`)
	end
	local function colorOf(friend: Games.Friend): Color3
		return if friend.place then GREEN elseif friend.online then FAINT else LIGHT
	end
	-- The name that can't be changed, with Roblox's mark
	local function userOf(parent: Instance, friend: Games.Friend, size: number, x: number, y: number, wide: number): TextLabel
		local mark = art("roblox")
		if mark then
			image(parent, mark, x, y + size / 2 - 12, 24, 24)
		end
		return text(parent, if mark then friend.user else `@{friend.user}`, size, if mark then x + 32 else x, y, wide - 32, size)
	end

	local function home(page: Frame)
		local me = Players.LocalPlayer :: Player
		text(page, me.DisplayName, 28, LEFT, 0, 450, 38)
		local own = button(page, "My avatar", LEFT, 37, 450, 300)
		own.BackgroundColor3 = CARD
		image(own, `rbxthumb://type=Avatar&id={me.UserId}&w=420&h=420`, 0, 0, 450, 300, { ImageRectSize = Vector2.new(420, 280) })
		pressable(own, 0, function()
			go("Avatar")
		end)
		text(page, "Friend Activity", 28, LEFT, 353, 450, 50)
		local friends = scroller(page, LEFT - 12, 397, 474, 410, false)
		friends.Name = "Activity"
		fetch(friends, function()
			return Games.Friends(true)
		end, function(list: { Games.Friend })
			for index, friend in list do
				local row = button(friends, friend.name, 12, 6 + (index - 1) * 140, 446, 114)
				row.BackgroundColor3, row.BackgroundTransparency = WHITE, 1
				image(row, Games.Face(friend.id), 5, 5, 104, 104, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
				text(row, friend.name, 36, 116, 2, 326, 36)
				userOf(row, friend, 36, 116, 38, 326)
				round(filled(row, 116, 84, 19, 19, colorOf(friend)), 10)
				text(row, friend.status, 32, 143, 76, 299, 34, { TextColor3 = LIGHT })
				filled(row, 116, 112, 330, 2, LINE)
				pressable(row, 0, function()
					friendMenu(friend)
				end, function(on)
					row.BackgroundTransparency = if on then 0.75 else 1
				end)
			end
			friends.CanvasSize = UDim2.fromOffset(0, 12 + #list * 140)
			if #list == 0 then
				text(friends, "No friends online", 32, 12, 0, 446, 60, { Font = BOLD, TextColor3 = Color3.new(0.5, 0.5, 0.5) })
			end
		end)

		local list = scroller(page, 574, 0, Console.Size.X - 574, 700, true)
		list.Name = "Rows"
		fetch(list, function()
			local ok, favorites = pcall(Games.Favorites)
			return { favorites = if ok then favorites else {}, rows = Games.Rows() }
		end, function(found: { favorites: { Games.Game }, rows: { Games.Row } })
			local x = 12
			local both = #found.favorites > 2 and #context.visited > 2
			-- side: of its largest tile. The others are as large, or it is one with two below it
			local function group(title: string, games: { Games.Game }, side: number, columns: number, gaps: Vector2)
				local wide = columns * (side + gaps.X) - gaps.X
				local new = frame(list, x, 0, wide, 700, { Name = title })
				text(new, title, 28, 0, 0, wide, 36)
				local high, shows = 0, 0
				if columns == 1 then
					tile(new, games[1], 0, 36, side)
					for index = 2, 3 do
						tile(new, games[index], (index - 2) * 194, 36 + side + 10, 184)
					end
					high, shows = side + 10 + 184, 3
				else
					shows = math.min(columns * 2, #games)
					for index = 1, shows do
						tile(new, games[index], (index - 1) % columns * (side + gaps.X), 36 + (index - 1) // columns * (side + gaps.Y), side)
					end
					high = side * 2 + gaps.Y
				end
				if #games > shows then
					moreButton(new, title, games, wide - 108, 36 + high + 12)
				end
				x += wide + if both then 50 else 28
				list.CanvasSize = UDim2.fromOffset(x, 0)
			end
			local one = Vector2.new(10, 10)
			if #found.favorites > 2 then
				group("Favorites", found.favorites, 378, 1, one)
			end
			if #context.visited > 2 then
				group("Recently Played", context.visited, 378, 1, one)
			end
			local first = found.rows[1]
			if first and #first.games > 2 then
				if both then
					group(first.name, first.games, 378, 1, one)
				elseif x > 12 then
					group(first.name, first.games, 276, 3, Vector2.new(15, 20))
				else
					group(first.name, first.games, 300, 4, Vector2.new(12, 12))
				end
			end
		end)
	end

	local function games(page: Frame)
		hint(screens[1], "ButtonX", "Search", askSearch)
		-- what the game with the focus is, above the rows
		local head = frame(page, 0, -204, Console.Size.X, 380, { Name = "Head", Visible = false })
		local first = image(head, "", 1120, 0, 700, 380, { Name = "Picture", ScaleType = Enum.ScaleType.Crop })
		local name = text(head, "", 60, LEFT, 172, 980, 62, { Name = "Name" })
		local facts = frame(head, LEFT, 238, 980, 150)
		local current: Games.Game? = nil
		local function tell(one: Games.Game)
			if one == current then
				return
			end
			current = one
			name.Text = one.name
			clear(facts)
			first.ImageTransparency = 1
			task.delay(0.2, function() -- not for those that are only passed
				if current ~= one or page.Parent == nil then
					return
				end
				local ok, found = pcall(detailsOf, one.universe)
				if not ok or current ~= one or facts.Parent == nil then
					return
				end
				factsOf(facts, 0, found)
				text(facts, found.about, 32, 0, 38, 900, 100, { Font = THIN, TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				local index = 1
				while found.pictures[index] and current == one and first.Parent do -- one after another
					first.Image = found.pictures[index]
					context.tween(first, eased(1), { ImageTransparency = 0 })
					if #found.pictures == 1 then
						break
					end
					task.wait(4)
					if current == one and first.Parent then
						context.tween(first, eased(1), { ImageTransparency = 1 })
						task.wait(1)
					end
					index = index % #found.pictures + 1
				end
			end)
		end

		local list = scroller(page, 0, -20, Console.Size.X, Console.Size.Y - TOP + 20, false)
		list.Name = "Rows"
		fetch(list, Games.Rows, function(rows: { Games.Row })
			local pictures_: { { ImageLabel } } = {}
			local function shade(now: number?) -- all but one row
				for index, row in pictures_ do
					for _, picture in row do
						picture.ImageTransparency = if now and index ~= now then 0.5 else 0
					end
				end
			end
			for index, sort in rows do
				local y = (index - 1) * 300
				text(list, sort.name, 36, LEFT + 2, y, 1000, 44)
				local row = scroller(list, 0, y + 44, Console.Size.X, 248, true)
				row.Name = sort.name
				local shown = table.move(sort.games, 1, math.min(PER_ROW, #sort.games), 1, {})
				carousel(row, shown, 200, 232, 20, false, function(at, pad)
					if at then
						tell(shown[at])
					end
					if pad then
						shade(if at then index else nil)
						if at then
							context.tween(list, FOCUS, { CanvasPosition = Vector2.new(0, y * scale.Scale) })
						end
					end
				end)
				local found = {}
				for _, one in row:GetChildren() do
					local picture = one:FindFirstChild("Picture", true)
					if picture then
						table.insert(found, picture :: ImageLabel)
					end
				end
				table.insert(pictures_, found)
			end
			list.CanvasSize = UDim2.fromOffset(0, #rows * 300 + 100)
			if rows[1] then
				tell(rows[1].games[1])
			end
			-- The rows make room for it. Not while a gamepad is on the tabs
			local function settle()
				local high = if onTabs then -20 else 180
				head.Visible = not onTabs
				context.tween(list, eased(0.35, nil, Enum.EasingDirection.InOut), {
					Position = UDim2.fromOffset(0, high), Size = UDim2.fromOffset(Console.Size.X, Console.Size.Y - TOP - high),
				})
			end
			onTabsChanged = settle
			settle()
			arrive(list)
		end)
	end

	local function friendsPage(page: Frame)
		local left = LEFT + 58
		local holder = frame(page, 0, 0, Console.Size.X, Console.Size.Y - TOP)
		local picture = image(page, "", 1139, 60, 680, 680, { Name = "Picture" })
		local all = false
		local paints: { () -> () } = {}
		local read = 0
		local function show()
			read += 1
			local this = read
			clear(holder)
			picture.Image = ""
			local list = scroller(holder, 598 - 12, 11, 480, 780, false)
			list.Name = "List"
			fetch(list, function()
				return Games.Friends(not all)
			end, function(found: { Games.Friend })
				local count = 0
				local function add() -- some have a thousand
					for index = count + 1, math.min(count + 30, #found) do
						local friend = found[index]
						local row = button(list, friend.name, 12, 12 + (index - 1) * 140, 440, 120)
						row.BackgroundColor3, row.BackgroundTransparency = WHITE, 0.8
						round(row, 4)
						image(row, Games.Face(friend.id), 10, 10, 100, 100, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
						local words = { text(row, friend.name, 30, 126, 10, 304, 32), userOf(row, friend, 30, 126, 44, 304), text(row, friend.status, 26, 152, 80, 278, 30) }
						local color = colorOf(friend)
						round(filled(row, 126, 86, 18, 18, color), 9)
						pressable(row, 4, function()
							friendMenu(friend)
						end, function(on)
							row.BackgroundColor3, row.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.8
							for at, label in words do
								label.TextColor3 = if on then DARK elseif at == 3 then color else WHITE
							end
							if on then
								picture.Image = `rbxthumb://type=Avatar&id={friend.id}&w=720&h=720`
							end
						end)
						count = index
					end
					list.CanvasSize = UDim2.fromOffset(0, 12 + count * 140)
				end
				add()
				list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
					if count < #found and list.CanvasPosition.Y + list.AbsoluteWindowSize.Y * 2 > list.AbsoluteCanvasSize.Y then
						add()
					end
				end)
				if this == read and #found > 0 then
					picture.Image = `rbxthumb://type=Avatar&id={found[1].id}&w=720&h=720`
				elseif #found == 0 then
					local nobody = art("friends")
					if nobody then
						image(holder, nobody, 598 + 413, 100, 296, 259)
					end
					text(holder, if all then "You have no friends on Roblox yet." else "None of your friends are online.", 36, 598, 392, 1122, 50, { TextXAlignment = CENTER })
				end
				arrive(list)
			end)
		end
		for index, name in { "Online", "All" } do
			local new = button(page, name, left, 23 + (index - 1) * 88, 360, 80)
			round(new, 4)
			local label = text(new, name, 36, 24, 0, 300, 80)
			local arrow = art("right")
			local mark = if arrow then image(new, arrow, 368, 25, 15, 30) else nil
			local hot = false
			local function paint()
				local on = hot or all == (index == 2)
				new.BackgroundColor3, new.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.8
				label.TextColor3 = if on then DARK else WHITE
				if mark then
					mark.Visible = all == (index == 2)
				end
			end
			table.insert(paints, paint)
			paint()
			pressable(new, 4, function()
				all = index == 2
				for _, other in paints do
					other()
				end
				show()
			end, function(on)
				hot = on
				paint()
			end)
		end
		show()
	end

	-- What the player saved as outfits, to put on at once
	local function avatarPage(page: Frame)
		local me = Players.LocalPlayer :: Player
		text(page, me.DisplayName, 28, LEFT + 12, 0, 600, 40)
		for _, layer in { { name = "glow", seconds = 30, by = 360 }, { name = "glow-top", seconds = 120, by = -360 } } do
			local shine = art(layer.name)
			if shine then
				local new = image(page, shine, LEFT + 327, 400, 1015, 1002, { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), ImageTransparency = 0.2, ZIndex = -1 })
				context.tween(new, TweenInfo.new(layer.seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = layer.by })
			end
		end
		image(page, `rbxthumb://type=Avatar&id={me.UserId}&w=720&h=720`, LEFT + 327 - 390, 10, 780, 780, { Name = "Picture" })
		local x = LEFT + WIDE * 0.4
		text(page, "Outfits", 28, x, 0, 1000, 40)
		local list = scroller(page, x - 12, 40, Console.Size.X - x + 12, 520, true)
		list.Name = "Outfits"
		hint(screens[1], "ButtonY", "Avatar Editor", function()
			openEditor()
		end)
		fetch(list, function()
			local ok, items = pcall(Avatar.Closet)
			if not ok then
				error(Games.Failed, 0)
			end
			return items
		end, function(items: { Avatar.Item })
			for index, item in items do
				local new = button(list, item.name, 12 + (index - 1) // 2 * 245, 12 + (index - 1) % 2 * 245, 220, 220)
				new.BackgroundColor3 = OWNED
				local inside = frame(new, 0, 0, 220, 220, { ClipsDescendants = true })
				fadeIn(image(inside, `rbxthumb://type=Outfit&id={item.id}&w=420&h=420`, 0, 0, 220, 220))
				pressable(new, 0, function()
					local ok, done = pcall(function()
						local description = Avatar.Outfit(item.id)
						local worn = Avatar.Save(description, Avatar.Rig())
						description:Destroy()
						return worn
					end)
					if not ok then
						context.toast(`Couldn't put it on: {done}`, "Error")
					elseif done then
						context.toast("Saved. Most games show it when you respawn or join again.", "Success")
					end
				end, popup(inside, item.name, 220))
			end
			list.CanvasSize = UDim2.fromOffset(24 + math.ceil(#items / 2) * 245 + LEFT, 0)
			if #items == 0 then
				text(list, "You have no saved outfits. Make one in the avatar editor.", 32, 12, 0, 1000, 60, { TextColor3 = LIGHT })
			end
			arrive(list)
		end)
	end

	-- --- the avatar editor ---
	function openEditor()
		local screen = open("Avatar Editor", true)
		local page = screen.frame
		local description: HumanoidDescription? = nil
		local rig = Enum.HumanoidRigType.R15
		local changed = false

		-- the avatar in its old room. Without that, on a carpet
		local view = make("ViewportFrame", {
			Name = "View", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0,
			Ambient = Color3.fromRGB(170, 160, 150), LightColor = Color3.fromRGB(255, 240, 215), LightDirection = Vector3.new(0.4, -1, 0.7),
		}, page)
		local stage = make("WorldModel", {}, view)
		local camera = make("Camera", { FieldOfView = 70, VRTiltAndRollEnabled = true }, view) -- else it can't look down in VR
		view.CurrentCamera = camera
		local model: Model? = nil
		local rest = CFrame.new() -- of the avatar, before it is turned
		local angle, whole = math.rad(-12), false
		local looksAt: Avatar.Look? = nil
		local function turned()
			if model then
				model:PivotTo(CFrame.Angles(0, angle, 0) * rest)
			end
		end
		local function aim(info: TweenInfo)
			-- The places of the old camera, seen from the middle of the carpet
			local to = CFrame.new(0, if whole then 3.99 else 4.09, if whole then -6.06 else -8.26) * CFrame.Angles(math.rad(9.6), math.pi, 0)
			if looksAt and not whole then
				to = CFrame.lookAt(Vector3.new(0, looksAt.high, -looksAt.far), Vector3.new(0, looksAt.high, 0))
			end
			context.tween(camera, info, { CFrame = to })
		end
		camera.CFrame = CFrame.new(0, 4.37, -14.85) * CFrame.Angles(math.rad(22.5), math.pi, 0)
		aim(eased(1))
		task.spawn(function()
			local room = Scenery.Load("room")
			if page.Parent == nil then
				if room then
					room:Destroy()
				end
			elseif room then
				room.Parent = stage
				view.BackgroundTransparency, view.BackgroundColor3 = 0, Color3.fromRGB(150, 195, 225) -- outside of its windows
				worldHidden = true
				paintWorld()
			else
				for index, disc in { { wide = 6.4, color = Color3.fromRGB(122, 62, 45) }, { wide = 5, color = Color3.fromRGB(214, 200, 170) } } do
					local part = make("Part", { Name = "Carpet", Anchored = true, Shape = Enum.PartType.Cylinder, Color = disc.color, Material = Enum.Material.Fabric }, stage)
					part.Size = Vector3.new(0.1, disc.wide, disc.wide)
					part.CFrame = CFrame.new(0, -0.15 + index * 0.05, 0) * CFrame.Angles(0, 0, math.rad(90))
				end
			end
		end)
		screen.turn = function(by: number)
			angle += by
			turned()
		end
		local handle = button(page, "Turn", 460, 100, 870, 800)
		handle.BackgroundTransparency, handle.ZIndex, handle.Selectable = 1, 0, false
		handle.InputBegan:Connect(function(input)
			if context.isPress(input) then
				local last = context.at(input).X
				context.startDrag(input, function(position)
					angle += (position.X - last) / math.max(1, handle.AbsoluteSize.X) * math.pi
					last = position.X
					turned()
				end)
			end
		end)

		local drawn = 0
		local function draw()
			local now = description
			if not now then
				return
			end
			drawn += 1
			local this = drawn
			local copy, kind = now:Clone(), rig
			task.spawn(function()
				local ok, new = pcall(Avatar.Model, copy, kind)
				copy:Destroy()
				if not ok or this ~= drawn or page.Parent == nil then
					if ok then
						new:Destroy()
					elseif this == drawn then
						context.toast(`Couldn't draw your avatar: {new}`, "Error")
					end
					return
				end
				if model then
					model:Destroy()
				end
				model = new
				new.Parent = stage
				local box, size = new:GetBoundingBox()
				rest = CFrame.new(-box.X, size.Y / 2 - box.Y, -box.Z) * new:GetPivot() -- its feet on the carpet
				turned()
				local body_ = new:FindFirstChildOfClass("Humanoid")
				local root = new:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					root.Anchored = true
				end
				pcall(function() -- it stands still without
					local idle = Instance.new("Animation")
					idle.AnimationId = if kind == Enum.HumanoidRigType.R6 then "rbxassetid://180435571" else "rbxassetid://507766666"
					local animator = (body_ :: Humanoid):FindFirstChildOfClass("Animator") or make("Animator", {}, body_)
					animator:LoadAnimation(idle):Play()
				end)
			end)
		end

		local shade = art("overlay")
		local shadow = if shade then image(page, shade, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Shade", ZIndex = 0 }) else nil
		local low_ = art("overlay-bottom")
		if low_ then
			image(page, low_, 0, Console.Size.Y - 200, Console.Size.X, 200, { ZIndex = 0 })
		end

		-- what is over it: all of it hides for the full view
		local tools = frame(page, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Tools" }) -- on the right
		local list = frame(page, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Categories" }) -- on the left
		for _, name in { "Back", "Title" } do
			(page:FindFirstChild(name) :: Instance).Parent = list
		end
		local AWAY = { [tools] = 620, [list] = -700 }
		local menu = scroller(list, LEFT - 16, 254, 396, 680, false)
		menu.Name, menu.ScrollBarThickness = "Menu", 0
		local parts = scroller(list, LEFT + 120 - 16, 254, 396, 680, false)
		parts.Name, parts.ScrollBarThickness = "Parts", 0
		local cards = scroller(tools, 1314, 254, 560, 680, false)
		cards.Name = "Cards"
		if not shadow then
			frame(tools, 1314, 180, 560, 760, { BackgroundTransparency = 0.45, BackgroundColor3 = NAVY, ZIndex = 0 })
		end
		local caption = text(tools, "", 28, 1330, 190, 510, 48, { Name = "Caption" })
		local saveButton: TextButton
		local marks: { () -> () } = {}
		local shown = 0 -- counts what the cards show, for those that are still on their way
		local function change()
			changed = true
			if not saveButton.Visible then
				saveButton.Visible = true
			end
			for _, mark in marks do
				mark()
			end
			draw()
		end
		local function save()
			local now = description
			if not now then
				return
			end
			local copy = now:Clone()
			local ok, done = pcall(Avatar.Save, copy, rig)
			copy:Destroy()
			if not ok then
				context.toast(`Couldn't save your avatar: {done}`, "Error")
			elseif done then
				changed = false
				saveButton.Visible = false
				context.toast("Saved. Most games show it when you respawn or join again.", "Success")
			end
		end
		screen.left = function()
			drawn += 1 -- what is still on its way isn't needed
			worldHidden = false
			paintWorld()
			if changed then
				task.spawn(save) -- Roblox asks first, and the user can go on meanwhile
			end
			if description then
				description:Destroy()
			end
		end

		local function card(item: Avatar.Item, index: number, worn: () -> boolean, run: () -> ())
			local new = button(cards, item.name, 16 + (index - 1) % 3 * 170, 16 + (index - 1) // 3 * 170, 150, 150)
			round(new, 16)
			new.BackgroundColor3 = OWNED
			local type_ = if item.kind == "Outfit" then "Outfit" else "Asset"
			local picture = image(new, `rbxthumb://type={type_}&id={item.id}&w=150&h=150`, 5, 5, 140, 140, { Name = "Picture" })
			round(picture, 16)
			fadeIn(picture)
			local edge = art("wearing")
			local mark: GuiObject = if edge then image(new, edge, 0, 0, 150, 150) else frame(new, 3, 3, 144, 144)
			mark.Name, mark.ZIndex = "Wearing", 3
			if not edge then
				round(mark, 13)
				make("UIStroke", { Color = GREEN, Thickness = 5 }, mark)
			end
			local function paint()
				mark.Visible = worn()
			end
			table.insert(marks, paint)
			paint()
			pressable(new, 16, run, function(on)
				if on then
					caption.Text = item.name
				end
			end)
		end
		local function show(what: Avatar.Page)
			shown += 1
			local this = shown
			looksAt = what.look
			aim(CAMERA)
			clear(cards)
			table.clear(marks)
			cards.CanvasPosition, cards.CanvasSize = Vector2.zero, UDim2.new()
			caption.Text = what.name
			if what.special == "Skin" then
				fetch(cards, Avatar.Rules, function(rules)
					local colors = rules.BasicBodyColorsPalette or rules.BodyColorsPalette
					local high = 20 + math.ceil(#colors / 5) * 94
					round(filled(cards, 16, 16, 490, high, WHITE, 0.75), 8)
					for index, raw in colors do
						local ok, color = pcall(Color3.fromHex, raw.HexColor)
						if not ok then
							continue
						end
						local dot = button(cards, raw.Name, 36 + (index - 1) % 5 * 94, 36 + (index - 1) // 5 * 94, 74, 74)
						dot.BackgroundColor3 = color
						round(dot, 37)
						pressable(dot, 37, function()
							if description then
								Avatar.Skin(description, color)
								change()
							end
						end, function(on)
							if on then
								caption.Text = raw.Name
							end
						end)
					end
					cards.CanvasSize = UDim2.fromOffset(0, 32 + high)
				end)
				return
			elseif what.special == "Scale" then
				local ok, rules = pcall(Avatar.Rules)
				if this ~= shown or cards.Parent == nil then
					return
				end
				for index, one in Avatar.Scales do
					local limit = if ok and rules.Scales then rules.Scales[one.key] else nil
					local low, high = if limit then limit.Min else one.min, if limit then limit.Max else one.max
					local y = 30 + (index - 1) * 120
					table.insert(marks, slider(cards, one.name, 40, y, 442, low, high, 0.01, function()
						return if description then (description :: any)[one.property] else nil
					end, function(value)
						if description then
							Avatar.Scale(description, one.property, value)
							change()
						end
					end, function(value)
						return string.format("%d%%", value * 100 + 0.5)
					end))
				end
				cards.CanvasSize = UDim2.fromOffset(0, 30 + #Avatar.Scales * 120)
				return
			end

			local count = 0
			local more: (() -> Avatar.List)? = nil
			local reading = false
			local outfits = what.special == "Outfits"
			local function add(list: Avatar.List)
				for _, item in list.items do
					count += 1
					card(item, count, function()
						return not outfits and description ~= nil and Avatar.Wears(description, item)
					end, function()
						if not description then
							return
						elseif outfits then
							local ok, new = pcall(Avatar.Outfit, item.id)
							if not ok then
								context.toast(`Couldn't load that outfit: {new}`, "Error")
								return
							elseif page.Parent == nil then
								return
							end
							description:Destroy()
							description = new
						else
							Avatar.Toggle(description, item)
						end
						change()
					end)
				end
				more = list.more
				cards.CanvasSize = UDim2.fromOffset(0, 32 + math.ceil(count / 3) * 170)
			end
			fetch(cards, function()
				return if outfits then Avatar.Outfits() else Avatar.Inventory(what.kinds :: { string })
			end, function(list)
				add(list)
				if count == 0 and not more then
					text(cards, "You don't have any of these.", 28, 16, 16, 494, 60, { TextColor3 = LIGHT })
				end
			end)
			-- The next ones, near the end
			local watch: RBXScriptConnection
			watch = cards:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
				local next_ = more
				if this ~= shown then
					watch:Disconnect()
				elseif next_ and not reading and cards.CanvasPosition.Y + cards.AbsoluteWindowSize.Y * 2 > cards.AbsoluteCanvasSize.Y then
					reading = true
					local ok, list = pcall(next_)
					reading = false
					if ok and this == shown and cards.Parent then
						add(list)
					end
				end
			end)
		end

		-- The lists on the left. The categories shrink to their icons when one of them has parts, which come beside them
		local inside = false
		type Entry = { name: string, icon: string?, run: () -> () }
		-- Returns what shows only their icons. picked: the one that is on
		local function entries(into: ScrollingFrame, list: { Entry }, picked: string): (small: boolean) -> ()
			clear(into)
			local paints: { () -> () } = {}
			local resizes: { (small: boolean) -> () } = {}
			for index, entry in list do
				local new = button(into, entry.name, 16, 16 + (index - 1) * 100, 360, 80)
				round(new, 8)
				local icon = entry.icon
				local light, dark = if icon then art(icon) else nil, if icon then art(`{icon}-dark`) else nil
				local picture = if light then image(new, light, 24, 24, 32, 32) else nil
				local label = text(new, entry.name, 36, if picture then 80 else 20, 0, 270, 80)
				local short = if icon and not picture then text(new, string.sub(entry.name, 1, 1), 36, 0, 0, 80, 80, { TextXAlignment = CENTER, TextTransparency = 1 }) else nil
				local tiny = false
				local function paint()
					local on = entry.name == picked
					new.BackgroundColor3, new.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.75
					label.TextColor3 = if on then DARK else WHITE
					if picture then
						picture.Image = (if on then dark else light) or ""
						picture.ImageTransparency = if tiny and not on then 0.5 else 0
					end
				end
				table.insert(paints, paint)
				table.insert(resizes, function(small)
					tiny = small
					context.tween(new, TOOLS, { Size = UDim2.fromOffset(if small then 80 else 360, 80) })
					context.tween(label, TOOLS, { TextTransparency = if small then 1 else 0 })
					if short then
						context.tween(short, TOOLS, { TextTransparency = if small then 0 else 1 })
					end
					paint()
				end)
				paint()
				pressable(new, 8, function()
					picked = entry.name
					for _, other in paints do
						other()
					end
					entry.run()
				end)
			end
			into.CanvasPosition, into.CanvasSize = Vector2.zero, UDim2.fromOffset(0, 32 + #list * 100)
			return function(small)
				for _, resize in resizes do
					resize(small)
				end
			end
		end
		local shrink: (small: boolean) -> ()
		local function openParts(category: Avatar.Category?)
			inside = category ~= nil
			parts.Visible = inside
			-- the menu must not lie over them
			menu.Size = UDim2.fromOffset(if inside then 104 else 396, 680)
			shrink(inside)
			if category then
				local pages: { Entry } = {}
				for _, one in category.pages do
					table.insert(pages, { name = one.name, run = function()
						show(one)
					end })
				end
				entries(parts, pages, category.pages[1].name)
			end
			context.focus(if inside then parts else menu)
		end
		local all: { Entry } = {}
		for _, category in Avatar.Categories do
			table.insert(all, {
				name = category.name,
				icon = category.icon,
				run = function()
					play("Open")
					openParts(if #category.pages > 1 then category else nil)
					show(category.pages[1])
				end,
			})
		end
		shrink = entries(menu, all, Avatar.Categories[1].name)
		parts.Visible = false
		local viewText: TextLabel
		local function setWhole(on: boolean)
			whole = on
			viewText.Text = if on then "Return to edit" else "Full View"
			aim(CAMERA)
			if shadow then
				context.tween(shadow, TOOLS, { ImageTransparency = if on then 1 else 0 })
			end
			for side, away in AWAY do
				side.Visible = true
				context.tween(side, TOOLS, { Position = UDim2.fromOffset(if on then away else 0, 0) }).Completed:Connect(function()
					side.Visible = not whole -- else a gamepad finds what is in it
				end)
			end
		end
		screen.back = function()
			if whole then
				setWhole(false)
				return true
			elseif inside then
				openParts(nil)
				return true
			end
			return false
		end

		-- the buttons at the bottom
		local function low(name: string, icon: string, x: number, wide: number, run: () -> ()): TextLabel
			local new = button(page, name, x, 937, wide, 83)
			new.BackgroundTransparency = 1
			local picture = art(icon)
			if picture then
				image(new, picture, 0, 0, 83, 83)
			end
			local label = text(new, name, 36, if picture then 99 else 0, 0, if picture then wide - 99 else wide, 83, {
				TextXAlignment = if picture then Enum.TextXAlignment.Left else CENTER,
			})
			pressable(new, 8, run)
			return label
		end
		local rigText: TextLabel
		local function paintRig()
			rigText.Text = if rig == Enum.HumanoidRigType.R6 then "Switch to R15" else "Switch to R6"
		end
		rigText = low("Switch to R6", "button-select", 640, 300, function()
			if description then
				rig = if rig == Enum.HumanoidRigType.R6 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
				paintRig()
				change()
			end
		end)
		viewText = low("Full View", "button-r3", 1000, 280, function()
			setWhole(not whole)
		end)
		low("Save as outfit", "", LEFT, 250, function()
			if not description then
				return
			end
			local ok, done = pcall(Avatar.SaveOutfit, description, rig)
			if not ok then
				context.toast(`Couldn't save the outfit: {done}`, "Error")
			elseif done then
				context.toast("Saved as an outfit.", "Success")
			end
		end)
		saveButton = action(page, "Save avatar", 1592, 36, 228, 72, PLAY, PLAY_HOT, save)
		saveButton.Name, saveButton.Visible = "Save", false

		context.focus(menu)
		task.spawn(function()
			local ok, problem = pcall(function()
				rig = Avatar.Rig()
				description = Avatar.Load()
			end)
			if page.Parent == nil then
				return
			elseif not ok then
				clear(cards)
				text(cards, `{Games.Failed}\n{problem}`, 28, 16, 16, 494, 200, { TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				return
			end
			paintRig()
			draw()
			for _, mark in marks do -- the user may have been faster
				mark()
			end
			if shown == 0 then
				show(Avatar.Categories[1].pages[1])
			end
		end)
	end

	-- --- the settings ---
	local function openSettings()
		local screen = open("Settings")
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Settings" })
		local x = LEFT
		local function box(name: string): (Frame, TextLabel)
			local new = filled(page, x, 278, 394, 612, WHITE, 0.75)
			text(new, name, 42, 0, 612 - 120, 394, 50, { TextXAlignment = CENTER })
			x += 394 + 40
			return new, text(new, "", 96, 0, 150, 394, 120, { Name = "Amount", TextXAlignment = CENTER })
		end
		if Scenery.Has("City") then
			local new, state = box("Moving background")
			local switch = button(new, "Moving background", 0, 0, 394, 612)
			switch.BackgroundTransparency = 1
			state.Name = "State"
			local function say()
				state.Text = if context.moving() then "On" else "Off"
			end
			say()
			pressable(switch, 0, function()
				context.setMoving(not context.moving())
				say()
				paintWorld()
			end, function(on)
				new.BackgroundTransparency = if on then 0.5 else 0.75
			end)
		end
		local function volume(name: string, get: () -> number, set: (percent: number) -> ())
			local new, amount = box(name)
			slider(new, name, 40, 330, 314, 0, 100, 5, get, set, function(percent)
				return if percent > 0 then `{percent}%` else "Off"
			end, amount)
		end
		if tune then
			volume("Music", context.music, context.setMusic)
		end
		if effects.Click then
			volume("Sounds", context.sounds, context.setSounds)
		end
		context.focus(page)
	end

	-- --- the first page ---
	local PAGES: { [string]: (page: Frame) -> () } = { Home = home, Avatar = avatarPage, Games = games, Friends = friendsPage }
	local hub = push()
	local slots: { [string]: Frame } = {} -- where the tabs are
	local tabOf: { [GuiObject]: string } = {}
	function go(tab: string)
		while #screens > 1 do
			screens[#screens].back = nil -- all of it at once
			back(true)
		end
		play("Page")
		currentTab = tab
		paintTabs()
		onTabsChanged = nil
		for _, one in hub.hints do
			local old = hub.frame:FindFirstChild(one.does)
			if old then
				old:Destroy()
			end
		end
		table.clear(hub.hints)
		clear(body)
		if tab == "Home" and (tune or Scenery.Has("City") or Scenery.File("ButtonPress.mp3")) then -- nothing to set without
			hint(hub, "ButtonX", "Settings", openSettings)
		end
		PAGES[tab](body)
		enter(body, hub.frame)
	end

	local logo = art("logo")
	if logo then
		image(hub.frame, logo, LEFT, 40, 232, 56)
	else
		text(hub.frame, "ROBLOX", 60, LEFT, 40, 400, 56, { Font = BOLD })
	end
	local paints: { () -> () } = {}
	local x = LEFT
	for _, name in Console.Tabs do
		local wide = measure(name, 60, THIN).X + 20
		local slot = frame(hub.frame, x, 158, wide, 64, { Name = "Tab" })
		slots[name] = slot
		local tab = button(slot, name, 0, 0, wide, 64)
		tab.Text, tab.Font, tab.TextSize, tab.BackgroundTransparency = name, THIN, 60, 1
		tabOf[tab] = name
		local light = filled(tab, 0, 55, wide, 4, BLUE)
		light.Name, light.Visible = "Light", false
		local hot = false
		local function paint()
			tab.TextColor3 = if name == currentTab or hot then WHITE else FAINT
		end
		table.insert(paints, paint)
		pressable(tab, 0, function()
			onTabs = false
			if name ~= currentTab then
				go(name)
			elseif onTabsChanged then
				onTabsChanged()
			end
			context.focus(body)
		end, function(on)
			hot, light.Visible = on, on
			paint()
		end, nil, true)
		x += wide + 30
	end
	function paintTabs()
		for _, paint in paints do
			paint()
		end
	end
	body = frame(hub.frame, 0, TOP, Console.Size.X, Console.Size.Y - TOP, { Name = "Page" })
	local begun = false

	return {
		Content = content,
		Fit = function(width)
			scale.Scale = width / Console.Size.X
			content.Size = UDim2.fromOffset(width, width * Console.Size.Y / Console.Size.X)
		end,
		Go = function(tab)
			if not begun then -- not before: the world is large
				begun = true
				paintWorld()
				for name, file in EFFECTS do
					local id = Scenery.File(`{file}.mp3`)
					if id then
						effects[name] = make("Sound", { Name = file, SoundId = id }, content)
					end
				end
				if tune then
					startMusic(tune)
				end
			end
			onTabs = false
			go(if tab == "Editor" then "Avatar" else tab)
			if tab == "Editor" then
				openEditor()
			end
		end,
		Step = function(by)
			if #screens > 1 then
				return -- those have no tabs
			end
			local at = table.find(Console.Tabs, currentTab) or 1
			local to = Console.Tabs[(at - 1 + by) % #Console.Tabs + 1]
			go(to)
			context.focus(slots[to])
		end,
		Back = function()
			return back()
		end,
		Hint = function(key)
			return screens[#screens].hints[key]
		end,
		Sound = play,
		Focused = function(object)
			local name, before = if object then tabOf[object] else nil, if lit then tabOf[lit] else nil
			if name and not before and name ~= currentTab and slots[currentTab] then
				context.focus(slots[currentTab]) -- from the page, it goes to the tab of that
				return
			end
			local paint = if lit then lights[lit] else nil
			if paint and lit ~= object then
				paint(false)
			end
			lit = object
			paint = if object then lights[object] else nil
			if paint then
				paint(true)
			end
			if object and onTabs ~= (name ~= nil) then
				onTabs = name ~= nil
				if onTabsChanged then
					onTabsChanged()
				end
			end
			if name and name ~= currentTab then
				go(name)
			end
		end,
		Turn = function(by)
			local turn = screens[#screens].turn
			if turn then
				turn(by)
			end
			return turn ~= nil
		end,
		Destroy = function()
			if world then
				world.Destroy()
			end
			if listening then
				listening:Disconnect()
			end
		end,
	}
end

return Console
end)()

local Builder = (function()
-- Builds the instances and returns the ones the controller needs. No events, tweens or state in here.

local Theme = Config.Theme
local Size, Space = Theme.Size, Theme.Space

local Builder = {}

-- Sets props, then parents the children in the order given.
-- Colors are given by name and kept as attributes: the controller fills them in from the current theme.
-- So is Surface, for what a background image shows through: a "Card", or a "Row" that lies on one.
local function build<T>(instance: T, props: { [string]: any }, children: { Instance }?): T
	local target = instance :: any
	for name, value in props do
		if name == "Surface" or (type(value) == "string" and string.find(name, "Color")) then
			target:SetAttribute(name, value)
		else
			target[name] = value
		end
	end
	for order, child in children or {} do
		if child:IsA("GuiObject") then
			child.LayoutOrder = order
		end
		child.Parent = target
	end
	return instance
end

-- rounding: times the theme's radius
local function corner(rounding: number?): UICorner
	local instance = Instance.new("UICorner")
	instance:SetAttribute("Rounding", rounding or 1)
	return instance
end

local function border(): UIStroke
	return build(Instance.new("UIStroke"), { Color = "Border", ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function padding(vertical: number, horizontal: number): UIPadding
	return build(Instance.new("UIPadding"), {
		PaddingTop = UDim.new(0, vertical),
		PaddingBottom = UDim.new(0, vertical),
		PaddingLeft = UDim.new(0, horizontal),
		PaddingRight = UDim.new(0, horizontal),
	})
end

local function list(gap: number, props: { [string]: any }?): UIListLayout
	local layout = build(Instance.new("UIListLayout"), {
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return build(layout, props or {})
end

local function frame(props: { [string]: any }, children: { Instance }?): Frame
	return build(build(Instance.new("Frame"), { BackgroundTransparency = 1, BorderSizePixel = 0 }), props, children)
end

local function textProps(): { [string]: any }
	return {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Theme.Font,
		TextSize = Theme.TextSize.Body,
		TextColor3 = "Text",
		TextXAlignment = Enum.TextXAlignment.Left,
	}
end

local function label(props: { [string]: any }, children: { Instance }?): TextLabel
	return build(build(Instance.new("TextLabel"), textProps()), props, children)
end

local function button(props: { [string]: any }, children: { Instance }?): TextButton
	local base = build(build(Instance.new("TextButton"), textProps()), { AutoButtonColor = false, Text = "" })
	return build(base, props, children)
end

-- A bordered box: buttons, chips, dropdowns, text boxes
local function boxed(props: { [string]: any }): { [string]: any }
	local merged: { [string]: any } = {
		BackgroundTransparency = 0,
		BackgroundColor3 = "Input",
		Size = UDim2.new(1, 0, 0, Size.Control),
	}
	for name, value in props do
		merged[name] = value
	end
	return merged
end

local function line(size: UDim2, position: UDim2?): Frame
	return frame({
		BackgroundTransparency = 0,
		BackgroundColor3 = "Border",
		Size = size,
		Position = position or UDim2.new(),
	})
end

local function textBox(props: { [string]: any }): TextBox
	local base = build(build(Instance.new("TextBox"), textProps()), boxed({
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		PlaceholderColor3 = "Muted",
		Text = "",
	}))
	return build(base, props, { corner(), border(), padding(0, Space.Page) })
end

type Shell = {
	Gui: ScreenGui,
	Root: Frame, -- as large as the ScreenGui, with all of it. In VR it can be on a board of its own, see VR.Board
	Dim: TextButton,
	Handle: TextButton,
	Drawer: TextButton,
	Image: ImageLabel, -- behind all of it
	Scale: UIScale,
	Header: Frame,
	Title: TextLabel,
	Status: TextLabel,
	Tip: TextLabel,
	Minimize: TextButton,
	Fade: TextButton,
	Panes: TextButton,
	Full: TextButton,
	Close: TextButton,
	Search: Frame,
	Query: TextBox,
	NoMatches: TextLabel,
	Ring: Frame,
	RingStroke: UIStroke,
	Toasts: Frame,
	Overlays: Frame,
	OverlayList: UIListLayout,
	GuideX: Frame, -- what a dragged overlay lines up with: from top to bottom, and from left to right
	GuideY: Frame,
	Main: Frame,
	Hints: Frame,
	Fader: CanvasGroup,
	FaderPadding: UIPadding,
	Grip: TextButton,
	GripLine: Frame,
	Mover: TextButton,
	MoverLine: Frame,
	Corner: TextButton,
	Tabs: ScrollingFrame,
	TabList: UIListLayout,
	TabPadding: UIPadding,
	Divider: Frame,
	Pages: Frame,
	Scroll: ScrollingFrame,
	List: UIListLayout,
	Cover: Frame,
	Veil: Frame, -- over all that is in the drawer
}

local function scroller(name: string, children: { Instance }): ScrollingFrame
	return build(Instance.new("ScrollingFrame"), {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = Size.Scrollbar,
		ScrollBarImageColor3 = "Track",
		Selectable = false,
	}, children)
end

local function windowButton(name: string, icon: string): TextButton
	return button({
		Name = name,
		Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = icon,
	}, { corner() })
end

-- A triangle in the bottom right corner, to resize something: the gradient hides the half above the diagonal
local function cornerGrip(name: string): TextButton
	return button({
		Name = name,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Muted",
		Selectable = false,
		ZIndex = 5,
	}, {
		build(Instance.new("UIGradient"), {
			Rotation = 45,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 1),
				NumberSequenceKeypoint.new(0.501, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
end

-- For hints next to each other
local function wrapping(alignment: Enum.HorizontalAlignment): UIListLayout
	return list(Space.Row, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = alignment,
		Wraps = true,
	})
end

-- One hint: the keys, then what they do
function Builder.Hint(): Frame
	return frame({
		Name = "Hint",
		Size = UDim2.fromOffset(0, Size.Hints),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		list(Space.Tiny, {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
end

function Builder.Word(text: string, color: string): TextLabel
	return label({
		Name = "Word",
		AutomaticSize = Enum.AutomaticSize.XY,
		Font = if color == "Text" then Theme.FontBold else Theme.Font,
		TextColor3 = color,
		TextSize = Theme.TextSize.Small,
		Text = text,
	})
end

function Builder.Picture(): ImageLabel
	return build(Instance.new("ImageLabel"), {
		Name = "Picture",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
end

-- Sizes and positions that depend on the layout (which edge, where the tabs go) are the controller's: see applyLayout
-- Below a window in VR, to move it with the laser
local function newMover(): (TextButton, Frame)
	local moverLine = frame({
		Name = "Line",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Size.MoverLine.X, Size.MoverLine.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Muted",
	}, { build(Instance.new("UICorner"), { CornerRadius = UDim.new(1, 0) }) })
	return button({
		Name = "Mover",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(Size.MoverLine.X + Size.Mover, Size.Mover),
		Selectable = false,
		ZIndex = 3,
	}, { moverLine }),
		moverLine
end

function Builder.Shell(title: string, showHints: boolean, showSearch: boolean): Shell
	local dim = button({
		Name = "Dim",
		-- Oversized: the ScreenGui stops below the Roblox top bar, the dimming shouldn't
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		BackgroundColor3 = "Dim",
		Selectable = false,
		Visible = false,
		ZIndex = 1,
	})

	local handle = button(boxed({
		Name = "Handle",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Size.HandleMargin, 0, Size.HandleMargin),
		Size = UDim2.fromOffset(0, Size.Handle),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		Text = string.upper(title),
		ZIndex = 2,
	}), { corner(), border(), padding(0, Space.Row) })

	local minimize, fade, full = windowButton("Minimize", "–"), windowButton("Fade", "◊"), windowButton("Full", "■")
	local panes = windowButton("Panes", "||")
	local close = windowButton("Close", "×")
	close.Modal = true -- frees the mouse in first person and shift lock while the drawer is open
	local buttons = list(Space.Tiny, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	local buttonsWidth = Size.CloseButton * 5 + Space.Tiny * 4

	local status = label({
		Name = "Status",
		Position = UDim2.fromOffset(Space.Row, Size.Header - Theme.TextSize.Small),
		Size = UDim2.new(1, -Space.Row * 2, 0, Theme.TextSize.Small + 2),
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	local heading = label({
		Name = "Title",
		Position = UDim2.fromOffset(Space.Row, 0), -- its size: applyLayout
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Title,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = title,
	})
	local header = frame({
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Size.Header),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
	}, {
		heading,
		frame({
			Name = "Buttons",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -Space.Page, 0, 0),
			Size = UDim2.new(0, buttonsWidth, 0, Size.Header),
		}, { buttons, minimize, fade, panes, full, close }),
		status,
		line(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)),
	})

	local tabList = list(Space.Tiny)
	local barPadding = (Size.TabBar - Size.Tab.X) / 2
	local tabPadding = padding(barPadding, barPadding)
	local tabs = scroller("Tabs", { tabList, tabPadding })
	tabs.ScrollBarThickness = 2
	local pageList = list(Space.Small)
	local scroll = scroller("Scroll", { padding(Space.Page, Space.Page), pageList })

	-- Fading this out over the page is the page's fade-in. A CanvasGroup would do it too, but it blurs text on low graphics settings.
	local cover = frame({
		Name = "Cover",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = "Background",
		ZIndex = 2,
	})
	local noMatches = label({
		Name = "NoMatches",
		Size = UDim2.new(1, 0, 0, Size.Search),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = "Muted",
		Text = "No matches",
		Visible = false,
	})
	local pages = frame({ Name = "Pages" }, { scroll, noMatches, cover })
	local divider = line(UDim2.new())

	local hintHeight = if showHints then Size.Hints else 0
	-- Its second line is cut off, so what doesn't fit isn't there at all
	local hints = frame({
		Name = "Hints",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, hintHeight),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
		ClipsDescendants = true,
		Visible = showHints,
	}, { padding(0, Space.Row), wrapping(Enum.HorizontalAlignment.Right) })

	local query = textBox({ Name = "Query", PlaceholderText = "Search…" })
	local searchHeight = if showSearch then Size.Search else 0
	local search = frame({
		Name = "Search",
		Size = UDim2.new(1, 0, 0, searchHeight), -- its place and Main's: applyLayout
		Visible = showSearch,
	}, {
		frame({ Name = "Inset", Size = UDim2.fromScale(1, 1) }, { padding(Space.Small, Space.Page), query }),
		line(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)),
	})
	local main = frame({
		Name = "Main",
	}, { tabs, divider, pages })

	-- What resizes it: a drawer's inner edge, a floating window's bottom right corner.
	local gripLine = frame({ Name = "Line", BackgroundColor3 = "Accent" })
	local grip = button({ Name = "Grip", Selectable = false, ZIndex = 5 }, { gripLine })
	local resizeCorner = cornerGrip("Corner")
	local mover, moverLine = newMover()
	mover.Visible = false

	-- Lies over the control a gamepad is on
	local ringStroke = border()
	ringStroke.Thickness = Size.Ring
	local ring = frame({ Name = "Ring", BackgroundColor3 = "Accent", Visible = false, ZIndex = 6 }, { corner(), ringStroke })

	local veil = frame({ Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = "Background", ZIndex = 7 })
	local image = build(Instance.new("ImageLabel"), {
		Name = "Image",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		TileSize = UDim2.fromOffset(Size.ImageTile, Size.ImageTile),
		Visible = false,
		ZIndex = 0,
	})
	local scale = Instance.new("UIScale")
	local drawer = button({ -- a button, because clicks go through a Frame to Dim behind it, even an Active one
		Name = "Drawer",
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		Selectable = false,
		Visible = false,
		ZIndex = 3,
	}, {
		scale,
		border(),
		image,
		header,
		search,
		main,
		hints,
		grip,
		resizeCorner,
		veil,
		ring,
	})
	-- Holds the drawer only while fading is on, because a CanvasGroup can blur text on low graphics settings
	local faderPadding = Instance.new("UIPadding")
	local fader = build(Instance.new("CanvasGroup"), {
		Name = "Fader",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, { faderPadding })

	local toasts = frame({
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Size.ToastMargin, 0, Size.ToastMargin),
		Size = UDim2.new(0, Size.Toast, 1, -Size.ToastMargin * 2),
		ZIndex = 5,
	}, { list(Space.Small, { VerticalAlignment = Enum.VerticalAlignment.Bottom }) })
	local overlayList = list(Space.Small)
	local overlays = frame({
		Name = "Overlays",
		Position = UDim2.fromOffset(Size.HandleMargin, Size.HandleMargin),
		Size = UDim2.new(1, -Size.HandleMargin * 2, 1, -Size.HandleMargin * 2),
		ZIndex = 2,
	}, { overlayList })

	local function guide(name: string, size: UDim2): Frame
		return frame({
			Name = name,
			Size = size,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Accent",
			Visible = false,
			ZIndex = 4,
		})
	end
	local guideX, guideY = guide("GuideX", UDim2.new(0, 1, 1, 0)), guide("GuideY", UDim2.new(1, 0, 0, 1))

	local tip = label({
		Name = "Tip",
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextSize = Theme.TextSize.Small,
		TextWrapped = true,
		Visible = false,
		ZIndex = 8,
	}, {
		corner(),
		border(),
		padding(Space.Tiny, Space.Small),
		build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.Tip, math.huge) }),
	})

	local root = frame({ Name = "Root", Size = UDim2.fromScale(1, 1) }, { dim, overlays, handle, fader, drawer, mover, guideX, guideY, toasts, tip })
	local gui = build(Instance.new("ScreenGui"), {
		Name = `DrawerUI_{title}`,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ClipToDeviceSafeArea = false, -- lets the dimming reach under a phone's notch
		DisplayOrder = 100,
	}, { root })

	return {
		Gui = gui,
		Root = root,
		Dim = dim,
		Handle = handle,
		Drawer = drawer,
		Image = image,
		Scale = scale,
		Header = header,
		Title = heading,
		Status = status,
		Tip = tip,
		Minimize = minimize,
		Fade = fade,
		Panes = panes,
		Full = full,
		Close = close,
		Search = search,
		Query = query,
		NoMatches = noMatches,
		Ring = ring,
		RingStroke = ringStroke,
		Toasts = toasts,
		Overlays = overlays,
		OverlayList = overlayList,
		GuideX = guideX,
		GuideY = guideY,
		Main = main,
		Hints = hints,
		Fader = fader,
		FaderPadding = faderPadding,
		Grip = grip,
		GripLine = gripLine,
		Mover = mover,
		MoverLine = moverLine,
		Corner = resizeCorner,
		Tabs = tabs,
		TabList = tabList,
		TabPadding = tabPadding,
		Divider = divider,
		Pages = pages,
		Scroll = scroll,
		List = pageList,
		Cover = cover,
		Veil = veil,
	}
end

-- Pane: holds the card while sections are side by side, each scrolling on its own
type Card = { Card: Frame, Stroke: UIStroke, Pane: ScrollingFrame, Heading: TextButton, Arrow: TextLabel }

-- One section. heading: "" for the one above the tabs
function Builder.Card(name: string, heading: string): Card
	local arrow = label({
		Name = "Arrow",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	local head = button({
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, Size.Control),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		Text = heading,
		Visible = heading ~= "",
	}, { padding(0, Space.Row), arrow })
	local stroke = border()
	local card = frame({
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
	}, { corner(1.5), stroke, list(0), head })
	local pane = scroller(`{name} pane`, { padding(1, 1) }) -- 1: room for the card's border
	return { Card = card, Stroke = stroke, Pane = pane, Heading = head, Arrow = arrow }
end

-- Picture and Caption: instead of the button's text, while an icon theme has a picture for it
type Tab = {
	Button: TextButton,
	Mark: Frame,
	Picture: ImageLabel,
	Caption: TextLabel,
	Section: Card,
	HeadPicture: ImageLabel,
	HeadPadding: UIPadding,
}

function Builder.Tab(name: string): Tab
	local mark = frame({ Name = "Mark", BackgroundColor3 = "Accent" })
	local tabButton = button({
		Name = name,
		Text = name,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, { corner(), mark })
	local picture, caption_ = Builder.Picture(), Builder.Word(name, "Muted")
	caption_.Visible = false
	caption_.AutomaticSize = Enum.AutomaticSize.None -- its size depends on that of the tab
	caption_.TextTruncate = Enum.TextTruncate.AtEnd
	frame({ Name = "Themed", Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = tabButton }, {
		list(Space.Small, {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		picture,
		caption_,
	})

	local section = Builder.Card(name, string.upper(name))
	local headPicture = Builder.Picture()
	headPicture.AnchorPoint = Vector2.new(0, 0.5)
	headPicture.Parent = section.Heading
	return {
		Button = tabButton,
		Mark = mark,
		Picture = picture,
		Caption = caption_,
		Section = section,
		HeadPicture = headPicture,
		HeadPadding = section.Heading:FindFirstChildOfClass("UIPadding") :: UIPadding,
	}
end

-- One control's slot in a card: a divider, the row itself, and a cover that greys it out while it's disabled
type Slot = { Root: Frame, Cover: TextButton }

-- side: it sits in a row next to others, where all but the first have the divider on their left
function Builder.Slot(row: GuiObject, side: boolean, first: boolean): Slot
	local cover = button({ -- a button, so clicks stop here
		Name = "Disabled",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = "Card",
		BackgroundTransparency = Theme.DisabledTransparency,
		Selectable = false,
		Visible = false,
		ZIndex = 2,
	})
	local divider = line(if side then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1))
	divider.Visible = not (side and first)
	local root = frame({
		Name = row.Name,
		Size = if side then UDim2.fromOffset(Size.RowItem, 0) else UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { row, divider, cover })
	return { Root = root, Cover = cover }
end

local function rowProps(name: string): { [string]: any }
	return {
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Row",
	}
end

-- A control's name; reserved: the width of what sits to its right
local function caption(name: string, reserved: number?): TextLabel
	return label({
		Name = "Label",
		Size = UDim2.new(1, -(reserved or 0), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Text = name,
	})
end

-- Label on top, control below
local function column(name: string, children: { Instance }): Frame
	local all: { Instance } = { padding(Space.Page, Space.Row), list(Space.Small) }
	table.move(children, 1, #children, #all + 1, all)
	return frame(rowProps(name), all)
end

local function sideBySide(): UIListLayout
	return list(Space.Small, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
end

-- Whether a point on the screen is on it
function Builder.Covers(object: GuiObject, point: Vector3): boolean
	local low = object.AbsolutePosition
	local high = low + object.AbsoluteSize
	return point.X >= low.X and point.X <= high.X and point.Y >= low.Y and point.Y <= high.Y
end

-- The bar below the menu in VR, see Dashboard.luau
type Dashboard = { Frame: TextButton, Time: TextLabel, Date: TextLabel, Close: TextButton, Apps: Frame, Mover: TextButton, MoverLine: Frame }

function Builder.Dashboard(): Dashboard
	local time = label({ Name = "Time", Size = UDim2.new(1, 0, 0.6, 0), Font = Theme.FontBold, TextSize = Theme.TextSize.Clock, TextYAlignment = Enum.TextYAlignment.Bottom })
	local date = label({ Name = "Date", Size = UDim2.new(1, 0, 0.4, 0), Position = UDim2.fromScale(0, 0.6), TextColor3 = "Muted", TextSize = Theme.TextSize.Small, TextYAlignment = Enum.TextYAlignment.Top })
	local close = windowButton("Close", "×")
	close.AnchorPoint, close.Position = Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5)
	local apps = frame({ Name = "Apps", Size = UDim2.fromScale(1, 1) }, {
		list(Space.Small, {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	-- A button, so that a click on it doesn't reach what is behind it
	local whole = button({
		Name = "Dashboard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Size.Dashboard.X, Size.Dashboard.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
	}, { corner(4), border(), padding(Space.Small, Space.Row * 2), time, date, close, apps })
	local mover, moverLine = newMover()
	mover.Position = UDim2.new(0.5, 0, 0.5, Size.Dashboard.Y / 2)
	return { Frame = whole, Time = time, Date = date, Close = close, Apps = apps, Mover = mover, MoverLine = moverLine }
end

-- Opens an app, on that bar. It gets wider with them.
function Builder.App(bar: Dashboard, name: string, icon: string): TextButton
	local app = button({
		Name = name,
		Text = name,
		Size = UDim2.fromOffset(Size.App.X, Size.App.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		TextColor3 = "Muted",
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, {
		corner(),
		padding(Space.Tiny, Space.Tiny),
		label({ Name = "Icon", Text = icon, Size = UDim2.new(1, 0, 1, -Theme.TextSize.Small), TextSize = Theme.TextSize.Clock, TextXAlignment = Enum.TextXAlignment.Center }),
	})
	app.Parent = bar.Apps
	local count = 0
	for _, child in bar.Apps:GetChildren() do
		count += if child:IsA("TextButton") then 1 else 0
	end
	local wide = 2 * (Size.DashboardEnds + Space.Row * 2) + count * (Size.App.X + Space.Small)
	bar.Frame.Size = UDim2.fromOffset(math.max(Size.Dashboard.X, wide), Size.Dashboard.Y)
	return app
end

-- A window beside the menu in VR, for one more tab
type Side = { Frame: TextButton, Scale: UIScale, Title: TextLabel, Close: TextButton, List: ScrollingFrame, Mover: TextButton, MoverLine: Frame }

function Builder.Side(): Side
	local title = label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, -(Size.CloseButton + Space.Page * 2) * 2, 1, 0),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	local close = windowButton("Close", "×")
	close.AnchorPoint, close.Position, close.Visible = Vector2.new(1, 0.5), UDim2.new(1, -Space.Page, 0.5, 0), false
	local cards = scroller("List", { padding(Space.Page, Space.Page), list(Space.Small) })
	cards.Position, cards.Size = UDim2.fromOffset(0, Size.Header), UDim2.new(1, 0, 1, -Size.Header)
	local scale = Instance.new("UIScale")
	local whole = button({
		Name = "Side",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		ClipsDescendants = true,
	}, { corner(), border(), scale, frame({ Name = "Header", Size = UDim2.new(1, 0, 0, Size.Header) }, { title, close }), cards })
	local mover, moverLine = newMover()
	return { Frame = whole, Scale = scale, Title = title, Close = close, List = cards, Mover = mover, MoverLine = moverLine }
end

-- A window of its own on the screen, next to the menu
type Window = Side & { Corner: TextButton }

function Builder.Window(name: string): Window
	local side = Builder.Side()
	local grip = cornerGrip("Corner")
	side.Frame.Name, side.Frame.Visible, side.Frame.ZIndex = name, false, 5
	side.Title.Text, side.Close.Visible, side.List.Visible = name, true, false
	grip.Parent = side.Frame
	return {
		Frame = side.Frame, Scale = side.Scale, Title = side.Title, Close = side.Close, List = side.List,
		Mover = side.Mover, MoverLine = side.MoverLine, Corner = grip,
	}
end

-- One key of the keyboard on the screen. width: in keys. text: what it writes, or says. upper: with Shift
type KeySpec = { width: number, text: string, upper: string?, does: string?, button: string? }
type Keycap = { Button: TextButton, Main: TextLabel, Small: TextLabel, Hint: Frame }
type Keyboard = { Frame: TextButton, Mover: TextButton, MoverLine: Frame, Text: TextLabel, Rows: { { Keycap } } }

function Builder.Keyboard(rows: { { KeySpec } }): Keyboard
	local text = label({ Name = "Text", Size = UDim2.new(1, -Space.Row * 2, 0, Size.KeyText), Position = UDim2.fromOffset(Space.Row, 0), ClipsDescendants = true })
	local keys = frame({ Name = "Keys", Size = UDim2.new(1, -Space.Small, 1, -Size.KeyText - Space.Tiny), Position = UDim2.fromOffset(Space.Tiny, Size.KeyText) })
	local made: { { Keycap } } = {}
	for index, row in rows do
		local caps: { Keycap } = {}
		local wide, x = 0, 0
		for _, spec in row do
			wide += spec.width
		end
		for _, spec in row do
			local letter = string.find(spec.text, "^%a$") ~= nil
			local small = label({
				Name = "Small",
				Size = UDim2.new(1, 0, 0, Theme.TextSize.Small),
				Position = UDim2.fromOffset(0, Space.Tiny),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = "Muted",
				TextSize = Theme.TextSize.Small,
				Text = if letter then "" else spec.upper or "",
			})
			local main = label({
				Name = "Main",
				Size = UDim2.new(1, 0, 1, if small.Text == "" then 0 else -Space.Row),
				Position = UDim2.fromOffset(0, if small.Text == "" then 0 else Space.Row),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextSize = if spec.does then Theme.TextSize.Body else Theme.TextSize.Key,
				Text = spec.text,
			})
			local hint = frame({
				Name = "Hint",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, Space.Tiny, 0.5, 0),
				Size = UDim2.fromOffset(0, Size.Hints),
				AutomaticSize = Enum.AutomaticSize.X,
			})
			local cap = button({
				Name = spec.does or spec.text,
				Position = UDim2.new(x / wide, Size.KeyGap / 2, (index - 1) / #rows, Size.KeyGap / 2),
				Size = UDim2.new(spec.width / wide, -Size.KeyGap, 1 / #rows, -Size.KeyGap),
				BackgroundTransparency = 0,
				BackgroundColor3 = if spec.does then "Background" else "Card",
			}, { corner(), small, main, hint })
			cap.Parent = keys
			x += spec.width
			table.insert(caps, { Button = cap, Main = main, Small = small, Hint = hint })
		end
		table.insert(made, caps)
	end
	-- A button, so that a click between the keys doesn't reach what is behind it
	local whole = button({
		Name = "Keyboard",
		Size = UDim2.new(1, -Size.KeyboardMargin * 2, 0, Size.Keyboard.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Track",
		Visible = false,
		ZIndex = 50,
	}, { corner(1.5), build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.Keyboard.X, math.huge) }), text, keys })
	local mover, moverLine = newMover()
	mover.Position = UDim2.new(0.5, 0, 0.5, Size.Keyboard.Y / 2)
	return { Frame = whole, Mover = mover, MoverLine = moverLine, Text = text, Rows = made }
end

-- Marks a favorite. It fits in the margin left of a control. White, so that the emoji keeps its own color.
function Builder.Star(): TextButton
	return build(Instance.new("TextButton"), {
		Name = "Favorite",
		Size = UDim2.fromOffset(Space.Row, Size.Control),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Selectable = false,
		Font = Theme.Font,
		TextSize = Theme.TextSize.Star,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "⭐",
		Visible = false,
		ZIndex = 3, -- over the cover of a disabled one
	})
end

type Group = { Row: Frame, Heading: TextButton, Label: TextLabel, Arrow: TextLabel, Body: Frame }

-- Controls under a heading that folds them away
function Builder.Group(name: string): Group
	local text = label({
		Name = "Label",
		Size = UDim2.new(1, -Space.Page * 2, 1, 0),
		Font = Theme.FontBold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local arrow = label({
		Name = "Arrow",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local heading = button({
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, Size.Control),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Row",
	}, { padding(0, Space.Row), text, arrow })
	local inset = padding(0, 0)
	inset.PaddingLeft = UDim.new(0, Space.Row) -- so one can see what is in it
	local body = frame({
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { inset, list(0) })
	local row = frame({
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { list(0), heading, body })
	return { Row = row, Heading = heading, Label = text, Arrow = arrow, Body = body }
end

-- Controls side by side; they share the width, and wrap when it is too narrow
function Builder.Row(): Frame
	return frame({
		Name = "Row",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		list(0, {
			FillDirection = Enum.FillDirection.Horizontal,
			Wraps = true,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			ItemLineAlignment = Enum.ItemLineAlignment.Stretch,
		}),
	})
end

function Builder.Text(): TextLabel
	return label({
		Name = "Text",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = "Muted",
		TextSize = Theme.TextSize.Small,
	}, { padding(Space.Page, Space.Row) })
end

type Toggle = { Row: TextButton, Track: Frame, Knob: Frame }

function Builder.Toggle(name: string): Toggle
	local knob = frame({
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(Size.Knob, Size.Knob),
		BackgroundTransparency = 0,
	}, { corner() })
	local track = frame({
		Name = "Track",
		Size = UDim2.fromOffset(Size.Switch.X, Size.Switch.Y),
		BackgroundTransparency = 0,
	}, { corner(), border(), knob })
	local row = button(rowProps(name), {
		padding(Space.Page, Space.Row),
		sideBySide(),
		caption(name, Size.Switch.X + Space.Small),
		track,
	})
	return { Row = row, Track = track, Knob = knob }
end

local function valueBox(name: string?, width: number?): TextBox
	return build(build(Instance.new("TextBox"), textProps()), boxed({
		Name = name or "Value",
		Size = UDim2.fromOffset(width or Size.ValueBox.X, Size.ValueBox.Y),
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
	}), { corner(), border() })
end

local function optionButton(option: string): TextButton
	return button(
		boxed({ Name = option, Text = option, TextTruncate = Enum.TextTruncate.AtEnd }),
		{ corner(), border(), padding(0, Space.Page) }
	)
end

local function chipRow(texts: { string }): (Frame, { TextButton })
	local buttons: { TextButton } = {}
	local children: { Instance } = {
		list(Space.Tiny, { FillDirection = Enum.FillDirection.Horizontal, Wraps = true }),
	}
	for _, text in texts do
		local chip = optionButton(text)
		chip.Size = UDim2.fromOffset(0, Size.CloseButton)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.TextTruncate = Enum.TextTruncate.None
		table.insert(buttons, chip)
		table.insert(children, chip)
	end
	local chips = frame({
		Name = "Chips",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = #texts > 0,
	}, children)
	return chips, buttons
end

type Bar = { Hit: TextButton, Fill: Frame, Thumb: Frame }

local function thumbOf(name: string): Frame
	return frame({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(Size.SliderThumb.X, Size.SliderThumb.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Text",
		ZIndex = 2,
	}, { corner() })
end

local function bar(): Bar
	local fill = frame({ Name = "Fill", BackgroundTransparency = 0, BackgroundColor3 = "Accent" })
	local thumb = thumbOf("Thumb")
	local hit = button({
		Name = "Hit",
		Size = UDim2.new(1, 0, 0, Size.SliderHit),
		Selectable = false, -- a gamepad edits the number box instead
	}, {
		frame({
			Name = "Track",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, Size.SliderTrack),
			BackgroundTransparency = 0,
			BackgroundColor3 = "Track",
		}, { fill }),
		thumb,
	})
	return { Hit = hit, Fill = fill, Thumb = thumb }
end

local function lineOf(children: { Instance }): Frame
	table.insert(children, 1, sideBySide())
	return frame({ Name = "Top", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y }, children)
end

type Slider = { Row: Frame, Value: TextBox, Bar: Bar, Presets: { TextButton } }

function Builder.Slider(name: string, presets: { string }): Slider
	local value, slider = valueBox(), bar()
	local top = lineOf({ caption(name, Size.ValueBox.X + Space.Small), value })
	local chips, buttons = chipRow(presets)
	return { Row = column(name, { top, slider.Hit, chips }), Value = value, Bar = slider, Presets = buttons }
end

-- Two of each: the low end, then the high one
type Range = { Row: Frame, Bar: Bar, Values: { TextBox }, Thumbs: { Frame } }

function Builder.Range(name: string): Range
	local from, to, slider = valueBox("From", Size.RangeBox), valueBox("To", Size.RangeBox), bar()
	local high = thumbOf("HighThumb")
	high.Parent = slider.Hit
	local top = lineOf({ caption(name, 2 * (Size.RangeBox + Space.Small)), from, to })
	return { Row = column(name, { top, slider.Hit }), Bar = slider, Values = { from, to }, Thumbs = { slider.Thumb, high } }
end

local function colorPicker(): Frame
	return frame({
		Name = "Picker",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, { list(Space.Tiny) })
end

-- The bars of a picker: hue, saturation and brightness
function Builder.PickerBars(picker: Frame): { Bar }
	local bars: { Bar } = {}
	for index, part in { "Hue", "Saturation", "Brightness" } do
		local text = label({
			Name = "Part",
			Size = UDim2.new(1, 0, 0, Theme.TextSize.Small),
			TextSize = Theme.TextSize.Small,
			TextColor3 = "Muted",
			Text = part,
			LayoutOrder = index * 2,
		})
		local slider = bar()
		slider.Hit.Name = part
		slider.Hit.LayoutOrder = index * 2 + 1
		text.Parent, slider.Hit.Parent = picker, picker
		table.insert(bars, slider)
	end
	return bars
end

local function swatchButton(): TextButton
	return button({
		Name = "Swatch",
		Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton),
		BackgroundTransparency = 0,
	}, { corner(), border() })
end

type Color = { Row: Frame, Value: TextBox, Swatch: TextButton, Picker: Frame }

function Builder.Color(name: string): Color
	local value = valueBox()
	local swatch = swatchButton()
	local picker = colorPicker()
	local top = lineOf({ caption(name, Size.ValueBox.X + Size.CloseButton + Space.Small * 2), value, swatch })
	return { Row = column(name, { top, picker }), Value = value, Swatch = swatch, Picker = picker }
end

-- Click a swatch and its color opens below, with Remove; + adds one
type Palette = {
	Row: Frame,
	Swatches: Frame,
	Add: TextButton,
	Picker: Frame,
	Value: TextBox,
	Remove: TextButton,
}

-- Delete shows while the mouse is on it
function Builder.Swatch(): (TextButton, TextButton)
	local swatch = swatchButton()
	local delete = button({
		Name = "Delete",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "×",
		Selectable = false,
		Visible = false,
		ZIndex = 2,
	}, { corner() })
	delete.Parent = swatch
	return swatch, delete
end

function Builder.Palette(name: string): Palette
	local add = optionButton("+")
	add.Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton)
	add.LayoutOrder = 1000 -- after the swatches
	local swatches = frame({
		Name = "Swatches",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { list(Space.Tiny, { FillDirection = Enum.FillDirection.Horizontal, Wraps = true }) })
	add.Parent = swatches
	local picker = colorPicker()
	local value, remove = valueBox(), optionButton("Remove")
	remove.Size = UDim2.fromOffset(Size.ValueBox.X, Size.ValueBox.Y)
	local edit = lineOf({ value, remove })
	edit.Parent = picker
	return {
		Row = column(name, { caption(name), swatches, picker }),
		Swatches = swatches,
		Add = add,
		Picker = picker,
		Value = value,
		Remove = remove,
	}
end

type Keybind = { Row: Frame, Button: TextButton, Pictures: Frame } -- Pictures: of gamepad buttons, instead of the text

function Builder.Keybind(name: string): Keybind
	local key = button(boxed({
		Name = "Key",
		Size = UDim2.fromOffset(Size.NamedTab, Size.CloseButton),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}), { corner(), border() })
	local pictures = frame({
		Name = "Pictures",
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Visible = false,
		Parent = key,
	}, { wrapping(Enum.HorizontalAlignment.Center) })
	return {
		Row = column(name, { lineOf({ caption(name, Size.NamedTab + Space.Small), key }) }),
		Button = key,
		Pictures = pictures,
	}
end

local function speakerButton(size: number): TextButton
	return button(boxed({ Name = "Preview", Text = "🔊", Size = UDim2.fromOffset(size, size) }), { corner(), border() })
end

-- For a list of sounds. Slider: its row is the dropdown's
type Dropdown = { Row: Frame, Button: TextButton, Menu: Frame, Slider: Slider?, Speaker: TextButton?, Label: TextLabel? }

function Builder.Dropdown(name: string, withSlider: boolean): Dropdown
	local menu = frame({
		Name = "Menu",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, { list(Space.Tiny) })
	local current = optionButton("Current")
	if not withSlider then
		return { Row = column(name, { caption(name), current, menu }), Button = current, Menu = menu }
	end
	local speaker, value, slider = speakerButton(Size.ValueBox.Y), valueBox(nil, Size.SideValue), bar()
	slider.Hit.Size = UDim2.fromOffset(Size.SideSlider, Size.SliderHit)
	-- One line, or most names would take three
	local text = label({
		Name = "Label",
		Size = UDim2.new(1, -(Size.ValueBox.Y + Size.SideSlider + Size.SideValue + 3 * Space.Small), 0, Size.ValueBox.Y),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local top = lineOf({ text, speaker, slider.Hit, value })
	local row = column(name, { top, current, menu })
	return {
		Row = row,
		Button = current,
		Menu = menu,
		Slider = { Row = row, Value = value, Bar = slider, Presets = {} },
		Speaker = speaker,
		Label = text,
	}
end

Builder.Option = optionButton

-- Goes on the right end of an option
function Builder.Speaker(on: TextButton): TextButton
	local inset = on:FindFirstChildOfClass("UIPadding") :: UIPadding
	inset.PaddingRight = UDim.new(0, Size.Control) -- keeps the text off it
	local speaker = speakerButton(Size.Control - 2 * Space.Tiny)
	speaker.AnchorPoint = Vector2.new(0, 0.5)
	speaker.Position = UDim2.new(1, Space.Tiny, 0.5, 0)
	speaker.Parent = on
	return speaker
end

type Chips = { Row: Frame, Options: { TextButton } }

function Builder.Chips(name: string, options: { string }): Chips
	local chips, buttons = chipRow(options)
	return { Row = column(name, { caption(name), chips }), Options = buttons }
end

type Textbox = { Row: Frame, Box: TextBox }

-- rows: more than one makes it that tall; it grows with longer text
function Builder.Textbox(name: string, placeholder: string?, rows: number): Textbox
	local box = textBox({ Name = "Box", PlaceholderText = placeholder or "" })
	if rows > 1 then
		box.MultiLine = true
		box.TextWrapped = true
		box.TextYAlignment = Enum.TextYAlignment.Top
		box.Size = UDim2.new(1, 0, 0, rows * Size.TextLine + Space.Small * 2)
		box.AutomaticSize = Enum.AutomaticSize.Y
		local inset = box:FindFirstChildOfClass("UIPadding") :: UIPadding
		inset.PaddingTop, inset.PaddingBottom = UDim.new(0, Space.Small), UDim.new(0, Space.Small)
	end
	return { Row = column(name, { caption(name), box }), Box = box }
end

local function dark(name: string, children: { Instance }): ScrollingFrame
	local lines = scroller(name, children)
	lines.Size = UDim2.new(1, 0, 0, Size.Log)
	lines.BackgroundTransparency = 0
	lines.BackgroundColor3 = Theme.Log.Background
	return lines
end

-- A dark box like the log, for any text. The controller sets its height.
type Box = { Row: Frame, List: ScrollingFrame, Text: TextLabel }

function Builder.Box(name: string): Box
	local text = Builder.LogLine("")
	text.RichText = false
	text.Name = "Content"
	local lines = dark("Lines", { padding(Space.Small, Space.Page), text })
	return { Row = column(name, { caption(name), lines }), List = lines, Text = text }
end

type Log = { Row: Frame, Filter: TextBox, Copy: TextButton, Clear: TextButton, List: ScrollingFrame }

function Builder.Log(version: string): Log
	local filter = textBox({ Name = "Filter", PlaceholderText = "Filter logs…" })
	local copy, clear = optionButton("Copy"), optionButton("Clear")
	for _, action in { copy, clear } do
		action.Size = UDim2.fromOffset(0, Size.Control)
		action.AutomaticSize = Enum.AutomaticSize.X
		action.TextTruncate = Enum.TextTruncate.None
	end
	local lines = dark("Lines", { padding(Space.Small, Space.Page), list(0) })
	local about = label({
		Name = "Version",
		Size = UDim2.new(1, 0, 0, Size.TextLine),
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = version,
	})
	return {
		Row = column("Logs", { about, filter, lineOf({ copy, clear }), lines }),
		Filter = filter,
		Copy = copy,
		Clear = clear,
		List = lines,
	}
end

function Builder.LogLine(richText: string): TextLabel
	return label({
		Name = "Line",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Theme.FontMono,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Log.Text,
		TextWrapped = true,
		RichText = true,
		Text = richText,
	})
end

type Toast = { Button: TextButton, Bar: Frame }

function Builder.Toast(message: string, level: Color3): Toast
	local bar = frame({
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, Size.TabMark),
		BackgroundTransparency = 0,
		BackgroundColor3 = level,
	})
	local toast = button({
		Name = "Toast",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
	}, {
		corner(1.5),
		border(),
		label({
			Name = "Message",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			Text = message,
		}, { padding(Space.Page, Space.Row) }),
		frame({
			Name = "Level",
			Size = UDim2.new(0, Size.TabMark + 1, 1, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = level,
		}),
		bar,
	})
	return { Button = toast, Bar = bar }
end

type Overlay = {
	Frame: Frame,
	Stroke: UIStroke,
	Limit: UISizeConstraint,
	Title: TextLabel,
	Text: TextLabel,
	Controls: Frame, -- lie over the text, so that showing them moves nothing
	Pin: TextButton,
	Close: TextButton,
	Resize: TextButton,
}

function Builder.Overlay(name: string): Overlay
	local pin, close = windowButton("Pin", "📌"), windowButton("Hide", "×")
	local controls = frame({
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(Size.CloseButton * 2, Size.CloseButton),
		Visible = false,
		ZIndex = 2,
	}, { list(0, { FillDirection = Enum.FillDirection.Horizontal }), pin, close })
	local resize = cornerGrip("Resize")
	resize.Visible = false
	local title = label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, Theme.TextSize.Small + Space.Tiny),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local text = label({
		Name = "Text",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = Theme.TextSize.Small,
		TextWrapped = true,
	})
	local stroke = border()
	local limit = Instance.new("UISizeConstraint")
	local overlay = frame({
		Name = name,
		Size = UDim2.fromOffset(Size.Overlay, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = "Background",
		ZIndex = 2,
	}, {
		corner(),
		stroke,
		limit,
		frame({
			Name = "Body",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, { padding(Space.Small, Space.Page), list(Space.Tiny), title, text }),
		controls,
		resize,
	})
	return {
		Frame = overlay,
		Stroke = stroke,
		Limit = limit,
		Title = title,
		Text = text,
		Controls = controls,
		Pin = pin,
		Close = close,
		Resize = resize,
	}
end

type Arrange = { Ring: Frame, Bar: Frame, Scale: UIScale, Title: TextLabel, Hints: Frame }

-- For moving overlays with a gamepad: a ring around the picked one, and what each button does
function Builder.Arrange(): Arrange
	local stroke = border()
	stroke.Thickness = Size.Ring
	stroke:SetAttribute("Color", "Accent")
	local title = label({
		Name = "Title",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
	})
	local hints = frame({
		Name = "Hints",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { wrapping(Enum.HorizontalAlignment.Center) })
	local scale = Instance.new("UIScale")
	return {
		Ring = frame({ Name = "ArrangeRing", ZIndex = 4 }, { corner(), stroke }),
		Bar = frame({
			Name = "ArrangeBar",
			Size = UDim2.new(1, -Size.ToastMargin * 2, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Card",
			ZIndex = 6,
		}, {
			scale,
			corner(2),
			border(),
			padding(Space.Small, Space.Row),
			list(Space.Tiny),
			title,
			hints,
			build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.ArrangeBar, math.huge) }),
		}),
		Scale = scale,
		Title = title,
		Hints = hints,
	}
end

-- A question over the whole screen
type Dialog = { Root: TextButton, Scale: UIScale, Cancel: TextButton, Ok: TextButton }

function Builder.Dialog(question: string): Dialog
	local cancel, ok = optionButton("Cancel"), optionButton("OK")
	for _, answer in { cancel, ok } do
		answer.Size = UDim2.fromOffset(Size.ValueBox.X, Size.Control)
		answer.TextXAlignment = Enum.TextXAlignment.Center
	end
	local actions = lineOf({ cancel, ok })
	local layout = actions:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local scale = Instance.new("UIScale")
	local root = button({
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(2, 2), -- a window in VR can be larger than the root
		BackgroundTransparency = Theme.DimTransparency,
		BackgroundColor3 = "Dim",
		Selectable = false,
		ZIndex = 10,
	}, {
		button({ -- a button for the same reason as the drawer: a click on it is not a click outside it
			Name = "Box",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(Size.Dialog, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Card",
			Selectable = false,
		}, {
			scale,
			corner(2),
			border(),
			padding(Space.Row, Space.Row),
			list(Space.Row),
			label({
				Name = "Question",
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				Text = question,
			}),
			actions,
		}),
	})
	return { Root = root, Scale = scale, Cancel = cancel, Ok = ok }
end

type Button = { Row: Frame, Button: TextButton, Mark: TextLabel, Spinner: Frame, Spin: UIGradient, Track: Frame, Fill: Frame }

function Builder.Button(name: string): Button
	local mark = label({
		Name = "Mark",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	-- a ring that fades out along its length, turned by the controller
	local spin = build(Instance.new("UIGradient"), { Transparency = NumberSequence.new(0, 1) })
	local ring = build(Instance.new("UIStroke"), { Color = "Text", Thickness = 2 }, { spin })
	local spinner = frame({
		Name = "Spinner",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		Visible = false,
	}, { build(Instance.new("UICorner"), { CornerRadius = UDim.new(0.5, 0) }), ring })
	local fill = frame({ Name = "Fill", BackgroundTransparency = 0, BackgroundColor3 = "Accent" })
	local track = frame({
		Name = "Track",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -Space.Tiny),
		Size = UDim2.new(1, 0, 0, Size.TabMark),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Track",
		Visible = false,
	}, { fill })
	local action = button(
		boxed({ Name = "Action", Font = Theme.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, Text = name }),
		{ corner(), border(), padding(0, Space.Page), mark, spinner, track }
	)
	return { Row = column(name, { action }), Button = action, Mark = mark, Spinner = spinner, Spin = spin, Track = track, Fill = fill }
end

return Builder
end)()

local Icons = (function()
-- The pictures on the tabs, and for keys and the gamepad's buttons. A theme of them is one of the library's sheets, which is
-- downloaded the first time it is used, or a folder of the user's.
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")


local Icons = {}

-- nil without the functions that files need: then there are only emoji and text
Icons.Folder = if Images.Folder then Config.IconFolder else nil :: string?

type Picture = {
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
			{ "game", "games", "scripts" },
		},
		sheets = {
			Outline = { file = "tabs-outline", cell = CELL, tint = true },
			Filled = { file = "tabs-filled", cell = CELL, tint = true },
			["Tabler outline"] = { file = "tabs-tabler-outline", cell = CELL, tint = true },
			["Tabler filled"] = { file = "tabs-tabler-filled", cell = CELL, tint = true },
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
type Hint = { keys: string, does: string?, faint: boolean? }
type Context = {
	look: { TabIcons: string, ButtonIcons: string, KeyIcons: string },
	changed: () -> (), -- there are other pictures now
	skin: (root: Instance) -> (),
	toast: (message: string, level: string?) -> (),
}
type Icons = {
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
			return theme[plain(name)] or theme[means[plain(name)] or ""] or theme[means[icon or ""] or ""]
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
end)()

local Favorites = (function()
-- The Favorites tab: a star on every control, and the ones that have it together in one place.
-- The controls themselves move to the tab while it shows. A second one of each would have to be kept the same.

local Favorites = {}

-- root: a control's slot, or the whole row it is in. text: what the search looks in.
-- group: folds what is in it. all: its own name matches. Returns whether the search found something in it.
type Slot = {
	root: Frame,
	cover: GuiObject,
	text: string,
	hidden: boolean?,
	off: boolean?, -- its own Disabled
	group: ((all: boolean) -> boolean)?,
	slots: { Slot }?, -- of a group
	within: Slot?, -- the group it is in
	-- for favorites
	home: Instance,
	order: number, -- there
	key: string?, -- what it is saved as
	plain: boolean?, -- only text
	star: TextButton?,
	hot: boolean?,
	away: boolean?, -- it is in the Favorites tab now
}
type Section = {
	name: string,
	card: Frame,
	pane: ScrollingFrame,
	slots: { Slot },
	hit: boolean, -- the search found something in it
	fold: () -> (), -- shows the slots that match the search and aren't collapsed
	expanded: () -> boolean,
}
type Context = {
	saved: { [string]: boolean }, -- by a slot's key
	sections: { Section }, -- the first is that of the controls above the tabs
	together: (tab: string) -> boolean, -- whether the favorites are in that tab now, or where they belong
	focused: () -> GuiObject?, -- what a gamepad is on
	focus: (within: Instance) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	playSound: (effect: string, always: boolean?) -> (),
	destroyed: () -> boolean,
	arranged: () -> (), -- a tab may have other controls now
	changed: () -> (), -- the user added or removed one
}
type Favorites = {
	Use: (section: Section) -> (), -- that of the tab. Without it there are no stars.
	Tab: () -> string?, -- its name
	Any: () -> boolean, -- there are favorites
	Away: { Slot }, -- what is in the tab now
	Show: (slot: Slot) -> (), -- one of those: shows or hides it, and greys it out
	Place: () -> (), -- moves them to where they are now
	Arrange: () -> (), -- the same, and shows what changed by it
	ArrangeSoon: () -> (),
	ToggleFocused: () -> (), -- adds or removes what a gamepad is on
}

function Favorites.New(context: Context): Favorites
	local saved = context.saved
	local target: Section? = nil -- the Favorites tab, once the script adds it
	local anyFavorite = false
	local away: { Slot } = {} -- what is there now
	local arrange: () -> ()
	-- Out of its group, it is still hidden and greyed out with it
	local function show(slot: Slot)
		local hidden, off = false, false
		local at: Slot? = slot
		while at do
			hidden, off = hidden or at.hidden == true, off or at.off == true
			at = at.within
		end
		slot.root.Visible = not hidden and target ~= nil and target.expanded()
		slot.cover.Visible = off
	end
	local function paintStar(slot: Slot)
		local star = slot.star
		if star then
			local on = saved[slot.key :: string] == true
			star.Visible = on or slot.hot == true
			star.TextTransparency = if on then 0 else 0.6
		end
	end
	local function toggle(slot: Slot)
		local key = slot.key :: string
		local on = not saved[key]
		saved[key] = if on then true else nil
		context.playSound(if on then "On" else "Off")
		arrange()
		context.changed()
	end
	local function placeAll()
		local tab = target
		if not tab then
			return
		end
		-- With every section in sight, a favorite is only in the tab. A search finds it where it belongs.
		local here = context.together(tab.name)
		local place = 1 -- the heading
		anyFavorite = false
		table.clear(away)
		local function visit(slots: { Slot }, path: string, inFavorite: boolean)
			local seen: { [string]: number } = {}
			for _, slot in slots do
				if slot.plain then
					continue
				end
				place += 1
				local key = `{path}/{slot.text}`
				seen[key] = (seen[key] or 0) + 1
				if seen[key] > 1 then
					key = `{key} {seen[key]}`
				end
				slot.key = key
				if not slot.star then
					local star = Builder.Star()
					star.Parent = slot.root
					slot.star = star
					context.onHover(slot.root, function(hot)
						slot.hot = hot
						paintStar(slot)
					end)
					star.Activated:Connect(function()
						toggle(slot)
					end)
				end
				local favorite = saved[key] == true
				anyFavorite = anyFavorite or favorite
				local goes = here and favorite and not inFavorite
				if goes ~= (slot.away == true) then
					slot.away, slot.hot = goes, false
					slot.root.Parent = if goes then tab.card else slot.home
					slot.cover.Visible = slot.off == true
				end
				slot.root.LayoutOrder = if goes then place else slot.order
				if goes then
					table.insert(away, slot)
				end
				paintStar(slot)
				if slot.slots then
					visit(slot.slots, key, inFavorite or favorite)
				end
			end
		end
		for index, section in context.sections do
			if index > 1 then -- those above the tabs always show
				visit(section.slots, section.name, false)
			end
		end
	end
	function arrange()
		placeAll()
		for _, section in context.sections do
			section.fold()
		end
		context.arranged()
	end
	local arranging = false
	local function arrangeSoon() -- once for all controls that a script adds
		if target and not arranging then
			arranging = true
			task.defer(function()
				arranging = false
				if not context.destroyed() then
					arrange()
				end
			end)
		end
	end
	-- The smallest thing with a star around an object
	local function slotOf(object: GuiObject, slots: { Slot }): Slot?
		for _, slot in slots do
			local inner = if slot.slots then slotOf(object, slot.slots) else nil
			if inner then
				return inner
			elseif slot.star and object:IsDescendantOf(slot.root) then
				return slot
			end
		end
		return nil
	end
	local function toggleFocused()
		local object = context.focused()
		for _, section in if object then context.sections else {} do
			local slot = slotOf(object :: GuiObject, section.slots)
			if slot then
				local at = table.find(away, slot)
				toggle(slot)
				local near = if at then away[at] or away[at - 1] else nil
				if near then
					context.focus(near.root) -- it left the tab: on to the next one
				end
				return
			end
		end
	end

	return {
		Use = function(section)
			local fold = section.fold
			section.fold = function()
				fold()
				for _, slot in away do
					show(slot)
				end
			end
			target = section
		end,
		Tab = function()
			return if target then target.name else nil
		end,
		Any = function()
			return anyFavorite
		end,
		Away = away,
		Show = show,
		Place = placeAll,
		Arrange = arrange,
		ArrangeSoon = arrangeSoon,
		ToggleFocused = toggleFocused,
	}
end

return Favorites
end)()

local LongText = (function()
-- Text that is cut off: after resting on it for a second, it fades out and comes back sliding by, in full.
local WAIT = 1 -- before it fades out, and at the end of the text
local FADE = 0.3
local SPEED = 40 -- pixels per second

local LongText = {}

type Context = {
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	skin: (root: Instance) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	outline: () -> number, -- the transparency of a text's outline
}
type LongText = {
	Watch: (text: TextLabel | TextButton, over: GuiObject) -> (), -- over: what the mouse or the gamepad has to be on
	Focus: (object: GuiObject?) -> (), -- what a gamepad is on now
}

function LongText.New(context: Context): LongText
	type Item = {
		text: any,
		over: GuiObject,
		mouse: boolean,
		pad: boolean,
		plain: string?, -- what it says, while something is on it
		thread: thread?,
		sliding: Frame?,
		changes: { RBXScriptConnection },
	}
	local items: { [Instance]: Item } = {}

	local function plainOf(text: any): string
		return if text.RichText then text.ContentText else text.Text -- each letter may have its own color
	end
	local function fade(text: any, to: number, seconds: number)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Linear)
		local outline, faded = text:FindFirstChild("TextOutline"), math.max(to, context.outline())
		if seconds == 0 then -- the tween would only do it in the next frame. It still ends one that is going on.
			text.TextTransparency = to
			if outline then
				outline.Transparency = faded
			end
		end
		context.tween(text, info, { TextTransparency = to })
		if outline then
			context.tween(outline, info, { Transparency = faded })
		end
	end

	-- The whole text on one line, in a frame that cuts off what is outside
	local function copyOf(text: any): (Frame, TextLabel)
		local frame, label = Instance.new("Frame"), Instance.new("TextLabel")
		frame.Name = "Sliding"
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 1)
		frame.ClipsDescendants = true
		label.Name = "Whole"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0, 1)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Font = text.Font
		label.TextSize = text.TextSize
		label.Text = plainOf(text)
		label:SetAttribute("TextColor3", text:GetAttribute("TextColor3"))
		label.Parent = frame
		context.skin(frame)
		fade(label, 1, 0)
		frame.Parent = text
		return frame, label
	end

	local function run(item: Item)
		while true do
			task.wait(WAIT)
			local frame, label = copyOf(item.text)
			item.sliding = frame
			task.wait() -- until it has its size
			local room = math.max(1, frame.AbsoluteSize.X)
			local hidden = label.AbsoluteSize.X - room
			if hidden <= 1 then
				frame:Destroy()
				item.sliding, item.thread = nil, nil
				return
			end
			fade(item.text, 1, FADE)
			task.wait(FADE)
			fade(label, 0, FADE)
			local time = math.max(1, hidden / SPEED)
			-- in parts of the room, as pixels would depend on the panel's scale
			context.tween(label, TweenInfo.new(time, Enum.EasingStyle.Linear), { Position = UDim2.fromScale(-hidden / room, 0) })
			task.wait(time + WAIT)
			fade(label, 1, FADE)
			task.wait(FADE)
			frame:Destroy()
			item.sliding = nil
			fade(item.text, 0, FADE)
		end
	end

	local function stop(item: Item)
		if item.thread then
			task.cancel(item.thread)
			item.thread = nil
		end
		if item.sliding then
			item.sliding:Destroy()
			item.sliding = nil
			fade(item.text, 0, 0)
		end
		for _, change in item.changes do
			change:Disconnect()
		end
		table.clear(item.changes)
		item.plain = nil
	end
	local function start(item: Item)
		local text = item.text
		local function again()
			stop(item)
			start(item)
		end
		item.plain = plainOf(text)
		item.changes = {
			text:GetPropertyChangedSignal("Text"):Connect(function()
				if plainOf(text) ~= item.plain then -- a rainbow writes it again and again
					again()
				end
			end),
			text:GetAttributeChangedSignal("TextColor3"):Connect(again),
		}
		item.thread = task.spawn(run, item)
	end
	local function update(item: Item)
		local hot = item.mouse or item.pad
		if hot and not item.plain then
			start(item)
		elseif not hot and item.plain then
			stop(item)
		end
	end

	return {
		Watch = function(text, over)
			local item: Item = { text = text, over = over, mouse = false, pad = false, changes = {} }
			items[text] = item
			context.onHover(over, function(hot)
				if items[text] then
					item.mouse = hot
					update(item)
				end
			end)
			text.Destroying:Connect(function()
				items[text] = nil
				stop(item)
			end)
		end,
		Focus = function(object)
			for _, item in items do
				item.pad = object ~= nil and (object == item.over or object:IsDescendantOf(item.over))
				update(item)
			end
		end,
	}
end

return LongText
end)()

local Cursor = (function()
-- Shows and frees the mouse while a panel is open, also in games that hide it or lock it to the middle.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Cursor = {}

type Rule = { of: any?, property: string, blocks: (value: any) -> boolean, free: any }
local RULES: { Rule } = {
	{
		-- Shows it whatever the game sets. Only executors may use this one.
		property = "OverrideMouseIconBehavior",
		blocks = function(value)
			return value == Enum.OverrideMouseIconBehavior.None -- not ForceHide: Roblox does that for a gamepad
		end,
		free = Enum.OverrideMouseIconBehavior.ForceShow,
	},
	{
		property = "MouseIconEnabled",
		blocks = function(value)
			return value == false
		end,
		free = true,
	},
	{
		property = "MouseIcon", -- a crosshair, or an empty picture
		blocks = function(value)
			return value ~= ""
		end,
		free = "",
	},
	{
		property = "MouseBehavior", -- not LockCurrentPosition: that is the camera turning with the right button
		blocks = function(value)
			return value == Enum.MouseBehavior.LockCenter
		end,
		free = Enum.MouseBehavior.Default,
	},
	{
		of = VRService,
		property = "LaserPointer", -- what one points with in VR
		blocks = function(value)
			return value == Enum.VRLaserPointerMode.Disabled
		end,
		free = Enum.VRLaserPointerMode.Pointer,
	},
}

-- Each window has its own. When one closes and gives the game's value back, another open one takes it over again.
function Cursor.New(): (hold: boolean) -> ()
	local input = UserInputService :: any
	local connections: { RBXScriptConnection } = {}
	local games: { [string]: any } = {} -- what the game last set, to give back

	return function(hold)
		if hold == (#connections > 0) then
			return
		end
		if hold then
			local function free(rule: Rule)
				local object = rule.of or input
				local value = object[rule.property]
				if rule.blocks(value) then
					games[rule.property] = value
					object[rule.property] = rule.free
				end
			end
			-- Many games set these again every frame, and MouseIconEnabled doesn't tell when it changes
			local function freeAll()
				for _, rule in RULES do
					pcall(free, rule) -- fails for what this script may not use
				end
			end
			table.insert(connections, RunService.RenderStepped:Connect(freeAll))
			table.insert(connections, UserInputService:GetPropertyChangedSignal("MouseBehavior"):Connect(freeAll))
			freeAll()
		else
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			for _, rule in RULES do
				local object, value = rule.of or input, games[rule.property]
				if value ~= nil and object[rule.property] == rule.free then -- else it was changed since
					object[rule.property] = value
				end
			end
			table.clear(games)
		end
	end
end

return Cursor
end)()

local Dashboard = (function()
-- In VR, the menu as a headset's own: while it is open, the game goes dark, the game's UI is out of the way, a bar with
-- the time is below it, and beside it are up to two more windows:
-- a tab with a Side, or an app that was opened with its button on the bar, see TabOptions.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")


local Theme = Config.Theme

local Dashboard = {}

-- way: VR.Left or VR.Right. tab: what is in it. home: the tab that has this as its Side. since: a higher one was opened later
type Side = { way: string, ui: Builder.Side, tab: string?, home: string?, since: number }
type Context = {
	look: { Dashboard: boolean, DashboardDark: number },
	board: VR.Board,
	bar: Builder.Dashboard,
	full: () -> boolean, -- the one in the middle takes up all there is
	skin: (root: Instance) -> (),
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	covered: () -> boolean, -- something else is where the bar goes
}
type Dashboard = {
	Sides: { Side },
	Show: (on: boolean, minimized: boolean) -> (), -- also after a setting changed
	Shows: (way: string) -> boolean, -- that board, now
	Covers: (way: string, point: Vector3) -> boolean, -- there is something, there
	Use: (side: string, tab: string) -> (), -- "Left" or "Right"
	Arrange: (size: UDim2, scale: number) -> (), -- as large as the middle one
	-- It is only in a window while that is open. size: of the window, for one that draws all of it itself. Else it has cards
	AddApp: (tab: string, icon: string, size: Vector2?) -> TextButton,
	SizeOf: (way: string) -> Vector2?, -- if it isn't as large as the middle one
	WindowOf: (tab: string) -> Side?,
	Launch: (tab: string) -> (), -- opens an app, or closes it
	IsOpen: (tab: string) -> boolean, -- in a window
	ListOf: (tab: string) -> ScrollingFrame?, -- where its card goes, if that isn't the panel
	SideOf: (object: Instance) -> Side?, -- the window it is in
	Paint: () -> (), -- the theme changed
	Destroy: () -> (),
}

function Dashboard.New(context: Context): Dashboard
	local board, bar = context.board, context.bar
	local shown, folded = false, false
	local sides: { Side } = {
		{ way = VR.Left, ui = Builder.Side(), tab = nil, home = nil, since = 0 },
		{ way = VR.Right, ui = Builder.Side(), tab = nil, home = nil, since = 0 },
	}
	local apps: { [string]: boolean } = {}
	local sizes: { [string]: Vector2 } = {} -- of the apps that have their own
	local closet = Instance.new("ScrollingFrame") -- where the closed ones are, out of sight
	local opened = 0
	local connections: { RBXScriptConnection } = {}
	local hidden: { [LayerCollector]: boolean } = {} -- the game's, that were on

	-- On the camera, so that nothing in the game is changed. The boards are always on top, and those stay as bright.
	local effect: ColorCorrectionEffect? = nil
	local darkness = 0
	local function darken(part: number)
		local camera = workspace.CurrentCamera
		local dark = effect
		if dark and dark.Parent == camera then
			if part == darkness then
				return
			end
		else -- the game may replace its camera, or clear it
			if dark then
				dark:Destroy()
			end
			local new = Instance.new("ColorCorrectionEffect")
			new.Name = "DrawerUI_Dark"
			new.Parent = camera
			effect, dark = new, new
		end
		darkness = part
		context.tween(dark :: Instance, Theme.Tween.Dark, { TintColor = Color3.new(1, 1, 1):Lerp(Color3.new(), part) }).Completed:Connect(function()
			if effect == dark and darkness == 0 and dark then
				dark:Destroy()
				effect = nil
			end
		end)
	end

	local function clock()
		bar.Time.Text = (string.gsub(os.date("%I:%M %p") :: string, "^0", ""))
		bar.Date.Text = (string.gsub(os.date("%a, %b %d") :: string, " 0", " "))
	end
	local function start()
		local function on(signal: RBXScriptSignal, run: (...any) -> ())
			table.insert(connections, signal:Connect(run))
		end
		local gui = (Players.LocalPlayer :: Player):FindFirstChildOfClass("PlayerGui")
		local known: { LayerCollector } = {}
		local function add(object: Instance)
			if object:IsA("LayerCollector") and not string.find(object.Name, "^DrawerUI_") then
				table.insert(known, object)
			end
		end
		if gui then
			for _, object in gui:GetDescendants() do
				add(object)
			end
			on(gui.DescendantAdded, add)
		end
		on(RunService.RenderStepped, function()
			for _, object in known do
				if object.Enabled then -- also if the game turns it on meanwhile
					hidden[object] = true
					object.Enabled = false
				end
			end
			darken(context.look.DashboardDark / 100)
			clock()
		end)
	end
	local function stop()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		for object in hidden do
			object.Enabled = true
		end
		table.clear(hidden)
	end

	-- --- the windows at the sides ---
	local function three(): boolean
		return context.look.Dashboard and board.Floats() and not context.full()
	end
	local function put(side: Side, tab: string?)
		side.tab, side.ui.Title.Text = tab, tab or ""
		side.ui.Close.Visible = tab ~= side.home
		side.ui.List.Visible = not (tab and sizes[tab])
		side.ui.List.CanvasPosition = Vector2.zero
	end
	local function sideWith(tab: string): Side?
		for _, side in sides do
			if side.tab == tab then
				return side
			end
		end
		return nil
	end
	local function shows(way: string): boolean
		if way == VR.Bar then
			return shown and not context.covered()
		end
		for _, side in sides do
			if side.way == way then
				return shown and not folded and side.tab ~= nil and three()
			end
		end
		return false
	end
	local function paint()
		context.skin(bar.Frame)
		context.skin(bar.Mover)
		for _, side in sides do
			context.skin(side.ui.Frame)
			context.skin(side.ui.Mover)
		end
	end
	paint()

	return {
		Sides = sides,
		Show = function(on, minimized)
			folded = minimized
			-- Without a board of their own, they would be left on the panel's
			bar.Frame.Parent = if board.Floats() then (if on then board.Layer(VR.Bar) else bar.Frame.Parent) else nil
			bar.Mover.Parent = bar.Frame.Parent
			for _, side in sides do
				local frame = side.ui.Frame
				frame.Parent = if board.Floats() then (if on and three() then board.Layer(side.way) else frame.Parent) else nil
				side.ui.Mover.Parent = frame.Parent
			end
			if on and not shown then
				start()
			elseif shown and not on then
				stop()
				darken(0)
			end
			shown = on
		end,
		Shows = shows,
		Covers = function(way, point)
			if not shows(way) then
				return false
			end
			for _, side in sides do
				if side.way == way then
					return Builder.Covers(side.ui.Frame, point) or Builder.Covers(side.ui.Mover, point)
				end
			end
			return Builder.Covers(bar.Frame, point) or Builder.Covers(bar.Mover, point)
		end,
		Use = function(name, tab)
			local side = if name == "Left" then sides[1] else sides[2]
			assert(name == "Left" or name == "Right", "DrawerUI: Side is Left or Right")
			assert(not side.home, `DrawerUI: "{side.home}" is at the {name} already`)
			side.home = tab
			put(side, side.tab or tab)
		end,
		SizeOf = function(way)
			for _, side in sides do
				if side.way == way and side.tab then
					return sizes[side.tab]
				end
			end
			return nil
		end,
		WindowOf = sideWith,
		AddApp = function(tab, icon, size)
			apps[tab] = true
			if size then
				sizes[tab] = size
			end
			local button = Builder.App(bar, tab, icon)
			context.skin(bar.Frame)
			return button
		end,
		Launch = function(tab)
			local side = sideWith(tab)
			if side then
				side.since = 0
				put(side, side.home)
				return
			end
			-- An empty one, or that with what is there the longest
			local left, right = sides[1], sides[2]
			local best = if right.tab and (not left.tab or left.since < right.since) then left else right
			opened += 1
			best.since = opened
			put(best, tab)
		end,
		IsOpen = function(tab)
			return sideWith(tab) ~= nil
		end,
		Arrange = function(size, scale)
			for _, side in sides do
				local own = if side.tab then sizes[side.tab] else nil
				local high = if own then own.Y else size.Y.Offset * scale
				side.ui.Frame.Size, side.ui.Scale.Scale = if own then UDim2.fromOffset(own.X, own.Y) else size, if own then 1 else scale
				side.ui.Mover.Position = UDim2.new(0.5, 0, 0.5, high / 2)
			end
		end,
		ListOf = function(tab)
			local side = if three() then sideWith(tab) else nil
			return if side then side.ui.List elseif apps[tab] and three() then closet else nil
		end,
		SideOf = function(object)
			for _, side in sides do
				if object == side.ui.Frame or object == side.ui.Mover or object:IsDescendantOf(side.ui.Frame) then
					return side
				end
			end
			return nil
		end,
		Paint = paint,
		Destroy = function()
			if shown then
				stop()
				shown = false
			end
			if effect then
				effect:Destroy()
			end
			bar.Frame:Destroy()
			bar.Mover:Destroy()
			closet:Destroy()
			for _, side in sides do
				side.ui.Frame:Destroy()
				side.ui.Mover:Destroy()
			end
		end,
	}
end

return Dashboard
end)()

local Gamepad = (function()
-- Moves a highlight over the panel's controls with a gamepad. Roblox's own navigation can't be used for this:
-- it only reaches PlayerGui, not gethui() or CoreGui.
local RunService = game:GetService("RunService")


local Theme = Config.Theme

local Gamepad = {}

type Item = {
	object: GuiObject,
	press: (() -> ())?,
	adjust: ((by: number) -> ())?, -- left and right change the value instead of moving
	release: (() -> ())?, -- after adjusting, when the direction is let go
	scroll: ScrollingFrame?, -- up and down scroll this first
	enabled: (() -> boolean)?,
}
type Context = {
	drawer: GuiObject,
	ring: Frame,
	region: (object: GuiObject) -> string, -- "Header" | "Tabs" | "Search" | "Body"
	reveal: (object: GuiObject) -> (),
	tabsBeside: () -> boolean, -- the tab bar is left or right of the page
	tabsAllowed: () -> boolean,
	covered: { [Instance]: GuiObject }, -- a control's slot -> the cover that shows while it is disabled
	changed: () -> (), -- started or stopped
	moved: () -> (), -- onto another control
}
type Gamepad = {
	-- after: the control it comes after, for one that is made later than those below it. Else it is the last.
	Add: (item: Item, after: GuiObject?) -> (),
	Active: () -> boolean,
	-- quiet: without the highlight, until something moves it. Nothing is focused then, as nobody could see what
	Start: (quiet: boolean?) -> (),
	Stop: () -> (),
	Focus: (within: Instance?) -> (),
	Focused: () -> GuiObject?, -- the control it is on
	SetModal: (root: GuiObject?) -> (), -- while set, only the controls in it can be reached
	SetWindow: (root: GuiObject?) -> (), -- instead of the drawer. It shows itself which one has the focus
	Press: () -> (),
	Input: (key: Enum.KeyCode, held: boolean, position: Vector3) -> (),
}

function Gamepad.New(context: Context): Gamepad
	local items: { Item } = {}
	local focus: Item? = nil
	local modal: GuiObject? = nil
	local window: GuiObject? = nil
	local beneath: Item? = nil -- the focus to return to after a modal
	local focusAt = 1 -- its place in items, to find a neighbor once it is gone
	local connection: RBXScriptConnection? = nil
	local quiet = false
	local pad: { [string]: boolean } = {}
	local stick: string? = nil
	local direction: string? = nil
	local nextAt = 0
	local adjusted: Item? = nil

	local function usable(item: Item): boolean
		if context.region(item.object) == "Tabs" and not context.tabsAllowed() then
			return false
		end
		if item.enabled and not item.enabled() then
			return false
		end
		local at: Instance? = item.object
		local root = modal or window or context.drawer
		while at and at ~= root do
			local cover = context.covered[at]
			if not at:IsA("GuiObject") then
				return false -- outside root: the panel while a modal is up, or the other way around
			end
			if not at.Visible or (cover and cover.Visible) then
				return false
			end
			at = at.Parent
		end
		return at ~= nil
	end

	local function setFocus(item: Item)
		focus = item
		focusAt = table.find(items, item) or 1
		context.reveal(item.object)
		if not quiet then
			context.moved()
		end
	end

	-- Shows the highlight, if it wasn't there. Returns whether it did.
	local function wake(): boolean
		local was = quiet
		quiet = false
		local item = if was then focus else nil
		if item then
			setFocus(item)
		end
		return item ~= nil
	end

	-- The first usable control in the page, or inside an instance
	local function first(within: Instance?): Item?
		local fallback: Item? = nil
		for _, item in items do
			if usable(item) and (not within or item.object:IsDescendantOf(within)) then
				if context.region(item.object) == "Body" then
					return item
				end
				fallback = fallback or item
			end
		end
		return fallback
	end

	-- The focused control, or what took its place if it was hidden, disabled or removed: the closest one before it
	local function current(): Item?
		if not focus or usable(focus) then
			return focus
		end
		for index = table.find(items, focus) or math.min(focusAt, #items), 1, -1 do
			if usable(items[index]) then
				setFocus(items[index])
				return focus
			end
		end
		focus = first()
		return focus
	end

	local function letGo()
		local item = adjusted
		adjusted = nil
		if item and item.release then
			item.release()
		end
	end

	local function move(way: string)
		local from = current()
		if not from then
			local start = first()
			if start then
				setFocus(start)
			end
			return
		end
		local vertical, forward = way == "Up" or way == "Down", way == "Down" or way == "Right"
		if not vertical and from.adjust then
			adjusted = from
			from.adjust(if forward then 1 else -1)
			return
		end
		local frame = from.scroll
		if vertical and frame then
			local bottom = math.max(0, frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y)
			local y = frame.CanvasPosition.Y
			if (if forward then y < bottom - 1 else y > 1) then
				local step = frame.AbsoluteWindowSize.Y * (if forward then 0.4 else -0.4)
				frame.CanvasPosition = Vector2.new(0, math.clamp(y + step, 0, bottom))
				return
			end
		end

		-- a control's extent along the direction, then across it
		local function extent(item: Item): (number, number, number, number)
			local low = item.object.AbsolutePosition
			local high = low + item.object.AbsoluteSize
			if vertical then
				return low.Y, high.Y, low.X, high.X
			end
			return low.X, high.X, low.Y, high.Y
		end
		local near, far, low, high = extent(from)
		local region = context.region(from.object)
		local best: Item? = nil
		local bestScore = math.huge
		for _, item in items do
			if item == from or not usable(item) then
				continue
			end
			local itemNear, itemFar, itemLow, itemHigh = extent(item)
			local gap = if forward then itemNear - far else near - itemFar
			local aside = math.max(0, itemLow - high, low - itemHigh)
			local score = gap + 2 * aside -- being off to the side counts double
			local itemRegion = context.region(item.object)
			if itemRegion ~= region then
				local beside = context.tabsBeside()
				local allowed = if vertical
					then not (beside and itemRegion == "Tabs")
					else beside and (region == "Tabs" or itemRegion == "Tabs") and (region == "Body" or itemRegion == "Body")
				if not allowed then
					continue
				end
				score += 1e6 -- its own part of the panel first; rows scrolled out of sight can lie over the header
			elseif not vertical and aside > 0 then
				continue
			end
			if gap >= -2 and score < bestScore then
				best, bestScore = item, score
			end
		end
		if best then
			setFocus(best)
		end
	end

	local function step()
		local held: string? = stick
		for way, down in pad do
			if down then
				held = way
			end
		end
		if held ~= direction then
			direction = held
			letGo()
			if held then
				nextAt = os.clock() + Theme.PadDelay
				if not wake() then
					move(held)
				end
			end
		elseif held and os.clock() >= nextAt then
			nextAt = os.clock() + Theme.PadRepeat
			move(held)
		end

		local item = current()
		context.ring.Visible = item ~= nil and not quiet and (modal ~= nil or window == nil)
		if item then
			local root = modal or window or context.drawer
			-- a modal covers the screen, unscaled
			local scale = if modal then 1 else root.AbsoluteSize.X / math.max(1, root.Size.X.Offset)
			local at, size = item.object.AbsolutePosition - root.AbsolutePosition, item.object.AbsoluteSize
			context.ring.Position = UDim2.fromOffset(at.X / scale, at.Y / scale)
			context.ring.Size = UDim2.fromOffset(size.X / scale, size.Y / scale)
		end
	end

	return {
		Add = function(item, after)
			local place = #items + 1
			for index, other in if after then items else {} do
				if other.object == after then
					place = index + 1
				end
			end
			table.insert(items, place, item)
			item.object.Destroying:Connect(function()
				local index = table.find(items, item)
				if index then
					table.remove(items, index)
				end
			end)
		end,
		Active = function()
			return connection ~= nil
		end,
		Start = function(quietly)
			if not connection then
				quiet = quietly == true
				connection = RunService.RenderStepped:Connect(step)
				context.changed()
			end
		end,
		Stop = function()
			if connection then
				connection:Disconnect()
				connection = nil
				letGo()
				focus, stick, direction = nil, nil, nil
				quiet = false
				table.clear(pad)
				context.ring.Visible = false
				context.changed()
			end
		end,
		Focus = function(within)
			local item = first(within)
			if item then
				setFocus(item)
			end
		end,
		Focused = function()
			local item = if quiet then nil else focus and current()
			return if item then item.object else nil
		end,
		SetModal = function(root)
			if root and not modal then
				beneath = focus
			end
			modal = root
			context.ring.Parent = root or context.drawer
			if connection then
				focus = if root then first() else beneath
			end
			if not root then
				beneath = nil
			end
		end,
		SetWindow = function(root)
			if window ~= root then
				window = root
				if connection and not modal then
					focus = first()
					context.moved()
				end
			end
		end,
		Press = function()
			if wake() then
				return
			end
			local item = focus and current()
			if not item then
				item = first()
				if item then
					setFocus(item)
				end
			elseif item.press then
				task.spawn(item.press)
			end
		end,
		Input = function(key, held, position)
			local way = string.match(key.Name, "^DPad(%a+)$")
			if way then
				pad[way] = held
			else
				local x, y = position.X, position.Y
				if math.max(math.abs(x), math.abs(y)) < Theme.PadDeadzone then
					stick = nil
				elseif math.abs(x) > math.abs(y) then
					stick = if x > 0 then "Right" else "Left"
				else
					stick = if y > 0 then "Up" else "Down"
				end
			end
		end,
	}
end

return Gamepad
end)()

local Keys = (function()
-- Keys, mouse buttons and gamepad buttons: the ones that open the panel, the ones it keeps from the game while it is
-- open, the script's keybinds, and recording a new one.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")


local Theme = Config.Theme

local Keys = {}

type Key = Enum.KeyCode | Enum.UserInputType -- a key or gamepad button, or a mouse button
-- release: without a key, whatever is held
type Keybind = {
	get: () -> string,
	getPad: () -> string,
	press: (keys: { Key }) -> (),
	release: (key: Key?) -> (),
}
type Second = { does: string, run: () -> () }
type Context = {
	title: string,
	shared: any, -- one table for every script on this client
	look: { ToggleKey: string, PadToggle: string, BlockSticks: string, IgnoreSticks: string },
	gamepad: boolean,
	tabKeys: boolean,
	pad: Gamepad.Gamepad,
	arrange: Arrange.Arrange,
	moving: () -> boolean, -- a hand holds the panel in VR: the sticks tilt it
	push: (stick: Enum.KeyCode, by: Vector3) -> (),
	grip: (input: InputObject, down: boolean) -> boolean, -- in VR. False: it doesn't move the panel
	scroll: (by: Vector3) -> (), -- how far the right stick is pushed
	isOpen: () -> boolean,
	show: (open: boolean) -> (),
	floats: () -> boolean, -- it is a window over the game, which goes on being played
	aimed: () -> boolean,
	at: (input: InputObject) -> Vector3, -- where it is
	typing: () -> boolean, -- the keyboard on the screen is open
	onHandle: (point: Vector3) -> boolean, -- on the button that opens it
	asking: () -> boolean,
	cancel: () -> boolean, -- a question; false if there was none
	clear: () -> boolean, -- the messages that stay; false if there were none
	stepTab: (by: number) -> (),
	hasFavorites: () -> boolean, -- there is a tab for them
	favorite: () -> (), -- adds the control the gamepad is on, or removes it
	second: () -> Second?, -- what Y does on the control the gamepad is on, if anything
	focusTab: () -> (), -- puts the gamepad on the current tab's controls
}
type TypeKey = (button: Enum.KeyCode, state: Enum.UserInputState, position: Vector3) -> boolean
type Keys = {
	Bind: () -> (), -- after look changed
	Hold: (open: boolean) -> (), -- the panel opened or closed
	Add: (keybind: Keybind) -> (),
	-- takes: "Pad", "Keys", or nil for keys and mouse buttons. finish gets nil if it was cancelled.
	-- A left click elsewhere than on the box cancels it.
	Record: (takes: string?, box: GuiObject, finish: (combo: string?) -> ()) -> (),
	StopRecording: (combo: string?) -> (),
	-- The gamepad's buttons for the keyboard on the screen, until it is nil. It returns whether it takes that one.
	Type: (run: TypeKey?) -> (),
	RecordClick: () -> boolean, -- the box was clicked: takes that as the shortcut. False if it wasn't recording one.
	Destroy: () -> (),
}

function Keys.IsPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Above whatever a game binds. Roblox's own actions still come first, see poll.
local PRIORITY = 1e9
local PAD_KEYS = {
	Enum.KeyCode.ButtonA,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.DPadUp,
	Enum.KeyCode.DPadDown,
	Enum.KeyCode.DPadLeft,
	Enum.KeyCode.DPadRight,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.Thumbstick2, -- scrolls. Not if the game has it too: it would turn the camera
	-- Only kept from the game
	Enum.KeyCode.ButtonL3,
	Enum.KeyCode.ButtonR3,
	-- Only for arranging the overlays, X for favorites and Y where it does something, else they are the game's
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
}
local TYPE_KEYS = table.move(PAD_KEYS, 1, #PAD_KEYS, 3, { Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2 } :: { Enum.KeyCode })
local STICKS = { Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2 }
local TRIGGERS = { Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2 }
local STICK_REST = 0.1 -- what Roblox's camera takes for no movement

local function isGamepad(input: InputObject): boolean
	return string.find(input.UserInputType.Name, "^Gamepad") ~= nil
end
local function keyOf(input: InputObject): Key
	local device = input.UserInputType
	return if device == Enum.UserInputType.Keyboard or isGamepad(input) then input.KeyCode else device
end
local function clears(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete
end
-- The combination a key makes with the modifiers held right now. A modifier alone is just itself.
local function comboOf(key: Key): string
	local combo = ""
	for _, modifier in Config.Modifiers do
		if table.find(modifier.keys, key :: any) then
			return key.Name
		end
		for _, held in modifier.keys do
			if UserInputService:IsKeyDown(held) then
				combo ..= `{modifier.name}+`
				break
			end
		end
	end
	return combo .. key.Name
end

local function isTyping(): boolean
	if UserInputService:GetFocusedTextBox() then
		return true
	end
	-- Roblox doesn't tell scripts about its own chat box there
	local chat = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	return chat ~= nil and chat.IsFocused
end

-- Roblox may say that a VR controller's buttons are never down, though it tells when they are pressed and let go
local heldInVR: { [Enum.KeyCode]: boolean } = {}

local function isDown(key: Enum.KeyCode): boolean
	if heldInVR[key] then
		return true
	end
	for _, id in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(id, key) then
			return true
		end
	end
	return false
end
-- The stick that is pushed the furthest, with several gamepads
local function stickOf(key: Enum.KeyCode): InputObject?
	local furthest: InputObject? = nil
	for _, id in UserInputService:GetConnectedGamepads() do
		for _, input in UserInputService:GetGamepadState(id) do
			if input.KeyCode == key and (not furthest or input.Position.Magnitude > furthest.Position.Magnitude) then
				furthest = input
			end
		end
	end
	return furthest
end

-- How many buttons a combination has, if this press completes it, in any order. Else 0.
local function padMatch(combo: string, input: InputObject): number
	local buttons = Config.PadButtonsOf(combo)
	if not table.find(buttons, input.KeyCode) then
		return 0
	end
	for _, button in buttons do
		if button ~= input.KeyCode and not heldInVR[button] and not UserInputService:IsGamepadButtonDown(input.UserInputType, button) then
			return 0
		end
	end
	return #buttons
end

function Keys.New(context: Context): Keys
	local shared_, look, pad = context.shared, context.look, context.pad
	local toggleAction, panelAction = `DrawerUI/{context.title}/Toggle`, `DrawerUI/{context.title}/Panel`
	local padAction, recordAction = `DrawerUI/{context.title}/Pad`, `DrawerUI/{context.title}/Record`
	local typeAction = `DrawerUI/{context.title}/Type`

	-- --- recording ---
	local recording: { takes: string?, box: GuiObject, key: Key?, combo: string?, finish: (combo: string?) -> () }? = nil
	local recordKey: ((state: Enum.UserInputState, input: InputObject) -> ())? = nil
	local function stopRecording(combo: string?)
		local stopped = recording
		if stopped then
			recording = nil
			recordKey = nil
			ContextActionService:UnbindAction(recordAction)
			stopped.finish(combo)
		end
	end
	-- While Roblox's navigation has something selected in the game, it can keep the buttons from every script.
	-- So poll also looks at what is held down. seen: what the panel knows of; polled: what it only knows from there.
	local seen: { [Enum.KeyCode]: boolean }, polled: { [Enum.KeyCode]: boolean } = {}, {}
	-- A stick that is pushed when the panel opens stays the game's until it is let go. Else the game would never hear
	-- of that, and keep walking or turning.
	local rested: { [Enum.KeyCode]: boolean } = {}
	local function seeButtons()
		for _, key in Config.PadButtons do
			seen[key], polled[key] = isDown(key), false -- held already: not a new press
		end
	end
	local function seeSticks()
		for _, key in STICKS do
			local stick = stickOf(key)
			rested[key] = not stick or stick.Position.Magnitude < STICK_REST
		end
	end
	-- Whether poll already passed this one on
	local function isRepeat(state: Enum.UserInputState, input: InputObject): boolean
		local key, begin = input.KeyCode, state == Enum.UserInputState.Begin
		if begin and polled[key] then
			return true
		end
		if state ~= Enum.UserInputState.Change then
			seen[key], polled[key] = begin, false
		end
		return false
	end
	-- A button press that a panel acts on isn't also a script's shortcut. Shared, as it can be another window's.
	local function take(input: InputObject)
		shared_.DrawerUITaken = input.KeyCode
	end
	-- Takes every button, so that neither the panel nor the game acts on them. Done when the first one is let go.
	local function recordPad()
		local names: { string } = {}
		local function onKey(state: Enum.UserInputState, input: InputObject)
			local name = input.KeyCode.Name
			if state == Enum.UserInputState.Begin and not table.find(names, name) then
				take(input)
				table.insert(names, name)
			elseif state == Enum.UserInputState.End and table.find(names, name) then -- not the A that started this
				stopRecording(table.concat(names, "+"))
			end
		end
		seeButtons()
		recordKey = onKey
		ContextActionService:BindActionAtPriority(recordAction, function(_: string, state: Enum.UserInputState, input: InputObject)
			if not isRepeat(state, input) then
				onKey(state, input)
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY + 2, table.unpack(Config.PadButtons))
	end

	-- --- the keyboard on the screen ---
	local typeKey: TypeKey? = nil
	local function typed(state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local key, run = input.KeyCode, typeKey
		if table.find(STICKS, key) and context.moving() then -- also while the panel is closed
			context.push(key, if Config.HasStick(look.IgnoreSticks, key) then Vector3.zero else input.Position)
			return Enum.ContextActionResult.Sink
		elseif table.find(STICKS, key) and not rested[key] then
			rested[key] = input.Position.Magnitude < STICK_REST
			return Enum.ContextActionResult.Pass
		elseif not run or not run(key, state, input.Position) then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			take(input)
		end
		return Enum.ContextActionResult.Sink
	end

	-- --- the script's keybinds ---
	local keybinds: { Keybind } = {}
	local function release(key: Key?)
		for _, keybind in keybinds do
			keybind.release(key)
		end
	end
	-- Whether a key press is this shortcut. A plain key also counts with Shift, Ctrl or Alt held, as games use those
	-- to sprint or crouch, unless another shortcut is exactly that combination.
	local function isPressed(shortcut: string, key: Key): boolean
		local combo = comboOf(key)
		if shortcut == combo then
			return true
		elseif shortcut ~= key.Name or look.ToggleKey == combo then
			return false
		end
		for _, keybind in keybinds do
			if keybind.get() == combo then
				return false
			end
		end
		return true
	end
	-- The longest combination wins: L1 + X isn't also X
	local function pressPad(input: InputObject)
		local best = 1
		for _, keybind in keybinds do
			best = math.max(best, padMatch(keybind.getPad(), input))
		end
		for _, keybind in keybinds do
			local combo = keybind.getPad()
			if padMatch(combo, input) == best then
				keybind.press(Config.PadButtonsOf(combo) :: { any })
			end
		end
	end

	-- --- while the panel is open ---
	local function panelKey(state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local key, begin = input.KeyCode, state == Enum.UserInputState.Begin
		local isStick = table.find(STICKS, key) ~= nil
		if state == Enum.UserInputState.Change and not isStick then
			-- How hard a grip is squeezed, also before it counts as pressed. Not a release
			return if shared_.DrawerUITaken == key then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
		end
		if recording and not isStick then
			if begin and key == Enum.KeyCode.ButtonB then
				stopRecording(nil)
			end
			return Enum.ContextActionResult.Pass
		end
		if not table.find(PAD_KEYS, key) then
			if not context.aimed() then
				return Enum.ContextActionResult.Pass
			end
			for _, keybind in keybinds do
				if keybind.get() == key.Name then
					return Enum.ContextActionResult.Pass -- the script uses this key itself
				end
			end
			if begin and not context.asking() then
				context.stepTab(if key == Enum.KeyCode.Q then -1 else 1)
			end
			return Enum.ContextActionResult.Sink -- the game must not act on these too
		end

		local arranging, moving = context.arrange.Active(), context.moving()
		local ofStick = isStick or key == Enum.KeyCode.ButtonL3 or key == Enum.KeyCode.ButtonR3
		-- Arranging and questions need the stick, whatever the settings
		local ignored = ofStick and Config.HasStick(look.IgnoreSticks, key) and not arranging and not context.asking()
		if key == Enum.KeyCode.Thumbstick1 then
			pad.Input(key, false, Vector3.zero) -- until it counts, below: it would go on if a setting changes while it is held
		elseif key == Enum.KeyCode.Thumbstick2 then
			context.scroll(Vector3.zero) -- as well
		end
		if ofStick and not Config.HasStick(look.BlockSticks, key) and not arranging and not moving and not context.asking() then
			if isStick then
				rested[key] = input.Position.Magnitude < STICK_REST -- if the setting changes now, the game hears that it is let go
			end
			-- The left one can walk and move over the controls, but not for a game that is played with a floating window next to it
			if key == Enum.KeyCode.Thumbstick1 and not ignored and not recording and (pad.Active() or not context.floats()) then
				if input.Position.Magnitude >= Theme.PadDeadzone then
					pad.Start()
				end
				pad.Input(key, false, input.Position)
			end
			return Enum.ContextActionResult.Pass
		end
		if (key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1) and not arranging and not recording and context.grip(input, begin) then
			if begin then
				take(input)
			end
			return Enum.ContextActionResult.Sink
		end
		-- A gamepad has no pointer to aim with: over a floating window its buttons are the game's, unless it opened the window
		-- or has a question to answer
		if context.floats() and not pad.Active() and not context.asking() and not ofStick then
			return Enum.ContextActionResult.Pass
		end
		local favors = key == Enum.KeyCode.ButtonX and pad.Active() and context.hasFavorites()
		-- Taken: it did something, and now it is let go
		local seconds = key == Enum.KeyCode.ButtonY and pad.Active() and (context.second() ~= nil or shared_.DrawerUITaken == key)
		if (key == Enum.KeyCode.ButtonX or key == Enum.KeyCode.ButtonY) and not arranging and not favors and not seconds then
			return Enum.ContextActionResult.Pass
		end
		if isStick and not rested[key] then
			rested[key] = input.Position.Magnitude < STICK_REST
			return Enum.ContextActionResult.Pass
		end
		if begin then
			take(input)
		end
		local moves = key == Enum.KeyCode.Thumbstick1 or string.find(key.Name, "^DPad") ~= nil
		if arranging then
			if moves then
				pad.Input(key, begin, input.Position) -- moves nothing now, but must know what is held when the panel is back
			end
			context.arrange.Input(key, begin, input.Position)
			return Enum.ContextActionResult.Sink
		end
		if moving and isStick then
			context.push(key, if ignored then Vector3.zero else input.Position) -- one that drifts would turn it
			return Enum.ContextActionResult.Sink
		end
		if key == Enum.KeyCode.Thumbstick2 and not ignored and not recording and not context.asking() then
			context.scroll(input.Position)
		end
		if recording or (ofStick and (ignored or key ~= Enum.KeyCode.Thumbstick1)) then
			return Enum.ContextActionResult.Sink
		end
		if begin or input.Position.Magnitude >= Theme.PadDeadzone then -- a resting stick still sends small changes
			pad.Start()
		end
		if moves then
			pad.Input(key, begin, input.Position)
		elseif begin and key == Enum.KeyCode.ButtonA then
			pad.Press()
		elseif begin and key == Enum.KeyCode.ButtonB then
			if not context.cancel() and not context.clear() then
				context.show(false)
			end
		elseif begin and key == Enum.KeyCode.ButtonX then
			if not context.asking() then
				context.favorite()
			end
		elseif begin and key == Enum.KeyCode.ButtonY then
			local second = context.second()
			if second then
				second.run()
			end
		elseif begin and not context.asking() then
			context.stepTab(if key == Enum.KeyCode.ButtonL1 then -1 else 1)
			context.focusTab()
		end
		return Enum.ContextActionResult.Sink
	end
	local function onPanelKey(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		return if isRepeat(state, input) then Enum.ContextActionResult.Sink else panelKey(state, input)
	end

	-- Roblox's own gamepad navigation would move a second highlight behind the panel
	-- It is one switch for all windows: the first to open turns it off, the last to close puts it back.
	local navigation: { open: number, was: boolean, selected: GuiObject? } = shared_.DrawerUINavigation or { open = 0, was = true }
	shared_.DrawerUINavigation = navigation
	local holding = false
	local cleared: GuiObject? = nil
	-- Every frame, as some games turn it back on or select something again
	local function keepNavigation()
		if GuiService.GuiNavigationEnabled then
			navigation.was = true
			GuiService.GuiNavigationEnabled = false
		end
		local selected = GuiService.SelectedObject
		if not selected then
			cleared = nil
		elseif selected ~= cleared then -- once: with a game that insists, this would go on every frame
			cleared, navigation.selected = selected, selected
			GuiService.SelectedObject = nil
		end
	end
	local function holdNavigation(hold: boolean)
		if not context.gamepad or hold == holding then
			return
		end
		holding = hold
		if hold then
			if navigation.open == 0 then
				navigation.was, navigation.selected = false, nil
			end
			navigation.open += 1
			keepNavigation()
		else
			navigation.open -= 1
			cleared = nil
			if navigation.open == 0 then
				GuiService.GuiNavigationEnabled = navigation.was
				local selected = navigation.selected
				if selected and not GuiService.SelectedObject and selected:IsDescendantOf(game) then
					GuiService.SelectedObject = selected -- the game's own menu goes on where it was
				end
				navigation.selected = nil
			end
		end
	end

	-- --- opening ---
	-- With several windows only the newest one gets the press
	-- busy: whether a click there is for its panel, which is open, or for the button that opens it
	type Rank = { order: number, key: string, pad: string, busy: ((at: Vector3) -> boolean)? }
	local ranks: { [string]: Rank } = shared_.DrawerUIRanks or {}
	shared_.DrawerUIRanks = ranks
	local rank: Rank = { order = os.clock(), key = "None", pad = "None", busy = function(at)
		return context.isOpen() or context.typing() or context.onHandle(at)
	end }
	ranks[context.title] = rank
	local function anyBusy(at: Vector3): boolean
		for _, other in ranks do
			if other.busy and other.busy(at) then -- an older version of the library doesn't have it
				return true
			end
		end
		return false
	end
	-- Combinations that are held down and have done their work, for all windows. "poll": the press itself may still come
	local claims: { [string]: string } = shared_.DrawerUIClaims or {}
	shared_.DrawerUIClaims = claims

	local openKey: Enum.KeyCode? = nil
	local openButtons: { Enum.KeyCode } = {}
	local keyWasDown = false

	local function togglePad()
		if context.isOpen() then
			context.show(false)
			return
		end
		context.show(true)
		pad.Start(VR.On()) -- there, most use the laser
		context.focusTab()
	end
	local function toggleKeys()
		context.show(not context.isOpen())
	end
	local function pollToggle(kind: "key" | "pad", combo: string, down: boolean, run: () -> ())
		if not down then
			claims[combo] = nil
			return
		elseif claims[combo] then
			return
		end
		for _, other in ranks do
			if other.order > rank.order and (other :: any)[kind] == combo then
				return
			end
		end
		claims[combo] = "poll"
		if not recording and not GuiService.MenuIsOpen then
			run()
		end
	end
	local function poll()
		local taken = shared_.DrawerUITaken
		if taken and not isDown(taken) then
			shared_.DrawerUITaken = nil
		end
		local key = openKey
		if key then
			local down = UserInputService:IsKeyDown(key)
			-- Only as the key goes down: letting go of Ctrl later must not turn Ctrl+T into T
			if not down or (not keyWasDown and isPressed(rank.key, key) and not isTyping()) then
				pollToggle("key", rank.key, down, toggleKeys)
			end
			keyWasDown = down
		end
		if not context.gamepad then
			return
		end
		if #openButtons > 0 then
			local down = true
			for _, button in openButtons do
				down = down and isDown(button)
			end
			pollToggle("pad", rank.pad, down, togglePad)
		end
		local typing = typeKey ~= nil
		if not (context.isOpen() or typing) or GuiService.MenuIsOpen then
			return
		end
		keepNavigation()
		local onKey: (state: Enum.UserInputState, input: InputObject) -> () = recordKey or function(state, input)
			if typing then
				typed(state, input)
			else
				panelKey(state, input)
			end
		end
		for _, button in if recordKey then Config.PadButtons elseif typing then TYPE_KEYS else PAD_KEYS do
			local down = not table.find(STICKS, button) and isDown(button)
			if down and shared_.DrawerUITaken == button then
				seen[button] = true -- a panel has it, maybe another window's
			elseif down ~= (seen[button] == true) then
				seen[button], polled[button] = down, down
				local state = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
				onKey(state, { KeyCode = button, Position = Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 } :: any)
			end
			if typing ~= (typeKey ~= nil) or not (typing or context.isOpen()) then
				return -- closed, or for something else from now on
			end
		end
		if not recording and GuiService.SelectedObject then -- else the stick's own events arrive
			for _, key_ in STICKS do
				local stick = stickOf(key_)
				if stick then
					onKey(Enum.UserInputState.Change, stick)
				end
			end
		end
	end

	local function bindKey()
		if rank.key == look.ToggleKey then
			return
		end
		rank.key = look.ToggleKey
		ContextActionService:UnbindAction(toggleAction)
		local key = Config.KeyOf(look.ToggleKey)
		if not key or key == Enum.KeyCode.None then
			openKey = nil
			return
		end
		openKey = key
		ContextActionService:BindActionAtPriority(toggleAction, function(_: string, state: Enum.UserInputState)
			if recording or not isPressed(look.ToggleKey, key) then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and claims[look.ToggleKey] ~= "poll" then
				claims[look.ToggleKey] = "event"
				toggleKeys()
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY, key)
	end
	local function bindPad()
		local combo = VR.PadToggle(look.PadToggle)
		if not context.gamepad or rank.pad == combo then
			return
		end
		rank.pad = combo
		ContextActionService:UnbindAction(padAction)
		openButtons = Config.PadButtonsOf(rank.pad)
		if #openButtons == 0 then
			return
		end
		-- Above the panel's own keys, which would keep the D-pad for themselves
		ContextActionService:BindActionAtPriority(padAction, function(_: string, state: Enum.UserInputState, input: InputObject)
			if state ~= Enum.UserInputState.Begin or padMatch(rank.pad, input) == 0 then
				return Enum.ContextActionResult.Pass
			end
			take(input)
			if claims[rank.pad] ~= "poll" then
				claims[rank.pad] = "event"
				togglePad()
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY + 1, table.unpack(openButtons))
	end

	-- In VR the trigger is the mouse button of the laser. Where that points at nothing, it may only be a gamepad's.
	local function pulls(input: InputObject): boolean
		return VR.On() and context.arrange.Active() and (Keys.IsPress(input) or table.find(TRIGGERS, input.KeyCode) ~= nil)
	end

	local connections = {
		RunService.RenderStepped:Connect(poll),
		UserInputService.InputBegan:Connect(function(input, processed)
			if pulls(input) then
				context.arrange.Press(true)
				return -- not the mouse, which would end arranging, nor a shortcut
			end
			if isGamepad(input) then
				heldInVR[input.KeyCode] = VR.On() or nil
				-- Not by whether it was processed: games often use these buttons themselves
				if not recording and shared_.DrawerUITaken ~= input.KeyCode then
					pressPad(input)
				end
				return
			end
			pad.Stop() -- the mouse, a finger or the keyboard took over
			local mouse = string.find(input.UserInputType.Name, "^MouseButton") ~= nil
			if input.UserInputType ~= Enum.UserInputType.Keyboard and not mouse then
				if Keys.IsPress(input) then
					stopRecording(nil)
				end
				return
			end
			local key = keyOf(input)
			if recording and mouse and (recording.takes or (Keys.IsPress(input) and not Builder.Covers(recording.box, context.at(input)))) then
				stopRecording(nil) -- clicked elsewhere: what is typed next is not the new shortcut
			elseif recording and recording.takes == "Pad" then
				stopRecording(if clears(input) then "None" else nil)
			elseif recording then
				recording.key, recording.combo = key, comboOf(key)
			elseif not processed or (mouse and not anyBusy(context.at(input))) then
				-- A game that uses the button itself marks it as processed
				for _, keybind in keybinds do
					if isPressed(keybind.get(), key) then
						keybind.press({ key })
					end
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if pulls(input) then
				context.arrange.Press(false)
			end
			local key = keyOf(input)
			heldInVR[key :: any] = nil
			if shared_.DrawerUITaken == key then
				shared_.DrawerUITaken = nil
			end
			release(key)
			-- Recorded on release: on the press, the new key would already open or close the drawer
			-- Not the left button, see RecordClick: the box's own click may come after this, and would start again
			if recording and recording.key == key and not Keys.IsPress(input) then
				stopRecording(if clears(input) then "None" else recording.combo)
			end
		end),
		UserInputService.GamepadDisconnected:Connect(function()
			table.clear(heldInVR)
			pad.Stop() -- a direction that was held would go on
			release()
		end),
		UserInputService.WindowFocusReleased:Connect(function() -- let go in another program, a key sends nothing here
			table.clear(heldInVR)
			release()
		end),
	}

	return {
		Bind = function()
			bindKey()
			bindPad()
		end,
		Type = function(run)
			typeKey = run
			for _, key in PAD_KEYS do -- let go of, for the panel: it doesn't hear of that any more
				if key == Enum.KeyCode.Thumbstick1 or string.find(key.Name, "^DPad") then
					pad.Input(key, false, Vector3.zero)
				end
			end
			context.scroll(Vector3.zero)
			seeButtons()
			seeSticks()
			holdNavigation(run ~= nil or context.isOpen())
			ContextActionService:UnbindAction(typeAction)
			if run and context.gamepad then
				ContextActionService:BindActionAtPriority(typeAction, function(_: string, state: Enum.UserInputState, input: InputObject)
					return if isRepeat(state, input) then Enum.ContextActionResult.Sink else typed(state, input)
				end, false, PRIORITY + 3, table.unpack(TYPE_KEYS))
			end
		end,
		Hold = function(open)
			holdNavigation(open or typeKey ~= nil)
			if not open then
				stopRecording(nil)
				ContextActionService:UnbindAction(panelAction)
				return
			end
			seeButtons()
			seeSticks()
			local keys: { Enum.KeyCode } = if context.tabKeys then { Enum.KeyCode.Q, Enum.KeyCode.E } else {}
			if context.gamepad then
				table.move(PAD_KEYS, 1, #PAD_KEYS, #keys + 1, keys)
			end
			if #keys > 0 then
				ContextActionService:BindActionAtPriority(panelAction, onPanelKey, false, PRIORITY, table.unpack(keys))
			end
		end,
		Add = function(keybind)
			table.insert(keybinds, keybind)
		end,
		Record = function(takes, box, finish)
			recording = { takes = takes, box = box, finish = finish }
			if takes == "Pad" then
				recordPad()
			end
		end,
		StopRecording = stopRecording,
		RecordClick = function()
			if not recording or recording.key ~= Enum.UserInputType.MouseButton1 then
				return false
			end
			stopRecording(recording.combo)
			return true
		end,
		Destroy = function()
			release()
			for _, connection in connections do
				connection:Disconnect()
			end
			for _, action in { toggleAction, panelAction, padAction, recordAction, typeAction } do
				ContextActionService:UnbindAction(action)
			end
			holdNavigation(false)
			if ranks[context.title] == rank then
				ranks[context.title] = nil
			end
		end,
	}
end

return Keys
end)()

local Keyboard = (function()
-- A keyboard on the screen for a gamepad and VR, with the keys where Steam's has them. It opens for any text box, of the
-- panel or of the game, and to write in the chat. In VR, every pull of the trigger takes the cursor out of a text box,
-- wherever it points at. So the text is kept here, and at the end given to the box as if it had been typed in there.
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")


local Theme = Config.Theme

local Keyboard = {}

type Context = {
	title: string,
	shared: any, -- one table for every script on this client
	look: { Keyboard: boolean, IgnoreSticks: string },
	gamepad: boolean,
	root: Frame,
	board: VR.Board,
	keys: Keys.Keys,
	icons: Icons.Icons,
	skin: (root: Instance) -> (),
	put: (object: any, property: string, role: string) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	mover: (bar: TextButton, line: Frame, way: string) -> (), -- moves that board when it is held
	playSound: (effect: string, always: boolean?) -> (),
	toast: (message: string, level: string?, seconds: number?) -> (),
}
type Keyboard = {
	Active: () -> boolean,
	Chat: () -> (), -- opens it to write in the chat
	Over: (input: InputObject) -> boolean, -- that is on it
	Covers: (point: Vector3) -> boolean, -- there, on its own board in VR
	Leave: (root: Instance) -> (), -- closes it if it is for a text box in there
	Paint: () -> (), -- other colors or pictures
	Destroy: () -> (),
}

-- 15 wide. does: what a key without a character is for. button: does it too, on a gamepad
local function row(first: { Builder.KeySpec }, lower: string, upper: string, last: { Builder.KeySpec }): { Builder.KeySpec }
	for at = 1, #lower do
		table.insert(first, { width = 1, text = string.sub(lower, at, at), upper = string.sub(upper, at, at) })
	end
	return table.move(last, 1, #last, #first + 1, first)
end
local ROWS: { { Builder.KeySpec } } = {
	row({}, "`1234567890-=", "~!@#$%^&*()_+", { { width = 2, text = "Backspace", does = "Back", button = "ButtonX" } }),
	row({ { width = 1.5, text = "Tab", does = "Tab" } }, "qwertyuiop[]", "QWERTYUIOP{}", { { width = 1.5, text = "\\", upper = "|" } }),
	row({ { width = 1.75, text = "Caps", does = "Caps", button = "ButtonL3" } }, "asdfghjkl;'", 'ASDFGHJKL:"', {
		{ width = 2.25, text = "Enter", does = "Enter", button = "ButtonR2" },
	}),
	row({ { width = 2.25, text = "Shift", does = "Shift", button = "ButtonL2" } }, "zxcvbnm,./", "ZXCVBNM<>?", {
		{ width = 2.75, text = "Shift", does = "Shift", button = "ButtonL2" },
	}),
	{
		{ width = 1.25, text = "😀", does = "Emoji" },
		{ width = 7.75, text = "", does = "Space", button = "ButtonY" },
		{ width = 1.25, text = "◀", does = "Left" },
		{ width = 1.25, text = "▶", does = "Right" },
		{ width = 1.75, text = "Paste", does = "Paste" },
		{ width = 1.75, text = "⌨▼", does = "Hide" },
	},
}
-- One for each key with a character
local EMOJI: { string } = {}
for _, code in utf8.codes("😀😁😂🤣😅😊😍😘😎🤔😐🙄😏😴😢😭😡😱🤯🥳🤩😇🤗🤫😬🥺💀👻🤖👽💩👍👎👌👏🙏💪👋👀🔥✨🎉💯❤💔⭐🎮") do
	table.insert(EMOJI, utf8.char(code))
end
local TRIGGERS = { Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2 }

-- Few executors let scripts read what was copied. Without that, the key empties the text.
local readClipboard: (() -> string)? = getclipboard

type Key = {
	spec: Builder.KeySpec,
	cap: Builder.Keycap,
	draw: (hints: { Icons.Hint }) -> boolean, -- the button that does it too
	row: number,
	middle: number,
	emoji: string?,
	hot: boolean,
	shown: string,
}
-- send: for the chat, instead of the box
type Target = { box: TextBox?, send: ((text: string) -> ())?, about: string }

function Keyboard.New(context: Context): Keyboard
	local shared_, look, board = context.shared, context.look, context.board
	local target: Target? = nil
	local settling = false -- the box gets the cursor for a moment, to be given the text
	local first, openedAt = "", 0
	local text, caret = "", 0 -- the cursor is after that many bytes
	local shift, held, caps, emoji = false, false, false, false -- shift: for one character; held: with the trigger
	local ui: Builder.Keyboard? = nil -- made the first time
	local rows: { { Key } } = {}
	local all: { Key } = {}
	local focus: Key? = nil -- with a gamepad
	local connections: { RBXScriptConnection } = {}
	local holdCursor = Cursor.New()
	-- Goes on while it is held
	local again: { run: () -> (), at: number }? = nil
	local way: string? = nil
	-- While VR's trigger is held, the press can arrive again and again. Only the first one counts, until it is let go.
	local pressed, pulled = false, false -- on a key; the trigger as a button, which ends after the click does

	local function padded(): boolean -- a gamepad moves over the keys, and has buttons for some
		return context.gamepad and not VR.On()
	end

	-- --- looks ---
	local function characterOf(key: Key): string
		local spec, up = key.spec, shift or held
		if emoji and key.emoji then
			return key.emoji
		elseif spec.upper and (if string.find(spec.text, "%a") then up ~= caps else up) then
			return spec.upper
		end
		return spec.text
	end
	local function paint()
		for _, key in all do
			local spec, cap = key.spec, key.cap
			local lit = (spec.does == "Shift" and (shift or held)) or (spec.does == "Caps" and caps) or (spec.does == "Emoji" and emoji)
			local on = key == focus and padded()
			local shown = `{on} {key.hot} {lit} {emoji}`
			if not spec.does then
				cap.Main.Text = characterOf(key)
			end
			if key.shown == shown then
				continue
			end
			key.shown = shown
			-- As attributes too, for when the theme changes
			local function set(object: GuiObject, property: string, role: string)
				object:SetAttribute(property, role)
				context.put(object, property, role)
			end
			set(cap.Button, "BackgroundColor3", if on then "Accent" elseif key.hot then "Hover" elseif spec.does then "Background" else "Card")
			set(cap.Main, "TextColor3", if on then "OnAccent" elseif lit then "Accent" else "Text")
			cap.Small.Visible = not emoji
		end
	end
	local function paintText()
		local made, to = ui, target
		if made and to then
			local shown = `{string.sub(text, 1, caret)}|{string.sub(text, caret + 1)}`
			made.Text.Text = if text == "" then `| {to.about}` else (string.gsub(shown, "%s", " "))
			made.Text:SetAttribute("TextColor3", if text == "" then "Muted" else "Text")
			context.put(made.Text, "TextColor3", if text == "" then "Muted" else "Text")
			-- A long one: its end
			made.Text.TextXAlignment = if made.Text.TextBounds.X > made.Text.AbsoluteSize.X
				then Enum.TextXAlignment.Right
				else Enum.TextXAlignment.Left
		end
	end

	-- --- typing ---
	local function write(new: string, to: number)
		text, caret = new, to
		local box = if target then target.box else nil
		if box then
			box.Text = new -- for a list that is searched while one types
			if box:IsFocused() then
				box.CursorPosition = to + 1
			end
		end
		paintText()
	end
	local function insert(what: string)
		write(string.sub(text, 1, caret) .. what .. string.sub(text, caret + 1), caret + #what)
	end
	local function before(): number
		return if caret == 0 then 0 else (utf8.offset(text, -1, caret + 1) :: number) - 1
	end
	local function after(): number
		return if caret >= #text then #text else (utf8.offset(text, 2, caret + 1) :: number) - 1
	end
	local function move(to: number)
		write(text, to)
	end

	-- --- closing ---
	-- enter: as the Enter key. done: the box already has its text
	local function close(enter: boolean, done: boolean?)
		local was = target
		if not was then
			return
		end
		target, again, way = nil, nil, nil
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		if shared_.DrawerUITyping == context.title then
			shared_.DrawerUITyping = nil
		end
		context.keys.Type(nil)
		holdCursor(false)
		if ui then
			ui.Frame.Visible, ui.Mover.Visible = false, false
		end
		for _, key in all do
			key.hot = false -- Roblox may not tell that the laser left it
		end

		local box, typed, send = was.box, text, was.send
		if send then
			if box then
				box.Text = if enter then "" else typed
				box:ReleaseFocus()
			end
			if enter and string.find(typed, "%S") then
				send(typed)
			end
		elseif not box or done or not box.Parent then
			return
		elseif box:IsFocused() then
			box:ReleaseFocus(enter)
		elseif enter or typed ~= first then
			settling = true
			box:CaptureFocus()
			task.wait() -- its script may change the text as it gets the cursor
			box.Text = typed
			box:ReleaseFocus(enter)
			settling = false
		end
	end

	-- --- keys ---
	local function press(key: Key)
		local does = key.spec.does
		context.playSound("Click")
		if not does then
			insert(characterOf(key))
			shift = false
		elseif does == "Back" then
			local from = before()
			write(string.sub(text, 1, from) .. string.sub(text, caret + 1), from)
		elseif does == "Space" then
			insert(" ")
		elseif does == "Tab" then
			insert("\t")
		elseif does == "Left" then
			move(before())
		elseif does == "Right" then
			move(after())
		elseif does == "Shift" then
			shift = not shift
		elseif does == "Caps" then
			caps = not caps
		elseif does == "Emoji" then
			emoji = not emoji
		elseif does == "Paste" then
			if readClipboard then
				local ok, copied = pcall(readClipboard)
				if ok and type(copied) == "string" and utf8.len(copied) then
					insert(copied)
				end
			else
				write("", 0)
			end
		elseif does == "Enter" then
			local box = if target then target.box else nil
			if box and box.MultiLine and not (target :: Target).send then
				insert("\n")
			else
				close(true)
				return
			end
		else
			close(false)
			return
		end
		paint()
	end
	local function hold(run: () -> ())
		again = { run = run, at = os.clock() + Theme.PadDelay }
		run()
	end
	local function pressDown(key: Key)
		local does = key.spec.does
		if does == "Back" or does == "Left" or does == "Right" then
			hold(function()
				press(key)
			end)
		else
			press(key)
		end
	end
	local function keyFor(button: string): Key?
		for _, key in all do
			if key.spec.button == button then
				return key
			end
		end
		return nil
	end

	local function covers(point: Vector3?): boolean
		local made = ui
		if not target or not made or not point then
			return false
		end
		return Builder.Covers(made.Frame, point) or (made.Mover.Visible and Builder.Covers(made.Mover, point))
	end
	local function over(input: InputObject): boolean
		local point: Vector3? = input.Position
		if board.Floats() then
			point = (board.Aim(VR.Keyboard))
		end
		return covers(point)
	end

	-- --- gamepad ---
	local function step(to: string)
		local from = focus
		if not from then
			return
		end
		if to == "Left" or to == "Right" then
			local line = rows[from.row]
			local at = table.find(line, from) :: number
			focus = line[(at - 1 + (if to == "Right" then 1 else -1)) % #line + 1]
		else
			local line = rows[(from.row - 1 + (if to == "Down" then 1 else -1)) % #rows + 1]
			local best = line[1]
			for _, key in line do
				if math.abs(key.middle - from.middle) < math.abs(best.middle - from.middle) then
					best = key
				end
			end
			focus = best
		end
		context.playSound("Hover")
		paint()
	end
	local function head(to: string?)
		if to ~= way then
			way, again = to, nil
			if to then
				hold(function()
					step(to)
				end)
			end
		end
	end
	-- False: not for the keyboard
	local function onPad(button: Enum.KeyCode, state: Enum.UserInputState, position: Vector3): boolean
		local name, begin = button.Name, state == Enum.UserInputState.Begin
		local ended = state == Enum.UserInputState.End
		if VR.On() then
			local aimed: Key? = nil
			for _, key in all do
				aimed = if key.hot then key else aimed
			end
			if table.find(TRIGGERS, button) then
				if begin then
					pulled = true
				elseif ended then
					pressed, pulled = false, false
				end
				return covers((board.Aim(VR.Keyboard))) -- the laser clicks. The game's gun must not
			elseif name == "ButtonA" then
				if aimed and begin then
					pressDown(aimed)
				elseif ended then
					again = nil
				end
				return aimed ~= nil
			elseif name ~= "ButtonB" and not keyFor(name) then
				return false -- moving and turning, and the grips
			end
		end
		local toward = string.match(name, "^DPad(%a+)$")
		if button == Enum.KeyCode.Thumbstick1 then
			local x, y = position.X, position.Y
			if Config.HasStick(look.IgnoreSticks, button) or math.max(math.abs(x), math.abs(y)) < Theme.PadDeadzone then
				head(nil)
			elseif math.abs(x) > math.abs(y) then
				head(if x > 0 then "Right" else "Left")
			else
				head(if y > 0 then "Up" else "Down")
			end
		elseif toward then
			if begin then
				head(toward)
			elseif ended and way == toward then
				head(nil)
			end
		elseif name == "ButtonL2" then
			if begin or ended then
				held = begin
				paint()
			end
		elseif ended then
			again = nil
		elseif begin and name == "ButtonB" then
			close(false)
		elseif begin and (name == "ButtonL1" or name == "ButtonR1") then
			hold(function()
				move(if name == "ButtonL1" then before() else after())
			end)
		elseif begin then
			local key = if name == "ButtonA" then focus else keyFor(name)
			if key then
				pressDown(key)
			end
		end
		return true
	end

	-- --- opening ---
	local function paintHints()
		for _, key in all do
			local button = key.spec.button
			local shows = button and context.gamepad and not (VR.On() and string.find(button, "2$")) -- those click there
			key.draw({ { keys = if shows then button :: string else "" } })
		end
	end
	local function build(): Builder.Keyboard
		local made = Builder.Keyboard(ROWS)
		local characters = 0
		for index, caps_ in made.Rows do
			local line: { Key }, x = {}, 0
			for at, cap in caps_ do
				local spec = ROWS[index][at]
				if not spec.does then
					characters += 1
				end
				local key: Key = {
					spec = spec,
					cap = cap,
					draw = context.icons.Row(cap.Hint, Theme.Size.HintPicture),
					row = index,
					middle = x + spec.width / 2,
					emoji = if spec.does then nil else EMOJI[characters],
					hot = false,
					shown = "",
				}
				x += spec.width
				if spec.does == "Paste" and not readClipboard then
					cap.Main.Text = "Clear"
				end
				context.onHover(cap.Button, function(hot)
					key.hot = hot
					paint()
				end)
				cap.Button.InputBegan:Connect(function(input)
					if target and Keys.IsPress(input) and not pressed then
						pressed = true
						pressDown(key)
					end
				end)
				table.insert(line, key)
				table.insert(all, key)
			end
			table.insert(rows, line)
		end
		context.mover(made.Mover, made.MoverLine, VR.Keyboard)
		ui = made
		return made
	end
	local function open(new: Target)
		local owner = shared_.DrawerUITyping -- several scripts can have one, and all hear of the text box
		if owner and owner ~= context.title then
			return
		end
		shared_.DrawerUITyping = context.title
		target, openedAt = new, os.clock()
		shift, held, caps, emoji = false, false, false, false
		pressed, pulled = false, false
		local box = new.box
		text = if box then box.Text else ""
		first, caret = text, #text

		local made = ui or build()
		focus = rows[3][6] -- G, in the middle
		local layer = board.Layer(VR.Keyboard)
		local frame = made.Frame
		frame.Parent = layer or context.root
		frame.AnchorPoint = Vector2.new(0.5, if layer then 0.5 else 1)
		frame.Position = if layer then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 1, -Theme.Size.KeyboardMargin)
		made.Mover.Parent, made.Mover.Visible = frame.Parent, layer ~= nil
		if layer then
			board.Again(VR.Keyboard)
		end
		context.skin(frame)
		context.skin(made.Mover)
		paintHints()
		paint()
		paintText()
		frame.Visible = true
		context.keys.Type(onPad)
		holdCursor(VR.On()) -- some games turn the laser off

		local function on(signal: RBXScriptSignal, run: (...any) -> ())
			table.insert(connections, signal:Connect(run))
		end
		on(RunService.RenderStepped, function()
			local repeats = again
			if box and not box.Parent then
				close(false, true)
			elseif repeats and os.clock() >= repeats.at then
				repeats.at = os.clock() + Theme.PadRepeat
				repeats.run()
			end
		end)
		on(UserInputService.InputEnded, function(input: InputObject)
			if Keys.IsPress(input) then
				again, pressed = nil, pulled
			end
		end)
		on(UserInputService.InputBegan, function(input: InputObject)
			-- Elsewhere, so the box has lost the cursor by now, unless that was on the box. Shooting must not lose a chat message.
			if box and not new.send and Keys.IsPress(input) and not over(input) and not box:IsFocused() then
				close(false)
			end
		end)
		if box then
			-- Also typed with a real keyboard, or changed by the box's script
			local function sync()
				if box:IsFocused() then
					text = box.Text
					caret = if box.CursorPosition > 0 then math.min(#text, box.CursorPosition - 1) else #text
					paintText()
				end
			end
			on(box:GetPropertyChangedSignal("Text"), sync)
			on(box:GetPropertyChangedSignal("CursorPosition"), sync)
			on(box.FocusLost, function(enter: boolean, cause: InputObject?)
				local device = if cause then cause.UserInputType else nil
				-- By a click: InputBegan knows where. By nothing: a script did it, but not one that reacts to it opening
				if enter or device == Enum.UserInputType.Keyboard or (not device and os.clock() - openedAt > 0.3) then
					close(false, true)
				end
			end)
		end
	end

	-- --- the text boxes ---
	local function onFocus(box: TextBox)
		if settling or not look.Keyboard or not box.TextEditable then
			return
		elseif not VR.On() and not (context.gamepad and string.find(UserInputService:GetLastInputType().Name, "^Gamepad")) then
			return
		end
		if target then
			if target.box == box then
				return
			end
			close(false)
			if not box:IsFocused() then -- the one before needed the cursor once more
				box:CaptureFocus()
			end
		end
		open({ box = box, about = box.PlaceholderText })
	end

	local function channelOf(bar: ChatInputBarConfiguration?): TextChannel?
		local channels = TextChatService:FindFirstChild("TextChannels")
		return (bar and bar.TargetTextChannel) or (channels and channels:FindFirstChild("RBXGeneral")) :: any
	end
	local function send(message: string)
		local channel = channelOf(TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration"))
		task.spawn(function()
			local ok, sent = pcall(function(): string
				return (channel :: TextChannel):SendAsync(message).Status.Name
			end)
			if not ok or (sent ~= "Success" and sent ~= "Sending") then
				context.toast(`The chat didn't take the message: {sent}`, "Warn")
			end
		end)
	end
	local ABOUT_CHAT = "Write in the chat"

	local always = { UserInputService.TextBoxFocused:Connect(onFocus) }
	-- Roblox doesn't tell scripts about its own chat box there
	local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if bar then
		table.insert(always, bar:GetPropertyChangedSignal("IsFocused"):Connect(function()
			local box = bar.TextBox
			if bar.IsFocused and box and not target and look.Keyboard and (VR.On() or (context.gamepad and string.find(UserInputService:GetLastInputType().Name, "^Gamepad"))) then
				open({ box = box, send = send, about = ABOUT_CHAT })
			end
		end))
	end

	return {
		Active = function()
			return target ~= nil
		end,
		Chat = function()
			if target then
				close(false)
			elseif channelOf(bar) then
				open({ send = send, about = ABOUT_CHAT })
			else
				context.toast("This game has no chat to write in", "Warn")
			end
		end,
		Over = over,
		Covers = covers,
		Leave = function(root)
			local box = if target then target.box else nil
			if box and box:IsDescendantOf(root) then
				close(false)
			end
		end,
		Paint = function()
			if ui then
				context.skin(ui.Frame) -- in VR it isn't with the rest
				context.skin(ui.Mover)
				paintHints()
			end
		end,
		Destroy = function()
			close(false, true)
			for _, connection in always do
				connection:Disconnect()
			end
		end,
	}
end

return Keyboard
end)()

local Overlays = (function()
-- Small windows over the game. Unpinned ones show only while the panel is open; clicks go through pinned ones when it is closed.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")


local Overlays = {}

-- How it starts. The user can change all of it in the Overlays tab.
type First = {
	Show: boolean?, -- default true
	Pinned: boolean?,
	TextSize: number?, -- 8 to 40, default 13
	Width: number?, -- pixels, 100 to 600, default 200
	Height: number?, -- pixels, at least; default 0: as tall as its text
	Opacity: number?, -- percent, of the background, default 90
	TextColor: Color3?, -- this and Background: the theme's if left out
	Background: Color3?,
	Align: string?, -- "Left" (default) | "Center" | "Right"
	Bold: boolean?,
	Border: boolean?, -- default true
	BorderOpacity: number?, -- percent, default 100
	BorderColor: Color3?, -- the theme's if left out
	-- One of Shades.Styles, default "Solid". Those with two colors go from the color to the one with a 2.
	TextStyle: string?,
	TextLetters: boolean?, -- color each letter
	TextColor2: Color3?,
	BackgroundStyle: string?,
	Background2: Color3?,
	BorderStyle: string?,
	BorderColor2: Color3?,
	TextOutline: number?, -- pixels, 0 to 4, default 0
	TextOutlineOpacity: number?, -- percent, default 100
	TextOutlineStyle: string?,
	TextOutlineColor: Color3?, -- default black
	TextOutlineColor2: Color3?,
	Title: boolean?, -- its name also shows while the panel is closed
	Lines: { string }?, -- for the performance overlay, see Config.OverlayLines
}
type Options = First & {
	Name: string,
	Text: string | () -> string, -- a function runs once a second and after every change
}
type Context = {
	gui: Frame,
	container: Frame, -- where they line up until dragged
	guideX: Frame, -- the lines to show while one is dragged
	guideY: Frame,
	saved: { [string]: Config.OverlayState },
	look: Config.OverlayState, -- of all of them
	isOpen: () -> boolean,
	shows: () -> boolean, -- false: the user turned all of them off
	way: (name: string) -> string, -- one of VR.Ways: where it is in VR
	layer: (way: string) -> Frame, -- what it is on there. gui, if it isn't separate from the panel
	place: (object: GuiObject, point: Config.Point, near: boolean?) -> (),
	draggable: (
		grip: GuiObject,
		object: GuiObject,
		canDrag: (at: Vector3) -> boolean,
		keep: (point: Config.Point) -> (),
		adjust: (point: Config.Point) -> Config.Point,
		moving: (on: boolean) -> ()
	) -> (),
	setAside: (on: boolean) -> (), -- moves the panel out of the way
	startDrag: (input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?) -> (),
	isPress: (input: InputObject) -> boolean,
	at: (input: InputObject) -> Vector3, -- where it is
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	tip: (object: GuiObject, text: string, when: () -> boolean) -> (),
	snaps: () -> boolean,
	failure: (what: string) -> (problem: any) -> (),
	windowButton: (button: TextButton, isOn: () -> boolean, click: () -> ()) -> () -> (),
	skin: (root: Instance) -> (),
	color: (name: string) -> Color3, -- of the theme
	shades: Shades.Shades,
	save: () -> (),
}
-- What has a look: an overlay, or all of them together
type Look = {
	name: string,
	get: (key: string) -> any, -- one of Config.OverlayLook, and for an overlay "show" | "pin"
	set: (key: string, value: any) -> (),
	save: () -> { [string]: any }, -- all of it but Lines, as it is saved
	load: (values: { [string]: any }) -> (), -- what was saved. What isn't in there or doesn't fit stays.
	resetLook: () -> (),
	resetPosition: () -> (),
}
type Entry = {
	overlay: Look,
	frame: Frame,
	way: () -> string,
	layer: () -> Frame, -- see Context
	layout: () -> (),
	update: () -> (),
	visible: () -> boolean,
	free: () -> boolean, -- on a board of its own, where nobody moved it yet
	where: () -> Vector2, -- its top left corner
	move: (to: Vector2, snap: boolean) -> (),
	-- height: nil to leave it. corner: stays there, also where it would grow the other way
	resize: (width: number, height: number?, corner: Vector2?) -> (),
	reset: () -> (), -- its place and size
}
type Overlays = {
	Entries: { Entry },
	Peek: (entry: Entry?) -> (), -- shows this one even if it is hidden
	HideGuides: () -> (),
	Add: (options: Options) -> Look,
	AddPerformance: (options: First?) -> Look,
	-- One look for all. What is changed here counts for every overlay, until it is changed on one.
	All: Look,
	Changed: (() -> ())?, -- a look, or what shows: the Overlays tab follows
	Layout: () -> (), -- the panel opened, closed or moved
	Update: () -> (), -- texts
	Reset: () -> (),
	Covers: (point: Vector3) -> boolean, -- whether one that shows is there
	Destroy: () -> (),
}

-- Where one side of something should go, if at is close to an edge or the middle of the screen or of another one, and
-- where the line is that it is then on. others: { start, length }
function Overlays.Snap(at: number, length: number, screen: number, middle: number, others: { { number } }): (number, number?)
	local margin, gap = Config.Theme.Size.HandleMargin, Config.Theme.Space.Small
	local best, line, distance = at, nil :: number?, Config.Theme.Size.Snap + 1
	-- part: how much of its length is before the line. away: how far from the line it stays
	local function try(place: number, part: number, away: number)
		local start = place - length * part + away
		if math.abs(start - at) < distance then
			best, line, distance = start, math.round(place), math.abs(start - at)
		end
	end
	try(0, 0, 0)
	try(margin, 0, 0)
	try(middle, 0.5, 0)
	try(screen - margin, 1, 0)
	try(screen, 1, 0)
	for _, other in others do
		local from, to = other[1], other[1] + other[2]
		try(from, 0, 0)
		try(to, 1, 0)
		try((from + to) / 2, 0.5, 0)
		try(to, 0, gap)
		try(from, 1, -gap)
	end
	return math.round(best), line
end

-- The middle of the whole screen, from top to bottom. The panel's own area starts below Roblox's top bar.
local function middleOf(height: number): number
	local camera = workspace.CurrentCamera
	if VR.On() then
		return height / 2 -- the camera's size is that of the headset, not of the board the menus are on
	end
	local whole = if camera then camera.ViewportSize.Y else height
	return if whole > height then whole / 2 - GuiService:GetGuiInset().Y else height / 2
end

-- Where the user put it. VR has its own.
local function spotOf(state: Config.OverlayState): Config.Point?
	local x, y = state.x, state.y
	if VR.On() then
		x, y = state.vrX, state.vrY
	end
	return if x and y then { x = x, y = y } else nil
end
local function keepSpot(state: Config.OverlayState, x: number?, y: number?)
	if VR.On() then
		state.vrX, state.vrY = x, y
	else
		state.x, state.y = x, y
	end
end
local function forgetSpot(state: Config.OverlayState)
	keepSpot(state, nil, nil)
end

-- The usual look. The colors that are not in it are the theme's.
local LOOK: { [string]: any } = {
	TextSize = Config.Theme.TextSize.Small,
	Width = Config.Theme.Size.Overlay,
	Height = 0,
	Opacity = 90,
	Align = "Left",
	Bold = false,
	Border = true,
	BorderOpacity = 100,
	Title = false,
	TextStyle = "Solid",
	TextLetters = false,
	TextColor2 = Color3.fromHex("#b44dff"),
	BackgroundStyle = "Solid",
	Background2 = Color3.fromHex("#1d0a2e"),
	BorderStyle = "Solid",
	BorderColor2 = Color3.fromHex("#b44dff"),
	TextOutline = 0,
	TextOutlineOpacity = 100,
	TextOutlineStyle = "Solid",
	TextOutlineColor = Color3.new(),
	TextOutlineColor2 = Color3.fromHex("#b44dff"),
}
local THEMES = { TextColor = "Text", Background = "Background", BorderColor = "Border", TextOutlineColor = "TextOutline" } -- their names in the theme, if it has them

function Overlays.New(context: Context): Overlays
	local entries: { Entry } = {}
	local list = context.container:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local timer: thread? = nil
	local frames: RBXScriptConnection? = nil
	local performance_: Entry? = nil
	local peeked: Entry? = nil
	local count, total, worst = 0, 0, 0 -- frames since the last tick

	local function update()
		for _, entry in entries do
			entry.update()
		end
	end

	local readings: { [string]: string } = {} -- by Config.OverlayLines
	local function measure()
		if count > 0 then
			readings.FPS = string.format("FPS: %d", math.round(count / total))
			readings.Frame = string.format("Frame: %.1f ms", total / count * 1000)
			readings.Slowest = string.format("Slowest: %.1f ms", worst * 1000)
			readings.Memory = string.format("Memory: %d MB", math.round(Stats:GetTotalMemoryUsageMb()))
			readings.Ping = string.format("Ping: %d ms", math.round(Players.LocalPlayer:GetNetworkPing() * 1000))
			count, total, worst = 0, 0, 0
		end
	end

	-- Nothing runs while nothing shows
	local function run()
		local any = false
		for _, entry in entries do
			any = any or entry.visible()
		end
		if any and not timer then
			timer = task.spawn(function()
				while true do
					task.wait(1)
					measure()
					update()
				end
			end)
		elseif not any and timer then
			task.cancel(timer)
			timer = nil
		end
		local measuring = performance_ ~= nil and performance_.visible()
		if measuring and not frames then
			frames = RunService.RenderStepped:Connect(function(seconds)
				count += 1
				total += seconds
				worst = math.max(worst, seconds)
			end)
		elseif not measuring and frames then
			frames:Disconnect()
			frames = nil
		end
	end

	local function hideGuides()
		context.guideX.Visible, context.guideY.Visible = false, false
	end

	-- On boards of their own in VR, those that nobody moved go below each other here. A list on each board would not do:
	-- the boards that aren't on a hand can be in the same place. Those that stay when the panel closes come first.
	-- One that was moved keeps its row, so that the others don't jump.
	local function lineUp()
		local margin, rows = Config.Theme.Size.HandleMargin, {} :: { [string]: number }
		for _, pinned in { true, false } do
			for _, entry in entries do
				if entry.visible() and entry.overlay.get("pin") == pinned then
					local board = if VR.SizeOf(entry.way()) then entry.way() else ""
					local y = rows[board] or margin
					if entry.free() then
						context.place(entry.frame, { x = margin, y = y })
					end
					rows[board] = y + entry.frame.AbsoluteSize.Y + Config.Theme.Space.Small
				end
			end
		end
	end

	local function layoutAll()
		for _, entry in entries do
			entry.layout()
		end
		lineUp()
		run()
		update()
	end

	local shared = context.look
	-- The first of the states that has it, else what it is without
	local function read(key: string, states: { Config.OverlayState }, defaults: { [string]: any }): any
		for _, state in states do
			if state[key] ~= nil then
				return if key == "show" or key == "pin" then state[key] else Config.CleanOverlay(key, state[key])
			end
		end
		return if defaults[key] == nil and THEMES[key] then context.color(THEMES[key]) else defaults[key]
	end
	local overlays: Overlays
	local function changed()
		context.save()
		layoutAll()
		if overlays.Changed then
			overlays.Changed()
		end
	end
	local function save(look: Look): { [string]: any }
		local values: { [string]: any } = {}
		for _, key in Config.OverlayLook do
			if key ~= "Lines" then
				values[key] = Config.Encode(look.get(key))
			end
		end
		return values
	end
	-- What isn't different isn't stored, so that it can go on following the theme
	local function load(values: { [string]: any }, looks: { Look }, store: (key: string, value: any) -> ())
		for _, key in Config.OverlayLook do
			local value = Config.Encode(Config.CleanOverlay(key, values[key]))
			for _, look in if value == nil or key == "Lines" then {} else looks do
				if not Config.Same(Config.Encode(look.get(key)), value) then
					store(key, value)
					break
				end
			end
		end
		changed()
	end
	local all: Look
	local function share(key: string, value: any) -- value: as it is saved
		shared[key] = value
		for _, state in context.saved do
			state[key] = nil
		end
	end
	all = {
		name = "All overlays",
		get = function(key)
			return read(key, { shared }, LOOK)
		end,
		set = function(key, value)
			local new = Config.Encode(value)
			if not Config.Same(Config.Encode(all.get(key)), new) then
				share(key, new)
				changed()
			end
		end,
		save = function()
			return save(all)
		end,
		load = function(values)
			local looks = { all }
			for _, entry in entries do
				table.insert(looks, entry.overlay)
			end
			load(values, looks, share)
		end,
		resetLook = function()
			for _, key in Config.OverlayLook do
				if key ~= "Lines" then
					share(key, nil)
				end
			end
			changed()
		end,
		resetPosition = function()
			for _, state in context.saved do
				forgetSpot(state)
			end
			changed()
		end,
	}

	local function add(options: Options): Entry
		local name = options.Name
		local failed = context.failure(`the text of "{name}"`)
		for _, other in entries do
			assert(other.overlay.name ~= name, `DrawerUI: there is already an overlay called "{name}"`)
		end
		local ui = Builder.Overlay(name)
		local defaults = table.clone(LOOK)
		defaults.show, defaults.pin = options.Show ~= false, options.Pinned == true
		for _, key in Config.OverlayLook do
			local value = (options :: any)[key]
			if value ~= nil then
				defaults[key] = Config.CleanOverlay(key, value)
				assert(defaults[key] ~= nil, `DrawerUI: the overlay "{name}" has a {key} that doesn't fit it: {value}`)
			end
		end
		local state: Config.OverlayState = context.saved[name] or {}
		context.saved[name] = state
		local place = #entries + 1
		local hot = false -- the mouse is on it
		ui.Frame.Parent = context.container

		local overlay: Look
		local entry: Entry
		local function get(key: string): any
			return read(key, { state, shared }, defaults)
		end
		local function visible(): boolean
			return peeked == entry or (context.shows() and get("show") and (context.isOpen() or get("pin")))
		end
		local function specOf(style: string, from: string): Shades.Spec?
			return context.shades.Spec(get(style), THEMES[from], get(from), get(`{from}2`))
		end
		local function paint(target: Instance, property: string, style: string, from: string)
			local medium = context.shades.Set(target, property, specOf(style, from), get("TextLetters"), visible)
			if medium ~= "Follow" then
				(target :: any)[property] = if medium == "Gradient" then Color3.new(1, 1, 1) else get(from)
			end
		end
		local paintPin: () -> ()
		local function set(key: string, value: any)
			local new = Config.Encode(value)
			if not Config.Same(Config.Encode(get(key)), new) then
				state[key] = new
				changed()
			end
		end
		local function resetLook()
			for _, key in Config.OverlayLook do
				state[key] = nil
			end
			changed()
		end
		local function resetPosition()
			forgetSpot(state)
			changed()
		end
		overlay = {
			name = name,
			get = get,
			set = set,
			resetLook = resetLook,
			resetPosition = resetPosition,
			save = function()
				return save(overlay)
			end,
			load = function(values)
				load(values, { overlay }, function(key, value)
					state[key] = value
				end)
			end,
		}
		paintPin = context.windowButton(ui.Pin, function()
			return get("pin")
		end, function()
			set("pin", not get("pin"))
		end)
		context.windowButton(ui.Close, function()
			return false
		end, function()
			set("show", false)
		end)
		local function layer(): Frame
			return context.layer(context.way(name))
		end
		local function separate(): boolean
			return layer() ~= context.gui
		end
		local function snapped(point: Config.Point): Config.Point
			if not context.snaps() then
				return point -- the setting can't change during a drag, so no line shows
			end
			local size, screen, origin = ui.Frame.AbsoluteSize, context.gui.AbsoluteSize, context.gui.AbsolutePosition
			local across: { { number } }, down: { { number } } = {}, {}
			for _, other in entries do
				if other.frame ~= ui.Frame and other.visible() and other.layer() == layer() then
					local at, otherSize = other.frame.AbsolutePosition - origin, other.frame.AbsoluteSize
					table.insert(across, { at.X, otherSize.X })
					table.insert(down, { at.Y, otherSize.Y })
				end
			end
			local x, lineX = Overlays.Snap(point.x, size.X, screen.X, screen.X / 2, across)
			local y, lineY = Overlays.Snap(point.y, size.Y, screen.Y, middleOf(screen.Y), down)
			context.guideX.Parent, context.guideY.Parent = layer(), layer()
			context.guideX.Visible, context.guideY.Visible = lineX ~= nil, lineY ~= nil
			context.guideX.Position = UDim2.fromOffset(math.min(lineX or 0, screen.X - 1), 0)
			context.guideY.Position = UDim2.fromOffset(0, math.min(lineY or 0, screen.Y - 1))
			return { x = x, y = y }
		end
		context.draggable(ui.Frame, ui.Frame, function(at)
			-- On a board of its own, Arrange does it: Roblox may not tell what the laser is on
			return context.isOpen() and not separate() and not (ui.Resize.Visible and Builder.Covers(ui.Resize, at))
		end, function(point)
			keepSpot(state, point.x, point.y)
		end, snapped, function(on)
			context.setAside(on)
			if not on then
				hideGuides()
			end
		end)
		local function resize(width: number, height: number?, corner: Vector2?)
			local grows = list.HorizontalAlignment == Enum.HorizontalAlignment.Left and list.VerticalAlignment == Enum.VerticalAlignment.Top
			if corner and not grows and not separate() and not spotOf(state) then
				-- Lined up from the right or the bottom, it would grow away from the mouse
				keepSpot(state, corner.X, corner.Y)
			end
			set("Width", Config.CleanOverlay("Width", width))
			if height then
				set("Height", Config.CleanOverlay("Height", height))
			end
		end
		local pressedAt = -math.huge
		ui.Resize.InputBegan:Connect(function(input)
			if not context.isPress(input) or separate() then
				return
			elseif os.clock() - pressedAt < Config.Theme.DoubleClick then
				state.Width, state.Height = nil, nil
				changed()
				return
			end
			pressedAt = os.clock()
			local from, start, taller = context.at(input), ui.Frame.AbsoluteSize, false
			local corner = ui.Frame.AbsolutePosition - context.gui.AbsolutePosition
			context.startDrag(input, function(position)
				local by = position - from
				taller = taller or math.abs(by.Y) >= Config.Theme.Size.DragStart -- else its height goes on fitting the text
				resize(start.X + by.X, if taller then start.Y + by.Y else nil, if by.Magnitude >= Config.Theme.Size.DragStart then corner else nil)
			end)
		end)
		local function paintControls()
			local shows = hot and context.isOpen()
			ui.Controls.Visible, ui.Resize.Visible = shows, shows
		end
		context.onHover(ui.Frame, function(value)
			hot = value
			paintControls()
		end)
		context.tip(ui.Frame, name, function()
			return context.isOpen() and not separate()
		end)
		ui.Frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			local spot = spotOf(state)
			if spot then
				context.place(ui.Frame, spot) -- it grew or shrank with its text: still all in sight
			elseif separate() then
				lineUp()
			end
		end)
		context.skin(ui.Frame)
		paintPin()

		entry = {
			overlay = overlay,
			frame = ui.Frame,
			way = function()
				return context.way(name)
			end,
			layer = layer,
			visible = visible,
			free = function()
				return separate() and spotOf(state) == nil
			end,
			where = function()
				if ui.Frame.Parent == context.container then
					return ui.Frame.AbsolutePosition - context.gui.AbsolutePosition
				end
				return Vector2.new(ui.Frame.Position.X.Offset, ui.Frame.Position.Y.Offset)
			end,
			move = function(to: Vector2, snap: boolean)
				local point = { x = to.X, y = to.Y }
				context.place(ui.Frame, if snap then snapped(point) else point)
				keepSpot(state, ui.Frame.Position.X.Offset, ui.Frame.Position.Y.Offset)
				context.save()
			end,
			resize = resize,
			reset = function()
				forgetSpot(state)
				state.Width, state.Height = nil, nil
				changed()
			end,
			layout = function()
				local open = context.isOpen()
				ui.Frame.Visible = visible()
				ui.Frame.Active = open
				paintControls()
				paintPin()
				-- The pinned ones stay when the panel closes, so they come first: the others going must not move them
				local first = get("pin") == (list.VerticalAlignment == Enum.VerticalAlignment.Top)
				ui.Frame.LayoutOrder = if first then place else place + 1000
				ui.Title.Visible = get("Title")
				ui.Limit.MinSize = Vector2.new(0, math.max(Config.Theme.Size.CloseButton, get("Height")))
				ui.Frame.Size = UDim2.fromOffset(get("Width"), 0)
				ui.Frame.BackgroundTransparency = 1 - get("Opacity") / 100
				paint(ui.Frame, "BackgroundColor3", "BackgroundStyle", "Background")
				ui.Stroke.Enabled = get("Border")
				ui.Stroke.Transparency = 1 - get("BorderOpacity") / 100
				paint(ui.Stroke, "Color", "BorderStyle", "BorderColor")
				ui.Text.TextSize = get("TextSize")
				for _, text in { ui.Title, ui.Text } do
					paint(text, "TextColor3", "TextStyle", "TextColor")
					context.shades.Outline(text, {
						size = get("TextOutline"),
						opacity = get("TextOutlineOpacity"),
						color = get("TextOutlineColor"),
						spec = specOf("TextOutlineStyle", "TextOutlineColor"),
					}, visible)
				end
				ui.Text.Font = if get("Bold") then Config.Theme.FontBold else Config.Theme.Font
				ui.Text.TextXAlignment = (Enum.TextXAlignment :: any)[get("Align")]
				local spot = spotOf(state)
				if spot or separate() then
					ui.Frame.Parent = layer()
				else
					ui.Frame.Parent = context.container
				end
				if spot then
					context.place(ui.Frame, spot)
				end
			end,
			update = function()
				if visible() then
					ui.Text.Text = Config.TextOf(options.Text, failed)
				end
			end,
		}
		table.insert(entries, entry)
		return entry
	end

	overlays = {
		Entries = entries,
		Peek = function(entry)
			peeked = entry
			layoutAll()
		end,
		HideGuides = hideGuides,
		Changed = nil :: (() -> ())?,
		Add = function(options)
			local entry = add(options)
			layoutAll()
			return entry.overlay
		end,
		AddPerformance = function(options)
			local first: any = if options then table.clone(options) else {}
			local entry: Entry
			first.Name = "Performance"
			first.Lines = first.Lines or { "FPS", "Frame", "Slowest", "Memory" }
			first.Text = function()
				local lines: { string } = {}
				for _, line in entry.overlay.get("Lines") do
					table.insert(lines, readings[line])
				end
				return if next(readings) then table.concat(lines, "\n") else "Measuring…"
			end
			entry = add(first)
			performance_ = entry
			layoutAll()
			return entry.overlay
		end,
		All = all,
		Layout = layoutAll,
		Update = update,
		Reset = function()
			table.clear(shared)
			for _, state in context.saved do
				local x, y, vrX, vrY = state.x, state.y, state.vrX, state.vrY
				table.clear(state)
				if VR.On() then
					state.x, state.y = x, y
				else
					state.vrX, state.vrY = vrX, vrY
				end
			end
			changed()
		end,
		Covers = function(point)
			for _, entry in entries do
				if entry.visible() and entry.layer() == context.gui and Builder.Covers(entry.frame, point) then
					return true
				end
			end
			return false
		end,
		Destroy = function()
			if timer then
				task.cancel(timer)
			end
			if frames then
				frames:Disconnect()
			end
		end,
	}
	return overlays
end

return Overlays
end)()

local Arrange = (function()
-- Moving, resizing, pinning and showing the overlays with a gamepad, while the panel is out of the way.
local RunService = game:GetService("RunService")


local Theme = Config.Theme

local Arrange = {}

type Context = {
	gui: Frame,
	overlays: Overlays.Overlays,
	pad: Gamepad.Gamepad,
	look: { Scale: number },
	gamepad: boolean, -- the script allows one
	board: () -> VR.Board,
	setAside: (on: boolean) -> (), -- moves the panel out of the way
	skin: (root: Instance) -> (),
	icons: Icons.Icons,
	playSound: (effect: string, always: boolean?) -> (),
}
type Arrange = {
	Active: () -> boolean,
	Ready: () -> boolean, -- there is something to arrange, and something to do it with
	Start: () -> (),
	Stop: () -> (),
	Input: (key: Enum.KeyCode, held: boolean, position: Vector3) -> (),
	Press: (on: boolean) -> (), -- the trigger of the laser: takes what it points at along
}

local WAYS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.DPadUp] = Vector2.new(0, -1),
	[Enum.KeyCode.DPadDown] = Vector2.new(0, 1),
	[Enum.KeyCode.DPadLeft] = Vector2.new(-1, 0),
	[Enum.KeyCode.DPadRight] = Vector2.new(1, 0),
}

function Arrange.New(context: Context): Arrange
	local overlays, pad = context.overlays, context.pad
	local at = 0 -- the picked one. It is picked again the next time
	local ui: Builder.Arrange? = nil
	local drawHints: (hints: { Icons.Hint }) -> boolean
	local connection: RBXScriptConnection? = nil
	local sticks: { [Enum.KeyCode]: Vector2 } = {}
	local way: Enum.KeyCode? = nil -- held on the D-pad
	local nextAt = 0
	-- Where it would be without snapping, and its size without rounding, while a stick is pushed
	local spot: Vector2? = nil
	local size: Vector2? = nil
	-- The laser holds the picked one, or its corner: where that was
	local pulled: { from: Vector3, start: Vector2, size: Vector2, corner: boolean, moved: boolean }? = nil
	local holding = false -- in VR, the whole board that the picked one is on

	local function picked(): Overlays.Entry
		return overlays.Entries[at]
	end

	local function draw()
		local bar = ui
		if not bar then
			return
		end
		local hints: { Icons.Hint } = {}
		local function hint(keys: string, does: string)
			table.insert(hints, { keys = keys, does = does })
		end
		local way = picked().way()
		local grip = context.board().Grip(way)
		if holding then
			bar.Title.Text = "Move your hand, then let go"
			hint("Thumbstick2", if VR.SizeOf(way) then "Larger / smaller" else "Nearer / farther")
			hint("ButtonY", "Reset place and size")
			drawHints(hints)
			return
		end
		local entry = picked()
		local shown, pinned = entry.overlay.get("show"), entry.overlay.get("pin")
		local state = if not shown then "Hidden" elseif pinned then "Pinned" else "Shows with the menu"
		bar.Title.Text = `{entry.overlay.name}  ·  {at} of {#overlays.Entries}  ·  {state}`
		if context.board().Floats() then
			hint("Trigger + drag", "Move, or resize at the corner")
			if not context.gamepad then
				hint("Trigger", "Here: done")
				drawHints(hints)
				return
			end
		end
		if grip then
			hint(grip, "Hold to move and tilt all that is there")
		end
		if #overlays.Entries > 1 then
			hint(if not grip then "ButtonL1 / ButtonR1" elseif grip == "ButtonL1" then "ButtonR1" else "ButtonL1", "Next overlay")
		end
		hint("Thumbstick1", "Move")
		if not VR.On() then
			hint("DPad", "Move a bit")
		end
		hint("Thumbstick2", "Resize")
		hint("ButtonA", if pinned then "Unpin" else "Pin")
		hint("ButtonX", if shown then "Hide" else "Show")
		hint("ButtonY", "Reset place and size")
		hint("ButtonB", "Done")
		drawHints(hints)
	end

	local function pick(index: number)
		at = index
		spot, size, way = nil, nil, nil
		overlays.HideGuides()
		overlays.Peek(picked())
		if ui then
			ui.Ring.Parent = picked().layer()
		end
		draw()
	end

	-- How many pixels a stick asks for. A light push is slow, to be exact.
	local function pushed(key: Enum.KeyCode, seconds: number): Vector2?
		local push = sticks[key]
		if not push or push.Magnitude < Theme.PadDrift then
			return nil
		end
		return push * push.Magnitude * Theme.PadSpeed * seconds
	end
	local function clamp(point: Vector2): Vector2
		local room = context.gui.AbsoluteSize - picked().frame.AbsoluteSize
		return Vector2.new(math.clamp(point.X, 0, math.max(0, room.X)), math.clamp(point.Y, 0, math.max(0, room.Y)))
	end

	local function step(seconds: number)
		local bar = ui
		if not bar then
			return
		end
		local entry = picked()
		local growAll = if holding then pushed(Enum.KeyCode.Thumbstick2, seconds) else nil
		if growAll then
			local way_ = entry.way()
			-- Up is larger on a hand, and farther elsewhere
			context.board().Grow(way_, (if VR.SizeOf(way_) then -growAll.Y else growAll.Y) / 10) -- 70% a second
		end
		local pull = pulled
		local point = if pull then context.board().Aim(entry.way()) else nil
		if pull and point then
			local by = Vector2.new(point.X - pull.from.X, point.Y - pull.from.Y)
			pull.moved = pull.moved or by.Magnitude >= Theme.Size.DragStart * 2 -- pulling the trigger shakes the laser
			if pull.moved and pull.corner then
				entry.resize(pull.size.X + by.X, if math.abs(by.Y) >= Theme.Size.DragStart * 2 then pull.size.Y + by.Y else nil, pull.start)
			elseif pull.moved then
				entry.move(clamp(pull.start + by), true)
			end
		end
		local move = if holding or pull then nil else pushed(Enum.KeyCode.Thumbstick1, seconds)
		if move then
			local new = clamp((spot or entry.where()) + move)
			spot = new
			entry.move(new, true)
		elseif spot then
			spot = nil
			overlays.HideGuides()
		end

		local grow = if holding or pull then nil else pushed(Enum.KeyCode.Thumbstick2, seconds)
		if grow then
			local taller = math.abs(grow.Y) > math.abs(grow.X) / 2 -- else its height goes on fitting the text
			local new = (size or entry.frame.AbsoluteSize) + Vector2.new(if math.abs(grow.X) > math.abs(grow.Y) / 2 then grow.X else 0, if taller then grow.Y else 0)
			local width, height = Config.OverlayNumbers.Width, Config.OverlayNumbers.Height
			new = Vector2.new(math.clamp(new.X, width.Min, width.Max), math.clamp(new.Y, height.Min, height.Max))
			size = new
			entry.resize(new.X, if taller then new.Y else nil, entry.where())
		else
			size = nil
		end

		if way and os.clock() >= nextAt then
			nextAt = os.clock() + Theme.PadRepeat
			entry.move(clamp(entry.where() + WAYS[way] * 4), false)
		end

		local from, length = entry.frame.AbsolutePosition - context.gui.AbsolutePosition, entry.frame.AbsoluteSize
		bar.Ring.Position, bar.Ring.Size = UDim2.fromOffset(from.X, from.Y), UDim2.fromOffset(length.X, length.Y)
		-- At the other end of the screen, so that it never lies over the overlay
		local above = from.Y + length.Y / 2 > context.gui.AbsoluteSize.Y / 2
		bar.Bar.AnchorPoint = Vector2.new(0.5, if above then 0 else 1)
		bar.Bar.Position = UDim2.new(0.5, 0, if above then 0 else 1, if above then Theme.Size.ToastMargin else -Theme.Size.ToastMargin)
	end

	local function stop()
		local bar = ui
		if not bar then
			return
		end
		ui = nil
		if connection then
			connection:Disconnect()
			connection = nil
		end
		overlays.HideGuides()
		overlays.Peek(nil)
		holding, pulled = false, nil
		context.board().Arrange(false)
		context.setAside(false)
		pad.SetModal(nil) -- before the bar goes: the panel's highlight is in it
		bar.Bar:Destroy()
		bar.Ring:Destroy()
		if not context.gamepad then
			pad.Stop()
		end
	end

	-- In VR, the laser can start it, and do it on boards of their own
	local function ready(): boolean
		return #overlays.Entries > 0 and (pad.Active() or (VR.On() and (context.gamepad or context.board().Floats())))
	end

	return {
		Active = function()
			return ui ~= nil
		end,
		Ready = ready,
		Start = function()
			if ui or not ready() then
				return
			end
			pad.Start()
			local bar = Builder.Arrange()
			ui = bar
			drawHints = context.icons.Row(bar.Hints, Theme.Size.HintPicture)
			bar.Scale.Scale = context.look.Scale / 100
			context.skin(bar.Bar)
			context.skin(bar.Ring)
			bar.Bar.Parent = context.gui
			table.clear(sticks)
			context.setAside(true)
			context.board().Arrange(true)
			pad.SetModal(bar.Bar) -- nothing in it can be reached, so the panel's highlight waits
			local first = math.max(at, 1)
			for index, entry in if at == 0 then overlays.Entries else {} do
				if entry.visible() then
					first = index
					break
				end
			end
			pick(first)
			step(0)
			connection = RunService.RenderStepped:Connect(step)
		end,
		Stop = stop,
		Press = function(on)
			local bar = ui
			if pulled then
				if not on then
					pulled = nil
					overlays.HideGuides()
				end
				return
			elseif not on or not bar or holding then
				return
			end
			local onPanel = context.board().Aim()
			if onPanel and Builder.Covers(bar.Bar, onPanel) then
				context.playSound("Click")
				stop()
				return
			end
			local index, from, nearest = nil :: number?, Vector3.zero, math.huge
			for other, entry in overlays.Entries do
				local point, far = context.board().Aim(entry.way())
				if point and far < nearest and entry.visible() and Builder.Covers(entry.frame, point) then
					index, from, nearest = other, point, far
				end
			end
			if index then
				if index ~= at then
					context.playSound("Hover")
					pick(index)
				end
				local entry = picked()
				local start, length = entry.where(), entry.frame.AbsoluteSize
				local left = start + length - Vector2.new(from.X, from.Y)
				pulled = { from = from, start = start, size = length, corner = math.max(left.X, left.Y) <= Theme.Size.Corner * 2, moved = false }
			end
		end,
		Input = function(key, held, position)
			if key == Enum.KeyCode.Thumbstick1 or key == Enum.KeyCode.Thumbstick2 then
				sticks[key] = Vector2.new(position.X, -position.Y)
				return
			elseif holding or (held and key.Name == context.board().Grip(picked().way())) then
				if held and key == Enum.KeyCode.ButtonY then
					context.playSound("Click")
					context.board().Reset(picked().way())
				elseif key.Name == "ButtonL1" or key.Name == "ButtonR1" then
					holding, pulled = held, nil
					context.board().Grab(picked().way(), held)
				end
				draw()
				return
			elseif not held then
				if way == key then
					way = nil
				end
				return
			end
			local overlay = picked().overlay
			if WAYS[key] then
				way, nextAt = key, os.clock() + Theme.PadDelay
				picked().move(clamp(picked().where() + WAYS[key]), false)
			elseif key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1 then
				context.playSound("Hover")
				pick((at - 1 + (if key == Enum.KeyCode.ButtonL1 then -1 else 1)) % #overlays.Entries + 1)
			elseif key == Enum.KeyCode.ButtonA or key == Enum.KeyCode.ButtonX then
				local what = if key == Enum.KeyCode.ButtonA then "pin" else "show"
				local on = not overlay.get(what)
				context.playSound(if on then "On" else "Off")
				overlay.set(what, on)
				draw()
			elseif key == Enum.KeyCode.ButtonY then
				context.playSound("Click")
				picked().reset()
			elseif key == Enum.KeyCode.ButtonB then
				context.playSound("Click")
				stop()
			end
		end,
	}
end

return Arrange
end)()

local Messages = (function()
-- What the panel tells and asks the user: toasts in the corner, and questions over the whole screen.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")


local Theme = Config.Theme

local Messages = {}

type Context = {
	gui: Frame,
	toasts: Frame,
	pad: Gamepad.Gamepad,
	look: { Scale: number, ReduceMotion: boolean },
	skin: (root: Instance) -> (),
	hoverBox: (box: TextButton) -> (lit: boolean) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	destroyed: () -> boolean,
	asks: () -> (), -- a question is about to show
	changed: () -> (), -- Staying may say something else now
	log: (message: string, level: string?) -> (),
	playSound: (effect: string, always: boolean?) -> (),
}
type Messages = {
	Toast: (message: string, level: string?, seconds: number?) -> (),
	Show: (message: string, level: string?, seconds: number?) -> (), -- the same without a sound
	Confirm: (question: string) -> boolean, -- yields
	Asking: () -> boolean,
	Cancel: () -> boolean, -- answers no; false if there was no question
	Staying: () -> boolean, -- there are toasts that don't go away by themselves
	Clear: () -> boolean, -- removes those; false if there were none
}

function Messages.New(context: Context): Messages
	local answer: ((value: boolean) -> ())? = nil -- of the question on screen
	local count = 0

	local function cancel(): boolean
		local asked = answer
		if asked then
			asked(false)
		end
		return asked ~= nil
	end

	local function staying(): { Instance }
		local list = {}
		for _, child in context.toasts:GetChildren() do
			if child:IsA("TextButton") and not (child:FindFirstChild("Bar") :: Frame).Visible then -- no timer
				table.insert(list, child)
			end
		end
		return list
	end

	local function show(message: string, level: string?, seconds: number?)
		if level == "Warn" or level == "Error" then
			context.log(message, level)
		end
		local ui = Builder.Toast(message, Theme.Levels[level or "Info"] or Theme.Levels.Info)
		context.skin(ui.Button)
		local shown = context.toasts:GetChildren()
		if #shown > Theme.ToastMax then -- the list layout is a child too
			for _, child in shown do
				if child:IsA("TextButton") then
					child:Destroy() -- the oldest
					break
				end
			end
		end
		count += 1
		ui.Button.LayoutOrder = count
		ui.Button.Parent = context.toasts
		ui.Button.Activated:Connect(function()
			ui.Button:Destroy()
			context.changed()
		end)
		local time = seconds or Theme.ToastTime
		ui.Bar.Visible = time > 0
		context.changed()
		if time > 0 then
			-- The bar's shrinking is the timer, so it runs with reduced motion too, unseen. Hovering pauses it.
			local still = context.look.ReduceMotion or GuiService.ReducedMotionEnabled
			ui.Bar.BackgroundTransparency = if still then 1 else 0
			local timer = TweenService:Create(
				ui.Bar,
				TweenInfo.new(time, Enum.EasingStyle.Linear),
				{ Size = UDim2.new(0, 0, 0, Theme.Size.TabMark) }
			)
			timer.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					ui.Button:Destroy()
				end
			end)
			timer:Play()
			context.onHover(ui.Button, function(hot)
				if hot then
					timer:Pause()
				else
					timer:Play()
				end
			end)
		end
	end

	return {
		Staying = function()
			return #staying() > 0
		end,
		Clear = function()
			local list = staying()
			for _, toast in list do
				toast:Destroy()
			end
			context.changed()
			return #list > 0
		end,
		Asking = function()
			return answer ~= nil
		end,
		Cancel = cancel,

		-- B, Escape and a click outside answer no, and so does a second question
		Confirm = function(question)
			cancel()
			if context.destroyed() then
				return false
			end
			context.asks()
			local ui = Builder.Dialog(question)
			ui.Scale.Scale = context.look.Scale / 100
			context.skin(ui.Root)
			ui.Root.Parent = context.gui
			local asker = coroutine.running()
			local function finish(value: boolean)
				context.playSound(if value then "Ok" else "Cancel")
				answer = nil
				context.pad.SetModal(nil)
				ui.Root:Destroy()
				task.spawn(asker, value)
			end
			answer = finish
			local function no()
				finish(false)
			end
			local function yes()
				finish(true)
			end
			ui.Root.Activated:Connect(no)
			ui.Cancel.Activated:Connect(no)
			ui.Ok.Activated:Connect(yes)
			context.pad.Add({ object = ui.Cancel, press = no }) -- first, so a gamepad starts on it: a double press must not confirm
			context.pad.Add({ object = ui.Ok, press = yes })
			context.hoverBox(ui.Cancel)
			context.hoverBox(ui.Ok)
			context.pad.SetModal(ui.Root)
			context.playSound("Message")
			return coroutine.yield()
		end,

		Show = show,
		Toast = function(message, level, seconds)
			context.playSound(if level == "Warn" or level == "Error" then "Error" else "Message")
			show(message, level, seconds)
		end,
	}
end

return Messages
end)()

local Logs = (function()
-- The log: the last lines written, in memory only, and the viewers that show them.

local Theme = Config.Theme

local Logs = {}

type Context = {
	about: string, -- the versions, copied with the log
	pad: Gamepad.Gamepad,
	onPress: (button: TextButton, run: () -> (), adjust: ((by: number) -> ())?, after: GuiObject?, outside: boolean?) -> (),
	hoverBox: (box: TextButton | TextBox) -> (lit: boolean) -> (),
	toast: (message: string, level: string?, seconds: number?) -> (),
}
type Logs = {
	About: string,
	Write: (message: string, level: string?) -> (),
	Clear: () -> (),
	View: (ui: Builder.Log) -> (), -- makes a viewer work; its row must be in the panel already
}
type Entry = { time: string, level: string, message: string }

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

local function plain(entry: Entry): string
	return `[{entry.time}] {string.upper(entry.level)} {entry.message}`
end

function Logs.New(context: Context): Logs
	local entries: { Entry } = {}
	local views: { { add: (entry: Entry) -> (), clear: () -> () } } = {}

	local function clear()
		table.clear(entries)
		for _, view in views do
			view.clear()
		end
	end

	return {
		About = context.about,
		Write = function(message, level)
			local entry = {
				time = os.date("%H:%M:%S") :: string,
				level = if level and Theme.Levels[level] then level else "Info",
				message = message,
			}
			table.insert(entries, entry)
			if #entries > Theme.LogMax then
				table.remove(entries, 1)
			end
			for _, view in views do
				view.add(entry)
			end
		end,
		Clear = clear,

		View = function(ui)
			local list = ui.List
			local lines: { { label: TextLabel, text: string } } = {}
			local filter = ""
			local stick = true -- at the end: keep following new lines

			local function add(entry: Entry)
				stick = list.CanvasPosition.Y >= list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y - Theme.Size.Control
				local message = string.gsub(entry.message, "[&<>\"']", ESCAPES)
				local levelColor = Theme.Levels[entry.level]:ToHex()
				local label = Builder.LogLine(
					`<font color="{Theme.Log.Time}">{entry.time}</font> <font color="#{levelColor}"><b>{string.upper(entry.level)}</b></font> {message}`
				)
				local text = string.lower(plain(entry))
				label.Visible = string.find(text, filter, 1, true) ~= nil
				label.LayoutOrder = if #lines > 0 then lines[#lines].label.LayoutOrder + 1 else 1
				label.Parent = list
				table.insert(lines, { label = label, text = text })
				if #lines > Theme.LogMax then
					local oldest = table.remove(lines, 1) :: { label: TextLabel, text: string }
					oldest.label:Destroy()
				end
			end

			list:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
				if stick then
					list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y)
				end
			end)
			ui.Filter:GetPropertyChangedSignal("Text"):Connect(function()
				filter = string.lower(ui.Filter.Text)
				stick = true
				for _, line in lines do
					line.label.Visible = string.find(line.text, filter, 1, true) ~= nil
				end
			end)
			context.pad.Add({
				object = ui.Filter,
				press = function()
					ui.Filter:CaptureFocus()
				end,
			})
			context.onPress(ui.Copy, function() -- first, so that a quick press on a gamepad doesn't clear the log
				if not setclipboard then
					context.toast("This executor has no setclipboard", "Error")
					return
				end
				local all = { context.about }
				for _, entry in entries do
					table.insert(all, plain(entry))
				end
				setclipboard(table.concat(all, "\n"))
				context.toast("Copied to clipboard", "Success")
			end)
			context.onPress(ui.Clear, clear)
			context.pad.Add({ object = list, scroll = list })
			for _, box in { ui.Filter, ui.Copy, ui.Clear } :: { any } do
				context.hoverBox(box)
			end

			table.insert(views, {
				add = add,
				clear = function()
					for _, line in lines do
						line.label:Destroy()
					end
					table.clear(lines)
					stick = true
				end,
			})
			for _, entry in entries do
				add(entry)
			end
		end,
	}
end

return Logs
end)()

local Profiles = (function()
-- Several sets of the script's own settings. The panel's theme, size and layout are not part of them.

local Profiles = {}

type Record = { get: () -> any, set: (value: any) -> boolean, default: any }
type Context = {
	title: string,
	saved: Config.Saved,
	records: { [string]: Record }, -- the controls with a Flag
	isPanels: (flag: string) -> boolean,
	together: (change: () -> ()) -> (),
	changed: () -> (),
}
type Profiles = {
	Current: () -> string,
	List: () -> { string }, -- Default first
	Switch: (name: string) -> (),
	Create: (name: string) -> (), -- a copy of the current one, and switches to it
	Rename: (name: string) -> (), -- the current one
	Delete: (name: string) -> (),
	Export: () -> any, -- the current one
	Import: (data: any) -> (), -- adds it as a new one, and switches to it
	ExportPath: string,
	Changed: (() -> ())?, -- the tab follows
}

local function trim(text: string): string
	return string.match(text, "^%s*(.-)%s*$") :: string
end

function Profiles.New(context: Context): Profiles
	local saved, records, isPanels = context.saved, context.records, context.isPanels
	local profiles: Profiles

	local function changed()
		context.changed()
		if profiles.Changed then
			profiles.Changed()
		end
	end
	local function newName(raw: string): string
		local name = trim(raw)
		assert(name ~= "", "Type a name for the profile first")
		assert(not saved.profiles[name], `There is already a profile called "{name}"`)
		return name
	end
	local function existing(name: string): { [string]: any }
		return assert(saved.profiles[name], `There is no profile called "{name}"`)
	end

	profiles = {
		ExportPath = Config.ExportPath(context.title),
		Changed = nil :: (() -> ())?,
		Current = function()
			return saved.profile
		end,
		List = function()
			local names: { string } = {}
			for name in saved.profiles do
				if name ~= Config.DefaultProfile then
					table.insert(names, name)
				end
			end
			table.sort(names)
			table.insert(names, 1, Config.DefaultProfile)
			return names
		end,
		Switch = function(name)
			if name == saved.profile then
				return
			end
			local values = existing(name)
			saved.profile = name
			context.together(function()
				for flag, record in records do
					if not isPanels(flag) then
						local value = values[flag]
						if value == nil or not record.set(value) then
							record.set(record.default)
							values[flag] = value -- it may fit later, when a dropdown gets its options
						end
					end
				end
			end)
			changed()
		end,
		Create = function(raw)
			local name = newName(raw)
			saved.profiles[name] = Config.Copy(saved.profiles[saved.profile])
			saved.profile = name
			changed()
		end,
		Rename = function(raw)
			assert(saved.profile ~= Config.DefaultProfile, "The default profile can't be renamed")
			local name = newName(raw)
			saved.profiles[name] = saved.profiles[saved.profile]
			saved.profiles[saved.profile] = nil
			saved.profile = name
			changed()
		end,
		Delete = function(name)
			assert(name ~= Config.DefaultProfile, "The default profile can't be deleted")
			existing(name)
			if name == saved.profile then
				profiles.Switch(Config.DefaultProfile)
			end
			saved.profiles[name] = nil
			changed()
		end,
		Export = function()
			local values = {}
			for flag, record in records do
				if not isPanels(flag) then
					values[flag] = Config.Encode(record.get())
				end
			end
			return { name = saved.profile, values = values }
		end,
		Import = function(data)
			local raw = if type(data) == "table" then data.values else nil
			assert(type(raw) == "table", "This is not an exported config")
			local values, known = {}, false
			for flag, value in raw do
				if type(flag) == "string" and not isPanels(flag) then
					values[flag] = value
					known = known or records[flag] ~= nil
				end
			end
			assert(known, "This config is for another script")
			local wanted = trim(Config.CleanText(data.name, 40) or "")
			if wanted == "" then
				wanted = "Imported"
			end
			local name, count = wanted, 1
			while saved.profiles[name] do
				count += 1
				name = `{wanted} {count}`
			end
			saved.profiles[name] = values
			profiles.Switch(name)
		end,
	}
	return profiles
end

return Profiles
end)()

local AutoLoad = (function()
-- Runs the script again after a teleport to another place or server. The executor keeps the code until then.
local Players = game:GetService("Players")

local AutoLoad = {}

-- nil if this executor can't
AutoLoad.Queue = (queue_on_teleport or queueonteleport) :: ((code: string) -> ())?

-- source: a link to the script, or code that runs it
local function codeFor(source: string): string
	local run = if string.find(source, "^https?://%S+$") then `loadstring(game:HttpGet("{source}"))()` else source
	return `if not game:IsLoaded() then game.Loaded:Wait() end\n{run}`
end

-- leaving: runs for every teleport, also without a source
function AutoLoad.Watch(source: string?, isOn: () -> boolean, leaving: () -> ()): RBXScriptConnection?
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local queued = false
	return player.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then
			return
		end
		leaving()
		-- Only now, and once: this fires several times, and what is queued can't be taken back
		if source and AutoLoad.Queue and not queued and isOn() then
			queued = true
			AutoLoad.Queue(codeFor(source))
		end
	end)
end

return AutoLoad
end)()

local BuiltinTabs = (function()
-- The Layout, Overlays, Profiles, Sounds and Settings tabs. They use the same controls a script does; the controller applies what they change.
local HttpService = game:GetService("HttpService")


local BuiltinTabs = {}

type Layout = {
	Mode: string, -- "Drawer" | "Floating"
	Edge: string, -- "Right" | "Left" | "Top" | "Bottom"
	Tabs: string, -- the same four
	TabNames: boolean,
	Pages: boolean, -- one tab at a time; false: every section in one scrolling list
	Width: number,
	Height: number,
	TabSize: string, -- "Fill" | "Fixed"
	TabWidth: number, -- fixed size on a top or bottom bar
	TabHeight: number, -- and on a left or right one
	Follow: boolean, -- side-by-side panes sit under their tabs, as wide as them
	PaneWidth: number, -- with fixed tabs, unless panes follow them
	PaneMin: number,
	Opacity: number, -- percent, of a faded floating window
}
type Look = {
	Theme: string, -- a key of Config.Palettes
	Accent: Color3,
	Scale: number, -- percent
	Radius: number,
	ReduceMotion: boolean,
	ToggleKey: string, -- a key combination, see Config.CleanKey
	PadToggle: string, -- gamepad buttons, see Config.CleanPadKey
	PadFocus: string, -- "Fill" | "Outline"
	PadTabs: boolean,
	BlockSticks: string, -- one of Config.Sticks
	IgnoreSticks: string,
	GripMoves: boolean,
	RunAgain: boolean, -- after a teleport, see AutoLoad
	-- Each style is one of Shades.Styles. From and To are the ends of a gradient; the accent's starts at Accent.
	AccentStyle: string,
	AccentTo: Color3,
	TextStyle: string,
	TextLetters: boolean, -- color each letter
	TextFrom: Color3,
	TextTo: Color3,
	TextOutlineStyle: string,
	TextOutlineFrom: Color3, -- also the solid color
	TextOutlineTo: Color3,
	TextOutlineSize: number, -- pixels, 0 for none
	TextOutlineOpacity: number, -- percent
	OutlineStyle: string,
	OutlineFrom: Color3,
	OutlineTo: Color3,
	OutlineOpacity: number, -- percent
	BackgroundStyle: string,
	BackgroundFrom: Color3,
	BackgroundTo: Color3,
	CardStyle: string,
	CardFrom: Color3,
	CardTo: Color3,
	GradientAngle: number, -- degrees
	RainbowSpeed: number, -- percent, also of moving gradients
	RainbowColors: string, -- one of Shades.Rainbows
	BackgroundImage: string, -- "" for none, see Images.Clean
	BackgroundImageOpacity: number, -- percent
	BackgroundImageFit: string, -- one of Images.Fits
	CardOpacity: number, -- percent, only over an image
	ShowOverlays: boolean,
	OverlaysKey: string,
	Keyboard: boolean,
	ChatKey: string,
	SnapOverlays: boolean,
	FloatInVR: boolean,
	Dashboard: boolean,
	DashboardDark: number,
	DashboardCurve: number,
	VROverlays: string,
	LookToShow: boolean,
	LookAngle: number,
	LookDelay: number,
	HandSize: number,
	ArmSize: number,
	TabIcons: string, -- "Emoji", or an icon theme
	ButtonIcons: string, -- "Auto" | "Text", or one
	KeyIcons: string, -- "Text", or one
}
type Actions = {
	Apply: () -> (),
	Reset: () -> (),
	SaveTheme: (keys: { string }) -> { [string]: any },
	LoadTheme: (keys: { string }, values: { [string]: any }) -> (),
	ReloadImage: () -> (), -- its file may be there now, or be another one
	ReloadIcons: () -> (),
	Chat: () -> (), -- the keyboard on the screen, to write in the chat
}

local SIDES = { "Right", "Left", "Top", "Bottom" }

-- options for a control that edits target[key]
local function field(target: any, defaults: any, key: string, apply: () -> (), options: { [string]: any }): any
	options.Default = defaults[key]
	options.Flag = `ui{key}`
	options.Callback = function(value: any)
		if target[key] ~= value then -- else whoever set it has applied it
			target[key] = value
			apply()
		end
	end
	return options
end

-- columns: whether sections are side by side right now
function BuiltinTabs.Layout(tab: any, layout: Layout, defaults: Layout, apply: () -> (), columns: () -> boolean)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(layout, defaults, key, apply, options))
	end
	-- Applied when let go, because these move or resize the slider itself
	local function addSize(key: string, name: string, min: number, max: number, increment: number, disabled: () -> boolean, presets: { number }?, info: string?)
		add("AddSlider", key, {
			Name = name, Min = min, Max = max, Increment = increment, Suffix = "px", Live = false, Disabled = disabled,
			Presets = presets, Info = info,
		})
	end
	local function floating(): boolean
		return layout.Mode == "Floating"
	end
	local function sideBar(): boolean
		return layout.Tabs == "Left" or layout.Tabs == "Right"
	end
	local function sideEdge(): boolean
		return layout.Edge == "Left" or layout.Edge == "Right"
	end
	add("AddDropdown", "Mode", { Name = "Panel", Options = { { "Floating", "Floating window" }, { "Drawer", "Slide-in drawer" } } })
	add("AddDropdown", "Edge", { Name = "Drawer slides in from", Options = SIDES, Disabled = floating })
	add("AddDropdown", "Tabs", { Name = "Tab bar", Options = SIDES })
	add("AddDropdown", "TabSize", {
		Name = "Tab size", Options = { { "Fill", "Fill the bar" }, "Fixed" },
		Info = "Fill: tabs share the tab bar's width (or height on the side). Fixed: same size each. Tabs that don't fit scroll.",
	})
	addSize("TabWidth", "Fixed tab width (top / bottom bar)", 32, 480, 8, function()
		return layout.TabSize ~= "Fixed" or sideBar()
	end, { 48, 160, 320 })
	addSize("TabHeight", "Fixed tab height (left / right bar)", 24, 240, 2, function()
		return layout.TabSize ~= "Fixed" or not sideBar()
	end, { 38, 60, 100 })
	add("AddToggle", "TabNames", {
		Name = "Show tab names when they fit", Info = "Tabs wide enough for it show their section's name next to the icon",
	})
	add("AddToggle", "Pages", {
		Name = "One page per tab", Disabled = columns,
		Info = "Off: all sections in one scrolling list, and tabs scroll to them. Side-by-side panes always show every page.",
	})
	tab:AddLabel("A top or bottom drawer, and fullscreen, show every section side by side. So does a wide window or drawer, with || at the top:")
	add("AddToggle", "Follow", {
		Name = "Panes follow the tab size (top / bottom bar)",
		Info = "Each pane is as wide as its tab and sits right under it. Needs the tab bar on top or bottom.",
		Disabled = function()
			return not columns() or sideBar()
		end,
	})
	addSize("PaneWidth", "Pane size (fixed tabs)", 120, 1200, 20, function()
		return not columns() or layout.TabSize ~= "Fixed" or (layout.Follow and not sideBar())
	end, { 320, 480, 640 }, "Width of each side-by-side pane while tabs are fixed and panes don't follow them")
	addSize("PaneMin", "Minimum pane size", 120, 1200, 20, function()
		return not columns()
	end, { 200, 280, 400 }, "Side-by-side panes are never narrower than this. Ones that don't fit scroll sideways (Ctrl + wheel, or the scrollbar).")
	local width, height = Config.Limits.Width, Config.Limits.Height
	addSize("Width", "Width", width.Min, width.Max, 1, function()
		return not floating() and not sideEdge()
	end)
	addSize("Height", "Height", height.Min, height.Max, 1, function()
		return not floating() and sideEdge()
	end)
	add("AddSlider", "Opacity", {
		Name = "Faded opacity (◊)", Min = 10, Max = 100, Increment = 5, Suffix = "%",
		Disabled = function()
			return not floating()
		end,
	})
	tab:AddLabel("Drag the drawer's inner edge, or a floating window's corner, to resize it. Double-click there for the default size. A floating window moves by its header: – minimizes it, ◊ fades it while the mouse is elsewhere.")
end

function BuiltinTabs.Profiles(tab: any, profiles: Profiles.Profiles, toast: (message: string, level: string?, seconds: number?) -> ())
	local picker = tab:AddDropdown({
		Name = "Profile", Options = profiles.List(), Default = profiles.Current(), Callback = profiles.Switch,
	})
	profiles.Changed = function()
		picker:SetOptions(profiles.List(), profiles.Current())
	end
	local function isDefault(): boolean
		return profiles.Current() == Config.DefaultProfile
	end
	local name = tab:AddTextbox({ Name = "Name", Placeholder = "For a new profile, or to rename this one", MaxLength = 40 })
	local row = tab:AddRow()
	row:AddButton({
		Name = "New",
		Info = "Starts as a copy of the current profile",
		Callback = function()
			profiles.Create(name:Get())
			name:Set("")
			toast(`Now using "{profiles.Current()}"`, "Success")
		end,
	})
	row:AddButton({
		Name = "Rename",
		Disabled = isDefault,
		Callback = function()
			profiles.Rename(name:Get())
			name:Set("")
		end,
	})
	row:AddButton({
		Name = "Delete",
		Confirm = "Delete the current profile and its settings?",
		Disabled = isDefault,
		Callback = function()
			profiles.Delete(profiles.Current())
		end,
	})

	tab:AddButton({
		Name = "Copy config to clipboard",
		Info = "The current profile, to keep or to share",
		Callback = function()
			assert(setclipboard, "this executor has no setclipboard")
			setclipboard(HttpService:JSONEncode(profiles.Export()))
			toast("Copied to clipboard", "Success")
		end,
	})
	if writefile then
		tab:AddButton({
			Name = "Export config (.json)",
			Info = `Writes the current profile to {profiles.ExportPath} in the executor's workspace folder, over the last export`,
			Callback = function()
				Config.WriteJson(profiles.ExportPath, profiles.Export())
				toast(`Saved to {profiles.ExportPath}`, "Success")
			end,
		})
	end
	local function import(data: any)
		profiles.Import(data)
		toast(`Imported as "{profiles.Current()}"`, "Success")
	end
	local pasted = tab:AddTextbox({ Name = "Import config", Placeholder = "Paste a copied config here" })
	tab:AddButton({
		Name = "Import pasted config",
		Info = "Adds it as a new profile and switches to it",
		Callback = function()
			import(HttpService:JSONDecode(pasted:Get()))
			pasted:Set("")
		end,
	})
	if readfile then
		tab:AddButton({
			Name = "Import config (.json)",
			Info = `Adds {profiles.ExportPath} as a new profile and switches to it`,
			Callback = function()
				local data = Config.ReadJson(profiles.ExportPath)
				assert(data, `there is no {profiles.ExportPath}`)
				import(data)
			end,
		})
	end
	tab:AddLabel("Changes are saved to the current profile as you make them. The panel's own theme, size, sounds and layout are the same in every profile.")
end

-- Write code and run it. refresh: shows the output
-- What is in the panel for the app with Roblox's main menu, while that isn't in a window beside it
function BuiltinTabs.Roblox(tab: any, open: (tab: string) -> ())
	tab:AddLabel("Roblox's main menu, in a window of its own: look for other games and join them, see what your friends play, and change your avatar.")
	for _, name in Console.Tabs do
		tab:AddButton({
			Name = if name == "Home" then "Open the main menu" elseif name == "Avatar" then "Avatar editor" else name,
			Callback = function()
				open(if name == "Avatar" then "Editor" else name)
			end,
		})
	end
end

function BuiltinTabs.Executor(tab: any, refresh: () -> (), toast: (message: string, level: string?, seconds: number?) -> ())
	local lines: { string } = {}
	local waiting = false
	local function show()
		if not waiting then -- a script may print in every frame
			waiting = true
			task.delay(0.1, function()
				waiting = false
				refresh()
			end)
		end
	end
	local function say(text: string)
		table.insert(lines, text)
		if #lines > 100 then
			table.remove(lines, 1)
		end
		show()
	end
	local function printer(run: (...any) -> (), mark: string): (...any) -> ()
		return function(...)
			run(...)
			local parts = table.pack(...)
			for index = 1, parts.n do
				parts[index] = tostring(parts[index])
			end
			say(mark .. table.concat(parts, " ", 1, parts.n))
		end
	end
	local ownPrint, ownWarn = printer(print, ""), printer(warn, "⚠ ")
	local function run(code: string)
		assert(loadstring, "this executor has no loadstring")
		if not string.find(code, "%S") then
			error("There is no code to run", 0)
		end
		-- On its first line, so that the numbers of the lines stay right
		local ready, problem = loadstring(`local print, warn = ...; {code}`, "=script")
		if not ready then
			say(`❌ {problem}`)
			error(problem, 0)
		end
		-- Not in the button's thread: many scripts never end
		local started, failed = false, nil :: string?
		task.spawn(function()
			local ok, err = pcall(ready :: any, ownPrint, ownWarn)
			if not ok then
				failed = tostring(err)
				say(`❌ {failed}`)
				if started then -- too late for the button
					toast(failed :: string, "Error")
				end
			end
		end)
		started = true
		if failed then
			error(failed, 0)
		end
	end

	local code = tab:AddTextbox({ Name = "Code", Placeholder = 'print("Hello")', Rows = 8, Code = true })
	local row = tab:AddRow()
	row:AddButton({
		Name = "Run",
		Callback = function()
			run(code:Get())
		end,
	})
	row:AddButton({
		Name = "Clear",
		Callback = function()
			code:Set("")
		end,
	})
	tab:AddBox({
		Name = "Output",
		End = true,
		Text = function()
			return if #lines == 0 then "What the code prints shows here" else table.concat(lines, "\n")
		end,
	})
	tab:AddButton({
		Name = "Clear output",
		Callback = function()
			table.clear(lines)
			refresh()
		end,
	})

	if not (listfiles and writefile and readfile and isfile and isfolder and makefolder) then
		return
	end
	local folder = Config.ScriptFolder
	local files: { string } = {}
	local function look()
		table.clear(files)
		for _, name in Config.NamesIn(folder) do
			local ending = string.match(string.lower(name), "%.(%w+)$")
			if ending == "lua" or ending == "luau" or ending == "txt" then
				table.insert(files, name)
			end
		end
		table.sort(files)
	end
	look()
	local pick = tab:AddDropdown({
		Name = "Saved scripts",
		Info = `The files in {folder}, in the executor's workspace folder`,
		Options = files,
		Placeholder = "Pick one",
	})
	local function read(): string
		return readfile(`{folder}/{pick:Get()}`)
	end
	local picked = tab:AddRow({
		Hidden = function()
			return pick:Get() == ""
		end,
	})
	picked:AddButton({
		Name = "Run it",
		Callback = function()
			run(read())
		end,
	})
	picked:AddButton({
		Name = "Edit it",
		Info = "Puts it in the code box, over what is there",
		Callback = function()
			code:Set(read())
		end,
	})
	if delfile then
		picked:AddButton({
			Name = "Delete it",
			Confirm = "Delete this script's file?",
			Callback = function()
				delfile(`{folder}/{pick:Get()}`)
				look()
				pick:SetOptions(files, "")
			end,
		})
	end
	local typed = tab:AddTextbox({ Name = "Save the code as", Placeholder = "A name for it", MaxLength = 60 })
	local save = tab:AddRow()
	save:AddButton({
		Name = "Save",
		Info = "A script that already has this name is replaced",
		Callback = function()
			local name = Config.FileName(string.match(typed:Get(), "^%s*(.-)%s*$") :: string)
			if name == "" then
				error("Type a name for the script first", 0)
			end
			local file = if string.find(string.lower(name), "%.luau?$") then name else `{name}.lua`
			Config.MakeFolder(folder)
			writefile(`{folder}/{file}`, code:Get())
			look()
			pick:SetOptions(files, file)
			typed:Set("")
			toast(`Saved {file}`, "Success")
		end,
	})
	save:AddButton({
		Name = "Look for new files",
		Callback = function()
			local before = pick:Get()
			look()
			pick:SetOptions(files, if table.find(files, before) then before else "")
		end,
	})
end

local function outlineSize(value: number): string
	return if value == 0 then "Off" else `{value}px`
end

-- A group to save something under a name, and use it again. Every script shares them. what: "look" or "theme"; key: in Config.Storage
-- default: the name of one that is always there, unless the user saves their own with that name
local function savedGroup(
	tab: any,
	what: string,
	key: string,
	default: string?,
	save: () -> { [string]: any },
	load: (values: { [string]: any }) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	if not writefile then
		return
	end
	-- Read again each time: other scripts that run save theirs in the same place
	local function readAll(): { [string]: { [string]: any } }
		local all: { [string]: { [string]: any } } = {}
		local raw = Config.Storage.Get(key)
		for name, values in if type(raw) == "table" then raw else {} do
			if type(name) == "string" and type(values) == "table" then
				all[name] = values
			end
		end
		return all
	end
	local function names(all: { [string]: any }): { string }
		local sorted: { string } = {}
		for name in all do
			if name ~= default then
				table.insert(sorted, name)
			end
		end
		table.sort(sorted)
		if default then
			table.insert(sorted, 1, default)
		end
		return sorted
	end
	local saved = tab:AddGroup({ Name = `Saved {what}s`, Info = "They work in every script that has this menu" })
	local read, first = pcall(readAll)
	if not read then -- the script must go on without them
		Config.Report(`couldn't read the saved {what}s: {first}`)
	end
	local stored = if read then first else {}
	local options = names(stored)
	local pick = saved:AddDropdown({
		Name = `Saved {what}`,
		Options = options,
		Placeholder = "Pick one",
		Hidden = function()
			return #options == 0
		end,
	})
	local function show(all: { [string]: any }, name: string)
		stored, options = all, names(all)
		pick:SetOptions(options, name)
	end
	local function nonePicked(): boolean
		return pick:Get() == ""
	end
	local row = saved:AddRow({ Hidden = nonePicked })
	row:AddButton({
		Name = "Use it",
		Callback = function()
			local name = pick:Get()
			load(assert(readAll()[name] or (if name == default then {} else nil), `This {what} was deleted`))
		end,
	})
	row:AddButton({
		Name = "Delete it",
		Confirm = `Delete this saved {what}?`,
		Disabled = function()
			return pick:Get() == default and stored[default] == nil
		end,
		Callback = function()
			local all = readAll()
			all[pick:Get()] = nil
			Config.Storage.Set(key, all)
			show(all, "")
		end,
	})
	local typed = saved:AddTextbox({ Name = `Save the {what} above as`, Placeholder = "A name for it", MaxLength = 40 })
	saved:AddButton({
		Name = "Save",
		Info = `A {what} that already has this name is replaced`,
		Callback = function()
			local name = string.match(typed:Get(), "^%s*(.-)%s*$") :: string
			assert(name ~= "", `Type a name for the {what} first`)
			local all = readAll()
			all[name] = save()
			Config.Storage.Set(key, all)
			show(all, name)
			typed:Set("")
			toast(`Saved "{name}"`, "Success")
		end,
	})
end

-- Returns what adds an overlay to the tab
function BuiltinTabs.Overlays(
	tab: any,
	look: Look,
	defaults: Look,
	overlays: Overlays.Overlays,
	onPad: () -> boolean, -- a gamepad is used
	arrange: Arrange.Arrange, -- moves the overlays with it
	pickedInVR: () -> (), -- look.VROverlays changed
	placeOf: (name: string) -> string, -- one of VR.Ways for one overlay, or "": as look.VROverlays says
	setPlace: (name: string, way: string) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
): (overlay: Overlays.Look) -> ()
	local all = overlays.All
	local target = all -- whose look the controls change
	local function isAll(): boolean
		return target == all
	end
	local follow: { () -> () } = {} -- each control shows what it is for
	local function bind(where: any, method: string, key: string, options: { [string]: any }, of: () -> Overlays.Look)
		options.Default = of().get(key)
		options.Callback = function(value: any)
			of().set(key, value)
		end
		local control = where[method](where, options)
		table.insert(follow, function()
			local value = of().get(key)
			-- As text: a color is kept as that, and setting it to the rounded one would lose the hue of a grey
			if value ~= nil and not Config.Same(Config.Encode(control:Get()), Config.Encode(value)) then
				control:Set(value)
			end
		end)
	end
	local function refresh()
		for _, run in follow do
			run()
		end
	end
	overlays.Changed = refresh

	tab:AddLabel(function()
		return if onPad()
			then "Pinned overlays stay on the screen when you close this menu."
			else "Drag an overlay to move it, or its corner to resize it. Pinned ones stay on the screen when you close this menu."
	end)
	local function off(): boolean
		return not look.ShowOverlays
	end
	tab:AddButton({
		Name = "Arrange with the gamepad",
		Info = "Move, resize, pin and hide the overlays right on the screen",
		Hidden = function()
			return VR.On() or not arrange.Ready()
		end,
		Disabled = off,
		Callback = arrange.Start,
	})
	tab:AddButton({
		Name = "Arrange with the VR controllers",
		Info = "Drag the overlays with the laser, or use the sticks. Hold a grip to move and tilt all that is in the same place.",
		Hidden = function()
			return not VR.On() or not arrange.Ready()
		end,
		Disabled = off,
		Callback = arrange.Start,
	})
	local shows = tab:AddToggle(field(look, defaults, "ShowOverlays", overlays.Layout, {
		Name = "Show overlays",
		Info = "Off: none of them shows, also not the pinned ones. Each one keeps its own settings.",
	}))
	tab:AddKeybind(field(look, defaults, "OverlaysKey", function() end, {
		Name = "Shortcut for that",
		Pressed = function()
			shows:Set(not shows:Get())
		end,
	}))
	local list = tab:AddGroup({ Name = "Show and pin", Open = true })
	local function noBoards(): boolean
		return not VR.On() or not look.FloatInVR
	end
	tab:AddDropdown(field(look, defaults, "VROverlays", pickedInVR, {
		Name = "In VR, show overlays",
		Info = "Where all of them are, and the messages while this menu is closed. Each game remembers its own. One that stays in the game comes to you if it is far away when you open this menu.",
		Options = VR.Ways,
		Hidden = noBoards,
	}))
	local places = tab:AddGroup({
		Name = "In VR, one by one",
		Info = "Put an overlay somewhere else than the others",
		Hidden = noBoards,
	})
	local function uses(fits: (way: string) -> boolean): boolean
		for _, entry in overlays.Entries do
			if fits(entry.way()) then
				return true
			end
		end
		return fits(look.VROverlays)
	end
	for _, size in { { "HandSize", "hand" }, { "ArmSize", "arm" } } do -- only one of them shows
		local key, where = size[1], size[2]
		tab:AddSlider(field(look, defaults, key, function() end, { -- read all the time
			Name = `Size on your {where}`,
			Info = "100% is as large as this menu",
			Min = VR.WornSize.Min,
			Max = VR.WornSize.Max,
			Increment = VR.WornSize.Increment,
			Suffix = "%",
			Hidden = function()
				return noBoards() or not uses(function(way)
					return VR.SizeOf(way) == key
				end)
			end,
		}))
	end
	local function noneWorn(): boolean
		return noBoards() or not uses(function(way)
			return VR.SizeOf(way) ~= nil
		end)
	end
	tab:AddToggle(field(look, defaults, "LookToShow", function() end, { -- read all the time
		Name = "Hide unless facing you",
		Info = "On a hand or arm, overlays and messages only show while you turn them to face you. Off: they always show.",
		Hidden = noneWorn,
	}))
	local function always(): boolean
		return noneWorn() or not look.LookToShow
	end
	tab:AddSlider(field(look, defaults, "LookAngle", function() end, { -- this and the next: read all the time
		Name = "Sensitivity",
		Info = "How far they can be turned away from you and still show. Higher shows them more easily.",
		Min = VR.LookAngle.Min,
		Max = VR.LookAngle.Max,
		Increment = VR.LookAngle.Increment,
		Suffix = "°",
		Hidden = always,
	}))
	tab:AddSlider(field(look, defaults, "LookDelay", function() end, {
		Name = "Delay before they show",
		Info = "How long they have to face you first. 0 shows them right away.",
		Min = VR.LookDelay.Min,
		Max = VR.LookDelay.Max,
		Increment = VR.LookDelay.Increment,
		Suffix = "s",
		Hidden = always,
	}))
	tab:AddToggle(field(look, defaults, "SnapOverlays", function() end, { -- read while one is dragged
		Name = "Snap into place",
		Info = "An overlay you drag jumps to the edges and the middle of the screen, and lines up with the other overlays. A line shows what it is lined up with.",
	}))

	local targets: { any } = { { "", "All overlays" } }
	local byName: { [string]: Overlays.Look } = { [""] = all }
	local picker = tab:AddDropdown({
		Name = "Change the look of",
		Info = "What you change for all of them also counts for the ones you made different before",
		Options = targets,
		Callback = function(name: string)
			target = byName[name]
			refresh()
		end,
	})

	local function add(where: any, method: string, key: string, options: { [string]: any })
		bind(where, method, key, options, function()
			return target
		end)
	end
	local function slider(where: any, key: string, name: string, options: { [string]: any })
		for option, value in Config.OverlayNumbers[key] :: any do
			options[option] = value
		end
		options.Name = name
		add(where, "AddSlider", key, options)
	end
	-- key: of the first color. hidden: there is nothing to color
	local function colors(where: any, style: string, key: string, hidden: () -> boolean)
		add(where, "AddDropdown", style, {
			Name = "Style",
			Info = "The rainbow's colors, the direction and the speed are in Settings, under Gradients and rainbow",
			Options = Shades.Styles,
			Hidden = hidden,
		})
		add(where, "AddColorPicker", key, {
			Name = "Color",
			Hidden = function()
				return hidden() or (target.get(style) ~= "Solid" and not Shades.HasColors(target.get(style)))
			end,
		})
		add(where, "AddColorPicker", `{key}2`, {
			Name = "Second color",
			Hidden = function()
				return hidden() or not Shades.HasColors(target.get(style))
			end,
		})
	end
	local function never(): boolean
		return false
	end
	add(tab, "AddMultiDropdown", "Lines", {
		Name = "What it shows",
		Options = { "FPS", { "Frame", "Frame time" }, { "Slowest", "Slowest frame" }, "Memory", "Ping" },
		Hidden = function()
			return target.get("Lines") == nil
		end,
	})

	local text = tab:AddGroup({ Name = "Text" })
	slider(text, "TextSize", "Size", { Suffix = "px" })
	add(text, "AddDropdown", "Align", { Name = "Alignment", Options = Config.OverlayAligns })
	local switches = text:AddRow()
	add(switches, "AddToggle", "Bold", { Name = "Bold" })
	add(switches, "AddToggle", "Title", { Name = "Show its name" })
	colors(text, "TextStyle", "TextColor", never)
	add(text, "AddToggle", "TextLetters", {
		Name = "Color each letter",
		Info = "Fits the colors to the text instead of the overlay",
		Hidden = function()
			return target.get("TextStyle") == "Solid"
		end,
	})

	local around = tab:AddGroup({ Name = "Text outline" })
	local function noTextOutline(): boolean
		return target.get("TextOutline") == 0
	end
	slider(around, "TextOutline", "Thickness", { Format = outlineSize })
	slider(around, "TextOutlineOpacity", "Opacity", { Suffix = "%", Hidden = noTextOutline })
	colors(around, "TextOutlineStyle", "TextOutlineColor", noTextOutline)

	local background = tab:AddGroup({ Name = "Background" })
	local function noBackground(): boolean
		return target.get("Opacity") == 0
	end
	slider(background, "Opacity", "Opacity", { Suffix = "%" })
	colors(background, "BackgroundStyle", "Background", noBackground)

	local outline = tab:AddGroup({ Name = "Outline" })
	local function noOutline(): boolean
		return not target.get("Border")
	end
	add(outline, "AddToggle", "Border", { Name = "Show" })
	slider(outline, "BorderOpacity", "Opacity", { Suffix = "%", Hidden = noOutline })
	colors(outline, "BorderStyle", "BorderColor", noOutline)

	local size = tab:AddGroup({ Name = "Width and height" })
	slider(size, "Width", "Width", { Suffix = "px" })
	slider(size, "Height", "Height", {
		Info = "At least this tall",
		Format = function(value: number): string
			return if value == 0 then "Fits" else `{value}px`
		end,
	})

	savedGroup(tab, "look", "uiOverlayLooks", nil, function()
		return target.save()
	end, function(values)
		target.load(values)
	end, toast)

	local buttons = tab:AddRow()
	buttons:AddButton({
		Name = "Use for all overlays",
		Hidden = isAll,
		Callback = function()
			all.load(target.save())
		end,
	})
	buttons:AddButton({
		Name = "Reset look",
		Callback = function()
			target.resetLook()
		end,
	})
	buttons:AddButton({
		Name = "Reset position",
		Callback = function()
			target.resetPosition()
		end,
	})

	return function(overlay)
		local function of(): Overlays.Look
			return overlay
		end
		local row = list:AddRow()
		bind(row, "AddToggle", "show", { Name = overlay.name }, of)
		bind(row, "AddToggle", "pin", {
			Name = "Pinned",
			Disabled = function()
				return not overlay.get("show")
			end,
		}, of)
		local choices: { any } = { { "", "Like the others" } }
		table.move(VR.Ways, 1, #VR.Ways, 2, choices)
		local place = places:AddDropdown({
			Name = overlay.name,
			Options = choices,
			Default = placeOf(overlay.name),
			Callback = function(way: string)
				if way ~= placeOf(overlay.name) then
					setPlace(overlay.name, way)
				end
			end,
		})
		table.insert(follow, function() -- after a reset
			if place:Get() ~= placeOf(overlay.name) then
				place:Set(placeOf(overlay.name))
			end
		end)
		byName[overlay.name] = overlay
		table.insert(targets, { overlay.name, overlay.name })
		picker:SetOptions(targets)
	end
end

-- forget: makes a flag not saved any more
function BuiltinTabs.Sounds(
	tab: any,
	settings: Sounds.Settings,
	defaults: Sounds.Settings,
	sounds: Sounds.Sounds,
	forget: (flag: string) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	local folder = Sounds.Folder
	if folder then
		Config.MakeFolder(folder)
	end
	local function isOff(): boolean
		return not settings.Sounds
	end
	tab:AddLabel("Pick a sound for each thing the panel does. It plays when you pick it. 🔊 next to the volume plays it again, and 🔊 in an open list plays one without picking it. On a gamepad, Y or Triangle does. The slider next to a name is the volume of that sound. The volume of everything, and the switch for all of them, are in Settings.")
	local pickers: { [string]: any } = {} -- by effect
	local volumes: { [string]: any } = {}
	-- Changed here first, so that the control's Callback sees nothing new and doesn't play it
	local function setQuietly(control: any, key: string, value: any)
		settings[key] = value
		control:Set(value)
	end
	-- A volume that is the pack's isn't the user's own: it changes with the pack.json
	local function followPack(effect: string, volume: number)
		if volume == sounds.PackVolume(effect) then
			forget(`uiVolume{effect}`)
		end
	end
	local choices = Sounds.Choices(settings.OwnSounds, settings.SoundPack)
	local function optionsFor(effect: string): { any }
		local options = table.clone(choices)
		table.insert(options, 1, { "", `Default - {sounds.DefaultName(effect)}` })
		return options
	end
	local function redraw(): string?
		local new, bad = Sounds.Choices(settings.OwnSounds, settings.SoundPack)
		choices = new
		for effect, picker in pickers do
			picker:SetOptions(optionsFor(effect))
		end
		for _, list in sounds.Lists do
			list(choices)
		end
		return bad
	end
	local function packOptions(): { any }
		local options: { any } = Sounds.Packs()
		table.insert(options, 1, { "", "No pack" })
		return options
	end
	local function loadPack()
		local before: { [string]: number } = {}
		for effect in volumes do
			before[effect] = sounds.PackVolume(effect)
		end
		local problem = sounds.LoadPack()
		for effect, slider in volumes do
			if slider:Get() == before[effect] then -- else the user changed it, and it stays like a picked sound does
				setQuietly(slider, `Volume{effect}`, sounds.PackVolume(effect))
			end
			followPack(effect, slider:Get())
		end
		if problem then
			toast(`Sound pack "{settings.SoundPack}": {problem}`, "Warn")
		end
	end
	local packs: any = nil
	if folder then
		packs = tab:AddDropdown({
			Name = "Sound pack",
			Info = "Changes every sound below that is on Default, and the lists show its files. The ones you picked yourself stay.",
			Options = packOptions(),
			Flag = "uiSoundPack",
			Disabled = isOff,
			Callback = function(value: string)
				if settings.SoundPack ~= value then
					settings.SoundPack = value
					loadPack()
					redraw()
				end
			end,
		})
		tab:AddLabel(`To add a pack, put a folder in {folder} in the executor's workspace folder, with a pack.json that has a file, a Roblox sound ID or a name from the lists below for each thing: \{ "Click": "pop.mp3", "Open": 123456789, "Tab": "Ping" \}. It can have {Sounds.Names}. What it leaves out is silent.`)
	end
	tab:AddToggle(field(settings, defaults, "SoundEven", function() end, { -- read when a sound plays
		Name = "Even volume",
		Info = "Makes sound packs and your own sounds equally loud, by measuring each one. The first time a new sound plays may still be too loud or too quiet.",
		Disabled = isOff,
	}))
	for _, effect in Sounds.Effects do
		local key = `Sound{effect.key}`
		local volumeKey = `Volume{effect.key}`
		local function preview(value: string?)
			sounds.Preview(effect.key, function()
				toast(Sounds.NotLoaded(effect.name), "Warn")
			end, value)
		end
		local picker = tab:AddDropdown({
			Name = effect.name,
			Slider = {
				Name = `{effect.name}: volume`,
				Min = 0,
				Max = Sounds.MaxVolume,
				Increment = 5,
				Suffix = "%",
				Default = 100,
				Live = false,
				Flag = `ui{volumeKey}`,
				Callback = function(value: number)
					followPack(effect.key, value)
					if settings[volumeKey] ~= value then
						settings[volumeKey] = value
						sounds.Play(effect.key, true)
					end
				end,
			},
			Options = optionsFor(effect.key),
			Stays = Sounds.Stays,
			Picked = function()
				sounds.Play(effect.key, true)
			end,
			Preview = preview,
			Flag = `ui{key}`,
			Disabled = isOff,
			Callback = function(value: string)
				if settings[key] ~= value then -- the same: it was restored at the start
					settings[key] = value
					preview(nil)
				end
			end,
		})
		pickers[effect.key], volumes[effect.key] = picker, picker.Slider
		setQuietly(picker.Slider, volumeKey, settings[volumeKey]) -- the pack's
	end
	local function pickNone()
		for effect, picker in pickers do
			setQuietly(picker, `Sound{effect}`, "")
		end
	end
	tab:AddButton({
		Name = "Set them all to Default",
		Info = "The sounds and their volumes. Also makes a sound pack count for all of them.",
		Disabled = isOff,
		Callback = function()
			pickNone()
			for effect, slider in volumes do
				setQuietly(slider, `Volume{effect}`, sounds.PackVolume(effect))
			end
		end,
	})
	if folder then
		tab:AddButton({
			Name = "Save to the pack's pack.json",
			Info = "Writes the sounds and volumes above into the sound pack you picked, over what its pack.json has. Sound files from somewhere else are copied into it.",
			Confirm = "Write these sounds and volumes to the pack.json of the current sound pack?",
			Disabled = function()
				return isOff() or settings.SoundPack == ""
			end,
			Callback = function()
				sounds.SavePack()
				loadPack()
				pickNone() -- the pack has them now
				redraw()
				toast(`Saved to {folder}/{settings.SoundPack}/pack.json`, "Success")
			end,
		})
	end
	local function reload()
		if packs then
			packs:SetOptions(packOptions())
			loadPack() -- it may have changed
		end
		local bad = redraw()
		if bad then
			toast(`There is no sound ID in "{bad}"`, "Warn")
		end
	end
	tab:AddTextbox({
		Name = "Your own sounds",
		Info = "Roblox sound IDs, or links to them, one per line. Put a name and = before it if you like. They are added to every list above.",
		Placeholder = "My click = 123456789",
		Rows = 4,
		Live = false,
		Flag = "uiOwnSounds",
		Callback = function(value: string)
			if settings.OwnSounds ~= value then
				settings.OwnSounds = value
				reload()
			end
		end,
	})
	if folder then
		tab:AddLabel(`Single sound files (.mp3, .ogg, .wav) work too: put them in {folder}, and pick them in any list above.`)
		tab:AddButton({ Name = "Look for new packs and files", Callback = reload })
	end
end

function BuiltinTabs.Settings(
	tab: any,
	look: Look,
	defaults: Look,
	actions: Actions,
	gamepad: boolean,
	autoLoad: boolean,
	sounds: Sounds.Settings,
	defaultSounds: Sounds.Settings,
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(look, defaults, key, actions.Apply, options))
	end
	tab:AddLabel("These are the settings for VR. Without the headset, the menu has its own.", {
		Hidden = function()
			return not VR.On()
		end,
	})
	local themed: { string } = {} -- what a saved theme holds
	local function addTo(where: any, method: string, key: string, options: { [string]: any }): any
		table.insert(themed, key)
		return where[method](where, field(look, defaults, key, actions.Apply, options))
	end
	addTo(tab, "AddDropdown", "Theme", { Name = "Theme", Options = { "Dark", "Light", { "Midnight", "Midnight (OLED)" } } })
	addTo(tab, "AddColorPicker", "Accent", { Name = "Accent color" })
	local shades = tab:AddGroup({ Name = "Gradients and rainbow", Info = "Solid is the normal look" })
	for _, part in {
		{ "Accent", "Accent" },
		{ "Text", "Text" },
		{ "TextOutline", "Text outline" },
		{ "Outline", "Outlines" },
		{ "Background", "Background" },
		{ "Card", "Cards" },
	} do
		local key, name = part[1], part[2]
		local group = shades:AddGroup({ Name = name })
		local function nothing(): boolean
			return key == "TextOutline" and look.TextOutlineSize == 0
		end
		local function isSolid(): boolean
			return (look :: any)[`{key}Style`] == "Solid"
		end
		local function hasNone(): boolean
			return nothing() or not Shades.HasColors((look :: any)[`{key}Style`])
		end
		if key == "TextOutline" then
			addTo(group, "AddSlider", "TextOutlineSize", { Name = "Thickness", Min = 0, Max = 4, Increment = 0.5, Format = outlineSize })
		end
		if key == "TextOutline" or key == "Outline" then
			addTo(group, "AddSlider", `{key}Opacity`, { Name = "Opacity", Min = 0, Max = 100, Increment = 5, Suffix = "%", Hidden = nothing })
		end
		addTo(group, "AddDropdown", `{key}Style`, { Name = "Style", Options = Shades.Styles, Hidden = nothing })
		if key ~= "Accent" then
			addTo(group, "AddColorPicker", `{key}From`, { Name = "Color", Hidden = function()
				return hasNone() and (nothing() or key ~= "TextOutline" or not isSolid()) -- which has a solid color of its own
			end })
		end
		addTo(group, "AddColorPicker", `{key}To`, {
			Name = "Second color",
			Info = if key == "Accent" then "The first one is the accent color above" else nil,
			Hidden = hasNone,
		})
		if key == "Text" then
			addTo(group, "AddToggle", "TextLetters", { Name = "Color each letter", Hidden = isSolid, Info = "Fits the colors to the text instead of the space it is in. Buttons get them too." })
		end
	end
	addTo(shades, "AddDropdown", "RainbowColors", { Name = "Rainbow colors", Options = Shades.Rainbows, Info = "What every rainbow goes through. Overlays use it too." })
	addTo(shades, "AddSlider", "GradientAngle", { Name = "Direction", Min = 0, Max = 360, Increment = 15, Suffix = "°", Presets = { 0, 45, 90, 180 }, Info = "0 is left to right, 90 is top to bottom, 180 is right to left. Overlays use it too." })
	addTo(shades, "AddSlider", "RainbowSpeed", { Name = "Speed", Min = 10, Max = 300, Increment = 10, Suffix = "%", Info = "Of everything that moves. It stands still with Reduce motion on. Overlays use it too." })

	local picture = tab:AddGroup({ Name = "Background image" })
	if Images.Folder then
		Config.MakeFolder(Images.Folder)
	end
	local function noImage(): boolean
		return look.BackgroundImage == ""
	end
	local image = addTo(picture, "AddDropdown", "BackgroundImage", {
		Name = "Image",
		Options = Images.Files(),
		Placeholder = "None",
		Stays = function(value: any): boolean -- one from Roblox, or a file that is gone
			return Images.Clean(value) == value
		end,
	})
	addTo(picture, "AddSlider", "BackgroundImageOpacity", { Name = "Opacity", Min = 5, Max = 100, Increment = 5, Suffix = "%", Hidden = noImage, Info = "Lower mixes it with the background color" })
	addTo(picture, "AddSlider", "CardOpacity", { Name = "Opacity of the cards over it", Min = 0, Max = 100, Increment = 5, Suffix = "%", Hidden = noImage, Info = "Lower shows more of the image, higher is easier to read" })
	addTo(picture, "AddDropdown", "BackgroundImageFit", {
		Name = "How it fits",
		Options = { { "Fill", "Fill, cutting off the edges" }, { "Fit", "Show all of it" }, { "Stretch", "Stretch" }, { "Tile", "Repeat" } },
		Hidden = noImage,
	})
	local typed: any
	typed = picture:AddTextbox({
		Name = "Use an image from Roblox",
		Placeholder = "Its ID or link, then press Enter",
		Live = false,
		Callback = function(text: string)
			if text == "" then
				return
			end
			typed:Set("")
			local id = Images.Clean(text)
			if id then
				image:Set(id)
			else
				toast(`There is no image ID in "{text}"`, "Warn")
			end
		end,
	})
	if Images.Folder then
		picture:AddLabel(`Your own pictures: put .png or .jpg files in {Images.Folder} in the executor's workspace folder, then press the button.`)
		picture:AddButton({
			Name = "Look for new images",
			Callback = function()
				image:SetOptions(Images.Files())
				actions.ReloadImage()
			end,
		})
	end
	if Icons.Folder then
		local icons = tab:AddGroup({ Name = "Icons" })
		local lists: { [string]: () -> () } = {}
		local function pickIcons(key: string, kind: string, first: { any }, options: { [string]: any }, themes: boolean)
			options.Options = Icons.Choices(kind, first)
			options.Stays = function(value: any): boolean -- a folder that is gone
				return type(value) == "string"
			end
			local control: any
			if themes then
				control = addTo(icons, "AddDropdown", key, options)
			else
				control = icons:AddDropdown(field(look, defaults, key, actions.Apply, options))
			end
			lists[key] = function()
				control:SetOptions(Icons.Choices(kind, first))
			end
		end
		pickIcons("TabIcons", "Tabs", { "Emoji" }, { Name = "Tabs", Info = "A tab that a theme has no picture for keeps its own icon" }, true)
		pickIcons("KeyIcons", "Keys", { "Text" }, { Name = "Keyboard and mouse", Info = "What shows for keys in the bar at the bottom, and for shortcuts" }, true)
		if gamepad then -- not in a saved theme: it goes with the gamepad, not with the look
			pickIcons("ButtonIcons", "Buttons", { { "Auto", "Automatic" }, "Text" }, { Name = "Gamepad buttons", Info = "What shows in the bar at the bottom, and for gamepad shortcuts, while you use a gamepad" }, false)
		end
		icons:AddLabel(`Your own: make a folder in {Icons.Folder}/tabs, {Icons.Folder}/keys or {Icons.Folder}/buttons in the executor's workspace folder, with .png files named after the tabs (Settings.png), the keys (Q.png, Ctrl.png) or the gamepad's buttons (A.png, LB.png, Up.png). Then press the button.`)
		icons:AddButton({
			Name = "Look for new icons",
			Callback = function()
				for _, list in lists do
					list()
				end
				actions.ReloadIcons()
			end,
		})
	end
	savedGroup(tab, "theme", "uiThemes", "Default", function()
		return actions.SaveTheme(themed)
	end, function(values)
		actions.LoadTheme(themed, values)
	end, toast)
	add("AddSlider", "Scale", { Name = "Size", Min = 50, Max = 200, Increment = 5, Suffix = "%", Live = false, Presets = { 100, 125, 150 }, Info = "Makes the whole panel bigger or smaller, like a display scaling setting" })
	addTo(tab, "AddSlider", "Radius", { Name = "Corner radius", Min = 0, Max = 12, Suffix = "px", Presets = { 0, 2, 6 }, Info = "0 is square; the window, cards and controls round together" })
	add("AddToggle", "ReduceMotion", { Name = "Reduce motion", Info = "Turns off every animation in the panel. Always so when your system asks for reduced motion." })
	local function noApply() end -- read when a sound plays
	tab:AddToggle(field(sounds, defaultSounds, "Sounds", noApply, { Name = "Sound effects" }))
	tab:AddSlider(field(sounds, defaultSounds, "SoundVolume", noApply, {
		Name = "Volume", Min = 0, Max = 100, Increment = 5, Suffix = "%",
		Disabled = function()
			return not sounds.Sounds
		end,
	}))
	add("AddKeybind", "ToggleKey", { Name = "Open / close", Panel = field(look, defaults, "PadToggle", actions.Apply, {}) })
	if gamepad then
		add("AddDropdown", "PadFocus", { Name = "Gamepad highlight", Options = { { "Outline", "White outline" }, { "Fill", "Filled with the accent color" } } })
		add("AddToggle", "PadTabs", { Name = "Gamepad can move onto the tabs", Info = "Off: the D-pad and stick skip the tab bar. The shoulder buttons switch tabs either way, except in VR while the grips move this menu." })
		add("AddDropdown", "BlockSticks", {
			Name = "Disable the sticks in the game",
			Options = Config.Sticks,
			Info = "While this menu is open, the left one doesn't walk and the right one doesn't turn the camera. The right one scrolls here only if it is disabled in the game. A game or script that reads the controller directly still gets them.",
		})
		add("AddDropdown", "IgnoreSticks", {
			Name = "Disable the sticks in this menu",
			Options = Config.Sticks,
			Info = "The left one doesn't move over the controls, for example if it drifts. The right one doesn't scroll. Use the D-pad instead. In VR, use the laser: hold the trigger and drag to scroll.",
		})
		add("AddToggle", "GripMoves", {
			Name = "Grips move this menu",
			Info = "Hold the grip of either hand to move and tilt it, or both to stretch it, and click the tabs with the laser. Off: the grips switch tabs.",
			Hidden = function()
				return not VR.On() or not look.FloatInVR
			end,
		})
	end
	add("AddToggle", "Keyboard", {
		Name = "On-screen keyboard",
		Info = "With a gamepad or in VR, a keyboard opens for every text box, also the game's own. A real keyboard still works.",
	})
	tab:AddButton({ Name = "Write in the chat", Callback = actions.Chat })
	add("AddKeybind", "ChatKey", { Name = "Shortcut for that", Pressed = actions.Chat })
	add("AddToggle", "FloatInVR", {
		Name = "Separate from Roblox's menus",
		Info = "This menu, the overlays and the messages float in front of you by themselves, and stay when the menu button hides Roblox's menus",
		Hidden = function()
			return not VR.On()
		end,
	})
	add("AddToggle", "Dashboard", {
		Name = "Dark around this menu",
		Info = "Like the menu button on a headset: while this menu is open, the game goes dark, its own UI is hidden, and a bar with the time shows below",
		Hidden = function()
			return not VR.On() or not look.FloatInVR
		end,
	})
	add("AddSlider", "DashboardDark", {
		Name = "How dark", Min = VR.Dark.Min, Max = VR.Dark.Max, Increment = VR.Dark.Increment, Suffix = "%",
		Hidden = function()
			return not VR.On() or not look.FloatInVR or not look.Dashboard
		end,
	})
	add("AddSlider", "DashboardCurve", {
		Name = "Curve of the windows",
		Info = "How much the windows beside the menu turn to you. 0% is like a flat wall, 100% goes all around you.",
		Min = VR.Curve.Min,
		Max = VR.Curve.Max,
		Increment = VR.Curve.Increment,
		Suffix = "%",
		Hidden = function()
			return not VR.On() or not look.FloatInVR or not look.Dashboard
		end,
	})
	if autoLoad then
		add("AddToggle", "RunAgain", {
			Name = "Auto load after a teleport",
			Disabled = AutoLoad.Queue == nil,
			Info = if AutoLoad.Queue
				then "Runs this script again when the game moves you to another place or server. Not when you join a game yourself."
				else "This executor can't run scripts after a teleport",
		})
	end

	tab:AddButton({
		Name = "Reset everything to defaults",
		Confirm = "Reset every setting, and the panel layout, to defaults?",
		Callback = actions.Reset,
	})
	tab:AddLabel(`drawer-ui v{Config.Version}`)
end

return BuiltinTabs
end)()

local Controller = (function()
-- The library itself: CreateWindow, tabs, controls, tweens, input, saving and cleanup.
local ContentProvider = game:GetService("ContentProvider")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")


local Theme = Config.Theme
local isPress = Keys.IsPress

-- SetOptions: new choices. Picks value if given, else keeps the current one, or the first if that is gone.
type Dropdown = {
	Get: (self: any) -> any,
	Set: (self: any, value: any) -> (),
	SetOptions: (self: any, options: { any }, value: any?) -> (),
	Slider: Element<number>?,
}
type Element<T> = { Get: (self: any) -> T, Set: (self: any, value: T) -> () }

-- IsHeld: whether its keys are down right now
type Keybind = Element<string> & { IsHeld: (self: any) -> boolean }

-- Get: the name, ID or file the user picked, or "" for the default. Play: again from the start, if it still plays.
type Sound = Element<string> & { Play: (self: any) -> () }

-- true, or a function that is asked again after every change
type Gate = boolean | () -> boolean

-- Default: without one a switch is off, a slider at Min, a dropdown on its first option, and the rest empty.
-- Info: an (i) after the name, with this text as a tooltip.
-- Disabled: greys the control out while it is (or returns) true. Hidden: takes it away.
-- Flag: the name a value is saved under; without one it isn't saved.
-- Callback: runs on every change, and once at the start if a saved value replaced the default.
type ToggleOptions = {
	Name: string,
	Default: boolean?,
	Flag: string?,
	Callback: ((value: boolean) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type SliderOptions = {
	Name: string,
	Min: number,
	Max: number,
	Increment: number?, -- default 1; 0: no steps
	Suffix: string?,
	Format: ((value: number) -> string)?, -- the text to show, instead of the number and Suffix
	Presets: { number }?, -- one-click values under the slider
	Live: boolean?, -- false: applies when the slider is let go, not while it moves
	Picked: (() -> ())?, -- for AddSound, with Live = false: the user changed it, not a script or a profile
	Default: number?,
	Flag: string?,
	Callback: ((value: number) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- Its value is { low, high }
type RangeOptions = {
	Name: string,
	Min: number,
	Max: number,
	Increment: number?, -- default 1; 0: no steps
	Suffix: string?,
	Format: ((value: number) -> string)?, -- gets one end at a time
	Live: boolean?,
	Default: { number }?, -- without one, from Min to Max
	Flag: string?,
	Callback: ((value: { number }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type DropdownOptions = {
	Name: string,
	Options: { any }, -- values, or { value, text to show } pairs. A value is text or a number.
	Placeholder: string?, -- adds a first choice with this text, whose value is ""
	-- For lists of sounds: a small slider on the line with the name, what a pick does, also of the same option again,
	-- and whether a value that isn't in Options is fine too
	Slider: SliderOptions?,
	Picked: (() -> ())?,
	Preview: ((value: any) -> ())?, -- for sounds: plays it, without picking it
	Stays: ((value: any) -> boolean)?,
	Default: any?,
	Flag: string?,
	Callback: ((value: any) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type MultiOptions = {
	Name: string,
	Options: { any }, -- as for a dropdown
	Default: { any }?,
	Flag: string?,
	Callback: ((value: { any }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type TextboxOptions = {
	Name: string,
	Placeholder: string?,
	MaxLength: number?,
	Rows: number?, -- a bigger box with several lines
	Code: boolean?, -- in a font where all characters are as wide
	Live: boolean?, -- false: applies on Enter or when the box is left, not on every key
	Default: string?,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type ColorOptions = {
	Name: string,
	Default: Color3?,
	Flag: string?,
	Callback: ((value: Color3) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
type PaletteOptions = {
	Name: string,
	Default: { Color3 }?,
	Max: number?, -- default 12
	Flag: string?,
	Callback: ((value: { Color3 }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- A key combination is text such as "T", "Ctrl+Shift+T" or "None". Default also takes a KeyCode.
-- Callback: the key was changed. Pressed: the key was pressed.
type KeybindOptions = {
	Name: string,
	Default: (string | Enum.KeyCode | Enum.UserInputType)?,
	Pressed: (() -> ())?,
	Released: (() -> ())?,
	Pad: (string | Enum.KeyCode)?, -- gamepad buttons that do the same, such as "ButtonL2" or "ButtonL1+ButtonX". Saved as "<Flag>.pad"
	-- For the Settings tab: where the panel's own gamepad buttons are kept. Its keybind takes no mouse button, and only stores.
	Panel: { Default: string, Flag: string, Callback: (value: string) -> () }?,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- A sound of the script, such as a hit sound. The user picks another one, and its volume.
type SoundOptions = {
	Name: string,
	Default: (string | number)?, -- a name from the list, a Roblox sound ID, or a file in DrawerUI/sounds. "Ping" if left out.
	Volume: number?, -- percent, 0 to 200, default 100. Saved as "<Flag>.volume"
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?, -- also keeps it silent
	Hidden: Gate?,
	Info: string?,
}
-- Confirm: a question to answer first
-- Progress: shows a bar instead of a spinner. Callback gets a function that sets how far it is, from 0 to 1.
type ButtonOptions = {
	Name: string,
	Callback: (progress: (done: number) -> ()) -> (),
	Progress: boolean?,
	Confirm: string?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- End: when the text gets longer, it scrolls to its end
type BoxOptions = { Name: string, Text: string | () -> string, End: boolean?, Disabled: Gate?, Hidden: Gate?, Info: string? }
type Common = { Disabled: Gate?, Hidden: Gate?, Info: string? }
-- Open: starts unfolded; after that the saved state decides
type GroupOptions = { Name: string, Open: boolean?, Disabled: Gate?, Hidden: Gate?, Info: string? }

type Controls = {
	AddToggle: (self: any, options: ToggleOptions) -> Element<boolean>,
	AddSlider: (self: any, options: SliderOptions) -> Element<number>,
	AddRangeSlider: (self: any, options: RangeOptions) -> Element<{ number }>,
	AddDropdown: (self: any, options: DropdownOptions) -> Dropdown,
	AddMultiDropdown: (self: any, options: MultiOptions) -> Element<{ any }>,
	AddTextbox: (self: any, options: TextboxOptions) -> Element<string>,
	AddColorPicker: (self: any, options: ColorOptions) -> Element<Color3>,
	AddPalette: (self: any, options: PaletteOptions) -> Element<{ Color3 }>,
	AddKeybind: (self: any, options: KeybindOptions) -> Keybind,
	AddSound: (self: any, options: SoundOptions) -> Sound,
	AddButton: (self: any, options: ButtonOptions) -> (),
	AddLabel: (self: any, text: string | () -> string, options: Common?) -> (),
	AddBox: (self: any, options: BoxOptions) -> (), -- a dark box for longer text, that scrolls
	AddLog: (self: any) -> (), -- the log viewer, somewhere other than its own tab
	AddRow: (self: any, options: Common?) -> Controls, -- add controls to it: they go side by side
	AddGroup: (self: any, options: GroupOptions) -> Controls, -- add controls to it: a click on its name folds them away
}
type Tab = Controls
-- Open: starts expanded, when all sections are in one list ("One page per tab" off)
type TabOptions = {
	Name: string,
	Icon: string?,
	Open: boolean?,
	Side: string?, -- "Left" | "Right": in VR, with Dashboard on, it has a window of its own beside the menu. Else it is a tab like the others
	App: boolean?, -- there, it is opened with a button on the bar below the menu. Else it is a tab like the others
}
-- Controls added to the window itself go above the tabs' own
type Window = Controls & {
	Gui: ScreenGui,
	AddTab: (self: any, options: TabOptions) -> Tab,
	AddFavoritesTab: (self: any) -> (), -- puts a star on every control, and shows the ones the user picks
	AddLayoutTab: (self: any) -> (), -- lets the user pick the panel's shape
	AddProfilesTab: (self: any) -> (), -- switch between sets of settings, export and import them
	AddSoundsTab: (self: any) -> (), -- pick the sound of each effect
	AddSettingsTab: (self: any) -> (), -- theme, size, sounds on or off, key, reset
	AddOverlaysTab: (self: any) -> (), -- show and pin each overlay
	AddExecutorTab: (self: any) -> (), -- an app that runs the code one types, or saved scripts
	AddRobloxTab: (self: any) -> (), -- an app with Roblox's main menu: other games, friends, the avatar editor
	AddLogsTab: (self: any) -> (), -- what Log wrote, with a filter
	AddOverlay: (self: any, options: Overlays.Options) -> (), -- a small window over the game
	AddPerformanceOverlay: (self: any, options: Overlays.First?) -> (), -- FPS, frame times, memory
	-- level: "Info" (default) | "Success" | "Warn" | "Error"
	Toast: (self: any, message: string, level: string?, seconds: number?) -> (), -- 0 seconds: stays until clicked
	Log: (self: any, message: string, level: string?) -> (),
	ClearLog: (self: any) -> (),
	Confirm: (self: any, question: string) -> boolean, -- yields until it is answered
	SetStatus: (self: any, text: string?) -> (), -- a grey line under the title
	Get: (self: any, flag: string) -> any, -- a control's value, by its Flag
	Set: (self: any, flag: string, value: any) -> (),
	-- Profiles hold the values of the script's own controls, not the panel's theme, size and layout
	GetProfile: (self: any) -> string,
	GetProfiles: (self: any) -> { string },
	SetProfile: (self: any, name: string) -> (),
	CreateProfile: (self: any, name: string) -> (), -- a copy of the current one, and switches to it
	RenameProfile: (self: any, name: string) -> (), -- the current one
	DeleteProfile: (self: any, name: string) -> (),
	Refresh: (self: any) -> (), -- runs label, box, overlay and Disabled functions again now
	Columns: (self: any) -> boolean, -- whether every section shows side by side right now
	ImportSettings: (self: any, data: any) -> number, -- an export, or { flag = value }. Returns how many fit.
	ResetPosition: (self: any) -> (), -- everything back in its place and size, not fullscreen
	Open: (self: any) -> (),
	Close: (self: any) -> (),
	Toggle: (self: any) -> (),
	IsOpen: (self: any) -> boolean,
	Destroy: (self: any) -> (),
}
type WindowOptions = {
	Title: string,
	Store: Config.Store?, -- without one nothing is saved
	Open: boolean?, -- open on the first run; after that the saved state decides
	Parent: Instance?, -- default gethui(), else CoreGui. In a normal LocalScript pass PlayerGui.

	Search: boolean?, -- a box that filters controls by name
	Gamepad: boolean?, -- default true
	TabKeys: boolean?, -- false: Q and E don't switch tabs
	Hints: boolean?, -- false: no bar with the keys at the bottom
	Handle: boolean?, -- false: no button to open it
	Columns: boolean?, -- true or false: always or never show every section side by side
	Status: string?,
	Version: string?, -- of your script, shown above the log
	-- A link to your script, or code that runs it. Adds a switch to the Settings tab that runs it again after a teleport.
	AutoLoad: string?,
	OnChange: ((key: string, value: any) -> ())?, -- any control changed. key: its Flag, or its Name without one
	OnToggle: ((open: boolean) -> ())?,
	-- The window goes away, or the script was run again: stop loops, disconnect, undo changes to the game.
	-- On a second run it is done before the new window exists. Gui.Destroying can come after that.
	OnDestroy: (() -> ())?,

	-- First-run values of what the Layout and Settings tabs change
	ToggleKey: (string | Enum.KeyCode)?, -- default RightControl; "Ctrl+Shift+M" works too
	Theme: string?, -- "Midnight" (default) | "Dark" | "Light"
	Accent: Color3?,
	-- One of Shades.Styles, default "Solid". Those with two colors go from its From to its To; the accent's from Accent.
	AccentStyle: string?,
	AccentTo: Color3?,
	TextStyle: string?,
	TextLetters: boolean?, -- color each letter
	TextFrom: Color3?,
	TextTo: Color3?,
	TextOutlineStyle: string?,
	TextOutlineFrom: Color3?, -- also the solid color, default black
	TextOutlineTo: Color3?,
	TextOutlineSize: number?, -- pixels, 0 to 4, default 0
	TextOutlineOpacity: number?, -- percent, default 100
	OutlineStyle: string?,
	OutlineFrom: Color3?,
	OutlineTo: Color3?,
	OutlineOpacity: number?, -- percent, default 100
	BackgroundStyle: string?,
	BackgroundFrom: Color3?,
	BackgroundTo: Color3?,
	CardStyle: string?,
	CardFrom: Color3?,
	CardTo: Color3?,
	GradientAngle: number?, -- degrees, default 0: left to right
	RainbowSpeed: number?, -- percent, default 100, also of moving gradients
	RainbowColors: string?, -- one of Shades.Rainbows, default "Rainbow"
	BackgroundImage: (string | number)?, -- a Roblox image ID or link, or a file in DrawerUI/images
	BackgroundImageOpacity: number?, -- percent, default 100
	BackgroundImageFit: string?, -- "Fill" (default) | "Fit" | "Stretch" | "Tile"
	CardOpacity: number?, -- percent, of what lies over a background image, default 60
	ShowOverlays: boolean?, -- default true
	OverlaysKey: (string | Enum.KeyCode)?, -- switches that, with the Overlays tab. Default "None"
	SnapOverlays: boolean?, -- default true
	FloatInVR: boolean?, -- default true: with a headset, all of it is on a board of its own, not on the one with Roblox's menus
	Dashboard: boolean?, -- default false: there, while the panel is open, the game goes dark and its own UI is hidden
	DashboardDark: number?, -- percent, default 85
	DashboardCurve: number?, -- percent, default 50: how much the windows there turn to the player. 0: like a flat wall
	VROverlays: string?, -- there, where the overlays are: one of VR.Ways, default "View"
	LookToShow: boolean?, -- default true: there, on a hand or arm, they only show while turned to face the view
	LookAngle: number?, -- up to how many degrees off, 10 to 80, default 35
	LookDelay: number?, -- and for how many seconds first, 0 to 5, default 2
	HandSize: number?, -- there, on a hand: in percent of the panel's board, 20 to 200
	ArmSize: number?,
	TabIcons: string?, -- "Emoji" (default) | "Outline" | "Filled" | "Tabler outline" | "Tabler filled", or a folder in DrawerUI/icons/tabs
	ButtonIcons: string?, -- "Auto" (default) | "Text" | a theme in Icons.luau, or a folder in DrawerUI/icons/buttons
	KeyIcons: string?, -- "Text" (default) | "Dark" | "Light", or a folder in DrawerUI/icons/keys
	Mode: string?, -- "Drawer" (default) | "Floating"
	Edge: string?, -- "Right" (default) | "Left" | "Top" | "Bottom"
	Tabs: string?, -- "Left" (default) | "Right" | "Top" | "Bottom"
	TabSize: string?, -- "Fill" (default) | "Fixed"
	TabWidth: number?, -- of a fixed tab on a top or bottom bar, default 48
	TabHeight: number?, -- of one on a side bar, default 38
	TabNames: boolean?,
	Pages: boolean?, -- default true; false: every section in one list
	Follow: boolean?, -- side-by-side panes are as wide as their tabs
	PaneWidth: number?, -- default 320
	PaneMin: number?, -- default 280
	Width: number?, -- default 340
	Height: number?, -- default 480
	Opacity: number?, -- percent, of a faded floating window, default 35
	Scale: number?, -- percent, 50 to 200
	Radius: number?, -- 0 to 12, default 2
	ReduceMotion: boolean?,
	PadToggle: (string | Enum.KeyCode)?, -- gamepad buttons that open and close it, default "DPadDown+ButtonR3"
	PadFocus: string?, -- "Fill" (default) | "Outline"
	PadTabs: boolean?,
	-- "None" | "Left" | "Right" | "Both", or true and false for both and none
	BlockSticks: (string | boolean)?, -- default "Both": the game doesn't get them while the panel is open
	IgnoreSticks: (string | boolean)?, -- default "None": they do nothing in the panel
	Keyboard: boolean?, -- default true: one on the screen for text boxes, also the game's, with a gamepad or in VR
	ChatKey: (string | Enum.KeyCode)?, -- opens it to write in the chat, with the Settings tab. Default "None"
	GripMoves: boolean?, -- default true: in VR, holding a grip moves the panel. False: the grips switch tabs
	-- false: off. Or other sounds, by effect (see Sounds.Effects): { Click = "Pop", Open = 123456789, Tab = "None" }
	Sounds: (boolean | { [string]: string | number })?,
	SoundVolume: number?, -- percent, default 50
}

-- Where the drawer sits on each edge, and which AnchorPoint puts it just off screen or fully in, at any size.
-- inner: the side of the drawer (0 or 1) that faces the screen. grow: which way dragging that side makes it bigger.
type Edge = { at: UDim2, closed: Vector2, open: Vector2, inner: number, grow: Vector2 }
local APP, APP_SIZE = "Roblox", Vector2.new(1000, 1000 * 9 / 16 + Theme.Size.Header) -- the size in VR, on a board of 1024 x 768
local EDGES: { [string]: Edge } = {
	Right = {
		at = UDim2.fromScale(1, 0),
		closed = Vector2.new(0, 0),
		open = Vector2.new(1, 0),
		inner = 0,
		grow = Vector2.new(-1, 0),
	},
	Left = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(1, 0),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(1, 0),
	},
	Top = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(0, 1),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(0, 1),
	},
	Bottom = {
		at = UDim2.fromScale(0, 1),
		closed = Vector2.new(0, 0),
		open = Vector2.new(0, 1),
		inner = 0,
		grow = Vector2.new(0, -1),
	},
}

-- What ends each hover, and what the mouse is on. Roblox may not tell that it left something that was hidden.
local hovers: { [() -> ()]: GuiObject } = {}
local function onHover(object: GuiObject, paint: (hot: boolean) -> ())
	local function off()
		hovers[off] = nil
		paint(false)
	end
	local function on()
		hovers[off] = object
		paint(true)
	end
	object.MouseEnter:Connect(on)
	object.SelectionGained:Connect(on)
	object.MouseLeave:Connect(off)
	object.SelectionLost:Connect(off)
end

local function isCtrl(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl
end

-- A Disabled function that errors counts as true: what it looks at isn't there. Also returns the error.
local function isOff(gate: Gate?): (boolean, string?)
	if type(gate) ~= "function" then
		return gate == true, nil
	end
	local ok, off = pcall(gate)
	if ok then
		return off == true, nil
	end
	return true, tostring(off)
end

type Drag = { input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())? }

local DrawerUI = { FileStore = Config.FileStore, AttributeStore = Config.AttributeStore, Storage = Config.Storage, Version = Config.Version }

function DrawerUI.CreateWindow(_: any, options: WindowOptions): Window
	local title = options.Title
	local store = options.Store
	local layout: BuiltinTabs.Layout = {
		Mode = "Drawer",
		Edge = "Right",
		Tabs = "Left",
		TabNames = false,
		Pages = true,
		Width = Theme.Size.Width,
		Height = Theme.Size.Height,
		TabSize = "Fill",
		TabWidth = 48,
		TabHeight = 38,
		Follow = false,
		PaneWidth = 320,
		PaneMin = 280,
		Opacity = 35,
	}
	local toggleKey = Config.CleanKey(options.ToggleKey or Enum.KeyCode.RightControl)
	assert(toggleKey, "DrawerUI: ToggleKey is a KeyCode, or text like \"Ctrl+Shift+M\"")
	local padToggle = Config.CleanPadKey(options.PadToggle or "DPadDown+ButtonR3")
	assert(padToggle, "DrawerUI: PadToggle is text like \"DPadDown+ButtonR3\", or one button the panel doesn't use")
	local gamepad = options.Gamepad ~= false
	local look: BuiltinTabs.Look = {
		Theme = "Midnight",
		AccentStyle = "Solid",
		AccentTo = Color3.fromHex("#b44dff"),
		TextStyle = "Solid",
		TextLetters = false,
		TextFrom = Color3.fromHex("#7cc7ff"),
		TextTo = Color3.fromHex("#e0a3ff"),
		TextOutlineStyle = "Solid",
		TextOutlineFrom = Color3.new(),
		TextOutlineTo = Color3.fromHex("#b44dff"),
		TextOutlineSize = 0,
		TextOutlineOpacity = 100,
		OutlineStyle = "Solid",
		OutlineFrom = Color3.fromHex("#1a9fff"),
		OutlineTo = Color3.fromHex("#b44dff"),
		OutlineOpacity = 100,
		BackgroundStyle = "Solid",
		BackgroundFrom = Color3.fromHex("#06182b"),
		BackgroundTo = Color3.fromHex("#1d0a2e"),
		CardStyle = "Solid",
		CardFrom = Color3.fromHex("#0c2036"),
		CardTo = Color3.fromHex("#25113a"),
		GradientAngle = 0,
		RainbowSpeed = 100,
		RainbowColors = "Rainbow",
		BackgroundImage = "",
		BackgroundImageOpacity = 100,
		BackgroundImageFit = "Fill",
		CardOpacity = 60,
		ShowOverlays = true,
		OverlaysKey = "None",
		SnapOverlays = true,
		FloatInVR = true,
		Dashboard = false,
		DashboardDark = 85,
		DashboardCurve = 50,
		VROverlays = "View",
		LookToShow = true,
		LookAngle = 35,
		LookDelay = 2,
		HandSize = 65,
		ArmSize = 50,
		TabIcons = "Emoji",
		ButtonIcons = "Auto",
		KeyIcons = "Text",
		Accent = Theme.Accent,
		Scale = 100,
		Radius = Theme.Radius,
		ReduceMotion = false,
		ToggleKey = toggleKey,
		PadToggle = padToggle,
		PadFocus = "Fill",
		PadTabs = false,
		BlockSticks = "Both",
		IgnoreSticks = "None",
		Keyboard = true,
		ChatKey = "None",
		GripMoves = true,
		RunAgain = false,
	}
	for _, part in { layout, look } :: { any } do
		for key in part do
			if key ~= "ToggleKey" and key ~= "PadToggle" and (options :: any)[key] ~= nil then
				part[key] = (options :: any)[key]
			end
		end
	end
	for _, key in { "BlockSticks", "IgnoreSticks" } do
		(look :: any)[key] = assert(Config.CleanSticks((look :: any)[key]), `DrawerUI: {key} is None, Left, Right or Both`)
	end
	look.BackgroundImage = assert(Images.Clean(look.BackgroundImage), "DrawerUI: BackgroundImage is a Roblox image ID or link, or the name of a .png or .jpg file")
	assert(table.find(Images.Fits, look.BackgroundImageFit), `DrawerUI: BackgroundImageFit is one of {table.concat(Images.Fits, ", ")}`)
	for key, limit in { DashboardDark = VR.Dark, DashboardCurve = VR.Curve, HandSize = VR.WornSize, ArmSize = VR.WornSize, LookAngle = VR.LookAngle, LookDelay = VR.LookDelay } :: { [string]: any } do
		local clean = Config.CleanNumber((look :: any)[key], limit.Min, limit.Max, limit.Increment)
		;(look :: any)[key] = assert(clean, `DrawerUI: {key} is a number, from {limit.Min} to {limit.Max}`)
	end
	local soundSettings = Sounds.Defaults()
	soundSettings.Sounds = options.Sounds ~= false
	soundSettings.SoundVolume = options.SoundVolume or soundSettings.SoundVolume
	local defaultLayout, defaultLook, defaultSounds = table.clone(layout), table.clone(look), table.clone(soundSettings)
	assert(EDGES[layout.Edge] and EDGES[layout.Tabs], "DrawerUI: Edge and Tabs are Right, Left, Top or Bottom")
	assert(layout.Mode == "Drawer" or layout.Mode == "Floating", "DrawerUI: Mode is Drawer or Floating")
	assert(Config.Palettes[look.Theme], "DrawerUI: Theme is Midnight, Dark or Light")
	for key, value in look :: any do
		assert(not string.find(key, "Style$") or table.find(Shades.Styles, value), `DrawerUI: {key} is one of {table.concat(Shades.Styles, ", ")}`)
	end
	assert(table.find(Shades.Rainbows, look.RainbowColors), `DrawerUI: RainbowColors is one of {table.concat(Shades.Rainbows, ", ")}`)
	assert(layout.TabSize == "Fill" or layout.TabSize == "Fixed", "DrawerUI: TabSize is Fill or Fixed")
	local ways: { string } = {}
	for _, way in VR.Ways do
		table.insert(ways, way[1])
	end
	assert(table.find(ways, look.VROverlays), `DrawerUI: VROverlays is one of {table.concat(ways, ", ")}`)
	assert(look.PadFocus == "Fill" or look.PadFocus == "Outline", "DrawerUI: PadFocus is Fill or Outline")

	-- Running the script again loads a fresh copy of this library, so open windows are recorded where every copy can see them
	local shared_ = if getgenv then getgenv() else _G :: any
	shared_.DrawerUIWindows = shared_.DrawerUIWindows or {}
	local windows: { [string]: Window } = shared_.DrawerUIWindows
	if windows[title] then
		windows[title]:Destroy()
	end

	-- --- what goes wrong ---
	local logs: Logs.Logs? = nil
	local early: { string } = {} -- before there is a log
	local function report(problem: string)
		warn(`DrawerUI: {problem}`)
		if logs then
			logs.Write(problem, "Error")
		else
			table.insert(early, problem)
		end
	end
	Config.Report = report
	-- For a function that runs all the time: only its first error
	local function failure(what: string): (problem: any) -> ()
		local told = false
		return function(problem)
			if not told then
				told = true
				report(`{what} failed: {problem}`)
			end
		end
	end
	-- Runs a function of the script, which may wait
	local function call(what: string, run: (...any) -> (), ...: any)
		task.spawn(function(...)
			local ok, err = pcall(run, ...)
			if not ok then
				report(`{what} failed: {err}`)
			end
		end, ...)
	end

	-- --- saving ---
	-- Flags of the Layout and Settings tabs. The rest are the script's own, and belong to a profile.
	local function isPanels(flag: string): boolean
		local key = string.match(flag, "^ui([^%.]+)") -- without the ".pad" of a shortcut
		return key ~= nil and ((layout :: any)[key] ~= nil or (look :: any)[key] ~= nil or soundSettings[key] ~= nil)
	end
	local function readSaved(raw: any): Config.Saved
		local read = Config.CleanSaved(raw)
		for flag, value in table.clone(read.values) do
			if not isPanels(flag) then -- before 1.7 the current profile's values were here too
				read.values[flag] = nil
				read.profiles[read.profile][flag] = value
			end
		end
		for flag in table.clone(read.vr.values) do
			if not isPanels(flag) then
				read.vr.values[flag] = nil
			end
		end
		for _, values in { read.values, read.vr.values } do
			for _, flag in { "uiBlockSticks", "uiIgnoreSticks" } do
				values[flag] = Config.CleanSticks(values[flag])
			end
		end
		return read
	end
	local saved = readSaved(nil)
	if store then
		local ok, result = pcall(function()
			return readSaved((store :: Config.Store).Load())
		end)
		if ok then
			saved = result
		else
			report(`couldn't load settings, changes won't be saved this time: {result}`)
			store = nil
		end
	end
	-- The panel's own settings that are in use: VR has others than a screen, see useOwn
	local mine: Config.Own = if VR.On() then saved.vr else saved
	-- Where a flag's value is saved
	local function valuesFor(flag: string): { [string]: any }
		if flag == "uiVROverlays" then
			return saved.vr.values
		end
		return if isPanels(flag) then mine.values else saved.profiles[saved.profile]
	end
	-- Dragging resizes the drawer even in a script without a Layout tab, so its size is read here
	local function readSizes()
		for key, limit in Config.Limits :: { [string]: NumberRange } do
			(layout :: any)[key] = Config.CleanNumber(mine.values[`ui{key}`], limit.Min, limit.Max, 1) or (defaultLayout :: any)[key]
		end
	end
	readSizes()
	-- The first sound can play before the tabs are there
	for key, value in soundSettings do
		local kept = mine.values[`ui{key}`]
		if type(kept) == type(value) then
			soundSettings[key] = kept
		end
	end
	do -- each game has its own
		local values = saved.vr.values
		values.uiVROverlays = saved.vrOverlays[tostring(game.GameId)] or values.uiVROverlays
		if table.find(ways, values.uiVROverlays) then
			look.VROverlays = values.uiVROverlays -- before its control does, which would count as picking it here
		end
	end
	local destroyed = false
	local saving: thread? = nil
	local profiles: Profiles.Profiles
	local base = Config.Copy(saved) -- as of the last load or save, to tell what changed here since
	-- One at a time: a store may take a while, and an older save must not end up over a newer one
	local isSaving, saveAgain = false, false
	local function saveNow()
		saving = nil
		local target = store
		if not target then
			return
		elseif isSaving then
			saveAgain = true
			return
		end
		isSaving = true
		local names = table.concat(profiles.List(), "\n")
		local ok, err = pcall(function()
			-- A second Roblox window may have saved to the same place: keep its changes, and add only what changed here
			local read, raw = pcall(target.Load)
			local merged = Config.Copy(saved)
			if read and raw ~= nil then -- what can't be read any more is replaced by the good copy here
				merged = Config.Merge(readSaved(raw), base, saved)
				local current = saved.profiles[saved.profile]
				saved.profiles = Config.Copy(merged.profiles) -- its new profiles show here too
				saved.profiles[saved.profile] = current
			end
			local now = Config.Copy(saved)
			target.Save(merged)
			base = now
		end)
		isSaving = false
		if not ok then
			report(`couldn't save settings: {err}`)
		elseif profiles.Changed and not destroyed and table.concat(profiles.List(), "\n") ~= names then
			profiles.Changed()
		end
		if saveAgain then
			saveAgain = false
			saveNow()
		end
	end
	local function queueSave()
		if not saving and not destroyed then
			saving = task.delay(Theme.SaveDelay, saveNow)
		end
	end
	local function saveWaiting() -- for when there is no later
		if saving then
			task.cancel(saving)
			saveNow()
		end
	end

	-- --- window ---
	local shell = Builder.Shell(title, options.Hints ~= false and (UserInputService.KeyboardEnabled or gamepad), options.Search == true)
	local screenGui, gui, dim, handle, drawer, scroll = shell.Gui, shell.Root, shell.Dim, shell.Handle, shell.Drawer, shell.Scroll

	local sounds = Sounds.New(screenGui, soundSettings, if type(options.Sounds) == "table" then options.Sounds else {})
	for _, effect in Sounds.Effects do
		local key = `Volume{effect.key}`
		if mine.values[`ui{key}`] == nil then
			soundSettings[key] = sounds.PackVolume(effect.key)
		end
	end

	type Slot = Favorites.Slot
	type Section = Favorites.Section
	type Mount = (row: GuiObject, o: Common, text: string?) -> Slot
	type TabRecord = {
		name: string,
		select: () -> (),
		paint: () -> (),
		layout: (size: Vector2, showName: boolean) -> (),
		card: Frame,
		pane: ScrollingFrame,
	}
	local isOpen, hovered = false, false
	local tabs: { TabRecord } = {}
	local sections: { Section } = {} -- the controls above the tabs, then each tab
	local status = options.Status or ""
	local messages: Messages.Messages
	local currentTab: string? = nil
	local records: { [string]: Profiles.Record } = {} -- by flag, for export, import and reset
	local refreshers: { () -> () } = {} -- labels and Disabled functions, run after every change
	local hasImage = false -- behind the controls, so these let it through
	local padPainters: { () -> () } = {} -- what shows something else while a gamepad is used
	local painters: { () -> () } = {} -- colors that depend on state, run when the theme changes
	local drag: Drag? = nil
	local slide: Tween? = nil -- of the panel, in or out
	local covered: { [Instance]: GuiObject } = {} -- a control's slot -> the cover that greys it out
	local query = ""
	local pad: Gamepad.Gamepad
	local overlays: Overlays.Overlays
	local arrange: Arrange.Arrange
	local color: { [string]: Color3 } = table.clone(Config.Palettes[look.Theme]) -- and Accent, see applyLook
	color.Accent = look.Accent

	local following = false -- the tab bar and the panes scroll as one
	local dashboard: Dashboard.Dashboard? = nil
	-- Roblox's main menu, see Console.luau. open: in a window of its own, where no windows fit beside the panel
	local app: { ui: Console.Console, window: Builder.Window, open: boolean, started: boolean }? = nil
	local gone = 0 -- how many tabs are in a window at the side
	-- Where the card of a tab goes that has a window at the side in VR
	local function beside(tab: string): ScrollingFrame?
		return if dashboard then dashboard.ListOf(tab) else nil
	end
	local function sides(): { Dashboard.Side }
		return if dashboard then dashboard.Sides else {}
	end
	-- What is on a board: the panel, or such a window. nil: the bar
	local function windowAt(way: string?): GuiObject?
		for _, side in sides() do
			if side.way == way then
				return side.ui.Frame
			end
		end
		return if way then nil else drawer
	end
	local function appWindow(): GuiObject?
		return if app and app.window.Frame.Visible then app.window.Frame else nil
	end
	-- What a control is on
	local function windowOf(object: Instance): GuiObject?
		local own = appWindow()
		if own and object:IsDescendantOf(own) then
			return own
		end
		local side = if dashboard then dashboard.SideOf(object) else nil
		return if side then side.ui.Frame elseif object:IsDescendantOf(drawer) then drawer else nil
	end

	local function sideBar(): boolean
		return layout.Tabs == "Left" or layout.Tabs == "Right"
	end
	-- The tab bar's size across
	local function barSize(): number
		local size = Theme.Size
		return if #tabs - gone < 2 then 0 elseif sideBar() and layout.TabNames then size.NamedTab + size.TabBar - size.Tab.X else size.TabBar
	end
	-- Whether the header has a switch for the panes: two fit, and nothing else says how it is
	local function paneSwitch(): boolean
		local across = layout.Mode == "Drawer" and (layout.Edge == "Top" or layout.Edge == "Bottom")
		if options.Columns ~= nil or #tabs - gone < 2 or (across and not mine.full) then
			return false
		end
		local space = Theme.Space
		local room = drawer.Size.X.Offset - space.Page * 2 - (if sideBar() then barSize() else 0)
		return room >= layout.PaneMin * 2 + space.Small
	end
	-- Every section side by side, each in its own pane
	local function columns(): boolean
		if options.Columns ~= nil then
			return options.Columns
		elseif mine.panes ~= nil and paneSwitch() then
			return mine.panes
		end
		return mine.full or (layout.Mode == "Drawer" and (layout.Edge == "Top" or layout.Edge == "Bottom"))
	end
	-- A floating window can stay open over the game, so keys are its own only while the mouse is on it
	local function floats(): boolean
		return layout.Mode == "Floating" and not mine.full
	end
	local function aimed(): boolean
		return not floats() or hovered
	end
	-- At least half of it is on screen
	local function inView(pane: ScrollingFrame): boolean
		local left, width = pane.AbsolutePosition.X, pane.AbsoluteSize.X
		local from, to = scroll.AbsolutePosition.X, scroll.AbsolutePosition.X + scroll.AbsoluteSize.X
		return math.min(left + width, to) - math.max(left, from) >= width / 2
	end

	local function refresh()
		for _, run in refreshers do
			run()
		end
		overlays.Update()
	end

	-- Changes several controls, then runs their callbacks: a script must not see one new value next to an old one
	local batch: { () -> () }? = nil
	local function together(change: () -> ())
		local queued: { () -> () } = {}
		batch = queued
		local ok, err = pcall(change)
		batch = nil
		for _, run in queued do
			run()
		end
		refresh()
		if not ok then
			error(err, 0)
		end
	end

	-- --- colors ---
	local function tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
		-- A zero-length tween still fires Completed
		local still = look.ReduceMotion or GuiService.ReducedMotionEnabled
		local playing = TweenService:Create(instance, if still then TweenInfo.new(0) else info, goal)
		playing:Play()
		return playing
	end

	local shades = Shades.New({
		light = function()
			return look.Theme == "Light"
		end,
		still = function()
			return look.ReduceMotion or GuiService.ReducedMotionEnabled
		end,
		angle = function()
			return look.GradientAngle
		end,
		speed = function()
			return look.RainbowSpeed
		end,
		rainbow = function()
			return look.RainbowColors
		end,
		shown = function()
			return isOpen
		end,
	})
	local specs: { [string]: Shades.Spec? } = {} -- by color name, for the ones that aren't solid
	local function readSpecs()
		local parts: { [string]: string } = {
			Accent = "Accent",
			Text = "Text",
			TextOutline = "TextOutline",
			Border = "Outline",
			Background = "Background",
			Card = "Card",
		}
		for role, part in parts do
			local from = if part == "Accent" then look.Accent else (look :: any)[`{part}From`]
			specs[role] = shades.Spec((look :: any)[`{part}Style`], role, from, (look :: any)[`{part}To`])
		end
	end
	readSpecs()
	-- Gives something one of the theme's colors by name, or the gradient or rainbow that is set for it
	local function put(object: any, property: string, role: string, info: TweenInfo?)
		local spec = if role == "Text" and property ~= "TextColor3" then nil else specs[role]
		local medium, before = shades.Set(object, property, spec, look.TextLetters)
		if object:IsA("UIStroke") then
			object.Transparency = if role == "Border" then 1 - look.OutlineOpacity / 100 else 0
		elseif role == "Border" then
			object.BackgroundTransparency = 1 - look.OutlineOpacity / 100
		end
		local value = if medium == "Gradient" then Color3.new(1, 1, 1) elseif medium == "Follow" then object[property] else color[role]
		if info then
			-- Not slowly from or to the white under a gradient. Still a tween, as it ends one that is going on.
			tween(object, if medium == "Gradient" or medium == "Follow" or before == "Gradient" then TweenInfo.new(0) else info, { [property] = value })
		else
			object[property] = value
		end
		if property == "TextColor3" then
			object:SetAttribute(property, role) -- for a copy of the text that slides by
		end
	end

	-- How see-through a card is, or a row on it
	local function surface(kind: string): number
		if not hasImage then
			return 0
		end
		return if kind == "Row" then 1 else 1 - look.CardOpacity / 100
	end
	-- Fills in the colors and corners the builder left as attributes
	local function skin(root: Instance)
		local function fill(instance: Instance)
			for name, value in instance:GetAttributes() do
				if name == "Rounding" then
					(instance :: UICorner).CornerRadius = UDim.new(0, look.Radius * (value :: any))
				elseif name == "Surface" then
					(instance :: GuiObject).BackgroundTransparency = surface(value :: any)
				else
					put(instance, name, value :: any)
				end
				if name == "TextColor3" and not (instance:IsA("TextButton") and instance.Text == "") then
					shades.Outline(instance, {
						size = look.TextOutlineSize,
						opacity = look.TextOutlineOpacity,
						color = look.TextOutlineFrom,
						spec = specs.TextOutline,
					})
				end
			end
		end
		fill(root)
		for _, descendant in root:GetDescendants() do
			fill(descendant)
		end
	end

	local longText = LongText.New({
		tween = tween,
		skin = skin,
		onHover = onHover,
		outline = function()
			return 1 - look.TextOutlineOpacity / 100
		end,
	})
	longText.Watch(shell.Title, shell.Header)
	longText.Watch(shell.Status, shell.Header)

	local function hoverRow(row: GuiObject)
		onHover(row, function(hot)
			if hot then
				sounds.Play("Hover")
			end
			row.BackgroundTransparency = if hot then 0 else surface("Row")
			put(row, "BackgroundColor3", if hot then "Hover" else "Card", Theme.Tween.Hover)
		end)
	end

	-- Hover colors for a bordered box. Returns a function that lights it in the accent color.
	local function hoverBox(box: TextButton | TextBox): (lit: boolean) -> ()
		local object = box :: any
		local stroke = object:FindFirstChildOfClass("UIStroke") :: UIStroke
		local hot, lit = false, false
		local function paint()
			put(object, "BackgroundColor3", if lit then "Accent" elseif hot then "Hover" else "Input", Theme.Tween.Hover)
			put(object, "TextColor3", if lit then "OnAccent" else "Text", Theme.Tween.Hover)
			put(stroke, "Color", if lit or hot then "Accent" else "Border", Theme.Tween.Hover)
		end
		table.insert(painters, paint)
		object.Destroying:Connect(function()
			table.remove(painters, table.find(painters, paint))
		end)
		if box:IsA("TextButton") and box.TextTruncate == Enum.TextTruncate.AtEnd then
			longText.Watch(box, box)
		end
		onHover(object, function(value)
			hot = value
			paint()
			if hot then
				sounds.Play("Hover")
			end
		end)
		return function(value: boolean)
			if lit ~= value then
				lit = value
				paint()
			end
		end
	end

	local function paintFade()
		local typing = UserInputService:GetFocusedTextBox()
		local inUse = hovered or mine.full or pad.Active() or drag ~= nil or (typing ~= nil and windowOf(typing) ~= nil)
		tween(shell.Fader, Theme.Tween.Fade, { GroupTransparency = if inUse then 0 else 1 - layout.Opacity / 100 })
	end

	-- Scrolls just far enough to show all of an object
	local function reveal(frame: ScrollingFrame, object: GuiObject, axis: Vector2, instant: boolean?)
		local low = (object.AbsolutePosition - frame.AbsolutePosition):Dot(axis)
		local past = low + (object.AbsoluteSize - frame.AbsoluteSize):Dot(axis)
		local by = if low < 0 then low else math.max(past, 0)
		if by ~= 0 and instant then
			frame.CanvasPosition += axis * by
		elseif by ~= 0 then
			tween(frame, Theme.Tween.Slide, { CanvasPosition = frame.CanvasPosition + axis * by })
		end
	end

	-- --- dragging: sliders, the floating window, the open button ---
	local function setScrolling(enabled: boolean)
		scroll.ScrollingEnabled = enabled
		for _, section in sections do
			section.pane.ScrollingEnabled = enabled
		end
		for _, side in sides() do
			side.ui.List.ScrollingEnabled = enabled
		end
	end
	local tipFor: GuiObject? = nil
	local function hideTip()
		tipFor = nil
		shell.Tip.Visible = false
	end
	local endDrag: () -> ()
	local function startDrag(input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?)
		endDrag() -- the trigger, while the grip holds the panel in VR
		drag = { input = input, move = move, finish = finish }
		hideTip() -- it would stay where it is
		setScrolling(false) -- a finger on a slider must not scroll the page too
	end
	function endDrag()
		local ended = drag
		if ended then
			drag = nil
			setScrolling(true)
			if ended.finish then
				ended.finish()
			end
			paintFade()
		end
	end
	local function isDragInput(input: InputObject, mouseType: Enum.UserInputType): boolean
		if not drag then
			return false
		end
		-- a finger keeps its InputObject; a mouse drag moves and ends as other objects
		return input == drag.input
			or (drag.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == mouseType)
	end

	local board: VR.Board
	local function at(input: InputObject): Vector3
		return board.At(input)
	end

	-- Where the window and the handle were dragged to. VR has its own.
	local function spots(): { window: Config.Point?, handle: Config.Point?, app: Config.AppSpot? }
		return if VR.On() then saved.vrSpots else saved :: any
	end
	-- The part of the screen the panel can take up. In VR, the bar that moves it is below it.
	local function room(): Vector2
		return gui.AbsoluteSize - Vector2.new(0, if board.Floats() then Theme.Size.Mover else 0)
	end
	-- A window in VR can go past that on all sides, as its board gets larger
	local function wide(): boolean
		return board.Floats() and layout.Mode == "Floating"
	end
	local function reach(): (Vector2, Vector2)
		local more = if wide() then gui.AbsoluteSize * (VR.Wide - 1) / 2 else Vector2.zero
		return -more, room() + more
	end
	local function placeMover()
		local size, at, screen = drawer.Size, drawer.Position, gui.AbsoluteSize
		local wide, high = size.X.Offset * look.Scale / 100, size.Y.Offset * look.Scale / 100
		local anchor = if layout.Mode == "Floating" then Vector2.zero else EDGES[layout.Edge].open
		shell.Mover.Position = UDim2.fromOffset(
			at.X.Scale * screen.X + at.X.Offset + (0.5 - anchor.X) * wide,
			at.Y.Scale * screen.Y + at.Y.Offset + (1 - anchor.Y) * high
		)
	end
	-- Puts the top left corner at a point, kept on screen. near: also a window in VR, if it fits
	local function place(object: GuiObject, point: Config.Point, near: boolean?)
		local low, high = Vector2.zero, if object == drawer then room() else gui.AbsoluteSize
		if object == drawer and not near then
			low, high = reach()
		end
		-- AbsoluteSize may not have caught up with a Size that was just set
		local set = object.Size.X.Offset -- 0: as wide as what is in it
		local width = if object == drawer then set * shell.Scale.Scale elseif set > 0 then set else object.AbsoluteSize.X
		if object.Parent == shell.Overlays then
			object.Parent = gui -- dragged out of the row it lined up in
		end
		local height = if object == drawer then object.Size.Y.Offset * shell.Scale.Scale else object.AbsoluteSize.Y
		-- Over the lower edge of a screen, its top is enough to drag it back. The board in VR is smaller: all of it has to show.
		local inSight = if VR.On() then height else math.min(Theme.Size.Handle, height)
		object.AnchorPoint = Vector2.zero
		object.Position = UDim2.fromOffset(
			math.clamp(point.x, low.X, math.max(low.X, high.X - width)),
			math.clamp(point.y, low.Y, math.max(low.Y, high.Y - inSight))
		)
		if object == drawer then
			placeMover()
		end
	end

	-- A tooltip after resting on an object: below it, or above it near the bottom of the screen
	local function tip(object: GuiObject, text: string, when: (() -> boolean)?)
		onHover(object, function(hot)
			if not hot then
				if tipFor == object then
					hideTip()
				end
				return
			end
			tipFor = object
			task.delay(Theme.TipDelay, function()
				if tipFor ~= object or (when and not when()) then
					return
				end
				local window = windowOf(object)
				local root = if object.Name == "Mover" then object.Parent :: GuiObject elseif window and window ~= drawer then window.Parent :: GuiObject else gui -- on the board it is on
				shell.Tip.Parent = root
				local screen, at, size = root.AbsoluteSize, object.AbsolutePosition - root.AbsolutePosition, object.AbsoluteSize
				local right, above = at.X > screen.X / 2, at.Y + size.Y > screen.Y * 0.8
				shell.Tip.Text = text
				shell.Tip.AnchorPoint = Vector2.new(if right then 1 else 0, if above then 1 else 0)
				shell.Tip.Position = UDim2.fromOffset(
					if right then at.X + size.X else at.X,
					if above then at.Y - Theme.Space.Tiny else at.Y + size.Y + Theme.Space.Tiny
				)
				shell.Tip.Visible = true
			end)
		end)
	end

	-- While an overlay is dragged, the open panel gets out of the way: a drawer over its edge, a window over the nearest
	-- side. Only the AnchorPoint moves, so its place isn't lost.
	local aside = false
	local function restingAnchor(): Vector2
		if layout.Mode ~= "Floating" then
			local edge = EDGES[layout.Edge]
			if isOpen and not aside then
				return edge.open
			end
			local below = edge.at.Y.Scale * (gui.AbsoluteSize.Y - room().Y) -- the room for the mover, to go past it too
			return edge.closed - Vector2.new(0, below / math.max(1, drawer.Size.Y.Offset * look.Scale / 100))
		elseif not aside then
			return Vector2.zero
		end
		local left, width = drawer.Position.X.Offset, drawer.Size.X.Offset * shell.Scale.Scale
		local right = gui.AbsoluteSize.X - left
		return Vector2.new(if left + width / 2 < gui.AbsoluteSize.X / 2 then (left + width) / width else -right / width, 0)
	end
	-- In a window beside the panel, else in its own
	local function placeApp()
		local one = app
		if not one then
			return
		end
		local frame, header, spot = one.window.Frame, Theme.Size.Header, spots().app
		local own = beside(APP) == nil
		local side = if dashboard then dashboard.WindowOf(APP) else nil
		one.ui.Content.Parent = if own or not side then frame else side.ui.Frame
		one.ui.Content.Position = UDim2.fromOffset(0, header)
		frame.Visible = own and one.open and isOpen and not aside
		if own then
			local screen, shape = gui.AbsoluteSize, Console.Size.X / Console.Size.Y
			local most = math.min(screen.X, (screen.Y - header) * shape)
			local width = math.clamp(if spot then spot.width else most * 0.85, math.min(480, most), most)
			one.ui.Fit(width)
			frame.Size = UDim2.fromOffset(width, width / shape + header)
			if frame.Parent ~= gui then
				frame.Parent = gui
			end
			place(frame, spot or { x = (screen.X - width) / 2, y = (screen.Y - header - width / shape) / 2 })
		else
			one.ui.Fit(APP_SIZE.X)
		end
		pad.SetWindow(if frame.Visible then frame else nil)
	end
	local function openApp(tab: string)
		local one = app
		if not one then
			return
		end
		one.started = true
		one.ui.Go(tab)
		one.open = true
		placeApp()
	end
	-- One page back, or closed. false: it isn't in use
	local function appBack(): boolean
		local one = app
		if not one or not appWindow() then
			return false
		elseif not one.ui.Back() then
			one.open = false
			placeApp()
		end
		return true
	end
	local function showMover()
		placeApp()
		shell.Mover.Visible = isOpen and not aside and board.Floats()
		if dashboard then
			dashboard.Show(shell.Mover.Visible and look.Dashboard, layout.Mode == "Floating" and mine.minimized)
		end
	end
	local function setAside(on: boolean)
		on = on or arrange.Active() -- a drag that ends doesn't end that
		if aside == on then
			return
		end
		aside = on
		showMover()
		slide = tween(drawer, Theme.Tween.Slide, { AnchorPoint = restingAnchor() })
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if on then 1 else Theme.DimTransparency })
	end

	local draggedAt = 0 -- the click that ends a drag must not open anything
	local function draggable(
		grip: GuiObject,
		object: GuiObject,
		canDrag: (at: Vector3) -> boolean,
		keep: (point: Config.Point) -> (),
		adjust: ((point: Config.Point) -> Config.Point)?,
		moving: ((on: boolean) -> ())?
	)
		grip.InputBegan:Connect(function(input)
			if not isPress(input) or not canDrag(at(input)) then
				return
			end
			local from, start = at(input), object.AbsolutePosition - gui.AbsolutePosition
			local moved: Config.Point? = nil
			startDrag(input, function(position)
				local by = position - from
				if moved or by.Magnitude >= Theme.Size.DragStart then
					local point = { x = start.X + by.X, y = start.Y + by.Y }
					if adjust then
						point = adjust(point)
					end
					if moving then
						moving(true)
					end
					moved = point
					place(object, point)
				end
			end, function()
				if moving then
					moving(false)
				end
				if moved then
					place(object, moved) -- a new layout may have put it back while it was held
					draggedAt = os.clock()
					keep({ x = object.Position.X.Offset, y = object.Position.Y.Offset })
					queueSave()
				end
			end)
		end)
	end

	-- The innermost list at a point that has more to show in that direction
	local function listAt(parent: Instance, point: Vector3, axis: Vector2): ScrollingFrame?
		local found: ScrollingFrame? = nil
		local way = if axis.X ~= 0 then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") or not child.Visible then
				continue
			elseif not child:IsA("ScrollingFrame") then
				found = listAt(child, point, axis) or found
			elseif Builder.Covers(child, point) then
				-- The way it scrolls: across, its own bar counts as a few pixels more
				local more = child.ScrollingDirection == way and (child.AbsoluteCanvasSize - child.AbsoluteWindowSize):Dot(axis) > 0
				found = listAt(child, point, axis) or (if more then child else found)
			end
		end
		return found
	end
	-- The right stick scrolls what the laser or the mouse is on, or the page
	local mouseAt = Vector3.zero
	local scrollBy = Vector2.zero
	local scrolling: RBXScriptConnection? = nil
	local function stopScroll()
		scrollBy = Vector2.zero
		if scrolling then
			scrolling:Disconnect()
			scrolling = nil
		end
	end
	local function scrollStick(push: Vector3)
		if push.Magnitude < Theme.PadDrift or not isOpen then
			stopScroll()
			return
		end
		scrollBy = if math.abs(push.X) > math.abs(push.Y) then Vector2.new(push.X, 0) else Vector2.new(0, -push.Y)
		scrolling = scrolling or RunService.RenderStepped:Connect(function(seconds)
			local axis = if scrollBy.X ~= 0 then Vector2.xAxis else Vector2.yAxis
			local middle = scroll.AbsolutePosition + scroll.AbsoluteSize / 2
			local focused = pad.Focused()
			local side = if board.Floats() then board.Pointed() else nil
			local own = if side then nil else appWindow()
			local root = own or windowAt(side) or drawer
			local point = if board.Floats() then board.Aim(side) else mouseAt
			if focused and not VR.On() then -- in its column. It may be scrolled out of sight itself
				local at_ = focused.AbsolutePosition + focused.AbsoluteSize / 2
				point = Vector3.new(at_.X, if own then at_.Y else middle.Y, 0)
			end
			local list = if point then listAt(root, point, axis) else nil
			if not list and root == drawer then
				list = listAt(drawer, Vector3.new(middle.X, middle.Y, 0), axis)
			end
			if not list and app and axis.X ~= 0 and (own or (side and root == (app.ui.Content.Parent :: Instance))) then
				app.ui.Turn(scrollBy.X * seconds * 3)
			end
			if list and not drag then
				local most = list.AbsoluteCanvasSize - list.AbsoluteWindowSize
				local to = list.CanvasPosition + scrollBy * scrollBy.Magnitude * Theme.PadScroll * seconds
				list.CanvasPosition = Vector2.new(math.clamp(to.X, 0, math.max(0, most.X)), math.clamp(to.Y, 0, math.max(0, most.Y)))
			end
		end)
	end
	-- In VR there is no wheel, and Roblox only scrolls with a finger: hold the trigger, and the page follows the laser
	local pulledAt = 0
	local function startPull(input: InputObject)
		local from, side = at(input), board.Pointed()
		local own = if side then nil else appWindow()
		local root = if own and Builder.Covers(own, from) then own else windowAt(side)
		if not root or not Builder.Covers(root, from) then
			return -- the trigger is the game's
		end
		local list: ScrollingFrame? = nil
		local axis, start = Vector2.yAxis, Vector2.zero
		drag = {
			input = input,
			move = function(position: Vector3)
				local by = Vector2.new(position.X - from.X, position.Y - from.Y)
				if not list and by.Magnitude >= Theme.Size.PullStart then
					axis = if math.abs(by.X) > math.abs(by.Y) then Vector2.xAxis else Vector2.yAxis
					list = listAt(root, from, axis)
					if list then
						from, by, start = position, Vector2.zero, list.CanvasPosition
						shell.Veil.Active = true -- what is let go on must not count as clicked
						setScrolling(false) -- its bar may be under the laser
						hideTip()
					end
				end
				if list then
					local to, most = start - by * axis, list.AbsoluteCanvasSize - list.AbsoluteWindowSize
					list.CanvasPosition = Vector2.new(math.clamp(to.X, 0, math.max(0, most.X)), math.clamp(to.Y, 0, math.max(0, most.Y)))
					pulledAt = os.clock()
				end
			end,
			finish = function()
				shell.Veil.Active = false
				if list then
					pulledAt = os.clock()
				end
			end,
		}
	end

	-- Pressed with the mouse, a finger or a gamepad. after: see Gamepad.Add. outside: a gamepad reaches it there, too
	-- Roblox's main menu has sounds of its own
	local function playAt(object: GuiObject?, effect: string)
		local one = app
		local inside = one and object and (object:IsDescendantOf(one.window.Frame) or object:IsDescendantOf(one.ui.Content))
		if not (one and inside and one.ui.Sound(effect)) then
			sounds.Play(effect)
		end
	end
	local function onPress(button: TextButton, run: () -> (), adjust: ((by: number) -> ())?, after: GuiObject?, outside: boolean?)
		local function press()
			playAt(button, "Click") -- run may play something else instead
			run()
		end
		button.Activated:Connect(function()
			if os.clock() - pulledAt > 0.25 then
				press()
			end
		end)
		if outside or button:IsDescendantOf(drawer) then
			pad.Add({ object = button, press = press, adjust = adjust }, after)
		end
	end

	-- The small buttons in the header and on overlays. isOn: lights the ones that switch something.
	local function windowButton(button: TextButton, isOn: () -> boolean, click: () -> ()): () -> ()
		local hot = false
		local function paint()
			local clear = (specs.Card ~= nil or hasImage) and not hot and button:IsDescendantOf(shell.Header) -- lets what is behind it through
			button.BackgroundTransparency = if clear then 1 else 0
			put(button, "BackgroundColor3", if hot then "Hover" else "Card", Theme.Tween.Hover)
			put(button, "TextColor3", if isOn() then "Accent" elseif hot then "Text" else "Muted", Theme.Tween.Hover)
		end
		table.insert(painters, paint)
		onHover(button, function(value)
			hot = value
			paint()
		end)
		onPress(button, function()
			if os.clock() - draggedAt > 0.25 then
				click()
				paint()
			end
		end)
		return paint
	end

	local favorites = Favorites.New({
		saved = saved.favorites,
		sections = sections,
		together = function(tab)
			return query == "" and (currentTab == tab or columns() or not layout.Pages or beside(tab) ~= nil)
		end,
		focused = function()
			return pad.Focused()
		end,
		focus = function(within)
			pad.Focus(within)
		end,
		onHover = onHover,
		playSound = sounds.Play,
		destroyed = function()
			return destroyed
		end,
		arranged = function()
			for _, tab in tabs do
				tab.paint()
			end
		end,
		changed = function()
			queueSave()
			refresh() -- the tab's hint
		end,
	})

	-- Where one overlay is in VR in this game, or "": with the others
	local function placeOf(name: string): string
		local kept = saved.vrOverlays
		local way = kept[`{game.GameId}/{name}`] or kept[`/{name}`]
		return if table.find(ways, way) then way else ""
	end
	overlays = Overlays.New({
		gui = gui,
		container = shell.Overlays,
		guideX = shell.GuideX,
		guideY = shell.GuideY,
		saved = saved.overlays,
		look = saved.overlayLook,
		isOpen = function()
			return isOpen
		end,
		shows = function()
			return look.ShowOverlays
		end,
		way = function(name)
			local way = placeOf(name)
			return if way == "" then look.VROverlays else way
		end,
		layer = function(way)
			return board.Layer(way) or gui
		end,
		place = place,
		draggable = draggable,
		startDrag = startDrag,
		setAside = setAside,
		isPress = isPress,
		at = at,
		onHover = onHover,
		tip = tip,
		snaps = function()
			return look.SnapOverlays
		end,
		failure = failure,
		windowButton = windowButton,
		skin = skin,
		color = function(name)
			return (color :: any)[name]
		end,
		shades = shades,
		save = queueSave,
	})

	-- --- gamepad ---
	local applyLook: () -> ()
	local icons = Icons.New({
		look = look,
		changed = function()
			if not destroyed then
				applyLook()
			end
		end,
		skin = skin,
		toast = function(message, level)
			if not destroyed then
				messages.Toast(message, level)
			end
		end,
	})
	local drawBar = icons.Row(shell.Hints, Theme.Size.HintPicture)
	local seconds: { [GuiObject]: () -> Keys.Second? } = {} -- see Keys.Context
	local function second(): Keys.Second?
		local object = pad.Focused()
		if app and appWindow() then
			return app.ui.Hint("ButtonY")
		end
		local get = if object then seconds[object] else nil
		return if get then get() else nil
	end
	local function ignores(stick: Enum.KeyCode): boolean
		return Config.HasStick(look.IgnoreSticks, stick)
	end
	-- Instead of switching tabs
	local function gripsMove(): boolean
		return gamepad and look.GripMoves and board.Floats()
	end
	local gripped: InputObject?, also: InputObject? = nil, nil -- the grips that hold the panel in VR, in that order
	local movedWay: string? = nil -- they hold a window beside it, or the keyboard, or all
	local function drawHints()
		local hints: { Icons.Hint } = {}
		-- aim: a floating window only listens to it while it is in use, so it is dimmed the rest of the time
		local function hint(keys: string, does: string, aim: boolean)
			table.insert(hints, { keys = keys, does = does, faint = aim and not aimed() and not pad.Active() })
		end
		local onPad = pad.Active() or VR.On() -- there is no keyboard in VR, also not while one uses the laser
		if board.Held() then
			if gamepad and not ignores(Enum.KeyCode.Thumbstick1) then
				hint("Thumbstick1", "Tilt / turn", false)
			end
			if gamepad and not ignores(Enum.KeyCode.Thumbstick2) then
				hint("Thumbstick2", "Nearer / farther / tilt", false)
			end
			if gripped and not movedWay then
				hint("ButtonL1 + ButtonR1", "Stretch", false)
			end
			drawBar(hints)
			return
		end
		if onPad then
			if ignores(Enum.KeyCode.Thumbstick1) and VR.On() then -- nothing moves it: those controllers have no D-pad
				local scrolls = not ignores(Enum.KeyCode.Thumbstick2) and Config.HasStick(look.BlockSticks, Enum.KeyCode.Thumbstick2)
				hint(if scrolls then "Thumbstick2" else "Trigger + drag", "Scroll", true)
			else
				hint("DPad", "Move", true)
			end
			hint("ButtonA", "Select", true)
			local onY = second()
			if onY then
				hint("ButtonY", onY.does, true)
			end
			local onX = if app and appWindow() then app.ui.Hint("ButtonX") elseif favorites.Tab() then { does = "Favorite" } else nil
			if onX then
				hint("ButtonX", onX.does, true)
			end
		end
		if gripsMove() then
			hint("ButtonL1 / ButtonR1", "Hold to move", true)
		elseif #tabs > 1 and (onPad or options.TabKeys ~= false) then
			hint(if onPad then "ButtonL1 / ButtonR1" else "Q / E", "Switch tab", true)
		end
		hint(if onPad then "ButtonB" else "Esc", if onPad and messages.Staying() then "Clear message" else "Close", true)
		if onPad then
			if look.PadToggle ~= "None" then
				hint(string.gsub(VR.PadToggle(look.PadToggle), "%+", " + "), "Open / close", false)
			end
		elseif look.ToggleKey ~= "None" then
			hint(string.gsub(look.ToggleKey, "%+", " + "), "Open / close", false)
		end
		drawBar(hints)
	end
	pad = Gamepad.New({
		drawer = drawer,
		ring = shell.Ring,
		region = function(object)
			if object:IsDescendantOf(scroll) then
				return "Body"
			elseif object:IsDescendantOf(shell.Tabs) then
				return "Tabs"
			end
			return if object:IsDescendantOf(shell.Header) then "Header" else "Search"
		end,
		reveal = function(object)
			if object:IsDescendantOf(shell.Tabs) then
				reveal(shell.Tabs, object, if sideBar() then Vector2.yAxis else Vector2.xAxis, true)
				return
			end
			local up = object.Parent
			while appWindow() and up and up ~= gui do -- in lists in lists
				if up:IsA("ScrollingFrame") then
					reveal(up, object, if up.ScrollingDirection == Enum.ScrollingDirection.X then Vector2.xAxis else Vector2.yAxis, true)
				end
				up = up.Parent
			end
			for _, section in sections do
				if object:IsDescendantOf(section.card) then
					if columns() then
						reveal(scroll, section.pane, Vector2.xAxis, true)
						reveal(section.pane, object, Vector2.yAxis, true)
					else
						reveal(scroll, object, Vector2.yAxis, true)
					end
				end
			end
		end,
		tabsBeside = sideBar,
		tabsAllowed = function()
			return look.PadTabs
		end,
		covered = covered,
		changed = function()
			if not pad.Active() then
				arrange.Stop() -- the mouse or the keyboard took over
			end
			longText.Focus(pad.Focused())
			if app then
				app.ui.Focused(pad.Focused())
			end
			drawHints()
			paintFade()
			for _, paint in padPainters do
				paint()
			end
			if not destroyed then
				refresh() -- the Overlays tab has a button for a gamepad
			end
		end,
		moved = function() -- fades in from white, so the eye finds it
			playAt(pad.Focused(), "Hover")
			shell.Ring.BackgroundColor3 = Color3.new(1, 1, 1)
			put(shell.Ring, "BackgroundColor3", "Accent", Theme.Tween.Fade)
			longText.Focus(pad.Focused())
			if app then
				app.ui.Focused(pad.Focused())
			end
			drawHints()
		end,
	})

	arrange = Arrange.New({
		gui = gui,
		overlays = overlays,
		pad = pad,
		look = look,
		gamepad = gamepad,
		board = function()
			return board
		end,
		setAside = setAside,
		skin = skin,
		icons = icons,
		playSound = sounds.Play,
	})

	messages = Messages.New({
		gui = gui,
		toasts = shell.Toasts,
		pad = pad,
		look = look,
		skin = skin,
		hoverBox = hoverBox,
		onHover = onHover,
		destroyed = function()
			return destroyed
		end,
		asks = arrange.Stop,
		changed = drawHints,
		log = function(message, level)
			if logs then
				logs.Write(message, level)
			end
		end,
		playSound = sounds.Play,
	})
	local log = Logs.New({
		about = `{title}{if options.Version then ` v{options.Version}` else ""} · drawer-ui v{Config.Version}`,
		pad = pad,
		onPress = onPress,
		hoverBox = hoverBox,
		toast = messages.Toast,
	})
	logs = log
	for _, problem in early do
		log.Write(problem, "Error")
	end

	-- --- layout ---

	local function applyLayout()
		if slide then
			slide:Cancel() -- it may be heading for the old edge
		end
		gone = 0
		for _, tab in tabs do
			local current = currentTab
			if beside(tab.name) then
				gone += 1
			elseif current and beside(current) then
				currentTab = tab.name
			end
		end
		local size, space = Theme.Size, Theme.Space
		local full, floating = mine.full, layout.Mode == "Floating"
		local minimized = floating and mine.minimized and not full
		local edge = EDGES[layout.Edge]
		local across = edge.grow.X == 0

		-- the drawer, sized before scaling so that the scaled one fits the screen
		local scale, screen = look.Scale / 100, room()
		local low, high = reach()
		local width, height = (high.X - low.X) / scale, (high.Y - low.Y) / scale
		if not full and (floating or not across) then
			width = math.min(width, layout.Width)
		end
		local header = if status == "" then size.Header else size.StatusHeader
		if minimized then
			height = header
		elseif not full and (floating or across) then
			height = math.min(height, layout.Height)
		end
		shell.Scale.Scale = scale
		drawer.Size = UDim2.fromOffset(width, height)
		local parent: Instance = if floating and mine.fade then shell.Fader else gui
		-- It cuts off what goes past it. With the padding, places in it are still those in the root
		local around = if wide() then (VR.Wide - 1) / 2 else 0
		shell.Fader.Size, shell.Fader.Position = UDim2.fromScale(1 + 2 * around, 1 + 2 * around), UDim2.fromScale(-around, -around)
		local inset = UDim.new(around / (1 + 2 * around), 0)
		local inside = shell.FaderPadding
		inside.PaddingLeft, inside.PaddingRight, inside.PaddingTop, inside.PaddingBottom = inset, inset, inset, inset
		if drawer.Parent ~= parent then
			drawer.Parent = parent
		end
		if floating then
			local spot = if full then { x = low.X, y = low.Y } else spots().window
			place(drawer, spot or { x = screen.X, y = size.FloatTop }, spot == nil)
		else
			drawer.Position = edge.at - UDim2.fromOffset(0, edge.at.Y.Scale * (gui.AbsoluteSize.Y - screen.Y))
			placeMover()
		end
		showMover()
		drawer.AnchorPoint = restingAnchor()
		drawer.Visible = isOpen
		dim.Visible = isOpen and not floating and not board.Floats() -- not a dark board in the middle of the world
		dim.BackgroundTransparency = if dim.Visible and not aside then Theme.DimTransparency else 1
		local handleAt = spots().handle
		if handleAt then
			place(handle, handleAt)
		else
			handle.AnchorPoint = Vector2.new(1, 0)
			handle.Position = UDim2.new(1, -size.HandleMargin, 0, size.HandleMargin)
		end

		shell.Header.Size = UDim2.new(1, 0, 0, header)
		shell.Status.Text = status
		shell.Search.Position = UDim2.fromOffset(0, header)
		local top = header + shell.Search.Size.Y.Offset
		shell.Main.Position = UDim2.fromOffset(0, top)
		shell.Main.Size = UDim2.new(1, 0, 1, -(top + shell.Hints.Size.Y.Offset))
		shell.Main.Visible = not minimized
		shell.Hints.Visible = not minimized and shell.Hints.Size.Y.Offset > 0
		shell.Search.Visible = not minimized and options.Search == true
		-- overlays line up away from the drawer
		local overRight, overDown = layout.Edge == "Left" and not floating, layout.Edge == "Top" and not floating
		shell.OverlayList.HorizontalAlignment = if overRight then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
		shell.OverlayList.VerticalAlignment = if overDown then Enum.VerticalAlignment.Bottom else Enum.VerticalAlignment.Top
		shell.Minimize.Visible = floating and not full
		shell.Fade.Visible = floating
		local switch = paneSwitch() and not minimized
		shell.Panes.Visible = switch
		local buttons = if switch then 5 else 4
		local besides = size.CloseButton * buttons + space.Tiny * (buttons - 1) + space.Page + space.Row * 2
		shell.Title.Size = UDim2.new(1, -besides, 0, size.Header)
		shell.Corner.Visible = floating and not full and not minimized
		shell.Grip.Visible = not floating and not full
		shell.Grip.AnchorPoint = if across then Vector2.new(0, 0.5) else Vector2.new(0.5, 0)
		shell.Grip.Position = if across then UDim2.fromScale(0, edge.inner) else UDim2.fromScale(edge.inner, 0)
		shell.Grip.Size = if across then UDim2.new(1, 0, 0, size.Grip) else UDim2.new(0, size.Grip, 1, 0)
		shell.GripLine.AnchorPoint = Vector2.new(0.5, 0.5)
		shell.GripLine.Position = UDim2.fromScale(0.5, 0.5)
		shell.GripLine.Size = if across then UDim2.new(1, 0, 0, size.GripLine) else UDim2.new(0, size.GripLine, 1, 0)

		-- the tab bar takes one side of the drawer, the page the rest
		local side = layout.Tabs
		local upright = sideBar()
		local bar = barSize()
		local last = side == "Right" or side == "Bottom" -- the bar comes after the page
		local along = if last then 1 else 0
		shell.Tabs.Visible, shell.Divider.Visible = bar > 0, bar > 0
		if upright then
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(along, -along * bar, 0, 0), UDim2.new(0, bar, 1, 0)
			shell.Divider.Position = if last then UDim2.new(1, -bar, 0, 0) else UDim2.fromOffset(bar - 1, 0)
			shell.Divider.Size = UDim2.new(0, 1, 1, 0)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset((1 - along) * bar, 0), UDim2.new(1, -bar, 1, 0)
		else
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(0, 0, along, -along * bar), UDim2.new(1, 0, 0, bar)
			shell.Divider.Position = if last then UDim2.new(0, 0, 1, -bar) else UDim2.fromOffset(0, bar - 1)
			shell.Divider.Size = UDim2.new(1, 0, 0, 1)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset(0, (1 - along) * bar), UDim2.new(1, 0, 1, -bar)
		end
		local axis = if upright then "Y" else "X"
		shell.TabList.FillDirection = if upright then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
		shell.Tabs.ScrollingDirection = (Enum.ScrollingDirection :: any)[axis]
		shell.Tabs.AutomaticCanvasSize = (Enum.AutomaticSize :: any)[axis]

		-- panes side by side, or one column of cards
		local cols, fixed = columns(), layout.TabSize == "Fixed"
		if dashboard then
			dashboard.Arrange(drawer.Size, scale)
			placeApp()
		end
		following = cols and layout.Follow and not upright and gone == 0
		scroll.ScrollingDirection = if cols then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
		scroll.AutomaticCanvasSize = if cols then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
		shell.List.FillDirection = if cols then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		local above = #sections[1].slots > 0 -- controls above the tabs, with a pane of their own but no tab
		local panes = #tabs - gone + (if above then 1 else 0)
		local paneWidth = if not fixed
			then Config.Share(width - (if upright then bar else 0) - space.Page * 2, panes, space.Small, layout.PaneMin)
			else math.max(if following then layout.TabWidth else layout.PaneWidth, layout.PaneMin)

		-- tabs: under a following bar, the same widths, gaps and margins as the panes
		local margin = if following then space.Page else (size.TabBar - size.Tab.X) / 2
		local gap = if following then space.Small else space.Tiny
		shell.TabList.Padding = UDim.new(0, gap)
		shell.TabPadding.PaddingLeft = UDim.new(0, margin + (if following and above then paneWidth + gap else 0))
		shell.TabPadding.PaddingRight = UDim.new(0, margin)
		local length = if following
			then paneWidth
			elseif fixed then (if upright then layout.TabHeight else layout.TabWidth)
			else Config.Share(
				(if upright then height + shell.Main.Size.Y.Offset else width) - margin * 2,
				#tabs - gone,
				gap,
				if upright then size.Tab.Y else size.Tab.X
			)
		local tabSize = if upright then Vector2.new(bar - margin * 2, length) else Vector2.new(length, size.Tab.Y)
		local showName = layout.TabNames and (upright or length >= size.NameFits)
		favorites.Place()
		for _, section in sections do
			section.pane.Size = UDim2.new(0, paneWidth, 1, 0)
			local parent_ = beside(section.name) or (if cols then section.pane else scroll)
			if section.card.Parent ~= parent_ then
				section.card.Parent = parent_
			end
			section.fold()
		end
		for _, tab in tabs do
			tab.layout(tabSize, showName)
			tab.paint()
		end
		paintFade()
		drawHints()
		overlays.Layout()
		refresh()
	end

	-- --- resizing ---
	local function setSize(key: string, value: number)
		local limit = (Config.Limits :: any)[key]
		local clean = Config.CleanNumber(value, limit.Min, limit.Max, 1) :: number
		;(layout :: any)[key] = clean
		local record = records[`ui{key}`]
		if record then
			record.set(clean) -- so the slider in the Layout tab follows
		end
		mine.values[`ui{key}`] = clean
		queueSave()
	end

	-- grow: how many pixels wider and taller it gets for each pixel dragged right and down
	local function resizer(grip: GuiObject, grow: () -> Vector2)
		local pressedAt = -math.huge
		grip.InputBegan:Connect(function(input)
			if not isPress(input) then
				return
			end
			local by = grow()
			local function resize(newWidth: number, newHeight: number)
				together(function()
					if by.X ~= 0 then
						setSize("Width", newWidth)
					end
					if by.Y ~= 0 then
						setSize("Height", newHeight)
					end
				end)
				applyLayout()
			end
			if os.clock() - pressedAt < Theme.DoubleClick then
				resize(defaultLayout.Width, defaultLayout.Height)
				return
			end
			pressedAt = os.clock()
			if layout.Mode == "Floating" then
				spots().window = { x = drawer.Position.X.Offset, y = drawer.Position.Y.Offset } -- resizing must not move it
			end
			local from, start = at(input), drawer.Size
			startDrag(input, function(position)
				local moved = (position - from) / shell.Scale.Scale
				resize(start.X.Offset + moved.X * by.X, start.Y.Offset + moved.Y * by.Y)
			end)
		end)
	end

	-- --- open and close ---
	-- From the last tab picked. If its pane was scrolled out of sight, from the first or last one in sight.
	local function stepTab(by: number)
		if app and appWindow() then
			app.ui.Step(by)
			return
		end
		local at: number? = nil
		for index, tab in tabs do
			if tab.name == currentTab and (not columns() or inView(tab.pane)) then
				at = index
				break
			elseif columns() and inView(tab.pane) and (by > 0 or not at) then
				at = index
			end
		end
		for steps = 1, if at then #tabs - 1 else 0 do
			local tab = tabs[((at :: number) - 1 + by * steps) % #tabs + 1]
			if not beside(tab.name) then
				tab.select()
				return
			end
		end
	end

	local keys: Keys.Keys
	local keyboard: Keyboard.Keyboard
	-- Without a key it is the only way in for a mouse
	local function showHandle()
		if board.Floats() then -- there it would always be in view, and shots at what is behind it would hit it
			handle.Visible = not isOpen and (not gamepad or look.PadToggle == "None")
		else
			handle.Visible = not isOpen and (options.Handle ~= false or look.ToggleKey == "None")
		end
	end
	local holdCursor = Cursor.New()
	-- In VR an open panel can be out of sight. The game has its controls then.
	local holding = false
	local padWasOn: GuiObject? = nil
	local function holdInputs()
		local hold = isOpen and not board.Folded()
		if hold ~= holding then
			holding = hold
			stopScroll() -- the stick isn't heard any more
			holdCursor(hold)
			keys.Hold(hold)
		end
	end
	board = VR.Board({
		gui = screenGui,
		root = gui,
		solid = function()
			return isOpen or handle.Visible
		end,
		wide = function()
			return layout.Mode == "Floating" and drawer.Visible and not aside
		end,
		on = function(way, point)
			if way == VR.Keyboard then
				return keyboard.Covers(point)
			end
			return dashboard ~= nil and dashboard.Covers(way, point)
		end,
		shows = function(way)
			return dashboard ~= nil and dashboard.Shows(way)
		end,
		window = function(way)
			local size = if dashboard and way then dashboard.SizeOf(way) else nil
			return drawer.AbsolutePosition, size or drawer.AbsoluteSize
		end,
		covers = function(point)
			return Builder.Covers(gui, point) or Builder.Covers(drawer, point) or Builder.Covers(shell.Mover, point)
		end,
		how = function()
			return look.VROverlays
		end,
		size = function(key)
			return (look :: any)[key]
		end,
		resize = function(key, percent)
			local record = records[`ui{key}`]
			if record then
				record.set(percent or record.default)
			end
		end,
		look = look,
		still = function()
			return look.ReduceMotion or GuiService.ReducedMotionEnabled
		end,
		open = function()
			return isOpen
		end,
		worn = saved.worn,
		save = queueSave,
		dragging = function()
			return drag ~= nil
		end,
		drag = function(to)
			if drag then
				drag.move(to)
			end
		end,
		changed = function()
			if destroyed or not isOpen then
				return
			elseif board.Folded() then
				padWasOn = pad.Focused()
				pad.Stop()
			else
				local was = padWasOn
				padWasOn = nil
				if was and not pad.Active() then
					pad.Start()
					pad.Focus(was.Parent)
				end
			end
			holdInputs()
		end,
	})
	local function show(open: boolean)
		if destroyed then
			return
		elseif open == isOpen then
			if open and board.Folded() then
				board.Show(shell.Close)
			end
			return
		end
		isOpen = open
		saved.open = open
		queueSave()
		showHandle()
		showMover()
		if options.OnToggle then
			task.defer(call, "OnToggle", options.OnToggle, open) -- a window that reopens does so before CreateWindow has returned it
		end
		-- Reopened while still sliding out: carry on from there
		local midway = if drawer.Visible then drawer.AnchorPoint else nil
		local dimmed = if drawer.Visible then dim.BackgroundTransparency else 1
		if open then
			applyLayout() -- the screen may have changed size
			board.Show(shell.Close)
			board.Front()
			holdInputs()
			setScrolling(true)
		else
			endDrag()
			holdInputs()
			hideTip()
			messages.Cancel()
			pad.Stop()
			overlays.Layout()
			hovered = false
			for off, object in table.clone(hovers) do
				if object.Name == "Mover" or windowOf(object) then
					off()
				elseif object.Parent == nil then
					hovers[off] = nil -- destroyed under the mouse
				end
			end
			keyboard.Leave(drawer)
			if app then
				keyboard.Leave(app.ui.Content)
			end
			for _, side in sides() do
				keyboard.Leave(side.ui.Frame)
			end
			local typing = UserInputService:GetFocusedTextBox()
			if typing and windowOf(typing) then
				typing:ReleaseFocus()
			end
		end
		sounds.Play(if open then "Open" else "Close") -- after Cancel, which plays one too

		local floating, edge = layout.Mode == "Floating", EDGES[layout.Edge]
		if board.Floats() and not (look.ReduceMotion or GuiService.ReducedMotionEnabled) then
			local function ease(at: number): number
				return 1 - (1 - math.clamp(at, 0, 1)) ^ 3
			end
			if slide then
				slide:Cancel() -- it would move it too
			end
			drawer.AnchorPoint = restingAnchor()
			drawer.Visible = true
			shell.Mover.Visible = open and floating -- it would wait below an empty place for the drawer
			board.Animate(open, {
				seconds = if open then Theme.BoardOpens else Theme.BoardCloses,
				run = function(at)
					if floating then -- first the window, then what is in it
						shell.Veil.BackgroundTransparency = math.clamp(at * 2 - 1, 0, 1)
						return ease(at / 0.6)
					elseif not aside then
						drawer.AnchorPoint = edge.closed:Lerp(edge.open, ease(at))
					end
					return nil
				end,
				middle = function()
					local at, size = drawer.Position, drawer.Size
					return Vector2.new(at.X.Offset, at.Y.Offset) + Vector2.new(size.X.Offset, size.Y.Offset) * look.Scale / 200
				end,
				done = function()
					shell.Veil.BackgroundTransparency = 1
					drawer.Visible = isOpen
					showMover()
				end,
			})
			return
		end
		if floating then
			drawer.Visible = open
			if open then
				local full, from = shell.Scale.Scale, Theme.Size.BoxFrom
				shell.Scale.Scale = full * from
				drawer.AnchorPoint = Vector2.one * (from - 1) / (2 * from) -- it grows from its middle
				tween(drawer, Theme.Tween.Box, { AnchorPoint = restingAnchor() })
				slide = tween(shell.Scale, Theme.Tween.Box, { Scale = full })
				shell.Veil.BackgroundTransparency = 0
				tween(shell.Veil, Theme.Tween.Contents, { BackgroundTransparency = 1 })
			end
			return
		end
		if open then
			drawer.AnchorPoint = midway or edge.closed
			dim.BackgroundTransparency = dimmed
		end
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if open then Theme.DimTransparency else 1 })
		local sliding = tween(drawer, Theme.Tween.Slide, { AnchorPoint = if open then edge.open else edge.closed })
		slide = sliding
		sliding.Completed:Connect(function(state)
			-- An interrupted tween fires this too, as Cancelled
			if state == Enum.PlaybackState.Completed and not isOpen then
				drawer.Visible, dim.Visible = false, false
			end
		end)
	end

	local function moveBoard(input: InputObject, hand: Enum.UserCFrame?, way: string?)
		startDrag(input, function() end, function()
			board.Stretch(nil)
			board.Hold(false)
			drawHints()
		end)
		movedWay = way
		board.Hold(true, hand, way) -- after what startDrag ends
		drawHints()
	end
	-- Held with both hands: what they point at gets apart, and it grows as much, and goes along with them
	local function stretchBoard()
		local floating, grow = layout.Mode == "Floating", EDGES[layout.Edge].grow
		local start: { apart: Vector3, middle: Vector3, size: UDim2, at: UDim2 }? = nil
		board.Hold(false)
		board.Stretch(function(left, right)
			local apart, middle = (left - right):Abs(), (left + right) / 2
			local from = start
			if not from then
				start = { apart = apart, middle = middle, size = drawer.Size, at = drawer.Position }
				return
			end
			local scale = look.Scale / 100
			local by, moved = (apart - from.apart) / scale, middle - from.middle
			together(function()
				if floating or grow.X ~= 0 then
					setSize("Width", from.size.X.Offset + by.X)
				end
				if floating or grow.Y ~= 0 then
					setSize("Height", from.size.Y.Offset + by.Y)
				end
			end)
			applyLayout()
			if floating then -- its middle goes with that between the hands
				local more = from.size - drawer.Size -- as it is now, within its limits
				place(drawer, {
					x = from.at.X.Offset + moved.X + more.X.Offset * scale / 2,
					y = from.at.Y.Offset + moved.Y + more.Y.Offset * scale / 2,
				})
				spots().window = { x = drawer.Position.X.Offset, y = drawer.Position.Y.Offset }
			end
		end)
		drawHints()
	end

	keys = Keys.New({
		title = title,
		shared = shared_,
		look = look,
		gamepad = gamepad,
		tabKeys = options.TabKeys ~= false,
		pad = pad,
		arrange = arrange,
		moving = board.Held,
		push = board.Push,
		-- Held, it moves the panel like the bar below it
		grip = function(input, down)
			local by = gripped
			local holds = by ~= nil and drag ~= nil and drag.input == by
			if not down then
				if by and also and also.KeyCode == input.KeyCode then
					also = nil
					if holds then
						board.Stretch(nil)
						board.Hold(true, VR.HandOf(by.KeyCode), movedWay)
						drawHints()
					end
					return true
				elseif not by or by.KeyCode ~= input.KeyCode then
					return false
				end
				gripped, also = also, nil
				if holds then
					endDrag()
					if gripped then
						moveBoard(gripped, VR.HandOf(gripped.KeyCode), movedWay)
					end
				end
				return true
			elseif not gripsMove() then
				return false
			end
			local hand = VR.HandOf(input.KeyCode)
			local point = board.Aim(nil, hand)
			if by and holds and point and by.KeyCode ~= input.KeyCode then
				also = input
				if not movedWay and not mine.full and not (layout.Mode == "Floating" and mine.minimized) then
					stretchBoard()
				end
				return true
			end
			local way: string? = nil
			local on = point and (Builder.Covers(drawer, point) or Builder.Covers(shell.Mover, point))
			local beside_ = dashboard
			for _, side in if beside_ then beside_.Sides else {} do
				local there = board.Aim(side.way, hand)
				if there and beside_ and beside_.Covers(side.way, there) then
					on, way = true, side.way
				end
			end
			local onBar = board.Aim(VR.Bar, hand)
			if onBar and beside_ and beside_.Covers(VR.Bar, onBar) then
				on, way = true, VR.All
			end
			local typing = board.Aim(VR.Keyboard, hand)
			if typing and keyboard.Covers(typing) then -- in front of them
				on, way = true, VR.Keyboard
			end
			if not on and floats() and not pad.Active() then
				return false -- the game's, next to a window
			elseif not drag then
				gripped, also = input, nil
				moveBoard(input, hand, way)
			end
			return true
		end,
		scroll = scrollStick,
		isOpen = function()
			return isOpen and not board.Folded()
		end,
		show = show,
		floats = floats,
		aimed = aimed,
		at = at,
		typing = function()
			return keyboard.Active()
		end,
		onHandle = function(point)
			return handle.Visible and Builder.Covers(handle, point)
		end,
		asking = messages.Asking,
		cancel = messages.Cancel,
		clear = function()
			return messages.Clear() or appBack()
		end,
		stepTab = stepTab,
		hasFavorites = function()
			return if app and appWindow() then app.ui.Hint("ButtonX") ~= nil else favorites.Tab() ~= nil
		end,
		favorite = function()
			local onX = if app and appWindow() then app.ui.Hint("ButtonX") else nil
			if onX then
				task.spawn(onX.run)
			elseif not appWindow() then
				favorites.ToggleFocused()
			end
		end,
		second = second,
		focusTab = function()
			for _, tab in tabs do
				if tab.name == currentTab then
					pad.Focus(tab.card)
				end
			end
		end,
	})

	local function newMover(mover: TextButton, line: Frame, way: string?)
		onHover(mover, function(hot)
			put(line, "BackgroundColor3", if hot then "Accent" else "Muted", Theme.Tween.Hover)
		end)
		local pressedAt = -math.huge
		mover.InputBegan:Connect(function(input)
			if not isPress(input) then
				return
			elseif os.clock() - pressedAt < Theme.DoubleClick then
				pressedAt = -math.huge
				if way == VR.All or not (way or look.Dashboard) then
					board.Home()
				else
					board.Reset(way or VR.Panel)
				end
				return
			end
			pressedAt = os.clock()
			moveBoard(input, nil, way)
		end)
		if way == VR.Keyboard then
			return -- the menu, which has the tip, may be closed
		end
		tip(mover, if way == VR.All
			then "Hold the trigger to move all of it. Press twice to put it back in front of you."
			else `Hold the trigger to move it. Press twice to put it back{if way then " beside the menu" else ""}.`)
	end
	keyboard = Keyboard.New({
		title = title,
		shared = shared_,
		look = look,
		gamepad = gamepad,
		root = gui,
		board = board,
		keys = keys,
		icons = icons,
		skin = skin,
		put = put,
		onHover = onHover,
		mover = newMover,
		playSound = sounds.Play,
		toast = messages.Toast,
	})

	-- --- settings ---
	local shownImage = ""
	local function showImage()
		local wanted = look.BackgroundImage
		hasImage = wanted ~= ""
		shell.Image.Visible = hasImage
		shell.Image.ImageTransparency = 1 - look.BackgroundImageOpacity / 100
		shell.Image.ScaleType = if look.BackgroundImageFit == "Fill" then Enum.ScaleType.Crop else (Enum.ScaleType :: any)[look.BackgroundImageFit]
		if wanted == shownImage then
			return
		end
		shownImage = wanted
		if not hasImage then
			return
		end
		local contents = Images.Contents(wanted)
		shell.Image.Image = contents[1] or ""
		if #contents == 0 then
			messages.Toast(`There is no background image {Config.ImageFolder}/{wanted}`, "Warn")
		elseif #contents > 1 then
			task.spawn(function()
				for _, content in contents do
					if shownImage ~= wanted or destroyed then
						return
					end
					shell.Image.Image = content
					local loaded = true
					pcall(function() -- waits until it is there
						ContentProvider:PreloadAsync({ shell.Image }, function(_, status)
							loaded = status == Enum.AssetFetchStatus.Success
						end)
					end)
					if loaded then
						return
					end
				end
				if shownImage == wanted and not destroyed then
					messages.Toast(`The background image {wanted} didn't load. It may be private or removed, or its ID is of something else.`, "Warn")
				end
			end)
		end
	end
	-- While neither the script nor the user picked one: a window where it is separate from Roblox's menus
	local function usualMode()
		if options.Mode ~= nil or mine.values.uiMode ~= nil then
			return
		end
		local mode = if VR.On() and look.FloatInVR then "Floating" else "Drawer"
		layout.Mode, defaultLayout.Mode = mode, mode
		local record = records.uiMode
		if record then
			record.default = mode
			record.set(mode) -- so the Layout tab shows it
			mine.values.uiMode = nil -- that doesn't count as picking it
		end
	end
	function applyLook()
		usualMode()
		color = table.clone(Config.Palettes[look.Theme])
		color.Accent = look.Accent
		readSpecs()
		showImage()
		skin(gui)
		for _, entry in overlays.Entries do
			skin(entry.frame) -- in VR they are not in there
		end
		for _, paint in painters do
			paint()
		end
		shell.Ring.BackgroundTransparency = if look.PadFocus == "Fill" then Theme.PadTransparency else 1
		put(shell.RingStroke, "Color", if look.PadFocus == "Fill" then "Accent" else "Text")
		keys.Bind()
		board.Float(look.FloatInVR)
		keyboard.Paint()
		if dashboard then
			dashboard.Paint()
		end
		showHandle()
		applyLayout()
	end

	-- The headset was put on or off: the settings for that, like another profile
	local function useOwn()
		local now: Config.Own = if VR.On() then saved.vr else saved
		if now == mine then
			return
		end
		mine = now
		local values = now.values
		readSizes()
		for key, default in defaultSounds do
			if key ~= "SoundPack" and key ~= "OwnSounds" then -- see Reset
				local kept = values[`ui{key}`]
				soundSettings[key] = if type(kept) == type(default) then kept else default
			end
		end
		together(function()
			for flag, record in records do
				if isPanels(flag) and flag ~= "uiVROverlays" then
					local value = values[flag]
					if value == nil or not record.set(value) then
						record.set(record.default)
						values[flag] = value -- the default doesn't count as picking it
					end
				end
			end
		end)
		queueSave()
	end

	-- At once, but at most once a frame: dragging a color bar asks for it on every mouse movement
	local resting, again = false, false
	local function applyLookSoon()
		if resting then
			again = true
			return
		end
		resting = true
		applyLook()
		task.delay(0, function()
			resting = false
			if again and not destroyed then
				again = false
				applyLookSoon()
			end
		end)
	end

	-- --- input ---
	dim.Activated:Connect(function(input: InputObject?)
		-- Clicks go through overlays to here. They can't be buttons, or a pinned one would block the game.
		if not (input and overlays.Covers(input.Position)) and os.clock() - draggedAt > 0.25 then
			show(false)
		end
	end)
	local function windowSwitch(button: TextButton, key: string)
		windowButton(button, function()
			return (mine :: any)[key]
		end, function()
			local state = mine :: any
			state[key] = not state[key]
			queueSave()
			applyLayout()
		end)
	end
	newMover(shell.Mover, shell.MoverLine)
	tip(shell.Minimize, "Minimize")
	tip(shell.Fade, "Fade while the mouse is elsewhere")
	tip(shell.Panes, "Show the tabs side by side")
	tip(shell.Full, "Fullscreen")
	tip(shell.Close, "Close")
	windowSwitch(shell.Minimize, "minimized")
	windowSwitch(shell.Fade, "fade")
	local paintPanes = windowButton(shell.Panes, columns, function()
		mine.panes = not columns()
		queueSave()
		applyLayout()
	end)
	local lit = columns()
	table.insert(refreshers, function()
		if columns() ~= lit then -- also by fullscreen
			lit = columns()
			paintPanes()
		end
	end)
	windowSwitch(shell.Full, "full")
	local bar = Builder.Dashboard()
	for _, button in { shell.Close, bar.Close } do
		windowButton(button, function()
			return false
		end, function()
			show(false)
		end)
	end
	newMover(bar.Mover, bar.MoverLine, VR.All)
	local paintApps: { () -> () } = {}
	local function launch(name: string)
		if dashboard then
			dashboard.Launch(name)
		end
		if name == APP and app and not app.started then
			app.started = true
			app.ui.Go("Home")
		end
		mine.full, mine.minimized = false, false -- else there are no windows beside it
		queueSave()
		applyLayout()
		for _, paint in paintApps do
			paint()
		end
	end
	local besides = Dashboard.New({
		look = look,
		board = board,
		bar = bar,
		full = function()
			return mine.full
		end,
		skin = skin,
		tween = tween,
		covered = keyboard.Active,
	})
	dashboard = besides
	for _, side in besides.Sides do
		windowButton(side.ui.Close, function()
			return false
		end, function()
			if side.tab then
				launch(side.tab)
			end
		end)
		newMover(side.ui.Mover, side.ui.MoverLine, side.way)
	end
	handle.Activated:Connect(function()
		if os.clock() - draggedAt > 0.25 then
			show(true)
		end
	end)
	local on: GuiObject? = nil
	local function watchMouse(object: GuiObject)
		object.MouseEnter:Connect(function()
			on, hovered = object, true
			paintFade()
			drawHints()
		end)
		object.MouseLeave:Connect(function()
			if on == object then -- else it is on the next one already
				hovered = false
				paintFade()
				drawHints()
			end
		end)
	end
	for _, object in { drawer, besides.Sides[1].ui.Frame, besides.Sides[2].ui.Frame } :: { GuiObject } do
		watchMouse(object)
	end
	resizer(shell.Grip, function()
		return EDGES[layout.Edge].grow
	end)
	resizer(shell.Corner, function()
		return Vector2.one
	end)
	onHover(shell.Grip, function(hot)
		tween(shell.GripLine, Theme.Tween.Hover, { BackgroundTransparency = if hot then 0 else 1 })
	end)
	draggable(handle, handle, function()
		return true
	end, function(point)
		spots().handle = point
	end)
	draggable(shell.Header, drawer, function()
		return layout.Mode == "Floating" and not mine.full
	end, function(point)
		spots().window = point
	end)
	hoverBox(handle)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)

	local connections = {
		VRService:GetPropertyChangedSignal("VREnabled"):Connect(function()
			useOwn()
			applyLook() -- other buttons open it, with other names
			holdInputs()
		end),
		UserInputService.InputBegan:Connect(function(input)
			if isCtrl(input) and isOpen and columns() then
				setScrolling(false) -- Ctrl + wheel goes sideways, so the pane under the mouse must hold still
			elseif isPress(input) and VR.On() and isOpen and not drag and not messages.Asking() and not arrange.Active() and not keyboard.Over(input) then
				startPull(input) -- a slider that is pressed too takes over
			end
		end),
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				mouseAt = input.Position
			end
			if drag and not board.Floats() and isDragInput(input, Enum.UserInputType.MouseMovement) then
				drag.move(input.Position)
			elseif input.UserInputType == Enum.UserInputType.MouseWheel and isOpen and hovered and columns() then
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
					scroll.CanvasPosition -= Vector2.new(input.Position.Z * Theme.WheelStep, 0)
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if isDragInput(input, Enum.UserInputType.MouseButton1) then
				endDrag()
			end
			if isCtrl(input) and not drag then
				setScrolling(true)
			end
		end),
		UserInputService.TextBoxFocusReleased:Connect(paintFade),
		-- Roblox keeps Escape for its own menu and scripts can't take it over, so close when that menu opens
		GuiService.MenuOpened:Connect(function()
			if messages.Cancel() then
				return
			elseif aimed() or board.Floats() then -- it would be in front of Roblox's menu there
				show(false)
			else
				keys.StopRecording(nil)
			end
		end),
	}

	local teleports = AutoLoad.Watch(options.AutoLoad, function()
		return look.RunAgain
	end, saveWaiting)
	if teleports then
		table.insert(connections, teleports)
	end

	local window = {} :: any

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		saveWaiting() -- first: a script that switches its controls off in OnDestroy doesn't mean the user's settings
		messages.Cancel()
		keyboard.Destroy()
		if app then
			app.ui.Destroy()
		end
		if dashboard then
			dashboard.Destroy()
		end
		keys.Destroy()
		if options.OnDestroy then
			task.spawn(options.OnDestroy)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		pad.Stop()
		holdCursor(false)
		overlays.Destroy()
		shades.Destroy()
		if windows[title] == window then
			windows[title] = nil :: any
		end
		board.Destroy() -- before the next one: it puts the root back
		screenGui:Destroy() -- also disconnects everything connected to its descendants
	end
	screenGui.Destroying:Connect(destroy)

	-- --- tabs ---
	local function applySearch()
		local any = false
		favorites.Place()
		for _, section in sections do
			section.fold()
			any = any or (section.hit and not beside(section.name))
		end
		for _, tab in tabs do
			tab.paint()
		end
		shell.NoMatches.Visible = query ~= "" and not any
		scroll.CanvasPosition = Vector2.zero
	end
	local function search(text: string)
		local new = string.lower(string.match(text, "^%s*(.-)%s*$") :: string)
		if new ~= query then
			query = new
			applySearch()
		end
	end
	if options.Search then
		hoverBox(shell.Query)
		shell.Query:GetPropertyChangedSignal("Text"):Connect(function()
			search(shell.Query.Text)
		end)
		pad.Add({
			object = shell.Query,
			press = function()
				shell.Query:CaptureFocus()
			end,
		})
	end

	local jumping = false -- a tab click is scrolling the list: the tab stays lit even if its section can't reach the top
	local function light(name: string)
		if currentTab ~= name then
			local before = currentTab
			currentTab = name
			local starred = favorites.Tab()
			if starred and (name == starred or before == starred) and layout.Pages and not columns() then
				favorites.Arrange()
			end
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	local function paintTabs()
		if columns() then -- the lit tabs are the panes in sight
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(paintTabs)
	scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(paintTabs)
	shell.Tabs:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			scroll.CanvasPosition = shell.Tabs.CanvasPosition
		end
	end)
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			shell.Tabs.CanvasPosition = scroll.CanvasPosition
		end
		if columns() then
			paintTabs()
			return
		end
		if layout.Pages or jumping or query ~= "" then
			return
		end
		local at = tabs[1]
		for _, tab in tabs do
			if not beside(tab.name) and tab.card.AbsolutePosition.Y <= scroll.AbsolutePosition.Y + Theme.Size.Control then
				at = tab
			end
		end
		if at then
			light(at.name)
		end
	end)

	local function foldSlots(slots: { Slot }, open: boolean, all: boolean): boolean
		local hit = false
		for _, slot in slots do
			local match = all or string.find(slot.text, query, 1, true) ~= nil
			if slot.group then
				match = slot.group(match) or match
			end
			match = match and not slot.hidden
			if slot.away then
				favorites.Show(slot)
			else
				slot.root.Visible = open and match
			end
			hit = hit or match
		end
		return hit
	end
	-- Shows a section's slots: all of them, or the ones the search found, or none while it is collapsed
	local function newSection(name: string, ui: Builder.Card, expanded: () -> boolean): Section
		local section: Section
		section = {
			name = name,
			expanded = expanded,
			card = ui.Card,
			pane = ui.Pane,
			slots = {},
			hit = false,
			fold = function()
				local all = query == "" or beside(name) ~= nil or string.find(string.lower(name), query, 1, true) ~= nil -- its name matches
				section.hit = foldSlots(section.slots, query ~= "" or expanded(), all)
			end,
		}
		skin(ui.Card)
		skin(ui.Pane)
		ui.Card.Parent = scroll
		ui.Pane.Parent = scroll
		table.insert(sections, section)
		return section
	end

	-- Puts controls into a card, or side by side into a row. outer: the row's own slot. group: that of the group they are in.
	local function mounter(parent: Frame, section: { slots: { Slot }, fold: () -> () }?, outer: Slot?, group: Slot?): Mount
		local count = 1 -- a card's heading is 1
		return function(row: GuiObject, o: Common, text: string?): Slot
			count += 1
			local info = o.Info
			local name = if info then row:FindFirstChild("Label", true) else nil
			if name and name:IsA("TextLabel") then
				name.Text ..= "  (i)" -- before skin, which can turn the text into rich text
			end
			local slot = Builder.Slot(row, outer ~= nil, count == 2)
			slot.Root.LayoutOrder = count
			slot.Root.Parent = parent
			skin(slot.Root)
			covered[slot.Root] = slot.Cover
			local searched = string.lower(text or row.Name)
			local entry: Slot = outer or {
				root = slot.Root,
				cover = slot.Cover,
				text = searched,
				within = group,
				home = parent,
				order = count,
			}
			if outer then
				outer.text ..= `\n{searched}` -- the search shows or hides the whole row
			elseif section then
				table.insert(section.slots, entry)
				section.fold() -- it may be collapsed
			end
			-- on: what the option says now. It counts as failed if its function did.
			local function watch(option: string, gate: Gate?, apply: (on: boolean, failed: boolean) -> ())
				local failed = failure(`the {option} function of "{row.Name}"`)
				local function update()
					local on, problem = isOff(gate)
					apply(on, problem ~= nil)
					if problem then
						failed(problem)
					end
				end
				update()
				if type(gate) == "function" then
					table.insert(refreshers, update)
				end
			end
			watch("Disabled", o.Disabled, function(on)
				slot.Cover.Visible = on
				if not outer then
					entry.off = on
					for _, other in favorites.Away do -- it may be the group of one of these
						favorites.Show(other)
					end
				end
			end)
			watch("Hidden", o.Hidden, function(on, failed)
				local hidden = on and not failed
				if outer then
					slot.Root.Visible = not hidden
				elseif (entry.hidden == true) ~= hidden then
					entry.hidden = hidden
					if section then
						section.fold()
					end
				end
			end)
			if info then
				tip(slot.Root, info)
			end
			favorites.ArrangeSoon()
			return entry
		end
	end

	local groups: { [string]: boolean } = {} -- the names they are saved under
	-- path: the tab, and the groups in it. fold: of the whole section. Both nil in a row.
	local function controls(mount: Mount, path: string?, fold: (() -> ())?): Controls
		-- The value behind a control. clean: the value if it fits the control, else nil. paint: show it.
		local function bind<T>(
			controlName: string,
			default: T,
			flag: string?,
			callback: ((value: T) -> ())?,
			clean: (value: any) -> T?,
			paint: (value: T) -> ()
		): Element<T>
			local first = clean(default)
			assert(first ~= nil, `DrawerUI: "{controlName}" has a Default that doesn't fit it`)
			local value: T = first :: any
			local function set(raw: any): boolean
				local new = clean(raw)
				if new ~= nil and not Config.Same(new, value) then
					value = new :: any
					if flag then
						valuesFor(flag)[flag] = Config.Encode(new)
						queueSave()
					end
					local function announce()
						if callback then
							call(`the Callback of "{controlName}"`, callback :: any, Config.Copy(value))
						end
						if options.OnChange then
							call("OnChange", options.OnChange, flag or controlName, Config.Copy(value))
						end
					end
					if batch then
						table.insert(batch, announce)
					else
						announce()
						refresh()
					end
				end
				paint(value) -- also when nothing changed: a text box may show something that was rejected
				return new ~= nil
			end
			local function get(): T
				return Config.Copy(value) -- a script may change the list it gets
			end
			if flag then
				assert(not records[flag], `DrawerUI: Flag "{flag}" is used twice`)
				records[flag] = { get = get, set = set, default = first }
				local restored = clean(valuesFor(flag)[flag])
				if restored ~= nil and not Config.Same(restored, value) then
					value = restored :: any
					if callback then
						task.defer(call, `the Callback of "{controlName}"`, callback :: any, get())
					end
				end
			end
			paint(value)
			table.insert(painters, function()
				paint(value)
			end)
			return {
				Get = function(_: any): T
					return get()
				end,
				Set = function(_: any, raw: T)
					set(raw)
				end,
			}
		end

		-- How a slider shows a number
		local function numberText(name: string, format: ((value: number) -> string)?, suffix: string?): (value: number) -> string
			local failed = failure(`the Format function of "{name}"`)
			return function(value)
				local ok, text = pcall(format or function()
					return `{value}{suffix or ""}`
				end, value)
				if not ok then
					failed(text)
				end
				return if ok then tostring(text) else tostring(value)
			end
		end
		-- How far one press on a gamepad moves a slider
		local function padStep(o: { Min: number, Max: number, Increment: number? }): number
			local increment = o.Increment or 1
			return if increment == 0 then (o.Max - o.Min) / 100 else increment
		end
		-- Dragging along a slider's bar. move gets 0 to 1.
		local function dragBar(bar: Builder.Bar, move: (alpha: number) -> (), finish: (() -> ())?)
			local function moveTo(position: Vector3)
				move(math.clamp((position.X - bar.Hit.AbsolutePosition.X) / bar.Hit.AbsoluteSize.X, 0, 1))
			end
			bar.Hit.InputBegan:Connect(function(input)
				if isPress(input) then
					startDrag(input, moveTo, finish)
					moveTo(at(input))
				end
			end)
		end
		local function paintBar(bar: Builder.Bar, alpha: number)
			bar.Fill.Size = UDim2.fromScale(alpha, 1)
			bar.Thumb.Position = UDim2.fromScale(alpha, 0.5)
		end

		-- Three bars and a hex box that edit one color. Returns a function that shows it.
		-- The bars are only made once the picker is opened: most never are.
		local function bindPicker(
			picker: Frame,
			box: TextBox,
			get: () -> Color3,
			set: (value: Color3) -> ()
		): () -> ()
			local bars: { Builder.Bar } = {}
			local hsv = { 0, 0, 0 } -- kept: a grey has no hue, so it can't be read back from the color
			local function paint()
				local value = get()
				if Color3.fromHSV(hsv[1], hsv[2], hsv[3]) ~= value then
					hsv = { value:ToHSV() }
				end
				for index, bar in bars do
					paintBar(bar, hsv[index])
				end
				box.Text = Config.Encode(value)
			end
			local opened: RBXScriptConnection
			opened = picker:GetPropertyChangedSignal("Visible"):Connect(function()
				opened:Disconnect()
				bars = Builder.PickerBars(picker)
				skin(picker)
				for index, bar in bars do
					local function change(alpha: number)
						sounds.Play("Slide")
						hsv[index] = math.clamp(alpha, 0, 1)
						set(Color3.fromHSV(hsv[1], hsv[2], hsv[3]))
					end
					dragBar(bar, change)
					pad.Add({
						object = bar.Hit,
						adjust = function(by)
							change(hsv[index] + by * 0.02)
						end,
					})
				end
				paint()
			end)
			box.FocusLost:Connect(function()
				set(Config.CleanColor(box.Text) or get())
				paint()
			end)
			hoverBox(box)
			return paint
		end

		-- ownsRow: nothing else in its row can be pressed, so a gamepad stops on the row
		local function bindSlider(o: SliderOptions, ui: Builder.Slider, show_: (value: number) -> string, ownsRow: boolean): Element<number>
			local increment = o.Increment or 1
			local presets = o.Presets or {}
			local lights: { (lit: boolean) -> () } = {}
			for index, chip in ui.Presets do
				lights[index] = hoverBox(chip)
			end
			local editing = false
			local function clean(raw: any): number?
				return Config.CleanNumber(raw, o.Min, o.Max, increment)
			end
			local function paint(value: number)
				paintBar(ui.Bar, (value - o.Min) / (o.Max - o.Min))
				-- Plain while it is edited: "1.5k" or "50%" can't be read back
				ui.Value.Text = if editing then tostring(value) else show_(value)
				for index, light in lights do
					light(presets[index] == value)
				end
			end
			local element = bind(o.Name, o.Default or o.Min, o.Flag, o.Callback, clean, paint)
			local function pick(value: number)
				local before = element:Get()
				element:Set(value)
				if o.Picked and element:Get() ~= before then
					o.Picked()
				end
			end
			local waiting: number? = nil -- Live = false: where the slider is while it is held
			local function apply()
				if waiting then
					pick(waiting)
					waiting = nil
				end
			end
			local function moveTo(raw: number)
				local value = clean(raw) :: number
				if value ~= (waiting or element:Get()) then
					sounds.Play("Slide")
				end
				if o.Live == false then
					waiting = value
					paint(value)
				else
					element:Set(value)
				end
			end
			dragBar(ui.Bar, function(alpha)
				moveTo(o.Min + alpha * (o.Max - o.Min))
			end, apply)
			pad.Add({
				object = if ownsRow then ui.Row else ui.Bar.Hit,
				press = function() -- to type the number
					ui.Value:CaptureFocus()
				end,
				adjust = function(by)
					moveTo((waiting or element:Get()) + by * padStep(o :: any))
				end,
				release = apply,
			})
			for index, chip in ui.Presets do
				onPress(chip, function()
					element:Set(presets[index])
				end)
			end
			ui.Value.Focused:Connect(function()
				editing = true
				paint(element:Get())
			end)
			ui.Value.FocusLost:Connect(function()
				editing = false
				local typed = string.match(ui.Value.Text, "-?%d*%.?%d+")
				pick(tonumber(typed) or element:Get())
			end)
			hoverBox(ui.Value)
			return element
		end

		local tab: Controls = {
			AddToggle = function(_: any, o: ToggleOptions)
				local ui = Builder.Toggle(o.Name)
				mount(ui.Row, o)
				local inset = (Theme.Size.Switch.Y - Theme.Size.Knob) / 2
				local onX = Theme.Size.Switch.X - Theme.Size.Knob - inset
				local element = bind(o.Name, o.Default == true, o.Flag, o.Callback, Config.CleanBoolean, function(on: boolean)
					put(ui.Track, "BackgroundColor3", if on then "Accent" else "Track", Theme.Tween.Hover)
					tween(ui.Knob, Theme.Tween.Hover, {
						Position = UDim2.new(0, if on then onX else inset, 0.5, 0),
						BackgroundColor3 = if on then color.OnAccent else color.Text,
					})
				end)
				onPress(ui.Row, function()
					sounds.Play(if element:Get() then "Off" else "On")
					element:Set(not element:Get())
				end)
				hoverRow(ui.Row)
				return element
			end,

			AddSlider = function(_: any, o: SliderOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local show_ = numberText(o.Name, o.Format, o.Suffix)
				local presets = o.Presets or {}
				local texts: { string } = {}
				for index, preset in presets do
					texts[index] = show_(preset)
				end
				local ui = Builder.Slider(o.Name, texts)
				mount(ui.Row, o)
				local element = bindSlider(o, ui, show_, #presets == 0)
				hoverRow(ui.Row)
				return element
			end,

			AddRangeSlider = function(_: any, o: RangeOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local increment = o.Increment or 1
				local show_ = numberText(o.Name, o.Format, o.Suffix)
				local ui = Builder.Range(o.Name)
				mount(ui.Row, o)
				local editing = { false, false }
				local active = 1 -- the end a gamepad changes
				local function alphaOf(value: number): number
					return (value - o.Min) / (o.Max - o.Min)
				end
				local function clean(raw: any): number?
					return Config.CleanNumber(raw, o.Min, o.Max, increment)
				end
				local function paint(range: { number })
					local low, high = alphaOf(range[1]), alphaOf(range[2])
					ui.Bar.Fill.Position, ui.Bar.Fill.Size = UDim2.fromScale(low, 0), UDim2.fromScale(high - low, 1)
					for index, thumb in ui.Thumbs do
						thumb.Position = UDim2.fromScale(alphaOf(range[index]), 0.5)
						thumb.BackgroundTransparency = if pad.Active() and index ~= active then 0.6 else 0
						ui.Values[index].Text = if editing[index] then tostring(range[index]) else show_(range[index])
					end
				end
				local element = bind(o.Name, o.Default or { o.Min, o.Max }, o.Flag, o.Callback, function(raw: any): { number }?
					return Config.CleanRange(raw, o.Min, o.Max, increment)
				end, paint)
				local waiting: { number }? = nil -- Live = false: where it is while it is held
				local function current(): { number }
					return waiting or element:Get()
				end
				local function repaint()
					paint(current())
				end
				table.insert(padPainters, repaint)
				local function apply()
					if waiting then
						element:Set(waiting)
						waiting = nil
					end
				end
				-- One end stops at the other
				local function moveEnd(index: number, value: number)
					local range = table.clone(current())
					range[index] = if index == 1 then math.min(value, range[2]) else math.max(value, range[1])
					if range[index] ~= current()[index] then
						sounds.Play("Slide")
					end
					if o.Live == false then
						waiting = range
						paint(range)
					else
						element:Set(range)
					end
				end
				local grabbed: number? = nil
				dragBar(ui.Bar, function(alpha)
					local value = clean(o.Min + alpha * (o.Max - o.Min)) :: number
					local low, high = current()[1], current()[2]
					local index = grabbed
					if not index then
						if low == high then
							if value == low then
								return -- on top of each other: which one it is shows when it moves
							end
							index = if value < low then 1 else 2
						else
							index = if alpha - alphaOf(low) <= alphaOf(high) - alpha then 1 else 2
						end
						grabbed, active = index, index :: number
					end
					moveEnd(index :: number, value)
				end, function()
					grabbed = nil
					apply()
				end)
				pad.Add({
					object = ui.Row,
					press = function()
						sounds.Play("Click")
						apply()
						active = 3 - active
						repaint()
					end,
					adjust = function(by)
						moveEnd(active, clean(current()[active] + by * padStep(o :: any)) :: number)
					end,
					release = apply,
				})
				for index, box in ui.Values do
					box.Focused:Connect(function()
						editing[index] = true
						repaint()
					end)
					box.FocusLost:Connect(function()
						editing[index] = false
						local typed = tonumber((string.match(box.Text, "-?%d*%.?%d+")))
						moveEnd(index, clean(typed) or current()[index])
						apply()
						repaint()
					end)
					hoverBox(box)
				end
				if gamepad and not o.Info then
					tip(ui.Row, "On a gamepad, A switches between the two ends.")
				end
				hoverRow(ui.Row)
				return element
			end,

			AddColorPicker = function(_: any, o: ColorOptions)
				local ui = Builder.Color(o.Name)
				mount(ui.Row, o)
				local element: Element<Color3>
				local current = o.Default or look.Accent
				local paint = bindPicker(ui.Picker, ui.Value, function()
					return current
				end, function(value)
					element:Set(value)
				end)
				element = bind(o.Name, current, o.Flag, o.Callback, Config.CleanColor, function(value: Color3)
					current = value
					paint()
					ui.Swatch.BackgroundColor3 = value
				end)
				onPress(ui.Swatch, function()
					ui.Picker.Visible = not ui.Picker.Visible
				end)
				hoverRow(ui.Row)
				return element
			end,

			AddPalette = function(_: any, o: PaletteOptions)
				local ui = Builder.Palette(o.Name)
				mount(ui.Row, o)
				local max = o.Max or 12
				local element: Element<{ Color3 }>
				local colors: { Color3 } = {}
				local swatches: { TextButton } = {}
				local open: number? = nil -- the swatch being edited
				local paintPicker: () -> ()
				local function remove(index: number)
					local new = table.clone(colors)
					table.remove(new, index)
					open = nil
					element:Set(new)
				end
				local function paint()
					while #swatches > #colors do
						(table.remove(swatches) :: TextButton):Destroy()
					end
					while #swatches < #colors do
						local index = #swatches + 1
						local swatch, delete = Builder.Swatch()
						swatch.LayoutOrder = index
						swatch.Parent = ui.Swatches
						skin(swatch)
						table.insert(swatches, swatch)
						onPress(swatch, function()
							open = if open == index then nil else index
							paint()
						end)
						onHover(swatch, function(over)
							delete.Visible = over
						end)
						delete.Activated:Connect(function()
							sounds.Play("Click")
							remove(index)
						end)
					end
					if open and open > #colors then
						open = nil
					end
					for index, swatch in swatches do
						swatch.BackgroundColor3 = colors[index]
						put(swatch:FindFirstChildOfClass("UIStroke"), "Color", if index == open then "Accent" else "Border")
					end
					ui.Add.Visible = #colors < max
					ui.Picker.Visible = open ~= nil
					if open then
						paintPicker()
					end
				end
				paintPicker = bindPicker(ui.Picker, ui.Value, function()
					return colors[open or 1] or Color3.new()
				end, function(value)
					local new = table.clone(colors)
					new[open or 1] = value
					element:Set(new)
				end)
				element = bind(o.Name, o.Default or {}, o.Flag, o.Callback, function(raw: any): { Color3 }?
					return Config.CleanColors(raw, max)
				end, function(value: { Color3 })
					colors = value
					paint()
				end)
				onPress(ui.Add, function()
					local new = table.clone(colors)
					table.insert(new, new[#new] or look.Accent)
					open = #new
					element:Set(new)
				end)
				onPress(ui.Remove, function()
					remove(open or #colors)
				end)
				hoverBox(ui.Add)
				hoverBox(ui.Remove)
				hoverRow(ui.Row)
				return element
			end,

			AddKeybind = function(_: any, o: KeybindOptions)
				local ui = Builder.Keybind(o.Name)
				mount(ui.Row, o)
				local lightKey = hoverBox(ui.Button)
				local panel = o.Panel
				-- One box for both: the gamepad's buttons while one is used, else the key
				local keyText, padText = "", ""
				local drawKeys = icons.Row(ui.Pictures, Theme.Size.HintPicture)
				local recording = false
				local function paint()
					local onPad = pad.Active() or VR.On()
					local padCombo = if panel then VR.PadToggle(padText) else padText
					local combo = if onPad then padCombo else keyText
					local pictures = not recording and drawKeys({ { keys = string.gsub(combo, "%+", " + ") } })
					ui.Pictures.Visible = pictures
					if not recording then
						ui.Button.Text = if pictures then "" elseif onPad then icons.Say(padCombo) else keyText
					end
				end
				table.insert(padPainters, paint)
				local element = bind(
					o.Name,
					(o.Default or "None") :: string,
					o.Flag,
					o.Callback,
					if panel then Config.CleanKey else Config.CleanShortcut,
					function(combo: string)
						keyText = combo
						paint()
					end
				)
				local padElement: Element<string>? = nil
				if gamepad then
					padElement = bind(
						`{o.Name} (gamepad)`,
						(if panel then panel.Default else o.Pad or "None") :: string,
						if panel then panel.Flag elseif o.Flag then `{o.Flag}.pad` else nil,
						if panel then panel.Callback else nil,
						function(raw: any): string?
							return Config.CleanPadKey(raw, panel == nil)
						end,
						function(combo: string)
							padText = combo
							paint()
						end
					)
				end
				onPress(ui.Button, function()
					if keys.RecordClick() then
						return
					end
					keys.StopRecording(nil)
					local onPad = padElement ~= nil and (pad.Active() or VR.On())
					local target = if onPad then padElement :: Element<string> else element
					recording = true
					paint()
					ui.Button.Text = if onPad then "Press buttons…" else "Press a key…" -- Backspace clears it
					lightKey(true)
					keys.Record(if onPad then "Pad" elseif panel then "Keys" else nil, ui.Button, function(combo: string?)
						lightKey(false)
						recording = false
						target:Set(combo or target:Get())
						drawHints()
					end)
					drawHints()
				end)
				if padElement and not panel then -- without the panel's own, a gamepad couldn't open it any more
					local shortcut = padElement
					seconds[ui.Button] = function(): Keys.Second?
						if recording or shortcut:Get() == "None" then
							return nil
						end
						return {
							does = "Remove",
							run = function()
								sounds.Play("Click")
								shortcut:Set("None")
								drawHints()
							end,
						}
					end
				end
				local held: { Keys.Key }? = nil
				if not panel then
					keys.Add({
						get = function()
							return element:Get()
						end,
						getPad = function()
							return if padElement then padElement:Get() else "None"
						end,
						press = function(down: { Keys.Key })
							if not isOff(o.Disabled) then
								held = down
								if o.Pressed then
									call(`Pressed of "{o.Name}"`, o.Pressed)
								end
							end
						end,
						release = function(key: Keys.Key?)
							if held and (key == nil or table.find(held, key :: any)) then
								held = nil
								if o.Released then
									call(`Released of "{o.Name}"`, o.Released)
								end
							end
						end,
					})
				end
				if not o.Info then
					local takes = if panel then "a key combination." else "a key combination or a mouse button. For the left one, click the box again."
					local text = `Click, then press {takes} Backspace clears it.`
					if gamepad then
						text ..= " While you use a gamepad, this is its button instead: one, or several pressed together."
						if not panel then
							text ..= " Y or Triangle removes it."
						end
						if panel then
							text ..= " A button the panel uses, such as A or the D-pad, only works together with another."
						end
					end
					tip(ui.Row, text)
				end
				hoverRow(ui.Row)
				return {
					Get = element.Get,
					Set = element.Set,
					IsHeld = function(_: any): boolean
						return held ~= nil and not isOff(o.Disabled)
					end,
				}
			end,

			AddDropdown = function(_: any, o: DropdownOptions)
				local choices = Config.Choices(o.Options, o.Placeholder)
				assert(#choices > 0, `DrawerUI: "{o.Name}" has no Options`)
				local current = 1
				local ui = Builder.Dropdown(o.Name, o.Slider ~= nil)
				local preview = o.Preview
				-- on: what a gamepad can be on for it
				local function addPreview(speaker: TextButton, on: { GuiObject }, value: () -> any)
					local function run()
						if preview then
							preview(value())
						end
					end
					speaker.Activated:Connect(run)
					hoverBox(speaker)
					for _, object in on do
						seconds[object] = function(): Keys.Second?
							return { does = "Play sound", run = run }
						end
					end
				end
				if ui.Label then
					longText.Watch(ui.Label, ui.Row)
				end
				if ui.Slider and ui.Speaker then
					addPreview(ui.Speaker, { ui.Button, ui.Slider.Bar.Hit }, function()
						return choices[current].value
					end)
				end
				mount(ui.Row, o)
				local side = o.Slider
				local slider = if side and ui.Slider then bindSlider(side, ui.Slider, numberText(side.Name, side.Format, side.Suffix), false) else nil
				local buttons: { TextButton } = {}
				local lights: { (lit: boolean) -> () } = {}
				local function paintButton()
					ui.Button.Text = `{choices[current].text}  {if ui.Menu.Visible then "▲" else "▼"}`
				end
				local function clean(raw: any): any
					if o.Stays and Config.CleanChoice(raw, choices) == nil and o.Stays(raw) then
						table.insert(choices, { value = raw, text = tostring(raw) })
					end
					return Config.CleanChoice(raw, choices)
				end
				local first = if o.Default == nil then choices[1].value else o.Default
				local element = bind(o.Name, first, o.Flag, o.Callback, clean, function(value: any)
					for index, choice in choices do
						if choice.value == value then
							current = index
						end
					end
					paintButton()
					for index, light in lights do
						light(index == current)
					end
				end)
				local setMenu: (visible: boolean) -> ()
				-- Only made once the menu is open: most never are. Buttons are reused, and the ones left over are hidden.
				local function drawOptions()
					if not ui.Menu.Visible then
						return
					end
					for index = #buttons + 1, #choices do
						local button = Builder.Option(choices[index].text)
						button.LayoutOrder = index
						if preview then
							addPreview(Builder.Speaker(button), { button }, function()
								return choices[index].value
							end)
						end
						button.Parent = ui.Menu
						skin(button)
						buttons[index], lights[index] = button, hoverBox(button)
						onPress(button, function()
							element:Set(choices[index].value)
							setMenu(false)
							if o.Picked then
								o.Picked()
							end
						end, nil, buttons[index - 1] or ui.Button) -- so that a gamepad is back on the dropdown when they close
					end
					for index, button in buttons do
						local choice = choices[index]
						button.Visible = choice ~= nil
						button.Text = if choice then choice.text else ""
						button.Name = button.Text
						lights[index](index == current)
					end
				end
				function setMenu(visible)
					ui.Menu.Visible = visible
					drawOptions()
					paintButton()
				end
				onPress(ui.Button, function()
					setMenu(not ui.Menu.Visible)
				end, function(by) -- left and right on a gamepad: the option before or after
					sounds.Play("Slide")
					element:Set(choices[(current - 1 + by) % #choices + 1].value)
					if o.Picked then
						o.Picked()
					end
				end)
				hoverBox(ui.Button)
				hoverRow(ui.Row)
				return {
					Get = element.Get,
					Set = element.Set,
					Slider = slider,
					SetOptions = function(_: any, new: { any }, value: any?)
						local newChoices = Config.Choices(new, o.Placeholder)
						assert(#newChoices > 0, `DrawerUI: "{o.Name}" has no Options`)
						choices = newChoices
						local wanted = value
						if wanted == nil then
							-- What was saved may not have been an option until now
							local kept = if o.Flag then valuesFor(o.Flag)[o.Flag] else nil
							wanted = if clean(kept) == nil then element:Get() else kept
						end
						element:Set(if clean(wanted) == nil then choices[1].value else wanted)
						drawOptions()
					end,
				}
			end,

			AddSound = function(self: any, o: SoundOptions): Sound
				local default = tostring(o.Default or "Ping")
				assert(Sounds.IsSound(default), `DrawerUI: the Default of "{o.Name}" is a sound's name, ID or file, not "{default}"`)
				local name = `{o.Flag or o.Name} {#sounds.Lists}` -- two without a Flag can have the same Name
				local dropdown: Dropdown
				local function current(): string
					return Sounds.Usable(dropdown:Get(), default)
				end
				local function volume(): number
					return (dropdown.Slider :: Element<number>):Get()
				end
				local function prepare()
					sounds.Script.Prepare(name, current())
				end
				local function notLoaded()
					messages.Toast(Sounds.NotLoaded(o.Name), "Warn")
				end
				local function preview()
					sounds.Script.Preview(name, current, volume(), notLoaded)
				end
				local function optionsFrom(choices: { any }): { any }
					local list = table.clone(choices)
					table.insert(list, 1, { "", `Default - {Sounds.Usable("", default)}` })
					return list
				end
				dropdown = self:AddDropdown({
					Name = o.Name,
					Options = optionsFrom((Sounds.Choices(soundSettings.OwnSounds, soundSettings.SoundPack))),
					Stays = Sounds.Stays,
					Picked = preview,
					Preview = function(value: string)
						-- With a player of its own: this one's keeps the picked sound loaded
						sounds.Script.Preview("Preview", function()
							return Sounds.Usable(value, default)
						end, volume(), notLoaded)
					end,
					Slider = {
						Name = `{o.Name}: volume`,
						Min = 0,
						Max = Sounds.MaxVolume,
						Increment = 5,
						Suffix = "%",
						Default = o.Volume or 100,
						Live = false,
						Picked = preview,
						Flag = if o.Flag then `{o.Flag}.volume` else nil,
					},
					Flag = o.Flag,
					Callback = function(value: string)
						prepare()
						if o.Callback then
							o.Callback(value)
						end
					end,
					Disabled = o.Disabled,
					Hidden = o.Hidden,
					Info = o.Info,
				})
				prepare()
				table.insert(sounds.Lists, function(choices)
					dropdown:SetOptions(optionsFrom(choices))
				end)
				return {
					Get = dropdown.Get,
					Set = dropdown.Set,
					Play = function(_: any)
						if not destroyed and not isOff(o.Disabled) then
							sounds.Script.Play(name, current(), volume())
						end
					end,
				}
			end,

			AddMultiDropdown = function(_: any, o: MultiOptions)
				local choices = Config.Choices(o.Options, nil)
				local texts: { string } = {}
				for index, choice in choices do
					texts[index] = choice.text
				end
				local ui = Builder.Chips(o.Name, texts)
				mount(ui.Row, o)
				local lights: { (lit: boolean) -> () } = {}
				for index, chip in ui.Options do
					lights[index] = hoverBox(chip)
				end
				local element = bind(o.Name, o.Default or {}, o.Flag, o.Callback, function(raw: any): { any }?
					return Config.CleanChoices(raw, choices)
				end, function(value: { any })
					for index, light in lights do
						light(table.find(value, choices[index].value) ~= nil)
					end
				end)
				for index, chip in ui.Options do
					onPress(chip, function()
						local picked = table.clone(element:Get())
						local value = choices[index].value
						local at = table.find(picked, value)
						if at then
							table.remove(picked, at)
						else
							table.insert(picked, value)
						end
						element:Set(picked)
					end)
				end
				hoverRow(ui.Row)
				return element
			end,

			AddTextbox = function(_: any, o: TextboxOptions)
				local ui = Builder.Textbox(o.Name, o.Placeholder, o.Rows or 1)
				if o.Code then
					ui.Box.Font = Theme.FontMono
				end
				mount(ui.Row, o)
				local element = bind(o.Name, o.Default or "", o.Flag, o.Callback, function(raw: any): string?
					return Config.CleanText(raw, o.MaxLength)
				end, function(value: string)
					if ui.Box.Text ~= value then
						ui.Box.Text = value
					end
				end)
				local function apply()
					if ui.Box.Text ~= element:Get() then
						element:Set(ui.Box.Text)
					end
				end
				if o.Live == false then
					ui.Box.FocusLost:Connect(apply)
				else
					ui.Box:GetPropertyChangedSignal("Text"):Connect(apply)
				end
				pad.Add({
					object = ui.Box,
					press = function()
						ui.Box:CaptureFocus()
					end,
				})
				hoverBox(ui.Box)
				hoverRow(ui.Row)
				return element
			end,

			-- The callback may yield: the button ignores presses until it returns, then shows ✅, or ❌ if it errored
			AddButton = function(_: any, o: ButtonOptions)
				local ui = Builder.Button(o.Name)
				mount(ui.Row, o)
				local busy, presses = false, 0
				onPress(ui.Button, function()
					if busy then
						return
					end
					busy = true -- also while it asks: a second press must not ask again
					if o.Confirm and not messages.Confirm(o.Confirm) then
						busy = false
						return
					end
					presses += 1
					local press = presses
					-- without animations, dots instead of a spinner
					local still = look.ReduceMotion or GuiService.ReducedMotionEnabled
					local spins = not still and not o.Progress
					ui.Mark.Text = if o.Progress then "0%" elseif still then "…" else ""
					ui.Fill.Size = UDim2.fromScale(0, 1)
					ui.Track.Visible = o.Progress == true
					ui.Spinner.Visible = spins
					local spinning: Tween? = nil
					if spins then
						local turning = TweenService:Create(
							ui.Spin,
							TweenInfo.new(0.7, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
							{ Rotation = 360 }
						)
						turning:Play()
						spinning = turning
					end
					local function progress(done: number)
						if not busy or press ~= presses or done ~= done then -- too late, or 0 / 0
							return
						end
						local part = math.clamp(done, 0, 1)
						ui.Mark.Text = `{math.floor(part * 100 + 1e-6)}%`
						tween(ui.Fill, Theme.Tween.Hover, { Size = UDim2.fromScale(part, 1) })
					end
					-- Only with Progress: a function that takes something else must not get it
					local ok, err = pcall(o.Callback :: any, if o.Progress then progress else nil)
					busy = false
					ui.Track.Visible = false
					ui.Spinner.Visible = false
					if spinning then
						spinning:Cancel()
					end
					if not ok then
						warn(`DrawerUI: "{o.Name}" failed: {err}`)
						messages.Toast(`{o.Name}: {err}`, "Error") -- also logs it
					end
					ui.Mark.Text = if ok then "✅" else "❌"
					refresh()
					task.wait(Theme.ResultTime)
					if press == presses then
						ui.Mark.Text = ""
					end
				end)
				hoverBox(ui.Button)
			end,

			AddLabel = function(_: any, text: string | () -> string, o: Common?)
				local label = Builder.Text()
				local fixed = ""
				if type(text) == "function" then
					local failed = failure("a label's text")
					local function update()
						label.Text = Config.TextOf(text, failed)
					end
					table.insert(refreshers, update)
					update()
				else
					fixed = text
					label.Text = text
				end
				mount(label, o or {}, fixed).plain = true
			end,

			AddBox = function(_: any, o: BoxOptions)
				local ui = Builder.Box(o.Name)
				mount(ui.Row, o)
				local text = o.Text
				if type(text) == "function" then
					local failed = failure(`the text of "{o.Name}"`)
					local function update()
						ui.Text.Text = Config.TextOf(text, failed)
					end
					table.insert(refreshers, update)
					update()
				else
					ui.Text.Text = text
				end
				-- As tall as its text, up to the height of the log. After that it scrolls.
				local function fit()
					local height = ui.Text.AbsoluteSize.Y / shell.Scale.Scale + Theme.Space.Small * 2
					ui.List.Size = UDim2.new(1, 0, 0, math.min(height, Theme.Size.Log))
				end
				ui.Text:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
				fit()
				if o.End then
					ui.List:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
						ui.List.CanvasPosition = Vector2.new(0, ui.List.AbsoluteCanvasSize.Y)
					end)
				end
				pad.Add({ object = ui.List, scroll = ui.List })
			end,

			AddLog = function(_: any)
				local ui = Builder.Log(log.About)
				mount(ui.Row, {}, "logs").plain = true
				log.View(ui)
			end,

			AddRow = function(_: any, o: Common?): Controls
				local row = Builder.Row()
				return controls(mounter(row, nil, mount(row, o or {}, "")))
			end,

			AddGroup = function(_: any, o: GroupOptions): Controls
				local refold = assert(fold, `DrawerUI: the group "{o.Name}" can't be in a row. Put the row in the group.`)
				local key, count = `{path}/{o.Name}`, 1
				while groups[key] do
					count += 1
					key = `{path}/{o.Name} {count}`
				end
				groups[key] = true
				local ui = Builder.Group(o.Name)
				if o.Info then
					ui.Label.Text ..= "  (i)"
				end
				local slot = mount(ui.Row, { Disabled = o.Disabled, Hidden = o.Hidden })
				local function isUnfolded(): boolean
					local kept = saved.sections[key]
					return if kept == nil then o.Open == true else kept
				end
				local slots: { Slot } = {}
				slot.slots = slots
				slot.group = function(all)
					local open = isUnfolded()
					ui.Arrow.Text = if query ~= "" then "" elseif open then "▽" else "▷"
					return foldSlots(slots, query ~= "" or open, all)
				end
				refold()
				onPress(ui.Heading, function()
					if query == "" then -- the search unfolds it anyway
						saved.sections[key] = not isUnfolded()
						queueSave()
						refold()
					end
				end)
				hoverRow(ui.Heading)
				longText.Watch(ui.Label, ui.Heading)
				if o.Info then
					tip(ui.Heading, o.Info)
				end
				return controls(mounter(ui.Body, { slots = slots, fold = refold }, nil, slot), key, refold)
			end,
		}
		return tab
	end

	-- Controls added to the window itself. Its card shows once it has some.
	local topCard = Builder.Card("Top", "")
	local top = newSection("", topCard, function()
		return true
	end)
	local fold = top.fold
	top.fold = function()
		fold()
		topCard.Card.Visible = top.hit
		topCard.Pane.Visible = top.hit and columns()
	end
	local topMount = mounter(topCard.Card, top, nil)
	local topControls = controls(function(row, o, text)
		local slot = topMount(row, o, text)
		applyLayout() -- it may be the first one, which adds a pane
		return slot
	end, "", top.fold)

	local function firstLetter(name: string): string
		return string.sub(name, 1, utf8.offset(name, 2) :: number - 1)
	end
	local function addTab(_: any, tabOptions: TabOptions): Tab
		local name, icon = tabOptions.Name, tabOptions.Icon
		for _, other in tabs do
			assert(other.name ~= name, `DrawerUI: there is already a tab called "{name}"`)
		end
		if tabOptions.App then
			local start = besides.AddApp(name, icon or firstLetter(name), if name == APP then APP_SIZE else nil)
			table.insert(paintApps, windowButton(start, function()
				return besides.IsOpen(name)
			end, function()
				launch(name)
			end))
		elseif tabOptions.Side then
			besides.Use(tabOptions.Side, name)
		end
		local built = Builder.Tab(name)
		local ui = built.Section
		local card, pane = ui.Card, ui.Pane
		built.Button.LayoutOrder = #tabs + 1
		built.Button.Parent = shell.Tabs
		card.LayoutOrder = #tabs + 1
		pane.LayoutOrder = #tabs + 1
		skin(built.Button)

		-- A long list of sections can be collapsed one by one; pages, panes and search results can't
		local function collapses(): boolean
			return not layout.Pages and not columns() and query == "" and not beside(name)
		end
		local function expanded(): boolean
			local open = saved.sections[name]
			return not collapses() or (if open == nil then tabOptions.Open == true else open)
		end
		local section = newSection(name, ui, expanded)
		local function expand(open: boolean)
			sounds.Play("Click")
			saved.sections[name] = open
			queueSave()
			section.fold()
			ui.Arrow.Text = if not collapses() then "" elseif open then "▽" else "▷"
		end
		ui.Heading.Activated:Connect(function()
			if collapses() then
				expand(not expanded())
			end
		end)
		pad.Add({
			object = ui.Heading,
			enabled = collapses,
			press = function()
				expand(not expanded())
			end,
		})
		tip(built.Button, name)

		local hot = false
		local record: TabRecord
		local function paintTab()
			local cols = columns()
			local on = if cols then inView(pane) else currentTab == name
			local hit = query == "" or section.hit
			ui.Arrow.Text = if not collapses() then "" elseif expanded() then "▽" else "▷"
			built.Button.BackgroundTransparency = if (specs.Background or hasImage) and not (on or hot) then 1 else 0
			put(built.Button, "BackgroundColor3", if on or hot then "Hover" else "Background", Theme.Tween.Hover)
			local role = if on or hot then "Text" else "Muted"
			put(built.Button, "TextColor3", role, Theme.Tween.Hover)
			put(built.Caption, "TextColor3", role, Theme.Tween.Hover)
			if built.Picture:GetAttribute("ImageColor3") then -- it is tinted
				put(built.Picture, "ImageColor3", role, Theme.Tween.Hover)
			end
			built.Mark.BackgroundTransparency = if on then 0 else 1
			-- while searching, every section with a match shows
			local aside_ = beside(name) ~= nil
			built.Button.Visible = not aside_
			card.Visible = if query ~= "" then hit else on or cols or not layout.Pages or aside_
			pane.Visible = cols and hit and not aside_
		end
		local function layoutTab(tabSize: Vector2, showName: boolean)
			local size, side = Theme.Size, layout.Tabs
			local letter = icon or firstLetter(name)
			built.Button.Size = UDim2.fromOffset(tabSize.X, tabSize.Y)
			local picture = icons.Tab(name, icon)
			built.Button.Text = if picture then "" elseif showName then (if icon then `{icon} {name}` else name) else letter
			built.Button.TextSize = if showName then Theme.TextSize.Small else Theme.TextSize.Icon
			built.Caption.Visible = picture ~= nil and showName
			local textSize = Theme.TextSize.Small
			local width = TextService:GetTextSize(name, textSize, built.Caption.Font, Vector2.new(1e4, 1e4)).X + 1
			built.Caption.Size = UDim2.fromOffset(math.min(width, tabSize.X - size.NamedPicture - 2 * Theme.Space.Small), textSize + 2)
			Icons.Show(built.Picture, picture, if showName then size.NamedPicture else size.TabPicture, "Muted")
			Icons.Show(built.HeadPicture, picture, size.NamedPicture, "Muted")
			skin(built.HeadPicture)
			local indent = if picture then built.HeadPicture.Size.X.Offset + Theme.Space.Small else 0
			built.HeadPadding.PaddingLeft = UDim.new(0, Theme.Space.Row + indent)
			built.HeadPicture.Position = UDim2.new(0, -indent, 0.5, 0)
			ui.Heading.Text = if icon and not picture then `{icon}  {string.upper(name)}` else string.upper(name)
			-- the mark is on the tab's edge that faces out of the drawer; on a top bar, the one that faces the page
			local upright = sideBar()
			local far = if side == "Right" or side == "Top" then 1 else 0
			built.Mark.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
			built.Mark.Position = if upright then UDim2.fromScale(far, 0) else UDim2.fromScale(0, far)
			built.Mark.Size = if upright then UDim2.new(0, size.TabMark, 1, 0) else UDim2.new(1, 0, 0, size.TabMark)
		end
		onHover(built.Button, function(value)
			hot = value
			paintTab()
		end)
		longText.Watch(built.Button, built.Button)
		longText.Watch(built.Caption, built.Button)

		local function select()
			local other = currentTab ~= name or query ~= ""
			shell.Query.Text = ""
			search("")
			light(name)
			if not following then
				reveal(shell.Tabs, built.Button, if sideBar() then Vector2.yAxis else Vector2.xAxis)
			end
			if columns() then
				reveal(scroll, pane, Vector2.xAxis)
				put(ui.Stroke, "Color", "Accent")
				put(ui.Stroke, "Color", "Border", Theme.Tween.Flash)
				return
			end
			if layout.Pages then
				if other then
					scroll.CanvasPosition = Vector2.zero
					if not hasImage then -- it would blink
						shell.Cover.BackgroundTransparency = 0
						tween(shell.Cover, Theme.Tween.Fade, { BackgroundTransparency = 1 })
					end
				end
				return
			end
			expand(true)
			jumping = true
			local y = scroll.CanvasPosition.Y + card.AbsolutePosition.Y - scroll.AbsolutePosition.Y - Theme.Space.Page
			tween(scroll, Theme.Tween.Slide, { CanvasPosition = Vector2.new(0, math.max(0, y)) }).Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					jumping = false
				end
			end)
		end
		local function selectByUser()
			select()
			sounds.Play("Tab")
			saved.page = name
			queueSave()
		end
		record = {
			name = name,
			select = selectByUser,
			paint = paintTab,
			layout = layoutTab,
			card = card,
			pane = pane,
		}
		table.insert(tabs, record)
		table.insert(painters, paintTab)
		onPress(built.Button, selectByUser)
		if not currentTab or saved.page == name then
			light(name)
		end
		applyLayout() -- the bar shows from the second tab on

		return controls(mounter(card, section, nil), name, section.fold)
	end

	-- --- built-in tabs ---
	local overlayList: { Overlays.Look } = {}
	local showInTab: ((overlay: Overlays.Look) -> ())? = nil
	local function addOverlay(overlay: Overlays.Look)
		table.insert(overlayList, overlay)
		if showInTab then
			showInTab(overlay)
		end
	end
	table.insert(painters, function() -- another theme has other colors
		if overlays.Changed then
			overlays.Changed()
		end
	end)

	for name, add in topControls :: any do
		window[name] = add
	end
	window.Gui = screenGui
	window.AddTab = addTab
	window.AddFavoritesTab = function()
		local tab = addTab(nil, { Name = "Favorites", Icon = "⭐", Open = true })
		local section = sections[#sections]
		favorites.Use(section)
		if currentTab == section.name and saved.page ~= section.name and next(saved.favorites) == nil then
			currentTab = nil -- nothing to see yet: start on the next tab
		end
		-- a function, so that the search doesn't find it
		tab:AddLabel(function()
			local onPad = if gamepad then ` With a gamepad, press {icons.Say("ButtonX")} on it.` else ""
			return `No favorites yet. Put the mouse on a control or a group in another tab, and click the ⭐ at its left edge.{onPad}`
		end, {
			Hidden = function()
				return favorites.Any()
			end,
		})
	end
	window.AddExecutorTab = function()
		BuiltinTabs.Executor(addTab(nil, { Name = "Executor", Icon = "⌨", App = true }), function()
			if not destroyed then -- what it runs can go on after that
				refresh()
			end
		end, messages.Toast)
	end
	window.AddRobloxTab = function()
		local ui = Console.New({
			press = function(button, run, adjust)
				onPress(button, run, adjust, nil, true)
			end,
			onHover = onHover,
			isPress = isPress,
			startDrag = startDrag,
			at = at,
			focus = function(within)
				if pad.Active() and appWindow() then
					pad.Focus(within)
				end
			end,
			covered = covered,
			toast = function(message, level, seconds)
				if not destroyed then
					local effect = if level == "Warn" then "Error" elseif level == nil or level == "Info" then "Message" else level
					local show = if app and app.ui.Sound(effect) then messages.Show else messages.Toast
					show(message, level, seconds)
				end
			end,
			visited = saved.visited :: any,
			tween = tween,
			still = function()
				return look.ReduceMotion or GuiService.ReducedMotionEnabled
			end,
			shown = function()
				return isOpen and (appWindow() ~= nil or beside(APP) ~= nil)
			end,
			moving = function()
				return not saved.appStill
			end,
			setMoving = function(on)
				saved.appStill = not on
				queueSave()
			end,
			music = function()
				return saved.appMusic
			end,
			setMusic = function(percent)
				saved.appMusic = percent
				queueSave()
			end,
			sounds = function()
				return saved.appSounds
			end,
			setSounds = function(percent)
				saved.appSounds = percent
				queueSave()
			end,
		})
		local own = Builder.Window(APP)
		app = { ui = ui, window = own, open = false, started = false }
		skin(own.Frame)
		watchMouse(own.Frame)
		windowButton(own.Close, function()
			return false
		end, function()
			(app :: any).open = false
			placeApp()
		end)
		local function keepSpot()
			spots().app = { x = own.Frame.Position.X.Offset, y = own.Frame.Position.Y.Offset, width = own.Frame.Size.X.Offset }
			queueSave()
		end
		draggable(own.Frame:FindFirstChild("Header") :: GuiObject, own.Frame, function()
			return true
		end, keepSpot)
		own.Corner.InputBegan:Connect(function(input)
			if isPress(input) then
				local from, start = at(input), own.Frame.Size.X.Offset
				startDrag(input, function(position)
					keepSpot();
					(spots().app :: Config.AppSpot).width = start + math.max(position.X - from.X, (position.Y - from.Y) * Console.Size.X / Console.Size.Y)
					placeApp()
				end, keepSpot)
			end
		end)
		BuiltinTabs.Roblox(addTab(nil, { Name = APP, Icon = "🎮", App = true }), openApp)
		task.spawn(function() -- for "Recently Played"
			local ok, found = pcall(Games.Details, game.GameId)
			if ok and not destroyed then
				local visited, now = saved.visited, found.game
				for index = #visited, 1, -1 do
					if visited[index].universe == now.universe or index >= 12 then
						table.remove(visited, index)
					end
				end
				table.insert(visited, 1, { universe = now.universe, place = now.place, name = now.name })
				queueSave()
			end
		end)
	end
	window.AddLogsTab = function()
		addTab(nil, { Name = "Logs", Icon = "📜" }):AddLog()
	end
	window.AddOverlaysTab = function()
		local tab = addTab(nil, { Name = "Overlays", Icon = "📊" })
		local add = BuiltinTabs.Overlays(tab, look, defaultLook, overlays, pad.Active, arrange, function()
			saved.vrOverlays[tostring(game.GameId)] = look.VROverlays
			queueSave()
			overlays.Layout()
		end, placeOf, function(name, way)
			saved.vrOverlays[`{game.GameId}/{name}`], saved.vrOverlays[`/{name}`] = way, way
			queueSave()
			overlays.Layout()
		end, messages.Toast)
		for _, overlay in overlayList do
			add(overlay)
		end
		showInTab = add
	end
	window.AddOverlay = function(_: any, overlayOptions: Overlays.Options)
		addOverlay(overlays.Add(overlayOptions))
	end
	window.AddPerformanceOverlay = function(_: any, first: Overlays.First?)
		addOverlay(overlays.AddPerformance(first))
	end
	window.Toast = function(_: any, message: string, level: string?, seconds: number?)
		messages.Toast(tostring(message), level, seconds)
	end
	window.Log = function(_: any, message: string, level: string?)
		log.Write(tostring(message), level)
	end
	window.ClearLog = log.Clear
	window.Confirm = function(_: any, question: string): boolean
		messages.Cancel()
		-- The open panel is what frees the mouse and listens to a gamepad
		local was = isOpen
		show(true)
		local yes = messages.Confirm(question)
		if not was then
			show(false)
		end
		return yes
	end
	window.SetStatus = function(_: any, text: string?)
		local had = status ~= ""
		status = text or ""
		if had == (status ~= "") then
			shell.Status.Text = status
		else
			applyLayout() -- the header gets taller or smaller
		end
	end
	local function recordOf(flag: string): Profiles.Record
		return assert(records[flag], `DrawerUI: no control has the Flag "{flag}"`)
	end
	window.Get = function(_: any, flag: string): any
		return recordOf(flag).get()
	end
	window.Set = function(_: any, flag: string, value: any)
		recordOf(flag).set(value)
	end
	profiles = Profiles.New({
		title = title,
		saved = saved,
		records = records,
		isPanels = isPanels,
		together = together,
		changed = function()
			queueSave()
			refresh()
		end,
	})
	window.GetProfile = profiles.Current
	window.GetProfiles = profiles.List
	window.SetProfile = function(_: any, name: string)
		profiles.Switch(name)
	end
	window.CreateProfile = function(_: any, name: string)
		profiles.Create(name)
	end
	window.RenameProfile = function(_: any, name: string)
		profiles.Rename(name)
	end
	window.DeleteProfile = function(_: any, name: string)
		profiles.Delete(name)
	end
	window.AddProfilesTab = function()
		BuiltinTabs.Profiles(addTab(nil, { Name = "Profiles", Icon = "👤" }), profiles, messages.Toast)
	end
	window.AddSoundsTab = function()
		BuiltinTabs.Sounds(addTab(nil, { Name = "Sounds", Icon = "🔊" }), soundSettings, defaultSounds, sounds, function(flag)
			if mine.values[flag] ~= nil then
				mine.values[flag] = nil
				queueSave()
			end
		end, messages.Toast)
	end
	window.Refresh = refresh
	window.Columns = columns
	local function importSettings(data: any): number
		local values = if type(data) == "table" then data.values or data else nil
		assert(type(values) == "table" and #values == 0, "not a settings export")
		local applied = 0
		together(function()
			for flag, record in records do
				if values[flag] ~= nil and record.set(values[flag]) then -- anything that doesn't fit is ignored
					applied += 1
				end
			end
		end)
		return applied
	end
	window.ImportSettings = function(_: any, data: any): number
		return importSettings(data)
	end
	local function resetPosition()
		local at = spots()
		at.window, at.handle, at.app, mine.full = nil, nil, nil, false
		if VR.On() then
			board.Home()
			board.Reset(VR.Bar)
			board.Reset(VR.Panel)
			for _, side in sides() do
				board.Reset(side.way)
			end
			board.Reset(VR.Keyboard)
		end
		setSize("Width", defaultLayout.Width)
		setSize("Height", defaultLayout.Height)
		overlays.All.resetPosition()
		queueSave()
		applyLayout()
	end
	window.ResetPosition = resetPosition
	window.AddLayoutTab = function()
		BuiltinTabs.Layout(addTab(nil, { Name = "Layout", Icon = "🧩" }), layout, defaultLayout, applyLayout, columns)
	end
	window.AddSettingsTab = function()
		BuiltinTabs.Settings(addTab(nil, { Name = "Settings", Icon = "🛠" }), look, defaultLook, {
			Apply = function()
				if drag then
					applyLookSoon()
				else
					applyLook()
				end
			end,
			Reset = function()
				mine.minimized, mine.fade, mine.panes = false, false, nil
				table.clear(saved.sections)
				table.clear(saved.favorites)
				resetPosition()
				for key, value in defaultSounds do
					if key ~= "SoundPack" and key ~= "OwnSounds" then -- these two have more to do
						soundSettings[key] = value -- else the Sounds tab would play what changes
					end
				end
				together(function()
					for _, record in records do
						record.set(record.default)
					end
				end)
				mine.values.uiMode = nil -- see usualMode
				if VR.On() then
					table.clear(saved.worn)
					table.clear(saved.vrOverlays) -- in all games. After its control, which adds this one
				end
				overlays.Reset()
				queueSave()
				applyLook()
			end,
			SaveTheme = function(keys)
				local values: { [string]: any } = {}
				for _, key in keys do
					values[key] = Config.Encode((look :: any)[key])
				end
				return values
			end,
			LoadTheme = function(keys, values)
				together(function()
					for _, key in keys do
						local record = recordOf(`ui{key}`)
						if values[key] == nil or not record.set(values[key]) then -- saved by another version, or damaged
							record.set(record.default)
						end
						(look :: any)[key] = record.get() -- before the controls' own callbacks, so that it is applied once
					end
				end)
				applyLook()
			end,
			ReloadImage = function()
				shownImage = ""
				applyLook()
			end,
			ReloadIcons = icons.Reload,
			Chat = keyboard.Chat,
		}, gamepad, options.AutoLoad ~= nil, soundSettings, defaultSounds, messages.Toast)
	end
	window.Open = function()
		show(true)
	end
	window.Close = function()
		show(false)
	end
	window.Toggle = function()
		show(not isOpen)
	end
	window.IsOpen = function()
		return isOpen
	end
	window.Destroy = destroy
	windows[title] = window

	screenGui.Parent = options.Parent or (if gethui then gethui() else CoreGui)
	applyLook()
	if if saved.open ~= nil then saved.open else options.Open == true then
		show(true)
	end
	return window :: Window
end

return DrawerUI
end)()

return Controller
