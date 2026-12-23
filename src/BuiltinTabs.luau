--!strict
-- The Layout, Profiles, Sounds and Settings tabs. They use the same controls a script does; the controller applies what they change.
local HttpService = game:GetService("HttpService")

local AutoLoad = require("./AutoLoad")
local Config = require("./Config")
local Overlays = require("./Overlays")
local Profiles = require("./Profiles")
local Shades = require("./Shades")
local Sounds = require("./Sounds")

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
	SnapOverlays: boolean,
}
export type Actions = {
	Apply: () -> (),
	Reset: () -> (),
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
	tab:AddLabel("A top or bottom drawer, and fullscreen, show every section side by side:")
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

local function outlineSize(value: number): string
	return if value == 0 then "Off" else `{value}px`
end

-- The options of a control for one thing of a look
local function bound(overlay: Overlays.Look, key: string, options: { [string]: any }): { [string]: any }
	options.Default = overlay.get(key)
	options.Callback = function(value: any)
		overlay.set(key, value)
	end
	return options
end

-- Controls that change a look, and follow it. shown: other ones that are there already, by key
local function lookControls(group: any, overlay: Overlays.Look, shown: { [string]: any })
	local function add(where: any, method: string, key: string, options: { [string]: any })
		shown[key] = where[method](where, bound(overlay, key, options))
	end
	local function slider(where: any, key: string, name: string, suffix: string)
		local options: any = table.clone(Config.OverlayNumbers[key])
		options.Name, options.Suffix = name, suffix
		if key == "Height" then
			options.Info = "At least this tall"
			options.Format = function(value: number): string
				return if value == 0 then "Fits" else `{value}px`
			end
		end
		if key == "TextOutline" then
			options.Format = outlineSize
		end
		add(where, "AddSlider", key, options)
	end
	-- key: of the first color
	local function colors(where: any, name: string, style: string, key: string)
		add(where, "AddDropdown", style, { Name = `{name} style`, Options = Shades.Styles })
		add(where, "AddColorPicker", key, {
			Name = `{name} color`,
			Disabled = function()
				return overlay.get(style) ~= "Solid" and not Shades.HasColors(overlay.get(style))
			end,
		})
		add(where, "AddColorPicker", `{key}2`, {
			Name = `{name} color 2`,
			Info = "The other end of the gradient. Its direction and speed are in Settings, under Gradients and rainbow.",
			Disabled = function()
				return not Shades.HasColors(overlay.get(style))
			end,
		})
	end
	if overlay.get("Lines") then
		add(group, "AddMultiDropdown", "Lines", {
			Name = "What it shows",
			Options = { "FPS", { "Frame", "Frame time" }, { "Slowest", "Slowest frame" }, "Memory", "Ping" },
		})
	end
	slider(group, "TextSize", "Text size", "px")
	slider(group, "Width", "Width", "px")
	slider(group, "Height", "Height", "px")
	add(group, "AddDropdown", "Align", { Name = "Text alignment", Options = Config.OverlayAligns })
	local switches = group:AddRow()
	add(switches, "AddToggle", "Bold", { Name = "Bold" })
	add(switches, "AddToggle", "Title", { Name = "Always show its name" })
	local text = group:AddGroup({ Name = "Text colors" })
	colors(text, "Text", "TextStyle", "TextColor")
	add(text, "AddToggle", "TextLetters", { Name = "Color each letter", Info = "Fits the colors to the text instead of the overlay" })
	local around = group:AddGroup({ Name = "Text outline" })
	slider(around, "TextOutline", "Text outline", "px")
	slider(around, "TextOutlineOpacity", "Text outline opacity", "%")
	colors(around, "Text outline", "TextOutlineStyle", "TextOutlineColor")
	local background = group:AddGroup({ Name = "Background" })
	slider(background, "Opacity", "Background opacity", "%")
	colors(background, "Background", "BackgroundStyle", "Background")
	local outline = group:AddGroup({ Name = "Outline" })
	add(outline, "AddToggle", "Border", { Name = "Show the outline" })
	slider(outline, "BorderOpacity", "Outline opacity", "%")
	colors(outline, "Outline", "BorderStyle", "BorderColor")

	overlay.onChange = function()
		for key, control in shown do
			local value = overlay.get(key)
			-- As text: a color is kept as that, and setting it to the rounded one would lose the hue of a grey
			if not Config.Same(Config.Encode(control:Get()), Config.Encode(value)) then
				control:Set(value)
			end
		end
	end
end

-- What is above the overlays in their tab
function BuiltinTabs.Overlays(tab: any, look: Look, defaults: Look, all: Overlays.Look)
	tab:AddLabel("Small windows over the game. While this panel is open, drag them to move them, and put the mouse on one for its buttons and the corner that resizes it. Pinned ones stay when the panel closes, and clicks go through them. \"All overlays: look\" changes the text, colors and size of all of them at once. After that, each one's own \"look\" can still make it different.")
	tab:AddToggle(field(look, defaults, "SnapOverlays", function() end, { -- read while one is dragged
		Name = "Snap into place",
		Info = "An overlay you drag jumps to the edges and the middle of the screen, and lines up with the other overlays",
	}))
	local group = tab:AddGroup({ Name = `{all.name}: look` })
	lookControls(group, all, {})
	group:AddButton({ Name = "Reset the look of all", Info = "Also of the ones you made different", Callback = all.resetLook })
end

-- The controls of one overlay. all: every overlay, also the ones added later
function BuiltinTabs.Overlay(tab: any, overlay: Overlays.Overlay, all: { Overlays.Overlay })
	local function isHidden(): boolean
		return not overlay.get("show")
	end
	local row = tab:AddRow()
	local shown = {
		show = row:AddToggle(bound(overlay, "show", { Name = overlay.name })),
		pin = row:AddToggle(bound(overlay, "pin", { Name = "Pinned", Disabled = isHidden })),
	}
	local group = tab:AddGroup({ Name = `{overlay.name}: look`, Disabled = isHidden })
	lookControls(group, overlay, shown)
	local buttons = group:AddRow()
	buttons:AddButton({
		Name = "Use this look for all",
		Disabled = function()
			return #all < 2
		end,
		Callback = overlay.useForAll,
	})
	buttons:AddButton({ Name = "Reset its look", Info = "Back to the look of all overlays, or to how the script made it", Callback = overlay.resetLook })
	buttons:AddButton({ Name = "Reset its position", Callback = overlay.resetPosition })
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
	for _, path in if folder then { Config.Folder, folder } else {} do -- not every executor makes the outer one too
		if not isfolder(path) then
			makefolder(path)
		end
	end
	local function isOff(): boolean
		return not settings.Sounds
	end
	tab:AddLabel("Pick a sound for each thing the panel does. It plays when you pick it. The slider next to a name is the volume of that sound. The volume of everything, and the switch for all of them, are in Settings.")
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
			Flag = `ui{key}`,
			Disabled = isOff,
			Callback = function(value: string)
				if settings[key] ~= value then -- the same: it was restored at the start
					settings[key] = value
					sounds.Preview(effect.key, function()
						toast(Sounds.NotLoaded(effect.name), "Warn")
					end)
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
	defaultSounds: Sounds.Settings
)
	local function addTo(where: any, method: string, key: string, options: { [string]: any })
		where[method](where, field(look, defaults, key, actions.Apply, options))
	end
	local function add(method: string, key: string, options: { [string]: any })
		addTo(tab, method, key, options)
	end
	add("AddDropdown", "Theme", { Name = "Theme", Options = { "Dark", "Light", { "Midnight", "Midnight (OLED)" } } })
	add("AddColorPicker", "Accent", { Name = "Accent color" })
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
		local function hasNone(): boolean
			return not Shades.HasColors((look :: any)[`{key}Style`])
		end
		if key == "TextOutline" then
			addTo(group, "AddSlider", "TextOutlineSize", { Name = "Text outline: size", Min = 0, Max = 4, Increment = 0.5, Format = outlineSize })
			addTo(group, "AddSlider", "TextOutlineOpacity", { Name = "Text outline: opacity", Min = 0, Max = 100, Increment = 5, Suffix = "%" })
		end
		addTo(group, "AddDropdown", `{key}Style`, { Name = `{name}: style`, Options = Shades.Styles })
		if key ~= "Accent" then
			addTo(group, "AddColorPicker", `{key}From`, { Name = `{name}: first color`, Disabled = function()
				return hasNone() and not (key == "TextOutline" and look.TextOutlineStyle == "Solid")
			end })
		end
		addTo(group, "AddColorPicker", `{key}To`, {
			Name = `{name}: second color`,
			Info = if key == "Accent" then "The gradient starts at the accent color above" else nil,
			Disabled = hasNone,
		})
		if key == "Text" then
			addTo(group, "AddToggle", "TextLetters", { Name = "Text: color each letter", Info = "Fits the colors to the text instead of the space it is in. Buttons get them too." })
		end
		if key == "Outline" then
			addTo(group, "AddSlider", "OutlineOpacity", { Name = "Outlines: opacity", Min = 0, Max = 100, Increment = 5, Suffix = "%" })
		end
	end
	addTo(shades, "AddDropdown", "RainbowColors", { Name = "Rainbow colors", Options = Shades.Rainbows, Info = "What every rainbow goes through. Overlays use it too." })
	addTo(shades, "AddSlider", "GradientAngle", { Name = "Direction", Min = 0, Max = 360, Increment = 15, Suffix = "°", Presets = { 0, 45, 90, 180 }, Info = "0 is left to right, 90 is top to bottom, 180 is right to left. Overlays use it too." })
	addTo(shades, "AddSlider", "RainbowSpeed", { Name = "Speed", Min = 10, Max = 300, Increment = 10, Suffix = "%", Info = "Of everything that moves. It stands still with Reduce motion on. Overlays use it too." })
	add("AddSlider", "Scale", { Name = "Size", Min = 50, Max = 200, Increment = 5, Suffix = "%", Live = false, Presets = { 100, 125, 150 }, Info = "Makes the whole panel bigger or smaller, like a display scaling setting" })
	add("AddSlider", "Radius", { Name = "Corner radius", Min = 0, Max = 12, Suffix = "px", Presets = { 0, 2, 6 }, Info = "0 is square; the window, cards and controls round together" })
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
	if gamepad then
		add("AddDropdown", "PadFocus", { Name = "Gamepad highlight", Options = { { "Outline", "White outline" }, { "Fill", "Filled with the accent color" } } })
		add("AddToggle", "PadTabs", { Name = "Gamepad can move onto the tabs", Info = "Off: the D-pad and stick skip the tab bar. LB / RB always switch tabs." })
	end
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
