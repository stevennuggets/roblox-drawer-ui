--!strict
-- The library itself: CreateWindow, tabs, controls, tweens, input, saving and cleanup.
local ContextActionService = game:GetService("ContextActionService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Builder = require("./Builder")
local Config = require("./Config")

local Theme = Config.Theme
local Color = Theme.Color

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
export type ButtonOptions = { Name: string, Callback: () -> (), Disabled: (() -> boolean)? }

export type Tab = {
	AddToggle: (self: any, options: ToggleOptions) -> Element<boolean>,
	AddSlider: (self: any, options: SliderOptions) -> Element<number>,
	AddDropdown: (self: any, options: DropdownOptions) -> Element<string>,
	AddMultiDropdown: (self: any, options: MultiOptions) -> Element<{ string }>,
	AddTextbox: (self: any, options: TextboxOptions) -> Element<string>,
	AddButton: (self: any, options: ButtonOptions) -> (),
	AddLabel: (self: any, text: string | () -> string) -> (),
}
export type Window = {
	AddTab: (self: any, options: { Name: string, Icon: string? }) -> Tab,
	Open: (self: any) -> (),
	Close: (self: any) -> (),
	Toggle: (self: any) -> (),
	IsOpen: (self: any) -> boolean,
	Destroy: (self: any) -> (),
}
export type WindowOptions = {
	Title: string,
	ToggleKey: Enum.KeyCode?, -- default RightControl
	Store: Config.Store?, -- without one nothing is saved
	Open: boolean?, -- open on the first run; after that the saved state decides
	Parent: Instance?, -- default gethui(), else CoreGui. In a normal LocalScript pass PlayerGui.
}

local function tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	-- With Reduce Motion on, a zero-length tween still fires Completed
	local tweenInfo = if GuiService.ReducedMotionEnabled then TweenInfo.new(0) else info
	local playing = TweenService:Create(instance, tweenInfo, goal)
	playing:Play()
	return playing
end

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

local function hoverRow(row: GuiObject)
	onHover(row, function(hot)
		tween(row, Theme.Tween.Hover, { BackgroundColor3 = if hot then Color.Hover else Color.Card })
	end)
end

-- Hover colors for a bordered box. Returns a function that lights it in the accent color.
local function hoverBox(box: TextButton | TextBox): (lit: boolean) -> ()
	local object = box :: any
	local stroke = object:FindFirstChildOfClass("UIStroke") :: UIStroke
	local hot, lit = false, false
	local function paint()
		tween(object, Theme.Tween.Hover, {
			BackgroundColor3 = if lit then Color.Accent elseif hot then Color.Hover else Color.Input,
			TextColor3 = if lit then Color.OnAccent else Color.Text,
		})
		tween(stroke, Theme.Tween.Hover, { Color = if lit or hot then Color.Accent else Color.Border })
	end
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

local DrawerUI = { FileStore = Config.FileStore, AttributeStore = Config.AttributeStore, Theme = Theme }

function DrawerUI.CreateWindow(_: any, options: WindowOptions): Window
	local title = options.Title
	local toggleKey = options.ToggleKey or Enum.KeyCode.RightControl
	local store = options.Store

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
	local hints = if UserInputService.KeyboardEnabled
		then `Q / E  Switch tab     Esc  Close     {toggleKey.Name}  Open / close`
		else nil
	local shell = Builder.Shell(title, hints)
	local gui, dim, handle, drawer = shell.Gui, shell.Dim, shell.Handle, shell.Drawer

	local isOpen, destroyed = false, false
	local tabs: { { name: string, select: () -> (), paint: () -> () } } = {}
	local currentTab: string? = nil
	local refreshers: { () -> () } = {} -- labels and Disabled functions, run after every change
	local flags: { [string]: boolean } = {}
	local drag: { input: InputObject, page: ScrollingFrame, move: (x: number) -> () }? = nil
	local toggleAction, panelAction = `DrawerUI/{title}/Toggle`, `DrawerUI/{title}/Panel`

	local function refresh()
		for _, run in refreshers do
			run()
		end
	end

	local function stepTab(by: number)
		for index, tab in tabs do
			if tab.name == currentTab then
				tabs[(index - 1 + by) % #tabs + 1].select()
				return
			end
		end
	end

	local function endDrag()
		if drag then
			drag.page.ScrollingEnabled = true
			drag = nil
		end
	end

	local show: (open: boolean) -> ()

	local function onPanelKey(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin then
			if input.KeyCode == Enum.KeyCode.ButtonB then
				show(false)
			elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
				stepTab(-1)
			else
				stepTab(1)
			end
		end
		return Enum.ContextActionResult.Sink -- the game must not act on these while the drawer is open
	end

	function show(open: boolean)
		if destroyed or open == isOpen then
			return
		end
		isOpen = open
		saved.open = open
		queueSave()
		handle.Visible = not open
		if open then
			drawer.Visible, dim.Visible = true, true
			refresh()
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
			ContextActionService:UnbindAction(panelAction)
			local typing = UserInputService:GetFocusedTextBox()
			if typing and typing:IsDescendantOf(drawer) then
				typing:ReleaseFocus()
			end
		end
		-- A new tween takes over from one still running, so a quick double toggle just turns around
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if open then Theme.DimTransparency else 1 })
		tween(drawer, Theme.Tween.Slide, { AnchorPoint = Vector2.new(if open then 1 else 0, 0) }).Completed:Connect(function()
			if not isOpen then
				drawer.Visible, dim.Visible = false, false
			end
		end)
	end

	-- --- input ---
	dim.Activated:Connect(function()
		show(false)
	end)
	shell.Close.Activated:Connect(function()
		show(false)
	end)
	handle.Activated:Connect(function()
		show(true)
	end)
	hoverBox(handle)
	onHover(shell.Close, function(hot)
		tween(shell.Close, Theme.Tween.Hover, {
			BackgroundColor3 = if hot then Color.Hover else Color.Card,
			TextColor3 = if hot then Color.Text else Color.Muted,
		})
	end)

	ContextActionService:BindActionAtPriority(toggleAction, function(_: string, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			show(not isOpen)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, toggleKey)

	local function isDragInput(input: InputObject, mouseType: Enum.UserInputType): boolean
		if not drag then
			return false
		end
		-- a finger keeps its InputObject; a mouse drag moves and ends as other objects
		return input == drag.input
			or (drag.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == mouseType)
	end
	local connections = {
		UserInputService.InputChanged:Connect(function(input)
			if drag and isDragInput(input, Enum.UserInputType.MouseMovement) then
				drag.move(input.Position.X)
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if isDragInput(input, Enum.UserInputType.MouseButton1) then
				endDrag()
			end
		end),
		-- Roblox keeps Escape for its own menu and scripts can't take it over, so close when that menu opens
		GuiService.MenuOpened:Connect(function()
			show(false)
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

	-- --- tabs and controls ---
	local function addTab(_: any, tabOptions: { Name: string, Icon: string? }): Tab
		local name = tabOptions.Name
		for _, other in tabs do
			assert(other.name ~= name, `DrawerUI: there is already a tab called "{name}"`)
		end
		local built = Builder.Tab(name, tabOptions.Icon)
		local page, card = built.Page, built.Card
		built.Button.LayoutOrder = #tabs + 1
		built.Button.Parent = shell.Tabs
		page.Parent = shell.Pages

		local hot = false
		local function paintTab()
			local on = currentTab == name
			tween(built.Button, Theme.Tween.Hover, {
				BackgroundColor3 = if on or hot then Color.Hover else Color.Background,
				TextColor3 = if on or hot then Color.Text else Color.Muted,
			})
			built.Mark.BackgroundTransparency = if on then 0 else 1
			page.Visible = on
		end
		onHover(built.Button, function(value)
			hot = value
			paintTab()
		end)

		local function select()
			if currentTab == name then
				return
			end
			currentTab = name
			page.CanvasPosition = Vector2.zero
			for _, other in tabs do
				other.paint()
			end
			shell.Cover.BackgroundTransparency = 0
			tween(shell.Cover, Theme.Tween.Fade, { BackgroundTransparency = 1 })
		end
		local function selectByUser()
			select()
			saved.page = name
			queueSave()
		end
		table.insert(tabs, { name = name, select = selectByUser, paint = paintTab })
		built.Button.Activated:Connect(selectByUser)
		if not currentTab or saved.page == name then
			select()
		end

		local rows = 1 -- the card's heading is 1
		local function mount(row: GuiObject, disabled: (() -> boolean)?)
			rows += 1
			local slot = Builder.Slot(row)
			slot.Root.LayoutOrder = rows
			slot.Root.Parent = card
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
			if flag then
				assert(not flags[flag], `DrawerUI: Flag "{flag}" is used twice`)
				flags[flag] = true
				local restored = clean(saved.values[flag])
				if restored ~= nil and restored ~= value then
					value = restored :: any
					if callback then
						task.defer(callback, value)
					end
				end
			end
			paint(value)
			return {
				Get = function(_: any): T
					return value
				end,
				Set = function(_: any, raw: T)
					local new = clean(raw)
					if new ~= nil and new ~= value then
						value = new :: any
						if flag then
							saved.values[flag] = new
							queueSave()
						end
						if callback then
							task.spawn(callback, value)
						end
						refresh()
					end
					paint(value) -- also when nothing changed: a text box may show something that was rejected
				end,
			}
		end

		local tab: Tab = {
			AddToggle = function(_: any, o: ToggleOptions)
				local ui = Builder.Toggle(o.Name)
				local inset = (Theme.Size.Switch.Y - Theme.Size.Knob) / 2
				local onX = Theme.Size.Switch.X - Theme.Size.Knob - inset
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, Config.CleanBoolean, function(on: boolean)
					tween(ui.Track, Theme.Tween.Hover, { BackgroundColor3 = if on then Color.Accent else Color.Track })
					tween(ui.Knob, Theme.Tween.Hover, {
						Position = UDim2.new(0, if on then onX else inset, 0.5, 0),
						BackgroundColor3 = if on then Color.OnAccent else Color.Text,
					})
				end)
				ui.Row.Activated:Connect(function()
					element:Set(not element:Get())
				end)
				hoverRow(ui.Row)
				mount(ui.Row, o.Disabled)
				return element
			end,

			AddSlider = function(_: any, o: SliderOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local ui = Builder.Slider(o.Name)
				local increment, suffix = o.Increment or 1, o.Suffix or ""
				local element = bind(o.Name, o.Default, o.Flag, o.Callback, function(raw: any): number?
					return Config.CleanNumber(raw, o.Min, o.Max, increment)
				end, function(value: number)
					local alpha = (value - o.Min) / (o.Max - o.Min)
					ui.Fill.Size = UDim2.fromScale(alpha, 1)
					ui.Thumb.Position = UDim2.fromScale(alpha, 0.5)
					ui.Value.Text = `{value}{suffix}`
				end)
				local function moveTo(x: number)
					local alpha = math.clamp((x - ui.Hit.AbsolutePosition.X) / ui.Hit.AbsoluteSize.X, 0, 1)
					element:Set(o.Min + alpha * (o.Max - o.Min))
				end
				ui.Hit.InputBegan:Connect(function(input)
					if
						input.UserInputType == Enum.UserInputType.MouseButton1
						or input.UserInputType == Enum.UserInputType.Touch
					then
						drag = { input = input, page = page, move = moveTo }
						page.ScrollingEnabled = false -- a finger on the slider must not scroll the page too
						moveTo(input.Position.X)
					end
				end)
				ui.Value.FocusLost:Connect(function()
					local typed = string.match(ui.Value.Text, "-?%d*%.?%d+")
					element:Set(tonumber(typed) or element:Get())
				end)
				hoverBox(ui.Value)
				hoverRow(ui.Row)
				mount(ui.Row, o.Disabled)
				return element
			end,

			AddDropdown = function(_: any, o: DropdownOptions)
				local ui = Builder.Dropdown(o.Name, o.Options)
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
				mount(ui.Row, o.Disabled)
				return element
			end,

			AddMultiDropdown = function(_: any, o: MultiOptions)
				local ui = Builder.Chips(o.Name, o.Options)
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
				mount(ui.Row, o.Disabled)
				return element
			end,

			AddTextbox = function(_: any, o: TextboxOptions)
				local ui = Builder.Textbox(o.Name, o.Placeholder)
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
				mount(ui.Row, o.Disabled)
				return element
			end,

			-- The callback may yield: the button ignores presses until it returns, then shows ✓, or ✕ if it errored
			AddButton = function(_: any, o: ButtonOptions)
				local ui = Builder.Button(o.Name)
				local busy, presses = false, 0
				ui.Button.Activated:Connect(function()
					if busy then
						return
					end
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
				mount(ui.Row, o.Disabled)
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
	if if saved.open ~= nil then saved.open else options.Open == true then
		show(true)
	end
	return window :: Window
end

return DrawerUI
