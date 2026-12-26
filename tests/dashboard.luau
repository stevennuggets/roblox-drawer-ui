-- The menu as a headset's own, with the game dark around it: lune run tests/dashboard
local h = require("./harness")
local task = require("@lune/task")
local env, root, vr, gui, camera = h.env, h.root, h.vr, h.gui, h.camera
local is, click = h.is, h.click
local V2, V3, CF = env.Vector2, env.Vector3, env.CFrame

h.test(function()
	gui.ReducedMotionEnabled = true
	vr.VREnabled = true
	vr.hands.Head, vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0.3, 4.6, 0)
	local games = env.Instance.new("Folder") -- the game's own UI
	h.services.Players.LocalPlayer.FindFirstChildOfClass = function() return games end
	games.fake.DescendantAdded = h.signal()
	local function screen(name, on)
		local new = env.Instance.new("ScreenGui")
		new.Name, new.Enabled, new.Parent = name, on, games
		return new
	end
	local health, map, ours = screen("Health", true), screen("Map", false), screen("DrawerUI_other", true)
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "d", Store = false })
		W:AddTab({ Name = "Main" })
		W:AddOverlaysTab() W:AddSettingsTab() return W]])()
	task.wait(0.05)
	local function frame() h.frame:Fire(0.016) task.wait(0.02) end
	local function dark() return camera:FindFirstChild("DrawerUI_Dark") end
	local function bar() return root:find("Dashboard") end

	W:Open()
	frame()
	is(`{dark()} {health.Enabled} {bar()}`, "nil true nil", "off unless picked")
	W:Set("uiDashboard", true)
	frame()
	is(`{math.round(dark().TintColor.R * 100)} {health.Enabled} {map.Enabled} {ours.Enabled}`, "15 false false true", "the game goes dark, and its UI away")
	is(`{bar().Visible} {string.match(bar():find("Time").Text, "^[1-9]%d?:%d%d [AP]M$") ~= nil}`, "true true", "a bar with the time")
	local board = root:find("DrawerUI_d_VR_Bar").Adornee
	is(board.Position.Y < 5 and board.Position.Z < -1, true, "in front, below")
	health.Enabled = true
	frame()
	is(health.Enabled, false, "also if the game turns it on again")
	W:Set("uiDashboardDark", 50)
	frame()
	is(math.round(dark().TintColor.R * 100), 50, "as dark as picked")

	bar().fake.AbsolutePosition, bar().fake.AbsoluteSize = V2.new(192, 348), V2.new(640, 72)
	local function point(x, y)
		vr.hands.RightHand = CF.lookAt(V3.new(0.3, 4.6, 0), board.CFrame * V3.new(-(x / 1024 - 0.5) * 2.5, (0.5 - y / 768) * 1.875, 0))
		frame()
	end
	point(512, 384)
	is(board.CanQuery, true, "the laser stops at the bar")
	point(512, 700)
	is(board.CanQuery, false, "and goes on next to it")

	local box = env.Instance.new("TextBox")
	box.Parent = root
	box:CaptureFocus()
	frame()
	is(bar().Visible, false, "the keyboard goes where the bar is")
	box:ReleaseFocus(true)
	frame()
	is(bar().Visible, true, "until it closes")

	dark():Destroy() -- a game that clears its camera
	frame()
	is(dark() ~= nil, true, "stays dark")
	click(bar():find("Close"))
	frame()
	is(`{W:IsOpen()} {dark()} {health.Enabled} {map.Enabled} {bar().Visible}`, "false nil true false false", "closed: all as it was")
	W:Open()
	frame()
	is(health.Enabled, false, "and again")
	W:Set("uiFloatInVR", false)
	frame()
	is(`{dark()} {health.Enabled}`, "nil true", "only on a board of its own")
	W:Set("uiFloatInVR", true)
	frame()
	is(`{dark() ~= nil} {health.Enabled}`, "true false", "back")
	W:Destroy()
	is(`{dark()} {health.Enabled}`, "nil true", "gone with the window")
end)
