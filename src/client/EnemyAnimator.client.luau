--!strict

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OrganMotion = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("OrganMotion"))
local Tuning = require(ReplicatedStorage.Shared:WaitForChild("Tuning"))
local WaveState = require(ReplicatedStorage.Shared:WaitForChild("WaveState"))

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
	size: number,
	phase: number,
	tails: { TailJoint },
	lastPos: Vector3,
	lastYaw: number,
	smoothBank: number,
	shown: CFrame,
}

local tracked: { [Model]: TrackedEnemy } = {}
local VIS_FLIP = CFrame.Angles(0, math.rad(180), 0)

type BioInst = {
	inst: Instance,
	kind: string,
	phase: number,
	baseCf: CFrame,
}
local bioParts: { BioInst } = {}

local function registerBio(inst: Instance)
	local kind = inst:GetAttribute("BioPulse")
	if typeof(kind) ~= "string" then
		return
	end
	local ph = (inst:GetAttribute("BioPhase") or 0) :: number
	if inst:IsA("BasePart") then
		table.insert(bioParts, {
			inst = inst,
			kind = kind,
			phase = ph,
			baseCf = inst.CFrame,
		})
	elseif inst:IsA("Model") then
		table.insert(bioParts, {
			inst = inst,
			kind = kind,
			phase = ph,
			baseCf = inst:GetPivot(),
		})
	end
end

local function rescanArenaBio()
	table.clear(bioParts)
	local arena = Workspace:FindFirstChild("ImmuneArena")
	if not arena then
		return
	end
	for _, d in arena:GetDescendants() do
		registerBio(d)
	end
	-- Generated detail arrives after the arena itself.
	arena.DescendantAdded:Connect(registerBio)
end

local GLOWING_TISSUE: { MaterialVariant } = {}
for _, name in { "CardiacTissue", "AlveolarMembrane", "HepaticTissue" } do
	local tissue = MaterialService:FindFirstChild(name)
	if tissue and tissue:IsA("MaterialVariant") then
		table.insert(GLOWING_TISSUE, tissue)
	end
end

rescanArenaBio()
Workspace.ChildAdded:Connect(function(ch)
	if ch.Name == "ImmuneArena" then
		task.defer(rescanArenaBio)
	end
end)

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
		isRod = (WaveState.ENEMIES :: any)[inst.Name].rod == true,
		size = visual:GetScale(),
		phase = seed,
		tails = tails,
		lastPos = primary.Position,
		lastYaw = extractYaw(look),
		smoothBank = 0,
		shown = primary.CFrame,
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
		-- Body pose is driven authoritatively on the server inside primary.CFrame so hitboxes
		-- and visual models NEVER drift apart. Client adds only snappy attack recoil/lunge + tail wag.
		local atkOffset = CFrame.identity
		local atkAt = model:GetAttribute("AttackPulseAt")
		if typeof(atkAt) == "number" then
			local age = Workspace:GetServerTimeNow() - atkAt
			if age >= 0 and age < 0.35 then
				local u = age / 0.35
				local pulse = math.sin(u * math.pi)
				if model:GetAttribute("AttackKind") == "ranged" then
					atkOffset = CFrame.new(0, 0, pulse * 1.45) * CFrame.Angles(pulse * 0.16, 0, 0)
				else
					atkOffset = CFrame.new(0, pulse * 0.65, -pulse * 2.2)
						* CFrame.Angles(-pulse * 0.24, 0, 0)
				end
			end
		end

		-- A hooked enemy moves too fast for the server's update rate, so glide between updates.
		e.shown = if model:GetAttribute("HookedBy")
			then e.shown:Lerp(baseCf, 1 - math.exp(-dt * 22))
			else baseCf
		local animPivot = e.shown * atkOffset * VIS_FLIP
		local burstAt = model:GetAttribute("BurstAt")
		if burstAt then
			-- Swells and trembles until it goes off.
			local left = (burstAt - Workspace:GetServerTimeNow()) / Tuning.Enemies.BurstFuse
			local full = 1 - math.clamp(left, 0, 1)
			e.visual:ScaleTo(e.size * (1 + 0.45 * full))
			animPivot *= CFrame.Angles(0, 0, math.sin(time() * 60) * 0.12 * full)
		end
		e.visual:PivotTo(animPivot)

		-- Articulated local wag on flagella / twin tails (modest amplitude to stay inside TailHitbox).
		if #e.tails > 0 then
			local amp = if rooted then 0.10 else 0.20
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

	-- The same pulse that moves the arena also moves the heart and flushes the capillaries.
	local tNow = time()
	local stageId = tostring(Workspace:GetAttribute("StageId") or "heart")
	local still = Workspace:GetAttribute("ArenaStill") == true
	local pulse = if still
		then 0
		else 0.65 * OrganMotion.pulse(
			stageId,
			Workspace:GetServerTimeNow() * Tuning.Arena.Speed
		)
	for _, tissue in GLOWING_TISSUE do
		tissue.EmissiveStrength = Tuning.Visuals.VeinGlow * (1 + pulse * Tuning.Visuals.VeinPulse)
	end
	for i = #bioParts, 1, -1 do
		local bp = bioParts[i]
		if not bp.inst.Parent then
			table.remove(bioParts, i)
			continue
		end
		if bp.kind == "heartbeat" and bp.inst:IsA("Model") then
			bp.inst:PivotTo(bp.baseCf * CFrame.new(0, pulse, 0))
		elseif bp.kind == "sway" and not still and bp.inst:IsA("BasePart") then
			local sx = math.sin(tNow * 0.72 + bp.phase) * 0.06
			local sz = math.cos(tNow * 0.58 + bp.phase) * 0.06
			bp.inst.CFrame = bp.baseCf * CFrame.Angles(sx, 0, sz)
		end
	end
end)
