--!strict
-- Builds the instances and returns the ones the controller needs. No events, tweens or state in here.
local Config = require("./Config")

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

export type Shell = {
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

export type Tab = { Button: TextButton, Mark: Frame, Page: ScrollingFrame, Card: Frame }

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
export type Slot = { Root: Frame, Cover: TextButton }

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

export type Toggle = { Row: TextButton, Track: Frame, Knob: Frame }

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

export type Slider = { Row: Frame, Value: TextBox, Hit: TextButton, Fill: Frame, Thumb: Frame }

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

export type Dropdown = { Row: Frame, Button: TextButton, Menu: Frame, Options: { TextButton } }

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

export type Chips = { Row: Frame, Options: { TextButton } }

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

export type Textbox = { Row: Frame, Box: TextBox }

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

export type Button = { Row: Frame, Button: TextButton, Mark: TextLabel }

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
