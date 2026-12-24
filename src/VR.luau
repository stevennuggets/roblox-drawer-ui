--!strict
-- What is different with a VR headset. Roblox shows every menu on one board that floats in front of the player, and its
-- laser works there like a mouse. The controllers send the buttons of a gamepad. The player can fold that board away with
-- everything on it, so the panel, the overlays and the messages can also be on one of their own.
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local VR = {}

-- What they are on the controllers. A, B, X and Y have their names on them.
local NAMES: { [string]: string } = {
	ButtonL1 = "Left grip",
	ButtonR1 = "Right grip",
	ButtonL2 = "Left trigger",
	ButtonR2 = "Right trigger",
	ButtonL3 = "Left stick press",
	ButtonR3 = "Right stick press",
	DPad = "Left stick", -- moves over the controls too
}

function VR.On(): boolean
	return VRService.VREnabled
end

function VR.Name(button: string): string?
	return if VR.On() then NAMES[button] else nil
end

-- The buttons that open the panel. The controllers have no D-pad.
function VR.PadToggle(combo: string): string
	return if VR.On() and string.find(combo, "DPad", 1, true) then "ButtonL3+ButtonR3" else combo
end

export type Context = {
	gui: ScreenGui,
	root: Frame, -- what is in it, and goes to the board of its own
	solid: () -> boolean, -- there is something to click on that board
	how: () -> string, -- one of VR.Ways: where it is while there is not
	size: (key: string) -> number, -- HandSize or ArmSize, in percent of the board in front of the player
	resize: (key: string, percent: number?) -> (), -- nil: as it was at first
	hides: () -> boolean, -- on a hand or arm, it only shows while it is looked at
	worn: { [string]: { number } }, -- where the user put it, by way: position and orientation from the controller. Saved
	save: () -> (),
	dragging: () -> boolean,
	drag: (to: Vector3) -> (),
	changed: () -> (),
}
export type Board = {
	Folded: () -> boolean, -- Roblox's is, and all of it is on there
	Show: (object: GuiObject) -> (), -- brings Roblox's back. object: any on it
	Float: (on: boolean) -> (), -- in VR, use a board of its own
	Floats: () -> boolean,
	Front: () -> (), -- puts that one in front of the player
	Arrange: (on: boolean) -> (), -- if it goes on a hand or arm, it is there now, though the panel is open
	Grip: () -> string?, -- while it is there: the button of the other hand, which can grab it
	Grab: (on: boolean) -> (),
	Grow: (by: number) -> (), -- percent
	Reset: () -> (), -- its place and size on that hand or arm
	At: (input: InputObject) -> Vector3, -- where it is, as AbsolutePosition counts
	Destroy: () -> (),
}

local LONG_PRESS = 1 -- seconds; that one does something else

-- The board of its own, in studs as the player's own size makes them. Roblox's is 2.66 x 2, at 2.5: this is just in front.
local SIZE = Vector2.new(2.5, 1.875)
local DISTANCE = 2.3
local PIXELS = Vector2.new(1024, 768)
local THICK = 0.05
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

-- There, it only shows while one looks right at it, or it is mostly parallel to the view. As cosines of the angles.
local LOOKED_AT = 0.9 -- 26 degrees: a glance at the hand takes in the wrist
local PARALLEL = 0.8 -- 37 degrees
local SLACK = 0.05 -- that much more to go away again, or it would flicker at the edge

-- While there is something to point at, it is always "Away"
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

function VR.Board(context: Context): Board
	local folded = false
	local told = false -- by Roblox. Else the menu button is all there is to go by.
	local pressedAt = 0
	local connections: { RBXScriptConnection } = {}
	local surface: SurfaceGui? = nil
	local part: Part? = nil
	local place: CFrame? = nil -- of the board, from where the headset's positions count from. It looks away from the player.
	local following = false
	local fixed = 0 -- 0 to 1: how far it is on its way to the view or the hand
	local spot: CFrame? = nil -- where it stays in the game
	local seen = false -- on a hand or arm: it is looked at
	local arranging = false
	local grabbed: CFrame? = nil -- where it is, from the hand that holds it
	local growing: number? = nil -- its size without rounding, while that changes
	local pointed = Vector3.zero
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

	-- What the laser points at. Roblox tells positions on the screen, which there is none of here.
	local function point(): Vector3
		if place then
			local hand = VRService:GetUserCFrame(VRService.GuiInputUserCFrame)
			local from, along = place:PointToObjectSpace(hand.Position), place:VectorToObjectSpace(hand.LookVector)
			if from.Z > 0 and along.Z < 0 then -- else it points away: stay where it was
				local hit = from - along * (from.Z / along.Z)
				pointed = Vector3.new((hit.X / SIZE.X + 0.5) * PIXELS.X, (0.5 - hit.Y / SIZE.Y) * PIXELS.Y, 0)
			end
		end
		return pointed
	end

	-- nil if it isn't for a hand or arm, or that controller is off
	local function wornNow(): Worn?
		local worn: Worn? = WORN[context.how()]
		return if surface and worn and VRService:GetUserCFrameEnabled(worn.hand) then worn else nil
	end
	-- From "at" to the middle of the board
	local function middle(worn: Worn): CFrame
		return CFrame.new(0, if worn.stands then SIZE.Y * context.size(worn.size) / 200 else 0, 0)
	end
	local function letGo()
		if grabbed then
			grabbed = nil
			context.save()
		end
	end

	local function update(passed: number)
		local camera, gui = workspace.CurrentCamera, surface
		if not camera or not gui then
			return
		end
		gui.Parent = context.gui.Parent
		local head = VRService:GetUserCFrame(Enum.UserCFrame.Head)
		local solid = context.solid()
		local how, worn = context.how(), wornNow()
		if solid and not (arranging and worn) then
			how, worn = "Away", nil
		elseif WORN[how] and not worn then
			how = "View"
		end
		if how == "Away" or how == "Front" or how == "World" then -- upright, whichever way the head is tilted
			local _, turn = head:ToOrientation()
			head = CFrame.new(head.Position) * CFrame.Angles(0, turn, 0)
		end
		local ahead = head * CFrame.new(0, 0, -DISTANCE)
		local at = place or ahead
		if how == "Smooth" then
			at = at:Lerp(ahead, 1 - math.exp(-6 * passed))
		elseif how == "Away" then
			local off = (at.Position - ahead.Position).Magnitude
			following = off > LAG or (following and off > 0.05)
			if following and not context.dragging() then
				at = at:Lerp(ahead, 1 - math.exp(-8 * passed))
			end
		end
		if worn and grabbed then
			at = VRService:GetUserCFrame(worn.other) * grabbed
			local offset = VRService:GetUserCFrame(worn.hand):ToObjectSpace(at) * middle(worn):Inverse()
			context.worn[how] = { offset.X, offset.Y, offset.Z, offset:ToOrientation() }
			fixed = 1
		elseif worn or how == "View" then
			fixed = math.min(1, fixed + passed / SETTLE)
			local to = ahead
			if worn then
				local kept = context.worn[how]
				local offset = if kept
					then CFrame.new(kept[1], kept[2], kept[3]) * CFrame.fromOrientation(kept[4], kept[5], kept[6])
					else worn.at
				to = VRService:GetUserCFrame(worn.hand) * offset * middle(worn)
			end
			at = at:Lerp(to, fixed)
		else
			fixed = 0
		end
		place = at
		if worn then
			local look, slack = head.LookVector, if seen then SLACK else 0
			seen = arranging
				or (at.Position - head.Position).Unit:Dot(look) > LOOKED_AT - slack
				or at.LookVector:Dot(look) > PARALLEL - slack
		end
		gui.Enabled = context.gui.Enabled and (not worn or seen or not context.hides())

		local board = part
		if not board or board.Parent ~= camera then -- the game may replace its camera, or clear it
			if board then
				board:Destroy()
			end
			local new = Instance.new("Part")
			new.Name = gui.Name
			new.Anchored, new.CanCollide, new.CanTouch, new.CastShadow = true, false, false, false
			new.Transparency = 1
			new.Parent = camera
			part, board, gui.Adornee = new, new, new
		end
		assert(board)
		local typing = UserInputService:GetFocusedTextBox() ~= nil
		-- The laser goes by what can be found by a ray, and so may the game's weapons
		board.CanQuery = solid and not worn and not typing
		local scale = camera.HeadScale
		local size = SIZE * scale * (if worn then 1 + (context.size(worn.size) / 100 - 1) * fixed else 1)
		board.Size = Vector3.new(size.X, size.Y, THICK)
		local origin = camera.CFrame
		if not camera.HeadLocked then -- the game adds the head's movements itself
			local real = VRService:GetUserCFrame(Enum.UserCFrame.Head)
			origin *= (real.Rotation + real.Position * scale):Inverse()
		end
		local now = origin * (at.Rotation + at.Position * scale)
		if how == "World" then
			now = spot or now
			spot = now
		else
			spot = nil
		end
		board.CFrame = now
			-- Out of sight while Roblox's keyboard is up, as Roblox does with its own board: the keyboard is behind it
			* CFrame.new(0, if typing then -1e4 else 0, -THICK / 2)
			* CFrame.Angles(0, math.pi, 0)
		if context.dragging() then
			local before = pointed
			if point() ~= before then
				context.drag(pointed)
			end
		end
	end

	local function float(on: boolean)
		on = on and VR.On()
		if on == (surface ~= nil) then
			return
		end
		if on then
			local new = Instance.new("SurfaceGui")
			new.Name = `{context.gui.Name}_VR`
			new.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			new.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			new.CanvasSize = PIXELS
			new.AlwaysOnTop = true
			new.ToolPunchThroughDistance = 1000 -- a click on it doesn't also use the tool in the player's hand
			new.Parent = context.gui.Parent
			surface, place, following = new, nil, false
			context.root.Parent = new
			-- After everything that moves the camera, or it would shake
			RunService:BindToRenderStep(step, Enum.RenderPriority.Last.Value + 1, update)
		else
			RunService:UnbindFromRenderStep(step)
			context.root.Parent = context.gui
			local oldGui, oldPart = surface, part
			surface, part = nil, nil
			if oldGui then
				oldGui:Destroy()
			end
			if oldPart then
				oldPart:Destroy()
			end
		end
		context.changed()
	end

	return {
		Folded = function()
			return folded and VR.On() and not surface
		end,
		Show = function(object)
			if not VR.On() or surface then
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
			return surface ~= nil
		end,
		Front = function()
			place = nil
		end,
		Arrange = function(on)
			arranging = on
			letGo()
			if not on then
				place = nil -- the panel is back, in front of the player
			end
		end,
		Grip = function()
			local worn = wornNow()
			return if worn then worn.grip else nil
		end,
		Grab = function(on)
			local worn = wornNow()
			letGo()
			growing = nil
			if on and place and worn and VRService:GetUserCFrameEnabled(worn.other) then
				grabbed = VRService:GetUserCFrame(worn.other):ToObjectSpace(place)
			end
		end,
		Grow = function(by)
			local worn = wornNow()
			if worn then
				local limit = VR.WornSize
				local new = math.clamp((growing or context.size(worn.size)) + by, limit.Min, limit.Max)
				growing = new
				context.resize(worn.size, new)
			end
		end,
		Reset = function()
			local worn = wornNow()
			if worn then
				grabbed, growing = nil, nil
				context.worn[context.how()] = nil
				context.resize(worn.size, nil)
				context.save()
			end
		end,
		At = function(input)
			return if surface then point() else input.Position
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
