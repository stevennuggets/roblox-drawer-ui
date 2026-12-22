-- Runs dist/DrawerUI.lua, example.lua and playground.lua against stand-in services: lune run tests/smoke
-- Property names and types are checked by Lune's copy of the Roblox API. Layout and looks still need a real client.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local function signal()
	local handlers = {}
	return {
		Connect = function(_, fn)
			handlers[fn] = true
			return { Disconnect = function() handlers[fn] = nil end }
		end,
		Fire = function(_, ...)
			for fn in table.clone(handlers) do task.spawn(fn, ...) end
		end,
		Count = function()
			local n = 0
			for _ in handlers do n += 1 end
			return n
		end,
	}
end

local EVENTS = { "Activated", "MouseEnter", "MouseLeave", "SelectionGained", "SelectionLost", "InputBegan", "FocusLost", "Destroying" }
local methods = {}
function methods.IsA(self, class) return self.real:IsA(class) end
function methods.GetPropertyChangedSignal(self, name)
	self.changed[name] = self.changed[name] or signal()
	return self.changed[name]
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in self.children do if child.real.ClassName == class then return child end end
	return nil
end
function methods.Destroy(self)
	if self.dead then return end
	self.dead = true
	self.events.Destroying:Fire()
	self.proxy.Parent = nil
	for _, child in table.clone(self.children) do child:Destroy() end
end
function methods.find(self, name) -- test helper: first descendant with that name
	for _, child in self.children do
		if child.Name == name then return child end
		local deeper = child:find(name)
		if deeper then return deeper end
	end
	return nil
end

local states = setmetatable({}, { __mode = "k" })
local function newInstance(class)
	local state = { real = roblox.Instance.new(class), children = {}, changed = {}, events = {} }
	for _, name in EVENTS do state.events[name] = signal() end
	state.proxy = setmetatable({}, {
		__index = function(_, key)
			if methods[key] then return function(_, ...) return methods[key](state, ...) end end
			if key == "Parent" then return state.parent end
			if key == "real" or key == "children" then return state[key] end
			if key == "AbsolutePosition" then return roblox.Vector2.new(100, 0) end
			if key == "AbsoluteSize" then return roblox.Vector2.new(200, 20) end
			return state.events[key] or state.real[key]
		end,
		__newindex = function(_, key, value)
			if key == "Parent" then
				if state.parent then
					local siblings = states[state.parent].children
					table.remove(siblings, table.find(siblings, state.proxy))
				end
				state.parent = value
				if value then table.insert(states[value].children, state.proxy) end
				return
			end
			state.real[key] = value
			if state.changed[key] then task.defer(function() state.changed[key]:Fire() end) end
		end,
	})
	states[state.proxy] = state
	return state.proxy
end

local Enum = roblox.Enum
local bound = {}
local root = newInstance("Folder")
local input = { InputChanged = signal(), InputEnded = signal(), KeyboardEnabled = true, GetFocusedTextBox = function() return nil end }
local gui = { MenuOpened = signal(), ReducedMotionEnabled = false }
local services = {
	CoreGui = root,
	GuiService = gui,
	UserInputService = input,
	Lighting = {},
	Players = { GetPlayers = function() return { 1, 2 } end },
	HttpService = {
		JSONEncode = function(_, value) return serde.encode("json", value) end,
		JSONDecode = function(_, text) return serde.decode("json", text) end,
	},
	ContextActionService = {
		BindActionAtPriority = function(_, name, fn, _, _, ...) bound[name] = { fn = fn, keys = { ... } } end,
		UnbindAction = function(_, name) bound[name] = nil end,
	},
	TweenService = {
		Create = function(_, target, _, goal)
			local completed = signal()
			return { Completed = completed, Play = function()
				for key, value in goal do target[key] = value end
				task.defer(function() completed:Fire() end)
			end }
		end,
	},
}
local files, printed, genv = {}, {}, {}
local library = fs.readFile("dist/DrawerUI.lua")
local env
env = {
	game = {
		GetService = function(_, name) return assert(services[name], name) end,
		HttpGet = function() return library end,
	},
	workspace = { CurrentCamera = { FieldOfView = 70 } },
	loadstring = function(source) return luau.load(source, { environment = env }) end,
	Instance = { new = newInstance },
	Enum = Enum, UDim = roblox.UDim, UDim2 = roblox.UDim2, Vector2 = roblox.Vector2, Color3 = roblox.Color3,
	-- Lune has no TweenInfo
	TweenInfo = { new = function(...) return { ... } end },
	task = task,
	getgenv = function() return genv end,
	gethui = function() return root end,
	isfile = function(path) return files[path] ~= nil end,
	isfolder = function() return true end,
	makefolder = function() end,
	readfile = function(path) return files[path] end,
	writefile = function(path, text) files[path] = text end,
	print = function(...) table.insert(printed, table.concat({ ... }, " ")) end,
	warn = function(message) error("unexpected warning: " .. message) end,
}
local example = fs.readFile("example.lua")
local function run() luau.load(example, { environment = env })() task.wait(0.05) end
local function key(action, code) bound[action].fn(action, Enum.UserInputState.Begin, { KeyCode = code }) task.wait(0.05) end
local function click(object) object.Activated:Fire() task.wait(0.05) end
local function is(actual, expected, what)
	if actual ~= expected then
		print(`FAIL {what}: expected {expected}, got {actual}`)
		process.exit(1)
	end
end
local TOGGLE, PANEL = "DrawerUI/Example/Toggle", "DrawerUI/Example/Panel"

run()
local screen = root:find("DrawerUI_Example")
local drawer, dim, handle = screen:find("Drawer"), screen:find("Dim"), screen:find("Handle")
local pages = screen:find("Pages")

-- open and close: button, key, outside click, Escape's menu, close button
is(drawer.Visible, false, "closed at first")
click(handle)
is(drawer.Visible, true, "handle opens")
is(drawer.AnchorPoint.X, 1, "slid in")
is(handle.Visible, false, "handle hides")
click(dim)
is(drawer.Visible, false, "outside click closes")
is(bound[PANEL], nil, "panel keys released when closed")
key(TOGGLE, Enum.KeyCode.RightControl)
is(drawer.Visible, true, "key opens")
gui.MenuOpened:Fire()
task.wait(0.05)
is(drawer.Visible, false, "Roblox menu closes")
click(handle)
click(drawer:find("Close"))
is(drawer.Visible, false, "close button closes")
bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {}) -- twice before any tween ends
bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {})
bound[TOGGLE].fn(TOGGLE, Enum.UserInputState.Begin, {})
task.wait(0.05)
is(drawer.Visible, true, "still open after quick toggles")

-- tabs
is(pages:find("Main").Visible, true, "first tab selected")
key(PANEL, Enum.KeyCode.E)
is(pages:find("Visuals").Visible, true, "E: next tab")
is(pages:find("Main").Visible, false, "old page hidden")
key(PANEL, Enum.KeyCode.E)
is(pages:find("Main").Visible, true, "wraps around")
click(screen:find("Tabs"):find("Visuals"))

-- controls
local visuals = pages:find("Visuals")
local row = visuals:find("Custom time of day")
local toggle = row:find("Custom time of day")
is(visuals:find("Time"):find("Disabled").Visible, true, "slider greyed out")
click(toggle)
is(visuals:find("Time"):find("Disabled").Visible, false, "switch enables slider")
local hit = visuals:find("Time"):find("Hit")
local press = { UserInputType = Enum.UserInputType.MouseButton1, Position = { X = 200 } }
hit.InputBegan:Fire(press)
is(services.Lighting.ClockTime, 12, "slider press")
is(visuals.ScrollingEnabled, false, "page holds still during a drag")
input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = { X = 999 } })
is(services.Lighting.ClockTime, 24, "drag clamps")
input.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
input.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = { X = 100 } })
is(services.Lighting.ClockTime, 24, "released")
is(visuals.ScrollingEnabled, true, "page scrolls again")
local value = visuals:find("Time"):find("Value")
value.Text = "7.3h"
value.FocusLost:Fire()
is(value.Text, "7.5h", "typed value snaps")
value.Text = "nonsense"
value.FocusLost:Fire()
is(value.Text, "7.5h", "bad text is put back")
local quality = visuals:find("Quality")
click(quality:find("Current"))
is(quality:find("Menu").Visible, true, "dropdown opens")
click(quality:find("High"))
is(quality:find("Menu").Visible, false, "dropdown closes on a pick")
is(printed[#printed], "Quality: High", "dropdown callback")
click(visuals:find("Show"):find("Health"))
is(printed[#printed], "Show: Names, Health", "chips callback")
local box = visuals:find("Nickname"):find("Box")
box.Text = string.rep("é", 25)
task.wait(0.05)
is(utf8.len(box.Text), 20, "text cut at MaxLength characters")
local action = pages:find("Main"):find("Action")
click(action)
is(action:find("Mark").Text, "…", "button busy")
local before = #printed
click(action)
task.wait(0.6)
is(#printed, before + 1, "a busy button ignores presses")
is(action:find("Mark").Text, "✓", "button done")

-- running it again: the old window goes, settings and state come back
local oldConnections = input.InputChanged.Count()
run()
is(#root.children, 1, "one window after a second run")
is(input.InputChanged.Count(), oldConnections, "old connections gone")
is(services.Lighting.ClockTime, 7.5, "callback gets the saved value")
screen = root:find("DrawerUI_Example")
is(screen:find("Drawer").Visible, true, "open state restored")
is(screen:find("Pages"):find("Visuals").Visible, true, "tab restored")
is(screen:find("Pages"):find("Quality"):find("Current").Text, "High  ▾", "dropdown restored")

-- a store that fails to load must not be overwritten
files["DrawerUI/example.json"] = "{broken"
genv.DrawerUIWindows.Example:Destroy()
files["DrawerUI/example.json"] = "{broken"
local warned = 0
env.warn = function() warned += 1 end
run()
key(TOGGLE, Enum.KeyCode.RightControl)
task.wait(0.7)
is(files["DrawerUI/example.json"], "{broken", "unreadable file left alone")
is(warned, 1, "and the user is told")

genv.DrawerUIWindows.Example:Destroy()
is(#root.children, 0, "destroyed")
is(next(bound), nil, "keys unbound")
is(input.InputChanged.Count(), 0, "disconnected")
-- the playground
luau.load(fs.readFile("playground.lua"), { environment = env })()
task.wait(0.05)
pages = root:find("DrawerUI_drawer-ui playground"):find("Pages")
local buttons = pages:find("Buttons")
click(buttons:find("Count up"):find("Action"))
local texts = {}
for _, slot in buttons:find("Card").children do
	if slot.Name == "Text" then table.insert(texts, slot:find("Text").Text) end
end
is(texts[1], "Counted to 1", "label follows a button")
click(buttons:find("Set every control from code"):find("Action"))
is(pages:find("Controls"):find("Value").Text, "75%", "slider set from code")
is(pages:find("Box").Text, "Set from code", "text box set from code")
click(pages:find("Controls"):find("A switch"):find("A switch"))
is(buttons:find("Greyed out by the switch in Controls"):find("Disabled").Visible, true, "gate works across tabs")
warned = 0
click(buttons:find("Failing action"):find("Action"))
task.wait(0.9)
is(buttons:find("Failing action"):find("Mark").Text, "✕", "failed button")
is(warned, 1, "failure is reported")
click(buttons:find("Remove the playground"):find("Action"))
is(#root.children, 0, "playground removed")
is(next(bound), nil, "playground keys unbound")

print("ok")
process.exit(0) -- Lune 0.11 otherwise stays running here, with nothing left to do
