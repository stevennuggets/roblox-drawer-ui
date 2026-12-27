-- Looking through the scripts of scriptblox.com, with an answer as it gives them: lune run tests/hub
local h = require("./harness")
local task = require("@lune/task")
local env, root, files = h.env, h.root, h.files
local is, click = h.is, h.click

h.test(function()
	h.gui.ReducedMotionEnabled = true
	h.services.Players.LocalPlayer.FindFirstChildOfClass = function() return nil end
	h.services.HttpService.UrlEncode = function(_, text) return (string.gsub(text, "[^%w]", function(c) return string.format("%%%02X", string.byte(c)) end)) end
	env.game.PlaceId = 77
	env.shared, env.warn = {}, function() end
	env.getcustomasset = function(path) return `asset:{path}` end
	env.delfile = function(path) files[path] = nil end
	env.listfiles = function(folder)
		local found = {}
		for path in files do if string.sub(path, 1, #folder + 1) == `{folder}/` then table.insert(found, path) end end
		return found
	end
	for index = 1, 101 do files[`DrawerUI/hub/{index}.png`] = "old" end
	local library, asked, answer, hold = env.game.HttpGet(), {}, nil, 0
	local function item(title, more)
		local new = { title = title, script = `shared.ran = "{title}"`, views = 1918346, key = false, verified = false, image = "/images/sb/a.png", game = { name = "Some game" } }
		for key, value in more or {} do new[key] = value end
		return new
	end
	env.game.HttpGet = function(_, url)
		if url == "" then return library end
		if string.find(url, "/images/", 1, true) then return if string.find(url, "bad") then "<html>" else "\137PNG..." end
		table.insert(asked, url)
		local now, wait = answer, hold
		if wait > 0 then task.wait(wait) end
		if now == nil then error("HTTP 503") end
		if now.known == false then now = if string.find(url, "universal=1", 1, true) then now else { scripts = {}, totalPages = 0 } end
		return h.services.HttpService:JSONEncode({ result = now })
	end
	local W = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "x", Store = false })
		W:AddTab({ Name = "Main" }) W:AddScriptHubTab() W:AddExecutorTab() return W]])()
	local page = root:find("Drawer"):find("Pages"):find("Script hub")
	local function cards()
		local list = {}
		for _, object in page:GetDescendants() do if object.Name == "Script" and object.Visible then table.insert(list, object) end end
		return list
	end
	local function says(text)
		for _, object in page:GetDescendants() do
			if object.ClassName == "TextLabel" and string.find(object.Text, text, 1, true) then return true end
		end
		return false
	end
	local function press(name) click(page:find(name):find("Action")) task.wait(0.05) end
	local function toast(text)
		for _, object in root:find("Toasts"):GetDescendants() do if object.Name == "Message" and string.find(object.Text, text, 1, true) then return true end end
		return false
	end

	W:Open()
	task.wait(0.05)
	is(#asked, 0, "asks for nothing before it is looked at")
	answer = { totalPages = 3, scripts = {
		item("One\nof   them", { verified = true, key = true }),
		item("Two", { image = "/images/thumbnail.webp" }),
		item("Three", { image = "/images/bad.png", views = 950 }),
		item("Four", { image = "/images/../../x.png" }),
		{ title = "no code" }, "rubbish",
		item(7, { game = 3, views = "x" }),
	} }
	click(root:find("Tabs"):find("Script hub"))
	task.wait(0.05)
	is(asked[1], "https://scriptblox.com/api/script/fetch?page=1&max=10&mode=free&patched=0&sortBy=views&order=desc&placeId=77", "the scripts for this game")
	local list = cards()
	is(#list, 5, "what isn't a script is left out")
	is(`{list[1]:find("Title").Text} | {list[1]:find("Game").Text} | {list[1]:find("Facts").Text}`, "One of them | Some game | ⚠ Needs a key · ✅ Verified · 1.9M views", "what it is")
	is(`{list[3]:find("Facts").Text} | {list[5]:find("Title").Text} {list[5]:find("Facts").Text}`, "950 views | ? 0 views", "also without some of that")
	is(`{list[1]:find("Picture").Image} {files["DrawerUI/hub/a.png"]}`, "asset:DrawerUI/hub/a.png \137PNG...", "its picture, kept as a file")
	is(list[2]:find("Picture").Image .. list[3]:find("Picture").Image .. list[4]:find("Picture").Image, "", "only one that Roblox can show")
	is(files["DrawerUI/hub/1.png"], nil, "old ones don't pile up")
	is(`{files["DrawerUI/hub/bad.png"]} {says("Page 1 of 3")}`, "nil true", "nor what is no picture")

	-- --- running ---
	click(list[2]:find("Run"))
	is(`{root:find("Dialog") ~= nil} {env.shared.ran}`, "true nil", "asks first")
	click(root:find("Cancel"))
	is(env.shared.ran, nil, "no is no")
	click(list[2]:find("Run"))
	click(root:find("OK"))
	is(`{env.shared.ran} {toast("Started Two")}`, "Two true", "runs")
	env.shared.ran = nil
	click(list[2]:find("Run"))
	is(env.shared.ran, "Two", "without asking again for the same one")
	click(list[2]:find("Copy"))
	is(env.clipboard, 'shared.ran = "Two"', "copied")
	click(list[4]:find("Save"))
	is(files["DrawerUI/scripts/Four.lua"], 'shared.ran = "Four"', "saved")
	is(h.open(root:find("Saved scripts")):find("Four.lua") ~= nil, true, "for the executor too")

	-- --- looking ---
	press("Next")
	is(string.match(asked[#asked], "page=%d"), "page=2", "the next page")
	is(says("Page 2 of 3"), true, "which it says")
	local box = page:find("Search"):find("Box")
	box.Text = " fly & gui "
	box.FocusLost:Fire(true)
	task.wait(0.05)
	is(asked[#asked], "https://scriptblox.com/api/script/search?page=1&max=10&mode=free&patched=0&sortBy=views&order=desc&q=fly%20%26%20gui&placeId=77", "a search starts at the first page")
	-- an answer that comes late isn't for what is asked now
	hold, answer = 0.15, { totalPages = 1, scripts = { item("Slow") } }
	press("Reload")
	hold, answer = 0, { totalPages = 1, scripts = { item("Fast") } }
	press("Reload")
	task.wait(0.2)
	is(`{#cards()} {cards()[1]:find("Title").Text}`, "1 Fast", "the last one counts")
	answer = { totalPages = 0, scripts = {} }
	press("Reload")
	is(`{#cards()} {says("Nothing found")} {says("Page 1 of 1")}`, "0 true true", "none")
	answer = { known = false, totalPages = 4, scripts = { item("Anywhere") } }
	press("Reload")
	is(`{#cards()} {says("These work in every game")} {says("Page 1 of 4")}`, "1 true true", "a game the site doesn't know: those for every game")
	press("Next")
	is(`{string.find(asked[#asked], "page=2.*universal=1") ~= nil} {says("These work in every game")}`, "true true", "on the next page too")
	answer = nil
	press("Reload")
	is(says("didn't answer"), true, "no connection")
	answer = { scripts = { item("Again") } }
	press("Reload")
	is(`{#cards()} {says("didn't answer")}`, "1 false", "and back")
	hold = 0.05
	press("Reload")
	W:Destroy()
	task.wait(0.1)
end)
