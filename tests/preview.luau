-- Hearing a sound without picking it, with its button or with Y: lune run tests/preview
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root, bound, input, played = h.env, h.root, h.bound, h.input, h.played
local click, is = h.click, h.is
local Enum, V3 = roblox.Enum, roblox.Vector3

h.test(function()
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "v", ButtonIcons = "Text", Store = DrawerUI.FileStore("v") })
		local T = W:AddTab({ Name = "Main" })
		getgenv().Hit = T:AddSound({ Name = "Hit", Flag = "hit", Volume = 60, Default = "Snap", Callback = function() getgenv().calls = (getgenv().calls or 0) + 1 end })
		T:AddDropdown({ Name = "plain", Options = { "a", "b" } })
		W:AddSoundsTab() W:AddSettingsTab() return W]])()
	local screen = root:find("DrawerUI_v")
	local pages = screen:find("Pages")
	W:Open()
	local function heard()
		task.wait(0.05)
		local list = {}
		for index, sound in played do list[index] = `{string.match(sound[2], "[^/]+$")} at {math.round(sound[3] * 100)}` end
		table.clear(played)
		return table.concat(list, ", ")
	end
	heard()
	local POP, SNAP = "15675055424", nil

	-- a script's sound
	local hit = pages:find("Main"):find("Hit")
	click(hit:find("Current"):find("Preview"))
	SNAP = heard()
	is(string.match(SNAP, " at %d+$"), " at 60", "what is picked, at its volume")
	is(hit:find("Menu").Visible, false, "the list stays closed")
	click(hit:find("Current"))
	heard()
	click(hit:find("Pop"):find("Preview"))
	is(`{heard()} {W:Get("hit") == ""} {hit:find("Menu").Visible} {h.genv.calls}`, `{POP} at 60 true true nil`, "one from the list, without picking it")
	is(string.find(screen:find("SoundScript: hit 0").SoundId, POP, 1, true), nil, "the picked one stays loaded")
	click(hit:find("Default - Snap"):find("Preview"))
	is(heard(), SNAP, "the default")
	h.genv.Hit:Play()
	is(heard(), SNAP, "the script still plays what is picked")
	click(hit:find("Current"))
	is(pages:find("plain"):find("Preview"), nil, "not on other dropdowns")

	-- the panel's
	local tabbed = pages:find("Sounds"):find("Message or question")
	local row = h.open(tabbed)
	W:Set("uiVolumeMessage", 50)
	heard()
	click(row:find("Pop"):find("Preview"))
	local half = heard()
	is(`{string.match(half, "^%d+")} {W:Get("uiSoundMessage") == ""}`, `{POP} true`, "without picking it")
	W:Set("uiSoundMessage", "Pop")
	is(heard(), half, "as loud as when it is picked")
	click(row:find("Current"):find("Preview"))
	is(heard(), half, "the picked one")

	-- a gamepad
	local function tap(name)
		local results = {}
		for index, state in { "Begin", "End" } do
			input.held[Enum.KeyCode[name]] = state == "Begin"
			results[index] = bound["DrawerUI/v/Panel"].fn("", Enum.UserInputState[state], { KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Gamepad1, Position = V3.zero }).Name
			h.frame:Fire(0.01)
		end
		task.wait(0.05)
		return table.concat(results, " ")
	end
	local function hint() return string.find(h.hintsIn(screen:find("Hints")), "Y Play sound", 1, true) ~= nil end
	tap("ButtonL1") tap("ButtonR1") -- onto a control
	is(hint(), true, `on the volume, the bar says so: {h.hintsIn(screen:find("Hints"))}`)
	heard()
	is(`{tap("ButtonY")} {heard()}`, `Sink Sink {SNAP}`, "Y plays it, and the game gets none of it")
	-- down, one after the other
	local at = 0
	local function on(object)
		at += 100
		object.fake.AbsolutePosition = roblox.Vector2.new(100, at)
		tap("DPadDown")
	end
	on(hit:find("Current"))
	heard()
	is(`{hint()} {tap("ButtonY")} {heard()}`, `true Sink Sink {SNAP}`, "on the list")
	tap("ButtonA")
	on(hit:find("Pop"))
	heard()
	is(`{hint()} {tap("ButtonY")} {heard()} {W:Get("hit") == ""} {hit:find("Menu").Visible}`, `true Sink Sink {POP} at 60 true true`, "on one in it, without picking it")
	at = 1000
	on(pages:find("plain"):find("Current"))
	is(`{hint()} {tap("ButtonY")}`, "false Pass Pass", "elsewhere Y is the game's")
end)
