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
type Worn = { hand: Enum.UserCFrame, size: number, at: CFrame }
local ON_HAND = CFrame.new(0, 0.5, -0.1) * CFrame.Angles(math.rad(-30), 0, 0)
local WORN: { [string]: Worn } = {
	LeftHand = { hand = Enum.UserCFrame.LeftHand, size = 0.4, at = ON_HAND },
	RightHand = { hand = Enum.UserCFrame.RightHand, size = 0.4, at = ON_HAND },
	LeftArm = {
		hand = Enum.UserCFrame.LeftHand,
		size = 0.3,
		at = CFrame.fromMatrix(Vector3.new(-0.2, 0, 0.45), -Vector3.zAxis, -Vector3.yAxis, -Vector3.xAxis),
	},
	RightArm = {
		hand = Enum.UserCFrame.RightHand,
		size = 0.3,
		at = CFrame.fromMatrix(Vector3.new(0.2, 0, 0.45), Vector3.zAxis, -Vector3.yAxis, Vector3.xAxis),
	},
}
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

	local function update(passed: number)
		local camera, gui = workspace.CurrentCamera, surface
		if not camera or not gui then
			return
		end
		gui.Parent = context.gui.Parent
		local head = VRService:GetUserCFrame(Enum.UserCFrame.Head)
		local solid = context.solid()
		local how = if solid then "Away" else context.how()
		local worn: Worn? = WORN[how]
		if worn and not VRService:GetUserCFrameEnabled(worn.hand) then
			how, worn = "View", nil -- that controller is off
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
		if worn or how == "View" then
			fixed = math.min(1, fixed + passed / SETTLE)
			at = at:Lerp(if worn then VRService:GetUserCFrame(worn.hand) * worn.at else ahead, fixed)
		else
			fixed = 0
		end
		place = at
		if worn then
			local look, slack = head.LookVector, if seen then SLACK else 0
			seen = (at.Position - head.Position).Unit:Dot(look) > LOOKED_AT - slack
				or at.LookVector:Dot(look) > PARALLEL - slack
		end
		gui.Enabled = context.gui.Enabled and (not worn or seen)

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
		board.CanQuery = solid and not typing
		local scale = camera.HeadScale
		local size = SIZE * scale * (if worn then 1 + (worn.size - 1) * fixed else 1)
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
