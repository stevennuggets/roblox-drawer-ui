-- Generated from src/ by build.mjs, don't edit
local Config = (function()
-- Theme tokens, saved-state types and value checks. Nothing in here touches the UI.
local HttpService = game:GetService("HttpService")

local Config = {}

Config.Theme = {
	Color = {
		Background = Color3.fromHex("#000000"),
		Card = Color3.fromHex("#0b0e12"),
		Input = Color3.fromHex("#0b0e12"),
		Border = Color3.fromHex("#1e252e"),
		Hover = Color3.fromHex("#161c24"),
		Track = Color3.fromHex("#1e252e"),
		Text = Color3.fromHex("#dcdedf"),
		Muted = Color3.fromHex("#8a93a3"),
		Accent = Color3.fromHex("#1a9fff"),
		OnAccent = Color3.fromHex("#ffffff"),
		Dim = Color3.fromHex("#000000"),
	},
	DimTransparency = 0.45,
	DisabledTransparency = 0.4, -- of the card-colored cover over a disabled control

	Font = Enum.Font.BuilderSans,
	FontBold = Enum.Font.BuilderSansBold,
	TextSize = { Body = 16, Title = 18, Small = 13, Icon = 18 },

	Size = {
		DrawerWidth = 340,
		Header = 48,
		Hints = 28,
		TabBar = 52,
		Tab = Vector2.new(40, 38),
		TabMark = 2,
		CloseButton = 28,
		Control = 34,
		Switch = Vector2.new(40, 20),
		Knob = 14,
		SliderHit = 20,
		SliderTrack = 4,
		SliderThumb = Vector2.new(10, 18),
		ValueBox = Vector2.new(76, 24),
		Scrollbar = 4,
		Handle = 32,
		HandleMargin = 12,
	},
	Space = { Tiny = 4, Small = 8, Page = 10, Row = 14 },
	Radius = { Control = 2, Card = 3 },

	Tween = {
		Slide = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		Fade = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	},
	SaveDelay = 0.5, -- changes within this many seconds are saved together
	ResultTime = 1.2, -- how long a button shows ✓ or ✕
}

type Saved = { values: { [string]: any }, page: string?, open: boolean? }

-- Both may yield. If Load errors, the window runs on defaults and never calls Save, so it can't overwrite good data.
type Store = {
	Load: () -> any, -- a Saved table, or nil the first time
	Save: (saved: Saved) -> (),
}

-- Keeps everything as JSON in the executor's workspace folder: DrawerUI/<name>.json
function Config.FileStore(name: string): Store
	assert(readfile and writefile and isfile and isfolder and makefolder, "DrawerUI: this executor has no file functions, use another Store")
	local folder = "DrawerUI"
	local path = `{folder}/{name}.json`
	return {
		Load = function(): any
			return if isfile(path) then HttpService:JSONDecode(readfile(path)) else nil
		end,
		Save = function(saved: Saved)
			if not isfolder(folder) then
				makefolder(folder)
			end
			writefile(path, HttpService:JSONEncode(saved))
		end,
	}
end

-- Keeps everything as JSON in one attribute. Set from a client it survives respawns, not rejoining.
function Config.AttributeStore(instance: Instance, attribute: string): Store
	return {
		Load = function(): any
			local json = instance:GetAttribute(attribute)
			return if type(json) == "string" then HttpService:JSONDecode(json) else nil
		end,
		Save = function(saved: Saved)
			instance:SetAttribute(attribute, HttpService:JSONEncode(saved))
		end,
	}
end

-- Whatever a store returned, in the right shape
function Config.CleanSaved(raw: any): Saved
	local saved: any = if type(raw) == "table" then raw else {}
	return {
		values = if type(saved.values) == "table" then table.clone(saved.values) else {},
		page = if type(saved.page) == "string" then saved.page else nil,
		open = if type(saved.open) == "boolean" then saved.open else nil,
	}
end

-- Each Clean function returns a value the control can hold, or nil if the input doesn't fit it.

function Config.CleanBoolean(value: any): boolean?
	return if type(value) == "boolean" then value else nil
end

function Config.CleanNumber(value: any, min: number, max: number, step: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local clamped = math.clamp(value, min, max)
	local snapped = min + math.round((clamped - min) / step) * step
	-- %.10g: 0.1 steps would otherwise show as 0.30000000000000004
	return math.clamp(tonumber(string.format("%.10g", snapped)) :: number, min, max)
end

function Config.CleanChoice(value: any, options: { string }): string?
	return if type(value) == "string" and table.find(options, value) then value else nil
end

function Config.CleanChoices(value: any, options: { string }): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local picked: { string } = {}
	for _, option in options do
		if table.find(value, option) then
			table.insert(picked, option)
		end
	end
	return picked
end

function Config.CleanText(value: any, maxLength: number?): string?
	if type(value) ~= "string" or not utf8.len(value) then
		return nil
	end
	local cut = if maxLength then utf8.offset(value, maxLength + 1) else nil
	return if cut then string.sub(value, 1, cut - 1) else value
end

return Config
end)()

local Builder = (function()
-- Builds the instances and returns the ones the controller needs. No events, tweens or state in here.

local Theme = Config.Theme
local Color, Size, Space, Radius = Theme.Color, Theme.Size, Theme.Space, Theme.Radius

local Builder = {}

-- Sets props, then parents the children in the order given
local function build<T>(instance: T, props: { [string]: any }, children: { Instance }?): T
	local target = instance :: any
	for name, value in props do
		target[name] = value
	end
	for order, child in children or {} do
		if child:IsA("GuiObject") then
			child.LayoutOrder = order
		end
		child.Parent = target
	end
	return instance
end

local function corner(radius: number): UICorner
	return build(Instance.new("UICorner"), { CornerRadius = UDim.new(0, radius) })
end

local function border(): UIStroke
	return build(Instance.new("UIStroke"), { Color = Color.Border, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function padding(vertical: number, horizontal: number): UIPadding
	return build(Instance.new("UIPadding"), {
		PaddingTop = UDim.new(0, vertical),
		PaddingBottom = UDim.new(0, vertical),
		PaddingLeft = UDim.new(0, horizontal),
		PaddingRight = UDim.new(0, horizontal),
	})
end

local function list(gap: number, props: { [string]: any }?): UIListLayout
	local layout = build(Instance.new("UIListLayout"), {
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return build(layout, props or {})
end

local function frame(props: { [string]: any }, children: { Instance }?): Frame
	return build(build(Instance.new("Frame"), { BackgroundTransparency = 1, BorderSizePixel = 0 }), props, children)
end

local function textProps(): { [string]: any }
	return {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Theme.Font,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
end

local function label(props: { [string]: any }, children: { Instance }?): TextLabel
	return build(build(Instance.new("TextLabel"), textProps()), props, children)
end

local function button(props: { [string]: any }, children: { Instance }?): TextButton
	local base = build(build(Instance.new("TextButton"), textProps()), { AutoButtonColor = false, Text = "" })
	return build(base, props, children)
end

-- A bordered box: buttons, chips, dropdowns, text boxes
local function boxed(props: { [string]: any }): { [string]: any }
	local merged: { [string]: any } = {
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Input,
		Size = UDim2.new(1, 0, 0, Size.Control),
	}
	for name, value in props do
		merged[name] = value
	end
	return merged
end

local function line(size: UDim2, position: UDim2?): Frame
	return frame({
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Border,
		Size = size,
		Position = position or UDim2.new(),
	})
end

type Shell = {
	Gui: ScreenGui,
	Dim: TextButton,
	Handle: TextButton,
	Drawer: Frame,
	Close: TextButton,
	Tabs: ScrollingFrame,
	Pages: Frame,
	Cover: Frame,
}

function Builder.Shell(title: string, hints: string?): Shell
	local dim = button({
		Name = "Dim",
		-- Oversized: the ScreenGui stops below the Roblox top bar, the dimming shouldn't
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		BackgroundColor3 = Color.Dim,
		Modal = true, -- frees the mouse in first person and shift lock while the drawer is open
		Selectable = false,
		Visible = false,
		ZIndex = 1,
	})

	local handle = button(boxed({
		Name = "Handle",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Size.HandleMargin, 0, Size.HandleMargin),
		Size = UDim2.fromOffset(0, Size.Handle),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		Text = string.upper(title),
		ZIndex = 2,
	}), { corner(Radius.Control), border(), padding(0, Space.Row) })

	local close = button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -Space.Page, 0.5, 0),
		Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Card,
		TextColor3 = Color.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "✕",
	}, { corner(Radius.Control) })

	local header = frame({
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Size.Header),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Card,
	}, {
		label({
			Name = "Title",
			Position = UDim2.fromOffset(Space.Row, 0),
			Size = UDim2.new(1, -(Size.CloseButton + Space.Page + Space.Row * 2), 1, 0),
			Font = Theme.FontBold,
			TextSize = Theme.TextSize.Title,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = title,
		}),
		close,
		line(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)),
	})

	local tabs = build(Instance.new("ScrollingFrame"), {
		Name = "Tabs",
		Size = UDim2.new(0, Size.TabBar, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Selectable = false,
	}, {
		list(Space.Tiny, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		padding(Space.Small, 0),
	})

	-- Fading this out over the page is the page's fade-in. A CanvasGroup would do it too, but it blurs text on low graphics settings.
	local cover = frame({
		Name = "Cover",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color.Background,
		ZIndex = 2,
	})
	local pages = frame({
		Name = "Pages",
		Position = UDim2.fromOffset(Size.TabBar, 0),
		Size = UDim2.new(1, -Size.TabBar, 1, 0),
	}, { cover })

	local hintHeight = if hints then Size.Hints else 0
	local drawer = frame({
		Name = "Drawer",
		-- AnchorPoint.X slides it: 0 is just off the right edge, 1 is fully in, at any width
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Background,
		Active = true, -- clicks on the drawer must not reach Dim
		Visible = false,
		ZIndex = 3,
	}, {
		build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.DrawerWidth, math.huge) }),
		border(),
		header,
		frame({
			Name = "Main",
			Position = UDim2.fromOffset(0, Size.Header),
			Size = UDim2.new(1, 0, 1, -(Size.Header + hintHeight)),
		}, { tabs, line(UDim2.new(0, 1, 1, 0), UDim2.fromOffset(Size.TabBar - 1, 0)), pages }),
	})
	if hints then
		label({
			Name = "Hints",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, hintHeight),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color.Card,
			TextColor3 = Color.Muted,
			TextSize = Theme.TextSize.Small,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = hints,
		}, { padding(0, Space.Row) }).Parent = drawer
	end

	local gui = build(Instance.new("ScreenGui"), {
		Name = `DrawerUI_{title}`,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ClipToDeviceSafeArea = false, -- lets the dimming reach under a phone's notch
		DisplayOrder = 100,
	}, { dim, handle, drawer })

	return {
		Gui = gui,
		Dim = dim,
		Handle = handle,
		Drawer = drawer,
		Close = close,
		Tabs = tabs,
		Pages = pages,
		Cover = cover,
	}
end

type Tab = { Button: TextButton, Mark: Frame, Page: ScrollingFrame, Card: Frame }

function Builder.Tab(name: string, icon: string?): Tab
	local mark = frame({
		Name = "Mark",
		Size = UDim2.new(0, Size.TabMark, 1, 0),
		BackgroundColor3 = Color.Accent,
	})
	local tabButton = button({
		Name = name,
		Size = UDim2.fromOffset(Size.Tab.X, Size.Tab.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Background,
		TextColor3 = Color.Muted,
		TextSize = Theme.TextSize.Icon,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = icon or string.sub(name, 1, utf8.offset(name, 2) :: number - 1),
	}, { corner(Radius.Control), mark })

	local card = frame({
		Name = "Card",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Card,
	}, {
		corner(Radius.Card),
		border(),
		list(0),
		label({
			Name = "Heading",
			Size = UDim2.new(1, 0, 0, Size.Control),
			Font = Theme.FontBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Color.Muted,
			Text = if icon then `{icon}  {string.upper(name)}` else string.upper(name),
		}, { padding(0, Space.Row) }),
	})

	local page = build(Instance.new("ScrollingFrame"), {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = Size.Scrollbar,
		ScrollBarImageColor3 = Color.Track,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Selectable = false,
		Visible = false,
	}, { padding(Space.Page, Space.Page), card })

	return { Button = tabButton, Mark = mark, Page = page, Card = card }
end

-- One control's slot in a card: a divider, the row itself, and a cover that greys it out while it's disabled
type Slot = { Root: Frame, Cover: TextButton }

function Builder.Slot(row: GuiObject): Slot
	local cover = button({ -- a button, so clicks stop here
		Name = "Disabled",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color.Card,
		BackgroundTransparency = Theme.DisabledTransparency,
		Selectable = false,
		Visible = false,
		ZIndex = 2,
	})
	local root = frame({
		Name = row.Name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { row, line(UDim2.new(1, 0, 0, 1)), cover })
	return { Root = root, Cover = cover }
end

local function rowProps(name: string): { [string]: any }
	return {
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Card,
	}
end

-- A control's name; reserved: the width of what sits to its right
local function caption(name: string, reserved: number?): TextLabel
	return label({
		Name = "Label",
		Size = UDim2.new(1, -(reserved or 0), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Text = name,
	})
end

-- Label on top, control below
local function column(name: string, children: { Instance }): Frame
	local all: { Instance } = { padding(Space.Page, Space.Row), list(Space.Small) }
	table.move(children, 1, #children, #all + 1, all)
	return frame(rowProps(name), all)
end

local function sideBySide(): UIListLayout
	return list(Space.Small, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
end

function Builder.Text(): TextLabel
	return label({
		Name = "Text",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = Color.Muted,
		TextSize = Theme.TextSize.Small,
	}, { padding(Space.Page, Space.Row) })
end

type Toggle = { Row: TextButton, Track: Frame, Knob: Frame }

function Builder.Toggle(name: string): Toggle
	local knob = frame({
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(Size.Knob, Size.Knob),
		BackgroundTransparency = 0,
	}, { corner(Radius.Control) })
	local track = frame({
		Name = "Track",
		Size = UDim2.fromOffset(Size.Switch.X, Size.Switch.Y),
		BackgroundTransparency = 0,
	}, { corner(Radius.Control), border(), knob })
	local row = button(rowProps(name), {
		padding(Space.Page, Space.Row),
		sideBySide(),
		caption(name, Size.Switch.X + Space.Small),
		track,
	})
	return { Row = row, Track = track, Knob = knob }
end

type Slider = { Row: Frame, Value: TextBox, Hit: TextButton, Fill: Frame, Thumb: Frame }

function Builder.Slider(name: string): Slider
	local value = build(build(Instance.new("TextBox"), textProps()), boxed({
		Name = "Value",
		Size = UDim2.fromOffset(Size.ValueBox.X, Size.ValueBox.Y),
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
	}), { corner(Radius.Control), border() })
	local fill = frame({ Name = "Fill", BackgroundTransparency = 0, BackgroundColor3 = Color.Accent })
	local thumb = frame({
		Name = "Thumb",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(Size.SliderThumb.X, Size.SliderThumb.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color.Text,
		ZIndex = 2,
	}, { corner(Radius.Control) })
	local hit = button({
		Name = "Hit",
		Size = UDim2.new(1, 0, 0, Size.SliderHit),
		Selectable = false, -- a gamepad edits the number box instead
	}, {
		frame({
			Name = "Track",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, Size.SliderTrack),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color.Track,
		}, { fill }),
		thumb,
	})
	local top = frame({
		Name = "Top",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { sideBySide(), caption(name, Size.ValueBox.X + Space.Small), value })
	return { Row = column(name, { top, hit }), Value = value, Hit = hit, Fill = fill, Thumb = thumb }
end

local function optionButton(option: string): TextButton
	return button(
		boxed({ Name = option, Text = option, TextTruncate = Enum.TextTruncate.AtEnd }),
		{ corner(Radius.Control), border(), padding(0, Space.Page) }
	)
end

type Dropdown = { Row: Frame, Button: TextButton, Menu: Frame, Options: { TextButton } }

function Builder.Dropdown(name: string, options: { string }): Dropdown
	local buttons: { TextButton } = {}
	local children: { Instance } = { list(Space.Tiny) }
	for _, option in options do
		local choice = optionButton(option)
		table.insert(buttons, choice)
		table.insert(children, choice)
	end
	local menu = frame({
		Name = "Menu",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, children)
	local current = optionButton("Current")
	return { Row = column(name, { caption(name), current, menu }), Button = current, Menu = menu, Options = buttons }
end

type Chips = { Row: Frame, Options: { TextButton } }

function Builder.Chips(name: string, options: { string }): Chips
	local buttons: { TextButton } = {}
	local children: { Instance } = {
		list(Space.Tiny, { FillDirection = Enum.FillDirection.Horizontal, Wraps = true }),
	}
	for _, option in options do
		local chip = optionButton(option)
		chip.Size = UDim2.fromOffset(0, Size.CloseButton)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.TextTruncate = Enum.TextTruncate.None
		table.insert(buttons, chip)
		table.insert(children, chip)
	end
	local chips = frame({
		Name = "Chips",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, children)
	return { Row = column(name, { caption(name), chips }), Options = buttons }
end

type Textbox = { Row: Frame, Box: TextBox }

function Builder.Textbox(name: string, placeholder: string?): Textbox
	local box = build(build(Instance.new("TextBox"), textProps()), boxed({
		Name = "Box",
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		PlaceholderText = placeholder or "",
		PlaceholderColor3 = Color.Muted,
	}), { corner(Radius.Control), border(), padding(0, Space.Page) })
	return { Row = column(name, { caption(name), box }), Box = box }
end

type Button = { Row: Frame, Button: TextButton, Mark: TextLabel }

function Builder.Button(name: string): Button
	local mark = label({
		Name = "Mark",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	local action = button(
		boxed({ Name = "Action", Font = Theme.FontBold, Text = name }),
		{ corner(Radius.Control), border(), padding(0, Space.Page), mark }
	)
	return { Row = column(name, { action }), Button = action, Mark = mark }
end

return Builder
end)()

local Controller = (function()
-- The library itself: CreateWindow, tabs, controls, tweens, input, saving and cleanup.
local ContextActionService = game:GetService("ContextActionService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")


local Theme = Config.Theme
local Color = Theme.Color

type Element<T> = { Get: (self: any) -> T, Set: (self: any, value: T) -> () }

-- Flag: the name a value is saved under; without one it isn't saved.
-- Callback: runs on every change, and once at the start if a saved value replaced the default.
type ToggleOptions = {
	Name: string,
	Default: boolean,
	Flag: string?,
	Callback: ((value: boolean) -> ())?,
	Disabled: (() -> boolean)?,
}
type SliderOptions = {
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
type DropdownOptions = {
	Name: string,
	Options: { string },
	Default: string,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: (() -> boolean)?,
}
type MultiOptions = {
	Name: string,
	Options: { string },
	Default: { string },
	Flag: string?,
	Callback: ((value: { string }) -> ())?,
	Disabled: (() -> boolean)?,
}
type TextboxOptions = {
	Name: string,
	Placeholder: string?,
	MaxLength: number?,
	Default: string,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: (() -> boolean)?,
}
type ButtonOptions = { Name: string, Callback: () -> (), Disabled: (() -> boolean)? }

type Tab = {
	AddToggle: (self: any, options: ToggleOptions) -> Element<boolean>,
	AddSlider: (self: any, options: SliderOptions) -> Element<number>,
	AddDropdown: (self: any, options: DropdownOptions) -> Element<string>,
	AddMultiDropdown: (self: any, options: MultiOptions) -> Element<{ string }>,
	AddTextbox: (self: any, options: TextboxOptions) -> Element<string>,
	AddButton: (self: any, options: ButtonOptions) -> (),
	AddLabel: (self: any, text: string | () -> string) -> (),
}
type Window = {
	AddTab: (self: any, options: { Name: string, Icon: string? }) -> Tab,
	Open: (self: any) -> (),
	Close: (self: any) -> (),
	Toggle: (self: any) -> (),
	IsOpen: (self: any) -> boolean,
	Destroy: (self: any) -> (),
}
type WindowOptions = {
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
end)()

return Controller
