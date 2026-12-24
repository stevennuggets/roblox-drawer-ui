--!strict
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

export type Spec = { kind: Kind, role: string, from: Color3, to: Color3 }
-- How something got its colors. "Gradient": a UIGradient, which multiplies the color of what it is on, so that has to
-- be white. "Letters": each letter its own, as rich text. "Follow": all of it goes through the colors, set from here.
export type Medium = "Gradient" | "Letters" | "Follow"
export type Outline = { size: number, opacity: number, color: Color3, spec: Spec? } -- pixels, percent
export type Context = {
	light: () -> boolean, -- the theme
	still: () -> boolean, -- the user asked for no motion
	angle: () -> number,
	speed: () -> number, -- percent
	rainbow: () -> string, -- one of Shades.Rainbows
	shown: () -> boolean, -- the panel
}
export type Shades = {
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
