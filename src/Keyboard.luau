--!strict
-- A keyboard on the screen for a gamepad and VR, with the keys where Steam's has them. It opens for any text box, of the
-- panel or of the game, and to write in the chat. In VR, every pull of the trigger takes the cursor out of a text box,
-- wherever it points at. So the text is kept here, and at the end given to the box as if it had been typed in there.
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Builder = require("./Builder")
local Config = require("./Config")
local Cursor = require("./Cursor")
local Emoji = require("./Emoji")
local Icons = require("./Icons")
local Keys = require("./Keys")
local VR = require("./VR")

local Theme = Config.Theme

local Keyboard = {}

export type Context = {
	title: string,
	shared: any, -- one table for every script on this client
	look: { Keyboard: boolean, IgnoreSticks: string },
	recent: { string }, -- emoji, the last one first
	save: () -> (), -- after a change of that
	gamepad: boolean,
	root: Frame,
	board: VR.Board,
	keys: Keys.Keys,
	icons: Icons.Icons,
	skin: (root: Instance) -> (),
	put: (object: any, property: string, role: string) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	mover: (bar: TextButton, line: Frame, way: string) -> (), -- moves that board when it is held
	playSound: (effect: string, always: boolean?) -> (),
	toast: (message: string, level: string?, seconds: number?) -> (),
}
export type Keyboard = {
	Active: () -> boolean,
	Chat: () -> (), -- opens it to write in the chat
	Over: (input: InputObject) -> boolean, -- that is on it
	Covers: (point: Vector3) -> boolean, -- there, on its own board in VR
	Leave: (root: Instance) -> (), -- closes it if it is for a text box in there
	Paint: () -> (), -- other colors or pictures
	Destroy: () -> (),
}

-- 15 wide. does: what a key without a character is for. button: does it too, on a gamepad
local function row(first: { Builder.KeySpec }, lower: string, upper: string, last: { Builder.KeySpec }): { Builder.KeySpec }
	for at = 1, #lower do
		table.insert(first, { width = 1, text = string.sub(lower, at, at), upper = string.sub(upper, at, at) })
	end
	return table.move(last, 1, #last, #first + 1, first)
end
local ROWS: { { Builder.KeySpec } } = {
	row({}, "`1234567890-=", "~!@#$%^&*()_+", { { width = 2, text = "Backspace", does = "Back", button = "ButtonX" } }),
	row({ { width = 1.5, text = "Tab", does = "Tab" } }, "qwertyuiop[]", "QWERTYUIOP{}", { { width = 1.5, text = "\\", upper = "|" } }),
	row({ { width = 1.75, text = "Caps", does = "Caps", button = "ButtonL3" } }, "asdfghjkl;'", 'ASDFGHJKL:"', {
		{ width = 2.25, text = "Enter", does = "Enter", button = "ButtonR2" },
	}),
	row({ { width = 2.25, text = "Shift", does = "Shift", button = "ButtonL2" } }, "zxcvbnm,./", "ZXCVBNM<>?", {
		{ width = 2.75, text = "Shift", does = "Shift", button = "ButtonL2" },
	}),
	{
		{ width = 1.25, text = "😀", does = "Emoji" },
		{ width = 7.75, text = "", does = "Space", button = "ButtonY" },
		{ width = 1.25, text = "◀", does = "Left" },
		{ width = 1.25, text = "▶", does = "Right" },
		{ width = 1.75, text = "Paste", does = "Paste" },
		{ width = 1.75, text = "⌨▼", does = "Hide" },
	},
}
-- While there are emoji, the row above the space bar has a tab for each group, and first one for those typed last
ROWS[3][1].emoji = { width = 1.75, text = "Caps", does = "Caps" }
ROWS[4][1].emoji = { width = 2.25, text = "◀ Page", does = "Before", button = "ButtonL3" }
ROWS[4][12].emoji = { width = 2.75, text = "Page ▶", does = "After", button = "ButtonL2" }
for index, picture in { "🕒", "😀", "👋", "🐻", "🍕", "🚗", "🎈", "💡", "❤", "🏁" } do
	ROWS[4][index + 1].emoji = { width = 1, text = picture, does = "Group", group = index - 1 }
end
local TRIGGERS = { Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2 }

-- Few executors let scripts read what was copied. Without that, the key empties the text.
local readClipboard: (() -> string)? = getclipboard

type Key = {
	plain: Builder.KeySpec, -- without emoji
	spec: Builder.KeySpec, -- now
	cap: Builder.Keycap,
	draw: (hints: { Icons.Hint }) -> boolean, -- the button that does it too
	row: number,
	middle: number,
	place: number?, -- which one it is of the keys with an emoji
	hot: boolean,
	shown: string,
}
-- send: for the chat, instead of the box
type Target = { box: TextBox?, send: ((text: string) -> ())?, about: string }

function Keyboard.New(context: Context): Keyboard
	local shared_, look, board = context.shared, context.look, context.board
	local target: Target? = nil
	local settling = false -- the box gets the cursor for a moment, to be given the text
	local first, openedAt = "", 0
	local text, caret = "", 0 -- the cursor is after that many bytes
	local shift, held, caps, emoji = false, false, false, false -- shift: for one character; held: with the trigger
	local places = 0 -- how many keys have an emoji
	local pages: { { group: number, list: { string } } } = { { group = 0, list = {} } } -- group 0: those typed last
	local page = 2
	local ui: Builder.Keyboard? = nil -- made the first time
	local rows: { { Key } } = {}
	local all: { Key } = {}
	local focus: Key? = nil -- with a gamepad
	local connections: { RBXScriptConnection } = {}
	local holdCursor = Cursor.New()
	-- Goes on while it is held
	local again: { run: () -> (), at: number }? = nil
	local way: string? = nil
	-- While VR's trigger is held, the press can arrive again and again. Only the first one counts, until it is let go.
	local pressed, pulled = false, false -- on a key; the trigger as a button, which ends after the click does

	local function padded(): boolean -- a gamepad moves over the keys, and has buttons for some
		return context.gamepad and not VR.On()
	end

	-- --- looks ---
	local function characterOf(key: Key): string
		local spec, up = key.spec, shift or held
		if emoji and key.place then
			return pages[page].list[key.place] or "" -- not every page is full
		elseif spec.upper and (if string.find(spec.text, "%a") then up ~= caps else up) then
			return spec.upper
		end
		return spec.text
	end
	local function paint()
		for _, key in all do
			local spec, cap = key.spec, key.cap
			local lit = (spec.does == "Shift" and (shift or held)) or (spec.does == "Caps" and caps) or (spec.does == "Emoji" and emoji)
			local open = spec.group == pages[page].group -- a tab
			local on = key == focus and padded()
			local shown = `{on} {key.hot} {lit} {emoji} {open}`
			if not spec.does then
				cap.Main.Text = characterOf(key)
			end
			if key.shown == shown then
				continue
			end
			key.shown = shown
			-- As attributes too, for when the theme changes
			local function set(object: GuiObject, property: string, role: string)
				object:SetAttribute(property, role)
				context.put(object, property, role)
			end
			set(cap.Button, "BackgroundColor3", if open or (on and not spec.group) then "Accent" elseif key.hot then "Hover" elseif spec.does then "Background" else "Card")
			set(cap.Main, "TextColor3", if open or (on and not spec.group) then "OnAccent" elseif lit then "Accent" else "Text")
			cap.Ring.Enabled = on and spec.group ~= nil
			cap.Small.Visible = not emoji
			local down = if emoji or cap.Small.Text == "" then 0 else Theme.Space.Row
			cap.Main.Position, cap.Main.Size = UDim2.fromOffset(0, down), UDim2.new(1, 0, 1, -down)
		end
	end
	local function paintHints()
		for _, key in all do
			local button = key.spec.button
			local shows = button and context.gamepad and not (VR.On() and string.find(button, "2$")) -- those click there
			key.draw({ { keys = if shows then button :: string else "" } })
		end
	end
	local function paintText()
		local made, to = ui, target
		if made and to then
			local shown = `{string.sub(text, 1, caret)}|{string.sub(text, caret + 1)}`
			made.Text.Text = if text == "" then `| {to.about}` else (string.gsub(shown, "%s", " "))
			made.Text:SetAttribute("TextColor3", if text == "" then "Muted" else "Text")
			context.put(made.Text, "TextColor3", if text == "" then "Muted" else "Text")
			-- A long one: its end
			made.Text.TextXAlignment = if made.Text.TextBounds.X > made.Text.AbsoluteSize.X
				then Enum.TextXAlignment.Right
				else Enum.TextXAlignment.Left
		end
	end

	-- --- typing ---
	local function write(new: string, to: number)
		text, caret = new, to
		local box = if target then target.box else nil
		if box then
			box.Text = new -- for a list that is searched while one types
			if box:IsFocused() then
				box.CursorPosition = to + 1
			end
		end
		paintText()
	end
	local function insert(what: string)
		write(string.sub(text, 1, caret) .. what .. string.sub(text, caret + 1), caret + #what)
	end
	-- By what one sees as one: a flag is several characters
	local function before(): number
		local from = 0
		for first in utf8.graphemes(text) do
			if first > caret then
				break
			end
			from = first - 1
		end
		return from
	end
	local function after(): number
		for _, last in utf8.graphemes(text) do
			if last > caret then
				return last
			end
		end
		return #text
	end
	local function move(to: number)
		write(text, to)
	end

	-- --- closing ---
	-- enter: as the Enter key. done: the box already has its text
	local function close(enter: boolean, done: boolean?)
		local was = target
		if not was then
			return
		end
		target, again, way = nil, nil, nil
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		if shared_.DrawerUITyping == context.title then
			shared_.DrawerUITyping = nil
		end
		context.keys.Type(nil)
		holdCursor(false)
		if ui then
			ui.Frame.Visible, ui.Mover.Visible = false, false
		end
		for _, key in all do
			key.hot = false -- Roblox may not tell that the laser left it
		end

		local box, typed, send = was.box, text, was.send
		if send then
			if box then
				box.Text = if enter then "" else typed
				box:ReleaseFocus()
			end
			if enter and string.find(typed, "%S") then
				send(typed)
			end
		elseif not box or done or not box.Parent then
			return
		elseif box:IsFocused() then
			box:ReleaseFocus(enter)
		elseif enter or typed ~= first then
			settling = true
			box:CaptureFocus()
			task.wait() -- its script may change the text as it gets the cursor
			box.Text = typed
			box:ReleaseFocus(enter)
			settling = false
		end
	end

	-- --- keys ---
	local function turnTo(to: number)
		page = (to - 1) % #pages + 1
		pages[1].list = table.clone(context.recent) -- only now, so that they don't move while one types them
	end
	local function showEmoji(on: boolean)
		emoji = on
		for _, key in all do
			local other = key.plain.emoji
			if other then
				key.spec = if on then other else key.plain
				key.cap.Main.Text = key.spec.text
			end
		end
		turnTo(page)
		paintHints()
	end
	local function typedEmoji(what: string)
		local recent = context.recent
		local at = table.find(recent, what)
		if at then
			table.remove(recent, at)
		end
		table.insert(recent, 1, what)
		recent[places + 1] = nil
		context.save()
	end
	local function press(key: Key)
		local does = key.spec.does
		context.playSound("Click")
		if not does then
			local what = characterOf(key)
			insert(what)
			shift = false
			if emoji and what ~= "" then
				typedEmoji(what)
			end
		elseif does == "Before" then
			turnTo(page - 1)
		elseif does == "After" then
			turnTo(page + 1)
		elseif does == "Group" then
			for index, one in pages do
				if one.group == key.spec.group then
					turnTo(index)
					break
				end
			end
		elseif does == "Back" then
			local from = before()
			write(string.sub(text, 1, from) .. string.sub(text, caret + 1), from)
		elseif does == "Space" then
			insert(" ")
		elseif does == "Tab" then
			insert("\t")
		elseif does == "Left" then
			move(before())
		elseif does == "Right" then
			move(after())
		elseif does == "Shift" then
			shift = not shift
		elseif does == "Caps" then
			caps = not caps
		elseif does == "Emoji" then
			showEmoji(not emoji)
			shift, held, again = false, false, nil -- the left trigger does something else now
		elseif does == "Paste" then
			if readClipboard then
				local ok, copied = pcall(readClipboard)
				if ok and type(copied) == "string" and utf8.len(copied) then
					insert(copied)
				end
			else
				write("", 0)
			end
		elseif does == "Enter" then
			local box = if target then target.box else nil
			if box and box.MultiLine and not (target :: Target).send then
				insert("\n")
			else
				close(true)
				return
			end
		else
			close(false)
			return
		end
		paint()
	end
	local function hold(run: () -> ())
		again = { run = run, at = os.clock() + Theme.PadDelay }
		run()
	end
	local function pressDown(key: Key)
		local does = key.spec.does
		if does == "Back" or does == "Left" or does == "Right" or does == "Before" or does == "After" then
			hold(function()
				press(key)
			end)
		else
			press(key)
		end
	end
	local function keyFor(button: string): Key?
		for _, key in all do
			if key.spec.button == button then
				return key
			end
		end
		return nil
	end

	local function covers(point: Vector3?): boolean
		local made = ui
		if not target or not made or not point then
			return false
		end
		return Builder.Covers(made.Frame, point) or (made.Mover.Visible and Builder.Covers(made.Mover, point))
	end
	local function over(input: InputObject): boolean
		local point: Vector3? = input.Position
		if board.Floats() then
			point = (board.Aim(VR.Keyboard))
		end
		return covers(point)
	end

	-- --- gamepad ---
	local function step(to: string)
		local from = focus
		if not from then
			return
		end
		if to == "Left" or to == "Right" then
			local line = rows[from.row]
			local at = table.find(line, from) :: number
			focus = line[(at - 1 + (if to == "Right" then 1 else -1)) % #line + 1]
		else
			local line = rows[(from.row - 1 + (if to == "Down" then 1 else -1)) % #rows + 1]
			local best = line[1]
			for _, key in line do
				if math.abs(key.middle - from.middle) < math.abs(best.middle - from.middle) then
					best = key
				end
			end
			focus = best
		end
		context.playSound("Hover")
		paint()
	end
	local function head(to: string?)
		if to ~= way then
			way, again = to, nil
			if to then
				hold(function()
					step(to)
				end)
			end
		end
	end
	-- False: not for the keyboard
	local function onPad(button: Enum.KeyCode, state: Enum.UserInputState, position: Vector3): boolean
		local name, begin = button.Name, state == Enum.UserInputState.Begin
		local ended = state == Enum.UserInputState.End
		if VR.On() then
			local aimed: Key? = nil
			for _, key in all do
				aimed = if key.hot then key else aimed
			end
			if table.find(TRIGGERS, button) then
				if begin then
					pulled = true
				elseif ended then
					pressed, pulled = false, false
				end
				return covers((board.Aim(VR.Keyboard))) -- the laser clicks. The game's gun must not
			elseif name == "ButtonA" then
				if aimed and begin then
					pressDown(aimed)
				elseif ended then
					again = nil
				end
				return aimed ~= nil
			elseif name ~= "ButtonB" and not keyFor(name) then
				return false -- moving and turning, and the grips
			end
		end
		local toward = string.match(name, "^DPad(%a+)$")
		if button == Enum.KeyCode.Thumbstick1 then
			local x, y = position.X, position.Y
			if Config.HasStick(look.IgnoreSticks, button) or math.max(math.abs(x), math.abs(y)) < Theme.PadDeadzone then
				head(nil)
			elseif math.abs(x) > math.abs(y) then
				head(if x > 0 then "Right" else "Left")
			else
				head(if y > 0 then "Up" else "Down")
			end
		elseif toward then
			if begin then
				head(toward)
			elseif ended and way == toward then
				head(nil)
			end
		elseif name == "ButtonL2" and not emoji then
			if begin or ended then
				held = begin
				paint()
			end
		elseif ended then
			again = nil
		elseif begin and name == "ButtonB" then
			close(false)
		elseif begin and (name == "ButtonL1" or name == "ButtonR1") then
			hold(function()
				move(if name == "ButtonL1" then before() else after())
			end)
		elseif begin then
			local key = if name == "ButtonA" then focus else keyFor(name)
			if key then
				pressDown(key)
			end
		end
		return true
	end

	-- --- opening ---
	local function build(): Builder.Keyboard
		local made = Builder.Keyboard(ROWS)
		for index, caps_ in made.Rows do
			local line: { Key }, x = {}, 0
			for at, cap in caps_ do
				local spec = ROWS[index][at]
				local typesEmoji = not spec.does and not spec.emoji
				if typesEmoji then
					places += 1
				end
				local key: Key = {
					plain = spec,
					spec = spec,
					cap = cap,
					draw = context.icons.Row(cap.Hint, Theme.Size.HintPicture),
					row = index,
					middle = x + spec.width / 2,
					place = if typesEmoji then places else nil,
					hot = false,
					shown = "",
				}
				x += spec.width
				if spec.does == "Paste" and not readClipboard then
					cap.Main.Text = "Clear"
				end
				context.onHover(cap.Button, function(hot)
					key.hot = hot
					paint()
				end)
				cap.Button.InputBegan:Connect(function(input)
					if target and Keys.IsPress(input) and not pressed then
						pressed = true
						pressDown(key)
					end
				end)
				table.insert(line, key)
				table.insert(all, key)
			end
			table.insert(rows, line)
		end
		for group, start in Emoji.Starts do
			local last = (Emoji.Starts[group + 1] or #Emoji.All + 1) - 1
			for from = start, last, places do
				table.insert(pages, { group = group, list = table.move(Emoji.All, from, math.min(from + places - 1, last), 1, {}) })
			end
		end
		context.mover(made.Mover, made.MoverLine, VR.Keyboard)
		ui = made
		return made
	end
	local function open(new: Target)
		local owner = shared_.DrawerUITyping -- several scripts can have one, and all hear of the text box
		if owner and owner ~= context.title then
			return
		end
		shared_.DrawerUITyping = context.title
		target, openedAt = new, os.clock()
		shift, held, caps = false, false, false
		pressed, pulled = false, false
		local box = new.box
		text = if box then box.Text else ""
		first, caret = text, #text

		local made = ui or build()
		focus = rows[3][6] -- G, in the middle
		local layer = board.Layer(VR.Keyboard)
		local frame = made.Frame
		frame.Parent = layer or context.root
		frame.AnchorPoint = Vector2.new(0.5, if layer then 0.5 else 1)
		frame.Position = if layer then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 1, -Theme.Size.KeyboardMargin)
		made.Mover.Parent, made.Mover.Visible = frame.Parent, layer ~= nil
		if layer then
			board.Again(VR.Keyboard)
		end
		context.skin(frame)
		context.skin(made.Mover)
		showEmoji(false)
		paint()
		paintText()
		frame.Visible = true
		context.keys.Type(onPad)
		holdCursor(VR.On()) -- some games turn the laser off

		local function on(signal: RBXScriptSignal, run: (...any) -> ())
			table.insert(connections, signal:Connect(run))
		end
		on(RunService.RenderStepped, function()
			local repeats = again
			if box and not box.Parent then
				close(false, true)
			elseif repeats and os.clock() >= repeats.at then
				repeats.at = os.clock() + Theme.PadRepeat
				repeats.run()
			end
		end)
		on(UserInputService.InputEnded, function(input: InputObject)
			if Keys.IsPress(input) then
				again, pressed = nil, pulled
			end
		end)
		on(UserInputService.InputBegan, function(input: InputObject)
			-- Elsewhere, so the box has lost the cursor by now, unless that was on the box. Shooting must not lose a chat message.
			if box and not new.send and Keys.IsPress(input) and not over(input) and not box:IsFocused() then
				close(false)
			end
		end)
		if box then
			-- Also typed with a real keyboard, or changed by the box's script
			local function sync()
				if box:IsFocused() then
					text = box.Text
					caret = if box.CursorPosition > 0 then math.min(#text, box.CursorPosition - 1) else #text
					paintText()
				end
			end
			on(box:GetPropertyChangedSignal("Text"), sync)
			on(box:GetPropertyChangedSignal("CursorPosition"), sync)
			on(box.FocusLost, function(enter: boolean, cause: InputObject?)
				local device = if cause then cause.UserInputType else nil
				-- By a click: InputBegan knows where. By nothing: a script did it, but not one that reacts to it opening
				if enter or device == Enum.UserInputType.Keyboard or (not device and os.clock() - openedAt > 0.3) then
					close(false, true)
				end
			end)
		end
	end

	-- --- the text boxes ---
	local function onFocus(box: TextBox)
		if settling or not look.Keyboard or not box.TextEditable then
			return
		elseif not VR.On() and not (context.gamepad and string.find(UserInputService:GetLastInputType().Name, "^Gamepad")) then
			return
		end
		if target then
			if target.box == box then
				return
			end
			close(false)
			if not box:IsFocused() then -- the one before needed the cursor once more
				box:CaptureFocus()
			end
		end
		open({ box = box, about = box.PlaceholderText })
	end

	local function channelOf(bar: ChatInputBarConfiguration?): TextChannel?
		local channels = TextChatService:FindFirstChild("TextChannels")
		return (bar and bar.TargetTextChannel) or (channels and channels:FindFirstChild("RBXGeneral")) :: any
	end
	local function send(message: string)
		local channel = channelOf(TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration"))
		task.spawn(function()
			local ok, sent = pcall(function(): string
				return (channel :: TextChannel):SendAsync(message).Status.Name
			end)
			if not ok or (sent ~= "Success" and sent ~= "Sending") then
				context.toast(`The chat didn't take the message: {sent}`, "Warn")
			end
		end)
	end
	local ABOUT_CHAT = "Write in the chat"

	local always = { UserInputService.TextBoxFocused:Connect(onFocus) }
	-- Roblox doesn't tell scripts about its own chat box there
	local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if bar then
		table.insert(always, bar:GetPropertyChangedSignal("IsFocused"):Connect(function()
			local box = bar.TextBox
			if bar.IsFocused and box and not target and look.Keyboard and (VR.On() or (context.gamepad and string.find(UserInputService:GetLastInputType().Name, "^Gamepad"))) then
				open({ box = box, send = send, about = ABOUT_CHAT })
			end
		end))
	end

	return {
		Active = function()
			return target ~= nil
		end,
		Chat = function()
			if target then
				close(false)
			elseif channelOf(bar) then
				open({ send = send, about = ABOUT_CHAT })
			else
				context.toast("This game has no chat to write in", "Warn")
			end
		end,
		Over = over,
		Covers = covers,
		Leave = function(root)
			local box = if target then target.box else nil
			if box and box:IsDescendantOf(root) then
				close(false)
			end
		end,
		Paint = function()
			if ui then
				context.skin(ui.Frame) -- in VR it isn't with the rest
				context.skin(ui.Mover)
				paintHints()
			end
		end,
		Destroy = function()
			close(false, true)
			for _, connection in always do
				connection:Disconnect()
			end
		end,
	}
end

return Keyboard
