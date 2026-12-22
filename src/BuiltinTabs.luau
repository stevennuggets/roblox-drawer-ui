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
}
export type Look = {
	Theme: string, -- a key of Config.Palettes
	Accent: Color3,
	Scale: number, -- percent
	Radius: number,
	ReduceMotion: boolean,
	ToggleKey: Enum.KeyCode,
}
export type Actions = {
	Apply: () -> (),
	Export: () -> { [string]: any },
	Import: (values: { [string]: any }) -> (),
	Reset: () -> (),
}

local SIDES = { "Right", "Left", "Top", "Bottom" }

-- options for a control that edits target[key]
local function field(target: any, key: string, apply: () -> (), options: { [string]: any }): any
	options.Default = target[key]
	options.Flag = `ui{key}`
	options.Callback = function(value: any)
		target[key] = value
		apply()
	end
	return options
end

function BuiltinTabs.Layout(tab: any, layout: Layout, apply: () -> ())
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(layout, key, apply, options))
	end
	local function floating(): boolean
		return layout.Mode == "Floating"
	end
	add("AddDropdown", "Mode", { Name = "Panel", Options = { "Drawer", "Floating" } })
	add("AddDropdown", "Edge", { Name = "Drawer slides in from", Options = SIDES, Disabled = floating })
	add("AddDropdown", "Tabs", { Name = "Tab bar", Options = SIDES })
	add("AddToggle", "TabNames", { Name = "Show tab names" })
	add("AddToggle", "Pages", { Name = "One page per tab" })
	-- Live = false: these move the slider itself, so they apply when it is let go
	add("AddSlider", "Width", {
		Name = "Width", Min = 240, Max = 1000, Increment = 20, Suffix = "px", Live = false,
		Disabled = function()
			return not floating() and (layout.Edge == "Top" or layout.Edge == "Bottom")
		end,
	})
	add("AddSlider", "Height", {
		Name = "Height", Min = 200, Max = 1000, Increment = 20, Suffix = "px", Live = false,
		Disabled = function()
			return not floating() and (layout.Edge == "Left" or layout.Edge == "Right")
		end,
	})
	tab:AddLabel("Drag a floating window by its header. The open button can be dragged too.")
end

function BuiltinTabs.Settings(tab: any, look: Look, actions: Actions)
	local function add(method: string, key: string, options: { [string]: any })
		tab[method](tab, field(look, key, actions.Apply, options))
	end
	add("AddDropdown", "Theme", { Name = "Theme", Options = { "Midnight", "Dark", "Light" } })
	add("AddColorPicker", "Accent", { Name = "Accent color" })
	add("AddSlider", "Scale", { Name = "Size", Min = 50, Max = 200, Increment = 5, Suffix = "%", Live = false })
	add("AddSlider", "Radius", { Name = "Corner radius", Min = 0, Max = 12, Suffix = "px" })
	add("AddToggle", "ReduceMotion", { Name = "Reduce motion" })
	add("AddKeybind", "ToggleKey", { Name = "Open / close" })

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
