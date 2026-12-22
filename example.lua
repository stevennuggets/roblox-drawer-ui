-- Run in an executor. Press RightControl, or click the button top right, to open.
local DrawerUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/stevennuggets/roblox-drawer-ui/v1.26.1/dist/DrawerUI.lua"))()
-- From a local copy in the executor's workspace folder: loadstring(readfile("DrawerUI.lua"))()

local Lighting = game:GetService("Lighting")
local camera = workspace.CurrentCamera

local Window = DrawerUI:CreateWindow({
	Title = "Example",
	ToggleKey = Enum.KeyCode.RightControl,
	Store = DrawerUI.FileStore("example"), -- saved in workspace/DrawerUI/example.json
})

local Main = Window:AddTab({ Name = "Main", Icon = "🏠" })

Main:AddSlider({
	Name = "Field of view",
	Min = 40, Max = 120, Increment = 5, Suffix = "°", Default = 70,
	Flag = "fov", -- the name it is saved under
	Callback = function(value) camera.FieldOfView = value end,
})
Main:AddButton({
	Name = "Count players",
	Callback = function() task.wait(0.5) print(#game:GetService("Players"):GetPlayers()) end,
})
Main:AddLabel(function() return "Field of view now: " .. math.round(camera.FieldOfView) end)

local Visuals = Window:AddTab({ Name = "Visuals", Icon = "🎨" })

local CustomTime = Visuals:AddToggle({ Name = "Custom time of day", Default = false, Flag = "customTime" })
Visuals:AddSlider({
	Name = "Time", Min = 0, Max = 24, Increment = 0.5, Suffix = "h", Default = 14, Flag = "time",
	Disabled = function() return not CustomTime:Get() end, -- greyed out while the switch is off
	Callback = function(value) Lighting.ClockTime = value end,
})
Visuals:AddDropdown({
	Name = "Quality", Options = { "Low", "Medium", "High" }, Default = "Medium", Flag = "quality",
	Callback = function(value) print("Quality:", value) end,
})
Visuals:AddMultiDropdown({
	Name = "Show", Options = { "Names", "Health", "Distance" }, Default = { "Names" }, Flag = "show",
	Callback = function(values) print("Show:", table.concat(values, ", ")) end,
})
Visuals:AddTextbox({
	Name = "Nickname", Placeholder = "Type a name", MaxLength = 20, Default = "", Flag = "nickname",
	Callback = function(text) print("Nickname:", text) end,
})
