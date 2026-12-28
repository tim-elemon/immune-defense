--!strict
-- The living arena: every organ moves differently, neighbours rise while others sink, and the floor never drops
-- faster than gravity, so feet stay on it.
local OrganMotion = require("../src/shared/OrganMotion")
local DT = 1 / 60
local GRAVITY = 196

for _, stage in { "heart", "lungs", "liver" } do
	local fastest, hardest, centre = 0, 0, 0
	local rising, sinking = 0, 0
	for _, spot in { { 0, 0 }, { 30, 28 }, { 70, -40 }, { -110, 60 }, { -60, -140 }, { 170, 20 } } do
		local x, z = spot[1], spot[2]
		for i = 1, 60 * 30 do
			local t = 1e9 + i * DT -- the size of a real server clock
			local a = OrganMotion.floorHeight(stage, x, z, t)
			local b = OrganMotion.floorHeight(stage, x, z, t + DT)
			local c = OrganMotion.floorHeight(stage, x, z, t + 2 * DT)
			fastest = math.max(fastest, math.abs(b - a) / DT)
			hardest = math.max(hardest, math.abs(c - 2 * b + a) / DT / DT)
			if x == 0 then
				centre = math.max(centre, math.abs(a))
			end
		end
	end
	for gx = -180, 180, 20 do
		for gz = -180, 180, 20 do
			local step = OrganMotion.floorHeight(stage, gx, gz, 50.1)
				- OrganMotion.floorHeight(stage, gx, gz, 50)
			rising += if step > 0.1 then 1 else 0
			sinking += if step < -0.1 then 1 else 0
		end
	end
	assert(fastest > 3 and fastest < 25, `{stage} floor speed {fastest}`)
	assert(hardest < GRAVITY, `{stage} floor drops away from the feet: {hardest}`)
	assert(centre < 1, `{stage} organ pedestal moves {centre}`)
	assert(rising > 30 and sinking > 30, `{stage} must rise and sink at once: {rising}/{sinking}`)

	for _, kind in { "wall", "ceiling" } do
		local low, high = math.huge, -math.huge
		for i = 1, 600 do
			local dx, dy = OrganMotion.offset(stage, kind :: any, 180, 40, 0, i / 20)
			local along = if kind == "wall" then dx else dy
			low, high = math.min(low, along), math.max(high, along)
		end
		assert(high - low > 6 and high - low < 24, `{stage} {kind} swing {high - low}`)
	end
end

-- Walls join up where the angle wraps around.
for _, stage in { "heart", "lungs", "liver" } do
	local ax, ay, az = OrganMotion.offset(stage, "wall", -180, 40, 0.001, 7)
	local bx, by, bz = OrganMotion.offset(stage, "wall", -180, 40, -0.001, 7)
	assert(math.abs(ax - bx) + math.abs(ay - by) + math.abs(az - bz) < 0.01, `{stage} wall seam`)
end

-- A lung fills and empties completely; a heart is at rest between beats.
assert(OrganMotion.pulse("lungs", 3.4) == 1 and OrganMotion.pulse("lungs", 6.9) < 0.001)
assert(OrganMotion.pulse("heart", 0.25) > 0.99 and OrganMotion.pulse("heart", 1.3) == 0)
for layout = 2, 4 do
	assert(math.abs(OrganMotion.relief(layout, 90, 40)) <= 6 and OrganMotion.relief(1, 90, 40) == 0)
end
print("test_organ_motion: ok")
