--!strict
-- In VR, the menu as a headset's own: while it is open, the game goes dark, the game's UI is out of the way, a bar with
-- the time is below it, and beside it are up to two more windows:
-- a tab with a Side, or an app that was opened with its button on the bar, see TabOptions.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local VR = require("./VR")

local Theme = Config.Theme

local Dashboard = {}

-- way: VR.Left or VR.Right. tab: what is in it. home: the tab that has this as its Side. since: a higher one was opened later
export type Side = { way: string, ui: Builder.Side, tab: string?, home: string?, since: number }
export type Context = {
	look: { Dashboard: boolean, DashboardDark: number },
	board: VR.Board,
	bar: Builder.Dashboard,
	full: () -> boolean, -- the one in the middle takes up all there is
	skin: (root: Instance) -> (),
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	covered: () -> boolean, -- something else is where the bar goes
}
export type Dashboard = {
	Sides: { Side },
	Show: (on: boolean, minimized: boolean) -> (), -- also after a setting changed
	Shows: (way: string) -> boolean, -- that board, now
	Covers: (way: string, point: Vector3) -> boolean, -- there is something, there
	Use: (side: string, tab: string) -> (), -- "Left" or "Right"
	Arrange: (size: UDim2, scale: number) -> (), -- as large as the middle one
	-- It is only in a window while that is open. size: of the window, for one that draws all of it itself. Else it has cards
	AddApp: (tab: string, icon: string, size: Vector2?) -> Builder.AppButton,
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
		local known: { [LayerCollector]: boolean } = {}
		local function add(object: Instance)
			if object:IsA("LayerCollector") and not string.find(object.Name, "^DrawerUI_") then
				known[object] = true
			end
		end
		if gui then
			for _, object in gui:GetDescendants() do
				add(object)
			end
			on(gui.DescendantAdded, add)
			on(gui.DescendantRemoving, function(object: any)
				known[object] = nil
				if hidden[object] then -- the game may use it again later
					hidden[object] = nil
					object.Enabled = true
				end
			end)
		end
		on(RunService.RenderStepped, function()
			for object in known do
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
