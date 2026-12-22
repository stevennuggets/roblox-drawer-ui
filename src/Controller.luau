--!strict
-- The library itself: CreateWindow, tabs, controls, tweens, input, saving and cleanup.
local ContextActionService = game:GetService("ContextActionService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Builder = require("./Builder")
local BuiltinTabs = require("./BuiltinTabs")
local Config = require("./Config")

local Theme = Config.Theme

export type Element<T> = { Get: (self: any) -> T, Set: (self: any, value: T) -> () }

-- Flag: the name a value is saved under; without one it isn't saved.
-- Callback: runs on every change, and once at the start if a saved value replaced the default.
export type ToggleOptions = {
	Name: string,
	Default: boolean,
	Flag: string?,
	Callback: ((value: boolean) -> ())?,
	Disabled: (() -> boolean)?,
}
export type SliderOptions = {
	Name: string,
	Min: number,
	Max: number,
	Increment: number?,
	Suffix: string?,
	Live: boolean?, -- false: applies when the slider is let go, not while it moves
	Default: number,
	Flag: string?,
	Callback: ((value: number) -> ())?,
	Disabled: (() -> boolean)?,
}
export type DropdownOptions = {
	Name: string,
	Options: { string },
	Default: string,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: (() -> boolean)?,
}
export type MultiOptions = {
	Name: string,
	Options: { string },
	Default: { string },
	Flag: string?,
	Callback: ((value: { string }) -> ())?,
	Disabled: (() -> boolean)?,
}
export type TextboxOptions = {
	Name: string,
	Placeholder: string?,
	MaxLength: number?,
	Default: string,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: (() -> boolean)?,
}
export type ColorOptions = {
	Name: string,
	Default: Color3,
	Flag: string?,
	Callback: ((value: Color3) -> ())?,
	Disabled: (() -> boolean)?,
}
-- Callback: the key was changed. Pressed: the key was pressed.
export type KeybindOptions = {
	Name: string,
	Default: Enum.KeyCode, -- None for no key
	Pressed: (() -> ())?,
	Flag: string?,
	Callback: ((value: Enum.KeyCode) -> ())?,
	Disabled: (() -> boolean)?,
}
-- Confirm: the button shows this text and needs a second press
export type ButtonOptions = { Name: string, Callback: () -> (), Confirm: string?, Disabled: (() -> boolean)? }

export type Tab = {
	AddToggle: (self: any, options: ToggleOptions) -> Element<boolean>,
	AddSlider: (self: any, options: SliderOptions) -> Element<number>,
	AddDropdown: (self: any, options: DropdownOptions) -> Element<string>,
	AddMultiDropdown: (self: any, options: MultiOptions) -> Element<{ string }>,
	AddTextbox: (self: any, options: TextboxOptions) -> Element<string>,
	AddColorPicker: (self: any, options: ColorOptions) -> Element<Color3>,
	AddKeybind: (self: any, options: KeybindOptions) -> Element<Enum.KeyCode>,
	AddButton: (self: any, options: ButtonOptions) -> (),
	AddLabel: (self: any, text: string | () -> string) -> (),
}
export type Window = {
	AddTab: (self: any, options: { Name: string, Icon: string? }) -> Tab,
	AddLayoutTab: (self: any) -> (), -- lets the user pick the panel's shape
	AddSettingsTab: (self: any) -> (), -- theme, size, key, export / import / reset
	Open: (self: any) -> (),
	Close: (self: any) -> (),
	Toggle: (self: any) -> (),
	IsOpen: (self: any) -> boolean,
	Destroy: (self: any) -> (),
}
export type WindowOptions = {
	Title: string,
	Store: Config.Store?, -- without one nothing is saved
	Open: boolean?, -- open on the first run; after that the saved state decides
	Parent: Instance?, -- default gethui(), else CoreGui. In a normal LocalScript pass PlayerGui.

	-- First-run values of what the Layout and Settings tabs change
	ToggleKey: Enum.KeyCode?, -- default RightControl
	Theme: string?, -- "Midnight" (default) | "Dark" | "Light"
	Accent: Color3?,
	Mode: string?, -- "Drawer" (default) | "Floating"
	Edge: string?, -- "Right" (default) | "Left" | "Top" | "Bottom"
	Tabs: string?, -- "Left" (default) | "Right" | "Top" | "Bottom"
}

-- Where the drawer sits on each edge, and which AnchorPoint puts it just off screen or fully in, at any size.
-- inner: the side of the drawer (0 or 1) that faces the screen. grow: which way dragging that side makes it bigger.
type Edge = { at: UDim2, closed: Vector2, open: Vector2, inner: number, grow: Vector2 }
local EDGES: { [string]: Edge } = {
	Right = {
		at = UDim2.fromScale(1, 0),
		closed = Vector2.new(0, 0),
		open = Vector2.new(1, 0),
		inner = 0,
		grow = Vector2.new(-1, 0),
	},
	Left = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(1, 0),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(1, 0),
	},
	Top = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(0, 1),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(0, 1),
	},
	Bottom = {
		at = UDim2.fromScale(0, 1),
		closed = Vector2.new(0, 0),
		open = Vector2.new(0, 1),
		inner = 0,
		grow = Vector2.new(0, -1),
	},
}

local function onHover(object: GuiObject, paint: (hot: boolean) -> ())
	local function on()
		paint(true)
	end
	local function off()
		paint(false)
	end
	object.MouseEnter:Connect(on)
	object.SelectionGained:Connect(on)
	object.MouseLeave:Connect(off)
	object.SelectionLost:Connect(off)
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

type Drag = { input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())? }

local DrawerUI = { FileStore = Config.FileStore, AttributeStore = Config.AttributeStore, Version = Config.Version }

function DrawerUI.CreateWindow(_: any, options: WindowOptions): Window
	local title = options.Title
	local store = options.Store
	local layout: BuiltinTabs.Layout = {
		Mode = options.Mode or "Drawer",
		Edge = options.Edge or "Right",
		Tabs = options.Tabs or "Left",
		TabNames = false,
		Pages = true,
		Width = Theme.Size.Width,
		Height = Theme.Size.Height,
		TabSize = "Fill",
		TabWidth = 48,
		TabHeight = 38,
		Follow = false,
		PaneWidth = 320,
		PaneMin = 280,
		Opacity = 35,
	}
	local look: BuiltinTabs.Look = {
		Theme = options.Theme or "Midnight",
		Accent = options.Accent or Theme.Accent,
		Scale = 100,
		Radius = Theme.Radius,
		ReduceMotion = false,
		ToggleKey = options.ToggleKey or Enum.KeyCode.RightControl,
	}
	local defaultLayout, defaultLook = table.clone(layout), table.clone(look)
	assert(EDGES[layout.Edge] and EDGES[layout.Tabs], "DrawerUI: Edge and Tabs are Right, Left, Top or Bottom")
	assert(layout.Mode == "Drawer" or layout.Mode == "Floating", "DrawerUI: Mode is Drawer or Floating")
	assert(Config.Palettes[look.Theme], "DrawerUI: Theme is Midnight, Dark or Light")

	-- Running the script again loads a fresh copy of this library, so open windows are recorded where every copy can see them
	local shared_ = if getgenv then getgenv() else _G :: any
	shared_.DrawerUIWindows = shared_.DrawerUIWindows or {}
	local windows: { [string]: Window } = shared_.DrawerUIWindows
	if windows[title] then
		windows[title]:Destroy()
	end

	-- --- saving ---
	local saved = Config.CleanSaved(nil)
	if store then
		local ok, result = pcall(store.Load)
		if ok then
			saved = Config.CleanSaved(result)
		else
			warn(`DrawerUI: couldn't load settings, changes won't be saved this time: {result}`)
			store = nil
		end
	end
	-- Dragging resizes the drawer even in a script without a Layout tab, so its size is read here
	for key, limit in Config.Limits :: { [string]: NumberRange } do
		(layout :: any)[key] = Config.CleanNumber(saved.values[`ui{key}`], limit.Min, limit.Max, 1) or (layout :: any)[key]
	end
	local saving: thread? = nil
	local function saveNow()
		saving = nil
		if store then
			local ok, err = pcall(store.Save, saved)
			if not ok then
				warn(`DrawerUI: couldn't save settings: {err}`)
			end
		end
	end
	local function queueSave()
		if not saving then
			saving = task.delay(Theme.SaveDelay, saveNow)
		end
	end

	-- --- window ---
	local shell = Builder.Shell(title, UserInputService.KeyboardEnabled)
	local gui, dim, handle, drawer, scroll = shell.Gui, shell.Dim, shell.Handle, shell.Drawer, shell.Scroll

	type TabRecord = {
		name: string,
		select: () -> (),
		paint: () -> (),
		layout: (size: Vector2, showName: boolean, paneWidth: number) -> (),
		card: Frame,
		pane: ScrollingFrame,
	}
	type Record = { get: () -> any, set: (value: any) -> (), default: any }
	local isOpen, destroyed, hovered = false, false, false
	local tabs: { TabRecord } = {}
	local currentTab: string? = nil
	local records: { [string]: Record } = {} -- by flag, for export, import and reset
	local refreshers: { () -> () } = {} -- labels and Disabled functions, run after every change
	local painters: { () -> () } = {} -- colors that depend on state, run when the theme changes
	local drag: Drag? = nil
	local recording: { key: Enum.KeyCode?, finish: (key: Enum.KeyCode?) -> () }? = nil
	local toggleAction, panelAction = `DrawerUI/{title}/Toggle`, `DrawerUI/{title}/Panel`
	local color: { [string]: Color3 } = {}

	local following = false -- the tab bar and the panes scroll as one

	-- Every section side by side, each in its own pane
	local function columns(): boolean
		return saved.full or (layout.Mode == "Drawer" and (layout.Edge == "Top" or layout.Edge == "Bottom"))
	end
	-- A floating window can stay open over the game, so keys are its own only while the mouse is on it
	local function aimed(): boolean
		return layout.Mode ~= "Floating" or saved.full or hovered
	end
	-- At least half of it is on screen
	local function inView(pane: ScrollingFrame): boolean
		local left, width = pane.AbsolutePosition.X, pane.AbsoluteSize.X
		local from, to = scroll.AbsolutePosition.X, scroll.AbsolutePosition.X + scroll.AbsoluteSize.X
		return math.min(left + width, to) - math.max(left, from) >= width / 2
	end

	local function refresh()
		for _, run in refreshers do
			run()
		end
	end

	-- --- colors ---
	local function tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
		-- A zero-length tween still fires Completed
		local still = look.ReduceMotion or GuiService.ReducedMotionEnabled
		local playing = TweenService:Create(instance, if still then TweenInfo.new(0) else info, goal)
		playing:Play()
		return playing
	end

	-- Fills in the colors and corners the builder left as attributes
	local function skin(root: Instance)
		local function fill(instance: Instance)
			for name, value in instance:GetAttributes() do
				if name == "Rounding" then
					(instance :: UICorner).CornerRadius = UDim.new(0, look.Radius * (value :: any))
				else
					(instance :: any)[name] = color[value :: any]
				end
			end
		end
		fill(root)
		for _, descendant in root:GetDescendants() do
			fill(descendant)
		end
	end

	local function hoverRow(row: GuiObject)
		onHover(row, function(hot)
			tween(row, Theme.Tween.Hover, { BackgroundColor3 = if hot then color.Hover else color.Card })
		end)
	end

	-- Hover colors for a bordered box. Returns a function that lights it in the accent color.
	local function hoverBox(box: TextButton | TextBox): (lit: boolean) -> ()
		local object = box :: any
		local stroke = object:FindFirstChildOfClass("UIStroke") :: UIStroke
		local hot, lit = false, false
		local function paint()
			tween(object, Theme.Tween.Hover, {
				BackgroundColor3 = if lit then color.Accent elseif hot then color.Hover else color.Input,
				TextColor3 = if lit then color.OnAccent else color.Text,
			})
			tween(stroke, Theme.Tween.Hover, { Color = if lit or hot then color.Accent else color.Border })
		end
		table.insert(painters, paint)
		onHover(object, function(value)
			hot = value
			paint()
		end)
		return function(value: boolean)
			if lit ~= value then
				lit = value
				paint()
			end
		end
	end

	local function paintFade()
		local typing = UserInputService:GetFocusedTextBox()
		local inUse = hovered or saved.full or drag ~= nil or (typing ~= nil and typing:IsDescendantOf(drawer))
		tween(shell.Fader, Theme.Tween.Fade, { GroupTransparency = if inUse then 0 else 1 - layout.Opacity / 100 })
	end

	-- Scrolls just far enough to show all of an object
	local function reveal(frame: ScrollingFrame, object: GuiObject, axis: Vector2)
		local low = (object.AbsolutePosition - frame.AbsolutePosition):Dot(axis)
		local past = low + (object.AbsoluteSize - frame.AbsoluteSize):Dot(axis)
		local by = if low < 0 then low else math.max(past, 0)
		if by ~= 0 then
			tween(frame, Theme.Tween.Slide, { CanvasPosition = frame.CanvasPosition + axis * by })
		end
	end

	-- --- dragging: sliders, the floating window, the open button ---
	local function setScrolling(enabled: boolean)
		scroll.ScrollingEnabled = enabled
		for _, tab in tabs do
			tab.pane.ScrollingEnabled = enabled
		end
	end
	local function startDrag(input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?)
		drag = { input = input, move = move, finish = finish }
		setScrolling(false) -- a finger on a slider must not scroll the page too
	end
	local function endDrag()
		local ended = drag
		if ended then
			drag = nil
			setScrolling(true)
			if ended.finish then
				ended.finish()
			end
			paintFade()
		end
	end
	local function isDragInput(input: InputObject, mouseType: Enum.UserInputType): boolean
		if not drag then
			return false
		end
		-- a finger keeps its InputObject; a mouse drag moves and ends as other objects
		return input == drag.input
			or (drag.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == mouseType)
	end

	-- Puts the top left corner at a point, kept on screen
	local function place(object: GuiObject, point: Config.Point)
		local screen = gui.AbsoluteSize
		-- AbsoluteSize may not have caught up with a Size that was just set
		local width = if object == drawer then drawer.Size.X.Offset * shell.Scale.Scale else object.AbsoluteSize.X
		object.AnchorPoint = Vector2.zero
		object.Position = UDim2.fromOffset(
			math.clamp(point.x, 0, math.max(0, screen.X - width)),
			math.clamp(point.y, 0, math.max(0, screen.Y - Theme.Size.Handle))
		)
	end

	local draggedAt = 0 -- the click that ends a drag must not open anything
	local function draggable(grip: GuiObject, object: GuiObject, canDrag: () -> boolean, keep: (point: Config.Point) -> ())
		grip.InputBegan:Connect(function(input)
			if not isPress(input) or not canDrag() then
				return
			end
			local from, start = input.Position, object.AbsolutePosition - gui.AbsolutePosition
			local moved: Config.Point? = nil
			startDrag(input, function(position)
				local by = position - from
				if moved or by.Magnitude >= Theme.Size.DragStart then
					local point = { x = start.X + by.X, y = start.Y + by.Y }
					moved = point
					place(object, point)
				end
			end, function()
				if moved then
					draggedAt = os.clock()
					keep({ x = object.Position.X.Offset, y = object.Position.Y.Offset })
					queueSave()
				end
			end)
		end)
	end

	-- --- layout ---
	local slide: Tween? = nil

	local function applyLayout()
		if slide then
			slide:Cancel() -- it may be heading for the old edge
		end
		local size, space = Theme.Size, Theme.Space
		local full, floating = saved.full, layout.Mode == "Floating"
		local minimized = floating and saved.minimized and not full
		local edge = EDGES[layout.Edge]
		local across = edge.grow.X == 0

		-- the drawer, sized before scaling so that the scaled one fits the screen
		local scale, screen = look.Scale / 100, gui.AbsoluteSize
		local width, height = screen.X / scale, screen.Y / scale
		if not full and (floating or not across) then
			width = math.min(width, layout.Width)
		end
		if minimized then
			height = size.Header
		elseif not full and (floating or across) then
			height = math.min(height, layout.Height)
		end
		shell.Scale.Scale = scale
		drawer.Size = UDim2.fromOffset(width, height)
		local parent: Instance = if floating and saved.fade then shell.Fader else gui
		if drawer.Parent ~= parent then
			drawer.Parent = parent
		end
		if floating then
			place(drawer, if full then { x = 0, y = 0 } else saved.window or { x = screen.X, y = size.FloatTop })
		else
			drawer.Position = edge.at
			drawer.AnchorPoint = if isOpen then edge.open else edge.closed
		end
		drawer.Visible = isOpen
		dim.Visible = isOpen and not floating
		dim.BackgroundTransparency = if dim.Visible then Theme.DimTransparency else 1
		if saved.handle then
			place(handle, saved.handle)
		else
			handle.AnchorPoint = Vector2.new(1, 0)
			handle.Position = UDim2.new(1, -size.HandleMargin, 0, size.HandleMargin)
		end

		shell.Main.Visible = not minimized
		shell.Hints.Visible = not minimized and UserInputService.KeyboardEnabled
		shell.Minimize.Visible = floating and not full
		shell.Fade.Visible = floating
		shell.Corner.Visible = floating and not full and not minimized
		shell.Grip.Visible = not floating and not full
		shell.Grip.AnchorPoint = if across then Vector2.new(0, 0.5) else Vector2.new(0.5, 0)
		shell.Grip.Position = if across then UDim2.fromScale(0, edge.inner) else UDim2.fromScale(edge.inner, 0)
		shell.Grip.Size = if across then UDim2.new(1, 0, 0, size.Grip) else UDim2.new(0, size.Grip, 1, 0)
		shell.GripLine.AnchorPoint = Vector2.new(0.5, 0.5)
		shell.GripLine.Position = UDim2.fromScale(0.5, 0.5)
		shell.GripLine.Size = if across then UDim2.new(1, 0, 0, size.GripLine) else UDim2.new(0, size.GripLine, 1, 0)

		-- the tab bar takes one side of the drawer, the page the rest
		local side = layout.Tabs
		local upright = side == "Left" or side == "Right"
		local bar = if #tabs < 2 then 0 elseif upright and layout.TabNames then size.NamedTab + size.TabBar - size.Tab.X else size.TabBar
		local last = side == "Right" or side == "Bottom" -- the bar comes after the page
		local along = if last then 1 else 0
		shell.Tabs.Visible, shell.Divider.Visible = bar > 0, bar > 0
		if upright then
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(along, -along * bar, 0, 0), UDim2.new(0, bar, 1, 0)
			shell.Divider.Position = if last then UDim2.new(1, -bar, 0, 0) else UDim2.fromOffset(bar - 1, 0)
			shell.Divider.Size = UDim2.new(0, 1, 1, 0)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset((1 - along) * bar, 0), UDim2.new(1, -bar, 1, 0)
		else
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(0, 0, along, -along * bar), UDim2.new(1, 0, 0, bar)
			shell.Divider.Position = if last then UDim2.new(0, 0, 1, -bar) else UDim2.fromOffset(0, bar - 1)
			shell.Divider.Size = UDim2.new(1, 0, 0, 1)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset(0, (1 - along) * bar), UDim2.new(1, 0, 1, -bar)
		end
		local axis = if upright then "Y" else "X"
		shell.TabList.FillDirection = if upright then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
		shell.Tabs.ScrollingDirection = (Enum.ScrollingDirection :: any)[axis]
		shell.Tabs.AutomaticCanvasSize = (Enum.AutomaticSize :: any)[axis]

		-- panes side by side, or one column of cards
		local cols, fixed = columns(), layout.TabSize == "Fixed"
		following = cols and layout.Follow and not upright
		scroll.ScrollingDirection = if cols then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
		scroll.AutomaticCanvasSize = if cols then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
		shell.List.FillDirection = if cols then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		local paneWidth = if not fixed
			then Config.Share(width - (if upright then bar else 0) - space.Page * 2, #tabs, space.Small, layout.PaneMin)
			else math.max(if following then layout.TabWidth else layout.PaneWidth, layout.PaneMin)

		-- tabs: under a following bar, the same widths, gaps and margins as the panes
		local margin = if following then space.Page else (size.TabBar - size.Tab.X) / 2
		local gap = if following then space.Small else space.Tiny
		shell.TabList.Padding = UDim.new(0, gap)
		shell.TabPadding.PaddingLeft, shell.TabPadding.PaddingRight = UDim.new(0, margin), UDim.new(0, margin)
		local length = if following
			then paneWidth
			elseif fixed then (if upright then layout.TabHeight else layout.TabWidth)
			else Config.Share(
				(if upright then height - size.Header - shell.Hints.Size.Y.Offset else width) - margin * 2,
				#tabs,
				gap,
				if upright then size.Tab.Y else size.Tab.X
			)
		local tabSize = if upright then Vector2.new(bar - margin * 2, length) else Vector2.new(length, size.Tab.Y)
		local showName = layout.TabNames and (upright or length >= size.NameFits)
		for _, tab in tabs do
			tab.layout(tabSize, showName, paneWidth)
			tab.paint()
		end
		paintFade()
		refresh()
	end

	-- --- resizing ---
	local function setSize(key: string, value: number)
		local limit = (Config.Limits :: any)[key]
		local clean = Config.CleanNumber(value, limit.Min, limit.Max, 1) :: number
		local record = records[`ui{key}`]
		if record then
			record.set(clean) -- so the slider in the Layout tab follows
		end
		(layout :: any)[key] = clean
		saved.values[`ui{key}`] = clean
		queueSave()
	end

	-- grow: how many pixels wider and taller it gets for each pixel dragged right and down
	local function resizer(grip: GuiObject, grow: () -> Vector2)
		local pressedAt = -math.huge
		grip.InputBegan:Connect(function(input)
			if not isPress(input) then
				return
			end
			local by = grow()
			local function resize(newWidth: number, newHeight: number)
				if by.X ~= 0 then
					setSize("Width", newWidth)
				end
				if by.Y ~= 0 then
					setSize("Height", newHeight)
				end
				applyLayout()
			end
			if os.clock() - pressedAt < Theme.DoubleClick then
				resize(defaultLayout.Width, defaultLayout.Height)
				return
			end
			pressedAt = os.clock()
			if layout.Mode == "Floating" then
				saved.window = { x = drawer.Position.X.Offset, y = drawer.Position.Y.Offset } -- resizing must not move it
			end
			local from, start = input.Position, drawer.Size
			startDrag(input, function(position)
				local moved = (position - from) / shell.Scale.Scale
				resize(start.X.Offset + moved.X * by.X, start.Y.Offset + moved.Y * by.Y)
			end)
		end)
	end

	-- --- open and close ---
	-- From the last tab picked. If its pane was scrolled out of sight, from the first or last one in sight.
	local function stepTab(by: number)
		local at: number? = nil
		for index, tab in tabs do
			if tab.name == currentTab and (not columns() or inView(tab.pane)) then
				at = index
				break
			elseif columns() and inView(tab.pane) and (by > 0 or not at) then
				at = index
			end
		end
		if at then
			tabs[(at - 1 + by) % #tabs + 1].select()
		end
	end

	local function stopRecording(key: Enum.KeyCode?)
		local stopped = recording
		if stopped then
			recording = nil
			stopped.finish(key)
		end
	end

	local show: (open: boolean) -> ()

	local function onPanelKey(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if recording or not aimed() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			if input.KeyCode == Enum.KeyCode.ButtonB then
				show(false)
			elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
				stepTab(-1)
			else
				stepTab(1)
			end
		end
		return Enum.ContextActionResult.Sink -- the game must not act on these too
	end

	function show(open: boolean)
		if destroyed or open == isOpen then
			return
		end
		isOpen = open
		saved.open = open
		queueSave()
		handle.Visible = not open
		-- Reopened while still sliding out: carry on from there
		local midway = if drawer.Visible then drawer.AnchorPoint else nil
		local dimmed = if drawer.Visible then dim.BackgroundTransparency else 1
		if open then
			applyLayout() -- the screen may have changed size
			ContextActionService:BindActionAtPriority(
				panelAction,
				onPanelKey,
				false,
				Enum.ContextActionPriority.High.Value,
				Enum.KeyCode.Q,
				Enum.KeyCode.E,
				Enum.KeyCode.ButtonL1,
				Enum.KeyCode.ButtonR1,
				Enum.KeyCode.ButtonB
			)
		else
			endDrag()
			stopRecording(nil)
			hovered = false
			ContextActionService:UnbindAction(panelAction)
			local typing = UserInputService:GetFocusedTextBox()
			if typing and typing:IsDescendantOf(drawer) then
				typing:ReleaseFocus()
			end
		end

		if layout.Mode == "Floating" then
			drawer.Visible = open
			if open then
				local full = shell.Scale.Scale
				shell.Scale.Scale = full * 0.98
				slide = tween(shell.Scale, Theme.Tween.Slide, { Scale = full })
			end
			return
		end
		local edge = EDGES[layout.Edge]
		if open then
			drawer.AnchorPoint = midway or edge.closed
			dim.BackgroundTransparency = dimmed
		end
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if open then Theme.DimTransparency else 1 })
		local sliding = tween(drawer, Theme.Tween.Slide, { AnchorPoint = if open then edge.open else edge.closed })
		slide = sliding
		sliding.Completed:Connect(function(state)
			-- An interrupted tween fires this too, as Cancelled
			if state == Enum.PlaybackState.Completed and not isOpen then
				drawer.Visible, dim.Visible = false, false
			end
		end)
	end

	-- --- settings ---
	local function applyLook()
		color = table.clone(Config.Palettes[look.Theme])
		color.Accent = look.Accent
		skin(gui)
		for _, paint in painters do
			paint()
		end
		shell.Hints.Text = `Q / E  Tab     Esc  Close     {look.ToggleKey.Name}  Open / close`
		ContextActionService:UnbindAction(toggleAction)
		if look.ToggleKey ~= Enum.KeyCode.None then
			ContextActionService:BindActionAtPriority(toggleAction, function(_: string, state: Enum.UserInputState)
				if state == Enum.UserInputState.Begin and not recording then
					show(not isOpen)
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.ContextActionPriority.High.Value, look.ToggleKey)
		end
		applyLayout()
	end

	-- --- input ---
	dim.Activated:Connect(function()
		show(false)
	end)
	-- The buttons in the header. isOn: lights the ones that switch something.
	local function windowButton(button: TextButton, isOn: () -> boolean, click: () -> ())
		local hot = false
		local function paint()
			tween(button, Theme.Tween.Hover, {
				BackgroundColor3 = if hot then color.Hover else color.Card,
				TextColor3 = if isOn() then color.Accent elseif hot then color.Text else color.Muted,
			})
		end
		table.insert(painters, paint)
		onHover(button, function(value)
			hot = value
			paint()
		end)
		button.Activated:Connect(function()
			if os.clock() - draggedAt > 0.25 then
				click()
				paint()
			end
		end)
	end
	local function windowSwitch(button: TextButton, key: string)
		local state = saved :: any
		windowButton(button, function()
			return state[key]
		end, function()
			state[key] = not state[key]
			queueSave()
			applyLayout()
		end)
	end
	windowSwitch(shell.Minimize, "minimized")
	windowSwitch(shell.Fade, "fade")
	windowSwitch(shell.Full, "full")
	windowButton(shell.Close, function()
		return false
	end, function()
		show(false)
	end)
	handle.Activated:Connect(function()
		if os.clock() - draggedAt > 0.25 then
			show(true)
		end
	end)
	drawer.MouseEnter:Connect(function()
		hovered = true
		paintFade()
	end)
	drawer.MouseLeave:Connect(function()
		hovered = false
		paintFade()
	end)
	resizer(shell.Grip, function()
		return EDGES[layout.Edge].grow
	end)
	resizer(shell.Corner, function()
		return Vector2.one
	end)
	onHover(shell.Grip, function(hot)
		tween(shell.GripLine, Theme.Tween.Hover, { BackgroundTransparency = if hot then 0 else 1 })
	end)
	draggable(handle, handle, function()
		return true
	end, function(point)
		saved.handle = point
	end)
	draggable(shell.Header, drawer, function()
		return layout.Mode == "Floating" and not saved.full
	end, function(point)
		saved.window = point
	end)
	hoverBox(handle)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)

	local pressed: { (key: Enum.KeyCode) -> () } = {} -- keybinds
	local connections = {
		UserInputService.InputBegan:Connect(function(input, processed)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			if recording then
				recording.key = input.KeyCode
			elseif not processed then
				for _, run in pressed do
					run(input.KeyCode)
				end
			end
		end),
		UserInputService.InputChanged:Connect(function(input)
			if drag and isDragInput(input, Enum.UserInputType.MouseMovement) then
				drag.move(input.Position)
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if isDragInput(input, Enum.UserInputType.MouseButton1) then
				endDrag()
			end
			-- Recorded on release: on the press, the new key would already open or close the drawer
			if recording and recording.key and recording.key == input.KeyCode then
				local clear = input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete
				stopRecording(if clear then Enum.KeyCode.None else input.KeyCode)
			end
		end),
		UserInputService.TextBoxFocusReleased:Connect(paintFade),
		-- Roblox keeps Escape for its own menu and scripts can't take it over, so close when that menu opens
		GuiService.MenuOpened:Connect(function()
			if aimed() then
				show(false)
			else
				stopRecording(nil)
			end
		end),
	}

	local window = {} :: any

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		if saving then
			task.cancel(saving)
			saveNow()
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		ContextActionService:UnbindAction(toggleAction)
		ContextActionService:UnbindAction(panelAction)
		if windows[title] == window then
			windows[title] = nil :: any
		end
		gui:Destroy() -- also disconnects everything connected to its descendants
	end
	gui.Destroying:Connect(destroy)

	-- --- tabs ---
	local jumping = false -- a tab click is scrolling the list: the tab stays lit even if its section can't reach the top
	local function light(name: string)
		if currentTab ~= name then
			currentTab = name
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	local function paintTabs()
		if columns() then -- the lit tabs are the panes in sight
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(paintTabs)
	scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(paintTabs)
	shell.Tabs:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			scroll.CanvasPosition = shell.Tabs.CanvasPosition
		end
	end)
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			shell.Tabs.CanvasPosition = scroll.CanvasPosition
		end
		if columns() then
			paintTabs()
			return
		end
		if layout.Pages or jumping then
			return
		end
		local at = tabs[1]
		for _, tab in tabs do
			if tab.card.AbsolutePosition.Y <= scroll.AbsolutePosition.Y + Theme.Size.Control then
				at = tab
			end
		end
		if at then
			light(at.name)
		end
	end)

	local function addTab(_: any, tabOptions: { Name: string, Icon: string? }): Tab
		local name, icon = tabOptions.Name, tabOptions.Icon
		for _, other in tabs do
			assert(other.name ~= name, `DrawerUI: there is already a tab called "{name}"`)
		end
		local built = Builder.Tab(name, icon)
		local card, pane = built.Card, built.Pane
		built.Button.LayoutOrder = #tabs + 1
		built.Button.Parent = shell.Tabs
		card.LayoutOrder = #tabs + 1
		card.Parent = scroll
		pane.LayoutOrder = #tabs + 1
		pane.Parent = scroll
		skin(built.Button)
		skin(card)
		skin(pane)

		local hot = false
		local function paintTab()
			local cols = columns()
			local on = if cols then inView(pane) else currentTab == name
			tween(built.Button, Theme.Tween.Hover, {
				BackgroundColor3 = if on or hot then color.Hover else color.Background,
				TextColor3 = if on or hot then color.Text else color.Muted,
			})
			built.Mark.BackgroundTransparency = if on then 0 else 1
			card.Visible = on or cols or not layout.Pages
		end
		local function layoutTab(tabSize: Vector2, showName: boolean, paneWidth: number)
			local size, side, cols = Theme.Size, layout.Tabs, columns()
			local letter = icon or string.sub(name, 1, utf8.offset(name, 2) :: number - 1)
			built.Button.Size = UDim2.fromOffset(tabSize.X, tabSize.Y)
			built.Button.Text = if showName then (if icon then `{icon} {name}` else name) else letter
			built.Button.TextSize = if showName then Theme.TextSize.Small else Theme.TextSize.Icon
			pane.Visible = cols
			pane.Size = UDim2.new(0, paneWidth, 1, 0)
			local parent = if cols then pane else scroll
			if card.Parent ~= parent then
				card.Parent = parent
			end
			-- the mark is on the tab's edge that faces out of the drawer; on a top bar, the one that faces the page
			local upright = side == "Left" or side == "Right"
			local far = if side == "Right" or side == "Top" then 1 else 0
			built.Mark.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
			built.Mark.Position = if upright then UDim2.fromScale(far, 0) else UDim2.fromScale(0, far)
			built.Mark.Size = if upright then UDim2.new(0, size.TabMark, 1, 0) else UDim2.new(1, 0, 0, size.TabMark)
		end
		onHover(built.Button, function(value)
			hot = value
			paintTab()
		end)

		local function select()
			local other = currentTab ~= name
			light(name)
			if not following then
				local upright = layout.Tabs == "Left" or layout.Tabs == "Right"
				reveal(shell.Tabs, built.Button, if upright then Vector2.yAxis else Vector2.xAxis)
			end
			if columns() then
				reveal(scroll, pane, Vector2.xAxis)
				built.Stroke.Color = color.Accent
				tween(built.Stroke, Theme.Tween.Flash, { Color = color.Border })
				return
			end
			if layout.Pages then
				if other then
					scroll.CanvasPosition = Vector2.zero
					shell.Cover.BackgroundTransparency = 0
					tween(shell.Cover, Theme.Tween.Fade, { BackgroundTransparency = 1 })
				end
				return
			end
			jumping = true
			local y = scroll.CanvasPosition.Y + card.AbsolutePosition.Y - scroll.AbsolutePosition.Y - Theme.Space.Page
			tween(scroll, Theme.Tween.Slide, { CanvasPosition = Vector2.new(0, math.max(0, y)) }).Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					jumping = false
				end
			end)
		end
		local function selectByUser()
			select()
			saved.page = name
			queueSave()
		end
		table.insert(tabs, { name = name, select = selectByUser, paint = paintTab, layout = layoutTab, card = card, pane = pane })
		table.insert(painters, paintTab)
		built.Button.Activated:Connect(selectByUser)
		if not currentTab or saved.page == name then
			light(name)
		end
		applyLayout() -- the bar shows from the second tab on

		local rows = 1 -- the card's heading is 1
		local function mount(row: GuiObject, disabled: (() -> boolean)?)
			rows += 1
			local slot = Builder.Slot(row)
			slot.Root.LayoutOrder = rows
			slot.Root.Parent = card
			skin(slot.Root)
			if disabled then
				local function gate()
					slot.Cover.Visible = disabled()
				end
				table.insert(refreshers, gate)
				gate()
			end
		end

		-- The value behind a control. clean: the value if it fits the control, else nil. paint: show it.
		local function bind<T>(
			controlName: string,
			default: T,
			flag: string?,
			callback: ((value: T) -> ())?,
			clean: (value: any) -> T?,
			paint: (value: T) -> ()
		): Element<T>
			local first = clean(default)
			assert(first ~= nil, `DrawerUI: "{controlName}" has a Default that doesn't fit it`)
			local value: T = first :: any
			local function set(raw: any)
				local new = clean(raw)
				if new ~= nil and new ~= value then
					value = new :: any
					if flag then
						saved.values[flag] = Config.Encode(new)
						queueSave()
					end
					if callback then
						task.spawn(callback, value)
					end
					refresh()
				end
				paint(value) -- also when nothing changed: a text box may show something that was rejected
			end
			local function get(): T
				return value
			end
			if flag then
				assert(not records[flag], `DrawerUI: Flag "{flag}" is used twice`)
				records[flag] = { get = get, set = set, default = first }
				local restored = clean(saved.values[flag])
				if restored ~= nil and restored ~= value then
					value = restored :: any
					if callback then
						task.defer(callback, value)
					end
				end
			end
			paint(value)
			table.insert(painters, function()
				paint(value)
			end)
			return {
				Get = function(_: any): T
					return value
				end,
				Set = function(_: any, raw: T)
					set(raw)
				end,
			}
		end

		-- Dragging along a slider's bar. move gets 0 to 1.
		local function dragBar(bar: Builder.Bar, move: (alpha: number) -> (), finish: (() -> ())?)
			local function moveTo(position: Vector3)
				move(math.clamp((position.X - bar.Hit.AbsolutePosition.X) / bar.Hit.AbsoluteSize.X, 0, 1))
			end
			bar.Hit.InputBegan:Connect(function(input)
				if isPress(input) then
					startDrag(input, moveTo, finish)
					moveTo(input.Position)
				end
			end)
		end
		local function paintBar(bar: Builder.Bar, alpha: number)
			bar.Fill.Size = UDim2.fromScale(alpha, 1)
			bar.Thumb.Position = UDim2.fromScale(alpha, 0.5)
		end

		local tab: Tab = {
			AddToggle = function(_: any, o: ToggleOptions)
				local ui = Builder.Toggle(o.Name)
				mount(ui.Row, o.Disabled)
				local inset = (Theme.Size.Switch.Y - Theme.Size.Knob) / 2
				local onX = Theme.Size.Switch.X - Theme.Size.Knob - inset
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, Config.CleanBoolean, function(on: boolean)
					tween(ui.Track, Theme.Tween.Hover, { BackgroundColor3 = if on then color.Accent else color.Track })
					tween(ui.Knob, Theme.Tween.Hover, {
						Position = UDim2.new(0, if on then onX else inset, 0.5, 0),
						BackgroundColor3 = if on then color.OnAccent else color.Text,
					})
				end)
				ui.Row.Activated:Connect(function()
					element:Set(not element:Get())
				end)
				hoverRow(ui.Row)
				return element
			end,

			AddSlider = function(_: any, o: SliderOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local ui = Builder.Slider(o.Name)
				mount(ui.Row, o.Disabled)
				local increment, suffix = o.Increment or 1, o.Suffix or ""
				local function clean(raw: any): number?
					return Config.CleanNumber(raw, o.Min, o.Max, increment)
				end
				local function paint(value: number)
					paintBar(ui.Bar, (value - o.Min) / (o.Max - o.Min))
					ui.Value.Text = `{value}{suffix}`
				end
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, clean, paint)
				local waiting: number? = nil -- Live = false: where the slider is while it is held
				dragBar(ui.Bar, function(alpha)
					local value = clean(o.Min + alpha * (o.Max - o.Min)) :: number
					if o.Live == false then
						waiting = value
						paint(value)
					else
						element:Set(value)
					end
				end, function()
					if waiting then
						element:Set(waiting)
						waiting = nil
					end
				end)
				ui.Value.FocusLost:Connect(function()
					local typed = string.match(ui.Value.Text, "-?%d*%.?%d+")
					element:Set(tonumber(typed) or element:Get())
				end)
				hoverBox(ui.Value)
				hoverRow(ui.Row)
				return element
			end,

			AddColorPicker = function(_: any, o: ColorOptions)
				local ui = Builder.Color(o.Name)
				mount(ui.Row, o.Disabled)
				local hsv = { 0, 0, 0 } -- kept: a grey has no hue, so it can't be read back from the color
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, Config.CleanColor, function(value: Color3)
					if Color3.fromHSV(hsv[1], hsv[2], hsv[3]) ~= value then
						hsv = { value:ToHSV() }
					end
					for index, bar in ui.Bars do
						paintBar(bar, hsv[index])
					end
					ui.Swatch.BackgroundColor3 = value
					ui.Value.Text = Config.Encode(value)
				end)
				for index, bar in ui.Bars do
					dragBar(bar, function(alpha)
						hsv[index] = alpha
						element:Set(Color3.fromHSV(hsv[1], hsv[2], hsv[3]))
					end)
				end
				ui.Value.FocusLost:Connect(function()
					element:Set(ui.Value.Text :: any)
				end)
				ui.Swatch.Activated:Connect(function()
					ui.Picker.Visible = not ui.Picker.Visible
				end)
				hoverBox(ui.Value)
				hoverRow(ui.Row)
				return element
			end,

			AddKeybind = function(_: any, o: KeybindOptions)
				local ui = Builder.Keybind(o.Name)
				mount(ui.Row, o.Disabled)
				local lightKey = hoverBox(ui.Button)
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, Config.CleanKey, function(key: Enum.KeyCode)
					ui.Button.Text = key.Name
				end)
				ui.Button.Activated:Connect(function()
					stopRecording(nil)
					ui.Button.Text = "Press a key…" -- Backspace clears it
					lightKey(true)
					recording = {
						finish = function(key: Enum.KeyCode?)
							lightKey(false)
							element:Set(key or element:Get())
						end,
					}
				end)
				local onPressed = o.Pressed
				if onPressed then
					table.insert(pressed, function(key)
						if key == element:Get() and not (o.Disabled and o.Disabled()) then
							task.spawn(onPressed)
						end
					end)
				end
				hoverRow(ui.Row)
				return element
			end,

			AddDropdown = function(_: any, o: DropdownOptions)
				local ui = Builder.Dropdown(o.Name, o.Options)
				mount(ui.Row, o.Disabled)
				local lights: { [string]: (lit: boolean) -> () } = {}
				for _, choice in ui.Options do
					lights[choice.Name] = hoverBox(choice)
				end
				local current = o.Default
				local function paintButton()
					ui.Button.Text = `{current}  {if ui.Menu.Visible then "▴" else "▾"}`
				end
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, function(raw: any): string?
					return Config.CleanChoice(raw, o.Options)
				end, function(value: string)
					current = value
					paintButton()
					for option, light in lights do
						light(option == value)
					end
				end)
				local function setMenu(visible: boolean)
					ui.Menu.Visible = visible
					paintButton()
				end
				ui.Button.Activated:Connect(function()
					setMenu(not ui.Menu.Visible)
				end)
				for _, choice in ui.Options do
					choice.Activated:Connect(function()
						element:Set(choice.Name)
						setMenu(false)
					end)
				end
				hoverBox(ui.Button)
				hoverRow(ui.Row)
				return element
			end,

			AddMultiDropdown = function(_: any, o: MultiOptions)
				local ui = Builder.Chips(o.Name, o.Options)
				mount(ui.Row, o.Disabled)
				local lights: { [string]: (lit: boolean) -> () } = {}
				for _, chip in ui.Options do
					lights[chip.Name] = hoverBox(chip)
				end
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, function(raw: any): { string }?
					return Config.CleanChoices(raw, o.Options)
				end, function(value: { string })
					for option, light in lights do
						light(table.find(value, option) ~= nil)
					end
				end)
				for _, chip in ui.Options do
					chip.Activated:Connect(function()
						local picked = table.clone(element:Get())
						local index = table.find(picked, chip.Name)
						if index then
							table.remove(picked, index)
						else
							table.insert(picked, chip.Name)
						end
						element:Set(picked)
					end)
				end
				hoverRow(ui.Row)
				return element
			end,

			AddTextbox = function(_: any, o: TextboxOptions)
				local ui = Builder.Textbox(o.Name, o.Placeholder)
				mount(ui.Row, o.Disabled)
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, function(raw: any): string?
					return Config.CleanText(raw, o.MaxLength)
				end, function(value: string)
					if ui.Box.Text ~= value then
						ui.Box.Text = value
					end
				end)
				ui.Box:GetPropertyChangedSignal("Text"):Connect(function()
					if ui.Box.Text ~= element:Get() then
						element:Set(ui.Box.Text)
					end
				end)
				hoverBox(ui.Box)
				hoverRow(ui.Row)
				return element
			end,

			-- The callback may yield: the button ignores presses until it returns, then shows ✓, or ✕ if it errored
			AddButton = function(_: any, o: ButtonOptions)
				local ui = Builder.Button(o.Name)
				mount(ui.Row, o.Disabled)
				local busy, presses = false, 0
				local askedAt = -math.huge
				ui.Button.Activated:Connect(function()
					if busy then
						return
					end
					if o.Confirm and os.clock() - askedAt > Theme.ConfirmTime then
						askedAt = os.clock()
						ui.Button.Text = o.Confirm
						task.wait(Theme.ConfirmTime)
						if os.clock() - askedAt >= Theme.ConfirmTime then
							ui.Button.Text = o.Name
						end
						return
					end
					askedAt = -math.huge
					ui.Button.Text = o.Name
					busy = true
					presses += 1
					local press = presses
					ui.Mark.Text = "…"
					local ok, err = pcall(o.Callback)
					busy = false
					if not ok then
						warn(`DrawerUI: "{o.Name}" failed: {err}`)
					end
					ui.Mark.Text = if ok then "✓" else "✕"
					refresh()
					task.wait(Theme.ResultTime)
					if press == presses then
						ui.Mark.Text = ""
					end
				end)
				hoverBox(ui.Button)
			end,

			AddLabel = function(_: any, text: string | () -> string)
				local label = Builder.Text()
				if type(text) == "function" then
					local function update()
						label.Text = text()
					end
					table.insert(refreshers, update)
					update()
				else
					label.Text = text
				end
				mount(label)
			end,
		}
		return tab
	end

	window.AddTab = addTab
	window.AddLayoutTab = function()
		BuiltinTabs.Layout(addTab(nil, { Name = "Layout", Icon = "🧩" }), layout, defaultLayout, applyLayout, columns)
	end
	window.AddSettingsTab = function()
		BuiltinTabs.Settings(addTab(nil, { Name = "Settings", Icon = "🛠️" }), look, defaultLook, {
			Apply = applyLook,
			Export = function()
				local values = {}
				for flag, record in records do
					values[flag] = Config.Encode(record.get())
				end
				return values
			end,
			Import = function(values)
				for flag, record in records do
					record.set(values[flag]) -- nil or anything that doesn't fit is ignored
				end
			end,
			Reset = function()
				saved.window, saved.handle = nil, nil
				saved.full, saved.minimized, saved.fade = false, false, false
				setSize("Width", defaultLayout.Width)
				setSize("Height", defaultLayout.Height)
				for _, record in records do
					record.set(record.default)
				end
				queueSave()
				applyLook()
			end,
		})
	end
	window.Open = function()
		show(true)
	end
	window.Close = function()
		show(false)
	end
	window.Toggle = function()
		show(not isOpen)
	end
	window.IsOpen = function()
		return isOpen
	end
	window.Destroy = destroy
	windows[title] = window

	gui.Parent = options.Parent or (if gethui then gethui() else CoreGui)
	applyLook()
	if if saved.open ~= nil then saved.open else options.Open == true then
		show(true)
	end
	return window :: Window
end

return DrawerUI
