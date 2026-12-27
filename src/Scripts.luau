--!strict
-- What a script draws, in a window that is as large as that: with a header to move it and put it away, and in VR on a
-- board of its own, as a ScreenGui is on Roblox's there.
-- A ScreenGui can't be in a window. So what is in it goes on a stage in there, which is as large as the screen, and the
-- window shows the part of it that has something on it. A script that moves or hides its frames does that as before.
-- shortcut: one that looks for them in its ScreenGui later (gui.Main) doesn't find them. Then the user switches this off.
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Builder = require("./Builder")
local Config = require("./Config")
local Keys = require("./Keys")
local VR = require("./VR")

local Theme = Config.Theme
local Scripts = {}

local WAIT = 60 -- seconds: what comes later isn't from the script that was run. Many load for a while first
local SETTLE = 1 -- seconds for a script to finish what it does with its ScreenGui
local DEEP = 6 -- how far down to look for what can be seen
local WHOLE = 0.98 -- what covers that much of the stage is behind the rest, not a part of the script's own window
local STILL = 0.4 -- seconds: a tooltip that goes along with the mouse is no reason to make the window larger
Scripts.Stage = "DrawerUI_Stage" -- the name of what holds a script's own objects: nothing in there is the library's
local NARROW = 200 -- pixels: its header has a name and a button

export type Context = {
	gui: GuiObject, -- all of the screen
	layer: (way: string) -> Frame?, -- its board in VR
	again: (way: string) -> (), -- that comes in front of the player
	place: (object: GuiObject, point: Config.Point) -> (),
	aim: (way: string) -> Vector3?, -- what the laser points at on its board
	-- Makes its buttons work and gives it the theme's colors. hide: for the one that closes it
	dress: (ui: Builder.Side, way: string, hide: () -> ()) -> (),
	changed: () -> (), -- one was put away, or came back
}
type Stage = { gui: ScreenGui, frame: Frame, connections: { RBXScriptConnection } }
-- Many scripts have a title that drags their own frame. That would take it over the edge of the stage, where it is cut off.
-- So the window goes along with it, and once it rests, the frame is put back. From when it was pressed:
type Grab = {
	main: GuiObject,
	stage: Frame,
	at: Vector2, -- of the main piece, on the stage
	size: Vector2,
	from: Vector2, -- the mouse, or the laser
	places: { [GuiObject]: UDim2 },
	window: UDim2,
	off: UDim2,
	moves: boolean,
	held: boolean,
	last: Vector2, -- how far it was, and since when
	since: number,
}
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
	-- The largest piece of it stays where it is, whatever comes and goes around it: else that would slide away from under
	-- the mouse, which hides a tooltip again, and so on. mainAt: where that is in the window
	main: GuiObject?,
	mainAt: Vector2,
	grab: Grab?,
	known: { [GuiObject]: { at: Vector2, since: number } }, -- the pieces: how far from the main one, and since when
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

-- Something that can be seen on the stage. at: its corner, from that of the stage. low, high: what isn't past the edges
type Piece = { object: GuiObject, at: Vector2, low: Vector2, high: Vector2 }
-- Without those that are inside of another. Also whether something covers all of the stage
local function look(stage: Frame, pieces: { Piece }): boolean
	local from, size = stage.AbsolutePosition, stage.AbsoluteSize
	local whole = false
	local function go(parent: Instance, start: Vector2, finish: Vector2, on: Piece?, deep: number)
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") then
				if child:IsA("Folder") and deep < DEEP then
					go(child, start, finish, on, deep + 1)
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
			local under: Piece? = on
			if shows and all then
				whole = true
			elseif shows and not (on and first:Max(on.low) == first and last:Min(on.high) == last) then
				local piece: Piece = { object = child :: GuiObject, at = at, low = first, high = last }
				under = piece
				table.insert(pieces, piece)
			end
			if deep < DEEP and not (child.ClipsDescendants and (not seen or (shows and not all))) then
				if child.ClipsDescendants then
					go(child, first, last, under, deep + 1)
				else
					go(child, start, finish, under, deep + 1)
				end
			end
		end
	end
	go(stage, Vector2.zero, size, nil, 1)
	return whole
end

function Scripts.New(context: Context): Scripts
	local windows: { Window } = {}
	local connections: { RBXScriptConnection } = {}
	local listening = false
	local running: Window? = nil -- where what comes now goes
	local waits = 0 -- until then
	local updates: { RBXScriptConnection } = {} -- while there are windows

	local function shows(window: Window): boolean
		return window.ui.Frame.Visible
	end
	local function layout(window: Window)
		local ui, layer = window.ui, context.layer(window.way)
		local parent: Instance = layer or context.gui
		local screen = if layer then layer.AbsoluteSize else context.gui.AbsoluteSize
		-- All that is on a board has to fit on it, with the header and the bar that moves it
		local room = if layer then Theme.Size.Header + Theme.Size.Mover + Theme.Space.Tiny else 0
		for _, stage in window.stages do
			local size = UDim2.fromOffset(screen.X, screen.Y - room)
			if stage.frame.Size ~= size then
				stage.frame.Size = size
			end
		end
		if window.parent ~= parent then
			window.parent, ui.Frame.Parent, ui.Mover.Parent = parent, parent, if layer then parent else nil
			ui.Frame.AnchorPoint, window.placed = Vector2.zero, false
		end
	end
	-- What the window shows of the stages
	local function measure(window: Window): (Vector2?, Vector2?, Vector2)
		local pieces: { Piece }, whole = {}, nil :: Vector2?
		for _, stage in window.stages do
			stage.frame.Visible = stage.gui.Enabled and stage.gui.Parent ~= nil
			if stage.frame.Visible and look(stage.frame, pieces) then
				whole = stage.frame.AbsoluteSize
			end
		end
		local main: Piece?, area = nil, 0
		for _, piece in pieces do
			local size = piece.object.AbsoluteSize
			if piece.object == window.main then
				main = piece
				break
			elseif size.X * size.Y > area then
				main, area = piece, size.X * size.Y
			end
		end
		window.main = if main then main.object else nil
		if not main then
			window.known = {}
			return if whole then Vector2.zero else nil, whole, Vector2.zero
		end
		local low, high, now, known = main.low, main.high, os.clock(), {}
		for _, piece in pieces do
			local at = piece.at - main.at
			local before = window.known[piece.object]
			if not before or (before.at - at).Magnitude > 1 then
				before = { at = at, since = now }
			end
			known[piece.object] = before
			if now - before.since >= STILL then
				low, high = low:Min(piece.low), high:Max(piece.high)
			end
		end
		window.known = known
		return low, high, main.low
	end
	local function pointerOn(window: Window): Vector2?
		if window.parent == context.gui then
			return UserInputService:GetMouseLocation()
		end
		local at = context.aim(window.way)
		return if at then Vector2.new(at.X, at.Y) else nil
	end
	local function grab(window: Window)
		local main, from = window.main, pointerOn(window)
		window.grab = nil
		for _, stage in window.stages do
			if main and from and main:IsDescendantOf(stage.frame) then
				local places = {}
				for _, object in stage.frame:GetChildren() do -- such as a shadow that goes along
					if object:IsA("GuiObject") then
						places[object] = object.Position
					end
				end
				local object: Instance? = main
				while object and object ~= stage.frame do
					if object:IsA("GuiObject") then
						places[object] = object.Position
					end
					object = object.Parent
				end
				window.grab = {
					main = main, stage = stage.frame, at = main.AbsolutePosition - stage.frame.AbsolutePosition, size = main.AbsoluteSize, from = from,
					places = places, window = window.ui.Frame.Position, off = stage.frame.Position, moves = false, held = true, last = Vector2.zero, since = 0,
				}
			end
		end
	end
	-- Whether the script's frame is being dragged. Then nothing is measured
	local function dragged(window: Window): boolean
		local now = window.grab
		if not now then
			return false
		end
		local main, onBoard = now.main, window.parent ~= context.gui
		if not main:IsDescendantOf(now.stage) or not main.Visible or main.AbsoluteSize ~= now.size or window.hidden then
			window.grab = nil
			return false
		end
		local by = main.AbsolutePosition - now.stage.AbsolutePosition - now.at
		if not now.moves then
			local to = pointerOn(window)
			local pulled = if to then to - now.from else Vector2.zero
			-- With the mouse, about the same way. Else it is a menu that folds
			now.moves = now.held
				and by.Magnitude > 1
				and pulled.Magnitude >= (if onBoard then Theme.Size.PullStart else Theme.Size.DragStart)
				and by.Unit:Dot(pulled.Unit) > 0.7
			if not now.moves then
				if not now.held then
					window.grab = nil
				end
				return false
			end
		end
		for _, stage in window.stages do
			stage.frame.Position = now.off - UDim2.fromOffset(by.X, by.Y)
		end
		if not onBoard then
			window.ui.Frame.Position = now.window + UDim2.fromOffset(by.X, by.Y)
		end
		if now.held or (by - now.last).Magnitude > 1 then
			now.last, now.since = by, os.clock()
		elseif os.clock() - now.since >= STILL then -- some glide on after it is let go
			for object, place in now.places do
				object.Position = place
			end
			for _, stage in window.stages do
				stage.frame.Position = now.off
			end
			window.grab, window.moved = nil, true -- back on the screen, if it is past its edge
		end
		return true
	end
	local function draw(window: Window)
		layout(window) -- the headset may be on or off since
		if dragged(window) then
			return
		end
		local ui, before = window.ui, window.main
		local low, high, main = measure(window)
		local visible = low ~= nil and not window.hidden
		ui.Frame.Visible, ui.Mover.Visible = visible, visible
		if not low or not high then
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
		end
		local screen, large, mainAt = (window.parent :: GuiObject).AbsoluteSize, size + Vector2.new(0, Theme.Size.Header), main + off
		local onBoard = window.parent ~= context.gui
		local at = Vector2.new(ui.Frame.Position.X.Offset, ui.Frame.Position.Y.Offset)
		if not window.placed or (onBoard and window.main ~= before) then
			local step = if onBoard then 0 else (table.find(windows, window) or 1) - 1
			at = (screen - large) / 2 + Vector2.new(step, step) * 40
			window.placed = true
		elseif window.main == before then
			at += window.mainAt - mainAt
		end
		window.mainAt = mainAt
		if onBoard then
			local most = screen - large - Vector2.new(0, Theme.Size.Mover + Theme.Space.Tiny)
			at = at:Min(most):Max(Vector2.zero)
			ui.Mover.Position = UDim2.fromOffset(at.X + large.X / 2, at.Y + large.Y + Theme.Space.Tiny)
		end
		ui.Frame.Position = UDim2.fromOffset(at.X, at.Y)
		if window.moved and window.size == size and visible and not onBoard then
			window.moved = false
			context.place(ui.Frame, { x = at.X, y = at.Y })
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
		if #windows == 0 then
			for _, connection in updates do
				connection:Disconnect()
			end
			table.clear(updates)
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
		local veil = Instance.new("Frame") -- for the laser, see startPull in Controller.luau
		veil.Name, veil.BackgroundTransparency, veil.Size, veil.ZIndex = "Veil", 1, UDim2.fromScale(1, 1), 7
		veil.Parent = ui.Frame
		ui.Frame.Name, ui.Frame.Visible, ui.Frame.ZIndex = "Script", false, 6
		ui.Title.Text, ui.Close.Visible, ui.List.Visible = name, true, false
		local window: Window = {
			way = VR.Script(index), ui = ui, view = view, parent = nil, stages = {}, hidden = false, size = Vector2.zero, moved = false, placed = false,
			main = nil, mainAt = Vector2.zero, grab = nil, known = {},
		}
		table.insert(windows, window)
		context.dress(ui, window.way, function()
			window.hidden = true
			draw(window)
			context.changed()
		end)
		context.again(window.way)
		if #updates == 0 then
			table.insert(updates, RunService.RenderStepped:Connect(function()
				for _, each in table.clone(windows) do
					draw(each)
				end
			end))
			table.insert(updates, UserInputService.InputBegan:Connect(function(input)
				for _, each in if Keys.IsPress(input) then windows else {} do
					local at = if each.parent == context.gui then input.Position else context.aim(each.way)
					if at and shows(each) and Builder.Covers(each.view, at) then
						grab(each)
					end
				end
			end))
			table.insert(updates, UserInputService.InputEnded:Connect(function(input)
				for _, each in if Keys.IsPress(input) then windows else {} do
					if each.grab then
						each.grab.held = false
					end
				end
			end))
		end
		return window
	end

	-- Moves over what is in it, and what the script adds to it later
	local function host(window: Window, gui: ScreenGui)
		local frame = Instance.new("Frame")
		frame.Name, frame.BackgroundTransparency, frame.ZIndex = Scripts.Stage, 1, gui.DisplayOrder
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
			for _, connection in updates do
				connection:Disconnect()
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
