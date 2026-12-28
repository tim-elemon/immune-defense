--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Classes = require(Shared:WaitForChild("Classes"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local Flesh = require(Shared:WaitForChild("Flesh"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Stages = require(Shared:WaitForChild("Stages"))
local WaveState = require(Shared:WaitForChild("WaveState"))

local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))

Players.CharacterAutoLoads = false

local remotes = Remotes.ensureAll()
local Assets = ReplicatedStorage:FindFirstChild("Assets")
local VIS_FLIP = CFrame.Angles(0, math.rad(180), 0)

type EnemyEntity = {
	model: Model,
	primary: BasePart,
	visual: Model?,
	weakpoint: BasePart,
	weakOffset: Vector3,
	enemyId: string,
	isRod: boolean,
	scale: number,
	color: Color3,
	attackKind: "melee" | "ranged",
	rangedRange: number,
	rangedDamage: number,
	rangedOrganDamage: number,
	basePos: Vector3,
	baseRot: CFrame,
	swimAltBias: number,
	hp: number,
	maxHp: number,
	baseSpeed: number,
	organDamage: number,
	playerDamage: number,
	attackCooldown: number,
	lastAttackTime: number,
	slowUntil: number,
	slowFactor: number,
	rootUntil: number,
	taggedUntil: number,
	burnStacks: number,
	burnUntil: number,
	crosslinkUntil: number,
	hookedAt: number?,
	hookedBy: Player?,
	hookedUntil: number,
	hookTargetPos: Vector3?,
	trapStunnedBy: Player?,
	trapShockDamage: boolean,
	stickyTrailUntil: number,
	isDummy: boolean,
	hpFill: Frame,
	steerSign: number,
	swimPhase: number,
	lastCheckPos: Vector3,
	lastProgressTime: number,
	stuckCount: number,
}

type PuddleEntity = {
	part: BasePart,
	center: Vector3,
	radius: number,
	slowFactor: number,
	expiresAt: number,
}

type TrapEntity = {
	model: Model,
	tether: Model?,
	owner: Player,
	pos: Vector3,
	radius: number,
	expiresAt: number,
	triggered: boolean,
}

type EnemyProjEntity = {
	part: BasePart,
	enemyId: string,
	pos: Vector3,
	vel: Vector3,
	damage: number,
	organDamage: number,
	expiresAt: number,
}

type TrapProjEntity = {
	part: BasePart,
	owner: Player,
	pos: Vector3,
	dir: Vector3,
	traveled: number,
	maxRange: number,
}

type FxEntity = {
	part: BasePart,
	expiresAt: number,
}

type PlayerData = {
	classId: string,
	ammoMode: string,
	magAmmo: { [string]: number },
	reloadingUntil: number,
	owned: { [string]: boolean },
	lastFireTime: number,
	lastGolgiTime: number?,
	abilityReadyAt: number,
	lastTrapCastTime: number,
	rallyUntil: number,
	shotCounter: number,
	killTimes: { number },
	bloodlustUntil: number,
	kills: number,
	lastDamagedAt: number,
	wpStreak: number,
	savageUntil: number,
	offered: { [string]: boolean },
	offeredList: { string },
	isDead: boolean,
	deathCount: number,
	respawnAt: number,
}

local playerData: { [Player]: PlayerData } = {}
local enemies: { EnemyEntity } = {}
local puddles: { PuddleEntity } = {}
local traps: { TrapEntity } = {}
local trapProjectiles: { TrapProjEntity } = {}
local enemyProjectiles: { EnemyProjEntity } = {}
local fxParts: { FxEntity } = {}
local state = WaveState.new(1)
local spawnCooldown = 0
local betweenWaveTimer = 0
local deployDebounce = 0
local organRegenAcc = 0
local BETWEEN_WAVE_DELAY = 2.2
local ORGAN_RADIUS = 11.5
local world: ArenaBuilder.BuiltWorld

local function color3FromRgb(c: { number }): Color3
	return Color3.new(c[1], c[2], c[3])
end

-- Distance-scaled world-space health bar + species title with short cutoff (occluded by walls).
local function makeHealthBar(parent: BasePart, offsetY: number, speciesLabel: string): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyStatusGui"
	gui.Adornee = parent
	gui.Size = UDim2.fromScale(7.6, 1.85)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 85
	gui.Enabled = true
	gui.Parent = parent

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.fromScale(1, 0.48)
	nameLbl.Position = UDim2.fromScale(0, 0)
	nameLbl.BackgroundTransparency = 0.28
	nameLbl.BackgroundColor3 = Color3.fromRGB(24, 15, 20)
	nameLbl.TextColor3 = Color3.fromRGB(248, 240, 228)
	nameLbl.TextStrokeColor3 = Color3.fromRGB(18, 11, 14)
	nameLbl.TextStrokeTransparency = 0.1
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextScaled = true
	nameLbl.Text = speciesLabel
	nameLbl.Parent = gui
	local nCorner = Instance.new("UICorner")
	nCorner.CornerRadius = UDim.new(0.28, 0)
	nCorner.Parent = nameLbl

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(0.84, 0.32)
	bg.AnchorPoint = Vector2.new(0.5, 0)
	bg.Position = UDim2.fromScale(0.5, 0.62)
	bg.BackgroundColor3 = Color3.fromRGB(24, 15, 20)
	bg.BackgroundTransparency = 0.1
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local bgC = Instance.new("UICorner")
	bgC.CornerRadius = UDim.new(1, 0)
	bgC.Parent = bg
	local bgS = Instance.new("UIStroke")
	bgS.Color = Color3.fromRGB(118, 44, 58)
	bgS.Thickness = 1.4
	bgS.Parent = bg

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(92, 222, 134)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	local fillC = Instance.new("UICorner")
	fillC.CornerRadius = UDim.new(1, 0)
	fillC.Parent = fill
	return fill
end

local function updateHealthBar(enemy: EnemyEntity, now: number)
	local ratio = math.clamp(enemy.hp / math.max(1, enemy.maxHp), 0, 1)
	enemy.hpFill.Size = UDim2.fromScale(ratio, 1)
	local rooted = enemy.rootUntil > now
	local slowed = enemy.slowUntil > now
	if enemy.model:GetAttribute("IsRooted") ~= rooted then
		enemy.model:SetAttribute("IsRooted", rooted)
	end
	if enemy.model:GetAttribute("IsSlowed") ~= slowed then
		enemy.model:SetAttribute("IsSlowed", slowed)
	end
	if rooted then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(239, 222, 152)
	elseif enemy.burnUntil > now and enemy.burnStacks > 0 then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(255, 138, 42)
	elseif slowed then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(92, 212, 232)
	elseif ratio > 0.5 then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(92, 222, 134)
	elseif ratio > 0.25 then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(239, 200, 92)
	else
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(232, 68, 88)
	end
end

local lastClearedPhase: string = "Hub"

-- Dedicated folder so clearEntities() is guaranteed to wipe 100% of traps, nets, and projectiles.
local function getActiveFxFolder(): Folder
	local existing = Workspace:FindFirstChild("ImmuneActiveFx")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "ImmuneActiveFx"
	f.Parent = Workspace
	return f
end

local function clearEntities()
	for _, e in enemies do
		e.model:Destroy()
	end
	table.clear(enemies)
	for _, p in puddles do
		p.part:Destroy()
	end
	table.clear(puddles)
	for _, t in traps do
		t.model:Destroy()
		if t.tether then
			t.tether:Destroy()
		end
	end
	table.clear(traps)
	for _, tp in trapProjectiles do
		tp.part:Destroy()
	end
	table.clear(trapProjectiles)
	for _, ep in enemyProjectiles do
		ep.part:Destroy()
	end
	table.clear(enemyProjectiles)
	for _, f in fxParts do
		f.part:Destroy()
	end
	table.clear(fxParts)
	local fxFolder = Workspace:FindFirstChild("ImmuneActiveFx")
	if fxFolder then
		fxFolder:ClearAllChildren()
	end
end

local function syncAttributes()
	local stage = Stages.getById(state.stageId)
	Workspace:SetAttribute("Phase", state.phase)
	Workspace:SetAttribute("StageId", state.stageId)
	Workspace:SetAttribute("WaveIndex", state.waveIndex)
	Workspace:SetAttribute("TotalWaves", state.totalWaves)
	Workspace:SetAttribute("OrganName", stage.organName)
	Workspace:SetAttribute("OrganHp", math.floor(state.organHp))
	Workspace:SetAttribute("OrganMaxHp", state.organMaxHp)
	Workspace:SetAttribute("ActiveEnemies", state.activeEnemies)
	Workspace:SetAttribute("RemainingSpawns", #state.remainingSpawns)
	Workspace:SetAttribute("AdaptationTimer", math.ceil(state.adaptationTimer))
	Workspace:SetAttribute("ShiftWaitTimer", math.max(0, math.ceil(betweenWaveTimer)))
	Workspace:SetAttribute("LastOrganKiller", state.lastOrganAttackerId or "")
end

local function syncPlayerAmmo(player: Player, data: PlayerData)
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	local now = Workspace:GetServerTimeNow()
	player:SetAttribute("AmmoMode", data.ammoMode)
	player:SetAttribute("Ammo", data.magAmmo[data.ammoMode] or mode.magSize)
	player:SetAttribute("MaxAmmo", mode.magSize)
	player:SetAttribute("Reloading", now < data.reloadingUntil)
	player:SetAttribute("AbilityReadyAt", data.abilityReadyAt)
	player:SetAttribute("RallyUntil", data.rallyUntil)
	player:SetAttribute("BCellKills", data.kills)
	player:SetAttribute("SavageUntil", data.savageUntil)
	player:SetAttribute(
		"BCellAbilityPct",
		math.floor(CombatMath.getBCellAbilityFrac(data.kills) * 100 + 0.5)
	)
end

local function getConnectedPlayers(): { Player }
	local list: { Player } = {}
	for p in playerData do
		if p.Parent == Players then
			table.insert(list, p)
		end
	end
	return list
end

local function getConnectedIds(): { number }
	local ids: { number } = {}
	for _, p in getConnectedPlayers() do
		table.insert(ids, p.UserId)
	end
	return ids
end

local function syncPlayerLife(player: Player, data: PlayerData)
	player:SetAttribute("IsDead", data.isDead)
	player:SetAttribute("DeathCount", data.deathCount)
	player:SetAttribute("RespawnAt", data.respawnAt)
end

-- The living arena rests in the replicated world and moves on each player's device. For hit tests the server
-- moves this private copy to where the flesh is right now.
local fleshCopy = Instance.new("WorldModel")
fleshCopy.Name = "FleshCopy"
fleshCopy.Parent = game:GetService("ServerStorage")
local fleshEntries: { Flesh.Entry } = {}
local fleshPosedAt = 0

local function copyFlesh()
	fleshCopy:ClearAllChildren()
	table.clear(fleshEntries)
	local arena = Workspace:FindFirstChild("ImmuneArena")
	local flesh = arena and arena:FindFirstChild("Flesh")
	for _, part in if flesh then flesh:GetDescendants() else {} do
		if part:IsA("BasePart") and part.CanCollide then
			local entry = Flesh.entry(part)
			local copy = part:Clone()
			copy:ClearAllChildren()
			copy:RemoveTag(Flesh.TAG)
			copy.Parent = fleshCopy
			entry.part = copy
			table.insert(fleshEntries, entry)
		end
	end
	fleshPosedAt = 0
end

-- Workspace:Raycast, but against the arena as players see it. Pass the usual exclude list.
local function castWorld(origin: Vector3, ray: Vector3, exclude: { Instance }): RaycastResult?
	local now = Workspace:GetServerTimeNow()
	if now - fleshPosedAt > 0.03 then
		fleshPosedAt = now
		Flesh.pose(fleshCopy, fleshEntries, state.stageId, now)
	end
	local arena = Workspace:FindFirstChild("ImmuneArena")
	local still = arena and arena:FindFirstChild("Flesh")
	if still and not table.find(exclude, still) then
		table.insert(exclude, still)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(origin, ray, params)
	local wall = fleshCopy:Raycast(origin, ray)
	if hit and wall then
		return if (wall.Position - origin).Magnitude < (hit.Position - origin).Magnitude
			then wall
			else hit
	end
	return hit or wall
end

-- Safe spawn on the ground as it is right now, never inside the moving flesh.
local function getSafeSpawnPos(pos: Vector3): Vector3
	local ex: { Instance } = {}
	for _, p in getConnectedPlayers() do
		if p.Character then
			table.insert(ex, p.Character)
		end
	end
	for _, e in enemies do
		table.insert(ex, e.model)
	end
	local arenaFolder = Workspace:FindFirstChild("ImmuneArena")
	if arenaFolder then
		for _, sub in { "SpawnTunnels", "ProceduralBioVfx", "TestTubeTrigger", "HubCeiling" } do
			local obj = arenaFolder:FindFirstChild(sub)
			if obj then
				table.insert(ex, obj)
			end
		end
	end
	-- Start just above target height so enclosed Hub/Lab ceilings are never hit.
	local hit = castWorld(Vector3.new(pos.X, pos.Y + 20, pos.Z), Vector3.new(0, -64, 0), ex)
	if hit then
		return Vector3.new(pos.X, hit.Position.Y + 4.5, pos.Z)
	end
	return pos
end

local function respawnPlayerAt(player: Player, data: PlayerData, targetPos: Vector3)
	data.isDead = false
	data.respawnAt = 0
	syncPlayerLife(player, data)
	local safePos = getSafeSpawnPos(targetPos)
	player:LoadCharacter()
	local char = player.Character or player.CharacterAdded:Wait()
	task.defer(function()
		if char.Parent then
			char:PivotTo(CFrame.new(safePos))
		end
	end)
end

local function teleportSquad(targetPos: Vector3)
	local squad = getConnectedPlayers()
	for i, player in squad do
		local spread = Vector3.new(((i - 1) - (#squad - 1) / 2) * 5, 0, 0)
		local safePos = getSafeSpawnPos(targetPos + spread)
		local data = playerData[player]
		if data and (data.isDead or not player.Character) then
			task.spawn(respawnPlayerAt, player, data, safePos)
		elseif player.Character then
			player.Character:PivotTo(CFrame.new(safePos))
			local hum = player.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Health = hum.MaxHealth
			end
		end
	end
end

local function initMagazines(classId: string): { [string]: number }
	local mags: { [string]: number } = {}
	local def = Classes.getClass(classId)
	if def then
		for id, mode in def.modes do
			mags[id] = mode.magSize
		end
	end
	return mags
end

local function updateOwnedAttribute(player: Player, data: PlayerData)
	local list: { string } = {}
	for id, has in data.owned do
		if has then
			table.insert(list, id)
		end
	end
	table.sort(list)
	player:SetAttribute("OwnedAdaptationIds", table.concat(list, ","))
end

local function offerAdaptationsToAll()
	for _, player in getConnectedPlayers() do
		local data = playerData[player]
		local picks = Adaptations.pickThree(data.owned, nil, data.classId)
		data.offered = {}
		data.offeredList = {}
		for _, item in picks do
			data.offered[item.id] = true
			table.insert(data.offeredList, item.id)
		end
		if #picks == 0 then
			WaveState.recordPick(state, player.UserId)
		end
		remotes.OfferAdaptations:FireClient(player, picks)
	end
end

local function applyArenaVariation(waveIndex: number)
	local layout = ArenaBuilder.getVariationIndex(waveIndex)
	if layout ~= (Workspace:GetAttribute("LayoutTo") or 1) then
		Flesh.setLayout(layout, Workspace:GetServerTimeNow())
	end
end

local function startWaveIfReady()
	local squad = getConnectedPlayers()
	if #squad == 0 then
		return
	end
	WaveState.startNextWave(state, #squad, state.stageId)
	betweenWaveTimer = 0
	applyArenaVariation(state.waveIndex)
	spawnCooldown = 0.5
	syncAttributes()
end

local function beginShiftWait()
	state.phase = "Waiting"
	betweenWaveTimer = WaveState.SHIFT_WAIT_DURATION
	applyArenaVariation(state.waveIndex + 1)
	syncAttributes()
end

local function setPlayerClass(player: Player, classId: string)
	local data = playerData[player]
	if not data or not Classes.isUnlocked(classId) then
		return
	end
	data.classId = classId
	local def = Classes.getClass(classId) :: Classes.ClassDef
	data.ammoMode = def.modeOrder[1]
	data.magAmmo = initMagazines(classId)
	data.reloadingUntil = 0
	data.abilityReadyAt = 0
	data.rallyUntil = 0
	player:SetAttribute("ClassId", classId)
	syncPlayerAmmo(player, data)
end

-- The server sees a fast player's head a little late, so a shot may start this far from it.
local MAX_SHOT_OFFSET = 28

local function spawnTracer(
	a: Vector3,
	b: Vector3,
	color: Color3,
	thick: number?,
	dur: number?,
	shooter: Player?
)
	local dist = (b - a).Magnitude
	if dist < 0.1 then
		return
	end
	local w = thick or 0.08
	local life = dur or 0.10
	local cf = CFrame.lookAt((a + b) / 2, b)
	-- Sleek outer plasma halo so shots read clearly downrange without filling the camera.
	local halo = Instance.new("Part")
	halo.Name = "TracerHalo"
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.Material = Enum.Material.Neon
	halo.Color = color
	halo.Transparency = 0.62
	halo.Size = Vector3.new(w * 1.75, w * 1.75, dist)
	halo.CFrame = cf
	if shooter then
		halo:SetAttribute("Shooter", shooter.UserId)
	end
	halo.Parent = getActiveFxFolder()
	table.insert(fxParts, { part = halo, expiresAt = Workspace:GetServerTimeNow() + life })
	-- Bright white-hot inner core beam.
	local core = Instance.new("Part")
	core.Name = "Tracer"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.Material = Enum.Material.Neon
	core.Color = color:Lerp(Color3.new(1, 1, 1), 0.55)
	core.Transparency = 0.05
	core.Size = Vector3.new(w, w, dist)
	core.CFrame = cf
	if shooter then
		core:SetAttribute("Shooter", shooter.UserId)
	end
	core.Parent = getActiveFxFolder()
	table.insert(fxParts, { part = core, expiresAt = Workspace:GetServerTimeNow() + life * 0.85 })
end

local function spawnImpactBurst(pos: Vector3, color: Color3, isWeak: boolean)
	local holder = Instance.new("Part")
	holder.Name = "ImpactBurst"
	holder.Shape = Enum.PartType.Ball
	local s = if isWeak then 2.8 else 1.6
	holder.Size = Vector3.new(s, s, s)
	holder.Position = pos
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Material = Enum.Material.Neon
	holder.Color = if isWeak then Color3.fromRGB(255, 224, 96) else color
	holder.Transparency = 0.25
	holder.Parent = getActiveFxFolder()

	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(holder.Color, Color3.new(1, 1, 1))
	em.LightEmission = 0.9
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isWeak then 0.55 else 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Lifetime = NumberRange.new(0.18, 0.38)
	em.Speed = NumberRange.new(12, if isWeak then 32 else 22)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Drag = 4
	em.Rate = 0
	em.Parent = holder
	em:Emit(if isWeak then 16 else 9)

	table.insert(fxParts, { part = holder, expiresAt = Workspace:GetServerTimeNow() + 0.42 })
end

local function spawnBlastFx(center: Vector3, radius: number, color: Color3)
	local part = Instance.new("Part")
	part.Name = "BlastFx"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(radius * 2, radius * 2, radius * 2)
	part.Position = center
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.58
	part.Parent = getActiveFxFolder()
	table.insert(fxParts, { part = part, expiresAt = Workspace:GetServerTimeNow() + 0.22 })
end

-- High-visibility bio-burst cytoplasm death VFX (shockwave flash + droplet splatter).
local function spawnDeathBurst(center: Vector3, color: Color3, scale: number)
	spawnBlastFx(center, 4.2 * scale, color:Lerp(Color3.new(1, 1, 1), 0.35))
	local holder = Instance.new("Part")
	holder.Name = "DeathBurst"
	holder.Shape = Enum.PartType.Ball
	holder.Size = Vector3.new(3.2 * scale, 3.2 * scale, 3.2 * scale)
	holder.Position = center
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Material = Enum.Material.Neon
	holder.Color = color
	holder.Transparency = 0.15
	holder.Parent = getActiveFxFolder()

	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(color, Color3.fromRGB(255, 240, 180))
	em.LightEmission = 0.95
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.15 * scale * 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.02),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Lifetime = NumberRange.new(0.35, 0.72)
	em.Speed = NumberRange.new(18, 46)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Drag = 3.0
	em.Rate = 0
	em.Parent = holder
	em:Emit(38)

	table.insert(fxParts, { part = holder, expiresAt = Workspace:GetServerTimeNow() + 0.76 })
end

-- Walk up ancestors so hits on ANY part inside Visual (body, tail_l, flagellum) register cleanly.
local function findEnemyAncestor(inst: Instance): Model?
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		if cur:IsA("Model") and cur:GetAttribute("IsEnemy") == true then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

-- 3D circular chromatin sphere-net for Neutrophil NETosis Trap (works mid-air AND on terrain!).
local function buildNetWebModel(center: Vector3, radius: number): Model
	local m = Instance.new("Model")
	m.Name = "NETosisTrap"
	local webColor = Color3.fromRGB(246, 232, 168)
	local beadColor = Color3.fromRGB(255, 206, 108)

	local function makeStrand(
		a: Vector3,
		b: Vector3,
		thick: number,
		color: Color3,
		trans: number
	): Part
		local len = (b - a).Magnitude
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = trans
		p.Size = Vector3.new(thick, thick, math.max(0.2, len))
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		p.Parent = m
		return p
	end

	-- Faint spherical capture boundary clearly communicating the true circular 3D radius.
	local halo = Instance.new("Part")
	halo.Name = "Halo"
	halo.Shape = Enum.PartType.Ball
	halo.Size = Vector3.new(radius * 2, radius * 2, radius * 2)
	halo.Position = center
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.Material = Enum.Material.Neon
	halo.Transparency = 0.90
	halo.Color = webColor
	halo.Parent = m
	m.PrimaryPart = halo

	-- 3 orthogonal circular chromatin rings (horizontal + 2 vertical meridian hoops).
	local segs = 12
	for plane = 1, 3 do
		for i = 0, segs - 1 do
			local a1 = (i / segs) * math.pi * 2
			local a2 = ((i + 1) / segs) * math.pi * 2
			local p1: Vector3
			local p2: Vector3
			if plane == 1 then
				p1 = center + Vector3.new(math.cos(a1) * radius, 0, math.sin(a1) * radius)
				p2 = center + Vector3.new(math.cos(a2) * radius, 0, math.sin(a2) * radius)
			elseif plane == 2 then
				p1 = center + Vector3.new(math.cos(a1) * radius, math.sin(a1) * radius, 0)
				p2 = center + Vector3.new(math.cos(a2) * radius, math.sin(a2) * radius, 0)
			else
				p1 = center + Vector3.new(0, math.sin(a1) * radius, math.cos(a1) * radius)
				p2 = center + Vector3.new(0, math.sin(a2) * radius, math.cos(a2) * radius)
			end
			makeStrand(p1, p2, 0.24, webColor, 0.22)
			if i % 3 == 0 then
				local bead = Instance.new("Part")
				bead.Shape = Enum.PartType.Ball
				bead.Size = Vector3.new(0.75, 0.75, 0.75)
				bead.Position = p1
				bead.Anchored = true
				bead.CanCollide = false
				bead.CanQuery = false
				bead.Material = Enum.Material.Neon
				bead.Color = beadColor
				bead.Transparency = 0.14
				bead.Parent = m
			end
		end
	end

	-- 10 radiating 3D spokes anchored to the glowing core nucleus.
	for i = 1, 10 do
		local phi = math.acos(1 - 2 * ((i - 0.5) / 10))
		local theta = i * 2.39996
		local dir = Vector3.new(
			math.sin(phi) * math.cos(theta),
			math.cos(phi),
			math.sin(phi) * math.sin(theta)
		)
		makeStrand(center, center + dir * radius, 0.18, webColor, 0.28)
	end

	m.Parent = getActiveFxFolder()
	return m
end

local function deployTrapAt(owner: Player, dropPos: Vector3)
	local data = playerData[owner]
	if not data then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local ownedTraps: { number } = {}
	for idx, t in traps do
		if t.owner == owner then
			table.insert(ownedTraps, idx)
		end
	end
	if #ownedTraps >= CombatMath.TRAP_MAX_ACTIVE then
		local rm = traps[ownedTraps[1]]
		rm.model:Destroy()
		if rm.tether then
			rm.tether:Destroy()
		end
		table.remove(traps, ownedTraps[1])
	end

	local trapModel = buildNetWebModel(dropPos, CombatMath.TRAP_RADIUS)
	spawnBlastFx(dropPos, CombatMath.TRAP_RADIUS * 0.55, Color3.fromRGB(246, 232, 168))

	table.insert(traps, {
		model = trapModel,
		tether = nil,
		owner = owner,
		pos = dropPos,
		radius = CombatMath.TRAP_RADIUS,
		expiresAt = now + CombatMath.TRAP_LIFETIME,
		triggered = false,
	})
end

local function destroyEnemyAt(index: number)
	local enemy = enemies[index]
	table.remove(enemies, index)
	local wasDummy = enemy.isDummy
	spawnDeathBurst(enemy.primary.Position, enemy.color, enemy.scale)
	enemy.model:Destroy()
	if not wasDummy then
		WaveState.onEnemyRemoved(state, getConnectedIds())
		if state.phase == "Adaptation" then
			offerAdaptationsToAll()
		elseif state.phase == "Waiting" then
			betweenWaveTimer = BETWEEN_WAVE_DELAY
		end
	end
	syncAttributes()
end

local function spawnEnemy(enemyId: string, customPos: Vector3?, isDummy: boolean?)
	local def = WaveState.ENEMIES[enemyId]
	if not def then
		return
	end
	local scale = def.sizeScale or 2.2
	local spawnPos = customPos
	if not spawnPos then
		spawnPos =
			ArenaBuilder.sampleSpawn(state.stageId, world.obstacles, 3.2 * scale, world.spawnPoints)
	end

	local model = Instance.new("Model")
	model.Name = def.id
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color3FromRgb(def.color)

	-- Exposed front-facing weakpoints (-Z forward) so aiming at an approaching enemy always has a clean shot.
	local weakOffset = Vector3.new(0, 0.10, -1.75)
	local weakSize = Vector3.new(1.85, 1.85, 1.85)
	local tplName: string? = nil
	if def.id == "EColi" then
		body.Size = Vector3.new(2.2, 2.2, 4.4)
		weakOffset = Vector3.new(0, 0.08, -1.85)
		weakSize = Vector3.new(1.85, 1.85, 1.85)
		tplName = "EColiModel"
	elseif def.id == "Staphylococcus" then
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(3.2, 3.2, 3.2)
		weakOffset = Vector3.new(0, 0.12, -1.35)
		weakSize = Vector3.new(1.95, 1.95, 1.95)
		tplName = "StaphModel"
	elseif def.id == "Streptococcus" then
		body.Size = Vector3.new(2.0, 2.0, 3.8)
		weakOffset = Vector3.new(0, 0.08, -1.65)
		weakSize = Vector3.new(1.70, 1.70, 1.70)
		tplName = "StrepModel"
	elseif def.id == "Tuberculosis" then
		body.Size = Vector3.new(1.6, 1.6, 5.2)
		weakOffset = Vector3.new(0, 0.08, -2.20)
		weakSize = Vector3.new(1.55, 1.55, 1.55)
		tplName = "TuberculosisModel"
	elseif def.id == "Salmonella" then
		body.Size = Vector3.new(2.0, 2.0, 4.2)
		weakOffset = Vector3.new(0, 0.08, -1.78)
		weakSize = Vector3.new(1.70, 1.70, 1.70)
		tplName = "SalmonellaModel"
	elseif def.id == "Klebsiella" then
		body.Size = Vector3.new(2.8, 2.8, 4.8)
		weakOffset = Vector3.new(0, 0.10, -2.05)
		weakSize = Vector3.new(1.95, 1.95, 1.95)
		tplName = "KlebsiellaModel"
	end

	body.Size = body.Size * scale
	weakSize = weakSize * scale
	weakOffset = weakOffset * scale

	local lookTarget = if isDummy then world.labSpawnPos else world.organPart.Position
	local baseCf = CFrame.lookAt(spawnPos, lookTarget)
	body.CFrame = baseCf
	body.Parent = model

	local visualClone: Model? = nil
	local tpl = tplName and Assets and Assets:FindFirstChild(tplName)
	if tpl and tpl:IsA("Model") then
		body.Transparency = 1
		local clone = tpl:Clone()
		clone.Name = "Visual"
		clone:ScaleTo(clone:GetScale() * scale)
		clone:PivotTo(baseCf * VIS_FLIP)
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = true
			end
		end
		clone.Parent = model
		visualClone = clone
		-- Add generous rear tail hitbox for flagellated species so wagging tails always register hits.
		if def.id == "EColi" or def.id == "Salmonella" then
			local tailHit = Instance.new("Part")
			tailHit.Name = "TailHitbox"
			tailHit.Size = Vector3.new(2.2 * scale, 1.8 * scale, 4.4 * scale)
			tailHit.Anchored = true
			tailHit.CanCollide = false
			tailHit.CanQuery = true
			tailHit.Transparency = 1
			tailHit.CFrame = baseCf * CFrame.new(0, 0, 3.6 * scale)
			tailHit.Parent = model
		end
	end

	local weakpoint = Instance.new("Part")
	weakpoint.Name = "Weakpoint"
	weakpoint.Shape = Enum.PartType.Ball
	weakpoint.Size = weakSize
	weakpoint.Anchored = true
	weakpoint.CanCollide = false
	weakpoint.Material = Enum.Material.Neon
	weakpoint.Color = Color3.fromRGB(255, 224, 118)
	weakpoint.Transparency = 0.06
	weakpoint.CFrame = baseCf * CFrame.new(weakOffset)
	weakpoint.Parent = model
	weakpoint:SetAttribute("OffsetX", weakOffset.X)
	weakpoint:SetAttribute("OffsetY", weakOffset.Y)
	weakpoint:SetAttribute("OffsetZ", weakOffset.Z)

	local isRod = def.id == "EColi" or def.id == "Salmonella" or def.id == "Tuberculosis"
	local swimPhase = math.random() * math.pi * 2
	model.PrimaryPart = body
	model:SetAttribute("IsEnemy", true)
	model:SetAttribute("SwimPhase", swimPhase)
	model:SetAttribute("IsRooted", false)
	model:SetAttribute("IsSlowed", false)
	model.Parent = Workspace

	-- Adorn to visible weakpoint so BillboardGui is never culled when Body hitbox is invisible.
	local hpFill = makeHealthBar(weakpoint, 1.85 * scale + 1.6, def.label)
	local now = Workspace:GetServerTimeNow()
	table.insert(enemies, {
		model = model,
		primary = body,
		visual = visualClone,
		weakpoint = weakpoint,
		weakOffset = weakOffset,
		enemyId = def.id,
		isRod = isRod,
		scale = scale,
		color = color3FromRgb(def.color),
		attackKind = def.attackKind,
		rangedRange = def.rangedRange,
		rangedDamage = def.rangedDamage,
		rangedOrganDamage = def.rangedOrganDamage,
		basePos = spawnPos,
		baseRot = baseCf.Rotation,
		swimAltBias = if isDummy then 0 else math.random(0, 18),
		hp = if isDummy then def.hp * 2 else def.hp,
		maxHp = if isDummy then def.hp * 2 else def.hp,
		baseSpeed = def.speed,
		organDamage = def.organDamage,
		playerDamage = def.playerDamage,
		attackCooldown = def.attackCooldown,
		lastAttackTime = 0,
		slowUntil = 0,
		slowFactor = 1,
		rootUntil = 0,
		taggedUntil = 0,
		burnStacks = 0,
		burnUntil = 0,
		crosslinkUntil = 0,
		hookedAt = nil,
		hookedBy = nil,
		hookedUntil = 0,
		hookTargetPos = nil,
		trapStunnedBy = nil,
		trapShockDamage = false,
		stickyTrailUntil = 0,
		isDummy = isDummy == true,
		hpFill = hpFill,
		steerSign = if math.random() < 0.5 then -1 else 1,
		swimPhase = swimPhase,
		lastCheckPos = spawnPos,
		lastProgressTime = now,
		stuckCount = 0,
	})
end

-- 3D lingering circular slow net for Macrophage Mucus Trap (works mid-air & on terrain!).
local function spawnPuddle(center: Vector3, radius: number, slowFactor: number, duration: number)
	local netR = math.max(radius, CombatMath.MUCUS_NET_RADIUS)
	local part = Instance.new("Part")
	part.Name = "MucusTrap"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(netR * 2, netR * 2, netR * 2)
	part.Position = center
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 0.78
	part.Color = Color3.fromRGB(82, 224, 238)
	part.Material = Enum.Material.Neon
	part.Parent = getActiveFxFolder()
	table.insert(puddles, {
		part = part,
		center = center,
		radius = netR,
		slowFactor = slowFactor,
		expiresAt = Workspace:GetServerTimeNow() + duration,
	})
end

local function findEnemyIndexByModel(model: Instance): number?
	for i, e in enemies do
		if e.model == model then
			return i
		end
	end
	return nil
end

local function applyKillRewards(owner: Player, mode: Classes.AmmoMode, now: number)
	local data = playerData[owner]
	if not data then
		return
	end
	if state.phase ~= "Testing" then
		data.kills += 1
	end
	local cDef = Classes.getClass(data.classId)
	if cDef and cDef.killHeal > 0 and owner.Character then
		local hum = owner.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = math.min(hum.MaxHealth, hum.Health + cDef.killHeal)
		end
	end
	-- Chemotactic Stride: kills while Rallying Ligands is active extend the buff by +1.0s.
	if data.owned.engulfment_dash and now < data.rallyUntil then
		data.rallyUntil += CombatMath.RALLY_KILL_EXTEND
	end
	if data.owned.rapid_phagocytosis then
		data.magAmmo[data.ammoMode] =
			math.min(mode.magSize, (data.magAmmo[data.ammoMode] or 0) + CombatMath.AMMO_REFUND)
	end
	syncPlayerAmmo(owner, data)
	if data.owned.bloodlust_momentum then
		table.insert(data.killTimes, now)
		for i = #data.killTimes, 1, -1 do
			if (now - data.killTimes[i]) > CombatMath.BLOODLUST_WINDOW then
				table.remove(data.killTimes, i)
			end
		end
		if #data.killTimes >= 3 then
			data.bloodlustUntil = now + CombatMath.BLOODLUST_DURATION
			table.clear(data.killTimes)
		end
	end
end

local function applyAreaBlast(
	center: Vector3,
	radius: number,
	damage: number,
	color: Color3,
	owner: Player,
	mode: Classes.AmmoMode,
	chainDepth: number?
)
	local now = Workspace:GetServerTimeNow()
	local depth = chainDepth or 0
	spawnBlastFx(center, radius, color)
	local data = playerData[owner]
	local chainPositions: { Vector3 } = {}
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		if (enemy.primary.Position - center).Magnitude <= radius then
			local wasSlowed = enemy.slowUntil > now
			local ePos = enemy.primary.Position
			enemy.hp = math.max(0, enemy.hp - damage)
			updateHealthBar(enemy, now)
			if enemy.hp <= 0 then
				destroyEnemyAt(i)
				applyKillRewards(owner, mode, now)
				if
					wasSlowed
					and data
					and data.owned.complement_cascade
					and depth < CombatMath.CASCADE_MAX_DEPTH
				then
					table.insert(chainPositions, ePos)
				end
			end
		end
	end
	for _, cp in chainPositions do
		applyAreaBlast(cp, radius, damage, color, owner, mode, depth + 1)
	end
end

local function applyEnemyDamage(
	index: number,
	hit: CombatMath.HitResult,
	owner: Player,
	mode: Classes.AmmoMode,
	isChain: boolean,
	now: number
): boolean
	local enemy = enemies[index]
	if not enemy then
		return false
	end
	if hit.slowDuration > 0 then
		enemy.slowUntil = math.max(enemy.slowUntil, now + hit.slowDuration)
		enemy.slowFactor = math.min(enemy.slowFactor, hit.slowFactor)
	end
	if hit.rootDuration > 0 then
		enemy.rootUntil = math.max(enemy.rootUntil, now + hit.rootDuration)
	end
	if hit.appliedTag then
		enemy.taggedUntil = now + 6.0
	elseif hit.detonatedMark then
		enemy.taggedUntil = 0
	end
	if hit.burnStacks > 0 then
		enemy.burnStacks = math.min(5, enemy.burnStacks + hit.burnStacks)
		enemy.burnUntil = now + CombatMath.BURN_DURATION
	end
	if hit.selfHealSip > 0 and owner.Character then
		local hum = owner.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = math.min(hum.MaxHealth, hum.Health + hit.selfHealSip)
		end
	end

	local wasSlowOrTagged = (enemy.slowUntil > now) or (enemy.taggedUntil > now)
	enemy.hp = math.max(0, enemy.hp - hit.damage)
	updateHealthBar(enemy, now)

	if enemy.hp <= 0 then
		local pos = enemy.primary.Position
		local wasHookedBy = enemy.hookedBy
		local wasHookedAt = enemy.hookedAt
		destroyEnemyAt(index)
		applyKillRewards(owner, mode, now)
		local data = playerData[owner]
		if data then
			-- NKT Grappling Hook: kill within 1s refunds the hook cooldown immediately!
			if wasHookedBy == owner and CombatMath.shouldRefundHook(wasHookedAt, now) then
				data.abilityReadyAt = now
				if data.owned.hook_reload then
					data.magAmmo[data.ammoMode] = math.min(
						mode.magSize,
						(data.magAmmo[data.ammoMode] or 0) + CombatMath.NKT_HOOK_RELOAD_SHELLS
					)
				end
				syncPlayerAmmo(owner, data)
			end
			-- NKT close-range aggression kills.
			local ownerRoot = owner.Character
				and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				ownerRoot
				and (pos - ownerRoot.Position).Magnitude <= CombatMath.NKT_POINT_BLANK_DIST
			then
				if data.owned.perforin_shrapnel then
					applyAreaBlast(
						pos,
						CombatMath.NKT_SHRAPNEL_RADIUS,
						CombatMath.NKT_SHRAPNEL_DAMAGE,
						Color3.fromRGB(255, 72, 96),
						owner,
						mode,
						0
					)
				end
				if data.owned.savage_momentum then
					local hum = owner.Character
						and owner.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						hum.Health =
							math.min(hum.MaxHealth, hum.Health + CombatMath.NKT_SAVAGE_HEAL)
					end
					data.savageUntil = now + CombatMath.NKT_SAVAGE_DURATION
					syncPlayerAmmo(owner, data)
				end
			end
			-- Antigen Reclaim: weakpoint kills heal the shooter directly.
			if hit.weakpoint and data.owned.antigen_tag and owner.Character then
				local hum = owner.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health =
						math.min(hum.MaxHealth, hum.Health + CombatMath.WEAKPOINT_KILL_HEAL)
				end
			end
			-- B-Cell Memory Recall: weakpoint kills refund 1 sniper round directly.
			if hit.weakpoint and data.owned.memory_recall then
				data.magAmmo[data.ammoMode] = math.min(
					mode.magSize,
					(data.magAmmo[data.ammoMode] or 0) + CombatMath.BCELL_MEMORY_REFUND
				)
				syncPlayerAmmo(owner, data)
			end
			-- B-Cell Germinal Poise: while at full HP, weakpoint kills trim Clonal Strike cooldown.
			if hit.weakpoint and data.owned.germinal_poise and owner.Character then
				local hum = owner.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health >= hum.MaxHealth - 0.5 then
					data.abilityReadyAt =
						math.max(now, data.abilityReadyAt - CombatMath.BCELL_GERMINAL_CD_TRIM)
					syncPlayerAmmo(owner, data)
				end
			end
			if not isChain then
				if data.classId == "BCell" then
					local undmg = now - data.lastDamagedAt
					local maxChain, cRadius, dmgFrac =
						CombatMath.getBCellChainParams(data.owned, undmg)
					local spawned = 0
					for ci = #enemies, 1, -1 do
						local other = enemies[ci]
						if (other.primary.Position - pos).Magnitude <= cRadius then
							spawnTracer(
								pos,
								other.primary.Position,
								Color3.fromRGB(92, 184, 255),
								0.14,
								0.24
							)
							spawnBlastFx(other.primary.Position, 3.2, Color3.fromRGB(92, 184, 255))
							local cHit = CombatMath.resolveHit(mode, data.owned, {
								kind = "enemy",
								slowed = other.slowUntil > now,
								weakpoint = data.owned.chain_resonance and hit.weakpoint,
							})
							cHit.damage = math.floor(cHit.damage * dmgFrac)
							applyEnemyDamage(ci, cHit, owner, mode, true, now)
							spawned += 1
							if spawned >= maxChain then
								break
							end
						end
					end
				end
				if hit.weakpoint and data.owned.oxidative_burst then
					applyAreaBlast(
						pos,
						CombatMath.OXIDATIVE_RADIUS,
						CombatMath.OXIDATIVE_DAMAGE,
						Color3.fromRGB(255, 190, 64),
						owner,
						mode,
						0
					)
				end
				if wasSlowOrTagged and data.owned.complement_cascade then
					applyAreaBlast(
						pos,
						CombatMath.CASCADE_RADIUS,
						CombatMath.CASCADE_DAMAGE,
						Color3.fromRGB(92, 212, 232),
						owner,
						mode,
						1
					)
				end
				if mode.id == "Phagocyte" and data.owned.phagocytic_chain then
					local spawned = 0
					for ci = #enemies, 1, -1 do
						local other = enemies[ci]
						if (other.primary.Position - pos).Magnitude <= 30 then
							-- High-clarity glowing split beam + impact pop + slow effect.
							spawnTracer(
								pos,
								other.primary.Position,
								Color3.fromRGB(92, 238, 255),
								0.20,
								0.26
							)
							spawnBlastFx(other.primary.Position, 3.8, Color3.fromRGB(92, 238, 255))
							local cHit = CombatMath.resolveHit(mode, data.owned, {
								kind = "enemy",
								slowed = other.slowUntil > now,
							})
							cHit.damage = math.floor(cHit.damage * 0.65)
							cHit.slowDuration = CombatMath.CHAIN_SLOW_DURATION
							cHit.slowFactor = CombatMath.CHAIN_SLOW_FACTOR
							applyEnemyDamage(ci, cHit, owner, mode, true, now)
							spawned += 1
							if spawned >= CombatMath.CHAIN_COUNT then
								break
							end
						end
					end
				end
			end
		end
		return true
	end
	return false
end

local function beginReload(player: Player, data: PlayerData)
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now < data.reloadingUntil or (data.magAmmo[data.ammoMode] or 0) >= mode.magSize then
		return
	end
	local hpRatio = 1
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.MaxHealth > 0 then
		hpRatio = hum.Health / hum.MaxHealth
	end
	local dur = CombatMath.getReloadDuration(
		mode.reloadTime,
		data.owned,
		hpRatio,
		now < data.rallyUntil,
		now - data.lastDamagedAt
	)
	data.reloadingUntil = now + dur
	player:SetAttribute("ReloadDuration", dur)
	syncPlayerAmmo(player, data)
end

local function rebuildWorldAndHub(stageId: string)
	WaveState.setStage(state, stageId)
	Workspace:SetAttribute("LayoutFrom", 1)
	Workspace:SetAttribute("LayoutTo", 1)
	world = ArenaBuilder.buildWorld(stageId, {
		isHubPhase = function()
			return state.phase == "Hub"
		end,
		onSelectClass = function(plr, classId)
			setPlayerClass(plr, classId)
		end,
		onSelectStage = function(_, newStageId)
			if state.stageId == newStageId then
				return
			end
			rebuildWorldAndHub(newStageId)
			syncAttributes()
		end,
		onOpenMenu = function(plr, kind)
			remotes.OpenHubMenu:FireClient(plr, kind)
		end,
		onDeploy = function()
			if (Workspace:GetServerTimeNow() - deployDebounce) < 1.2 then
				return
			end
			deployDebounce = Workspace:GetServerTimeNow()
			clearEntities()
			for _, p in getConnectedPlayers() do
				local d = playerData[p]
				d.owned = {}
				d.kills = 0
				d.offered = {}
				d.offeredList = {}
				d.magAmmo = initMagazines(d.classId)
				d.reloadingUntil = 0
				d.abilityReadyAt = 0
				d.rallyUntil = 0
				d.deathCount = 0
				d.isDead = false
				d.respawnAt = 0
				updateOwnedAttribute(p, d)
				syncPlayerAmmo(p, d)
				syncPlayerLife(p, d)
			end
			teleportSquad(world.arenaSpawnPos)
			startWaveIfReady()
		end,
		onEnterLab = function()
			if (Workspace:GetServerTimeNow() - deployDebounce) < 1.0 then
				return
			end
			deployDebounce = Workspace:GetServerTimeNow()
			clearEntities()
			WaveState.enterTesting(state)
			teleportSquad(world.labSpawnPos)
			spawnEnemy("EColi", world.labCenter + Vector3.new(-22, 6.2, -20), true)
			spawnEnemy("Staphylococcus", world.labCenter + Vector3.new(0, 6.8, -22), true)
			spawnEnemy("Streptococcus", world.labCenter + Vector3.new(24, 6.2, -20), true)
			syncAttributes()
		end,
		onReturnHub = function()
			clearEntities()
			for _, p in getConnectedPlayers() do
				local d = playerData[p]
				d.deathCount = 0
				d.isDead = false
				d.respawnAt = 0
				syncPlayerLife(p, d)
			end
			WaveState.resetToHub(state, #getConnectedPlayers())
			teleportSquad(world.hubSpawnPos)
			syncAttributes()
		end,
	})
	copyFlesh()
end

rebuildWorldAndHub("heart")

local function onPlayerReady(player: Player)
	if playerData[player] then
		return
	end
	local data: PlayerData = {
		classId = Classes.MACROPHAGE.id,
		ammoMode = Classes.MACROPHAGE.modeOrder[1],
		magAmmo = initMagazines(Classes.MACROPHAGE.id),
		reloadingUntil = 0,
		owned = {},
		lastFireTime = 0,
		lastGolgiTime = nil,
		abilityReadyAt = 0,
		lastTrapCastTime = 0,
		rallyUntil = 0,
		shotCounter = 0,
		killTimes = {},
		bloodlustUntil = 0,
		kills = 0,
		lastDamagedAt = 0,
		wpStreak = 0,
		savageUntil = 0,
		offered = {},
		offeredList = {},
		isDead = false,
		deathCount = 0,
		respawnAt = 0,
	}
	playerData[player] = data
	player:SetAttribute("ClassId", data.classId)
	syncPlayerAmmo(player, data)
	syncPlayerLife(player, data)
	updateOwnedAttribute(player, data)

	player.CharacterAdded:Connect(function(char)
		local spawnTarget = if state.phase == "Wave"
				or state.phase == "Waiting"
				or state.phase == "Adaptation"
			then world.arenaSpawnPos
			elseif state.phase == "Testing" then world.labSpawnPos
			else world.hubSpawnPos
		task.defer(function()
			if char.Parent then
				char:PivotTo(CFrame.new(getSafeSpawnPos(spawnTarget)))
			end
		end)
		local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				local d = playerData[player]
				if not d then
					return
				end
				local inMatch = state.phase == "Wave"
					or state.phase == "Waiting"
					or state.phase == "Adaptation"
				if inMatch then
					d.deathCount += 1
					d.respawnAt = Workspace:GetServerTimeNow()
						+ CombatMath.getRespawnDuration(d.deathCount)
				else
					d.respawnAt = Workspace:GetServerTimeNow() + 1.5
				end
				d.isDead = true
				d.reloadingUntil = 0
				syncPlayerAmmo(player, d)
				syncPlayerLife(player, d)
			end)
		end
	end)

	if not player.Character then
		task.spawn(function()
			player:LoadCharacter()
		end)
	end
end

local function watchPlayer(player: Player)
	if player.Presence == Enum.PlayerPresence.Connected then
		onPlayerReady(player)
		return
	end
	local conn: RBXScriptConnection?
	conn = player:GetPropertyChangedSignal("Presence"):Connect(function()
		if player.Presence == Enum.PlayerPresence.Connected then
			if conn then
				conn:Disconnect()
				conn = nil
			end
			onPlayerReady(player)
		end
	end)
end

Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
Players.PlayerRemoving:Connect(function(player)
	playerData[player] = nil
	if state.phase == "Adaptation" and WaveState.recordPick(state, player.UserId) then
		beginShiftWait()
	end
end)

-- Active Abilities: Macrophage Rallying Ligands & Neutrophil HP-cost fibrous NETosis Trap.
remotes.UseAbility.OnServerEvent:Connect(function(player, _origin, dir)
	local data = playerData[player]
	if
		not data
		or data.isDead
		or (state.phase ~= "Wave" and state.phase ~= "Waiting" and state.phase ~= "Testing")
	then
		return
	end
	local cDef = Classes.getClass(data.classId)
	if not cDef or not cDef.ability then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end

	if cDef.ability.id == "rallying_ligands" then
		if now < data.abilityReadyAt then
			return
		end
		data.abilityReadyAt = now + cDef.ability.cooldown
		local rallyEnd = now + CombatMath.RALLY_DURATION
		spawnBlastFx(root.Position, CombatMath.RALLY_RADIUS * 0.65, Color3.fromRGB(239, 222, 152))
		for _, ally in getConnectedPlayers() do
			local aRoot = ally.Character
				and ally.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				ally == player
				or (aRoot and (aRoot.Position - root.Position).Magnitude <= CombatMath.RALLY_RADIUS)
			then
				local ad = playerData[ally]
				if ad then
					ad.rallyUntil = math.max(ad.rallyUntil, rallyEnd)
					syncPlayerAmmo(ally, ad)
				end
			end
		end
		-- Ligand Surge: refill 35% of magazine & knock close pathogens back.
		if data.owned.vortex_engulf then
			local addAmmo = math.ceil(mode.magSize * CombatMath.RALLY_SURGE_MAG_FRAC)
			data.magAmmo[data.ammoMode] =
				math.min(mode.magSize, (data.magAmmo[data.ammoMode] or 0) + addAmmo)
			for _, enemy in enemies do
				if not enemy.isDummy then
					local away = enemy.basePos - root.Position
					if away.Magnitude > 0.1 and away.Magnitude <= 20 then
						enemy.basePos += away.Unit * 10
					end
				end
			end
		end
		syncPlayerAmmo(player, data)
	elseif cDef.ability.id == "netosis_trap" then
		-- No cooldown: costs 18 HP (0.35s debounce, won't self-kill).
		-- Launches a 3D chromatin projectile that deploys on enemy contact, terrain hit, or medium range.
		if (now - data.lastTrapCastTime) < CombatMath.NET_DEBOUNCE then
			return
		end
		if not CombatMath.canPayAbilityHp(hum.Health, cDef.ability.hpCost) then
			return
		end
		data.lastTrapCastTime = now
		hum.Health = math.max(1, hum.Health - cDef.ability.hpCost)

		local aimDir = if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector.Unit
		local startPos = root.Position + Vector3.new(0, 1.5, 0) + aimDir * 3.0
		local orb = Instance.new("Part")
		orb.Name = "NetosisProjectile"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(2.2, 2.2, 2.2)
		orb.Position = startPos
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.Material = Enum.Material.Neon
		orb.Color = Color3.fromRGB(246, 232, 168)
		orb.Parent = Workspace

		table.insert(trapProjectiles, {
			part = orb,
			owner = player,
			pos = startPos,
			dir = aimDir,
			traveled = 0,
			maxRange = CombatMath.TRAP_MAX_RANGE,
		})
	elseif cDef.ability.id == "clonal_strike" then
		-- Targets the species under your crosshair (or nearest to aim ray) and hits every enemy of that species!
		if now < data.abilityReadyAt or #enemies == 0 then
			return
		end
		local aimDir = if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector.Unit
		local eye = root.Position + Vector3.new(0, 1.8, 0)
		local bestIdx: number? = nil
		local bestScore = -2
		for i, enemy in enemies do
			local toE = enemy.primary.Position - eye
			if toE.Magnitude > 0.1 then
				local score = toE.Unit:Dot(aimDir)
				if score > bestScore then
					bestScore = score
					bestIdx = i
				end
			end
		end
		if not bestIdx or bestScore < 0.72 then
			return
		end
		local targetSpecies = enemies[bestIdx].enemyId
		local frac = CombatMath.getBCellAbilityFrac(data.kills)
		data.abilityReadyAt = now + cDef.ability.cooldown
		local hitCount = 0
		for i = #enemies, 1, -1 do
			local enemy = enemies[i]
			if enemy.enemyId == targetSpecies then
				local ePos = enemy.primary.Position
				spawnTracer(
					ePos + Vector3.new(0, 52, 0),
					ePos,
					Color3.fromRGB(92, 184, 255),
					0.36,
					0.32
				)
				spawnBlastFx(ePos, 7.5, Color3.fromRGB(92, 184, 255))
				local dmg = math.max(1, math.floor(enemy.maxHp * frac + 0.5))
				if data.owned.clonal_echo then
					enemy.slowUntil =
						math.max(enemy.slowUntil, now + CombatMath.BCELL_CLONAL_SLOW_DURATION)
					enemy.slowFactor =
						math.min(enemy.slowFactor, CombatMath.BCELL_CLONAL_SLOW_FACTOR)
				end
				if data.owned.crosslink_shot then
					enemy.crosslinkUntil = now + 8.0
				end
				enemy.hp = math.max(0, enemy.hp - dmg)
				updateHealthBar(enemy, now)
				hitCount += 1
				if enemy.hp <= 0 then
					destroyEnemyAt(i)
					applyKillRewards(player, mode, now)
				end
			end
		end
		if hitCount > 0 then
			remotes.ShotFeedback:FireClient(player, "weakpoint")
		end
		syncPlayerAmmo(player, data)
	elseif cDef.ability.id == "grappling_hook" then
		if now < data.abilityReadyAt then
			return
		end
		local aimDir = if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector.Unit
		local hookRange = CombatMath.getHookRange(data.owned)
		local eye = root.Position + Vector3.new(0, 1.5, 0)
		local ex: { Instance } = { char }
		local fxF = Workspace:FindFirstChild("ImmuneActiveFx")
		if fxF then
			table.insert(ex, fxF)
		end
		local res = castWorld(eye, aimDir * hookRange, ex)
		if not res or not res.Instance then
			return
		end
		data.abilityReadyAt = now + cDef.ability.cooldown
		local hitPos = res.Position
		spawnTracer(eye + aimDir * 1.4, hitPos, Color3.fromRGB(255, 72, 96), 0.22, 0.28)
		spawnBlastFx(hitPos, 3.0, Color3.fromRGB(255, 72, 96))

		local hitModel = findEnemyAncestor(res.Instance)
		local ei = if hitModel and hitModel:GetAttribute("IsEnemy")
			then findEnemyIndexByModel(hitModel)
			else nil
		if ei then
			local enemy = enemies[ei]
			local pullDest = root.Position + aimDir * 7.5 + Vector3.new(0, 0.5, 0)
			enemy.hookedBy = player
			enemy.hookedAt = now
			enemy.hookedUntil = now + 0.55
			enemy.hookTargetPos = pullDest
			enemy.rootUntil =
				math.max(enemy.rootUntil, now + (if data.owned.serrated_barb then 1.8 else 0.7))
			if data.owned.serrated_barb then
				enemy.burnStacks = math.min(5, enemy.burnStacks + 2)
				enemy.burnUntil = now + CombatMath.BURN_DURATION
			end
			if data.owned.blood_tether then
				hum.Health = math.min(hum.MaxHealth, hum.Health + CombatMath.NKT_BLOOD_TETHER_HEAL)
			end
			if data.owned.double_lash then
				for oi, other in enemies do
					if
						oi ~= ei
						and (other.primary.Position - enemy.primary.Position).Magnitude <= 18
					then
						other.hookedBy = player
						other.hookedAt = now
						other.hookedUntil = now + 0.55
						other.hookTargetPos = pullDest + Vector3.new(2.5, 0, 0)
						break
					end
				end
			end
			remotes.ShotFeedback:FireClient(player, "hit")
		else
			-- Terrain hook: pull the player aggressively toward the anchor point!
			remotes.GrapplePull:FireClient(player, hitPos, data.owned.killer_slam == true)
			if data.owned.killer_slam then
				task.delay(0.42, function()
					if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
						local pr = player.Character.HumanoidRootPart.Position
						applyAreaBlast(
							pr,
							CombatMath.NKT_SLAM_RADIUS,
							CombatMath.NKT_SLAM_DAMAGE,
							Color3.fromRGB(255, 72, 96),
							player,
							mode,
							0
						)
					end
				end)
			end
		end
		syncPlayerAmmo(player, data)
	end
end)

remotes.SelectClass.OnServerEvent:Connect(function(player, classId)
	if state.phase == "Hub" and typeof(classId) == "string" then
		setPlayerClass(player, classId)
	end
end)

remotes.SelectStage.OnServerEvent:Connect(function(_, stageId)
	if state.phase == "Hub" and typeof(stageId) == "string" then
		rebuildWorldAndHub(stageId)
		syncAttributes()
	end
end)

remotes.LabSetClass.OnServerEvent:Connect(function(player, classId)
	if state.phase == "Testing" and typeof(classId) == "string" then
		setPlayerClass(player, classId)
		local data = playerData[player]
		if data then
			table.clear(data.owned)
			updateOwnedAttribute(player, data)
		end
	end
end)

remotes.LabToggleAdaptation.OnServerEvent:Connect(function(player, adaptId)
	local data = playerData[player]
	if not data or state.phase ~= "Testing" or typeof(adaptId) ~= "string" then
		return
	end
	if not Adaptations.getById(adaptId) then
		return
	end
	data.owned[adaptId] = if data.owned[adaptId] then nil else true
	updateOwnedAttribute(player, data)
end)

remotes.LabSpawnDummy.OnServerEvent:Connect(function(_, enemyId)
	if state.phase ~= "Testing" or typeof(enemyId) ~= "string" then
		return
	end
	if WaveState.ENEMIES[enemyId] then
		local jitter = Vector3.new(math.random(-24, 24), math.random(6, 12), math.random(-28, -8))
		spawnEnemy(enemyId, world.labCenter + jitter, true)
	end
end)

remotes.ReturnToHub.OnServerEvent:Connect(function()
	if state.phase ~= "Victory" and state.phase ~= "Defeat" and state.phase ~= "Testing" then
		return
	end
	clearEntities()
	for _, p in getConnectedPlayers() do
		local d = playerData[p]
		d.deathCount = 0
		d.isDead = false
		d.respawnAt = 0
		syncPlayerLife(p, d)
	end
	WaveState.resetToHub(state, #getConnectedPlayers())
	teleportSquad(world.hubSpawnPos)
	syncAttributes()
end)

remotes.SwitchAmmo.OnServerEvent:Connect(function(player, deltaOrMode)
	local data = playerData[player]
	if not data or data.isDead then
		return
	end
	local prev = data.ammoMode
	local nextMode = prev
	if typeof(deltaOrMode) == "number" then
		nextMode = Classes.cycleMode(data.classId, prev, if deltaOrMode >= 0 then 1 else -1)
	elseif typeof(deltaOrMode) == "string" and Classes.isValidMode(data.classId, deltaOrMode) then
		nextMode = deltaOrMode
	end
	if nextMode ~= prev then
		data.ammoMode = nextMode
		data.reloadingUntil = 0
		syncPlayerAmmo(player, data)
	end
end)

remotes.Reload.OnServerEvent:Connect(function(player)
	local d = playerData[player]
	if d and not d.isDead then
		beginReload(player, d)
	end
end)

remotes.FireShot.OnServerEvent:Connect(function(player, origin, dir)
	local data = playerData[player]
	if
		not data
		or data.isDead
		or (state.phase ~= "Wave" and state.phase ~= "Waiting" and state.phase ~= "Testing")
	then
		return
	end
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then
		return
	end
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local char = player.Character
	local humForRate = char and char:FindFirstChildOfClass("Humanoid")
	local hpRatio = if humForRate and humForRate.MaxHealth > 0
		then humForRate.Health / humForRate.MaxHealth
		else 1
	local effCooldown = CombatMath.getEffectiveFireCooldown(
		mode.fireCooldown,
		(now < data.rallyUntil) or (now < data.savageUntil),
		data.owned,
		hpRatio
	)
	local shotTime = CombatMath.acceptShot(now, data.lastFireTime, effCooldown)
	if now < data.reloadingUntil or not shotTime then
		return
	end
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head or (origin - head.Position).Magnitude > MAX_SHOT_OFFSET then
		return
	end

	local bottomless = now < data.bloodlustUntil
	local ammo = data.magAmmo[data.ammoMode] or mode.magSize
	if not bottomless and ammo <= 0 then
		beginReload(player, data)
		return
	end
	data.lastFireTime = shotTime
	data.shotCounter += 1
	if not bottomless then
		data.magAmmo[data.ammoMode] = ammo - 1
		syncPlayerAmmo(player, data)
		if ammo - 1 <= 0 then
			beginReload(player, data)
		end
	end

	local unitDir = dir.Unit
	local exclude: { Instance } = { char }
	for _, p in puddles do
		table.insert(exclude, p.part)
	end
	for _, t in fxParts do
		table.insert(exclude, t.part)
	end
	for _, tr in traps do
		table.insert(exclude, tr.model)
		if tr.tether then
			table.insert(exclude, tr.tether)
		end
	end
	for _, tp in trapProjectiles do
		table.insert(exclude, tp.part)
	end
	for _, ep in enemyProjectiles do
		table.insert(exclude, ep.part)
	end
	local arenaFolder = Workspace:FindFirstChild("ImmuneArena")
	if arenaFolder then
		local tFolder = arenaFolder:FindFirstChild("SpawnTunnels")
		if tFolder then
			table.insert(exclude, tFolder)
		end
		local vFolder = arenaFolder:FindFirstChild("ProceduralBioVfx")
		if vFolder then
			table.insert(exclude, vFolder)
		end
	end

	local result = castWorld(origin, unitDir * mode.range, exclude)
	local endPos = if result then result.Position else origin + unitDir * mode.range
	local right = unitDir:Cross(Vector3.yAxis)
	local side = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	local up = side:Cross(unitDir).Unit
	local muzzleStart = if (endPos - origin).Magnitude > 5.0
		then origin + unitDir * 3.0 + side * 0.45 - up * 0.32
		else origin + unitDir * 1.2

	-- Multi-pellet scatter shotgun path (NKT Perforin Shotgun).
	local pelletCount = mode.pellets or 1
	if pelletCount > 1 then
		local spread = mode.spreadRad or 0.09
		local anyKill, anyWeak, anyHit = false, false, false
		for _ = 1, pelletCount do
			local sx = (math.random() - 0.5) * 2 * spread
			local sy = (math.random() - 0.5) * 2 * spread
			local pDir = (unitDir + side * sx + up * sy).Unit
			local pRes = castWorld(origin, pDir * mode.range, exclude)
			local pEnd = if pRes then pRes.Position else origin + pDir * mode.range
			spawnTracer(muzzleStart, pEnd, color3FromRgb(mode.color), 0.06, 0.08, player)
			if pRes and pRes.Instance then
				local pModel = findEnemyAncestor(pRes.Instance)
				if pModel and pModel:GetAttribute("IsEnemy") then
					local pei = findEnemyIndexByModel(pModel)
					if pei then
						local pEnemy = enemies[pei]
						local pWeak = pRes.Instance.Name == "Weakpoint"
						local pHit = CombatMath.resolveHit(mode, data.owned, {
							kind = "enemy",
							slowed = pEnemy.slowUntil > now,
							tagged = pEnemy.taggedUntil > now,
							weakpoint = pWeak,
							shotNumber = data.shotCounter,
						})
						if
							data.owned.point_blank_fury
							and (pRes.Position - origin).Magnitude
								<= CombatMath.NKT_POINT_BLANK_DIST
						then
							pHit.damage =
								math.floor(pHit.damage * CombatMath.NKT_POINT_BLANK_MULT + 0.5)
						end
						local pKilled = applyEnemyDamage(pei, pHit, player, mode, false, now)
						spawnImpactBurst(pEnd, color3FromRgb(mode.color), pWeak)
						anyHit = true
						if pWeak then
							anyWeak = true
						end
						if pKilled then
							anyKill = true
						end
					end
				end
			end
		end
		if anyKill then
			remotes.ShotFeedback:FireClient(player, if anyWeak then "weakpoint_kill" else "kill")
		elseif anyWeak then
			remotes.ShotFeedback:FireClient(player, "weakpoint")
		elseif anyHit then
			remotes.ShotFeedback:FireClient(player, "hit")
		end
		return
	end

	spawnTracer(muzzleStart, endPos, color3FromRgb(mode.color), nil, nil, player)
	if not result or not result.Instance then
		return
	end

	local hitInst = result.Instance
	local hitModel = findEnemyAncestor(hitInst) or hitInst:FindFirstAncestorOfClass("Model")
	if mode.id == "Repair" then
		if hitModel then
			local targetPlayer = Players:GetPlayerFromCharacter(hitModel)
			local isAllyDummy = hitModel:GetAttribute("IsAllyDummy") == true
			if (targetPlayer and targetPlayer ~= player) or isAllyDummy then
				local hum = hitModel:FindFirstChildOfClass("Humanoid")
				if hum then
					local hit = CombatMath.resolveHit(mode, data.owned, { kind = "ally" })
					hum.Health = if isAllyDummy and hum.Health >= hum.MaxHealth
						then 50
						else math.min(hum.MaxHealth, hum.Health + hit.heal)
					if hit.pullCdTrim > 0 then
						data.abilityReadyAt = math.max(now, data.abilityReadyAt - hit.pullCdTrim)
						syncPlayerAmmo(player, data)
					end
					if hit.triageHeal > 0 then
						for _, other in getConnectedPlayers() do
							if other ~= targetPlayer and other.Character then
								local oRoot =
									other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								local oHum = other.Character:FindFirstChildOfClass("Humanoid")
								if oRoot and oHum and (oRoot.Position - endPos).Magnitude <= 14 then
									oHum.Health =
										math.min(oHum.MaxHealth, oHum.Health + hit.triageHeal)
								end
							end
						end
					end
					remotes.ShotFeedback:FireClient(player, "heal")
				end
			end
		end
		return
	end

	if hitModel and hitModel:GetAttribute("IsEnemy") then
		local ei = findEnemyIndexByModel(hitModel)
		if ei then
			local enemy = enemies[ei]
			local isWeak = hitInst.Name == "Weakpoint"
			local hitPos = enemy.primary.Position
			local hit = CombatMath.resolveHit(mode, data.owned, {
				kind = "enemy",
				slowed = enemy.slowUntil > now,
				tagged = enemy.taggedUntil > now,
				weakpoint = isWeak,
				shotNumber = data.shotCounter,
			})
			-- B-Cell precision & avoid-damage modifiers.
			if data.classId == "BCell" then
				if isWeak then
					if data.owned.affinity_maturation and data.wpStreak > 0 then
						hit.damage = math.floor(
							hit.damage * (1 + data.wpStreak * CombatMath.BCELL_AFFINITY_PER_STACK)
								+ 0.5
						)
					end
					data.wpStreak =
						math.min(CombatMath.BCELL_AFFINITY_MAX_STACKS, data.wpStreak + 1)
				else
					data.wpStreak = 0
				end
				if
					data.owned.untouched_focus
					and (now - data.lastDamagedAt) >= CombatMath.BCELL_UNTOUCHED_FOCUS_TIME
				then
					hit.damage =
						math.floor(hit.damage * CombatMath.BCELL_UNTOUCHED_FOCUS_MULT + 0.5)
				end
				if enemy.crosslinkUntil > now then
					hit.damage += CombatMath.BCELL_CROSSLINK_BONUS
					enemy.crosslinkUntil = 0
				end
			end
			local killed = false
			if hit.pierce then
				for pi = #enemies, 1, -1 do
					local other = enemies[pi]
					local toE = other.primary.Position - origin
					local proj = toE:Dot(unitDir)
					if proj > 0 and proj <= mode.range then
						local perp = (toE - unitDir * proj).Magnitude
						if perp <= 5.5 then
							if applyEnemyDamage(pi, hit, player, mode, false, now) then
								killed = true
							end
						end
					end
				end
			elseif hit.splashRadius > 0 then
				local rad = if hit.echoRipple then hit.splashRadius * 1.65 else hit.splashRadius
				if hit.echoRipple then
					spawnBlastFx(hitPos, rad, Color3.fromRGB(92, 238, 255))
				end
				-- Snapshot: a cascade kill inside the loop removes other enemies and shifts indices.
				for _, other in table.clone(enemies) do
					local si = table.find(enemies, other)
					if si and (other.primary.Position - hitPos).Magnitude <= rad then
						local sHit = CombatMath.resolveHit(mode, data.owned, {
							kind = "enemy",
							slowed = other.slowUntil > now,
							tagged = other.taggedUntil > now,
							weakpoint = (other == enemy) and isWeak,
							shotNumber = data.shotCounter,
						})
						if hit.echoRipple and hit.echoDamage > 0 then
							sHit.damage += hit.echoDamage
						end
						if other ~= enemy then
							sHit.rootDuration = 0
						end
						if applyEnemyDamage(si, sHit, player, mode, false, now) then
							killed = true
						end
					end
				end
			else
				killed = applyEnemyDamage(ei, hit, player, mode, false, now)
			end
			if hit.puddleDuration > 0 then
				spawnPuddle(hitPos, mode.splashRadius, mode.slowFactor, hit.puddleDuration)
			end
			spawnImpactBurst(endPos, color3FromRgb(mode.color), isWeak)
			if killed then
				remotes.ShotFeedback:FireClient(player, if isWeak then "weakpoint_kill" else "kill")
			elseif isWeak then
				remotes.ShotFeedback:FireClient(player, "weakpoint")
			else
				remotes.ShotFeedback:FireClient(player, "hit")
			end
		end
	end
end)

remotes.PickAdaptation.OnServerEvent:Connect(function(player, adaptationId)
	local data = playerData[player]
	if not data or state.phase ~= "Adaptation" or typeof(adaptationId) ~= "string" then
		return
	end
	if not data.offered[adaptationId] then
		return
	end
	data.owned[adaptationId] = true
	data.offered = {}
	data.offeredList = {}
	updateOwnedAttribute(player, data)
	if WaveState.recordPick(state, player.UserId) then
		beginShiftWait()
	end
	syncAttributes()
end)

RunService.Heartbeat:Connect(function(dt)
	local now = Workspace:GetServerTimeNow()
	if
		(state.phase == "Defeat" or state.phase == "Victory")
		and lastClearedPhase ~= state.phase
	then
		lastClearedPhase = state.phase
		clearEntities()
	elseif state.phase ~= "Defeat" and state.phase ~= "Victory" then
		lastClearedPhase = state.phase
	end

	for player, data in playerData do
		if data.isDead and now >= data.respawnAt then
			local targetPos = if state.phase == "Wave"
					or state.phase == "Waiting"
					or state.phase == "Adaptation"
				then world.arenaSpawnPos
				elseif state.phase == "Testing" then world.labSpawnPos
				else world.hubSpawnPos
			data.isDead = false
			data.respawnAt = 0
			syncPlayerLife(player, data)
			task.spawn(respawnPlayerAt, player, data, targetPos)
		end
		if data.reloadingUntil > 0 and now >= data.reloadingUntil then
			local mode = Classes.getMode(data.classId, data.ammoMode)
			if mode then
				data.magAmmo[data.ammoMode] = mode.magSize
			end
			data.reloadingUntil = 0
			syncPlayerAmmo(player, data)
		end
		if state.phase == "Wave" and not data.isDead then
			local cDef = Classes.getClass(data.classId)
			if cDef and cDef.apoptosisDrain > 0 and player.Character then
				local hum = player.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					hum.Health = CombatMath.applyApoptosis(hum.Health, cDef.apoptosisDrain, dt)
				end
			end
		end
	end

	for i = #fxParts, 1, -1 do
		if now >= fxParts[i].expiresAt then
			fxParts[i].part:Destroy()
			table.remove(fxParts, i)
		end
	end
	for i = #puddles, 1, -1 do
		if now >= puddles[i].expiresAt then
			puddles[i].part:Destroy()
			table.remove(puddles, i)
		end
	end

	-- Passive 1 HP/s Organ regeneration across active rounds (no full reset between waves).
	if state.phase == "Wave" or state.phase == "Waiting" or state.phase == "Adaptation" then
		organRegenAcc += dt
		if organRegenAcc >= 1.0 then
			local healAmt = math.floor(organRegenAcc)
			organRegenAcc -= healAmt
			WaveState.healOrgan(state, healAmt)
		end
	else
		organRegenAcc = 0
	end

	-- Update flying 3D NETosis Trap projectiles (stops on enemy contact, terrain, or medium range).
	for tpi = #trapProjectiles, 1, -1 do
		local proj = trapProjectiles[tpi]
		local stepDist = CombatMath.TRAP_PROJ_SPEED * dt
		local nextPos = proj.pos + proj.dir * stepDist
		local hitPos: Vector3? = nil

		for _, enemy in enemies do
			if
				(enemy.basePos - nextPos).Magnitude
				<= (CombatMath.TRAP_HIT_RADIUS + enemy.scale * 1.4)
			then
				hitPos = enemy.basePos
				break
			end
		end
		if not hitPos then
			local ex: { Instance } = { proj.part }
			if proj.owner.Character then
				table.insert(ex, proj.owner.Character)
			end
			local r = castWorld(proj.pos, proj.dir * stepDist, ex)
			if r then
				hitPos = r.Position
			end
		end
		proj.traveled += stepDist
		if hitPos or proj.traveled >= proj.maxRange then
			local deployPos = hitPos or nextPos
			proj.part:Destroy()
			table.remove(trapProjectiles, tpi)
			deployTrapAt(proj.owner, deployPos)
		else
			proj.pos = nextPos
			proj.part.Position = nextPos
		end
	end

	-- Update enemy ranged bio-bolts.
	for epi = #enemyProjectiles, 1, -1 do
		local ep = enemyProjectiles[epi]
		if now >= ep.expiresAt then
			ep.part:Destroy()
			table.remove(enemyProjectiles, epi)
		else
			local nextPos = ep.pos + ep.vel * dt
			local hit = false
			for _, p in getConnectedPlayers() do
				local ch = p.Character
				local rt = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				local h = ch and ch:FindFirstChildOfClass("Humanoid")
				if rt and h and h.Health > 0 and (nextPos - rt.Position).Magnitude <= 3.6 then
					local pd = playerData[p]
					if pd then
						pd.lastDamagedAt = now
					end
					h:TakeDamage(ep.damage)
					spawnBlastFx(nextPos, 3.0, ep.part.Color)
					hit = true
					break
				end
			end
			if not hit and (nextPos - world.organPart.Position).Magnitude <= ORGAN_RADIUS then
				WaveState.damageOrgan(state, ep.organDamage, ep.enemyId)
				remotes.OrganHit:FireAllClients(state.stageId)
				spawnBlastFx(nextPos, 3.5, ep.part.Color)
				hit = true
			end
			if hit then
				ep.part:Destroy()
				table.remove(enemyProjectiles, epi)
			else
				ep.pos = nextPos
				ep.part.Position = nextPos
			end
		end
	end

	-- Update 3D circular NETosis Traps (fade softly in final 2s, clean destroy on expiry).
	for ti = #traps, 1, -1 do
		local trap = traps[ti]
		local rem = trap.expiresAt - now
		if rem <= 0 then
			trap.model:Destroy()
			if trap.tether then
				trap.tether:Destroy()
			end
			table.remove(traps, ti)
		else
			if rem < 2.0 then
				local fade = math.clamp(1 - (rem / 2.0), 0, 1)
				for _, d in trap.model:GetDescendants() do
					if d:IsA("BasePart") then
						d.Transparency = math.min(0.98, d.Transparency + fade * dt * 0.9)
					end
				end
			end
			local ownerData = playerData[trap.owner]
			local owned = if ownerData then ownerData.owned else {}
			for _, enemy in enemies do
				local d = (enemy.basePos - trap.pos).Magnitude
				if d <= trap.radius + enemy.scale * 1.1 then
					trap.triggered = true
					enemy.rootUntil = math.max(enemy.rootUntil, now + CombatMath.TRAP_STUN_DURATION)
					local extraSlow = if owned.sticky_webbing
						then CombatMath.TRAP_STICKY_BONUS
						else 0
					enemy.slowUntil = math.max(
						enemy.slowUntil,
						now
							+ CombatMath.TRAP_STUN_DURATION
							+ CombatMath.TRAP_SLOW_DURATION
							+ extraSlow
					)
					enemy.slowFactor = math.min(enemy.slowFactor, 0.35)
					enemy.trapStunnedBy = trap.owner
					if owned.trap_overcharge then
						enemy.trapShockDamage = true
					end
					if owned.netosis_anchor and not enemy.isDummy then
						local toCenter = trap.pos - enemy.basePos
						if toCenter.Magnitude > 1.5 then
							enemy.basePos += toCenter.Unit * math.min(toCenter.Magnitude, 8 * dt)
						end
					end
				end
			end
		end
	end

	if state.phase == "Wave" then
		spawnCooldown -= dt
		if spawnCooldown <= 0 and #state.remainingSpawns > 0 then
			local enemyId = WaveState.popSpawn(state)
			if enemyId then
				spawnEnemy(enemyId)
				spawnCooldown = state.spawnInterval
				syncAttributes()
			end
		end
	elseif state.phase == "Waiting" and state.waveIndex > 0 then
		betweenWaveTimer -= dt
		Workspace:SetAttribute("ShiftWaitTimer", math.max(0, math.ceil(betweenWaveTimer)))
		if betweenWaveTimer <= 0 then
			startWaveIfReady()
		end
	elseif state.phase == "Adaptation" then
		if WaveState.tickAdaptation(state, dt) then
			for _, player in getConnectedPlayers() do
				local data = playerData[player]
				if state.pendingPicks[player.UserId] and #data.offeredList > 0 then
					data.owned[data.offeredList[1]] = true
					data.offered = {}
					data.offeredList = {}
					updateOwnedAttribute(player, data)
					WaveState.recordPick(state, player.UserId)
				end
			end
			beginShiftWait()
		end
	end

	-- Precompute obstacle list including topY for smooth 3D steering over low mounds.
	local obsList: { { x: number, z: number, radius: number, topY: number? } } = {}
	for _, obs in world.obstacles do
		table.insert(
			obsList,
			{ x = obs.pos.X, z = obs.pos.Z, radius = obs.radius, topY = obs.topY }
		)
	end

	local aliveCoords: { { x: number, z: number, aggroRange: number? } } = {}
	local alivePlayers: { Player } = {}
	for _, p in getConnectedPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local data = playerData[p]
			local cDef = data and Classes.getClass(data.classId)
			local effRange = CombatMath.AGGRO_RANGE + (if cDef then cDef.aggroBonus else 0)
			table.insert(
				aliveCoords,
				{ x = root.Position.X, z = root.Position.Z, aggroRange = effRange }
			)
			table.insert(alivePlayers, p)
		end
	end

	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		if enemy.burnStacks > 0 and now < enemy.burnUntil then
			enemy.hp = math.max(0, enemy.hp - enemy.burnStacks * CombatMath.BURN_DPS_PER_STACK * dt)
			if enemy.hp <= 0 then
				destroyEnemyAt(i)
				continue
			end
		elseif now >= enemy.burnUntil then
			enemy.burnStacks = 0
		end

		if enemy.trapShockDamage and enemy.rootUntil <= now then
			enemy.trapShockDamage = false
			local owner = enemy.trapStunnedBy
			enemy.hp = math.max(0, enemy.hp - CombatMath.TRAP_OVERCHARGE_DAMAGE)
			spawnBlastFx(enemy.primary.Position, 5, Color3.fromRGB(239, 222, 152))
			if enemy.hp <= 0 then
				destroyEnemyAt(i)
				if owner then
					local d = playerData[owner]
					local m = d and Classes.getMode(d.classId, d.ammoMode)
					if m then
						applyKillRewards(owner, m, now)
					end
				end
				continue
			end
		end

		updateHealthBar(enemy, now)

		if enemy.isDummy then
			-- Keep dummy swim pose locked across Body, Weakpoint, and Visual.
			local rooted = enemy.rootUntil > now
			local slowed = enemy.slowUntil > now
			enemy.swimPhase += dt * (if enemy.isRod then 4.2 else 2.6) * (if rooted
				then 2.8
				elseif slowed then 0.5
				else 1.0)
			local bobY, pitch, swayYaw, roll =
				CombatMath.sampleSwimPose(enemy.swimPhase, enemy.isRod, rooted)
			local poseCf = CFrame.new(enemy.basePos + Vector3.new(0, bobY, 0))
				* enemy.baseRot
				* CFrame.Angles(pitch, swayYaw, roll)
			enemy.primary.CFrame = poseCf
			enemy.weakpoint.CFrame = poseCf * CFrame.new(enemy.weakOffset)
			if enemy.visual and enemy.visual.Parent then
				enemy.visual:PivotTo(poseCf * VIS_FLIP)
			end
			continue
		end

		local ePos = enemy.basePos
		local targetKind, targetIdx =
			CombatMath.pickEnemyTarget(ePos.X, ePos.Z, aliveCoords, CombatMath.AGGRO_RANGE)
		local targetPos = world.organPart.Position
		local targetPlayer: Player? = nil
		if targetKind == "player" and targetIdx then
			targetPlayer = alivePlayers[targetIdx]
			local root = targetPlayer.Character
				and targetPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				targetPos = root.Position
			end
		end

		local rooted = enemy.rootUntil > now
		local slowed = enemy.slowUntil > now
		enemy.swimPhase += dt * (if enemy.isRod then 4.2 else 2.6) * (if rooted
			then 2.8
			elseif slowed then 0.5
			else 1.0)

		if not rooted then
			-- Subtle propulsion surge simulating fluid swimming bursts.
			local surge = 0.86 + 0.22 * math.sin(now * 3.8 + enemy.swimPhase)
			local speed = enemy.baseSpeed * surge
			if slowed then
				speed *= enemy.slowFactor
			else
				enemy.slowFactor = 1
			end
			for _, puddle in puddles do
				if (ePos - puddle.center).Magnitude <= puddle.radius then
					speed *= puddle.slowFactor
					break
				end
			end

			local horizDist = Vector2.new(targetPos.X - ePos.X, targetPos.Z - ePos.Z).Magnitude
			local cruiseAlt = if targetKind == "player"
				then targetPos.Y + 2.2
				else targetPos.Y + math.clamp(
					horizDist * 0.25,
					0,
					math.max(0, enemy.swimAltBias)
				)
			local dist3D = (targetPos - ePos).Magnitude
			local holdRange = if enemy.attackKind == "ranged" then enemy.rangedRange * 0.65 else 3.2
			local offset3D =
				Vector3.new(targetPos.X - ePos.X, cruiseAlt - ePos.Y, targetPos.Z - ePos.Z)

			if enemy.hookedUntil > now and enemy.hookTargetPos then
				local toHook = enemy.hookTargetPos - ePos
				if toHook.Magnitude > 1.2 then
					local yank = toHook.Unit
						* math.min(toHook.Magnitude, CombatMath.NKT_HOOK_PULL_SPEED * dt)
					enemy.basePos = ePos + yank
				else
					enemy.hookedUntil = 0
				end
			elseif dist3D > holdRange and offset3D.Magnitude > 3.2 then
				local sx, sy, sz, nextSign = CombatMath.steerAroundObstacles3D(
					ePos.X,
					ePos.Y,
					ePos.Z,
					offset3D.X,
					offset3D.Y,
					offset3D.Z,
					obsList,
					enemy.steerSign
				)
				enemy.steerSign = nextSign
				local moveDir = Vector3.new(sx, sy, sz)
				local nextPos = ePos + moveDir * speed * dt
				local minY = ArenaBuilder.getFloorY(state.stageId, nextPos.X, nextPos.Z)
					+ Flesh.floorOffset(state.stageId, nextPos.X, nextPos.Z, now)
					+ 3.6 * enemy.scale
				local maxY = world.wallHeight - 10
				nextPos = Vector3.new(nextPos.X, math.clamp(nextPos.Y, minY, maxY), nextPos.Z)

				-- Full 3D look rotation so pathogens visibly dive from ceiling or rise from floor burrows.
				local desiredCf = CFrame.lookAt(nextPos, nextPos + moveDir)
				enemy.baseRot = enemy.baseRot:Lerp(desiredCf.Rotation, math.min(1, dt * 6.5))
				enemy.basePos = nextPos

				-- Faster anti-stuck failsafe (1.1s check): flip & lift cleanly so waves never stall.
				if (now - enemy.lastProgressTime) >= 1.1 then
					local moved = (nextPos - enemy.lastCheckPos).Magnitude
					if moved < 2.2 then
						enemy.stuckCount += 1
						enemy.steerSign = -enemy.steerSign
						if enemy.stuckCount == 1 then
							enemy.basePos = nextPos + Vector3.new(0, 10, 0)
						elseif enemy.stuckCount == 2 then
							local toOrg = world.organPart.Position - nextPos
							if toOrg.Magnitude > 1 then
								local side = Vector3.new(-toOrg.Z, 0, toOrg.X).Unit
									* enemy.steerSign
								enemy.basePos = nextPos
									+ toOrg.Unit * 10
									+ side * 14
									+ Vector3.new(0, 16, 0)
							end
						elseif enemy.stuckCount >= 3 then
							enemy.basePos = ArenaBuilder.sampleSpawn(
								state.stageId,
								world.obstacles,
								6,
								world.spawnPoints
							)
							enemy.stuckCount = 0
						end
					else
						enemy.stuckCount = 0
					end
					enemy.lastCheckPos = enemy.basePos
					enemy.lastProgressTime = now
				end
			else
				-- Ranged enemies turn smoothly to face their target while hovering at firing range.
				local aimCf = CFrame.lookAt(ePos, targetPos)
				enemy.baseRot = enemy.baseRot:Lerp(aimCf.Rotation, math.min(1, dt * 8.0))
			end
		end

		-- Apply single canonical swim pose to Body, Weakpoint, TailHitbox, AND Visual (100% locked hitboxes).
		local bobY, pitch, swayYaw, roll =
			CombatMath.sampleSwimPose(enemy.swimPhase, enemy.isRod, rooted)
		local poseCf = CFrame.new(enemy.basePos + Vector3.new(0, bobY, 0))
			* enemy.baseRot
			* CFrame.Angles(pitch, swayYaw, roll)
		enemy.primary.CFrame = poseCf
		enemy.weakpoint.CFrame = poseCf * CFrame.new(enemy.weakOffset)
		local th = enemy.model:FindFirstChild("TailHitbox")
		if th and th:IsA("BasePart") then
			th.CFrame = poseCf * CFrame.new(0, 0, 3.6 * enemy.scale)
		end
		if enemy.visual and enemy.visual.Parent then
			enemy.visual:PivotTo(poseCf * VIS_FLIP)
		end

		-- Distinct ranged projectile spit vs close-quarters melee lunge + attack animation cue.
		local distToTarget = (enemy.basePos - targetPos).Magnitude
		if enemy.attackKind == "ranged" and distToTarget <= enemy.rangedRange then
			if (now - enemy.lastAttackTime) >= enemy.attackCooldown then
				enemy.lastAttackTime = now
				enemy.model:SetAttribute("AttackKind", "ranged")
				enemy.model:SetAttribute("AttackPulseAt", now)
				local boltOrigin = enemy.weakpoint.Position
				local boltDir = (targetPos - boltOrigin).Unit
				local bolt = Instance.new("Part")
				bolt.Name = "EnemyBioBolt"
				bolt.Shape = Enum.PartType.Ball
				bolt.Size = Vector3.new(1.8, 1.8, 1.8)
				bolt.Position = boltOrigin
				bolt.Anchored = true
				bolt.CanCollide = false
				bolt.CanQuery = false
				bolt.Material = Enum.Material.Neon
				bolt.Color = enemy.color
				bolt.Parent = getActiveFxFolder()
				table.insert(enemyProjectiles, {
					part = bolt,
					enemyId = enemy.enemyId,
					pos = boltOrigin,
					vel = boltDir * 52,
					damage = enemy.rangedDamage,
					organDamage = enemy.rangedOrganDamage,
					expiresAt = now + 2.2,
				})
			end
		elseif targetKind == "player" and targetPlayer and targetPlayer.Character then
			local root = targetPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
			if root and hum and (enemy.basePos - root.Position).Magnitude <= 9.5 then
				if (now - enemy.lastAttackTime) >= enemy.attackCooldown then
					enemy.lastAttackTime = now
					enemy.model:SetAttribute("AttackKind", "melee")
					enemy.model:SetAttribute("AttackPulseAt", now)
					local pd = playerData[targetPlayer]
					if pd then
						pd.lastDamagedAt = now
					end
					hum:TakeDamage(enemy.playerDamage)
				end
			end
		elseif (enemy.basePos - world.organPart.Position).Magnitude <= ORGAN_RADIUS then
			WaveState.damageOrgan(state, enemy.organDamage, enemy.enemyId)
			remotes.OrganHit:FireAllClients(state.stageId)
			destroyEnemyAt(i)
			syncAttributes()
		end
	end

	syncAttributes()
end)

syncAttributes()
