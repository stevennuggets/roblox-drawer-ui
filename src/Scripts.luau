--!strict
-- What a script draws, in a window that is as large as that: with a header to move it and put it away, and in VR on a
-- board of its own, as a ScreenGui is on Roblox's there.
-- A ScreenGui can't be in a window. So what is in it goes on a stage in there, which is as large as the screen, and the
-- window shows the part of it that has something on it. A script that moves or hides its frames does that as before.
-- shortcut: one that looks for them in its ScreenGui later (gui.Main) doesn't find them. Then the user switches this off.
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local VR = require("./VR")

local Theme = Config.Theme
local Scripts = {}

local WAIT = 60 -- seconds: what comes later isn't from the script that was run. Many load for a while first
local SETTLE = 1 -- seconds for a script to finish what it does with its ScreenGui
local DEEP = 6 -- how far down to look for what can be seen
local WHOLE = 0.98 -- what covers that much of the stage is behind the rest, not a part of the script's own window
local NARROW = 200 -- pixels: its header has a name and a button

export type Context = {
	gui: GuiObject, -- all of the screen
	layer: (way: string) -> Frame?, -- its board in VR
	again: (way: string) -> (), -- that comes in front of the player
	place: (object: GuiObject, point: Config.Point) -> (),
	-- Makes its buttons work and gives it the theme's colors. hide: for the one that closes it
	dress: (ui: Builder.Side, way: string, hide: () -> ()) -> (),
	changed: () -> (), -- one was put away, or came back
}
type Stage = { gui: ScreenGui, frame: Frame, connections: { RBXScriptConnection } }
type Window = {
	way: string,
	ui: Builder.Side,
	view: Frame, -- below the header
	parent: Instance?, -- where it was put last: the screen, or its board
	stages: { Stage },
	hidden: boolean, -- by the user
	size: Vector2,
	moved: boolean, -- its size just changed
	placed: boolean,
}
export type Scripts = {
	Expect: (name: string?) -> (), -- that script is run now: what it draws goes in a window. nil: one that is left alone
	Covers: (way: string, point: Vector3) -> boolean, -- there is something, there on its board
	FrameOf: (way: string) -> GuiObject?,
	Ways: () -> { string }, -- the boards that have a window now
	Hidden: () -> boolean, -- one was put away
	Show: () -> (), -- all of them again
	Destroy: () -> (),
}

local function draws(object: GuiObject): boolean
	if object.BackgroundTransparency < 1 or object:IsA("ScrollingFrame") or object:IsA("ViewportFrame") then
		return true
	elseif object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		return object.Text ~= "" and object.TextTransparency < 1
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
		return object.Image ~= "" and object.ImageTransparency < 1
	end
	return false
end

-- The part of the stage where something can be seen, from its corner. nil: nothing is there
local function bounds(stage: Frame): (Vector2?, Vector2?)
	local from, size = stage.AbsolutePosition, stage.AbsoluteSize
	local low, high = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	local whole = false
	local function look(parent: Instance, start: Vector2, finish: Vector2, deep: number)
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") then
				if child:IsA("Folder") and deep < DEEP then
					look(child, start, finish, deep + 1)
				end
				continue
			elseif not child.Visible or (child:IsA("CanvasGroup") and child.GroupTransparency >= 1) then
				continue
			end
			local at, large = child.AbsolutePosition - from, child.AbsoluteSize
			local first, last = at:Max(start), (at + large):Min(finish)
			local seen = last.X > first.X and last.Y > first.Y
			local all = large.X >= size.X * WHOLE and large.Y >= size.Y * WHOLE
			local shows = seen and draws(child)
			if shows and all then
				whole = true
			elseif shows then
				low, high = low:Min(first), high:Max(last)
			end
			if deep < DEEP and not (child.ClipsDescendants and (not seen or (shows and not all))) then
				if child.ClipsDescendants then
					look(child, first, last, deep + 1)
				else
					look(child, start, finish, deep + 1)
				end
			end
		end
	end
	if stage.Visible then
		look(stage, Vector2.zero, size, 1)
	end
	if low.X < high.X then
		return low, high
	elseif whole then
		return Vector2.zero, size
	end
	return nil, nil
end

function Scripts.New(context: Context): Scripts
	local windows: { Window } = {}
	local connections: { RBXScriptConnection } = {}
	local listening = false
	local running: Window? = nil -- where what comes now goes
	local waits = 0 -- until then
	local update: RBXScriptConnection? = nil

	local function shows(window: Window): boolean
		return window.ui.Frame.Visible
	end
	local function layout(window: Window)
		local ui, layer = window.ui, context.layer(window.way)
		local parent: Instance = layer or context.gui
		local screen = if layer then layer.AbsoluteSize else context.gui.AbsoluteSize
		-- All that is on a board has to fit on it, with the header and the bar that moves it
		local room = if layer then Theme.Size.Header + (Theme.Size.Mover + Theme.Space.Tiny) * 2 else 0
		for _, stage in window.stages do
			local size = UDim2.fromOffset(screen.X, screen.Y - room)
			if stage.frame.Size ~= size then
				stage.frame.Size = size
			end
		end
		if window.parent ~= parent then
			window.parent, ui.Frame.Parent, ui.Mover.Parent = parent, parent, if layer then parent else nil
			if layer then
				ui.Frame.AnchorPoint, ui.Frame.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
			else
				window.placed, window.moved = false, true
			end
		end
	end
	local function draw(window: Window)
		layout(window) -- the headset may be on or off since
		local ui = window.ui
		local low, high = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
		for _, stage in window.stages do
			stage.frame.Visible = stage.gui.Enabled and stage.gui.Parent ~= nil
			local from, to = bounds(stage.frame)
			if from and to then
				low, high = low:Min(from), high:Max(to)
			end
		end
		local visible = low.X < high.X and not window.hidden
		ui.Frame.Visible = visible
		ui.Mover.Visible = visible
		if low.X >= high.X then
			return
		end
		local inside = high - low
		local size = Vector2.new(math.max(NARROW, inside.X), inside.Y)
		local off = Vector2.new((size.X - inside.X) / 2, 0) - low
		for _, stage in window.stages do
			stage.frame.Position = UDim2.fromOffset(off.X, off.Y)
		end
		if size ~= window.size then
			window.size, window.moved = size, true
			ui.Frame.Size = UDim2.fromOffset(size.X, size.Y + Theme.Size.Header)
			ui.Mover.Position = UDim2.new(0.5, 0, 0.5, (size.Y + Theme.Size.Header) / 2 + Theme.Space.Tiny)
		elseif window.moved and visible then -- a frame later: Roblox knows its size by then
			window.moved = false
			if ui.Frame.Parent == context.gui then
				local screen, large = context.gui.AbsoluteSize, ui.Frame.Size
				local step = (table.find(windows, window) or 1) - 1
				context.place(ui.Frame, if window.placed
					then { x = ui.Frame.Position.X.Offset, y = ui.Frame.Position.Y.Offset }
					else { x = (screen.X - large.X.Offset) / 2 + step * 40, y = (screen.Y - large.Y.Offset) / 2 + step * 40 })
				window.placed = true
			end
		end
	end
	local function remove(window: Window)
		local index = table.find(windows, window)
		if index then
			table.remove(windows, index)
		end
		if running == window then
			running = nil
		end
		window.ui.Frame:Destroy()
		window.ui.Mover:Destroy()
		if #windows == 0 and update then
			update:Disconnect()
			update = nil
		end
		context.changed()
	end
	local function open(name: string): Window
		local taken: { [string]: boolean } = {}
		for _, other in windows do
			taken[other.way] = true
		end
		local index = 1
		while taken[VR.Script(index)] do
			index += 1
		end
		local ui = Builder.Side()
		local view = Instance.new("Frame")
		view.Name, view.BackgroundTransparency, view.ClipsDescendants = "View", 1, true
		view.Position, view.Size = UDim2.fromOffset(0, Theme.Size.Header), UDim2.new(1, 0, 1, -Theme.Size.Header)
		view.Parent = ui.Frame
		ui.Frame.Name, ui.Frame.Visible, ui.Frame.ZIndex = "Script", false, 6
		ui.Title.Text, ui.Close.Visible, ui.List.Visible = name, true, false
		local window: Window = {
			way = VR.Script(index), ui = ui, view = view, parent = nil, stages = {}, hidden = false, size = Vector2.zero, moved = false, placed = false,
		}
		table.insert(windows, window)
		context.dress(ui, window.way, function()
			window.hidden = true
			draw(window)
			context.changed()
		end)
		context.again(window.way)
		update = update or RunService.RenderStepped:Connect(function()
			for _, each in table.clone(windows) do
				draw(each)
			end
		end)
		return window
	end

	-- Moves over what is in it, and what the script adds to it later
	local function host(window: Window, gui: ScreenGui)
		local frame = Instance.new("Frame")
		frame.Name, frame.BackgroundTransparency, frame.ZIndex = "Stage", 1, gui.DisplayOrder
		frame.Parent = window.view
		local stage: Stage = { gui = gui, frame = frame, connections = {} }
		local function move(object: Instance)
			if object:IsA("GuiObject") or object:IsA("UIBase") or object:IsA("Folder") then
				object.Parent = frame
			end
		end
		for _, object in gui:GetChildren() do
			move(object)
		end
		table.insert(stage.connections, gui.ChildAdded:Connect(function(object)
			task.defer(move, object) -- Roblox doesn't allow another Parent while it sets this one
		end))
		table.insert(stage.connections, gui.Destroying:Connect(function()
			for _, connection in stage.connections do
				connection:Disconnect()
			end
			frame:Destroy()
			table.remove(window.stages, table.find(window.stages, stage))
			if running == window then -- one that asks for a key shows its real window after that
				waits = os.clock() + WAIT
			elseif #window.stages == 0 then
				remove(window)
			end
		end))
		table.insert(window.stages, stage)
	end
	local pending: { name: string, window: Window? }? = nil
	local function listen()
		listening = true
		local places: { Instance } = { CoreGui }
		pcall(function() -- a normal LocalScript has none
			local own = gethui()
			if own ~= CoreGui then
				table.insert(places, own)
			end
		end)
		for _, place in places do
			table.insert(connections, place.ChildAdded:Connect(function(object)
				local from = pending
				if not from or os.clock() > waits or not object:IsA("ScreenGui") then
					return
				end
				task.delay(SETTLE, function()
					-- Those of this library float by themselves
					if not listening or object.Parent == nil or string.find(object.Name, "^DrawerUI_") then
						return
					end
					local window = from.window
					if not window or not table.find(windows, window) then
						window = open(from.name)
						from.window = window
						if pending == from then
							running = window
						end
					end
					host(window :: Window, object)
				end)
			end))
		end
	end

	return {
		Expect = function(name)
			local before = running
			running, pending, waits = nil, if name then { name = name, window = nil } else nil, os.clock() + WAIT
			if before and #before.stages == 0 then
				remove(before)
			end
			if name and not listening then
				listen()
			end
		end,
		Covers = function(way, point)
			for _, window in windows do
				if window.way == way and shows(window) then
					return Builder.Covers(window.ui.Frame, point) or Builder.Covers(window.ui.Mover, point)
				end
			end
			return false
		end,
		FrameOf = function(way)
			for _, window in windows do
				if window.way == way then
					return window.ui.Frame
				end
			end
			return nil
		end,
		Ways = function()
			local ways = {}
			for _, window in windows do
				if shows(window) then
					table.insert(ways, window.way)
				end
			end
			return ways
		end,
		Hidden = function()
			for _, window in windows do
				if window.hidden then
					return true
				end
			end
			return false
		end,
		Show = function()
			for _, window in windows do
				if window.hidden then
					window.hidden = false
					context.again(window.way)
				end
			end
			context.changed()
		end,
		Destroy = function()
			listening = false
			for _, connection in connections do
				connection:Disconnect()
			end
			if update then
				update:Disconnect()
				update = nil
			end
			for _, window in windows do
				for _, stage in window.stages do
					for _, connection in stage.connections do
						connection:Disconnect()
					end
					for _, object in stage.frame:GetChildren() do
						object.Parent = stage.gui -- the script goes on without this library
					end
				end
				window.ui.Frame:Destroy()
				window.ui.Mover:Destroy()
			end
			table.clear(windows)
		end,
	}
end

return Scripts
