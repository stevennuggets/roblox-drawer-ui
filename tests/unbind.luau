-- Removing a gamepad shortcut with Y: lune run tests/unbind
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input = h.env, h.root, h.bound, h.input
local is = h.is
local Enum, V3 = roblox.Enum, roblox.Vector3
local Result = Enum.ContextActionResult

h.test(function()
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "u", Store = DrawerUI.FileStore("u") })
		local T = W:AddTab({ Name = "Main" })
		T:AddKeybind({ Name = "k", Default = "T", Pad = "ButtonY", Flag = "k", Pressed = function() getgenv().runs = (getgenv().runs or 0) + 1 end })
		T:AddToggle({ Name = "t" })
		W:AddSettingsTab() return W]])()
	local screen = root:find("DrawerUI_u")
	W:Open()
	task.wait(0.05)
	-- as Roblox sends it: to the panel's actions, the newest first, then to everyone
	local function send(state, name)
		local code = Enum.KeyCode[name]
		local event = { KeyCode = code, UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero }
		input.held[code] = state == "Begin"
		local result = Result.Pass
		for _, action in { "Record", "Panel" } do
			local entry = bound[`DrawerUI/u/{action}`]
			if entry and table.find(entry.keys, code) and result == Result.Pass then
				result = entry.fn("", Enum.UserInputState[state], event) or Result.Sink
			end
		end
		input[if state == "Begin" then "InputBegan" else "InputEnded"]:Fire(event, result == Result.Sink)
		return result.Name
	end
	local function tap(name)
		local down = send("Begin", name)
		h.frame:Fire(0.01)
		local up = send("End", name)
		h.frame:Fire(0.01)
		task.wait(0.05)
		return `{down} {up}`
	end
	local function hint() return string.find(h.hintsIn(screen:find("Hints")), "Y Remove", 1, true) ~= nil end
	local function runs() local n = h.genv.runs or 0 h.genv.runs = 0 return n end
	is(tap("ButtonY"), "Pass Pass", "with the mouse, Y is the game's")
	is(runs(), 1, "and the script's shortcut")
	tap("ButtonL1") tap("ButtonR1") -- onto the first control of Main
	is(hint(), true, `the bar says so: {h.hintsIn(screen:find("Hints"))}`)

	-- choosing: Y is a button like the others
	tap("ButtonA")
	is(`{screen:find("k"):find("Key").Text} {hint()}`, "Press buttons… false", "choosing")
	is(tap("ButtonY"), "Sink Sink", "Y")
	is(`{W:Get("k.pad")} {hint()} {runs()}`, "ButtonY true 0", "is chosen, not removed")

	is(tap("ButtonY"), "Sink Sink", "Y on it is the panel's, also as it is let go")
	is(`{W:Get("k.pad")} {W:Get("k")} {screen:find("k"):find("Key").Text}`, "None T None", "removes the gamepad's, not the key")
	is(`{hint()} {runs()}`, "false 0", "without running it")
	is(tap("ButtonY"), "Pass Pass", "nothing left to remove")

	-- elsewhere
	W:Set("k.pad", "ButtonL2")
	screen:find("k"):find("Key").fake.AbsolutePosition = roblox.Vector2.new(100, 0)
	screen:find("t").fake.AbsolutePosition = roblox.Vector2.new(100, 100)
	screen:find("t"):find("t").fake.AbsolutePosition = roblox.Vector2.new(100, 100)
	h.frame:Fire(0.01)
	tap("DPadDown")
	is(`{hint()} {tap("ButtonY")} {W:Get("k.pad")}`, "false Pass Pass ButtonL2", "not from another control")

	-- the one that opens the panel stays
	tap("ButtonR1")
	screen:find("Open / close"):find("Key").fake.AbsolutePosition = roblox.Vector2.new(100, 1000) -- the only one further down
	tap("DPadDown")
	is(screen:find("Ring").Position.Y.Offset >= 1000, true, "on it")
	is(`{hint()} {tap("ButtonY")} {W:Get("uiPadToggle")}`, "false Pass Pass DPadDown+ButtonR3", "else a gamepad couldn't open it any more")
end)
