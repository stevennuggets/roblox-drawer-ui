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

	-- the other styles
	local function points(object) return shade(object).Color.Keypoints end
	set("uiAccentStyle", "Still rainbow")
	was = points(track)[1].Value
	step(1)
	is(`{#points(track) > 2} {points(track)[1].Value == was} {h.frame.Count()}`, `true true {frames}`, "a still rainbow, for free")
	is(#points(track) <= 20, true, "Roblox takes no more")
	click(x)
	is(`{look(x)} {x.BackgroundColor3:ToHex()}`, "solid ff0000", "and none on a lit box with text")
	click(x)
	set("uiAccentStyle", "Moving gradient")
	is(#points(track) > 2, true, "a moving gradient")
	was = points(track)[1].Value
	step(1)
	is(points(track)[1].Value ~= was, true, "moves")
	is(points(track)[1].Value:ToHex(), points(track)[#points(track)].Value:ToHex(), "and has no edge where it starts over")
	set("uiAccentStyle", "Shine")
	set("uiRainbowSpeed", 100)
	local lit, red = false, true
	for _ = 1, 25 do
		step(0.1)
		local all = 0
		for _, point in points(track) do if point.Value:ToHex() ~= "ff0000" then all += 1 end end
		lit, red = lit or all > 0, red and all < 10
	end
	is(`{lit} {red}`, "true true", "a streak goes by, the rest keeps its color")
	set("uiAccentStyle", "Pulse")
	is(look(track), "solid", "a pulse needs no gradient")
	now = 100
	h.frame:Fire(0) step(0)
	now = 1000 step(0)
	is(track.BackgroundColor3:ToHex(), "ff0000", "it starts at the first color")
	step(2.5)
	is(track.BackgroundColor3:ToHex(), "0000ff", "to the second")
	click(x)
	is(x.BackgroundColor3:ToHex(), "0000ff", "a box with text too")
	click(x)
	set("uiAccentStyle", "Rainbow fade")
	was = track.BackgroundColor3
	step(1)
	is(`{look(track)} {track.BackgroundColor3 ~= was}`, "solid true", "one color at a time")
	set("uiRainbowColors", "Fire")
	for _ = 1, 10 do
		step(0.5)
		local hue = track.BackgroundColor3:ToHSV()
		is(hue <= 0.15, true, "only the hues that were picked")
	end
	set("uiRainbowColors", "Rainbow")
	set("uiAccentStyle", "Rainbow")
	-- hovering takes a gradient away and gives it back: nothing may be left behind each time
	local function connections() return toggle.Destroying.Count() end
	toggle.MouseEnter:Fire() toggle.MouseLeave:Fire()
	was = connections()
	for _ = 1, 5 do toggle.MouseEnter:Fire() toggle.MouseLeave:Fire() end
	is(connections(), was, "no connections pile up")

	-- each letter
	local function letters(object)
		local list = {}
		for color, text in string.gmatch(object.Text, '<font color="#(%x+)">(.-)</font>') do table.insert(list, { color = color, text = text }) end
		return list
	end
	label.Text = "a <b>é"
	task.wait(0.05)
	set("uiTextLetters", true)
	is(`{label.RichText} {shade(label)}`, "true nil", "letters instead of a gradient")
	local list = letters(label)
	is(`{#list} {list[1].text}{list[2].text}{list[3].text}{list[4].text}{list[5].text}`, "5 a&lt;b&gt;é", "each one, but not the space")
	is(`{list[1].color} {list[5].color}`, "7cc7ff e0a3ff", "from the first color to the second")
	is(#letters(x), 1, "on buttons too")
	is(letters(x)[1].text, "x", "with their text")
	label.Text = "new"
	task.wait(0.05)
	is(`{#letters(label)} {letters(label)[1].text}`, "3 n", "and a new text")
	label.Text = string.rep("ab", 500)
	task.wait(0.05)
	is(`{#letters(label)} {#letters(label)[1].text}`, "200 5", "a long one shares colors")
	label.Text = "one\ntwo"
	task.wait(0.05)
	is(letters(label)[1].color == letters(label)[4].color, true, "lines start with the same color")
	is(string.find(label.Text, "\n") ~= nil, true, "and stay lines")
	set("uiTextStyle", "Rainbow")
	was = label.Text
	step(1) step(1)
	is(label.Text ~= was, true, "they move")
	is(letters(label)[1].color ~= letters(label)[3].color, true, "the last isn't the first again")
	toggle.Visible = false
	was = label.Text
	step(1) step(1)
	is(label.Text, was, "not while it is hidden")
	toggle.Visible = true
	set("uiTextLetters", false)
	is(`{label.Text} {label.RichText} {look(label, "TextColor3")}`, "one\ntwo false rainbow", "and back")
	is(`{x.Text} {x.RichText}`, "x false", "on buttons")
	set("uiTextStyle", "Gradient")
	label.Text = "tog"

	-- text outline
	local function around(object) return object:FindFirstChild("TextOutline") end
	is(around(label), nil, "none at first")
	set("uiTextOutlineSize", 1.5)
	is(`{around(label).Thickness} {around(label).Color:ToHex()} {around(label).ApplyStrokeMode.Name}`, "1.5 000000 Contextual", "black")
	is(outline(x).Name == "TextOutline" or not around(x), false, "a button keeps its border next to it")
	set("uiTextOutlineOpacity", 50)
	set("uiTextOutlineStyle", "Gradient")
	is(`{look(around(label), "Color")} {around(label).Transparency}`, "#000000 #b44dff 0.5", "a gradient")
	local menu = h.open(h.within(pages:find("Overlays"), "Text", "Alignment"))
	local missing = 0
	for _, object in pages:GetDescendants() do
		if (object.real:IsA("TextLabel") or object.real:IsA("TextButton")) and object.Text ~= "" and not around(object) then missing += 1 end
	end
	is(missing, 0, "on every text, also one that was just made")
	set("uiTextOutlineSize", 0)
	is(around(label), nil, "off")

	-- an overlay
	local overlay
	for _, object in screen:GetDescendants() do if object.Name == "O" and object:find("Controls") then overlay = object end end
	local text = overlay:find("Text")
	is(`{look(overlay)} {look(text, "TextColor3")} {look(outline(overlay), "Color")}`, "solid solid solid", "overlays keep their own look")
	local tab = pages:find("Overlays")
	click(h.open(tab:find("Change the look of")):find("O"))
	local function pick(group, option) click(h.open(h.within(tab, group, "Style")):find(option)) end
	local function type_(group, name, value)
		local box = h.within(tab, group, name):find("Value")
		box.Text = value
		box.FocusLost:Fire()
		task.wait(0.05)
	end
	for _, name in { "Text", "Text outline", "Outline" } do -- unfold them
		for _, object in tab:GetDescendants() do
			if object.Name == name and object:FindFirstChild("Heading") then click(object:FindFirstChild("Heading")) end
		end
	end
	is(h.within(tab, "Text", "Style").Visible, true, "unfolded")
	is(h.within(tab, "Text", "Color each letter").Visible, false, "one color: no letters to color")
	pick("Text", "Rainbow")
	is(`{h.within(tab, "Text", "Color each letter").Visible} {h.within(tab, "Text", "Color").Visible}`, "true false", "a rainbow has no color to pick")
	is(h.within(tab, "Outline", "Second color").Visible, false, "one color")
	pick("Outline", "Gradient")
	is(h.within(tab, "Outline", "Color").Visible and h.within(tab, "Outline", "Second color").Visible, true, "two colors")
	type_("Outline", "Opacity", "25")
	is(`{look(overlay)} {look(text, "TextColor3")} {look(outline(overlay), "Color")} {outline(overlay).Transparency}`, "solid rainbow #1e252e #b44dff 0.75", "each part")
	W:Close()
	was = shade(text).Color.Keypoints[1].Value:ToHex()
	step(1)
	is(shade(text).Color.Keypoints[1].Value:ToHex() ~= was, true, "a pinned one moves while the panel is closed")
	W:Open()
	click(h.within(tab, "Text", "Color each letter"):find("Color each letter"))
	step(1) step(1)
	is(`{#letters(text)} {letters(text)[1].text}`, "1 o", "each letter")
	is(h.within(tab, "Text outline", "Style").Visible, false, "no outline: nothing more to set")
	type_("Text outline", "Thickness", "2")
	is(h.within(tab, "Text outline", "Style").Visible, true, "with one there is")
	pick("Text outline", "Rainbow")
	is(`{around(text).Thickness} {look(around(text), "Color")} {around(overlay:find("Title")).Thickness}`, "2 rainbow 2", "text outline, on its name too")
	is(around(label), nil, "not on the panel")
	pick("Text outline", "Solid")
	pick("Text", "Solid")
	is(`{text.Text} {text.RichText}`, "o false", "plain again")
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
	for key, message in { TextStyle = "TextStyle is one of Solid", RainbowColors = "RainbowColors is one of Rainbow" } do
		local ok, problem = pcall(start, `, {key} = "Rainbows"`)
		is(not ok and string.find(tostring(problem), message) ~= nil, true, `mistake in {key} reported`)
	end
	-- a control that is added while letters are on
	local late = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "late", Open = true, TextStyle = "Gradient", TextLetters = true })
		local T = W:AddTab({ Name = "Main" })
		T:AddToggle({ Name = "ab", Info = "x" }) T:AddGroup({ Name = "gr", Info = "x" }) return W]])()
	task.wait(0.05)
	local function plain(name) return (string.gsub(late.Gui:find(name):find("Label").Text, "<.->", "")) end
	is(`{plain("ab")}, {plain("gr")}`, "ab  (i), gr  (i)", "its name can be read")
	late:Destroy()

	-- only what can be seen moves
	local moving = env.loadstring([[local W = loadstring(game:HttpGet(""))():CreateWindow({ Title = "moving", Open = true, TextStyle = "Rainbow", OutlineStyle = "Rainbow" })
		for _, name in { "One", "Two" } do W:AddTab({ Name = name }):AddTextbox({ Name = "in " .. name }) end return W]])()
	local function first(name, part)
		local object = moving.Gui:find(name):find(part)
		return (if part == "Box" then object:FindFirstChildOfClass("UIStroke") else object):FindFirstChild("Shade").Color.Keypoints[1].Value:ToHex()
	end
	local function colors(name) return `{first(name, "Label")} {first(name, "Box")}` end
	local one, two = colors("in One"), colors("in Two")
	now += 1
	h.frame:Fire()
	task.wait(0.05)
	is(`{colors("in One") ~= one} {colors("in Two") == two}`, "true true", "a page that is hidden stands still")
	is(first("in One", "Box") ~= string.sub(one, 8), true, "outlines move too")
	click(moving.Gui:find("Tabs"):find("Two"))
	now += 1
	h.frame:Fire()
	task.wait(0.05)
	is(colors("in Two") ~= two, true, "until it is opened")
	moving:Destroy()
end)
