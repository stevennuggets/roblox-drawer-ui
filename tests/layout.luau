-- Resizing, side-by-side panes, tab sizes, fullscreen, minimize and fade: lune run tests/layout
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, services, root, bound, input, gui, files, printed, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.printed, h.genv
local run, key, click, is = h.run, h.key, h.click, h.is
local Enum = roblox.Enum

h.test(function()
	run("playground.lua")
	local screen = root:find("DrawerUI_drawer-ui playground")
	local drawer, scroll, tabs, pages = screen:find("Drawer"), screen:find("Scroll"), screen:find("Tabs"), screen:find("Pages")
	local viewport = screen
	local layoutTab = pages:find("Layout")
	local count = 12 -- tabs in the playground
	local function pick(name, option) click(h.open(layoutTab:find(name)):find(option)) end
	local function flip(name) click(layoutTab:find(name):find(name)) end
	local function type_(name, text)
		local box = layoutTab:find(name):find("Value")
		box.Text = text
		box.FocusLost:Fire()
		task.wait(0.05)
	end
	local function drag(grip, fromX, fromY, toX, toY)
		task.wait(0.4) -- not a double click
		grip.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(fromX, fromY, 0) })
		input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = roblox.Vector3.new(toX, toY, 0) })
		input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
		task.wait(0.05)
	end
	local function greyed(name) return layoutTab:find(name):find("Disabled").Visible end
	local function saved() return services.HttpService:JSONDecode(files["DrawerUI/playground.json"]) end
	click(screen:find("Handle"))

	-- dragging the inner edge
	local grip, corner = screen:find("Grip"), screen:find("Corner")
	is(grip.Visible and not corner.Visible, true, "a drawer has an edge to drag")
	drag(grip, 660, 300, 600, 300)
	is(drawer.Size.X.Offset, 400, "right drawer: dragging left widens it")
	is(layoutTab:find("Width"):find("Value").Text, "400px", "the slider follows")
	drag(grip, 600, 300, 990, 300)
	is(drawer.Size.X.Offset, 240, "not below the minimum")
	grip.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(760, 300, 0) })
	input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	is(drawer.Size.X.Offset, 340, "double click: default size")
	pick("Drawer slides in from", "Left")
	drag(grip, 340, 300, 440, 300)
	is(drawer.Size.X.Offset, 440, "left drawer: dragging right widens it")
	is(grip.Position.X.Scale, 1, "its inner edge is the right one")

	-- tab sizes
	local button = tabs:find("Controls")
	is(button.Size.Y.Offset, math.floor((700 - 58 - 50 - 28 - 12 - 4 * (count - 1)) / count), "tabs share a side bar's height")
	pick("Tab size", "Fixed")
	is(button.Size.Y.Offset, 38, "fixed tab height")
	is(greyed("Fixed tab height (left / right bar)"), false, "height usable")
	is(greyed("Fixed tab width (top / bottom bar)"), true, "width not")
	type_("Fixed tab height (left / right bar)", "60")
	is(button.Size.Y.Offset, 60, "tab height changed")

	-- side by side
	is(greyed("Minimum pane size"), true, "no panes in a side drawer")
	pick("Drawer slides in from", "Bottom")
	local pane = scroll:find("Colors pane")
	is(pane.Visible, true, "bottom drawer: panes")
	is(pages:find("Colors").Parent, pane, "the card moved into its pane")
	is(pages:find("Colors").Visible, true, "every section shows")
	is(pane.Size.X.Offset, 320, "fixed tabs: own pane size")
	type_("Pane size (fixed tabs)", "500")
	is(pane.Size.X.Offset, 500, "pane size changed")
	pick("Tab size", "Fill the bar")
	is(pane.Size.X.Offset, 280, "sharing the width, but not below the minimum")
	type_("Minimum pane size", "120")
	is(pane.Size.X.Offset, 120, "a smaller minimum")
	viewport.fake.AbsoluteSize = roblox.Vector2.new(2000, 700)
	pick("Tab bar", "Right")
	is(pane.Size.X.Offset, math.floor((2000 - 52 - 20 - 8 * (count - 1)) / count), "panes share a wide screen")
	viewport.fake.AbsoluteSize = roblox.Vector2.new(1000, 700)
	pick("Tab bar", "Left")
	drag(grip, 500, 220, 500, 120)
	is(drawer.Size.Y.Offset, 580, "bottom drawer: dragging up makes it taller")
	is(greyed("Panes follow the tab size (top / bottom bar)"), true, "following needs a top or bottom bar")
	pick("Tab bar", "Top")
	pick("Tab size", "Fixed")
	type_("Fixed tab width (top / bottom bar)", "200")
	is(button.Size.X.Offset, 200, "fixed tab width")
	flip("Panes follow the tab size (top / bottom bar)")
	is(pane.Size.X.Offset, 200, "panes as wide as the tabs")
	is(greyed("Pane size (fixed tabs)"), true, "no pane size of their own")
	type_("Minimum pane size", "360")
	is(button.Size.X.Offset, 360, "and tabs as wide as the minimum pane")
	scroll.CanvasPosition = roblox.Vector2.new(150, 0)
	task.wait(0.05)
	is(tabs.CanvasPosition.X, 150, "the tab bar scrolls with the panes")
	tabs.CanvasPosition = roblox.Vector2.new(40, 0)
	task.wait(0.05)
	is(scroll.CanvasPosition.X, 40, "and the panes with the tab bar")

	-- picking a tab brings its pane into view; the lit tabs are the panes in sight
	scroll.fake.AbsolutePosition, scroll.fake.AbsoluteSize = roblox.Vector2.new(0, 0), roblox.Vector2.new(1000, 400)
	for index, name in { "Controls", "Text", "Overlay demo", "Colors", "Feedback", "Layout", "Overlays", "Logs", "Profiles", "Settings" } do
		local each = scroll:find(name .. " pane")
		each.fake.AbsolutePosition, each.fake.AbsoluteSize = roblox.Vector2.new((index - 1) * 370, 0), roblox.Vector2.new(360, 400)
	end
	scroll.CanvasPosition = roblox.Vector2.new(0, 0)
	task.wait(0.05)
	local function lit(name) return tabs:find(name):find("Mark").BackgroundTransparency == 0 end
	is(lit("Controls") and lit("Text") and lit("Overlay demo"), true, "panes in sight are lit")
	is(lit("Colors"), false, "others aren't")
	click(tabs:find("Colors"))
	is(scroll.CanvasPosition.X, 470, "scrolled just far enough")

	-- fullscreen
	pick("Drawer slides in from", "Right")
	is(pane.Visible, false, "one page again")
	is(pages:find("Colors").Parent, scroll, "cards back in one list")
	click(screen:find("Full"))
	is(drawer.Size, roblox.UDim2.fromOffset(1000, 700), "fills the screen")
	is(grip.Visible, false, "nothing to resize")
	is(pane.Visible, true, "fullscreen shows panes")
	click(screen:find("Full"))
	is(drawer.Size.X.Offset, 440, "back to its size")
	is(screen:find("Minimize").Visible, false, "only a floating window minimizes")

	-- the switch for panes, where two fit
	local panes = screen:find("Panes")
	is(panes.Visible, false, "too narrow for two")
	local narrow = screen:find("Header"):find("Title").Size.X.Offset
	local W = genv.DrawerUIWindows["drawer-ui playground"]
	W:Set("uiWidth", 900)
	is(`{panes.Visible} {pane.Visible} {screen:find("Header"):find("Title").Size.X.Offset - narrow}`, "true false -32", "wide enough: the switch is there, off, and the title makes room")
	click(panes)
	is(`{pane.Visible} {W:Columns()}`, "true true", "on: panes")
	click(screen:find("Full"))
	is(W:Columns(), true, "fullscreen too")
	click(panes)
	is(`{drawer.Size.X.Offset} {W:Columns()}`, "1000 false", "off, also in fullscreen")
	click(screen:find("Full"))
	is(W:Columns(), false, "and after it")
	click(panes)
	W:Set("uiWidth", 440)
	is(`{panes.Visible} {W:Columns()}`, "false false", "made too narrow: one page")
	click(screen:find("Full"))
	is(W:Columns(), true, "fullscreen has room")
	click(screen:find("Full"))
	W:Set("uiWidth", 900)
	is(W:Columns(), true, "wide again: it was still on")
	task.wait(0.6)
	is(saved().panes, true, "saved")
	pick("Drawer slides in from", "Top")
	is(`{panes.Visible} {W:Columns()}`, "false true", "a top drawer has them anyway")
	pick("Drawer slides in from", "Right")
	click(panes)
	W:Set("uiWidth", 440)

	-- floating: corner, minimize, fade
	pick("Panel", "Floating window")
	is(corner.Visible and not grip.Visible, true, "a window has a corner to drag")
	local at = drawer.Position
	drag(corner, 990, 600, 900, 500)
	is(drawer.Size, roblox.UDim2.fromOffset(350, 480), "corner changes both sizes")
	is(drawer.Position, at, "without moving the window")
	click(screen:find("Minimize"))
	is(drawer.Size.Y.Offset, 58, "minimized to its header")
	is(screen:find("Main").Visible, false, "content hidden")
	click(screen:find("Minimize"))
	is(drawer.Size.Y.Offset, 480, "restored")
	local fader = screen:find("Fader")
	drawer.MouseLeave:Fire()
	click(screen:find("Fade"))
	is(drawer.Parent, fader, "fading on")
	is(math.round(fader.GroupTransparency * 100), 65, "faded while the mouse is elsewhere")
	drawer.MouseEnter:Fire()
	is(fader.GroupTransparency, 0, "solid under the mouse")
	drawer.MouseLeave:Fire()
	type_("Faded opacity (◊)", "50")
	is(fader.GroupTransparency, 0.5, "opacity changed")

	-- saved and restored
	click(screen:find("Full"))
	task.wait(0.6)
	is(saved().full and saved().fade, true, "window state saved")
	is(saved().values.uiWidth, 350, "size saved")
	run("playground.lua")
	screen = root:find("DrawerUI_drawer-ui playground")
	drawer = screen:find("Drawer")
	is(drawer.Size, roblox.UDim2.fromOffset(1000, 700), "fullscreen restored")
	click(screen:find("Full"))
	is(drawer.Size, roblox.UDim2.fromOffset(350, 480), "size restored")
	is(drawer.Position, at, "position restored")
	local reset = screen:find("Reset everything to defaults"):find("Action")
	click(reset)
	click(screen:find("Dialog"):find("OK"))
	is(drawer.Size, roblox.UDim2.fromOffset(340, 700), "reset: a side drawer at the default size")
	is(drawer.Parent, screen:find("Root"), "reset: not faded")

	-- resizing is remembered without a Layout tab too
	genv.DrawerUIWindows["drawer-ui playground"]:Destroy()
	files["DrawerUI/example.json"] = '{"values":{"uiWidth":420}}'
	run("example.lua")
	is(root:find("DrawerUI_Example"):find("Drawer").Size.X.Offset, 420, "saved width without a Layout tab")
end)
