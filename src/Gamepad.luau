--!strict
-- Moves a highlight over the panel's controls with a gamepad. Roblox's own navigation can't be used for this:
-- it only reaches PlayerGui, not gethui() or CoreGui.
local RunService = game:GetService("RunService")

local Config = require("./Config")

local Theme = Config.Theme

local Gamepad = {}

export type Item = {
	object: GuiObject,
	press: (() -> ())?,
	adjust: ((by: number) -> ())?, -- left and right change the value instead of moving
	release: (() -> ())?, -- after adjusting, when the direction is let go
	scroll: ScrollingFrame?, -- up and down scroll this first
	enabled: (() -> boolean)?,
}
export type Context = {
	drawer: GuiObject,
	ring: Frame,
	region: (object: GuiObject) -> string, -- "Header" | "Tabs" | "Search" | "Body"
	reveal: (object: GuiObject) -> (),
	tabsBeside: () -> boolean, -- the tab bar is left or right of the page
	tabsAllowed: () -> boolean,
	covered: { [Instance]: GuiObject }, -- a control's slot -> the cover that shows while it is disabled
	changed: () -> (), -- started or stopped
	moved: () -> (), -- onto another control
}
export type Gamepad = {
	-- after: the control it comes after, for one that is made later than those below it. Else it is the last.
	Add: (item: Item, after: GuiObject?) -> (),
	Active: () -> boolean,
	-- quiet: without the highlight, until something moves it. Nothing is focused then, as nobody could see what
	Start: (quiet: boolean?) -> (),
	Stop: () -> (),
	Focus: (within: Instance?) -> (),
	Focused: () -> GuiObject?, -- the control it is on
	SetModal: (root: GuiObject?) -> (), -- while set, only the controls in it can be reached
	SetWindow: (root: GuiObject?) -> (), -- instead of the drawer. It shows itself which one has the focus
	Press: () -> (),
	Input: (key: Enum.KeyCode, held: boolean, position: Vector3) -> (),
}

function Gamepad.New(context: Context): Gamepad
	local items: { Item } = {}
	local focus: Item? = nil
	local modal: GuiObject? = nil
	local window: GuiObject? = nil
	local beneath: Item? = nil -- the focus to return to after a modal
	local focusAt = 1 -- its place in items, to find a neighbor once it is gone
	local connection: RBXScriptConnection? = nil
	local quiet = false
	local pad: { [string]: boolean } = {}
	local stick: string? = nil
	local direction: string? = nil
	local nextAt = 0
	local adjusted: Item? = nil

	local function usable(item: Item): boolean
		if context.region(item.object) == "Tabs" and not context.tabsAllowed() then
			return false
		end
		if item.enabled and not item.enabled() then
			return false
		end
		local at: Instance? = item.object
		local root = modal or window or context.drawer
		while at and at ~= root do
			local cover = context.covered[at]
			if not at:IsA("GuiObject") then
				return false -- outside root: the panel while a modal is up, or the other way around
			end
			if not at.Visible or (cover and cover.Visible) then
				return false
			end
			at = at.Parent
		end
		return at ~= nil
	end

	local function setFocus(item: Item)
		focus = item
		focusAt = table.find(items, item) or 1
		context.reveal(item.object)
		if not quiet then
			context.moved()
		end
	end

	-- Shows the highlight, if it wasn't there. Returns whether it did.
	local function wake(): boolean
		local was = quiet
		quiet = false
		local item = if was then focus else nil
		if item then
			setFocus(item)
		end
		return item ~= nil
	end

	-- The first usable control in the page, or inside an instance
	local function first(within: Instance?): Item?
		local fallback: Item? = nil
		for _, item in items do
			if usable(item) and (not within or item.object:IsDescendantOf(within)) then
				if context.region(item.object) == "Body" then
					return item
				end
				fallback = fallback or item
			end
		end
		return fallback
	end

	-- The focused control, or what took its place if it was hidden, disabled or removed: the closest one before it
	local function current(): Item?
		if not focus or usable(focus) then
			return focus
		end
		for index = table.find(items, focus) or math.min(focusAt, #items), 1, -1 do
			if usable(items[index]) then
				setFocus(items[index])
				return focus
			end
		end
		focus = first()
		return focus
	end

	local function letGo()
		local item = adjusted
		adjusted = nil
		if item and item.release then
			item.release()
		end
	end

	local function move(way: string)
		local from = current()
		if not from then
			local start = first()
			if start then
				setFocus(start)
			end
			return
		end
		local vertical, forward = way == "Up" or way == "Down", way == "Down" or way == "Right"
		if not vertical and from.adjust then
			adjusted = from
			from.adjust(if forward then 1 else -1)
			return
		end
		local frame = from.scroll
		if vertical and frame then
			local bottom = math.max(0, frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y)
			local y = frame.CanvasPosition.Y
			if (if forward then y < bottom - 1 else y > 1) then
				local step = frame.AbsoluteWindowSize.Y * (if forward then 0.4 else -0.4)
				frame.CanvasPosition = Vector2.new(0, math.clamp(y + step, 0, bottom))
				return
			end
		end

		-- a control's extent along the direction, then across it
		local function extent(item: Item): (number, number, number, number)
			local low = item.object.AbsolutePosition
			local high = low + item.object.AbsoluteSize
			if vertical then
				return low.Y, high.Y, low.X, high.X
			end
			return low.X, high.X, low.Y, high.Y
		end
		local near, far, low, high = extent(from)
		local region = context.region(from.object)
		local best: Item? = nil
		local bestScore = math.huge
		for _, item in items do
			if item == from or not usable(item) then
				continue
			end
			local itemNear, itemFar, itemLow, itemHigh = extent(item)
			local gap = if forward then itemNear - far else near - itemFar
			local aside = math.max(0, itemLow - high, low - itemHigh)
			local score = gap + 2 * aside -- being off to the side counts double
			local itemRegion = context.region(item.object)
			if itemRegion ~= region then
				local beside = context.tabsBeside()
				local allowed = if vertical
					then not (beside and itemRegion == "Tabs")
					else beside and (region == "Tabs" or itemRegion == "Tabs") and (region == "Body" or itemRegion == "Body")
				if not allowed then
					continue
				end
				score += 1e6 -- its own part of the panel first; rows scrolled out of sight can lie over the header
			elseif not vertical and aside > 0 then
				continue
			end
			if gap >= -2 and score < bestScore then
				best, bestScore = item, score
			end
		end
		if best then
			setFocus(best)
		end
	end

	local function step()
		local held: string? = stick
		for way, down in pad do
			if down then
				held = way
			end
		end
		if held ~= direction then
			direction = held
			letGo()
			if held then
				nextAt = os.clock() + Theme.PadDelay
				if not wake() then
					move(held)
				end
			end
		elseif held and os.clock() >= nextAt then
			nextAt = os.clock() + Theme.PadRepeat
			move(held)
		end

		local item = current()
		context.ring.Visible = item ~= nil and not quiet and (modal ~= nil or window == nil)
		if item then
			local root = modal or window or context.drawer
			-- a modal covers the screen, unscaled
			local scale = if modal then 1 else root.AbsoluteSize.X / math.max(1, root.Size.X.Offset)
			local at, size = item.object.AbsolutePosition - root.AbsolutePosition, item.object.AbsoluteSize
			context.ring.Position = UDim2.fromOffset(at.X / scale, at.Y / scale)
			context.ring.Size = UDim2.fromOffset(size.X / scale, size.Y / scale)
		end
	end

	return {
		Add = function(item, after)
			local place = #items + 1
			for index, other in if after then items else {} do
				if other.object == after then
					place = index + 1
				end
			end
			table.insert(items, place, item)
			item.object.Destroying:Connect(function()
				local index = table.find(items, item)
				if index then
					table.remove(items, index)
				end
			end)
		end,
		Active = function()
			return connection ~= nil
		end,
		Start = function(quietly)
			if not connection then
				quiet = quietly == true
				connection = RunService.RenderStepped:Connect(step)
				context.changed()
			end
		end,
		Stop = function()
			if connection then
				connection:Disconnect()
				connection = nil
				letGo()
				focus, stick, direction = nil, nil, nil
				quiet = false
				table.clear(pad)
				context.ring.Visible = false
				context.changed()
			end
		end,
		Focus = function(within)
			local item = first(within)
			if item then
				setFocus(item)
			end
		end,
		Focused = function()
			local item = if quiet then nil else focus and current()
			return if item then item.object else nil
		end,
		SetModal = function(root)
			if root and not modal then
				beneath = focus
			end
			modal = root
			context.ring.Parent = root or context.drawer
			if connection then
				focus = if root then first() else beneath
			end
			if not root then
				beneath = nil
			end
		end,
		SetWindow = function(root)
			if window ~= root then
				window = root
				if connection and not modal then
					focus = first()
					context.moved()
				end
			end
		end,
		Press = function()
			if wake() then
				return
			end
			local item = focus and current()
			if not item then
				item = first()
				if item then
					setFocus(item)
				end
			elseif item.press then
				task.spawn(item.press)
			end
		end,
		Input = function(key, held, position)
			local way = string.match(key.Name, "^DPad(%a+)$")
			if way then
				pad[way] = held
			else
				local x, y = position.X, position.Y
				if math.max(math.abs(x), math.abs(y)) < Theme.PadDeadzone then
					stick = nil
				elseif math.abs(x) > math.abs(y) then
					stick = if x > 0 then "Right" else "Left"
				else
					stick = if y > 0 then "Up" else "Down"
				end
			end
		end,
	}
end

return Gamepad
