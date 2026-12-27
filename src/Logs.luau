--!strict
-- The log: the last lines written, in memory only, and the viewers that show them.
local Builder = require("./Builder")
local Config = require("./Config")
local Gamepad = require("./Gamepad")

local Theme = Config.Theme

local Logs = {}

export type Context = {
	about: string, -- the versions, copied with the log
	pad: Gamepad.Gamepad,
	onPress: (button: TextButton, run: () -> (), adjust: ((by: number) -> ())?, after: GuiObject?, outside: boolean?) -> (),
	hoverBox: (box: TextButton | TextBox) -> (lit: boolean) -> (),
	toast: (message: string, level: string?, seconds: number?) -> (),
}
export type Logs = {
	About: string,
	Write: (message: string, level: string?) -> (),
	Clear: () -> (),
	View: (ui: Builder.Log) -> (), -- makes a viewer work; its row must be in the panel already
}
type Entry = { time: string, level: string, message: string }

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

local function plain(entry: Entry): string
	return `[{entry.time}] {string.upper(entry.level)} {entry.message}`
end

function Logs.New(context: Context): Logs
	local entries: { Entry } = {}
	local views: { { add: (entry: Entry) -> (), clear: () -> () } } = {}

	local function clear()
		table.clear(entries)
		for _, view in views do
			view.clear()
		end
	end

	return {
		About = context.about,
		Write = function(message, level)
			local entry = {
				time = os.date("%H:%M:%S") :: string,
				level = if level and Theme.Levels[level] then level else "Info",
				message = message,
			}
			table.insert(entries, entry)
			if #entries > Theme.LogMax then
				table.remove(entries, 1)
			end
			for _, view in views do
				view.add(entry)
			end
		end,
		Clear = clear,

		View = function(ui)
			local list = ui.List
			local lines: { { label: TextLabel, text: string } } = {}
			local filter = ""
			local stick = true -- at the end: keep following new lines

			local function add(entry: Entry)
				stick = list.CanvasPosition.Y >= list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y - Theme.Size.Control
				local message = string.gsub(entry.message, "[&<>\"']", ESCAPES)
				local levelColor = Theme.Levels[entry.level]:ToHex()
				local label = Builder.LogLine(
					`<font color="{Theme.Log.Time}">{entry.time}</font> <font color="#{levelColor}"><b>{string.upper(entry.level)}</b></font> {message}`
				)
				local text = string.lower(plain(entry))
				label.Visible = string.find(text, filter, 1, true) ~= nil
				label.LayoutOrder = if #lines > 0 then lines[#lines].label.LayoutOrder + 1 else 1
				label.Parent = list
				table.insert(lines, { label = label, text = text })
				if #lines > Theme.LogMax then
					local oldest = table.remove(lines, 1) :: { label: TextLabel, text: string }
					oldest.label:Destroy()
				end
			end

			list:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
				if stick then
					list.CanvasPosition = Vector2.new(0, list.AbsoluteCanvasSize.Y)
				end
			end)
			ui.Filter:GetPropertyChangedSignal("Text"):Connect(function()
				filter = string.lower(ui.Filter.Text)
				stick = true
				for _, line in lines do
					line.label.Visible = string.find(line.text, filter, 1, true) ~= nil
				end
			end)
			context.pad.Add({
				object = ui.Filter,
				press = function()
					ui.Filter:CaptureFocus()
				end,
			})
			context.onPress(ui.Copy, function() -- first, so that a quick press on a gamepad doesn't clear the log
				if not setclipboard then
					context.toast("This executor has no setclipboard", "Error")
					return
				end
				local all = { context.about }
				for _, entry in entries do
					table.insert(all, plain(entry))
				end
				setclipboard(table.concat(all, "\n"))
				context.toast("Copied to clipboard", "Success")
			end)
			context.onPress(ui.Clear, clear)
			context.pad.Add({ object = list, scroll = list })
			for _, box in { ui.Filter, ui.Copy, ui.Clear } :: { any } do
				context.hoverBox(box)
			end

			table.insert(views, {
				add = add,
				clear = function()
					for _, line in lines do
						line.label:Destroy()
					end
					table.clear(lines)
					stick = true
				end,
			})
			for _, entry in entries do
				add(entry)
			end
		end,
	}
end

return Logs
