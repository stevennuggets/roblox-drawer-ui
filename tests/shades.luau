-- Gradients and the rainbow: lune run tests/shades
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, root = h.env, h.root
local click, is = h.click, h.is
local Color3, Vector3 = roblox.Color3, roblox.Vector3

local now = 100 -- the clock stands still, so the rainbow is where the test wants it
env.os = setmetatable({ clock = function() return now end }, { __index = os })

local make = [[local DrawerUI = loadstring(game:HttpGet(""))()
	local W = DrawerUI:CreateWindow({ Title = "s", Open = true, Store = DrawerUI.FileStore("s") OPTIONS })
	local T = W:AddTab({ Name = "Main" })
	T:AddToggle({ Name = "tog", Flag = "tog", Default = true })
	T:AddSlider({ Name = "sli", Min = 0, Max = 10, Default = 5 })
	T:AddMultiDropdown({ Name = "chips", Options = { "x", "y" }, Default = { "x" }, Flag = "chips" })
	W:AddOverlay({ Name = "O", Text = "o", Pinned = true })
	W:AddOverlaysTab() W:AddSettingsTab() return W]]

h.test(function()
	local W, screen, pages
	local function start(options)
		W = env.loadstring((string.gsub(make, "OPTIONS", options or "")))()
		screen = root:find("DrawerUI_s")
		pages = screen:find("Scroll")
		task.wait(0.05)
	end
	local WHITE = Color3.new(1, 1, 1)
	local function shade(object) return object:FindFirstChild("Shade") end
	-- "solid", or the first and last color of its gradient
	local function look(object, property)
		local gradient = shade(object)
		if not gradient then return "solid" end
		if object[property or "BackgroundColor3"] ~= WHITE then return "tinted" end
		local points = gradient.Color.Keypoints
		return if #points > 2 then "rainbow" else `#{points[1].Value:ToHex()} #{points[2].Value:ToHex()}`
	end
	local function count()
		local n = 0
		for _, object in screen:GetDescendants() do if object.Name == "Shade" then n += 1 end end
		return n
	end
	local function set(flag, value) W:Set(flag, value) task.wait(0.05) end
	local function snapshot() -- every color there is
		local list = {}
		local function inMenu(object) -- a dropdown's options, which are only made once it is opened
			while object and object ~= screen do
				if object.Name == "Menu" then return true end
				object = object.Parent
			end
			return false
		end
		for _, object in screen:GetDescendants() do
			if inMenu(object) then continue end
			if object.real:IsA("GuiObject") then table.insert(list, `{object.Name} {object.BackgroundColor3:ToHex()} {math.round(object.BackgroundTransparency * 100)}`) end
			if object.real:IsA("TextLabel") or object.real:IsA("TextButton") then table.insert(list, object.TextColor3:ToHex()) end
			if object.real:IsA("UIStroke") then table.insert(list, `{object.Color:ToHex()} {object.Transparency}`) end
		end
		return list
	end

	start()
	local frames, before = h.frame.Count(), snapshot()
	is(count(), 0, "none at first")
	local toggle = pages:find("tog"):find("tog")
	local track, fill = toggle:find("Track"), pages:find("sli"):find("Fill")
	local label, drawer = toggle:find("Label"), screen:find("Drawer")
	local x, y = pages:find("chips"):find("x"), pages:find("chips"):find("y")
	local function outline(object) return object:FindFirstChildOfClass("UIStroke") end

	-- each part
	set("uiAccent", Color3.fromHex("#ff0000"))
	set("uiAccentTo", Color3.fromHex("#0000ff"))
	set("uiAccentStyle", "Gradient")
	is(`{look(track)}, {look(fill)}`, "#ff0000 #0000ff, #ff0000 #0000ff", "the accent, on switches and sliders")
	is(`{look(x)} #{x.BackgroundColor3:ToHex()}`, "solid #ff0000", "a lit box has text, which would turn into its background")
	is(look(outline(x), "Color"), "#ff0000 #0000ff", "but its outline can")
	click(toggle)
	is(`{look(track)} {track.BackgroundColor3 ~= WHITE}`, "solid true", "a switch that is off has none")
	click(toggle)
	is(look(track), "#ff0000 #0000ff", "and gets it back")
	is(`{look(drawer)} {look(label, "TextColor3")} {look(outline(y), "Color")}`, "solid solid solid", "nothing else changed")
	set("uiGradientAngle", 90)
	is(shade(fill).Rotation, 90, "its direction")

	set("uiTextStyle", "Gradient")
	is(look(label, "TextColor3"), "#7cc7ff #e0a3ff", "text")
	is(look(x), "solid", "not on a button")
	set("uiOutlineStyle", "Gradient")
	set("uiOutlineOpacity", 40)
	is(`{look(outline(y), "Color")} {math.round(outline(y).Transparency * 100)} {outline(x).Transparency}`, "#1a9fff #b44dff 60 0", "outlines and their opacity, but not of what is lit")
	set("uiBackgroundStyle", "Gradient")
	is(look(drawer), "#06182b #1d0a2e", "the background")
	is(screen:find("Tabs"):find("Settings").BackgroundTransparency, 1, "which shows behind the tabs")
	set("uiCardStyle", "Gradient")
	is(`{look(toggle)}, {look(screen:find("Header"))}`, "#0c2036 #25113a, #0c2036 #25113a", "cards and the header")
	toggle.MouseEnter:Fire()
	is(`{look(toggle)} {toggle.BackgroundColor3 ~= WHITE}`, "solid true", "a control still lights up under the mouse")
	toggle.MouseLeave:Fire()
	is(look(toggle), "#0c2036 #25113a", "and goes back")
	is(h.frame.Count(), frames, "a gradient costs nothing per frame")

	-- the rainbow
	set("uiAccentStyle", "Rainbow")
	is(look(track), "rainbow", "rainbow")
	is(h.frame.Count(), frames + 1, "which moves")
	local function first() return shade(track).Color.Keypoints[1].Value:ToHex() end
	local function step(seconds) now += seconds h.frame:Fire(seconds) end
	step(1)
	local was, box = first(), x.BackgroundColor3
	step(1)
	is(first() ~= was and x.BackgroundColor3 ~= box, true, "with lit boxes, which go through its colors")
	was = first()
	step(5)
	is(first(), was, "and starts over")
	set("uiRainbowSpeed", 200)
	step(1)
	was = first()
	step(2.5)
	is(first(), was, "twice as fast")
	click(x)
	was = x.BackgroundColor3
	step(1)
	is(x.BackgroundColor3, was, "a box that isn't lit any more stays")
	set("uiReduceMotion", true)
	step(1)
	was = first()
	step(1)
	is(first(), was, "still with reduced motion")
	set("uiReduceMotion", false)
	W:Close()
	was = first()
	step(1)
	is(first(), was, "and while the panel is closed")
	W:Open()

	-- an overlay
	local overlay
	for _, object in screen:GetDescendants() do if object.Name == "O" and object:find("Controls") then overlay = object end end
	local text = overlay:find("Text")
	is(`{look(overlay)} {look(text, "TextColor3")} {look(outline(overlay), "Color")}`, "solid solid solid", "overlays keep their own look")
	local group = pages:find("O: look")
	local function pick(name, option) click(h.open(group:find(name)):find(option)) end
	pick("Text style", "Rainbow")
	pick("Outline style", "Gradient")
	group:find("Outline opacity"):find("Value").Text = "25"
	group:find("Outline opacity"):find("Value").FocusLost:Fire()
	task.wait(0.05)
	is(`{look(overlay)} {look(text, "TextColor3")} {look(outline(overlay), "Color")} {outline(overlay).Transparency}`, "solid rainbow #1e252e #b44dff 0.75", "each part")
	W:Close()
	was = shade(text).Color.Keypoints[1].Value:ToHex()
	step(1)
	is(shade(text).Color.Keypoints[1].Value:ToHex() ~= was, true, "a pinned one moves while the panel is closed")
	W:Open()
	pick("Text style", "Solid")
	set("uiAccentStyle", "Solid")
	step(1)
	is(h.frame.Count(), frames, "nothing runs without a rainbow")

	-- a color picker, whose bars are only made when it is opened
	local picker = pages:find("Accent color")
	is(picker:find("Hue"), nil, "no bars at first")
	click(picker:find("Swatch"))
	click(picker:find("Swatch"))
	click(picker:find("Swatch"))
	local bars = 0
	for _, child in picker:find("Picker").children do if child:find("Thumb") then bars += 1 end end
	is(bars, 3, "three, also after opening it again")
	local hue = picker:find("Hue")
	is(hue:find("Thumb").Position.X.Scale, 0, "at the color it has: red")
	hue.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.MouseButton1, Position = Vector3.new(200, 0, 0) }) -- it is 200 wide, from 100
	h.input.InputEnded:Fire({ UserInputType = roblox.Enum.UserInputType.MouseButton1 })
	task.wait(0.05)
	is(W:Get("uiAccent"):ToHex(), "00ffff", "and they change it")

	-- the next run, and back to how it was
	task.wait(0.6)
	W:Destroy()
	start()
	drawer, toggle = screen:find("Drawer"), pages:find("tog"):find("tog")
	is(`{look(drawer)}, {look(toggle)}`, "#06182b #1d0a2e, #0c2036 #25113a", "kept")
	click(pages:find("Reset everything to defaults"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(count(), 0, "reset takes them all away")
	local after = snapshot()
	is(#after, #before, "everything is there")
	for index, value in after do is(`{after[index - 1]} > {value}`, `{before[index - 1]} > {before[index]}`, "and looks as at first") end
	W:Destroy()
	h.files["DrawerUI/s.json"] = nil

	start(', BackgroundStyle = "Rainbow", Theme = "Light"')
	is(look(screen:find("Drawer")), "rainbow", "a script can start with one")
	local light = shade(screen:find("Drawer")).Color.Keypoints[1].Value
	is(math.min(light.R, light.G, light.B) >= 0.79, true, "a pale one, for dark text")
	W:Destroy()
	is(h.frame.Count(), 0, "gone with the window")
	is(pcall(start, ', TextStyle = "Rainbows"'), false, "mistake reported")
end)
