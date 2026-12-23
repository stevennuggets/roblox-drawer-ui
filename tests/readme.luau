-- The starter template and the control list in README.md must run as they are: lune run tests/readme
local fs = require("@lune/fs")
local h = require("./harness")
local task = require("@lune/task")
local luau = require("@lune/luau")
local env, root, genv = h.env, h.root, h.genv
local click, is = h.click, h.is

h.test(function()
	local readme = string.gsub(fs.readFile("README.md"), "\r", "")
	local function code(heading)
		local _, at = string.find(readme, `### {heading}\n`, 1, true)
		return string.match(readme, "```lua\n(.-)\n```", assert(at, heading))
	end
	local version = string.match(fs.readFile("src/Config.luau"), 'Version = "([%d.]+)"')
	is(string.find(code("Starter template"), `/v{version}/dist/`, 1, true) ~= nil, true, "the template loads this version")
	luau.load(`{code("Starter template")}\n{code("Every control in one line")}`, { environment = env })()
	task.wait(0.05)
	local screen, window = root:find("DrawerUI_My script"), genv.DrawerUIWindows["My script"]
	click(screen:find("Handle"))
	local names = {}
	for _, child in screen:find("Tabs").children do
		if child.ClassName == "TextButton" then table.insert(names, child.Name) end
	end
	is(table.concat(names, ","), "Favorites,Main,Layout,Overlays,Logs,Profiles,Sounds,Settings", "every built-in tab in its place")
	is(screen:find("Performance").Visible, false, "the FPS overlay waits to be turned on")
	window:Set("enabled", true)
	task.wait(0.05)
	local logs
	for _, child in screen:find("Scroll").children do if child.Name == "Logs" then logs = child:find("Lines").children end end
	is(string.find(logs[#logs].Text, "On, every 1 s", 1, true) ~= nil, true, "apply() ran on the change")
	is(window:Get("runKey"), "Alt+Shift+R", "key text as shown")
	is(window:Get("mode"), "c", "SetOptions line ran")
	window:Destroy()
	is(#root.children, 0, "destroyed")

	-- the built-in sounds, which AIs pick from
	local list = string.match(fs.readFile("src/Sounds.luau"), "local BUILT_IN.-\nlocal IDS")
	for name in string.gmatch(list, '{ "([^"]+)", %d+ }') do
		is(string.find(string.match(readme, "The built%-in sounds are [^\n]+"), `\`{name}\``, 1, true) ~= nil, true, `the README lists {name}`)
	end

	-- every method the README names exists
	luau.load(code("Starter template"), { environment = env })()
	window = genv.DrawerUIWindows["My script"]
	for name in string.gmatch(readme, "Window:(%a+)") do
		is(type(window[name]), "function", `Window:{name}`)
	end
	window:Destroy()
end)
