--!strict
-- Pure movement maths on plain numbers, so Lune can test it. Speeds are studs per second.
local MoveMath = {}

-- Speed above `base` fades by the share `drag` per second: a lot at first, then ever more gently, never with a jolt.
function MoveMath.bleed(speed: number, base: number, drag: number, dt: number): number
	return if speed > base then base + (speed - base) * math.exp(-drag * dt) else speed
end

-- Turns and accelerates a horizontal velocity toward the wish direction (a unit vector, or 0,0 to brake).
-- Extra speed above runSpeed is kept and only bleeds off through `drag`; turning by itself costs nothing.
function MoveMath.steer(
	vx: number,
	vz: number,
	wishX: number,
	wishZ: number,
	runSpeed: number,
	accel: number,
	drag: number,
	dt: number
): (number, number)
	local speed = math.sqrt(vx * vx + vz * vz)
	local braking = wishX == 0 and wishZ == 0
	local goal = if braking
		then 0
		else math.max(runSpeed, MoveMath.bleed(speed, runSpeed, drag, dt))
	local dx, dz = wishX * goal - vx, wishZ * goal - vz
	local gap = math.sqrt(dx * dx + dz * dz)
	local move = accel * dt
	if gap <= move then
		return wishX * goal, wishZ * goal
	end
	local nx, nz = vx + dx / gap * move, vz + dz / gap * move
	local size = math.sqrt(nx * nx + nz * nz)
	local kept = math.min(speed, goal)
	if vx * wishX + vz * wishZ > 0 and size > 0 and size < kept then
		return nx / size * kept, nz / size * kept
	end
	return nx, nz
end

-- Removes the part of a velocity that pushes into a wall whose flat unit normal is (nx, nz).
function MoveMath.clip(vx: number, vz: number, nx: number, nz: number): (number, number)
	local into = math.min(0, vx * nx + vz * nz)
	return vx - nx * into, vz - nz * into
end

-- Keeps all speed along the wall, adds a push away from it, and leans toward the held direction.
function MoveMath.wallJump(
	vx: number,
	vz: number,
	nx: number,
	nz: number,
	wishX: number,
	wishZ: number,
	push: number,
	steer: number,
	maxSpeed: number
): (number, number)
	local out = vx * nx + vz * nz
	local tx, tz = vx - nx * out, vz - nz * out
	local wishOut = wishX * nx + wishZ * nz
	local rx = tx + nx * math.max(push, out) + (wishX - nx * wishOut) * steer
	local rz = tz + nz * math.max(push, out) + (wishZ - nz * wishOut) * steer
	local speed = math.sqrt(rx * rx + rz * rz)
	local scale = if speed > maxSpeed then maxSpeed / speed else 1
	return rx * scale, rz * scale
end

-- Slide speed after one step. `climb` is studs risen per stud travelled: downhill gains, uphill costs.
function MoveMath.slideSpeed(
	speed: number,
	climb: number,
	base: number,
	slopePull: number,
	drag: number,
	maxSpeed: number,
	dt: number
): number
	local nextSpeed = speed - climb * slopePull * dt
	if nextSpeed > base then
		nextSpeed = MoveMath.bleed(nextSpeed, base, drag, dt)
	end
	return math.clamp(nextSpeed, base, math.max(maxSpeed, speed))
end

-- Exact damped spring step, stable at any frame rate. freq is in cycles per second, damping below 1 overshoots.
function MoveMath.spring(
	x: number,
	v: number,
	target: number,
	freq: number,
	damping: number,
	dt: number
): (number, number)
	local w = freq * 2 * math.pi
	local decay = damping * w
	local wave = w * math.sqrt(1 - damping * damping)
	local offset = x - target
	local e, c, s = math.exp(-decay * dt), math.cos(wave * dt), math.sin(wave * dt)
	return target + e * (offset * c + (v + decay * offset) / wave * s),
		e * (v * c - (w * w * offset + decay * v) / wave * s)
end

return MoveMath
