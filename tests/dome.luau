-- Where the windows in VR go and snap to: lune run tests/dome
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local V2, V3, CF = roblox.Vector2, roblox.Vector3, roblox.CFrame
local Dome = luau.load(luau.compile(fs.readFile("src/Dome.luau")), { environment = { Vector2 = V2, Vector3 = V3, CFrame = CF } })()
local deg, rad = math.deg, math.rad

local function is(got, want, what)
	if got ~= want then error(`{what}: expected {want}, got {got}`, 0) end
end
local function text(at) return `{math.round(deg(at.X) * 10) / 10} {math.round(deg(at.Y) * 10) / 10}` end

local dome = { frame = CF.new(3, 5, -2) * CF.Angles(0, 1, 0), radius = 2, curve = 1 }
for _, at in { V2.new(0, 0), V2.new(0.7, 0.4), V2.new(-2, -0.6) } do
	local place = Dome.At(dome, at)
	is(text(Dome.Angles(dome, place.Position)), text(at), "there and back")
	is(math.round((place.Position - dome.frame.Position).Magnitude * 1000), 2000, "as far away")
	local hand = CF.lookAt(V3.new(3.4, 4.5, -2.2), place.Position)
	is(text(Dome.Hit(dome, hand)), text(at), "where a hand beside the middle points at")
end
is(math.round(deg(Dome.Turn(rad(350)))), -10, "the short way around")

local gap = deg(0.06 / 2)
local function area(x, y) return { at = V2.new(rad(x), rad(y)), wide = rad(10), up = rad(8), down = rad(12) } end
local menu = area(0, 0)
local function snap(x, y, ...) return text(Dome.SnapTo(dome, area(x, y), { menu, ... })) end
is(snap(24, 2), `{math.round((20 + gap) * 10) / 10} 0`, "to its right, as high")
is(snap(-19, -3), "-21.7 0", "to its left")
is(snap(24, 7), "21.7 7", "next to it, but not as high")
is(snap(2, 20), "0 21.7", "above it, past the bar of the upper one")
is(snap(-3, -23), "0 -21.7", "below it")
is(snap(40, 2), "40 2", "too far away")
is(snap(1, 1), "1 1", "not on top of it")
is(snap(24, 40), "24 40", "not next to it, far above")
is(snap(42, 1, area(21.7, 0)), "43.4 0", "to another window")

-- larger, from eyes that aren't in its middle: what they see stays as large
local eyes = V3.new(0, 5, 0)
local flat = { frame = CF.new(0, 5, 2), radius = 4, curve = 0.5 }
local spot = V2.new(0.3, 0.2)
local function seen() return (Dome.At(flat, spot).Position - eyes).Unit end
local was = seen()
Dome.Resize(flat, eyes, 3)
is(`{flat.radius} {(seen() - was).Magnitude < 1e-5} {math.round((Dome.At(flat, V2.zero).Position - eyes).Magnitude * 1000)}`, "6 true 3000", "resized")
print("ok")
