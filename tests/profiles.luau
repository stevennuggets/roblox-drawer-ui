-- Profiles, and a dropdown whose options change: lune run tests/profiles
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local luau = require("@lune/luau")
local env, services, root, input, files, genv = h.env, h.services, h.root, h.input, h.files, h.genv
local click, is = h.click, h.is

local SCRIPT = [[
local G = getgenv()
G.got = {}
local DrawerUI = loadstring(game:HttpGet("x"))()
local W = DrawerUI:CreateWindow({ Title = "P: 1/2", Store = DrawerUI.FileStore("p") })
G.W = W
local Main = W:AddTab({ Name = "Main" })
Main:AddSlider({ Name = "Speed", Min = 0, Max = 100, Default = 10, Flag = "speed", Callback = function(v) table.insert(G.got, v) end })
Main:AddToggle({ Name = "On", Flag = "on" })
Main:AddColorPicker({ Name = "Tint", Default = Color3.fromHex("#112233"), Flag = "tint" })
G.Who = Main:AddDropdown({ Name = "Who", Options = { "a", "b" }, Default = "b" })
W:AddProfilesTab()
W:AddSettingsTab()
]]

h.test(function()
	local function start()
		luau.load(SCRIPT, { environment = env })()
		task.wait(0.05)
		return root:find("DrawerUI_P: 1/2")
	end
	local function saved() return services.HttpService:JSONDecode(files["DrawerUI/p.json"]) end
	-- settings from before there were profiles become the default one
	files["DrawerUI/p.json"] = '{"values":{"speed":20,"gone":7,"uiRadius":6}}'
	local screen = start()
	local W = genv.W
	is(W:GetProfile(), "Default", "starts on the default profile")
	is(W:Get("speed"), 20, "with the settings there were")
	local tab
	for _, child in screen:find("Scroll").children do if child.Name == "Profiles" then tab = child end end
	local picker, name = tab:find("Profile"), tab:find("Name"):find("Box")
	local function press(button) click(tab:find(button):find("Action")) end
	local function greyed(button) return tab:find(button):find("Disabled").Visible end
	is(greyed("Delete") and greyed("Rename"), true, "the default one stays")

	-- a new one starts as a copy, and changes stay in it
	name.Text = "  Fast "
	task.wait(0.05)
	press("New")
	is(W:GetProfile(), "Fast", "created, and in use")
	is(name.Text, "", "name box emptied")
	is(picker:find("Current").Text, "Fast  ▾", "shown in the dropdown")
	is(W:Get("speed"), 20, "a copy")
	is(greyed("Delete"), false, "can be deleted")
	W:Set("speed", 90)
	W:Set("on", true)
	W:Set("tint", roblox.Color3.fromHex("#ff0000"))
	W:Set("uiRadius", 12)
	table.clear(genv.got)
	click(picker:find("Current"))
	click(picker:find("Default"))
	is(W:Get("speed"), 20, "switched back")
	is(genv.got[1] == 20 and #genv.got == 1, true, "its callback ran once")
	is(W:Get("on"), false, "a setting it never had: the control's default")
	is(W:Get("tint"), roblox.Color3.fromHex("#112233"), "color too")
	is(W:Get("uiRadius"), 12, "the panel's own look stays")
	W:SetProfile("Fast")
	is(W:Get("speed") == 90 and W:Get("on"), true, "and forth, from code")
	is(W:Get("tint"), roblox.Color3.fromHex("#ff0000"), "with its color")
	is(picker:find("Current").Text, "Fast  ▾", "the dropdown follows")

	-- names
	env.warn = function() end
	is(pcall(W.CreateProfile, W, "Fast"), false, "no two with one name")
	is(pcall(W.CreateProfile, W, "  "), false, "no empty name")
	is(pcall(W.SetProfile, W, "nope"), false, "no unknown one")
	is(W:GetProfile(), "Fast", "nothing changed by those")
	name.Text = "Quick"
	task.wait(0.05)
	press("Rename")
	is(table.concat(W:GetProfiles(), ","), "Default,Quick", "renamed")
	is(W:Get("speed"), 90, "same settings")

	-- saved, and there after a second run
	task.wait(0.6)
	is(saved().profiles.Default.speed, 20, "the other one is saved")
	is(saved().profiles.Default.gone, 7, "with settings this version of the script doesn't have")
	is(saved().profiles.Default.uiRadius, nil, "without the panel's own")
	screen = start()
	W = genv.W
	is(W:GetProfile() == "Quick" and W:Get("speed"), 90, "restored")
	for _, child in screen:find("Scroll").children do if child.Name == "Profiles" then tab = child end end
	is(tab:find("Current").Text, "Quick  ▾", "in the dropdown too")

	-- reset leaves the others alone; delete asks
	click(screen:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(W:GetProfile() == "Quick" and W:Get("speed"), 10, "reset: this profile")
	W:SetProfile("Default")
	is(W:Get("speed"), 20, "not the others")
	W:SetProfile("Quick")
	press("Delete")
	click(screen:find("Dialog"):find("Cancel"))
	is(#W:GetProfiles(), 2, "asks first")
	press("Delete")
	click(screen:find("Dialog"):find("OK"))
	is(table.concat(W:GetProfiles(), ","), "Default", "deleted")
	is(W:GetProfile() == "Default" and W:Get("speed"), 20, "back on the default one")
	is(h.open(tab:find("Profile")):find("Quick"), nil, "gone from the dropdown")
	task.wait(0.6)
	is(saved().profiles.Quick, nil, "and from the file")

	-- export and import: one profile, added next to the others
	W:CreateProfile("Fast")
	W:Set("speed", 77)
	W:Set("tint", roblox.Color3.fromHex("#00ff00"))
	W:Set("uiRadius", 3)
	press("Copy config to clipboard")
	press("Export config (.json)")
	local copied = env.clipboard
	local config = services.HttpService:JSONDecode(copied)
	is(config.name == "Fast" and config.values.speed, 77, "exports the current profile")
	is(config.values.uiRadius, nil, "without the panel's look")
	is(files["DrawerUI/P_ 1_2 settings.json"], copied, "to a file with a safe name too")
	W:SetProfile("Default")
	tab:find("Import config"):find("Box").Text = copied
	task.wait(0.05)
	press("Import pasted config")
	is(W:GetProfile() == "Fast 2" and W:Get("speed"), 77, "imported as a new profile")
	is(W:Get("tint"), roblox.Color3.fromHex("#00ff00"), "with its color")
	is(tab:find("Import config"):find("Box").Text, "", "box emptied")
	W:SetProfile("Default")
	is(W:Get("speed"), 20, "the one in use before is untouched")
	press("Import config (.json)")
	is(W:GetProfile(), "Fast 3", "from the file")
	local count = #W:GetProfiles()
	for _, bad in { "{", "[1,2]", '{"values":{"other":1}}', '{"values":5}' } do
		tab:find("Import config"):find("Box").Text = bad
		task.wait(0.05)
		press("Import pasted config")
	end
	is(#W:GetProfiles() == count and W:GetProfile(), "Fast 3", "anything else is refused")
	tab:find("Import config"):find("Box").Text = '{"values":{"speed":"no","on":true}}'
	task.wait(0.05)
	press("Import pasted config")
	is(W:GetProfile() == "Imported" and W:Get("on") and W:Get("speed"), 10, "a value that doesn't fit: the default")
	is(screen:find("Settings"):find("Import config"), nil, "not in Settings any more")

	-- a dropdown's options can change
	local Who, who = genv.Who, screen:find("Who")
	Who:SetOptions({ "c", "b", { "d", "Dee" } })
	is(Who:Get(), "b", "keeps its value")
	is(who:find("Dee"), nil, "a closed list makes no buttons")
	click(h.open(who):find("Dee"))
	is(Who:Get(), "d", "new option works")
	Who:SetOptions({ "x" })
	is(Who:Get(), "x", "value gone: the first one")
	h.open(who)
	local shown = 0
	for _, child in who:find("Menu").children do if child.ClassName == "TextButton" and child.Visible then shown += 1 end end
	is(shown, 1, "no old options left")
	is(pcall(Who.SetOptions, Who, {}), false, "not without any")
	is(Who:Get() == "x" and who:find("Current").Text, "x  ▴", "which changes nothing")
	W:Destroy()

	-- two titles without a letter from A to Z
	for _, title in { "菜单", "脚本" } do
		local Other = env.loadstring(`local W = loadstring(game:HttpGet(""))():CreateWindow(\{ Title = "{title}" }) W:AddProfilesTab() return W`)()
		click(root:find("DrawerUI_" .. title):find("Export config (.json)"):find("Action"))
		is(files[`DrawerUI/{title} settings.json`] ~= nil, true, `its own export file: {title}`)
		Other:Destroy()
	end
	is(#root.children, 0, "destroyed")
end)
