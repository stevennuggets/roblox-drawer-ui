--!strict
-- The Layout and Settings tabs. They use the same controls a script does; the controller applies what they change.
local HttpService = game:GetService("HttpService")

local Config = require("./Config")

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
	PadFocus: string, -- "Fill" | "Outline"
	PadTabs: boolean,
}
export type Actions = {
	Apply: () -> (),
	Export: () -> { [string]: any },
	Import: (values: { [string]: any }) -> (),
	Reset: () -> (),
}

local SIDES = { "Right", "Left", "Top", "Bottom" }

-- options for a control that edits target[key]
local function field(target: any, defaults: any, key: string, apply: () -> (), options: { [string]: any }): any
	options.Default = defaults[key]
	options.Flag = `ui{key}`
	options.Callback = function(value: any)
		target[key] = value
		apply()
	end
	return options
end

-- columns: whether sections are side by side right now
function BuiltinTabs.Layout(tab: any, layout: Layout, defaults: Layout, apply: () -> (), columns: () -> boolean)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(layout, defaults, key, apply, options))
	end
	-- Applied when let go, because these move or resize the slider itself
	local function addSize(key: string, name: string, min: number, max: number, increment: number, disabled: () -> boolean)
		add("AddSlider", key, {
			Name = name, Min = min, Max = max, Increment = increment, Suffix = "px", Live = false, Disabled = disabled,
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
	add("AddDropdown", "Mode", { Name = "Panel", Options = { "Drawer", "Floating" } })
	add("AddDropdown", "Edge", { Name = "Drawer slides in from", Options = SIDES, Disabled = floating })
	add("AddDropdown", "Tabs", { Name = "Tab bar", Options = SIDES })
	add("AddDropdown", "TabSize", { Name = "Tab size", Options = { "Fill", "Fixed" } })
	addSize("TabWidth", "Fixed tab width (top / bottom bar)", 32, 480, 8, function()
		return layout.TabSize ~= "Fixed" or sideBar()
	end)
	addSize("TabHeight", "Fixed tab height (left / right bar)", 24, 240, 2, function()
		return layout.TabSize ~= "Fixed" or not sideBar()
	end)
	add("AddToggle", "TabNames", { Name = "Show tab names when they fit" })
	add("AddToggle", "Pages", { Name = "One page per tab", Disabled = columns })
	tab:AddLabel("A top or bottom drawer, and fullscreen, show every section side by side:")
	add("AddToggle", "Follow", {
		Name = "Panes follow the tab size (top / bottom bar)",
		Disabled = function()
			return not columns() or sideBar()
		end,
	})
	addSize("PaneWidth", "Pane size (fixed tabs)", 120, 1200, 20, function()
		return not columns() or layout.TabSize ~= "Fixed" or (layout.Follow and not sideBar())
	end)
	addSize("PaneMin", "Minimum pane size", 120, 1200, 20, function()
		return not columns()
	end)
	local width, height = Config.Limits.Width, Config.Limits.Height
	addSize("Width", "Width", width.Min, width.Max, 1, function()
		return not floating() and not sideEdge()
	end)
	addSize("Height", "Height", height.Min, height.Max, 1, function()
		return not floating() and sideEdge()
	end)
	add("AddSlider", "Opacity", {
		Name = "Faded opacity (◐)", Min = 10, Max = 100, Increment = 5, Suffix = "%",
		Disabled = function()
			return not floating()
		end,
	})
	tab:AddLabel("Drag the drawer's inner edge, or a floating window's corner, to resize it. Double-click there for the default size. A floating window moves by its header: – minimizes it, ◐ fades it while the mouse is elsewhere.")
end

function BuiltinTabs.Settings(tab: any, look: Look, defaults: Look, actions: Actions, gamepad: boolean)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(look, defaults, key, actions.Apply, options))
	end
	add("AddDropdown", "Theme", { Name = "Theme", Options = { "Midnight", "Dark", "Light" } })
	add("AddColorPicker", "Accent", { Name = "Accent color" })
	add("AddSlider", "Scale", { Name = "Size", Min = 50, Max = 200, Increment = 5, Suffix = "%", Live = false })
	add("AddSlider", "Radius", { Name = "Corner radius", Min = 0, Max = 12, Suffix = "px" })
	add("AddToggle", "ReduceMotion", { Name = "Reduce motion" })
	add("AddKeybind", "ToggleKey", { Name = "Open / close" })
	if gamepad then
		add("AddDropdown", "PadFocus", { Name = "Gamepad highlight", Options = { "Fill", "Outline" } })
		add("AddToggle", "PadTabs", { Name = "Gamepad can move onto the tabs" })
	end

	tab:AddButton({
		Name = "Copy settings to clipboard",
		Callback = function()
			assert(setclipboard, "this executor has no setclipboard")
			setclipboard(HttpService:JSONEncode({ values = actions.Export() }))
		end,
	})
	local pasted = tab:AddTextbox({ Name = "Import settings", Placeholder = "Paste copied settings here", Default = "" })
	tab:AddButton({
		Name = "Import",
		Callback = function()
			local data: any = HttpService:JSONDecode(pasted:Get())
			assert(type(data) == "table" and type(data.values) == "table", "not a settings export")
			actions.Import(data.values)
			pasted:Set("")
		end,
	})
	tab:AddButton({
		Name = "Reset everything to defaults",
		Confirm = "Press again to reset everything",
		Callback = actions.Reset,
	})
	tab:AddLabel(`drawer-ui v{Config.Version}`)
end

return BuiltinTabs
