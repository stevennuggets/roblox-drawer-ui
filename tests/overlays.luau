-- Changing how overlays look: lune run tests/overlays
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root = h.env, h.root
local click, is = h.click, h.is
local Enum, Color3 = roblox.Enum, roblox.Color3

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "o", Open = true, Store = DrawerUI.FileStore("o") })
	W:AddTab({ Name = "Main" })
	W:AddOverlay({ Name = "A", Text = "a" })
	W:AddOverlaysTab()
	W:AddOverlay({ Name = "B", Text = "b", Pinned = true, TextSize = 20, TextColor = Color3.fromHex("#ff0000"), Width = 300, Opacity = 0, Align = "Right", Bold = true, Border = false, Title = true })
	W:AddPerformanceOverlay({ Width = 150 })
	W:AddSettingsTab() W:AddLayoutTab() return W]]

h.test(function()
	local W, screen, tab
	local function start()
		W = env.loadstring(make)()
		screen = root:find("DrawerUI_o")
		tab = screen:find("Scroll"):find("Overlays")
		task.wait(0.05)
	end
	local function window(name)
		for _, parent in { screen:find("OverlayList") or screen, screen } do
			for _, object in parent:GetDescendants() do
				if object.Name == name and object:find("Pin") and object:find("Hide") then return object end
			end
		end
		error(name)
	end
	local function look(name)
		local frame = window(name)
		local text, stroke = frame:find("Text"), frame:FindFirstChildOfClass("UIStroke")
		return `{text.TextSize} {frame.Size.X.Offset} {math.round((1 - frame.BackgroundTransparency) * 100)} #{text.TextColor3:ToHex()} #{frame.BackgroundColor3:ToHex()} {text.TextXAlignment.Name} {string.find(text.Font.Name, "Bold") ~= nil} {stroke.Enabled}`
	end
	-- where each one is: the group, and its name in there. The others are in the tab itself
	local PLACES = {
		["Text size"] = { "Text", "Size" }, ["Text color"] = { "Text", "Color" }, ["Text alignment"] = { "Text", "Alignment" }, Bold = { "Text", "Bold" },
		["Background opacity"] = { "Background", "Opacity" }, ["Background color"] = { "Background", "Color" }, ["Show the outline"] = { "Outline", "Show" },
		Width = { "Width and height", "Width" },
	}
	local function pick(overlay)
		local row = tab:find("Change the look of")
		if string.find(row:find("Current").Text, `{overlay}  `, 1, true) ~= 1 then click(h.open(row):find(overlay)) end
	end
	local function control(overlay, name)
		pick(overlay)
		local place = PLACES[name]
		return h.open(if place then h.within(tab, place[1], place[2]) else tab:find(name))
	end
	local function type_(overlay, name, value)
		local box = control(overlay, name):find("Value")
		box.Text = value
		box.FocusLost:Fire()
		task.wait(0.05)
	end

	start()
	local first = look("A")
	is(string.match(first, "^13 200 90 "), "13 200 90 ", "the usual look")
	is(string.match(first, "Left false true$"), "Left false true", "and the rest of it")
	is(string.gsub(look("B"), " #%x+ Right", " # Right"), "20 300 0 #ff0000 # Right true false", "a script's look")
	is(`{control("B", "Text size"):find("Value").Text} {control("B", "Text color"):find("Value").Text}`, "20px #ff0000", "which the tab shows, also for one that was added after it")

	-- changing it
	type_("A", "Text size", "30")
	type_("A", "Width", "400")
	type_("A", "Background opacity", "50")
	type_("A", "Text color", "#00ff00")
	type_("A", "Background color", "#0000ff")
	click(control("A", "Text alignment"):find("Center"))
	for _, name in { "Bold", "Show the outline" } do local row = control("A", name) click(row:find(row.Name)) end
	is(look("A"), "30 400 50 #00ff00 #0000ff Center true false", "all of it, at once")
	is(string.sub(look("B"), 1, 10), "20 300 0 #", "only this one")

	-- while the panel is closed
	local a, b = window("A"), window("B")
	click(a:find("Pin"))
	W:Close()
	local function parts(object) return `{object.Visible} {object:find("Title").Visible} {object:find("Controls").Visible} {object:find("Resize").Visible}` end
	a.MouseEnter:Fire()
	is(`{parts(a)}, {parts(b)}`, "true false false false, true true false false", "a name can stay, and the mouse brings no buttons")
	W:Open()
	is(`{parts(a)}, {parts(b)}`, "true false true true, true true false false", "it does with the panel, and nothing else changes")
	a.MouseLeave:Fire()
	is(parts(a), "true false false false", "until it leaves")
	is(a:find("Controls").Parent == a and a:find("Text").Parent ~= a, true, "the buttons aren't in the list that places the text")
	is(a.LayoutOrder < window("Performance").LayoutOrder and b.LayoutOrder < window("Performance").LayoutOrder, true, "pinned ones first, so the others don't move them by going")
	W:Set("uiEdge", "Top")
	is(a.LayoutOrder > window("Performance").LayoutOrder, true, "or last, where they line up from the bottom")
	W:Set("uiEdge", "Right")

	-- a wider one is kept on the screen
	a.fake.AbsolutePosition = roblox.Vector2.new(0, 0)
	a.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
	h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(600, 100, 0) })
	h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	is(a.Position.X.Offset, 600, "dragged to the edge")
	type_("A", "Width", "500")
	is(a.Position.X.Offset, 500, "it moves in as it gets wider")

	-- snapping. The others are at 100, 0 and 200 by 20 in the harness, the screen is 1000 by 700
	local function drag(x, y)
		a.fake.AbsolutePosition = roblox.Vector2.new(0, 0)
		a.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
		h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(x, y, 0) })
		h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
		return `{a.Position.X.Offset} {a.Position.Y.Offset}`
	end
	a.fake.AbsoluteSize = roblox.Vector2.new(300, 50)
	type_("A", "Width", "300")
	is(drag(695, 645), "700 650", "the corner of the screen")
	is(drag(685, 636), "688 638", "or a bit away from it")
	is(drag(356, 329), "350 325", "the middle")
	is(drag(305, 31), "308 28", "beside another one")
	is(drag(96, 200), "100 200", "in line with it")
	is(drag(500, 200), "500 200", "nothing near")
	a.fake.AbsoluteSize = roblox.Vector2.new(300, 28)
	is(drag(695, 670), "700 672", "a small one gets to the bottom edge too")
	a.fake.AbsoluteSize = roblox.Vector2.new(300, 50)
	W:Set("uiSnapOverlays", false)
	is(drag(695, 645), "695 645", "turned off")
	W:Set("uiSnapOverlays", true)

	-- the lines that show what it is lined up with
	local guideX, guideY = screen:find("GuideX"), screen:find("GuideY")
	local function lines(x, y)
		a.fake.AbsolutePosition = roblox.Vector2.new(0, 0)
		a.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
		h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(x, y, 0) })
		local list = `{if guideX.Visible then guideX.Position.X.Offset else "none"} {if guideY.Visible then guideY.Position.Y.Offset else "none"}`
		h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
		is(guideX.Visible or guideY.Visible, false, "gone when it is let go")
		return list
	end
	is(lines(500, 200), "none none", "nothing near")
	is(lines(3, 5), "0 0", "the first edges")
	is(lines(695, 645), "999 699", "the last ones, still on the screen")
	is(lines(685, 636), "988 688", "a bit away from them")
	is(lines(356, 329), "500 350", "the middle")
	is(lines(305, 31), "300 20", "beside another one: at its side")
	is(lines(96, 200), "100 none", "in line with it")
	is(lines(5, 200), "0 none", "only one")
	is(lines(47, 200), "200 none", "their middles")
	env.workspace.CurrentCamera.fake.ViewportSize = roblox.Vector2.new(1000, 758) -- with a top bar of 58, which the panel is below
	is(`{lines(356, 300)}, {a.Position.Y.Offset}`, "500 321, 296", "the middle of the whole screen: 379 from its top")
	env.workspace.CurrentCamera.fake.ViewportSize = roblox.Vector2.new(1800, 1900) -- a headset
	h.vr.VREnabled = true
	is(lines(356, 329), "500 350", "in VR, the middle of the board")
	h.vr.VREnabled = false
	env.workspace.CurrentCamera.fake.ViewportSize = roblox.Vector2.new(1000, 700)
	b.fake.AbsolutePosition = roblox.Vector2.new(600, 0)
	is(`{lines(290, 200)}, {a.Position.X.Offset}`, "600 none, 292", "beside one to the right of it")
	b.fake.AbsolutePosition = nil
	W:Set("uiSnapOverlays", false)
	is(lines(695, 645), "none none", "none without snapping")
	W:Set("uiSnapOverlays", true)

	-- the panel gets out of the way
	local drawer = screen:find("Drawer")
	local dim = screen:find("Dim")
	local function hold(x, y)
		a.fake.AbsolutePosition = roblox.Vector2.new(0, 0)
		a.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
		h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(x, y, 0) })
	end
	local function release() h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }) task.wait(0.05) end
	local function where() return `{drawer.AnchorPoint} {dim.BackgroundTransparency == 1} {drawer.Visible}` end
	local open = where()
	hold(2, 2)
	is(where(), open, "a click on it moves nothing")
	release()
	hold(300, 300)
	is(where(), "0, 0 true true", "out over its edge, and the game isn't dimmed")
	W:Set("uiScale", 110)
	task.wait(0.05)
	is(where(), "0, 0 true true", "also with a new layout")
	W:Set("uiScale", 100)
	release()
	is(where(), open, "back when it is let go")
	hold(300, 300)
	W:Close()
	task.wait(0.05)
	release()
	is(drawer.Visible, false, "closed while it is held: stays closed")
	W:Open()
	task.wait(0.05)
	is(where(), open, "and opens as always")
	W:Set("uiMode", "Floating")
	task.wait(0.05)
	local function left() return drawer.Position.X.Offset - drawer.AnchorPoint.X * drawer.Size.X.Offset end
	local home = left()
	hold(300, 300)
	is(math.round(left()), 1000, "a window goes over the nearest side")
	release()
	is(left(), home, "and comes back to its place")
	W:Set("uiMode", "Drawer")
	task.wait(0.05)

	-- resizing
	local grip = a:find("Resize")
	local function resize(x, y)
		task.wait(0.4) -- not a double click
		grip.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
		h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(x, y, 0) })
		h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
		return `{a.Size.X.Offset} {a:find("UISizeConstraint").MinSize.Y}`
	end
	is(resize(52, 3), "350 28", "wider, and its height still fits the text")
	is(control("A", "Width"):find("Value").Text, "350px", "the slider follows")
	is(resize(52, 100), "350 150", "and taller")
	is(resize(-900, -900), "100 28", "not too small")
	grip.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
	is(`{a.Size.X.Offset} {a:find("UISizeConstraint").MinSize.Y}`, "200 28", "a double click: its own size")
	grip.fake.AbsolutePosition, grip.fake.AbsoluteSize = roblox.Vector2.new(-5, -5), roblox.Vector2.new(10, 10) -- under the mouse
	a.MouseEnter:Fire()
	was = `{a.Position.X.Offset} {a.Position.Y.Offset}`
	is(drag(300, 300), was, "pressing the corner doesn't move it too")
	a.MouseLeave:Fire()
	is(drag(400, 200), "400 200", "without the corner it does")

	-- lined up from the right, it would grow away from the mouse
	local other = window("Performance")
	W:Set("uiEdge", "Left")
	other.fake.AbsolutePosition, other.fake.AbsoluteSize = roblox.Vector2.new(700, 40), roblox.Vector2.new(200, 60)
	other:find("Resize").InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
	h.input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(50, 0, 0) })
	h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	is(`{other.Position.X.Offset} {other.Position.Y.Offset} {other.Size.X.Offset}`, "700 40 250", "so it stays where it is")
	W:Set("uiEdge", "Right")
	other.fake.AbsolutePosition, other.fake.AbsoluteSize = nil, nil
	click(control("Performance", "Reset position"):find("Action"))
	click(control("Performance", "Reset look"):find("Action"))
	a.fake.AbsoluteSize = nil
	drag(600, 100)
	type_("A", "Width", "500")

	-- another theme
	local picker = control("Performance", "Text color"):find("Value")
	local dark, green = picker.Text, look("A")
	W:Set("uiTheme", "Light")
	task.wait(0.05)
	is(picker.Text ~= dark and `#{window("Performance"):find("Text").TextColor3:ToHex()}` == picker.Text, true, "one without its own color follows the theme, and the tab says so")
	is(look("A"), green, "one with its own keeps it")
	W:Set("uiTheme", "Midnight")
	task.wait(0.05)

	-- the performance overlay
	local fps = window("Performance"):find("Text")
	h.frame:Fire(0.02)
	task.wait(1.1)
	is(fps.Text, "FPS: 50\nFrame: 20.0 ms\nSlowest: 20.0 ms\nMemory: 1234 MB", "at first")
	for _, name in { "Ping", "Frame time", "Slowest frame", "Memory" } do click(control("Performance", "What it shows"):find(name)) end
	is(fps.Text, "FPS: 50\nPing: 50 ms", "only what was picked, at once")
	is(control("Performance", "What it shows").Visible, true, "its list")
	is(control("A", "What it shows").Visible, false, "others have none")

	-- the next run
	task.wait(0.6)
	W:Destroy()
	start()
	is(look("A"), "30 500 50 #00ff00 #0000ff Center true false", "kept")
	is(window("A").Position.X.Offset, 500, "in its place")
	h.frame:Fire(0.02)
	task.wait(1.1)
	is(window("Performance"):find("Text").Text, "FPS: 50\nPing: 50 ms", "the lines too")

	-- for all, and back
	click(control("A", "Use for all overlays"):find("Action"))
	is(`{look("B") == look("A")} {look("Performance") == look("A")}`, "true true", "one look for all")
	is(control("B", "Text size"):find("Value").Text, "30px", "the tab follows")
	is(window("Performance"):find("Text").Text, "FPS: 50\nPing: 50 ms", "but not what they show")
	is(control("All overlays", "Text size"):find("Value").Text, "30px", "also what it shows for all")
	local function part(name, at) return string.split(look(name), " ")[at] end -- 1 text size, 2 width, 4 text color, 5 background
	local function sizes() return `{part("A", 1)} {part("B", 1)} {part("Performance", 1)}` end
	type_("B", "Text size", "12")
	is(sizes(), "30 12 30", "one can still be different")
	click(control("B", "Reset look"):find("Action"))
	is(sizes(), "30 30 30", "and go back to the look of all")
	click(control("All overlays", "Reset look"):find("Action"))
	is(string.gsub(look("B"), " #%x+ Right", " # Right"), "20 300 0 #ff0000 # Right true false", "back to the script's")
	is(`{look("A") == first} {control("All overlays", "Text size"):find("Value").Text}`, "true 13px", "all of them")
	is(window("Performance"):find("Text").Text, "FPS: 50\nPing: 50 ms", "but not what they show")

	-- the look of all
	type_("B", "Width", "250")
	type_("A", "Text size", "9")
	type_("All overlays", "Text size", "16")
	is(sizes(), "16 16 16", "one change for all, over what was changed on one")
	is(`{control("A", "Text size"):find("Value").Text} {control("B", "Text size"):find("Value").Text}`, "16px 16px", "their controls follow")
	is(`{part("A", 2)} {part("B", 2)} {part("B", 4)}`, "200 250 #ff0000", "and nothing else changes")
	W:Set("uiTheme", "Light")
	task.wait(0.05)
	is(`{part("A", 4) ~= string.split(first, " ")[4]} {part("B", 4)}`, "true #ff0000", "another theme isn't a change for all")
	W:Set("uiTheme", "Midnight")
	task.wait(0.05)
	click(control("A", "Use for all overlays"):find("Action"))
	is(part("B", 4), part("A", 4), "the theme's color for all")
	is(`{part("B", 2)} {part("A", 5) == part("B", 5)}`, "200 true", "with the rest")
	W:Set("uiTheme", "Light")
	task.wait(0.05)
	is(`{part("A", 5) ~= string.split(first, " ")[5]} {part("A", 5) == part("B", 5)}`, "true true", "what was the same goes on following the theme")
	W:Set("uiTheme", "Midnight")
	W:AddOverlay({ Name = "Later", Text = "l", TextSize = 25 })
	task.wait(0.05)
	is(`{part("Later", 1)} {control("Later", "Text size"):find("Value").Text}`, "16 16px", "one that is added later has it too")
	task.wait(0.6)
	W:Destroy()
	start()
	is(sizes(), "16 16 16", "kept for the next run")
	is(control("All overlays", "Text size"):find("Value").Text, "16px", "with its control")
	click(control("A", "Reset position"):find("Action"))
	is(window("A").Parent.Name ~= screen.Name, true, "back in line")
	click(screen:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(look("A"), first, "a full reset does it too")
	task.wait(0.6)
	W:Destroy()

	-- saved looks
	start()
	is(control("All overlays", "Use for all overlays").Visible, false, "all of them are all already")
	is(control("A", "Use for all overlays").Visible, true, "one isn't")
	is(tab:find("Change the look of"):find("Current").Text ~= nil and control("B", "Text size"):find("Value").Text, "20px", "one set of controls, for whichever is picked")
	is(control("A", "Text size"):find("Value").Text, "13px", "and back")
	is(look("B"), look("B"), "only looking changes nothing")
	local function inLooks(name) return h.within(tab, "Saved looks", name) end
	local function saveAs(name)
		inLooks("Save the look above as"):find("Box").Text = name
		task.wait(0.05)
		click(inLooks("Save"):find("Action"))
	end
	for _, object in tab:GetDescendants() do -- unfold it
		if object.Name == "Saved looks" and object:FindFirstChild("Heading") then click(object:FindFirstChild("Heading")) end
	end
	is(inLooks("Save").Visible and not inLooks("Saved look").Visible, true, "none to pick yet")
	pick("B")
	saveAs("  Red  ")
	is(`{inLooks("Saved look").Visible} {string.match(inLooks("Saved look"):find("Current").Text, "%w+")} {inLooks("Use it").Visible}`, "true Red true", "saved, and picked")
	is(inLooks("Save the look above as"):find("Box").Text, "", "the name box is empty again")
	pick("A")
	saveAs("Plain")
	click(h.open(inLooks("Saved look")):find("Red"))
	click(inLooks("Use it"):find("Action"))
	is(look("A"), look("B"), "used on another one")
	is(sizes(), "20 20 13", "and only on that")
	type_("A", "Text size", "33")
	saveAs("Red")
	click(control("A", "Reset look"):find("Action"))
	task.wait(0.6)
	W:Destroy()
	h.files["DrawerUI/o.json"] = nil -- as in another script, which has other settings
	local before, problem = env.warn, ""
	env.warn = function(text) problem = text end
	start()
	for _, object in tab:GetDescendants() do
		if object.Name == "Saved looks" and object:FindFirstChild("Heading") then click(object:FindFirstChild("Heading")) end
	end
	is(`{look("A") == first} {inLooks("Use it").Parent.Parent.Visible}`, "true false", "nothing picked at the start")
	click(h.open(inLooks("Saved look")):find("Red"))
	click(inLooks("Use it"):find("Action"))
	is(sizes(), "33 33 33", "in every script, for all of them, and the same name was replaced")
	click(inLooks("Delete it"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(h.open(inLooks("Saved look")):find("Red"), nil, "deleted")
	is(sizes(), "33 33 33", "what uses it stays")
	click(h.open(inLooks("Saved look")):find("Plain"))
	click(inLooks("Use it"):find("Action"))
	is(look("A"), first, "the other one is still there")
	type_("A", "Text size", "40")
	click(inLooks("Use it"):find("Action"))
	is(sizes(), "13 13 13", "over what was changed on that one")
	saveAs("   ")
	env.warn = before
	is(string.find(problem, "Type a name") ~= nil and string.match(h.files["DrawerUI/storage.data.json"], '"   "') == nil, true, "a look needs a name")
	task.wait(0.6)
	W:Destroy()

	-- what can't be right
	h.files["DrawerUI/storage.data.json"] = '{ "uiOverlayLooks": { "Odd": { "TextSize": "big", "Width": 300 }, "Bad": 5 } }'
	start()
	is(h.open(inLooks("Saved look")):find("Bad"), nil, "what is no look isn't in the list")
	click(inLooks("Saved look"):find("Odd"))
	click(inLooks("Use it"):find("Action"))
	is(string.sub(look("A"), 1, 7), "13 300 ", "only what fits counts")
	task.wait(0.6)
	W:Destroy()
	h.files["DrawerUI/o.json"] = '{ "overlays": { "A": { "TextSize": "big", "Width": 99999, "TextColor": 5, "Align": "Up", "Bold": 1, "Lines": 3 } } }'
	start()
	is(string.gsub(look("A"), "600", "200"), first, "a damaged file: only what fits counts")
	is(pcall(W.AddOverlay, W, { Name = "bad", Text = "", Align = "Middle" }), false, "a script's mistake is reported")
	W:Destroy()
	-- the name that shows under the mouse
	h.files["DrawerUI/o.json"] = nil
	start()
	a = window("A")
	a.MouseEnter:Fire()
	task.wait(0.45)
	is(screen:find("Tip").Visible, true, "its name shows")
	a.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(0, 0, 0) })
	is(screen:find("Tip").Visible, false, "but doesn't stay behind when it is dragged")
	h.input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })

	-- a full reset, also of what only one overlay has
	click(a:find("Pin"))
	click(window("B"):find("Hide"))
	local texts = 0
	W:AddOverlay({ Name = "counts", Text = function() texts += 1 return "" end })
	texts = 0
	click(screen:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(texts < 12, true, `at once, not step by step: {texts}`)
	is(window("B").Visible, true, "shown again")
	W:Close()
	is(`{a.Visible} {window("B").Visible}`, "false true", "and pinned as the script has it")
	W:Destroy()

	-- all of them off, with a shortcut
	h.files["DrawerUI/o.json"] = nil
	start()
	W:Set("uiOverlaysKey", "Alt+O")
	W:Set("uiOverlaysKey.pad", "ButtonL1+ButtonX")
	W:Close()
	local function shown() return `{window("A").Visible} {window("B").Visible} {window("Performance").Visible}` end
	local function press(...)
		local keys = { ... }
		for index, code in keys do
			h.input.InputBegan:Fire({ UserInputType = if string.find(code.Name, "Button") then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard, KeyCode = code, Position = roblox.Vector3.zero }, false)
			h.input.held = h.input.held or {}
			h.input.held[code] = true
		end
		for _, code in keys do
			h.input.held[code] = nil
			h.input.InputEnded:Fire({ UserInputType = if string.find(code.Name, "Button") then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard, KeyCode = code, Position = roblox.Vector3.zero })
		end
	end
	is(shown(), "false true false", "closed: the pinned one")
	press(Enum.KeyCode.LeftAlt, Enum.KeyCode.O)
	is(shown(), "false false false", "off: not even that")
	W:Open()
	is(shown(), "false false false", "nor with the panel")
	task.wait(1.2)
	W:Close()
	W:Destroy()
	start()
	is(shown(), "false false false", "still so the next time")
	local file = require("@lune/serde").decode("json", h.files["DrawerUI/o.json"])
	is(`{file.values["uiOverlaysKey"]} {file.values["uiOverlaysKey.pad"]}`, "Alt+O ButtonL1+ButtonX", "both shortcuts are the panel's, the same in every profile")
	press(Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonX)
	is(shown(), "false true false", "the gamepad brings them back, each as it was")
	click(tab:find("Show overlays"):find("Switch"))
	W:Open()
	is(shown(), "false false false", "the switch does the same")
	is(tab:find("Show overlays"):find("Key").Text, "Alt+O", "its shortcut is next to it")
	click(tab:find("Show overlays"):find("Switch"))
	is(shown(), "true true true", "and with the panel, all are there again")
	W:Destroy()

	-- the file of the saved looks can't be read
	local read, warned = env.readfile, {}
	h.files["DrawerUI/storage.data.json"] = "{}"
	env.readfile = function(path) return if string.find(path, "storage") then error("in use", 0) else read(path) end
	before = env.warn
	env.warn = function(message) table.insert(warned, message) end
	start()
	is(`{#warned} {string.find(warned[1], "in use") ~= nil} {screen:find("Scroll"):find("Settings") ~= nil}`, "2 true true", "the script goes on, with a warning for the looks and one for the themes")
	env.readfile, env.warn = read, before
	W:Destroy()
end)
