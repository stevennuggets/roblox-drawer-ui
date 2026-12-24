--!strict
-- Moving, resizing, pinning and showing the overlays with a gamepad, while the panel is out of the way.
local RunService = game:GetService("RunService")

local Builder = require("./Builder")
local Config = require("./Config")
local Gamepad = require("./Gamepad")
local Icons = require("./Icons")
local Overlays = require("./Overlays")
local VR = require("./VR")

local Theme = Config.Theme

local Arrange = {}

export type Context = {
	gui: Frame,
	overlays: Overlays.Overlays,
	pad: Gamepad.Gamepad,
	look: { Scale: number },
	gamepad: boolean, -- the script allows one
	board: () -> VR.Board,
	setAside: (on: boolean) -> (), -- moves the panel out of the way
	skin: (root: Instance) -> (),
	icons: Icons.Icons,
	playSound: (effect: string, always: boolean?) -> (),
}
export type Arrange = {
	Active: () -> boolean,
	Ready: () -> boolean, -- there is something to arrange, and something to do it with
	Start: () -> (),
	Stop: () -> (),
	Input: (key: Enum.KeyCode, held: boolean, position: Vector3) -> (),
}

local WAYS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.DPadUp] = Vector2.new(0, -1),
	[Enum.KeyCode.DPadDown] = Vector2.new(0, 1),
	[Enum.KeyCode.DPadLeft] = Vector2.new(-1, 0),
	[Enum.KeyCode.DPadRight] = Vector2.new(1, 0),
}

function Arrange.New(context: Context): Arrange
	local overlays, pad = context.overlays, context.pad
	local at = 0 -- the picked one. It is picked again the next time
	local ui: Builder.Arrange? = nil
	local drawHints: (hints: { Icons.Hint }) -> boolean
	local connection: RBXScriptConnection? = nil
	local sticks: { [Enum.KeyCode]: Vector2 } = {}
	local way: Enum.KeyCode? = nil -- held on the D-pad
	local nextAt = 0
	-- Where it would be without snapping, and its size without rounding, while a stick is pushed
	local spot: Vector2? = nil
	local size: Vector2? = nil
	local holding = false -- all of it, on the player's hand or arm in VR, with the other hand

	local function picked(): Overlays.Entry
		return overlays.Entries[at]
	end

	local function draw()
		local bar = ui
		if not bar then
			return
		end
		local hints: { Icons.Hint } = {}
		local function hint(keys: string, does: string)
			table.insert(hints, { keys = keys, does = does })
		end
		local grip = context.board().Grip()
		if holding then
			bar.Title.Text = "Move your hand, then let go"
			hint("Thumbstick2", "Larger / smaller")
			hint("ButtonY", "Reset place and size")
			drawHints(hints)
			return
		end
		local entry = picked()
		local shown, pinned = entry.overlay.get("show"), entry.overlay.get("pin")
		local state = if not shown then "Hidden" elseif pinned then "Pinned" else "Shows with the menu"
		bar.Title.Text = `{entry.overlay.name}  ·  {at} of {#overlays.Entries}  ·  {state}`
		if grip then
			hint(grip, "Hold to move all of it")
		end
		if #overlays.Entries > 1 then
			hint(if not grip then "ButtonL1 / ButtonR1" elseif grip == "ButtonL1" then "ButtonR1" else "ButtonL1", "Next overlay")
		end
		hint("Thumbstick1", "Move")
		if not VR.On() then
			hint("DPad", "Move a bit")
		end
		hint("Thumbstick2", "Resize")
		hint("ButtonA", if pinned then "Unpin" else "Pin")
		hint("ButtonX", if shown then "Hide" else "Show")
		hint("ButtonY", "Reset place and size")
		hint("ButtonB", "Done")
		drawHints(hints)
	end

	local function pick(index: number)
		at = index
		spot, size, way = nil, nil, nil
		overlays.HideGuides()
		overlays.Peek(picked())
		draw()
	end

	-- How many pixels a stick asks for. A light push is slow, to be exact.
	local function pushed(key: Enum.KeyCode, seconds: number): Vector2?
		local push = sticks[key]
		if not push or push.Magnitude < Theme.PadDrift then
			return nil
		end
		return push * push.Magnitude * Theme.PadSpeed * seconds
	end
	local function clamp(point: Vector2): Vector2
		local room = context.gui.AbsoluteSize - picked().frame.AbsoluteSize
		return Vector2.new(math.clamp(point.X, 0, math.max(0, room.X)), math.clamp(point.Y, 0, math.max(0, room.Y)))
	end

	local function step(seconds: number)
		local bar = ui
		if not bar then
			return
		end
		local entry = picked()
		local growAll = if holding then pushed(Enum.KeyCode.Thumbstick2, seconds) else nil
		if growAll then
			context.board().Grow(-growAll.Y / 10) -- 70% a second
		end
		local move = if holding then nil else pushed(Enum.KeyCode.Thumbstick1, seconds)
		if move then
			local new = clamp((spot or entry.where()) + move)
			spot = new
			entry.move(new, true)
		elseif spot then
			spot = nil
			overlays.HideGuides()
		end

		local grow = if holding then nil else pushed(Enum.KeyCode.Thumbstick2, seconds)
		if grow then
			local taller = math.abs(grow.Y) > math.abs(grow.X) / 2 -- else its height goes on fitting the text
			local new = (size or entry.frame.AbsoluteSize) + Vector2.new(if math.abs(grow.X) > math.abs(grow.Y) / 2 then grow.X else 0, if taller then grow.Y else 0)
			local width, height = Config.OverlayNumbers.Width, Config.OverlayNumbers.Height
			new = Vector2.new(math.clamp(new.X, width.Min, width.Max), math.clamp(new.Y, height.Min, height.Max))
			size = new
			entry.resize(new.X, if taller then new.Y else nil, entry.where())
		else
			size = nil
		end

		if way and os.clock() >= nextAt then
			nextAt = os.clock() + Theme.PadRepeat
			entry.move(clamp(entry.where() + WAYS[way] * 4), false)
		end

		local from, length = entry.frame.AbsolutePosition - context.gui.AbsolutePosition, entry.frame.AbsoluteSize
		bar.Ring.Position, bar.Ring.Size = UDim2.fromOffset(from.X, from.Y), UDim2.fromOffset(length.X, length.Y)
		-- At the other end of the screen, so that it never lies over the overlay
		local above = from.Y + length.Y / 2 > context.gui.AbsoluteSize.Y / 2
		bar.Bar.AnchorPoint = Vector2.new(0.5, if above then 0 else 1)
		bar.Bar.Position = UDim2.new(0.5, 0, if above then 0 else 1, if above then Theme.Size.ToastMargin else -Theme.Size.ToastMargin)
	end

	local function stop()
		local bar = ui
		if not bar then
			return
		end
		ui = nil
		if connection then
			connection:Disconnect()
			connection = nil
		end
		overlays.HideGuides()
		overlays.Peek(nil)
		holding = false
		context.board().Arrange(false)
		context.setAside(false)
		pad.SetModal(nil) -- before the bar goes: the panel's highlight is in it
		bar.Bar:Destroy()
		bar.Ring:Destroy()
	end

	-- In VR, the laser can start it: the controllers are there anyway
	local function ready(): boolean
		return #overlays.Entries > 0 and (pad.Active() or (VR.On() and context.gamepad))
	end

	return {
		Active = function()
			return ui ~= nil
		end,
		Ready = ready,
		Start = function()
			if ui or not ready() then
				return
			end
			pad.Start()
			local bar = Builder.Arrange()
			ui = bar
			drawHints = context.icons.Row(bar.Hints, Theme.Size.HintPicture)
			bar.Scale.Scale = context.look.Scale / 100
			context.skin(bar.Bar)
			context.skin(bar.Ring)
			bar.Bar.Parent, bar.Ring.Parent = context.gui, context.gui
			table.clear(sticks)
			context.setAside(true)
			context.board().Arrange(true)
			pad.SetModal(bar.Bar) -- nothing in it can be reached, so the panel's highlight waits
			local first = math.max(at, 1)
			for index, entry in if at == 0 then overlays.Entries else {} do
				if entry.visible() then
					first = index
					break
				end
			end
			pick(first)
			step(0)
			connection = RunService.RenderStepped:Connect(step)
		end,
		Stop = stop,
		Input = function(key, held, position)
			if key == Enum.KeyCode.Thumbstick1 or key == Enum.KeyCode.Thumbstick2 then
				sticks[key] = Vector2.new(position.X, -position.Y)
				return
			elseif holding or (held and key.Name == context.board().Grip()) then
				if held and key == Enum.KeyCode.ButtonY then
					context.playSound("Click")
					context.board().Reset()
				elseif key.Name == "ButtonL1" or key.Name == "ButtonR1" then
					holding = held
					context.board().Grab(held)
				end
				draw()
				return
			elseif not held then
				if way == key then
					way = nil
				end
				return
			end
			local overlay = picked().overlay
			if WAYS[key] then
				way, nextAt = key, os.clock() + Theme.PadDelay
				picked().move(clamp(picked().where() + WAYS[key]), false)
			elseif key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1 then
				context.playSound("Hover")
				pick((at - 1 + (if key == Enum.KeyCode.ButtonL1 then -1 else 1)) % #overlays.Entries + 1)
			elseif key == Enum.KeyCode.ButtonA or key == Enum.KeyCode.ButtonX then
				local what = if key == Enum.KeyCode.ButtonA then "pin" else "show"
				local on = not overlay.get(what)
				context.playSound(if on then "On" else "Off")
				overlay.set(what, on)
				draw()
			elseif key == Enum.KeyCode.ButtonY then
				context.playSound("Click")
				picked().reset()
			elseif key == Enum.KeyCode.ButtonB then
				context.playSound("Click")
				stop()
			end
		end,
	}
end

return Arrange
