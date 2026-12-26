--!strict
-- The windows in VR are on a dome around the player, turned to its middle. Where one is there is told as angles in radians,
-- from straight ahead: X to the right, Y up. The less it is curved, the farther its middle is behind the player.
local Dome = {}

-- frame: its middle, upright, and turned to what is straight ahead. curve: 1 if the player is in the middle, near 0 if it
-- is almost a flat wall
export type Dome = { frame: CFrame, radius: number, curve: number }
-- What a window takes up. at: its middle. The bar that moves it counts too, so down can be more than up
export type Area = { at: Vector2, wide: number, up: number, down: number } -- wide: half of it

Dome.Snap = 0.16 -- studs
local GAP = 0.06
local LOW, HIGH = math.rad(-50), math.rad(75) -- further, it would be under the feet or behind the head

-- The same direction, as less than half a turn
function Dome.Turn(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

function Dome.Angles(dome: Dome, position: Vector3): Vector2
	local from = dome.frame:PointToObjectSpace(position)
	return Vector2.new(math.atan2(from.X, -from.Z), math.atan2(from.Y, math.sqrt(from.X ^ 2 + from.Z ^ 2)))
end

function Dome.At(dome: Dome, at: Vector2): CFrame
	return dome.frame * CFrame.Angles(0, -at.X, 0) * CFrame.Angles(at.Y, 0, 0) * CFrame.new(0, 0, -dome.radius)
end

function Dome.Height(dome: Dome, angle: number): number
	return math.clamp(angle, LOW * dome.curve, HIGH * dome.curve)
end

-- As large as that around the player, who is not in its middle
function Dome.Resize(dome: Dome, eyes: Vector3, distance: number)
	local by = distance / (dome.radius * dome.curve)
	dome.frame = dome.frame.Rotation + eyes + (dome.frame.Position - eyes) * by
	dome.radius *= by
end

-- Where a hand points at on it, from the inside
function Dome.Hit(dome: Dome, hand: CFrame): Vector2
	local from, along = hand.Position - dome.frame.Position, hand.LookVector
	local back = from:Dot(along)
	local far = -back + math.sqrt(math.max(0, back ^ 2 - from:Dot(from) + dome.radius ^ 2))
	return Dome.Angles(dome, hand.Position + along * math.max(0, far))
end

-- size: in studs. under: how much more there is below it
function Dome.Area(dome: Dome, at: Vector2, size: Vector2, under: number): Area
	local up = math.atan(size.Y / 2 / dome.radius)
	return {
		at = at,
		wide = math.atan(size.X / 2 / dome.radius) / math.cos(at.Y), -- higher up, there is less dome around
		up = up,
		down = up + math.atan(under / dome.radius),
	}
end

-- The angles for one next to another. side: -1 to its left, 1 to its right
function Dome.Beside(dome: Dome, area: Area, other: Area, side: number): Vector2
	return Vector2.new(other.at.X + side * (other.wide + GAP / dome.radius + area.wide), other.at.Y)
end

-- Lines it up with the nearest of the others: next to it, above it or below it
function Dome.SnapTo(dome: Dome, area: Area, others: { Area }): Vector2
	local at, best, nearest = area.at, area.at, math.huge
	local gap, snap = GAP / dome.radius, Dome.Snap / dome.radius
	local function near(value: number, to: number): number
		return if math.abs(value - to) < snap then to else value
	end
	for _, other in others do
		for _, side in { -1, 1 } do
			local x = Dome.Beside(dome, area, other, side).X
			local off = math.abs(at.X - x)
			if off < snap and off < nearest and at.Y - area.down < other.at.Y + other.up and at.Y + area.up > other.at.Y - other.down then
				best, nearest = Vector2.new(x, near(at.Y, other.at.Y)), off
			end
			local y = if side == 1 then other.at.Y + other.up + gap + area.down else other.at.Y - other.down - gap - area.up
			off = math.abs(at.Y - y)
			if off < snap and off < nearest and math.abs(at.X - other.at.X) < area.wide + other.wide then
				best, nearest = Vector2.new(near(at.X, other.at.X), y), off
			end
		end
	end
	return best
end

return Dome
