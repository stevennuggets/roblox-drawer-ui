--!strict
-- Roblox's main menu as it was on the Xbox One in 2019: home, games, friends and the avatar editor, in a window.
-- Drawn for a screen of 1920 x 1080 and scaled to the window. It has its own colors, whatever the theme.
-- The pictures of that app aren't part of this library. With a copy of them in Config.ConsoleFolder, it uses those.
local Players = game:GetService("Players")

local Avatar = require("./Avatar")
local Config = require("./Config")
local Games = require("./Games")
local Images = require("./Images")

local Console = {}

Console.Size = Vector2.new(1920, 1080)
Console.Tabs = { "Home", "Avatar", "Games", "Friends" }

export type Context = {
	press: (button: TextButton, run: () -> (), adjust: ((by: number) -> ())?) -> (), -- with the mouse, the laser or a gamepad
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	isPress: (input: InputObject) -> boolean,
	startDrag: (input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?) -> (),
	at: (input: InputObject) -> Vector3,
	focus: (within: Instance) -> (), -- the gamepad goes on in there
	toast: (message: string, level: string?, seconds: number?) -> (),
	visited: { Games.Game }, -- the last one first
}
export type Console = {
	Content: Frame, -- goes into a window
	Fit: (width: number) -> (), -- of that window
	Go: (tab: string) -> (),
	Step: (by: number) -> (), -- to another tab
	Back: () -> boolean, -- one page. false: it is on the first one
	Focused: (object: GuiObject?) -> (), -- by the gamepad
	Turn: (by: number) -> boolean, -- the avatar, in radians. false: there is none here
}

type Screen = {
	frame: Frame,
	back: (() -> boolean)?, -- it went back inside of it
	left: (() -> ())?, -- it is closed for good
	turn: ((by: number) -> ())?,
}

local WHITE = Color3.new(1, 1, 1)
local NAVY = Color3.fromRGB(8, 28, 43)
local BLUE = Color3.fromRGB(0, 162, 255)
local FAINT = Color3.fromRGB(0, 116, 189) -- the tabs that aren't picked
local CARD = Color3.fromRGB(44, 96, 127)
local GREEN = Color3.fromRGB(2, 183, 87)
local GREY = Color3.fromRGB(184, 196, 204)
local DARK = Color3.fromRGB(25, 25, 25)

local LEFT, TOP = 100, 246 -- where the pages start, below the tabs
local GAP = 20
local PER_ROW = 24 -- games in a row of the list. More would be slow to draw
local SMALL, BIG = 281, 576 -- tiles on the home page

local pictures: { [string]: string } = {}
-- One of the app's own pictures, or nil
local function art(name: string): string?
	if Images.Folder and not pictures[name] then
		local path = `{Config.ConsoleFolder}/{name}.png`
		local ok, asset = pcall(function()
			return if isfile(path) then getcustomasset(path) else ""
		end)
		pictures[name] = if ok then asset else ""
	end
	local found = pictures[name]
	return if found and found ~= "" then found else nil
end

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(class :: any)
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	for name, value in props do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end
local function frame(parent: Instance?, x: number, y: number, wide: number, high: number, props: { [string]: any }?): Frame
	local new = make("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1 })
	for name, value in props or {} do
		new[name] = value
	end
	new.Parent = parent
	return new
end
local function round(object: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, object)
end
local function text(parent: Instance?, words: string, size: number, x: number, y: number, wide: number, high: number, props: { [string]: any }?): TextLabel
	local label = make("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1,
		Font = Enum.Font.SourceSans, Text = words, TextSize = size, TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	for name, value in props or {} do
		label[name] = value
	end
	label.Parent = parent
	return label
end
local function image(parent: Instance?, content: string, x: number, y: number, wide: number, high: number, props: { [string]: any }?): ImageLabel
	local label = make("ImageLabel", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1, Image = content })
	for name, value in props or {} do
		label[name] = value
	end
	label.Parent = parent
	return label
end
local function button(parent: Instance?, name: string, x: number, y: number, wide: number, high: number): TextButton
	return make("TextButton", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundColor3 = CARD,
		AutoButtonColor = false, Text = "", Font = Enum.Font.SourceSans, TextSize = 30, TextColor3 = WHITE,
	}, parent)
end
-- As large as what is put in it: its CanvasSize is set by hand, as Roblox's own way to is off with a UIScale
local function scroller(parent: Instance?, x: number, y: number, wide: number, high: number, across: boolean): ScrollingFrame
	return make("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = if across then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
		ScrollBarThickness = if across then 0 else 8, ScrollBarImageColor3 = WHITE, ScrollBarImageTransparency = 0.6, Selectable = false,
	}, parent)
end
local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		child:Destroy()
	end
end

function Console.New(context: Context): Console
	local content = frame(nil, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Console", ClipsDescendants = true, BackgroundTransparency = 0, BackgroundColor3 = NAVY })
	local canvas = frame(content, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Canvas" })
	local scale = make("UIScale", {}, canvas)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 130, 150)) }, content)
	local background = art("background")
	if background then
		image(canvas, background, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Background" })
	end

	local screens: { Screen } = {}
	local lights: { [GuiObject]: (on: boolean) -> () } = {}
	local lit: GuiObject? = nil
	local currentTab = ""
	local body: Frame -- the page below the tabs
	local paintTabs: () -> ()
	local openGame: (universe: number, name: string, friend: Games.Friend?) -> () -- friend: to join there
	local openAvatar: () -> ()

	-- What can be pressed gets a white frame with a blue glow under the mouse, the laser or the gamepad
	local function pressable(object: TextButton, radius: number, run: () -> (), hot: ((on: boolean) -> ())?, adjust: ((by: number) -> ())?)
		local glow = art("selector")
		local around = if glow then 11 else 4
		local light: GuiObject = if glow
			then image(object, glow, -around, -around, 0, 0, { ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(46, 46, 48, 48) })
			else frame(object, -around, -around, 0, 0)
		light.Name, light.Visible, light.ZIndex = "Light", false, 5
		light.Size = UDim2.new(1, around * 2, 1, around * 2)
		if not glow then
			round(light, radius + around)
			make("UIStroke", { Color = WHITE, Thickness = 4 }, light)
		end
		local function paint(on: boolean)
			light.Visible = on
			if hot then
				hot(on)
			end
		end
		lights[object] = paint
		object.Destroying:Connect(function()
			lights[object] = nil
		end)
		context.onHover(object, paint)
		context.press(object, run, adjust)
	end

	-- Shows something that has to be waited for, or why it isn't there
	local function fetch(parent: GuiObject, read: () -> any, show: (result: any) -> ())
		local size = parent.Size
		local note = text(parent, "Loading…", 34, 0, 0, 0, 0, {
			Name = "Note", Size = UDim2.new(1, 0, 0, math.min(size.Y.Offset, 500)), TextColor3 = GREY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
		})
		task.spawn(function()
			local ok, result = pcall(read)
			if note.Parent == nil then
				return -- the user went on meanwhile
			elseif ok then
				note:Destroy()
				show(result)
			else
				note.Text = tostring(result)
			end
		end)
	end

	-- --- pages on top of each other ---
	local function back(): boolean
		local top = screens[#screens]
		if top and top.back and top.back() then
			return true
		elseif #screens < 2 then
			return false
		end
		table.remove(screens)
		if top.left then
			top.left()
		end
		top.frame:Destroy()
		screens[#screens].frame.Visible = true
		context.focus(screens[#screens].frame)
		return true
	end
	local function open(name: string): (Screen, TextLabel)
		local below = screens[#screens]
		if below then
			below.frame.Visible = false
		end
		local new: Screen = { frame = frame(canvas, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Screen" }), back = nil, left = nil, turn = nil }
		table.insert(screens, new)
		local way = button(new.frame, "Back", LEFT, 36, 420, 56)
		way.BackgroundTransparency = 1
		local arrow = art("back")
		if arrow then
			image(way, arrow, 0, 4, 48, 48)
		else
			local ring = text(way, "◀", 22, 0, 4, 48, 48, { TextXAlignment = Enum.TextXAlignment.Center })
			round(ring, 24)
			make("UIStroke", { Color = WHITE, Thickness = 3 }, ring)
		end
		local title = text(way, name, 32, 60, 0, 360, 56)
		pressable(way, 8, function()
			back()
		end)
		return new, title
	end

	-- --- games ---
	local function numbersOf(one: Games.Game): string
		local parts = {}
		if one.liked then
			table.insert(parts, `{one.liked}% liked`)
		end
		if one.playing then
			table.insert(parts, `{Games.Short(one.playing)} playing`)
		end
		return table.concat(parts, "  ·  ")
	end
	local function tile(parent: Instance, one: Games.Game, x: number, y: number, size: number, hot: ((on: boolean) -> ())?): ImageLabel
		local card = button(parent, one.name, x, y, size, size)
		text(card, one.name, 28, 16, 16, size - 32, size - 32, { TextWrapped = true, TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Center })
		local picture = image(card, Games.Icon(one.universe), 0, 0, size, size, { Name = "Picture", ScaleType = Enum.ScaleType.Crop })
		pressable(card, 0, function()
			openGame(one.universe, one.name, nil)
		end, hot)
		return picture
	end
	-- Rows of tiles with their names below, that scroll down
	local function grid(parent: ScrollingFrame, games: { Games.Game })
		local size, columns = 270, 6
		for index, one in games do
			local x, y = LEFT + (index - 1) % columns * (size + GAP), 12 + (index - 1) // columns * (size + 90)
			tile(parent, one, x, y, size)
			text(parent, one.name, 26, x, y + size + 8, size, 28)
			text(parent, numbersOf(one), 20, x, y + size + 36, size, 24, { TextColor3 = GREY })
		end
		parent.CanvasSize = UDim2.fromOffset(0, 12 + math.ceil(#games / columns) * (size + 90) + GAP)
		if #games == 0 then
			text(parent, "No games found.", 34, 0, 0, Console.Size.X, 400, { TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Center })
		end
	end

	local function search(words: string)
		local screen = open(`Searching For: {words}`)
		local list = scroller(screen.frame, 0, 130, Console.Size.X, Console.Size.Y - 130, false)
		fetch(list, function()
			return Games.Search(words)
		end, function(found)
			grid(list, found)
			context.focus(list)
		end)
	end

	local function join(place: number, server: string?)
		context.toast("Joining…")
		Games.Join(place, server, function(why)
			-- Many games don't let anything send players to someone else's game
			local link = `https://www.roblox.com/games/{place}`
			local copied = setclipboard ~= nil and pcall(setclipboard, link)
			context.toast(`Roblox didn't allow it: {why}\n{if copied then "The link to the game is copied, open it in a browser." else link}`, "Error", 0)
		end)
	end

	function openGame(universe: number, name: string, friend: Games.Friend?)
		local screen = open("Back")
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Game" })
		text(page, name, 64, LEFT, 136, 1720, 80, { Font = Enum.Font.SourceSansLight })
		local details = frame(page, 0, 0, Console.Size.X, Console.Size.Y)
		fetch(details, function()
			return Games.Details(universe)
		end, function(found: Games.Details)
			local wide, high = 1005, 565
			local picture = image(details, found.pictures[1] or Games.Icon(universe), LEFT, 240, wide, high, {
				Name = "Picture", BackgroundTransparency = 0, BackgroundColor3 = CARD, ScaleType = Enum.ScaleType.Crop,
			})
			if #found.pictures > 1 then
				task.spawn(function() -- one after another
					local index = 1
					while task.wait(5) and picture.Parent do
						index = index % #found.pictures + 1
						picture.Image = found.pictures[index]
					end
				end)
			end
			local x = LEFT
			local function action(label: string, color: Color3, run: () -> ())
				local new = button(details, label, x, 850, if #label > 8 then 420 else 280, 84)
				new.Text, new.BackgroundColor3, new.TextSize, new.Font = label, color, 36, Enum.Font.SourceSansSemibold
				new.TextTruncate = Enum.TextTruncate.AtEnd
				round(new, 8)
				pressable(new, 8, run)
				x += new.Size.X.Offset + GAP
				return new
			end
			local to = friend
			if to and to.place then
				action(`Join {to.name}`, GREEN, function()
					join(to.place :: number, to.server)
				end)
			end
			action("Play", if to then CARD else GREEN, function()
				join(found.game.place)
			end)

			local left, across = LEFT + wide + 50, Console.Size.X - LEFT * 2 - wide - 50
			local liked = found.game.liked
			text(details, if liked then `{liked}% liked` else "Not rated yet", 34, left, 236, across, 40)
			local bar = frame(details, left, 284, across, 12, { Name = "Rating", BackgroundTransparency = 0, BackgroundColor3 = CARD })
			frame(bar, 0, 0, 0, 0, { Name = "Liked", Size = UDim2.fromScale((liked or 0) / 100, 1), BackgroundTransparency = 0, BackgroundColor3 = GREEN })
			for index, line in {
				{ "By", found.by },
				{ "Playing", Games.Short(found.game.playing or 0) },
				{ "Visits", Games.Short(found.visits) },
				{ "Favorites", Games.Short(found.favorites) },
				{ "Players on a server", tostring(found.most) },
			} do
				text(details, line[1], 26, left, 276 + index * 36, 240, 32, { TextColor3 = GREY })
				text(details, line[2], 26, left + 240, 276 + index * 36, across - 240, 32)
			end
			local about = scroller(details, left, 510, across, 424, false)
			local words = text(about, found.about, 26, 0, 0, across - 20, 0, {
				Name = "About", TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y,
			})
			local function fit()
				about.CanvasSize = UDim2.fromOffset(0, words.AbsoluteSize.Y / math.max(scale.Scale, 0.01))
			end
			words:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			fit()
			context.focus(details)
		end)
	end

	-- --- the pages of the tabs ---
	local function friendRow(parent: Instance, friend: Games.Friend, x: number, y: number, wide: number, high: number)
		local row = button(parent, friend.name, x, y, wide, high)
		row.BackgroundTransparency = 0.6
		image(row, Games.Face(friend.id), 0, 0, high, high, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
		local dot = frame(row, high + GAP, high / 2 + 12, 16, 16, { BackgroundTransparency = 0, BackgroundColor3 = if friend.place then GREEN else BLUE })
		round(dot, 8)
		text(row, friend.name, 30, high + GAP, high / 2 - 34, wide - high - GAP * 2, 34)
		text(row, friend.status, 24, high + GAP + 26, high / 2 + 4, wide - high - GAP * 2 - 26, 30, { TextColor3 = GREY })
		pressable(row, 0, function()
			local place = friend.place
			if not place then
				context.toast(`{friend.name} isn't in a game that you can join`)
				return
			end
			local ok, universe = pcall(Games.UniverseOf, place)
			if ok then
				openGame(universe, friend.status, friend)
			else
				context.toast(tostring(universe), "Error")
			end
		end)
	end

	local function home(page: Frame)
		local me = Players.LocalPlayer :: Player
		text(page, me.DisplayName, 28, LEFT, 0, 456, 34)
		local own = button(page, "My avatar", LEFT, 40, 456, 310)
		local shine = art("glow")
		if shine then
			image(own, shine, 73, 0, 310, 310)
		end
		image(own, `rbxthumb://type=Avatar&id={me.UserId}&w=420&h=420`, 73, 0, 310, 310)
		pressable(own, 0, function()
			openAvatar()
		end)
		text(page, "Friend Activity", 28, LEFT, 370, 456, 34)
		local friends = frame(page, LEFT, 412, 456, 390, { Name = "Activity" })
		fetch(friends, Games.Friends, function(list)
			for index = 1, math.min(3, #list) do
				friendRow(friends, list[index], 0, (index - 1) * 125, 456, 105)
			end
			if #list == 0 then
				text(friends, "None of your friends are online.", 26, 0, 0, 456, 60, { TextColor3 = GREY })
			end
		end)

		local list = scroller(page, 573, 0, Console.Size.X - 573, 680, true)
		list.Name = "Rows"
		local name = text(page, "", 40, 585, 684, 1200, 48, { Name = "Name", Font = Enum.Font.SourceSansLight })
		local numbers = text(page, "", 26, 585, 732, 1200, 32, { Name = "Numbers", TextColor3 = GREY })
		local x = 12
		local function row(title: string, games: { Games.Game })
			if #games == 0 then
				return
			end
			local group = frame(list, x, 0, BIG, 680, { Name = title })
			text(group, title, 28, 0, 0, BIG, 34)
			local gap = BIG - SMALL * 2
			local wide = BIG
			for index = 1, math.min(9, #games) do
				local one = games[index]
				local function hot(on: boolean)
					if on then
						name.Text, numbers.Text = one.name, numbersOf(one)
					end
				end
				if index == 1 then
					local picture = tile(group, one, 0, 40, BIG, hot)
					task.spawn(function() -- a sharper one than the icon
						local ok, found = pcall(Games.Details, one.universe)
						if ok and found.pictures[1] and picture.Parent then
							picture.Image = found.pictures[1]
						end
					end)
				else
					local column = (index - 2) // 2
					tile(group, one, BIG + gap + column * (SMALL + gap), 40 + (index - 2) % 2 * (SMALL + gap), SMALL, hot)
					wide = BIG + (column + 1) * (SMALL + gap)
				end
			end
			group.Size = UDim2.fromOffset(wide, 680)
			x += wide + 50
			list.CanvasSize = UDim2.fromOffset(x, 0)
		end
		row("Recently Played", context.visited)
		fetch(page, function()
			local ok, favorites = pcall(Games.Favorites)
			return { favorites = if ok then favorites else {}, rows = Games.Rows() }
		end, function(found)
			row("Favorites", found.favorites)
			for _, sort in found.rows do
				row(sort.name, sort.games)
			end
		end)
	end

	local function games(page: Frame)
		local list = scroller(page, 0, 0, Console.Size.X, Console.Size.Y - TOP, false)
		list.Name = "Rows"
		fetch(list, Games.Rows, function(rows: { Games.Row })
			local size, high = 300, 440
			for index, sort in rows do
				local y = (index - 1) * high
				text(list, sort.name, 28, LEFT, y, 800, 34)
				local row = scroller(list, LEFT - 12, y + 34, Console.Size.X - LEFT + 12, high - 44, true)
				row.Name = sort.name
				for at = 1, math.min(PER_ROW, #sort.games) do
					local one = sort.games[at]
					local x = 12 + (at - 1) * (size + GAP)
					tile(row, one, x, 12, size)
					text(row, one.name, 26, x, size + 18, size, 28)
					text(row, numbersOf(one), 20, x, size + 46, size, 24, { TextColor3 = GREY })
				end
				row.CanvasSize = UDim2.fromOffset(math.min(PER_ROW, #sort.games) * (size + GAP) + LEFT, 0)
			end
			list.CanvasSize = UDim2.fromOffset(0, #rows * high + GAP)
			context.focus(list)
		end)
	end

	local function friendsPage(page: Frame)
		local list = scroller(page, 0, 0, Console.Size.X, Console.Size.Y - TOP, false)
		list.Name = "List"
		fetch(list, Games.Friends, function(found: { Games.Friend })
			for index, friend in found do
				friendRow(list, friend, LEFT + (index - 1) % 3 * 580, 12 + (index - 1) // 3 * 140, 560, 120)
			end
			list.CanvasSize = UDim2.fromOffset(0, 12 + math.ceil(#found / 3) * 140)
			if #found == 0 then
				text(list, "None of your friends are online.", 34, 0, 0, Console.Size.X, 400, { TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Center })
			end
			context.focus(list)
		end)
	end

	-- --- the avatar editor ---
	function openAvatar()
		local screen = open("Avatar")
		local page = screen.frame
		local description: HumanoidDescription? = nil
		local rig = Enum.HumanoidRigType.R15
		local changed = false

		-- the avatar on its carpet
		local view = make("ViewportFrame", {
			Name = "View", Position = UDim2.fromOffset(460, 0), Size = UDim2.fromOffset(870, 1080), BackgroundTransparency = 1, ZIndex = 0,
			Ambient = Color3.fromRGB(170, 160, 150), LightColor = Color3.fromRGB(255, 240, 215), LightDirection = Vector3.new(0.4, -1, 0.7),
		}, page)
		local shine = art("glow")
		if shine then
			image(page, shine, 495, 140, 800, 800, { ZIndex = -1 })
		end
		local world = make("WorldModel", {}, view)
		local camera = make("Camera", { FieldOfView = 40 }, view)
		view.CurrentCamera = camera
		for index, disc in { { wide = 6.4, color = Color3.fromRGB(122, 62, 45) }, { wide = 5, color = Color3.fromRGB(214, 200, 170) } } do
			local part = make("Part", { Name = "Carpet", Anchored = true, Shape = Enum.PartType.Cylinder, Color = disc.color, Material = Enum.Material.Fabric }, world)
			part.Size = Vector3.new(0.1, disc.wide, disc.wide)
			part.CFrame = CFrame.new(0, -0.15 + index * 0.05, 0) * CFrame.Angles(0, 0, math.rad(90))
		end
		local model: Model? = nil
		local angle, whole = math.rad(-12), false
		local function aim()
			local far = if whole then 9.5 else 11.5
			camera.CFrame = CFrame.new(0, 2.7, 0) * CFrame.Angles(0, math.pi + angle, 0) * CFrame.new(0, 0.6, far) * CFrame.Angles(math.rad(-3), 0, 0)
		end
		aim()
		screen.turn = function(by: number)
			angle -= by
			aim()
		end
		local handle = button(page, "Turn", 460, 100, 870, 800)
		handle.BackgroundTransparency, handle.ZIndex, handle.Selectable = 1, 0, false
		handle.InputBegan:Connect(function(input)
			if context.isPress(input) then
				local last = context.at(input).X
				context.startDrag(input, function(position)
					angle -= (position.X - last) / math.max(1, handle.AbsoluteSize.X) * math.pi
					last = position.X
					aim()
				end)
			end
		end)

		local drawn = 0
		local function draw()
			local now = description
			if not now then
				return
			end
			drawn += 1
			local this = drawn
			local copy, kind = now:Clone(), rig
			task.spawn(function()
				local ok, new = pcall(Avatar.Model, copy, kind)
				copy:Destroy()
				if not ok or this ~= drawn or page.Parent == nil then
					if ok then
						new:Destroy()
					elseif this == drawn then
						context.toast(`Couldn't draw your avatar: {new}`, "Error")
					end
					return
				end
				if model then
					model:Destroy()
				end
				model = new
				new.Parent = world
				local box, size = new:GetBoundingBox()
				new:PivotTo(CFrame.new(-box.X, size.Y / 2 - box.Y, -box.Z) * new:GetPivot()) -- its feet on the carpet
				local body_ = new:FindFirstChildOfClass("Humanoid")
				local root = new:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					root.Anchored = true
				end
				pcall(function() -- it stands still without
					local idle = Instance.new("Animation")
					idle.AnimationId = if kind == Enum.HumanoidRigType.R6 then "rbxassetid://180435571" else "rbxassetid://507766666"
					local animator = (body_ :: Humanoid):FindFirstChildOfClass("Animator") or make("Animator", {}, body_)
					animator:LoadAnimation(idle):Play()
				end)
			end)
		end

		-- what is over it: all of it hides for the full view
		local tools = frame(page, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Tools" })
		local menu = scroller(tools, LEFT - 16, 255, 396, 720, false)
		menu.Name, menu.ScrollBarThickness = "Menu", 0
		local cards = scroller(tools, 1314, 255, 560, 700, false)
		cards.Name = "Cards"
		local caption = text(tools, "", 28, 1330, 190, 510, 48, { Name = "Caption" })
		local saveButton: TextButton
		local marks: { () -> () } = {}
		local shown = 0 -- counts what the cards show, for those that are still on their way
		local function change()
			changed = true
			saveButton.Visible = true
			for _, mark in marks do
				mark()
			end
			draw()
		end
		local function save()
			local now = description
			if not now then
				return
			end
			local copy = now:Clone()
			local ok, done = pcall(Avatar.Save, copy, rig)
			copy:Destroy()
			if not ok then
				context.toast(`Couldn't save your avatar: {done}`, "Error")
			elseif done then
				changed = false
				saveButton.Visible = false
				context.toast("Saved. Most games show it when you respawn or join again.", "Success")
			end
		end
		screen.left = function()
			drawn += 1 -- what is still on its way isn't needed
			if changed then
				task.spawn(save) -- Roblox asks first, and the user can go on meanwhile
			end
			if description then
				description:Destroy()
			end
		end

		local function card(item: Avatar.Item, index: number, worn: () -> boolean, run: () -> ())
			local new = button(cards, item.name, 16 + (index - 1) % 3 * 170, 16 + (index - 1) // 3 * 170, 150, 150)
			round(new, 16)
			local type_ = if item.kind == "Outfit" then "Outfit" else "Asset"
			round(image(new, `rbxthumb://type={type_}&id={item.id}&w=150&h=150`, 0, 0, 150, 150, { Name = "Picture" }), 16)
			local edge = art("wearing")
			local mark: GuiObject = if edge then image(new, edge, 0, 0, 150, 150) else frame(new, 3, 3, 144, 144)
			mark.Name, mark.ZIndex = "Wearing", 3
			if not edge then
				round(mark, 13)
				make("UIStroke", { Color = GREEN, Thickness = 5 }, mark)
			end
			local function paint()
				mark.Visible = worn()
			end
			table.insert(marks, paint)
			paint()
			pressable(new, 16, run, function(on)
				if on then
					caption.Text = item.name
				end
			end)
		end
		local function show(what: Avatar.Page)
			shown += 1
			local this = shown
			clear(cards)
			table.clear(marks)
			cards.CanvasPosition, cards.CanvasSize = Vector2.zero, UDim2.new()
			caption.Text = what.name
			if what.special == "Skin" then
				fetch(cards, Avatar.Rules, function(rules)
					local colors = rules.BasicBodyColorsPalette or rules.BodyColorsPalette
					for index, raw in colors do
						local ok, color = pcall(Color3.fromHex, raw.HexColor)
						if not ok then
							continue
						end
						local dot = button(cards, raw.Name, 16 + (index - 1) % 5 * 102, 16 + (index - 1) // 5 * 102, 74, 74)
						dot.BackgroundColor3 = color
						round(dot, 37)
						pressable(dot, 37, function()
							if description then
								Avatar.Skin(description, color)
								change()
							end
						end, function(on)
							if on then
								caption.Text = raw.Name
							end
						end)
					end
					cards.CanvasSize = UDim2.fromOffset(0, 32 + math.ceil(#colors / 5) * 102)
				end)
				return
			elseif what.special == "Scale" then
				local ok, rules = pcall(Avatar.Rules)
				if this ~= shown or cards.Parent == nil then
					return
				end
				for index, one in Avatar.Scales do
					local limit = if ok and rules.Scales then rules.Scales[one.key] else nil
					local low, high = if limit then limit.Min else one.min, if limit then limit.Max else one.max
					local y = 16 + (index - 1) * 130
					text(cards, one.name, 30, 16, y, 300, 40)
					local amount = text(cards, "", 30, 316, y, 194, 40, { TextXAlignment = Enum.TextXAlignment.Right })
					local bar = button(cards, one.name, 16, y + 48, 494, 48)
					bar.BackgroundTransparency = 1
					local track = frame(bar, 0, 18, 494, 12, { BackgroundTransparency = 0, BackgroundColor3 = WHITE })
					round(track, 6)
					local fill = frame(track, 0, 0, 0, 12, { BackgroundTransparency = 0, BackgroundColor3 = BLUE })
					round(fill, 6)
					local knob = frame(bar, 0, 0, 48, 48, { BackgroundTransparency = 0, BackgroundColor3 = BLUE, AnchorPoint = Vector2.new(0.5, 0) })
					round(knob, 24)
					local function paint()
						local value = (description :: any)[one.property]
						local part = math.clamp((value - low) / (high - low), 0, 1)
						amount.Text = string.format("%d%%", value * 100 + 0.5)
						fill.Size, knob.Position = UDim2.new(part, 0, 1, 0), UDim2.fromScale(part, 0)
					end
					local function set(value: number)
						if description then
							Avatar.Scale(description, one.property, math.clamp(math.floor(value * 100 + 0.5) / 100, low, high))
							change()
						end
					end
					table.insert(marks, paint)
					if description then
						paint()
					end
					pressable(bar, 24, function() end, nil, function(by)
						set((description :: any)[one.property] + by * 0.01)
					end)
					bar.InputBegan:Connect(function(input)
						if context.isPress(input) then
							local function go(position: Vector3)
								set(low + (high - low) * math.clamp((position.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X), 0, 1))
							end
							go(context.at(input))
							context.startDrag(input, go)
						end
					end)
				end
				cards.CanvasSize = UDim2.fromOffset(0, 16 + #Avatar.Scales * 130)
				return
			end

			local count = 0
			local more: (() -> Avatar.List)? = nil
			local reading = false
			local outfits = what.special == "Outfits"
			local function add(list: Avatar.List)
				for _, item in list.items do
					count += 1
					card(item, count, function()
						return not outfits and description ~= nil and Avatar.Wears(description, item)
					end, function()
						if not description then
							return
						elseif outfits then
							local ok, new = pcall(Avatar.Outfit, item.id)
							if not ok then
								context.toast(`Couldn't load that outfit: {new}`, "Error")
								return
							elseif page.Parent == nil then
								return
							end
							description:Destroy()
							description = new
						else
							Avatar.Toggle(description, item)
						end
						change()
					end)
				end
				more = list.more
				cards.CanvasSize = UDim2.fromOffset(0, 32 + math.ceil(count / 3) * 170)
			end
			fetch(cards, function()
				return if outfits then Avatar.Outfits() else Avatar.Inventory(what.kinds :: { string })
			end, function(list)
				add(list)
				if count == 0 and not more then
					text(cards, "You don't have any of these.", 28, 16, 16, 494, 60, { TextColor3 = GREY })
				end
			end)
			-- The next ones, near the end
			local watch: RBXScriptConnection
			watch = cards:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
				local next_ = more
				if this ~= shown then
					watch:Disconnect()
				elseif next_ and not reading and cards.CanvasPosition.Y + cards.AbsoluteWindowSize.Y * 2 > cards.AbsoluteCanvasSize.Y then
					reading = true
					local ok, list = pcall(next_)
					reading = false
					if ok and this == shown and cards.Parent then
						add(list)
					end
				end
			end)
		end

		-- the list on the left
		local inside: Avatar.Category? = nil
		local function entries(list: { { name: string, icon: string?, run: () -> () } }, picked: string)
			clear(menu)
			local paints: { () -> () } = {}
			for index, entry in list do
				local new = button(menu, entry.name, 16, 16 + (index - 1) * 100, 360, 80)
				round(new, 8)
				local icon = entry.icon
				local light, dark = if icon then art(icon) else nil, if icon then art(`{icon}-dark`) else nil
				local picture = if light then image(new, light, 24, 24, 32, 32) else nil
				local label = text(new, entry.name, 30, if picture then 80 else 24, 0, 270, 80)
				local function paint()
					local on = entry.name == picked
					new.BackgroundColor3, new.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.75
					label.TextColor3 = if on then DARK else WHITE
					if picture then
						picture.Image = (if on then dark else light) or ""
					end
				end
				table.insert(paints, paint)
				paint()
				pressable(new, 8, function()
					picked = entry.name
					for _, other in paints do
						other()
					end
					entry.run()
				end)
			end
			menu.CanvasPosition, menu.CanvasSize = Vector2.zero, UDim2.fromOffset(0, 32 + #list * 100)
		end
		local function categories()
			local before = if inside then inside.name else "Recent"
			inside = nil
			local list = {}
			for _, category in Avatar.Categories do
				table.insert(list, {
					name = category.name,
					icon = category.icon,
					run = function()
						if #category.pages > 1 then
							inside = category
							local pages = {}
							for _, one in category.pages do
								table.insert(pages, { name = one.name, run = function()
									show(one)
								end })
							end
							entries(pages, category.pages[1].name)
							context.focus(menu)
						end
						show(category.pages[1])
					end,
				})
			end
			entries(list, before)
		end
		screen.back = function()
			if whole then
				whole, tools.Visible = false, true
				aim()
				return true
			elseif inside then
				categories()
				context.focus(menu)
				return true
			end
			return false
		end

		-- the buttons at the bottom
		local function low(name: string, icon: string, x: number, wide: number, run: () -> ()): (TextButton, TextLabel)
			local new = button(page, name, x, 940, wide, 80)
			new.BackgroundTransparency = 1
			local picture = art(icon)
			if picture then
				image(new, picture, 4, 4, 72, 72)
			end
			local label = text(new, name, 28, if picture then 90 else 0, 0, if picture then wide - 100 else wide, 80, {
				TextXAlignment = if picture then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			})
			pressable(new, 8, run)
			return new, label
		end
		local rigText: TextLabel
		local function paintRig()
			rigText.Text = if rig == Enum.HumanoidRigType.R6 then "Switch to R15" else "Switch to R6"
		end
		local _, label = low("Switch to R6", "button-select", 680, 270, function()
			if description then
				rig = if rig == Enum.HumanoidRigType.R6 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
				paintRig()
				change()
			end
		end)
		rigText = label
		low("Full View", "button-r3", 970, 230, function()
			whole = not whole
			tools.Visible = not whole
			aim()
		end)
		low("Save as outfit", "costume", LEFT, 290, function()
			if not description then
				return
			end
			local ok, done = pcall(Avatar.SaveOutfit, description, rig)
			if not ok then
				context.toast(`Couldn't save the outfit: {done}`, "Error")
			elseif done then
				context.toast("Saved as an outfit.", "Success")
			end
		end)
		saveButton = button(page, "Save", 1560, 36, 260, 72)
		saveButton.Text, saveButton.BackgroundColor3, saveButton.TextSize, saveButton.Visible = "Save avatar", GREEN, 32, false
		round(saveButton, 8)
		pressable(saveButton, 8, save)

		categories()
		context.focus(menu)
		task.spawn(function()
			local ok, problem = pcall(function()
				rig = Avatar.Rig()
				description = Avatar.Load()
			end)
			if page.Parent == nil then
				return
			elseif not ok then
				clear(cards)
				text(cards, `{Games.Failed}\n{problem}`, 28, 16, 16, 494, 200, { TextColor3 = GREY, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				return
			end
			paintRig()
			draw()
			for _, mark in marks do -- the user may have been faster
				mark()
			end
			if shown == 0 then
				show(Avatar.Categories[1].pages[1])
			end
		end)
	end

	-- --- the first page ---
	local PAGES: { [string]: (page: Frame) -> () } = { Home = home, Games = games, Friends = friendsPage }
	local function go(tab: string): ()
		while #screens > 1 do
			screens[#screens].back = nil -- all of it at once
			back()
		end
		if tab == "Avatar" then
			if currentTab == "" then
				go("Home") -- what is below it
			end
			openAvatar()
			return
		end
		currentTab = tab
		paintTabs()
		clear(body)
		PAGES[tab](body)
	end

	local hub = frame(canvas, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Screen" })
	table.insert(screens, { frame = hub, back = nil, left = nil, turn = nil })
	local logo = art("logo")
	if logo then
		image(hub, logo, LEFT, 40, 232, 56)
	else
		text(hub, "ROBLOX", 60, LEFT, 40, 400, 56, { Font = Enum.Font.SourceSansBold })
	end
	local paints: { () -> () } = {}
	local x = LEFT
	for _, name in Console.Tabs do
		local wide = math.floor(#name * 23 + 10)
		local tab = button(hub, name, x, 156, wide, 64)
		tab.Text, tab.Font, tab.TextSize, tab.BackgroundTransparency = name, Enum.Font.SourceSansLight, 54, 1
		local line = frame(tab, 0, 60, wide, 4, { Name = "Line", BackgroundTransparency = 0, BackgroundColor3 = BLUE })
		local hot = false
		local function paint()
			line.Visible = name == currentTab
			tab.TextColor3 = if name == currentTab or hot then WHITE else FAINT
		end
		table.insert(paints, paint)
		pressable(tab, 4, function()
			go(name)
		end, function(on)
			hot = on
			paint()
		end)
		x += wide + 34
	end
	function paintTabs()
		for _, paint in paints do
			paint()
		end
	end
	local me = Players.LocalPlayer :: Player
	local face = image(hub, Games.Face(me.UserId), 1764, 40, 56, 56, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
	round(face, 28)
	text(hub, me.DisplayName, 28, 1344, 40, 400, 56, { TextXAlignment = Enum.TextXAlignment.Right })
	-- the search
	local field = button(hub, "Search", 1360, 156, 460, 60)
	field.BackgroundTransparency = 0.4
	round(field, 30)
	local box = make("TextBox", {
		Name = "Box", Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -56, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.SourceSans, TextSize = 30,
		TextColor3 = WHITE, PlaceholderText = "Search for a game", PlaceholderColor3 = GREY, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
	}, field)
	pressable(field, 30, function()
		box:CaptureFocus()
	end)
	box.FocusLost:Connect(function(enter: boolean)
		local words = string.match(box.Text, "^%s*(.-)%s*$") or ""
		if enter and words ~= "" then
			box.Text = ""
			search(words)
		end
	end)
	body = frame(hub, 0, TOP, Console.Size.X, Console.Size.Y - TOP, { Name = "Page" })

	return {
		Content = content,
		Fit = function(width)
			scale.Scale = width / Console.Size.X
			content.Size = UDim2.fromOffset(width, width * Console.Size.Y / Console.Size.X)
		end,
		Go = go,
		Step = function(by)
			if #screens > 1 then
				return -- those have no tabs
			end
			local at = table.find(Console.Tabs, currentTab) or 1
			go(Console.Tabs[(at - 1 + by) % #Console.Tabs + 1])
		end,
		Back = back,
		Focused = function(object)
			local paint = if lit then lights[lit] else nil
			if paint and lit ~= object then
				paint(false)
			end
			lit = object
			paint = if object then lights[object] else nil
			if paint then
				paint(true)
			end
		end,
		Turn = function(by)
			local turn = screens[#screens].turn
			if turn then
				turn(by)
			end
			return turn ~= nil
		end,
	}
end

return Console
