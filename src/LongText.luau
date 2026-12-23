--!strict
-- Text that is cut off: after resting on it for a second, it fades out and comes back sliding by, in full.
local WAIT = 1 -- before it fades out, and at the end of the text
local FADE = 0.3
local SPEED = 40 -- pixels per second

local LongText = {}

export type Context = {
	tween: (instance: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween,
	skin: (root: Instance) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	outline: () -> number, -- the transparency of a text's outline
}
export type LongText = {
	Watch: (text: TextLabel | TextButton, over: GuiObject) -> (), -- over: what the mouse or the gamepad has to be on
	Focus: (object: GuiObject?) -> (), -- what a gamepad is on now
}

function LongText.New(context: Context): LongText
	type Item = {
		text: any,
		over: GuiObject,
		mouse: boolean,
		pad: boolean,
		plain: string?, -- what it says, while something is on it
		thread: thread?,
		sliding: Frame?,
		changes: { RBXScriptConnection },
	}
	local items: { [Instance]: Item } = {}

	local function plainOf(text: any): string
		return if text.RichText then text.ContentText else text.Text -- each letter may have its own color
	end
	local function fade(text: any, to: number, seconds: number)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Linear)
		local outline, faded = text:FindFirstChild("TextOutline"), math.max(to, context.outline())
		if seconds == 0 then -- the tween would only do it in the next frame. It still ends one that is going on.
			text.TextTransparency = to
			if outline then
				outline.Transparency = faded
			end
		end
		context.tween(text, info, { TextTransparency = to })
		if outline then
			context.tween(outline, info, { Transparency = faded })
		end
	end

	-- The whole text on one line, in a frame that cuts off what is outside
	local function copyOf(text: any): (Frame, TextLabel)
		local frame, label = Instance.new("Frame"), Instance.new("TextLabel")
		frame.Name = "Sliding"
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 1)
		frame.ClipsDescendants = true
		label.Name = "Whole"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0, 1)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Font = text.Font
		label.TextSize = text.TextSize
		label.Text = plainOf(text)
		label:SetAttribute("TextColor3", text:GetAttribute("TextColor3"))
		label.Parent = frame
		context.skin(frame)
		fade(label, 1, 0)
		frame.Parent = text
		return frame, label
	end

	local function run(item: Item)
		while true do
			task.wait(WAIT)
			local frame, label = copyOf(item.text)
			item.sliding = frame
			task.wait() -- until it has its size
			local room = math.max(1, frame.AbsoluteSize.X)
			local hidden = label.AbsoluteSize.X - room
			if hidden <= 1 then
				frame:Destroy()
				item.sliding, item.thread = nil, nil
				return
			end
			fade(item.text, 1, FADE)
			task.wait(FADE)
			fade(label, 0, FADE)
			local time = math.max(1, hidden / SPEED)
			-- in parts of the room, as pixels would depend on the panel's scale
			context.tween(label, TweenInfo.new(time, Enum.EasingStyle.Linear), { Position = UDim2.fromScale(-hidden / room, 0) })
			task.wait(time + WAIT)
			fade(label, 1, FADE)
			task.wait(FADE)
			frame:Destroy()
			item.sliding = nil
			fade(item.text, 0, FADE)
		end
	end

	local function stop(item: Item)
		if item.thread then
			task.cancel(item.thread)
			item.thread = nil
		end
		if item.sliding then
			item.sliding:Destroy()
			item.sliding = nil
			fade(item.text, 0, 0)
		end
		for _, change in item.changes do
			change:Disconnect()
		end
		table.clear(item.changes)
		item.plain = nil
	end
	local function start(item: Item)
		local text = item.text
		local function again()
			stop(item)
			start(item)
		end
		item.plain = plainOf(text)
		item.changes = {
			text:GetPropertyChangedSignal("Text"):Connect(function()
				if plainOf(text) ~= item.plain then -- a rainbow writes it again and again
					again()
				end
			end),
			text:GetAttributeChangedSignal("TextColor3"):Connect(again),
		}
		item.thread = task.spawn(run, item)
	end
	local function update(item: Item)
		local hot = item.mouse or item.pad
		if hot and not item.plain then
			start(item)
		elseif not hot and item.plain then
			stop(item)
		end
	end

	return {
		Watch = function(text, over)
			local item: Item = { text = text, over = over, mouse = false, pad = false, changes = {} }
			items[text] = item
			context.onHover(over, function(hot)
				if items[text] then
					item.mouse = hot
					update(item)
				end
			end)
			text.Destroying:Connect(function()
				items[text] = nil
				stop(item)
			end)
		end,
		Focus = function(object)
			for _, item in items do
				item.pad = object ~= nil and (object == item.over or object:IsDescendantOf(item.over))
				update(item)
			end
		end,
	}
end

return LongText
