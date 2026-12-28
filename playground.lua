-- Try every control. Press Insert to open. Changes nothing in the game; every change is written to the Logs tab.
-- Run: loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua"))()
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v1.95.0/dist/DrawerUI.lua"))()
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Window
Window = DrawerUI:CreateWindow({
	Title = "drawer-ui playground",
	AutoLoad = "https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua",
	Status = "Every control in one place",
	ToggleKey = Enum.KeyCode.Insert, -- not RightControl like example.lua, so the two don't both toggle
	Search = true,
	Store = DrawerUI.FileStore("playground"), -- saved in workspace/DrawerUI/playground.json
	OnChange = function(key, value)
		local shown = if typeof(value) == "Color3" then "#" .. value:ToHex() elseif key == "palette" then #value .. " colors" else HttpService:JSONEncode(value)
		Window:Log(key .. " = " .. shown)
	end,
	OnToggle = function(open) Window:Log(if open then "Opened" else "Closed") end,
})

Window:AddFavoritesTab() -- what the user gives a star

local Controls = Window:AddTab({ Name = "Controls", Icon = "🎛", Open = true })
Controls:AddLabel("Slide-in drawer: drag its inner edge to resize it, double-click the edge to reset. Floating window (pick it in Layout 🧩): drag the header, resize from the bottom-right corner, – minimizes, ◊ fades it when not hovered, ■ is fullscreen. Q / E switch tabs. Close with Insert, ×, a click outside or Escape. Gamepad: D-pad down + right stick press opens and closes (open Settings with the gamepad to change it), the D-pad or left stick moves, A selects, B closes, LB / RB switch tabs.")
local Side = Controls:AddRow() -- controls side by side
local Switch = Side:AddToggle({ Name = "A switch", Default = true, Flag = "on" })
Side:AddButton({ Name = "Next to it", Callback = function() Window:Toast("Buttons fit in rows too") end })
local function switchedOff() return not Switch:Get() end
local Amount = Controls:AddSlider({
	Name = "Slider (greyed out while the switch is off)", Min = 0, Max = 100, Increment = 5, Suffix = "%", Default = 40,
	Flag = "amount", Disabled = switchedOff,
})
Controls:AddSlider({
	Name = "Slider with presets", Min = 0.5, Max = 3, Increment = 0.25, Default = 1, Flag = "speed",
	Format = function(value) return value .. "x" end, Presets = { 1, 1.5, 2 },
})
Controls:AddRangeSlider({
	Name = "Range", Min = 0, Max = 100, Increment = 5, Suffix = "%", Default = { 20, 80 }, Flag = "range", -- { low, high }
})
local Choice = Controls:AddDropdown({
	Name = "Dropdown", Options = { { "a", "Option A" }, { "b", "Option B" }, { "c", "Option C" } }, Default = "b", -- a value, and the text to show
	Placeholder = "Nothing picked", Flag = "choice",
})
local Picks = Controls:AddMultiDropdown({
	Name = "Multi-select (also needs the switch)", Options = { "X", "Y", "Z" }, Default = { "X" },
	Flag = "picks", Disabled = switchedOff,
})
Controls:AddToggle({ Name = "With a shortcut", Flag = "withShortcut", Shortcut = { Default = "Alt+Shift+Y" } })
Controls:AddKeybind({
	Name = "Shortcut (click to rebind)", Default = "Alt+Shift+T", -- Backspace clears it
	Flag = "shortcut", Pressed = function() Window:Toast("Your shortcut works", "Success") end,
})
local More = Controls:AddGroup({ Name = "More options (click to unfold)", Info = "A group folds away what is in it, and stays as you left it" })
More:AddToggle({ Name = "Hidden until you unfold it", Flag = "hidden" })
local Deeper = More:AddGroup({ Name = "A group in a group", Open = true })
Deeper:AddSlider({ Name = "Deep slider", Min = 0, Max = 10, Default = 5, Flag = "deep" })
Controls:AddLabel(function()
	return "Values: " .. HttpService:JSONEncode({ on = Switch:Get(), amount = Amount:Get(), choice = Choice:Get(), picks = Picks:Get() })
end)

local Long = Controls:AddGroup({ Name = "Long names that slide", Open = true })
Long:AddLabel("Keep the mouse or a gamepad on a name that ends in … for a second: it fades out, and comes back sliding by.")
Long:AddButton({ Name = "This button has a name that is much too long to fit on it, so it slides", Callback = function() Window:Toast("You read all of it?") end })
Long:AddButton({ Name = "This one fits", Callback = function() end })
Long:AddDropdown({
	Name = "A dropdown with a slider and a long name", Flag = "long",
	Options = { "The first choice is also too long to fit in the box it is in", "The second choice is even longer, so it takes a while until you see the end of it", "Short" },
	Slider = { Name = "Long name amount", Min = 0, Max = 100, Default = 50, Suffix = "%", Flag = "longAmount" },
})
Long:AddGroup({ Name = "A group with a name that is too long to fit in its heading", Open = true }):AddToggle({
	Name = "A switch with a long name doesn't slide, it goes on in the next line", Flag = "longSwitch",
})

local Text = Window:AddTab({ Name = "Text", Icon = "📝" })
local Nickname = Text:AddTextbox({ Name = "Text box", Placeholder = "Type your name", MaxLength = 40, Flag = "name" })
local Notes = Text:AddTextbox({
	Name = "Big text box", Placeholder = "Several lines", Rows = 4, Live = false, Flag = "notes",
	Info = "Live = false: applied when you leave the box, not on every key",
})
Text:AddBox({
	Name = "Box (like the log, shows any text)",
	Text = function()
		local function either(text, other) return if text == "" then other else text end
		return "Hello " .. either(Nickname:Get(), "stranger") .. "!\n\nYour notes:\n" .. either(Notes:Get(), "(none yet)")
	end,
})

-- Small windows over the game: drag them while the panel is open; 📌 keeps one when it closes
local count = 0
local Demo = Window:AddTab({ Name = "Overlay demo", Icon = "🔲" })
Demo:AddLabel("Changes \"My overlay\" on the screen. Press 📌 on it, then close this panel: it stays. Show, hide and pin all of them in the Overlays tab 📊. With a gamepad, press \"Arrange with the gamepad\" there.")
local OverlayText = Demo:AddTextbox({ Name = "Text in the overlay", MaxLength = 80, Default = "Hello from my script", Flag = "overlayText" })
Demo:AddButton({ Name = "Count up", Callback = function() count += 1 end })
Window:AddPerformanceOverlay()
Window:AddOverlay({ Name = "Clock and server", Show = false, TextSize = 18, Bold = true, Align = "Center", Width = 160, Text = function() return os.date("%X") .. "\n" .. #Players:GetPlayers() .. " players" end })
Window:AddOverlay({ Name = "My overlay", Text = function() return OverlayText:Get() .. "\nCounted to " .. count end })

local Colors = Window:AddTab({ Name = "Colors", Icon = "🎨" })
Colors:AddColorPicker({ Name = "One color", Default = Color3.fromHex("#ff6b6b"), Flag = "color", Info = "Click the swatch to pick, or type a hex code like #f80" })
local Palette = Colors:AddPalette({
	Name = "Palette (click a swatch to edit, × removes, + adds)", Max = 8, Flag = "palette",
	Default = { Color3.fromHex("#1a9fff"), Color3.fromHex("#3ecf8e"), Color3.fromHex("#f5b942") },
})
local Style = Colors:AddRow()
Style:AddToggle({ Name = "Bold", Flag = "bold" })
Style:AddDropdown({ Name = "Size", Options = { { "s", "Small" }, { "m", "Medium" }, { "l", "Large" } }, Default = "m", Flag = "size" })
Colors:AddLabel(function()
	local hex = {}
	for index, color in Palette:Get() do hex[index] = "#" .. color:ToHex() end
	return "Palette: " .. (if #hex > 0 then table.concat(hex, " ") else "empty")
end)
Colors:AddLabel("The panel's own accent color is in Settings 🛠.")

local Feedback = Window:AddTab({ Name = "Feedback", Icon = "🔔" })
local Toasts = Feedback:AddRow() -- four buttons in a row: they wrap when the panel is narrow
Toasts:AddButton({ Name = "Info", Callback = function() Window:Toast("Something happened") end })
Toasts:AddButton({ Name = "Success", Callback = function() Window:Toast("It worked", "Success") end })
Toasts:AddButton({ Name = "Warning", Callback = function() Window:Toast("Careful", "Warn") end })
Toasts:AddButton({ Name = "Error", Info = "Stays until clicked, or B on a gamepad", Callback = function() Window:Toast("It broke", "Error", 0) end })
local Hit = Feedback:AddSound({ Name = "A script's own sound, such as a hitmarker", Default = "Ping", Flag = "hitSound" })
Feedback:AddButton({ Name = "Play it", Callback = function() Hit:Play() end })
Feedback:AddButton({ Name = "Slow action (2 s spinner)", Callback = function() task.wait(2) end })
Feedback:AddButton({ Name = "Slow action with a progress bar", Progress = true, Callback = function(progress)
	for step = 1, 20 do task.wait(0.15) progress(step / 20) end
end })
Feedback:AddButton({ Name = "Failing action", Callback = function() task.wait(0.8) error("This action failed on purpose") end })
Feedback:AddButton({ Name = "Action that asks first", Confirm = "Really do the thing?", Callback = function() Window:Toast("Did the thing", "Success") end })
Feedback:AddButton({ Name = "Write 20 log lines", Callback = function()
	local levels = { "Info", "Warn", "Error", "Success" }
	for i = 1, 20 do Window:Log("Line " .. i, levels[i % 4 + 1]) end
end })
Feedback:AddButton({ Name = "Change the status line", Callback = function() Window:SetStatus("Changed at " .. os.date("%X")) end })
Feedback:AddButton({ Name = "Set every control from code", Callback = function()
	Window:ImportSettings({ on = true, amount = 75, speed = 2, choice = "c", picks = { "X", "Z" }, name = "Set from code" })
end })
Feedback:AddButton({ Name = "Reset position and size", Callback = function() Window:ResetPosition() end })
Feedback:AddButton({ Name = "Remove the playground", Confirm = "Remove the panel until you run the playground again?", Callback = function() Window:Destroy() end })

-- An app that draws itself, in a window of its own
local presses = 0
local Demo, openDemo = Window:AddApp({ Name = "Window", Icon = "🔲", New = function(context)
	local button = Instance.new("TextButton")
	button.BackgroundColor3, button.TextColor3, button.TextSize = Color3.fromRGB(16, 34, 48), Color3.new(1, 1, 1), 28
	button.Text = "Press me. Drag my header or my corner."
	context.press(button, function()
		presses += 1
		button.Text = "Pressed " .. presses .. " times"
	end)
	return { Content = button }
end })
Demo:AddButton({ Name = "Open the window", Callback = openDemo })
Window:AddExecutorTab() -- run code. In VR, with "Dark around this menu", it is an app on the bar below the menu
Window:AddScriptHubTab() -- look through the scripts on scriptblox.com, and run them
Window:AddLayoutTab() -- drawer or floating window, edge, tab bar, size
Window:AddOverlaysTab()
Window:AddLogsTab()
Window:AddProfilesTab() -- switch between sets of settings, export / import them
Window:AddSoundsTab() -- pick the sound of each effect
Window:AddSettingsTab() -- theme, accent, size, sounds on or off, key, reset
Window:Log("Playground loaded", "Success")
