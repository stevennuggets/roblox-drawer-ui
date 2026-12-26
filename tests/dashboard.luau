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
		W:AddTab({ Name = "Aim" }):AddSlider({ Name = "Speed", Min = 0, Max = 100, Flag = "speed", Default = 0 })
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
	is(`{root:find("DrawerUI_d_VR_Bar").Enabled} {string.match(bar():find("Time").Text, "^[1-9]%d?:%d%d [AP]M$") ~= nil}`, "true true", "a bar with the time")
	local board = root:find("DrawerUI_d_VR_Bar").Adornee
	local drawer = root:find("Drawer")
	local middle = root:find("DrawerUI_d_VR").CanvasSize / 2 -- a window's board has room to grow
	drawer.fake.AbsolutePosition, drawer.fake.AbsoluteSize = middle - V2.new(200, 250), V2.new(400, 500)
	frame()
	local main = root:find("DrawerUI_d_VR").Adornee
	local function near(a, b) return math.abs(a - b) < 0.02 end
	is(near(board.Position.X, main.Position.X) and board.Position.Y < main.Position.Y - 0.6, true, "under the middle window")
	is(board.Position.Z < -1, true, "in front")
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
	is(root:find("DrawerUI_d_VR_Bar").Enabled, false, "the keyboard goes where the bar is")
	box:ReleaseFocus(true)
	frame()
	is(root:find("DrawerUI_d_VR_Bar").Enabled, true, "until it closes")

	-- three windows
	local function surface(way) return root:find(`DrawerUI_d_VR_Side{way}`) end
	local function title(way) return surface(way):find("Title").Text end
	local function holds(way, tab) return surface(way):find("List"):find(tab) ~= nil end
	is(`{title("Left")} {title("Right")}`, "Aim Overlays", "the next tabs, one on each side")
	is(`{holds("Left", "Aim")} {holds("Right", "Overlays")} {drawer:find("Pages"):find("Main") ~= nil}`, "true true true", "with what is in them")
	local left, right = surface("Left").Adornee, surface("Right").Adornee
	is(near(left.Position.X, -right.Position.X) and right.Position.X > 0.8, true, "as far to both sides")
	is(near(left.Position.Y, main.Position.Y), true, "as high")
	for _, side in { left, right } do
		is(side.CFrame.LookVector:Dot((V3.new(0, 5, 0) - side.Position).Unit) > 0.99, true, "turned to the player")
	end
	is(near(left.Position.Z, right.Position.Z) and left.Position.Z > main.Position.Z, true, "around the player")

	-- the laser works on them
	local whole = surface("Left"):find("Side")
	whole.fake.AbsolutePosition, whole.fake.AbsoluteSize = middle - V2.new(200, 250), V2.new(400, 500)
	local function pointAt(part, x, y) -- from its middle
		vr.hands.RightHand = CF.lookAt(V3.new(0, 5, 0), part.CFrame * V3.new(-x / 1024 * 2.5, -y / 768 * 1.875, 0))
		frame()
	end
	local hit = surface("Left"):find("Speed"):find("Hit")
	hit.fake.AbsolutePosition, hit.fake.AbsoluteSize = middle + V2.new(-100, -10), V2.new(200, 20)
	pointAt(left, 0, 0)
	is(`{left.CanQuery} {surface("Left"):find("Dot").Visible}`, "true true", "the laser stops at one")
	local press = { UserInputType = env.Enum.UserInputType.MouseButton1, KeyCode = env.Enum.KeyCode.None, Position = V3.zero }
	hit.InputBegan:Fire(press)
	frame()
	is(W:Get("speed"), 50, "a slider there goes to the laser")
	pointAt(left, 50, 0)
	is(W:Get("speed"), 75, "and follows it")
	pointAt(main, 0, 0)
	h.services.UserInputService.InputEnded:Fire(press)
	pointAt(left, -300, 0)
	is(left.CanQuery, false, "next to it, the laser goes on")

	-- which tabs
	click(surface("Left"):find("Next"))
	frame()
	is(`{title("Left")} {title("Right")}`, "Settings Overlays", "the arrows skip those that show")
	is(drawer:find("Pages"):find("Aim") ~= nil, true, "the one before is back in the menu")
	click(surface("Left"):find("Back"))
	is(title("Left"), "Aim", "and back")
	click(drawer:find("Tabs"):find("Aim"))
	frame()
	is(`{title("Left")} {holds("Left", "Main")} {drawer:find("Pages"):find("Aim") ~= nil}`, "Main true true", "picked in the menu, they swap")
	click(drawer:find("Tabs"):find("Main"))
	is(title("Left"), "Aim", "back again")

	W:Set("uiDashboardWindows", false)
	frame()
	is(`{holds("Left", "Aim")} {surface("Left").Enabled} {drawer:find("Pages"):find("Aim") ~= nil} {bar().Parent ~= nil}`, "false false true true", "one window, if that is picked")
	W:Set("uiDashboardWindows", true)
	frame()
	is(`{title("Left")} {surface("Left").Enabled}`, "Aim true", "three again")

	click(drawer:find("Full"))
	frame()
	is(`{surface("Left").Enabled} {drawer:find("Pages"):find("Aim") ~= nil}`, "false true", "one, as large as it gets")
	click(drawer:find("Full"))
	frame()
	is(`{title("Left")} {surface("Left").Enabled}`, "Aim true", "and back to three")

	dark():Destroy() -- a game that clears its camera
	frame()
	is(dark() ~= nil, true, "stays dark")
	click(bar():find("Close"))
	frame()
	is(`{W:IsOpen()} {dark()} {health.Enabled} {map.Enabled} {root:find("DrawerUI_d_VR_Bar").Enabled} {surface("Left").Enabled}`, "false nil true false false false", "closed: all as it was")
	W:Open()
	frame()
	is(health.Enabled, false, "and again")
	W:Set("uiFloatInVR", false)
	frame()
	is(`{dark()} {health.Enabled} {drawer:find("Pages"):find("Aim") ~= nil} {root:find("Side")}`, "nil true true nil", "only on a board of its own")
	W:Set("uiFloatInVR", true)
	frame()
	is(`{dark() ~= nil} {health.Enabled}`, "true false", "back")
	W:Destroy()
	is(`{dark()} {health.Enabled}`, "nil true", "gone with the window")

	-- the tabs picked are kept
	local function again(text)
		h.files["DrawerUI/s.json"] = text
		local new = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
			local W = DrawerUI:CreateWindow({ Title = "s", Store = DrawerUI.FileStore("s"), Dashboard = true })
			for _, name in { "A", "B", "C", "D" } do W:AddTab({ Name = name }) end
			W:Open() return W]])()
		task.wait(0.05)
		frame()
		local shows = {}
		for _, way in { "Left", "Right" } do
			table.insert(shows, root:find(`DrawerUI_s_VR_Side{way}`):find("Title").Text)
		end
		new:Destroy()
		return table.concat(shows, " ")
	end
	is(again("{}"), "B C", "the next ones at first")
	is(again([[{"sides":{"SideLeft":"D","SideRight":"B"}}]]), "D B", "those picked")
	is(again([[{"sides":{"SideLeft":"gone","SideRight":7}}]]), "B C", "a tab that is gone, or no name")
	is(again([[{"sides":4}]]), "B C", "or nothing like it")
end)
