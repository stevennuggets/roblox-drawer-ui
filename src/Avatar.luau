--!strict
-- What the player's avatar wears, for the editor in Console.luau. Nothing is saved before Roblox has asked the player.
local AvatarEditorService = game:GetService("AvatarEditorService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Avatar = {}

export type Item = { id: number, name: string, kind: string } -- kind: of Enum.AvatarAssetType
-- kinds: what is in the inventory. special: something else to pick from
-- look: how high the camera looks, and from how far
export type Look = { high: number, far: number }
export type Page = { name: string, kinds: { string }?, special: string?, look: Look? }
export type Category = { name: string, icon: string, pages: { Page } }

-- In a HumanoidDescription, by kind. The other kinds are accessories.
local PROPERTIES: { [string]: string } = {
	Shirt = "Shirt", Pants = "Pants", TShirt = "GraphicTShirt", Face = "Face", Head = "Head", DynamicHead = "Head",
	Torso = "Torso", LeftArm = "LeftArm", RightArm = "RightArm", LeftLeg = "LeftLeg", RightLeg = "RightLeg",
	IdleAnimation = "IdleAnimation", WalkAnimation = "WalkAnimation", RunAnimation = "RunAnimation", JumpAnimation = "JumpAnimation",
	FallAnimation = "FallAnimation", ClimbAnimation = "ClimbAnimation", SwimAnimation = "SwimAnimation",
}
-- Clothes that fit any body
local LAYERED = {
	"TShirtAccessory", "ShirtAccessory", "SweaterAccessory", "JacketAccessory", "PantsAccessory", "ShortsAccessory",
	"DressSkirtAccessory", "LeftShoeAccessory", "RightShoeAccessory",
}
local HATS = 3 -- at most

local HAIR, FACE, NECK, CHEST = { high = 4.5, far = 7.5 }, { high = 4.5, far = 4.5 }, { high = 3.9, far = 6.5 }, { high = 3.2, far = 7.5 }
local HIP, LEGS = { high = 2.2, far = 6.5 }, { high = 1.6, far = 7.5 }
local LOOKS: { [string]: Look } = {
	Hats = HAIR, Hair = HAIR, Face = FACE, Faces = FACE, Heads = FACE, Neck = NECK, Shoulder = NECK, Waist = HIP,
	Front = CHEST, Back = CHEST, Shirts = CHEST, Jackets = CHEST, ["T-Shirts"] = CHEST, Torsos = CHEST, ["Left Arms"] = CHEST, ["Right Arms"] = CHEST,
	Pants = LEGS, Shoes = LEGS, ["Left Legs"] = LEGS, ["Right Legs"] = LEGS,
}
local function page(name: string, ...: string): Page
	return { name = name, kinds = { ... }, look = LOOKS[name] }
end
Avatar.Categories = {
	{ name = "Recent", icon = "recent", pages = {
		page("Recent", "Hat", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShoulderAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
			"Shirt", "Pants", "TShirt", "Face", "DynamicHead", table.unpack(LAYERED)),
	} },
	{ name = "Clothing", icon = "clothing", pages = {
		page("Hats", "Hat"),
		page("Hair", "HairAccessory"),
		page("Face", "FaceAccessory"),
		page("Neck", "NeckAccessory"),
		page("Shoulder", "ShoulderAccessory"),
		page("Front", "FrontAccessory"),
		page("Back", "BackAccessory"),
		page("Waist", "WaistAccessory"),
		page("Shirts", "Shirt", "TShirtAccessory", "ShirtAccessory"),
		page("Jackets", "JacketAccessory", "SweaterAccessory"),
		page("T-Shirts", "TShirt"),
		page("Pants", "Pants", "PantsAccessory", "ShortsAccessory", "DressSkirtAccessory"),
		page("Shoes", "LeftShoeAccessory", "RightShoeAccessory"),
	} },
	{ name = "Body", icon = "body", pages = {
		{ name = "Skin Tone", special = "Skin" },
		{ name = "Scale", special = "Scale" },
		page("Faces", "Face"),
		page("Heads", "Head", "DynamicHead"),
		page("Torsos", "Torso"),
		page("Left Arms", "LeftArm"),
		page("Right Arms", "RightArm"),
		page("Left Legs", "LeftLeg"),
		page("Right Legs", "RightLeg"),
	} },
	{ name = "Animation", icon = "animation", pages = {
		page("Idle", "IdleAnimation"),
		page("Walk", "WalkAnimation"),
		page("Run", "RunAnimation"),
		page("Jump", "JumpAnimation"),
		page("Fall", "FallAnimation"),
		page("Climb", "ClimbAnimation"),
		page("Swim", "SwimAnimation"),
	} },
	{ name = "Outfits", icon = "costume", pages = { { name = "Outfits", special = "Outfits" } } },
} :: { Category }

Avatar.Scales = { -- key: in Roblox's rules. The limits are for when those can't be read
	{ name = "Height", key = "Height", property = "HeightScale", min = 0.9, max = 1.05 },
	{ name = "Width", key = "Width", property = "WidthScale", min = 0.7, max = 1 },
	{ name = "Head", key = "Head", property = "HeadScale", min = 0.95, max = 1 },
	{ name = "Proportions", key = "Proportion", property = "ProportionScale", min = 0, max = 1 },
	{ name = "Body Type", key = "BodyType", property = "BodyTypeScale", min = 0, max = 1 },
}

function Avatar.Wears(description: HumanoidDescription, item: Item): boolean
	local property = PROPERTIES[item.kind]
	if property then
		return (description :: any)[property] == item.id
	end
	for _, accessory: any in description:GetAccessories(true) do
		if accessory.AssetId == item.id then
			return true
		end
	end
	return false
end

-- Puts it on, instead of what doesn't go with it, or takes it off
function Avatar.Toggle(description: HumanoidDescription, item: Item)
	local worn = Avatar.Wears(description, item)
	local property = PROPERTIES[item.kind]
	if property then
		(description :: any)[property] = if worn then 0 else item.id
		return
	end
	local kind = AvatarEditorService:GetAccessoryType((Enum.AvatarAssetType :: any)[item.kind])
	local list: { any } = {}
	local same, top = 0, 0
	for _, accessory: any in description:GetAccessories(true) do
		if accessory.AssetId ~= item.id then
			table.insert(list, accessory)
			same += if accessory.AccessoryType == kind then 1 else 0
			top = math.max(top, accessory.Order or 0)
		end
	end
	if not worn then
		local most = if item.kind == "Hat" then HATS else 1
		for index = 1, #list do
			if same >= most and list[index].AccessoryType == kind then -- the one it has the longest
				table.remove(list, index)
				break
			end
		end
		local layered = table.find(LAYERED, item.kind) ~= nil
		table.insert(list, { AssetId = item.id, AccessoryType = kind, IsLayered = layered, Order = if layered then top + 1 else nil })
	end
	description:SetAccessories(list, true)
end

function Avatar.Skin(description: HumanoidDescription, color: Color3)
	for _, part in { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" } do
		(description :: any)[`{part}Color`] = color
	end
end
function Avatar.Scale(description: HumanoidDescription, property: string, value: number)
	(description :: any)[property] = value
	if property == "WidthScale" then
		description.DepthScale = 1 - (1 - value) / 2 -- as Roblox's own editor does
	end
end

-- --- these wait for an answer ---
function Avatar.Load(): HumanoidDescription
	return Players:GetHumanoidDescriptionFromUserIdAsync((Players.LocalPlayer :: Player).UserId)
end

-- R6 or R15. It is saved with the rest, so a wrong one would change the avatar: this errors instead of guessing
function Avatar.Rig(): Enum.HumanoidRigType
	local user = (Players.LocalPlayer :: Player).UserId
	local answer = HttpService:JSONDecode((game :: any):HttpGet(`https://avatar.roblox.com/v1/users/{user}/avatar`))
	return if answer.playerAvatarType == "R6" then Enum.HumanoidRigType.R6
		elseif answer.playerAvatarType == "R15" then Enum.HumanoidRigType.R15
		else error("Roblox didn't say if it is R6 or R15", 0)
end

local rules: any = nil
-- The colors to pick from, and the limits of a scale by its key
function Avatar.Rules(): any
	rules = rules or AvatarEditorService:GetAvatarRulesAsync()
	return rules
end

-- Roblox asks the player first. Returns whether it was done
local function ask(completed: any, prompt: () -> ()): boolean
	local asker = coroutine.running()
	local connection = completed:Once(function(result: Enum.AvatarPromptResult)
		task.spawn(asker, result == Enum.AvatarPromptResult.Success)
	end)
	local ok, problem = pcall(prompt)
	if not ok then
		connection:Disconnect()
		error(problem, 0)
	end
	return coroutine.yield()
end

-- Whether that game is one of the player's favorites. Roblox keeps them with those for avatar items. place: its first one
function Avatar.Favorite(place: number): boolean
	return AvatarEditorService:GetFavoriteAsync(place, Enum.AvatarItemType.Asset)
end
function Avatar.SetFavorite(place: number, on: boolean): boolean
	return ask(AvatarEditorService.PromptSetFavoriteCompleted, function()
		AvatarEditorService:PromptSetFavorite(place, Enum.AvatarItemType.Asset, on)
	end)
end

-- Some executors may read the inventory right away, else the player is asked
local function allowed<T>(read: () -> T): T
	local ok, result = pcall(read)
	if ok then
		return result
	end
	ask(AvatarEditorService.PromptAllowInventoryReadAccessCompleted, function()
		AvatarEditorService:PromptAllowInventoryReadAccess()
	end)
	return read() -- after a no, that errors
end

-- more: reads the next ones, nil if there are none
export type List = { items: { Item }, more: (() -> List)? }
local function listOf(pages: any): List
	local items: { Item } = {}
	for _, raw in pages:GetCurrentPage() do
		table.insert(items, { id = raw.AssetId or raw.Id, name = raw.Name, kind = raw.AssetType or "Outfit" })
	end
	return {
		items = items,
		more = if pages.IsFinished then nil else function()
			pages:AdvanceToNextPageAsync()
			return listOf(pages)
		end,
	}
end
function Avatar.Inventory(kinds: { string }): List
	local types = {}
	for _, kind in kinds do
		table.insert(types, (Enum.AvatarAssetType :: any)[kind])
	end
	return allowed(function()
		return listOf(AvatarEditorService:GetInventoryAsync(types))
	end)
end
function Avatar.Outfits(): List
	return allowed(function()
		return listOf(AvatarEditorService:GetOutfitsAsync(Enum.OutfitSource.Created, Enum.OutfitType.Avatar))
	end)
end
-- The same as anybody may see them: Roblox doesn't ask the player
function Avatar.Closet(): { Item }
	local items: { Item } = {}
	local answer = HttpService:JSONDecode((game :: any):HttpGet(`https://avatar.roblox.com/v2/avatar/users/{(Players.LocalPlayer :: Player).UserId}/outfits?page=1&itemsPerPage=50&isEditable=true`))
	for _, raw in answer.data do
		table.insert(items, { id = raw.id, name = tostring(raw.name), kind = "Outfit" })
	end
	return items
end
function Avatar.Outfit(id: number): HumanoidDescription
	return Players:GetHumanoidDescriptionFromOutfitIdAsync(id)
end

function Avatar.Model(description: HumanoidDescription, rig: Enum.HumanoidRigType): Model
	return Players:CreateHumanoidModelFromDescriptionAsync(description, rig)
end

function Avatar.Save(description: HumanoidDescription, rig: Enum.HumanoidRigType): boolean
	return ask(AvatarEditorService.PromptSaveAvatarCompleted, function()
		AvatarEditorService:PromptSaveAvatar(description, rig)
	end)
end
function Avatar.SaveOutfit(description: HumanoidDescription, rig: Enum.HumanoidRigType): boolean
	return ask(AvatarEditorService.PromptCreateOutfitCompleted, function()
		(AvatarEditorService :: any):PromptCreateOutfit(description, rig)
	end)
end

return Avatar
