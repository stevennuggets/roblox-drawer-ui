--!strict
-- What the panel tells and asks the user: toasts in the corner, and questions over the whole screen.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Builder = require("./Builder")
local Config = require("./Config")
local Gamepad = require("./Gamepad")

local Theme = Config.Theme

local Messages = {}

export type Context = {
	gui: ScreenGui,
	toasts: Frame,
	pad: Gamepad.Gamepad,
	look: { Scale: number, ReduceMotion: boolean },
	skin: (root: Instance) -> (),
	hoverBox: (box: TextButton) -> (lit: boolean) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	destroyed: () -> boolean,
	asks: () -> (), -- a question is about to show
	playSound: (effect: string, always: boolean?) -> (),
}
export type Messages = {
	Toast: (message: string, level: string?, seconds: number?) -> (),
	Confirm: (question: string) -> boolean, -- yields
	Asking: () -> boolean,
	Cancel: () -> boolean, -- answers no; false if there was no question
}

function Messages.New(context: Context): Messages
	local answer: ((value: boolean) -> ())? = nil -- of the question on screen
	local count = 0

	local function cancel(): boolean
		local asked = answer
		if asked then
			asked(false)
		end
		return asked ~= nil
	end

	return {
		Asking = function()
			return answer ~= nil
		end,
		Cancel = cancel,

		-- B, Escape and a click outside answer no, and so does a second question
		Confirm = function(question)
			cancel()
			if context.destroyed() then
				return false
			end
			context.asks()
			local ui = Builder.Dialog(question)
			ui.Scale.Scale = context.look.Scale / 100
			context.skin(ui.Root)
			ui.Root.Parent = context.gui
			local asker = coroutine.running()
			local function finish(value: boolean)
				context.playSound(if value then "Ok" else "Cancel")
				answer = nil
				context.pad.SetModal(nil)
				ui.Root:Destroy()
				task.spawn(asker, value)
			end
			answer = finish
			local function no()
				finish(false)
			end
			local function yes()
				finish(true)
			end
			ui.Root.Activated:Connect(no)
			ui.Cancel.Activated:Connect(no)
			ui.Ok.Activated:Connect(yes)
			context.pad.Add({ object = ui.Cancel, press = no }) -- first, so a gamepad starts on it: a double press must not confirm
			context.pad.Add({ object = ui.Ok, press = yes })
			context.hoverBox(ui.Cancel)
			context.hoverBox(ui.Ok)
			context.pad.SetModal(ui.Root)
			context.playSound("Message")
			return coroutine.yield()
		end,

		Toast = function(message, level, seconds)
			context.playSound(if level == "Warn" or level == "Error" then "Error" else "Message")
			local ui = Builder.Toast(message, Theme.Levels[level or "Info"] or Theme.Levels.Info)
			context.skin(ui.Button)
			local shown = context.toasts:GetChildren()
			if #shown > Theme.ToastMax then -- the list layout is a child too
				for _, child in shown do
					if child:IsA("TextButton") then
						child:Destroy() -- the oldest
						break
					end
				end
			end
			count += 1
			ui.Button.LayoutOrder = count
			ui.Button.Parent = context.toasts
			ui.Button.Activated:Connect(function()
				ui.Button:Destroy()
			end)
			local time = seconds or Theme.ToastTime
			ui.Bar.Visible = time > 0
			if time > 0 then
				-- The bar's shrinking is the timer, so it runs with reduced motion too, unseen. Hovering pauses it.
				local still = context.look.ReduceMotion or GuiService.ReducedMotionEnabled
				ui.Bar.BackgroundTransparency = if still then 1 else 0
				local timer = TweenService:Create(
					ui.Bar,
					TweenInfo.new(time, Enum.EasingStyle.Linear),
					{ Size = UDim2.new(0, 0, 0, Theme.Size.TabMark) }
				)
				timer.Completed:Connect(function(state)
					if state == Enum.PlaybackState.Completed then
						ui.Button:Destroy()
					end
				end)
				timer:Play()
				context.onHover(ui.Button, function(hot)
					if hot then
						timer:Pause()
					else
						timer:Play()
					end
				end)
			end
		end,
	}
end

return Messages
