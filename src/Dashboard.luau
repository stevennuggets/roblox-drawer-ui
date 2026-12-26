--!strict
-- In VR, the menu as a headset's own: while it is open, the game goes dark, the game's UI is out of the way, and a bar
-- with the time is below it.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local VR = require("./VR")

local Theme = Config.Theme

local Dashboard = {}

export type Context = {
	look: { DashboardDark: number },
	board: VR.Board,
	bar: Builder.Dashboard,
	skin: (root: Instance) -> (),
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	covered: () -> boolean, -- something else is where the bar goes
}
export type Dashboard = {
	Show: (on: boolean) -> (), -- also after a setting or the theme changed
	Covers: (point: Vector3) -> boolean, -- there, on its own board
	Destroy: () -> (),
}

function Dashboard.New(context: Context): Dashboard
	local board, bar = context.board, context.bar
	local shown = false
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
			bar.Frame.Visible = not context.covered()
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
		bar.Frame.Visible = false
	end

	return {
		Show = function(on)
			if on then
				if not shown then
					bar.Frame.Parent = board.Layer(VR.Bar)
					board.Reset(VR.Bar) -- in front of where the player looks now
					start()
				end
				context.skin(bar.Frame)
			elseif shown then
				stop()
				darken(0)
			end
			shown = on
		end,
		Covers = function(point)
			return bar.Frame.Visible and Builder.Covers(bar.Frame, point)
		end,
		Destroy = function()
			if shown then
				stop()
				shown = false
			end
			if effect then
				effect:Destroy()
			end
			bar.Frame:Destroy()
		end,
	}
end

return Dashboard
