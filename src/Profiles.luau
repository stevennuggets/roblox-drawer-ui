--!strict
-- Several sets of the script's own settings. The panel's theme, size and layout are not part of them.
local Config = require("./Config")

local Profiles = {}

export type Record = { get: () -> any, set: (value: any) -> boolean, default: any }
export type Context = {
	title: string,
	saved: Config.Saved,
	records: { [string]: Record }, -- the controls with a Flag
	isPanels: (flag: string) -> boolean,
	together: (change: () -> ()) -> (),
	changed: () -> (),
}
export type Profiles = {
	Current: () -> string,
	List: () -> { string }, -- Default first
	Switch: (name: string) -> (),
	Create: (name: string) -> (), -- a copy of the current one, and switches to it
	Rename: (name: string) -> (), -- the current one
	Delete: (name: string) -> (),
	Export: () -> any, -- the current one
	Import: (data: any) -> (), -- adds it as a new one, and switches to it
	ExportPath: string,
	Changed: (() -> ())?, -- the tab follows
}

local function trim(text: string): string
	return string.match(text, "^%s*(.-)%s*$") :: string
end

function Profiles.New(context: Context): Profiles
	local saved, records, isPanels = context.saved, context.records, context.isPanels
	local profiles: Profiles

	local function changed()
		context.changed()
		if profiles.Changed then
			profiles.Changed()
		end
	end
	local function newName(raw: string): string
		local name = trim(raw)
		assert(name ~= "", "Type a name for the profile first")
		assert(not saved.profiles[name], `There is already a profile called "{name}"`)
		return name
	end
	local function existing(name: string): { [string]: any }
		return assert(saved.profiles[name], `There is no profile called "{name}"`)
	end

	profiles = {
		ExportPath = Config.ExportPath(context.title),
		Changed = nil :: (() -> ())?,
		Current = function()
			return saved.profile
		end,
		List = function()
			local names: { string } = {}
			for name in saved.profiles do
				if name ~= Config.DefaultProfile then
					table.insert(names, name)
				end
			end
			table.sort(names)
			table.insert(names, 1, Config.DefaultProfile)
			return names
		end,
		Switch = function(name)
			if name == saved.profile then
				return
			end
			local values = existing(name)
			saved.profile = name
			context.together(function()
				for flag, record in records do
					if not isPanels(flag) then
						local value = values[flag]
						if value == nil or not record.set(value) then
							record.set(record.default)
							values[flag] = value -- it may fit later, when a dropdown gets its options
						end
					end
				end
			end)
			changed()
		end,
		Create = function(raw)
			local name = newName(raw)
			saved.profiles[name] = Config.Copy(saved.profiles[saved.profile])
			saved.profile = name
			changed()
		end,
		Rename = function(raw)
			assert(saved.profile ~= Config.DefaultProfile, "The default profile can't be renamed")
			local name = newName(raw)
			saved.profiles[name] = saved.profiles[saved.profile]
			saved.profiles[saved.profile] = nil
			saved.profile = name
			changed()
		end,
		Delete = function(name)
			assert(name ~= Config.DefaultProfile, "The default profile can't be deleted")
			existing(name)
			if name == saved.profile then
				profiles.Switch(Config.DefaultProfile)
			end
			saved.profiles[name] = nil
			changed()
		end,
		Export = function()
			local values = {}
			for flag, record in records do
				if not isPanels(flag) then
					values[flag] = Config.Encode(record.get())
				end
			end
			return { name = saved.profile, values = values }
		end,
		Import = function(data)
			local raw = if type(data) == "table" then data.values else nil
			assert(type(raw) == "table", "This is not an exported config")
			local values, known = {}, false
			for flag, value in raw do
				if type(flag) == "string" and not isPanels(flag) then
					values[flag] = value
					known = known or records[flag] ~= nil
				end
			end
			assert(known, "This config is for another script")
			local wanted = trim(Config.CleanText(data.name, 40) or "")
			if wanted == "" then
				wanted = "Imported"
			end
			local name, count = wanted, 1
			while saved.profiles[name] do
				count += 1
				name = `{wanted} {count}`
			end
			saved.profiles[name] = values
			profiles.Switch(name)
		end,
	}
	return profiles
end

return Profiles
