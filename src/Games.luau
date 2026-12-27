--!strict
-- Roblox's lists of games and the player's friends, for Console.luau, and joining them.
-- All of it but Join waits for an answer, and errors with a text for the user.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local TeleportService = game:GetService("TeleportService")

local Games = {}

-- universe: what Roblox counts as the game. place: the one that is joined.
export type Game = { universe: number, place: number, name: string, playing: number?, liked: number? } -- liked: percent
export type Row = { name: string, games: { Game } }
export type Details = {
	game: Game,
	about: string,
	by: string,
	visits: number,
	favorites: number,
	most: number, -- players on a server
	pictures: { string },
}
-- place, server: where they play, if they let others follow
export type Friend = { id: number, name: string, status: string, online: boolean, place: number?, server: string? }

Games.Failed = "Could not connect to ROBLOX. Please try again later."
local KEPT = 300 -- seconds, for the lists

local function get(url: string): any
	local ok, answer = pcall(function()
		return HttpService:JSONDecode((game :: any):HttpGet(url))
	end)
	if not ok or type(answer) ~= "table" then
		error(Games.Failed, 0)
	end
	return answer
end

local function likedOf(up: any, down: any): number?
	if type(up) ~= "number" or type(down) ~= "number" or up + down == 0 then
		return nil
	end
	return math.floor(up / (up + down) * 100 + 0.5)
end
local function gamesIn(list: any): { Game }
	local games: { Game } = {}
	for _, raw in if type(list) == "table" then list else {} do
		if type(raw) == "table" and type(raw.universeId) == "number" and type(raw.rootPlaceId) == "number" then
			table.insert(games, {
				universe = raw.universeId,
				place = raw.rootPlaceId,
				name = tostring(raw.name),
				playing = tonumber(raw.playerCount),
				liked = likedOf(raw.totalUpVotes, raw.totalDownVotes),
			})
		end
	end
	return games
end

local rows: { Row }, readAt = {}, -math.huge
function Games.Rows(): { Row }
	if os.clock() - readAt > KEPT then
		local new: { Row } = {}
		local answer = get("https://apis.roblox.com/explore-api/v1/get-sorts?sessionId=1&device=computer&country=all")
		for _, sort in if type(answer.sorts) == "table" then answer.sorts else {} do
			local games = gamesIn(sort.games)
			if #games > 0 then
				table.insert(new, { name = tostring(sort.sortDisplayName), games = games })
			end
		end
		rows, readAt = new, os.clock()
	end
	return rows
end

function Games.Search(text: string): { Game }
	local found: { Game } = {}
	local answer = get(`https://apis.roblox.com/search-api/omni-search?searchQuery={HttpService:UrlEncode(text)}&sessionId=1&pageType=all`)
	for _, group in if type(answer.searchResults) == "table" then answer.searchResults else {} do
		if group.contentGroupType == "Game" then
			local games = gamesIn(group.contents)
			table.move(games, 1, #games, #found + 1, found)
		end
	end
	return found
end

-- Only what others may see of them, too
function Games.Favorites(): { Game }
	local found: { Game } = {}
	local answer = get(`https://games.roblox.com/v2/users/{(Players.LocalPlayer :: Player).UserId}/favorite/games?limit=50`)
	for _, raw in if type(answer.data) == "table" then answer.data else {} do
		local place = if type(raw.rootPlace) == "table" then raw.rootPlace.id else nil
		if type(raw.id) == "number" and type(place) == "number" then
			table.insert(found, { universe = raw.id, place = place, name = tostring(raw.name) })
		end
	end
	return found
end

function Games.UniverseOf(place: number): number
	local universe = get(`https://apis.roblox.com/universes/v1/places/{place}/universe`).universeId
	if type(universe) ~= "number" then
		error(Games.Failed, 0)
	end
	return universe
end

function Games.Details(universe: number): Details
	local answer = get(`https://games.roblox.com/v1/games?universeIds={universe}`)
	local raw = if type(answer.data) == "table" then answer.data[1] else nil
	if type(raw) ~= "table" or type(raw.rootPlaceId) ~= "number" then
		error(Games.Failed, 0)
	end
	-- The rest is only decoration: without it, the page still works
	local liked: number? = nil
	pcall(function()
		local votes = get(`https://games.roblox.com/v1/games/votes?universeIds={universe}`).data[1]
		liked = likedOf(votes.upVotes, votes.downVotes)
	end)
	local pictures = {}
	pcall(function()
		for _, picture in get(`https://games.roblox.com/v2/games/{universe}/media`).data do
			if type(picture.imageId) == "number" then
				table.insert(pictures, `rbxassetid://{picture.imageId}`)
			end
		end
	end)
	return {
		game = { universe = universe, place = raw.rootPlaceId, name = tostring(raw.name), playing = tonumber(raw.playing), liked = liked },
		about = if type(raw.description) == "string" then raw.description else "",
		by = if type(raw.creator) == "table" then tostring(raw.creator.name) else "",
		visits = tonumber(raw.visits) or 0,
		favorites = tonumber(raw.favoritedCount) or 0,
		most = tonumber(raw.maxPlayers) or 0,
		pictures = pictures,
	}
end

-- All of them: first those who play something, then the others who are online
function Games.Friends(): { Friend }
	local me = Players.LocalPlayer :: Player
	local ok, list = pcall(function()
		return me:GetFriendsOnlineAsync(200)
	end)
	if not ok then
		error(Games.Failed, 0)
	end
	local friends: { Friend } = {}
	local known: { [number]: boolean } = {}
	for _, raw: any in list do
		local place = tonumber(raw.PlaceId)
		known[raw.VisitorId] = true
		table.insert(friends, {
			id = raw.VisitorId,
			name = if raw.DisplayName and raw.DisplayName ~= "" then raw.DisplayName else tostring(raw.UserName),
			status = if raw.LastLocation and raw.LastLocation ~= "" then raw.LastLocation else "Online",
			online = true,
			place = place,
			server = if place and type(raw.GameId) == "string" then raw.GameId else nil,
		})
	end
	pcall(function() -- without an answer, those who are online are better than nothing
		local pages = Players:GetFriendsAsync(me.UserId)
		while true do
			for _, raw: any in pages:GetCurrentPage() do
				if not known[raw.Id] then
					known[raw.Id] = true
					local name = if raw.DisplayName and raw.DisplayName ~= "" then raw.DisplayName else tostring(raw.Username)
					table.insert(friends, { id = raw.Id, name = name, status = "Offline", online = false })
				end
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	table.sort(friends, function(a, b)
		if (a.place ~= nil) ~= (b.place ~= nil) then
			return a.place ~= nil
		elseif a.online ~= b.online then
			return a.online
		end
		return string.lower(a.name) < string.lower(b.name)
	end)
	return friends
end

-- Roblox asks for a like or a dislike of the game this runs in. There is no way to rate another one.
-- Returns whether the player did it
function Games.Rate(): boolean
	local result = (SocialService :: any):PromptRateExperienceAsync().Name
	if result == "NotAllowed" or result == "Failed" then
		error("Roblox doesn't let you rate this game now", 0)
	end
	return result == "Completed"
end

function Games.Icon(universe: number): string
	return `rbxthumb://type=GameIcon&id={universe}&w=150&h=150`
end
function Games.Face(user: number): string
	return `rbxthumb://type=AvatarHeadShot&id={user}&w=150&h=150`
end

-- 1234567: "1.2M"
function Games.Short(number: number): string
	for _, step in { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } :: { { any } } do
		if number >= step[1] then
			local text = string.format("%.1f", math.floor(number / step[1] * 10) / 10)
			return string.gsub(text, "%.0$", "") .. step[2]
		end
	end
	return tostring(number)
end

-- Leaves this game for another. failed: it stays here, and why
function Games.Join(place: number, server: string?, failed: (why: string) -> ())
	local me = Players.LocalPlayer :: Player
	local connection: RBXScriptConnection
	connection = TeleportService.TeleportInitFailed:Connect(function(player, _, message)
		if player == me then
			connection:Disconnect()
			failed(message)
		end
	end)
	local ok, problem = pcall(function()
		if server then
			TeleportService:TeleportToPlaceInstance(place, server, me)
		else
			TeleportService:Teleport(place, me)
		end
	end)
	if not ok then
		connection:Disconnect()
		failed(tostring(problem))
	end
end

return Games
