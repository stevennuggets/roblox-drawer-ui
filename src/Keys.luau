--!strict
-- Keys, mouse buttons and gamepad buttons: the ones that open the panel, the ones it keeps from the game while it is
-- open, the script's keybinds, and recording a new one.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Arrange = require("./Arrange")
local Builder = require("./Builder")
local Config = require("./Config")
local Gamepad = require("./Gamepad")
local VR = require("./VR")

local Theme = Config.Theme

local Keys = {}

export type Key = Enum.KeyCode | Enum.UserInputType -- a key or gamepad button, or a mouse button
-- release: without a key, whatever is held
export type Keybind = {
	get: () -> string,
	getPad: () -> string,
	press: (keys: { Key }) -> (),
	release: (key: Key?) -> (),
}
export type Second = { does: string, run: () -> () }
export type Context = {
	title: string,
	shared: any, -- one table for every script on this client
	look: { ToggleKey: string, PadToggle: string, PadTabButtons: string, BlockSticks: string, IgnoreSticks: string },
	gamepad: boolean,
	tabKeys: boolean,
	pad: Gamepad.Gamepad,
	arrange: Arrange.Arrange,
	moving: () -> boolean, -- a hand holds the panel in VR: the sticks tilt it
	push: (stick: Enum.KeyCode, by: Vector3) -> (),
	grip: (input: InputObject, down: boolean) -> boolean, -- in VR. False: it doesn't move the panel
	scroll: (by: Vector3) -> (), -- how far the right stick is pushed
	isOpen: () -> boolean,
	show: (open: boolean) -> (),
	floats: () -> boolean, -- it is a window over the game, which goes on being played
	aimed: () -> boolean,
	at: (input: InputObject) -> Vector3, -- where it is
	typing: () -> boolean, -- the keyboard on the screen is open
	onHandle: (point: Vector3) -> boolean, -- on the button that opens it
	asking: () -> boolean,
	cancel: () -> boolean, -- a question; false if there was none
	clear: () -> boolean, -- the messages that stay; false if there were none
	stepTab: (by: number) -> (),
	hasFavorites: () -> boolean, -- there is a tab for them
	favorite: () -> (), -- adds the control the gamepad is on, or removes it
	second: () -> Second?, -- what Y does on the control the gamepad is on, if anything
	focusTab: () -> (), -- puts the gamepad on the current tab's controls
}
export type TypeKey = (button: Enum.KeyCode, state: Enum.UserInputState, position: Vector3) -> boolean
export type Keys = {
	Bind: () -> (), -- after look changed
	Hold: (open: boolean) -> (), -- the panel opened or closed
	Add: (keybind: Keybind) -> (),
	-- takes: "Pad", "Keys", or nil for keys and mouse buttons. finish gets nil if it was cancelled.
	-- A left click elsewhere than on the box cancels it.
	Record: (takes: string?, box: GuiObject, finish: (combo: string?) -> ()) -> (),
	StopRecording: (combo: string?) -> (),
	-- The gamepad's buttons for the keyboard on the screen, until it is nil. It returns whether it takes that one.
	Type: (run: TypeKey?) -> (),
	RecordClick: () -> boolean, -- the box was clicked: takes that as the shortcut. False if it wasn't recording one.
	Destroy: () -> (),
}

function Keys.IsPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Above whatever a game binds. Roblox's own actions still come first, see poll.
local PRIORITY = 1e9
local PAD_KEYS = {
	Enum.KeyCode.ButtonA,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.DPadUp,
	Enum.KeyCode.DPadDown,
	Enum.KeyCode.DPadLeft,
	Enum.KeyCode.DPadRight,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.Thumbstick2, -- scrolls. Not if the game has it too: it would turn the camera
	-- Only kept from the game
	Enum.KeyCode.ButtonL3,
	Enum.KeyCode.ButtonR3,
	-- Only for arranging the overlays, X for favorites and Y where it does something, else they are the game's
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	-- For the keyboard on the screen, and see OnTriggers. Else the game's too
	Enum.KeyCode.ButtonL2,
	Enum.KeyCode.ButtonR2,
}
local STICKS = { Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2 }
local TRIGGERS = { Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2 }
local STICK_REST = 0.1 -- what Roblox's camera takes for no movement

-- Whether the triggers switch tabs, instead of LB and RB. In VR they click with the laser
function Keys.OnTriggers(look: { PadTabButtons: string }): boolean
	return look.PadTabButtons == "Triggers" and not VR.On()
end

local function isGamepad(input: InputObject): boolean
	return string.find(input.UserInputType.Name, "^Gamepad") ~= nil
end
local function keyOf(input: InputObject): Key
	local device = input.UserInputType
	return if device == Enum.UserInputType.Keyboard or isGamepad(input) then input.KeyCode else device
end
local function clears(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete
end
-- The combination a key makes with the modifiers held right now. A modifier alone is just itself.
local function comboOf(key: Key): string
	local combo = ""
	for _, modifier in Config.Modifiers do
		if table.find(modifier.keys, key :: any) then
			return key.Name
		end
		for _, held in modifier.keys do
			if UserInputService:IsKeyDown(held) then
				combo ..= `{modifier.name}+`
				break
			end
		end
	end
	return combo .. key.Name
end

local function isTyping(): boolean
	if UserInputService:GetFocusedTextBox() then
		return true
	end
	-- Roblox doesn't tell scripts about its own chat box there
	local chat = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	return chat ~= nil and chat.IsFocused
end

-- Roblox may say that a VR controller's buttons are never down, though it tells when they are pressed and let go
local heldInVR: { [Enum.KeyCode]: boolean } = {}

local function isDown(key: Enum.KeyCode): boolean
	if heldInVR[key] then
		return true
	end
	for _, id in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(id, key) then
			return true
		end
	end
	return false
end
-- The stick that is pushed the furthest, with several gamepads
local function stickOf(key: Enum.KeyCode): InputObject?
	local furthest: InputObject? = nil
	for _, id in UserInputService:GetConnectedGamepads() do
		for _, input in UserInputService:GetGamepadState(id) do
			if input.KeyCode == key and (not furthest or input.Position.Magnitude > furthest.Position.Magnitude) then
				furthest = input
			end
		end
	end
	return furthest
end

-- How many buttons a combination has, if this press completes it, in any order. Else 0.
local function padMatch(combo: string, input: InputObject): number
	local buttons = Config.PadButtonsOf(combo)
	if not table.find(buttons, input.KeyCode) then
		return 0
	end
	for _, button in buttons do
		if button ~= input.KeyCode and not heldInVR[button] and not UserInputService:IsGamepadButtonDown(input.UserInputType, button) then
			return 0
		end
	end
	return #buttons
end

function Keys.New(context: Context): Keys
	local shared_, look, pad = context.shared, context.look, context.pad
	local toggleAction, panelAction = `DrawerUI/{context.title}/Toggle`, `DrawerUI/{context.title}/Panel`
	local padAction, recordAction = `DrawerUI/{context.title}/Pad`, `DrawerUI/{context.title}/Record`
	local typeAction = `DrawerUI/{context.title}/Type`

	-- --- recording ---
	local recording: { takes: string?, box: GuiObject, key: Key?, combo: string?, finish: (combo: string?) -> () }? = nil
	local recordKey: ((state: Enum.UserInputState, input: InputObject) -> ())? = nil
	local function stopRecording(combo: string?)
		local stopped = recording
		if stopped then
			recording = nil
			recordKey = nil
			ContextActionService:UnbindAction(recordAction)
			stopped.finish(combo)
		end
	end
	-- While Roblox's navigation has something selected in the game, it can keep the buttons from every script.
	-- So poll also looks at what is held down. seen: what the panel knows of; polled: what it only knows from there.
	local seen: { [Enum.KeyCode]: boolean }, polled: { [Enum.KeyCode]: boolean } = {}, {}
	-- A stick that is pushed when the panel opens stays the game's until it is let go. Else the game would never hear
	-- of that, and keep walking or turning.
	local rested: { [Enum.KeyCode]: boolean } = {}
	local function seeButtons()
		for _, key in Config.PadButtons do
			seen[key], polled[key] = isDown(key), false -- held already: not a new press
		end
	end
	local function seeSticks()
		for _, key in STICKS do
			local stick = stickOf(key)
			rested[key] = not stick or stick.Position.Magnitude < STICK_REST
		end
	end
	-- Whether poll already passed this one on
	local function isRepeat(state: Enum.UserInputState, input: InputObject): boolean
		local key, begin = input.KeyCode, state == Enum.UserInputState.Begin
		if begin and polled[key] then
			return true
		end
		if state ~= Enum.UserInputState.Change then
			seen[key], polled[key] = begin, false
		end
		return false
	end
	-- A button press that a panel acts on isn't also a script's shortcut. Shared, as it can be another window's.
	local function take(input: InputObject)
		shared_.DrawerUITaken = input.KeyCode
	end
	-- Takes every button, so that neither the panel nor the game acts on them. Done when the first one is let go.
	local function recordPad()
		local names: { string } = {}
		local function onKey(state: Enum.UserInputState, input: InputObject)
			local name = input.KeyCode.Name
			if state == Enum.UserInputState.Begin and not table.find(names, name) then
				take(input)
				table.insert(names, name)
			elseif state == Enum.UserInputState.End and table.find(names, name) then -- not the A that started this
				stopRecording(table.concat(names, "+"))
			end
		end
		seeButtons()
		recordKey = onKey
		ContextActionService:BindActionAtPriority(recordAction, function(_: string, state: Enum.UserInputState, input: InputObject)
			if not isRepeat(state, input) then
				onKey(state, input)
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY + 2, table.unpack(Config.PadButtons))
	end

	-- --- the keyboard on the screen ---
	local typeKey: TypeKey? = nil
	local function typed(state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local key, run = input.KeyCode, typeKey
		if table.find(STICKS, key) and context.moving() then -- also while the panel is closed
			context.push(key, if Config.HasStick(look.IgnoreSticks, key) then Vector3.zero else input.Position)
			return Enum.ContextActionResult.Sink
		elseif table.find(STICKS, key) and not rested[key] then
			rested[key] = input.Position.Magnitude < STICK_REST
			return Enum.ContextActionResult.Pass
		elseif not run or not run(key, state, input.Position) then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			take(input)
		end
		return Enum.ContextActionResult.Sink
	end

	-- --- the script's keybinds ---
	local keybinds: { Keybind } = {}
	local function release(key: Key?)
		for _, keybind in keybinds do
			keybind.release(key)
		end
	end
	-- Whether a key press is this shortcut. A plain key also counts with Shift, Ctrl or Alt held, as games use those
	-- to sprint or crouch, unless another shortcut is exactly that combination.
	local function isPressed(shortcut: string, key: Key): boolean
		local combo = comboOf(key)
		if shortcut == combo then
			return true
		elseif shortcut ~= key.Name or look.ToggleKey == combo then
			return false
		end
		for _, keybind in keybinds do
			if keybind.get() == combo then
				return false
			end
		end
		return true
	end
	-- The longest combination wins: L1 + X isn't also X
	local function pressPad(input: InputObject)
		local best = 1
		for _, keybind in keybinds do
			best = math.max(best, padMatch(keybind.getPad(), input))
		end
		for _, keybind in keybinds do
			local combo = keybind.getPad()
			if padMatch(combo, input) == best then
				keybind.press(Config.PadButtonsOf(combo) :: { any })
			end
		end
	end

	-- --- while the panel is open ---
	local function panelKey(state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local key, begin = input.KeyCode, state == Enum.UserInputState.Begin
		local isStick = table.find(STICKS, key) ~= nil
		if state == Enum.UserInputState.Change and not isStick then
			-- How hard a grip is squeezed, also before it counts as pressed. Not a release
			return if shared_.DrawerUITaken == key then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
		end
		if recording and not isStick then
			if begin and key == Enum.KeyCode.ButtonB then
				stopRecording(nil)
			end
			return Enum.ContextActionResult.Pass
		end
		if not table.find(PAD_KEYS, key) then
			if not context.aimed() then
				return Enum.ContextActionResult.Pass
			end
			for _, keybind in keybinds do
				if keybind.get() == key.Name then
					return Enum.ContextActionResult.Pass -- the script uses this key itself
				end
			end
			if begin and not context.asking() then
				context.stepTab(if key == Enum.KeyCode.Q then -1 else 1)
			end
			return Enum.ContextActionResult.Sink -- the game must not act on these too
		end

		local arranging, moving = context.arrange.Active(), context.moving()
		local isTrigger, onTriggers = table.find(TRIGGERS, key) ~= nil, Keys.OnTriggers(look)
		if isTrigger and (arranging or not onTriggers) then
			return Enum.ContextActionResult.Pass
		end
		local ofStick = isStick or key == Enum.KeyCode.ButtonL3 or key == Enum.KeyCode.ButtonR3
		-- Arranging and questions need the stick, whatever the settings
		local ignored = ofStick and Config.HasStick(look.IgnoreSticks, key) and not arranging and not context.asking()
		if key == Enum.KeyCode.Thumbstick1 then
			pad.Input(key, false, Vector3.zero) -- until it counts, below: it would go on if a setting changes while it is held
		elseif key == Enum.KeyCode.Thumbstick2 then
			context.scroll(Vector3.zero) -- as well
		end
		if ofStick and not Config.HasStick(look.BlockSticks, key) and not arranging and not moving and not context.asking() then
			if isStick then
				rested[key] = input.Position.Magnitude < STICK_REST -- if the setting changes now, the game hears that it is let go
			end
			-- The left one can walk and move over the controls, but not for a game that is played with a floating window next to it
			if key == Enum.KeyCode.Thumbstick1 and not ignored and not recording and (pad.Active() or not context.floats()) then
				if input.Position.Magnitude >= Theme.PadDeadzone then
					pad.Start()
				end
				pad.Input(key, false, input.Position)
			end
			return Enum.ContextActionResult.Pass
		end
		if (key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1) and not arranging and not recording and context.grip(input, begin) then
			if begin then
				take(input)
			end
			return Enum.ContextActionResult.Sink
		end
		-- A gamepad has no pointer to aim with: over a floating window its buttons are the game's, unless it opened the window
		-- or has a question to answer
		if context.floats() and not pad.Active() and not context.asking() and not ofStick then
			return Enum.ContextActionResult.Pass
		end
		local favors = key == Enum.KeyCode.ButtonX and pad.Active() and context.hasFavorites()
		-- Taken: it did something, and now it is let go
		local seconds = key == Enum.KeyCode.ButtonY and pad.Active() and (context.second() ~= nil or shared_.DrawerUITaken == key)
		if (key == Enum.KeyCode.ButtonX or key == Enum.KeyCode.ButtonY) and not arranging and not favors and not seconds then
			return Enum.ContextActionResult.Pass
		end
		if isStick and not rested[key] then
			rested[key] = input.Position.Magnitude < STICK_REST
			return Enum.ContextActionResult.Pass
		end
		if begin then
			take(input)
		end
		local moves = key == Enum.KeyCode.Thumbstick1 or string.find(key.Name, "^DPad") ~= nil
		if arranging then
			if moves then
				pad.Input(key, begin, input.Position) -- moves nothing now, but must know what is held when the panel is back
			end
			context.arrange.Input(key, begin, input.Position)
			return Enum.ContextActionResult.Sink
		end
		if moving and isStick then
			context.push(key, if ignored then Vector3.zero else input.Position) -- one that drifts would turn it
			return Enum.ContextActionResult.Sink
		end
		if key == Enum.KeyCode.Thumbstick2 and not ignored and not recording and not context.asking() then
			context.scroll(input.Position)
		end
		if recording or (ofStick and (ignored or key ~= Enum.KeyCode.Thumbstick1)) then
			return Enum.ContextActionResult.Sink
		end
		if begin or input.Position.Magnitude >= Theme.PadDeadzone then -- a resting stick still sends small changes
			pad.Start()
		end
		if moves then
			pad.Input(key, begin, input.Position)
		elseif begin and key == Enum.KeyCode.ButtonA then
			pad.Press()
		elseif begin and key == Enum.KeyCode.ButtonB then
			if not context.cancel() and not context.clear() then
				context.show(false)
			end
		elseif begin and key == Enum.KeyCode.ButtonX then
			if not context.asking() then
				context.favorite()
			end
		elseif begin and key == Enum.KeyCode.ButtonY then
			local second = context.second()
			if second then
				second.run()
			end
		elseif begin and not context.asking() and isTrigger == onTriggers then
			context.stepTab(if key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonL2 then -1 else 1)
			context.focusTab()
		end
		return Enum.ContextActionResult.Sink
	end
	local function onPanelKey(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		return if isRepeat(state, input) then Enum.ContextActionResult.Sink else panelKey(state, input)
	end

	-- Roblox's own gamepad navigation would move a second highlight behind the panel
	-- It is one switch for all windows: the first to open turns it off, the last to close puts it back.
	local navigation: { open: number, was: boolean, selected: GuiObject? } = shared_.DrawerUINavigation or { open = 0, was = true }
	shared_.DrawerUINavigation = navigation
	local holding = false
	local cleared: GuiObject? = nil
	-- Every frame, as some games turn it back on or select something again
	local function keepNavigation()
		if GuiService.GuiNavigationEnabled then
			navigation.was = true
			GuiService.GuiNavigationEnabled = false
		end
		local selected = GuiService.SelectedObject
		if not selected then
			cleared = nil
		elseif selected ~= cleared then -- once: with a game that insists, this would go on every frame
			cleared, navigation.selected = selected, selected
			GuiService.SelectedObject = nil
		end
	end
	local function holdNavigation(hold: boolean)
		if not context.gamepad or hold == holding then
			return
		end
		holding = hold
		if hold then
			if navigation.open == 0 then
				navigation.was, navigation.selected = false, nil
			end
			navigation.open += 1
			keepNavigation()
		else
			navigation.open -= 1
			cleared = nil
			if navigation.open == 0 then
				GuiService.GuiNavigationEnabled = navigation.was
				local selected = navigation.selected
				if selected and not GuiService.SelectedObject and selected:IsDescendantOf(game) then
					GuiService.SelectedObject = selected -- the game's own menu goes on where it was
				end
				navigation.selected = nil
			end
		end
	end

	-- --- opening ---
	-- With several windows only the newest one gets the press
	-- busy: whether a click there is for its panel, which is open, or for the button that opens it
	type Rank = { order: number, key: string, pad: string, busy: ((at: Vector3) -> boolean)? }
	local ranks: { [string]: Rank } = shared_.DrawerUIRanks or {}
	shared_.DrawerUIRanks = ranks
	local rank: Rank = { order = os.clock(), key = "None", pad = "None", busy = function(at)
		return context.isOpen() or context.typing() or context.onHandle(at)
	end }
	ranks[context.title] = rank
	local function anyBusy(at: Vector3): boolean
		for _, other in ranks do
			if other.busy and other.busy(at) then -- an older version of the library doesn't have it
				return true
			end
		end
		return false
	end
	-- Combinations that are held down and have done their work, for all windows. "poll": the press itself may still come
	local claims: { [string]: string } = shared_.DrawerUIClaims or {}
	shared_.DrawerUIClaims = claims

	local openKey: Enum.KeyCode? = nil
	local openButtons: { Enum.KeyCode } = {}
	local keyWasDown = false

	local function togglePad()
		if context.isOpen() then
			context.show(false)
			return
		end
		context.show(true)
		pad.Start(VR.On()) -- there, most use the laser
		context.focusTab()
	end
	local function toggleKeys()
		context.show(not context.isOpen())
	end
	local function pollToggle(kind: "key" | "pad", combo: string, down: boolean, run: () -> ())
		if not down then
			claims[combo] = nil
			return
		elseif claims[combo] then
			return
		end
		for _, other in ranks do
			if other.order > rank.order and (other :: any)[kind] == combo then
				return
			end
		end
		claims[combo] = "poll"
		if not recording and not GuiService.MenuIsOpen then
			run()
		end
	end
	local function poll()
		local taken = shared_.DrawerUITaken
		if taken and not isDown(taken) then
			shared_.DrawerUITaken = nil
		end
		local key = openKey
		if key then
			local down = UserInputService:IsKeyDown(key)
			-- Only as the key goes down: letting go of Ctrl later must not turn Ctrl+T into T
			if not down or (not keyWasDown and isPressed(rank.key, key) and not isTyping()) then
				pollToggle("key", rank.key, down, toggleKeys)
			end
			keyWasDown = down
		end
		if not context.gamepad then
			return
		end
		if #openButtons > 0 then
			local down = true
			for _, button in openButtons do
				down = down and isDown(button)
			end
			pollToggle("pad", rank.pad, down, togglePad)
		end
		local typing = typeKey ~= nil
		if not (context.isOpen() or typing) or GuiService.MenuIsOpen then
			return
		end
		keepNavigation()
		local onKey: (state: Enum.UserInputState, input: InputObject) -> () = recordKey or function(state, input)
			if typing then
				typed(state, input)
			else
				panelKey(state, input)
			end
		end
		for _, button in if recordKey then Config.PadButtons else PAD_KEYS do
			local down = not table.find(STICKS, button) and isDown(button)
			if down and shared_.DrawerUITaken == button then
				seen[button] = true -- a panel has it, maybe another window's
			elseif down ~= (seen[button] == true) then
				seen[button], polled[button] = down, down
				local state = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
				onKey(state, { KeyCode = button, Position = Vector3.zero, UserInputType = Enum.UserInputType.Gamepad1 } :: any)
			end
			if typing ~= (typeKey ~= nil) or not (typing or context.isOpen()) then
				return -- closed, or for something else from now on
			end
		end
		if not recording and GuiService.SelectedObject then -- else the stick's own events arrive
			for _, key_ in STICKS do
				local stick = stickOf(key_)
				if stick then
					onKey(Enum.UserInputState.Change, stick)
				end
			end
		end
	end

	local function bindKey()
		if rank.key == look.ToggleKey then
			return
		end
		rank.key = look.ToggleKey
		ContextActionService:UnbindAction(toggleAction)
		local key = Config.KeyOf(look.ToggleKey)
		if not key or key == Enum.KeyCode.None then
			openKey = nil
			return
		end
		openKey = key
		ContextActionService:BindActionAtPriority(toggleAction, function(_: string, state: Enum.UserInputState)
			if recording or not isPressed(look.ToggleKey, key) then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and claims[look.ToggleKey] ~= "poll" then
				claims[look.ToggleKey] = "event"
				toggleKeys()
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY, key)
	end
	local function bindPad()
		local combo = VR.PadToggle(look.PadToggle)
		if not context.gamepad or rank.pad == combo then
			return
		end
		rank.pad = combo
		ContextActionService:UnbindAction(padAction)
		openButtons = Config.PadButtonsOf(rank.pad)
		if #openButtons == 0 then
			return
		end
		-- Above the panel's own keys, which would keep the D-pad for themselves
		ContextActionService:BindActionAtPriority(padAction, function(_: string, state: Enum.UserInputState, input: InputObject)
			if state ~= Enum.UserInputState.Begin or padMatch(rank.pad, input) == 0 then
				return Enum.ContextActionResult.Pass
			end
			take(input)
			if claims[rank.pad] ~= "poll" then
				claims[rank.pad] = "event"
				togglePad()
			end
			return Enum.ContextActionResult.Sink
		end, false, PRIORITY + 1, table.unpack(openButtons))
	end

	-- In VR the trigger is the mouse button of the laser. Where that points at nothing, it may only be a gamepad's.
	local function pulls(input: InputObject): boolean
		return VR.On() and context.arrange.Active() and (Keys.IsPress(input) or table.find(TRIGGERS, input.KeyCode) ~= nil)
	end

	local connections = {
		RunService.RenderStepped:Connect(poll),
		UserInputService.InputBegan:Connect(function(input, processed)
			if pulls(input) then
				context.arrange.Press(true)
				return -- not the mouse, which would end arranging, nor a shortcut
			end
			if isGamepad(input) then
				heldInVR[input.KeyCode] = VR.On() or nil
				-- Not by whether it was processed: games often use these buttons themselves
				if not recording and shared_.DrawerUITaken ~= input.KeyCode then
					pressPad(input)
				end
				return
			end
			pad.Stop() -- the mouse, a finger or the keyboard took over
			local mouse = string.find(input.UserInputType.Name, "^MouseButton") ~= nil
			if input.UserInputType ~= Enum.UserInputType.Keyboard and not mouse then
				if Keys.IsPress(input) then
					stopRecording(nil)
				end
				return
			end
			local key = keyOf(input)
			if recording and mouse and (recording.takes or (Keys.IsPress(input) and not Builder.Covers(recording.box, context.at(input)))) then
				stopRecording(nil) -- clicked elsewhere: what is typed next is not the new shortcut
			elseif recording and recording.takes == "Pad" then
				stopRecording(if clears(input) then "None" else nil)
			elseif recording then
				recording.key, recording.combo = key, comboOf(key)
			elseif not processed or (mouse and not anyBusy(context.at(input))) then
				-- A game that uses the button itself marks it as processed
				for _, keybind in keybinds do
					if isPressed(keybind.get(), key) then
						keybind.press({ key })
					end
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if pulls(input) then
				context.arrange.Press(false)
			end
			local key = keyOf(input)
			heldInVR[key :: any] = nil
			if shared_.DrawerUITaken == key then
				shared_.DrawerUITaken = nil
			end
			release(key)
			-- Recorded on release: on the press, the new key would already open or close the drawer
			-- Not the left button, see RecordClick: the box's own click may come after this, and would start again
			if recording and recording.key == key and not Keys.IsPress(input) then
				stopRecording(if clears(input) then "None" else recording.combo)
			end
		end),
		UserInputService.GamepadDisconnected:Connect(function()
			table.clear(heldInVR)
			pad.Stop() -- a direction that was held would go on
			release()
		end),
		UserInputService.WindowFocusReleased:Connect(function() -- let go in another program, a key sends nothing here
			table.clear(heldInVR)
			release()
		end),
	}

	return {
		Bind = function()
			bindKey()
			bindPad()
		end,
		Type = function(run)
			typeKey = run
			for _, key in PAD_KEYS do -- let go of, for the panel: it doesn't hear of that any more
				if key == Enum.KeyCode.Thumbstick1 or string.find(key.Name, "^DPad") then
					pad.Input(key, false, Vector3.zero)
				end
			end
			context.scroll(Vector3.zero)
			seeButtons()
			seeSticks()
			holdNavigation(run ~= nil or context.isOpen())
			ContextActionService:UnbindAction(typeAction)
			if run and context.gamepad then
				ContextActionService:BindActionAtPriority(typeAction, function(_: string, state: Enum.UserInputState, input: InputObject)
					return if isRepeat(state, input) then Enum.ContextActionResult.Sink else typed(state, input)
				end, false, PRIORITY + 3, table.unpack(PAD_KEYS))
			end
		end,
		Hold = function(open)
			holdNavigation(open or typeKey ~= nil)
			if not open then
				stopRecording(nil)
				ContextActionService:UnbindAction(panelAction)
				return
			end
			seeButtons()
			seeSticks()
			local keys: { Enum.KeyCode } = if context.tabKeys then { Enum.KeyCode.Q, Enum.KeyCode.E } else {}
			if context.gamepad then
				table.move(PAD_KEYS, 1, #PAD_KEYS, #keys + 1, keys)
			end
			if #keys > 0 then
				ContextActionService:BindActionAtPriority(panelAction, onPanelKey, false, PRIORITY, table.unpack(keys))
			end
		end,
		Add = function(keybind)
			table.insert(keybinds, keybind)
		end,
		Record = function(takes, box, finish)
			recording = { takes = takes, box = box, finish = finish }
			if takes == "Pad" then
				recordPad()
			end
		end,
		StopRecording = stopRecording,
		RecordClick = function()
			if not recording or recording.key ~= Enum.UserInputType.MouseButton1 then
				return false
			end
			stopRecording(recording.combo)
			return true
		end,
		Destroy = function()
			release()
			for _, connection in connections do
				connection:Disconnect()
			end
			for _, action in { toggleAction, panelAction, padAction, recordAction, typeAction } do
				ContextActionService:UnbindAction(action)
			end
			holdNavigation(false)
			if ranks[context.title] == rank then
				ranks[context.title] = nil
			end
		end,
	}
end

return Keys
