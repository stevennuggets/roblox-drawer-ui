--!strict
-- What is different with a VR headset. Roblox shows every menu on one board that floats in front of the player, and its
-- laser works there like a mouse. The controllers send the buttons of a gamepad.
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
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

-- The player can fold the board away, with everything on it
export type Board = {
	Folded: () -> boolean,
	Show: (object: GuiObject) -> (), -- brings it back. object: any on it
	Connections: { RBXScriptConnection },
}

local LONG_PRESS = 1 -- seconds; that one does something else

function VR.Board(changed: () -> ()): Board
	local folded = false
	local told = false -- by Roblox. Else the menu button is all there is to go by.
	local pressedAt = 0
	local connections: { RBXScriptConnection } = {}
	local function set(value: boolean)
		if folded ~= value then
			folded = value
			changed()
		end
	end
	pcall(function() -- not every executor may
		local signal: RBXScriptSignal = (CoreGui :: any).UserGuiRenderingChanged
		table.insert(connections, signal:Connect(function(_: boolean, part: Instance?)
			told = true
			-- Also gone while Roblox's keyboard is up: the panel is still in use then
			set(part == nil and UserInputService:GetFocusedTextBox() == nil)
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

	return {
		Folded = function()
			return folded and VR.On()
		end,
		Show = function(object)
			if not VR.On() then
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
		Connections = connections,
	}
end

return VR
