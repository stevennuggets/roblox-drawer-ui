-- The menu has other settings in VR than on a screen: lune run tests/own
local h = require("./harness")
local serde = require("@lune/serde")
local task = require("@lune/task")
local env, root, vr, gui, files = h.env, h.root, h.vr, h.gui, h.files
local is, click = h.is, h.click

h.test(function()
	gui.ReducedMotionEnabled = true
	vr.hands.Head = env.CFrame.new(0, 5, 0)
	-- as 1.79 saved it, for both
	files["DrawerUI/o.json"] = [[{"values":{"uiWidth":400,"uiTheme":"Dark","uiIgnoreSticks":true},"profiles":{"Default":{"speed":5}},"minimized":false,"fade":true,"overlays":{"Clock":{"x":30,"y":40}}}]]
	local W
	local function run(tabs)
		if W then W:Destroy() end
		h.genv.tabs = tabs ~= false
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "o", Store = DrawerUI.FileStore("o") })
			W:AddTab({ Name = "Main" }):AddSlider({ Name = "Speed", Min = 0, Max = 10, Flag = "speed", Default = 0 })
			W:AddOverlay({ Name = "Clock", Text = "12:00" })
			if getgenv().tabs then W:AddLayoutTab() W:AddOverlaysTab() W:AddSoundsTab() W:AddSettingsTab() end
			return W]])()
		task.wait(0.05)
	end
	local function headset(on)
		vr.VREnabled = on
		vr.changed:Fire()
		task.wait(0.05)
	end
	local function saved()
		task.wait(0.7)
		return serde.decode("json", files["DrawerUI/o.json"])
	end
	local function all() return `{W:Get("uiWidth")} {W:Get("uiTheme")} {W:Get("uiMode")} {W:Get("uiIgnoreSticks")} {W:Get("speed")}` end
	local drawer
	local function find() drawer = root:find("Drawer") return drawer end

	run()
	is(all(), "400 Dark Drawer Both 5", "on a screen, all as it was")
	W:Open()
	-- put on while it runs
	headset(true)
	is(all(), "400 Dark Floating Both 5", "VR starts with the same, but as a window")
	W:Set("uiWidth", 500)
	W:Set("uiTheme", "Light")
	W:Set("uiVolumeClick", 30)
	W:Set("speed", 8)
	is(find().Size.X.Offset, 500, "resized")
	task.wait(0.1) -- that one is heard
	local before = #h.played
	headset(false)
	is(all(), "400 Dark Drawer Both 8", "taken off: the menu's as before, the script's own the same")
	is(find().Size.X.Offset, 400, "and it looks like that")
	is(#h.played, before, "without playing the sounds that changed")
	W:Set("uiRadius", 3)
	W:Set("uiMode", "Floating")
	click(find():find("Minimize"))
	headset(true)
	is(`{all()} {W:Get("uiRadius") == 3} {find():find("Main").Visible}`, "500 Light Floating Both 8 false true", "and on again: neither changed the other")
	local file = saved()
	is(`{file.values.uiWidth} {file.vr.values.uiWidth} {file.values.uiRadius} {file.vr.values.uiRadius} {file.minimized} {file.vr.minimized}`, "400 500 3 nil true false", "saved side by side")
	is(file.vr.values.uiMode, nil, "what nobody picked isn't saved as picked")
	is(`{file.overlays.Clock.x} {file.overlays.Clock.vrX}`, "30 30", "places are taken over once")

	-- the next time
	run()
	is(all(), "500 Light Floating Both 8", "started in VR")
	click(root:find("Pages"):find("Reset everything to defaults"):find("Action"))
	if root:find("OK") then click(root:find("OK")) end
	task.wait(0.1)
	is(`{W:Get("uiWidth")} {W:Get("uiTheme")}`, "340 Midnight", "a reset in VR")
	headset(false)
	is(`{W:Get("uiWidth")} {W:Get("uiTheme")} {W:Get("uiRadius")}`, "400 Dark 3", "is only for VR")
	file = saved()
	is(`{file.overlays.Clock.x} {file.overlays.Clock.vrX}`, "30 nil", "also the places")

	-- a script without a Layout tab
	W:Destroy() W = nil
	files["DrawerUI/o.json"] = [[{"values":{"uiWidth":400},"vr":{"values":{"uiWidth":520,"speed":3}}}]]
	run(false)
	W:Open()
	is(find().Size.X.Offset, 400, "its size on a screen")
	headset(true)
	is(find().Size.X.Offset, 520, "and in VR")
	is(saved().vr.values.speed, nil, "only the menu's own settings are in there")

	-- a script's shortcuts: the VR controllers start with the gamepad's buttons, once
	W:Destroy()
	files["DrawerUI/k.json"] = [[{"profile":"Two","profiles":{"Default":{"aim.pad":"ButtonB"},"Two":{"aim":"T","aim.pad":"ButtonL1+ButtonX"}}}]]
	local function start()
		W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "k", Store = DrawerUI.FileStore("k") })
			W:AddTab({ Name = "Main" }):AddKeybind({ Name = "Aim", Flag = "aim", Pad = "ButtonL2", VR = "ButtonY" }) return W]])()
		task.wait(0.05)
	end
	local function three() return `{W:Get("aim")} {W:Get("aim.pad")} {W:Get("aim.vr")}` end
	vr.VREnabled = false
	start()
	is(three(), "T ButtonL1+ButtonX ButtonL1+ButtonX", "as it was before")
	W:Set("aim.pad", "ButtonR1")
	is(three(), "T ButtonR1 ButtonL1+ButtonX", "then each is on its own")
	W:SetProfile("Default")
	is(three(), "None ButtonB ButtonB", "in every profile")
	W:Set("aim.vr", "ButtonY")
	task.wait(0.7)
	W:Destroy()
	start()
	is(three(), "None ButtonB ButtonY", "also the next time")
	W:Destroy()
	files["DrawerUI/k.json"] = nil
	start()
	is(three(), "None ButtonL2 ButtonY", "the script's own to start with")
	local box = root:find("DrawerUI_k"):find("Aim"):find("Key")
	is(box.Text, "None", "the box shows the key")
	headset(true)
	is(root:find("DrawerUI_k_VR"):find("Aim"):find("Key").Text ~= "None", true, "and with the headset on, the button for that")

	for _, bad in { "3", "[]", '{"values":7,"full":"x"}' } do
		W:Destroy() W = nil
		files["DrawerUI/o.json"] = `\{"values":\{"uiWidth":400},"vr":{bad}}`
		run()
		is(W:Get("uiMode"), "Floating", "damaged settings don't stop it")
	end
	W:Destroy()
end)
