--!strict
-- What is different with a VR headset. Roblox shows every menu on one board that floats in front of the player, and its
-- laser works there like a mouse. The controllers send the buttons of a gamepad. The player can fold that board away with
-- everything on it, so the panel and the messages can also be on one of their own. The overlays then have more of them:
-- one for each of VR.Ways that is in use, so that they don't go where the panel goes.
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Config = require("./Config")
local Dome = require("./Dome")

local VR = {}

-- What they are on the controllers. A, B, X and Y have their names on them.
VR.Names = {
	ButtonL1 = "Left grip",
	ButtonR1 = "Right grip",
	ButtonL2 = "Left trigger",
	ButtonR2 = "Right trigger",
	ButtonL3 = "Left stick press",
	ButtonR3 = "Right stick press",
	DPad = "Left stick", -- moves over the controls too
} :: { [string]: string }

function VR.On(): boolean
	return VRService.VREnabled
end

function VR.Name(button: string): string?
	return if VR.On() then VR.Names[button] else nil
end

-- The hand that a grip is of
function VR.HandOf(grip: Enum.KeyCode): Enum.UserCFrame
	return if grip == Enum.KeyCode.ButtonL1 then Enum.UserCFrame.LeftHand else Enum.UserCFrame.RightHand
end

-- The buttons that open the panel. The controllers have no D-pad.
function VR.PadToggle(combo: string): string
	return if VR.On() and string.find(combo, "DPad", 1, true) then "ButtonL3+ButtonR3" else combo
end

export type Context = {
	gui: ScreenGui,
	root: Frame, -- what is in it, and goes to the board of its own
	solid: () -> boolean, -- there is something to click on that board
	wide: () -> boolean, -- it is VR.Wide times as large, around the same middle: for a window, which can go past the root
	-- There is something at that point of the board of VR.Keyboard, of VR.Script, or of one that hangs on the panel. Else
	-- the laser goes on
	on: (way: string, at: Vector3) -> boolean,
	shows: (way: string) -> boolean, -- one that hangs on the panel
	window: (way: string?) -> (Vector2, Vector2), -- where the panel is on its board, and how large, in pixels
	covers: (at: Vector3) -> boolean, -- while it is, whether there is something at that point. Else the laser goes on
	how: () -> string, -- one of VR.Ways: where it is while there is not. That is for the messages.
	size: (key: string) -> number, -- HandSize or ArmSize, in percent of the board in front of the player
	resize: (key: string, percent: number?) -> (), -- nil: as it was at first
	-- On a hand or arm, it only shows while it is mostly parallel to the view. LookAngle: up to how many degrees off that
	-- is. LookDelay: for how many seconds it has to be, first
	look: { LookToShow: boolean, LookAngle: number, LookDelay: number, Dashboard: boolean, DashboardCurve: number },
	still: () -> boolean, -- without animations
	open: () -> boolean, -- the panel is
	-- Where the user put it, by way: position and orientation from the controller. "Panel": where the open panel is, from
	-- a player who looks straight at it. The other ways: from the head. VR.Left and VR.Right: its angles on the dome, see
	-- Dome.luau, from the panel's, as if the curve was 1; nil: right beside it. "Dome": how far away that is.
	-- VR.Bar: from the panel; nil: right below it. "Tilt" and a way: how the user tilted that one with Dashboard,
	-- and with VR.All: all of them as one piece, from the panel.
	-- VR.Keyboard: as the panel. Saved
	worn: { [string]: { number } },
	save: () -> (),
	dragging: () -> boolean,
	drag: (to: Vector3) -> (),
	changed: () -> (),
}
-- The panel opens or closes. at: from 0, closed, to 1
export type Motion = {
	seconds: number,
	run: (at: number) -> number?, -- draws it that far, and returns how large the board is then, if it grows too
	middle: () -> Vector2, -- where it grows from, in pixels
	done: () -> (),
}
export type Board = {
	Folded: () -> boolean, -- Roblox's is, and all of it is on there
	Show: (object: GuiObject) -> (), -- brings Roblox's back. object: any on it
	Float: (on: boolean) -> (), -- in VR, use a board of its own
	Floats: () -> boolean,
	Animate: (open: boolean, motion: Motion) -> (), -- only with a board of its own
	Front: () -> (), -- puts that one in front of the player
	-- For the overlays that go one of VR.Ways. nil without boards of its own: they are with the panel then
	Layer: (way: string) -> Frame?,
	Arrange: (on: boolean) -> (), -- they are being moved: all of them show, for the laser too
	-- Where the laser, or that hand, points at on that board or the panel's, and how far away that is
	Aim: (way: string?, hand: Enum.UserCFrame?) -> (Vector3?, number),
	Grip: (way: string) -> string?, -- the button of the hand that can grab that board
	Grab: (way: string, on: boolean) -> (),
	Grow: (way: string, by: number) -> (), -- percent. While it is grabbed, one that isn't on a hand or arm comes nearer
	Reset: (way: string) -> (), -- its place, and its size on a hand or arm. VR.Panel: back above the bar
	Again: (way: string) -> (), -- it goes in front of where the player looks now, as the user put it
	-- A hand holds all of it, to move it. Then it stays there. hand: nil for the one with the laser. way: nil for the
	-- panel, or a window beside it, VR.Keyboard, VR.Script, or VR.All of them. With Dashboard, they move over the dome one by one, and snap to each other
	Hold: (on: boolean, hand: Enum.UserCFrame?, way: string?) -> (),
	Held: () -> boolean,
	-- Until it is nil: tells every frame what each hand points at on the panel's board, while both do
	Stretch: (move: ((left: Vector3, right: Vector3) -> ())?) -> (),
	Push: (stick: Enum.KeyCode, by: Vector3) -> (), -- while it does
	Home: () -> (), -- in front of the player again, and following when they look away
	At: (input: InputObject) -> Vector3, -- where it is, as AbsolutePosition counts
	Pointed: () -> string?, -- the way of the board that At is on. nil: the panel's
	Destroy: () -> (),
}

local AWAY = 0.35 -- studs; a window comes from that much farther away
local LONG_PRESS = 1 -- seconds; that one does something else

-- The board of its own, in studs as the player's own size makes them. Roblox's is 2.66 x 2, at 2.5: this is just in front.
local SIZE = Vector2.new(2.5, 1.875)
local DISTANCE = 2.3
local PIXELS = Vector2.new(1024, 768)
VR.Wide = 2
VR.Keyboard = "Keyboard" -- the way of the board for Keyboard.luau
-- The ways of the boards for Scripts.luau. They stay where they are put, until the next time
function VR.Script(index: number): string
	return `Script{index}`
end
local function scriptOf(way: string?): number?
	return if way then tonumber(string.match(way, "^Script(%d+)$")) else nil
end
-- In front of the panel and beside it: the first on the right, the next on the left, then further out
local function scriptAt(index: number): CFrame
	local turn = math.rad(40 + 30 * math.floor((index - 1) / 2)) * (if index % 2 == 1 then -1 else 1)
	return CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, -1.9)
end
-- Below the panel and nearer, leaning back to be looked down at
local KEYS_AT = CFrame.new(0, -0.8, -1.7) * CFrame.Angles(math.rad(-25), 0, 0)
-- Those for Dashboard.luau hang on the panel and go where it goes: a window on each side, and a bar below
VR.Left, VR.Right, VR.Bar = "SideLeft", "SideRight", "Bar"
VR.Panel, VR.All = "Panel", "All" -- no boards of these names: for Hold and Reset
local HANGS: { [string]: boolean } = { [VR.Left] = true, [VR.Right] = true, [VR.Bar] = true }
local CLOSEST = 1.2 -- studs from the player to the dome
local STILL = 0.046 -- studs; less was a click
local IN_FRONT = 0.9 -- how far away the keyboard is at most, compared with a window behind it
local IN_FACE = 0.5 -- studs; it doesn't get nearer than that for it
local FLAT = 0.02 -- the least curve: its middle has to be somewhere
local BEHIND = 0.05 -- the overlays are that much farther away than the panel, which has to be in front
local THICK = 0.05
local LOST = 10 -- farther away than this, what stays in the game comes back when the panel opens
local LAG = 1.6 -- how far from the middle of the view it may get before "Away" follows: about 40 degrees
local SETTLE = 0.25 -- seconds to get to the view or the hand
-- On a hand: above the controller, and leaning back. On an arm: on the back of the wrist, readable with the arm held
-- across the chest. A controller points along its -Z, with the thumb on its +Y, so the back of the left hand is its -X.
-- stands: "at" is the middle of its lower edge, so that a larger one doesn't reach down over the hand
type Worn = { hand: Enum.UserCFrame, other: Enum.UserCFrame, grip: string, size: string, stands: boolean, at: CFrame }
local LEFT, RIGHT = Enum.UserCFrame.LeftHand, Enum.UserCFrame.RightHand
local ON_HAND = CFrame.new(0, 0.175, 0.09) * CFrame.Angles(math.rad(-30), 0, 0)
local ON_LEFT_ARM = CFrame.fromMatrix(Vector3.new(-0.2, 0, 0.45), -Vector3.zAxis, -Vector3.yAxis, -Vector3.xAxis)
local ON_RIGHT_ARM = CFrame.fromMatrix(Vector3.new(0.2, 0, 0.45), Vector3.zAxis, -Vector3.yAxis, Vector3.xAxis)
local WORN: { [string]: Worn } = {
	LeftHand = { hand = LEFT, other = RIGHT, grip = "ButtonR1", size = "HandSize", stands = true, at = ON_HAND },
	RightHand = { hand = RIGHT, other = LEFT, grip = "ButtonL1", size = "HandSize", stands = true, at = ON_HAND },
	LeftArm = { hand = LEFT, other = RIGHT, grip = "ButtonR1", size = "ArmSize", stands = false, at = ON_LEFT_ARM },
	RightArm = { hand = RIGHT, other = LEFT, grip = "ButtonL1", size = "ArmSize", stands = false, at = ON_RIGHT_ARM },
}
VR.WornSize = { Min = 20, Max = 200, Increment = 5 } -- percent

-- HandSize or ArmSize, for a way that has one
function VR.SizeOf(way: string): string?
	local worn = WORN[way]
	return if worn then worn.size else nil
end

VR.Curve = { Min = 0, Max = 100, Increment = 5 } -- percent
VR.Dark = { Min = 0, Max = 100, Increment = 5 } -- percent
VR.LookAngle = { Min = 10, Max = 80, Increment = 5 } -- degrees
VR.LookDelay = { Min = 0, Max = 5, Increment = 0.25 } -- seconds
local SLACK = 5 -- degrees more to go away again, or it would flicker at the edge

-- Held by the laser it is as if on a stick: it turns with the hand. The sticks do the rest.
local NEAR, FAR = 0.8, 6 -- studs from the hand
local REACH = 2 -- studs a second
local LEAN = math.rad(70) -- a second
local LEANS = math.rad(60) -- at most, on the dome
local LEVEL = math.rad(10) -- turned to its side less than this, it is upright
local STEEP = 0.25 -- as the cosine: 75 degrees from the player. Its back shows nothing
local MOVED = 0.05 -- studs; less was a click

local function facing(at: CFrame, eyes: Vector3): number
	return (at.Position - eyes).Unit:Dot(at.LookVector)
end
local function numbersOf(at: CFrame): { number }
	return { at.X, at.Y, at.Z, at:ToOrientation() }
end
local function placeOf(numbers: { number }): CFrame
	return CFrame.new(numbers[1], numbers[2], numbers[3]) * CFrame.fromOrientation(numbers[4], numbers[5], numbers[6])
end

-- While there is something to point at, it is always "Away", or where the user put the panel
VR.Ways = {
	{ "View", "Fixed to your view" },
	{ "Smooth", "Glide after your view" },
	{ "Away", "Follow when you look away" },
	{ "Front", "Stay in front, don't follow your head" },
	{ "World", "Stay at one spot in the game" },
	{ "LeftHand", "On your left hand" },
	{ "RightHand", "On your right hand" },
	{ "LeftArm", "On your left arm, like a watch" },
	{ "RightArm", "On your right arm, like a watch" },
}

-- A board in the world, and what is on it
type Layer = {
	way: string?, -- nil: the panel's
	root: Frame,
	surface: SurfaceGui,
	fader: CanvasGroup, -- holds the root only while it fades, because it can blur text on low graphics settings
	dot: Frame, -- Roblox's own doesn't follow the laser there
	part: Part?,
	place: CFrame?, -- of the board, from where the headset's positions count from. It looks away from the player.
	rest: CFrame?, -- where it would be if it wasn't tilted, or for the keyboard, if no window was in its way
	stands: CFrame?, -- the board as it is drawn, from there
	size: number, -- 1: as large as the panel's
	factor: number, -- how many times more there is on it than PIXELS
	following: boolean,
	fixed: number, -- 0 to 1: how far it is on its way to the view or the hand
	spot: CFrame?, -- where it stays in the game
	seen: boolean, -- on a hand or arm: it is parallel to the view
	faced: number, -- for how many seconds it has been
	shown: number, -- 0 to 1: how far it has faded in there
	recall: boolean, -- if it is lost, it comes back
	grabbed: CFrame?, -- where it is, from the hand that holds it
}

function VR.Board(context: Context): Board
	local look = context.look
	local folded = false
	local told = false -- by Roblox. Else the menu button is all there is to go by.
	local pressedAt = 0
	local connections: { RBXScriptConnection } = {}
	local following: RBXScriptConnection? = nil
	local panel: Layer? = nil
	local layers: { [string]: Layer } = {} -- the overlays', by way
	local arranging = false
	local held: CFrame? = nil -- where the panel is, from the hand that holds it
	local heldOn: Layer? = nil -- or that is where the keyboard is
	local heldBy = RIGHT -- that hand
	local heldFrom = CFrame.identity -- where it was when that began
	-- bar: where VR.Bar stays, while only the panel moves
	-- whole: how all of them are tilted as one piece. The rest here is as if they weren't
	-- On the dome instead: hit is where the hand pointed at first, start where the window was. spots: of all of them, by way
	type Slide = { way: string, dome: Dome.Dome, eyes: CFrame, hit: Vector2, start: Vector2, spots: { [string]: Vector2 }, moved: boolean, turned: boolean, bar: CFrame?, whole: CFrame? }
	local slid: Slide? = nil
	local pushes: { [Enum.KeyCode]: Vector3 } = {}
	local stretch: ((left: Vector3, right: Vector3) -> ())? = nil
	local growing: number? = nil -- a size without rounding, while that changes
	local pointed = Vector3.zero
	local pointer: Layer? = nil -- the board that is on
	local motion: Motion? = nil
	local moved, opens = 0, false -- how far that is, and which way
	local step = `{context.gui.Name}/Board`

	local function set(value: boolean)
		if folded ~= value then
			folded = value
			context.changed()
		end
	end
	pcall(function() -- not every executor may
		local signal: RBXScriptSignal = (CoreGui :: any).UserGuiRenderingChanged
		table.insert(connections, signal:Connect(function(_: boolean, board: Instance?)
			told = true
			-- Also gone while Roblox's keyboard is up: the panel is still in use then
			set(board == nil and UserInputService:GetFocusedTextBox() == nil)
		end))
	end)
	table.insert(connections, UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonSelect then
			pressedAt = os.clock()
		elseif input.KeyCode == Enum.KeyCode.ButtonStart and VR.On() and not told then
			set(false) -- opens Roblox's own menu, which is on the board too
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonSelect and VR.On() and not told and os.clock() - pressedAt < LONG_PRESS then
			set(not folded)
		end
	end))

	-- In front of a player who looks at it from there
	local function before(head: CFrame, at: Vector3): CFrame
		local by = at - head.Position
		local _, turn = head:ToOrientation()
		if Vector2.new(by.X, by.Z).Magnitude > 0.1 then -- else it is right above or below
			turn = math.atan2(-by.X, -by.Z)
		end
		return CFrame.new(head.Position) * CFrame.Angles(0, turn, 0)
	end

	local function restOf(layer: Layer): CFrame?
		return layer.rest or layer.place
	end
	local STUD = SIZE.X / PIXELS.X -- of a pixel
	local function keptPanel(): CFrame -- from the player
		local kept: { number }? = context.worn.Panel
		return if kept then placeOf(kept) else CFrame.new(0, 0, -DISTANCE)
	end
	-- The one that the panel is on, turned to its middle
	local function domeOf(place: CFrame): Dome.Dome
		local size: { number }? = context.worn.Dome
		local curve = math.max(FLAT, look.DashboardCurve / 100)
		local radius = math.max(CLOSEST, if size then size[1] else keptPanel().Position.Magnitude) / curve
		return { frame = before(place * CFrame.new(0, 0, radius), place.Position), radius = radius, curve = curve }
	end
	-- The middle of the window from that of its board, and half of its size, in studs
	local function windowOn(factor: number, way: string?): (Vector2, Vector2)
		local from, large = context.window(way)
		return (from + large / 2 - PIXELS * factor / 2) * STUD, large / 2 * STUD
	end
	local function panelArea(dome: Dome.Dome, place: CFrame): Dome.Area
		local at, half = windowOn(if panel then panel.factor else 1)
		local function edge(x: number, y: number): Vector2
			return Dome.Angles(dome, place * Vector3.new(at.X + x * half.X, -at.Y + y * half.Y, 0))
		end
		local left, high, low = edge(-1, 0).X, edge(0, 1).Y, edge(0, -1).Y
		local wide, up = Dome.Turn(edge(1, 0).X - left) / 2, (high - low) / 2
		local size = Config.Theme.Size
		local under = (size.Mover * 2 + Config.Theme.Space.Small * 2 + size.Dashboard.Y) * STUD -- what moves it, and the bar with its own
		return { at = Vector2.new(left + wide, low + up), wide = wide, up = up, down = up + math.atan(under / dome.radius) }
	end
	local function sideArea(dome: Dome.Dome, at: Vector2, way: string): Dome.Area
		local _, half = windowOn(1, way)
		return Dome.Area(dome, at, half * 2, Config.Theme.Size.Mover * STUD)
	end
	-- Right beside the panel, where nobody moved it
	local function besidePanel(way: string, dome: Dome.Dome, place: CFrame): Vector2
		local main = panelArea(dome, place)
		return Dome.Beside(dome, sideArea(dome, main.at, way), main, if way == VR.Left then -1 else 1)
	end
	local function spotOf(way: string, dome: Dome.Dome, place: CFrame): Vector2
		local kept: { number }? = context.worn[way]
		return if kept
			then Dome.Angles(dome, place.Position) + Vector2.new(kept[1], kept[2]) * dome.curve
			else besidePanel(way, dome, place)
	end
	-- Where the bar is, right below the panel: past what moves that
	local function below(place: CFrame): CFrame
		local size = Config.Theme.Size
		local at, half = windowOn(if panel then panel.factor else 1)
		local under = size.Mover + Config.Theme.Space.Small + size.Dashboard.Y / 2
		return place * CFrame.new(at.X, -at.Y - half.Y - under * STUD, 0.05) * CFrame.Angles(math.rad(-15), 0, 0)
	end
	local function hang(way: string, place: CFrame): CFrame
		if way == VR.Bar then
			local kept: { number }? = context.worn[way]
			return if slid and slid.bar then slid.bar elseif kept then place * placeOf(kept) else below(place)
		elseif slid then
			return Dome.At(slid.dome, slid.spots[way])
		end
		local dome = domeOf(place)
		return Dome.At(dome, spotOf(way, dome, place))
	end

	-- What tilts all of them as one piece. place: where the panel would be without
	local function wholeOf(place: CFrame): CFrame?
		local kept: { number }? = context.worn[`Tilt{VR.All}`]
		return if slid then slid.whole elseif kept then place * placeOf(kept) * place:Inverse() else nil
	end
	-- The middle of a window, from that of its board
	local function middleOf(way: string): CFrame
		local at = if way == VR.Panel and panel then windowOn(panel.factor) else Vector2.zero
		return CFrame.new(at.X, -at.Y, 0)
	end
	-- One as the user tilted it, by itself and with the others
	local function tilted(way: string, rest: CFrame, whole: CFrame?): CFrame
		local own: { number }? = if way ~= VR.Bar then context.worn[`Tilt{way}`] else nil
		local around = middleOf(way)
		local at = if own then rest * around * placeOf(own) * around:Inverse() else rest
		return if whole then whole * at else at
	end

	-- Where a line meets a board, and how many times as long as "direction" it is until there
	local function meet(layer: Layer, start: Vector3, direction: Vector3): (Vector3?, number)
		local place = layer.place
		if place then
			local from, along = place:PointToObjectSpace(start), place:VectorToObjectSpace(direction)
			if from.Z > 0 and along.Z < 0 then -- else it points away
				local far = -from.Z / along.Z
				local hit = (from + along * far) / layer.size
				local middle = PIXELS * layer.factor / 2
				return Vector3.new(middle.X + hit.X / SIZE.X * PIXELS.X, middle.Y - hit.Y / SIZE.Y * PIXELS.Y, 0), far
			end
		end
		return nil, math.huge
	end
	-- What the laser points at, and how far away that is. Roblox tells positions on the screen, which there is none of here.
	local function aim(layer: Layer, by: Enum.UserCFrame?): (Vector3?, number)
		local hand = VRService:GetUserCFrame(by or VRService.GuiInputUserCFrame)
		return meet(layer, hand.Position, hand.LookVector)
	end
	-- How much nearer to the eyes the keyboard has to be, to be in front of the windows. As much smaller, it looks as before.
	-- Roblox draws the board last whose middle is the nearest, so that counts too.
	local function nearer(rest: CFrame, eyes: Vector3): number
		local half, best = Config.Theme.Size.Keyboard * STUD / 2, math.huge
		local function against(layer: Layer, covers: (at: Vector3) -> boolean)
			for x = -1, 1 do
				for y = -1, 1 do
					local at, far = meet(layer, eyes, rest * Vector3.new(x * half.X, y * half.Y, 0) - eyes)
					if at and layer.place and covers(at) then
						best = math.min(best, far, (layer.place.Position - eyes).Magnitude / (rest.Position - eyes).Magnitude)
					end
				end
			end
		end
		if panel and context.open() then
			local low, size = context.window()
			against(panel, function(at)
				return at.X >= low.X and at.Y >= low.Y and at.X <= low.X + size.X and at.Y <= low.Y + size.Y
			end)
		end
		for way, layer in layers do
			if HANGS[way] then
				against(layer, function(at)
					return context.on(way, at)
				end)
			end
		end
		return math.clamp(best * IN_FRONT, math.min(1, IN_FACE / (rest.Position - eyes).Magnitude), 1)
	end
	-- On the panel or a window beside it. What is dragged stays on the one it is on.
	local function point(): Vector3
		if panel then
			if not context.dragging() then
				pointer = panel
				for way, layer in layers do
					local at = if HANGS[way] or scriptOf(way) then aim(layer) else nil
					if at and context.on(way, at) and not (pointer and scriptOf(pointer.way)) then -- that is in front
						pointer = layer
					end
				end
			end
			pointed = aim(pointer or panel) or pointed
		end
		return pointed
	end

	-- nil if it isn't for a hand or arm, or that controller is off
	local function wornOf(way: string): Worn?
		local worn: Worn? = WORN[way]
		return if worn and VRService:GetUserCFrameEnabled(worn.hand) then worn else nil
	end
	-- The hand that can grab the board of a way
	local function grabber(way: string): Enum.UserCFrame
		local worn = wornOf(way)
		return if worn then worn.other else RIGHT
	end
	-- From "at" to the middle of the board
	local function middle(worn: Worn): CFrame
		return CFrame.new(0, if worn.stands then SIZE.Y * context.size(worn.size) / 200 else 0, 0)
	end
	local function letGo()
		growing = nil
		for _, layer in layers do
			if layer.grabbed then
				layer.grabbed = nil
				context.save()
			end
		end
	end
	local function recall()
		for _, layer in layers do
			layer.recall = true
		end
	end

	local function pushed(stick: Enum.KeyCode, passed: number): Vector3
		local push = pushes[stick] or Vector3.zero
		return if push.Magnitude < Config.Theme.PadDrift then Vector3.zero else push * passed
	end
	-- What the sticks do to the window that is held: how far it goes away, and how far it leans back and turns. The right one
	-- does either of the first two, for when the left one is off.
	local function steer(passed: number): (number, number, number)
		local left, right = pushed(Enum.KeyCode.Thumbstick1, passed), pushed(Enum.KeyCode.Thumbstick2, passed)
		local sideways = math.abs(right.X) > math.abs(right.Y)
		return if sideways then 0 else right.Y * REACH, (left.Y + if sideways then right.X else 0) * LEAN, left.X * LEAN
	end
	-- As if nothing was tilted: one that moves by itself stays under the laser
	local function handOn(way: string, whole: CFrame?, hand: CFrame): CFrame
		return if whole and way ~= VR.All then whole:Inverse() * hand else hand
	end
	-- Not so far that a window shows its back or is in the player's face
	local function lean(now: Slide, back: number, turn: number)
		local rest = Dome.At(now.dome, now.spots.Panel)
		local function places(): { [string]: CFrame }
			local all = { [VR.Panel] = tilted(VR.Panel, rest, now.whole), [VR.Bar] = tilted(VR.Bar, hang(VR.Bar, rest), now.whole) }
			for _, way in { VR.Left, VR.Right } do
				if context.shows(way) then
					all[way] = tilted(way, Dome.At(now.dome, now.spots[way]), now.whole)
				end
			end
			return all
		end
		local function further(angle: number, by: number): number
			return math.clamp(angle + by, math.min(-LEANS, angle), math.max(LEANS, angle))
		end
		local name = `Tilt{now.way}`
		local whole, own, was_ = now.whole, context.worn[name], places()
		if now.way == VR.All then
			local from = rest:Inverse() * (whole or CFrame.identity) * rest
			local x, y, z = from:ToOrientation()
			local to = CFrame.fromOrientation(further(x, -back), further(y, turn), z)
			local around = middleOf(VR.Panel).Position
			now.whole = rest * (to + (from * around - to * around)) * rest:Inverse()
		else
			local tilt: { number } = own or { 0, 0, 0, 0, 0, 0 }
			context.worn[name] = { 0, 0, 0, further(tilt[4], -back), further(tilt[5], turn), 0 }
		end
		local eyes = VRService:GetUserCFrame(Enum.UserCFrame.Head).Position
		for way, at in places() do
			local was = was_[way]
			local faces, far = facing(at, eyes), (at.Position - eyes).Magnitude
			if (faces < STEEP and faces < facing(was, eyes)) or (far < NEAR and far < (was.Position - eyes).Magnitude) then
				now.whole, context.worn[name] = whole, own
				return
			end
		end
	end
	-- Goes along with the laser over the dome. The right stick makes that larger or smaller, for all of them.
	local function slide(now: Slide, passed: number)
		local dome, hand = now.dome, VRService:GetUserCFrame(heldBy)
		local hit = Dome.Hit(dome, handOn(now.way, now.whole, hand))
		local by = Vector2.new(Dome.Turn(hit.X - now.hit.X), hit.Y - now.hit.Y)
		local push, back, turn = steer(passed)
		if back ~= 0 or turn ~= 0 then
			now.moved = true
			lean(now, back, turn)
		end
		if not now.moved and by.Magnitude * dome.radius < STILL and push == 0 then
			return
		end
		now.moved = true
		now.turned = now.turned or push ~= 0 or now.way == VR.Panel or now.way == VR.All
		if push ~= 0 then
			local from, radius = Dome.At(dome, now.spots.Panel), dome.radius
			Dome.Resize(dome, now.eyes.Position, math.clamp(dome.radius * dome.curve + push, CLOSEST, FAR))
			if now.whole then
				local eyes = CFrame.new(now.eyes.Position)
				local whole = eyes:Inverse() * now.whole * eyes
				now.whole = eyes * (whole.Rotation + whole.Position * (dome.radius / radius)) * eyes:Inverse()
			end
			now.hit = Dome.Hit(dome, handOn(now.way, now.whole, hand)) - by
			if now.bar then -- that isn't on it, but goes along
				now.bar = Dome.At(dome, now.spots.Panel) * from:ToObjectSpace(now.bar)
			end
		end
		local at = Vector2.new(now.start.X + by.X, Dome.Height(dome, now.start.Y + by.Y))
		if now.way == VR.All then
			local off, from = at - now.spots.Panel, Dome.At(dome, now.spots.Panel)
			for way, spot in now.spots do
				now.spots[way] = spot + off
			end
			if now.whole then
				local goes = Dome.At(dome, now.spots.Panel) * from:Inverse()
				now.whole = goes * now.whole * goes:Inverse()
			end
			return
		end
		local function area(way: string, spot: Vector2): Dome.Area
			return if way == "Panel" then panelArea(dome, Dome.At(dome, spot)) else sideArea(dome, spot, way)
		end
		local others = {}
		for way, spot in now.spots do
			if way ~= now.way and (way == "Panel" or context.shows(way)) then
				table.insert(others, area(way, spot))
			end
		end
		local own = area(now.way, at)
		now.spots[now.way] = at + Dome.SnapTo(dome, own, others) - own.at -- the panel can be off the middle of its board
		if now.bar then
			local under = below(Dome.At(dome, now.spots.Panel)).Position
			if (now.bar.Position - under).Magnitude < Dome.Snap then
				now.spots.Panel += Dome.Angles(dome, now.bar.Position) - Dome.Angles(dome, under)
			end
		end
	end
	-- hand: that holds the window
	local function newSlide(way: string, place: CFrame, hand: CFrame): Slide
		local dome = domeOf(place)
		local spots = { Panel = Dome.Angles(dome, place.Position) }
		for _, side in { VR.Left, VR.Right } do
			spots[side] = spotOf(side, dome, place)
		end
		local bar: Layer?, whole = layers[VR.Bar], wholeOf(place)
		return {
			way = way,
			dome = dome,
			eyes = place * keptPanel():Inverse(),
			hit = Dome.Hit(dome, handOn(way, whole, hand)),
			start = if way == VR.All then spots.Panel else spots[way],
			spots = spots,
			moved = false,
			turned = false,
			bar = if way == VR.Panel and bar then restOf(bar) else nil,
			whole = whole,
		}
	end
	-- Let go: keeps where they are, from the panel
	local function endSlide(now: Slide)
		slid = nil
		local main = panel
		local place = if main then restOf(main) else nil
		if not now.moved or not main or not place then
			return
		end
		if now.turned then
			place = Dome.At(now.dome, now.spots.Panel)
			main.place, main.rest = place, nil
			context.worn.Panel = numbersOf(before(now.eyes, place.Position):ToObjectSpace(place))
			context.worn.Dome = { now.dome.radius * now.dome.curve, 0, 0, 0, 0, 0 }
		end
		context.worn[`Tilt{VR.All}`] = if now.whole then numbersOf(place:Inverse() * now.whole * place) else nil :: any
		if now.bar then
			local off = (below(place).Position - now.bar.Position).Magnitude
			context.worn[VR.Bar] = if off < 0.03 then nil :: any else numbersOf(place:ToObjectSpace(now.bar))
		end
		local dome = domeOf(place)
		for _, way in { VR.Left, VR.Right } do
			if context.shows(way) then
				local off = now.spots[way] - now.spots.Panel
				off = Vector2.new(Dome.Turn(off.X), off.Y)
				local beside = besidePanel(way, dome, place) - Dome.Angles(dome, place.Position)
				local stays = (off - beside).Magnitude * dome.radius < 0.02 -- right beside it, also when the panel is resized
				off /= dome.curve
				context.worn[way] = if stays then nil :: any else { off.X, off.Y, 0, 0, 0, 0 }
			end
		end
		context.save()
	end

	-- Goes along with the laser. passed: seconds
	local function carry(from: CFrame, at: CFrame, head: CFrame, passed: number): CFrame
		local hand = VRService:GetUserCFrame(heldBy)
		local push, back, turn = steer(passed)
		local leaned = from * CFrame.Angles(-back, turn, 0)
		local faces = facing(hand * leaned, head.Position)
		if faces > STEEP or faces > facing(hand * from, head.Position) then
			from = leaned
		end
		local away = from.Position
		local reach = math.clamp(away.Magnitude + push, NEAR, FAR)
		from = from.Rotation + away.Unit * reach
		held = from
		local to = hand * from
		local up, turn, side = to:ToOrientation()
		if math.abs(side) < LEVEL then
			to = CFrame.new(to.Position) * CFrame.fromOrientation(up, turn, 0)
		end
		return at:Lerp(to, 1 - math.exp(-20 * passed)) -- a hand shakes
	end

	-- Where the headset's positions count from, in the game
	local function originOf(camera: Camera): CFrame
		if camera.HeadLocked then
			return camera.CFrame
		end
		local head = VRService:GetUserCFrame(Enum.UserCFrame.Head) -- the game adds its movements itself
		return camera.CFrame * (head.Rotation + head.Position * camera.HeadScale):Inverse()
	end
	-- Roblox finds out what a click hits before the next frame is drawn. A game may have moved its camera until then, for
	-- example to the gun, and the laser with it: then the boards go along, or the click would land next to the dot.
	local function follow()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local origin = originOf(camera)
		local function move(layer: Layer?)
			if layer and layer.part and layer.stands then
				layer.part.CFrame = origin * layer.stands
			end
		end
		move(panel)
		for _, layer in layers do
			move(layer)
		end
	end

	local function draw(layer: Layer, camera: Camera, passed: number)
		local gui = layer.surface
		gui.Parent = context.gui.Parent
		local isPanel = layer == panel
		local real = VRService:GetUserCFrame(Enum.UserCFrame.Head)
		local solid = isPanel and (context.solid() or motion ~= nil) -- it closes where it is
		local how = layer.way or context.how()
		local worn = wornOf(how)
		if solid then
			how, worn = "Away", nil
		elseif WORN[how] and not worn then
			how = "View"
		end
		local head = real
		local isKeyboard, hangs, script = how == VR.Keyboard, HANGS[how] == true, scriptOf(how)
		if isKeyboard or script or how == "Away" or how == "Front" or how == "World" then -- upright, whichever way the head is tilted
			local _, turn = head:ToOrientation()
			head = CFrame.new(head.Position) * CFrame.Angles(0, turn, 0)
		end
		local scale = camera.HeadScale
		local origin = originOf(camera)

		local kept: { number }? = context.worn[how]
		if solid then
			kept = if context.open() then context.worn.Panel else nil
		end
		local home = head * (if isKeyboard and not kept then KEYS_AT elseif script then scriptAt(script) elseif kept and not worn then placeOf(kept) else CFrame.new(0, 0, -DISTANCE - (if isPanel then 0 else BEHIND)))
		local at = layer.rest or layer.place or home
		if how == "World" and layer.spot then
			local from = origin:ToObjectSpace(layer.spot)
			at = from.Rotation + from.Position / scale
		else
			layer.spot = nil
		end
		if layer.recall then
			layer.recall = false
			if (how == "Front" or how == "World") and (at.Position - home.Position).Magnitude > (if how == "World" then LOST else LAG) then
				at, layer.spot = home, nil
			end
		end

		local grabbed = layer.grabbed
		if isPanel and slid then
			slide(slid, passed)
			at = if slid.turned then Dome.At(slid.dome, slid.spots.Panel) else at
		elseif held and layer == heldOn then
			at = carry(held, at, head, passed)
		elseif hangs and panel and panel.place then
			at = hang(how, restOf(panel) :: CFrame)
		elseif grabbed then
			at = VRService:GetUserCFrame(grabber(how)) * grabbed
			context.worn[how] = numbersOf(if worn
				then VRService:GetUserCFrame(worn.hand):ToObjectSpace(at) * middle(worn):Inverse()
				else head:ToObjectSpace(at))
			layer.fixed, layer.spot = 1, nil
		elseif how == "Smooth" then
			at = at:Lerp(home, 1 - math.exp(-6 * passed))
		elseif (how == "Away" or isKeyboard) and not ((solid or isKeyboard) and kept) and not (isPanel and motion) then
			local off = (at.Position - home.Position).Magnitude
			layer.following = off > LAG or (layer.following and off > 0.05)
			if layer.following and not (isPanel and context.dragging()) then
				at = at:Lerp(home, 1 - math.exp(-8 * passed))
			end
		end
		if how == "View" or worn then
			layer.fixed = math.min(1, layer.fixed + passed / SETTLE)
			if not grabbed then
				local to = home
				if worn then
					to = VRService:GetUserCFrame(worn.hand) * (if kept then placeOf(kept) else worn.at) * middle(worn)
				end
				at = at:Lerp(to, layer.fixed)
			end
		else
			layer.fixed = 0
		end
		if isKeyboard then
			local by, eyes = nearer(at, head.Position), head.Position
			layer.size = if layer.rest then layer.size + (by - layer.size) * (1 - math.exp(-12 * passed)) else by
			layer.rest = at
			at = at.Rotation + eyes + (at.Position - eyes) * layer.size
		else
			layer.size = if worn then 1 + (context.size(worn.size) / 100 - 1) * layer.fixed else 1
			local main = if solid then at elseif hangs and panel then restOf(panel) else nil
			if main and look.Dashboard and (hangs or motion or context.open()) then
				layer.rest = at
				at = tilted(if solid then VR.Panel else how, at, wholeOf(main))
			else
				layer.rest = nil
			end
		end
		layer.place = at
		if worn then
			local off = math.deg(math.acos(math.clamp(at.LookVector:Dot(head.LookVector), -1, 1)))
			layer.seen = off < look.LookAngle + (if layer.seen then SLACK else 0)
			layer.faced = if layer.seen then layer.faced + passed else 0
		end
		local waited = layer.shown > 0 or layer.faced >= look.LookDelay -- turned back while it fades out: no need to wait again
		local shows = not worn or (layer.seen and waited) or not look.LookToShow or (arranging and not isPanel)
		if hangs then
			shows = context.shows(how)
		end
		local by = if (worn or hangs) and not context.still() then math.min(passed, 1 / 30) / Config.Theme.BoardFades else 1
		layer.shown = math.clamp(layer.shown + (if shows then by else -by), 0, 1)
		gui.Enabled = context.gui.Enabled and layer.shown > 0
		layer.fader.GroupTransparency = 1 - layer.shown
		local holder: Instance = if layer.shown > 0 and layer.shown < 1 then layer.fader else gui
		if layer.root.Parent ~= holder then
			layer.root.Parent = holder
		end

		local board = layer.part
		if not board or board.Parent ~= camera then -- the game may replace its camera, or clear it
			if board then
				board:Destroy()
			end
			local new = Instance.new("Part")
			new.Name = gui.Name
			new.Anchored, new.CanCollide, new.CanTouch, new.CastShadow = true, false, false, false
			new.Transparency = 1
			new.Parent = camera
			layer.part, board, gui.Adornee = new, new, new
		end
		assert(board)
		-- The laser goes by what can be found by a ray, and so may the game's weapons
		board.CanQuery = if isPanel then context.solid() and not arranging else arranging or isKeyboard or hangs or script ~= nil
		local shown, large = at, layer.size
		if isPanel and motion then
			local part = motion.run(moved)
			if part then
				local from = motion.middle() / PIXELS
				local off = Vector3.new((from.X - 0.5) * SIZE.X, (0.5 - from.Y) * SIZE.Y, 0)
				shown *= CFrame.new(off * (1 - part)) * CFrame.new(0, 0, -AWAY * (1 - part))
				large *= math.max(part, 0.01)
			end
		end
		local factor = if (isPanel or how == VR.Left or how == VR.Right) and context.wide() then VR.Wide else 1
		if layer.factor ~= factor then
			layer.factor = factor
			gui.CanvasSize = PIXELS * factor
		end
		local size = SIZE * scale * large * factor
		board.Size = Vector3.new(size.X, size.Y, THICK)
		local now = origin * (shown.Rotation + shown.Position * scale)
		if how == "World" then
			layer.spot = now
		end
		board.CFrame = now * CFrame.new(0, 0, -THICK / 2) * CFrame.Angles(0, math.pi, 0)
		layer.stands = origin:ToObjectSpace(board.CFrame)
	end
	-- Roblox measures its laser at another time of the frame, when the camera can be somewhere else. Then it goes through
	-- the board, and its dot hangs somewhere behind, and shows through it. far: where the board is, in studs
	local hiddenDot: SurfaceGui? = nil
	local function stopLaser(far: number?)
		local hide = far ~= nil
		pcall(function() -- not every executor may
			local laser = if far then CoreGui:FindFirstChild("LaserPointerParabola") :: any else nil
			if laser and laser.Range > far then
				laser.Range = far
			end
		end)
		pcall(function()
			local camera = workspace.CurrentCamera
			local parts = if camera and hide then camera:FindFirstChild("VRCoreEffectParts") else nil
			local cursor = if parts then parts:FindFirstChild("Cursor") else nil
			local gui = if cursor then cursor:FindFirstChildOfClass("SurfaceGui") else nil
			if gui and gui.Enabled then
				gui.Enabled = false
				hiddenDot = gui
			elseif not hide and hiddenDot then
				hiddenDot.Enabled = true
				hiddenDot = nil
			end
		end)
	end

	local function endMotion()
		local ended = motion
		if ended then
			motion = nil
			ended.run(if opens then 1 else 0)
			ended.done()
		end
	end

	local function update(passed: number)
		local camera, main = workspace.CurrentCamera, panel
		if not camera or not main then
			return
		end
		if motion then
			-- Not by the clock: opening it can take longer than a frame, and that would skip most of it
			local by = math.min(passed, 1 / 30) / motion.seconds
			moved = math.clamp(moved + (if opens then by else -by), 0, 1)
			if moved == (if opens then 1 else 0) then
				endMotion()
			end
		end
		draw(main, camera, passed)
		for _, layer in layers do
			draw(layer, camera, passed)
		end
		-- The dot is on what the laser stops at. On all of them, if several are there: one could cover the other's.
		local hits: { [Layer]: number }, nearest = {}, math.huge
		-- The keyboard has it for itself, whatever is before or behind it
		local typing = layers[VR.Keyboard]
		local key = if typing and not context.dragging() then aim(typing) else nil
		local first = if key and context.on(VR.Keyboard, key) then typing else nil
		local function touch(layer: Layer)
			local at, far = aim(layer)
			local part, size = layer.part, PIXELS * layer.factor
			local past = layer == main and layer.factor > 1 and not (at and context.covers(at)) and not context.dragging()
			if part and (past or (first and layer ~= first) or (layer.way and (layer.way == VR.Keyboard or HANGS[layer.way] or scriptOf(layer.way)) and not (at and context.on(layer.way, at)))) then
				part.CanQuery = false -- next to a window, the keyboard or the bar it isn't in the way of the game
			end
			local stops = part ~= nil and part.CanQuery and layer.surface.Enabled
			if stops and at and at.X >= 0 and at.X <= size.X and at.Y >= 0 and at.Y <= size.Y then
				hits[layer], nearest = far, math.min(nearest, far)
				layer.dot.Position = UDim2.fromOffset(at.X, at.Y)
			end
			layer.dot.Visible = false
		end
		touch(main)
		for _, layer in layers do
			touch(layer)
		end
		for layer, far in hits do
			layer.dot.Visible = far < nearest + BEHIND
		end
		stopLaser(if nearest < math.huge then nearest * camera.HeadScale else nil)
		if stretch then
			local left, right = aim(main, LEFT), aim(main, RIGHT)
			if left and right then
				stretch(left, right)
			end
		end
		local before = pointed
		if point() ~= before and context.dragging() then -- always, so that a drag starts on the board it is on
			context.drag(pointed)
		end
	end

	local function newLayer(root: Frame, way: string?): Layer
		local new = Instance.new("SurfaceGui")
		new.Name = `{context.gui.Name}_VR{if way then `_{way}` else ""}`
		new.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		new.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		new.CanvasSize = PIXELS
		new.AlwaysOnTop = true
		new.ClipsDescendants = true -- the drawer slides in from its edge, not from next to it
		new.ToolPunchThroughDistance = 1000 -- a click on it doesn't also use the tool in the player's hand
		new.Parent = context.gui.Parent
		root.Parent = new
		local fader = Instance.new("CanvasGroup")
		fader.Name = "BoardFader"
		fader.Size = UDim2.fromScale(1, 1)
		fader.BackgroundTransparency = 1
		fader.Parent = new
		local dot, round, edge = Instance.new("Frame"), Instance.new("UICorner"), Instance.new("UIStroke")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = UDim2.fromOffset(Config.Theme.Size.Dot, Config.Theme.Size.Dot)
		dot.BackgroundColor3 = Color3.fromRGB(0, 220, 90)
		dot.BorderSizePixel = 0
		dot.ZIndex = 100
		dot.Visible = false
		round.CornerRadius = UDim.new(1, 0)
		edge.Thickness, edge.Color = 1.5, Color3.new() -- seen on any color
		round.Parent, edge.Parent, dot.Parent = dot, dot, new
		return {
			way = way,
			root = root,
			surface = new,
			fader = fader,
			dot = dot,
			part = nil,
			place = nil,
			rest = nil,
			size = 1,
			factor = 1,
			following = false,
			fixed = 0,
			spot = nil,
			seen = false,
			faced = 0,
			shown = 0,
			recall = false,
			grabbed = nil,
		}
	end
	local function remove(layer: Layer)
		layer.surface:Destroy()
		if layer.part then
			layer.part:Destroy()
		end
	end

	local function float(on: boolean)
		on = on and VR.On()
		if on == (panel ~= nil) then
			return
		end
		if on then
			local root, middle = context.root, Vector2.new(0.5, 0.5)
			root.Size, root.Position, root.AnchorPoint = UDim2.fromOffset(PIXELS.X, PIXELS.Y), UDim2.fromScale(0.5, 0.5), middle
			panel = newLayer(root, nil)
			-- After everything that moves the camera, or it would shake, and after Roblox's laser: it was done at 5000
			RunService:BindToRenderStep(step, 5000, update)
			following = RunService.Heartbeat:Connect(follow)
		else
			RunService:UnbindFromRenderStep(step)
			if following then
				following:Disconnect()
			end
			stopLaser(nil)
			endMotion()
			local root = context.root
			root.Size, root.Position, root.AnchorPoint = UDim2.fromScale(1, 1), UDim2.new(), Vector2.zero
			root.Parent = context.gui
			for way, layer in layers do
				for _, child in layer.root:GetChildren() do
					child.Parent = context.root -- until the overlays are laid out again
				end
				remove(layer)
				layers[way] = nil
			end
			if panel then
				remove(panel)
				panel, pointer = nil, nil
			end
		end
		context.changed()
	end

	return {
		Folded = function()
			return folded and VR.On() and not panel
		end,
		Show = function(object)
			if not VR.On() or panel then
				return
			end
			-- Roblox's own script (VR/UserGui) unfolds it once something is selected
			local service = GuiService :: any
			local ok = pcall(function() -- not every executor may
				service.SelectedCoreObject = object
				task.delay(0.1, function()
					if service.SelectedCoreObject == object then
						service.SelectedCoreObject = nil
					end
				end)
			end)
			if ok and not told then
				set(false)
			end
		end,
		Float = float,
		Floats = function()
			return panel ~= nil
		end,
		Animate = function(open, new)
			if not motion then
				moved = if open then 0 else 1 -- else it turns around where it is
			end
			motion, opens = new, open
			new.run(moved)
		end,
		Front = function()
			if panel then
				panel.place, panel.rest = nil, nil
			end
			recall()
		end,
		Layer = function(way)
			if not panel then
				return nil
			end
			local layer = layers[way]
			if not layer then
				local root = Instance.new("Frame")
				root.Name = "Root"
				root.Size = UDim2.fromScale(1, 1)
				root.BackgroundTransparency = 1
				layer = newLayer(root, way)
				layers[way] = layer
			end
			return layer.root
		end,
		Arrange = function(on)
			arranging = on
			letGo()
			recall()
		end,
		Aim = function(way, hand)
			local layer = if way then layers[way] else panel
			if layer then
				return aim(layer, hand)
			end
			return nil, math.huge
		end,
		Grip = function(way)
			if not panel or not VRService:GetUserCFrameEnabled(grabber(way)) then
				return nil
			end
			local worn = wornOf(way)
			return if worn then worn.grip else "ButtonR1"
		end,
		Grab = function(way, on)
			letGo()
			local layer, hand = layers[way], grabber(way)
			local at = if layer then layer.place else nil
			if on and at and VRService:GetUserCFrameEnabled(hand) then
				layer.grabbed = VRService:GetUserCFrame(hand):ToObjectSpace(at)
			end
		end,
		Grow = function(way, by)
			local worn, layer = wornOf(way), layers[way]
			local grabbed = if layer then layer.grabbed else nil
			if worn then
				local limit = VR.WornSize
				local new = math.clamp((growing or context.size(worn.size)) + by, limit.Min, limit.Max)
				growing = new
				context.resize(worn.size, new)
			elseif grabbed then
				local reach = math.clamp(grabbed.Position.Magnitude * (1 - by / 100), NEAR, FAR)
				layer.grabbed = grabbed.Rotation + grabbed.Position.Unit * reach
			end
		end,
		Reset = function(way)
			local bar: Layer? = layers[VR.Bar]
			context.worn[`Tilt{way}`] = nil
			if way == VR.Panel then
				local place = if panel then restOf(panel) else nil
				local under = if bar then restOf(bar) else nil
				if place and under and context.worn[VR.Bar] then
					local back = newSlide(way, place, CFrame.identity)
					back.spots.Panel += Dome.Angles(back.dome, under.Position) - Dome.Angles(back.dome, below(place).Position)
					back.moved, back.turned = true, true
					endSlide(back)
					context.worn[VR.Bar] = nil
				end
				context.save()
				return
			end
			local worn, layer = wornOf(way), layers[way]
			letGo()
			context.worn[way] = nil
			if worn then
				context.resize(worn.size, nil)
			elseif layer then
				layer.place, layer.spot, layer.rest = nil, nil, nil
			end
			context.save()
		end,
		Again = function(way)
			local layer = layers[way]
			if layer then
				layer.place, layer.rest = nil, nil
			end
		end,
		Hold = function(on, hand, way)
			if slid then
				endSlide(slid)
			end
			local alone = way == VR.Keyboard or scriptOf(way) ~= nil
			local layer = if not on then heldOn elseif way and alone then layers[way] else panel
			local at = if layer then layer.rest or layer.place else nil
			if on and at and context.look.Dashboard and not alone then
				table.clear(pushes)
				heldBy = hand or VRService.GuiInputUserCFrame
				slid = newSlide(way or VR.Panel, at, VRService:GetUserCFrame(heldBy))
			elseif on and at then
				table.clear(pushes)
				heldBy = hand or VRService.GuiInputUserCFrame
				held, heldFrom, heldOn = VRService:GetUserCFrame(heldBy):ToObjectSpace(at), at, layer
			elseif held then
				held, heldOn = nil, nil
				if at and ((at.Position - heldFrom.Position).Magnitude > MOVED or at.LookVector:Dot(heldFrom.LookVector) < 0.999) then
					if layer and scriptOf(layer.way) then
						return
					elseif layer == panel then
						context.worn.Dome = nil
					end
					context.worn[if layer == panel then "Panel" else VR.Keyboard] = numbersOf(before(VRService:GetUserCFrame(Enum.UserCFrame.Head), at.Position):ToObjectSpace(at))
					context.save()
				elseif layer and layer.rest then
					layer.rest = heldFrom
				elseif layer then
					layer.place = heldFrom
				end
			end
		end,
		Held = function()
			return held ~= nil or slid ~= nil
		end,
		Stretch = function(move)
			stretch = move
		end,
		Push = function(stick, by)
			pushes[stick] = by
		end,
		Home = function()
			context.worn.Panel, context.worn.Dome, context.worn[`Tilt{VR.All}`] = nil, nil, nil
			held, slid = nil, nil
			if panel then
				panel.place, panel.rest = nil, nil
			end
			context.save()
		end,
		At = function(input)
			return if panel then point() else input.Position
		end,
		Pointed = function()
			point()
			return if pointer then pointer.way else nil
		end,
		Destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			float(false)
		end,
	}
end

return VR
