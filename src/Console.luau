--!strict
-- Roblox's main menu as it was on the Xbox One in 2019: home, games, friends and the avatar editor, in a window.
-- Drawn for a screen of 1920 x 1080 and scaled to the window. It has its own colors, whatever the theme.
-- The pictures of that app aren't part of this library. With a copy of them in Config.ConsoleFolder, it uses those.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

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
	covered: { [Instance]: GuiObject }, -- it doesn't find what is in there while that is visible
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
	Go: (tab: string) -> (), -- "Editor": that of the avatar
	Step: (by: number) -> (), -- to another tab
	Back: () -> boolean, -- one page. false: it is on the first one
	Focused: (object: GuiObject?) -> (), -- by the gamepad
	Hint: (key: string) -> { does: string, run: () -> () }?, -- what that gamepad button does on this page
	Sound: (effect: string) -> boolean, -- one of EFFECTS. false: its file isn't there
	Turn: (by: number) -> boolean, -- the avatar, in radians. false: there is none here
	Destroy: () -> (),
}
type Hint = { does: string, run: () -> () }
type Screen = {
	frame: Frame,
	hints: { [string]: Hint }, -- by gamepad button
	title: string?,
	over: GuiObject?, -- it lies over the page below: what comes in from its side
	back: (() -> boolean)?, -- it went back inside of it
	left: (() -> ())?, -- it is closed for good
	turn: ((by: number) -> ())?,
}

-- As the app had them, all of it at 1920 x 1080
local WHITE = Color3.new(1, 1, 1)
local NAVY = Color3.fromRGB(8, 28, 43)
local PANEL = Color3.fromRGB(26, 57, 76)
local BLUE = Color3.fromRGB(50, 181, 255) -- what has the focus
local FAINT = Color3.fromRGB(0, 116, 189) -- the tabs that aren't picked
local CARD = Color3.fromRGB(39, 69, 82) -- behind pictures of avatars
local OWNED = Color3.fromRGB(45, 96, 128)
local GRAY = Color3.fromRGB(78, 84, 96) -- buttons, and tiles without a picture
local PLAY, PLAY_HOT = Color3.fromRGB(2, 163, 77), Color3.fromRGB(63, 198, 121)
local GREEN, RED = Color3.fromRGB(2, 183, 87), Color3.fromRGB(216, 104, 104)
local LIGHT = Color3.fromRGB(184, 184, 184)
local LINE = Color3.fromRGB(78, 78, 78)
local DARK = Color3.fromRGB(25, 25, 25)
local THIN, BOLD = Enum.Font.SourceSansLight, Enum.Font.SourceSansBold
local CENTER = Enum.TextXAlignment.Center

-- The app's sounds, by what the panel calls them
local EFFECTS: { [string]: string } = {
	Click = "ButtonPress", Hover = "MoveSelection", Error = "Error", Message = "PopUp", Success = "PurchaseSuccess",
	Page = "ScreenChange", Settings = "SideMenuSlideIn", Open = "OverlayOpen",
}

local LEFT, WIDE = 100, 1720 -- what is on every TV
local TOP = 254 -- where the pages start, below the tabs
local PER_ROW = 24 -- games in a row of the list. More would be slow to draw

local function eased(seconds: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): TweenInfo
	return TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
end
local PAGE = eased(0.5)
local POPUP = eased(0.3)
local FOCUS = eased(0.2)
local SIDE = eased(0.25, nil, Enum.EasingDirection.InOut)
local TOOLS = eased(0.2, nil, Enum.EasingDirection.InOut) -- of the avatar editor
local CAMERA = eased(0.5, nil, Enum.EasingDirection.InOut)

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
local function filled(parent: Instance?, x: number, y: number, wide: number, high: number, color: Color3, clear: number?): Frame
	return frame(parent, x, y, wide, high, { BackgroundTransparency = clear or 0, BackgroundColor3 = color })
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
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(wide, high), BackgroundColor3 = GRAY,
		AutoButtonColor = false, Text = "", Font = Enum.Font.SourceSans, TextSize = 36, TextColor3 = WHITE,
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
local function measure(words: string, size: number, font: Enum.Font?, within: number?): Vector2
	return TextService:GetTextSize(words, size, font or Enum.Font.SourceSans, Vector2.new(within or 1e4, 1e4))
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
				last.Volume = context.sounds() / 100 * (if last == effects.Hover then 0.35 else 1)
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

	-- Every page comes in from the right and fades in. In a CanvasGroup only meanwhile: that can blur text
	local function enter(page: Frame, home: Instance)
		if context.still() then
			return
		end
		local veil = make("CanvasGroup", {
			Name = "Veil", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(258, 0), BackgroundTransparency = 1, GroupTransparency = 1,
		}, home)
		page.Parent = veil
		context.tween(veil, PAGE, { GroupTransparency = 0, Position = UDim2.new() }).Completed:Connect(function()
			if page.Parent == veil then
				page.Parent = home
			end
			veil:Destroy()
		end)
	end
	local function fadeIn(picture: ImageLabel)
		picture.ImageTransparency = 1
		context.tween(picture, PAGE, { ImageTransparency = 0 })
	end

	local screens: { Screen } = {}
	local lights: { [GuiObject]: (on: boolean) -> () } = {}
	local lit: GuiObject? = nil
	local currentTab = ""
	local onTabs = false -- a gamepad is on the tabs: they switch the page, and it stays there
	local body: Frame -- the page below the tabs
	local paintTabs: () -> ()
	local onTabsChanged: (() -> ())? = nil -- for the page
	local go: (tab: string) -> ()
	local openGame: (universe: number, name: string) -> ()
	local openList: (title: string, read: () -> { Games.Game }) -> ()
	local openEditor: () -> ()

	local function arrive(within: Instance)
		if not onTabs then
			context.focus(within)
		end
	end

	-- What can be pressed gets a white frame with a blue glow under the mouse, the laser or the gamepad
	-- hot: draws it in another way, too. pad: it is the gamepad. bare: without the frame
	local function pressable(object: TextButton, radius: number, run: () -> (), hot: ((on: boolean, pad: boolean) -> ())?, adjust: ((by: number) -> ())?, bare: boolean?)
		local light: GuiObject? = nil
		if not bare then
			local glow = art("selector")
			local around = if glow then 7 else 4
			local new: GuiObject = if glow
				then image(object, glow, -around, -around, 0, 0, { ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(31, 31, 63, 63) })
				else frame(object, -around, -around, 0, 0)
			new.Name, new.Visible, new.ZIndex = "Light", false, 5
			new.Size = UDim2.new(1, around * 2, 1, around * 2)
			if not glow then
				round(new, radius + around)
				make("UIStroke", { Color = WHITE, Thickness = 4 }, new)
			end
			light = new
		end
		local function paint(on: boolean, pad: boolean)
			if light then
				light.Visible = on
			end
			if hot then
				hot(on, pad)
			end
		end
		lights[object] = function(on)
			paint(on, true)
		end
		object.Destroying:Connect(function()
			lights[object] = nil
		end)
		context.onHover(object, function(on)
			if on then
				play("Hover")
			end
			paint(on, false)
		end)
		context.press(object, run, adjust)
	end
	-- A button with words, that changes its color. Returns its label, too
	local function action(parent: Instance, words: string, x: number, y: number, wide: number, high: number, color: Color3, hot: Color3, run: () -> ()): (TextButton, TextLabel)
		local new = button(parent, words, x, y, wide, high)
		new.BackgroundColor3 = color
		round(new, 4)
		local label = text(new, words, 36, 0, 0, wide, high, { TextXAlignment = CENTER })
		pressable(new, 4, run, function(on)
			new.BackgroundColor3, label.TextColor3 = if on then hot else color, if on then DARK else WHITE
		end, nil, true)
		return new, label
	end

	-- A bar with a knob, its name and value above it. get: nil if there is none yet. amount: shows the value instead.
	-- Returns what draws it again
	local function slider(parent: Instance, name: string, x: number, y: number, wide: number, low: number, high: number, step: number, get: () -> number?, set: (value: number) -> (), say: (value: number) -> string, amount: TextLabel?): () -> ()
		if not amount then
			text(parent, name, 28, x, y, wide - 200, 30)
		end
		local value_ = amount or text(parent, "", 28, x + wide - 200, y, 200, 30, { Name = "Amount", TextXAlignment = Enum.TextXAlignment.Right })
		local bar = button(parent, name, x, y + 42, wide, 48)
		bar.BackgroundTransparency = 1
		local track = filled(bar, 0, 18, wide, 12, WHITE, 0.5)
		round(track, 6)
		local fill = filled(track, 0, 0, 0, 12, BLUE)
		round(fill, 6)
		local knob = frame(bar, 0, 0, 48, 48, { BackgroundTransparency = 0, BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 0) })
		round(knob, 24)
		local function paint()
			local value = get()
			if value then
				local part = math.clamp((value - low) / (high - low), 0, 1)
				value_.Text = say(value)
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
		pressable(bar, 24, function() end, function(on)
			knob.BackgroundColor3 = if on then BLUE else WHITE
		end, function(by)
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
		local note = text(parent, "Loading…", 36, 0, 0, 0, 0, {
			Name = "Note", Size = UDim2.new(1, 0, 0, math.min(size.Y.Offset, 600)), TextColor3 = LIGHT, TextWrapped = true, TextXAlignment = CENTER,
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
	local function back(quick: boolean?): boolean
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
		local below, over = screens[#screens].frame, top.over
		context.covered[below] = nil
		if over and not quick then
			play("Message")
			top.frame.Name = "Gone"
			if over.Name == "SideBar" then
				context.tween(over, SIDE, { Position = UDim2.fromOffset(Console.Size.X, 0) })
			else
				over.Visible = false
			end
			context.tween(top.frame, SIDE, { BackgroundTransparency = 1 }).Completed:Connect(function()
				top.frame:Destroy()
			end)
		else
			top.frame:Destroy()
			below.Visible = true
			if not over then
				play("Page")
				if not quick then
					enter(below, canvas)
				end
			end
		end
		context.focus(below)
		return true
	end
	local function push(): Screen
		local new: Screen = {
			frame = frame(canvas, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Screen" }),
			hints = {}, title = nil, over = nil, back = nil, left = nil, turn = nil,
		}
		table.insert(screens, new)
		return new
	end
	-- At the bottom: X on the right, Y on the left. They can be pressed, too
	local function hint(screen: Screen, key: string, does: string, run: () -> ())
		screen.hints[key] = { does = does, run = run }
		local wide = 83 + 8 + measure(does, 42).X + 6
		local new = button(screen.frame, does, if key == "ButtonX" then LEFT + WIDE - wide else LEFT, 957, wide, 83)
		new.BackgroundTransparency, new.ZIndex = 1, 3
		local picture = art(if key == "ButtonX" then "button-x" else "button-y")
		if picture then
			image(new, picture, 0, 0, 83, 83)
		else
			local ring = text(new, string.sub(key, -1), 42, 12, 12, 60, 60, { TextXAlignment = CENTER })
			round(ring, 30)
			make("UIStroke", { Color = WHITE, Thickness = 3 }, ring)
		end
		text(new, does, 42, 91, 0, wide - 91, 83, { TextTruncate = Enum.TextTruncate.None })
		pressable(new, 8, run)
	end
	-- stays: it moves its parts itself
	local function open(title: string, stays: boolean?): Screen
		play("Page")
		local below = screens[#screens]
		below.frame.Visible = false
		local new = push()
		new.title = title
		local from = below.title or currentTab
		local way = button(new.frame, "Back", LEFT, 36, 56 + measure(from, 36).X + 10, 56)
		way.BackgroundTransparency = 1
		local arrow = art("back")
		if arrow then
			image(way, arrow, 0, 4, 48, 48)
		else
			local ring = text(way, "◀", 22, 0, 4, 48, 48, { TextXAlignment = CENTER })
			round(ring, 24)
			make("UIStroke", { Color = WHITE, Thickness = 3 }, ring)
		end
		text(way, from, 36, 56, 0, measure(from, 36).X + 10, 56)
		text(new.frame, title, 60, LEFT + 16, 162, 1500, 64, { Name = "Title", Font = THIN })
		pressable(way, 8, function()
			back()
		end)
		if not stays then
			enter(new.frame, canvas)
		end
		return new
	end
	-- Something over the page, which gets darker. over: what doesn't close it when it is pressed
	local function cover(effect: string, build: (screen: Screen) -> GuiObject)
		local below = screens[#screens].frame
		local new = push()
		play(effect)
		local shade = new.frame
		shade.BackgroundColor3, shade.Active, shade.ZIndex = Color3.new(), true, 10
		context.covered[below] = shade -- a gamepad doesn't find what is below
		local over = build(new)
		new.over = over
		context.tween(shade, SIDE, { BackgroundTransparency = 0.3 })
		shade.InputBegan:Connect(function(input)
			if context.isPress(input) and screens[#screens] == new then
				local at = context.at(input)
				local low, high = over.AbsolutePosition, over.AbsolutePosition + over.AbsoluteSize
				if at.X < low.X or at.X > high.X or at.Y < low.Y or at.Y > high.Y then
					back()
				end
			end
		end)
		context.focus(shade)
	end
	-- The menu that comes in from the right. words: if there is nothing to pick
	local function sideBar(entries: { Hint }, words: string)
		cover("Settings", function(screen)
			local bar = filled(screen.frame, Console.Size.X, 0, 576, Console.Size.Y, PANEL)
			bar.Name = "SideBar"
			for index, entry in entries do
				local new = button(bar, entry.does, 0, 156 + (index - 1) * 75, 576, 75)
				new.BackgroundColor3, new.BackgroundTransparency = BLUE, 1
				local label = text(new, entry.does, 48, 65, 0, 500, 75)
				pressable(new, 0, function()
					back()
					entry.run()
				end, function(on)
					new.BackgroundTransparency, label.TextColor3 = if on then 0 else 1, if on then DARK else WHITE
				end, nil, true)
			end
			if #entries == 0 then
				text(bar, words, 32, 65, 156, 411, 400, { TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top })
			end
			context.tween(bar, SIDE, { Position = UDim2.fromOffset(Console.Size.X - 576, 0) })
			return bar
		end)
	end

	-- --- games ---
	local known: { [number]: Games.Details } = {}
	local function detailsOf(universe: number): Games.Details
		local found = known[universe] or Games.Details(universe)
		known[universe] = found
		return found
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
	-- How many like it: green, then red. Grey without any votes
	local function rating(parent: Instance, x: number, y: number, up: number, down: number)
		local bar = frame(parent, x, y, 203, 16, { Name = "Rating" })
		local shape = art("rating")
		local function paint(within: Instance, color: Color3)
			if shape then
				image(within, shape, 0, 0, 203, 16, { ImageColor3 = color })
			else
				filled(within, 0, 0, 203, 16, color)
			end
		end
		paint(bar, if up + down > 0 then RED else GRAY)
		if up > 0 then
			paint(frame(bar, 0, 0, 0, 0, { Name = "Liked", Size = UDim2.fromScale(up / (up + down), 1), ClipsDescendants = true }), GREEN)
		end
	end
	-- One line: the rating, and who made it
	local function factsOf(parent: Instance, y: number, found: Games.Details)
		local line = frame(parent, 0, y, 900, 30, { Name = "Facts" })
		local function icon(name: string, x: number, size: number)
			local picture = art(name)
			if picture then
				image(line, picture, x, 15 - size / 2, size, size)
			end
		end
		icon("up", 0, 28)
		rating(line, 38, 7, found.up, found.down)
		icon("down", 251, 28)
		icon("dot", 303, 10)
		icon("roblox", 337, 24)
		text(line, found.by, 30, 369, 0, 530, 30)
	end
	local function card(parent: Instance, one: Games.Game, x: number, y: number, size: number, hot: ((on: boolean, pad: boolean) -> ())?): (TextButton, Frame)
		local new = button(parent, one.name, x, y, size, size)
		local inside = frame(new, 0, 0, 0, 0, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true })
		text(inside, one.name, 28, 16, 0, 0, 0, { Size = UDim2.new(1, -32, 1, 0), TextWrapped = true, TextColor3 = LIGHT, TextXAlignment = CENTER })
		fadeIn(image(inside, Games.Icon(one.universe, if size > 256 then 512 else 256), 0, 0, 0, 0, { Name = "Picture", Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop }))
		pressable(new, 0, function()
			openGame(one.universe, one.name)
		end, hot)
		return new, inside
	end
	-- Its name comes up from its lower edge while it has the focus. inside: where the rest of it is
	local function popup(inside: Frame, words: string, size: number): (on: boolean, pad: boolean) -> ()
		local high = math.min(measure(words, 42, THIN, size - 32).Y + 14, size * 0.75)
		local box = filled(inside, 0, 0, size, high, Color3.new(), 0.3)
		box.Name, box.Position = "Popup", UDim2.fromScale(0, 1)
		text(box, words, 42, 16, 6, size - 32, high - 12, { Font = THIN, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		return function(on, _)
			context.tween(box, POPUP, { Position = UDim2.new(0, 0, 1, if on then -high else 0) })
		end
	end
	local function tile(parent: Instance, one: Games.Game, x: number, y: number, size: number)
		local rise: (on: boolean, pad: boolean) -> ()
		local _, inside = card(parent, one, x, y, size, function(on, pad)
			rise(on, pad)
		end)
		rise = popup(inside, one.name, size)
	end
	-- One tile that has the focus is larger, and the others give way. For a gamepad, it is also the first one on the left.
	-- stays: it stays the larger one. picked: is told about it. Returns what makes one the larger one
	local function carousel(row: ScrollingFrame, games: { Games.Game }, small: number, big: number, gap: number, stays: boolean, picked: (index: number?, pad: boolean) -> ()): (index: number) -> ()
		local cards: { TextButton } = {}
		local now: number? = nil
		local pitch, extra = small + gap, (big - small) / 2
		local function place(index: number?, info: TweenInfo)
			now = index
			for at, one in cards do
				local shift = if not index or at == index then 0 elseif at < index then -extra else extra
				local size = if at == index then big else small
				context.tween(one, info, {
					Position = UDim2.fromOffset(LEFT + extra + (at - 1) * pitch + small / 2 + shift, row.Size.Y.Offset / 2), Size = UDim2.fromOffset(size, size),
				})
			end
		end
		for index = 1, #games do
			local new = card(row, games[index], 0, 0, big, function(on, pad)
				if on then
					place(index, FOCUS)
					if pad then
						context.tween(row, FOCUS, { CanvasPosition = Vector2.new((index - 1) * pitch * scale.Scale, 0) })
					end
					picked(index, pad)
				elseif now == index and not stays then
					place(nil, FOCUS)
					picked(nil, pad)
				end
			end)
			new.AnchorPoint = Vector2.new(0.5, 0.5)
			table.insert(cards, new)
		end
		row.CanvasSize = UDim2.fromOffset(LEFT * 2 + extra * 2 + #games * pitch - gap, 0)
		place(nil, eased(0))
		return function(index)
			place(index, eased(0))
		end
	end

	-- Adds a game to the player's favorites, or takes it from them. Returns what tells it which game it is for
	local function favoriteButton(parent: Instance, x: number, y: number): (place: number) -> ()
		local current = 0
		local favorite, asking = false, false
		local paint: () -> ()
		local new, label = action(parent, "Favorite", x, y, 228, 72, GRAY, BLUE, function()
			if asking then
				return
			end
			asking = true
			local place = current
			local ok, done = pcall(Avatar.SetFavorite, place, not favorite)
			asking = false
			if not ok then
				context.toast(`Couldn't change your favorites: {done}`, "Error")
			elseif done then
				context.toast(if favorite then "Removed from your favorites." else "Added to your favorites.", "Success")
				if place == current then
					favorite = not favorite
					paint()
				end
			end
		end)
		local star = art("favorite")
		local mark = if star then image(new, star, 16, 20, 32, 31) else nil
		function paint()
			if new.Parent then
				label.Text = if favorite then "Favorited" else "Favorite"
				label.Position = UDim2.fromOffset(if favorite and mark then 24 else 0, 0)
				if mark then
					mark.Visible = favorite
				end
			end
		end
		paint()
		return function(place)
			current, favorite = place, false
			paint()
			task.spawn(function()
				local ok, on = pcall(Avatar.Favorite, place)
				if ok and place == current then
					favorite = on
					paint()
				end
			end)
		end
	end

	-- One picture after the other, in front of the page
	local function openPictures(list: { string }, index: number)
		cover("Open", function(screen)
			local strip = filled(screen.frame, 0, 226, Console.Size.X, 668, PANEL)
			strip.Name, strip.ClipsDescendants = "Pictures", true
			local picture = image(strip, list[index], 445, 44, 1030, 580, { Name = "Picture", ScaleType = Enum.ScaleType.Fit })
			local count = text(strip, "", 36, 0, 624, Console.Size.X, 44, { TextXAlignment = CENTER })
			local function say()
				count.Text = `{index}/{#list}`
			end
			say()
			for _, way in if #list > 1 then { -1, 1 } else {} do
				local new = button(strip, if way < 0 then "Previous" else "Next", if way < 0 then 300 else 1540, 274, 80, 120)
				new.BackgroundTransparency, new.Text = 1, if way < 0 then "◀" else "▶"
				pressable(new, 4, function()
					index = (index - 1 + way) % #list + 1
					picture.Image = list[index]
					picture.Position = UDim2.fromOffset(445 + way * Console.Size.X, 44)
					context.tween(picture, SIDE, { Position = UDim2.fromOffset(445, 44) })
					say()
				end)
			end
			return strip
		end)
	end

	function openGame(universe: number, name: string)
		local screen = open(name)
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Game" })
		local row = scroller(page, 0, 250, Console.Size.X, 690, true)
		row.Name = "Row"
		fetch(row, function()
			return detailsOf(universe)
		end, function(found: Games.Details)
			local start = LEFT + 8
			image(row, Games.Icon(universe, 512), start, 28, 566, 566, { Name = "Icon", BackgroundTransparency = 0, BackgroundColor3 = GRAY })
			local x = start + 566 + 38
			local function column(title: string, wide: number): Frame
				local new = frame(row, x, 0, wide, 640, { Name = title })
				text(new, title, 28, 0, 0, wide, 33)
				x += wide
				return new
			end
			local function line()
				filled(row, x + 32, 33, 2, 566, LINE)
				x += 32 + 2 + 52
			end

			local about = column("Rating & Description", 394)
			local votes = found.up + found.down
			rating(about, 96, 74, found.up, found.down)
			local words = text(about, if votes == 0 then "Be the first to rate it" else "", 28, 0, 112, 394, 30, { TextXAlignment = CENTER, Font = BOLD })
			if votes > 0 then
				text(about, Games.Long(found.up), 28, 0, 112, 180, 30, { TextColor3 = GREEN })
				text(about, Games.Long(found.down), 28, 214, 112, 180, 30, { TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Right })
			end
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
					if words.Parent then
						words.Text = ""
					end
				end
			end
			for _, thumb in { "Like", "Dislike" } do
				local new = button(about, thumb, if thumb == "Like" then 18 else 311, 43, 66, 66)
				new.BackgroundTransparency = 1
				local off, on_ = art(string.lower(thumb)), art(`{string.lower(thumb)}-on`)
				local picture = if off then image(new, off, 9, 9, 48, 48) else nil
				if not picture then
					new.Text, new.TextSize = thumb, 24
				end
				pressable(new, 4, rate, function(on)
					if picture then
						picture.Image = (if on then on_ else nil) or off or ""
					end
				end)
			end
			filled(about, 0, 147, 362, 2, LINE)
			local box = scroller(about, 0, 169, 394, 430, false)
			local long = text(box, found.about, 28, 0, 0, 380, 0, {
				Name = "About", TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y,
			})
			local function fit()
				box.CanvasSize = UDim2.fromOffset(0, long.AbsoluteSize.Y / math.max(scale.Scale, 0.01))
			end
			long:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			fit()
			line()

			if #found.pictures > 2 then
				local images = column("Game Images", 630)
				for index, spot in { { 0, 33, 630, 374 }, { 0, 415, 310, 184 }, { 320, 415, 310, 184 } } do
					local new = button(images, `Picture {index}`, spot[1], spot[2], spot[3], spot[4])
					fadeIn(image(new, found.pictures[index], 0, 0, spot[3], spot[4], { Name = "Picture", ScaleType = Enum.ScaleType.Crop }))
					pressable(new, 0, function()
						openPictures(found.pictures, index)
					end)
				end
				x += 52
			end

			local badges = frame(row, x, 0, 568, 640, { Name = "Badges", Visible = false })
			local more = frame(row, 0, 0, 386, 640, { Name = "More Details" })
			text(more, "More Details", 28, 0, 0, 386, 33)
			for index, one in {
				{ "Last updated", found.updated }, { "Created", found.created }, { "Max players", tostring(found.most) }, { "Created by", found.by },
				{ "Playing", Games.Long(found.game.playing or 0) }, { "Visits", Games.Short(found.visits) },
			} do
				text(more, one[1], 24, 0, 70 + (index - 1) * 92, 386, 26, { TextColor3 = LIGHT })
				text(more, one[2], 42, 0, 98 + (index - 1) * 92, 386, 46, { Font = THIN })
			end
			local function settle(at: number) -- where the last column is
				more.Position = UDim2.fromOffset(at, 0)
				row.CanvasSize = UDim2.fromOffset(at + 386 + LEFT, 0)
			end
			settle(x)
			task.spawn(function()
				local ok, list = pcall(Games.Badges, universe)
				if not ok or #list == 0 or badges.Parent == nil then
					return
				end
				badges.Visible = true
				text(badges, "Badges", 28, 0, 0, 568, 33)
				for index, badge in list do
					local new = button(badges, badge.name, (index - 1) % 2 * 291, 33 + (index - 1) // 2 * 291, 277, 277)
					new.BackgroundColor3, new.BackgroundTransparency = if badge.owned then OWNED else Color3.fromRGB(13, 28, 38), if badge.owned then 0 else 0.5
					local inside = frame(new, 0, 0, 277, 277, { ClipsDescendants = true })
					image(inside, `rbxthumb://type=BadgeIcon&id={badge.id}&w=150&h=150`, 24, 24, 228, 228)
					local check = art("check")
					if badge.owned and check then
						image(inside, check, 234, 8, 35, 35)
					end
					pressable(new, 0, function() end, popup(inside, badge.name, 277))
				end
				settle(x + 568 + 86)
				filled(row, x + 568 + 32, 33, 2, 566, LINE)
			end)

			local start_ = action(page, "Play", LEFT, 963, 228, 72, PLAY, PLAY_HOT, function()
				join(found.game.place)
			end)
			favoriteButton(page, LEFT + 238, 963)(found.game.place)
			context.focus(start_.Parent :: Instance)
		end)
	end

	-- A field for the name of a game
	local function askSearch()
		local box: TextBox
		cover("Open", function(screen)
			local field = button(screen.frame, "Field", 510, 420, 900, 100)
			field.BackgroundColor3 = PANEL
			round(field, 8)
			box = make("TextBox", {
				Name = "Box", Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -64, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.SourceSans, TextSize = 42,
				TextColor3 = WHITE, PlaceholderText = "Search for a game", PlaceholderColor3 = LIGHT, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
			}, field)
			pressable(field, 8, function()
				box:CaptureFocus()
			end)
			box.FocusLost:Connect(function(enter_: boolean)
				local words = string.match(box.Text, "^%s*(.-)%s*$") or ""
				if enter_ and words ~= "" then
					back()
					openList(`Searching for "{words}"`, function()
						return Games.Search(words)
					end)
				end
			end)
			return field
		end)
		box:CaptureFocus()
	end

	-- Games in one row, the one with the focus larger, and what it is below that
	function openList(title: string, read: () -> { Games.Game })
		local screen = open(title)
		hint(screen, "ButtonX", "Search", askSearch)
		local page = screen.frame
		local row = scroller(page, 0, 265, Console.Size.X, 480, true)
		row.Name = "Rows"
		fetch(row, read, function(found: { Games.Game })
			if #found == 0 then
				text(row, "No games found.", 48, 0, 0, Console.Size.X, 480, { TextColor3 = LIGHT, TextXAlignment = CENTER })
				return
			end
			local list = table.move(found, 1, math.min(60, #found), 1, {})
			local name = text(page, "", 60, LEFT + 18, 742, 1500, 62, { Name = "Name", Font = THIN })
			local facts = frame(page, LEFT + 18, 804, 1500, 120)
			local current = 0
			action(page, "Play", LEFT + 18, 950, 228, 72, PLAY, PLAY_HOT, function()
				join(list[current].place)
			end)
			local favor = favoriteButton(page, LEFT + 256, 950)
			local function pick(index: number)
				if index == current then
					return
				end
				current = index
				local one = list[index]
				name.Text = one.name
				clear(facts)
				task.delay(0.2, function() -- not for those that are only passed
					if current ~= index or page.Parent == nil then
						return
					end
					favor(one.place)
					local ok, details = pcall(detailsOf, one.universe)
					if ok and current == index and facts.Parent then
						factsOf(facts, 0, details)
						text(facts, details.about, 32, 0, 50, 850, 68, { Font = THIN, TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
					end
				end)
			end
			local start = carousel(row, list, 300, 450, 18, true, function(index)
				if index then
					pick(index)
				end
			end)
			start(1)
			pick(1)
			context.focus(row)
		end)
	end
	local function moreButton(parent: Instance, title: string, games: { Games.Game }, x: number, y: number)
		local new = button(parent, "More", x, y, 108, 50)
		local off, on_ = art("more"), art("more-on")
		local picture = if off then image(new, off, 0, 0, 108, 50) else nil
		if picture then
			new.BackgroundTransparency = 1
		else
			new.Text = "…"
			round(new, 4)
		end
		pressable(new, 4, function()
			openList(title, function()
				return games
			end)
		end, function(on)
			if picture then
				picture.Image = (if on then on_ else nil) or off or ""
			else
				new.BackgroundColor3, new.TextColor3 = if on then BLUE else GRAY, if on then DARK else WHITE
			end
		end, nil, true)
	end

	-- --- the pages of the tabs ---
	local function friendMenu(friend: Games.Friend)
		local entries: { Hint } = {}
		local place = friend.place
		if place then
			table.insert(entries, { does = "Join Game", run = function()
				join(place, friend.server)
			end })
			table.insert(entries, { does = "View Game Details", run = function()
				local ok, universe = pcall(Games.UniverseOf, place)
				if ok then
					openGame(universe, friend.status)
				else
					context.toast(tostring(universe), "Error")
				end
			end })
		end
		sideBar(entries, `{friend.name} isn't in a game that you can join.`)
	end
	local function colorOf(friend: Games.Friend): Color3
		return if friend.place then GREEN elseif friend.online then FAINT else LIGHT
	end
	-- The name that can't be changed, with Roblox's mark
	local function userOf(parent: Instance, friend: Games.Friend, size: number, x: number, y: number, wide: number): TextLabel
		local mark = art("roblox")
		if mark then
			image(parent, mark, x, y + size / 2 - 12, 24, 24)
		end
		return text(parent, if mark then friend.user else `@{friend.user}`, size, if mark then x + 32 else x, y, wide - 32, size)
	end

	local function home(page: Frame)
		local me = Players.LocalPlayer :: Player
		text(page, me.DisplayName, 28, LEFT, 0, 450, 38)
		local own = button(page, "My avatar", LEFT, 37, 450, 300)
		own.BackgroundColor3 = CARD
		image(own, `rbxthumb://type=Avatar&id={me.UserId}&w=420&h=420`, 0, 0, 450, 300, { ImageRectSize = Vector2.new(420, 280) })
		pressable(own, 0, function()
			go("Avatar")
		end)
		text(page, "Friend Activity", 28, LEFT, 353, 450, 50)
		local friends = scroller(page, LEFT - 12, 397, 474, 410, false)
		friends.Name = "Activity"
		fetch(friends, function()
			return Games.Friends(true)
		end, function(list: { Games.Friend })
			for index, friend in list do
				local row = button(friends, friend.name, 12, 6 + (index - 1) * 140, 446, 114)
				row.BackgroundColor3, row.BackgroundTransparency = WHITE, 1
				image(row, Games.Face(friend.id), 5, 5, 104, 104, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
				text(row, friend.name, 36, 116, 2, 326, 36)
				userOf(row, friend, 36, 116, 38, 326)
				round(filled(row, 116, 84, 19, 19, colorOf(friend)), 10)
				text(row, friend.status, 32, 143, 76, 299, 34, { TextColor3 = LIGHT })
				filled(row, 116, 112, 330, 2, LINE)
				pressable(row, 0, function()
					friendMenu(friend)
				end, function(on)
					row.BackgroundTransparency = if on then 0.75 else 1
				end)
			end
			friends.CanvasSize = UDim2.fromOffset(0, 12 + #list * 140)
			if #list == 0 then
				text(friends, "No friends online", 32, 12, 0, 446, 60, { Font = BOLD, TextColor3 = Color3.new(0.5, 0.5, 0.5) })
			end
		end)

		local list = scroller(page, 574, 0, Console.Size.X - 574, 700, true)
		list.Name = "Rows"
		fetch(list, function()
			local ok, favorites = pcall(Games.Favorites)
			return { favorites = if ok then favorites else {}, rows = Games.Rows() }
		end, function(found: { favorites: { Games.Game }, rows: { Games.Row } })
			local x = 12
			local both = #found.favorites > 2 and #context.visited > 2
			-- side: of its largest tile. The others are as large, or it is one with two below it
			local function group(title: string, games: { Games.Game }, side: number, columns: number, gaps: Vector2)
				local wide = columns * (side + gaps.X) - gaps.X
				local new = frame(list, x, 0, wide, 700, { Name = title })
				text(new, title, 28, 0, 0, wide, 36)
				local high, shows = 0, 0
				if columns == 1 then
					tile(new, games[1], 0, 36, side)
					for index = 2, 3 do
						tile(new, games[index], (index - 2) * 194, 36 + side + 10, 184)
					end
					high, shows = side + 10 + 184, 3
				else
					shows = math.min(columns * 2, #games)
					for index = 1, shows do
						tile(new, games[index], (index - 1) % columns * (side + gaps.X), 36 + (index - 1) // columns * (side + gaps.Y), side)
					end
					high = side * 2 + gaps.Y
				end
				if #games > shows then
					moreButton(new, title, games, wide - 108, 36 + high + 12)
				end
				x += wide + if both then 50 else 28
				list.CanvasSize = UDim2.fromOffset(x, 0)
			end
			local one = Vector2.new(10, 10)
			if #found.favorites > 2 then
				group("Favorites", found.favorites, 378, 1, one)
			end
			if #context.visited > 2 then
				group("Recently Played", context.visited, 378, 1, one)
			end
			local first = found.rows[1]
			if first and #first.games > 2 then
				if both then
					group(first.name, first.games, 378, 1, one)
				elseif x > 12 then
					group(first.name, first.games, 276, 3, Vector2.new(15, 20))
				else
					group(first.name, first.games, 300, 4, Vector2.new(12, 12))
				end
			end
		end)
	end

	local function games(page: Frame)
		hint(screens[1], "ButtonX", "Search", askSearch)
		-- what the game with the focus is, above the rows
		local head = frame(page, 0, -204, Console.Size.X, 380, { Name = "Head", Visible = false })
		local first = image(head, "", 1120, 0, 700, 380, { Name = "Picture", ScaleType = Enum.ScaleType.Crop })
		local name = text(head, "", 60, LEFT, 172, 980, 62, { Name = "Name" })
		local facts = frame(head, LEFT, 238, 980, 150)
		local current: Games.Game? = nil
		local function tell(one: Games.Game)
			if one == current then
				return
			end
			current = one
			name.Text = one.name
			clear(facts)
			first.ImageTransparency = 1
			task.delay(0.2, function() -- not for those that are only passed
				if current ~= one or page.Parent == nil then
					return
				end
				local ok, found = pcall(detailsOf, one.universe)
				if not ok or current ~= one or facts.Parent == nil then
					return
				end
				factsOf(facts, 0, found)
				text(facts, found.about, 32, 0, 38, 900, 100, { Font = THIN, TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
				local index = 1
				while found.pictures[index] and current == one and first.Parent do -- one after another
					first.Image = found.pictures[index]
					context.tween(first, eased(1), { ImageTransparency = 0 })
					if #found.pictures == 1 then
						break
					end
					task.wait(4)
					if current == one and first.Parent then
						context.tween(first, eased(1), { ImageTransparency = 1 })
						task.wait(1)
					end
					index = index % #found.pictures + 1
				end
			end)
		end

		local list = scroller(page, 0, -20, Console.Size.X, Console.Size.Y - TOP + 20, false)
		list.Name = "Rows"
		fetch(list, Games.Rows, function(rows: { Games.Row })
			local pictures_: { { ImageLabel } } = {}
			local function shade(now: number?) -- all but one row
				for index, row in pictures_ do
					for _, picture in row do
						picture.ImageTransparency = if now and index ~= now then 0.5 else 0
					end
				end
			end
			for index, sort in rows do
				local y = (index - 1) * 300
				text(list, sort.name, 36, LEFT + 2, y, 1000, 44)
				local row = scroller(list, 0, y + 44, Console.Size.X, 248, true)
				row.Name = sort.name
				local shown = table.move(sort.games, 1, math.min(PER_ROW, #sort.games), 1, {})
				carousel(row, shown, 200, 232, 20, false, function(at, pad)
					if at then
						tell(shown[at])
					end
					if pad then
						shade(if at then index else nil)
						if at then
							context.tween(list, FOCUS, { CanvasPosition = Vector2.new(0, y * scale.Scale) })
						end
					end
				end)
				local found = {}
				for _, one in row:GetChildren() do
					local picture = one:FindFirstChild("Picture", true)
					if picture then
						table.insert(found, picture :: ImageLabel)
					end
				end
				table.insert(pictures_, found)
			end
			list.CanvasSize = UDim2.fromOffset(0, #rows * 300 + 100)
			if rows[1] then
				tell(rows[1].games[1])
			end
			-- The rows make room for it. Not while a gamepad is on the tabs
			local function settle()
				local high = if onTabs then -20 else 180
				head.Visible = not onTabs
				context.tween(list, eased(0.35, nil, Enum.EasingDirection.InOut), {
					Position = UDim2.fromOffset(0, high), Size = UDim2.fromOffset(Console.Size.X, Console.Size.Y - TOP - high),
				})
			end
			onTabsChanged = settle
			settle()
			arrive(list)
		end)
	end

	local function friendsPage(page: Frame)
		local left = LEFT + 58
		local holder = frame(page, 0, 0, Console.Size.X, Console.Size.Y - TOP)
		local picture = image(page, "", 1139, 60, 680, 680, { Name = "Picture" })
		local all = false
		local paints: { () -> () } = {}
		local read = 0
		local function show()
			read += 1
			local this = read
			clear(holder)
			picture.Image = ""
			local list = scroller(holder, 598 - 12, 11, 480, 780, false)
			list.Name = "List"
			fetch(list, function()
				return Games.Friends(not all)
			end, function(found: { Games.Friend })
				local count = 0
				local function add() -- some have a thousand
					for index = count + 1, math.min(count + 30, #found) do
						local friend = found[index]
						local row = button(list, friend.name, 12, 12 + (index - 1) * 140, 440, 120)
						row.BackgroundColor3, row.BackgroundTransparency = WHITE, 0.8
						round(row, 4)
						image(row, Games.Face(friend.id), 10, 10, 100, 100, { BackgroundTransparency = 0, BackgroundColor3 = CARD })
						local words = { text(row, friend.name, 30, 126, 10, 304, 32), userOf(row, friend, 30, 126, 44, 304), text(row, friend.status, 26, 152, 80, 278, 30) }
						local color = colorOf(friend)
						round(filled(row, 126, 86, 18, 18, color), 9)
						pressable(row, 4, function()
							friendMenu(friend)
						end, function(on)
							row.BackgroundColor3, row.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.8
							for at, label in words do
								label.TextColor3 = if on then DARK elseif at == 3 then color else WHITE
							end
							if on then
								picture.Image = `rbxthumb://type=Avatar&id={friend.id}&w=720&h=720`
							end
						end)
						count = index
					end
					list.CanvasSize = UDim2.fromOffset(0, 12 + count * 140)
				end
				add()
				list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
					if count < #found and list.CanvasPosition.Y + list.AbsoluteWindowSize.Y * 2 > list.AbsoluteCanvasSize.Y then
						add()
					end
				end)
				if this == read and #found > 0 then
					picture.Image = `rbxthumb://type=Avatar&id={found[1].id}&w=720&h=720`
				elseif #found == 0 then
					local nobody = art("friends")
					if nobody then
						image(holder, nobody, 598 + 413, 100, 296, 259)
					end
					text(holder, if all then "You have no friends on Roblox yet." else "None of your friends are online.", 36, 598, 392, 1122, 50, { TextXAlignment = CENTER })
				end
				arrive(list)
			end)
		end
		for index, name in { "Online", "All" } do
			local new = button(page, name, left, 23 + (index - 1) * 88, 360, 80)
			round(new, 4)
			local label = text(new, name, 36, 24, 0, 300, 80)
			local arrow = art("right")
			local mark = if arrow then image(new, arrow, 368, 25, 15, 30) else nil
			local hot = false
			local function paint()
				local on = hot or all == (index == 2)
				new.BackgroundColor3, new.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.8
				label.TextColor3 = if on then DARK else WHITE
				if mark then
					mark.Visible = all == (index == 2)
				end
			end
			table.insert(paints, paint)
			paint()
			pressable(new, 4, function()
				all = index == 2
				for _, other in paints do
					other()
				end
				show()
			end, function(on)
				hot = on
				paint()
			end)
		end
		show()
	end

	-- What the player saved as outfits, to put on at once
	local function avatarPage(page: Frame)
		local me = Players.LocalPlayer :: Player
		text(page, me.DisplayName, 28, LEFT + 12, 0, 600, 40)
		for _, layer in { { name = "glow", seconds = 30, by = 360 }, { name = "glow-top", seconds = 120, by = -360 } } do
			local shine = art(layer.name)
			if shine then
				local new = image(page, shine, LEFT + 327, 400, 1015, 1002, { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), ImageTransparency = 0.2, ZIndex = -1 })
				context.tween(new, TweenInfo.new(layer.seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = layer.by })
			end
		end
		image(page, `rbxthumb://type=Avatar&id={me.UserId}&w=720&h=720`, LEFT + 327 - 390, 10, 780, 780, { Name = "Picture" })
		local x = LEFT + WIDE * 0.4
		text(page, "Outfits", 28, x, 0, 1000, 40)
		local list = scroller(page, x - 12, 40, Console.Size.X - x + 12, 520, true)
		list.Name = "Outfits"
		hint(screens[1], "ButtonY", "Avatar Editor", function()
			openEditor()
		end)
		fetch(list, function()
			local ok, items = pcall(Avatar.Closet)
			if not ok then
				error(Games.Failed, 0)
			end
			return items
		end, function(items: { Avatar.Item })
			for index, item in items do
				local new = button(list, item.name, 12 + (index - 1) // 2 * 245, 12 + (index - 1) % 2 * 245, 220, 220)
				new.BackgroundColor3 = OWNED
				local inside = frame(new, 0, 0, 220, 220, { ClipsDescendants = true })
				fadeIn(image(inside, `rbxthumb://type=Outfit&id={item.id}&w=420&h=420`, 0, 0, 220, 220))
				pressable(new, 0, function()
					local ok, done = pcall(function()
						local description = Avatar.Outfit(item.id)
						local worn = Avatar.Save(description, Avatar.Rig())
						description:Destroy()
						return worn
					end)
					if not ok then
						context.toast(`Couldn't put it on: {done}`, "Error")
					elseif done then
						context.toast("Saved. Most games show it when you respawn or join again.", "Success")
					end
				end, popup(inside, item.name, 220))
			end
			list.CanvasSize = UDim2.fromOffset(24 + math.ceil(#items / 2) * 245 + LEFT, 0)
			if #items == 0 then
				text(list, "You have no saved outfits. Make one in the avatar editor.", 32, 12, 0, 1000, 60, { TextColor3 = LIGHT })
			end
			arrive(list)
		end)
	end

	-- --- the avatar editor ---
	function openEditor()
		local screen = open("Avatar Editor", true)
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
		local camera = make("Camera", { FieldOfView = 70, VRTiltAndRollEnabled = true }, view) -- else it can't look down in VR
		view.CurrentCamera = camera
		local model: Model? = nil
		local rest = CFrame.new() -- of the avatar, before it is turned
		local angle, whole = math.rad(-12), false
		local looksAt: Avatar.Look? = nil
		local function turned()
			if model then
				model:PivotTo(CFrame.Angles(0, angle, 0) * rest)
			end
		end
		local function aim(info: TweenInfo)
			-- The places of the old camera, seen from the middle of the carpet
			local to = CFrame.new(0, if whole then 3.99 else 4.09, if whole then -6.06 else -8.26) * CFrame.Angles(math.rad(9.6), math.pi, 0)
			if looksAt and not whole then
				to = CFrame.lookAt(Vector3.new(0, looksAt.high, -looksAt.far), Vector3.new(0, looksAt.high, 0))
			end
			context.tween(camera, info, { CFrame = to })
		end
		camera.CFrame = CFrame.new(0, 4.37, -14.85) * CFrame.Angles(math.rad(22.5), math.pi, 0)
		aim(eased(1))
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
		for _, name in { "Back", "Title" } do
			(page:FindFirstChild(name) :: Instance).Parent = list
		end
		local AWAY = { [tools] = 620, [list] = -700 }
		local menu = scroller(list, LEFT - 16, 254, 396, 680, false)
		menu.Name, menu.ScrollBarThickness = "Menu", 0
		local parts = scroller(list, LEFT + 120 - 16, 254, 396, 680, false)
		parts.Name, parts.ScrollBarThickness = "Parts", 0
		local cards = scroller(tools, 1314, 254, 560, 680, false)
		cards.Name = "Cards"
		if not shadow then
			frame(tools, 1314, 180, 560, 760, { BackgroundTransparency = 0.45, BackgroundColor3 = NAVY, ZIndex = 0 })
		end
		local caption = text(tools, "", 28, 1330, 190, 510, 48, { Name = "Caption" })
		local saveButton: TextButton
		local marks: { () -> () } = {}
		local shown = 0 -- counts what the cards show, for those that are still on their way
		local function change()
			changed = true
			if not saveButton.Visible then
				saveButton.Visible = true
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
			new.BackgroundColor3 = OWNED
			local type_ = if item.kind == "Outfit" then "Outfit" else "Asset"
			local picture = image(new, `rbxthumb://type={type_}&id={item.id}&w=150&h=150`, 5, 5, 140, 140, { Name = "Picture" })
			round(picture, 16)
			fadeIn(picture)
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
			aim(CAMERA)
			clear(cards)
			table.clear(marks)
			cards.CanvasPosition, cards.CanvasSize = Vector2.zero, UDim2.new()
			caption.Text = what.name
			if what.special == "Skin" then
				fetch(cards, Avatar.Rules, function(rules)
					local colors = rules.BasicBodyColorsPalette or rules.BodyColorsPalette
					local high = 20 + math.ceil(#colors / 5) * 94
					round(filled(cards, 16, 16, 490, high, WHITE, 0.75), 8)
					for index, raw in colors do
						local ok, color = pcall(Color3.fromHex, raw.HexColor)
						if not ok then
							continue
						end
						local dot = button(cards, raw.Name, 36 + (index - 1) % 5 * 94, 36 + (index - 1) // 5 * 94, 74, 74)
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
					cards.CanvasSize = UDim2.fromOffset(0, 32 + high)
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
					local y = 30 + (index - 1) * 120
					table.insert(marks, slider(cards, one.name, 40, y, 442, low, high, 0.01, function()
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
				cards.CanvasSize = UDim2.fromOffset(0, 30 + #Avatar.Scales * 120)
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
					text(cards, "You don't have any of these.", 28, 16, 16, 494, 60, { TextColor3 = LIGHT })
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

		-- The lists on the left. The categories shrink to their icons when one of them has parts, which come beside them
		local inside = false
		type Entry = { name: string, icon: string?, run: () -> () }
		-- Returns what shows only their icons. picked: the one that is on
		local function entries(into: ScrollingFrame, list: { Entry }, picked: string): (small: boolean) -> ()
			clear(into)
			local paints: { () -> () } = {}
			local resizes: { (small: boolean) -> () } = {}
			for index, entry in list do
				local new = button(into, entry.name, 16, 16 + (index - 1) * 100, 360, 80)
				round(new, 8)
				local icon = entry.icon
				local light, dark = if icon then art(icon) else nil, if icon then art(`{icon}-dark`) else nil
				local picture = if light then image(new, light, 24, 24, 32, 32) else nil
				local label = text(new, entry.name, 36, if picture then 80 else 20, 0, 270, 80)
				local short = if icon and not picture then text(new, string.sub(entry.name, 1, 1), 36, 0, 0, 80, 80, { TextXAlignment = CENTER, TextTransparency = 1 }) else nil
				local tiny = false
				local function paint()
					local on = entry.name == picked
					new.BackgroundColor3, new.BackgroundTransparency = if on then BLUE else WHITE, if on then 0 else 0.75
					label.TextColor3 = if on then DARK else WHITE
					if picture then
						picture.Image = (if on then dark else light) or ""
						picture.ImageTransparency = if tiny and not on then 0.5 else 0
					end
				end
				table.insert(paints, paint)
				table.insert(resizes, function(small)
					tiny = small
					context.tween(new, TOOLS, { Size = UDim2.fromOffset(if small then 80 else 360, 80) })
					context.tween(label, TOOLS, { TextTransparency = if small then 1 else 0 })
					if short then
						context.tween(short, TOOLS, { TextTransparency = if small then 0 else 1 })
					end
					paint()
				end)
				paint()
				pressable(new, 8, function()
					picked = entry.name
					for _, other in paints do
						other()
					end
					entry.run()
				end)
			end
			into.CanvasPosition, into.CanvasSize = Vector2.zero, UDim2.fromOffset(0, 32 + #list * 100)
			return function(small)
				for _, resize in resizes do
					resize(small)
				end
			end
		end
		local shrink: (small: boolean) -> ()
		local function openParts(category: Avatar.Category?)
			inside = category ~= nil
			parts.Visible = inside
			-- the menu must not lie over them
			menu.Size = UDim2.fromOffset(if inside then 104 else 396, 680)
			shrink(inside)
			if category then
				local pages: { Entry } = {}
				for _, one in category.pages do
					table.insert(pages, { name = one.name, run = function()
						show(one)
					end })
				end
				entries(parts, pages, category.pages[1].name)
			end
			context.focus(if inside then parts else menu)
		end
		local all: { Entry } = {}
		for _, category in Avatar.Categories do
			table.insert(all, {
				name = category.name,
				icon = category.icon,
				run = function()
					play("Open")
					openParts(if #category.pages > 1 then category else nil)
					show(category.pages[1])
				end,
			})
		end
		shrink = entries(menu, all, Avatar.Categories[1].name)
		parts.Visible = false
		local viewText: TextLabel
		local function setWhole(on: boolean)
			whole = on
			viewText.Text = if on then "Return to edit" else "Full View"
			aim(CAMERA)
			if shadow then
				context.tween(shadow, TOOLS, { ImageTransparency = if on then 1 else 0 })
			end
			for side, away in AWAY do
				side.Visible = true
				context.tween(side, TOOLS, { Position = UDim2.fromOffset(if on then away else 0, 0) }).Completed:Connect(function()
					side.Visible = not whole -- else a gamepad finds what is in it
				end)
			end
		end
		screen.back = function()
			if whole then
				setWhole(false)
				return true
			elseif inside then
				openParts(nil)
				return true
			end
			return false
		end

		-- the buttons at the bottom
		local function low(name: string, icon: string, x: number, wide: number, run: () -> ()): TextLabel
			local new = button(page, name, x, 937, wide, 83)
			new.BackgroundTransparency = 1
			local picture = art(icon)
			if picture then
				image(new, picture, 0, 0, 83, 83)
			end
			local label = text(new, name, 36, if picture then 99 else 0, 0, if picture then wide - 99 else wide, 83, {
				TextXAlignment = if picture then Enum.TextXAlignment.Left else CENTER,
			})
			pressable(new, 8, run)
			return label
		end
		local rigText: TextLabel
		local function paintRig()
			rigText.Text = if rig == Enum.HumanoidRigType.R6 then "Switch to R15" else "Switch to R6"
		end
		rigText = low("Switch to R6", "button-select", 640, 300, function()
			if description then
				rig = if rig == Enum.HumanoidRigType.R6 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
				paintRig()
				change()
			end
		end)
		viewText = low("Full View", "button-r3", 1000, 280, function()
			setWhole(not whole)
		end)
		low("Save as outfit", "", LEFT, 250, function()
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
		saveButton = action(page, "Save avatar", 1592, 36, 228, 72, PLAY, PLAY_HOT, save)
		saveButton.Name, saveButton.Visible = "Save", false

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
				text(cards, `{Games.Failed}\n{problem}`, 28, 16, 16, 494, 200, { TextColor3 = LIGHT, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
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
		local page = frame(screen.frame, 0, 0, Console.Size.X, Console.Size.Y, { Name = "Settings" })
		local x = LEFT
		local function box(name: string): (Frame, TextLabel)
			local new = filled(page, x, 278, 394, 612, WHITE, 0.75)
			text(new, name, 42, 0, 612 - 120, 394, 50, { TextXAlignment = CENTER })
			x += 394 + 40
			return new, text(new, "", 96, 0, 150, 394, 120, { Name = "Amount", TextXAlignment = CENTER })
		end
		if Scenery.Has("City") then
			local new, state = box("Moving background")
			local switch = button(new, "Moving background", 0, 0, 394, 612)
			switch.BackgroundTransparency = 1
			state.Name = "State"
			local function say()
				state.Text = if context.moving() then "On" else "Off"
			end
			say()
			pressable(switch, 0, function()
				context.setMoving(not context.moving())
				say()
				paintWorld()
			end, function(on)
				new.BackgroundTransparency = if on then 0.5 else 0.75
			end)
		end
		local function volume(name: string, get: () -> number, set: (percent: number) -> ())
			local new, amount = box(name)
			slider(new, name, 40, 330, 314, 0, 100, 5, get, set, function(percent)
				return if percent > 0 then `{percent}%` else "Off"
			end, amount)
		end
		if tune then
			volume("Music", context.music, context.setMusic)
		end
		if effects.Click then
			volume("Sounds", context.sounds, context.setSounds)
		end
		context.focus(page)
	end

	-- --- the first page ---
	local PAGES: { [string]: (page: Frame) -> () } = { Home = home, Avatar = avatarPage, Games = games, Friends = friendsPage }
	local hub = push()
	local slots: { [string]: Frame } = {} -- where the tabs are
	local tabOf: { [GuiObject]: string } = {}
	function go(tab: string)
		while #screens > 1 do
			screens[#screens].back = nil -- all of it at once
			back(true)
		end
		play("Page")
		currentTab = tab
		paintTabs()
		onTabsChanged = nil
		for _, one in hub.hints do
			local old = hub.frame:FindFirstChild(one.does)
			if old then
				old:Destroy()
			end
		end
		table.clear(hub.hints)
		clear(body)
		if tab == "Home" and (tune or Scenery.Has("City") or Scenery.File("ButtonPress.mp3")) then -- nothing to set without
			hint(hub, "ButtonX", "Settings", openSettings)
		end
		PAGES[tab](body)
		enter(body, hub.frame)
	end

	local logo = art("logo")
	if logo then
		image(hub.frame, logo, LEFT, 40, 232, 56)
	else
		text(hub.frame, "ROBLOX", 60, LEFT, 40, 400, 56, { Font = BOLD })
	end
	local paints: { () -> () } = {}
	local x = LEFT
	for _, name in Console.Tabs do
		local wide = measure(name, 60, THIN).X + 20
		local slot = frame(hub.frame, x, 158, wide, 64, { Name = "Tab" })
		slots[name] = slot
		local tab = button(slot, name, 0, 0, wide, 64)
		tab.Text, tab.Font, tab.TextSize, tab.BackgroundTransparency = name, THIN, 60, 1
		tabOf[tab] = name
		local light = filled(tab, 0, 55, wide, 4, BLUE)
		light.Name, light.Visible = "Light", false
		local hot = false
		local function paint()
			tab.TextColor3 = if name == currentTab or hot then WHITE else FAINT
		end
		table.insert(paints, paint)
		pressable(tab, 0, function()
			onTabs = false
			if name ~= currentTab then
				go(name)
			elseif onTabsChanged then
				onTabsChanged()
			end
			context.focus(body)
		end, function(on)
			hot, light.Visible = on, on
			paint()
		end, nil, true)
		x += wide + 30
	end
	function paintTabs()
		for _, paint in paints do
			paint()
		end
	end
	body = frame(hub.frame, 0, TOP, Console.Size.X, Console.Size.Y - TOP, { Name = "Page" })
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
			onTabs = false
			go(if tab == "Editor" then "Avatar" else tab)
			if tab == "Editor" then
				openEditor()
			end
		end,
		Step = function(by)
			if #screens > 1 then
				return -- those have no tabs
			end
			local at = table.find(Console.Tabs, currentTab) or 1
			local to = Console.Tabs[(at - 1 + by) % #Console.Tabs + 1]
			go(to)
			context.focus(slots[to])
		end,
		Back = function()
			return back()
		end,
		Hint = function(key)
			return screens[#screens].hints[key]
		end,
		Sound = play,
		Focused = function(object)
			local name, before = if object then tabOf[object] else nil, if lit then tabOf[lit] else nil
			if name and not before and name ~= currentTab and slots[currentTab] then
				context.focus(slots[currentTab]) -- from the page, it goes to the tab of that
				return
			end
			local paint = if lit then lights[lit] else nil
			if paint and lit ~= object then
				paint(false)
			end
			lit = object
			paint = if object then lights[object] else nil
			if paint then
				paint(true)
			end
			if object and onTabs ~= (name ~= nil) then
				onTabs = name ~= nil
				if onTabsChanged then
					onTabsChanged()
				end
			end
			if name and name ~= currentTab then
				go(name)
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
