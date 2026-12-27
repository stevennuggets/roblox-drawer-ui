--!strict
-- Roblox's main menu as it was on the Xbox One in 2019: home, games, friends and the avatar editor, in a window.
-- Drawn for a screen of 1920 x 1080 and scaled to the window. It has its own colors, whatever the theme.
-- The pictures of that app aren't part of this library. With a copy of them in Config.ConsoleFolder, it uses those.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Avatar = require("./Avatar")
local Config = require("./Config")
local Games = require("./Games")
local Images = require("./Images")
local Scenery = require("./Scenery")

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
	tween: (object: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween, -- at once for those who want no motion
	still: () -> boolean, -- they do
	shown: () -> boolean, -- the user sees it
	moving: () -> boolean, -- with the world behind it, if that is there
	setMoving: (on: boolean) -> (),
	music: () -> number, -- how loud, in percent
	setMusic: (percent: number) -> (),
	sounds: () -> number,
	setSounds: (percent: number) -> (),
}
export type Console = {
	Content: Frame, -- goes into a window
	Fit: (width: number) -> (), -- of that window
	Go: (tab: string) -> (),
	Step: (by: number) -> (), -- to another tab
	Back: () -> boolean, -- one page. false: it is on the first one
	Focused: (object: GuiObject?) -> (), -- by the gamepad
	Sound: (effect: string) -> boolean, -- one of EFFECTS. false: its file isn't there
	Turn: (by: number) -> boolean, -- the avatar, in radians. false: there is none here
	Destroy: () -> (),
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

-- The app's sounds, by what the panel calls them
local EFFECTS: { [string]: string } = {
	Click = "ButtonPress", Hover = "MoveSelection", Error = "Error", Message = "PopUp", Success = "PurchaseSuccess",
	Page = "ScreenChange", Settings = "SideMenuSlideIn",
}

local LEFT, TOP = 100, 246 -- where the pages start, below the tabs
local GAP = 20
local PER_ROW = 24 -- games in a row of the list. More would be slow to draw
local SMALL, BIG = 281, 576 -- tiles on the home page

local FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BOUNCE = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local ZOOM = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut) -- as in the old avatar editor
local LARGER = 1.04 -- what has the focus
-- after: seconds, for one after another
local function gliding(after: number?): TweenInfo
	return TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, after or 0)
end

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
-- Makes it larger around its middle while it has the focus, see pressable
local function growing(object: TextButton)
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	object.Position += UDim2.fromOffset(object.Size.X.Offset / 2, object.Size.Y.Offset / 2)
	make("UIScale", { Name = "Grow" }, object)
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
	local world: Scenery.World? = nil
	local worldHidden = false -- the room of the avatar editor is in front of it
	local function paintWorld()
		if context.moving() and not world and Scenery.Has("City") then
			local new = Scenery.World(context.shown, context.still)
			new.Frame.ZIndex, new.Frame.Parent = 0, canvas
			world = new
		end
		if world then
			world.Frame.Visible = context.moving() and not worldHidden
		end
	end
	-- The old music, while the user sees the menu
	local tune = Scenery.File("music.ogg")
	local listening: RBXScriptConnection? = nil
	local function startMusic(id: string)
		local sound = make("Sound", { Name = "Music", SoundId = id, Looped = true }, content) :: Sound
		local playing = false
		listening = RunService.Heartbeat:Connect(function()
			local percent = context.music()
			sound.Volume = percent / 100
			local wanted = percent > 0 and context.shown()
			if wanted ~= playing then
				playing = wanted
				if wanted then
					sound:Resume()
				else
					sound:Pause()
				end
			end
		end)
	end
	local effects: { [string]: Sound } = {}
	local waiting: Sound? = nil
	local playedAt = -math.huge
	-- One press can mean several things: only the last one is heard, as in Sounds.luau
	local function play(name: string): boolean
		local effect = effects[name]
		if not effect then
			return false
		elseif name == "Hover" and (waiting or os.clock() - playedAt < 0.1) then
			return true -- a new page came under the mouse
		end
		if not waiting then
			task.defer(function()
				local last = waiting :: Sound
				waiting, playedAt = nil, os.clock()
				last.Volume = context.sounds() / 100
				last:Play()
			end)
		end
		waiting = effect
		return true
	end
	local background = art("background")
	if background then
		image(canvas, background, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Background", ZIndex = -1 })
	end

	-- Comes in from beside its place
	local function glide(object: GuiObject, to: UDim2, x: number, y: number, after: number?)
		object.Position = to + UDim2.fromOffset(x, y)
		context.tween(object, gliding(after), { Position = to })
	end
	local function fadeIn(picture: ImageLabel, after: number?)
		picture.ImageTransparency = 1
		context.tween(picture, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, after or 0), { ImageTransparency = 0 })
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
		local grow = object:FindFirstChild("Grow") :: UIScale?
		local size = 1
		local function paint(on: boolean)
			light.Visible = on
			if grow then
				size = if on then LARGER else 1
				object.ZIndex = if on then 2 else 1
				context.tween(grow, FAST, { Scale = size })
			end
			if hot then
				hot(on)
			end
		end
		lights[object] = paint
		object.Destroying:Connect(function()
			lights[object] = nil
		end)
		context.onHover(object, function(on)
			if on then
				play("Hover")
			end
			paint(on)
		end)
		context.press(object, function()
			if grow then -- it gives way, and jumps back
				grow.Scale = 0.94
				context.tween(grow, BOUNCE, { Scale = size })
			end
			run()
		end, adjust)
	end

	-- A bar with a knob, its name and value above it. get: nil if there is none yet. Returns what draws it again
	local function slider(parent: Instance, name: string, x: number, y: number, wide: number, low: number, high: number, step: number, get: () -> number?, set: (value: number) -> (), say: (value: number) -> string): () -> ()
		text(parent, name, 30, x, y, wide - 200, 40)
		local amount = text(parent, "", 30, x + wide - 200, y, 200, 40, { Name = "Amount", TextXAlignment = Enum.TextXAlignment.Right })
		local bar = button(parent, name, x, y + 48, wide, 48)
		bar.BackgroundTransparency = 1
		local track = frame(bar, 0, 18, wide, 12, { BackgroundTransparency = 0, BackgroundColor3 = WHITE })
		round(track, 6)
		local fill = frame(track, 0, 0, 0, 12, { BackgroundTransparency = 0, BackgroundColor3 = BLUE })
		round(fill, 6)
		local knob = frame(bar, 0, 0, 48, 48, { BackgroundTransparency = 0, BackgroundColor3 = BLUE, AnchorPoint = Vector2.new(0.5, 0) })
		round(knob, 24)
		local function paint()
			local value = get()
			if value then
				local part = math.clamp((value - low) / (high - low), 0, 1)
				amount.Text = say(value)
				fill.Size, knob.Position = UDim2.new(part, 0, 1, 0), UDim2.fromScale(part, 0)
			end
		end
		local function change(value: number)
			if get() then
				local near = math.floor(value / step + 0.5) * step
				set(math.clamp(math.floor(near * 100 + 0.5) / 100, low, high)) -- 0.7, not 0.7000000000000001
				paint()
			end
		end
		paint()
		pressable(bar, 24, function() end, nil, function(by)
			change((get() or low) + by * step)
		end)
		bar.InputBegan:Connect(function(input)
			if context.isPress(input) then
				local function follow(position: Vector3)
					change(low + (high - low) * math.clamp((position.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X), 0, 1))
				end
				follow(context.at(input))
				context.startDrag(input, follow)
			end
		end)
		return paint
	end

	-- Shows something that has to be waited for, or why it isn't there
	local function fetch(parent: GuiObject, read: () -> any, show: (result: any) -> ())
		local size = parent.Size
		local note = text(parent, "Loading…", 34, 0, 0, 0, 0, {
			Name = "Note", Size = UDim2.new(1, 0, 0, math.min(size.Y.Offset, 500)), TextColor3 = GREY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
		})
		local wheel = art("spinner")
		if wheel then
			note.Text = ""
			local round_ = image(note, wheel, 0, 0, 100, 100, { Name = "Wheel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
			context.tween(round_, TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = 360 })
		end
		task.spawn(function()
			local ok, result = pcall(read)
			if note.Parent == nil then
				return -- the user went on meanwhile
			end
			clear(note)
			if ok then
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
		play("Page")
		table.remove(screens)
		if top.left then
			top.left()
		end
		top.frame:Destroy()
		local below = screens[#screens].frame
		below.Visible = true
		glide(below, UDim2.new(), -160, 0)
		context.focus(below)
		return true
	end
	local function open(name: string, stays: boolean?): Screen -- stays: it moves its parts itself
		play("Page")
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
		text(way, name, 32, 60, 0, 360, 56)
		pressable(way, 8, function()
			back()
		end)
		if not stays then
			glide(new.frame, UDim2.new(), 240, 0)
		end
		return new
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
	local function tile(parent: Instance, one: Games.Game, x: number, y: number, size: number, after: number, hot: ((on: boolean) -> ())?): ImageLabel
		local card = button(parent, one.name, x, y, size, size)
		text(card, one.name, 28, 16, 16, size - 32, size - 32, { TextWrapped = true, TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Center })
		local picture = image(card, Games.Icon(one.universe), 0, 0, size, size, { Name = "Picture", ScaleType = Enum.ScaleType.Crop })
		fadeIn(picture, after)
		growing(card)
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
			tile(parent, one, x, y, size, math.min(index, PER_ROW) * 0.03)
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
						context.tween(picture, ZOOM, { ImageTransparency = 1 })
						task.wait(ZOOM.Time)
						picture.Image = found.pictures[index]
						context.tween(picture, ZOOM, { ImageTransparency = 0 })
					end
				end)
			end
			local x = LEFT
			local function action(label: string, color: Color3, run: () -> ())
				local new = button(details, label, x, 850, if #label > 8 then 420 else 280, 84)
				new.Text, new.BackgroundColor3, new.TextSize, new.Font = label, color, 36, Enum.Font.SourceSansSemibold
				new.TextTruncate = Enum.TextTruncate.AtEnd
				round(new, 8)
				x += new.Size.X.Offset + GAP
				growing(new)
				pressable(new, 8, run)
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
			-- icon: that of the old app. Returns what shows if it is on
			local function small(label: string, icon: string, run: () -> (), hot: ((on: boolean) -> ())?): (on: boolean) -> ()
				local new = button(details, label, x, 850, 84, 84)
				round(new, 8)
				x += 84 + GAP
				local off = art(icon)
				local picture = if off then image(new, off, 10, 10, 64, 64) else nil
				if not picture then
					new.Text, new.TextSize = label, 24
				end
				growing(new)
				pressable(new, 8, run, hot)
				return function(on)
					new.BackgroundColor3 = if on then BLUE else CARD
					if picture then
						picture.Image = (if on then art(`{icon}-on`) else nil) or off or ""
					end
				end
			end
			local favorite, asking = false, false
			local paintFavorite: (on: boolean) -> ()
			paintFavorite = small("Favorite", "favorite", function()
				if asking then
					return
				end
				asking = true
				local ok, done = pcall(Avatar.SetFavorite, found.game.place, not favorite)
				asking = false
				if not ok then
					context.toast(`Couldn't change your favorites: {done}`, "Error")
				elseif done then
					favorite = not favorite
					context.toast(if favorite then "Added to your favorites." else "Removed from your favorites.", "Success")
					if details.Parent then
						paintFavorite(favorite)
					end
				end
			end)
			task.spawn(function()
				local ok, on = pcall(Avatar.Favorite, found.game.place)
				if ok and details.Parent then
					favorite = on
					paintFavorite(on)
				end
			end)
			local function rate()
				if universe ~= game.GameId then
					context.toast("Roblox only lets you rate the game you are in. Join this one, then press it there.")
					return
				end
				local ok, done = pcall(Games.Rate)
				if not ok then
					context.toast(`Couldn't rate it: {done}`, "Error")
				elseif done then
					context.toast("Roblox has your rating.", "Success")
				end
			end
			for _, thumb in { "Like", "Dislike" } do
				local light: (on: boolean) -> ()
				light = small(thumb, string.lower(thumb), rate, function(on)
					light(on)
				end)
			end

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
		fadeIn(image(row, Games.Face(friend.id), 0, 0, high, high, { BackgroundTransparency = 0, BackgroundColor3 = CARD }))
		local dot = frame(row, high + GAP, high / 2 + 12, 16, 16, { BackgroundTransparency = 0, BackgroundColor3 = if friend.place then GREEN elseif friend.online then BLUE else GREY })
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
		growing(own)
		local shine = art("glow")
		if shine then
			image(own, shine, 73, 0, 310, 310)
		end
		image(own, `rbxthumb://type=Avatar&id={me.UserId}&w=420&h=420`, 73, 0, 310, 310)
		pressable(own, 0, function()
			openAvatar()
		end)
		text(page, "Friend Activity", 28, LEFT, 370, 456, 34)
		local friends = scroller(page, LEFT - 12, 400, 480, 402, false)
		friends.Name = "Activity"
		fetch(friends, Games.Friends, function(list)
			local count = math.min(20, #list) -- the others are on their own page
			for index = 1, count do
				friendRow(friends, list[index], 12, 12 + (index - 1) * 112, 448, 98)
			end
			friends.CanvasSize = UDim2.fromOffset(0, 12 + count * 112)
			if #list == 0 then
				text(friends, "You have no friends on Roblox yet.", 26, 12, 12, 448, 60, { TextColor3 = GREY })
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
					local picture = tile(group, one, 0, 40, BIG, 0, hot)
					task.spawn(function() -- a sharper one than the icon
						local ok, found = pcall(Games.Details, one.universe)
						if ok and found.pictures[1] and picture.Parent then
							picture.Image = found.pictures[1]
						end
					end)
				else
					local column = (index - 2) // 2
					tile(group, one, BIG + gap + column * (SMALL + gap), 40 + (index - 2) % 2 * (SMALL + gap), SMALL, index * 0.05, hot)
					wide = BIG + (column + 1) * (SMALL + gap)
				end
			end
			group.Size = UDim2.fromOffset(wide, 680)
			glide(group, group.Position, 200, 0)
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
					tile(row, one, x, 12, size, math.min(at, 8) * 0.04 + math.min(index, 4) * 0.06)
					text(row, one.name, 26, x, size + 18, size, 28)
					text(row, numbersOf(one), 20, x, size + 46, size, 24, { TextColor3 = GREY })
				end
				glide(row, row.Position, 300, 0, math.min(index, 4) * 0.06)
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
			local count = 0
			local function add() -- some have a thousand
				for index = count + 1, math.min(count + 60, #found) do
					friendRow(list, found[index], LEFT + (index - 1) % 3 * 580, 12 + (index - 1) // 3 * 140, 560, 120)
					count = index
				end
				list.CanvasSize = UDim2.fromOffset(0, 12 + math.ceil(count / 3) * 140)
			end
			add()
			list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
				if count < #found and list.CanvasPosition.Y + list.AbsoluteWindowSize.Y * 2 > list.AbsoluteCanvasSize.Y then
					add()
				end
			end)
			if #found == 0 then
				text(list, "You have no friends on Roblox yet.", 34, 0, 0, Console.Size.X, 400, { TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Center })
			end
			context.focus(list)
		end)
	end

	-- --- the avatar editor ---
	function openAvatar()
		local screen = open("Avatar", true)
		local page = screen.frame
		local description: HumanoidDescription? = nil
		local rig = Enum.HumanoidRigType.R15
		local changed = false

		-- the avatar in its old room. Without that, on a carpet
		local view = make("ViewportFrame", {
			Name = "View", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0,
			Ambient = Color3.fromRGB(170, 160, 150), LightColor = Color3.fromRGB(255, 240, 215), LightDirection = Vector3.new(0.4, -1, 0.7),
		}, page)
		local stage = make("WorldModel", {}, view)
		local camera = make("Camera", { FieldOfView = 70 }, view)
		view.CurrentCamera = camera
		local model: Model? = nil
		local rest = CFrame.new() -- of the avatar, before it is turned
		local angle, whole = math.rad(-12), false
		local looksAt: string? = nil
		local function turned()
			if model then
				model:PivotTo(CFrame.Angles(0, angle, 0) * rest)
			end
		end
		local function aim(info: TweenInfo)
			local from, to = Vector3.new(0, 4, -7.4), Vector3.new(0, 2.75, 0)
			if whole then
				from = Vector3.new(0, 4, -6)
			elseif looksAt == "Head" then
				from, to = Vector3.new(0, 5, -4.4), Vector3.new(0, 4.3, 0)
			elseif looksAt == "Legs" then
				from, to = Vector3.new(0, 2.6, -4.6), Vector3.new(0, 1.5, 0)
			end
			context.tween(camera, info, { CFrame = CFrame.lookAt(from, to) })
		end
		aim(TweenInfo.new(0))
		task.spawn(function()
			local room = Scenery.Load("room")
			if page.Parent == nil then
				if room then
					room:Destroy()
				end
			elseif room then
				room.Parent = stage
				view.BackgroundTransparency, view.BackgroundColor3 = 0, Color3.fromRGB(150, 195, 225) -- outside of its windows
				worldHidden = true
				paintWorld()
			else
				for index, disc in { { wide = 6.4, color = Color3.fromRGB(122, 62, 45) }, { wide = 5, color = Color3.fromRGB(214, 200, 170) } } do
					local part = make("Part", { Name = "Carpet", Anchored = true, Shape = Enum.PartType.Cylinder, Color = disc.color, Material = Enum.Material.Fabric }, stage)
					part.Size = Vector3.new(0.1, disc.wide, disc.wide)
					part.CFrame = CFrame.new(0, -0.15 + index * 0.05, 0) * CFrame.Angles(0, 0, math.rad(90))
				end
			end
		end)
		screen.turn = function(by: number)
			angle += by
			turned()
		end
		local handle = button(page, "Turn", 460, 100, 870, 800)
		handle.BackgroundTransparency, handle.ZIndex, handle.Selectable = 1, 0, false
		handle.InputBegan:Connect(function(input)
			if context.isPress(input) then
				local last = context.at(input).X
				context.startDrag(input, function(position)
					angle += (position.X - last) / math.max(1, handle.AbsoluteSize.X) * math.pi
					last = position.X
					turned()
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
				new.Parent = stage
				local box, size = new:GetBoundingBox()
				rest = CFrame.new(-box.X, size.Y / 2 - box.Y, -box.Z) * new:GetPivot() -- its feet on the carpet
				turned()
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

		local shade = art("overlay")
		local shadow = if shade then image(page, shade, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Shade", ZIndex = 0 }) else nil
		local low_ = art("overlay-bottom")
		if low_ then
			image(page, low_, 0, Console.Size.Y - 200, Console.Size.X, 200, { ZIndex = 0 })
		end

		-- what is over it: all of it hides for the full view
		local tools = frame(page, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Tools" }) -- on the right
		local list = frame(page, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Categories" }) -- on the left
		local AWAY = { [tools] = 620, [list] = -560 }
		for side, away in AWAY do
			glide(side, UDim2.new(), away, 0)
		end
		local menu = scroller(list, LEFT - 16, 255, 396, 720, false)
		menu.Name, menu.ScrollBarThickness = "Menu", 0
		local cards = scroller(tools, 1314, 255, 560, 700, false)
		cards.Name = "Cards"
		if not shadow then
			frame(tools, 1314, 180, 560, 790, { BackgroundTransparency = 0.45, BackgroundColor3 = NAVY, ZIndex = 0 })
		end
		local caption = text(tools, "", 28, 1330, 190, 510, 48, { Name = "Caption" })
		local saveButton: TextButton
		local marks: { () -> () } = {}
		local shown = 0 -- counts what the cards show, for those that are still on their way
		local function change()
			changed = true
			if not saveButton.Visible then
				saveButton.Visible = true
				glide(saveButton, UDim2.fromOffset(1560, 36), 0, -120)
			end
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
			worldHidden = false
			paintWorld()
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
			growing(new)
			local type_ = if item.kind == "Outfit" then "Outfit" else "Asset"
			local picture = image(new, `rbxthumb://type={type_}&id={item.id}&w=150&h=150`, 0, 0, 150, 150, { Name = "Picture" })
			round(picture, 16)
			fadeIn(picture, (index - 1) % 12 * 0.03)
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
			looksAt = what.look
			aim(ZOOM)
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
					table.insert(marks, slider(cards, one.name, 16, y, 494, low, high, 0.01, function()
						return if description then (description :: any)[one.property] else nil
					end, function(value)
						if description then
							Avatar.Scale(description, one.property, value)
							change()
						end
					end, function(value)
						return string.format("%d%%", value * 100 + 0.5)
					end))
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
		local function setWhole(on: boolean)
			whole = on
			aim(ZOOM)
			if shadow then
				context.tween(shadow, ZOOM, { ImageTransparency = if on then 1 else 0 })
			end
			for side, away in AWAY do
				side.Visible = true
				context.tween(side, ZOOM, { Position = UDim2.fromOffset(if on then away else 0, 0) }).Completed:Connect(function()
					side.Visible = not whole -- else a gamepad finds what is in it
				end)
			end
		end
		screen.back = function()
			if whole then
				setWhole(false)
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
			setWhole(not whole)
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

	-- --- the settings ---
	local function openSettings()
		local screen = open("Settings")
		play("Settings")
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Settings" })
		local y = 170
		if Scenery.Has("City") then
			local switch = button(page, "Moving background", LEFT, y, 900, 90)
			switch.BackgroundTransparency = 0.6
			round(switch, 8)
			text(switch, "Moving background", 30, 24, 0, 600, 90)
			local state = text(switch, "", 30, 676, 0, 200, 90, { Name = "State", TextXAlignment = Enum.TextXAlignment.Right })
			local function say()
				state.Text = if context.moving() then "On" else "Off"
			end
			say()
			pressable(switch, 8, function()
				context.setMoving(not context.moving())
				say()
				paintWorld()
			end)
			y += 130
		end
		if tune then
			slider(page, "Music", LEFT, y, 900, 0, 100, 5, context.music, context.setMusic, function(percent)
				return if percent > 0 then `{percent}%` else "Off"
			end)
			y += 130
		end
		if effects.Click then
			slider(page, "Sounds", LEFT, y, 900, 0, 100, 5, context.sounds, context.setSounds, function(percent)
				return if percent > 0 then `{percent}%` else "Off"
			end)
		end
		context.focus(page)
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
		local before, now = table.find(Console.Tabs, currentTab) or 0, table.find(Console.Tabs, tab) or 0
		play("Page")
		currentTab = tab
		paintTabs()
		clear(body)
		PAGES[tab](body)
		glide(body, UDim2.fromOffset(0, TOP), if now < before then -240 else 240, 0)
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
	local line = frame(hub, LEFT, 216, 0, 4, { Name = "Line", BackgroundTransparency = 0, BackgroundColor3 = BLUE })
	local x = LEFT
	for _, name in Console.Tabs do
		local wide = math.floor(#name * 23 + 10)
		local tab = button(hub, name, x, 156, wide, 64)
		tab.Text, tab.Font, tab.TextSize, tab.BackgroundTransparency = name, Enum.Font.SourceSansLight, 54, 1
		local hot = false
		local function paint()
			if name == currentTab then
				context.tween(line, gliding(), { Position = UDim2.fromOffset(tab.Position.X.Offset, 216), Size = UDim2.fromOffset(wide, 4) })
			end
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
	if tune or Scenery.Has("City") or Scenery.File("ButtonPress.mp3") then -- nothing to set without
		local way = button(hub, "Settings", 1160, 156, 180, 60)
		way.Text, way.BackgroundTransparency = "Settings", 0.4
		round(way, 30)
		pressable(way, 30, openSettings)
	end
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
	local begun = false

	return {
		Content = content,
		Fit = function(width)
			scale.Scale = width / Console.Size.X
			content.Size = UDim2.fromOffset(width, width * Console.Size.Y / Console.Size.X)
		end,
		Go = function(tab)
			if not begun then -- not before: the world is large
				begun = true
				paintWorld()
				for name, file in EFFECTS do
					local id = Scenery.File(`{file}.mp3`)
					if id then
						effects[name] = make("Sound", { Name = file, SoundId = id }, content)
					end
				end
				if tune then
					startMusic(tune)
				end
			end
			go(tab)
		end,
		Step = function(by)
			if #screens > 1 then
				return -- those have no tabs
			end
			local at = table.find(Console.Tabs, currentTab) or 1
			go(Console.Tabs[(at - 1 + by) % #Console.Tabs + 1])
		end,
		Back = back,
		Sound = play,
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
		Destroy = function()
			if world then
				world.Destroy()
			end
			if listening then
				listening:Disconnect()
			end
		end,
	}
end

return Console
