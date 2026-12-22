-- playground.lua, with the Layout and Settings tabs: lune run tests/playground
local h = require("./harness")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local env, services, root, bound, input, gui, files, printed, genv = h.env, h.services, h.root, h.bound, h.input, h.gui, h.files, h.printed, h.genv
local run, key, click, is = h.run, h.key, h.click, h.is
local Enum = roblox.Enum

h.test(function()
	-- the playground
	local warned = 0
	env.warn = function() warned += 1 end
	run("playground.lua")
	local screen = root:find("DrawerUI_drawer-ui playground")
	local pages = root:find("DrawerUI_drawer-ui playground"):find("Pages")
	local buttons = pages:find("Feedback")
	click(buttons:find("Set every control from code"):find("Action"))
	is(pages:find("Slider (greyed out while the switch is off)"):find("Value").Text, "75%", "slider set from code")
	is(pages:find("Box").Text, "Set from code", "text box set from code")
	click(pages:find("Controls"):find("A switch"):find("A switch"))
	is(pages:find("Multi-select (also needs the switch)"):find("Disabled").Visible, true, "gate follows the switch")
	click(buttons:find("Failing action"):find("Action"))
	task.wait(0.9)
	is(buttons:find("Failing action"):find("Mark").Text, "✕", "failed button")
	is(warned, 1, "failure is reported")
	is(string.find(screen:find("Toast"):find("Message").Text, "failed on purpose", 1, true) ~= nil, true, "in a toast too")
	click(screen:find("Toast"))

	-- keybind control: pressed, then rebound
	local TOGGLE, PANEL = "DrawerUI/drawer-ui playground/Toggle", "DrawerUI/drawer-ui playground/Panel"
	local function press(code)
		local event = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = code }
		input.InputBegan:Fire(event, false)
		for _, action in table.clone(bound) do
			if table.find(action.keys, code) then action.fn("", Enum.UserInputState.Begin, event) end
		end
		input.InputEnded:Fire(event)
		task.wait(0.05)
	end
	local drawer = screen:find("Drawer")
	press(Enum.KeyCode.T)
	is(screen:find("Toast"), nil, "T alone isn't Alt+Shift+T")
	input.held = { [Enum.KeyCode.LeftAlt] = true, [Enum.KeyCode.RightShift] = true }
	press(Enum.KeyCode.T)
	is(screen:find("Toast"):find("Message").Text, "Your shortcut works", "key combination runs")
	click(pages:find("Shortcut (click to rebind)"):find("Key"))
	press(Enum.KeyCode.G)
	is(pages:find("Shortcut (click to rebind)"):find("Key").Text, "Alt+Shift+G", "combination recorded")
	input.held = {}

	-- layout
	local layoutTab, settings = pages:find("Layout"), pages:find("Settings")
	local function pick(tab, name, option) click(tab:find(name):find(option)) end
	local viewport = screen.AbsoluteSize
	press(Enum.KeyCode.Insert)
	is(drawer.Visible, true, "opens with its key")
	is(drawer.Size.X.Offset, 340, "default width")
	is(drawer.Size.Y.Offset, viewport.Y, "full height")
	pick(layoutTab, "Drawer slides in from", "Left")
	is(drawer.AnchorPoint, roblox.Vector2.new(0, 0), "open on the left")
	pick(layoutTab, "Drawer slides in from", "Bottom")
	is(drawer.Size.X.Offset, viewport.X, "bottom drawer is as wide as the screen")
	is(drawer.Size.Y.Offset, 480, "bottom drawer height")
	is(drawer.AnchorPoint, roblox.Vector2.new(0, 1), "open at the bottom")
	is(layoutTab:find("Width"):find("Disabled").Visible, true, "width greyed out")
	pick(layoutTab, "Tab bar", "Top")
	is(screen:find("Tabs").Size.X.Scale, 1, "tab bar on top")
	is(screen:find("Pages").Position.Y.Offset, 52, "page below the tab bar")
	screen.fake.AbsoluteSize = roblox.Vector2.new(1200, 700) -- room for the names
	click(layoutTab:find("Show tab names when they fit"):find("Show tab names when they fit"))
	is(screen:find("Tabs"):find("Colors").Text, "🎨 Colors", "tab names")
	screen.fake.AbsoluteSize = viewport
	is(layoutTab:find("One page per tab"):find("Disabled").Visible, true, "a bottom drawer always shows every section")
	pick(layoutTab, "Drawer slides in from", "Left")
	click(layoutTab:find("One page per tab"):find("One page per tab"))
	is(pages:find("Controls").Visible and settings.Visible, true, "all sections in one list")
	click(layoutTab:find("One page per tab"):find("One page per tab"))
	pick(layoutTab, "Panel", "Floating window")
	is(screen:find("Dim").Visible, false, "no dimming behind a floating window")
	is(drawer.Position.X.Offset, 660, "floats at the right edge")
	local mouse = Enum.UserInputType
	drawer.fake.AbsolutePosition = roblox.Vector2.new(660, 56)
	screen:find("Header").InputBegan:Fire({ UserInputType = mouse.MouseButton1, Position = roblox.Vector3.new(700, 60, 0) })
	input.InputChanged:Fire({ UserInputType = mouse.MouseMovement, Position = roblox.Vector3.new(500, 160, 0) })
	input.InputEnded:Fire({ UserInputType = mouse.MouseButton1 })
	is(drawer.Position, roblox.UDim2.fromOffset(460, 156), "dragged by its header")
	local lit = screen:find("Tabs"):find("Controls"):find("Mark").BackgroundTransparency
	press(Enum.KeyCode.E)
	is(screen:find("Tabs"):find("Controls"):find("Mark").BackgroundTransparency, lit, "E is the game's while the mouse is elsewhere")
	gui.MenuOpened:Fire()
	is(drawer.Visible, true, "and so is Escape")
	drawer.MouseEnter:Fire()
	press(Enum.KeyCode.E)
	is(pages:find("Text").Visible, true, "E switches tabs with the mouse on the window")

	-- settings
	local card = pages:find("Settings")
	pick(settings, "Theme", "Light")
	is(card.BackgroundColor3, roblox.Color3.fromHex("#ffffff"), "light cards")
	is(settings:find("Accent color"):find("Label").TextColor3, roblox.Color3.fromHex("#15181e"), "dark text")
	local accent = settings:find("Accent color"):find("Value")
	accent.Text = "f80"
	accent.FocusLost:Fire()
	is(string.lower(accent.Text), "#ff8800", "short hex accepted")
	is(settings:find("Theme"):find("Light").BackgroundColor3, roblox.Color3.fromHex("#ff8800"), "accent applied")
	accent.Text = "nope"
	accent.FocusLost:Fire()
	is(string.lower(accent.Text), "#ff8800", "bad hex put back")
	local size = settings:find("Size")
	size:find("Hit").InputBegan:Fire({ UserInputType = mouse.MouseButton1, Position = { X = 300 } })
	is(size:find("Value").Text, "200%", "size shown while dragging")
	is(screen:find("UIScale").Scale, 1, "but not applied yet")
	input.InputEnded:Fire({ UserInputType = mouse.MouseButton1 })
	task.wait(0.05)
	is(screen:find("UIScale").Scale, 2, "applied when let go")
	click(settings:find("Open / close"):find("Key"))
	press(Enum.KeyCode.Insert)
	is(drawer.Visible, true, "the key being recorded doesn't close the panel")
	click(settings:find("Open / close"):find("Key"))
	press(Enum.KeyCode.P)
	is(table.find(bound[TOGGLE].keys, Enum.KeyCode.P) ~= nil, true, "new key bound")
	press(Enum.KeyCode.P)
	is(drawer.Visible, false, "new key closes")
	press(Enum.KeyCode.P)

	-- a second run restores all of it
	click(settings:find("Copy settings to clipboard"):find("Action"))
	local exported = env.clipboard
	task.wait(0.6)
	run("playground.lua")
	screen = root:find("DrawerUI_drawer-ui playground")
	drawer, pages = screen:find("Drawer"), screen:find("Pages")
	settings = pages:find("Settings")
	is(drawer.Position, roblox.UDim2.fromOffset(320, 156), "position restored, kept on screen at the bigger size")
	is(settings.BackgroundColor3, roblox.Color3.fromHex("#ffffff"), "theme restored")
	is(screen:find("UIScale").Scale, 2, "size restored")
	is(settings:find("Open / close"):find("Key").Text, "P", "key restored")

	-- reset asks first; import brings everything back
	local reset = settings:find("Reset everything to defaults"):find("Action")
	click(reset)
	local dialog = screen:find("Dialog")
	is(dialog:find("Question").Text, "Reset every setting, and the panel layout, to defaults?", "reset asks first")
	click(dialog:find("Cancel"))
	is(screen:find("UIScale").Scale, 2, "nothing reset yet")
	click(reset)
	click(screen:find("Dialog"):find("OK"))
	is(screen:find("UIScale").Scale, 1, "size reset")
	is(settings.BackgroundColor3, roblox.Color3.fromHex("#0b0e12"), "theme reset")
	is(drawer.Size.Y.Offset, viewport.Y, "a side drawer again")
	settings:find("Import settings"):find("Box").Text = exported
	task.wait(0.05)
	click(settings:find("Import pasted settings"):find("Action"))
	is(screen:find("UIScale").Scale, 2, "size imported")
	is(settings.BackgroundColor3, roblox.Color3.fromHex("#ffffff"), "theme imported")
	buttons = pages:find("Feedback")
	click(buttons:find("Remove the playground"):find("Action"))
	click(screen:find("Dialog"):find("OK"))
	is(#root.children, 0, "playground removed")
	is(next(bound), nil, "playground keys unbound")
end)
