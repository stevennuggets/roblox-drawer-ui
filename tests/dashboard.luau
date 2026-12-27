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
	games.fake.DescendantAdded, games.fake.DescendantRemoving = h.signal(), h.signal()
	local function screen(name, on)
		local new = env.Instance.new("ScreenGui")
		new.Name, new.Enabled, new.Parent = name, on, games
		return new
	end
	local health, map, ours = screen("Health", true), screen("Map", false), screen("DrawerUI_other", true)
	local W = env.loadstring([[local DrawerUI = loadstring(game:HttpGet(""))()
		local W = DrawerUI:CreateWindow({ Title = "d", Store = false })
		W:AddTab({ Name = "Main" })
		W:AddTab({ Name = "Aim", Side = "Left" }):AddSlider({ Name = "Speed", Min = 0, Max = 100, Flag = "speed", Default = 0 })
		W:AddTab({ Name = "Map", Side = "Right" }) W:AddOverlaysTab() W:AddSettingsTab() return W]])()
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
	local kept = screen("Kept", true)
	games.fake.DescendantAdded:Fire(kept)
	frame()
	local was = kept.Enabled
	games.fake.DescendantRemoving:Fire(kept)
	frame()
	is(`{was} {kept.Enabled}`, "false true", "what the game takes away is as it was, for when it uses that again")
	kept:Destroy()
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
	W:Set("uiDashboardCurve", 100)
	frame()
	local function surface(way) return root:find(`DrawerUI_d_VR_Side{way}`) end
	local function title(way) return surface(way):find("Title").Text end
	local function holds(way, tab) return surface(way):find("List"):find(tab) ~= nil end
	is(`{title("Left")} {title("Right")}`, "Aim Map", "a tab for each side")
	local function tabs()
		local names = {}
		for _, name in { "Main", "Aim", "Map", "Overlays", "Settings" } do
			if drawer:find("Tabs"):find(name).Visible then table.insert(names, name) end
		end
		return table.concat(names, " ")
	end
	is(tabs(), "Main Overlays Settings", "all others stay in the menu")
	is(`{holds("Left", "Aim")} {holds("Right", "Map")} {drawer:find("Pages"):find("Main") ~= nil}`, "true true true", "with what is in them")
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

	-- each moves by itself, on a dome around the player
	local eyes = V3.new(0, 5, 0)
	local function faces(part)
		return near((part.Position - eyes).Magnitude, (main.Position - eyes).Magnitude) and part.CFrame.LookVector:Dot((eyes - part.Position).Unit) > 0.999
	end
	local function where(part) -- in degrees, to the right and up
		local from = part.Position - eyes
		return math.deg(math.atan2(from.X, -from.Z)), math.deg(math.asin(from.Y / from.Magnitude))
	end
	local function look(right, up) -- where the hand points at
		vr.hands.RightHand = CF.new(eyes) * CF.Angles(0, -math.rad(right), 0) * CF.Angles(math.rad(up), 0, 0)
		frame()
	end
	local function hold(object)
		task.wait(0.35) -- not twice
		object.InputBegan:Fire(press)
	end
	local function drop()
		h.services.UserInputService.InputEnded:Fire(press)
		frame()
	end
	local home, height = where(left)
	local rightAt, mainAt = where(right), where(main)
	is(faces(left) and faces(right) and faces(main), true, "as far away, and all turned to the player")
	look(home, -20)
	hold(surface("Left"):find("Mover"))
	look(home - 20, 10)
	local x, y = where(left)
	is(`{math.round(x - home)} {math.round(y - height)} {faces(left)}`, "-20 30 true", "one goes along the dome")
	is(near(where(right), rightAt) and near(where(main), mainAt), true, "the others stay")
	drop()
	look(0, 0)
	is(math.round((where(left)) - home), -20, "and it stays there")
	W:Close() frame() W:Open() frame()
	is(math.round((where(left)) - home), -20, "also the next time")
	look(home - 20, 10)
	hold(surface("Left"):find("Mover"))
	look(home + 2, -18)
	x, y = where(left)
	is(near(x, home) and near(y, height), true, "near the menu, it snaps to its side")
	drop()
	look(0, -20)
	hold(root:find("Mover"))
	look(0, 30)
	x, y = where(main)
	is(`{math.round(y)} {faces(main)} {near(where(left), home)}`, "50 true true", "so does the menu, without the others")
	look(0.5, -19)
	x, y = where(main)
	is(near(x, 0) and near(y, 0), true, "and snaps between them")
	drop()
	look(home, -20)
	hold(surface("Left"):find("Mover"))
	look(home - 30, 0)
	drop()
	look(home - 30, 0)
	surface("Left"):find("Mover").InputBegan:Fire(press)
	drop()
	surface("Left"):find("Mover").InputBegan:Fire(press)
	drop()
	is(near(where(left), home), true, "pressed twice, it is back")
	-- by a grip
	local Input, Key = h.services.UserInputService, env.Enum.KeyCode
	local function pad(state, code, position)
		local event = { UserInputType = env.Enum.UserInputType.Gamepad1, KeyCode = code, Position = position or V3.zero }
		h.bound["DrawerUI/d/Panel"].fn("", env.Enum.UserInputState[state], event)
		if state == "Begin" then Input.InputBegan:Fire(event, true) elseif state == "End" then Input.InputEnded:Fire(event) end
	end
	look(home, 0)
	pad("Begin", Key.ButtonR1)
	pad("Begin", Key.ButtonL1) -- stretches only the menu
	look(home - 15, 0)
	is(`{math.round((where(left)) - home)} {near(where(main), mainAt)}`, "-15 true", "a grip takes the one it points at")
	local function away(part) return (part.Position - eyes).Magnitude end
	local far = away(left)
	pad("Change", Key.Thumbstick2, V3.new(0, 1, 0))
	for _ = 1, 10 do frame() end
	pad("Change", Key.Thumbstick2, V3.zero)
	is(away(left) > far + 0.1 and near(away(left), away(main)) and near(away(right), away(main)), true, "the stick makes the dome larger, for all")
	pad("End", Key.ButtonL1)
	pad("End", Key.ButtonR1)
	local now = away(main)
	W:Close() frame() W:Open() frame()
	is(near(away(main), now) and near(away(left), now), true, "and that is kept")
	W:ResetPosition()
	drawer.fake.AbsolutePosition = middle - V2.new(200, 250)
	W:Close() frame() W:Open() frame() frame()
	is(near(where(left), home) and near(away(left), far), true, "until the position is reset")

	-- less of a dome
	local function turned(a, b) return math.round(math.deg(math.acos(math.clamp(a.CFrame.LookVector:Dot(b.CFrame.LookVector), -1, 1)))) end
	local full = turned(main, right)
	local function edges() -- how far apart the two are, at the side where they meet
		local half = 200 / 1024 * 2.5
		return ((main.CFrame * V3.new(-half, 0, 0)) - (right.CFrame * V3.new(half, 0, 0))).Magnitude
	end
	W:Set("uiDashboardCurve", 50)
	frame()
	is(math.abs(turned(main, right) - full / 2) <= 1, true, "half the curve, half the angle")
	is(edges() < 0.1, true, "still next to each other")
	local place = main.Position
	W:Set("uiDashboardCurve", 0)
	frame()
	is(turned(main, right) <= 1 and edges() < 0.1, true, "none: a flat wall")
	is(near((main.Position - place).Magnitude, 0), true, "the menu stays")
	W:Set("uiDashboardCurve", 50)
	frame()
	local function spots() return { main.Position, left.Position, right.Position } end
	local function same(a, b)
		for index in a do if (a[index] - b[index]).Magnitude > 0.02 then return false end end
		return true
	end
	look(where(right), -20)
	hold(surface("Right"):find("Mover"))
	look(where(right) + 25, 5)
	local held = spots()
	drop()
	is(same(spots(), held), true, "let go, nothing jumps")
	look(0, -20)
	hold(root:find("Mover"))
	look(-15, 0)
	held = spots()
	drop()
	is(same(spots(), held), true, "nor with the menu")
	local between = turned(main, right)
	W:Close() frame() W:Open() frame() frame()
	is(turned(main, right), between, "and it opens like that")
	W:ResetPosition()
	drawer.fake.AbsolutePosition = middle - V2.new(200, 250)
	W:Close() frame() W:Open() frame() frame()

	-- the bar below the time moves all, the one below the menu only that
	local time = board
	local all = root:find("DrawerUI_d_VR_Bar"):find("Mover")
	all.fake.AbsolutePosition, all.fake.AbsoluteSize = V2.new(414, 420), V2.new(196, 36)
	point(512, 440)
	is(time.CanQuery, true, "the laser stops at it")
	local function parts() return { main, left, right, time } end
	local function between_() -- how far apart they are
		local list = {}
		for i, a in parts() do
			for j, b in parts() do if i < j then table.insert(list, (a.Position - b.Position).Magnitude) end end
		end
		return list
	end
	local function sameGaps(a, b)
		for index in a do if math.abs(a[index] - b[index]) > 0.03 then return false end end
		return true
	end
	local function at() local list = {} for _, part in parts() do table.insert(list, part.Position) end return list end
	local menu = root:find("DrawerUI_d_VR"):find("Mover")
	local first, gaps = at(), between_()
	look(0, -30)
	hold(all)
	look(25, -30)
	is(`{(main.Position - first[1]).Magnitude > 0.5} {sameGaps(between_(), gaps)}`, "true true", "all of it goes along, as it was")
	held = at()
	drop()
	is(same(at(), held), true, "let go, nothing jumps")
	W:Close() frame() W:Open() frame() frame()
	is(sameGaps(between_(), gaps), true, "and so it opens")
	look(0, -30)
	hold(all)
	drop()
	all.InputBegan:Fire(press)
	drop()
	frame()
	is(same(at(), first), true, "pressed twice, it is in front again")

	look(0, -20)
	hold(menu)
	look(0, 15)
	is(`{main.Position.Y > first[1].Y + 0.8} {(time.Position - first[4]).Magnitude < 0.01} {(left.Position - first[2]).Magnitude < 0.01}`, "true true true", "the menu goes alone, without the time")
	held = at()
	drop()
	is(same(at(), held), true, "nothing jumps")
	gaps = between_()
	look(0, -30)
	hold(all)
	look(-20, -25)
	is(sameGaps(between_(), gaps), true, "moved together again, the menu keeps its place among them")
	drop()
	all.InputBegan:Fire(press)
	drop()
	hold(menu)
	drop()
	menu.InputBegan:Fire(press)
	drop()
	frame()
	gaps = between_()
	is(near((main.Position - time.Position).Magnitude, (first[1] - first[4]).Magnitude), true, "the bar of the menu pressed twice: back above the time")
	W:ResetPosition()
	frame() frame()
	is(same(at(), first), true, "the reset puts back all")
	look(0, -20)
	hold(menu)
	look(0, 15)
	look(1, -19)
	drop()
	is(same(at(), first), true, "near the time it snaps back above it")
	local function reach(part) return (part.Position - V3.new(0, 5, 0)).Magnitude end
	look(0, -20)
	hold(menu)
	pad("Change", Key.Thumbstick2, V3.new(0, 1, 0))
	for _ = 1, 10 do frame() end
	pad("Change", Key.Thumbstick2, V3.zero)
	drop()
	is(`{reach(main) > reach({ Position = first[1] }) + 0.1} {near((main.Position - time.Position).Magnitude, (first[1] - first[4]).Magnitude)}`, "true true", "farther away, the time goes along")
	W:ResetPosition()
	W:Set("uiGripMoves", true)
	frame() frame()
	point(512, 384)
	pad("Begin", Key.ButtonR1)
	vr.hands.RightHand = CF.Angles(0, math.rad(-20), 0) * vr.hands.RightHand
	frame()
	is(`{(main.Position - first[1]).Magnitude > 0.3} {(right.Position - first[3]).Magnitude > 0.3}`, "true true", "a grip on the time moves all")
	pad("End", Key.ButtonR1)
	W:ResetPosition()
	frame() frame()

	-- the sticks tilt the one that is held, around its middle
	local function leans(part) return math.round(math.deg(math.asin(part.CFrame.LookVector.Y))) end -- up from level
	local function stick(code, x, y)
		pad("Change", code, V3.new(x, y, 0))
		for _ = 1, 20 do frame() end
		pad("Change", code, V3.zero)
	end
	local level = {}
	for i, part in parts() do level[i] = leans(part) end
	local function tilted() -- how much more than at first
		local list = {}
		for i, part in parts() do table.insert(list, leans(part) - level[i]) end
		return table.concat(list, " ")
	end
	first, gaps = at(), between_()
	point(512, 440)
	hold(all)
	stick(Key.Thumbstick1, 0, 1)
	is(`{leans(time) - level[4] > 10} {leans(main) - level[1] > 10} {near((main.Position - first[1]).Magnitude, 0)} {(time.Position - first[4]).Magnitude > 0.1}`, "true true true true", "the lowest bar leans all of it back, around the menu")
	is(sameGaps(between_(), gaps), true, "as one piece")
	stick(Key.Thumbstick1, 1, 0)
	is(`{sameGaps(between_(), gaps)} {math.abs((left.Position - eyes).Magnitude - (right.Position - eyes).Magnitude) > 0.1}`, "true true", "and turns it")
	stick(Key.Thumbstick1, -1, 0)
	local back, leaned = leans(time), at()
	drop()
	is(`{leans(time) == back} {same(at(), leaned)}`, "true true", "and it stays like that")
	W:Close() frame() W:Open() frame() frame()
	is(`{leans(time) == back} {same(at(), leaned)}`, "true true", "also the next time")
	point(512, 440)
	hold(all)
	vr.hands.RightHand = CF.Angles(0, math.rad(-20), 0) * vr.hands.RightHand
	frame()
	is(`{(main.Position - leaned[1]).Magnitude > 0.3} {sameGaps(between_(), gaps)}`, "true true", "moved, it is still one piece")
	pad("Change", Key.Thumbstick2, V3.new(0, 1, 0))
	for _ = 1, 10 do frame() end
	pad("Change", Key.Thumbstick2, V3.zero)
	held = at()
	drop()
	is(same(at(), held), true, "nothing jumps, farther away either")
	local tip = main.CFrame
	point(512, 384)
	hold(menu)
	vr.hands.RightHand = CF.Angles(0, math.rad(20), 0) * vr.hands.RightHand
	frame()
	held = at()
	is(`{(main.Position - tip.Position).Magnitude > 0.3} {(left.Position - leaned[2]).Magnitude > 0.1} {leans(time) > level[4] + 10}`, "true true true", "the menu moves alone")
	local others = { left.Position, right.Position, time.Position }
	drop()
	is(`{same(at(), held)} {same({ left.Position, right.Position, time.Position }, others)}`, "true true", "and the others stay")
	gaps = between_()
	W:Close() frame() W:Open() frame() frame()
	is(`{sameGaps(between_(), gaps)} {math.abs(leans(time) - back) < 25}`, "true true", "they open like that")
	hold(menu) -- by itself too, the same way: together, that would be its back
	for _ = 1, 8 do stick(Key.Thumbstick1, 1, 0) end
	drop()
	hold(all)
	for _ = 1, 8 do stick(Key.Thumbstick1, 1, 0) end
	local shows = true
	for _, part in parts() do
		local by = part.Position - eyes
		if by.Magnitude < 0.75 or by.Unit:Dot(part.CFrame.LookVector) > -0.2 then shows = false end
	end
	is(shows, true, "never so far that one shows its back or is in the face")
	drop()
	W:ResetPosition()
	frame() frame()
	is(`{tilted()} {same(at(), first)}`, "0 0 0 0 true", "the reset straightens it")
	point(512, 440)
	hold(all)
	stick(Key.Thumbstick1, 0, 1)
	drop()
	for _ = 1, 2 do
		all.InputBegan:Fire(press)
		drop()
	end
	frame()
	is(`{tilted()} {same(at(), first)}`, "0 0 0 0 true", "so does the bar, pressed twice")
	back = leans(time)
	look(0, -20)
	hold(menu)
	stick(Key.Thumbstick2, 1, 0.2)
	is(`{leans(main) - level[1] > 10} {leans(time) == back} {same(at(), first)}`, "true true true", "the right stick does it too, sideways: here only for the menu")
	drop()
	is(same(at(), first), true, "nothing jumps")
	look(where(left), -20)
	hold(surface("Left"):find("Mover"))
	stick(Key.Thumbstick1, 1, 0)
	drop()
	is(`{turned(main, left) ~= between} {leans(right) == level[3]}`, "true true", "a window at the side turns")
	look(0, -20)
	hold(menu)
	for _ = 1, 6 do stick(Key.Thumbstick1, 0, -1) end
	is(leans(main) >= -61 and leans(main) < -50, true, "never so far that its back shows")
	drop()
	for _ = 1, 2 do
		menu.InputBegan:Fire(press)
		drop()
	end
	is(leans(main), level[1], "pressed twice, it is straight again")
	W:ResetPosition()
	frame() frame()
	is(`{tilted()} {same(at(), first)}`, "0 0 0 0 true", "the reset straightens all")

	-- which tabs
	click(drawer:find("Tabs"):find("Settings"))
	is(`{title("Left")} {title("Right")} {tabs()}`, "Aim Map Main Overlays Settings", "another tab in the menu changes nothing at the sides")
	W:Set("uiDashboard", false)
	frame()
	is(`{holds("Left", "Aim")} {drawer:find("Pages"):find("Aim") ~= nil} {tabs()}`, "false true Main Aim Map Overlays Settings", "without it, tabs like the others")
	click(drawer:find("Tabs"):find("Aim"))
	W:Set("uiDashboard", true)
	frame()
	is(`{holds("Left", "Aim")} {drawer:find("Pages"):find("Main").Visible}`, "true true", "the one open goes to the side: the menu shows another")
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

	-- a script without tabs for the sides
	local plain = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "s", Store = false, Dashboard = true })
		W:AddTab({ Name = "A" }) W:AddTab({ Name = "B" }) W:AddTab({ Name = "C" }) W:Open() return W]])()
	task.wait(0.05)
	frame()
	local function side(way) return root:find(`DrawerUI_s_VR_Side{way}`) end
	is(`{side("Left").Enabled} {side("Right").Enabled} {root:find("DrawerUI_s_VR_Bar").Enabled}`, "false false true", "has one window")
	local function fails(options) return not pcall(plain.AddTab, plain, options) end
	is(fails({ Name = "X", Side = "Top" }), true, "no such side")
	plain:AddTab({ Name = "Y", Side = "Left" })
	is(fails({ Name = "Z", Side = "Left" }), true, "one tab each")
	plain:Destroy()
end)
