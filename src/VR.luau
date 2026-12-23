--!strict
-- What is different with a VR headset. Roblox shows every menu on one board that floats in front of the player, and its
-- laser works there like a mouse. The controllers send the buttons of a gamepad.
local GuiService = game:GetService("GuiService")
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

-- The player can fold the board away. Roblox's own script (VR/UserGui) brings it back once something is selected.
function VR.ShowBoard(object: GuiObject)
	if not VR.On() then
		return
	end
	local service = GuiService :: any
	pcall(function() -- not every executor may
		service.SelectedCoreObject = object
		task.delay(0.1, function()
			if service.SelectedCoreObject == object then
				service.SelectedCoreObject = nil
			end
		end)
	end)
end

return VR
