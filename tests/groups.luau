-- Groups that fold: lune run tests/groups
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input, genv = h.env, h.root, h.bound, h.input, h.genv
local click, is = h.click, h.is
local Enum = roblox.Enum

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "g", Search = true, Store = DrawerUI.FileStore("g") })
	local T = W:AddTab({ Name = "Main" })
	T:AddToggle({ Name = "plain", Flag = "plain" })
	local A = T:AddGroup({ Name = "Aim", Info = "About aiming", Disabled = function() return G.off end })
	A:AddToggle({ Name = "smooth", Flag = "smooth", Default = true })
	local Row = A:AddRow() Row:AddToggle({ Name = "left", Flag = "left" })
	local B = A:AddGroup({ Name = "Bones", Open = true })
	B:AddToggle({ Name = "head", Flag = "head" })
	T:AddGroup({ Name = "Empty" })
	local Top = W:AddGroup({ Name = "Above" }) Top:AddToggle({ Name = "high", Flag = "high" })
	W:AddTab({ Name = "Two" }):AddGroup({ Name = "Aim", Open = true }):AddToggle({ Name = "other", Flag = "other" })
	W:AddSettingsTab() return W, A, Row]]

h.test(function()
	env.G = genv
	local W, A, Row, screen, pages
	local function start()
		W, A, Row = env.loadstring(make)()
		screen = root:find("DrawerUI_g")
		pages = screen:find("Scroll")
		task.wait(0.05)
	end
	-- whether a control can be seen inside its card
	local function shows(name, within)
		local at = (within or pages):find(name)
		while at.Parent ~= pages do
			if not at.Visible then return false end
			at = at.Parent
		end
		return true
	end
	local function seen()
		local list = {}
		for _, name in { "plain", "Aim", "smooth", "left", "Bones", "head", "Empty", "Above", "high" } do
			if shows(name) then table.insert(list, name) end
		end
		return table.concat(list, " ")
	end
	local function arrow(name) return pages:find(name):find("Arrow").Text end
	local function press(name) click(pages:find(name):find("Heading")) end
	local function search(text) screen:find("Query").Text = text task.wait(0.05) end

	start()
	W:Open()
	is(seen(), "plain Aim Empty Above", "folded at first")
	is(`{arrow("Aim")} {arrow("Bones")}`, "▷ ▽", "arrows")
	is(W:Get("smooth"), true, "its controls work while it is folded")
	press("Aim")
	is(seen(), "plain Aim smooth left Bones head Empty Above", "unfolded, with the group in it as the script wants it")
	is(arrow("Aim"), "▽", "and its arrow")
	press("Bones")
	is(seen(), "plain Aim smooth left Bones Empty Above", "a group in a group")
	A:AddToggle({ Name = "late" })
	is(shows("late") and not shows("head"), true, "a control that is added later")
	press("Aim")
	A:AddToggle({ Name = "later" })
	is(shows("later"), false, "also while it is folded")

	-- searching
	search("head")
	is(seen(), "Aim Bones head", "the search looks in folded groups")
	is(arrow("Aim"), "", "which can't be folded then")
	press("Aim")
	search("bones")
	is(seen(), "Aim Bones head", "a group's name shows all of it")
	search("smooth")
	is(seen(), "Aim smooth", "only what matches")
	search("left")
	is(seen(), "Aim left", "in a row in a group")
	search("empty")
	is(seen(), "Empty", "one without controls")
	search("")
	is(seen(), "plain Aim Empty Above", "as before the search")
	is(pages:find("Two"):find("other").Visible, true, "the same name in another tab is another group")

	-- disabled
	press("Aim")
	genv.off = true
	W:Refresh()
	is(pages:find("Aim"):find("Disabled") ~= nil and pages:find("Aim").children[3].Visible, true, "greyed out as a whole")
	genv.off = false
	W:Refresh()

	-- the gamepad
	press("Aim")
	W:Close()
	input.held = { [Enum.KeyCode.DPadDown] = true }
	bound["DrawerUI/g/Pad"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.ButtonR3, UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.zero })
	input.held = {}
	for name, y in { plain = 100, Aim = 140, smooth = 180 } do -- the harness has no layout
		local object = pages:find(name)
		object = if name == "Aim" then object:find("Heading") else object:find(name)
		object.fake.AbsolutePosition = roblox.Vector2.new(100, y)
	end
	local function pad(key)
		for _, state in { "Begin", "End" } do
			input.held[Enum.KeyCode[key]] = state == "Begin"
			bound["DrawerUI/g/Panel"].fn("", Enum.UserInputState[state], { KeyCode = Enum.KeyCode[key], UserInputType = Enum.UserInputType.Gamepad1, Position = roblox.Vector3.zero })
			h.frame:Fire(0.016)
		end
		task.wait(0.05)
	end
	is(shows("smooth"), false, "folded")
	pad("DPadDown")
	pad("ButtonA")
	is(shows("smooth"), true, "A unfolds it")
	pad("DPadDown")
	pad("ButtonA")
	is(W:Get("smooth"), false, "and what is in it can be reached")
	task.wait(0.6)
	W:Destroy()

	-- the next run
	start()
	is(seen(), "plain Aim smooth left Bones Empty Above", "stays as it was left")
	is(arrow("Two"), "", "no arrow on a page")
	click(pages:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(seen(), "plain Aim Empty Above", "reset folds as at first")
	is(pcall(Row.AddGroup, Row, { Name = "no" }), false, "not in a row")
	W:Destroy()

	-- Hidden
	W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "g", Search = true, Open = true })
		local T = W:AddTab({ Name = "Main" })
		local function hidden() return G.hidden end
		T:AddToggle({ Name = "one", Flag = "one", Hidden = hidden })
		T:AddToggle({ Name = "never", Hidden = true })
		T:AddToggle({ Name = "switch", Callback = function(on) G.hidden = on end })
		local Row = T:AddRow() Row:AddToggle({ Name = "left", Hidden = hidden }) Row:AddToggle({ Name = "right" })
		T:AddGroup({ Name = "Group", Open = true, Hidden = hidden }):AddToggle({ Name = "in it" })
		local Folded = T:AddGroup({ Name = "Folded" }) Folded:AddToggle({ Name = "deep", Hidden = hidden })
		T:AddToggle({ Name = "broken", Hidden = function() error("oops") end })
		return W]])
	local warnings, before = {}, env.warn
	env.warn = function(text) table.insert(warnings, text) end
	W = W()
	pages = root:find("DrawerUI_g"):find("Scroll")
	screen = root:find("DrawerUI_g")
	task.wait(0.05)
	local function visible()
		local list = {}
		for _, name in { "one", "never", "switch", "left", "right", "Group", "in it", "deep", "broken" } do
			if shows(name) then table.insert(list, name) end
		end
		return table.concat(list, ", ")
	end
	is(visible(), "one, switch, left, right, Group, in it, broken", "Hidden; one whose function fails still shows")
	is(`{#warnings} {string.find(warnings[1], "Hidden function of \"broken\"", 1, true) ~= nil}`, "1 true", "and says so once")
	click(pages:find("switch"):find("switch"))
	is(visible(), "switch, right, broken", "hidden by a change, also in a row, and a group")
	W:Set("one", true)
	is(W:Get("one"), true, "it still works")
	screen:find("Query").Text = "one"
	task.wait(0.05)
	is(`{visible()} {screen:find("NoMatches").Visible}`, " true", "the search doesn't find it")
	screen:find("Query").Text = ""
	task.wait(0.05)
	press("Folded")
	is(shows("deep"), false, "nor does unfolding show it")
	click(pages:find("switch"):find("switch"))
	is(visible(), "one, switch, left, right, Group, in it, deep, broken", "and back")
	is(#warnings, 1, "no more warnings after all that")
	env.warn = before
	W:Destroy()
	-- two with one name
	local make2 = [[local D = loadstring(game:HttpGet(""))()
		local T = D:CreateWindow({ Title = "same", Open = true, Store = D.FileStore("same") }):AddTab({ Name = "Main" })
		for i = 1, 2 do T:AddGroup({ Name = "Same" }):AddToggle({ Name = "in " .. i }) end]]
	local function both()
		pages = root:find("DrawerUI_same"):find("Scroll")
		return `{shows("in 1")} {shows("in 2")}`
	end
	env.loadstring(make2)()
	click(root:find("DrawerUI_same"):find("Same"):find("Heading"))
	is(both(), "true false", "only the one that was clicked unfolds")
	task.wait(0.6)
	env.loadstring(make2)()
	task.wait(0.05)
	is(both(), "true false", "and stays so")
end)
