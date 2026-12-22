--!strict
-- Theme tokens, saved-state types and value checks. Nothing in here touches the UI.
local HttpService = game:GetService("HttpService")

local Config = {}

Config.Theme = {
	Color = {
		Background = Color3.fromHex("#000000"),
		Card = Color3.fromHex("#0b0e12"),
		Input = Color3.fromHex("#0b0e12"),
		Border = Color3.fromHex("#1e252e"),
		Hover = Color3.fromHex("#161c24"),
		Track = Color3.fromHex("#1e252e"),
		Text = Color3.fromHex("#dcdedf"),
		Muted = Color3.fromHex("#8a93a3"),
		Accent = Color3.fromHex("#1a9fff"),
		OnAccent = Color3.fromHex("#ffffff"),
		Dim = Color3.fromHex("#000000"),
	},
	DimTransparency = 0.45,
	DisabledTransparency = 0.4, -- of the card-colored cover over a disabled control

	Font = Enum.Font.BuilderSans,
	FontBold = Enum.Font.BuilderSansBold,
	TextSize = { Body = 16, Title = 18, Small = 13, Icon = 18 },

	Size = {
		DrawerWidth = 340,
		Header = 48,
		Hints = 28,
		TabBar = 52,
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
		Scrollbar = 4,
		Handle = 32,
		HandleMargin = 12,
	},
	Space = { Tiny = 4, Small = 8, Page = 10, Row = 14 },
	Radius = { Control = 2, Card = 3 },

	Tween = {
		Slide = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		Fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	},
	SaveDelay = 0.5, -- changes within this many seconds are saved together
	ResultTime = 1.2, -- how long a button shows ✓ or ✕
}

export type Saved = { values: { [string]: any }, page: string?, open: boolean? }

-- Both may yield. If Load errors, the window runs on defaults and never calls Save, so it can't overwrite good data.
export type Store = {
	Load: () -> any, -- a Saved table, or nil the first time
	Save: (saved: Saved) -> (),
}

-- Keeps everything as JSON in the executor's workspace folder: DrawerUI/<name>.json
function Config.FileStore(name: string): Store
	assert(readfile and writefile and isfile and isfolder and makefolder, "DrawerUI: this executor has no file functions, use another Store")
	local folder = "DrawerUI"
	local path = `{folder}/{name}.json`
	return {
		Load = function(): any
			return if isfile(path) then HttpService:JSONDecode(readfile(path)) else nil
		end,
		Save = function(saved: Saved)
			if not isfolder(folder) then
				makefolder(folder)
			end
			writefile(path, HttpService:JSONEncode(saved))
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

-- Whatever a store returned, in the right shape
function Config.CleanSaved(raw: any): Saved
	local saved: any = if type(raw) == "table" then raw else {}
	return {
		values = if type(saved.values) == "table" then table.clone(saved.values) else {},
		page = if type(saved.page) == "string" then saved.page else nil,
		open = if type(saved.open) == "boolean" then saved.open else nil,
	}
end

-- Each Clean function returns a value the control can hold, or nil if the input doesn't fit it.

function Config.CleanBoolean(value: any): boolean?
	return if type(value) == "boolean" then value else nil
end

function Config.CleanNumber(value: any, min: number, max: number, step: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local clamped = math.clamp(value, min, max)
	local snapped = min + math.round((clamped - min) / step) * step
	-- %.10g: 0.1 steps would otherwise show as 0.30000000000000004
	return math.clamp(tonumber(string.format("%.10g", snapped)) :: number, min, max)
end

function Config.CleanChoice(value: any, options: { string }): string?
	return if type(value) == "string" and table.find(options, value) then value else nil
end

function Config.CleanChoices(value: any, options: { string }): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local picked: { string } = {}
	for _, option in options do
		if table.find(value, option) then
			table.insert(picked, option)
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

return Config
