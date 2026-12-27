-- Icon themes, on the tabs and for the gamepad's buttons: lune run tests/icons
local h = require("./harness")
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input, files = h.env, h.root, h.bound, h.input, h.files
local click, is = h.click, h.is
local Enum, V3 = roblox.Enum, roblox.Vector3

local make = [[local DrawerUI = loadstring(game:HttpGet("lib"))()
	local W = DrawerUI:CreateWindow({ Title = "i", Store = DrawerUI.FileStore("i"), ToggleKey = "M" OPTIONS })
	W:AddFavoritesTab()
	local Main = W:AddTab({ Name = "Main", Icon = "🏠" })
	Main:AddKeybind({ Name = "bind", Default = "T", Pad = "ButtonL1+ButtonX", Flag = "bind" })
	W:AddTab({ Name = "Own thing", Icon = "🔲" }):AddToggle({ Name = "a" })
	W:AddTab({ Name = "PvP" }):AddToggle({ Name = "c" })
	W:AddTab({ Name = "Zzz" }):AddToggle({ Name = "b" })
	W:AddTab({ Name = "Guns", Icon = "\u{2694}\u{FE0F}" })
	W:AddExecutorTab() W:AddScriptHubTab() W:AddLayoutTab() W:AddSettingsTab() return W]]

local function png(width, height) return `\137PNG\r\n\26\n\0\0\0\13IHDR{string.pack(">I4I4", width, height)}rest\0\0\0\0IEND\174B\96\130` end

h.test(function()
	local listed = {} -- by folder
	env.listfiles = function(path) return listed[path] or {} end
	env.isfolder = function(path) return path ~= "DrawerUI/icons/tabs/Gone" end
	env.getcustomasset = function(path)
		assert(files[path], "no such file")
		return `rbxasset://{path}`
	end
	local asked, online, busy = {}, true, 0
	local get = env.game.HttpGet
	env.game.HttpGet = function(self, url)
		if url == "lib" then return get(self) end
		table.insert(asked, url)
		busy += 1
		task.wait(0.01)
		busy -= 1
		return if online then png(768, 144) else "404: Not Found"
	end

	-- Until the icons are there. On a slow computer, what waits longer can still come first, so more than once
	local function settle()
		repeat task.wait(0.05) until busy == 0
		for _ = 1, 5 do task.wait(0.01) end
	end

	local W, screen, settings
	local function start(options)
		if W then W:Destroy() end
		W = env.loadstring((string.gsub(make, "OPTIONS", options or "")))()
		screen = root:find("DrawerUI_i")
		settings = screen:find("Scroll"):find("Settings")
		W:Open()
		settle()
		for _, object in settings:GetDescendants() do
			local heading = object.Name == "Icons" and object:FindFirstChild("Heading")
			if heading and object:find("Arrow").Text == "▷" then click(heading) end
		end
	end
	local function set(flag, value) W:Set(flag, value) settle() end
	local function toast()
		local all = screen:find("Toasts").children
		local text = if #all > 1 then all[#all]:find("Message").Text else ""
		for _, each in table.clone(all) do if each.Name == "Toast" then each:Destroy() end end
		return text
	end
	local function onPad()
		bound["DrawerUI/i/Panel"].fn("", Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.ButtonL1, UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero })
		settle()
	end
	local function hints() return h.hintsIn(screen:find("Hints")) end
	local function box()
		local key = screen:find("bind"):find("Key")
		return if key:find("Pictures").Visible then h.hintsIn(key:find("Pictures")) else key.Text
	end
	-- what a tab shows, and its heading
	local function tab(name)
		local button, head = screen:find("Tabs"):find(name), screen:find("Scroll"):find(name):find("Heading")
		local picture = button:find("Picture")
		local shown = if picture.Visible then `[{picture.ImageRectOffset.X} {picture.ImageRectOffset.Y}]` else ""
		if head then
			is(head:find("Picture").Visible, picture.Visible, "the same above the section")
			if picture.Visible then is(string.find(head.Text, "[\128-\255]"), nil, "without the emoji there") end
		end
		return `{shown}{button.Text}{if button:find("Themed"):find("Word").Visible then "+" else ""}`
	end

	-- the files that get downloaded
	local source = fs.readFile("src/Icons.luau")
	for kind, names in string.gmatch(source, "\n\t(%u%l+) = {\n\t\tfolder.-names = {\n(.-)\n\t\t}") do
		local _, count = string.gsub(names, "{", "")
		local sheets = string.match(source, `\n\t{kind} = .-sheets = (%b\{\})`)
		for file, cell, rest in string.gmatch(sheets, 'file = "([^"]+)", cell = ([%w]+)([^\n]*)') do
			local width, height = string.unpack(">I4I4", fs.readFile(`icons/{file}.png`), 17)
			is(`{width}x{height}`, `{8 * (if cell == "CELL" then 48 else tonumber(cell))}x{48 * math.ceil(count / 8)}`, `the size of {file}`)
			local widths = string.match(rest, "widths = {(.-)}") or (string.find(rest, "KEY_WIDTHS", 1, true) and string.match(source, "KEY_WIDTHS = {(.-)}"))
			if widths then is(select(2, string.gsub(widths, "%d+", "")), count, `a width for each picture in {file}`) end
			listed[file] = true
		end
	end
	for _, name in fs.readDir("icons") do
		local file = string.match(name, "^(.*)%.png$")
		if file then is(listed[file], true, `{file} is used`) end
	end

	-- What the library and its examples call their tabs has a picture in every theme
	local has = {}
	for name in string.gmatch(string.match(source, "\n\tTabs = {.-names = {\n(.-)\n\t\t}"), '"([^"]+)"') do has[name] = true end
	for code in string.gmatch(string.match(source, "\nlocal EMOJI.-\n}"), "\\u{(%x+)}") do has[utf8.char(tonumber(code, 16))] = true end
	for _, file in { "src/Controller.luau", "playground.lua", "example.lua", "README.md" } do
		for name, icon in string.gmatch(fs.readFile(file), 'Name = "([^"]+)", Icon = "([^"]+)"') do
			is(has[string.gsub(string.lower(name), "[%s%p]", "")] or has[(string.gsub(icon, "\u{FE0F}", ""))], true, `a picture for the tab {name} {icon} in {file}`)
		end
	end

	-- at first
	start()
	is(`{tab("Main")} {tab("Zzz")} {#asked}`, "🏠 Z 0", "emoji, and nothing is downloaded for them")
	is(string.find(hints(), "Q / E Switch tab    Esc Close    M Open / close", 1, true) ~= nil, true, `keys in the bar: {hints()}`)
	is(box(), "T", "and in a shortcut's box")

	-- keys and the mouse. E is 14 places after 0, in the second row
	set("uiKeyIcons", "Dark")
	is(string.find(hints(), "[keys-dark.png 215 144] / [keys-dark.png 599 48] Switch tab    [keys-dark.png 695 288] Close    [keys-dark.png 599 96] Open / close", 1, true) ~= nil, true, `pictures of keys: {hints()}`)
	is(box(), "[keys-dark.png 503 144]", "in the box too")
	W:Set("bind", "RightControl+MouseButton2") -- not a combination
	is(box(), "[keys-dark.png 503 144]", "still T")
	W:Set("bind", "Ctrl+MouseButton2")
	is(box(), "[keys-dark.png 397 288] + [keys-dark.png 413 480]", "a combination with the mouse")
	W:Set("bind", "RightShift")
	is(box(), "Right [keys-dark.png 589 288]", "which of the two it is")
	W:Set("bind", "LeftBracket")
	is(string.match(box(), "^%[keys%-dark.png %d+ %d+%]$") ~= nil, true, `only for those: {box()}`)
	set("uiToggleKey", "Ctrl+M")
	is(string.find(hints(), "[keys-dark.png 397 288] + [keys-dark.png 599 96] Open / close", 1, true) ~= nil, true, `a combination in the bar: {hints()}`)
	set("uiToggleKey", "M")
	W:Set("bind", "KeypadSeven")
	is(box(), "KeypadSeven", "a key without a picture")
	W:Set("bind", "T")
	set("uiKeyIcons", "Text")
	is(`{box()} {table.remove(asked)}`, `T https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v{string.match(fs.readFile("src/Config.luau"), 'Version = "([%d.]+)"')}/icons/keys-dark.png`, "words again")

	-- the gamepad's buttons
	onPad()
	is(asked[1], `https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v{string.match(fs.readFile("src/Config.luau"), 'Version = "([%d.]+)"')}/icons/xbox-one.png`, "this version's pictures")
	is(files["DrawerUI/icons/built-in/xbox-one.png"] ~= nil, true, "are kept")
	is(string.find(hints(), "[xbox-one.png 114 48] / [xbox-one.png 210 48] Switch tab", 1, true) ~= nil, true, `pictures in the bar: {hints()}`)
	is(string.find(hints(), "LB", 1, true), nil, "instead of the words")
	is(select(2, string.gsub(box(), "xbox%-one", "")), 2, `and in the box: {box()}`)
	is(string.find(box(), " + ", 1, true) ~= nil, true, "with a + between")
	local before = screen:find("Hints"):find("Hint")
	W:Refresh() W:SetStatus("x") task.wait(0.05)
	is(screen:find("Hints"):find("Hint"), before, "not made again if nothing changed")
	click(screen:find("bind"):find("Key"))
	is(box(), "Press buttons…", "while it waits for some")
	W:Close() W:Open() onPad()
	set("uiButtonIcons", "Text")
	is(string.find(hints(), "D-pad Move    A Select    X Favorite    LB / RB Switch tab    B Close    D-pad down + R3 Open / close", 1, true) ~= nil, true, `words: {hints()}`)
	is(box(), "LB + X", "in the box too")
	set("uiButtonIcons", "PlayStation 4")
	is(`{string.find(hints(), "[playstation-4.png", 1, true) ~= nil} {#asked}`, "true 2", "another theme")

	set("uiButtonIcons", "Switch")
	input.held = {}
	is(`{string.find(hints(), "[switch.png", 1, true) ~= nil} {table.remove(asked) ~= nil}`, "true true", "and one from the other pack")

	-- a PlayStation gamepad
	rawset(input, "GetStringForKeyCode", function() return "ButtonCross" end)
	set("uiButtonIcons", "Text")
	is(string.find(hints(), "Cross Select    Square Favorite    L1 / R1 Switch tab    Circle Close", 1, true) ~= nil, true, `its own words: {hints()}`)
	set("uiButtonIcons", "Auto")
	is(string.find(hints(), "[playstation-4.png", 1, true) ~= nil, true, "and pictures")
	is(#asked, 2, "downloaded once")
	input.GetStringForKeyCode = nil

	-- in VR, the controllers of the headset
	h.vr.VREnabled = true
	set("uiButtonIcons", "Auto")
	h.vr.changed:Fire() settle()
	screen = root:find("DrawerUI_i_VR") -- a board of its own
	is(box(), "[quest.png 115 48] + [quest.png 216 0]", "a grip and X, without choosing anything")
	set("uiButtonIcons", "Vive")
	is(box(), "[vive.png 122 48] + X", "a button that one doesn't have is a word")
	set("uiButtonIcons", "Xbox One")
	is(box(), "Left grip + [xbox-one.png 216 0]", "a gamepad's: it has no grips")
	set("uiButtonIcons", "Text")
	is(box(), "Left grip + X", "words")
	h.vr.VREnabled = false
	h.vr.changed:Fire() settle()
	screen = root:find("DrawerUI_i")
	onPad()
	set("uiButtonIcons", "Vive")
	is(string.find(hints(), "[vive.png 122 48] / [vive.png 218 48] Switch tab", 1, true) ~= nil, true, `also without a headset: {hints()}`)
	set("uiButtonIcons", "Auto")
	table.remove(asked) table.remove(asked)

	-- tabs
	set("uiTabIcons", "Outline")
	is(`{tab("Main")} {tab("Favorites")} {tab("Settings")} {tab("PvP")} {tab("Own thing")} {tab("Zzz")}`, "[0 0] [48 0] [96 0] [336 48] [192 48] Z", "by name, or by the script's icon. Else it stays")
	is(`{tab("Guns")} {tab("Executor")} {tab("Script hub")}`, "[336 48] [288 144] [336 144]", "other emoji, and the library's apps")
	is(screen:find("Tabs"):find("Main"):find("Picture").ImageColor3 ~= roblox.Color3.new(1, 1, 1), true, "in the color of the text")
	set("uiTabNames", true)
	do
		local tabs = screen:find("Tabs")
		local short, long = tabs:find("Zzz"), tabs:find("Own thing")
		is(short:find("Word").Size.X.Offset, 31, "a short name is as wide as its text")
		is(long:find("Word").Size.X.Offset, 84, "a long one stops at the tab's edge")
	end
	is(`{tab("Main")} {tab("Zzz")}`, "[0 0]+ Zzz", "with its name, if names show")
	set("uiTabNames", false)
	start()
	is(`{tab("Main")} {#asked}`, "[0 0] 3", "still there the next time, without a download")
	files["DrawerUI/icons/built-in/tabs-outline-2.png"] = string.sub(png(1, 1), 1, 20)
	start()
	is(`{tab("Main")} {#asked}`, "[0 0] 4", "a damaged one is downloaded again")

	-- no internet
	online = false
	set("uiTabIcons", "Filled")
	is(`{tab("Main")} {toast()}`, `🏠 Icon theme "Filled": the download isn't a picture`, "the emoji, and why")
	is(files["DrawerUI/icons/built-in/tabs-filled-2.png"], nil, "which isn't kept")
	online = true
	click(h.within(settings, "Icons", "Look for new icons"):find("Action"))
	settle()
	is(`{tab("Main")} {toast()}`, "[0 0] ", "trying again")

	-- the user's own
	listed["DrawerUI/icons/tabs"] = { "DrawerUI/icons/tabs/Mine", "DrawerUI/icons/tabs/readme.png" }
	listed["DrawerUI/icons/tabs/Mine"] = { "DrawerUI/icons/tabs/Mine/Home.png", "DrawerUI/icons/tabs/Mine/own THING.png" }
	files["DrawerUI/icons/tabs/Mine/Home.png"], files["DrawerUI/icons/tabs/Mine/own THING.png"] = png(200, 100), png(64, 64)
	click(h.within(settings, "Icons", "Look for new icons"):find("Action"))
	local list = h.open(h.within(settings, "Icons", "Tabs"))
	is(`{list:find("Mine") ~= nil} {list:find("readme.png")}`, "true nil", "a folder is a theme")
	click(list:find("Mine"))
	settle()
	local picture = screen:find("Tabs"):find("Main"):find("Picture")
	is(`{picture.Image} {picture.Size.X.Offset / picture.Size.Y.Offset} {picture.ImageColor3 == roblox.Color3.new(1, 1, 1)}`, "rbxasset://DrawerUI/icons/tabs/Mine/Home.png 2 true", "its file, in its own shape and colors")
	is(`{tab("Own thing")} {tab("Settings")} {toast()}`, "[0 0] 🛠 ", "in any case. One that it doesn't have stays")
	files["DrawerUI/icons/tabs/Mine/pack.json"] = '{ "Tint": true, "Settings": 123456789, "Zzz": "gone.png" }'
	click(h.within(settings, "Icons", "Look for new icons"):find("Action"))
	settle()
	is(screen:find("Tabs"):find("Settings"):find("Picture").Image, "rbxthumb://type=Asset&id=123456789&w=420&h=420", "pack.json: an ID")
	is(picture.ImageColor3 ~= roblox.Color3.new(1, 1, 1), true, "and the color of the text")
	is(toast(), `Icon theme "Mine": the picture for "Zzz" isn't there: gone.png`, "what is wrong with it")
	files["DrawerUI/icons/tabs/Mine/pack.json"] = "{"
	click(h.within(settings, "Icons", "Look for new icons"):find("Action"))
	settle()
	is(string.find(toast(), "can't be read", 1, true) ~= nil, true, "one that is broken")
	is(tab("Own thing"), "[0 0]", "its files still count")
	set("uiTabIcons", "Gone")
	is(`{tab("Main")} {toast()}`, `🏠 Icon theme "Gone": there is no folder DrawerUI/icons/tabs/Gone`, "a folder that is gone")

	listed["DrawerUI/icons/buttons/Pad"] = { "DrawerUI/icons/buttons/Pad/cross.png", "DrawerUI/icons/buttons/Pad/D-pad Down.png", "DrawerUI/icons/buttons/Pad/Q.png" }
	for _, path in listed["DrawerUI/icons/buttons/Pad"] do files[path] = png(64, 64) end
	set("uiButtonIcons", "Pad")
	onPad()
	is(string.find(hints(), "[cross.png 0 0] Select", 1, true) ~= nil, true, `buttons of one's own: {hints()}`)
	is(string.find(hints(), "[D-pad Down.png 0 0] + [xbox-one.png", 1, true) ~= nil, true, "the rest from the gamepad's theme")
	is(string.find(toast(), `"Q" isn't a button`, 1, true) ~= nil, true, "a name that isn't one")

	listed["DrawerUI/icons/keys/Caps"] = { "DrawerUI/icons/keys/Caps/right click.png", "DrawerUI/icons/keys/Caps/Enter.png", "DrawerUI/icons/keys/Caps/5.png", "DrawerUI/icons/keys/Caps/Nope.png" }
	for _, path in listed["DrawerUI/icons/keys/Caps"] do files[path] = png(64, 64) end
	W:Close() W:Open() -- without the gamepad
	set("uiKeyIcons", "Caps")
	is(toast(), `Icon theme "Caps": "Nope" isn't a key. The README has their names.`, "keys of one's own")
	for key, shows in { MouseButton2 = "[right click.png 0 0]", Return = "[Enter.png 0 0]", ["Ctrl+Five"] = "Ctrl + [5.png 0 0]", G = "G" } do
		W:Set("bind", key)
		is(box(), shows, key)
	end

	-- a saved theme has the tabs' icons, not the gamepad's
	set("uiTabIcons", "Filled")
	for _, object in settings:GetDescendants() do
		local heading = object.Name == "Saved themes" and object:FindFirstChild("Heading")
		if heading and object:find("Arrow").Text == "▷" then click(heading) end
	end
	h.within(settings, "Saved themes", "Save the theme above as"):find("Box").Text = "t"
	task.wait(0.05)
	click(h.within(settings, "Saved themes", "Save"):find("Action"))
	local stored = h.services.HttpService:JSONDecode(files["DrawerUI/storage.data.json"]).uiThemes.t
	is(`{stored.TabIcons} {stored.KeyIcons} {stored.ButtonIcons}`, "Filled Caps nil", "saved with a theme")

	-- an executor that can't show files
	W:Destroy()
	W, files["DrawerUI/i.json"] = nil, nil
	env.getcustomasset = nil
	start(`, TabIcons = "Outline"`)
	onPad()
	is(`{tab("Main")} {string.find(hints(), "LB / RB", 1, true) ~= nil} {settings:find("Icons")} {toast()}`, "🏠 true nil ", "emoji and words, and nothing to pick")
end)
