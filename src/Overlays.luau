--!strict
-- Small windows over the game. Unpinned ones show only while the panel is open; clicks go through pinned ones when it is closed.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Builder = require("./Builder")
local Config = require("./Config")
local Shades = require("./Shades")
local VR = require("./VR")

local Overlays = {}

-- How it starts. The user can change all of it in the Overlays tab.
export type First = {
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
export type Options = First & {
	Name: string,
	Text: string | () -> string, -- a function runs once a second and after every change
}
export type Context = {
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
export type Look = {
	name: string,
	get: (key: string) -> any, -- one of Config.OverlayLook, and for an overlay "show" | "pin"
	set: (key: string, value: any) -> (),
	save: () -> { [string]: any }, -- all of it but Lines, as it is saved
	load: (values: { [string]: any }) -> (), -- what was saved. What isn't in there or doesn't fit stays.
	resetLook: () -> (),
	resetPosition: () -> (),
}
export type Entry = {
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
export type Overlays = {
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
