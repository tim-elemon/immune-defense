--!strict
-- Movement maths: momentum survives turning, walls never swallow it, and the wall-slide-wall chain gains speed.
local MoveMath = require("../src/shared/MoveMath")
local M = require("../src/shared/Tuning").Movement
local DT = 1 / 60
local function len(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end
local function near(a: number, b: number, why: string)
	assert(math.abs(a - b) < 0.05, `{why}: {a} ~= {b}`)
end

-- Full run speed inside 0.2 s. Letting go coasts for a moment, longer when fast, but never for a whole second.
local x, z = 0, 0
for _ = 1, 12 do
	x, z = MoveMath.steer(x, z, 1, 0, M.RunSpeed, M.GroundAccel, M.GroundDrag, DT)
end
near(x, M.RunSpeed, "run-up")
local function stopTime(speed: number): number
	local vx, vz, t = speed, 0, 0
	while len(vx, vz) > 0.05 do
		vx, vz = MoveMath.steer(vx, vz, 0, 0, M.RunSpeed, M.GroundStop, M.GroundDrag, DT)
		t += DT
	end
	return t
end
assert(stopTime(M.RunSpeed) > 0.15 and stopTime(M.RunSpeed) < 0.4)
assert(stopTime(M.MaxSpeed) > stopTime(M.RunSpeed) * 2 and stopTime(M.MaxSpeed) < 1)

-- A dash flows into the run: no step may cost more than a few studs per second, and half a second later you
-- are still much faster than a run. In the air almost all of it stays.
local function afterDash(accel: number, drag: number, seconds: number): number
	local speed = M.DashSpeed
	for _ = 1, seconds / DT do
		local before = speed
		speed = MoveMath.bleed(speed, M.MaxSpeed, M.OverDrag, DT)
		speed = MoveMath.steer(speed, 0, 1, 0, M.RunSpeed, accel, drag, DT)
		assert(before - speed < 4, `a jolt: {before} to {speed}`)
	end
	return speed
end
assert(afterDash(M.GroundAccel, M.GroundDrag, 0.5) > M.RunSpeed * 1.6)
assert(afterDash(M.GroundAccel, M.GroundDrag, 3) < M.RunSpeed * 1.15, "but it does fade")
assert(afterDash(M.AirAccel, M.AirDrag, 1.5) > M.MaxSpeed * 0.8)
near(MoveMath.bleed(20, M.RunSpeed, M.GroundDrag, DT), 20, "slower than a run is left alone")

-- A 90 degree air turn keeps the speed, apart from air drag.
x, z = 70, 0.01
for _ = 1, 60 do
	x, z = MoveMath.steer(x, z, 0, 1, M.RunSpeed, M.AirAccel, M.AirDrag, DT)
end
assert(z > 70 - 32 * M.AirDrag and math.abs(x) < 1, "turning must not cost speed")

-- Pulling back brakes instead of teleporting the velocity around.
x, z = MoveMath.steer(70, 0, -1, 0, M.RunSpeed, M.AirAccel, M.AirDrag, DT)
near(x, 70 - M.AirAccel * DT, "reverse")

-- Clipping keeps the glide along the wall and ignores velocity that already leaves it.
x, z = MoveMath.clip(-30, 20, 1, 0)
assert(x == 0 and z == 20)
x, z = MoveMath.clip(30, 20, 1, 0)
assert(x == 30 and z == 20)

-- Wall jump: along-wall speed kept, always leaves the wall even while holding into it, never above the cap.
x, z = MoveMath.wallJump(0, 50, 1, 0, -1, 0, M.WallJumpPush, M.WallJumpSteer, M.MaxSpeed)
near(z, 50, "along-wall speed")
near(x, M.WallJumpPush, "push")
x, z = MoveMath.wallJump(0, 500, 1, 0, 0, 1, M.WallJumpPush, M.WallJumpSteer, M.MaxSpeed)
near(len(x, z), M.MaxSpeed, "cap")

-- Sliding: downhill gains, uphill costs, flat fades to the base, and an outside boost is never cut at once.
local function slide(speed: number, climb: number): number
	return MoveMath.slideSpeed(
		speed,
		climb,
		M.SlideSpeed,
		M.SlideSlopePull,
		M.SlideDrag,
		M.MaxSpeed,
		DT
	)
end
assert(slide(70, -0.4) > 70 and slide(70, 0.4) < 70 and slide(70, 0) < 70)
near(slide(M.SlideSpeed, 1), M.SlideSpeed, "slowest slide")
near(slide(M.MaxSpeed, -1), M.MaxSpeed, "slide cap")
assert(slide(130, 0) > 129)

-- The chain the design is built on: wall jump, slide, jump out, wall jump again, never slower than a run.
x, z = MoveMath.wallJump(0, M.RunSpeed, 1, 0, 0, 1, M.WallJumpPush, M.WallJumpSteer, M.MaxSpeed)
local first = len(x, z)
local speed = slide(math.max(first, M.SlideSpeed), 0) + M.SlideJumpBoost
x, z = MoveMath.wallJump(0, speed, -1, 0, 0, 1, M.WallJumpPush, M.WallJumpSteer, M.MaxSpeed)
assert(first > M.RunSpeed and speed > first and len(x, z) > speed, "the chain must build speed")

-- Springs settle on the target at any frame rate.
for _, dt in { 1 / 240, 1 / 60, 1 / 12 } do
	local pos, vel = 1, 0
	for _ = 1, math.ceil(2 / dt) do
		pos, vel = MoveMath.spring(pos, vel, 0, 3, 0.5, dt)
	end
	assert(math.abs(pos) < 0.001 and math.abs(vel) < 0.05, `spring at {dt}`)
end
print("test_move_math: ok")
