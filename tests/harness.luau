-- Stand-in Roblox services for the tests.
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

local EVENTS = { "Activated", "MouseEnter", "MouseLeave", "SelectionGained", "SelectionLost", "InputBegan", "Focused", "FocusLost", "Destroying", "ChildAdded" }
local methods = {}
local played = {} -- sounds: name, id, volume
local loudness = {} -- by SoundId: the sounds that load
function methods.Play(self) if self.real.Name == "Probe" then return end table.insert(played, { self.real.Name, self.real.SoundId, self.real.Volume }) end
function methods.Resume(self) self.fake.IsPlaying = true end
function methods.Pause(self) self.fake.IsPlaying = false end
function methods.IsA(self, class) return self.real:IsA(class) end
function methods.GetPropertyChangedSignal(self, name)
	self.changed[name] = self.changed[name] or signal()
	return self.changed[name]
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in self.children do if child.real.ClassName == class then return child end end
	return nil
end
function methods.FindFirstChild(self, name, deep)
	for _, child in self.children do
		local found = if child.Name == name then child elseif deep then child:FindFirstChild(name, true) else nil
		if found then return found end
	end
	return nil
end
function methods.IsDescendantOf(self, other)
	local at = self.parent
	while at do
		if at == other then return true end
		at = at.Parent
	end
	return false
end
function methods.GetChildren(self) return table.clone(self.children) end
local typing = { box = nil, Focused = signal(), Released = signal() } -- the text box with the cursor
function methods.CaptureFocus(self)
	if typing.box == self.proxy then return end
	if typing.box then typing.box:ReleaseFocus() end
	typing.box, self.fake.focused = self.proxy, true
	self.events.Focused:Fire()
	typing.Focused:Fire(self.proxy)
end
function methods.ReleaseFocus(self, enter, cause) -- cause: for tests, what a user did it with
	if typing.box ~= self.proxy then return end
	typing.box, self.fake.focused = nil, nil
	self.events.FocusLost:Fire(enter == true, cause)
	typing.Released:Fire(self.proxy)
end
function methods.IsFocused(self) return typing.box == self.proxy end
function methods.SetAttribute(self, name, value)
	local before = self.attributes[name]
	self.attributes[name] = value
	local changed = self.changed[`attribute {name}`]
	if changed and before ~= value then task.defer(changed.Fire, changed) end
end
function methods.GetAttributeChangedSignal(self, name) return methods.GetPropertyChangedSignal(self, `attribute {name}`) end
function methods.GetAttribute(self, name) return self.attributes[name] end
function methods.GetAttributes(self) return self.attributes end
function methods.GetDescendants(self)
	local all = {}
	for _, child in self.children do
		table.insert(all, child)
		local below = child:GetDescendants()
		table.move(below, 1, #below, #all + 1, all)
	end
	return all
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
	local state = { real = roblox.Instance.new(class), children = {}, changed = {}, events = {}, attributes = {}, fake = {} }
	for _, name in EVENTS do state.events[name] = signal() end
	if class == "TextBox" then state.real.CursorPosition = -1 end -- Lune has no default for it
	state.proxy = setmetatable({}, {
		__index = function(_, key)
			if methods[key] then return function(_, ...) return methods[key](state, ...) end end
			if key == "Parent" then return state.parent end
			if key == "real" or key == "children" or key == "fake" then return state[key] end
			if state.fake[key] ~= nil then return state.fake[key] end -- set by a test
			if key == "Position" and class == "Part" then return state.real.CFrame.Position end
			if key == "IsLoaded" then return loudness[state.real.SoundId] ~= nil end -- a sound
			if key == "PlaybackLoudness" then return loudness[state.real.SoundId] * (if loudness.countsVolume then state.real.Volume else 1) end
			if key == "TextBounds" then return roblox.Vector2.new(#state.real.Text * 8, 16) end
			if key == "AbsoluteCanvasSize" or key == "AbsoluteWindowSize" then return roblox.Vector2.new(200, 300) end
			local whole = class == "ScreenGui" or class == "SurfaceGui" or class == "CanvasGroup" or state.real.Name == "Root"
			if state.real.Name == "Root" and state.real.Size.X.Offset > 0 and state.parent then -- in the middle of VR's board
				local size = roblox.Vector2.new(state.real.Size.X.Offset, state.real.Size.Y.Offset)
				if key == "AbsoluteSize" then return size end
				if key == "AbsolutePosition" then return (state.parent.AbsoluteSize - size) / 2 end
			end
			if key == "AbsolutePosition" then return roblox.Vector2.new(if whole then 0 else 100, 0) end
			if key == "AbsoluteSize" and state.real.Name == "Whole" then return roblox.Vector2.new(#state.real.Text * 10, 20) end -- text on one line
			if key == "AbsoluteSize" and (state.real.Name == "Root" or class == "CanvasGroup") and state.parent then return state.parent.AbsoluteSize end
			if key == "AbsoluteSize" and class == "SurfaceGui" then return state.real.CanvasSize end
			if key == "AbsoluteSize" then return if whole then roblox.Vector2.new(1000, 700) else roblox.Vector2.new(200, 20) end
			return state.events[key] or state.real[key]
		end,
		__newindex = function(_, key, value)
			if key == "Parent" then
				if state.parent then
					local siblings = states[state.parent].children
					table.remove(siblings, table.find(siblings, state.proxy))
				end
				state.parent = value
				if value then
					table.insert(states[value].children, state.proxy)
					states[value].events.ChildAdded:Fire(state.proxy)
				end
				return
			end
			if key == "Adornee" or key == "CurrentCamera" then state.fake[key] = value return end
			local before = if state.changed[key] then state.real[key] else nil
			state.real[key] = value
			if state.changed[key] and before ~= state.real[key] then task.defer(function() state.changed[key]:Fire() end) end
		end,
	})
	states[state.proxy] = state
	return state.proxy
end

local Enum = roblox.Enum
local bound = {}
local root = newInstance("Folder")
local input = { InputBegan = signal(), InputChanged = signal(), InputEnded = signal(), TextBoxFocused = typing.Focused, TextBoxFocusReleased = typing.Released, WindowFocusReleased = signal(), GamepadDisconnected = signal(), KeyboardEnabled = true, GetFocusedTextBox = function() return typing.box end,
	last = roblox.Enum.UserInputType.MouseMovement, GetLastInputType = function(self) return self.last end,
	mouse = roblox.Vector2.zero, GetMouseLocation = function(self) return self.mouse end,
	held = {}, IsKeyDown = function(self, code) return self.held[code] == true end,
	GetConnectedGamepads = function() return { Enum.UserInputType.Gamepad1 } end,
	stick = {}, GetGamepadState = function(self) return self.stick end,
	IsGamepadButtonDown = function(self, _, code) return self.held[code] == true end }
do -- properties that tell when they change
	local values = { MouseIconEnabled = true, MouseIcon = "", MouseBehavior = Enum.MouseBehavior.Default, OverrideMouseIconBehavior = Enum.OverrideMouseIconBehavior.None }
	local changed = {}
	for key in values do changed[key] = signal() end
	input.GetPropertyChangedSignal = function(_, key) return changed[key] end
	setmetatable(input, { __index = values, __newindex = function(_, key, value)
		local before = values[key]
		values[key] = value
		if before ~= value and key ~= "MouseIconEnabled" then changed[key]:Fire() end -- as in Roblox, which says nothing about that one
	end })
end
local gui = { GetGuiInset = function() return roblox.Vector2.new(0, 58), roblox.Vector2.zero end, MenuOpened = signal(), ReducedMotionEnabled = false, GuiNavigationEnabled = true }
local vr = { VREnabled = false, LaserPointer = roblox.Enum.VRLaserPointerMode.Pointer, changed = signal() }
vr.hands, vr.GuiInputUserCFrame = {}, roblox.Enum.UserCFrame.RightHand
vr.GetUserCFrame = function(self, which) return self.hands[which.Name] or roblox.CFrame.new() end
vr.GetUserCFrameEnabled = function(self, which) return self.hands[which.Name] ~= nil end
vr.GetPropertyChangedSignal = function() return vr.changed end
local run_ = { RenderStepped = signal(), Heartbeat = signal(), steps = {} }
function run_.BindToRenderStep(self, name, _, fn) assert(not self.steps[name], name) self.steps[name] = self.RenderStepped:Connect(fn) end
function run_.UnbindFromRenderStep(self, name) self.steps[name]:Disconnect() self.steps[name] = nil end
local chat = { IsFocused = false, changed = signal(), sent = {}, status = "Success" } -- Roblox's own chat box
function chat.GetPropertyChangedSignal() return chat.changed end
chat.TargetTextChannel = { SendAsync = function(_, text) table.insert(chat.sent, text) return { Status = { Name = chat.status } } end }
local services = {
	CoreGui = root,
	ContentProvider = { broken = {}, PreloadAsync = function(self, objects, done) -- broken: what doesn't load
		local image = objects[1].Image
		task.wait()
		done(image, if self.broken[image] then Enum.AssetFetchStatus.Failure else Enum.AssetFetchStatus.Success)
	end },
	RunService = run_,
	VRService = vr,
	TextService = { GetTextSize = function(_, text, size) return roblox.Vector2.new(#text * 10, size) end },
	Stats = { GetTotalMemoryUsageMb = function() return 1234 end },
	GuiService = gui,
	TextChatService = { FindFirstChildOfClass = function(_, class) return if class == "ChatInputBarConfiguration" then chat else nil end, FindFirstChild = function() return nil end },
	UserInputService = input,
	Lighting = {},
	Players = { LocalPlayer = { OnTeleport = signal(), GetNetworkPing = function() return 0.0504 end }, GetPlayers = function() return { 1, 2 } end },
	HttpService = {
		JSONEncode = function(_, value) return serde.encode("json", value) end,
		JSONDecode = function(_, text) return serde.decode("json", text) end,
	},
	TeleportService = {}, -- the tests that use these replace them
	AvatarEditorService = {}, SocialService = {},
	ContextActionService = {
		BindActionAtPriority = function(_, name, fn, _, _, ...) bound[name] = { fn = fn, keys = { ... } } end,
		UnbindAction = function(_, name) bound[name] = nil end,
	},
	TweenService = {
		Create = function(_, target, _, goal)
			local completed = signal()
			return { Completed = completed, Cancel = function() end, Pause = function() end, Play = function()
				if goal.Rotation then return end -- a spinner never completes
				if target.Name == "Bar" and target.Parent and target.Parent.Name == "Toast" then return end -- a toast's timer: tests end it by hand
				for key, value in goal do target[key] = value end
				task.defer(function() completed:Fire(Enum.PlaybackState.Completed) end)
			end }
		end,
	},
}
local camera = newInstance("Camera")
camera.fake.ViewportSize = roblox.Vector2.new(1000, 700)
camera.FieldOfView, camera.HeadScale, camera.HeadLocked, camera.CFrame = 70, 1, true, roblox.CFrame.new()
local files, printed, genv = {}, {}, {}
local library = fs.readFile("dist/DrawerUI.lua")
local env
env = {
	game = {
		GameId = 1,
		GetService = function(_, name) return assert(services[name], name) end,
		HttpGet = function() return library end,
	},
	workspace = { CurrentCamera = camera },
	loadstring = function(source)
		local ok, result = pcall(luau.load, source, { environment = env })
		if ok then return result end
		return nil, tostring(result)
	end,
	Instance = { new = newInstance },
	Enum = Enum, UDim = roblox.UDim, UDim2 = roblox.UDim2, Vector2 = roblox.Vector2, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberRange = roblox.NumberRange, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
	typeof = roblox.typeof or typeof,
	-- Lune has no TweenInfo
	TweenInfo = { new = function(...) return { ... } end },
	task = task,
	os = os,
	utf8 = setmetatable({ graphemes = function(text) -- Lune has none. Here every character is one
		local starts, index = {}, 0
		for at in utf8.codes(text) do table.insert(starts, at) end
		return function()
			index += 1
			if starts[index] then return starts[index], (starts[index + 1] or #text + 1) - 1 end
			return nil
		end
	end }, { __index = utf8 }),
	getgenv = function() return genv end,
	gethui = function() return root end,
	isfile = function(path) return files[path] ~= nil end,
	isfolder = function() return true end,
	makefolder = function() end,
	readfile = function(path) return files[path] end,
	writefile = function(path, text) files[path] = text end,
	setclipboard = function(text) env.clipboard = text end,
	print = function(...)
		local parts = table.pack(...)
		for index = 1, parts.n do parts[index] = tostring(parts[index]) end
		table.insert(printed, table.concat(parts, " "))
	end,
	warn = function(message) error("unexpected warning: " .. message) end,
}
local function run(file) luau.load(fs.readFile(file), { environment = env })() task.wait(0.05) end
local function key(action, code) bound[action].fn(action, Enum.UserInputState.Begin, { KeyCode = code }) task.wait(0.05) end
local function click(object) object.Activated:Fire() task.wait(0.05) end
-- Opens a dropdown, as its options are only made then. What is heard of that doesn't count.
local function open(row)
	local menu, before = row and row:find("Menu"), #played
	if menu and not menu.Visible then
		click(row:find("Current"))
		for index = #played, before + 1, -1 do played[index] = nil end
	end
	return row
end
local function is(actual, expected, what)
	if actual ~= expected then
		print(`FAIL {what}: expected {expected}, got {actual}`)
		process.exit(1)
	end
end
-- What a bar of hints says. A picture is its image and place in it, in brackets
local function hintsIn(bar)
	local all = {}
	for _, hint in bar.children do
		local words = {}
		for _, item in hint.children do
			if item.Name == "Word" then table.insert(words, item.Text)
			elseif item.Name == "Picture" then table.insert(words, `[{string.match(item.Image, "[^/]*$")} {item.ImageRectOffset.X} {item.ImageRectOffset.Y}]`) end
		end
		if hint.Name == "Hint" then table.insert(all, table.concat(words, " ")) end
	end
	return table.concat(all, "    ")
end
-- A control in a folding group of a tab
local function within(tab, group, name)
	for _, object in tab:GetDescendants() do
		if object.Name == group and object:FindFirstChild(group) and object:find(group):find("Body") then return object:find(group):find("Body"):find(name) end
	end
	error(`no group {group}`)
end
-- Runs a test and exits: Lune 0.11 otherwise stays running after the end, or after an error
local function test(body)
	local ok, err = xpcall(body, function(problem) return `{problem}\n{debug.traceback()}` end)
	print(if ok then "ok" else err)
	process.exit(if ok then 0 else 1)
end

return {
	env = env, services = services, root = root, bound = bound, input = input, gui = gui, frame = run_.RenderStepped, beat = run_.Heartbeat, files = files, printed = printed,
	loudness = loudness, played = played, chat = chat, vr = vr, camera = camera, steps = run_.steps, signal = signal, genv = genv, run = run, key = key, click = click, open = open, within = within, hintsIn = hintsIn, is = is, test = test,
}
