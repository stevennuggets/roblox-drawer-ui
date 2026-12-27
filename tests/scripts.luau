-- What a script draws goes in a window of that size: lune run tests/scripts
local h = require("./harness")
local task = require("@lune/task")
local env, root, services = h.env, h.root, h.services
local is, click = h.is, h.click
local V2, V3, CF = env.Vector2, env.Vector3, env.CFrame

h.test(function()
	h.gui.ReducedMotionEnabled = true
	services.Players.LocalPlayer.FindFirstChildOfClass = function() return nil end
	env.shared = {}
	local W = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "x", Store = false })
		W:AddTab({ Name = "Main" }) W:AddExecutorTab() W:AddSettingsTab() return W]])()
	W:Open()
	task.wait(0.05)
	local page = root:find("Drawer"):find("Pages"):find("Executor")
	local function press(name) click(page:find(name):find("Action")) task.wait(0.05) end
	local function run(code) page:find("Code"):find("Box").Text = code task.wait(0.01) press("Run") end
	local function switch()
		for _, object in page:GetDescendants() do if object.Name == "Scripts in windows" and object:FindFirstChild("Track") then click(object) end end
	end
	local function windows()
		local list = {}
		for _, object in root:GetDescendants() do if object.Name == "Script" and object:FindFirstChild("View") then table.insert(list, object) end end
		return list
	end
	local function frame() h.frame:Fire(0.016) task.wait(0.01) end

	-- As Infinite Yield does it: all of it in a holder over the whole screen, some of it past the edge, and kept in variables
	local script = [[local gui = Instance.new("ScreenGui") gui.Name = "aXb" gui.Parent = gethui()
		local holder = Instance.new("Frame") holder.Name = "Holder" holder.BackgroundTransparency = 1 holder.Parent = gui
		local main = Instance.new("Frame") main.Name = "Panel" main.Parent = holder
		local away = Instance.new("Frame") away.Name = "Away" away.Parent = holder
		shared.gui, shared.holder, shared.main, shared.away = gui, holder, main, away]]
	local function at(object, x, y, wide, high) object.fake.AbsolutePosition, object.fake.AbsoluteSize = V2.new(x, y), V2.new(wide, high) end
	local function lay() -- what Roblox would work out
		frame()
		at(env.shared.holder, 0, 0, 1000, 700)
		at(env.shared.main, 750, 480, 250, 220)
		at(env.shared.away, 500, 720, 300, 100)
		for _, window in windows() do for _, object in window:GetDescendants() do if object.Name == "DrawerUI_Stage" then at(object, 0, 0, 1000, 700) end end end
	end

	run(script)
	task.wait(1.05)
	is(`{#windows()} {env.shared.holder.Parent == env.shared.gui}`, "0 true", "off on a flat screen, at first")
	env.shared.gui:Destroy()
	switch()
	run(script)
	is(env.shared.holder.Parent == env.shared.gui, true, "not before the script is done with it")
	task.wait(1.05)
	lay()
	frame() frame()
	local window = windows()[1]
	is(`{#windows()} {window.Visible} {window:find("Title").Text}`, "1 true Script", "in a window")
	is(`{window.Size.X.Offset} {window.Size.Y.Offset}`, "250 268", "as large as what can be seen, and the header")
	local stage = window:find("DrawerUI_Stage")
	is(`{stage.Position.X.Offset} {stage.Position.Y.Offset} {stage.Size.X.Offset} {stage.Size.Y.Offset}`, "-750 -480 1000 700", "which shows that part of the screen")
	at(env.shared.main, 750, 655, 250, 45)
	local place = window.Position
	frame() frame()
	is(`{window.Size.Y.Offset} {window.Position == place}`, "93 true", "smaller when the script folds it, and stays there")
	at(env.shared.main, 900, 0, 50, 40)
	frame()
	is(`{window.Size.X.Offset} {stage.Position.X.Offset}`, "200 -825", "never too narrow for its header")
	env.shared.main.Visible = false
	frame()
	is(window.Visible, false, "the script hides it")
	env.shared.main.Visible = true
	env.shared.gui.Enabled = false
	frame()
	is(window.Visible, false, "or all of it")
	env.shared.gui.Enabled = true
	local late = env.Instance.new("Frame")
	late.Parent = env.shared.gui
	at(late, 0, 0, 20, 20)
	task.wait(0.01)
	frame()
	task.wait(0.45)
	frame()
	is(`{late.Parent == stage} {window.Size.X.Offset}`, "true 950", "what it adds later")
	-- a tooltip that goes along with the mouse
	local wide, main = window.Size.X.Offset, function() return window.Position.X.Offset + stage.Position.X.Offset end
	late:Destroy()
	frame()
	local tooltip = env.Instance.new("Frame")
	tooltip.Parent = env.shared.gui
	task.wait(0.01)
	local stays = main()
	for step = 1, 12 do
		at(tooltip, 300 + step * 5, 300, 200, 96)
		task.wait(0.05)
		frame()
		is(`{window.Size.X.Offset} {main()}`, `200 {stays}`, "doesn't change the window")
	end
	task.wait(0.45)
	frame()
	is(`{window.Size.X.Offset > 200} {main() == stays}`, "true true", "once it rests there is room for it, and the rest stays in its place")
	tooltip:Destroy()
	lay()
	frame() frame()

	-- --- a script's own title that drags its frame ---
	local panel, input = env.shared.main, h.input
	local U2, Press = env.UDim2, { UserInputType = env.Enum.UserInputType.MouseButton1, Position = V3.new(150, 60, 0) }
	window:find("View").fake.AbsolutePosition, window:find("View").fake.AbsoluteSize = V2.new(100, 48), V2.new(250, 220)
	panel.Position = U2.fromOffset(750, 480)
	local from, off = window.Position, stage.Position
	local function dragTo(x, y) panel.Position = U2.fromOffset(750 + x, 480 + y) at(panel, 750 + x, 480 + y, 250, 220) end
	local function hold(x, y) input.mouse = V2.new(x, y) dragTo(x, y) frame() end
	input.mouse = V2.zero
	input.InputBegan:Fire(Press)
	hold(-20, -10) hold(100, 60)
	is(`{window.Size.X.Offset} {window.Position == from + U2.fromOffset(100, 60)} {stage.Position == off - U2.fromOffset(100, 60)}`, "250 true true", "takes the window along, and nothing is cut off")
	input.InputEnded:Fire(Press)
	dragTo(110, 66) -- it glides on
	frame()
	task.wait(0.45)
	frame()
	is(`{panel.Position == U2.fromOffset(750, 480)} {window.Position == from + U2.fromOffset(110, 66)} {stage.Position == off}`, "true true true", "then it is put back on the stage")
	at(panel, 750, 480, 250, 220)
	frame()
	is(`{window.Size.X.Offset} {window.Size.Y.Offset}`, "250 268", "as large as before")
	input.mouse = V2.zero
	input.InputBegan:Fire(Press)
	input.mouse = V2.new(8, 0)
	at(panel, 750, 655, 250, 220)
	frame()
	is(window.Size.Y.Offset, 93, "a click on one that folds is no drag")
	input.InputEnded:Fire(Press)
	at(panel, 750, 480, 250, 220)
	frame() frame()

	-- Attributes of the script's own
	panel:SetAttribute("Title", "fly [speed]")
	W:Set("uiTheme", "Light")
	W:Set("uiScale", 90)
	task.wait(0.05)
	is(math.round(root:find("Drawer"):FindFirstChildOfClass("UIScale").Scale * 100), 90, "don't stop the settings")
	W:Set("uiTheme", "Midnight") W:Set("uiScale", 100)
	task.wait(0.05)

	is(page:find("Show closed windows").Visible, false, "none is closed")
	click(window:find("Close"))
	task.wait(0.05)
	frame()
	is(`{window.Visible} {page:find("Show closed windows").Visible}`, "false true", "put away")
	press("Show closed windows")
	frame()
	is(`{window.Visible} {page:find("Show closed windows").Visible}`, "true false", "and back")
	W:Close()
	frame()
	is(window.Visible, true, "it stays without the menu")
	W:Open()

	-- --- what isn't for a window ---
	run([[local gui = Instance.new("ScreenGui") gui.Name = "DrawerUI_other" gui.Parent = gethui()]])
	local first = env.shared
	env.shared = {}
	switch()
	run(script)
	task.wait(1.05)
	is(`{#windows()} {env.shared.holder.Parent == env.shared.gui}`, "1 true", "switched off, a script is left alone")
	env.shared.gui:Destroy()

	-- --- in VR ---
	h.vr.VREnabled = true
	h.vr.hands.Head, h.vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0, 5, 0)
	W:Set("uiFloatInVR", false) W:Set("uiFloatInVR", true)
	h.vr.changed:Fire()
	task.wait(0.05)
	W:Close() W:Open()
	is(W:Get("uiScriptWindows"), true, "on in VR, at first")
	run(script)
	task.wait(1.05)
	lay()
	frame() frame()
	local boards = {}
	for index = 1, 2 do boards[index] = root:find(`DrawerUI_x_VR_Script{index}`) end
	is(`{boards[1]:find("View") ~= nil} {boards[2]:find("View") ~= nil}`, "true true", "a board for each")
	is(boards[2]:find("DrawerUI_Stage").Size.Y.Offset < 768 - 48 - 36, true, "all of it fits on that")
	is(boards[2]:find("Mover").Visible, true, "with a bar to move it")
	local x = boards[1].Adornee.Position.X
	is(`{x > 1} {boards[2].Adornee.Position.X < -1}`, "true true", "one on the right, one on the left")
	h.vr.hands.Head = CF.new(0, 5, 0) * CF.Angles(0, 1, 0)
	for _ = 1, 20 do frame() end
	is(math.abs(boards[1].Adornee.Position.X - x) < 0.01, true, "it stays when the player looks away")
	is(boards[1].Adornee.CanQuery, false, "the laser goes on beside it")
	h.vr.hands.Head = CF.new(0, 5, 0)

	-- its list follows the laser, also while the menu is closed
	W:Close()
	frame()
	local long = env.Instance.new("ScrollingFrame")
	long.Parent = env.shared.main
	local mine
	for _, object in windows() do if env.shared.main:IsDescendantOf(object) then mine = object end end
	for _, object in { mine, long } do at(object, 0, 0, 1024, 768) end
	long.fake.AbsoluteCanvasSize, long.fake.AbsoluteWindowSize = V2.new(1024, 3000), V2.new(1024, 768)
	local board = mine.Parent.Parent.Adornee
	local function point(down) -- the laser, straight at the board
		local on = board.CFrame * V3.new(0, 0.5 - down, 0)
		h.vr.hands.RightHand = h.camera.CFrame:Inverse() * CF.lookAt(on + board.CFrame.LookVector * -1, on)
		if (h.vr.hands.RightHand.Position - V3.new(0, 5, 0)).Magnitude > (h.camera.CFrame:Inverse() * on - V3.new(0, 5, 0)).Magnitude then
			h.vr.hands.RightHand = h.camera.CFrame:Inverse() * CF.lookAt(on + board.CFrame.LookVector, on)
		end
		frame()
	end
	point(0.6)
	input.InputBegan:Fire(Press)
	point(0.5) point(0.4)
	is(`{long.CanvasPosition.Y > 20} {mine:FindFirstChild("Veil").Active}`, "true true", "scrolls, and what it is let go on isn't pressed")
	input.InputEnded:Fire(Press)
	is(mine:FindFirstChild("Veil").Active, false, "until then")
	h.vr.hands.RightHand = CF.new(0, 5, 0)
	long:Destroy()
	task.wait(0.3) -- a click right after that does not count
	W:Open()
	lay()
	frame()

	env.shared.gui:Destroy()
	frame()
	is(#windows(), 2, "one that is done may show another, for a while")
	run("print(1)")
	is(#windows(), 1, "until the next script")
	h.vr.VREnabled = false
	h.vr.changed:Fire()
	task.wait(0.05)
	is(W:Get("uiScriptWindows"), false, "each has its own choice")
	W:Destroy()
	is(`{first.holder.Parent == first.gui} {#windows()}`, "true 0", "without the menu the script has its own back")
	first.gui:Destroy()
end)
