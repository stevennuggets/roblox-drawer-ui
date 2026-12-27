--!strict
-- The moving worlds behind Roblox's old main menu, and the room of its avatar editor, for Console.luau.
-- They belong to Roblox and aren't part of this library: it shows them if they are in Config.ConsoleFolder.
-- What moves in a world, and the camera's ways through it, are attributes in its file.
local RunService = game:GetService("RunService")

local Config = require("./Config")

local Scenery = {}

local WORLDS = { "City", "Space", "Volcano" }
local STAY = 60 -- seconds in each of them
local FIRST, FADE = 4, 1.7 -- seconds from the night: the first time, and between them
local FAR = 1000 -- studs to the sky
-- Roblox showed the worlds in one blue, and faded to a darker one. Their files are grey
local BLUE, NIGHT = Color3.fromRGB(30, 64, 90), Color3.fromRGB(16, 34, 48)

export type World = { Frame: Frame, Destroy: () -> () }

-- What Roblox can load that file by, or nil if it isn't there
function Scenery.File(name: string): string?
	local ok, asset = pcall(function(): string?
		local path = `{Config.ConsoleFolder}/{name}`
		return if isfile(path) then getcustomasset(path) else nil
	end)
	return if ok then asset else nil
end

-- A copy of that scene, or nil. Waits for the file.
function Scenery.Load(name: string): Model?
	local ok, found = pcall(function(): any
		local asset = Scenery.File(`{name}.rbxm`)
		if not asset then
			return nil
		end
		if getobjects then
			return getobjects(asset)[1]
		end
		local place: any = game
		return place:GetObjects(asset)[1]
	end)
	local model: any = found
	return if ok and model and model:IsA("Model") then model else nil
end
function Scenery.Has(name: string): boolean
	local ok, there = pcall(function()
		return getcustomasset ~= nil and isfile(`{Config.ConsoleFolder}/{name}.rbxm`)
	end)
	return ok and there
end

local function view(parent: Instance, ambient: Color3, light: Color3): (ViewportFrame, Camera)
	local frame = Instance.new("ViewportFrame")
	frame.Size, frame.BackgroundTransparency, frame.BorderSizePixel = UDim2.fromScale(1, 1), 1, 0
	frame.Ambient, frame.LightColor, frame.LightDirection = ambient, light, Vector3.new(-0.5, -1, -0.35)
	frame.ImageColor3 = BLUE
	local camera = Instance.new("Camera")
	camera.FieldOfView = 70
	camera.VRTiltAndRollEnabled = true -- else it can't look up or down in VR
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	return frame, camera
end

-- Roblox draws no sky in a ViewportFrame. The pictures fit together in this order: turning right, Ft Lf Bk Rt
local SKY = {
	{ "Ft", -Vector3.zAxis, Vector3.yAxis }, { "Lf", Vector3.xAxis, Vector3.yAxis },
	{ "Bk", Vector3.zAxis, Vector3.yAxis }, { "Rt", -Vector3.xAxis, Vector3.yAxis },
	{ "Up", Vector3.yAxis, Vector3.xAxis }, { "Dn", -Vector3.yAxis, -Vector3.xAxis },
} :: { { any } }
local function sky(model: Model, parent: Instance)
	for _, side in SKY do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Color = true, Color3.new()
		wall.Size = Vector3.new(FAR * 2, FAR * 2, 1)
		wall.CFrame = CFrame.lookAt(side[2] * FAR, Vector3.zero, side[3])
		local picture = Instance.new("Decal")
		picture.Face = Enum.NormalId.Front
		picture.Texture = Scenery.File(`{model:GetAttribute(`Sky{side[1]}`)}.jpg`) or ""
		picture.Parent = wall
		wall.Parent = parent
	end
end

-- Roblox draws no terrain in a ViewportFrame either: it is in files of its own, as meshes
local function terrain(model: Model)
	for _, mesh in model:GetDescendants() do
		local part = mesh.Parent :: Instance
		local shape, ground = part:GetAttribute("Mesh"), part:GetAttribute("Ground")
		if shape and mesh:IsA("SpecialMesh") then
			mesh.MeshId = Scenery.File(`{shape}.mesh`) or ""
			mesh.TextureId = if ground then Scenery.File(`ground-{ground}.png`) or "" else ""
		end
	end
end

-- Everything in it that has a motion: at(seconds) puts it where it is then
local function motions(model: Model): { (at: number) -> () }
	local list: { (at: number) -> () } = {}
	for _, object: any in model:GetDescendants() do
		local half, slide, spin = object:GetAttribute("BlinkHalf"), object:GetAttribute("Slide"), object:GetAttribute("Spin")
		if half then
			local rest, by = object.Transparency, object:GetAttribute("BlinkBy")
			local period, start = object:GetAttribute("BlinkPeriod"), object:GetAttribute("BlinkAt")
			table.insert(list, function(at)
				local part = (at - start) % period / half
				object.Transparency = math.min(1, rest + by * math.max(0, if part < 1 then part else 2 - part))
			end)
		elseif slide then
			-- It is on its way for a part of the time, then waits at the end
			local rest, every = object:GetPivot(), object:GetAttribute("SlideTime")
			local start, long = object:GetAttribute("SlideAt") or 0, object:GetAttribute("SlideFor") or every
			table.insert(list, function(at)
				object:PivotTo(rest + slide * math.min(1, (at - start) % every / long))
			end)
		elseif spin then
			local middle = object:GetAttribute("SpinAt") :: CFrame
			local bob = object:GetAttribute("Bob") or Vector3.zero -- how far up and down, how fast, and from where
			local rest = middle:Inverse() * object:GetPivot()
			table.insert(list, function(at)
				object:PivotTo(middle * CFrame.Angles(spin.X * at, spin.Y * at, spin.Z * at) * CFrame.new(0, bob.X * math.sin(bob.Y * at + bob.Z), 0) * rest)
			end)
		end
	end
	return list
end

type Place = { frame: Frame, look: (at: CFrame) -> (), motions: { (at: number) -> () }, way: { CFrame } }

-- One smooth way past all of them, from the first to the last. part: 0 to 1
local function along(way: { CFrame }, part: number): CFrame
	local points = table.clone(way)
	for last = #points - 1, 1, -1 do
		for index = 1, last do
			points[index] = points[index]:Lerp(points[index + 1], part)
		end
	end
	return points[1]
end

-- shown: it only moves then. still: for those who want no motion
function Scenery.World(shown: () -> boolean, still: () -> boolean): World
	local whole = Instance.new("Frame")
	whole.Name, whole.Size, whole.BackgroundTransparency = "World", UDim2.fromScale(1, 1), 1
	local black = Instance.new("Frame")
	black.Name, black.Size, black.ZIndex = "Black", UDim2.fromScale(1, 1), 2
	black.BackgroundColor3, black.BorderSizePixel = NIGHT, 0
	black.Parent = whole

	local places: { Place } = {}
	local at, now = 0, 1 -- seconds, in all and in which place
	local connection: RBXScriptConnection? = nil
	local gone = false
	local function draw()
		local place = places[now]
		if not place then
			return
		end
		for _, other in places do
			other.frame.Visible = other == place
		end
		local part = at % STAY
		place.look(along(place.way, part / STAY))
		local light = math.min(part / (if at < STAY then FIRST else FADE), (STAY - part) / FADE, 1)
		black.BackgroundTransparency = if still() then 1 else light * light * (3 - 2 * light)
	end
	task.spawn(function()
		for _, name in WORLDS do
			local model = Scenery.Load(name)
			if gone then
				return
			elseif not model then
				continue
			end
			local frame = Instance.new("Frame")
			frame.Name, frame.Size, frame.BackgroundTransparency, frame.Visible = name, UDim2.fromScale(1, 1), 1, false
			local behind, behindCamera = view(frame, Color3.new(1, 1, 1), Color3.new())
			sky(model, behind)
			terrain(model)
			local ambient = model:GetAttribute("Ambient") :: Color3
			local front, camera = view(frame, ambient:Lerp(Color3.new(1, 1, 1), 0.35), Color3.fromRGB(235, 225, 210))
			front.ZIndex = 2
			local way = {}
			while model:GetAttribute(`From{#way / 2 + 1}`) do
				local index = #way / 2 + 1
				table.insert(way, model:GetAttribute(`From{index}`) :: CFrame)
				table.insert(way, model:GetAttribute(`To{index}`) :: CFrame)
			end
			table.insert(places, {
				frame = frame,
				look = function(place)
					camera.CFrame, behindCamera.CFrame = place, place.Rotation
				end,
				motions = motions(model),
				way = way,
			})
			model.Parent = front
			frame.Parent = whole
			draw()
		end
		if #places == 0 then
			whole.Visible = false
			return
		end
		connection = RunService.RenderStepped:Connect(function(seconds)
			if not shown() or not whole.Visible or still() then
				return
			end
			local before = at // STAY
			at += seconds
			if at // STAY ~= before then
				now = now % #places + 1
			end
			for _, move in places[now].motions do
				move(at)
			end
			draw()
		end)
	end)
	return {
		Frame = whole,
		Destroy = function()
			gone = true
			if connection then
				connection:Disconnect()
			end
		end,
	}
end

return Scenery
