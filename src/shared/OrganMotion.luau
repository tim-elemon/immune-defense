--!strict
-- How each organ moves, as pure functions of place and shared server time, so every player and the server agree
-- without sending anything. Heart: lub-dub that ripples outward while the walls squeeze and wring.
-- Lungs: the whole room fills and empties. Liver: slow uneven waves crawling through the tissue.
local OrganMotion = {}

export type Kind = "floor" | "wall" | "ceiling"

local function ease(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

local function thump(t: number, start: number, width: number): number
	local u = (t - start) / width
	return if u <= 0 or u >= 1 then 0 else math.sin(u * math.pi) ^ 2
end

local HEARTBEAT = 1.7
local BREATH = 7.5

-- The organ's own rhythm from 0 to 1. Also drives the glow of the veins and the heart model.
function OrganMotion.pulse(stageId: string, t: number): number
	if stageId == "lungs" then
		local u = t % BREATH
		return if u < 3.7 then ease(u / 3.2) else 1 - ease((u - 3.7) / 2.6)
	elseif stageId == "liver" then
		return 0.5 + 0.5 * math.sin(t * 0.9)
	end
	local u = t % HEARTBEAT
	return thump(u, 0, 0.5) + 0.6 * thump(u, 0.5, 0.5)
end

-- Calm under the organ, full strength from about 45 studs out.
local function reach(x: number, z: number): number
	return 0.12 + 0.88 * ease((math.sqrt(x * x + z * z) - 10) / 34)
end

-- Four floor layouts; the arena moves to the next one between waves. Layout 1 is the plain floor.
function OrganMotion.relief(layout: number, x: number, z: number): number
	if layout == 1 then
		return 0
	end
	local turn = layout * 1.9
	local along = x * math.cos(turn) + z * math.sin(turn)
	local across = z * math.cos(turn) - x * math.sin(turn)
	return reach(x, z)
		* (3.6 * math.sin(along * 0.034 + turn) + 2.4 * math.cos(across * 0.047 - turn))
end

function OrganMotion.floorHeight(stageId: string, x: number, z: number, t: number): number
	local move: number
	if stageId == "lungs" then
		move = 1
			- 2.4 * OrganMotion.pulse(stageId, t)
			+ 3.2 * math.sin(x * 0.05 + 0.8 * math.sin(z * 0.03) - t * 0.95)
			+ 1.6 * math.sin(z * 0.07 + t * 1.3)
	elseif stageId == "liver" then
		move = 3.6 * math.sin(x * 0.06 + z * 0.025 - t * 1.05)
			+ 2.2 * math.sin(z * 0.075 - x * 0.03 + t * 1.45)
	else
		local dist = math.sqrt(x * x + z * z)
		move = 2.2 * OrganMotion.pulse(stageId, t - dist / 140)
			+ 2.6 * math.sin(x * 0.055 + z * 0.03 - t * 1.1)
			+ 1.5 * math.sin(z * 0.06 - x * 0.025 + t * 0.85)
	end
	return move * reach(x, z)
end

-- Offset of a piece of flesh from its resting place.
function OrganMotion.offset(
	stageId: string,
	kind: Kind,
	x: number,
	y: number,
	z: number,
	t: number
): (number, number, number)
	local squirm = if stageId == "liver" then 2 else 1.1
	if kind == "floor" then
		local r = reach(x, z)
		return squirm * r * math.sin(z * 0.05 + t * 0.7),
			OrganMotion.floorHeight(stageId, x, z, t),
			squirm * r * math.cos(x * 0.05 + t * 0.6)
	end

	local pulse = OrganMotion.pulse(stageId, t)
	if kind == "ceiling" then
		local down: number
		if stageId == "lungs" then
			down = 6 - 13 * pulse + 2 * math.sin(x * 0.04 + t * 1.1)
		elseif stageId == "liver" then
			down = 5 * math.sin(x * 0.035 - t * 0.9) + 3.5 * math.sin(z * 0.045 + t * 1.2)
		else
			down = 7 * pulse + 3 * math.sin(x * 0.03 + z * 0.02 + t * 0.8)
		end
		return squirm * 1.5 * math.sin(z * 0.04 + t * 0.6),
			-down,
			squirm * 1.5 * math.cos(x * 0.04 + t * 0.5)
	end

	local dist = math.max(1, math.sqrt(x * x + z * z))
	local angle = math.atan2(z, x)
	local inward: number
	local around: number
	if stageId == "lungs" then
		inward = 4 - 9 * pulse + 1.8 * math.sin(4 * angle + y * 0.08 + t * 1.1)
		around = math.sin(3 * angle - y * 0.05 + t * 0.7)
	elseif stageId == "liver" then
		inward = 4.5 * math.sin(3 * angle + y * 0.045 - t * 1.25)
			+ 2.5 * math.sin(5 * angle - y * 0.07 + t * 0.85)
		around = 3 * math.sin(2 * angle + y * 0.06 + t * 0.9)
	else
		inward = 6 * OrganMotion.pulse(stageId, t - y / 260)
			- 1.5
			+ 2.2 * math.sin(2 * angle + y * 0.05 - t * 0.9)
		around = 3.5 * pulse * (y / 60 - 1) -- top and bottom twist against each other
	end
	local nx, nz = x / dist, z / dist
	return -nx * inward - nz * around,
		squirm * math.sin(2 * angle + y * 0.04 + t * 0.8),
		-nz * inward + nx * around
end

return OrganMotion
