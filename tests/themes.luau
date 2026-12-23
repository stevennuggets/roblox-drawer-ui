-- A background image, and saved themes: lune run tests/themes
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, files = h.env, h.root, h.files
local click, is = h.click, h.is
local Color3 = roblox.Color3

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "NAME", Open = true, Store = DrawerUI.FileStore("NAME") OPTIONS })
	W:AddTab({ Name = "Main" }):AddToggle({ Name = "tog" })
	W:AddSettingsTab() return W]]

h.test(function()
	local images = { "DrawerUI/images/cat.png", "DrawerUI/images/notes.txt", "DrawerUI/images/Dog.JPG" }
	env.listfiles = function(path) return if path == "DrawerUI/images" then images else {} end
	env.getcustomasset = function(path)
		assert(table.find(images, path), "no such file")
		return `rbxasset://custom/{string.match(path, "[^/]+$")}`
	end
	local broken = h.services.ContentProvider.broken

	local W, screen, settings, image
	local function start(name, options)
		W = env.loadstring((string.gsub(string.gsub(make, "NAME", name), "OPTIONS", options or "")))()
		screen = root:find(`DrawerUI_{name}`)
		settings, image = screen:find("Scroll"):find("Settings"), screen:find("Image")
		task.wait(0.05)
		for _, object in settings:GetDescendants() do -- unfold these two
			local heading = (object.Name == "Background image" or object.Name == "Saved themes") and object:FindFirstChild("Heading")
			if heading and object:find("Arrow").Text == "▷" then click(heading) end
		end
	end
	local function set(flag, value) W:Set(flag, value) task.wait(0.05) end
	local function toast()
		local all = screen:find("Toasts").children
		local text = if #all > 1 then all[#all]:find("Message").Text else ""
		for _, each in table.clone(all) do if each.Name == "Toast" then each:Destroy() end end
		return text
	end
	local function inImage(name) return h.within(settings, "Background image", name) end
	local function percent(object) return math.round((1 - object.BackgroundTransparency) * 100) end
	-- how solid each part is
	local function solid()
		local toggle = screen:find("Scroll"):find("Main"):find("tog"):find("tog")
		return `{percent(screen:find("Scroll"):find("Main"))} {percent(toggle)} {percent(screen:find("Header"))} {percent(screen:find("Hints"))} {percent(screen:find("Header"):find("Close"))} {percent(screen:find("Tabs"):find("Settings"))}`
	end
	local function typeId(text)
		local box = inImage("Use an image from Roblox"):find("Box")
		box.Text = text
		box.FocusLost:Fire()
		task.wait(0.1)
		return box.Text
	end

	start("a")
	is(`{image.Visible} {solid()}`, "false 100 100 100 100 100 100", "none at first, and nothing is see-through")
	is(inImage("Opacity").Visible or inImage("How it fits").Visible, false, "with nothing to set")
	local list = h.open(inImage("Image"))
	is(`{list:find("cat.png") ~= nil} {list:find("Dog.JPG") ~= nil} {list:find("notes.txt")}`, "true true nil", "the user's pictures")

	-- a file
	click(list:find("cat.png"))
	is(`{image.Visible} {image.Image} {image.ScaleType.Name} {image.ImageTransparency}`, "true rbxasset://custom/cat.png Crop 0", "behind the panel")
	is(image.ZIndex < screen:find("Header").ZIndex, true, "really behind")
	is(solid(), "60 0 60 60 0 0", "which shows through the cards. What lies on a card doesn't cover it twice")
	is(inImage("Opacity").Visible, true, "with its settings")
	local toggle = screen:find("Scroll"):find("Main"):find("tog"):find("tog")
	toggle.MouseEnter:Fire()
	is(percent(toggle), 100, "a control still lights up under the mouse")
	toggle.MouseLeave:Fire()
	is(percent(toggle), 0, "and goes back")
	set("uiCardOpacity", 20)
	set("uiBackgroundImageOpacity", 50)
	set("uiBackgroundImageFit", "Tile")
	is(`{solid()} {image.ImageTransparency} {image.ScaleType.Name}`, "20 0 20 20 0 0 0.5 Tile", "all of it can be changed")
	W:Toast("hi")
	is(percent(screen:find("Toasts"):find("Toast")), 100, "a message can always be read")
	toast()
	W:Destroy()

	-- the next run
	images = { "DrawerUI/images/Dog.JPG" }
	start("a")
	is(toast(), "There is no background image DrawerUI/images/cat.png", "a file that is gone is reported")
	is(string.match(inImage("Image"):find("Current").Text, "%S+"), "cat.png", "but not forgotten")
	table.insert(images, "DrawerUI/images/cat.png")
	click(inImage("Look for new images"):find("Action"))
	is(`{image.Image} {toast()}`, "rbxasset://custom/cat.png ", "it is back")

	-- one from Roblox
	is(typeId("https://www.roblox.com/library/123456789/My-cat"), "", "a link")
	is(`{image.Image} {W:Get("uiBackgroundImage")}`, "rbxassetid://123456789 123456789", "its ID counts")
	click(inImage("Look for new images"):find("Action"))
	is(W:Get("uiBackgroundImage"), "123456789", "it stays in the list")
	broken["rbxassetid://55555555"] = true
	typeId("55555555")
	is(`{image.Image} {toast()}`, "rbxthumb://type=Asset&id=55555555&w=420&h=420 ", "a decal's ID: its thumbnail")
	broken["rbxassetid://66666666"], broken["rbxthumb://type=Asset&id=66666666&w=420&h=420"] = true, true
	typeId("66666666")
	is(string.find(toast(), "66666666 didn't load", 1, true) ~= nil, true, "one that can't be shown is reported")
	W:Set("uiBackgroundImage", "55555555")
	-- picked again before the first one is done
	set("uiBackgroundImage", "Dog.JPG")
	is(image.Image, "rbxasset://custom/Dog.JPG", "one that is slow to load doesn't come back over the next one")
	typeId("66666666")
	toast()
	typeId("my cat")
	is(`{toast()} {W:Get("uiBackgroundImage")}`, 'There is no image ID in "my cat" 66666666', "no ID")
	W:Set("uiBackgroundImage", "66666666")
	set("uiBackgroundImage", "")
	is(`{image.Visible} {solid()} {toast()}`, "false 100 100 100 100 100 100 ", "none again")

	-- saving a theme
	local function inThemes(name) return h.within(settings, "Saved themes", name) end
	local function saveAs(name)
		inThemes("Save the theme above as"):find("Box").Text = name
		task.wait(0.05)
		click(inThemes("Save"):find("Action"))
		toast()
	end
	local function use(name)
		click(h.open(inThemes("Saved theme")):find(name))
		click(inThemes("Use it"):find("Action"))
	end
	-- the one that is always there
	is(h.open(inThemes("Saved theme")):find("Default") ~= nil, true, "one to go back to")
	set("uiTheme", "Dark")
	set("uiBackgroundImage", "Dog.JPG")
	use("Default")
	is(`{W:Get("uiTheme")} {image.Visible}`, "Midnight false", "the usual look")
	local function locked() return inThemes("Delete it"):find("Disabled").Visible end
	is(locked(), true, "which can't be deleted")
	set("uiTheme", "Dark")
	saveAs("Default")
	set("uiTheme", "Light")
	use("Default")
	is(`{W:Get("uiTheme")} {locked()}`, "Dark false", "the user can save their own over it")
	local count = 0
	for _, option in inThemes("Saved theme"):find("Menu").children do if option.Name == "Default" and option.Visible then count += 1 end end
	is(count, 1, "still only one")
	click(inThemes("Delete it"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	use("Default")
	is(W:Get("uiTheme"), "Midnight", "deleting that brings the usual look back")

	saveAs("Plain")
	for flag, value in { uiTheme = "Light", uiAccent = Color3.fromHex("#ff0000"), uiTextStyle = "Rainbow", uiRadius = 9, uiBackgroundImage = "Dog.JPG", uiCardOpacity = 35, uiScale = 125 } do set(flag, value) end
	saveAs("Mine")
	local function look() return `{W:Get("uiTheme")} {W:Get("uiAccent"):ToHex()} {W:Get("uiTextStyle")} {W:Get("uiRadius")} {W:Get("uiBackgroundImage")} {W:Get("uiCardOpacity")} {percent(screen:find("Scroll"):find("Main"))} {image.Image}` end
	local mine = look()
	is(mine, "Light ff0000 Rainbow 9 Dog.JPG 35 35 rbxasset://custom/Dog.JPG", "a theme")
	use("Plain")
	is(string.match(look(), "^%S+ %S+ %S+ %S+"), "Midnight 1a9fff Solid 2", "everything goes back")
	is(`{image.Visible} {W:Get("uiScale")}`, "false 125", "also the image, but the size isn't part of a theme")
	task.wait(0.6)
	W:Destroy()
	start("b")
	is(W:Get("uiTheme"), "Midnight", "another script has its own")
	local skins, tween = 0, h.services.TweenService.Create
	local mark = screen:find("Scroll"):find("Main"):find("tog"):find("Knob")
	h.services.TweenService.Create = function(self, target, ...)
		if target == mark then skins += 1 end
		return tween(self, target, ...)
	end
	use("Mine")
	h.services.TweenService.Create = tween
	is(look(), mine, "but can use the saved ones")
	is(skins, 1, "drawn once, not for each part")
	task.wait(0.6)
	W:Destroy()
	start("b")
	is(look(), mine, "kept for the next run")
	files["DrawerUI/storage.data.json"] = '{ "uiThemes": { "Old": { "Theme": "Dark", "Radius": "round", "BackgroundImage": 5 } } }'
	W:Destroy()
	start("b")
	use("Old")
	is(`{W:Get("uiTheme")} {W:Get("uiRadius")} {W:Get("uiTextStyle")} {W:Get("uiBackgroundImage")}|`, "Dark 2 Solid |", "what a theme doesn't have, or can't be, is the default")
	W:Destroy()

	-- from the script
	start("c", ", BackgroundImage = 777777777, CardOpacity = 10")
	is(`{image.Image} {percent(screen:find("Scroll"):find("Main"))}`, "rbxassetid://777777777 10", "a script can start with one")
	W:Destroy()
	is(pcall(start, "d", ', BackgroundImage = "cat"'), false, "not with a word")
	is(pcall(start, "d", ', BackgroundImageFit = "Big"'), false, "nor another fit")
	env.listfiles, env.getcustomasset = nil, nil
	start("e")
	typeId("88888888")
	is(`{image.Image} {settings:find("Look for new images")}`, "rbxassetid://88888888 nil", "without files, still the ones from Roblox")
	W:Destroy()
end)
