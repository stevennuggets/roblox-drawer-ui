--!strict
-- Small windows over the game. Unpinned ones show only while the panel is open; clicks go through pinned ones when it is closed.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Builder = require("./Builder")
local Config = require("./Config")

local Overlays = {}

-- How it starts. The user can change all of it in the Overlays tab.
export type First = {
	Show: boolean?, -- default true
	Pinned: boolean?,
	TextSize: number?, -- 8 to 40, default 13
	Width: number?, -- pixels, 100 to 600, default 200
	Opacity: number?, -- percent, of the background, default 90
	TextColor: Color3?, -- this and Background: the theme's if left out
	Background: Color3?,
	Align: string?, -- "Left" (default) | "Center" | "Right"
	Bold: boolean?,
	Border: boolean?, -- default true
	Title: boolean?, -- its name also shows while the panel is closed
	Lines: { string }?, -- for the performance overlay, see Config.OverlayLines
}
export type Options = First & {
	Name: string,
	Text: string | () -> string, -- a function runs once a second and after every change
}
export type Context = {
	gui: ScreenGui,
	container: Frame, -- where they line up until dragged
	saved: { [string]: Config.OverlayState },
	isOpen: () -> boolean,
	place: (object: GuiObject, point: Config.Point) -> (),
	draggable: (grip: GuiObject, object: GuiObject, canDrag: () -> boolean, keep: (point: Config.Point) -> ()) -> (),
	windowButton: (button: TextButton, isOn: () -> boolean, click: () -> ()) -> () -> (),
	skin: (root: Instance) -> (),
	color: (name: string) -> Color3, -- of the theme
	save: () -> (),
}
export type Overlay = {
	name: string,
	get: (key: string) -> any, -- "show" | "pin" | one of Config.OverlayLook
	set: (key: string, value: any) -> (),
	resetLook: () -> (),
	resetPosition: () -> (),
	onChange: (() -> ())?, -- the controls in the Overlays tab follow
}
export type Overlays = {
	Add: (options: Options) -> Overlay,
	AddPerformance: (options: First?) -> Overlay,
	Layout: () -> (), -- the panel opened, closed or moved
	Update: () -> (), -- texts
	Reset: () -> (),
	ResetPositions: () -> (),
	Covers: (point: Vector3) -> boolean, -- whether one that shows is there
	Destroy: () -> (),
}

function Overlays.New(context: Context): Overlays
	type Entry = { overlay: Overlay, layout: () -> (), update: () -> (), reset: () -> (), visible: () -> boolean, frame: Frame }
	local entries: { Entry } = {}
	local timer: thread? = nil
	local frames: RBXScriptConnection? = nil
	local performance_: Entry? = nil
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

	local function layoutAll()
		for _, entry in entries do
			entry.layout()
		end
		run()
		update()
	end

	local function add(options: Options): Entry
		local name = options.Name
		for _, other in entries do
			assert(other.overlay.name ~= name, `DrawerUI: there is already an overlay called "{name}"`)
		end
		local ui = Builder.Overlay(name)
		local defaults: { [string]: any } = {
			show = options.Show ~= false,
			pin = options.Pinned == true,
			TextSize = Config.Theme.TextSize.Small,
			Width = Config.Theme.Size.Overlay,
			Opacity = 90,
			Align = "Left",
			Bold = false,
			Border = true,
			Title = false,
		}
		for _, key in Config.OverlayLook do
			local value = (options :: any)[key]
			if value ~= nil then
				defaults[key] = Config.CleanOverlay(key, value)
				assert(defaults[key] ~= nil, `DrawerUI: the overlay "{name}" has a {key} that doesn't fit it: {value}`)
			end
		end
		local state: Config.OverlayState = context.saved[name] or {}
		context.saved[name] = state
		ui.Frame.LayoutOrder = #entries + 1
		ui.Frame.Parent = context.container

		local overlay: Overlay
		local function get(key: string): any
			local value = state[key]
			if value ~= nil then
				return if key == "show" or key == "pin" then value else Config.CleanOverlay(key, value)
			elseif defaults[key] == nil and (key == "TextColor" or key == "Background") then
				return context.color(if key == "TextColor" then "Text" else key)
			end
			return defaults[key]
		end
		local function visible(): boolean
			return get("show") and (context.isOpen() or get("pin"))
		end
		local paintPin: () -> ()
		local function changed()
			context.save()
			layoutAll()
			paintPin()
			if overlay.onChange then
				overlay.onChange()
			end
		end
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
			state.x, state.y = nil, nil
			changed()
		end
		overlay = {
			name = name,
			get = get,
			set = set,
			resetLook = resetLook,
			resetPosition = resetPosition,
			onChange = nil :: (() -> ())?,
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
		context.draggable(ui.Frame, ui.Frame, context.isOpen, function(point)
			state.x, state.y = point.x, point.y
		end)
		context.skin(ui.Frame)

		local entry: Entry = {
			overlay = overlay,
			frame = ui.Frame,
			visible = visible,
			layout = function()
				local open = context.isOpen()
				ui.Frame.Visible = visible()
				ui.Frame.Active = open
				ui.Head.Visible = open or get("Title")
				ui.Pin.Visible, ui.Close.Visible = open, open
				ui.Frame.Size = UDim2.fromOffset(get("Width"), 0)
				ui.Frame.BackgroundTransparency = 1 - get("Opacity") / 100
				ui.Frame.BackgroundColor3 = get("Background")
				ui.Stroke.Enabled = get("Border")
				ui.Text.TextSize = get("TextSize")
				ui.Text.TextColor3 = get("TextColor")
				ui.Text.Font = if get("Bold") then Config.Theme.FontBold else Config.Theme.Font
				ui.Text.TextXAlignment = (Enum.TextXAlignment :: any)[get("Align")]
				if state.x and state.y then
					context.place(ui.Frame, { x = state.x, y = state.y })
				else
					ui.Frame.Parent = context.container
				end
			end,
			update = function()
				if visible() then
					ui.Text.Text = Config.TextOf(options.Text)
				end
			end,
			reset = function()
				resetPosition()
				resetLook()
				set("show", defaults.show)
				set("pin", defaults.pin)
			end,
		}
		table.insert(entries, entry)
		return entry
	end

	return {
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
		Layout = layoutAll,
		Update = update,
		Reset = function()
			for _, entry in entries do
				entry.reset()
			end
			layoutAll()
		end,
		ResetPositions = function()
			for name in context.saved do
				context.saved[name].x, context.saved[name].y = nil, nil
			end
			layoutAll()
		end,
		Covers = function(point)
			for _, entry in entries do
				if entry.visible() and Builder.Covers(entry.frame, point) then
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
end

return Overlays
