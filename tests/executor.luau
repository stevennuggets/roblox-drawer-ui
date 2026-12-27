-- The launcher on VR's bar, and the app that runs code: lune run tests/executor
local h = require("./harness")
local task = require("@lune/task")
local env, root, vr, gui, files = h.env, h.root, h.vr, h.gui, h.files
local is, click = h.is, h.click
local CF = env.CFrame

h.test(function()
	gui.ReducedMotionEnabled = true
	h.services.Players.LocalPlayer.FindFirstChildOfClass = function() return nil end
	env.listfiles = function(folder)
		local found = {}
		for path in files do
			if string.sub(path, 1, #folder + 1) == `{folder}/` then table.insert(found, path) end
		end
		return found
	end
	env.delfile = function(path) files[path] = nil end
	files["DrawerUI/scripts/old.lua"] = "print('from a file', ...)"
	files["DrawerUI/scripts/notes.json"] = "{}"
	env.getcustomasset = function(path) return `asset:{path}` end
	files["DrawerUI/icons/built-in/tabs-outline-2.png"] = "\137PNG....IEND1234"
	env.shared = { ran = {} }
	env.warn = function() end -- what fails here is meant to
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "x", Store = false, Dashboard = true })
		W:AddTab({ Name = "Main" })
		W:AddExecutorTab()
		W:AddTab({ Name = "Notes", App = true })
		W:AddTab({ Name = "Radio", Icon = "🔊", App = true })
		W:AddTab({ Name = "Map 2", App = true })
		W:AddSettingsTab() return W]])()
	task.wait(0.05)
	local function frame() h.frame:Fire(0.016) task.wait(0.02) end
	local drawer = root:find("Drawer")
	local function tabs()
		local names = {}
		for _, name in { "Main", "Executor", "Notes", "Radio", "Settings" } do
			if drawer:find("Tabs"):find(name).Visible then table.insert(names, name) end
		end
		return table.concat(names, " ")
	end
	W:Open()
	frame()
	is(tabs(), "Main Executor Notes Radio Settings", "tabs like the others without a headset")

	-- --- running code ---
	local page = drawer:find("Pages"):find("Executor")
	local code, output = page:find("Code"):find("Box"), page:find("Output"):find("Content")
	local function press(name)
		local row = page:find(name)
		click(row:find("Action"))
		task.wait(0.15)
		return row:find("Mark").Text
	end
	local function write(box, text) box.Text = text task.wait(0.01) end
	local function run(text) write(code, text) return press("Run") end
	is(run(""), "❌", "nothing to run")
	is(run("shared.ran[1] = 7 print('a', nil, 3) warn('b')"), "✅", "it runs")
	is(env.shared.ran[1], 7, "in the script's own world")
	is(output.Text, "a nil 3\n⚠ b", "what it prints shows")
	is(run("--!strict\nlocal = 3"), "❌", "code that isn't any")
	is(string.find(output.Text, ":2:", 1, true) ~= nil, true, "with the line it is in")
	press("Clear output")
	is(run("error('broken', 0)"), "❌", "an error")
	is(output.Text, "❌ broken", "is in the output")
	is(run("task.wait(0.01) shared.ran[2] = true while true do task.wait(1) end"), "✅", "one that never ends doesn't keep the button")
	is(env.shared.ran[2], true, "and runs on")
	run("for i = 1, 150 do print(i) end")
	is(`{string.match(output.Text, "^%d+")} {string.match(output.Text, "%d+$")}`, "51 150", "the last lines are kept")

	-- --- files ---
	local pick = page:find("Saved scripts")
	is(h.open(pick):find("notes.json"), nil, "only scripts")
	click(pick:find("old.lua"))
	press("Run it")
	is(string.find(output.Text, "\nfrom a file", 1, true) ~= nil, true, "a file runs")
	press("Edit it")
	is(code.Text, "print('from a file', ...)", "and can be changed")
	write(code, "print(2)")
	is(press("Save"), "❌", "a name is needed")
	write(page:find("Save the code as"):find("Box"), " ../my: script ")
	is(press("Save"), "✅", "saved")
	is(files["DrawerUI/scripts/.._my_ script.lua"], "print(2)", "in the folder, whatever the name is")

	click(page:find("Delete it"):find("Action"))
	click(root:find("OK"))
	task.wait(0.05)
	is(files["DrawerUI/scripts/.._my_ script.lua"], nil, "deleted, once that is confirmed")

	-- --- the launcher ---
	vr.VREnabled = true
	vr.hands.Head, vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0.3, 4.6, 0)
	W:Set("uiFloatInVR", false) W:Set("uiFloatInVR", true)
	W:Close() frame() W:Open() frame()
	local bar = root:find("Dashboard")
	local function window(way) return root:find(`DrawerUI_x_VR_Side{way}`) end
	local function shows()
		local names = {}
		for _, way in { "Left", "Right" } do
			table.insert(names, if window(way).Enabled then window(way):find("Title").Text else "-")
		end
		return table.concat(names, " ")
	end
	local function launch(name) click(bar:find("Apps"):find(name)) frame() end
	is(tabs(), "Main Settings", "in a headset, apps aren't in the menu")
	is(shows(), "- -", "nor open")
	is(bar:find("Radio"):find("Icon").Text .. bar:find("Notes"):find("Icon").Text, "🔊N", "their pictures, or a letter")
	W:Set("uiTabIcons", "Outline")
	frame() frame()
	local function icon(name)
		local picture, emoji = bar:find(name):find("Picture"), bar:find(name):find("Icon")
		return `{if picture.Visible then picture.ImageRectOffset.X else "-"}{if emoji.Visible then emoji.Text else ""}`
	end
	is(`{icon("Executor")} {icon("Radio")} {icon("Map 2")}`, "288 288 -M", "those of an icon theme too")
	W:Set("uiTabIcons", "Emoji")
	frame()
	is(icon("Radio"), "-🔊", "and back")
	launch("Executor")
	is(shows(), "- Executor", "one opens beside it")
	is(window("Right"):find("List"):find("Code") ~= nil, true, "with what is in it")
	launch("Notes")
	is(shows(), "Notes Executor", "the next on the other side")
	launch("Radio")
	is(shows(), "Notes Radio", "a third takes the place of the first")
	launch("Notes")
	is(shows(), "- Radio", "pressed again, it closes")
	is(window("Right"):find("Close").Visible, true, "or with its own button")
	click(window("Right"):find("Close"))
	frame()
	is(shows(), "- -", "closed")
	click(drawer:find("Full"))
	frame()
	is(tabs(), "Main Executor Notes Radio Settings", "in full screen they are tabs")
	launch("Executor")
	is(`{shows()} {tabs()}`, "- Executor Main Settings", "opening one leaves that")
	W:AddTab({ Name = "Map", Side = "Right" })
	frame()
	is(shows(), "- Executor", "a tab for that side waits")
	launch("Executor")
	is(`{shows()} {window("Right"):find("Close").Visible}`, "- Map false", "until the app closes, and stays")
	launch("Notes")
	launch("Radio")
	is(shows(), "Notes Radio", "an app can take its place")
	is(drawer:find("Tabs"):find("Map").Visible, true, "then it is in the menu")
	for index = 1, 6 do W:AddTab({ Name = `App {index}`, App = true }) end
	is(bar.Size.X.Offset > 640, true, "the bar gets wider with many")
	W:Destroy()
end)
