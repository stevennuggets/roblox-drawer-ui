--!strict
-- The Script hub tab: what players share on scriptblox.com, to look through, run and save.
-- Everything that comes from there was written by strangers: texts are cleaned, pictures checked, and code only runs once
-- the user agreed to that script.
local HttpService = game:GetService("HttpService")

local Builder = require("./Builder")
local Config = require("./Config")
local Images = require("./Images")

local Hub = {}

local SITE = "https://scriptblox.com"
local COUNT = 10 -- on a page
local KEPT = 100 -- pictures, of about 150 KB

export type Context = {
	mount: (row: GuiObject) -> (),
	press: (button: TextButton, run: () -> ()) -> (),
	hoverBox: (button: TextButton) -> (),
	watch: (text: TextLabel, over: GuiObject) -> (), -- shows all of a long one while the mouse is on "over"
	confirm: (question: string) -> boolean,
	toast: (message: string, level: string?, seconds: number?) -> (),
	refresh: () -> (),
	run: (code: string, name: string) -> (), -- errors if it doesn't start
	saved: () -> (), -- a script was put in Config.ScriptFolder
	destroyed: () -> boolean,
}
type Filters = { search: string, here: boolean, sort: string, verified: boolean, keyless: boolean }
type Item = { title: string, game: string, facts: string, code: string, picture: string? }

-- unknown: the site has nothing for this game, and then it leaves out what works in every game too. So ask for that
local function address(filters: Filters, page: number, unknown: boolean): string
	local parts = { `page={page}`, `max={COUNT}`, "mode=free", "patched=0", `sortBy={filters.sort}`, "order=desc" }
	local function add(on: boolean, part: string)
		if on then
			table.insert(parts, part)
		end
	end
	add(filters.search ~= "", `q={HttpService:UrlEncode(filters.search)}`)
	-- shortcut: in a game of several places, the site may only know the first one. In the others it counts as unknown
	add(filters.here, if unknown then "universal=1" else `placeId={game.PlaceId}`)
	add(filters.verified, "verified=1")
	add(filters.keyless, "key=0")
	return `{SITE}/api/script/{if filters.search == "" then "fetch" else "search"}?{table.concat(parts, "&")}`
end

local function short(value: any): string
	local number = if type(value) == "number" then value else 0
	for _, unit in { { 1e6, "M" }, { 1e3, "K" } } do
		if number >= unit[1] :: number then
			return `{math.floor(number / unit[1] :: number * 10) / 10}{unit[2]}`
		end
	end
	return `{number}`
end
local function line(value: any, most: number): string?
	local text = Config.CleanText(value, most)
	return if text then string.match(string.gsub(text, "[%s%c]+", " "), "^ ?(.-) ?$") else nil
end
-- nil: it isn't what a script looks like there
local function read(raw: any): Item?
	if type(raw) ~= "table" or type(raw.script) ~= "string" then
		return nil
	end
	local facts = { `{short(raw.views)} views` }
	if raw.verified == true then
		table.insert(facts, 1, "✅ Verified")
	end
	if raw.key == true then
		table.insert(facts, 1, "⚠ Needs a key")
	end
	local picture = if type(raw.image) == "string" then string.match(raw.image, "^/images/[%w%-_/]+%.%w+$") else nil
	return {
		title = line(raw.title, 100) or "?",
		game = (if type(raw.game) == "table" then line(raw.game.name, 60) else nil) or "",
		facts = table.concat(facts, " · "),
		code = raw.script,
		picture = if picture and Images.IsFile(picture) then picture else nil, -- Roblox can't show .webp
	}
end

local function isPicture(data: string): boolean
	return string.sub(data, 2, 4) == "PNG" or string.sub(data, 1, 2) == "\255\216" -- the latter: a .jpg
end
-- Kept as files, because Roblox shows no pictures from the web. Waits.
local function show(picture: string): string
	local folder = Config.HubFolder
	local path = `{folder}/{string.match(picture, "[^/]+$")}`
	if not isfile(path) then
		local data = (game :: any):HttpGet(SITE .. picture)
		assert(isPicture(data), "not a picture")
		Config.MakeFolder(folder)
		writefile(path, data)
	end
	return getcustomasset(path)
end
local function tidy()
	local names = Config.NamesIn(Config.HubFolder)
	for _, name in if #names > KEPT then names else {} do
		delfile(`{Config.HubFolder}/{name}`)
	end
end

-- Returns what to call each time the tab is in sight: it loads nothing before the first time.
function Hub.Tab(tab: any, context: Context): () -> ()
	local filters: Filters = { search = "", here = true, sort = "views", verified = false, keyless = false }
	local items: { Item } = {}
	local page, pages = 1, 1
	local unknown = false
	local state = "" -- above the scripts, or instead of them
	local loading = 0 -- counts: only the last one that began may show what it got
	local started = false
	local agreed: { [string]: boolean } = {} -- by code
	local ui = Builder.Hub(COUNT)
	local pictures = getcustomasset and writefile and isfile and isfolder and makefolder and listfiles and delfile

	local function draw()
		for index, card in ui.Cards do
			local item = items[index]
			card.Card.Visible = item ~= nil
			if item then
				card.Title.Text, card.Game.Text, card.Facts.Text = item.title, item.game, item.facts
				card.Picture.Image = ""
			end
		end
		context.refresh()
	end
	local function load(to: number)
		if not started then
			return
		end
		loading += 1
		local mine = loading
		local function late(): boolean
			return mine ~= loading or context.destroyed()
		end
		page, items, state = to, {}, "Loading…"
		unknown = unknown and to > 1
		draw()
		task.spawn(function()
			local function ask(): any
				return HttpService:JSONDecode((game :: any):HttpGet(address(filters, to, unknown))).result
			end
			local ok, result = pcall(ask)
			if ok and not late() and filters.here and to == 1 and type(result) == "table" and type(result.scripts) == "table" and #result.scripts == 0 then
				unknown = true
				ok, result = pcall(ask)
			end
			if late() then
				return
			end
			if not ok or type(result) ~= "table" or type(result.scripts) ~= "table" then
				state = `⚠ scriptblox.com didn't answer. Press "Reload" to try again.{if ok then "" else `\n{result}`}`
				draw()
				return
			end
			for _, raw in result.scripts do
				local item = read(raw)
				if item and #items < COUNT then
					table.insert(items, item)
				end
			end
			pages = if type(result.totalPages) == "number" then math.max(1, result.totalPages) else 1
			state = if #items == 0 then "Nothing found" elseif unknown then "Nothing found for this game. These work in every game:" else ""
			draw()
			for index, item in if pictures then items else {} do
				local done, image = pcall(function()
					return if item.picture then show(item.picture) else ""
				end)
				if late() then
					return
				elseif done then -- without one, the card stays grey
					ui.Cards[index].Picture.Image = image
				end
			end
		end)
	end
	local function filter(key: string): (value: any) -> ()
		return function(value)
			(filters :: any)[key] = value
			load(1)
		end
	end

	tab:AddTextbox({
		Name = "Search", Placeholder = "A game, or what it should do", Live = false, MaxLength = 80,
		Callback = function(text: string)
			filters.search = string.match(text, "^%s*(.-)%s*$") :: string
			load(1)
		end,
	})
	local group = tab:AddGroup({ Name = "Filters" })
	group:AddDropdown({
		Name = "Show", Options = { { true, "For this game" }, { false, "All games" } }, Default = true, Callback = filter("here"),
		Info = "For this game: also scripts that work in every game",
	})
	group:AddDropdown({
		Name = "First", Default = "views", Callback = filter("sort"),
		Options = { { "views", "Most viewed" }, { "likeCount", "Most liked" }, { "updatedAt", "Last updated" }, { "createdAt", "Newest" } },
	})
	group:AddToggle({ Name = "Only verified", Info = "By scriptblox.com. That doesn't mean it is safe.", Callback = filter("verified") })
	group:AddToggle({ Name = "Only without a key", Callback = filter("keyless") })
	tab:AddLabel(function()
		return state
	end, {
		Hidden = function()
			return state == ""
		end,
	})
	context.mount(ui.Row)
	local row = tab:AddRow()
	row:AddButton({
		Name = "Back",
		Disabled = function()
			return page <= 1
		end,
		Callback = function()
			load(page - 1)
		end,
	})
	row:AddButton({
		Name = "Next",
		Disabled = function()
			return page >= pages
		end,
		Callback = function()
			load(page + 1)
		end,
	})
	row:AddButton({
		Name = "Reload",
		Callback = function()
			load(page)
		end,
	})
	tab:AddLabel(function()
		return `Page {page} of {pages}. Players share these on scriptblox.com. This menu doesn't check them, so only run what you trust.`
	end)

	for index, card in ui.Cards do
		context.watch(card.Title, card.Card)
		local function button(object: TextButton, run: (item: Item) -> ())
			context.hoverBox(object)
			context.press(object, function()
				local item = items[index]
				if item then
					local ok, problem = pcall(run, item)
					if not ok and not context.destroyed() then
						context.toast(`{item.title}: {problem}`, "Error")
					end
				end
			end)
		end
		button(card.Run, function(item)
			if not agreed[item.code] then
				if not context.confirm(`Run "{item.title}"? A player shared it on scriptblox.com. A script can do anything your executor can, so only run what you trust.`) then
					return
				end
				agreed[item.code] = true
			end
			context.run(item.code, item.title)
			context.toast(`Started {item.title}`, "Success")
		end)
		card.Save.Visible, card.Copy.Visible = writefile ~= nil and isfolder ~= nil, setclipboard ~= nil
		button(card.Save, function(item)
			local name = `{Config.FileName(Config.CleanText(item.title, 60) or "Script")}.lua`
			if isfile(`{Config.ScriptFolder}/{name}`) and not context.confirm(`Replace the saved script {name}?`) then
				return
			end
			Config.MakeFolder(Config.ScriptFolder)
			writefile(`{Config.ScriptFolder}/{name}`, item.code)
			context.saved()
			context.toast(`Saved to {Config.ScriptFolder}/{name}`, "Success")
		end)
		button(card.Copy, function(item)
			setclipboard(item.code)
			context.toast("Copied to clipboard", "Success")
		end)
	end
	draw()

	return function()
		if not started then
			started = true
			if pictures then
				pcall(tidy)
			end
			load(1)
		end
	end
end

return Hub
