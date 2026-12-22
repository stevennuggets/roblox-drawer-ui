-- Try every control. Click the button top right or press Insert to open. Changes nothing in the game; every change is written to the Logs tab.
-- Run: loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua"))()
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/dist/DrawerUI.lua"))()
local HttpService = game:GetService("HttpService")

local Window = DrawerUI:CreateWindow({
	Title = "drawer-ui playground",
	ToggleKey = Enum.KeyCode.Insert, -- not RightControl like example.lua, so the two don't both toggle
	Search = true,
	Store = DrawerUI.FileStore("playground"), -- saved in workspace/DrawerUI/playground.json
})

local function log(name) -- a Callback that logs the new value
	return function(value) Window:Log(name .. " = " .. HttpService:JSONEncode(value)) end
end

-- Small windows over the game: drag them while the panel is open; 📌 keeps one when it closes
local count, overlayText = 0, nil
Window:AddPerformanceOverlay()
Window:AddOverlay({ Name = "My overlay", Text = function() return (if overlayText then overlayText:Get() else "") .. "\nCounted to " .. count end })

local Controls = Window:AddTab({ Name = "Controls", Icon = "🎛️" })
Controls:AddLabel("Q / E switch tabs. Close with Insert, ✕, a click outside or Escape. Gamepad: View opens and closes, the D-pad or left stick moves, A selects, B closes, LB / RB switch tabs. Values, tab and open state are saved: run the playground again to see them come back.")
local Switch = Controls:AddToggle({ Name = "A switch", Default = true, Flag = "on", Callback = log("on") })
local function switchedOff() return not Switch:Get() end
local Amount = Controls:AddSlider({
	Name = "Slider (greyed out while the switch is off)", Min = 0, Max = 100, Increment = 5, Suffix = "%", Default = 40,
	Flag = "amount", Callback = log("amount"), Disabled = switchedOff,
})
local Choice = Controls:AddDropdown({
	Name = "Dropdown", Options = { "Option A", "Option B", "Option C" }, Default = "Option B",
	Flag = "choice", Callback = log("choice"),
})
local Picks = Controls:AddMultiDropdown({
	Name = "Multi-select (also needs the switch)", Options = { "X", "Y", "Z" }, Default = { "X" },
	Flag = "picks", Callback = log("picks"), Disabled = switchedOff,
})
Controls:AddLabel(function()
	return "Values: " .. HttpService:JSONEncode({ on = Switch:Get(), amount = Amount:Get(), choice = Choice:Get(), picks = Picks:Get() })
end)

local Shortcut = Controls:AddKeybind({
	Name = "Shortcut", Default = "Alt+Shift+T", -- click it, then press a key or a combination; Backspace clears it
	Flag = "shortcut", Pressed = function() Window:Toast("Your shortcut works", "Success") end,
})
Controls:AddLabel(function() return "Press " .. Shortcut:Get() .. " to see a toast." end)

local Text = Window:AddTab({ Name = "Text", Icon = "📝" })
local Nickname = Text:AddTextbox({
	Name = "Text box (40 characters at most)", Placeholder = "Type your name", MaxLength = 40, Default = "",
	Flag = "name", Callback = log("name"),
})
Text:AddLabel(function() return "Hello " .. (if Nickname:Get() == "" then "stranger" else Nickname:Get()) .. "!" end)

local Colors = Window:AddTab({ Name = "Colors", Icon = "🎨" })
local One = Colors:AddColorPicker({ Name = "One color", Default = Color3.fromHex("#ff6b6b"), Flag = "color" })
Colors:AddLabel(function() return "Click the swatch to pick, or type a hex code like #f80. Now: #" .. One:Get():ToHex() end)
local Palette = Colors:AddPalette({
	Name = "Palette", Max = 8, Flag = "palette",
	Default = { Color3.fromHex("#1a9fff"), Color3.fromHex("#3ecf8e"), Color3.fromHex("#f5b942") },
})
Colors:AddLabel(function()
	local hex = {}
	for index, color in Palette:Get() do hex[index] = "#" .. color:ToHex() end
	return "Click a swatch to edit or remove it, + adds one. Now: " .. table.concat(hex, " ")
end)
Colors:AddLabel("The panel's own accent color is in Settings 🛠️.")

local Demo = Window:AddTab({ Name = "Overlay demo", Icon = "🪟" })
Demo:AddLabel("Changes \"My overlay\" on the screen. Press 📌 on it, then close this panel: it stays. Show, hide and pin them all in the Overlays tab 📊.")
overlayText = Demo:AddTextbox({ Name = "Text in the overlay", MaxLength = 80, Default = "Hello from my script", Flag = "overlayText" })

local Buttons = Window:AddTab({ Name = "Buttons", Icon = "🔔" })
Buttons:AddButton({ Name = "Info toast", Callback = function() Window:Toast("Something happened") end })
Buttons:AddButton({ Name = "Success toast", Callback = function() Window:Toast("It worked", "Success") end })
Buttons:AddButton({ Name = "Warning toast", Callback = function() Window:Toast("Careful", "Warn") end })
Buttons:AddButton({ Name = "Error toast (stays until clicked)", Callback = function() Window:Toast("It broke", "Error", 0) end })
Buttons:AddButton({ Name = "Write 20 log lines", Callback = function()
	local levels = { "Info", "Warn", "Error", "Success" }
	for i = 1, 20 do Window:Log("Line " .. i, levels[i % 4 + 1]) end
end })
Buttons:AddButton({ Name = "Count up", Callback = function() count += 1 end })
Buttons:AddLabel(function() return "Counted to " .. count end)
Buttons:AddButton({ Name = "Slow action (2 s)", Callback = function() task.wait(2) end })
Buttons:AddButton({ Name = "Failing action", Callback = function() task.wait(0.8) error("This action failed on purpose") end })
Buttons:AddButton({ Name = "Action that asks first", Confirm = "Press again to do it", Callback = function() Window:Toast("Did the thing", "Success") end })
Buttons:AddButton({ Name = "Greyed out by the switch in Controls", Callback = function() end, Disabled = switchedOff })
Buttons:AddButton({ Name = "Set every control from code", Callback = function()
	Switch:Set(true)
	Amount:Set(75)
	Choice:Set("Option C")
	Picks:Set({ "X", "Z" })
	Nickname:Set("Set from code")
end })
Buttons:AddButton({ Name = "Remove the playground", Callback = function() Window:Destroy() end })

Window:AddLogsTab()
Window:AddOverlaysTab()
Window:AddLayoutTab() -- drawer or floating window, edge, tab bar, size
Window:AddSettingsTab() -- theme, accent, size, key, copy / import / reset
Window:Log("Playground loaded", "Success")
