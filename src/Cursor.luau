--!strict
-- Shows and frees the mouse while a panel is open, also in games that hide it or lock it to the middle.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Cursor = {}

type Rule = { of: any?, property: string, blocks: (value: any) -> boolean, free: any }
local RULES: { Rule } = {
	{
		-- Shows it whatever the game sets. Only executors may use this one.
		property = "OverrideMouseIconBehavior",
		blocks = function(value)
			return value == Enum.OverrideMouseIconBehavior.None -- not ForceHide: Roblox does that for a gamepad
		end,
		free = Enum.OverrideMouseIconBehavior.ForceShow,
	},
	{
		property = "MouseIconEnabled",
		blocks = function(value)
			return value == false
		end,
		free = true,
	},
	{
		property = "MouseIcon", -- a crosshair, or an empty picture
		blocks = function(value)
			return value ~= ""
		end,
		free = "",
	},
	{
		property = "MouseBehavior", -- not LockCurrentPosition: that is the camera turning with the right button
		blocks = function(value)
			return value == Enum.MouseBehavior.LockCenter
		end,
		free = Enum.MouseBehavior.Default,
	},
	{
		of = VRService,
		property = "LaserPointer", -- what one points with in VR
		blocks = function(value)
			return value == Enum.VRLaserPointerMode.Disabled
		end,
		free = Enum.VRLaserPointerMode.Pointer,
	},
}

-- Each window has its own. When one closes and gives the game's value back, another open one takes it over again.
function Cursor.New(): (hold: boolean) -> ()
	local input = UserInputService :: any
	local connections: { RBXScriptConnection } = {}
	local games: { [string]: any } = {} -- what the game last set, to give back

	return function(hold)
		if hold == (#connections > 0) then
			return
		end
		if hold then
			local function free(rule: Rule)
				local object = rule.of or input
				local value = object[rule.property]
				if rule.blocks(value) then
					games[rule.property] = value
					object[rule.property] = rule.free
				end
			end
			-- Many games set these again every frame, and MouseIconEnabled doesn't tell when it changes
			local function freeAll()
				for _, rule in RULES do
					pcall(free, rule) -- fails for what this script may not use
				end
			end
			table.insert(connections, RunService.RenderStepped:Connect(freeAll))
			table.insert(connections, UserInputService:GetPropertyChangedSignal("MouseBehavior"):Connect(freeAll))
			freeAll()
		else
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			for _, rule in RULES do
				local object, value = rule.of or input, games[rule.property]
				if value ~= nil and object[rule.property] == rule.free then -- else it was changed since
					object[rule.property] = value
				end
			end
			table.clear(games)
		end
	end
end

return Cursor
