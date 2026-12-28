--!strict
-- The Layout, Overlays, Profiles, Sounds and Settings tabs. They use the same controls a script does; the controller applies what they change.
local HttpService = game:GetService("HttpService")

local Arrange = require("./Arrange")
local AutoLoad = require("./AutoLoad")
local Config = require("./Config")
local Icons = require("./Icons")
local Images = require("./Images")
local Overlays = require("./Overlays")
local Profiles = require("./Profiles")
local Scripts = require("./Scripts")
local Shades = require("./Shades")
local Sounds = require("./Sounds")
local VR = require("./VR")

local BuiltinTabs = {}

export type Layout = {
	Mode: string, -- "Drawer" | "Floating"
	Edge: string, -- "Right" | "Left" | "Top" | "Bottom"
	Tabs: string, -- the same four
	TabNames: boolean,
	Pages: boolean, -- one tab at a time; false: every section in one scrolling list
	Width: number,
	Height: number,
	TabSize: string, -- "Fill" | "Fixed"
	TabWidth: number, -- fixed size on a top or bottom bar
	TabHeight: number, -- and on a left or right one
	Follow: boolean, -- side-by-side panes sit under their tabs, as wide as them
	PaneWidth: number, -- with fixed tabs, unless panes follow them
	PaneMin: number,
	Opacity: number, -- percent, of a faded floating window
}
export type Look = {
	Theme: string, -- a key of Config.Palettes
	Accent: Color3,
	Scale: number, -- percent
	Radius: number,
	ReduceMotion: boolean,
	ToggleKey: string, -- a key combination, see Config.CleanKey
	PadToggle: string, -- gamepad buttons, see Config.CleanPadKey
	PadFocus: string, -- "Fill" | "Outline"
	PadTabs: boolean,
	PadTabButtons: string, -- "Bumpers" | "Triggers"
	BlockSticks: string, -- one of Config.Sticks
	IgnoreSticks: string,
	Handle: boolean, -- the button on the screen that opens the panel
	GripMoves: boolean,
	RunAgain: boolean, -- after a teleport, see AutoLoad
	-- Each style is one of Shades.Styles. From and To are the ends of a gradient; the accent's starts at Accent.
	AccentStyle: string,
	AccentTo: Color3,
	TextStyle: string,
	TextLetters: boolean, -- color each letter
	TextFrom: Color3,
	TextTo: Color3,
	TextOutlineStyle: string,
	TextOutlineFrom: Color3, -- also the solid color
	TextOutlineTo: Color3,
	TextOutlineSize: number, -- pixels, 0 for none
	TextOutlineOpacity: number, -- percent
	OutlineStyle: string,
	OutlineFrom: Color3,
	OutlineTo: Color3,
	OutlineOpacity: number, -- percent
	BackgroundStyle: string,
	BackgroundFrom: Color3,
	BackgroundTo: Color3,
	CardStyle: string,
	CardFrom: Color3,
	CardTo: Color3,
	GradientAngle: number, -- degrees
	RainbowSpeed: number, -- percent, also of moving gradients
	RainbowColors: string, -- one of Shades.Rainbows
	BackgroundImage: string, -- "" for none, see Images.Clean
	BackgroundImageOpacity: number, -- percent
	BackgroundImageFit: string, -- one of Images.Fits
	CardOpacity: number, -- percent, only over an image
	ShowOverlays: boolean,
	OverlaysKey: string,
	Keyboard: boolean,
	ChatKey: string,
	SnapOverlays: boolean,
	FloatInVR: boolean,
	ScriptWindows: boolean, -- what a script draws that the executor runs
	Dashboard: boolean,
	DashboardDark: number,
	DashboardCurve: number,
	VROverlays: string,
	LookToShow: boolean,
	LookAngle: number,
	LookDelay: number,
	HandSize: number,
	ArmSize: number,
	TabIcons: string, -- "Emoji", or an icon theme
	ButtonIcons: string, -- "Auto" | "Text", or one
	KeyIcons: string, -- "Text", or one
}
export type Actions = {
	Apply: () -> (),
	Reset: () -> (),
	SaveTheme: (keys: { string }) -> { [string]: any },
	LoadTheme: (keys: { string }, values: { [string]: any }) -> (),
	ReloadImage: () -> (), -- its file may be there now, or be another one
	ReloadIcons: () -> (),
	Chat: () -> (), -- the keyboard on the screen, to write in the chat
}

local SIDES = { "Right", "Left", "Top", "Bottom" }

-- options for a control that edits target[key]
local function field(target: any, defaults: any, key: string, apply: () -> (), options: { [string]: any }): any
	options.Default = defaults[key]
	options.Flag = `ui{key}`
	options.Callback = function(value: any)
		if target[key] ~= value then -- else whoever set it has applied it
			target[key] = value
			apply()
		end
	end
	return options
end

-- columns: whether sections are side by side right now
function BuiltinTabs.Layout(tab: any, layout: Layout, defaults: Layout, apply: () -> (), columns: () -> boolean)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(layout, defaults, key, apply, options))
	end
	-- Applied when let go, because these move or resize the slider itself
	local function addSize(key: string, name: string, min: number, max: number, increment: number, disabled: () -> boolean, presets: { number }?, info: string?)
		add("AddSlider", key, {
			Name = name, Min = min, Max = max, Increment = increment, Suffix = "px", Live = false, Disabled = disabled,
			Presets = presets, Info = info,
		})
	end
	local function floating(): boolean
		return layout.Mode == "Floating"
	end
	local function sideBar(): boolean
		return layout.Tabs == "Left" or layout.Tabs == "Right"
	end
	local function sideEdge(): boolean
		return layout.Edge == "Left" or layout.Edge == "Right"
	end
	add("AddDropdown", "Mode", { Name = "Panel", Options = { { "Floating", "Floating window" }, { "Drawer", "Slide-in drawer" } } })
	add("AddDropdown", "Edge", { Name = "Drawer slides in from", Options = SIDES, Disabled = floating })
	add("AddDropdown", "Tabs", { Name = "Tab bar", Options = SIDES })
	add("AddDropdown", "TabSize", {
		Name = "Tab size", Options = { { "Fill", "Fill the bar" }, "Fixed" },
		Info = "Fill: tabs share the tab bar's width (or height on the side). Fixed: same size each. Tabs that don't fit scroll.",
	})
	addSize("TabWidth", "Fixed tab width (top / bottom bar)", 32, 480, 8, function()
		return layout.TabSize ~= "Fixed" or sideBar()
	end, { 48, 160, 320 })
	addSize("TabHeight", "Fixed tab height (left / right bar)", 24, 240, 2, function()
		return layout.TabSize ~= "Fixed" or not sideBar()
	end, { 38, 60, 100 })
	add("AddToggle", "TabNames", {
		Name = "Show tab names when they fit", Info = "Tabs wide enough for it show their section's name next to the icon",
	})
	add("AddToggle", "Pages", {
		Name = "One page per tab", Disabled = columns,
		Info = "Off: all sections in one scrolling list, and tabs scroll to them. Side-by-side panes always show every page.",
	})
	tab:AddLabel("A top or bottom drawer, and fullscreen, show every section side by side. So does a wide window or drawer, with || at the top:")
	add("AddToggle", "Follow", {
		Name = "Panes follow the tab size (top / bottom bar)",
		Info = "Each pane is as wide as its tab and sits right under it. Needs the tab bar on top or bottom.",
		Disabled = function()
			return not columns() or sideBar()
		end,
	})
	addSize("PaneWidth", "Pane size (fixed tabs)", 120, 1200, 20, function()
		return not columns() or layout.TabSize ~= "Fixed" or (layout.Follow and not sideBar())
	end, { 320, 480, 640 }, "Width of each side-by-side pane while tabs are fixed and panes don't follow them")
	addSize("PaneMin", "Minimum pane size", 120, 1200, 20, function()
		return not columns()
	end, { 200, 280, 400 }, "Side-by-side panes are never narrower than this. Ones that don't fit scroll sideways (Ctrl + wheel, or the scrollbar).")
	local width, height = Config.Limits.Width, Config.Limits.Height
	addSize("Width", "Width", width.Min, width.Max, 1, function()
		return not floating() and not sideEdge()
	end)
	addSize("Height", "Height", height.Min, height.Max, 1, function()
		return not floating() and sideEdge()
	end)
	add("AddSlider", "Opacity", {
		Name = "Faded opacity (◊)", Min = 10, Max = 100, Increment = 5, Suffix = "%",
		Disabled = function()
			return not floating()
		end,
	})
	tab:AddLabel("Drag the drawer's inner edge, or a floating window's corner, to resize it. Double-click there for the default size. A floating window moves by its header: – minimizes it, ◊ fades it while the mouse is elsewhere.")
end

function BuiltinTabs.Profiles(tab: any, profiles: Profiles.Profiles, toast: (message: string, level: string?, seconds: number?) -> ())
	local picker = tab:AddDropdown({
		Name = "Profile", Options = profiles.List(), Default = profiles.Current(), Callback = profiles.Switch,
	})
	profiles.Changed = function()
		picker:SetOptions(profiles.List(), profiles.Current())
	end
	local function isDefault(): boolean
		return profiles.Current() == Config.DefaultProfile
	end
	local name = tab:AddTextbox({ Name = "Name", Placeholder = "For a new profile, or to rename this one", MaxLength = 40 })
	local row = tab:AddRow()
	row:AddButton({
		Name = "New",
		Info = "Starts as a copy of the current profile",
		Callback = function()
			profiles.Create(name:Get())
			name:Set("")
			toast(`Now using "{profiles.Current()}"`, "Success")
		end,
	})
	row:AddButton({
		Name = "Rename",
		Disabled = isDefault,
		Callback = function()
			profiles.Rename(name:Get())
			name:Set("")
		end,
	})
	row:AddButton({
		Name = "Delete",
		Confirm = "Delete the current profile and its settings?",
		Disabled = isDefault,
		Callback = function()
			profiles.Delete(profiles.Current())
		end,
	})

	tab:AddButton({
		Name = "Copy config to clipboard",
		Info = "The current profile, to keep or to share",
		Callback = function()
			assert(setclipboard, "this executor has no setclipboard")
			setclipboard(HttpService:JSONEncode(profiles.Export()))
			toast("Copied to clipboard", "Success")
		end,
	})
	if writefile then
		tab:AddButton({
			Name = "Export config (.json)",
			Info = `Writes the current profile to {profiles.ExportPath} in the executor's workspace folder, over the last export`,
			Callback = function()
				Config.WriteJson(profiles.ExportPath, profiles.Export())
				toast(`Saved to {profiles.ExportPath}`, "Success")
			end,
		})
	end
	local function import(data: any)
		profiles.Import(data)
		toast(`Imported as "{profiles.Current()}"`, "Success")
	end
	local pasted = tab:AddTextbox({ Name = "Import config", Placeholder = "Paste a copied config here" })
	tab:AddButton({
		Name = "Import pasted config",
		Info = "Adds it as a new profile and switches to it",
		Callback = function()
			import(HttpService:JSONDecode(pasted:Get()))
			pasted:Set("")
		end,
	})
	if readfile then
		tab:AddButton({
			Name = "Import config (.json)",
			Info = `Adds {profiles.ExportPath} as a new profile and switches to it`,
			Callback = function()
				local data = Config.ReadJson(profiles.ExportPath)
				assert(data, `there is no {profiles.ExportPath}`)
				import(data)
			end,
		})
	end
	tab:AddLabel("Changes are saved to the current profile as you make them. The panel's own theme, size, sounds and layout are the same in every profile.")
end

-- Runs code, for the executor and the script hub
export type Runner = {
	Lines: { string }, -- what it printed
	Run: (code: string, name: string) -> (), -- errors if it doesn't start
	Windows: Scripts.Scripts, -- for what it draws
	Saved: () -> (), -- there is a new file in Config.ScriptFolder
}
-- refresh: shows the output
function BuiltinTabs.Runner(refresh: () -> (), toast: (message: string, level: string?, seconds: number?) -> (), windows: Scripts.Scripts, look: Look): Runner
	local lines: { string } = {}
	local waiting = false
	local function show()
		if not waiting then -- a script may print in every frame
			waiting = true
			task.delay(0.1, function()
				waiting = false
				refresh()
			end)
		end
	end
	local function say(text: string)
		table.insert(lines, text)
		if #lines > 100 then
			table.remove(lines, 1)
		end
		show()
	end
	local function printer(run: (...any) -> (), mark: string): (...any) -> ()
		return function(...)
			run(...)
			local parts = table.pack(...)
			for index = 1, parts.n do
				parts[index] = tostring(parts[index])
			end
			say(mark .. table.concat(parts, " ", 1, parts.n))
		end
	end
	local ownPrint, ownWarn = printer(print, ""), printer(warn, "⚠ ")
	local function run(code: string, name: string)
		assert(loadstring, "this executor has no loadstring")
		if not string.find(code, "%S") then
			error("There is no code to run", 0)
		end
		-- On its first line, so that the numbers of the lines stay right
		local ready, problem = loadstring(`local print, warn = ...; {code}`, "=script")
		if not ready then
			say(`❌ {problem}`)
			error(problem, 0)
		end
		windows.Expect(if look.ScriptWindows then name else nil)
		-- Not in the button's thread: many scripts never end
		local started, failed = false, nil :: string?
		task.spawn(function()
			local ok, err = pcall(ready :: any, ownPrint, ownWarn)
			if not ok then
				failed = tostring(err)
				say(`❌ {failed}`)
				if started then -- too late for the button
					toast(failed :: string, "Error")
				end
			end
		end)
		started = true
		if failed then
			error(failed, 0)
		end
	end
	return { Lines = lines, Run = run, Windows = windows, Saved = function() end }
end

-- Write code and run it
function BuiltinTabs.Executor(tab: any, refresh: () -> (), toast: (message: string, level: string?, seconds: number?) -> (), runner: Runner, look: Look)
	local lines, run, windows = runner.Lines, runner.Run, runner.Windows
	local code = tab:AddTextbox({ Name = "Code", Placeholder = 'print("Hello")', Rows = 8, Code = true })
	local row = tab:AddRow()
	row:AddButton({
		Name = "Run",
		Callback = function()
			run(code:Get(), "Script")
		end,
	})
	row:AddButton({
		Name = "Clear",
		Callback = function()
			code:Set("")
		end,
	})
	tab:AddToggle({
		Name = "Scripts in windows",
		Flag = "uiScriptWindows",
		Default = look.ScriptWindows,
		Info = "What a script draws goes in a window of that size, which you can move. For the next script you run. Switch it off if a script doesn't work with it. VR has its own switch.",
		Callback = function(on: boolean)
			look.ScriptWindows = on
		end,
	})
	tab:AddButton({
		Name = "Show closed windows",
		Hidden = function()
			return not windows.Hidden()
		end,
		Callback = windows.Show,
	})
	tab:AddBox({
		Name = "Output",
		End = true,
		Text = function()
			return if #lines == 0 then "What the code prints shows here" else table.concat(lines, "\n")
		end,
	})
	tab:AddButton({
		Name = "Clear output",
		Callback = function()
			table.clear(lines)
			refresh()
		end,
	})

	if not (listfiles and writefile and readfile and isfile and isfolder and makefolder) then
		return
	end
	local folder = Config.ScriptFolder
	local files: { string } = {}
	local function list()
		table.clear(files)
		for _, name in Config.NamesIn(folder) do
			local ending = string.match(string.lower(name), "%.(%w+)$")
			if ending == "lua" or ending == "luau" or ending == "txt" then
				table.insert(files, name)
			end
		end
		table.sort(files)
	end
	list()
	local pick = tab:AddDropdown({
		Name = "Saved scripts",
		Info = `The files in {folder}, in the executor's workspace folder`,
		Options = files,
		Placeholder = "Pick one",
	})
	local function again()
		local before = pick:Get()
		list()
		pick:SetOptions(files, if table.find(files, before) then before else "")
	end
	runner.Saved = again
	local function read(): string
		return readfile(`{folder}/{pick:Get()}`)
	end
	local picked = tab:AddRow({
		Hidden = function()
			return pick:Get() == ""
		end,
	})
	picked:AddButton({
		Name = "Run it",
		Callback = function()
			run(read(), (string.gsub(pick:Get(), "%.%w+$", "")))
		end,
	})
	picked:AddButton({
		Name = "Edit it",
		Info = "Puts it in the code box, over what is there",
		Callback = function()
			code:Set(read())
		end,
	})
	if delfile then
		picked:AddButton({
			Name = "Delete it",
			Confirm = "Delete this script's file?",
			Callback = function()
				delfile(`{folder}/{pick:Get()}`)
				list()
				pick:SetOptions(files, "")
			end,
		})
	end
	local typed = tab:AddTextbox({ Name = "Save the code as", Placeholder = "A name for it", MaxLength = 60 })
	local save = tab:AddRow()
	save:AddButton({
		Name = "Save",
		Info = "A script that already has this name is replaced",
		Callback = function()
			local name = Config.FileName(string.match(typed:Get(), "^%s*(.-)%s*$") :: string)
			if name == "" then
				error("Type a name for the script first", 0)
			end
			local file = if string.find(string.lower(name), "%.luau?$") then name else `{name}.lua`
			Config.MakeFolder(folder)
			writefile(`{folder}/{file}`, code:Get())
			list()
			pick:SetOptions(files, file)
			typed:Set("")
			toast(`Saved {file}`, "Success")
		end,
	})
	save:AddButton({
		Name = "Look for new files",
		Callback = again,
	})
end

local function outlineSize(value: number): string
	return if value == 0 then "Off" else `{value}px`
end

-- A group to save something under a name, and use it again. Every script shares them. what: "look" or "theme"; key: in Config.Storage
-- default: the name of one that is always there, unless the user saves their own with that name
local function savedGroup(
	tab: any,
	what: string,
	key: string,
	default: string?,
	save: () -> { [string]: any },
	load: (values: { [string]: any }) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	if not writefile then
		return
	end
	-- Read again each time: other scripts that run save theirs in the same place
	local function readAll(): { [string]: { [string]: any } }
		local all: { [string]: { [string]: any } } = {}
		local raw = Config.Storage.Get(key)
		for name, values in if type(raw) == "table" then raw else {} do
			if type(name) == "string" and type(values) == "table" then
				all[name] = values
			end
		end
		return all
	end
	local function names(all: { [string]: any }): { string }
		local sorted: { string } = {}
		for name in all do
			if name ~= default then
				table.insert(sorted, name)
			end
		end
		table.sort(sorted)
		if default then
			table.insert(sorted, 1, default)
		end
		return sorted
	end
	local saved = tab:AddGroup({ Name = `Saved {what}s`, Info = "They work in every script that has this menu" })
	local read, first = pcall(readAll)
	if not read then -- the script must go on without them
		Config.Report(`couldn't read the saved {what}s: {first}`)
	end
	local stored = if read then first else {}
	local options = names(stored)
	local pick = saved:AddDropdown({
		Name = `Saved {what}`,
		Options = options,
		Placeholder = "Pick one",
		Hidden = function()
			return #options == 0
		end,
	})
	local function show(all: { [string]: any }, name: string)
		stored, options = all, names(all)
		pick:SetOptions(options, name)
	end
	local function nonePicked(): boolean
		return pick:Get() == ""
	end
	local row = saved:AddRow({ Hidden = nonePicked })
	row:AddButton({
		Name = "Use it",
		Callback = function()
			local name = pick:Get()
			load(assert(readAll()[name] or (if name == default then {} else nil), `This {what} was deleted`))
		end,
	})
	row:AddButton({
		Name = "Delete it",
		Confirm = `Delete this saved {what}?`,
		Disabled = function()
			return pick:Get() == default and stored[default] == nil
		end,
		Callback = function()
			local all = readAll()
			all[pick:Get()] = nil
			Config.Storage.Set(key, all)
			show(all, "")
		end,
	})
	local typed = saved:AddTextbox({ Name = `Save the {what} above as`, Placeholder = "A name for it", MaxLength = 40 })
	saved:AddButton({
		Name = "Save",
		Info = `A {what} that already has this name is replaced`,
		Callback = function()
			local name = string.match(typed:Get(), "^%s*(.-)%s*$") :: string
			assert(name ~= "", `Type a name for the {what} first`)
			local all = readAll()
			all[name] = save()
			Config.Storage.Set(key, all)
			show(all, name)
			typed:Set("")
			toast(`Saved "{name}"`, "Success")
		end,
	})
end

-- Returns what adds an overlay to the tab
function BuiltinTabs.Overlays(
	tab: any,
	look: Look,
	defaults: Look,
	overlays: Overlays.Overlays,
	onPad: () -> boolean, -- a gamepad is used
	arrange: Arrange.Arrange, -- moves the overlays with it
	pickedInVR: () -> (), -- look.VROverlays changed
	placeOf: (name: string) -> string, -- one of VR.Ways for one overlay, or "": as look.VROverlays says
	setPlace: (name: string, way: string) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
): (overlay: Overlays.Look) -> ()
	local all = overlays.All
	local target = all -- whose look the controls change
	local function isAll(): boolean
		return target == all
	end
	local follow: { () -> () } = {} -- each control shows what it is for
	local function bind(where: any, method: string, key: string, options: { [string]: any }, of: () -> Overlays.Look)
		options.Default = of().get(key)
		options.Callback = function(value: any)
			of().set(key, value)
		end
		local control = where[method](where, options)
		table.insert(follow, function()
			local value = of().get(key)
			-- As text: a color is kept as that, and setting it to the rounded one would lose the hue of a grey
			if value ~= nil and not Config.Same(Config.Encode(control:Get()), Config.Encode(value)) then
				control:Set(value)
			end
		end)
	end
	local function refresh()
		for _, run in follow do
			run()
		end
	end
	overlays.Changed = refresh

	tab:AddLabel(function()
		return if onPad()
			then "Pinned overlays stay on the screen when you close this menu."
			else "Drag an overlay to move it, or its corner to resize it. Pinned ones stay on the screen when you close this menu."
	end)
	local function off(): boolean
		return not look.ShowOverlays
	end
	tab:AddButton({
		Name = "Arrange with the gamepad",
		Info = "Move, resize, pin and hide the overlays right on the screen",
		Hidden = function()
			return VR.On() or not arrange.Ready()
		end,
		Disabled = off,
		Callback = arrange.Start,
	})
	tab:AddButton({
		Name = "Arrange with the VR controllers",
		Info = "Drag the overlays with the laser, or use the sticks. Hold a grip to move and tilt all that is in the same place.",
		Hidden = function()
			return not VR.On() or not arrange.Ready()
		end,
		Disabled = off,
		Callback = arrange.Start,
	})
	tab:AddToggle(field(look, defaults, "ShowOverlays", overlays.Layout, {
		Name = "Show overlays",
		Info = "Off: none of them shows, also not the pinned ones. Each one keeps its own settings.",
		Shortcut = field(look, defaults, "OverlaysKey", function() end, {}),
	}))
	local list = tab:AddGroup({ Name = "Show and pin", Open = true })
	local function noBoards(): boolean
		return not VR.On() or not look.FloatInVR
	end
	tab:AddDropdown(field(look, defaults, "VROverlays", pickedInVR, {
		Name = "In VR, show overlays",
		Info = "Where all of them are, and the messages while this menu is closed. Each game remembers its own. One that stays in the game comes to you if it is far away when you open this menu.",
		Options = VR.Ways,
		Hidden = noBoards,
	}))
	local places = tab:AddGroup({
		Name = "In VR, one by one",
		Info = "Put an overlay somewhere else than the others",
		Hidden = noBoards,
	})
	local function uses(fits: (way: string) -> boolean): boolean
		for _, entry in overlays.Entries do
			if fits(entry.way()) then
				return true
			end
		end
		return fits(look.VROverlays)
	end
	for _, size in { { "HandSize", "hand" }, { "ArmSize", "arm" } } do -- only one of them shows
		local key, where = size[1], size[2]
		tab:AddSlider(field(look, defaults, key, function() end, { -- read all the time
			Name = `Size on your {where}`,
			Info = "100% is as large as this menu",
			Min = VR.WornSize.Min,
			Max = VR.WornSize.Max,
			Increment = VR.WornSize.Increment,
			Suffix = "%",
			Hidden = function()
				return noBoards() or not uses(function(way)
					return VR.SizeOf(way) == key
				end)
			end,
		}))
	end
	local function noneWorn(): boolean
		return noBoards() or not uses(function(way)
			return VR.SizeOf(way) ~= nil
		end)
	end
	tab:AddToggle(field(look, defaults, "LookToShow", function() end, { -- read all the time
		Name = "Hide unless facing you",
		Info = "On a hand or arm, overlays and messages only show while you turn them to face you. Off: they always show.",
		Hidden = noneWorn,
	}))
	local function always(): boolean
		return noneWorn() or not look.LookToShow
	end
	tab:AddSlider(field(look, defaults, "LookAngle", function() end, { -- this and the next: read all the time
		Name = "Sensitivity",
		Info = "How far they can be turned away from you and still show. Higher shows them more easily.",
		Min = VR.LookAngle.Min,
		Max = VR.LookAngle.Max,
		Increment = VR.LookAngle.Increment,
		Suffix = "°",
		Hidden = always,
	}))
	tab:AddSlider(field(look, defaults, "LookDelay", function() end, {
		Name = "Delay before they show",
		Info = "How long they have to face you first. 0 shows them right away.",
		Min = VR.LookDelay.Min,
		Max = VR.LookDelay.Max,
		Increment = VR.LookDelay.Increment,
		Suffix = "s",
		Hidden = always,
	}))
	tab:AddToggle(field(look, defaults, "SnapOverlays", function() end, { -- read while one is dragged
		Name = "Snap into place",
		Info = "An overlay you drag jumps to the edges and the middle of the screen, and lines up with the other overlays. A line shows what it is lined up with.",
	}))

	local targets: { any } = { { "", "All overlays" } }
	local byName: { [string]: Overlays.Look } = { [""] = all }
	local picker = tab:AddDropdown({
		Name = "Change the look of",
		Info = "What you change for all of them also counts for the ones you made different before",
		Options = targets,
		Callback = function(name: string)
			target = byName[name]
			refresh()
		end,
	})

	local function add(where: any, method: string, key: string, options: { [string]: any })
		bind(where, method, key, options, function()
			return target
		end)
	end
	local function slider(where: any, key: string, name: string, options: { [string]: any })
		for option, value in Config.OverlayNumbers[key] :: any do
			options[option] = value
		end
		options.Name = name
		add(where, "AddSlider", key, options)
	end
	-- key: of the first color. hidden: there is nothing to color
	local function colors(where: any, style: string, key: string, hidden: () -> boolean)
		add(where, "AddDropdown", style, {
			Name = "Style",
			Info = "The rainbow's colors, the direction and the speed are in Settings, under Gradients and rainbow",
			Options = Shades.Styles,
			Hidden = hidden,
		})
		add(where, "AddColorPicker", key, {
			Name = "Color",
			Hidden = function()
				return hidden() or (target.get(style) ~= "Solid" and not Shades.HasColors(target.get(style)))
			end,
		})
		add(where, "AddColorPicker", `{key}2`, {
			Name = "Second color",
			Hidden = function()
				return hidden() or not Shades.HasColors(target.get(style))
			end,
		})
	end
	local function never(): boolean
		return false
	end
	add(tab, "AddMultiDropdown", "Lines", {
		Name = "What it shows",
		Options = { "FPS", { "Frame", "Frame time" }, { "Slowest", "Slowest frame" }, "Memory", "Ping" },
		Hidden = function()
			return target.get("Lines") == nil
		end,
	})

	local text = tab:AddGroup({ Name = "Text" })
	slider(text, "TextSize", "Size", { Suffix = "px" })
	add(text, "AddDropdown", "Align", { Name = "Alignment", Options = Config.OverlayAligns })
	local switches = text:AddRow()
	add(switches, "AddToggle", "Bold", { Name = "Bold" })
	add(switches, "AddToggle", "Title", { Name = "Show its name" })
	colors(text, "TextStyle", "TextColor", never)
	add(text, "AddToggle", "TextLetters", {
		Name = "Color each letter",
		Info = "Fits the colors to the text instead of the overlay",
		Hidden = function()
			return target.get("TextStyle") == "Solid"
		end,
	})

	local around = tab:AddGroup({ Name = "Text outline" })
	local function noTextOutline(): boolean
		return target.get("TextOutline") == 0
	end
	slider(around, "TextOutline", "Thickness", { Format = outlineSize })
	slider(around, "TextOutlineOpacity", "Opacity", { Suffix = "%", Hidden = noTextOutline })
	colors(around, "TextOutlineStyle", "TextOutlineColor", noTextOutline)

	local background = tab:AddGroup({ Name = "Background" })
	local function noBackground(): boolean
		return target.get("Opacity") == 0
	end
	slider(background, "Opacity", "Opacity", { Suffix = "%" })
	colors(background, "BackgroundStyle", "Background", noBackground)

	local outline = tab:AddGroup({ Name = "Outline" })
	local function noOutline(): boolean
		return not target.get("Border")
	end
	add(outline, "AddToggle", "Border", { Name = "Show" })
	slider(outline, "BorderOpacity", "Opacity", { Suffix = "%", Hidden = noOutline })
	colors(outline, "BorderStyle", "BorderColor", noOutline)

	local size = tab:AddGroup({ Name = "Width and height" })
	slider(size, "Width", "Width", { Suffix = "px" })
	slider(size, "Height", "Height", {
		Info = "At least this tall",
		Format = function(value: number): string
			return if value == 0 then "Fits" else `{value}px`
		end,
	})

	savedGroup(tab, "look", "uiOverlayLooks", nil, function()
		return target.save()
	end, function(values)
		target.load(values)
	end, toast)

	local buttons = tab:AddRow()
	buttons:AddButton({
		Name = "Use for all overlays",
		Hidden = isAll,
		Callback = function()
			all.load(target.save())
		end,
	})
	buttons:AddButton({
		Name = "Reset look",
		Callback = function()
			target.resetLook()
		end,
	})
	buttons:AddButton({
		Name = "Reset position",
		Callback = function()
			target.resetPosition()
		end,
	})

	return function(overlay)
		local function of(): Overlays.Look
			return overlay
		end
		local row = list:AddRow()
		bind(row, "AddToggle", "show", { Name = overlay.name }, of)
		bind(row, "AddToggle", "pin", {
			Name = "Pinned",
			Disabled = function()
				return not overlay.get("show")
			end,
		}, of)
		local choices: { any } = { { "", "Like the others" } }
		table.move(VR.Ways, 1, #VR.Ways, 2, choices)
		local place = places:AddDropdown({
			Name = overlay.name,
			Options = choices,
			Default = placeOf(overlay.name),
			Callback = function(way: string)
				if way ~= placeOf(overlay.name) then
					setPlace(overlay.name, way)
				end
			end,
		})
		table.insert(follow, function() -- after a reset
			if place:Get() ~= placeOf(overlay.name) then
				place:Set(placeOf(overlay.name))
			end
		end)
		byName[overlay.name] = overlay
		table.insert(targets, { overlay.name, overlay.name })
		picker:SetOptions(targets)
	end
end

-- forget: makes a flag not saved any more
function BuiltinTabs.Sounds(
	tab: any,
	settings: Sounds.Settings,
	defaults: Sounds.Settings,
	sounds: Sounds.Sounds,
	forget: (flag: string) -> (),
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	local folder = Sounds.Folder
	if folder then
		Config.MakeFolder(folder)
	end
	local function isOff(): boolean
		return not settings.Sounds
	end
	tab:AddLabel("Pick a sound for each thing the panel does. It plays when you pick it. 🔊 next to the volume plays it again, and 🔊 in an open list plays one without picking it. On a gamepad, Y or Triangle does. The slider next to a name is the volume of that sound. The volume of everything, and the switch for all of them, are in Settings.")
	local pickers: { [string]: any } = {} -- by effect
	local volumes: { [string]: any } = {}
	-- Changed here first, so that the control's Callback sees nothing new and doesn't play it
	local function setQuietly(control: any, key: string, value: any)
		settings[key] = value
		control:Set(value)
	end
	-- A volume that is the pack's isn't the user's own: it changes with the pack.json
	local function followPack(effect: string, volume: number)
		if volume == sounds.PackVolume(effect) then
			forget(`uiVolume{effect}`)
		end
	end
	local choices = Sounds.Choices(settings.OwnSounds, settings.SoundPack)
	local function optionsFor(effect: string): { any }
		local options = table.clone(choices)
		table.insert(options, 1, { "", `Default - {sounds.DefaultName(effect)}` })
		return options
	end
	local function redraw(): string?
		local new, bad = Sounds.Choices(settings.OwnSounds, settings.SoundPack)
		choices = new
		for effect, picker in pickers do
			picker:SetOptions(optionsFor(effect))
		end
		for _, list in sounds.Lists do
			list(choices)
		end
		return bad
	end
	local function packOptions(): { any }
		local options: { any } = Sounds.Packs()
		table.insert(options, 1, { "", "No pack" })
		return options
	end
	local function loadPack()
		local before: { [string]: number } = {}
		for effect in volumes do
			before[effect] = sounds.PackVolume(effect)
		end
		local problem = sounds.LoadPack()
		for effect, slider in volumes do
			if slider:Get() == before[effect] then -- else the user changed it, and it stays like a picked sound does
				setQuietly(slider, `Volume{effect}`, sounds.PackVolume(effect))
			end
			followPack(effect, slider:Get())
		end
		if problem then
			toast(`Sound pack "{settings.SoundPack}": {problem}`, "Warn")
		end
	end
	local packs: any = nil
	if folder then
		packs = tab:AddDropdown({
			Name = "Sound pack",
			Info = "Changes every sound below that is on Default, and the lists show its files. The ones you picked yourself stay.",
			Options = packOptions(),
			Flag = "uiSoundPack",
			Disabled = isOff,
			Callback = function(value: string)
				if settings.SoundPack ~= value then
					settings.SoundPack = value
					loadPack()
					redraw()
				end
			end,
		})
		tab:AddLabel(`To add a pack, put a folder in {folder} in the executor's workspace folder, with a pack.json that has a file, a Roblox sound ID or a name from the lists below for each thing: \{ "Click": "pop.mp3", "Open": 123456789, "Tab": "Ping" \}. It can have {Sounds.Names}. What it leaves out is silent.`)
	end
	tab:AddToggle(field(settings, defaults, "SoundEven", function() end, { -- read when a sound plays
		Name = "Even volume",
		Info = "Makes sound packs and your own sounds equally loud, by measuring each one. The first time a new sound plays may still be too loud or too quiet.",
		Disabled = isOff,
	}))
	for _, effect in Sounds.Effects do
		local key = `Sound{effect.key}`
		local volumeKey = `Volume{effect.key}`
		local function preview(value: string?)
			sounds.Preview(effect.key, function()
				toast(Sounds.NotLoaded(effect.name), "Warn")
			end, value)
		end
		local picker = tab:AddDropdown({
			Name = effect.name,
			Slider = {
				Name = `{effect.name}: volume`,
				Min = 0,
				Max = Sounds.MaxVolume,
				Increment = 5,
				Suffix = "%",
				Default = 100,
				Live = false,
				Flag = `ui{volumeKey}`,
				Callback = function(value: number)
					followPack(effect.key, value)
					if settings[volumeKey] ~= value then
						settings[volumeKey] = value
						sounds.Play(effect.key, true)
					end
				end,
			},
			Options = optionsFor(effect.key),
			Stays = Sounds.Stays,
			Picked = function()
				sounds.Play(effect.key, true)
			end,
			Preview = preview,
			Flag = `ui{key}`,
			Disabled = isOff,
			Callback = function(value: string)
				if settings[key] ~= value then -- the same: it was restored at the start
					settings[key] = value
					preview(nil)
				end
			end,
		})
		pickers[effect.key], volumes[effect.key] = picker, picker.Slider
		setQuietly(picker.Slider, volumeKey, settings[volumeKey]) -- the pack's
	end
	local function pickNone()
		for effect, picker in pickers do
			setQuietly(picker, `Sound{effect}`, "")
		end
	end
	tab:AddButton({
		Name = "Set them all to Default",
		Info = "The sounds and their volumes. Also makes a sound pack count for all of them.",
		Disabled = isOff,
		Callback = function()
			pickNone()
			for effect, slider in volumes do
				setQuietly(slider, `Volume{effect}`, sounds.PackVolume(effect))
			end
		end,
	})
	if folder then
		tab:AddButton({
			Name = "Save to the pack's pack.json",
			Info = "Writes the sounds and volumes above into the sound pack you picked, over what its pack.json has. Sound files from somewhere else are copied into it.",
			Confirm = "Write these sounds and volumes to the pack.json of the current sound pack?",
			Disabled = function()
				return isOff() or settings.SoundPack == ""
			end,
			Callback = function()
				sounds.SavePack()
				loadPack()
				pickNone() -- the pack has them now
				redraw()
				toast(`Saved to {folder}/{settings.SoundPack}/pack.json`, "Success")
			end,
		})
	end
	local function reload()
		if packs then
			packs:SetOptions(packOptions())
			loadPack() -- it may have changed
		end
		local bad = redraw()
		if bad then
			toast(`There is no sound ID in "{bad}"`, "Warn")
		end
	end
	tab:AddTextbox({
		Name = "Your own sounds",
		Info = "Roblox sound IDs, or links to them, one per line. Put a name and = before it if you like. They are added to every list above.",
		Placeholder = "My click = 123456789",
		Rows = 4,
		Live = false,
		Flag = "uiOwnSounds",
		Callback = function(value: string)
			if settings.OwnSounds ~= value then
				settings.OwnSounds = value
				reload()
			end
		end,
	})
	if folder then
		tab:AddLabel(`Single sound files (.mp3, .ogg, .wav) work too: put them in {folder}, and pick them in any list above.`)
		tab:AddButton({ Name = "Look for new packs and files", Callback = reload })
	end
end

function BuiltinTabs.Settings(
	tab: any,
	look: Look,
	defaults: Look,
	actions: Actions,
	gamepad: boolean,
	autoLoad: boolean,
	sounds: Sounds.Settings,
	defaultSounds: Sounds.Settings,
	toast: (message: string, level: string?, seconds: number?) -> ()
)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(look, defaults, key, actions.Apply, options))
	end
	tab:AddLabel("These are the settings for VR. Without the headset, the menu has its own.", {
		Hidden = function()
			return not VR.On()
		end,
	})
	local themed: { string } = {} -- what a saved theme holds
	local function addTo(where: any, method: string, key: string, options: { [string]: any }): any
		table.insert(themed, key)
		return where[method](where, field(look, defaults, key, actions.Apply, options))
	end
	addTo(tab, "AddDropdown", "Theme", { Name = "Theme", Options = { "Dark", "Light", { "Midnight", "Midnight (OLED)" } } })
	addTo(tab, "AddColorPicker", "Accent", { Name = "Accent color" })
	local shades = tab:AddGroup({ Name = "Gradients and rainbow", Info = "Solid is the normal look" })
	for _, part in {
		{ "Accent", "Accent" },
		{ "Text", "Text" },
		{ "TextOutline", "Text outline" },
		{ "Outline", "Outlines" },
		{ "Background", "Background" },
		{ "Card", "Cards" },
	} do
		local key, name = part[1], part[2]
		local group = shades:AddGroup({ Name = name })
		local function nothing(): boolean
			return key == "TextOutline" and look.TextOutlineSize == 0
		end
		local function isSolid(): boolean
			return (look :: any)[`{key}Style`] == "Solid"
		end
		local function hasNone(): boolean
			return nothing() or not Shades.HasColors((look :: any)[`{key}Style`])
		end
		if key == "TextOutline" then
			addTo(group, "AddSlider", "TextOutlineSize", { Name = "Thickness", Min = 0, Max = 4, Increment = 0.5, Format = outlineSize })
		end
		if key == "TextOutline" or key == "Outline" then
			addTo(group, "AddSlider", `{key}Opacity`, { Name = "Opacity", Min = 0, Max = 100, Increment = 5, Suffix = "%", Hidden = nothing })
		end
		addTo(group, "AddDropdown", `{key}Style`, { Name = "Style", Options = Shades.Styles, Hidden = nothing })
		if key ~= "Accent" then
			addTo(group, "AddColorPicker", `{key}From`, { Name = "Color", Hidden = function()
				return hasNone() and (nothing() or key ~= "TextOutline" or not isSolid()) -- which has a solid color of its own
			end })
		end
		addTo(group, "AddColorPicker", `{key}To`, {
			Name = "Second color",
			Info = if key == "Accent" then "The first one is the accent color above" else nil,
			Hidden = hasNone,
		})
		if key == "Text" then
			addTo(group, "AddToggle", "TextLetters", { Name = "Color each letter", Hidden = isSolid, Info = "Fits the colors to the text instead of the space it is in. Buttons get them too." })
		end
	end
	addTo(shades, "AddDropdown", "RainbowColors", { Name = "Rainbow colors", Options = Shades.Rainbows, Info = "What every rainbow goes through. Overlays use it too." })
	addTo(shades, "AddSlider", "GradientAngle", { Name = "Direction", Min = 0, Max = 360, Increment = 15, Suffix = "°", Presets = { 0, 45, 90, 180 }, Info = "0 is left to right, 90 is top to bottom, 180 is right to left. Overlays use it too." })
	addTo(shades, "AddSlider", "RainbowSpeed", { Name = "Speed", Min = 10, Max = 300, Increment = 10, Suffix = "%", Info = "Of everything that moves. It stands still with Reduce motion on. Overlays use it too." })

	local picture = tab:AddGroup({ Name = "Background image" })
	if Images.Folder then
		Config.MakeFolder(Images.Folder)
	end
	local function noImage(): boolean
		return look.BackgroundImage == ""
	end
	local image = addTo(picture, "AddDropdown", "BackgroundImage", {
		Name = "Image",
		Options = Images.Files(),
		Placeholder = "None",
		Stays = function(value: any): boolean -- one from Roblox, or a file that is gone
			return Images.Clean(value) == value
		end,
	})
	addTo(picture, "AddSlider", "BackgroundImageOpacity", { Name = "Opacity", Min = 5, Max = 100, Increment = 5, Suffix = "%", Hidden = noImage, Info = "Lower mixes it with the background color" })
	addTo(picture, "AddSlider", "CardOpacity", { Name = "Opacity of the cards over it", Min = 0, Max = 100, Increment = 5, Suffix = "%", Hidden = noImage, Info = "Lower shows more of the image, higher is easier to read" })
	addTo(picture, "AddDropdown", "BackgroundImageFit", {
		Name = "How it fits",
		Options = { { "Fill", "Fill, cutting off the edges" }, { "Fit", "Show all of it" }, { "Stretch", "Stretch" }, { "Tile", "Repeat" } },
		Hidden = noImage,
	})
	local typed: any
	typed = picture:AddTextbox({
		Name = "Use an image from Roblox",
		Placeholder = "Its ID or link, then press Enter",
		Live = false,
		Callback = function(text: string)
			if text == "" then
				return
			end
			typed:Set("")
			local id = Images.Clean(text)
			if id then
				image:Set(id)
			else
				toast(`There is no image ID in "{text}"`, "Warn")
			end
		end,
	})
	if Images.Folder then
		picture:AddLabel(`Your own pictures: put .png or .jpg files in {Images.Folder} in the executor's workspace folder, then press the button.`)
		picture:AddButton({
			Name = "Look for new images",
			Callback = function()
				image:SetOptions(Images.Files())
				actions.ReloadImage()
			end,
		})
	end
	if Icons.Folder then
		local icons = tab:AddGroup({ Name = "Icons" })
		local lists: { [string]: () -> () } = {}
		local function pickIcons(key: string, kind: string, first: { any }, options: { [string]: any }, themes: boolean)
			options.Options = Icons.Choices(kind, first)
			options.Stays = function(value: any): boolean -- a folder that is gone
				return type(value) == "string"
			end
			local control: any
			if themes then
				control = addTo(icons, "AddDropdown", key, options)
			else
				control = icons:AddDropdown(field(look, defaults, key, actions.Apply, options))
			end
			lists[key] = function()
				control:SetOptions(Icons.Choices(kind, first))
			end
		end
		pickIcons("TabIcons", "Tabs", { "Emoji" }, { Name = "Tabs", Info = "A tab that a theme has no picture for keeps its own icon" }, true)
		pickIcons("KeyIcons", "Keys", { "Text" }, { Name = "Keyboard and mouse", Info = "What shows for keys in the bar at the bottom, and for shortcuts" }, true)
		if gamepad then -- not in a saved theme: it goes with the gamepad, not with the look
			pickIcons("ButtonIcons", "Buttons", { { "Auto", "Automatic" }, "Text" }, { Name = "Gamepad buttons", Info = "What shows in the bar at the bottom, and for gamepad shortcuts, while you use a gamepad" }, false)
		end
		icons:AddLabel(`Your own: make a folder in {Icons.Folder}/tabs, {Icons.Folder}/keys or {Icons.Folder}/buttons in the executor's workspace folder, with .png files named after the tabs (Settings.png), the keys (Q.png, Ctrl.png) or the gamepad's buttons (A.png, LB.png, Up.png). Then press the button.`)
		icons:AddButton({
			Name = "Look for new icons",
			Callback = function()
				for _, list in lists do
					list()
				end
				actions.ReloadIcons()
			end,
		})
	end
	savedGroup(tab, "theme", "uiThemes", "Default", function()
		return actions.SaveTheme(themed)
	end, function(values)
		actions.LoadTheme(themed, values)
	end, toast)
	add("AddSlider", "Scale", { Name = "Size", Min = 50, Max = 200, Increment = 5, Suffix = "%", Live = false, Presets = { 100, 125, 150 }, Info = "Makes the whole panel bigger or smaller, like a display scaling setting" })
	addTo(tab, "AddSlider", "Radius", { Name = "Corner radius", Min = 0, Max = 12, Suffix = "px", Presets = { 0, 2, 6 }, Info = "0 is square; the window, cards and controls round together" })
	add("AddToggle", "ReduceMotion", { Name = "Reduce motion", Info = "Turns off every animation in the panel. Always so when your system asks for reduced motion." })
	local function noApply() end -- read when a sound plays
	tab:AddToggle(field(sounds, defaultSounds, "Sounds", noApply, { Name = "Sound effects" }))
	tab:AddSlider(field(sounds, defaultSounds, "SoundVolume", noApply, {
		Name = "Volume", Min = 0, Max = 100, Increment = 5, Suffix = "%",
		Disabled = function()
			return not sounds.Sounds
		end,
	}))
	add("AddKeybind", "ToggleKey", { Name = "Open / close", Panel = field(look, defaults, "PadToggle", actions.Apply, {}) })
	add("AddToggle", "Handle", {
		Name = "Button that opens this menu",
		Info = "On the screen while this menu is closed. It always shows if there is no other way to open it, as on a phone or without a key.",
		Hidden = function()
			return VR.On() and look.FloatInVR
		end,
	})
	if gamepad then
		add("AddDropdown", "PadFocus", { Name = "Gamepad highlight", Options = { { "Outline", "White outline" }, { "Fill", "Filled with the accent color" } } })
		add("AddToggle", "PadTabs", { Name = "Gamepad can move onto the tabs", Info = "Off: the D-pad and stick skip the tab bar. The shoulder buttons switch tabs either way, except in VR while the grips move this menu." })
		add("AddDropdown", "PadTabButtons", {
			Name = "Gamepad buttons that switch tabs",
			Options = { { "Bumpers", "LB / RB (L1 / R1)" }, { "Triggers", "LT / RT (L2 / R2)" } },
			Info = "Pick the triggers if a menu of the game switches its tabs along with this one",
			Hidden = VR.On,
		})
		add("AddDropdown", "BlockSticks", {
			Name = "Disable the sticks in the game",
			Options = Config.Sticks,
			Info = "While this menu is open, the left one doesn't walk and the right one doesn't turn the camera. The right one scrolls here only if it is disabled in the game. A game or script that reads the controller directly still gets them.",
		})
		add("AddDropdown", "IgnoreSticks", {
			Name = "Disable the sticks in this menu",
			Options = Config.Sticks,
			Info = "The left one doesn't move over the controls, for example if it drifts. The right one doesn't scroll. Use the D-pad instead. In VR, use the laser: hold the trigger and drag to scroll.",
		})
		add("AddToggle", "GripMoves", {
			Name = "Grips move this menu",
			Info = "Hold the grip of either hand to move and tilt it, or both to stretch it, and click the tabs with the laser. Off: the grips switch tabs.",
			Hidden = function()
				return not VR.On() or not look.FloatInVR
			end,
		})
	end
	add("AddToggle", "Keyboard", {
		Name = "On-screen keyboard",
		Info = "With a gamepad or in VR, a keyboard opens for every text box, also the game's own. A real keyboard still works.",
	})
	tab:AddButton({ Name = "Write in the chat", Callback = actions.Chat })
	add("AddKeybind", "ChatKey", { Name = "Shortcut for that", Pressed = actions.Chat })
	add("AddToggle", "FloatInVR", {
		Name = "Separate from Roblox's menus",
		Info = "This menu, the overlays and the messages float in front of you by themselves, and stay when the menu button hides Roblox's menus",
		Hidden = function()
			return not VR.On()
		end,
	})
	add("AddToggle", "Dashboard", {
		Name = "Dark around this menu",
		Info = "Like the menu button on a headset: while this menu is open, the game goes dark, its own UI is hidden, and a bar with the time shows below",
		Hidden = function()
			return not VR.On() or not look.FloatInVR
		end,
	})
	add("AddSlider", "DashboardDark", {
		Name = "How dark", Min = VR.Dark.Min, Max = VR.Dark.Max, Increment = VR.Dark.Increment, Suffix = "%",
		Hidden = function()
			return not VR.On() or not look.FloatInVR or not look.Dashboard
		end,
	})
	add("AddSlider", "DashboardCurve", {
		Name = "Curve of the windows",
		Info = "How much the windows beside the menu turn to you. 0% is like a flat wall, 100% goes all around you.",
		Min = VR.Curve.Min,
		Max = VR.Curve.Max,
		Increment = VR.Curve.Increment,
		Suffix = "%",
		Hidden = function()
			return not VR.On() or not look.FloatInVR or not look.Dashboard
		end,
	})
	if autoLoad then
		add("AddToggle", "RunAgain", {
			Name = "Auto load after a teleport",
			Disabled = AutoLoad.Queue == nil,
			Info = if AutoLoad.Queue
				then "Runs this script again when the game moves you to another place or server. Not when you join a game yourself."
				else "This executor can't run scripts after a teleport",
		})
	end

	tab:AddButton({
		Name = "Reset everything to defaults",
		Confirm = "Reset every setting, and the panel layout, to defaults?",
		Callback = actions.Reset,
	})
	tab:AddLabel(`drawer-ui v{Config.Version}`)
end

return BuiltinTabs
