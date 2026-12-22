--!strict
-- Shows and frees the mouse while a panel is open, also in games that hide it or lock it to the middle.
local UserInputService = game:GetService("UserInputService")

local Cursor = {}

local RULES: { { property: string, blocks: (value: any) -> boolean, free: any } } = {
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
			for _, rule in RULES do
				local function free()
					local value = input[rule.property]
					if rule.blocks(value) then
						games[rule.property] = value
						input[rule.property] = rule.free
					end
				end
				-- Many games set these again every frame
				table.insert(connections, UserInputService:GetPropertyChangedSignal(rule.property):Connect(free))
				free()
			end
		else
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			for property, value in games do
				input[property] = value
			end
			table.clear(games)
		end
	end
end

return Cursor
