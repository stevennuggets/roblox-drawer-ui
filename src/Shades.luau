--!strict
-- Gradients and the moving rainbow, for anything that has a color.
-- A UIGradient multiplies the color of what it is on, so that has to be white while it has one.
local RunService = game:GetService("RunService")

local Shades = {}

Shades.Styles = { "Solid", "Gradient", "Rainbow" }

export type Spec = { role: string, color: ColorSequence? } -- color: nil for the rainbow
export type Context = {
	light: () -> boolean, -- the theme
	still: () -> boolean, -- the user asked for no motion
	angle: () -> number,
	speed: () -> number, -- percent
	shown: () -> boolean, -- the panel
}
export type Shades = {
	-- nil for "Solid". role: "Accent" | "Text" | "Border" | "Background" | "Card", for how bright a rainbow is
	Spec: (style: string, role: string, from: Color3, to: Color3) -> Spec?,
	-- Gives it a gradient, or takes it away. Returns whether it had one. shown: whether it can be seen, else the panel's
	Set: (target: Instance, spec: Spec?, shown: (() -> boolean)?) -> boolean,
	-- For what can't have a gradient: the property goes through the colors. nil: not any more
	Follow: (target: Instance, property: string, on: boolean) -> (),
	Destroy: () -> (),
}

local STEP = 1 / 30 -- seconds between two changes
local TURN = 5 -- seconds for all colors at normal speed

function Shades.New(context: Context): Shades
	type Entry = { gradient: UIGradient, spec: Spec, shown: () -> boolean }
	local entries: { [Instance]: Entry } = {}
	local following: { [Instance]: string } = {}
	local known: { [Instance]: boolean } = {} -- to forget each when it is destroyed
	local frames: RBXScriptConnection? = nil
	local steppedAt = 0

	local function hueNow(): number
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
	local function rainbow(role: string, hue: number): ColorSequence
		local saturation, value = toneOf(role)
		local points: { ColorSequenceKeypoint } = {}
		for index = 0, 6 do
			table.insert(points, ColorSequenceKeypoint.new(index / 6, Color3.fromHSV((hue + index / 6) % 1, saturation, value)))
		end
		return ColorSequence.new(points)
	end
	local function followed(hue: number): Color3
		return Color3.fromHSV(hue, 0.8, 0.75) -- dark enough for white text
	end

	local function step()
		if os.clock() - steppedAt < STEP then
			return
		end
		steppedAt = os.clock()
		local any = next(following) ~= nil
		local hue, still = hueNow(), context.still()
		local colors: { [string]: ColorSequence } = {}
		for _, entry in entries do
			local role = entry.spec.role
			if not entry.spec.color then
				any = true
				if not still and entry.shown() then
					colors[role] = colors[role] or rainbow(role, hue)
					entry.gradient.Color = colors[role]
				end
			end
		end
		if not still and context.shown() then
			for target, property in following do
				(target :: any)[property] = followed(hue)
			end
		end
		if not any and frames then
			frames:Disconnect()
			frames = nil
		end
	end
	local function run()
		frames = frames or RunService.RenderStepped:Connect(step)
	end
	local function remember(target: Instance)
		if not known[target] then
			known[target] = true
			target.Destroying:Connect(function()
				known[target], entries[target], following[target] = nil, nil, nil
			end)
		end
	end

	return {
		Spec = function(style, role, from, to)
			if style == "Gradient" then
				return { role = role, color = ColorSequence.new(from, to) }
			end
			return if style == "Rainbow" then { role = role } else nil
		end,
		Set = function(target, spec, shown)
			local entry = entries[target]
			if not spec then
				if entry then
					entry.gradient:Destroy()
					entries[target] = nil
				end
				return entry ~= nil
			end
			local gradient = if entry then entry.gradient else Instance.new("UIGradient")
			gradient.Name = "Shade"
			gradient.Color = spec.color or rainbow(spec.role, hueNow())
			gradient.Rotation = context.angle()
			gradient.Parent = target
			entries[target] = { gradient = gradient, spec = spec, shown = shown or context.shown }
			remember(target)
			if not spec.color then
				run()
			end
			return entry ~= nil
		end,
		Follow = function(target, property, on)
			if on then
				following[target] = property;
				(target :: any)[property] = followed(hueNow())
				remember(target)
				run()
			elseif following[target] == property then
				following[target] = nil
			end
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
