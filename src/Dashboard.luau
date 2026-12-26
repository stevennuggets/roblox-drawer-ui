--!strict
-- In VR, the menu as a headset's own: while it is open, the game goes dark, the game's UI is out of the way, a bar with
-- the time is below it, and a script can have a window on each side, see TabOptions.Side.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local VR = require("./VR")

local Theme = Config.Theme

local Dashboard = {}

-- way: VR.Left or VR.Right. tab: the one it is for, nil if the script has none
export type Side = { way: string, ui: Builder.Side, tab: string? }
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
	ListOf: (tab: string) -> ScrollingFrame?, -- where its card goes, if a window at the side has it
	SideOf: (object: Instance) -> Side?, -- the window it is in
	Paint: () -> (), -- the theme changed
	Destroy: () -> (),
}

function Dashboard.New(context: Context): Dashboard
	local board, bar = context.board, context.bar
	local shown, folded = false, false
	local sides: { Side } = {
		{ way = VR.Left, ui = Builder.Side(), tab = nil },
		{ way = VR.Right, ui = Builder.Side(), tab = nil },
	}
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
			return Builder.Covers(bar.Frame, point)
		end,
		Use = function(name, tab)
			local side = if name == "Left" then sides[1] else sides[2]
			assert(name == "Left" or name == "Right", "DrawerUI: Side is Left or Right")
			assert(not side.tab, `DrawerUI: "{side.tab}" is at the {name} already`)
			side.tab, side.ui.Title.Text = tab, tab
		end,
		Arrange = function(size, scale)
			for _, side in sides do
				side.ui.Frame.Size, side.ui.Scale.Scale = size, scale
				side.ui.Mover.Position = UDim2.new(0.5, 0, 0.5, size.Y.Offset * scale / 2)
			end
		end,
		ListOf = function(tab)
			for _, side in if three() then sides else {} do
				if side.tab == tab then
					return side.ui.List
				end
			end
			return nil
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
			for _, side in sides do
				side.ui.Frame:Destroy()
				side.ui.Mover:Destroy()
			end
		end,
	}
end

return Dashboard
