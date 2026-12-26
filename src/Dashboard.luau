--!strict
-- In VR, the menu as a headset's own: while it is open, the game goes dark, the game's UI is out of the way, a bar with
-- the time is below it, and a window on each side shows another tab.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local VR = require("./VR")

local Theme = Config.Theme

local Dashboard = {}

-- way: VR.Left or VR.Right. tab: the one it shows, nil if there are none left for it
export type Side = { way: string, ui: Builder.Side, tab: string? }
export type Context = {
	look: { Dashboard: boolean, DashboardDark: number, DashboardWindows: boolean },
	board: VR.Board,
	bar: Builder.Dashboard,
	picked: { [string]: string }, -- the tab the user picked for each side. Saved
	save: () -> (),
	tabs: () -> { string }, -- all of them, in order
	current: () -> string?, -- the one in the middle
	full: () -> boolean, -- the one in the middle takes up all there is
	empty: (tab: string) -> boolean, -- not worth a window by itself
	changed: () -> (), -- a window has another tab
	skin: (root: Instance) -> (),
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	covered: () -> boolean, -- something else is where the bar goes
}
export type Dashboard = {
	Sides: { Side },
	Show: (on: boolean, minimized: boolean) -> (), -- also after a setting changed
	Shows: (way: string) -> boolean, -- that board, now
	Covers: (way: string, point: Vector3) -> boolean, -- there is something, there
	Arrange: (size: UDim2, scale: number) -> (), -- picks the tabs, for windows as large as the middle one
	ListOf: (tab: string) -> ScrollingFrame?, -- where its card goes, if a window at the side has it
	Swap: (tab: string) -> boolean, -- it goes to the middle, and the one from there takes its place. False: no need
	Step: (side: Side, by: number) -> (), -- to the next tab that no window has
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
		return context.look.Dashboard and context.look.DashboardWindows and board.Floats() and not context.full()
	end
	local function free(tab: string, but: Side): boolean
		for _, side in sides do
			if side ~= but and side.tab == tab then
				return false
			end
		end
		return tab ~= context.current()
	end
	local function set(side: Side, tab: string?)
		if side.tab ~= tab then
			side.tab = tab
			side.ui.Title.Text = tab or ""
			side.ui.List.CanvasPosition = Vector2.zero
		end
	end
	local function pick(side: Side, tab: string?)
		set(side, tab)
		if tab then
			context.picked[side.way] = tab
			context.save()
		end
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
	local function frameOf(way: string): GuiObject
		for _, side in sides do
			if side.way == way then
				return side.ui.Frame
			end
		end
		return bar.Frame
	end
	local function paint()
		context.skin(bar.Frame)
		for _, side in sides do
			context.skin(side.ui.Frame)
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
			return shows(way) and Builder.Covers(frameOf(way), point)
		end,
		Arrange = function(size, scale)
			local tabs = context.tabs()
			for _, side in sides do
				local ui = side.ui
				ui.Frame.Size = size
				ui.Scale.Scale = scale
				local wanted, now = context.picked[side.way], side.tab
				local new: string? = nil
				for _, tab in { wanted or "", now or "" } do -- while the script still adds tabs, the one picked may not be there yet
					if not new and table.find(tabs, tab) and free(tab, side) then
						new = tab
					end
				end
				for _, tab in tabs do
					if not new and free(tab, side) and not context.empty(tab) then
						new = tab
					end
				end
				set(side, new)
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
		Swap = function(tab)
			for _, side in if three() then sides else {} do
				if side.tab == tab then
					pick(side, context.current())
					return true
				end
			end
			return false
		end,
		Step = function(side, by)
			local tabs = context.tabs()
			local at = table.find(tabs, side.tab or "") or 1
			for steps = 1, #tabs - 1 do
				local tab = tabs[(at - 1 + by * steps) % #tabs + 1]
				if free(tab, side) then
					pick(side, tab)
					context.changed()
					return
				end
			end
		end,
		SideOf = function(object)
			for _, side in sides do
				if object == side.ui.Frame or object:IsDescendantOf(side.ui.Frame) then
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
			end
		end,
	}
end

return Dashboard
