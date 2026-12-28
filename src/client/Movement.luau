--!strict
-- Fast momentum movement for the local player. It owns the velocity every physics step; the Humanoid only
-- stands, animates and replicates. The Character Controller Library was still a Studio beta when written.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MoveMath = require(Shared:WaitForChild("MoveMath"))
local M = require(Shared:WaitForChild("Tuning")).Movement

local player = Players.LocalPlayer

local BODY_RADIUS = 0.7 -- of the ground probe
local WALL_CONTACT = 1.7 -- closer than this the wall stops velocity
local WALL_RAYS = 16
local STEP_DOWN = 1.8 -- how far below the feet the ground may drop before you leave it
local SLIPPERY = PhysicalProperties.new(0.7, 0, 0, 100, 100)
local WALKABLE_Y = math.cos(math.rad(M.WalkableSlope))

local Movement = {
	-- Set by InputAndHud every frame.
	enabled = false,
	calm = true, -- hub: plain walking and jumping
	aiming = false,
	speedMult = 1,
	slideHeld = (function()
		return false
	end) :: () -> boolean,
	jumpHeld = (function()
		return false
	end) :: () -> boolean,
	hookHeld = (function()
		return false
	end) :: () -> boolean,
	-- Set by Perks.client.
	perkMult = 1,
	fallLimit = math.huge, -- slowest of this and gravity
	canSwing = false,
	onEvent = (function() end) :: (kind: string, strength: number) -> (), -- jump, land, slide, walljump, dash, hooked

	-- Read by the HUD, camera and touch controls.
	reeling = false, -- the grapple is flying you to its anchor
	sliding = false,
	grounded = false,
	velocity = Vector3.zero,
	wallSide = 0, -- -1 wall on the left, 1 on the right, 0 none
	dashes = M.Dashes,
}

local setUpHumanoid: Humanoid? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local lastSetY = 0
local lastFlat = Vector3.zero
local lastPos = Vector3.zero
local lastStep = 1 / 60
local launch: Vector3? = nil
local jumpWasHeld = false
local jumpPressedAt = -1
local groundedAt = -1
local leftGroundAt = -1
local wallJumpedAt = -1
local wallJumps = 0
local wallSeenAt = -1
local wallNormal = Vector3.xAxis
local wallVelocity = Vector3.zero
local dashUntil = -1
local dashDir = Vector3.zAxis
local dashSpeed = 0
local fallSpeed = 0
local lastY = 0
local reelPart: BasePart? = nil
local reelOffset = Vector3.zero
local reelStuck = 0
local reelSpeed = M.HookSpeed
local rope: number? = nil -- its length while swinging
local reelFrom = Vector3.zero
local heldUp = 0 -- seconds spent not falling although nothing walkable is below

local function flatUnit(v: Vector3): Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 0.05 then flat.Unit else Vector3.zero
end

local function setUp(character: Model, humanoid: Humanoid)
	setUpHumanoid = humanoid
	params.FilterDescendantsInstances = { character }
	for _, state in
		{
			Enum.HumanoidStateType.Jumping,
			Enum.HumanoidStateType.FallingDown,
			Enum.HumanoidStateType.Ragdoll,
			Enum.HumanoidStateType.Climbing,
		}
	do
		humanoid:SetStateEnabled(state, false)
	end
	humanoid.AutoJumpEnabled = false
	humanoid.MaxSlopeAngle = M.WalkableSlope
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CustomPhysicalProperties = SLIPPERY
		end
	end
end

-- Solid surfaces around the body that are too steep to stand on, nearest first.
local function findWalls(from: Vector3): { RaycastResult }
	local found: { RaycastResult } = {}
	for i = 1, WALL_RAYS do
		local a = i / WALL_RAYS * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a)) * M.WallReach
		local hit = Workspace:Raycast(from, dir, params)
		if hit and math.abs(hit.Normal.Y) < WALKABLE_Y then
			table.insert(found, hit)
		end
	end
	table.sort(found, function(p, q)
		return p.Distance < q.Distance
	end)
	return found
end

-- The only way to be thrown from outside.
function Movement.launch(velocity: Vector3)
	launch = velocity
end

-- Fly all the way to an anchor, at the hook's speed unless told otherwise. `offset` is relative to `part`, or a world position without one.
function Movement.reel(part: BasePart?, offset: Vector3, speed: number?)
	reelPart = part
	reelOffset = offset
	reelStuck = 0
	reelSpeed = speed or M.HookSpeed
	Movement.reeling = true
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	reelFrom = if root then root.Position - Movement.velocity / 60 else Vector3.zero
	rope = if root
			and Movement.canSwing
			and not speed
			and Movement.hookHeld()
		then ((if part then part.CFrame:PointToWorldSpace(offset) else offset) - root.Position).Magnitude
		else nil
end

-- Hanging from the anchor: gravity does the work, the rope only stops you from getting further away.
local function swingStep(root: BasePart, humanoid: Humanoid, to: Vector3, dt: number)
	-- Not read back from the body: the Humanoid brakes it in the air. Only a wall may take speed away.
	local velocity = Movement.velocity
	local moved = (root.Position - reelFrom) / dt
	reelFrom = root.Position
	if moved.Magnitude < velocity.Magnitude * 0.4 then
		velocity = moved
	end
	velocity -= Vector3.yAxis * Workspace.Gravity * dt
	local wish = flatUnit(humanoid.MoveDirection)
	velocity += wish * M.SwingSteer * dt
	local length = math.max(6, math.min(rope :: number, to.Magnitude) - M.SwingReel * dt)
	rope = length
	if to.Magnitude > length then
		local dir = to.Unit
		local inward = math.min((to.Magnitude - length) * 10, 40)
		velocity += dir * math.max(0, inward - velocity:Dot(dir))
	end
	if velocity.Magnitude > M.SwingMax then
		velocity = velocity.Unit * M.SwingMax
	end
	root.AssemblyLinearVelocity = velocity
	Movement.velocity = velocity
	humanoid.WalkSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
end

-- Sets the velocity for this step. False once the player has arrived, let go or got stuck.
local function reelStep(root: BasePart, humanoid: Humanoid, dt: number, letGo: boolean): boolean
	local part = reelPart
	if part and not part.Parent then
		return false
	end
	local goal = if part then part.CFrame:PointToWorldSpace(reelOffset) else reelOffset
	local to = goal - root.Position
	if rope then
		if letGo or not Movement.hookHeld() then
			launch = Movement.velocity + Vector3.yAxis * (if letGo then M.JumpSpeed * 0.5 else 0)
			return false
		end
		swingStep(root, humanoid, to, dt)
		Movement.grounded, Movement.sliding = false, false
		Movement.dashes = M.Dashes
		wallJumps = 0
		return true
	end
	local moved = (root.Position - reelFrom).Magnitude
	reelFrom = root.Position
	reelStuck = if moved < reelSpeed * dt * 0.25 then reelStuck + dt else 0
	local dir = if to.Magnitude > 0.1 then to.Unit else Vector3.zero
	if letGo then
		-- Jumping off the rope keeps the speed.
		local flat = Vector3.new(dir.X, 0, dir.Z) * math.min(M.HookSpeed, M.MaxSpeed)
		launch = flat + Vector3.yAxis * math.max(M.JumpSpeed * 0.7, dir.Y * M.MaxSpeed)
		return false
	elseif to.Magnitude < M.HookStop or reelStuck > 0.2 then
		launch = dir * M.HookExit + Vector3.yAxis * 12
		Movement.onEvent("hooked", 1)
		return false
	end
	local velocity = dir * math.min(reelSpeed, to.Magnitude / dt)
	root.AssemblyLinearVelocity = velocity
	Movement.velocity = velocity
	Movement.grounded = false
	Movement.sliding = false
	Movement.dashes = M.Dashes
	wallJumps = 0
	return true
end

function Movement.dash()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not Movement.enabled or Movement.calm or Movement.dashes < 1 then
		return
	end
	local wish = flatUnit(humanoid.MoveDirection)
	dashDir = if wish.Magnitude > 0
		then wish
		else flatUnit(Workspace.CurrentCamera.CFrame.LookVector)
	dashSpeed =
		math.max(M.DashSpeed, Vector3.new(Movement.velocity.X, 0, Movement.velocity.Z).Magnitude)
	dashUntil = time() + M.DashTime
	Movement.dashes -= 1
	Movement.onEvent("dash", 1)
end

RunService.PreSimulation:Connect(function(dt)
	dt = math.min(dt, 0.05)
	Movement.dashes = math.min(M.Dashes, Movement.dashes + dt / M.DashRefill)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 or root.Anchored then
		Movement.sliding = false
		Movement.reeling = false
		lastFlat = Vector3.zero
		return
	end
	if setUpHumanoid ~= humanoid then
		setUp(character, humanoid)
	end

	local now = time()
	local free = Movement.enabled and not Movement.calm
	if Movement.reeling then
		local held = Movement.jumpHeld()
		Movement.reeling = free and reelStep(root, humanoid, dt, held and not jumpWasHeld)
		jumpWasHeld = held
		if Movement.reeling then
			humanoid.WalkSpeed = if rope then humanoid.WalkSpeed else 0
			lastFlat = Vector3.zero
			return
		end
	end
	local wish = if Movement.enabled then flatUnit(humanoid.MoveDirection) else Vector3.zero
	local velocity = root.AssemblyLinearVelocity
	local flown = Vector3.new(velocity.X, 0, velocity.Z)
	-- The Humanoid brakes by itself when no key is held, so the body's speed cannot be trusted. Only something in the
	-- way may take speed: then the body has not come along. A push out of a wall must never add any.
	local moved = (root.Position - lastPos) * Vector3.new(1, 0, 1) / lastStep
	if moved.Magnitude > lastFlat.Magnitude * 0.5 then
		flown = lastFlat
	elseif flown.Magnitude > lastFlat.Magnitude then
		flown = flown.Unit * lastFlat.Magnitude
	end
	lastPos = root.Position
	lastStep = dt
	velocity = flown + Vector3.yAxis * velocity.Y
	if launch then
		velocity = launch
		launch = nil
		Movement.grounded = false
		dashUntil = -1
		leftGroundAt = now
	end

	local jumpHeld = Movement.enabled and Movement.jumpHeld()
	if jumpHeld and not jumpWasHeld then
		jumpPressedAt = now
	end
	jumpWasHeld = jumpHeld

	-- Ground: walkable, within reach, and not just left by a jump or the grapple.
	local footDrop = humanoid.HipHeight + root.Size.Y / 2
	local wasGrounded = Movement.grounded
	local floor =
		Workspace:Spherecast(root.Position, BODY_RADIUS, Vector3.yAxis * -(footDrop + 3), params)
	local floorVelocity = Vector3.zero
	local slopeRise = 0
	local gap = math.huge
	local grounded = false
	if floor and floor.Normal.Y >= WALKABLE_Y and now - leftGroundAt > 0.12 then
		local n = floor.Normal
		floorVelocity = floor.Instance.AssemblyLinearVelocity
		local rel = velocity - floorVelocity
		slopeRise = -(rel.X * n.X + rel.Z * n.Z) / n.Y
		gap = floor.Distance + BODY_RADIUS / n.Y - footDrop
		if wasGrounded then
			grounded = gap < STEP_DOWN
		else
			grounded = gap < 0.5 and rel.Y < slopeRise + 6
		end
	end
	-- Wedged in a crevice or on a steep edge: whatever stops the fall counts as ground, so you can jump out.
	local blocked = lastSetY < -8 and root.Position.Y - lastY > lastSetY * dt * 0.4
	heldUp = if grounded or now - leftGroundAt < 0.2
		then 0
		elseif blocked then math.min(heldUp + dt, 0.2)
		else math.max(0, heldUp - dt)
	lastY = root.Position.Y
	local perched = not grounded and heldUp > 0.07
	if perched then
		grounded = true
		floorVelocity = Vector3.zero
		slopeRise = 0
	end
	local carry = if grounded then floorVelocity else Vector3.zero
	local flat = Vector3.new(velocity.X - carry.X, 0, velocity.Z - carry.Z)
	if grounded then
		groundedAt = now
		wallJumps = 0
		if not wasGrounded then
			Movement.onEvent("land", fallSpeed)
		end
	else
		fallSpeed = math.max(0, -velocity.Y)
	end

	local walls = findWalls(root.Position)
	local wall = walls[1]
	if wall then
		wallSeenAt = now
		wallNormal = flatUnit(wall.Normal)
		wallVelocity = wall.Instance.AssemblyLinearVelocity
	end

	-- Horizontal velocity: dash, slide, run or air steering.
	local slideHeld = free and Movement.slideHeld()
	local dashing = now < dashUntil
	local sliding = grounded and slideHeld and not dashing
	if dashing then
		-- A push, not a trip: what comes next starts from this speed.
		flat = dashDir * dashSpeed
		if slideHeld then
			dashUntil = -1
			dashing = false
			sliding = grounded
		end
	else
		flat = flatUnit(flat) * MoveMath.bleed(flat.Magnitude, M.MaxSpeed, M.OverDrag, dt)
	end
	if dashing then
		-- straight on
	elseif sliding then
		if not Movement.sliding then
			if not wasGrounded and floor then
				-- Landing on a down slope turns the fall into slide speed.
				local rel = velocity - floorVelocity
				local along = rel - floor.Normal * rel:Dot(floor.Normal)
				if Vector3.new(along.X, 0, along.Z).Magnitude > flat.Magnitude then
					flat = Vector3.new(along.X, 0, along.Z)
				end
			end
			if flat.Magnitude < 8 then
				flat = if wish.Magnitude > 0
					then wish
					else flatUnit(Workspace.CurrentCamera.CFrame.LookVector)
			end
			Movement.onEvent("slide", 1)
		end
		local speed = MoveMath.slideSpeed(
			math.max(flat.Magnitude, M.SlideSpeed),
			if flat.Magnitude > 1 then slopeRise / flat.Magnitude else 0,
			M.SlideSpeed,
			M.SlideSlopePull,
			M.SlideDrag,
			M.MaxSpeed,
			dt
		)
		if wish.Magnitude > 0 then
			local x, z = MoveMath.steer(flat.X, flat.Z, wish.X, wish.Z, speed, M.SlideTurn, 0, dt)
			flat = Vector3.new(x, 0, z)
		end
		flat = flatUnit(flat) * speed
	elseif grounded or wish.Magnitude > 0 then
		local goal = (
			if Movement.calm
				then M.HubSpeed
				elseif Movement.aiming and grounded then M.AimSpeed
				else M.RunSpeed
		)
			* Movement.speedMult
			* Movement.perkMult
		local x, z = MoveMath.steer(
			flat.X,
			flat.Z,
			wish.X,
			wish.Z,
			goal,
			if not grounded
				then M.AirAccel
				elseif wish.Magnitude > 0 then M.GroundAccel
				else M.GroundStop,
			if grounded then M.GroundDrag else M.AirDrag,
			dt
		)
		flat = Vector3.new(x, 0, z)
	end

	-- Jumps: ground first, then walls. A held key hops off the ground but never climbs walls by itself.
	local pressed = now - jumpPressedAt < M.JumpBuffer
	local rise: number? = nil
	if
		(grounded or now - groundedAt < M.Coyote)
		and now - leftGroundAt > M.Coyote + 0.05
		and (pressed or (M.AutoHop and jumpHeld))
	then
		rise = (if sliding then M.SlideJumpSpeed else M.JumpSpeed)
			+ math.max(0, floorVelocity.Y) * M.SurfaceLift
		if sliding or dashing then
			local speed = math.max(flat.Magnitude, M.SlideSpeed)
			flat = flatUnit(flat) * math.max(speed, math.min(M.MaxSpeed, speed + M.SlideJumpBoost))
		end
		flat += Vector3.new(carry.X, 0, carry.Z)
		Movement.onEvent("jump", 1)
	elseif
		free
		and pressed
		and not grounded
		and now - wallSeenAt < M.Coyote
		and now - wallJumpedAt > 0.15
		and wallJumps < M.WallJumps
	then
		local x, z = MoveMath.wallJump(
			flat.X,
			flat.Z,
			wallNormal.X,
			wallNormal.Z,
			wish.X,
			wish.Z,
			M.WallJumpPush + math.max(0, wallVelocity:Dot(wallNormal)) * M.SurfaceLift,
			M.WallJumpSteer,
			M.MaxSpeed
		)
		flat = Vector3.new(x, 0, z)
		rise = M.WallJumpUp
		wallJumps += 1
		wallJumpedAt = now
		wallSeenAt = -1
		Movement.onEvent("walljump", 1)
	end
	if rise then
		jumpPressedAt = -1
		leftGroundAt = now
		dashUntil = -1
		grounded = false
		sliding = false
	end

	-- Never press into a wall: slide along it, and move with it when it bulges.
	local pressingWall = false
	for _ = 1, 2 do -- twice, so leaving one side of a corner does not push into the other
		for _, side in walls do
			if side.Distance < WALL_CONTACT then
				local n = flatUnit(side.Normal)
				local out = n * math.max(0, (side.Instance.AssemblyLinearVelocity - carry):Dot(n))
				local x, z = MoveMath.clip(flat.X - out.X, flat.Z - out.Z, n.X, n.Z)
				flat = Vector3.new(x + out.X, 0, z + out.Z)
				pressingWall = pressingWall or wish:Dot(n) < -0.3
			end
		end
	end

	local walk = flat -- relative to the ground
	local y = velocity.Y
	if rise then
		y = rise
	elseif perched then
		y = -9 -- keeps testing whether something still holds the player up
	elseif grounded and floor then
		-- Follow the slope and the moving surface, and pull down onto it when it drops away.
		local n = floor.Normal
		y = floorVelocity.Y
			- (flat.X * n.X + flat.Z * n.Z) / n.Y
			- math.clamp((gap - 0.25) * 12, 0, 24)
		flat += Vector3.new(carry.X, 0, carry.Z)
	elseif dashing then
		y = 0
	elseif pressingWall and free then
		y = math.max(y, -M.WallFallSpeed)
	end
	if not grounded and not rise then
		y = math.max(y, -Movement.fallLimit)
	end
	lastSetY = y
	lastFlat = flat

	-- The Humanoid drives toward WalkSpeed itself, so give it the same goal instead of fighting it.
	root.AssemblyLinearVelocity = Vector3.new(flat.X, y, flat.Z)
	humanoid.WalkSpeed = walk.Magnitude
	humanoid:Move(flatUnit(walk))

	Movement.grounded = grounded
	Movement.sliding = sliding
	Movement.velocity = Vector3.new(flat.X, y, flat.Z)
	Movement.wallSide = if wall
			and not grounded
			and wall.Distance < 2.6
		then -math.sign(wallNormal:Dot(root.CFrame.RightVector))
		else 0
end)

return Movement
