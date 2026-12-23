-- A button's progress bar, and clearing messages with a gamepad: lune run tests/progress
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input = h.env, h.root, h.bound, h.input
local is, click = h.is, h.click
local Enum, V3 = roblox.Enum, roblox.Vector3

h.test(function()
	env.warn = function() end
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local G = getgenv()
		local W = DrawerUI:CreateWindow({ Title = "p", ButtonIcons = "Text" })
		local T = W:AddTab({ Name = "Main" })
		T:AddButton({ Name = "bad", Progress = true, Callback = function(progress) progress("half") end })
		T:AddButton({ Name = "plain", Callback = function(...) G.got = select("#", ...) == 0 or (...) == nil task.wait(0.1) end })
		T:AddButton({ Name = "steps", Progress = true, Callback = function(progress) G.steps = progress G.thread = coroutine.running() coroutine.yield() end })
		T:AddButton({ Name = "ask", Confirm = "Sure?", Callback = function() end })
		return W]])()
	local screen = root:find("DrawerUI_p")
	local G = h.genv
	W:Open()

	-- the bar
	local steps = screen:find("steps"):find("Action")
	local function shows()
		return `{steps:find("Track").Visible} {steps:find("Fill").Size.X.Scale} {steps:find("Mark").Text} {steps:find("Spinner").Visible}`
	end
	is(steps:find("Track").Visible, false, "no bar at rest")
	click(steps)
	is(shows(), "true 0 0% false", "started")
	for _, case in { { 0.29, "0.29 29%" }, { 0.5, "0.5 50%" }, { 0.999, "0.999 99%" }, { 7, "1 100%" }, { -1, "0 0%" }, { 0 / 0, "0 0%" } } do
		G.steps(case[1])
		local size = math.round(steps:find("Fill").Size.X.Scale * 1000) / 1000
		is(`{size} {steps:find("Mark").Text}`, case[2], `at {case[1]}`)
	end
	G.steps(0.4)
	local late = G.steps
	task.spawn(G.thread)
	is(`{steps:find("Track").Visible} {steps:find("Mark").Text}`, "false ✅", "done")
	late(0.6)
	is(steps:find("Mark").Text, "✅", "too late")
	click(steps)
	is(shows(), "true 0 0% false", "again, from the start")
	late(0.6)
	is(shows(), "true 0 0% false", "the last run's says nothing about this one")
	task.spawn(G.thread)

	local plain = screen:find("plain"):find("Action")
	click(plain)
	is(`{plain:find("Track").Visible} {plain:find("Spinner").Visible} {G.got}`, "false true true", "without Progress: a spinner, and no function")
	local bad = screen:find("bad"):find("Action")
	click(bad)
	is(`{bad:find("Track").Visible} {bad:find("Mark").Text}`, "false ❌", "an error ends it")
	W:Close()

	-- a gamepad
	local function tap(name)
		for _, state in { "Begin", "End" } do
			input.held[Enum.KeyCode[name]] = state == "Begin"
			local panel = bound["DrawerUI/p/Panel"] -- gone once B closed it
			if panel then panel.fn("", Enum.UserInputState[state], { KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero }) end
			h.frame:Fire(0.01)
		end
		task.wait(0.05)
	end
	local function toasts()
		local list = {}
		for _, child in screen:find("Toasts"):GetChildren() do
			if child.Name == "Toast" then table.insert(list, child:find("Message").Text) end
		end
		return table.concat(list, ",")
	end
	local function hint(does) return string.find(h.hintsIn(screen:find("Hints")), does, 1, true) ~= nil end
	for _, child in screen:find("Toasts"):GetChildren() do if child.Name == "Toast" then child:Destroy() end end
	W:Toast("one", "Error", 0)
	W:Toast("goes", "Info")
	W:Open()
	is(`{hint("Clear message")} {hint("Esc Close")}`, "false true", "with keys: a click")
	tap("DPadDown")
	is(`{hint("B Clear message")} {hint("Close")}`, "true false", h.hintsIn(screen:find("Hints")))
	W:Toast("two", "Info", 0)
	tap("ButtonB")
	is(`{toasts()} {W:IsOpen()} {hint("B Close")}`, "goes true true", "B clears those that stay")
	W:Toast("three", "Error", 0)
	is(hint("B Clear message"), true, "one that comes while a gamepad is in use")
	click(screen:find("Toasts"):GetChildren()[#screen:find("Toasts"):GetChildren()])
	is(`{toasts()} {hint("B Close")}`, "goes true", "a click on it")
	W:Toast("four", "Error", 0)
	click(screen:find("ask"):find("Action"))
	is(screen:find("Dialog") ~= nil, true, "asks")
	tap("ButtonB")
	is(`{screen:find("Dialog")} {toasts()} {W:IsOpen()}`, "nil goes,four true", "a question goes first")
	tap("ButtonB")
	tap("ButtonB")
	is(`{toasts()} {W:IsOpen()}`, "goes false", "then the message, then the panel")
end)
