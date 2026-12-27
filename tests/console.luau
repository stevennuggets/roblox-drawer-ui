-- Roblox's main menu in a window: games, friends, the avatar editor. lune run tests/console
local h = require("./harness")
local task = require("@lune/task")
local serde = require("@lune/serde")
local env, root, services = h.env, h.root, h.services
local is, click = h.is, h.click
local CF, V3 = env.CFrame, env.Vector3

h.test(function()
	h.gui.ReducedMotionEnabled = true
	local json = function(value) return serde.encode("json", value) end
	-- --- what Roblox answers ---
	local down = false
	local function one(id, name) return { universeId = id, rootPlaceId = id * 10, name = name, playerCount = 1234567, totalUpVotes = 9, totalDownVotes = 1 } end
	local many = {}
	for i = 1, 40 do table.insert(many, one(100 + i, `Game {i}`)) end
	local library = env.game.HttpGet()
	local asked = {}
	env.game.GameId = 7
	env.game.HttpGet = function(_, url)
		if url == "" then return library end
		table.insert(asked, url)
		if down then error("HTTP 500") end
		if string.find(url, "get%-sorts") then return json({ sorts = { { contentType = "Filters", sortDisplayName = "" }, { sortDisplayName = "Top Trending", games = many }, { sortDisplayName = "Popular", games = { one(5, "Five") } } } }) end
		if string.find(url, "omni%-search") then return json({ searchResults = { { contentGroupType = "Game", contents = { one(9, "Tiny Tanks!") } }, { contentGroupType = "User", contents = { {} } } } }) end
		if string.find(url, "favorite") then return json({ data = { { id = 8, name = "Loved", rootPlace = { id = 80 } }, { id = 11, name = "Gone" } } }) end
		if string.find(url, "/votes") then return json({ data = { { upVotes = 3, downVotes = 1 } } }) end
		if string.find(url, "/media") then return json({ data = { { imageId = 555 }, { videoHash = "x" } } }) end
		if string.find(url, "/universe$") then return json({ universeId = 9 }) end
		if string.find(url, "avatar%.roblox") then return json({ playerAvatarType = "R6" }) end
		local id = tonumber(string.match(url, "universeIds=(%d+)"))
		return json({ data = { { rootPlaceId = id * 10, name = `Number {id}`, description = "About it", creator = { name = "Somebody" }, playing = 5, visits = 1500, favoritedCount = 2, maxPlayers = 30 } } })
	end
	services.HttpService.UrlEncode = function(_, text) return (string.gsub(text, " ", "%%20")) end
	local me = services.Players.LocalPlayer
	me.UserId, me.DisplayName = 1, "Tester"
	me.GetFriendsOnlineAsync = function() return {
		{ VisitorId = 2, UserName = "idle", DisplayName = "Idle", LastLocation = "Website" },
		{ VisitorId = 3, UserName = "ann", DisplayName = "Ann", LastLocation = "Tiny Tanks!", PlaceId = 90, GameId = "server-1" },
	} end
	local everyone = { { Id = 3, Username = "ann", DisplayName = "Ann" }, { Id = 4, Username = "zoe", DisplayName = "" } }
	for i = 1, 70 do table.insert(everyone, { Id = 100 + i, Username = "x", DisplayName = string.format("Away %02d", i) }) end
	local teleports, failed = {}, h.signal()
	services.TeleportService = {
		TeleportInitFailed = failed,
		Teleport = function(_, place, player) table.insert(teleports, `{place} {player == me}`) end,
		TeleportToPlaceInstance = function(_, place, server) table.insert(teleports, `{place} {server}`) end,
	}

	-- --- an avatar ---
	local AssetType, AccessoryType = env.Enum.AvatarAssetType, env.Enum.AccessoryType
	local function describe(shirt)
		local self = { Shirt = shirt, Pants = 0, GraphicTShirt = 0, Face = 0, WidthScale = 1, HeightScale = 1, HeadScale = 1, ProportionScale = 0, BodyTypeScale = 0, DepthScale = 1, list = {}, alive = true }
		function self:GetAccessories() return table.clone(self.list) end
		function self:SetAccessories(list) self.list = list end
		function self:Clone() local copy = table.clone(self) copy.list = table.clone(self.list) return copy end
		function self:Destroy() self.alive = false end
		return self
	end
	local own = describe(21)
	own.list = { { AssetId = 31, AccessoryType = AccessoryType.Hat, Order = 1 }, { AssetId = 32, AccessoryType = AccessoryType.Hat, Order = 1 }, { AssetId = 33, AccessoryType = AccessoryType.Hat, Order = 1 }, { AssetId = 41, AccessoryType = AccessoryType.Hair, Order = 1 } }
	local drawn = {}
	services.Players.GetHumanoidDescriptionFromUserIdAsync = function() return own end
	services.Players.GetHumanoidDescriptionFromOutfitIdAsync = function(_, id) return describe(id) end
	services.Players.CreateHumanoidModelFromDescriptionAsync = function(_, description, rig)
		table.insert(drawn, { description = description, rig = rig.Name })
		local model = env.Instance.new("Model")
		model.fake.GetBoundingBox = function() return CF.new(0, 3, 0), V3.new(4, 6, 2) end
		model.fake.GetPivot = function() return CF.new() end
		model.fake.PivotTo = function() end
		return model
	end
	local items = { Hat = { { 31, "Old hat" }, { 34, "New hat" } }, HairAccessory = { { 42, "Hair" } }, Shirt = { { 21, "Shirt" } }, WalkAnimation = { { 51, "Walk" } } }
	local readable, prompted, saves, answer = false, 0, {}, "Success"
	local completed, savedSignal = h.signal(), h.signal()
	local function once(signal) return { Once = function(_, fn) local c c = signal:Connect(function(...) c:Disconnect() fn(...) end) return c end } end
	local function pagesOf(list, size)
		local at = 0
		local pages = { IsFinished = #list <= size }
		function pages:GetCurrentPage() return table.move(list, at + 1, math.min(at + size, #list), 1, {}) end
		function pages:AdvanceToNextPageAsync() at += size self.IsFinished = at + size >= #list end
		return pages
	end
	services.Players.GetFriendsAsync = function() return pagesOf(everyone, 50) end
	local loved, favorited, asks = { [50] = true }, h.signal(), {}
	local rating = "Completed"
	services.SocialService = { PromptRateExperienceAsync = function() table.insert(asks, "rate") return { Name = rating } end }
	services.AvatarEditorService = {
		PromptSetFavoriteCompleted = once(favorited),
		GetFavoriteAsync = function(_, place) return loved[place] == true end,
		PromptSetFavorite = function(_, place, _, on) table.insert(asks, `{place} {on}`) task.defer(favorited.Fire, favorited, env.Enum.AvatarPromptResult[answer]) end,
		PromptAllowInventoryReadAccessCompleted = once(completed),
		PromptSaveAvatarCompleted = once(savedSignal),
		PromptAllowInventoryReadAccess = function() prompted += 1 readable = true task.defer(completed.Fire, completed) end,
		GetInventoryAsync = function(_, types)
			assert(readable, "not allowed")
			local list = {}
			for _, kind in types do for _, item in items[kind.Name] or {} do table.insert(list, { AssetId = item[1], Name = item[2], AssetType = kind.Name }) end end
			return pagesOf(list, 30)
		end,
		GetOutfitsAsync = function() return pagesOf({ { Id = 71, Name = "Knight", OutfitType = "Avatar" } }, 30) end,
		GetAccessoryType = function(_, kind) return if kind == AssetType.Hat then AccessoryType.Hat else AccessoryType.Hair end,
		GetAvatarRulesAsync = function() return { BasicBodyColorsPalette = { { HexColor = "#ff0000", Name = "Red" } }, Scales = { Width = { Min = 0.7, Max = 1 } } } end,
		PromptSaveAvatar = function(_, description, rig) table.insert(saves, { description = description, rig = rig.Name }) task.defer(savedSignal.Fire, savedSignal, env.Enum.AvatarPromptResult[answer]) end,
	}

	local W = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "x", Store = false })
		W:AddTab({ Name = "Main" }) W:AddRobloxTab() W:AddSettingsTab() return W]])()
	task.wait(0.05)
	W:Open()
	task.wait(0.05)
	local window = root:find("Roblox")
	while window and not window:find("Canvas") and window.Name do -- the tab has that name too
		window = nil
		for _, object in root:GetDescendants() do if object.Name == "Roblox" and object:FindFirstChild("Header") then window = object end end
	end
	is(window.Visible, false, "no window until it is opened")
	local page = root:find("Drawer"):find("Pages"):find("Roblox")
	local function open(name) click(page:find(name):find("Action")) task.wait(0.05) end
	local canvas = nil
	local function screen() -- the one in front
		local top
		for _, child in canvas:GetChildren() do if child.Name == "Screen" then top = child end end
		return top
	end
	open("Open the main menu")
	canvas = window:find("Canvas")
	is(window.Visible, true, "in a window of its own")
	is(window.Size.X.Offset <= 1000 and window.Size.Y.Offset <= 700, true, "that fits the screen")
	is(math.abs(window.Size.X.Offset / (window.Size.Y.Offset - 48) - 16 / 9) < 0.01, true, "in the shape of a TV")

	-- --- home and games ---
	local rows = screen():find("Rows")
	is(`{rows:find("Recently Played"):find("Number 7") ~= nil} {rows:find("Favorites"):find("Loved") ~= nil} {rows:find("Favorites"):find("Gone")} {rows:find("Top Trending"):find("Game 9") ~= nil} {rows:find("Game 10")}`, "true true nil true nil", "the games on the home page")
	is(`{screen():find("Activity"):find("Ann") ~= nil}`, "true", "and friends")
	click(screen():find("Games"))
	rows = screen():find("Rows")
	is(`{rows:find("Top Trending"):find("Game 24") ~= nil} {rows:find("Game 25")} {rows:find("Popular"):find("Five") ~= nil}`, "true nil true", "a row for each list, not too long")
	click(rows:find("Five"))
	task.wait(0.05)
	is(`{screen():find("Picture").Image} {screen():find("About").Text}`, "rbxassetid://555 About it", "the page of a game")
	is(screen():find("Liked").Size.X.Scale, 0.75, "how many like it")
	local function toast() local last for _, object in root:GetDescendants() do if object.ClassName == "TextLabel" and (string.find(object.Text, "favorites", 1, true) or string.find(object.Text, "rat", 1, true)) then last = object.Text end end return last end
	local star = screen():find("Favorite")
	local on = star.BackgroundColor3
	is(on == screen():find("Like").BackgroundColor3, false, "it is a favorite already")
	answer = "PermissionDenied"
	click(star)
	task.wait(0.05)
	is(`{asks[1]} {star.BackgroundColor3 == on}`, "50 false true", "still one if the player says no")
	answer = "Success"
	click(star)
	task.wait(0.05)
	is(`{asks[2]} {star.BackgroundColor3 == on}`, "50 false false", "not one any more")
	click(star)
	task.wait(0.05)
	is(`{asks[3]} {star.BackgroundColor3 == on}`, "50 true true", "and again")
	click(screen():find("Like"))
	is(#asks, 3, "another game can't be rated")
	click(screen():find("Play"))
	is(table.concat(teleports, ", "), "50 true", "Play joins it")
	failed:Fire({}, nil, "somebody else")
	failed:Fire(me, nil, "not allowed")
	is(`{env.clipboard} {failed:Count()}`, "https://www.roblox.com/games/50 0", "not allowed: there is the link")
	click(screen():find("Back"))
	is(screen():find("Rows") ~= nil, true, "back to the list")

	click(screen():find("Home"))
	click(screen():find("Rows"):find("Recently Played"):find("Number 7"))
	task.wait(0.05)
	click(screen():find("Like"))
	click(screen():find("Dislike"))
	is(`{asks[4]} {asks[5]}`, "rate rate", "this one can")
	is(toast(), "Roblox has your rating.", "and it says so")
	rating = "NotAllowed"
	click(screen():find("Like"))
	is(toast(), "Couldn't rate it: Roblox doesn't let you rate this game now", "or why not")
	click(screen():find("Back"))
	is(screen():find("Settings"), nil, "nothing to set without the files")

	local box = screen():find("Box")
	box.Text = " tiny tanks "
	box:CaptureFocus()
	box:ReleaseFocus(true)
	task.wait(0.05)
	is(`{screen():find("Tiny Tanks!") ~= nil} {string.find(asked[#asked], "searchQuery=tiny%20tanks&", 1, true) ~= nil}`, "true true", "the search")
	click(screen():find("Back"))

	click(screen():find("Friends"))
	task.wait(0.05)
	local list = screen():find("List")
	is(`{list:find("Ann").Position.X.Offset < list:find("Idle").Position.X.Offset}`, "true", "who plays comes first")
	is(`{list:find("Idle").Position.Y.Offset} {list:find("Away 01").Position.X.Offset}`, "12 1260", "then those who are online, then the others")
	is(`{list:find("Away 70")} {list:find("zoe")}`, "nil nil", "not all at once")
	list.CanvasPosition = env.Vector2.new(0, 10)
	task.wait(0.05)
	is(`{list:find("Away 70") ~= nil} {list:find("zoe") ~= nil}`, "true true", "but all of them")
	click(list:find("Idle"))
	is(screen():find("List") ~= nil, true, "nothing to join")
	click(list:find("Ann"))
	task.wait(0.05)
	click(screen():find("Join Ann"))
	is(teleports[2], "90 server-1", "joins a friend on their server")

	-- --- the avatar ---
	W:Close() W:Open()
	task.wait(0.05)
	is(`{window.Visible} {screen():find("Join Ann") ~= nil}`, "true true", "still there after closing the menu")
	open("Avatar editor")
	task.wait(0.1)
	local cards = screen():find("Cards")
	is(`{prompted} {#drawn} {drawn[1].rig}`, "1 1 R6", "asked once, drawn as what it is")
	local function worn(name) return cards:find(name):find("Wearing").Visible end
	is(`{worn("Old hat")} {worn("New hat")} {worn("Shirt")}`, "true false true", "what it wears")
	is(screen():find("Save").Visible, false, "nothing to save yet")
	click(cards:find("New hat"))
	local ids = {}
	for _, accessory in own.list do table.insert(ids, accessory.AssetId) end
	is(table.concat(ids, " "), "32 33 41 34", "a fourth hat takes the place of the oldest")
	is(`{worn("Old hat")} {worn("New hat")} {#drawn} {screen():find("Save").Visible}`, "false true 2 true", "and shows")
	click(cards:find("Shirt"))
	is(own.Shirt, 0, "pressed again it comes off")

	local menu = screen():find("Menu")
	click(menu:find("Body"))
	is(menu:find("Skin Tone") ~= nil, true, "the parts of a category")
	click(cards:find("Red"))
	is(own.TorsoColor == env.Color3.new(1, 0, 0), true, "a color for all of it")
	click(menu:find("Scale"))
	local bar = nil
	for _, object in cards:GetDescendants() do if object.Name == "Width" then bar = object end end
	local press = { UserInputType = env.Enum.UserInputType.MouseButton1, Position = V3.new(100, 0, 0) } -- its left end
	bar.InputBegan:Fire(press)
	services.UserInputService.InputEnded:Fire(press)
	is(`{own.WidthScale} {own.DepthScale}`, "0.7 0.85", "a slider, within Roblox's limits")
	click(screen():find("Back"))
	is(menu:find("Recent") ~= nil, true, "back to the categories")
	click(menu:find("Outfits"))
	click(cards:find("Knight"))
	is(`{own.alive} {drawn[#drawn].description.Shirt}`, "false 71", "an outfit replaces all")
	click(screen():find("Switch to R6"))
	is(drawn[#drawn].rig, "R15", "the other kind of body")

	answer = "PermissionDenied"
	click(screen():find("Save"))
	is(`{#saves} {screen():find("Save").Visible}`, "1 true", "not saved if the player says no")
	answer = "Success"
	click(screen():find("Save"))
	is(`{#saves} {saves[2].description.Shirt} {saves[2].rig} {screen():find("Save").Visible}`, "2 71 R15 false", "saved")
	click(screen():find("Back"))
	is(`{#saves} {screen():find("Rows") ~= nil or screen():find("List") ~= nil}`, "2 true", "nothing left to save")

	-- --- a gamepad ---
	local Key = env.Enum.KeyCode
	local function pad(code)
		local event = { UserInputType = env.Enum.UserInputType.Gamepad1, KeyCode = code, Position = V3.zero }
		h.input.held[code] = true
		h.bound["DrawerUI/x/Panel"].fn("", env.Enum.UserInputState.Begin, event)
		h.frame:Fire(0.016)
		h.input.held[code] = nil
		local still = h.bound["DrawerUI/x/Panel"] -- else that closed the menu
		if still then still.fn("", env.Enum.UserInputState.End, event) end
		h.frame:Fire(0.016)
		task.wait(0.05)
	end
	local function lights()
		local names = {}
		for _, object in window:GetDescendants() do if object.Name == "Light" and object.Visible then table.insert(names, object.Parent.Name) end end
		return table.concat(names, " ")
	end
	pad(Key.DPadDown)
	pad(Key.DPadDown)
	is(lights(), "Home", "it reaches what is in the window")
	is(root:find("Ring").Visible, false, "which has its own highlight")
	click(screen():find("Home"))
	pad(Key.ButtonR1) -- to the avatar
	is(screen():find("Cards") ~= nil, true, "the shoulder buttons switch its tabs")
	W:Toast("Stays", "Error", 0)
	pad(Key.ButtonB) -- first the message
	is(screen():find("Cards") ~= nil, true, "B clears a message first")
	pad(Key.ButtonB)
	is(`{window.Visible} {screen():find("Cards")}`, "true nil", "B goes back")
	pad(Key.ButtonB)
	is(`{window.Visible} {W:IsOpen()}`, "false true", "then closes the window")
	pad(Key.ButtonB)
	is(W:IsOpen(), false, "then the menu")

	-- --- without an answer ---
	W:Open()
	down = true
	open("Friends")
	click(screen():find("Search"))
	box = screen():find("Box")
	box.Text = "x"
	box:ReleaseFocus(true)
	task.wait(0.05)
	is(screen():find("Note").Text, "Could not connect to ROBLOX. Please try again later.", "says so")
	W:Destroy()
	is(#root:GetChildren(), 0, "nothing is left")
	down = false
	is(h.frame:Count(), 0, "nor goes on")

	-- --- with the scenes of the old app ---
	local files = h.files
	for _, name in { "room.rbxm", "City.rbxm", "Space.rbxm", "City_Rock.mesh", "ButtonPress.mp3", "MoveSelection.mp3", "ScreenChange.mp3", "SideMenuSlideIn.mp3", "Error.mp3", "ground-rock.png", "music.ogg", "sky-city-up.jpg" } do files[`DrawerUI/xbox/{name}`] = "x" end
	env.getcustomasset = function(path) return `asset:{path}` end
	env.getobjects = function(asset)
		local name = string.match(asset, "(%w+)%.rbxm$")
		local model = env.Instance.new("Model")
		model.Name = name
		if name == "room" then return { model } end
		model:SetAttribute("Ambient", env.Color3.new())
		for i = 1, if name == "City" then 2 else 1 do
			model:SetAttribute(`From{i}`, CF.new(0, 0, 0))
			model:SetAttribute(`To{i}`, CF.new(24, 0, i))
		end
		for _, side in { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" } do model:SetAttribute(`Sky{side}`, `sky-{string.lower(name)}-{string.lower(side)}`) end
		local hill = env.Instance.new("Part")
		hill.Name, hill.Parent = "Hill", model
		hill:SetAttribute("Mesh", "City_Rock")
		hill:SetAttribute("Ground", "rock")
		env.Instance.new("SpecialMesh").Parent = hill
		local lamp = env.Instance.new("Part")
		lamp.Name, lamp.Transparency, lamp.Parent = "Lamp", 0.1, model
		for key, value in { BlinkHalf = 1, BlinkPeriod = 4, BlinkAt = 1, BlinkBy = 0.5 } do lamp:SetAttribute(key, value) end
		for _, move in { "Slide", "Spin" } do
			local part = env.Instance.new("Part")
			part.Name, part.Parent = move, model
			part.fake.GetPivot = function() return CF.new(1, 0, 0) end
			part.fake.PivotTo = function(self, at) part.CFrame = at end
			part:SetAttribute(move, if move == "Slide" then V3.new(100, 0, 0) else V3.new(0, math.pi / 2, 0))
			part:SetAttribute(if move == "Slide" then "SlideTime" else "SpinAt", if move == "Slide" then 10 else V3.zero)
		end
		return { model }
	end
	h.gui.ReducedMotionEnabled = false
	local M = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "m", Store = false })
		W:AddRobloxTab() return W]])()
	M:Open()
	page = root:find("Drawer"):find("Pages"):find("Roblox")
	open("Open the main menu")
	task.wait(0.05)
	for _, object in root:GetDescendants() do if object.Name == "Canvas" then canvas = object end end
	local world = canvas:find("World")
	local function near(value, wanted, what) is(math.abs(value - wanted) < 0.01, true, `{what}: {value}, not {wanted}`) end
	local function shot() for _, name in { "City", "Space" } do local frame = world:FindFirstChild(name) if frame.Visible then return name end end return nil end
	is(shot(), "City", "a world behind the menu")
	local city = world:FindFirstChild("City"):find("City")
	local hill = city:find("Hill"):FindFirstChildOfClass("SpecialMesh")
	is(`{hill.MeshId} {hill.TextureId}`, "asset:DrawerUI/xbox/City_Rock.mesh asset:DrawerUI/xbox/ground-rock.png", "with its terrain")
	local skies = {}
	for _, object in world:GetDescendants() do if object.ClassName == "Decal" and object.Texture ~= "" then table.insert(skies, object.Texture) end end
	is(table.concat(skies, " "), "asset:DrawerUI/xbox/sky-city-up.jpg", "and its sky")
	local tint = city.Parent.ImageColor3
	is(tint.B > tint.G and tint.G > tint.R, true, "all of it in blue")
	h.frame:Fire(2)
	near(city:find("Lamp").Transparency, 0.6, "a light that blinks, at its most")
	near(city:find("Slide").CFrame.Position.X, 21, "something that goes by")
	near(city:find("Spin").CFrame.Position.X, -1, "something that turns around a point")
	near(world:find("Black").BackgroundTransparency, 0.55, "bright between the shots")
	local cameras = {}
	for _, object in world:FindFirstChild("City"):GetDescendants() do if object.ClassName == "Camera" then table.insert(cameras, object.CFrame.Position.X) end end
	table.sort(cameras)
	near(cameras[1], 0, "the sky stays far away")
	near(cameras[2], 2, "the camera moves")
	h.frame:Fire(21.9)
	near(world:find("Black").BackgroundTransparency, 0.0458, "dark at the end of one")
	h.frame:Fire(24)
	is(shot(), "City", "the second shot")
	h.frame:Fire(24)
	is(shot(), "Space", "the next world")
	h.frame:Fire(24)
	is(shot(), "City", "and again from the start")
	local music = root:find("Music")
	h.beat:Fire(0.016)
	is(`{music.IsPlaying} {music.Looped} {music.Volume} {music.SoundId}`, "true true 0.5 asset:DrawerUI/xbox/music.ogg", "the old music")
	M:Close()
	h.beat:Fire(0.016)
	is(music.IsPlaying, false, "only while the menu is open")
	local before = city:find("Slide").CFrame.Position.X
	h.frame:Fire(1)
	is(city:find("Slide").CFrame.Position.X, before, "still while the menu is closed")
	M:Open()
	local function heard(run) -- what it plays, by name
		task.wait(0.15)
		local count, names = #h.played, {}
		run()
		task.wait(0.05)
		for index = count + 1, #h.played do table.insert(names, h.played[index][1]) end
		return table.concat(names, " ")
	end
	is(heard(function() click(screen():find("Settings")) end), "SideMenuSlideIn", "the old sounds, one for each press")
	local switch = screen():find("Moving background")
	is(heard(function() switch.MouseEnter:Fire() end), "MoveSelection", "under the mouse")
	is(heard(function() click(switch) end), "ButtonPress", "not the panel's")
	is(`{world.Visible} {switch:find("State").Text}`, "false Off", "it can be switched off in the settings")
	click(switch)
	is(world.Visible, true, "and on")
	local volume
	for _, object in screen():GetDescendants() do if object.Name == "Music" then volume = object end end
	local left = { UserInputType = env.Enum.UserInputType.MouseButton1, Position = V3.new(100, 0, 0) }
	volume.InputBegan:Fire(left)
	services.UserInputService.InputEnded:Fire(left)
	h.beat:Fire(0.016)
	is(`{music.IsPlaying} {screen():find("Amount").Text}`, "false Off", "no music at 0")
	local middle = { UserInputType = env.Enum.UserInputType.MouseButton1, Position = V3.new(251, 0, 0) }
	volume.InputBegan:Fire(middle)
	services.UserInputService.InputEnded:Fire(middle)
	h.beat:Fire(0.016)
	is(`{music.IsPlaying} {math.round(music.Volume * 100)}`, "true 75", "louder")
	is(heard(function() click(screen():find("Back")) end), "ScreenChange", "another page")
	is(string.find(heard(function() click(page:find("Home") or page:find("Friends"):find("Action")) end), "SoundClick", 1, true) ~= nil, true, "the panel keeps its own")
	click(screen():find("Home"))

	open("Avatar editor")
	task.wait(0.1)
	is(`{world.Visible} {screen():find("View"):find("room") ~= nil} {screen():find("Carpet")}`, "false true nil", "the old room, instead of the world")
	click(screen():find("Full View"))
	is(`{screen():find("Tools").Visible} {screen():find("Categories").Visible}`, "false false", "only the avatar")
	click(screen():find("Back"))
	is(`{screen():find("Tools").Visible} {screen():find("Tools").Position.X.Offset}`, "true 0", "and all of it again")
	click(screen():find("Back"))
	is(`{world.Visible}`, "true", "back in front of the world")
	M:Destroy()
	is(h.frame:Count(), 0, "it stops with the window")
	h.gui.ReducedMotionEnabled = true
	for path in files do if string.find(path, "DrawerUI/xbox/", 1, true) then files[path] = nil end end

	-- --- in VR, beside the menu ---
	me.FindFirstChildOfClass = function() return nil end
	h.vr.VREnabled = true
	h.vr.hands.Head, h.vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0, 5, 0)
	local V = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "v", Store = false, Dashboard = true })
		W:AddTab({ Name = "Main" }) W:AddRobloxTab() W:AddTab({ Name = "Notes", App = true }) W:AddSettingsTab() return W]])()
	task.wait(0.05)
	local function frame() h.frame:Fire(0.016) task.wait(0.02) end
	V:Open()
	frame() frame()
	local bar = root:find("DrawerUI_v_VR_Bar"):find("Dashboard")
	local function sideWith(name)
		for _, way in { "Left", "Right" } do
			local gui = root:find(`DrawerUI_v_VR_Side{way}`)
			if gui and gui:find("Title").Text == name then return gui end
		end
		return nil
	end
	click(bar:find("Apps"):find("Roblox"))
	frame() frame()
	local side = sideWith("Roblox")
	is(`{side.Enabled} {side:find("Canvas") ~= nil} {side:find("Rows"):find("Game 1") ~= nil}`, "true true true", "opens beside the menu, on its first page")
	is(`{side:find("Side").Size.X.Offset} {side:find("Side").Size.Y.Offset <= 768} {side:find("List").Visible}`, "1000 true false", "wide, on a board of its own")
	click(bar:find("Apps"):find("Notes"))
	frame()
	local notes = sideWith("Notes")
	is(`{notes:find("Side").Size.X.Offset < 1000} {notes:find("List").Visible}`, "true true", "another app is as large as the menu")
	click(sideWith("Roblox"):find("Close"))
	frame()
	is(sideWith("Roblox"), nil, "closed")
	click(bar:find("Apps"):find("Roblox"))
	frame()
	is(sideWith("Roblox"):find("Rows"):find("Game 1") ~= nil, true, "and as it was")
	V:Destroy()
end)
