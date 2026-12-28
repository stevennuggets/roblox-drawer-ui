--!strict
-- Builds the instances and returns the ones the controller needs. No events, tweens or state in here.
local Config = require("./Config")

local Theme = Config.Theme
local Size, Space = Theme.Size, Theme.Space

local Builder = {}

-- Sets props, then parents the children in the order given.
-- Colors are given by name and kept as attributes: the controller fills them in from the current theme.
-- So is Surface, for what a background image shows through: a "Card", or a "Row" that lies on one.
local function build<T>(instance: T, props: { [string]: any }, children: { Instance }?): T
	local target = instance :: any
	for name, value in props do
		if name == "Surface" or (type(value) == "string" and string.find(name, "Color")) then
			target:SetAttribute(name, value)
		else
			target[name] = value
		end
	end
	for order, child in children or {} do
		if child:IsA("GuiObject") then
			child.LayoutOrder = order
		end
		child.Parent = target
	end
	return instance
end

-- rounding: times the theme's radius
local function corner(rounding: number?): UICorner
	local instance = Instance.new("UICorner")
	instance:SetAttribute("Rounding", rounding or 1)
	return instance
end

local function border(): UIStroke
	return build(Instance.new("UIStroke"), { Color = "Border", ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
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
		TextColor3 = "Text",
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
		BackgroundColor3 = "Input",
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
		BackgroundColor3 = "Border",
		Size = size,
		Position = position or UDim2.new(),
	})
end

local function textBox(props: { [string]: any }): TextBox
	local base = build(build(Instance.new("TextBox"), textProps()), boxed({
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		PlaceholderColor3 = "Muted",
		Text = "",
	}))
	return build(base, props, { corner(), border(), padding(0, Space.Page) })
end

export type Shell = {
	Gui: ScreenGui,
	Root: Frame, -- as large as the ScreenGui, with all of it. In VR it can be on a board of its own, see VR.Board
	Dim: TextButton,
	Handle: TextButton,
	Drawer: TextButton,
	Image: ImageLabel, -- behind all of it
	Scale: UIScale,
	Header: Frame,
	Title: TextLabel,
	Status: TextLabel,
	Tip: TextLabel,
	Minimize: TextButton,
	Fade: TextButton,
	Panes: TextButton,
	Full: TextButton,
	Close: TextButton,
	Search: Frame,
	Query: TextBox,
	NoMatches: TextLabel,
	Ring: Frame,
	RingStroke: UIStroke,
	Toasts: Frame,
	Overlays: Frame,
	OverlayList: UIListLayout,
	GuideX: Frame, -- what a dragged overlay lines up with: from top to bottom, and from left to right
	GuideY: Frame,
	Main: Frame,
	Hints: Frame,
	Fader: CanvasGroup,
	FaderPadding: UIPadding,
	Grip: TextButton,
	GripLine: Frame,
	Mover: TextButton,
	MoverLine: Frame,
	Corner: TextButton,
	Tabs: ScrollingFrame,
	TabList: UIListLayout,
	TabPadding: UIPadding,
	Divider: Frame,
	Pages: Frame,
	Scroll: ScrollingFrame,
	List: UIListLayout,
	Cover: Frame,
	Veil: Frame, -- over all that is in the drawer
}

local function scroller(name: string, children: { Instance }): ScrollingFrame
	return build(Instance.new("ScrollingFrame"), {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = Size.Scrollbar,
		ScrollBarImageColor3 = "Track",
		Selectable = false,
	}, children)
end

local function windowButton(name: string, icon: string): TextButton
	return button({
		Name = name,
		Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = icon,
	}, { corner() })
end

-- A triangle in the bottom right corner, to resize something: the gradient hides the half above the diagonal
local function cornerGrip(name: string): TextButton
	return button({
		Name = name,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Muted",
		Selectable = false,
		ZIndex = 5,
	}, {
		build(Instance.new("UIGradient"), {
			Rotation = 45,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 1),
				NumberSequenceKeypoint.new(0.501, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
end

-- For hints next to each other
local function wrapping(alignment: Enum.HorizontalAlignment): UIListLayout
	return list(Space.Row, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = alignment,
		Wraps = true,
	})
end

-- One hint: the keys, then what they do
function Builder.Hint(): Frame
	return frame({
		Name = "Hint",
		Size = UDim2.fromOffset(0, Size.Hints),
		AutomaticSize = Enum.AutomaticSize.X,
	}, {
		list(Space.Tiny, {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
end

function Builder.Word(text: string, color: string): TextLabel
	return label({
		Name = "Word",
		AutomaticSize = Enum.AutomaticSize.XY,
		Font = if color == "Text" then Theme.FontBold else Theme.Font,
		TextColor3 = color,
		TextSize = Theme.TextSize.Small,
		Text = text,
	})
end

function Builder.Picture(): ImageLabel
	return build(Instance.new("ImageLabel"), {
		Name = "Picture",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
end

-- Sizes and positions that depend on the layout (which edge, where the tabs go) are the controller's: see applyLayout
-- Below a window in VR, to move it with the laser
local function newMover(): (TextButton, Frame)
	local moverLine = frame({
		Name = "Line",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Size.MoverLine.X, Size.MoverLine.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Muted",
	}, { build(Instance.new("UICorner"), { CornerRadius = UDim.new(1, 0) }) })
	return button({
		Name = "Mover",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(Size.MoverLine.X + Size.Mover, Size.Mover),
		Selectable = false,
		ZIndex = 3,
	}, { moverLine }),
		moverLine
end

function Builder.Shell(title: string, showHints: boolean, showSearch: boolean): Shell
	local dim = button({
		Name = "Dim",
		-- Oversized: the ScreenGui stops below the Roblox top bar, the dimming shouldn't
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		BackgroundColor3 = "Dim",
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
	}), { corner(), border(), padding(0, Space.Row) })

	local minimize, fade, full = windowButton("Minimize", "–"), windowButton("Fade", "◊"), windowButton("Full", "■")
	local panes = windowButton("Panes", "||")
	local close = windowButton("Close", "×")
	close.Modal = true -- frees the mouse in first person and shift lock while the drawer is open
	local buttons = list(Space.Tiny, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	local buttonsWidth = Size.CloseButton * 5 + Space.Tiny * 4

	local status = label({
		Name = "Status",
		Position = UDim2.fromOffset(Space.Row, Size.Header - Theme.TextSize.Small),
		Size = UDim2.new(1, -Space.Row * 2, 0, Theme.TextSize.Small + 2),
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	local heading = label({
		Name = "Title",
		Position = UDim2.fromOffset(Space.Row, 0), -- its size: applyLayout
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Title,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = title,
	})
	local header = frame({
		Name = "Header",
		Size = UDim2.new(1, 0, 0, Size.Header),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
	}, {
		heading,
		frame({
			Name = "Buttons",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -Space.Page, 0, 0),
			Size = UDim2.new(0, buttonsWidth, 0, Size.Header),
		}, { buttons, minimize, fade, panes, full, close }),
		status,
		line(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)),
	})

	local tabList = list(Space.Tiny)
	local barPadding = (Size.TabBar - Size.Tab.X) / 2
	local tabPadding = padding(barPadding, barPadding)
	local tabs = scroller("Tabs", { tabList, tabPadding })
	tabs.ScrollBarThickness = 2
	local pageList = list(Space.Small)
	local scroll = scroller("Scroll", { padding(Space.Page, Space.Page), pageList })

	-- Fading this out over the page is the page's fade-in. A CanvasGroup would do it too, but it blurs text on low graphics settings.
	local cover = frame({
		Name = "Cover",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = "Background",
		ZIndex = 2,
	})
	local noMatches = label({
		Name = "NoMatches",
		Size = UDim2.new(1, 0, 0, Size.Search),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = "Muted",
		Text = "No matches",
		Visible = false,
	})
	local pages = frame({ Name = "Pages" }, { scroll, noMatches, cover })
	local divider = line(UDim2.new())

	local hintHeight = if showHints then Size.Hints else 0
	-- Its second line is cut off, so what doesn't fit isn't there at all
	local hints = frame({
		Name = "Hints",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, hintHeight),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
		ClipsDescendants = true,
		Visible = showHints,
	}, { padding(0, Space.Row), wrapping(Enum.HorizontalAlignment.Right) })

	local query = textBox({ Name = "Query", PlaceholderText = "Search…" })
	local searchHeight = if showSearch then Size.Search else 0
	local search = frame({
		Name = "Search",
		Size = UDim2.new(1, 0, 0, searchHeight), -- its place and Main's: applyLayout
		Visible = showSearch,
	}, {
		frame({ Name = "Inset", Size = UDim2.fromScale(1, 1) }, { padding(Space.Small, Space.Page), query }),
		line(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)),
	})
	local main = frame({
		Name = "Main",
	}, { tabs, divider, pages })

	-- What resizes it: a drawer's inner edge, a floating window's bottom right corner.
	local gripLine = frame({ Name = "Line", BackgroundColor3 = "Accent" })
	local grip = button({ Name = "Grip", Selectable = false, ZIndex = 5 }, { gripLine })
	local resizeCorner = cornerGrip("Corner")
	local mover, moverLine = newMover()
	mover.Visible = false

	-- Lies over the control a gamepad is on
	local ringStroke = border()
	ringStroke.Thickness = Size.Ring
	local ring = frame({ Name = "Ring", BackgroundColor3 = "Accent", Visible = false, ZIndex = 6 }, { corner(), ringStroke })

	local veil = frame({ Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = "Background", ZIndex = 7 })
	local image = build(Instance.new("ImageLabel"), {
		Name = "Image",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		TileSize = UDim2.fromOffset(Size.ImageTile, Size.ImageTile),
		Visible = false,
		ZIndex = 0,
	})
	local scale = Instance.new("UIScale")
	local drawer = button({ -- a button, because clicks go through a Frame to Dim behind it, even an Active one
		Name = "Drawer",
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		Selectable = false,
		Visible = false,
		ZIndex = 3,
	}, {
		scale,
		border(),
		image,
		header,
		search,
		main,
		hints,
		grip,
		resizeCorner,
		veil,
		ring,
	})
	-- Holds the drawer only while fading is on, because a CanvasGroup can blur text on low graphics settings
	local faderPadding = Instance.new("UIPadding")
	local fader = build(Instance.new("CanvasGroup"), {
		Name = "Fader",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, { faderPadding })

	local toasts = frame({
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Size.ToastMargin, 0, Size.ToastMargin),
		Size = UDim2.new(0, Size.Toast, 1, -Size.ToastMargin * 2),
		ZIndex = 5,
	}, { list(Space.Small, { VerticalAlignment = Enum.VerticalAlignment.Bottom }) })
	local overlayList = list(Space.Small)
	local overlays = frame({
		Name = "Overlays",
		Position = UDim2.fromOffset(Size.HandleMargin, Size.HandleMargin),
		Size = UDim2.new(1, -Size.HandleMargin * 2, 1, -Size.HandleMargin * 2),
		ZIndex = 2,
	}, { overlayList })

	local function guide(name: string, size: UDim2): Frame
		return frame({
			Name = name,
			Size = size,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Accent",
			Visible = false,
			ZIndex = 4,
		})
	end
	local guideX, guideY = guide("GuideX", UDim2.new(0, 1, 1, 0)), guide("GuideY", UDim2.new(1, 0, 0, 1))

	local tip = label({
		Name = "Tip",
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextSize = Theme.TextSize.Small,
		TextWrapped = true,
		Visible = false,
		ZIndex = 8,
	}, {
		corner(),
		border(),
		padding(Space.Tiny, Space.Small),
		build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.Tip, math.huge) }),
	})

	local root = frame({ Name = "Root", Size = UDim2.fromScale(1, 1) }, { dim, overlays, handle, fader, drawer, mover, guideX, guideY, toasts, tip })
	local gui = build(Instance.new("ScreenGui"), {
		Name = `DrawerUI_{title}`,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ClipToDeviceSafeArea = false, -- lets the dimming reach under a phone's notch
		DisplayOrder = 100,
	}, { root })

	return {
		Gui = gui,
		Root = root,
		Dim = dim,
		Handle = handle,
		Drawer = drawer,
		Image = image,
		Scale = scale,
		Header = header,
		Title = heading,
		Status = status,
		Tip = tip,
		Minimize = minimize,
		Fade = fade,
		Panes = panes,
		Full = full,
		Close = close,
		Search = search,
		Query = query,
		NoMatches = noMatches,
		Ring = ring,
		RingStroke = ringStroke,
		Toasts = toasts,
		Overlays = overlays,
		OverlayList = overlayList,
		GuideX = guideX,
		GuideY = guideY,
		Main = main,
		Hints = hints,
		Fader = fader,
		FaderPadding = faderPadding,
		Grip = grip,
		GripLine = gripLine,
		Mover = mover,
		MoverLine = moverLine,
		Corner = resizeCorner,
		Tabs = tabs,
		TabList = tabList,
		TabPadding = tabPadding,
		Divider = divider,
		Pages = pages,
		Scroll = scroll,
		List = pageList,
		Cover = cover,
		Veil = veil,
	}
end

-- Pane: holds the card while sections are side by side, each scrolling on its own
export type Card = { Card: Frame, Stroke: UIStroke, Pane: ScrollingFrame, Heading: TextButton, Arrow: TextLabel }

-- One section. heading: "" for the one above the tabs
function Builder.Card(name: string, heading: string): Card
	local arrow = label({
		Name = "Arrow",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	local head = button({
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, Size.Control),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		Text = heading,
		Visible = heading ~= "",
	}, { padding(0, Space.Row), arrow })
	local stroke = border()
	local card = frame({
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Card",
	}, { corner(1.5), stroke, list(0), head })
	local pane = scroller(`{name} pane`, { padding(1, 1) }) -- 1: room for the card's border
	return { Card = card, Stroke = stroke, Pane = pane, Heading = head, Arrow = arrow }
end

-- Picture and Caption: instead of the button's text, while an icon theme has a picture for it
export type Tab = {
	Button: TextButton,
	Mark: Frame,
	Picture: ImageLabel,
	Caption: TextLabel,
	Section: Card,
	HeadPicture: ImageLabel,
	HeadPadding: UIPadding,
}

function Builder.Tab(name: string): Tab
	local mark = frame({ Name = "Mark", BackgroundColor3 = "Accent" })
	local tabButton = button({
		Name = name,
		Text = name,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, { corner(), mark })
	local picture, caption_ = Builder.Picture(), Builder.Word(name, "Muted")
	caption_.Visible = false
	caption_.AutomaticSize = Enum.AutomaticSize.None -- its size depends on that of the tab
	caption_.TextTruncate = Enum.TextTruncate.AtEnd
	frame({ Name = "Themed", Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = tabButton }, {
		list(Space.Small, {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		picture,
		caption_,
	})

	local section = Builder.Card(name, string.upper(name))
	local headPicture = Builder.Picture()
	headPicture.AnchorPoint = Vector2.new(0, 0.5)
	headPicture.Parent = section.Heading
	return {
		Button = tabButton,
		Mark = mark,
		Picture = picture,
		Caption = caption_,
		Section = section,
		HeadPicture = headPicture,
		HeadPadding = section.Heading:FindFirstChildOfClass("UIPadding") :: UIPadding,
	}
end

-- One control's slot in a card: a divider, the row itself, and a cover that greys it out while it's disabled
export type Slot = { Root: Frame, Cover: TextButton }

-- side: it sits in a row next to others, where all but the first have the divider on their left
function Builder.Slot(row: GuiObject, side: boolean, first: boolean): Slot
	local cover = button({ -- a button, so clicks stop here
		Name = "Disabled",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = "Card",
		BackgroundTransparency = Theme.DisabledTransparency,
		Selectable = false,
		Visible = false,
		ZIndex = 2,
	})
	local divider = line(if side then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1))
	divider.Visible = not (side and first)
	local root = frame({
		Name = row.Name,
		Size = if side then UDim2.fromOffset(Size.RowItem, 0) else UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { row, divider, cover })
	return { Root = root, Cover = cover }
end

local function rowProps(name: string): { [string]: any }
	return {
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Row",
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

-- Whether a point on the screen is on it
function Builder.Covers(object: GuiObject, point: Vector3): boolean
	local low = object.AbsolutePosition
	local high = low + object.AbsoluteSize
	return point.X >= low.X and point.X <= high.X and point.Y >= low.Y and point.Y <= high.Y
end

-- The bar below the menu in VR, see Dashboard.luau
export type Dashboard = { Frame: TextButton, Time: TextLabel, Date: TextLabel, Close: TextButton, Apps: Frame, Mover: TextButton, MoverLine: Frame }

function Builder.Dashboard(): Dashboard
	local time = label({ Name = "Time", Size = UDim2.new(1, 0, 0.6, 0), Font = Theme.FontBold, TextSize = Theme.TextSize.Clock, TextYAlignment = Enum.TextYAlignment.Bottom })
	local date = label({ Name = "Date", Size = UDim2.new(1, 0, 0.4, 0), Position = UDim2.fromScale(0, 0.6), TextColor3 = "Muted", TextSize = Theme.TextSize.Small, TextYAlignment = Enum.TextYAlignment.Top })
	local close = windowButton("Close", "×")
	close.AnchorPoint, close.Position = Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5)
	local apps = frame({ Name = "Apps", Size = UDim2.fromScale(1, 1) }, {
		list(Space.Small, {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	-- A button, so that a click on it doesn't reach what is behind it
	local whole = button({
		Name = "Dashboard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Size.Dashboard.X, Size.Dashboard.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
	}, { corner(4), border(), padding(Space.Small, Space.Row * 2), time, date, close, apps })
	local mover, moverLine = newMover()
	mover.Position = UDim2.new(0.5, 0, 0.5, Size.Dashboard.Y / 2)
	return { Frame = whole, Time = time, Date = date, Close = close, Apps = apps, Mover = mover, MoverLine = moverLine }
end

export type AppButton = { Button: TextButton, Icon: TextLabel, Picture: ImageLabel } -- Picture: instead of Icon, with an icon theme

-- Opens an app, on that bar. It gets wider with them.
function Builder.App(bar: Dashboard, name: string, icon: string): AppButton
	local picture = Builder.Picture()
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.Position = UDim2.new(0.5, 0, 0.5, -Theme.TextSize.Small / 2)
	local emoji = label({ Name = "Icon", Text = icon, Size = UDim2.new(1, 0, 1, -Theme.TextSize.Small), TextSize = Theme.TextSize.Clock, TextXAlignment = Enum.TextXAlignment.Center })
	local app = button({
		Name = name,
		Text = name,
		Size = UDim2.fromOffset(Size.App.X, Size.App.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		TextColor3 = "Muted",
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, {
		corner(),
		padding(Space.Tiny, Space.Tiny),
		emoji,
		picture,
	})
	app.Parent = bar.Apps
	local count = 0
	for _, child in bar.Apps:GetChildren() do
		count += if child:IsA("TextButton") then 1 else 0
	end
	local wide = 2 * (Size.DashboardEnds + Space.Row * 2) + count * (Size.App.X + Space.Small)
	bar.Frame.Size = UDim2.fromOffset(math.max(Size.Dashboard.X, wide), Size.Dashboard.Y)
	return { Button = app, Icon = emoji, Picture = picture }
end

-- A window beside the menu in VR, for one more tab
export type Side = { Frame: TextButton, Scale: UIScale, Title: TextLabel, Close: TextButton, List: ScrollingFrame, Mover: TextButton, MoverLine: Frame }

function Builder.Side(): Side
	local title = label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, -(Size.CloseButton + Space.Page * 2) * 2, 1, 0),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	local close = windowButton("Close", "×")
	close.AnchorPoint, close.Position, close.Visible = Vector2.new(1, 0.5), UDim2.new(1, -Space.Page, 0.5, 0), false
	local cards = scroller("List", { padding(Space.Page, Space.Page), list(Space.Small) })
	cards.Position, cards.Size = UDim2.fromOffset(0, Size.Header), UDim2.new(1, 0, 1, -Size.Header)
	local scale = Instance.new("UIScale")
	local whole = button({
		Name = "Side",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		ClipsDescendants = true,
	}, { corner(), border(), scale, frame({ Name = "Header", Size = UDim2.new(1, 0, 0, Size.Header) }, { title, close }), cards })
	local mover, moverLine = newMover()
	return { Frame = whole, Scale = scale, Title = title, Close = close, List = cards, Mover = mover, MoverLine = moverLine }
end

-- A window of its own on the screen, next to the menu
export type Window = Side & { Corner: TextButton }

function Builder.Window(name: string): Window
	local side = Builder.Side()
	local grip = cornerGrip("Corner")
	side.Frame.Name, side.Frame.Visible, side.Frame.ZIndex = name, false, 5
	side.Title.Text, side.Close.Visible, side.List.Visible = name, true, false
	grip.Parent = side.Frame
	return {
		Frame = side.Frame, Scale = side.Scale, Title = side.Title, Close = side.Close, List = side.List,
		Mover = side.Mover, MoverLine = side.MoverLine, Corner = grip,
	}
end

-- One key of the keyboard on the screen. width: in keys. text: what it writes, or says. upper: with Shift
-- emoji: what it is instead while there are emoji. group: of emoji, that it goes to
export type KeySpec = { width: number, text: string, upper: string?, does: string?, button: string?, emoji: KeySpec?, group: number? }
-- Ring: marks a tab for the gamepad, as its color marks the open one
export type Keycap = { Button: TextButton, Main: TextLabel, Small: TextLabel, Hint: Frame, Ring: UIStroke }
export type Keyboard = { Frame: TextButton, Mover: TextButton, MoverLine: Frame, Text: TextLabel, Rows: { { Keycap } } }

function Builder.Keyboard(rows: { { KeySpec } }): Keyboard
	local text = label({ Name = "Text", Size = UDim2.new(1, -Space.Row * 2, 0, Size.KeyText), Position = UDim2.fromOffset(Space.Row, 0), ClipsDescendants = true })
	local keys = frame({ Name = "Keys", Size = UDim2.new(1, -Space.Small, 1, -Size.KeyText - Space.Tiny), Position = UDim2.fromOffset(Space.Tiny, Size.KeyText) })
	local made: { { Keycap } } = {}
	for index, row in rows do
		local caps: { Keycap } = {}
		local wide, x = 0, 0
		for _, spec in row do
			wide += spec.width
		end
		for _, spec in row do
			local letter = string.find(spec.text, "^%a$") ~= nil
			local small = label({
				Name = "Small",
				Size = UDim2.new(1, 0, 0, Theme.TextSize.Small),
				Position = UDim2.fromOffset(0, Space.Tiny),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = "Muted",
				TextSize = Theme.TextSize.Small,
				Text = if letter then "" else spec.upper or "",
			})
			local main = label({
				Name = "Main",
				Size = UDim2.new(1, 0, 1, if small.Text == "" then 0 else -Space.Row),
				Position = UDim2.fromOffset(0, if small.Text == "" then 0 else Space.Row),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextSize = if spec.does then Theme.TextSize.Body else Theme.TextSize.Key,
				Text = spec.text,
			})
			local hint = frame({
				Name = "Hint",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, Space.Tiny, 0.5, 0),
				Size = UDim2.fromOffset(0, Size.Hints),
				AutomaticSize = Enum.AutomaticSize.X,
			})
			local ring = build(Instance.new("UIStroke"), { Color = "Text", Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false })
			local cap = button({
				Name = spec.does or spec.text,
				Position = UDim2.new(x / wide, Size.KeyGap / 2, (index - 1) / #rows, Size.KeyGap / 2),
				Size = UDim2.new(spec.width / wide, -Size.KeyGap, 1 / #rows, -Size.KeyGap),
				BackgroundTransparency = 0,
				BackgroundColor3 = if spec.does then "Background" else "Card",
			}, { corner(), small, main, hint, ring })
			cap.Parent = keys
			x += spec.width
			table.insert(caps, { Button = cap, Main = main, Small = small, Hint = hint, Ring = ring })
		end
		table.insert(made, caps)
	end
	-- A button, so that a click between the keys doesn't reach what is behind it
	local whole = button({
		Name = "Keyboard",
		Size = UDim2.new(1, -Size.KeyboardMargin * 2, 0, Size.Keyboard.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Track",
		Visible = false,
		ZIndex = 50,
	}, { corner(1.5), build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.Keyboard.X, math.huge) }), text, keys })
	local mover, moverLine = newMover()
	mover.Position = UDim2.new(0.5, 0, 0.5, Size.Keyboard.Y / 2)
	return { Frame = whole, Mover = mover, MoverLine = moverLine, Text = text, Rows = made }
end

-- Marks a favorite. It fits in the margin left of a control. White, so that the emoji keeps its own color.
function Builder.Star(): TextButton
	return build(Instance.new("TextButton"), {
		Name = "Favorite",
		Size = UDim2.fromOffset(Space.Row, Size.Control),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Selectable = false,
		Font = Theme.Font,
		TextSize = Theme.TextSize.Star,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "⭐",
		Visible = false,
		ZIndex = 3, -- over the cover of a disabled one
	})
end

export type Group = { Row: Frame, Heading: TextButton, Label: TextLabel, Arrow: TextLabel, Body: Frame }

-- Controls under a heading that folds them away
function Builder.Group(name: string): Group
	local text = label({
		Name = "Label",
		Size = UDim2.new(1, -Space.Page * 2, 1, 0),
		Font = Theme.FontBold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local arrow = label({
		Name = "Arrow",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = "Muted",
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local heading = button({
		Name = "Heading",
		Size = UDim2.new(1, 0, 0, Size.Control),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
		Surface = "Row",
	}, { padding(0, Space.Row), text, arrow })
	local inset = padding(0, 0)
	inset.PaddingLeft = UDim.new(0, Space.Row) -- so one can see what is in it
	local body = frame({
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { inset, list(0) })
	local row = frame({
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { list(0), heading, body })
	return { Row = row, Heading = heading, Label = text, Arrow = arrow, Body = body }
end

-- Controls side by side; they share the width, and wrap when it is too narrow
function Builder.Row(): Frame
	return frame({
		Name = "Row",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		list(0, {
			FillDirection = Enum.FillDirection.Horizontal,
			Wraps = true,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			ItemLineAlignment = Enum.ItemLineAlignment.Stretch,
		}),
	})
end

function Builder.Text(): TextLabel
	return label({
		Name = "Text",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = "Muted",
		TextSize = Theme.TextSize.Small,
	}, { padding(Space.Page, Space.Row) })
end

-- A box with a shortcut. Pictures: of gamepad buttons, instead of the text
export type Key = { Button: TextButton, Pictures: Frame }
local function keyBox(width: number): Key
	local key = button(boxed({
		Name = "Key",
		Size = UDim2.fromOffset(width, Size.CloseButton),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}), { corner(), border() })
	local pictures = frame({
		Name = "Pictures",
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Visible = false,
		Parent = key,
	}, { wrapping(Enum.HorizontalAlignment.Center) })
	return { Button = key, Pictures = pictures }
end

-- Switch: what flips it. That is the whole row, unless there is a Key next to it
export type Toggle = { Row: GuiObject, Switch: TextButton, Track: Frame, Knob: Frame, Key: Key? }

function Builder.Toggle(name: string, withKey: boolean): Toggle
	local knob = frame({
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(Size.Knob, Size.Knob),
		BackgroundTransparency = 0,
	}, { corner() })
	local track = frame({
		Name = "Track",
		Size = UDim2.fromOffset(Size.Switch.X, Size.Switch.Y),
		BackgroundTransparency = 0,
	}, { corner(), border(), knob })
	local inside = padding(Space.Page, Space.Row)
	local parts: { Instance } = { inside, sideBySide(), caption(name, Size.Switch.X + Space.Small), track }
	if not withKey then
		local row = button(rowProps(name), parts)
		return { Row = row, Switch = row, Track = track, Knob = knob }
	end
	inside.PaddingRight = UDim.new(0, Space.Small)
	local switch = button({
		Name = "Switch",
		Size = UDim2.new(1, -(Size.SideKey + Space.Row), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, parts)
	local key = keyBox(Size.SideKey)
	local row = frame(rowProps(name), {
		list(0, { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center }),
		switch,
		key.Button,
	})
	return { Row = row, Switch = switch, Track = track, Knob = knob, Key = key }
end

local function valueBox(name: string?, width: number?): TextBox
	return build(build(Instance.new("TextBox"), textProps()), boxed({
		Name = name or "Value",
		Size = UDim2.fromOffset(width or Size.ValueBox.X, Size.ValueBox.Y),
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
	}), { corner(), border() })
end

local function optionButton(option: string): TextButton
	return button(
		boxed({ Name = option, Text = option, TextTruncate = Enum.TextTruncate.AtEnd }),
		{ corner(), border(), padding(0, Space.Page) }
	)
end

local function chipRow(texts: { string }): (Frame, { TextButton })
	local buttons: { TextButton } = {}
	local children: { Instance } = {
		list(Space.Tiny, { FillDirection = Enum.FillDirection.Horizontal, Wraps = true }),
	}
	for _, text in texts do
		local chip = optionButton(text)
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
		Visible = #texts > 0,
	}, children)
	return chips, buttons
end

export type Bar = { Hit: TextButton, Fill: Frame, Thumb: Frame }

local function thumbOf(name: string): Frame
	return frame({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(Size.SliderThumb.X, Size.SliderThumb.Y),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Text",
		ZIndex = 2,
	}, { corner() })
end

local function bar(): Bar
	local fill = frame({ Name = "Fill", BackgroundTransparency = 0, BackgroundColor3 = "Accent" })
	local thumb = thumbOf("Thumb")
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
			BackgroundColor3 = "Track",
		}, { fill }),
		thumb,
	})
	return { Hit = hit, Fill = fill, Thumb = thumb }
end

local function lineOf(children: { Instance }): Frame
	table.insert(children, 1, sideBySide())
	return frame({ Name = "Top", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y }, children)
end

export type Slider = { Row: Frame, Value: TextBox, Bar: Bar, Presets: { TextButton } }

function Builder.Slider(name: string, presets: { string }): Slider
	local value, slider = valueBox(), bar()
	local top = lineOf({ caption(name, Size.ValueBox.X + Space.Small), value })
	local chips, buttons = chipRow(presets)
	return { Row = column(name, { top, slider.Hit, chips }), Value = value, Bar = slider, Presets = buttons }
end

-- Two of each: the low end, then the high one
export type Range = { Row: Frame, Bar: Bar, Values: { TextBox }, Thumbs: { Frame } }

function Builder.Range(name: string): Range
	local from, to, slider = valueBox("From", Size.RangeBox), valueBox("To", Size.RangeBox), bar()
	local high = thumbOf("HighThumb")
	high.Parent = slider.Hit
	local top = lineOf({ caption(name, 2 * (Size.RangeBox + Space.Small)), from, to })
	return { Row = column(name, { top, slider.Hit }), Bar = slider, Values = { from, to }, Thumbs = { slider.Thumb, high } }
end

local function colorPicker(): Frame
	return frame({
		Name = "Picker",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, { list(Space.Tiny) })
end

-- The bars of a picker: hue, saturation and brightness
function Builder.PickerBars(picker: Frame): { Bar }
	local bars: { Bar } = {}
	for index, part in { "Hue", "Saturation", "Brightness" } do
		local text = label({
			Name = "Part",
			Size = UDim2.new(1, 0, 0, Theme.TextSize.Small),
			TextSize = Theme.TextSize.Small,
			TextColor3 = "Muted",
			Text = part,
			LayoutOrder = index * 2,
		})
		local slider = bar()
		slider.Hit.Name = part
		slider.Hit.LayoutOrder = index * 2 + 1
		text.Parent, slider.Hit.Parent = picker, picker
		table.insert(bars, slider)
	end
	return bars
end

local function swatchButton(): TextButton
	return button({
		Name = "Swatch",
		Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton),
		BackgroundTransparency = 0,
	}, { corner(), border() })
end

export type Color = { Row: Frame, Value: TextBox, Swatch: TextButton, Picker: Frame }

function Builder.Color(name: string): Color
	local value = valueBox()
	local swatch = swatchButton()
	local picker = colorPicker()
	local top = lineOf({ caption(name, Size.ValueBox.X + Size.CloseButton + Space.Small * 2), value, swatch })
	return { Row = column(name, { top, picker }), Value = value, Swatch = swatch, Picker = picker }
end

-- Click a swatch and its color opens below, with Remove; + adds one
export type Palette = {
	Row: Frame,
	Swatches: Frame,
	Add: TextButton,
	Picker: Frame,
	Value: TextBox,
	Remove: TextButton,
}

-- Delete shows while the mouse is on it
function Builder.Swatch(): (TextButton, TextButton)
	local swatch = swatchButton()
	local delete = button({
		Name = "Delete",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Background",
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "×",
		Selectable = false,
		Visible = false,
		ZIndex = 2,
	}, { corner() })
	delete.Parent = swatch
	return swatch, delete
end

function Builder.Palette(name: string): Palette
	local add = optionButton("+")
	add.Size = UDim2.fromOffset(Size.CloseButton, Size.CloseButton)
	add.LayoutOrder = 1000 -- after the swatches
	local swatches = frame({
		Name = "Swatches",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { list(Space.Tiny, { FillDirection = Enum.FillDirection.Horizontal, Wraps = true }) })
	add.Parent = swatches
	local picker = colorPicker()
	local value, remove = valueBox(), optionButton("Remove")
	remove.Size = UDim2.fromOffset(Size.ValueBox.X, Size.ValueBox.Y)
	local edit = lineOf({ value, remove })
	edit.Parent = picker
	return {
		Row = column(name, { caption(name), swatches, picker }),
		Swatches = swatches,
		Add = add,
		Picker = picker,
		Value = value,
		Remove = remove,
	}
end

function Builder.Keybind(name: string): (Frame, Key)
	local key = keyBox(Size.NamedTab)
	return column(name, { lineOf({ caption(name, Size.NamedTab + Space.Small), key.Button }) }), key
end

local function speakerButton(size: number): TextButton
	return button(boxed({ Name = "Preview", Text = "🔊", Size = UDim2.fromOffset(size, size) }), { corner(), border() })
end

-- For a list of sounds. Slider: its row is the dropdown's
export type Dropdown = { Row: Frame, Button: TextButton, Menu: Frame, Slider: Slider?, Speaker: TextButton?, Label: TextLabel? }

function Builder.Dropdown(name: string, withSlider: boolean): Dropdown
	local menu = frame({
		Name = "Menu",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, { list(Space.Tiny) })
	local current = optionButton("Current")
	if not withSlider then
		return { Row = column(name, { caption(name), current, menu }), Button = current, Menu = menu }
	end
	local speaker, value, slider = speakerButton(Size.ValueBox.Y), valueBox(nil, Size.SideValue), bar()
	slider.Hit.Size = UDim2.fromOffset(Size.SideSlider, Size.SliderHit)
	-- One line, or most names would take three
	local text = label({
		Name = "Label",
		Size = UDim2.new(1, -(Size.ValueBox.Y + Size.SideSlider + Size.SideValue + 3 * Space.Small), 0, Size.ValueBox.Y),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local top = lineOf({ text, speaker, slider.Hit, value })
	local row = column(name, { top, current, menu })
	return {
		Row = row,
		Button = current,
		Menu = menu,
		Slider = { Row = row, Value = value, Bar = slider, Presets = {} },
		Speaker = speaker,
		Label = text,
	}
end

Builder.Option = optionButton

-- Goes on the right end of an option
function Builder.Speaker(on: TextButton): TextButton
	local inset = on:FindFirstChildOfClass("UIPadding") :: UIPadding
	inset.PaddingRight = UDim.new(0, Size.Control) -- keeps the text off it
	local speaker = speakerButton(Size.Control - 2 * Space.Tiny)
	speaker.AnchorPoint = Vector2.new(0, 0.5)
	speaker.Position = UDim2.new(1, Space.Tiny, 0.5, 0)
	speaker.Parent = on
	return speaker
end

export type Chips = { Row: Frame, Options: { TextButton } }

function Builder.Chips(name: string, options: { string }): Chips
	local chips, buttons = chipRow(options)
	return { Row = column(name, { caption(name), chips }), Options = buttons }
end

export type Textbox = { Row: Frame, Box: TextBox }

-- rows: more than one makes it that tall; it grows with longer text
function Builder.Textbox(name: string, placeholder: string?, rows: number): Textbox
	local box = textBox({ Name = "Box", PlaceholderText = placeholder or "" })
	if rows > 1 then
		box.MultiLine = true
		box.TextWrapped = true
		box.TextYAlignment = Enum.TextYAlignment.Top
		box.Size = UDim2.new(1, 0, 0, rows * Size.TextLine + Space.Small * 2)
		box.AutomaticSize = Enum.AutomaticSize.Y
		local inset = box:FindFirstChildOfClass("UIPadding") :: UIPadding
		inset.PaddingTop, inset.PaddingBottom = UDim.new(0, Space.Small), UDim.new(0, Space.Small)
	end
	return { Row = column(name, { caption(name), box }), Box = box }
end

local function dark(name: string, children: { Instance }): ScrollingFrame
	local lines = scroller(name, children)
	lines.Size = UDim2.new(1, 0, 0, Size.Log)
	lines.BackgroundTransparency = 0
	lines.BackgroundColor3 = Theme.Log.Background
	return lines
end

-- A dark box like the log, for any text. The controller sets its height.
export type Box = { Row: Frame, List: ScrollingFrame, Text: TextLabel }

function Builder.Box(name: string): Box
	local text = Builder.LogLine("")
	text.RichText = false
	text.Name = "Content"
	local lines = dark("Lines", { padding(Space.Small, Space.Page), text })
	return { Row = column(name, { caption(name), lines }), List = lines, Text = text }
end

export type Log = { Row: Frame, Filter: TextBox, Copy: TextButton, Clear: TextButton, List: ScrollingFrame }

function Builder.Log(version: string): Log
	local filter = textBox({ Name = "Filter", PlaceholderText = "Filter logs…" })
	local copy, clear = optionButton("Copy"), optionButton("Clear")
	for _, action in { copy, clear } do
		action.Size = UDim2.fromOffset(0, Size.Control)
		action.AutomaticSize = Enum.AutomaticSize.X
		action.TextTruncate = Enum.TextTruncate.None
	end
	local lines = dark("Lines", { padding(Space.Small, Space.Page), list(0) })
	local about = label({
		Name = "Version",
		Size = UDim2.new(1, 0, 0, Size.TextLine),
		TextSize = Theme.TextSize.Small,
		TextColor3 = "Muted",
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = version,
	})
	return {
		Row = column("Logs", { about, filter, lineOf({ copy, clear }), lines }),
		Filter = filter,
		Copy = copy,
		Clear = clear,
		List = lines,
	}
end

function Builder.LogLine(richText: string): TextLabel
	return label({
		Name = "Line",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Theme.FontMono,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Log.Text,
		TextWrapped = true,
		RichText = true,
		Text = richText,
	})
end

-- One script in the Script hub
export type HubCard = { Card: Frame, Picture: ImageLabel, Title: TextLabel, Game: TextLabel, Facts: TextLabel, Run: TextButton, Save: TextButton, Copy: TextButton }

function Builder.Hub(count: number): { Row: Frame, Cards: { HubCard } }
	local cards: { HubCard }, rows = {}, {} :: { Instance }
	for index = 1, count do
		local function text(name: string, at: number, props: { [string]: any }): TextLabel
			return build(label({
				Name = name,
				Position = UDim2.fromOffset(Size.HubPicture.X + Space.Page, at),
				Size = UDim2.new(1, -Size.HubPicture.X - Space.Page, 0, 18),
				TextSize = Theme.TextSize.Small,
				TextColor3 = "Muted",
				TextTruncate = Enum.TextTruncate.AtEnd,
			}), props)
		end
		local title = text("Title", 0, { Font = Theme.FontBold, TextSize = Theme.TextSize.Body, TextColor3 = "Text" })
		local about, facts = text("Game", 19, {}), text("Facts", 37, {})
		local picture = build(Instance.new("ImageLabel"), {
			Name = "Picture",
			Size = UDim2.fromOffset(Size.HubPicture.X, Size.HubPicture.Y),
			BackgroundColor3 = "Track",
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Crop,
		}, { corner() })
		local buttons = { optionButton("Run"), optionButton("Save"), optionButton("Copy") }
		for place, one in buttons do
			one.Size, one.LayoutOrder = UDim2.new(1 / 3, -Space.Small * 2 / 3, 1, 0), place
			one.TextXAlignment = Enum.TextXAlignment.Center
		end
		local row = frame({
			Name = "Buttons",
			Position = UDim2.fromOffset(0, Size.HubPicture.Y + Space.Small),
			Size = UDim2.new(1, 0, 0, Size.Control),
		}, { sideBySide(), buttons[1], buttons[2], buttons[3] })
		local card = frame({
			Name = "Script",
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, Size.HubPicture.Y + Size.Control + Space.Small + Space.Page * 2),
			BackgroundTransparency = 0,
			BackgroundColor3 = "Input",
		}, { corner(), border(), padding(Space.Page, Space.Page), picture, title, about, facts, row })
		table.insert(rows, card)
		table.insert(cards, { Card = card, Picture = picture, Title = title, Game = about, Facts = facts, Run = buttons[1], Save = buttons[2], Copy = buttons[3] })
	end
	return { Row = column("Scripts", rows), Cards = cards }
end

export type Toast = { Button: TextButton, Bar: Frame }

function Builder.Toast(message: string, level: Color3): Toast
	local bar = frame({
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, Size.TabMark),
		BackgroundTransparency = 0,
		BackgroundColor3 = level,
	})
	local toast = button({
		Name = "Toast",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = "Card",
	}, {
		corner(1.5),
		border(),
		label({
			Name = "Message",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			Text = message,
		}, { padding(Space.Page, Space.Row) }),
		frame({
			Name = "Level",
			Size = UDim2.new(0, Size.TabMark + 1, 1, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = level,
		}),
		bar,
	})
	return { Button = toast, Bar = bar }
end

export type Overlay = {
	Frame: Frame,
	Stroke: UIStroke,
	Limit: UISizeConstraint,
	Title: TextLabel,
	Text: TextLabel,
	Controls: Frame, -- lie over the text, so that showing them moves nothing
	Pin: TextButton,
	Close: TextButton,
	Resize: TextButton,
}

function Builder.Overlay(name: string): Overlay
	local pin, close = windowButton("Pin", "📌"), windowButton("Hide", "×")
	local controls = frame({
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(Size.CloseButton * 2, Size.CloseButton),
		Visible = false,
		ZIndex = 2,
	}, { list(0, { FillDirection = Enum.FillDirection.Horizontal }), pin, close })
	local resize = cornerGrip("Resize")
	resize.Visible = false
	local title = label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, Theme.TextSize.Small + Space.Tiny),
		Font = Theme.FontBold,
		TextSize = Theme.TextSize.Small,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
	})
	local text = label({
		Name = "Text",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = Theme.TextSize.Small,
		TextWrapped = true,
	})
	local stroke = border()
	local limit = Instance.new("UISizeConstraint")
	local overlay = frame({
		Name = name,
		Size = UDim2.fromOffset(Size.Overlay, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = "Background",
		ZIndex = 2,
	}, {
		corner(),
		stroke,
		limit,
		frame({
			Name = "Body",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, { padding(Space.Small, Space.Page), list(Space.Tiny), title, text }),
		controls,
		resize,
	})
	return {
		Frame = overlay,
		Stroke = stroke,
		Limit = limit,
		Title = title,
		Text = text,
		Controls = controls,
		Pin = pin,
		Close = close,
		Resize = resize,
	}
end

export type Arrange = { Ring: Frame, Bar: Frame, Scale: UIScale, Title: TextLabel, Hints: Frame }

-- For moving overlays with a gamepad: a ring around the picked one, and what each button does
function Builder.Arrange(): Arrange
	local stroke = border()
	stroke.Thickness = Size.Ring
	stroke:SetAttribute("Color", "Accent")
	local title = label({
		Name = "Title",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
	})
	local hints = frame({
		Name = "Hints",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, { wrapping(Enum.HorizontalAlignment.Center) })
	local scale = Instance.new("UIScale")
	return {
		Ring = frame({ Name = "ArrangeRing", ZIndex = 4 }, { corner(), stroke }),
		Bar = frame({
			Name = "ArrangeBar",
			Size = UDim2.new(1, -Size.ToastMargin * 2, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Card",
			ZIndex = 6,
		}, {
			scale,
			corner(2),
			border(),
			padding(Space.Small, Space.Row),
			list(Space.Tiny),
			title,
			hints,
			build(Instance.new("UISizeConstraint"), { MaxSize = Vector2.new(Size.ArrangeBar, math.huge) }),
		}),
		Scale = scale,
		Title = title,
		Hints = hints,
	}
end

-- A question over the whole screen
export type Dialog = { Root: TextButton, Scale: UIScale, Cancel: TextButton, Ok: TextButton }

function Builder.Dialog(question: string): Dialog
	local cancel, ok = optionButton("Cancel"), optionButton("OK")
	for _, answer in { cancel, ok } do
		answer.Size = UDim2.fromOffset(Size.ValueBox.X, Size.Control)
		answer.TextXAlignment = Enum.TextXAlignment.Center
	end
	local actions = lineOf({ cancel, ok })
	local layout = actions:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local scale = Instance.new("UIScale")
	local root = button({
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(2, 2), -- a window in VR can be larger than the root
		BackgroundTransparency = Theme.DimTransparency,
		BackgroundColor3 = "Dim",
		Selectable = false,
		ZIndex = 10,
	}, {
		button({ -- a button for the same reason as the drawer: a click on it is not a click outside it
			Name = "Box",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(Size.Dialog, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0,
			BackgroundColor3 = "Card",
			Selectable = false,
		}, {
			scale,
			corner(2),
			border(),
			padding(Space.Row, Space.Row),
			list(Space.Row),
			label({
				Name = "Question",
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				Text = question,
			}),
			actions,
		}),
	})
	return { Root = root, Scale = scale, Cancel = cancel, Ok = ok }
end

export type Button = { Row: Frame, Button: TextButton, Mark: TextLabel, Spinner: Frame, Spin: UIGradient, Track: Frame, Fill: Frame }

function Builder.Button(name: string): Button
	local mark = label({
		Name = "Mark",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	-- a ring that fades out along its length, turned by the controller
	local spin = build(Instance.new("UIGradient"), { Transparency = NumberSequence.new(0, 1) })
	local ring = build(Instance.new("UIStroke"), { Color = "Text", Thickness = 2 }, { spin })
	local spinner = frame({
		Name = "Spinner",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(Size.Corner, Size.Corner),
		Visible = false,
	}, { build(Instance.new("UICorner"), { CornerRadius = UDim.new(0.5, 0) }), ring })
	local fill = frame({ Name = "Fill", BackgroundTransparency = 0, BackgroundColor3 = "Accent" })
	local track = frame({
		Name = "Track",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -Space.Tiny),
		Size = UDim2.new(1, 0, 0, Size.TabMark),
		BackgroundTransparency = 0,
		BackgroundColor3 = "Track",
		Visible = false,
	}, { fill })
	local action = button(
		boxed({ Name = "Action", Font = Theme.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, Text = name }),
		{ corner(), border(), padding(0, Space.Page), mark, spinner, track }
	)
	return { Row = column(name, { action }), Button = action, Mark = mark, Spinner = spinner, Spin = spin, Track = track, Fill = fill }
end

return Builder
