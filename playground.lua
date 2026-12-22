-- Try every control. Click the button top right or press \ to open. Changes nothing in the game; every change is printed to the console (F9).
-- Run: loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/playground.lua"))()
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/main/dist/DrawerUI.lua"))()
local HttpService = game:GetService("HttpService")

local function log(name) -- a Callback that prints the new value
	return function(value) print("[playground] " .. name .. " = " .. HttpService:JSONEncode(value)) end
end

local Window = DrawerUI:CreateWindow({
	Title = "drawer-ui playground",
	ToggleKey = Enum.KeyCode.BackSlash, -- not RightControl like example.lua, so the two don't both toggle
	Store = DrawerUI.FileStore("playground"), -- saved in workspace/DrawerUI/playground.json
})

local Controls = Window:AddTab({ Name = "Controls", Icon = "🎛️" })
Controls:AddLabel("Q / E (or gamepad LB / RB) switch tabs. Close with \\, ✕, a click outside, gamepad B or Escape. Values, tab and open state are saved: run the playground again to see them come back.")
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
	Name = "Shortcut", Default = Enum.KeyCode.T, -- click it, then press a key; Backspace clears it
	Flag = "shortcut", Pressed = function() print("[playground] shortcut pressed") end,
})
Controls:AddLabel(function() return "Press " .. Shortcut:Get().Name .. " and look in the console (F9)." end)

local Text = Window:AddTab({ Name = "Text", Icon = "📝" })
local Nickname = Text:AddTextbox({
	Name = "Text box (40 characters at most)", Placeholder = "Type your name", MaxLength = 40, Default = "",
	Flag = "name", Callback = log("name"),
})
Text:AddLabel(function() return "Hello " .. (if Nickname:Get() == "" then "stranger" else Nickname:Get()) .. "!" end)

local Colors = Window:AddTab({ Name = "Colors", Icon = "🎨" })
local One = Colors:AddColorPicker({ Name = "One color", Default = Color3.fromHex("#ff6b6b"), Flag = "color" })
Colors:AddLabel(function() return "Click the swatch to pick, or type a hex code like #f80. Now: #" .. One:Get():ToHex() end)
Colors:AddLabel("The panel's own accent color is in Settings 🛠️.")

local Buttons = Window:AddTab({ Name = "Buttons", Icon = "🔔" })
local count = 0
Buttons:AddButton({ Name = "Count up", Callback = function() count += 1 end })
Buttons:AddLabel(function() return "Counted to " .. count end)
Buttons:AddButton({ Name = "Slow action (2 s)", Callback = function() task.wait(2) end })
Buttons:AddButton({ Name = "Failing action", Callback = function() task.wait(0.8) error("This action failed on purpose") end })
Buttons:AddButton({ Name = "Action that asks first", Confirm = "Press again to do it", Callback = function() print("[playground] did the thing") end })
Buttons:AddButton({ Name = "Greyed out by the switch in Controls", Callback = function() end, Disabled = switchedOff })
Buttons:AddButton({ Name = "Set every control from code", Callback = function()
	Switch:Set(true)
	Amount:Set(75)
	Choice:Set("Option C")
	Picks:Set({ "X", "Z" })
	Nickname:Set("Set from code")
end })
Buttons:AddButton({ Name = "Remove the playground", Callback = function() Window:Destroy() end })

Window:AddLayoutTab() -- drawer or floating window, edge, tab bar, size
Window:AddSettingsTab() -- theme, accent, size, key, copy / import / reset
