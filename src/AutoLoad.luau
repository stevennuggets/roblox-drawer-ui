--!strict
-- Runs the script again after a teleport to another place or server. The executor keeps the code until then.
local Players = game:GetService("Players")

local AutoLoad = {}

-- nil if this executor can't
AutoLoad.Queue = (queue_on_teleport or queueonteleport) :: ((code: string) -> ())?

-- source: a link to the script, or code that runs it
local function codeFor(source: string): string
	local run = if string.find(source, "^https?://%S+$") then `loadstring(game:HttpGet("{source}"))()` else source
	return `if not game:IsLoaded() then game.Loaded:Wait() end\n{run}`
end

-- leaving: runs for every teleport, also without a source
function AutoLoad.Watch(source: string?, isOn: () -> boolean, leaving: () -> ()): RBXScriptConnection?
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local queued = false
	return player.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then
			return
		end
		leaving()
		-- Only now, and once: this fires several times, and what is queued can't be taken back
		if source and AutoLoad.Queue and not queued and isOn() then
			queued = true
			AutoLoad.Queue(codeFor(source))
		end
	end)
end

return AutoLoad
