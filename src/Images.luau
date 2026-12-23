--!strict
-- The picture behind the controls: one from Roblox by its ID, or a file of the user's.
local Config = require("./Config")

local Images = {}

-- nil without the functions that files need
Images.Folder = if listfiles and getcustomasset and isfolder and makefolder then Config.ImageFolder else nil :: string?
Images.Fits = { "Fill", "Fit", "Stretch", "Tile" }

function Images.IsFile(name: string): boolean
	local ending = string.match(string.lower(name), "%.(%w+)$")
	return ending == "png" or ending == "jpg" or ending == "jpeg"
end

-- "" for none, a file's name, or the ID in a link. nil if it is none of these. The file may be gone.
function Images.Clean(value: any): string?
	local text = tostring(value)
	if text == "" or (Images.IsFile(text) and not string.find(text, "://", 1, true)) then
		return text
	end
	return string.match(text, "%d%d%d%d%d+")
end

function Images.Files(): { string }
	local files: { string } = {}
	for _, name in if Images.Folder then Config.NamesIn(Images.Folder) else {} do
		if Images.IsFile(name) then
			table.insert(files, name)
		end
	end
	return files
end

-- What to show for a clean value, the best one first. None if it is a file that isn't there.
function Images.Contents(value: string, folder: string?): { string }
	if Images.IsFile(value) then
		local ok, asset = pcall(function()
			return getcustomasset(`{folder or Config.ImageFolder}/{value}`)
		end)
		return if ok and asset then { asset } else {}
	end
	-- The number in a link is often that of a decal, which only the thumbnail works with. It is smaller.
	return { `rbxassetid://{value}`, `rbxthumb://type=Asset&id={value}&w=420&h=420` }
end

return Images
