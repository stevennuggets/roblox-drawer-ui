--!strict
-- The library itself: CreateWindow, tabs, controls, tweens, input, saving and cleanup.
local ContentProvider = game:GetService("ContentProvider")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Arrange = require("./Arrange")
local AutoLoad = require("./AutoLoad")
local Builder = require("./Builder")
local BuiltinTabs = require("./BuiltinTabs")
local Config = require("./Config")
local Cursor = require("./Cursor")
local Dashboard = require("./Dashboard")
local Favorites = require("./Favorites")
local Gamepad = require("./Gamepad")
local Hub = require("./Hub")
local Icons = require("./Icons")
local Images = require("./Images")
local Keyboard = require("./Keyboard")
local Keys = require("./Keys")
local Logs = require("./Logs")
local LongText = require("./LongText")
local Messages = require("./Messages")
local Overlays = require("./Overlays")
local Profiles = require("./Profiles")
local Scripts = require("./Scripts")
local Shades = require("./Shades")
local Sounds = require("./Sounds")
local VR = require("./VR")

local Theme = Config.Theme
local isPress = Keys.IsPress

-- SetOptions: new choices. Picks value if given, else keeps the current one, or the first if that is gone.
export type Dropdown = {
	Get: (self: any) -> any,
	Set: (self: any, value: any) -> (),
	SetOptions: (self: any, options: { any }, value: any?) -> (),
	Slider: Element<number>?,
}
export type Element<T> = { Get: (self: any) -> T, Set: (self: any, value: T) -> () }

-- IsHeld: whether its keys are down right now
export type Keybind = Element<string> & { IsHeld: (self: any) -> boolean }

-- Get: the name, ID or file the user picked, or "" for the default. Play: again from the start, if it still plays.
export type Sound = Element<string> & { Play: (self: any) -> () }

-- true, or a function that is asked again after every change
export type Gate = boolean | () -> boolean

-- Default: without one a switch is off, a slider at Min, a dropdown on its first option, and the rest empty.
-- Info: an (i) after the name, with this text as a tooltip.
-- Disabled: greys the control out while it is (or returns) true. Hidden: takes it away.
-- Flag: the name a value is saved under; without one it isn't saved.
-- Callback: runs on every change, and once at the start if a saved value replaced the default.
-- Shortcut: a box next to the switch, with keys and buttons that flip it. Takes what a keybind does. {} starts without any.
export type ToggleOptions = {
	Name: string,
	Default: boolean?,
	Shortcut: ShortcutOptions?,
	Flag: string?,
	Callback: ((value: boolean) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type SliderOptions = {
	Name: string,
	Min: number,
	Max: number,
	Increment: number?, -- default 1; 0: no steps
	Suffix: string?,
	Format: ((value: number) -> string)?, -- the text to show, instead of the number and Suffix
	Presets: { number }?, -- one-click values under the slider
	Live: boolean?, -- false: applies when the slider is let go, not while it moves
	Picked: (() -> ())?, -- for AddSound, with Live = false: the user changed it, not a script or a profile
	Default: number?,
	Flag: string?,
	Callback: ((value: number) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- Its value is { low, high }
export type RangeOptions = {
	Name: string,
	Min: number,
	Max: number,
	Increment: number?, -- default 1; 0: no steps
	Suffix: string?,
	Format: ((value: number) -> string)?, -- gets one end at a time
	Live: boolean?,
	Default: { number }?, -- without one, from Min to Max
	Flag: string?,
	Callback: ((value: { number }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type DropdownOptions = {
	Name: string,
	Options: { any }, -- values, or { value, text to show } pairs. A value is text or a number.
	Placeholder: string?, -- adds a first choice with this text, whose value is ""
	-- For lists of sounds: a small slider on the line with the name, what a pick does, also of the same option again,
	-- and whether a value that isn't in Options is fine too
	Slider: SliderOptions?,
	Picked: (() -> ())?,
	Preview: ((value: any) -> ())?, -- for sounds: plays it, without picking it
	Stays: ((value: any) -> boolean)?,
	Default: any?,
	Flag: string?,
	Callback: ((value: any) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type MultiOptions = {
	Name: string,
	Options: { any }, -- as for a dropdown
	Default: { any }?,
	Flag: string?,
	Callback: ((value: { any }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type TextboxOptions = {
	Name: string,
	Placeholder: string?,
	MaxLength: number?,
	Rows: number?, -- a bigger box with several lines
	Code: boolean?, -- in a font where all characters are as wide
	Live: boolean?, -- false: applies on Enter or when the box is left, not on every key
	Default: string?,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type ColorOptions = {
	Name: string,
	Default: Color3?,
	Flag: string?,
	Callback: ((value: Color3) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
export type PaletteOptions = {
	Name: string,
	Default: { Color3 }?,
	Max: number?, -- default 12
	Flag: string?,
	Callback: ((value: { Color3 }) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- A key combination is text such as "T", "Ctrl+Shift+T" or "None". Default also takes a KeyCode.
-- Callback: the key was changed. Pressed: the key was pressed.
export type KeybindOptions = {
	Name: string,
	Default: (string | Enum.KeyCode | Enum.UserInputType)?,
	Pressed: (() -> ())?,
	Released: (() -> ())?,
	Pad: (string | Enum.KeyCode)?, -- gamepad buttons that do the same, such as "ButtonL2" or "ButtonL1+ButtonX". Saved as "<Flag>.pad"
	VR: (string | Enum.KeyCode)?, -- the same on VR controllers, Pad if left out. Saved as "<Flag>.vr"
	-- For the Settings tab: where the panel's own gamepad buttons are kept. Its keybind takes no mouse button, and only stores.
	Panel: { Default: string, Flag: string, Callback: (value: string) -> () }?,
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- Flag: "<Flag of the switch>.key" if left out
export type ShortcutOptions = {
	Default: (string | Enum.KeyCode | Enum.UserInputType)?,
	Pad: (string | Enum.KeyCode)?,
	VR: (string | Enum.KeyCode)?,
	Flag: string?,
	Callback: ((value: string) -> ())?,
}
-- A sound of the script, such as a hit sound. The user picks another one, and its volume.
export type SoundOptions = {
	Name: string,
	Default: (string | number)?, -- a name from the list, a Roblox sound ID, or a file in DrawerUI/sounds. "Ping" if left out.
	Volume: number?, -- percent, 0 to 200, default 100. Saved as "<Flag>.volume"
	Flag: string?,
	Callback: ((value: string) -> ())?,
	Disabled: Gate?, -- also keeps it silent
	Hidden: Gate?,
	Info: string?,
}
-- Confirm: a question to answer first
-- Progress: shows a bar instead of a spinner. Callback gets a function that sets how far it is, from 0 to 1.
export type ButtonOptions = {
	Name: string,
	Callback: (progress: (done: number) -> ()) -> (),
	Progress: boolean?,
	Confirm: string?,
	Disabled: Gate?,
	Hidden: Gate?,
	Info: string?,
}
-- End: when the text gets longer, it scrolls to its end
export type BoxOptions = { Name: string, Text: string | () -> string, End: boolean?, Disabled: Gate?, Hidden: Gate?, Info: string? }
export type Common = { Disabled: Gate?, Hidden: Gate?, Info: string? }
-- Open: starts unfolded; after that the saved state decides
export type GroupOptions = { Name: string, Open: boolean?, Disabled: Gate?, Hidden: Gate?, Info: string? }

export type Controls = {
	AddToggle: (self: any, options: ToggleOptions) -> Element<boolean>,
	AddSlider: (self: any, options: SliderOptions) -> Element<number>,
	AddRangeSlider: (self: any, options: RangeOptions) -> Element<{ number }>,
	AddDropdown: (self: any, options: DropdownOptions) -> Dropdown,
	AddMultiDropdown: (self: any, options: MultiOptions) -> Element<{ any }>,
	AddTextbox: (self: any, options: TextboxOptions) -> Element<string>,
	AddColorPicker: (self: any, options: ColorOptions) -> Element<Color3>,
	AddPalette: (self: any, options: PaletteOptions) -> Element<{ Color3 }>,
	AddKeybind: (self: any, options: KeybindOptions) -> Keybind,
	AddSound: (self: any, options: SoundOptions) -> Sound,
	AddButton: (self: any, options: ButtonOptions) -> (),
	AddLabel: (self: any, text: string | () -> string, options: Common?) -> (),
	AddBox: (self: any, options: BoxOptions) -> (), -- a dark box for longer text, that scrolls
	AddLog: (self: any) -> (), -- the log viewer, somewhere other than its own tab
	AddRow: (self: any, options: Common?) -> Controls, -- add controls to it: they go side by side
	AddGroup: (self: any, options: GroupOptions) -> Controls, -- add controls to it: a click on its name folds them away
}
export type Tab = Controls
-- Open: starts expanded, when all sections are in one list ("One page per tab" off)
export type TabOptions = {
	Name: string,
	Icon: string?,
	Open: boolean?,
	Side: string?, -- "Left" | "Right": in VR, with Dashboard on, it has a window of its own beside the menu. Else it is a tab like the others
	App: boolean?, -- there, it is opened with a button on the bar below the menu. Else it is a tab like the others
}
-- What such an app gets to work with, for the mouse, a finger, a gamepad and the laser alike
export type AppContext = {
	press: (button: TextButton, run: () -> (), adjust: ((by: number) -> ())?) -> (), -- adjust: left and right on a gamepad
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	isPress: (input: InputObject) -> boolean,
	startDrag: (input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?) -> (),
	at: (input: InputObject) -> Vector3,
	focus: (within: Instance) -> (), -- the gamepad goes on in there
	covered: { [Instance]: GuiObject }, -- it doesn't find what is in there while that is visible
	toast: (message: string, level: string?, seconds: number?) -> (),
	tween: (object: Instance, info: TweenInfo, goal: { [string]: any }) -> Tween, -- at once for those who want no motion
	still: () -> boolean, -- they do
	shown: () -> boolean, -- the user sees the app
}
export type AppHint = { does: string, run: () -> () }
-- Only Content is needed
export type App = {
	Content: GuiObject, -- goes into the window, below its header
	Fit: ((width: number) -> ())?, -- of the window. Default: Content gets that width, in the app's shape
	Start: (() -> ())?, -- opened for the first time
	Back: (() -> boolean)?, -- B on a gamepad: one page back. false: on the first one, so the window closes
	Step: ((by: number) -> ())?, -- the shoulder buttons, or the triggers, see PadTabButtons: to another tab
	Hint: ((key: string) -> AppHint?)?, -- what "ButtonX" and "ButtonY" do now
	Focused: ((object: GuiObject?) -> ())?, -- by a gamepad
	Turn: ((by: number) -> ())?, -- the right stick, sideways, over nothing that scrolls. In radians
	Sound: ((effect: string) -> boolean)?, -- plays its own instead of the panel's (see Sounds.Effects). false: it has none
	Destroy: (() -> ())?,
}
export type AppOptions = {
	Name: string,
	Icon: string?,
	Shape: Vector2?, -- of its content, width to height. Default 16 to 9
	New: (context: AppContext) -> App,
}
-- Controls added to the window itself go above the tabs' own
export type Window = Controls & {
	Gui: ScreenGui,
	AddTab: (self: any, options: TabOptions) -> Tab,
	AddFavoritesTab: (self: any) -> (), -- puts a star on every control, and shows the ones the user picks
	AddLayoutTab: (self: any) -> (), -- lets the user pick the panel's shape
	AddProfilesTab: (self: any) -> (), -- switch between sets of settings, export and import them
	AddSoundsTab: (self: any) -> (), -- pick the sound of each effect
	AddSettingsTab: (self: any) -> (), -- theme, size, sounds on or off, key, reset
	AddOverlaysTab: (self: any) -> (), -- show and pin each overlay
	AddExecutorTab: (self: any) -> (), -- an app that runs the code one types, or saved scripts
	AddScriptHubTab: (self: any) -> (), -- an app to look through the scripts on scriptblox.com, and run them
	-- An app that draws itself, in a window of its own, with a tab in the panel. Also returns what opens it
	AddApp: (self: any, options: AppOptions) -> (Tab, () -> ()),
	AddLogsTab: (self: any) -> (), -- what Log wrote, with a filter
	AddOverlay: (self: any, options: Overlays.Options) -> (), -- a small window over the game
	AddPerformanceOverlay: (self: any, options: Overlays.First?) -> (), -- FPS, frame times, memory
	-- level: "Info" (default) | "Success" | "Warn" | "Error"
	Toast: (self: any, message: string, level: string?, seconds: number?) -> (), -- 0 seconds: stays until clicked
	Log: (self: any, message: string, level: string?) -> (),
	ClearLog: (self: any) -> (),
	Confirm: (self: any, question: string) -> boolean, -- yields until it is answered
	SetStatus: (self: any, text: string?) -> (), -- a grey line under the title
	Get: (self: any, flag: string) -> any, -- a control's value, by its Flag
	Set: (self: any, flag: string, value: any) -> (),
	-- Profiles hold the values of the script's own controls, not the panel's theme, size and layout
	GetProfile: (self: any) -> string,
	GetProfiles: (self: any) -> { string },
	SetProfile: (self: any, name: string) -> (),
	CreateProfile: (self: any, name: string) -> (), -- a copy of the current one, and switches to it
	RenameProfile: (self: any, name: string) -> (), -- the current one
	DeleteProfile: (self: any, name: string) -> (),
	Refresh: (self: any) -> (), -- runs label, box, overlay and Disabled functions again now
	Columns: (self: any) -> boolean, -- whether every section shows side by side right now
	ImportSettings: (self: any, data: any) -> number, -- an export, or { flag = value }. Returns how many fit.
	ResetPosition: (self: any) -> (), -- everything back in its place and size, not fullscreen
	Open: (self: any) -> (),
	Close: (self: any) -> (),
	Toggle: (self: any) -> (),
	IsOpen: (self: any) -> boolean,
	Destroy: (self: any) -> (),
}
export type WindowOptions = {
	Title: string,
	Store: Config.Store?, -- without one nothing is saved
	Open: boolean?, -- open on the first run; after that the saved state decides
	Parent: Instance?, -- default gethui(), else CoreGui. In a normal LocalScript pass PlayerGui.

	Search: boolean?, -- a box that filters controls by name
	Gamepad: boolean?, -- default true
	TabKeys: boolean?, -- false: Q and E don't switch tabs
	Hints: boolean?, -- false: no bar with the keys at the bottom
	Handle: boolean?, -- default false. True: a button on the screen that opens it, until the user turns that off
	Columns: boolean?, -- true or false: always or never show every section side by side
	Status: string?,
	Version: string?, -- of your script, shown above the log
	-- A link to your script, or code that runs it. Adds a switch to the Settings tab that runs it again after a teleport.
	AutoLoad: string?,
	OnChange: ((key: string, value: any) -> ())?, -- any control changed. key: its Flag, or its Name without one
	OnToggle: ((open: boolean) -> ())?,
	-- The window goes away, or the script was run again: stop loops, disconnect, undo changes to the game.
	-- On a second run it is done before the new window exists. Gui.Destroying can come after that.
	OnDestroy: (() -> ())?,

	-- First-run values of what the Layout and Settings tabs change
	ToggleKey: (string | Enum.KeyCode)?, -- default RightControl; "Ctrl+Shift+M" works too
	Theme: string?, -- "Midnight" (default) | "Dark" | "Light"
	Accent: Color3?,
	-- One of Shades.Styles, default "Solid". Those with two colors go from its From to its To; the accent's from Accent.
	AccentStyle: string?,
	AccentTo: Color3?,
	TextStyle: string?,
	TextLetters: boolean?, -- color each letter
	TextFrom: Color3?,
	TextTo: Color3?,
	TextOutlineStyle: string?,
	TextOutlineFrom: Color3?, -- also the solid color, default black
	TextOutlineTo: Color3?,
	TextOutlineSize: number?, -- pixels, 0 to 4, default 0
	TextOutlineOpacity: number?, -- percent, default 100
	OutlineStyle: string?,
	OutlineFrom: Color3?,
	OutlineTo: Color3?,
	OutlineOpacity: number?, -- percent, default 100
	BackgroundStyle: string?,
	BackgroundFrom: Color3?,
	BackgroundTo: Color3?,
	CardStyle: string?,
	CardFrom: Color3?,
	CardTo: Color3?,
	GradientAngle: number?, -- degrees, default 0: left to right
	RainbowSpeed: number?, -- percent, default 100, also of moving gradients
	RainbowColors: string?, -- one of Shades.Rainbows, default "Rainbow"
	BackgroundImage: (string | number)?, -- a Roblox image ID or link, or a file in DrawerUI/images
	BackgroundImageOpacity: number?, -- percent, default 100
	BackgroundImageFit: string?, -- "Fill" (default) | "Fit" | "Stretch" | "Tile"
	CardOpacity: number?, -- percent, of what lies over a background image, default 60
	ShowOverlays: boolean?, -- default true
	OverlaysKey: (string | Enum.KeyCode)?, -- switches that, with the Overlays tab. Default "None"
	SnapOverlays: boolean?, -- default true
	FloatInVR: boolean?, -- default true: with a headset, all of it is on a board of its own, not on the one with Roblox's menus
	Dashboard: boolean?, -- default false: there, while the panel is open, the game goes dark and its own UI is hidden
	DashboardDark: number?, -- percent, default 85
	DashboardCurve: number?, -- percent, default 50: how much the windows there turn to the player. 0: like a flat wall
	VROverlays: string?, -- there, where the overlays are: one of VR.Ways, default "View"
	LookToShow: boolean?, -- default true: there, on a hand or arm, they only show while turned to face the view
	LookAngle: number?, -- up to how many degrees off, 10 to 80, default 35
	LookDelay: number?, -- and for how many seconds first, 0 to 5, default 2
	HandSize: number?, -- there, on a hand: in percent of the panel's board, 20 to 200
	ArmSize: number?,
	TabIcons: string?, -- "Emoji" (default) | "Outline" | "Filled" | "Tabler outline" | "Tabler filled", or a folder in DrawerUI/icons/tabs
	ButtonIcons: string?, -- "Auto" (default) | "Text" | a theme in Icons.luau, or a folder in DrawerUI/icons/buttons
	KeyIcons: string?, -- "Text" (default) | "Dark" | "Light", or a folder in DrawerUI/icons/keys
	Mode: string?, -- "Drawer" (default) | "Floating"
	Edge: string?, -- "Right" (default) | "Left" | "Top" | "Bottom"
	Tabs: string?, -- "Left" (default) | "Right" | "Top" | "Bottom"
	TabSize: string?, -- "Fill" (default) | "Fixed"
	TabWidth: number?, -- of a fixed tab on a top or bottom bar, default 48
	TabHeight: number?, -- of one on a side bar, default 38
	TabNames: boolean?,
	Pages: boolean?, -- default true; false: every section in one list
	Follow: boolean?, -- side-by-side panes are as wide as their tabs
	PaneWidth: number?, -- default 320
	PaneMin: number?, -- default 280
	Width: number?, -- default 340
	Height: number?, -- default 480
	Opacity: number?, -- percent, of a faded floating window, default 35
	Scale: number?, -- percent, 50 to 200
	Radius: number?, -- 0 to 12, default 2
	ReduceMotion: boolean?,
	PadToggle: (string | Enum.KeyCode)?, -- gamepad buttons that open and close it, default "DPadDown+ButtonR3"
	PadFocus: string?, -- "Fill" (default) | "Outline"
	PadTabs: boolean?,
	PadTabButtons: string?, -- "Bumpers" (default) | "Triggers": what switches tabs on a gamepad. Not in VR
	-- "None" | "Left" | "Right" | "Both", or true and false for both and none
	BlockSticks: (string | boolean)?, -- default "Both": the game doesn't get them while the panel is open
	IgnoreSticks: (string | boolean)?, -- default "None": they do nothing in the panel
	Keyboard: boolean?, -- default true: one on the screen for text boxes, also the game's, with a gamepad or in VR
	ChatKey: (string | Enum.KeyCode)?, -- opens it to write in the chat, with the Settings tab. Default "None"
	GripMoves: boolean?, -- default true: in VR, holding a grip moves the panel. False: the grips switch tabs
	-- false: off. Or other sounds, by effect (see Sounds.Effects): { Click = "Pop", Open = 123456789, Tab = "None" }
	Sounds: (boolean | { [string]: string | number })?,
	SoundVolume: number?, -- percent, default 50
}

-- Where the drawer sits on each edge, and which AnchorPoint puts it just off screen or fully in, at any size.
-- inner: the side of the drawer (0 or 1) that faces the screen. grow: which way dragging that side makes it bigger.
type Edge = { at: UDim2, closed: Vector2, open: Vector2, inner: number, grow: Vector2 }
local APP_MOST = Vector2.new(1000, 768) -- the size of an app in VR, on a board of 1024 x 768
local EDGES: { [string]: Edge } = {
	Right = {
		at = UDim2.fromScale(1, 0),
		closed = Vector2.new(0, 0),
		open = Vector2.new(1, 0),
		inner = 0,
		grow = Vector2.new(-1, 0),
	},
	Left = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(1, 0),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(1, 0),
	},
	Top = {
		at = UDim2.fromScale(0, 0),
		closed = Vector2.new(0, 1),
		open = Vector2.new(0, 0),
		inner = 1,
		grow = Vector2.new(0, 1),
	},
	Bottom = {
		at = UDim2.fromScale(0, 1),
		closed = Vector2.new(0, 0),
		open = Vector2.new(0, 1),
		inner = 0,
		grow = Vector2.new(0, -1),
	},
}

-- What ends each hover, and what the mouse is on. Roblox may not tell that it left something that was hidden.
local hovers: { [() -> ()]: GuiObject } = {}
local function onHover(object: GuiObject, paint: (hot: boolean) -> ())
	local function off()
		hovers[off] = nil
		paint(false)
	end
	local function on()
		hovers[off] = object
		paint(true)
	end
	object.MouseEnter:Connect(on)
	object.SelectionGained:Connect(on)
	object.MouseLeave:Connect(off)
	object.SelectionLost:Connect(off)
end

local function isCtrl(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl
end

-- A Disabled function that errors counts as true: what it looks at isn't there. Also returns the error.
local function isOff(gate: Gate?): (boolean, string?)
	if type(gate) ~= "function" then
		return gate == true, nil
	end
	local ok, off = pcall(gate)
	if ok then
		return off == true, nil
	end
	return true, tostring(off)
end

type Drag = { input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())? }

local DrawerUI = { FileStore = Config.FileStore, AttributeStore = Config.AttributeStore, Storage = Config.Storage, Version = Config.Version }

function DrawerUI.CreateWindow(_: any, options: WindowOptions): Window
	local title = options.Title
	local store = options.Store
	local layout: BuiltinTabs.Layout = {
		Mode = "Drawer",
		Edge = "Right",
		Tabs = "Left",
		TabNames = false,
		Pages = true,
		Width = Theme.Size.Width,
		Height = Theme.Size.Height,
		TabSize = "Fill",
		TabWidth = 48,
		TabHeight = 38,
		Follow = false,
		PaneWidth = 320,
		PaneMin = 280,
		Opacity = 35,
	}
	local toggleKey = Config.CleanKey(options.ToggleKey or Enum.KeyCode.RightControl)
	assert(toggleKey, "DrawerUI: ToggleKey is a KeyCode, or text like \"Ctrl+Shift+M\"")
	local padToggle = Config.CleanPadKey(options.PadToggle or "DPadDown+ButtonR3")
	assert(padToggle, "DrawerUI: PadToggle is text like \"DPadDown+ButtonR3\", or one button the panel doesn't use")
	local gamepad = options.Gamepad ~= false
	local look: BuiltinTabs.Look = {
		Theme = "Midnight",
		AccentStyle = "Solid",
		AccentTo = Color3.fromHex("#b44dff"),
		TextStyle = "Solid",
		TextLetters = false,
		TextFrom = Color3.fromHex("#7cc7ff"),
		TextTo = Color3.fromHex("#e0a3ff"),
		TextOutlineStyle = "Solid",
		TextOutlineFrom = Color3.new(),
		TextOutlineTo = Color3.fromHex("#b44dff"),
		TextOutlineSize = 0,
		TextOutlineOpacity = 100,
		OutlineStyle = "Solid",
		OutlineFrom = Color3.fromHex("#1a9fff"),
		OutlineTo = Color3.fromHex("#b44dff"),
		OutlineOpacity = 100,
		BackgroundStyle = "Solid",
		BackgroundFrom = Color3.fromHex("#06182b"),
		BackgroundTo = Color3.fromHex("#1d0a2e"),
		CardStyle = "Solid",
		CardFrom = Color3.fromHex("#0c2036"),
		CardTo = Color3.fromHex("#25113a"),
		GradientAngle = 0,
		RainbowSpeed = 100,
		RainbowColors = "Rainbow",
		BackgroundImage = "",
		BackgroundImageOpacity = 100,
		BackgroundImageFit = "Fill",
		CardOpacity = 60,
		ShowOverlays = true,
		OverlaysKey = "None",
		SnapOverlays = true,
		FloatInVR = true,
		ScriptWindows = VR.On(), -- see useOwn
		Dashboard = false,
		DashboardDark = 85,
		DashboardCurve = 50,
		VROverlays = "View",
		LookToShow = true,
		LookAngle = 35,
		LookDelay = 2,
		HandSize = 65,
		ArmSize = 50,
		TabIcons = "Emoji",
		ButtonIcons = "Auto",
		KeyIcons = "Text",
		Accent = Theme.Accent,
		Scale = 100,
		Radius = Theme.Radius,
		ReduceMotion = false,
		ToggleKey = toggleKey,
		PadToggle = padToggle,
		PadFocus = "Fill",
		PadTabs = false,
		PadTabButtons = "Bumpers",
		BlockSticks = "Both",
		IgnoreSticks = "None",
		Handle = false,
		Keyboard = true,
		ChatKey = "None",
		GripMoves = true,
		RunAgain = false,
	}
	for _, part in { layout, look } :: { any } do
		for key in part do
			if key ~= "ToggleKey" and key ~= "PadToggle" and (options :: any)[key] ~= nil then
				part[key] = (options :: any)[key]
			end
		end
	end
	for _, key in { "BlockSticks", "IgnoreSticks" } do
		(look :: any)[key] = assert(Config.CleanSticks((look :: any)[key]), `DrawerUI: {key} is None, Left, Right or Both`)
	end
	look.BackgroundImage = assert(Images.Clean(look.BackgroundImage), "DrawerUI: BackgroundImage is a Roblox image ID or link, or the name of a .png or .jpg file")
	assert(table.find(Images.Fits, look.BackgroundImageFit), `DrawerUI: BackgroundImageFit is one of {table.concat(Images.Fits, ", ")}`)
	for key, limit in { DashboardDark = VR.Dark, DashboardCurve = VR.Curve, HandSize = VR.WornSize, ArmSize = VR.WornSize, LookAngle = VR.LookAngle, LookDelay = VR.LookDelay } :: { [string]: any } do
		local clean = Config.CleanNumber((look :: any)[key], limit.Min, limit.Max, limit.Increment)
		;(look :: any)[key] = assert(clean, `DrawerUI: {key} is a number, from {limit.Min} to {limit.Max}`)
	end
	local soundSettings = Sounds.Defaults()
	soundSettings.Sounds = options.Sounds ~= false
	soundSettings.SoundVolume = options.SoundVolume or soundSettings.SoundVolume
	local defaultLayout, defaultLook, defaultSounds = table.clone(layout), table.clone(look), table.clone(soundSettings)
	assert(EDGES[layout.Edge] and EDGES[layout.Tabs], "DrawerUI: Edge and Tabs are Right, Left, Top or Bottom")
	assert(layout.Mode == "Drawer" or layout.Mode == "Floating", "DrawerUI: Mode is Drawer or Floating")
	assert(Config.Palettes[look.Theme], "DrawerUI: Theme is Midnight, Dark or Light")
	for key, value in look :: any do
		assert(not string.find(key, "Style$") or table.find(Shades.Styles, value), `DrawerUI: {key} is one of {table.concat(Shades.Styles, ", ")}`)
	end
	assert(table.find(Shades.Rainbows, look.RainbowColors), `DrawerUI: RainbowColors is one of {table.concat(Shades.Rainbows, ", ")}`)
	assert(layout.TabSize == "Fill" or layout.TabSize == "Fixed", "DrawerUI: TabSize is Fill or Fixed")
	local ways: { string } = {}
	for _, way in VR.Ways do
		table.insert(ways, way[1])
	end
	assert(table.find(ways, look.VROverlays), `DrawerUI: VROverlays is one of {table.concat(ways, ", ")}`)
	assert(look.PadFocus == "Fill" or look.PadFocus == "Outline", "DrawerUI: PadFocus is Fill or Outline")
	assert(look.PadTabButtons == "Bumpers" or look.PadTabButtons == "Triggers", "DrawerUI: PadTabButtons is Bumpers or Triggers")

	-- Running the script again loads a fresh copy of this library, so open windows are recorded where every copy can see them
	local shared_ = if getgenv then getgenv() else _G :: any
	shared_.DrawerUIWindows = shared_.DrawerUIWindows or {}
	local windows: { [string]: Window } = shared_.DrawerUIWindows
	if windows[title] then
		windows[title]:Destroy()
	end

	-- --- what goes wrong ---
	local logs: Logs.Logs? = nil
	local early: { string } = {} -- before there is a log
	local function report(problem: string)
		warn(`DrawerUI: {problem}`)
		if logs then
			logs.Write(problem, "Error")
		else
			table.insert(early, problem)
		end
	end
	Config.Report = report
	-- For a function that runs all the time: only its first error
	local function failure(what: string): (problem: any) -> ()
		local told = false
		return function(problem)
			if not told then
				told = true
				report(`{what} failed: {problem}`)
			end
		end
	end
	-- Runs a function of the script, which may wait
	local function call(what: string, run: (...any) -> (), ...: any)
		task.spawn(function(...)
			local ok, err = pcall(run, ...)
			if not ok then
				report(`{what} failed: {err}`)
			end
		end, ...)
	end

	-- --- saving ---
	-- Flags of the Layout and Settings tabs. The rest are the script's own, and belong to a profile.
	local function isPanels(flag: string): boolean
		local key = string.match(flag, "^ui([^%.]+)") -- without the ".pad" of a shortcut
		return key ~= nil and ((layout :: any)[key] ~= nil or (look :: any)[key] ~= nil or soundSettings[key] ~= nil)
	end
	local function readSaved(raw: any): Config.Saved
		local read = Config.CleanSaved(raw)
		for flag, value in table.clone(read.values) do
			if not isPanels(flag) then -- before 1.7 the current profile's values were here too
				read.values[flag] = nil
				read.profiles[read.profile][flag] = value
			end
		end
		for flag in table.clone(read.vr.values) do
			if not isPanels(flag) then
				read.vr.values[flag] = nil
			end
		end
		for _, values in { read.values, read.vr.values } do
			for _, flag in { "uiBlockSticks", "uiIgnoreSticks" } do
				values[flag] = Config.CleanSticks(values[flag])
			end
		end
		return read
	end
	local saved = readSaved(nil)
	if store then
		local ok, result = pcall(function()
			return readSaved((store :: Config.Store).Load())
		end)
		if ok then
			saved = result
		else
			report(`couldn't load settings, changes won't be saved this time: {result}`)
			store = nil
		end
	end
	-- The panel's own settings that are in use: VR has others than a screen, see useOwn
	local mine: Config.Own = if VR.On() then saved.vr else saved
	-- Where a flag's value is saved
	local function valuesFor(flag: string): { [string]: any }
		if flag == "uiVROverlays" then
			return saved.vr.values
		end
		return if isPanels(flag) then mine.values else saved.profiles[saved.profile]
	end
	-- Dragging resizes the drawer even in a script without a Layout tab, so its size is read here
	local function readSizes()
		for key, limit in Config.Limits :: { [string]: NumberRange } do
			(layout :: any)[key] = Config.CleanNumber(mine.values[`ui{key}`], limit.Min, limit.Max, 1) or (defaultLayout :: any)[key]
		end
	end
	readSizes()
	-- The first sound can play before the tabs are there
	for key, value in soundSettings do
		local kept = mine.values[`ui{key}`]
		if type(kept) == type(value) then
			soundSettings[key] = kept
		end
	end
	do -- each game has its own
		local values = saved.vr.values
		values.uiVROverlays = saved.vrOverlays[tostring(game.GameId)] or values.uiVROverlays
		if table.find(ways, values.uiVROverlays) then
			look.VROverlays = values.uiVROverlays -- before its control does, which would count as picking it here
		end
	end
	local destroyed = false
	local saving: thread? = nil
	local profiles: Profiles.Profiles
	local base = Config.Copy(saved) -- as of the last load or save, to tell what changed here since
	-- One at a time: a store may take a while, and an older save must not end up over a newer one
	local isSaving, saveAgain = false, false
	local function saveNow()
		saving = nil
		local target = store
		if not target then
			return
		elseif isSaving then
			saveAgain = true
			return
		end
		isSaving = true
		local names = table.concat(profiles.List(), "\n")
		local ok, err = pcall(function()
			-- A second Roblox window may have saved to the same place: keep its changes, and add only what changed here
			local read, raw = pcall(target.Load)
			local merged = Config.Copy(saved)
			if read and raw ~= nil then -- what can't be read any more is replaced by the good copy here
				merged = Config.Merge(readSaved(raw), base, saved)
				local current = saved.profiles[saved.profile]
				saved.profiles = Config.Copy(merged.profiles) -- its new profiles show here too
				saved.profiles[saved.profile] = current
			end
			local now = Config.Copy(saved)
			target.Save(merged)
			base = now
		end)
		isSaving = false
		if not ok then
			report(`couldn't save settings: {err}`)
		elseif profiles.Changed and not destroyed and table.concat(profiles.List(), "\n") ~= names then
			profiles.Changed()
		end
		if saveAgain then
			saveAgain = false
			saveNow()
		end
	end
	local function queueSave()
		if not saving and not destroyed then
			saving = task.delay(Theme.SaveDelay, saveNow)
		end
	end
	local function saveWaiting() -- for when there is no later
		if saving then
			task.cancel(saving)
			saveNow()
		end
	end

	-- --- window ---
	local shell = Builder.Shell(title, options.Hints ~= false and (UserInputService.KeyboardEnabled or gamepad), options.Search == true)
	local screenGui, gui, dim, handle, drawer, scroll = shell.Gui, shell.Root, shell.Dim, shell.Handle, shell.Drawer, shell.Scroll

	local sounds = Sounds.New(screenGui, soundSettings, if type(options.Sounds) == "table" then options.Sounds else {})
	for _, effect in Sounds.Effects do
		local key = `Volume{effect.key}`
		if mine.values[`ui{key}`] == nil then
			soundSettings[key] = sounds.PackVolume(effect.key)
		end
	end

	type Slot = Favorites.Slot
	type Section = Favorites.Section
	type Mount = (row: GuiObject, o: Common, text: string?) -> Slot
	type TabRecord = {
		name: string,
		select: () -> (),
		paint: () -> (),
		layout: (size: Vector2, showName: boolean) -> (),
		card: Frame,
		pane: ScrollingFrame,
	}
	local isOpen, hovered = false, false
	local tabs: { TabRecord } = {}
	local sections: { Section } = {} -- the controls above the tabs, then each tab
	local status = options.Status or ""
	local messages: Messages.Messages
	local currentTab: string? = nil
	local records: { [string]: Profiles.Record } = {} -- by flag, for export, import and reset
	local refreshers: { () -> () } = {} -- labels and Disabled functions, run after every change
	local hasImage = false -- behind the controls, so these let it through
	local padPainters: { () -> () } = {} -- what shows something else while a gamepad is used
	local painters: { () -> () } = {} -- colors that depend on state, run when the theme changes
	local drag: Drag? = nil
	local slide: Tween? = nil -- of the panel, in or out
	local covered: { [Instance]: GuiObject } = {} -- a control's slot -> the cover that greys it out
	local query = ""
	local pad: Gamepad.Gamepad
	local overlays: Overlays.Overlays
	local arrange: Arrange.Arrange
	local color: { [string]: Color3 } = table.clone(Config.Palettes[look.Theme]) -- and Accent, see applyLook
	color.Accent = look.Accent

	local following = false -- the tab bar and the panes scroll as one
	local dashboard: Dashboard.Dashboard? = nil
	local scripts: Scripts.Scripts? = nil -- once there is an executor
	-- That of AddApp. shape: its width for a height of 1. open: in a window of its own, where none fit beside the panel
	-- shortcut: one per window. For a second one, make this a list and let the one in front have the gamepad.
	local app: { name: string, ui: App, window: Builder.Window, shape: number, open: boolean, started: boolean }? = nil
	local gone = 0 -- how many tabs are in a window at the side
	-- Where the card of a tab goes that has a window at the side in VR
	local function beside(tab: string): ScrollingFrame?
		return if dashboard then dashboard.ListOf(tab) else nil
	end
	local function sides(): { Dashboard.Side }
		return if dashboard then dashboard.Sides else {}
	end
	-- What is on a board: the panel, or such a window. nil: the bar
	local function windowAt(way: string?): GuiObject?
		for _, side in sides() do
			if side.way == way then
				return side.ui.Frame
			end
		end
		return if way then (if scripts then scripts.FrameOf(way) else nil) else drawer
	end
	local function appWindow(): GuiObject?
		return if app and app.window.Frame.Visible then app.window.Frame else nil
	end
	local function appBeside(): boolean -- in VR, the panel has a place for it
		return app ~= nil and beside(app.name) ~= nil
	end
	local function appHint(key: string): AppHint?
		return if app and appWindow() and app.ui.Hint then app.ui.Hint(key) else nil
	end
	-- What a control is on
	local function windowOf(object: Instance): GuiObject?
		local own = appWindow()
		if own and object:IsDescendantOf(own) then
			return own
		end
		local side = if dashboard then dashboard.SideOf(object) else nil
		return if side then side.ui.Frame elseif object:IsDescendantOf(drawer) then drawer else nil
	end

	local function sideBar(): boolean
		return layout.Tabs == "Left" or layout.Tabs == "Right"
	end
	-- The tab bar's size across
	local function barSize(): number
		local size = Theme.Size
		return if #tabs - gone < 2 then 0 elseif sideBar() and layout.TabNames then size.NamedTab + size.TabBar - size.Tab.X else size.TabBar
	end
	-- Whether the header has a switch for the panes: two fit, and nothing else says how it is
	local function paneSwitch(): boolean
		local across = layout.Mode == "Drawer" and (layout.Edge == "Top" or layout.Edge == "Bottom")
		if options.Columns ~= nil or #tabs - gone < 2 or (across and not mine.full) then
			return false
		end
		local space = Theme.Space
		local room = drawer.Size.X.Offset - space.Page * 2 - (if sideBar() then barSize() else 0)
		return room >= layout.PaneMin * 2 + space.Small
	end
	-- Every section side by side, each in its own pane
	local function columns(): boolean
		if options.Columns ~= nil then
			return options.Columns
		elseif mine.panes ~= nil and paneSwitch() then
			return mine.panes
		end
		return mine.full or (layout.Mode == "Drawer" and (layout.Edge == "Top" or layout.Edge == "Bottom"))
	end
	-- A floating window can stay open over the game, so keys are its own only while the mouse is on it
	local function floats(): boolean
		return layout.Mode == "Floating" and not mine.full
	end
	local function aimed(): boolean
		return not floats() or hovered
	end
	-- At least half of it is on screen
	local function inView(pane: ScrollingFrame): boolean
		local left, width = pane.AbsolutePosition.X, pane.AbsoluteSize.X
		local from, to = scroll.AbsolutePosition.X, scroll.AbsolutePosition.X + scroll.AbsoluteSize.X
		return math.min(left + width, to) - math.max(left, from) >= width / 2
	end

	local function refresh()
		for _, run in refreshers do
			run()
		end
		overlays.Update()
	end

	-- Changes several controls, then runs their callbacks: a script must not see one new value next to an old one
	local batch: { () -> () }? = nil
	local function together(change: () -> ())
		local queued: { () -> () } = {}
		batch = queued
		local ok, err = pcall(change)
		batch = nil
		for _, run in queued do
			run()
		end
		refresh()
		if not ok then
			error(err, 0)
		end
	end

	-- --- colors ---
	local function tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
		-- A zero-length tween still fires Completed
		local still = look.ReduceMotion or GuiService.ReducedMotionEnabled
		local playing = TweenService:Create(instance, if still then TweenInfo.new(0) else info, goal)
		playing:Play()
		return playing
	end

	local shades = Shades.New({
		light = function()
			return look.Theme == "Light"
		end,
		still = function()
			return look.ReduceMotion or GuiService.ReducedMotionEnabled
		end,
		angle = function()
			return look.GradientAngle
		end,
		speed = function()
			return look.RainbowSpeed
		end,
		rainbow = function()
			return look.RainbowColors
		end,
		shown = function()
			return isOpen
		end,
	})
	local specs: { [string]: Shades.Spec? } = {} -- by color name, for the ones that aren't solid
	local function readSpecs()
		local parts: { [string]: string } = {
			Accent = "Accent",
			Text = "Text",
			TextOutline = "TextOutline",
			Border = "Outline",
			Background = "Background",
			Card = "Card",
		}
		for role, part in parts do
			local from = if part == "Accent" then look.Accent else (look :: any)[`{part}From`]
			specs[role] = shades.Spec((look :: any)[`{part}Style`], role, from, (look :: any)[`{part}To`])
		end
	end
	readSpecs()
	-- Gives something one of the theme's colors by name, or the gradient or rainbow that is set for it
	local function put(object: any, property: string, role: string, info: TweenInfo?)
		local spec = if role == "Text" and property ~= "TextColor3" then nil else specs[role]
		local medium, before = shades.Set(object, property, spec, look.TextLetters)
		if object:IsA("UIStroke") then
			object.Transparency = if role == "Border" then 1 - look.OutlineOpacity / 100 else 0
		elseif role == "Border" then
			object.BackgroundTransparency = 1 - look.OutlineOpacity / 100
		end
		local value = if medium == "Gradient" then Color3.new(1, 1, 1) elseif medium == "Follow" then object[property] else color[role]
		if info then
			-- Not slowly from or to the white under a gradient. Still a tween, as it ends one that is going on.
			tween(object, if medium == "Gradient" or medium == "Follow" or before == "Gradient" then TweenInfo.new(0) else info, { [property] = value })
		else
			object[property] = value
		end
		if property == "TextColor3" then
			object:SetAttribute(property, role) -- for a copy of the text that slides by
		end
	end

	-- How see-through a card is, or a row on it
	local function surface(kind: string): number
		if not hasImage then
			return 0
		end
		return if kind == "Row" then 1 else 1 - look.CardOpacity / 100
	end
	-- Fills in the colors and corners the builder left as attributes
	local function skin(root: Instance)
		local function fill(instance: Instance)
			for name, value in instance:GetAttributes() do
				if name == "Rounding" then
					(instance :: UICorner).CornerRadius = UDim.new(0, look.Radius * (value :: any))
				elseif name == "Surface" then
					(instance :: GuiObject).BackgroundTransparency = surface(value :: any)
				elseif color[value :: any] then -- else it is an app's own attribute
					put(instance, name, value :: any)
				end
				if name == "TextColor3" and color[value :: any] and not (instance:IsA("TextButton") and instance.Text == "") then
					shades.Outline(instance, {
						size = look.TextOutlineSize,
						opacity = look.TextOutlineOpacity,
						color = look.TextOutlineFrom,
						spec = specs.TextOutline,
					})
				end
			end
		end
		local function go(instance: Instance)
			fill(instance)
			for _, child in instance:GetChildren() do
				if child.Name ~= Scripts.Stage then
					go(child)
				end
			end
		end
		go(root)
	end

	local longText = LongText.New({
		tween = tween,
		skin = skin,
		onHover = onHover,
		outline = function()
			return 1 - look.TextOutlineOpacity / 100
		end,
	})
	longText.Watch(shell.Title, shell.Header)
	longText.Watch(shell.Status, shell.Header)

	local function hoverRow(row: GuiObject)
		onHover(row, function(hot)
			if hot then
				sounds.Play("Hover")
			end
			row.BackgroundTransparency = if hot then 0 else surface("Row")
			put(row, "BackgroundColor3", if hot then "Hover" else "Card", Theme.Tween.Hover)
		end)
	end

	-- Hover colors for a bordered box. Returns a function that lights it in the accent color.
	local function hoverBox(box: TextButton | TextBox): (lit: boolean) -> ()
		local object = box :: any
		local stroke = object:FindFirstChildOfClass("UIStroke") :: UIStroke
		local hot, lit = false, false
		local function paint()
			put(object, "BackgroundColor3", if lit then "Accent" elseif hot then "Hover" else "Input", Theme.Tween.Hover)
			put(object, "TextColor3", if lit then "OnAccent" else "Text", Theme.Tween.Hover)
			put(stroke, "Color", if lit or hot then "Accent" else "Border", Theme.Tween.Hover)
		end
		table.insert(painters, paint)
		object.Destroying:Connect(function()
			table.remove(painters, table.find(painters, paint))
		end)
		if box:IsA("TextButton") and box.TextTruncate == Enum.TextTruncate.AtEnd then
			longText.Watch(box, box)
		end
		onHover(object, function(value)
			hot = value
			paint()
			if hot then
				sounds.Play("Hover")
			end
		end)
		return function(value: boolean)
			if lit ~= value then
				lit = value
				paint()
			end
		end
	end

	local function paintFade()
		local typing = UserInputService:GetFocusedTextBox()
		local inUse = hovered or mine.full or pad.Active() or drag ~= nil or (typing ~= nil and windowOf(typing) ~= nil)
		tween(shell.Fader, Theme.Tween.Fade, { GroupTransparency = if inUse then 0 else 1 - layout.Opacity / 100 })
	end

	-- Scrolls just far enough to show all of an object
	local function reveal(frame: ScrollingFrame, object: GuiObject, axis: Vector2, instant: boolean?)
		local low = (object.AbsolutePosition - frame.AbsolutePosition):Dot(axis)
		local past = low + (object.AbsoluteSize - frame.AbsoluteSize):Dot(axis)
		local by = if low < 0 then low else math.max(past, 0)
		if by ~= 0 and instant then
			frame.CanvasPosition += axis * by
		elseif by ~= 0 then
			tween(frame, Theme.Tween.Slide, { CanvasPosition = frame.CanvasPosition + axis * by })
		end
	end

	-- --- dragging: sliders, the floating window, the open button ---
	local function setScrolling(enabled: boolean)
		scroll.ScrollingEnabled = enabled
		for _, section in sections do
			section.pane.ScrollingEnabled = enabled
		end
		for _, side in sides() do
			side.ui.List.ScrollingEnabled = enabled
		end
	end
	local tipFor: GuiObject? = nil
	local function hideTip()
		tipFor = nil
		shell.Tip.Visible = false
	end
	local endDrag: () -> ()
	local function startDrag(input: InputObject, move: (position: Vector3) -> (), finish: (() -> ())?)
		endDrag() -- the trigger, while the grip holds the panel in VR
		drag = { input = input, move = move, finish = finish }
		hideTip() -- it would stay where it is
		setScrolling(false) -- a finger on a slider must not scroll the page too
	end
	function endDrag()
		local ended = drag
		if ended then
			drag = nil
			setScrolling(true)
			if ended.finish then
				ended.finish()
			end
			paintFade()
		end
	end
	local function isDragInput(input: InputObject, mouseType: Enum.UserInputType): boolean
		if not drag then
			return false
		end
		-- a finger keeps its InputObject; a mouse drag moves and ends as other objects
		return input == drag.input
			or (drag.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == mouseType)
	end

	local board: VR.Board
	local function at(input: InputObject): Vector3
		return board.At(input)
	end

	-- Where the window and the handle were dragged to. VR has its own.
	local function spots(): { window: Config.Point?, handle: Config.Point?, app: Config.AppSpot? }
		return if VR.On() then saved.vrSpots else saved :: any
	end
	-- The part of the screen the panel can take up. In VR, the bar that moves it is below it.
	local function room(): Vector2
		return gui.AbsoluteSize - Vector2.new(0, if board.Floats() then Theme.Size.Mover else 0)
	end
	-- A window in VR can go past that on all sides, as its board gets larger
	local function wide(): boolean
		return board.Floats() and layout.Mode == "Floating"
	end
	local function reach(): (Vector2, Vector2)
		local more = if wide() then gui.AbsoluteSize * (VR.Wide - 1) / 2 else Vector2.zero
		return -more, room() + more
	end
	local function placeMover()
		local size, at, screen = drawer.Size, drawer.Position, gui.AbsoluteSize
		local wide, high = size.X.Offset * look.Scale / 100, size.Y.Offset * look.Scale / 100
		local anchor = if layout.Mode == "Floating" then Vector2.zero else EDGES[layout.Edge].open
		shell.Mover.Position = UDim2.fromOffset(
			at.X.Scale * screen.X + at.X.Offset + (0.5 - anchor.X) * wide,
			at.Y.Scale * screen.Y + at.Y.Offset + (1 - anchor.Y) * high
		)
	end
	-- Puts the top left corner at a point, kept on screen. near: also a window in VR, if it fits
	local function place(object: GuiObject, point: Config.Point, near: boolean?)
		local low, high = Vector2.zero, if object == drawer then room() else gui.AbsoluteSize
		if object == drawer and not near then
			low, high = reach()
		end
		-- AbsoluteSize may not have caught up with a Size that was just set
		local set = object.Size.X.Offset -- 0: as wide as what is in it
		local width = if object == drawer then set * shell.Scale.Scale elseif set > 0 then set else object.AbsoluteSize.X
		if object.Parent == shell.Overlays then
			object.Parent = gui -- dragged out of the row it lined up in
		end
		local height = if object == drawer then object.Size.Y.Offset * shell.Scale.Scale else object.AbsoluteSize.Y
		-- Over the lower edge of a screen, its top is enough to drag it back. The board in VR is smaller: all of it has to show.
		local inSight = if VR.On() then height else math.min(Theme.Size.Handle, height)
		object.AnchorPoint = Vector2.zero
		object.Position = UDim2.fromOffset(
			math.clamp(point.x, low.X, math.max(low.X, high.X - width)),
			math.clamp(point.y, low.Y, math.max(low.Y, high.Y - inSight))
		)
		if object == drawer then
			placeMover()
		end
	end

	-- A tooltip after resting on an object: below it, or above it near the bottom of the screen
	local function tip(object: GuiObject, text: string, when: (() -> boolean)?)
		onHover(object, function(hot)
			if not hot then
				if tipFor == object then
					hideTip()
				end
				return
			end
			tipFor = object
			task.delay(Theme.TipDelay, function()
				if tipFor ~= object or (when and not when()) then
					return
				end
				local window = windowOf(object)
				local root = if object.Name == "Mover" then object.Parent :: GuiObject elseif window and window ~= drawer then window.Parent :: GuiObject else gui -- on the board it is on
				shell.Tip.Parent = root
				local screen, at, size = root.AbsoluteSize, object.AbsolutePosition - root.AbsolutePosition, object.AbsoluteSize
				local right, above = at.X > screen.X / 2, at.Y + size.Y > screen.Y * 0.8
				shell.Tip.Text = text
				shell.Tip.AnchorPoint = Vector2.new(if right then 1 else 0, if above then 1 else 0)
				shell.Tip.Position = UDim2.fromOffset(
					if right then at.X + size.X else at.X,
					if above then at.Y - Theme.Space.Tiny else at.Y + size.Y + Theme.Space.Tiny
				)
				shell.Tip.Visible = true
			end)
		end)
	end

	-- While an overlay is dragged, the open panel gets out of the way: a drawer over its edge, a window over the nearest
	-- side. Only the AnchorPoint moves, so its place isn't lost.
	local aside = false
	local function restingAnchor(): Vector2
		if layout.Mode ~= "Floating" then
			local edge = EDGES[layout.Edge]
			if isOpen and not aside then
				return edge.open
			end
			local below = edge.at.Y.Scale * (gui.AbsoluteSize.Y - room().Y) -- the room for the mover, to go past it too
			return edge.closed - Vector2.new(0, below / math.max(1, drawer.Size.Y.Offset * look.Scale / 100))
		elseif not aside then
			return Vector2.zero
		end
		local left, width = drawer.Position.X.Offset, drawer.Size.X.Offset * shell.Scale.Scale
		local right = gui.AbsoluteSize.X - left
		return Vector2.new(if left + width / 2 < gui.AbsoluteSize.X / 2 then (left + width) / width else -right / width, 0)
	end
	local function appSize(shape: number): Vector2 -- in VR
		local width = math.min(APP_MOST.X, (APP_MOST.Y - Theme.Size.Header) * shape)
		return Vector2.new(width, width / shape + Theme.Size.Header)
	end
	local function fitApp(width: number)
		local one = app
		if one and one.ui.Fit then
			one.ui.Fit(width)
		elseif one then
			one.ui.Content.Size = UDim2.fromOffset(width, width / one.shape)
		end
	end
	local function startApp()
		local one = app
		if one and not one.started then
			one.started = true
			if one.ui.Start then
				one.ui.Start()
			end
		end
	end
	-- In a window beside the panel, else in its own
	local function placeApp()
		local one = app
		if not one then
			return
		end
		local frame, header, spot = one.window.Frame, Theme.Size.Header, spots().app
		local own, shape = not appBeside(), one.shape
		local side = if dashboard then dashboard.WindowOf(one.name) else nil
		one.ui.Content.Parent = if own or not side then frame else side.ui.Frame
		one.ui.Content.Position = UDim2.fromOffset(0, header)
		frame.Visible = own and one.open and isOpen and not aside
		if own then
			local screen = gui.AbsoluteSize
			local most = math.min(screen.X, (screen.Y - header) * shape)
			local width = math.clamp(if spot then spot.width else most * 0.85, math.min(480, most), most)
			fitApp(width)
			frame.Size = UDim2.fromOffset(width, width / shape + header)
			if frame.Parent ~= gui then
				frame.Parent = gui
			end
			place(frame, spot or { x = (screen.X - width) / 2, y = (screen.Y - header - width / shape) / 2 })
		else
			fitApp(appSize(shape).X)
		end
		pad.SetWindow(if frame.Visible then frame else nil)
	end
	local function openApp()
		startApp()
		if app then
			app.open = true
		end
		placeApp()
	end
	-- One page back, or closed. false: it isn't in use
	local function appBack(): boolean
		local one = app
		if not one or not appWindow() then
			return false
		elseif not (one.ui.Back and one.ui.Back()) then
			one.open = false
			placeApp()
		end
		return true
	end
	local function showMover()
		placeApp()
		shell.Mover.Visible = isOpen and not aside and board.Floats()
		if dashboard then
			dashboard.Show(shell.Mover.Visible and look.Dashboard, layout.Mode == "Floating" and mine.minimized)
		end
	end
	local function setAside(on: boolean)
		on = on or arrange.Active() -- a drag that ends doesn't end that
		if aside == on then
			return
		end
		aside = on
		showMover()
		slide = tween(drawer, Theme.Tween.Slide, { AnchorPoint = restingAnchor() })
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if on then 1 else Theme.DimTransparency })
	end

	local draggedAt = 0 -- the click that ends a drag must not open anything
	local function draggable(
		grip: GuiObject,
		object: GuiObject,
		canDrag: (at: Vector3) -> boolean,
		keep: (point: Config.Point) -> (),
		adjust: ((point: Config.Point) -> Config.Point)?,
		moving: ((on: boolean) -> ())?
	)
		grip.InputBegan:Connect(function(input)
			if not isPress(input) or not canDrag(at(input)) then
				return
			end
			local from, start = at(input), object.AbsolutePosition - gui.AbsolutePosition
			local moved: Config.Point? = nil
			startDrag(input, function(position)
				local by = position - from
				if moved or by.Magnitude >= Theme.Size.DragStart then
					local point = { x = start.X + by.X, y = start.Y + by.Y }
					if adjust then
						point = adjust(point)
					end
					if moving then
						moving(true)
					end
					moved = point
					place(object, point)
				end
			end, function()
				if moving then
					moving(false)
				end
				if moved then
					place(object, moved) -- a new layout may have put it back while it was held
					draggedAt = os.clock()
					keep({ x = object.Position.X.Offset, y = object.Position.Y.Offset })
					queueSave()
				end
			end)
		end)
	end

	-- The innermost list at a point that has more to show in that direction
	local function listAt(parent: Instance, point: Vector3, axis: Vector2): ScrollingFrame?
		local found: ScrollingFrame? = nil
		local way = if axis.X ~= 0 then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
		for _, child in parent:GetChildren() do
			if not child:IsA("GuiObject") or not child.Visible then
				continue
			elseif not child:IsA("ScrollingFrame") then
				found = listAt(child, point, axis) or found
			elseif Builder.Covers(child, point) then
				-- The way it scrolls: across, its own bar counts as a few pixels more. Those of other scripts mostly say both ways
				local both = child.ScrollingDirection == Enum.ScrollingDirection.XY
				local more = (both or child.ScrollingDirection == way)
					and (child.AbsoluteCanvasSize - child.AbsoluteWindowSize):Dot(axis) > (if both then child.ScrollBarThickness else 0)
				found = listAt(child, point, axis) or (if more then child else found)
			end
		end
		return found
	end
	-- The right stick scrolls what the laser or the mouse is on, or the page
	local mouseAt = Vector3.zero
	local scrollBy = Vector2.zero
	local scrolling: RBXScriptConnection? = nil
	local function stopScroll()
		scrollBy = Vector2.zero
		if scrolling then
			scrolling:Disconnect()
			scrolling = nil
		end
	end
	local function scrollStick(push: Vector3)
		if push.Magnitude < Theme.PadDrift or not isOpen then
			stopScroll()
			return
		end
		scrollBy = if math.abs(push.X) > math.abs(push.Y) then Vector2.new(push.X, 0) else Vector2.new(0, -push.Y)
		scrolling = scrolling or RunService.RenderStepped:Connect(function(seconds)
			local axis = if scrollBy.X ~= 0 then Vector2.xAxis else Vector2.yAxis
			local middle = scroll.AbsolutePosition + scroll.AbsoluteSize / 2
			local focused = pad.Focused()
			local side = if board.Floats() then board.Pointed() else nil
			local own = if side then nil else appWindow()
			local root = own or windowAt(side) or drawer
			local point = if board.Floats() then board.Aim(side) else mouseAt
			if focused and not VR.On() then -- in its column. It may be scrolled out of sight itself
				local at_ = focused.AbsolutePosition + focused.AbsoluteSize / 2
				point = Vector3.new(at_.X, if own then at_.Y else middle.Y, 0)
			end
			local list = if point then listAt(root, point, axis) else nil
			if not list and root == drawer then
				list = listAt(drawer, Vector3.new(middle.X, middle.Y, 0), axis)
			end
			if not list and app and app.ui.Turn and axis.X ~= 0 and (own or (side and root == (app.ui.Content.Parent :: Instance))) then
				app.ui.Turn(scrollBy.X * seconds * 3)
			end
			if list and not drag then
				local most = list.AbsoluteCanvasSize - list.AbsoluteWindowSize
				local to = list.CanvasPosition + scrollBy * scrollBy.Magnitude * Theme.PadScroll * seconds
				list.CanvasPosition = Vector2.new(math.clamp(to.X, 0, math.max(0, most.X)), math.clamp(to.Y, 0, math.max(0, most.Y)))
			end
		end)
	end
	-- In VR there is no wheel, and Roblox only scrolls with a finger: hold the trigger, and the page follows the laser
	local pulledAt = 0
	local function startPull(input: InputObject)
		local from, side = at(input), board.Pointed()
		local own = if side then nil else appWindow()
		local root = if own and Builder.Covers(own, from) then own else windowAt(side)
		if not root or not Builder.Covers(root, from) then
			return -- the trigger is the game's
		end
		local list: ScrollingFrame? = nil
		local axis, start = Vector2.yAxis, Vector2.zero
		local veil = (root:FindFirstChild("Veil") or shell.Veil) :: Frame -- a script's window has its own
		drag = {
			input = input,
			move = function(position: Vector3)
				local by = Vector2.new(position.X - from.X, position.Y - from.Y)
				if not list and by.Magnitude >= Theme.Size.PullStart then
					axis = if math.abs(by.X) > math.abs(by.Y) then Vector2.xAxis else Vector2.yAxis
					list = listAt(root, from, axis)
					if list then
						from, by, start = position, Vector2.zero, list.CanvasPosition
						veil.Active = true -- what is let go on must not count as clicked
						setScrolling(false) -- its bar may be under the laser
						hideTip()
					end
				end
				if list then
					local to, most = start - by * axis, list.AbsoluteCanvasSize - list.AbsoluteWindowSize
					list.CanvasPosition = Vector2.new(math.clamp(to.X, 0, math.max(0, most.X)), math.clamp(to.Y, 0, math.max(0, most.Y)))
					pulledAt = os.clock()
				end
			end,
			finish = function()
				veil.Active = false
				if list then
					pulledAt = os.clock()
				end
			end,
		}
	end

	-- An app may have sounds of its own
	local function playAt(object: GuiObject?, effect: string)
		local one = app
		local inside = one and object and (object:IsDescendantOf(one.window.Frame) or object:IsDescendantOf(one.ui.Content))
		if not (one and inside and one.ui.Sound and one.ui.Sound(effect)) then
			sounds.Play(effect)
		end
	end
	-- Pressed with the mouse, a finger or a gamepad. after: see Gamepad.Add. outside: a gamepad reaches it there, too
	local function onPress(button: TextButton, run: () -> (), adjust: ((by: number) -> ())?, after: GuiObject?, outside: boolean?)
		local function press()
			playAt(button, "Click") -- run may play something else instead
			run()
		end
		button.Activated:Connect(function()
			if os.clock() - pulledAt > 0.25 then
				press()
			end
		end)
		if outside or button:IsDescendantOf(drawer) then
			pad.Add({ object = button, press = press, adjust = adjust }, after)
		end
	end

	-- The small buttons in the header and on overlays. isOn: lights the ones that switch something.
	local function windowButton(button: TextButton, isOn: () -> boolean, click: () -> ()): () -> ()
		local hot = false
		local function paint()
			local clear = (specs.Card ~= nil or hasImage) and not hot and button:IsDescendantOf(shell.Header) -- lets what is behind it through
			button.BackgroundTransparency = if clear then 1 else 0
			put(button, "BackgroundColor3", if hot then "Hover" else "Card", Theme.Tween.Hover)
			put(button, "TextColor3", if isOn() then "Accent" elseif hot then "Text" else "Muted", Theme.Tween.Hover)
		end
		table.insert(painters, paint)
		button.Destroying:Connect(function()
			table.remove(painters, table.find(painters, paint))
		end)
		onHover(button, function(value)
			hot = value
			paint()
		end)
		onPress(button, function()
			if os.clock() - draggedAt > 0.25 then
				click()
				paint()
			end
		end)
		return paint
	end

	local favorites = Favorites.New({
		saved = saved.favorites,
		sections = sections,
		together = function(tab)
			return query == "" and (currentTab == tab or columns() or not layout.Pages or beside(tab) ~= nil)
		end,
		focused = function()
			return pad.Focused()
		end,
		focus = function(within)
			pad.Focus(within)
		end,
		onHover = onHover,
		playSound = sounds.Play,
		destroyed = function()
			return destroyed
		end,
		arranged = function()
			for _, tab in tabs do
				tab.paint()
			end
		end,
		changed = function()
			queueSave()
			refresh() -- the tab's hint
		end,
	})

	-- Where one overlay is in VR in this game, or "": with the others
	local function placeOf(name: string): string
		local kept = saved.vrOverlays
		local way = kept[`{game.GameId}/{name}`] or kept[`/{name}`]
		return if table.find(ways, way) then way else ""
	end
	overlays = Overlays.New({
		gui = gui,
		container = shell.Overlays,
		guideX = shell.GuideX,
		guideY = shell.GuideY,
		saved = saved.overlays,
		look = saved.overlayLook,
		isOpen = function()
			return isOpen
		end,
		shows = function()
			return look.ShowOverlays
		end,
		way = function(name)
			local way = placeOf(name)
			return if way == "" then look.VROverlays else way
		end,
		layer = function(way)
			return board.Layer(way) or gui
		end,
		place = place,
		draggable = draggable,
		startDrag = startDrag,
		setAside = setAside,
		isPress = isPress,
		at = at,
		onHover = onHover,
		tip = tip,
		snaps = function()
			return look.SnapOverlays
		end,
		failure = failure,
		windowButton = windowButton,
		skin = skin,
		color = function(name)
			return (color :: any)[name]
		end,
		shades = shades,
		save = queueSave,
	})

	-- --- gamepad ---
	local applyLook: () -> ()
	local icons = Icons.New({
		look = look,
		changed = function()
			if not destroyed then
				applyLook()
			end
		end,
		skin = skin,
		toast = function(message, level)
			if not destroyed then
				messages.Toast(message, level)
			end
		end,
	})
	local drawBar = icons.Row(shell.Hints, Theme.Size.HintPicture)
	local seconds: { [GuiObject]: () -> Keys.Second? } = {} -- see Keys.Context
	local function second(): Keys.Second?
		local object = pad.Focused()
		if appWindow() then
			return appHint("ButtonY")
		end
		local get = if object then seconds[object] else nil
		return if get then get() else nil
	end
	local function ignores(stick: Enum.KeyCode): boolean
		return Config.HasStick(look.IgnoreSticks, stick)
	end
	-- Instead of switching tabs
	local function gripsMove(): boolean
		return gamepad and look.GripMoves and board.Floats()
	end
	local gripped: InputObject?, also: InputObject? = nil, nil -- the grips that hold the panel in VR, in that order
	local movedWay: string? = nil -- they hold a window beside it, or the keyboard, or all
	local function drawHints()
		local hints: { Icons.Hint } = {}
		-- aim: a floating window only listens to it while it is in use, so it is dimmed the rest of the time
		local function hint(keys: string, does: string, aim: boolean)
			table.insert(hints, { keys = keys, does = does, faint = aim and not aimed() and not pad.Active() })
		end
		local onPad = pad.Active() or VR.On() -- there is no keyboard in VR, also not while one uses the laser
		if board.Held() then
			if gamepad and not ignores(Enum.KeyCode.Thumbstick1) then
				hint("Thumbstick1", "Tilt / turn", false)
			end
			if gamepad and not ignores(Enum.KeyCode.Thumbstick2) then
				hint("Thumbstick2", "Nearer / farther / tilt", false)
			end
			if gripped and not movedWay then
				hint("ButtonL1 + ButtonR1", "Stretch", false)
			end
			drawBar(hints)
			return
		end
		if onPad then
			if ignores(Enum.KeyCode.Thumbstick1) and VR.On() then -- nothing moves it: those controllers have no D-pad
				local scrolls = not ignores(Enum.KeyCode.Thumbstick2) and Config.HasStick(look.BlockSticks, Enum.KeyCode.Thumbstick2)
				hint(if scrolls then "Thumbstick2" else "Trigger + drag", "Scroll", true)
			else
				hint("DPad", "Move", true)
			end
			hint("ButtonA", "Select", true)
			local onY = second()
			if onY then
				hint("ButtonY", onY.does, true)
			end
			local onX = if appWindow() then appHint("ButtonX") elseif favorites.Tab() then { does = "Favorite" } else nil
			if onX then
				hint("ButtonX", onX.does, true)
			end
		end
		if gripsMove() then
			hint("ButtonL1 / ButtonR1", "Hold to move", true)
		elseif #tabs > 1 and (onPad or options.TabKeys ~= false) then
			hint(if not onPad then "Q / E" elseif Keys.OnTriggers(look) then "ButtonL2 / ButtonR2" else "ButtonL1 / ButtonR1", "Switch tab", true)
		end
		hint(if onPad then "ButtonB" else "Esc", if onPad and messages.Staying() then "Clear message" else "Close", true)
		if onPad then
			if look.PadToggle ~= "None" then
				hint(string.gsub(VR.PadToggle(look.PadToggle), "%+", " + "), "Open / close", false)
			end
		elseif look.ToggleKey ~= "None" then
			hint(string.gsub(look.ToggleKey, "%+", " + "), "Open / close", false)
		end
		drawBar(hints)
	end
	pad = Gamepad.New({
		drawer = drawer,
		ring = shell.Ring,
		region = function(object)
			if object:IsDescendantOf(scroll) then
				return "Body"
			elseif object:IsDescendantOf(shell.Tabs) then
				return "Tabs"
			end
			return if object:IsDescendantOf(shell.Header) then "Header" else "Search"
		end,
		reveal = function(object)
			if object:IsDescendantOf(shell.Tabs) then
				reveal(shell.Tabs, object, if sideBar() then Vector2.yAxis else Vector2.xAxis, true)
				return
			end
			local up = object.Parent
			while appWindow() and up and up ~= gui do -- in lists in lists
				if up:IsA("ScrollingFrame") then
					reveal(up, object, if up.ScrollingDirection == Enum.ScrollingDirection.X then Vector2.xAxis else Vector2.yAxis, true)
				end
				up = up.Parent
			end
			for _, section in sections do
				if object:IsDescendantOf(section.card) then
					if columns() then
						reveal(scroll, section.pane, Vector2.xAxis, true)
						reveal(section.pane, object, Vector2.yAxis, true)
					else
						reveal(scroll, object, Vector2.yAxis, true)
					end
				end
			end
		end,
		tabsBeside = sideBar,
		tabsAllowed = function()
			return look.PadTabs
		end,
		covered = covered,
		changed = function()
			if not pad.Active() then
				arrange.Stop() -- the mouse or the keyboard took over
			end
			longText.Focus(pad.Focused())
			if app and app.ui.Focused then
				app.ui.Focused(pad.Focused())
			end
			drawHints()
			paintFade()
			for _, paint in padPainters do
				paint()
			end
			if not destroyed then
				refresh() -- the Overlays tab has a button for a gamepad
			end
		end,
		moved = function() -- fades in from white, so the eye finds it
			playAt(pad.Focused(), "Hover")
			shell.Ring.BackgroundColor3 = Color3.new(1, 1, 1)
			put(shell.Ring, "BackgroundColor3", "Accent", Theme.Tween.Fade)
			longText.Focus(pad.Focused())
			if app and app.ui.Focused then
				app.ui.Focused(pad.Focused())
			end
			drawHints()
		end,
	})

	arrange = Arrange.New({
		gui = gui,
		overlays = overlays,
		pad = pad,
		look = look,
		gamepad = gamepad,
		board = function()
			return board
		end,
		setAside = setAside,
		skin = skin,
		icons = icons,
		playSound = sounds.Play,
	})

	messages = Messages.New({
		gui = gui,
		toasts = shell.Toasts,
		pad = pad,
		look = look,
		skin = skin,
		hoverBox = hoverBox,
		onHover = onHover,
		destroyed = function()
			return destroyed
		end,
		asks = arrange.Stop,
		changed = drawHints,
		log = function(message, level)
			if logs then
				logs.Write(message, level)
			end
		end,
		playSound = sounds.Play,
	})
	local log = Logs.New({
		about = `{title}{if options.Version then ` v{options.Version}` else ""} · drawer-ui v{Config.Version}`,
		pad = pad,
		onPress = onPress,
		hoverBox = hoverBox,
		toast = messages.Toast,
	})
	logs = log
	for _, problem in early do
		log.Write(problem, "Error")
	end

	-- --- layout ---

	local function applyLayout()
		if slide then
			slide:Cancel() -- it may be heading for the old edge
		end
		gone = 0
		for _, tab in tabs do
			local current = currentTab
			if beside(tab.name) then
				gone += 1
			elseif current and beside(current) then
				currentTab = tab.name
			end
		end
		local size, space = Theme.Size, Theme.Space
		local full, floating = mine.full, layout.Mode == "Floating"
		local minimized = floating and mine.minimized and not full
		local edge = EDGES[layout.Edge]
		local across = edge.grow.X == 0

		-- the drawer, sized before scaling so that the scaled one fits the screen
		local scale, screen = look.Scale / 100, room()
		local low, high = reach()
		local width, height = (high.X - low.X) / scale, (high.Y - low.Y) / scale
		if not full and (floating or not across) then
			width = math.min(width, layout.Width)
		end
		local header = if status == "" then size.Header else size.StatusHeader
		if minimized then
			height = header
		elseif not full and (floating or across) then
			height = math.min(height, layout.Height)
		end
		shell.Scale.Scale = scale
		drawer.Size = UDim2.fromOffset(width, height)
		local parent: Instance = if floating and mine.fade then shell.Fader else gui
		-- It cuts off what goes past it. With the padding, places in it are still those in the root
		local around = if wide() then (VR.Wide - 1) / 2 else 0
		shell.Fader.Size, shell.Fader.Position = UDim2.fromScale(1 + 2 * around, 1 + 2 * around), UDim2.fromScale(-around, -around)
		local inset = UDim.new(around / (1 + 2 * around), 0)
		local inside = shell.FaderPadding
		inside.PaddingLeft, inside.PaddingRight, inside.PaddingTop, inside.PaddingBottom = inset, inset, inset, inset
		if drawer.Parent ~= parent then
			drawer.Parent = parent
		end
		if floating then
			local spot = if full then { x = low.X, y = low.Y } else spots().window
			place(drawer, spot or { x = screen.X, y = size.FloatTop }, spot == nil)
		else
			drawer.Position = edge.at - UDim2.fromOffset(0, edge.at.Y.Scale * (gui.AbsoluteSize.Y - screen.Y))
			placeMover()
		end
		showMover()
		drawer.AnchorPoint = restingAnchor()
		drawer.Visible = isOpen
		dim.Visible = isOpen and not floating and not board.Floats() -- not a dark board in the middle of the world
		dim.BackgroundTransparency = if dim.Visible and not aside then Theme.DimTransparency else 1
		local handleAt = spots().handle
		if handleAt then
			place(handle, handleAt)
		else
			handle.AnchorPoint = Vector2.new(1, 0)
			handle.Position = UDim2.new(1, -size.HandleMargin, 0, size.HandleMargin)
		end

		shell.Header.Size = UDim2.new(1, 0, 0, header)
		shell.Status.Text = status
		shell.Search.Position = UDim2.fromOffset(0, header)
		local top = header + shell.Search.Size.Y.Offset
		shell.Main.Position = UDim2.fromOffset(0, top)
		shell.Main.Size = UDim2.new(1, 0, 1, -(top + shell.Hints.Size.Y.Offset))
		shell.Main.Visible = not minimized
		shell.Hints.Visible = not minimized and shell.Hints.Size.Y.Offset > 0
		shell.Search.Visible = not minimized and options.Search == true
		-- overlays line up away from the drawer
		local overRight, overDown = layout.Edge == "Left" and not floating, layout.Edge == "Top" and not floating
		shell.OverlayList.HorizontalAlignment = if overRight then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
		shell.OverlayList.VerticalAlignment = if overDown then Enum.VerticalAlignment.Bottom else Enum.VerticalAlignment.Top
		shell.Minimize.Visible = floating and not full
		shell.Fade.Visible = floating
		local switch = paneSwitch() and not minimized
		shell.Panes.Visible = switch
		local buttons = if switch then 5 else 4
		local besides = size.CloseButton * buttons + space.Tiny * (buttons - 1) + space.Page + space.Row * 2
		shell.Title.Size = UDim2.new(1, -besides, 0, size.Header)
		shell.Corner.Visible = floating and not full and not minimized
		shell.Grip.Visible = not floating and not full
		shell.Grip.AnchorPoint = if across then Vector2.new(0, 0.5) else Vector2.new(0.5, 0)
		shell.Grip.Position = if across then UDim2.fromScale(0, edge.inner) else UDim2.fromScale(edge.inner, 0)
		shell.Grip.Size = if across then UDim2.new(1, 0, 0, size.Grip) else UDim2.new(0, size.Grip, 1, 0)
		shell.GripLine.AnchorPoint = Vector2.new(0.5, 0.5)
		shell.GripLine.Position = UDim2.fromScale(0.5, 0.5)
		shell.GripLine.Size = if across then UDim2.new(1, 0, 0, size.GripLine) else UDim2.new(0, size.GripLine, 1, 0)

		-- the tab bar takes one side of the drawer, the page the rest
		local side = layout.Tabs
		local upright = sideBar()
		local bar = barSize()
		local last = side == "Right" or side == "Bottom" -- the bar comes after the page
		local along = if last then 1 else 0
		shell.Tabs.Visible, shell.Divider.Visible = bar > 0, bar > 0
		if upright then
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(along, -along * bar, 0, 0), UDim2.new(0, bar, 1, 0)
			shell.Divider.Position = if last then UDim2.new(1, -bar, 0, 0) else UDim2.fromOffset(bar - 1, 0)
			shell.Divider.Size = UDim2.new(0, 1, 1, 0)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset((1 - along) * bar, 0), UDim2.new(1, -bar, 1, 0)
		else
			shell.Tabs.Position, shell.Tabs.Size = UDim2.new(0, 0, along, -along * bar), UDim2.new(1, 0, 0, bar)
			shell.Divider.Position = if last then UDim2.new(0, 0, 1, -bar) else UDim2.fromOffset(0, bar - 1)
			shell.Divider.Size = UDim2.new(1, 0, 0, 1)
			shell.Pages.Position, shell.Pages.Size = UDim2.fromOffset(0, (1 - along) * bar), UDim2.new(1, 0, 1, -bar)
		end
		local axis = if upright then "Y" else "X"
		shell.TabList.FillDirection = if upright then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
		shell.Tabs.ScrollingDirection = (Enum.ScrollingDirection :: any)[axis]
		shell.Tabs.AutomaticCanvasSize = (Enum.AutomaticSize :: any)[axis]

		-- panes side by side, or one column of cards
		local cols, fixed = columns(), layout.TabSize == "Fixed"
		if dashboard then
			dashboard.Arrange(drawer.Size, scale)
			placeApp()
		end
		following = cols and layout.Follow and not upright and gone == 0
		scroll.ScrollingDirection = if cols then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
		scroll.AutomaticCanvasSize = if cols then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
		shell.List.FillDirection = if cols then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		local above = #sections[1].slots > 0 -- controls above the tabs, with a pane of their own but no tab
		local panes = #tabs - gone + (if above then 1 else 0)
		local paneWidth = if not fixed
			then Config.Share(width - (if upright then bar else 0) - space.Page * 2, panes, space.Small, layout.PaneMin)
			else math.max(if following then layout.TabWidth else layout.PaneWidth, layout.PaneMin)

		-- tabs: under a following bar, the same widths, gaps and margins as the panes
		local margin = if following then space.Page else (size.TabBar - size.Tab.X) / 2
		local gap = if following then space.Small else space.Tiny
		shell.TabList.Padding = UDim.new(0, gap)
		shell.TabPadding.PaddingLeft = UDim.new(0, margin + (if following and above then paneWidth + gap else 0))
		shell.TabPadding.PaddingRight = UDim.new(0, margin)
		local length = if following
			then paneWidth
			elseif fixed then (if upright then layout.TabHeight else layout.TabWidth)
			else Config.Share(
				(if upright then height + shell.Main.Size.Y.Offset else width) - margin * 2,
				#tabs - gone,
				gap,
				if upright then size.Tab.Y else size.Tab.X
			)
		local tabSize = if upright then Vector2.new(bar - margin * 2, length) else Vector2.new(length, size.Tab.Y)
		local showName = layout.TabNames and (upright or length >= size.NameFits)
		favorites.Place()
		for _, section in sections do
			section.pane.Size = UDim2.new(0, paneWidth, 1, 0)
			local parent_ = beside(section.name) or (if cols then section.pane else scroll)
			if section.card.Parent ~= parent_ then
				section.card.Parent = parent_
			end
			section.fold()
		end
		for _, tab in tabs do
			tab.layout(tabSize, showName)
			tab.paint()
		end
		paintFade()
		drawHints()
		overlays.Layout()
		refresh()
	end

	-- --- resizing ---
	local function setSize(key: string, value: number)
		local limit = (Config.Limits :: any)[key]
		local clean = Config.CleanNumber(value, limit.Min, limit.Max, 1) :: number
		;(layout :: any)[key] = clean
		local record = records[`ui{key}`]
		if record then
			record.set(clean) -- so the slider in the Layout tab follows
		end
		mine.values[`ui{key}`] = clean
		queueSave()
	end

	-- grow: how many pixels wider and taller it gets for each pixel dragged right and down
	local function resizer(grip: GuiObject, grow: () -> Vector2)
		local pressedAt = -math.huge
		grip.InputBegan:Connect(function(input)
			if not isPress(input) then
				return
			end
			local by = grow()
			local function resize(newWidth: number, newHeight: number)
				together(function()
					if by.X ~= 0 then
						setSize("Width", newWidth)
					end
					if by.Y ~= 0 then
						setSize("Height", newHeight)
					end
				end)
				applyLayout()
			end
			if os.clock() - pressedAt < Theme.DoubleClick then
				resize(defaultLayout.Width, defaultLayout.Height)
				return
			end
			pressedAt = os.clock()
			if layout.Mode == "Floating" then
				spots().window = { x = drawer.Position.X.Offset, y = drawer.Position.Y.Offset } -- resizing must not move it
			end
			local from, start = at(input), drawer.Size
			startDrag(input, function(position)
				local moved = (position - from) / shell.Scale.Scale
				resize(start.X.Offset + moved.X * by.X, start.Y.Offset + moved.Y * by.Y)
			end)
		end)
	end

	-- --- open and close ---
	-- From the last tab picked. If its pane was scrolled out of sight, from the first or last one in sight.
	local function stepTab(by: number)
		if app and appWindow() then
			if app.ui.Step then
				app.ui.Step(by)
			end
			return
		end
		local at: number? = nil
		for index, tab in tabs do
			if tab.name == currentTab and (not columns() or inView(tab.pane)) then
				at = index
				break
			elseif columns() and inView(tab.pane) and (by > 0 or not at) then
				at = index
			end
		end
		for steps = 1, if at then #tabs - 1 else 0 do
			local tab = tabs[((at :: number) - 1 + by * steps) % #tabs + 1]
			if not beside(tab.name) then
				tab.select()
				return
			end
		end
	end

	local keys: Keys.Keys
	local keyboard: Keyboard.Keyboard
	local function showHandle()
		local onlyWay = if VR.On()
			then not gamepad or look.PadToggle == "None"
			else look.ToggleKey == "None" or not UserInputService.KeyboardEnabled -- as on a phone
		-- On a board of its own it would always be in view, and shots at what is behind it would hit it
		handle.Visible = not isOpen and (onlyWay or (look.Handle and not board.Floats()))
	end
	local holdCursor = Cursor.New()
	-- In VR an open panel can be out of sight. The game has its controls then.
	local holding = false
	local padWasOn: GuiObject? = nil
	local function holdInputs()
		local hold = isOpen and not board.Folded()
		if hold ~= holding then
			holding = hold
			stopScroll() -- the stick isn't heard any more
			holdCursor(hold)
			keys.Hold(hold)
		end
	end
	board = VR.Board({
		gui = screenGui,
		root = gui,
		solid = function()
			return isOpen or handle.Visible
		end,
		wide = function()
			return layout.Mode == "Floating" and drawer.Visible and not aside
		end,
		on = function(way, point)
			if way == VR.Keyboard then
				return keyboard.Covers(point)
			end
			return (dashboard ~= nil and dashboard.Covers(way, point)) or (scripts ~= nil and scripts.Covers(way, point))
		end,
		shows = function(way)
			return dashboard ~= nil and dashboard.Shows(way)
		end,
		window = function(way)
			local size = if dashboard and way then dashboard.SizeOf(way) else nil
			return drawer.AbsolutePosition, size or drawer.AbsoluteSize
		end,
		covers = function(point)
			return Builder.Covers(gui, point) or Builder.Covers(drawer, point) or Builder.Covers(shell.Mover, point)
		end,
		how = function()
			return look.VROverlays
		end,
		size = function(key)
			return (look :: any)[key]
		end,
		resize = function(key, percent)
			local record = records[`ui{key}`]
			if record then
				record.set(percent or record.default)
			end
		end,
		look = look,
		still = function()
			return look.ReduceMotion or GuiService.ReducedMotionEnabled
		end,
		open = function()
			return isOpen
		end,
		worn = saved.worn,
		save = queueSave,
		dragging = function()
			return drag ~= nil
		end,
		drag = function(to)
			if drag then
				drag.move(to)
			end
		end,
		changed = function()
			if destroyed or not isOpen then
				return
			elseif board.Folded() then
				padWasOn = pad.Focused()
				pad.Stop()
			else
				local was = padWasOn
				padWasOn = nil
				if was and not pad.Active() then
					pad.Start()
					pad.Focus(was.Parent)
				end
			end
			holdInputs()
		end,
	})
	local function show(open: boolean)
		if destroyed then
			return
		elseif open == isOpen then
			if open and board.Folded() then
				board.Show(shell.Close)
			end
			return
		end
		isOpen = open
		saved.open = open
		queueSave()
		showHandle()
		showMover()
		if options.OnToggle then
			task.defer(call, "OnToggle", options.OnToggle, open) -- a window that reopens does so before CreateWindow has returned it
		end
		-- Reopened while still sliding out: carry on from there
		local midway = if drawer.Visible then drawer.AnchorPoint else nil
		local dimmed = if drawer.Visible then dim.BackgroundTransparency else 1
		if open then
			applyLayout() -- the screen may have changed size
			board.Show(shell.Close)
			board.Front()
			holdInputs()
			setScrolling(true)
		else
			endDrag()
			holdInputs()
			hideTip()
			messages.Cancel()
			pad.Stop()
			overlays.Layout()
			hovered = false
			for off, object in table.clone(hovers) do
				if object.Name == "Mover" or windowOf(object) then
					off()
				elseif object.Parent == nil then
					hovers[off] = nil -- destroyed under the mouse
				end
			end
			keyboard.Leave(drawer)
			if app then
				keyboard.Leave(app.ui.Content)
			end
			for _, side in sides() do
				keyboard.Leave(side.ui.Frame)
			end
			local typing = UserInputService:GetFocusedTextBox()
			if typing and windowOf(typing) then
				typing:ReleaseFocus()
			end
		end
		sounds.Play(if open then "Open" else "Close") -- after Cancel, which plays one too

		local floating, edge = layout.Mode == "Floating", EDGES[layout.Edge]
		if board.Floats() and not (look.ReduceMotion or GuiService.ReducedMotionEnabled) then
			local function ease(at: number): number
				return 1 - (1 - math.clamp(at, 0, 1)) ^ 3
			end
			if slide then
				slide:Cancel() -- it would move it too
			end
			drawer.AnchorPoint = restingAnchor()
			drawer.Visible = true
			shell.Mover.Visible = open and floating -- it would wait below an empty place for the drawer
			board.Animate(open, {
				seconds = if open then Theme.BoardOpens else Theme.BoardCloses,
				run = function(at)
					if floating then -- first the window, then what is in it
						shell.Veil.BackgroundTransparency = math.clamp(at * 2 - 1, 0, 1)
						return ease(at / 0.6)
					elseif not aside then
						drawer.AnchorPoint = edge.closed:Lerp(edge.open, ease(at))
					end
					return nil
				end,
				middle = function()
					local at, size = drawer.Position, drawer.Size
					return Vector2.new(at.X.Offset, at.Y.Offset) + Vector2.new(size.X.Offset, size.Y.Offset) * look.Scale / 200
				end,
				done = function()
					shell.Veil.BackgroundTransparency = 1
					drawer.Visible = isOpen
					showMover()
				end,
			})
			return
		end
		if floating then
			drawer.Visible = open
			if open then
				local full, from = shell.Scale.Scale, Theme.Size.BoxFrom
				shell.Scale.Scale = full * from
				drawer.AnchorPoint = Vector2.one * (from - 1) / (2 * from) -- it grows from its middle
				tween(drawer, Theme.Tween.Box, { AnchorPoint = restingAnchor() })
				slide = tween(shell.Scale, Theme.Tween.Box, { Scale = full })
				shell.Veil.BackgroundTransparency = 0
				tween(shell.Veil, Theme.Tween.Contents, { BackgroundTransparency = 1 })
			end
			return
		end
		if open then
			drawer.AnchorPoint = midway or edge.closed
			dim.BackgroundTransparency = dimmed
		end
		tween(dim, Theme.Tween.Fade, { BackgroundTransparency = if open then Theme.DimTransparency else 1 })
		local sliding = tween(drawer, Theme.Tween.Slide, { AnchorPoint = if open then edge.open else edge.closed })
		slide = sliding
		sliding.Completed:Connect(function(state)
			-- An interrupted tween fires this too, as Cancelled
			if state == Enum.PlaybackState.Completed and not isOpen then
				drawer.Visible, dim.Visible = false, false
			end
		end)
	end

	local function moveBoard(input: InputObject, hand: Enum.UserCFrame?, way: string?)
		startDrag(input, function() end, function()
			board.Stretch(nil)
			board.Hold(false)
			drawHints()
		end)
		movedWay = way
		board.Hold(true, hand, way) -- after what startDrag ends
		drawHints()
	end
	-- Held with both hands: what they point at gets apart, and it grows as much, and goes along with them
	local function stretchBoard()
		local floating, grow = layout.Mode == "Floating", EDGES[layout.Edge].grow
		local start: { apart: Vector3, middle: Vector3, size: UDim2, at: UDim2 }? = nil
		board.Hold(false)
		board.Stretch(function(left, right)
			local apart, middle = (left - right):Abs(), (left + right) / 2
			local from = start
			if not from then
				start = { apart = apart, middle = middle, size = drawer.Size, at = drawer.Position }
				return
			end
			local scale = look.Scale / 100
			local by, moved = (apart - from.apart) / scale, middle - from.middle
			together(function()
				if floating or grow.X ~= 0 then
					setSize("Width", from.size.X.Offset + by.X)
				end
				if floating or grow.Y ~= 0 then
					setSize("Height", from.size.Y.Offset + by.Y)
				end
			end)
			applyLayout()
			if floating then -- its middle goes with that between the hands
				local more = from.size - drawer.Size -- as it is now, within its limits
				place(drawer, {
					x = from.at.X.Offset + moved.X + more.X.Offset * scale / 2,
					y = from.at.Y.Offset + moved.Y + more.Y.Offset * scale / 2,
				})
				spots().window = { x = drawer.Position.X.Offset, y = drawer.Position.Y.Offset }
			end
		end)
		drawHints()
	end

	keys = Keys.New({
		title = title,
		shared = shared_,
		look = look,
		gamepad = gamepad,
		tabKeys = options.TabKeys ~= false,
		pad = pad,
		arrange = arrange,
		moving = board.Held,
		push = board.Push,
		-- Held, it moves the panel like the bar below it
		grip = function(input, down)
			local by = gripped
			local holds = by ~= nil and drag ~= nil and drag.input == by
			if not down then
				if by and also and also.KeyCode == input.KeyCode then
					also = nil
					if holds then
						board.Stretch(nil)
						board.Hold(true, VR.HandOf(by.KeyCode), movedWay)
						drawHints()
					end
					return true
				elseif not by or by.KeyCode ~= input.KeyCode then
					return false
				end
				gripped, also = also, nil
				if holds then
					endDrag()
					if gripped then
						moveBoard(gripped, VR.HandOf(gripped.KeyCode), movedWay)
					end
				end
				return true
			elseif not gripsMove() then
				return false
			end
			local hand = VR.HandOf(input.KeyCode)
			local point = board.Aim(nil, hand)
			if by and holds and point and by.KeyCode ~= input.KeyCode then
				also = input
				if not movedWay and not mine.full and not (layout.Mode == "Floating" and mine.minimized) then
					stretchBoard()
				end
				return true
			end
			local way: string? = nil
			local on = point and (Builder.Covers(drawer, point) or Builder.Covers(shell.Mover, point))
			local beside_ = dashboard
			for _, side in if beside_ then beside_.Sides else {} do
				local there = board.Aim(side.way, hand)
				if there and beside_ and beside_.Covers(side.way, there) then
					on, way = true, side.way
				end
			end
			local onBar = board.Aim(VR.Bar, hand)
			if onBar and beside_ and beside_.Covers(VR.Bar, onBar) then
				on, way = true, VR.All
			end
			local drawn = scripts
			for _, one in if drawn then drawn.Ways() else {} do
				local there = board.Aim(one, hand)
				if there and drawn and drawn.Covers(one, there) then
					on, way = true, one
				end
			end
			local typing = board.Aim(VR.Keyboard, hand)
			if typing and keyboard.Covers(typing) then -- in front of them
				on, way = true, VR.Keyboard
			end
			if not on and floats() and not pad.Active() then
				return false -- the game's, next to a window
			elseif not drag then
				gripped, also = input, nil
				moveBoard(input, hand, way)
			end
			return true
		end,
		scroll = scrollStick,
		isOpen = function()
			return isOpen and not board.Folded()
		end,
		show = show,
		floats = floats,
		aimed = aimed,
		at = at,
		typing = function()
			return keyboard.Active()
		end,
		onHandle = function(point)
			return handle.Visible and Builder.Covers(handle, point)
		end,
		asking = messages.Asking,
		cancel = messages.Cancel,
		clear = function()
			return messages.Clear() or appBack()
		end,
		stepTab = stepTab,
		hasFavorites = function()
			return if appWindow() then appHint("ButtonX") ~= nil else favorites.Tab() ~= nil
		end,
		favorite = function()
			local onX = appHint("ButtonX")
			if onX then
				task.spawn(onX.run)
			elseif not appWindow() then
				favorites.ToggleFocused()
			end
		end,
		second = second,
		focusTab = function()
			for _, tab in tabs do
				if tab.name == currentTab then
					pad.Focus(tab.card)
				end
			end
		end,
	})

	local function newMover(mover: TextButton, line: Frame, way: string?)
		onHover(mover, function(hot)
			put(line, "BackgroundColor3", if hot then "Accent" else "Muted", Theme.Tween.Hover)
		end)
		local pressedAt = -math.huge
		mover.InputBegan:Connect(function(input)
			if not isPress(input) then
				return
			elseif os.clock() - pressedAt < Theme.DoubleClick then
				pressedAt = -math.huge
				if way == VR.All or not (way or look.Dashboard) then
					board.Home()
				else
					board.Reset(way or VR.Panel)
				end
				return
			end
			pressedAt = os.clock()
			moveBoard(input, nil, way)
		end)
		if way == VR.Keyboard then
			return -- the menu, which has the tip, may be closed
		end
		tip(mover, if way == VR.All
			then "Hold the trigger to move all of it. Press twice to put it back in front of you."
			else `Hold the trigger to move it. Press twice to put it back{if way == VR.Left or way == VR.Right then " beside the menu" else ""}.`)
	end
	keyboard = Keyboard.New({
		title = title,
		shared = shared_,
		look = look,
		recent = saved.emoji,
		save = queueSave,
		gamepad = gamepad,
		root = gui,
		board = board,
		keys = keys,
		icons = icons,
		skin = skin,
		put = put,
		onHover = onHover,
		mover = newMover,
		playSound = sounds.Play,
		toast = messages.Toast,
	})

	-- --- settings ---
	local shownImage = ""
	local function showImage()
		local wanted = look.BackgroundImage
		hasImage = wanted ~= ""
		shell.Image.Visible = hasImage
		shell.Image.ImageTransparency = 1 - look.BackgroundImageOpacity / 100
		shell.Image.ScaleType = if look.BackgroundImageFit == "Fill" then Enum.ScaleType.Crop else (Enum.ScaleType :: any)[look.BackgroundImageFit]
		if wanted == shownImage then
			return
		end
		shownImage = wanted
		if not hasImage then
			return
		end
		local contents = Images.Contents(wanted)
		shell.Image.Image = contents[1] or ""
		if #contents == 0 then
			messages.Toast(`There is no background image {Config.ImageFolder}/{wanted}`, "Warn")
		elseif #contents > 1 then
			task.spawn(function()
				for _, content in contents do
					if shownImage ~= wanted or destroyed then
						return
					end
					shell.Image.Image = content
					local loaded = true
					pcall(function() -- waits until it is there
						ContentProvider:PreloadAsync({ shell.Image }, function(_, status)
							loaded = status == Enum.AssetFetchStatus.Success
						end)
					end)
					if loaded then
						return
					end
				end
				if shownImage == wanted and not destroyed then
					messages.Toast(`The background image {wanted} didn't load. It may be private or removed, or its ID is of something else.`, "Warn")
				end
			end)
		end
	end
	-- While neither the script nor the user picked one: a window where it is separate from Roblox's menus
	local function usualMode()
		if options.Mode ~= nil or mine.values.uiMode ~= nil then
			return
		end
		local mode = if VR.On() and look.FloatInVR then "Floating" else "Drawer"
		layout.Mode, defaultLayout.Mode = mode, mode
		local record = records.uiMode
		if record then
			record.default = mode
			record.set(mode) -- so the Layout tab shows it
			mine.values.uiMode = nil -- that doesn't count as picking it
		end
	end
	function applyLook()
		usualMode()
		color = table.clone(Config.Palettes[look.Theme])
		color.Accent = look.Accent
		readSpecs()
		showImage()
		skin(gui)
		for _, entry in overlays.Entries do
			skin(entry.frame) -- in VR they are not in there
		end
		for _, paint in painters do
			paint()
		end
		shell.Ring.BackgroundTransparency = if look.PadFocus == "Fill" then Theme.PadTransparency else 1
		put(shell.RingStroke, "Color", if look.PadFocus == "Fill" then "Accent" else "Text")
		keys.Bind()
		board.Float(look.FloatInVR)
		keyboard.Paint()
		if dashboard then
			dashboard.Paint()
		end
		showHandle()
		applyLayout()
	end

	-- The headset was put on or off: the settings for that, like another profile
	local function useOwn()
		local now: Config.Own = if VR.On() then saved.vr else saved
		if now == mine then
			return
		end
		mine = now
		local values = now.values
		local windows = records.uiScriptWindows
		if windows then
			windows.default = VR.On()
		end
		readSizes()
		for key, default in defaultSounds do
			if key ~= "SoundPack" and key ~= "OwnSounds" then -- see Reset
				local kept = values[`ui{key}`]
				soundSettings[key] = if type(kept) == type(default) then kept else default
			end
		end
		together(function()
			for flag, record in records do
				if isPanels(flag) and flag ~= "uiVROverlays" then
					local value = values[flag]
					if value == nil or not record.set(value) then
						record.set(record.default)
						values[flag] = value -- the default doesn't count as picking it
					end
				end
			end
		end)
		queueSave()
	end

	-- At once, but at most once a frame: dragging a color bar asks for it on every mouse movement
	local resting, again = false, false
	local function applyLookSoon()
		if resting then
			again = true
			return
		end
		resting = true
		applyLook()
		task.delay(0, function()
			resting = false
			if again and not destroyed then
				again = false
				applyLookSoon()
			end
		end)
	end

	-- --- input ---
	dim.Activated:Connect(function(input: InputObject?)
		-- Clicks go through overlays to here. They can't be buttons, or a pinned one would block the game.
		if not (input and overlays.Covers(input.Position)) and os.clock() - draggedAt > 0.25 then
			show(false)
		end
	end)
	local function windowSwitch(button: TextButton, key: string)
		windowButton(button, function()
			return (mine :: any)[key]
		end, function()
			local state = mine :: any
			state[key] = not state[key]
			queueSave()
			applyLayout()
		end)
	end
	newMover(shell.Mover, shell.MoverLine)
	tip(shell.Minimize, "Minimize")
	tip(shell.Fade, "Fade while the mouse is elsewhere")
	tip(shell.Panes, "Show the tabs side by side")
	tip(shell.Full, "Fullscreen")
	tip(shell.Close, "Close")
	windowSwitch(shell.Minimize, "minimized")
	windowSwitch(shell.Fade, "fade")
	local paintPanes = windowButton(shell.Panes, columns, function()
		mine.panes = not columns()
		queueSave()
		applyLayout()
	end)
	local lit = columns()
	table.insert(refreshers, function()
		if columns() ~= lit then -- also by fullscreen
			lit = columns()
			paintPanes()
		end
	end)
	windowSwitch(shell.Full, "full")
	local bar = Builder.Dashboard()
	for _, button in { shell.Close, bar.Close } do
		windowButton(button, function()
			return false
		end, function()
			show(false)
		end)
	end
	newMover(bar.Mover, bar.MoverLine, VR.All)
	local paintApps: { () -> () } = {}
	local function launch(name: string)
		if dashboard then
			dashboard.Launch(name)
		end
		if app and app.name == name then
			startApp()
		end
		mine.full, mine.minimized = false, false -- else there are no windows beside it
		queueSave()
		applyLayout()
		for _, paint in paintApps do
			paint()
		end
	end
	local besides = Dashboard.New({
		look = look,
		board = board,
		bar = bar,
		full = function()
			return mine.full
		end,
		skin = skin,
		tween = tween,
		covered = keyboard.Active,
	})
	dashboard = besides
	for _, side in besides.Sides do
		windowButton(side.ui.Close, function()
			return false
		end, function()
			if side.tab then
				launch(side.tab)
			end
		end)
		newMover(side.ui.Mover, side.ui.MoverLine, side.way)
	end
	handle.Activated:Connect(function()
		if os.clock() - draggedAt > 0.25 then
			show(true)
		end
	end)
	local on: GuiObject? = nil
	local function watchMouse(object: GuiObject)
		object.MouseEnter:Connect(function()
			on, hovered = object, true
			paintFade()
			drawHints()
		end)
		object.MouseLeave:Connect(function()
			if on == object then -- else it is on the next one already
				hovered = false
				paintFade()
				drawHints()
			end
		end)
	end
	for _, object in { drawer, besides.Sides[1].ui.Frame, besides.Sides[2].ui.Frame } :: { GuiObject } do
		watchMouse(object)
	end
	resizer(shell.Grip, function()
		return EDGES[layout.Edge].grow
	end)
	resizer(shell.Corner, function()
		return Vector2.one
	end)
	onHover(shell.Grip, function(hot)
		tween(shell.GripLine, Theme.Tween.Hover, { BackgroundTransparency = if hot then 0 else 1 })
	end)
	draggable(handle, handle, function()
		return true
	end, function(point)
		spots().handle = point
	end)
	draggable(shell.Header, drawer, function()
		return layout.Mode == "Floating" and not mine.full
	end, function(point)
		spots().window = point
	end)
	hoverBox(handle)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)

	local connections = {
		VRService:GetPropertyChangedSignal("VREnabled"):Connect(function()
			useOwn()
			applyLook() -- other buttons open it, with other names
			holdInputs()
		end),
		UserInputService.InputBegan:Connect(function(input)
			if isCtrl(input) and isOpen and columns() then
				setScrolling(false) -- Ctrl + wheel goes sideways, so the pane under the mouse must hold still
			elseif isPress(input) and VR.On() and (isOpen or board.Pointed() ~= nil) and not drag and not messages.Asking() and not arrange.Active() and not keyboard.Over(input) then
				startPull(input) -- a slider that is pressed too takes over
			end
		end),
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				mouseAt = input.Position
			end
			if drag and not board.Floats() and isDragInput(input, Enum.UserInputType.MouseMovement) then
				drag.move(input.Position)
			elseif input.UserInputType == Enum.UserInputType.MouseWheel and isOpen and hovered and columns() then
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
					scroll.CanvasPosition -= Vector2.new(input.Position.Z * Theme.WheelStep, 0)
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if isDragInput(input, Enum.UserInputType.MouseButton1) then
				endDrag()
			end
			if isCtrl(input) and not drag then
				setScrolling(true)
			end
		end),
		UserInputService.TextBoxFocusReleased:Connect(paintFade),
		-- Roblox keeps Escape for its own menu and scripts can't take it over, so close when that menu opens
		GuiService.MenuOpened:Connect(function()
			if messages.Cancel() then
				return
			elseif aimed() or board.Floats() then -- it would be in front of Roblox's menu there
				show(false)
			else
				keys.StopRecording(nil)
			end
		end),
	}

	local teleports = AutoLoad.Watch(options.AutoLoad, function()
		return look.RunAgain
	end, saveWaiting)
	if teleports then
		table.insert(connections, teleports)
	end

	local window = {} :: any

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		saveWaiting() -- first: a script that switches its controls off in OnDestroy doesn't mean the user's settings
		messages.Cancel()
		keyboard.Destroy()
		if app and app.ui.Destroy then
			app.ui.Destroy()
		end
		if scripts then
			scripts.Destroy()
		end
		if dashboard then
			dashboard.Destroy()
		end
		keys.Destroy()
		if options.OnDestroy then
			task.spawn(options.OnDestroy)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		pad.Stop()
		holdCursor(false)
		overlays.Destroy()
		shades.Destroy()
		if windows[title] == window then
			windows[title] = nil :: any
		end
		board.Destroy() -- before the next one: it puts the root back
		screenGui:Destroy() -- also disconnects everything connected to its descendants
	end
	screenGui.Destroying:Connect(destroy)

	-- --- tabs ---
	local function applySearch()
		local any = false
		favorites.Place()
		for _, section in sections do
			section.fold()
			any = any or (section.hit and not beside(section.name))
		end
		for _, tab in tabs do
			tab.paint()
		end
		shell.NoMatches.Visible = query ~= "" and not any
		scroll.CanvasPosition = Vector2.zero
	end
	local function search(text: string)
		local new = string.lower(string.match(text, "^%s*(.-)%s*$") :: string)
		if new ~= query then
			query = new
			applySearch()
		end
	end
	if options.Search then
		hoverBox(shell.Query)
		shell.Query:GetPropertyChangedSignal("Text"):Connect(function()
			search(shell.Query.Text)
		end)
		pad.Add({
			object = shell.Query,
			press = function()
				shell.Query:CaptureFocus()
			end,
		})
	end

	local jumping = false -- a tab click is scrolling the list: the tab stays lit even if its section can't reach the top
	local function light(name: string)
		if currentTab ~= name then
			local before = currentTab
			currentTab = name
			local starred = favorites.Tab()
			if starred and (name == starred or before == starred) and layout.Pages and not columns() then
				favorites.Arrange()
			end
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	local function paintTabs()
		if columns() then -- the lit tabs are the panes in sight
			for _, tab in tabs do
				tab.paint()
			end
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(paintTabs)
	scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(paintTabs)
	shell.Tabs:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			scroll.CanvasPosition = shell.Tabs.CanvasPosition
		end
	end)
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if following then
			shell.Tabs.CanvasPosition = scroll.CanvasPosition
		end
		if columns() then
			paintTabs()
			return
		end
		if layout.Pages or jumping or query ~= "" then
			return
		end
		local at = tabs[1]
		for _, tab in tabs do
			if not beside(tab.name) and tab.card.AbsolutePosition.Y <= scroll.AbsolutePosition.Y + Theme.Size.Control then
				at = tab
			end
		end
		if at then
			light(at.name)
		end
	end)

	local function foldSlots(slots: { Slot }, open: boolean, all: boolean): boolean
		local hit = false
		for _, slot in slots do
			local match = all or string.find(slot.text, query, 1, true) ~= nil
			if slot.group then
				match = slot.group(match) or match
			end
			match = match and not slot.hidden
			if slot.away then
				favorites.Show(slot)
			else
				slot.root.Visible = open and match
			end
			hit = hit or match
		end
		return hit
	end
	-- Shows a section's slots: all of them, or the ones the search found, or none while it is collapsed
	local function newSection(name: string, ui: Builder.Card, expanded: () -> boolean): Section
		local section: Section
		section = {
			name = name,
			expanded = expanded,
			card = ui.Card,
			pane = ui.Pane,
			slots = {},
			hit = false,
			fold = function()
				local all = query == "" or beside(name) ~= nil or string.find(string.lower(name), query, 1, true) ~= nil -- its name matches
				section.hit = foldSlots(section.slots, query ~= "" or expanded(), all)
			end,
		}
		skin(ui.Card)
		skin(ui.Pane)
		ui.Card.Parent = scroll
		ui.Pane.Parent = scroll
		table.insert(sections, section)
		return section
	end

	-- Puts controls into a card, or side by side into a row. outer: the row's own slot. group: that of the group they are in.
	local function mounter(parent: Frame, section: { slots: { Slot }, fold: () -> () }?, outer: Slot?, group: Slot?): Mount
		local count = 1 -- a card's heading is 1
		return function(row: GuiObject, o: Common, text: string?): Slot
			count += 1
			local info = o.Info
			local name = if info then row:FindFirstChild("Label", true) else nil
			if name and name:IsA("TextLabel") then
				name.Text ..= "  (i)" -- before skin, which can turn the text into rich text
			end
			local slot = Builder.Slot(row, outer ~= nil, count == 2)
			slot.Root.LayoutOrder = count
			slot.Root.Parent = parent
			skin(slot.Root)
			covered[slot.Root] = slot.Cover
			local searched = string.lower(text or row.Name)
			local entry: Slot = outer or {
				root = slot.Root,
				cover = slot.Cover,
				text = searched,
				within = group,
				home = parent,
				order = count,
			}
			if outer then
				outer.text ..= `\n{searched}` -- the search shows or hides the whole row
			elseif section then
				table.insert(section.slots, entry)
				section.fold() -- it may be collapsed
			end
			-- on: what the option says now. It counts as failed if its function did.
			local function watch(option: string, gate: Gate?, apply: (on: boolean, failed: boolean) -> ())
				local failed = failure(`the {option} function of "{row.Name}"`)
				local function update()
					local on, problem = isOff(gate)
					apply(on, problem ~= nil)
					if problem then
						failed(problem)
					end
				end
				update()
				if type(gate) == "function" then
					table.insert(refreshers, update)
				end
			end
			watch("Disabled", o.Disabled, function(on)
				slot.Cover.Visible = on
				if not outer then
					entry.off = on
					for _, other in favorites.Away do -- it may be the group of one of these
						favorites.Show(other)
					end
				end
			end)
			watch("Hidden", o.Hidden, function(on, failed)
				local hidden = on and not failed
				if outer then
					slot.Root.Visible = not hidden
				elseif (entry.hidden == true) ~= hidden then
					entry.hidden = hidden
					if section then
						section.fold()
					end
				end
			end)
			if info then
				tip(slot.Root, info)
			end
			favorites.ArrangeSoon()
			return entry
		end
	end

	local groups: { [string]: boolean } = {} -- the names they are saved under
	-- path: the tab, and the groups in it. fold: of the whole section. Both nil in a row.
	local function controls(mount: Mount, path: string?, fold: (() -> ())?): Controls
		-- The value behind a control. clean: the value if it fits the control, else nil. paint: show it.
		local function bind<T>(
			controlName: string,
			default: T,
			flag: string?,
			callback: ((value: T) -> ())?,
			clean: (value: any) -> T?,
			paint: (value: T) -> ()
		): Element<T>
			local first = clean(default)
			assert(first ~= nil, `DrawerUI: "{controlName}" has a Default that doesn't fit it`)
			local value: T = first :: any
			local function set(raw: any): boolean
				local new = clean(raw)
				if new ~= nil and not Config.Same(new, value) then
					value = new :: any
					if flag then
						valuesFor(flag)[flag] = Config.Encode(new)
						queueSave()
					end
					local function announce()
						if callback then
							call(`the Callback of "{controlName}"`, callback :: any, Config.Copy(value))
						end
						if options.OnChange then
							call("OnChange", options.OnChange, flag or controlName, Config.Copy(value))
						end
					end
					if batch then
						table.insert(batch, announce)
					else
						announce()
						refresh()
					end
				end
				paint(value) -- also when nothing changed: a text box may show something that was rejected
				return new ~= nil
			end
			local function get(): T
				return Config.Copy(value) -- a script may change the list it gets
			end
			if flag then
				assert(not records[flag], `DrawerUI: Flag "{flag}" is used twice`)
				records[flag] = { get = get, set = set, default = first }
				local restored = clean(valuesFor(flag)[flag])
				if restored ~= nil and not Config.Same(restored, value) then
					value = restored :: any
					if callback then
						task.defer(call, `the Callback of "{controlName}"`, callback :: any, get())
					end
				end
			end
			paint(value)
			table.insert(painters, function()
				paint(value)
			end)
			return {
				Get = function(_: any): T
					return get()
				end,
				Set = function(_: any, raw: T)
					set(raw)
				end,
			}
		end

		-- How a slider shows a number
		local function numberText(name: string, format: ((value: number) -> string)?, suffix: string?): (value: number) -> string
			local failed = failure(`the Format function of "{name}"`)
			return function(value)
				local ok, text = pcall(format or function()
					return `{value}{suffix or ""}`
				end, value)
				if not ok then
					failed(text)
				end
				return if ok then tostring(text) else tostring(value)
			end
		end
		-- How far one press on a gamepad moves a slider
		local function padStep(o: { Min: number, Max: number, Increment: number? }): number
			local increment = o.Increment or 1
			return if increment == 0 then (o.Max - o.Min) / 100 else increment
		end
		-- Dragging along a slider's bar. move gets 0 to 1.
		local function dragBar(bar: Builder.Bar, move: (alpha: number) -> (), finish: (() -> ())?)
			local function moveTo(position: Vector3)
				move(math.clamp((position.X - bar.Hit.AbsolutePosition.X) / bar.Hit.AbsoluteSize.X, 0, 1))
			end
			bar.Hit.InputBegan:Connect(function(input)
				if isPress(input) then
					startDrag(input, moveTo, finish)
					moveTo(at(input))
				end
			end)
		end
		local function paintBar(bar: Builder.Bar, alpha: number)
			bar.Fill.Size = UDim2.fromScale(alpha, 1)
			bar.Thumb.Position = UDim2.fromScale(alpha, 0.5)
		end

		-- Three bars and a hex box that edit one color. Returns a function that shows it.
		-- The bars are only made once the picker is opened: most never are.
		local function bindPicker(
			picker: Frame,
			box: TextBox,
			get: () -> Color3,
			set: (value: Color3) -> ()
		): () -> ()
			local bars: { Builder.Bar } = {}
			local hsv = { 0, 0, 0 } -- kept: a grey has no hue, so it can't be read back from the color
			local function paint()
				local value = get()
				if Color3.fromHSV(hsv[1], hsv[2], hsv[3]) ~= value then
					hsv = { value:ToHSV() }
				end
				for index, bar in bars do
					paintBar(bar, hsv[index])
				end
				box.Text = Config.Encode(value)
			end
			local opened: RBXScriptConnection
			opened = picker:GetPropertyChangedSignal("Visible"):Connect(function()
				opened:Disconnect()
				bars = Builder.PickerBars(picker)
				skin(picker)
				for index, bar in bars do
					local function change(alpha: number)
						sounds.Play("Slide")
						hsv[index] = math.clamp(alpha, 0, 1)
						set(Color3.fromHSV(hsv[1], hsv[2], hsv[3]))
					end
					dragBar(bar, change)
					pad.Add({
						object = bar.Hit,
						adjust = function(by)
							change(hsv[index] + by * 0.02)
						end,
					})
				end
				paint()
			end)
			box.FocusLost:Connect(function()
				set(Config.CleanColor(box.Text) or get())
				paint()
			end)
			hoverBox(box)
			return paint
		end

		-- ownsRow: nothing else in its row can be pressed, so a gamepad stops on the row
		local function bindSlider(o: SliderOptions, ui: Builder.Slider, show_: (value: number) -> string, ownsRow: boolean): Element<number>
			local increment = o.Increment or 1
			local presets = o.Presets or {}
			local lights: { (lit: boolean) -> () } = {}
			for index, chip in ui.Presets do
				lights[index] = hoverBox(chip)
			end
			local editing = false
			local function clean(raw: any): number?
				return Config.CleanNumber(raw, o.Min, o.Max, increment)
			end
			local function paint(value: number)
				paintBar(ui.Bar, (value - o.Min) / (o.Max - o.Min))
				-- Plain while it is edited: "1.5k" or "50%" can't be read back
				ui.Value.Text = if editing then tostring(value) else show_(value)
				for index, light in lights do
					light(presets[index] == value)
				end
			end
			local element = bind(o.Name, o.Default or o.Min, o.Flag, o.Callback, clean, paint)
			local function pick(value: number)
				local before = element:Get()
				element:Set(value)
				if o.Picked and element:Get() ~= before then
					o.Picked()
				end
			end
			local waiting: number? = nil -- Live = false: where the slider is while it is held
			local function apply()
				if waiting then
					pick(waiting)
					waiting = nil
				end
			end
			local function moveTo(raw: number)
				local value = clean(raw) :: number
				if value ~= (waiting or element:Get()) then
					sounds.Play("Slide")
				end
				if o.Live == false then
					waiting = value
					paint(value)
				else
					element:Set(value)
				end
			end
			dragBar(ui.Bar, function(alpha)
				moveTo(o.Min + alpha * (o.Max - o.Min))
			end, apply)
			pad.Add({
				object = if ownsRow then ui.Row else ui.Bar.Hit,
				press = function() -- to type the number
					ui.Value:CaptureFocus()
				end,
				adjust = function(by)
					moveTo((waiting or element:Get()) + by * padStep(o :: any))
				end,
				release = apply,
			})
			for index, chip in ui.Presets do
				onPress(chip, function()
					element:Set(presets[index])
				end)
			end
			ui.Value.Focused:Connect(function()
				editing = true
				paint(element:Get())
			end)
			ui.Value.FocusLost:Connect(function()
				editing = false
				local typed = string.match(ui.Value.Text, "-?%d*%.?%d+")
				pick(tonumber(typed) or element:Get())
			end)
			hoverBox(ui.Value)
			return element
		end

		-- The text for its tooltip
		local function keyHelp(panel: boolean): string
			local takes = if panel then "a key combination." else "a key combination or a mouse button. For the left one, click the box again."
			local text = `Click, then press {takes} Backspace clears it.`
			if gamepad then
				text ..= " While you use a gamepad, this is its button instead: one, or several pressed together. The VR controllers have their own."
				text ..= if panel then " A button the panel uses, such as A or the D-pad, only works together with another." else " Y or Triangle removes it."
			end
			return text
		end
		-- One box for all three: the VR controllers' buttons with a headset, the gamepad's while one is used, else the key.
		-- short: there is only room for a word
		local function bindKey(o: KeybindOptions, ui: Builder.Key, short: boolean): Keybind
			local lightKey = hoverBox(ui.Button)
			local panel = o.Panel
			local drawKeys = icons.Row(ui.Pictures, Theme.Size.HintPicture)
			local recording = false
			local key: Element<string>
			local padElement: Element<string>?, vrElement: Element<string>? = nil, nil
			local function buttons(): Element<string>?
				return if VR.On() and vrElement then vrElement else padElement
			end
			local function paint()
				if not key then
					return -- they are still being made
				end
				local onPad, used = pad.Active() or VR.On(), buttons()
				local padText = if used then used:Get() else ""
				local combo = if not onPad then key:Get() elseif panel then VR.PadToggle(padText) else padText
				local pictures = not recording and drawKeys({ { keys = string.gsub(combo, "%+", " + ") } })
				ui.Pictures.Visible = pictures
				if not recording then
					ui.Button.Text = if pictures then "" elseif onPad then icons.Say(combo) else combo
				end
			end
			table.insert(padPainters, paint)
			local function cleanPad(raw: any): string?
				return Config.CleanPadKey(raw, panel == nil)
			end
			if gamepad then
				padElement = bind(
					`{o.Name} (gamepad)`,
					(if panel then panel.Default else o.Pad or "None") :: string,
					if panel then panel.Flag elseif o.Flag then `{o.Flag}.pad` else nil,
					if panel then panel.Callback else nil,
					cleanPad,
					paint
				)
				-- The panel's are saved apart for VR already, see useOwn
				if not panel and not (o.Flag and isPanels(o.Flag)) then
					vrElement = bind(`{o.Name} (VR)`, (o.VR or o.Pad or "None") :: string, if o.Flag then `{o.Flag}.vr` else nil, nil, cleanPad, paint)
				end
			end
			key = bind(o.Name, (o.Default or "None") :: string, o.Flag, o.Callback, if panel then Config.CleanKey else Config.CleanShortcut, paint)
			paint()
			onPress(ui.Button, function()
				if keys.RecordClick() then
					return
				end
				keys.StopRecording(nil)
				local used = if pad.Active() or VR.On() then buttons() else nil
				local target = used or key
				recording = true
				paint()
				ui.Button.Text = if short then "Press…" elseif used then "Press buttons…" else "Press a key…" -- Backspace clears it
				lightKey(true)
				keys.Record(if used then "Pad" elseif panel then "Keys" else nil, ui.Button, function(combo: string?)
					lightKey(false)
					recording = false
					target:Set(combo or target:Get())
					drawHints()
				end)
				drawHints()
			end)
			if padElement and not panel then -- without the panel's own, a gamepad couldn't open it any more
				seconds[ui.Button] = function(): Keys.Second?
					local used = buttons() :: Element<string>
					if recording or used:Get() == "None" then
						return nil
					end
					return {
						does = "Remove",
						run = function()
							sounds.Play("Click")
							used:Set("None")
							drawHints()
						end,
					}
				end
			end
			local held: { Keys.Key }? = nil
			if not panel then
				keys.Add({
					get = function()
						return key:Get()
					end,
					getPad = function()
						local used = buttons()
						return if used then used:Get() else "None"
					end,
					press = function(down: { Keys.Key })
						if not isOff(o.Disabled) then
							held = down
							if o.Pressed then
								call(`Pressed of "{o.Name}"`, o.Pressed)
							end
						end
					end,
					release = function(released: Keys.Key?)
						if held and (released == nil or table.find(held, released :: any)) then
							held = nil
							if o.Released then
								call(`Released of "{o.Name}"`, o.Released)
							end
						end
					end,
				})
			end
			return {
				Get = key.Get,
				Set = key.Set,
				IsHeld = function(_: any): boolean
					return held ~= nil and not isOff(o.Disabled)
				end,
			}
		end

		local tab: Controls = {
			AddToggle = function(_: any, o: ToggleOptions)
				local shortcut = o.Shortcut
				local ui = Builder.Toggle(o.Name, shortcut ~= nil)
				mount(ui.Row, o)
				local inset = (Theme.Size.Switch.Y - Theme.Size.Knob) / 2
				local onX = Theme.Size.Switch.X - Theme.Size.Knob - inset
				local element = bind(o.Name, o.Default == true, o.Flag, o.Callback, Config.CleanBoolean, function(on: boolean)
					put(ui.Track, "BackgroundColor3", if on then "Accent" else "Track", Theme.Tween.Hover)
					tween(ui.Knob, Theme.Tween.Hover, {
						Position = UDim2.new(0, if on then onX else inset, 0.5, 0),
						BackgroundColor3 = if on then color.OnAccent else color.Text,
					})
				end)
				onPress(ui.Switch, function()
					sounds.Play(if element:Get() then "Off" else "On")
					element:Set(not element:Get())
				end)
				if shortcut and ui.Key then
					bindKey({
						Name = `{o.Name} (shortcut)`,
						Default = shortcut.Default,
						Pad = shortcut.Pad,
						VR = shortcut.VR,
						Flag = shortcut.Flag or (if o.Flag then `{o.Flag}.key` else nil),
						Callback = shortcut.Callback,
						Disabled = o.Disabled,
						Pressed = function()
							element:Set(not element:Get())
						end,
					}, ui.Key, true)
					tip(ui.Key.Button, `A shortcut for this switch. {keyHelp(false)}`)
				end
				hoverRow(ui.Row)
				return element
			end,

			AddSlider = function(_: any, o: SliderOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local show_ = numberText(o.Name, o.Format, o.Suffix)
				local presets = o.Presets or {}
				local texts: { string } = {}
				for index, preset in presets do
					texts[index] = show_(preset)
				end
				local ui = Builder.Slider(o.Name, texts)
				mount(ui.Row, o)
				local element = bindSlider(o, ui, show_, #presets == 0)
				hoverRow(ui.Row)
				return element
			end,

			AddRangeSlider = function(_: any, o: RangeOptions)
				assert(o.Max > o.Min, `DrawerUI: "{o.Name}" needs Max above Min`)
				local increment = o.Increment or 1
				local show_ = numberText(o.Name, o.Format, o.Suffix)
				local ui = Builder.Range(o.Name)
				mount(ui.Row, o)
				local editing = { false, false }
				local active = 1 -- the end a gamepad changes
				local function alphaOf(value: number): number
					return (value - o.Min) / (o.Max - o.Min)
				end
				local function clean(raw: any): number?
					return Config.CleanNumber(raw, o.Min, o.Max, increment)
				end
				local function paint(range: { number })
					local low, high = alphaOf(range[1]), alphaOf(range[2])
					ui.Bar.Fill.Position, ui.Bar.Fill.Size = UDim2.fromScale(low, 0), UDim2.fromScale(high - low, 1)
					for index, thumb in ui.Thumbs do
						thumb.Position = UDim2.fromScale(alphaOf(range[index]), 0.5)
						thumb.BackgroundTransparency = if pad.Active() and index ~= active then 0.6 else 0
						ui.Values[index].Text = if editing[index] then tostring(range[index]) else show_(range[index])
					end
				end
				local element = bind(o.Name, o.Default or { o.Min, o.Max }, o.Flag, o.Callback, function(raw: any): { number }?
					return Config.CleanRange(raw, o.Min, o.Max, increment)
				end, paint)
				local waiting: { number }? = nil -- Live = false: where it is while it is held
				local function current(): { number }
					return waiting or element:Get()
				end
				local function repaint()
					paint(current())
				end
				table.insert(padPainters, repaint)
				local function apply()
					if waiting then
						element:Set(waiting)
						waiting = nil
					end
				end
				-- One end stops at the other
				local function moveEnd(index: number, value: number)
					local range = table.clone(current())
					range[index] = if index == 1 then math.min(value, range[2]) else math.max(value, range[1])
					if range[index] ~= current()[index] then
						sounds.Play("Slide")
					end
					if o.Live == false then
						waiting = range
						paint(range)
					else
						element:Set(range)
					end
				end
				local grabbed: number? = nil
				dragBar(ui.Bar, function(alpha)
					local value = clean(o.Min + alpha * (o.Max - o.Min)) :: number
					local low, high = current()[1], current()[2]
					local index = grabbed
					if not index then
						if low == high then
							if value == low then
								return -- on top of each other: which one it is shows when it moves
							end
							index = if value < low then 1 else 2
						else
							index = if alpha - alphaOf(low) <= alphaOf(high) - alpha then 1 else 2
						end
						grabbed, active = index, index :: number
					end
					moveEnd(index :: number, value)
				end, function()
					grabbed = nil
					apply()
				end)
				pad.Add({
					object = ui.Row,
					press = function()
						sounds.Play("Click")
						apply()
						active = 3 - active
						repaint()
					end,
					adjust = function(by)
						moveEnd(active, clean(current()[active] + by * padStep(o :: any)) :: number)
					end,
					release = apply,
				})
				for index, box in ui.Values do
					box.Focused:Connect(function()
						editing[index] = true
						repaint()
					end)
					box.FocusLost:Connect(function()
						editing[index] = false
						local typed = tonumber((string.match(box.Text, "-?%d*%.?%d+")))
						moveEnd(index, clean(typed) or current()[index])
						apply()
						repaint()
					end)
					hoverBox(box)
				end
				if gamepad and not o.Info then
					tip(ui.Row, "On a gamepad, A switches between the two ends.")
				end
				hoverRow(ui.Row)
				return element
			end,

			AddColorPicker = function(_: any, o: ColorOptions)
				local ui = Builder.Color(o.Name)
				mount(ui.Row, o)
				local element: Element<Color3>
				local current = o.Default or look.Accent
				local paint = bindPicker(ui.Picker, ui.Value, function()
					return current
				end, function(value)
					element:Set(value)
				end)
				element = bind(o.Name, current, o.Flag, o.Callback, Config.CleanColor, function(value: Color3)
					current = value
					paint()
					ui.Swatch.BackgroundColor3 = value
				end)
				onPress(ui.Swatch, function()
					ui.Picker.Visible = not ui.Picker.Visible
				end)
				hoverRow(ui.Row)
				return element
			end,

			AddPalette = function(_: any, o: PaletteOptions)
				local ui = Builder.Palette(o.Name)
				mount(ui.Row, o)
				local max = o.Max or 12
				local element: Element<{ Color3 }>
				local colors: { Color3 } = {}
				local swatches: { TextButton } = {}
				local open: number? = nil -- the swatch being edited
				local paintPicker: () -> ()
				local function remove(index: number)
					local new = table.clone(colors)
					table.remove(new, index)
					open = nil
					element:Set(new)
				end
				local function paint()
					while #swatches > #colors do
						(table.remove(swatches) :: TextButton):Destroy()
					end
					while #swatches < #colors do
						local index = #swatches + 1
						local swatch, delete = Builder.Swatch()
						swatch.LayoutOrder = index
						swatch.Parent = ui.Swatches
						skin(swatch)
						table.insert(swatches, swatch)
						onPress(swatch, function()
							open = if open == index then nil else index
							paint()
						end)
						onHover(swatch, function(over)
							delete.Visible = over
						end)
						delete.Activated:Connect(function()
							sounds.Play("Click")
							remove(index)
						end)
					end
					if open and open > #colors then
						open = nil
					end
					for index, swatch in swatches do
						swatch.BackgroundColor3 = colors[index]
						put(swatch:FindFirstChildOfClass("UIStroke"), "Color", if index == open then "Accent" else "Border")
					end
					ui.Add.Visible = #colors < max
					ui.Picker.Visible = open ~= nil
					if open then
						paintPicker()
					end
				end
				paintPicker = bindPicker(ui.Picker, ui.Value, function()
					return colors[open or 1] or Color3.new()
				end, function(value)
					local new = table.clone(colors)
					new[open or 1] = value
					element:Set(new)
				end)
				element = bind(o.Name, o.Default or {}, o.Flag, o.Callback, function(raw: any): { Color3 }?
					return Config.CleanColors(raw, max)
				end, function(value: { Color3 })
					colors = value
					paint()
				end)
				onPress(ui.Add, function()
					local new = table.clone(colors)
					table.insert(new, new[#new] or look.Accent)
					open = #new
					element:Set(new)
				end)
				onPress(ui.Remove, function()
					remove(open or #colors)
				end)
				hoverBox(ui.Add)
				hoverBox(ui.Remove)
				hoverRow(ui.Row)
				return element
			end,

			AddKeybind = function(_: any, o: KeybindOptions)
				local row, ui = Builder.Keybind(o.Name)
				mount(row, o)
				local element = bindKey(o, ui, false)
				if not o.Info then
					tip(row, keyHelp(o.Panel ~= nil))
				end
				hoverRow(row)
				return element
			end,

			AddDropdown = function(_: any, o: DropdownOptions)
				local choices = Config.Choices(o.Options, o.Placeholder)
				assert(#choices > 0, `DrawerUI: "{o.Name}" has no Options`)
				local current = 1
				local ui = Builder.Dropdown(o.Name, o.Slider ~= nil)
				local preview = o.Preview
				-- on: what a gamepad can be on for it
				local function addPreview(speaker: TextButton, on: { GuiObject }, value: () -> any)
					local function run()
						if preview then
							preview(value())
						end
					end
					speaker.Activated:Connect(run)
					hoverBox(speaker)
					for _, object in on do
						seconds[object] = function(): Keys.Second?
							return { does = "Play sound", run = run }
						end
					end
				end
				if ui.Label then
					longText.Watch(ui.Label, ui.Row)
				end
				if ui.Slider and ui.Speaker then
					addPreview(ui.Speaker, { ui.Button, ui.Slider.Bar.Hit }, function()
						return choices[current].value
					end)
				end
				mount(ui.Row, o)
				local side = o.Slider
				local slider = if side and ui.Slider then bindSlider(side, ui.Slider, numberText(side.Name, side.Format, side.Suffix), false) else nil
				local buttons: { TextButton } = {}
				local lights: { (lit: boolean) -> () } = {}
				local function paintButton()
					ui.Button.Text = `{choices[current].text}  {if ui.Menu.Visible then "▲" else "▼"}`
				end
				local function clean(raw: any): any
					if o.Stays and Config.CleanChoice(raw, choices) == nil and o.Stays(raw) then
						table.insert(choices, { value = raw, text = tostring(raw) })
					end
					return Config.CleanChoice(raw, choices)
				end
				local first = if o.Default == nil then choices[1].value else o.Default
				local element = bind(o.Name, first, o.Flag, o.Callback, clean, function(value: any)
					for index, choice in choices do
						if choice.value == value then
							current = index
						end
					end
					paintButton()
					for index, light in lights do
						light(index == current)
					end
				end)
				local setMenu: (visible: boolean) -> ()
				-- Only made once the menu is open: most never are. Buttons are reused, and the ones left over are hidden.
				local function drawOptions()
					if not ui.Menu.Visible then
						return
					end
					for index = #buttons + 1, #choices do
						local button = Builder.Option(choices[index].text)
						button.LayoutOrder = index
						if preview then
							addPreview(Builder.Speaker(button), { button }, function()
								return choices[index].value
							end)
						end
						button.Parent = ui.Menu
						skin(button)
						buttons[index], lights[index] = button, hoverBox(button)
						onPress(button, function()
							element:Set(choices[index].value)
							setMenu(false)
							if o.Picked then
								o.Picked()
							end
						end, nil, buttons[index - 1] or ui.Button) -- so that a gamepad is back on the dropdown when they close
					end
					for index, button in buttons do
						local choice = choices[index]
						button.Visible = choice ~= nil
						button.Text = if choice then choice.text else ""
						button.Name = button.Text
						lights[index](index == current)
					end
				end
				function setMenu(visible)
					ui.Menu.Visible = visible
					drawOptions()
					paintButton()
				end
				onPress(ui.Button, function()
					setMenu(not ui.Menu.Visible)
				end, function(by) -- left and right on a gamepad: the option before or after
					sounds.Play("Slide")
					element:Set(choices[(current - 1 + by) % #choices + 1].value)
					if o.Picked then
						o.Picked()
					end
				end)
				hoverBox(ui.Button)
				hoverRow(ui.Row)
				return {
					Get = element.Get,
					Set = element.Set,
					Slider = slider,
					SetOptions = function(_: any, new: { any }, value: any?)
						local newChoices = Config.Choices(new, o.Placeholder)
						assert(#newChoices > 0, `DrawerUI: "{o.Name}" has no Options`)
						choices = newChoices
						local wanted = value
						if wanted == nil then
							-- What was saved may not have been an option until now
							local kept = if o.Flag then valuesFor(o.Flag)[o.Flag] else nil
							wanted = if clean(kept) == nil then element:Get() else kept
						end
						element:Set(if clean(wanted) == nil then choices[1].value else wanted)
						drawOptions()
					end,
				}
			end,

			AddSound = function(self: any, o: SoundOptions): Sound
				local default = tostring(o.Default or "Ping")
				assert(Sounds.IsSound(default), `DrawerUI: the Default of "{o.Name}" is a sound's name, ID or file, not "{default}"`)
				local name = `{o.Flag or o.Name} {#sounds.Lists}` -- two without a Flag can have the same Name
				local dropdown: Dropdown
				local function current(): string
					return Sounds.Usable(dropdown:Get(), default)
				end
				local function volume(): number
					return (dropdown.Slider :: Element<number>):Get()
				end
				local function prepare()
					sounds.Script.Prepare(name, current())
				end
				local function notLoaded()
					messages.Toast(Sounds.NotLoaded(o.Name), "Warn")
				end
				local function preview()
					sounds.Script.Preview(name, current, volume(), notLoaded)
				end
				local function optionsFrom(choices: { any }): { any }
					local list = table.clone(choices)
					table.insert(list, 1, { "", `Default - {Sounds.Usable("", default)}` })
					return list
				end
				dropdown = self:AddDropdown({
					Name = o.Name,
					Options = optionsFrom((Sounds.Choices(soundSettings.OwnSounds, soundSettings.SoundPack))),
					Stays = Sounds.Stays,
					Picked = preview,
					Preview = function(value: string)
						-- With a player of its own: this one's keeps the picked sound loaded
						sounds.Script.Preview("Preview", function()
							return Sounds.Usable(value, default)
						end, volume(), notLoaded)
					end,
					Slider = {
						Name = `{o.Name}: volume`,
						Min = 0,
						Max = Sounds.MaxVolume,
						Increment = 5,
						Suffix = "%",
						Default = o.Volume or 100,
						Live = false,
						Picked = preview,
						Flag = if o.Flag then `{o.Flag}.volume` else nil,
					},
					Flag = o.Flag,
					Callback = function(value: string)
						prepare()
						if o.Callback then
							o.Callback(value)
						end
					end,
					Disabled = o.Disabled,
					Hidden = o.Hidden,
					Info = o.Info,
				})
				prepare()
				table.insert(sounds.Lists, function(choices)
					dropdown:SetOptions(optionsFrom(choices))
				end)
				return {
					Get = dropdown.Get,
					Set = dropdown.Set,
					Play = function(_: any)
						if not destroyed and not isOff(o.Disabled) then
							sounds.Script.Play(name, current(), volume())
						end
					end,
				}
			end,

			AddMultiDropdown = function(_: any, o: MultiOptions)
				local choices = Config.Choices(o.Options, nil)
				local texts: { string } = {}
				for index, choice in choices do
					texts[index] = choice.text
				end
				local ui = Builder.Chips(o.Name, texts)
				mount(ui.Row, o)
				local lights: { (lit: boolean) -> () } = {}
				for index, chip in ui.Options do
					lights[index] = hoverBox(chip)
				end
				local element = bind(o.Name, o.Default or {}, o.Flag, o.Callback, function(raw: any): { any }?
					return Config.CleanChoices(raw, choices)
				end, function(value: { any })
					for index, light in lights do
						light(table.find(value, choices[index].value) ~= nil)
					end
				end)
				for index, chip in ui.Options do
					onPress(chip, function()
						local picked = table.clone(element:Get())
						local value = choices[index].value
						local at = table.find(picked, value)
						if at then
							table.remove(picked, at)
						else
							table.insert(picked, value)
						end
						element:Set(picked)
					end)
				end
				hoverRow(ui.Row)
				return element
			end,

			AddTextbox = function(_: any, o: TextboxOptions)
				local ui = Builder.Textbox(o.Name, o.Placeholder, o.Rows or 1)
				if o.Code then
					ui.Box.Font = Theme.FontMono
				end
				mount(ui.Row, o)
				local element = bind(o.Name, o.Default or "", o.Flag, o.Callback, function(raw: any): string?
					return Config.CleanText(raw, o.MaxLength)
				end, function(value: string)
					if ui.Box.Text ~= value then
						ui.Box.Text = value
					end
				end)
				local function apply()
					if ui.Box.Text ~= element:Get() then
						element:Set(ui.Box.Text)
					end
				end
				if o.Live == false then
					ui.Box.FocusLost:Connect(apply)
				else
					ui.Box:GetPropertyChangedSignal("Text"):Connect(apply)
				end
				pad.Add({
					object = ui.Box,
					press = function()
						ui.Box:CaptureFocus()
					end,
				})
				hoverBox(ui.Box)
				hoverRow(ui.Row)
				return element
			end,

			-- The callback may yield: the button ignores presses until it returns, then shows ✅, or ❌ if it errored
			AddButton = function(_: any, o: ButtonOptions)
				local ui = Builder.Button(o.Name)
				mount(ui.Row, o)
				local busy, presses = false, 0
				onPress(ui.Button, function()
					if busy then
						return
					end
					busy = true -- also while it asks: a second press must not ask again
					if o.Confirm and not messages.Confirm(o.Confirm) then
						busy = false
						return
					end
					presses += 1
					local press = presses
					-- without animations, dots instead of a spinner
					local still = look.ReduceMotion or GuiService.ReducedMotionEnabled
					local spins = not still and not o.Progress
					ui.Mark.Text = if o.Progress then "0%" elseif still then "…" else ""
					ui.Fill.Size = UDim2.fromScale(0, 1)
					ui.Track.Visible = o.Progress == true
					ui.Spinner.Visible = spins
					local spinning: Tween? = nil
					if spins then
						local turning = TweenService:Create(
							ui.Spin,
							TweenInfo.new(0.7, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
							{ Rotation = 360 }
						)
						turning:Play()
						spinning = turning
					end
					local function progress(done: number)
						if not busy or press ~= presses or done ~= done then -- too late, or 0 / 0
							return
						end
						local part = math.clamp(done, 0, 1)
						ui.Mark.Text = `{math.floor(part * 100 + 1e-6)}%`
						tween(ui.Fill, Theme.Tween.Hover, { Size = UDim2.fromScale(part, 1) })
					end
					-- Only with Progress: a function that takes something else must not get it
					local ok, err = pcall(o.Callback :: any, if o.Progress then progress else nil)
					busy = false
					ui.Track.Visible = false
					ui.Spinner.Visible = false
					if spinning then
						spinning:Cancel()
					end
					if not ok then
						warn(`DrawerUI: "{o.Name}" failed: {err}`)
						messages.Toast(`{o.Name}: {err}`, "Error") -- also logs it
					end
					ui.Mark.Text = if ok then "✅" else "❌"
					refresh()
					task.wait(Theme.ResultTime)
					if press == presses then
						ui.Mark.Text = ""
					end
				end)
				hoverBox(ui.Button)
			end,

			AddLabel = function(_: any, text: string | () -> string, o: Common?)
				local label = Builder.Text()
				local fixed = ""
				if type(text) == "function" then
					local failed = failure("a label's text")
					local function update()
						label.Text = Config.TextOf(text, failed)
					end
					table.insert(refreshers, update)
					update()
				else
					fixed = text
					label.Text = text
				end
				mount(label, o or {}, fixed).plain = true
			end,

			AddBox = function(_: any, o: BoxOptions)
				local ui = Builder.Box(o.Name)
				mount(ui.Row, o)
				local text = o.Text
				if type(text) == "function" then
					local failed = failure(`the text of "{o.Name}"`)
					local function update()
						ui.Text.Text = Config.TextOf(text, failed)
					end
					table.insert(refreshers, update)
					update()
				else
					ui.Text.Text = text
				end
				-- As tall as its text, up to the height of the log. After that it scrolls.
				local function fit()
					local height = ui.Text.AbsoluteSize.Y / shell.Scale.Scale + Theme.Space.Small * 2
					ui.List.Size = UDim2.new(1, 0, 0, math.min(height, Theme.Size.Log))
				end
				ui.Text:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
				fit()
				if o.End then
					ui.List:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
						ui.List.CanvasPosition = Vector2.new(0, ui.List.AbsoluteCanvasSize.Y)
					end)
				end
				pad.Add({ object = ui.List, scroll = ui.List })
			end,

			AddLog = function(_: any)
				local ui = Builder.Log(log.About)
				mount(ui.Row, {}, "logs").plain = true
				log.View(ui)
			end,

			AddRow = function(_: any, o: Common?): Controls
				local row = Builder.Row()
				return controls(mounter(row, nil, mount(row, o or {}, "")))
			end,

			AddGroup = function(_: any, o: GroupOptions): Controls
				local refold = assert(fold, `DrawerUI: the group "{o.Name}" can't be in a row. Put the row in the group.`)
				local key, count = `{path}/{o.Name}`, 1
				while groups[key] do
					count += 1
					key = `{path}/{o.Name} {count}`
				end
				groups[key] = true
				local ui = Builder.Group(o.Name)
				if o.Info then
					ui.Label.Text ..= "  (i)"
				end
				local slot = mount(ui.Row, { Disabled = o.Disabled, Hidden = o.Hidden })
				local function isUnfolded(): boolean
					local kept = saved.sections[key]
					return if kept == nil then o.Open == true else kept
				end
				local slots: { Slot } = {}
				slot.slots = slots
				slot.group = function(all)
					local open = isUnfolded()
					ui.Arrow.Text = if query ~= "" then "" elseif open then "▽" else "▷"
					return foldSlots(slots, query ~= "" or open, all)
				end
				refold()
				onPress(ui.Heading, function()
					if query == "" then -- the search unfolds it anyway
						saved.sections[key] = not isUnfolded()
						queueSave()
						refold()
					end
				end)
				hoverRow(ui.Heading)
				longText.Watch(ui.Label, ui.Heading)
				if o.Info then
					tip(ui.Heading, o.Info)
				end
				return controls(mounter(ui.Body, { slots = slots, fold = refold }, nil, slot), key, refold)
			end,
		}
		return tab
	end

	-- Controls added to the window itself. Its card shows once it has some.
	local topCard = Builder.Card("Top", "")
	local top = newSection("", topCard, function()
		return true
	end)
	local fold = top.fold
	top.fold = function()
		fold()
		topCard.Card.Visible = top.hit
		topCard.Pane.Visible = top.hit and columns()
	end
	local topMount = mounter(topCard.Card, top, nil)
	local topControls = controls(function(row, o, text)
		local slot = topMount(row, o, text)
		applyLayout() -- it may be the first one, which adds a pane
		return slot
	end, "", top.fold)

	local function firstLetter(name: string): string
		return string.sub(name, 1, utf8.offset(name, 2) :: number - 1)
	end
	-- shown: each time it may have come in sight. Also returns what puts other rows between its controls
	local function addTab(_: any, tabOptions: TabOptions, size: Vector2?, shown: (() -> ())?): (Tab, Mount)
		local name, icon = tabOptions.Name, tabOptions.Icon
		for _, other in tabs do
			assert(other.name ~= name, `DrawerUI: there is already a tab called "{name}"`)
		end
		local start: Builder.AppButton? = nil
		if tabOptions.App then
			local app = besides.AddApp(name, icon or firstLetter(name), size)
			start = app
			table.insert(paintApps, windowButton(app.Button, function()
				return besides.IsOpen(name)
			end, function()
				launch(name)
			end))
		elseif tabOptions.Side then
			besides.Use(tabOptions.Side, name)
		end
		local built = Builder.Tab(name)
		local ui = built.Section
		local card, pane = ui.Card, ui.Pane
		built.Button.LayoutOrder = #tabs + 1
		built.Button.Parent = shell.Tabs
		card.LayoutOrder = #tabs + 1
		pane.LayoutOrder = #tabs + 1
		skin(built.Button)

		-- A long list of sections can be collapsed one by one; pages, panes and search results can't
		local function collapses(): boolean
			return not layout.Pages and not columns() and query == "" and not beside(name)
		end
		local function expanded(): boolean
			local open = saved.sections[name]
			return not collapses() or (if open == nil then tabOptions.Open == true else open)
		end
		local section = newSection(name, ui, expanded)
		local function expand(open: boolean)
			sounds.Play("Click")
			saved.sections[name] = open
			queueSave()
			section.fold()
			ui.Arrow.Text = if not collapses() then "" elseif open then "▽" else "▷"
		end
		ui.Heading.Activated:Connect(function()
			if collapses() then
				expand(not expanded())
			end
		end)
		pad.Add({
			object = ui.Heading,
			enabled = collapses,
			press = function()
				expand(not expanded())
			end,
		})
		tip(built.Button, name)

		local hot = false
		local record: TabRecord
		local function paintTab()
			local cols = columns()
			local on = if cols then inView(pane) else currentTab == name
			local hit = query == "" or section.hit
			ui.Arrow.Text = if not collapses() then "" elseif expanded() then "▽" else "▷"
			built.Button.BackgroundTransparency = if (specs.Background or hasImage) and not (on or hot) then 1 else 0
			put(built.Button, "BackgroundColor3", if on or hot then "Hover" else "Background", Theme.Tween.Hover)
			local role = if on or hot then "Text" else "Muted"
			put(built.Button, "TextColor3", role, Theme.Tween.Hover)
			put(built.Caption, "TextColor3", role, Theme.Tween.Hover)
			if built.Picture:GetAttribute("ImageColor3") then -- it is tinted
				put(built.Picture, "ImageColor3", role, Theme.Tween.Hover)
			end
			built.Mark.BackgroundTransparency = if on then 0 else 1
			-- while searching, every section with a match shows
			local aside_ = beside(name) ~= nil
			built.Button.Visible = not aside_
			card.Visible = if query ~= "" then hit else on or cols or not layout.Pages or aside_
			pane.Visible = cols and hit and not aside_
			if shown and isOpen and card.Visible and (not aside_ or besides.IsOpen(name)) then
				shown()
			end
		end
		local function layoutTab(tabSize: Vector2, showName: boolean)
			local size, side = Theme.Size, layout.Tabs
			local letter = icon or firstLetter(name)
			built.Button.Size = UDim2.fromOffset(tabSize.X, tabSize.Y)
			local picture = icons.Tab(name, icon)
			built.Button.Text = if picture then "" elseif showName then (if icon then `{icon} {name}` else name) else letter
			built.Button.TextSize = if showName then Theme.TextSize.Small else Theme.TextSize.Icon
			built.Caption.Visible = picture ~= nil and showName
			local textSize = Theme.TextSize.Small
			local width = TextService:GetTextSize(name, textSize, built.Caption.Font, Vector2.new(1e4, 1e4)).X + 1
			built.Caption.Size = UDim2.fromOffset(math.min(width, tabSize.X - size.NamedPicture - 2 * Theme.Space.Small), textSize + 2)
			Icons.Show(built.Picture, picture, if showName then size.NamedPicture else size.TabPicture, "Muted")
			Icons.Show(built.HeadPicture, picture, size.NamedPicture, "Muted")
			skin(built.HeadPicture)
			if start then
				Icons.Show(start.Picture, picture, Theme.TextSize.Clock, "Text")
				start.Icon.Visible = picture == nil
				skin(start.Picture)
			end
			local indent = if picture then built.HeadPicture.Size.X.Offset + Theme.Space.Small else 0
			built.HeadPadding.PaddingLeft = UDim.new(0, Theme.Space.Row + indent)
			built.HeadPicture.Position = UDim2.new(0, -indent, 0.5, 0)
			ui.Heading.Text = if icon and not picture then `{icon}  {string.upper(name)}` else string.upper(name)
			-- the mark is on the tab's edge that faces out of the drawer; on a top bar, the one that faces the page
			local upright = sideBar()
			local far = if side == "Right" or side == "Top" then 1 else 0
			built.Mark.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
			built.Mark.Position = if upright then UDim2.fromScale(far, 0) else UDim2.fromScale(0, far)
			built.Mark.Size = if upright then UDim2.new(0, size.TabMark, 1, 0) else UDim2.new(1, 0, 0, size.TabMark)
		end
		onHover(built.Button, function(value)
			hot = value
			paintTab()
		end)
		longText.Watch(built.Button, built.Button)
		longText.Watch(built.Caption, built.Button)

		local function select()
			local other = currentTab ~= name or query ~= ""
			shell.Query.Text = ""
			search("")
			light(name)
			if not following then
				reveal(shell.Tabs, built.Button, if sideBar() then Vector2.yAxis else Vector2.xAxis)
			end
			if columns() then
				reveal(scroll, pane, Vector2.xAxis)
				put(ui.Stroke, "Color", "Accent")
				put(ui.Stroke, "Color", "Border", Theme.Tween.Flash)
				return
			end
			if layout.Pages then
				if other then
					scroll.CanvasPosition = Vector2.zero
					if not hasImage then -- it would blink
						shell.Cover.BackgroundTransparency = 0
						tween(shell.Cover, Theme.Tween.Fade, { BackgroundTransparency = 1 })
					end
				end
				return
			end
			expand(true)
			jumping = true
			local y = scroll.CanvasPosition.Y + card.AbsolutePosition.Y - scroll.AbsolutePosition.Y - Theme.Space.Page
			tween(scroll, Theme.Tween.Slide, { CanvasPosition = Vector2.new(0, math.max(0, y)) }).Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					jumping = false
				end
			end)
		end
		local function selectByUser()
			select()
			sounds.Play("Tab")
			saved.page = name
			queueSave()
		end
		record = {
			name = name,
			select = selectByUser,
			paint = paintTab,
			layout = layoutTab,
			card = card,
			pane = pane,
		}
		table.insert(tabs, record)
		table.insert(painters, paintTab)
		onPress(built.Button, selectByUser)
		if not currentTab or saved.page == name then
			light(name)
		end
		applyLayout() -- the bar shows from the second tab on

		local mount = mounter(card, section, nil)
		return controls(mount, name, section.fold), mount
	end

	-- --- built-in tabs ---
	local overlayList: { Overlays.Look } = {}
	local showInTab: ((overlay: Overlays.Look) -> ())? = nil
	local function addOverlay(overlay: Overlays.Look)
		table.insert(overlayList, overlay)
		if showInTab then
			showInTab(overlay)
		end
	end
	table.insert(painters, function() -- another theme has other colors
		if overlays.Changed then
			overlays.Changed()
		end
	end)

	for name, add in topControls :: any do
		window[name] = add
	end
	window.Gui = screenGui
	window.AddTab = function(_: any, tabOptions: TabOptions)
		return (addTab(nil, tabOptions))
	end
	window.AddFavoritesTab = function()
		local tab = addTab(nil, { Name = "Favorites", Icon = "⭐", Open = true })
		local section = sections[#sections]
		favorites.Use(section)
		if currentTab == section.name and saved.page ~= section.name and next(saved.favorites) == nil then
			currentTab = nil -- nothing to see yet: start on the next tab
		end
		-- a function, so that the search doesn't find it
		tab:AddLabel(function()
			local onPad = if gamepad then ` With a gamepad, press {icons.Say("ButtonX")} on it.` else ""
			return `No favorites yet. Put the mouse on a control or a group in another tab, and click the ⭐ at its left edge.{onPad}`
		end, {
			Hidden = function()
				return favorites.Any()
			end,
		})
	end
	local function refreshLater() -- what runs can go on after the window is gone
		if not destroyed then
			refresh()
		end
	end
	local shownRunner: BuiltinTabs.Runner? = nil
	local function runner(): BuiltinTabs.Runner
		if shownRunner then
			return shownRunner
		end
		local own = Scripts.New({
			gui = gui,
			layer = board.Layer,
			again = board.Again,
			aim = function(way)
				return (board.Aim(way))
			end,
			place = function(object, point)
				place(object, point)
			end,
			dress = function(ui, way, hide)
				local function paint()
					skin(ui.Frame)
					skin(ui.Mover)
				end
				paint()
				table.insert(painters, paint)
				ui.Frame.Destroying:Connect(function()
					table.remove(painters, table.find(painters, paint))
				end)
				windowButton(ui.Close, function()
					return false
				end, hide)
				draggable(ui.Frame:FindFirstChild("Header") :: GuiObject, ui.Frame, function()
					return not board.Floats()
				end, function() end)
				newMover(ui.Mover, ui.MoverLine, way)
			end,
			changed = refreshLater,
		})
		local new = BuiltinTabs.Runner(refreshLater, messages.Toast, own, look)
		scripts, shownRunner = own, new
		return new
	end
	window.AddExecutorTab = function()
		BuiltinTabs.Executor(addTab(nil, { Name = "Executor", Icon = "⌨", App = true }), refreshLater, messages.Toast, runner(), look)
	end
	window.AddScriptHubTab = function()
		local start: (() -> ())? = nil
		local runs = runner()
		local tab, mount = addTab(nil, { Name = "Script hub", Icon = "🎮", App = true }, nil, function()
			if start then
				start()
			end
		end)
		start = Hub.Tab(tab, {
			mount = function(row)
				mount(row, {}, "scripts").plain = true
			end,
			press = function(button, run)
				onPress(button, run)
			end,
			hoverBox = function(button)
				hoverBox(button)
			end,
			watch = longText.Watch,
			confirm = messages.Confirm,
			toast = messages.Toast,
			refresh = refreshLater,
			run = runs.Run,
			saved = function()
				runs.Saved()
			end,
			destroyed = function()
				return destroyed
			end,
		})
		for _, record in tabs do
			record.paint() -- the panel may be open on it already
		end
	end
	window.AddApp = function(_: any, appOptions: AppOptions)
		local name, shape = appOptions.Name, appOptions.Shape or Vector2.new(16, 9)
		assert(not app, "DrawerUI: this window has an app already")
		local ratio = shape.X / shape.Y
		local tab = addTab(nil, { Name = name, Icon = appOptions.Icon, App = true }, appSize(ratio))
		local ui = appOptions.New({
			press = function(button, run, adjust)
				onPress(button, run, adjust, nil, true)
			end,
			onHover = onHover,
			isPress = isPress,
			startDrag = startDrag,
			at = at,
			focus = function(within)
				if pad.Active() and appWindow() then
					pad.Focus(within)
				end
			end,
			covered = covered,
			toast = function(message: string, level: string?, seconds: number?)
				if not destroyed then
					local effect = if level == "Warn" then "Error" elseif level == nil or level == "Info" then "Message" else level
					local show = if app and app.ui.Sound and app.ui.Sound(effect) then messages.Show else messages.Toast
					show(message, level, seconds)
				end
			end,
			tween = tween,
			still = function()
				return look.ReduceMotion or GuiService.ReducedMotionEnabled
			end,
			shown = function()
				return isOpen and (appWindow() ~= nil or appBeside())
			end,
		})
		local own = Builder.Window(name)
		app = { name = name, ui = ui, window = own, shape = ratio, open = false, started = false }
		skin(own.Frame)
		watchMouse(own.Frame)
		windowButton(own.Close, function()
			return false
		end, function()
			(app :: any).open = false
			placeApp()
		end)
		local function keepSpot()
			spots().app = { x = own.Frame.Position.X.Offset, y = own.Frame.Position.Y.Offset, width = own.Frame.Size.X.Offset }
			queueSave()
		end
		draggable(own.Frame:FindFirstChild("Header") :: GuiObject, own.Frame, function()
			return true
		end, keepSpot)
		own.Corner.InputBegan:Connect(function(input)
			if isPress(input) then
				local from, start = at(input), own.Frame.Size.X.Offset
				startDrag(input, function(position)
					keepSpot();
					(spots().app :: Config.AppSpot).width = start + math.max(position.X - from.X, (position.Y - from.Y) * ratio)
					placeApp()
				end, keepSpot)
			end
		end)
		placeApp()
		return tab, openApp
	end
	window.AddLogsTab = function()
		addTab(nil, { Name = "Logs", Icon = "📜" }):AddLog()
	end
	window.AddOverlaysTab = function()
		local tab = addTab(nil, { Name = "Overlays", Icon = "📊" })
		local add = BuiltinTabs.Overlays(tab, look, defaultLook, overlays, pad.Active, arrange, function()
			saved.vrOverlays[tostring(game.GameId)] = look.VROverlays
			queueSave()
			overlays.Layout()
		end, placeOf, function(name, way)
			saved.vrOverlays[`{game.GameId}/{name}`], saved.vrOverlays[`/{name}`] = way, way
			queueSave()
			overlays.Layout()
		end, messages.Toast)
		for _, overlay in overlayList do
			add(overlay)
		end
		showInTab = add
	end
	window.AddOverlay = function(_: any, overlayOptions: Overlays.Options)
		addOverlay(overlays.Add(overlayOptions))
	end
	window.AddPerformanceOverlay = function(_: any, first: Overlays.First?)
		addOverlay(overlays.AddPerformance(first))
	end
	window.Toast = function(_: any, message: string, level: string?, seconds: number?)
		messages.Toast(tostring(message), level, seconds)
	end
	window.Log = function(_: any, message: string, level: string?)
		log.Write(tostring(message), level)
	end
	window.ClearLog = log.Clear
	window.Confirm = function(_: any, question: string): boolean
		messages.Cancel()
		-- The open panel is what frees the mouse and listens to a gamepad
		local was = isOpen
		show(true)
		local yes = messages.Confirm(question)
		if not was then
			show(false)
		end
		return yes
	end
	window.SetStatus = function(_: any, text: string?)
		local had = status ~= ""
		status = text or ""
		if had == (status ~= "") then
			shell.Status.Text = status
		else
			applyLayout() -- the header gets taller or smaller
		end
	end
	local function recordOf(flag: string): Profiles.Record
		return assert(records[flag], `DrawerUI: no control has the Flag "{flag}"`)
	end
	window.Get = function(_: any, flag: string): any
		return recordOf(flag).get()
	end
	window.Set = function(_: any, flag: string, value: any)
		recordOf(flag).set(value)
	end
	profiles = Profiles.New({
		title = title,
		saved = saved,
		records = records,
		isPanels = isPanels,
		together = together,
		changed = function()
			queueSave()
			refresh()
		end,
	})
	window.GetProfile = profiles.Current
	window.GetProfiles = profiles.List
	window.SetProfile = function(_: any, name: string)
		profiles.Switch(name)
	end
	window.CreateProfile = function(_: any, name: string)
		profiles.Create(name)
	end
	window.RenameProfile = function(_: any, name: string)
		profiles.Rename(name)
	end
	window.DeleteProfile = function(_: any, name: string)
		profiles.Delete(name)
	end
	window.AddProfilesTab = function()
		BuiltinTabs.Profiles(addTab(nil, { Name = "Profiles", Icon = "👤" }), profiles, messages.Toast)
	end
	window.AddSoundsTab = function()
		BuiltinTabs.Sounds(addTab(nil, { Name = "Sounds", Icon = "🔊" }), soundSettings, defaultSounds, sounds, function(flag)
			if mine.values[flag] ~= nil then
				mine.values[flag] = nil
				queueSave()
			end
		end, messages.Toast)
	end
	window.Refresh = refresh
	window.Columns = columns
	local function importSettings(data: any): number
		local values = if type(data) == "table" then data.values or data else nil
		assert(type(values) == "table" and #values == 0, "not a settings export")
		local applied = 0
		together(function()
			for flag, record in records do
				if values[flag] ~= nil and record.set(values[flag]) then -- anything that doesn't fit is ignored
					applied += 1
				end
			end
		end)
		return applied
	end
	window.ImportSettings = function(_: any, data: any): number
		return importSettings(data)
	end
	local function resetPosition()
		local at = spots()
		at.window, at.handle, at.app, mine.full = nil, nil, nil, false
		if VR.On() then
			board.Home()
			board.Reset(VR.Bar)
			board.Reset(VR.Panel)
			for _, side in sides() do
				board.Reset(side.way)
			end
			board.Reset(VR.Keyboard)
		end
		setSize("Width", defaultLayout.Width)
		setSize("Height", defaultLayout.Height)
		overlays.All.resetPosition()
		queueSave()
		applyLayout()
	end
	window.ResetPosition = resetPosition
	window.AddLayoutTab = function()
		BuiltinTabs.Layout(addTab(nil, { Name = "Layout", Icon = "🧩" }), layout, defaultLayout, applyLayout, columns)
	end
	window.AddSettingsTab = function()
		BuiltinTabs.Settings(addTab(nil, { Name = "Settings", Icon = "🛠" }), look, defaultLook, {
			Apply = function()
				if drag then
					applyLookSoon()
				else
					applyLook()
				end
			end,
			Reset = function()
				mine.minimized, mine.fade, mine.panes = false, false, nil
				table.clear(saved.sections)
				table.clear(saved.favorites)
				resetPosition()
				for key, value in defaultSounds do
					if key ~= "SoundPack" and key ~= "OwnSounds" then -- these two have more to do
						soundSettings[key] = value -- else the Sounds tab would play what changes
					end
				end
				together(function()
					for _, record in records do
						record.set(record.default)
					end
				end)
				mine.values.uiMode = nil -- see usualMode
				if VR.On() then
					table.clear(saved.worn)
					table.clear(saved.vrOverlays) -- in all games. After its control, which adds this one
				end
				overlays.Reset()
				queueSave()
				applyLook()
			end,
			SaveTheme = function(keys)
				local values: { [string]: any } = {}
				for _, key in keys do
					values[key] = Config.Encode((look :: any)[key])
				end
				return values
			end,
			LoadTheme = function(keys, values)
				together(function()
					for _, key in keys do
						local record = recordOf(`ui{key}`)
						if values[key] == nil or not record.set(values[key]) then -- saved by another version, or damaged
							record.set(record.default)
						end
						(look :: any)[key] = record.get() -- before the controls' own callbacks, so that it is applied once
					end
				end)
				applyLook()
			end,
			ReloadImage = function()
				shownImage = ""
				applyLook()
			end,
			ReloadIcons = icons.Reload,
			Chat = keyboard.Chat,
		}, gamepad, options.AutoLoad ~= nil, soundSettings, defaultSounds, messages.Toast)
	end
	window.Open = function()
		show(true)
	end
	window.Close = function()
		show(false)
	end
	window.Toggle = function()
		show(not isOpen)
	end
	window.IsOpen = function()
		return isOpen
	end
	window.Destroy = destroy
	windows[title] = window

	screenGui.Parent = options.Parent or (if gethui then gethui() else CoreGui)
	applyLook()
	if if saved.open ~= nil then saved.open else options.Open == true then
		show(true)
	end
	return window :: Window
end

return DrawerUI
