--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- Client-side 60+ FPS fluid "swimming" enemy animator (zero extra network bandwidth).
-- Drives buoyant vertical bob, organic S-curve yaw/roll/pitch undulation, smooth turn banking,
-- articulated tail/flagella wagging, and rooted/slowed state reactions.

type TailJoint = {
	part: BasePart,
	localOffset: CFrame,
	phaseShift: number,
}

type TrackedEnemy = {
	model: Model,
	primary: BasePart,
	visual: Model,
	enemyId: string,
	isRod: boolean,
	phase: number,
	tails: { TailJoint },
	lastPos: Vector3,
	lastYaw: number,
	smoothBank: number,
}

local tracked: { [Model]: TrackedEnemy } = {}
local VIS_FLIP = CFrame.Angles(0, math.rad(180), 0)

local function isRodSpecies(id: string): boolean
	return id == "EColi" or id == "Salmonella" or id == "Tuberculosis"
end

local function extractYaw(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

local function angleDelta(a: number, b: number): number
	local d = (b - a) % (math.pi * 2)
	if d > math.pi then
		d -= math.pi * 2
	end
	return d
end

local function registerEnemy(inst: Instance)
	if not inst:IsA("Model") or tracked[inst] then
		return
	end
	if inst:GetAttribute("IsEnemy") ~= true then
		return
	end
	local primary = inst.PrimaryPart or inst:FindFirstChild("Body") :: BasePart?
	local visual = inst:FindFirstChild("Visual") :: Model?
	if not primary or not visual or not visual:IsA("Model") then
		return
	end

	-- Cache rest local offsets of tail/flagellum parts relative to the visual model's body pivot.
	local visPivot = visual:GetPivot()
	local tails: { TailJoint } = {}
	local idx = 0
	for _, d in visual:GetDescendants() do
		if d:IsA("BasePart") then
			local ln = string.lower(d.Name)
			if string.find(ln, "flagell") or string.find(ln, "tail") then
				idx += 1
				table.insert(tails, {
					part = d,
					localOffset = visPivot:ToObjectSpace(d.CFrame),
					-- Opposite phase on twin tails (e.g. Salmonella) produces alternating kicks.
					phaseShift = if idx % 2 == 0 then math.pi else 0,
				})
			end
		end
	end

	local seed = (inst:GetAttribute("SwimPhase") or (math.random() * math.pi * 2)) :: number
	local look = primary.CFrame.LookVector
	tracked[inst] = {
		model = inst,
		primary = primary,
		visual = visual,
		enemyId = inst.Name,
		isRod = isRodSpecies(inst.Name),
		phase = seed,
		tails = tails,
		lastPos = primary.Position,
		lastYaw = extractYaw(look),
		smoothBank = 0,
	}
end

local function onChildAdded(inst: Instance)
	if inst:IsA("Model") then
		task.defer(function()
			if inst.Parent then
				registerEnemy(inst)
			end
		end)
	end
end

Workspace.ChildAdded:Connect(onChildAdded)
Workspace.ChildRemoved:Connect(function(inst)
	if inst:IsA("Model") then
		tracked[inst] = nil
	end
end)
for _, ch in Workspace:GetChildren() do
	registerEnemy(ch)
end

RunService.RenderStepped:Connect(function(dt)
	for model, e in tracked do
		if not model.Parent or not e.primary.Parent or not e.visual.Parent then
			tracked[model] = nil
			continue
		end

		local rooted = model:GetAttribute("IsRooted") == true
		local slowed = model:GetAttribute("IsSlowed") == true
		local freqMult = if rooted then 2.8 elseif slowed then 0.5 else 1.0
		e.phase += dt * (if e.isRod then 4.2 else 2.6) * freqMult

		local baseCf = e.primary.CFrame
		local yaw = extractYaw(baseCf.LookVector)
		local yawVel = angleDelta(e.lastYaw, yaw) / math.max(dt, 0.008)
		e.lastYaw = yaw
		e.lastPos = baseCf.Position

		local targetBank = math.clamp(yawVel * 0.22, -0.35, 0.35)
		e.smoothBank += (targetBank - e.smoothBank) * math.min(1, dt * 8)

		local p = e.phase
		local bobY: number
		local swayYaw: number
		local pitch: number
		local roll: number
		if rooted then
			-- Tight trapped quiver when caught in a NETosis chromatin web.
			bobY = math.sin(p * 3.2) * 0.14
			swayYaw = math.sin(p * 4.5) * 0.07
			pitch = math.cos(p * 3.8) * 0.05
			roll = math.sin(p * 5.0) * 0.10
		elseif e.isRod then
			-- Fluid bacterial S-curve swim: buoyant bob + yaw undulation + banking roll.
			bobY = math.sin(p) * 0.72
			swayYaw = math.sin(p * 1.45) * 0.16
			pitch = math.cos(p * 0.95) * 0.07
			roll = e.smoothBank + math.sin(p * 1.1) * 0.06
		else
			-- Cocci / capsule floater: calm buoyant figure-8 tumble sway.
			bobY = math.sin(p * 0.9) * 0.95
			swayYaw = math.sin(p * 0.7) * 0.12
			pitch = math.cos(p * 0.85) * 0.10
			roll = e.smoothBank + math.sin(p * 0.65) * 0.14
		end

		local animPivot = baseCf
			* CFrame.new(0, bobY, 0)
			* CFrame.Angles(pitch, swayYaw, roll)
			* VIS_FLIP
		e.visual:PivotTo(animPivot)

		-- Articulated local wag on flagella / twin tails.
		if #e.tails > 0 then
			local amp = if rooted then 0.16 else 0.34
			for _, t in e.tails do
				if t.part.Parent then
					local wagYaw = math.sin(p * 2.1 + t.phaseShift) * amp
					local wagPitch = math.cos(p * 1.6 + t.phaseShift) * (amp * 0.45)
					-- Hinge near the front attachment of the tail (toward body center along +Z in flipped space).
					local joint = CFrame.new(0, 0, -t.localOffset.Position.Z * 0.35)
					t.part.CFrame = animPivot
						* joint
						* CFrame.Angles(wagPitch, wagYaw, 0)
						* joint:Inverse()
						* t.localOffset
				end
			end
		end
	end
end)
