-- An app that draws itself, in a window of its own: lune run tests/app
local h = require("./harness")
local task = require("@lune/task")
local env, root, services = h.env, h.root, h.services
local is, click = h.is, h.click
local V3, CF, Key = env.Vector3, env.CFrame, env.Enum.KeyCode

h.test(function()
	local log = {}
	local pages, context = 0, nil
	local function said() local text = table.concat(log, " ") table.clear(log) return text end
	env.app = { Name = "Demo", Icon = "🧩", Shape = env.Vector2.new(4, 3), New = function(given)
		context = given
		local content = env.Instance.new("Frame")
		content.Name = "Inside"
		local button = env.Instance.new("TextButton")
		button.Name, button.Parent = "Press me", content
		context.press(button, function() table.insert(log, "pressed") end)
		return {
			Content = content,
			Start = function() table.insert(log, "start") end,
			Back = function() pages -= 1 return pages >= 0 end,
			Step = function(by) table.insert(log, `step {by}`) end,
			Hint = function(key) return if key == "ButtonX" then { does = "Say x", run = function() table.insert(log, "x") end } else nil end,
			Sound = function(effect) table.insert(log, `sound {effect}`) return true end,
			Destroy = function() table.insert(log, "destroyed") end,
		}
	end }
	local W, tab, open = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "x", Store = false })
		W:AddTab({ Name = "Main" }) return W, W:AddApp(app)]])()
	is(type(tab.AddButton), "function", "a tab for the panel")
	is(pcall(W.AddApp, W, { Name = "Second", New = env.app.New }), false, "one for each window")
	W:Open()
	task.wait(0.05)
	local window
	for _, object in root:GetDescendants() do if object.Name == "Demo" and object:FindFirstChild("Header") then window = object end end
	is(`{window.Visible} {said()}`, "false ", "closed at first")
	open()
	local inside = window:find("Inside")
	is(`{window.Visible} {context.shown()} {said()}`, "true true start", "open")
	is(`{math.abs(inside.Size.X.Offset * 3 / 4 - inside.Size.Y.Offset) < 1} {window.Size.Y.Offset - inside.Size.Y.Offset}`, "true 48", "in its shape, below the header")
	click(inside:find("Press me"))
	is(said(), "sound Click pressed", "a press, with its own sound")

	local width = window.Size.X.Offset
	local corner = window:find("Corner")
	local from = { UserInputType = env.Enum.UserInputType.MouseButton1, Position = V3.new(500, 500, 0) }
	corner.InputBegan:Fire(from)
	services.UserInputService.InputChanged:Fire({ UserInputType = env.Enum.UserInputType.MouseMovement, Position = V3.new(450, 500, 0) })
	services.UserInputService.InputEnded:Fire(from)
	is(window.Size.X.Offset, width, "the corner keeps the larger way")
	corner.InputBegan:Fire(from)
	services.UserInputService.InputChanged:Fire({ UserInputType = env.Enum.UserInputType.MouseMovement, Position = V3.new(450, 450, 0) })
	services.UserInputService.InputEnded:Fire(from)
	is(window.Size.X.Offset, width - 50, "resized")
	is(inside.Size.X.Offset, width - 50, "with what is in it")

	local function pad(code)
		local event = { UserInputType = env.Enum.UserInputType.Gamepad1, KeyCode = code, Position = V3.zero }
		h.bound["DrawerUI/x/Panel"].fn("", env.Enum.UserInputState.Begin, event)
		task.wait(0.05)
	end
	pad(Key.ButtonR1)
	pad(Key.ButtonX)
	is(string.gsub(said(), "sound %a+ ?", ""), "step 1 x", "the shoulder buttons and X are the app's")
	pages = 1
	pad(Key.ButtonB)
	is(window.Visible, true, "B goes a page back")
	pad(Key.ButtonB)
	is(`{window.Visible} {W:IsOpen()}`, "false true", "then closes the window, not the menu")
	said()
	open()
	is(string.find(said(), "start"), nil, "it starts once")
	W:Close()
	is(`{window.Visible} {context.shown()}`, "false false", "gone with the menu")
	W:Open()
	is(window.Visible, true, "and back with it")
	click(window:find("Close"))
	is(window.Visible, false, "closed")
	said()
	W:Destroy()
	is(`{said()} {#root:GetChildren()}`, "destroyed 0", "nothing is left")

	-- --- one that only draws, in VR ---
	services.Players.LocalPlayer.FindFirstChildOfClass = function() return nil end
	h.vr.VREnabled = true
	h.vr.hands.Head, h.vr.hands.RightHand = CF.new(0, 5, 0), CF.new(0, 5, 0)
	env.app = { Name = "Plain", New = function() local content = env.Instance.new("Frame") content.Name = "Inside" return { Content = content } end }
	local V = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "v", Store = false, Dashboard = true })
		W:AddTab({ Name = "Main" }) W:AddApp(app) W:AddTab({ Name = "Notes", App = true }) return W]])()
	local function frame() h.frame:Fire(0.016) task.wait(0.02) end
	V:Open()
	frame() frame()
	local apps = root:find("DrawerUI_v_VR_Bar"):find("Apps")
	local function sideWith(name)
		for _, way in { "Left", "Right" } do
			local gui = root:find(`DrawerUI_v_VR_Side{way}`)
			if gui and gui:find("Title").Text == name then return gui end
		end
		return nil
	end
	click(apps:find("Plain"))
	frame() frame()
	local side = sideWith("Plain")
	is(`{side.Enabled} {side:find("Inside").Size.X.Offset} {side:find("Side").Size.X.Offset} {side:find("Side").Size.Y.Offset <= 768}`, "true 1000 1000 true", "beside the menu, wide")
	click(apps:find("Notes"))
	frame()
	is(sideWith("Notes"):find("Side").Size.X.Offset < 1000, true, "another app is as large as the menu")
	click(sideWith("Plain"):find("Close"))
	frame()
	is(sideWith("Plain"), nil, "closed")
	V:Destroy()
end)
