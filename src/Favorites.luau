--!strict
-- The Favorites tab: a star on every control, and the ones that have it together in one place.
-- The controls themselves move to the tab while it shows. A second one of each would have to be kept the same.
local Builder = require("./Builder")

local Favorites = {}

-- root: a control's slot, or the whole row it is in. text: what the search looks in.
-- group: folds what is in it. all: its own name matches. Returns whether the search found something in it.
export type Slot = {
	root: Frame,
	cover: GuiObject,
	text: string,
	hidden: boolean?,
	off: boolean?, -- its own Disabled
	group: ((all: boolean) -> boolean)?,
	slots: { Slot }?, -- of a group
	within: Slot?, -- the group it is in
	-- for favorites
	home: Instance,
	order: number, -- there
	key: string?, -- what it is saved as
	plain: boolean?, -- only text
	star: TextButton?,
	hot: boolean?,
	away: boolean?, -- it is in the Favorites tab now
}
export type Section = {
	name: string,
	card: Frame,
	pane: ScrollingFrame,
	slots: { Slot },
	hit: boolean, -- the search found something in it
	fold: () -> (), -- shows the slots that match the search and aren't collapsed
	expanded: () -> boolean,
}
export type Context = {
	saved: { [string]: boolean }, -- by a slot's key
	sections: { Section }, -- the first is that of the controls above the tabs
	together: (tab: string) -> boolean, -- whether the favorites are in that tab now, or where they belong
	focused: () -> GuiObject?, -- what a gamepad is on
	focus: (within: Instance) -> (),
	onHover: (object: GuiObject, paint: (hot: boolean) -> ()) -> (),
	playSound: (effect: string, always: boolean?) -> (),
	destroyed: () -> boolean,
	arranged: () -> (), -- a tab may have other controls now
	changed: () -> (), -- the user added or removed one
}
export type Favorites = {
	Use: (section: Section) -> (), -- that of the tab. Without it there are no stars.
	Tab: () -> string?, -- its name
	Any: () -> boolean, -- there are favorites
	Away: { Slot }, -- what is in the tab now
	Show: (slot: Slot) -> (), -- one of those: shows or hides it, and greys it out
	Place: () -> (), -- moves them to where they are now
	Arrange: () -> (), -- the same, and shows what changed by it
	ArrangeSoon: () -> (),
	ToggleFocused: () -> (), -- adds or removes what a gamepad is on
}

function Favorites.New(context: Context): Favorites
	local saved = context.saved
	local target: Section? = nil -- the Favorites tab, once the script adds it
	local anyFavorite = false
	local away: { Slot } = {} -- what is there now
	local arrange: () -> ()
	-- Out of its group, it is still hidden and greyed out with it
	local function show(slot: Slot)
		local hidden, off = false, false
		local at: Slot? = slot
		while at do
			hidden, off = hidden or at.hidden == true, off or at.off == true
			at = at.within
		end
		slot.root.Visible = not hidden and target ~= nil and target.expanded()
		slot.cover.Visible = off
	end
	local function paintStar(slot: Slot)
		local star = slot.star
		if star then
			local on = saved[slot.key :: string] == true
			star.Visible = on or slot.hot == true
			star.TextTransparency = if on then 0 else 0.6
		end
	end
	local function toggle(slot: Slot)
		local key = slot.key :: string
		local on = not saved[key]
		saved[key] = if on then true else nil
		context.playSound(if on then "On" else "Off")
		arrange()
		context.changed()
	end
	local function placeAll()
		local tab = target
		if not tab then
			return
		end
		-- With every section in sight, a favorite is only in the tab. A search finds it where it belongs.
		local here = context.together(tab.name)
		local place = 1 -- the heading
		anyFavorite = false
		table.clear(away)
		local function visit(slots: { Slot }, path: string, inFavorite: boolean)
			local seen: { [string]: number } = {}
			for _, slot in slots do
				if slot.plain then
					continue
				end
				place += 1
				local key = `{path}/{slot.text}`
				seen[key] = (seen[key] or 0) + 1
				if seen[key] > 1 then
					key = `{key} {seen[key]}`
				end
				slot.key = key
				if not slot.star then
					local star = Builder.Star()
					star.Parent = slot.root
					slot.star = star
					context.onHover(slot.root, function(hot)
						slot.hot = hot
						paintStar(slot)
					end)
					star.Activated:Connect(function()
						toggle(slot)
					end)
				end
				local favorite = saved[key] == true
				anyFavorite = anyFavorite or favorite
				local goes = here and favorite and not inFavorite
				if goes ~= (slot.away == true) then
					slot.away, slot.hot = goes, false
					slot.root.Parent = if goes then tab.card else slot.home
					slot.cover.Visible = slot.off == true
				end
				slot.root.LayoutOrder = if goes then place else slot.order
				if goes then
					table.insert(away, slot)
				end
				paintStar(slot)
				if slot.slots then
					visit(slot.slots, key, inFavorite or favorite)
				end
			end
		end
		for index, section in context.sections do
			if index > 1 then -- those above the tabs always show
				visit(section.slots, section.name, false)
			end
		end
	end
	function arrange()
		placeAll()
		for _, section in context.sections do
			section.fold()
		end
		context.arranged()
	end
	local arranging = false
	local function arrangeSoon() -- once for all controls that a script adds
		if target and not arranging then
			arranging = true
			task.defer(function()
				arranging = false
				if not context.destroyed() then
					arrange()
				end
			end)
		end
	end
	-- The smallest thing with a star around an object
	local function slotOf(object: GuiObject, slots: { Slot }): Slot?
		for _, slot in slots do
			local inner = if slot.slots then slotOf(object, slot.slots) else nil
			if inner then
				return inner
			elseif slot.star and object:IsDescendantOf(slot.root) then
				return slot
			end
		end
		return nil
	end
	local function toggleFocused()
		local object = context.focused()
		for _, section in if object then context.sections else {} do
			local slot = slotOf(object :: GuiObject, section.slots)
			if slot then
				local at = table.find(away, slot)
				toggle(slot)
				local near = if at then away[at] or away[at - 1] else nil
				if near then
					context.focus(near.root) -- it left the tab: on to the next one
				end
				return
			end
		end
	end

	return {
		Use = function(section)
			local fold = section.fold
			section.fold = function()
				fold()
				for _, slot in away do
					show(slot)
				end
			end
			target = section
		end,
		Tab = function()
			return if target then target.name else nil
		end,
		Any = function()
			return anyFavorite
		end,
		Away = away,
		Show = show,
		Place = placeAll,
		Arrange = arrange,
		ArrangeSoon = arrangeSoon,
		ToggleFocused = toggleFocused,
	}
end

return Favorites
