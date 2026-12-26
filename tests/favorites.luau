-- The Favorites tab: lune run tests/favorites
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input = h.env, h.root, h.bound, h.input
local click, is = h.click, h.is
local Enum, V3 = roblox.Enum, roblox.Vector3

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "f", Open = true, Search = true, Store = DrawerUI.FileStore("f") })
	W:AddToggle({ Name = "top" })
	W:AddFavoritesTab()
	local Main = W:AddTab({ Name = "Main" })
	Main:AddLabel("only text")
	Main:AddToggle({ Name = "speed", Flag = "speed" })
	Main:AddSlider({ Name = "size", Min = 0, Max = 10, Flag = "size", Hidden = function() return G.hide end })
	G.Main = Main
	local Row = Main:AddRow() Row:AddToggle({ Name = "left" }) Row:AddToggle({ Name = "right" })
	local Aim = W:AddTab({ Name = "Aim" })
	local Group = Aim:AddGroup({ Name = "Aimbot", Open = false, Disabled = function() return G.off end, Hidden = function() return G.gone end })
	Group:AddToggle({ Name = "on" })
	Group:AddToggle({ Name = "smooth" })
	Aim:AddToggle({ Name = "speed" })
	Aim:AddToggle({ Name = "speed", Flag = "second" })
	W:AddLayoutTab() W:AddSettingsTab() return W]]

h.test(function()
	env.G = h.genv
	local G = h.genv
	local W, screen, scroll, main, aim, favorites
	local function start()
		W = env.loadstring(make)()
		screen = root:find("DrawerUI_f")
		scroll = screen:find("Scroll")
		main, aim, favorites = scroll:find("Main"), scroll:find("Aim"), scroll:find("Favorites")
		task.wait(0.05)
	end
	local function tab(name) click(screen:find("Tabs"):find(name)) end
	-- What a card has, in its order, as it shows
	local function list(card)
		local found = {}
		for _, child in card.children do
			if child.ClassName == "Frame" and child.Visible then table.insert(found, child) end
		end
		table.sort(found, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		for index, child in found do found[index] = if child.Name == "Row" then "Row" else child.Name end
		return table.concat(found, ", ")
	end
	local function slot(card, name, nth)
		for _, child in card:GetDescendants() do
			if child.Name == name and child:FindFirstChild("Disabled") then
				nth = (nth or 1) - 1
				if nth == 0 then return child end
			end
		end
		error(`no {name}`)
	end
	local function star(...) return slot(...):FindFirstChild("Favorite") end

	start()
	is(`{main.Visible} {favorites.Visible}`, "true false", "without favorites it starts on the script's own tab")
	is(`{slot(main, "Text"):FindFirstChild("Favorite")} {slot(scroll:find("Top"), "top"):FindFirstChild("Favorite")}`, "nil nil", "no star on text, nor above the tabs")
	is(star(main, "speed").Visible, false, "a star only shows")
	slot(main, "speed").MouseEnter:Fire()
	is(`{star(main, "speed").Visible} {star(main, "speed").TextTransparency > 0.5} {star(main, "size").Visible}`, "true true false", "where the mouse is, faintly")
	local row = slot(main, "speed"):find("speed")
	row.MouseEnter:Fire()
	local lit = row.BackgroundColor3
	W:Close()
	W:Open()
	is(`{star(main, "speed").Visible} {row.BackgroundColor3 == lit}`, "false false", "closed under the mouse: nothing stays lit")
	slot(main, "speed").MouseEnter:Fire()
	click(star(main, "speed"))
	slot(main, "speed").MouseLeave:Fire()
	is(`{star(main, "speed").Visible} {star(main, "speed").TextTransparency}`, "true 0", "a favorite keeps it")
	is(list(main), "Text, speed, size, Row", "and stays in its tab")
	tab("Favorites")
	is(list(favorites), "speed", "it is in the other tab too, without the hint")
	local toggle = slot(favorites, "speed"):find("speed")
	click(toggle)
	is(W:Get("speed"), true, "the same control")
	tab("Main")
	is(`{list(main)}, {list(favorites)}`, "Text, speed, size, Row, ", "back in its place")
	is(`{slot(main, "Text").LayoutOrder} {slot(main, "speed").LayoutOrder}`, "2 3", "below the text, as before")
	G.Main:AddToggle({ Name = "late" })
	task.wait(0.05)
	is(star(main, "late") ~= nil, true, "one that is added later gets a star too")
	screen:find("Query").Text = "later"
	task.wait(0.05)
	is(main.Visible, false, "nothing found there")
	G.Main:AddToggle({ Name = "even later" })
	task.wait(0.05)
	is(main.Visible, true, "until it is added, during the search")
	screen:find("Query").Text = ""
	task.wait(0.05)
	slot(main, "even later"):Destroy()
	slot(main, "late"):Destroy()

	-- a row, a group, and one of two with the same name
	click(star(main, "Row"))
	tab("Aim")
	click(star(aim, "Aimbot"))
	click(star(aim, "speed", 2))
	click(star(main, "size"))
	tab("Favorites")
	is(list(favorites), "speed, size, Row, Aimbot, speed", "in the order of the menu")
	is(`{list(main)}, {list(aim)}`, "Text, speed", "the first of the two isn't one")
	click(slot(favorites, "speed", 2):find("speed"))
	is(W:Get("second"), true, "the right one")
	local group = slot(favorites, "Aimbot")
	is(slot(group, "on").Visible, false, "a group stays folded")
	click(group:find("Heading"))
	is(`{slot(group, "on").Visible} {slot(group, "smooth").Visible}`, "true true", "and unfolds there")
	G.hide = true
	W:Refresh()
	is(list(favorites), "speed, Row, Aimbot, speed", "Hidden still counts")
	G.hide = false
	W:Refresh()

	click(star(group, "smooth"))
	is(list(favorites), "speed, size, Row, Aimbot, speed", "one in a favorite group stays in the group")
	click(star(group, "smooth"))

	-- searching finds everything at home
	screen:find("Query").Text = "speed"
	task.wait(0.05)
	is(`{list(favorites)}, {list(main)}, {list(aim)}, {favorites.Visible}`, ", speed, speed, speed, false", "each once")
	screen:find("Query").Text = "favorites"
	task.wait(0.05)
	is(screen:find("Query").Text == "favorites" and list(main), "", "nothing else")
	screen:find("Query").Text = ""
	task.wait(0.05)
	is(list(favorites), "speed, size, Row, Aimbot, speed", "and back")

	-- one from a group, without the group
	group.MouseEnter:Fire()
	click(star(favorites, "Aimbot"))
	is(list(favorites), "speed, size, Row, speed", "gone from there at once")
	tab("Aim")
	is(`{list(aim)} {slot(aim, "on").Visible}`, "Aimbot, speed, speed true", "and home, unfolded as it was left")
	is(star(aim, "Aimbot").Visible, false, "without the mouse that was on it there")
	click(star(aim, "smooth"))
	click(slot(aim, "Aimbot"):find("Heading"))
	tab("Favorites")
	is(list(favorites), "speed, size, Row, smooth, speed", "shows although its group is folded")
	is(slot(favorites, "smooth"):FindFirstChild("Disabled").Visible, false, "usable")
	G.off = true
	W:Refresh()
	is(slot(favorites, "smooth"):FindFirstChild("Disabled").Visible, true, "greyed out with its group")
	tab("Aim")
	is(slot(aim, "smooth"):FindFirstChild("Disabled").Visible, false, "where the group's own cover does that")
	G.off = false
	W:Refresh()
	tab("Favorites")
	G.gone = true
	W:Refresh()
	is(list(favorites), "speed, size, Row, speed", "hidden with its group")
	G.gone = false
	W:Refresh()

	-- every section at once
	tab("Main")
	is(list(favorites), "", "on another tab they are at home")
	W:Set("uiEdge", "Bottom")
	task.wait(0.05)
	is(`{list(favorites)}; {list(main)}`, "speed, size, Row, smooth, speed; Text", "only in the tab")
	is(screen:find("Main pane").Visible, true, "its own stays, also with nothing left in it")
	W:Set("uiEdge", "Right")
	W:Set("uiPages", false)
	task.wait(0.05)
	is(list(favorites), "speed, size, Row, smooth, speed", "also in one long list")
	click(favorites:find("Heading"))
	is(list(favorites), "", "which can be folded")
	click(favorites:find("Heading"))
	is(list(favorites), "speed, size, Row, smooth, speed", "and back")
	W:Set("uiPages", true)
	task.wait(0.05)

	-- the next run
	tab("Favorites")
	task.wait(0.6)
	W:Destroy()
	start()
	is(`{favorites.Visible} {list(favorites)}`, "true speed, size, Row, smooth, speed", "kept")

	-- a gamepad
	local function pad(state, code, action)
		input.held[code] = state == "Begin"
		return bound[`DrawerUI/f/{action or "Panel"}`].fn("", Enum.UserInputState[state], { KeyCode = code, UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero })
	end
	local function tap(name)
		local result = pad("Begin", Enum.KeyCode[name])
		h.frame:Fire(0.01)
		pad("End", Enum.KeyCode[name])
		h.frame:Fire(0.01)
		task.wait(0.05)
		return result
	end
	is(tap("ButtonX"), Enum.ContextActionResult.Pass, "X is the game's until a gamepad is on a control")
	tap("ButtonR1") -- to Main, onto its first control
	is(string.find(h.hintsIn(screen:find("Hints")), "Favorite", 1, true) ~= nil, true, "the bar says so")
	is(tap("ButtonX"), Enum.ContextActionResult.Sink, "X")
	is(star(main, "speed").Visible, false, "removes it")
	tap("ButtonX")
	is(star(main, "speed").Visible, true, "and adds it")
	tap("ButtonL1")
	is(list(favorites), "speed, size, Row, smooth, speed", "there it is")
	for _ = 1, 5 do tap("ButtonX") end
	is(list(favorites), "Text", "one after the other, until only the hint is left")
	is(tap("ButtonX"), Enum.ContextActionResult.Sink, "nothing to remove")

	-- a full reset
	tab("Main")
	click(star(main, "size"))
	click(screen:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(star(main, "size").Visible, false, "a full reset clears them")
	W:Destroy()

	-- a damaged file, and what isn't in the script any more
	h.files["DrawerUI/f.json"] = '{ "favorites": { "Main/size": true, "Main/old": true, "Main/speed": 5 } }'
	start()
	is(list(favorites), "size", "only what fits and is there")
	W:Destroy()
	is(#root.children, 0, "destroyed")
end)
