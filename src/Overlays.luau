--!strict
-- Small windows over the game. Unpinned ones show only while the panel is open; clicks go through pinned ones when it is closed.
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Builder = require("./Builder")
local Config = require("./Config")

local Overlays = {}

export type Options = {
	Name: string,
	Text: string | () -> string, -- a function runs once a second and after every change
	Show: boolean?, -- default true
	Pinned: boolean?,
}
export type First = { Show: boolean?, Pinned: boolean? }
export type Context = {
	gui: ScreenGui,
	container: Frame, -- where they line up until dragged
	saved: { [string]: Config.OverlayState },
	isOpen: () -> boolean,
	place: (object: GuiObject, point: Config.Point) -> (),
	draggable: (grip: GuiObject, object: GuiObject, canDrag: () -> boolean, keep: (point: Config.Point) -> ()) -> (),
	windowButton: (button: TextButton, isOn: () -> boolean, click: () -> ()) -> () -> (),
	skin: (root: Instance) -> (),
	save: () -> (),
}
export type Overlay = {
	name: string,
	get: (key: string) -> boolean, -- "show" | "pin"
	set: (key: string, value: boolean) -> (),
	onChange: (() -> ())?, -- the switches in the Overlays tab follow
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

	local text = "Measuring…"
	local function measure()
		if count > 0 then
			text = string.format(
				"FPS: %d\nFrame: %.1f ms\nSlowest: %.1f ms\nMemory: %d MB",
				math.round(count / total),
				total / count * 1000,
				worst * 1000,
				math.round(Stats:GetTotalMemoryUsageMb())
			)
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
		local defaults: { [string]: boolean } = { show = options.Show ~= false, pin = options.Pinned == true }
		local state: Config.OverlayState = context.saved[name] or {}
		context.saved[name] = state
		ui.Frame.LayoutOrder = #entries + 1
		ui.Frame.Parent = context.container

		local overlay: Overlay
		local function get(key: string): boolean
			local value = (state :: any)[key]
			return if value == nil then defaults[key] else value
		end
		local function visible(): boolean
			return get("show") and (context.isOpen() or get("pin"))
		end
		local paintPin: () -> ()
		local function set(key: string, value: boolean)
			if get(key) ~= value then
				(state :: any)[key] = value
				context.save()
				layoutAll()
				paintPin()
				if overlay.onChange then
					overlay.onChange()
				end
			end
		end
		overlay = { name = name, get = get, set = set, onChange = nil :: (() -> ())? }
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
				ui.Head.Visible = open
				ui.Frame.BackgroundTransparency = if open then 0 else Config.Theme.OverlayTransparency
				if state.x and state.y then
					context.place(ui.Frame, { x = state.x, y = state.y })
				else
					ui.Frame.Parent = context.container
				end
			end,
			update = function()
				if visible() then
					local source = options.Text
					if type(source) == "function" then
						-- one broken overlay must not stop the others
						local ok, result = pcall(source)
						ui.Text.Text = if ok then tostring(result) else `⚠ {result}`
					else
						ui.Text.Text = source
					end
				end
			end,
			reset = function()
				state.x, state.y = nil, nil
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
			local first: First = options or {}
			local entry = add({
				Name = "Performance",
				Show = first.Show,
				Pinned = first.Pinned,
				Text = function()
					return text
				end,
			})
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
				local low = entry.frame.AbsolutePosition
				local high = low + entry.frame.AbsoluteSize
				if entry.visible() and point.X >= low.X and point.X <= high.X and point.Y >= low.Y and point.Y <= high.Y then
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
