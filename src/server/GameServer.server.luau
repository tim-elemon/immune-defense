--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Boarding = require(Shared:WaitForChild("Boarding"))
local Classes = require(Shared:WaitForChild("Classes"))
local Comfort = require(Shared:WaitForChild("Comfort"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local Flesh = require(Shared:WaitForChild("Flesh"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Stages = require(Shared:WaitForChild("Stages"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Lobby = Tuning.Lobby
local WaveState = require(Shared:WaitForChild("WaveState"))

local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local Progress = require(script.Parent:WaitForChild("Progress"))
local Travel = require(script.Parent:WaitForChild("Travel"))
local Status = require(script.Parent:WaitForChild("Status"))
local Lab = require(script.Parent:WaitForChild("Lab"))
local ObjectiveRules = require(script.Parent:WaitForChild("ObjectiveRules"))

-- One behaviour file per class. A new class needs its entry in Classes and Progression and a file here.
local Kits: { [string]: any } = {}
for _, def in Classes.ROSTER do
	Kits[def.id] = require(script.Parent:WaitForChild(`{def.id}Kit`) :: any)
end

Players.CharacterAutoLoads = false

local remotes = Remotes.ensureAll()
local Assets = ReplicatedStorage:FindFirstChild("Assets")
local VIS_FLIP = CFrame.Angles(0, math.rad(180), 0)

type EnemyEntity = {
	no: number, -- tells the clients which numbers belong together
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
	burnBy: Player?, -- gets the kill if the burn finishes it
	crosslinkUntil: number,
	hookedAt: number?,
	hookedBy: Player?,
	hookHeld: boolean, -- on the rope, or stunned in front of the player who pulled it in
	hookArrived: boolean,
	hookFrom: Vector3,
	hookUntil: number,
	hookSide: number, -- places to the right
	hookRow: number?, -- Death Grip: which row up, and all of them further away
	trapStunnedBy: Player?,
	pinnedBy: Player?, -- Sticky Pseudopods
	pinnedAt: number,
	dragTo: Vector3?,
	isDummy: boolean,
	hpFill: Frame,
	steerSign: number,
	swimPhase: number,
	lastCheckPos: Vector3,
	lastProgressTime: number,
	stuckCount: number,
	def: WaveState.EnemyDef,
	burstAt: number?, -- Aspergillus goes off then
	chargeAt: number, -- Trypanosoma's last charge
	chargeDir: Vector3,
	worth: number, -- of a kill, for DNA and kill counts; 0 for reinforcements
	front: boolean, -- goes for the lymph node instead of the organ while there is one
	home: any, -- a tumor cell: where it sits (a Spot of ObjectiveRules), and when it divides
	divideAt: number,
}

type PuddleEntity = {
	part: BasePart,
	center: Vector3,
	radius: number,
	slowFactor: number,
	expiresAt: number,
}

type PickupEntity = {
	part: BasePart,
	owner: Player,
	expiresAt: number,
}

type ZoneEntity = {
	name: string,
	part: BasePart,
	owner: Player,
	pos: Vector3,
	radius: number,
	expiresAt: number,
}

type TrapEntity = {
	part: BasePart,
	owner: Player,
	pos: Vector3,
	radius: number,
	expiresAt: number,
	triggered: boolean,
	caught: { [Instance]: boolean },
	acid: boolean?, -- hit by the Acid Spray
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

type GlobEntity = {
	part: BasePart,
	owner: Player,
	pos: Vector3,
	vel: Vector3,
	gravity: number,
	size: number,
	expiresAt: number,
	burst: (Vector3, EnemyEntity?, boolean) -> (),
}

type TrapProjEntity = {
	part: BasePart,
	owner: Player,
	pos: Vector3,
	dir: Vector3,
	traveled: number,
	maxRange: number,
}

type PlayerData = {
	classId: string,
	ammoMode: string,
	magAmmo: { [string]: number },
	reloadingUntil: number,
	owned: { [string]: boolean },
	perks: { [string]: boolean },
	gun: string, -- the level 9 gun in use, "" for the usual one
	ultimate: string, -- "" below level 10
	ultReadyAt: number,
	ultUntil: number, -- while its effect lasts
	labPicks: { [string]: string }, -- "<class><level>" to perk, only in the lab
	kit: { [string]: any }, -- whatever the class's kit wants to remember
	aimSince: number?,
	hookAt: number, -- last time the hook did something
	lastFireTime: number,
	lastGolgiTime: number?,
	abilityReadyAt: number,
	lastTrapCastTime: number,
	reelAt: Vector3?, -- the wall the hook is flying the player to
	reelUntil: number,
	reelFar: boolean, -- far enough for the hooks at the end
	reelCut: { [Instance]: boolean }, -- enemies Razor Reel has cut on this flight
	movedAt: number, -- last slide, wall jump or hook, for Savage Momentum
	recallKills: number, -- weak point kills towards Memory Recall
	rallyUntil: number,
	shotCounter: number,
	killTimes: { number },
	bloodlustUntil: number,
	kills: number,
	lastDamagedAt: number,
	flashAt: { [string]: number }, -- when each card may flash again
	wpStreak: number,
	savageUntil: number,
	level: number, -- of the current class; 10 in the lab
	rerollsUsed: number,
	offered: { [string]: boolean },
	offeredList: { string },
	isDead: boolean,
	deathCount: number,
	respawnAt: number,
}

local playerData: { [Player]: PlayerData } = {}
local enemies: { EnemyEntity } = {}
local puddles: { PuddleEntity } = {}
local pickups: { PickupEntity } = {}
local zones: { ZoneEntity } = {} -- patches, beacons and spikes that belong to a perk
local traps: { TrapEntity } = {}
local trapProjectiles: { TrapProjEntity } = {}
local enemyProjectiles: { EnemyProjEntity } = {}
local globs: { GlobEntity } = {} -- mortar shots, thrown bodies and the like
local state = WaveState.new(1)
local spawnCooldown = 0
local betweenWaveTimer = 0
local organRegenAcc = 0
local BETWEEN_WAVE_DELAY = 2.2
local ORGAN_RADIUS = 11.5
local world: ArenaBuilder.BuiltWorld
local session: Travel.Session? = nil -- unknown until the first player arrives
local reportUntil = 0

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
	if enemy.model:GetAttribute("Hurt") ~= (ratio < 0.5) then
		enemy.model:SetAttribute("Hurt", ratio < 0.5)
	end
	if enemy.model:GetAttribute("Edible") ~= (ratio <= Tuning.Perks.EngulfBelow) then
		enemy.model:SetAttribute("Edible", ratio <= Tuning.Perks.EngulfBelow)
	end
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

-- The toolbox handed to the kits; filled once all its functions exist.
local G: any = {}

local function clearEntities()
	ObjectiveRules.clear(G)
	for _, e in enemies do
		e.model:Destroy()
	end
	table.clear(enemies)
	for _, p in puddles do
		p.part:Destroy()
	end
	table.clear(puddles)
	table.clear(zones)
	table.clear(globs)
	table.clear(pickups) -- their parts lie in the folder wiped below
	for _, t in traps do
		t.part:Destroy()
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
	local fxFolder = Workspace:FindFirstChild("ImmuneActiveFx")
	if fxFolder then
		fxFolder:ClearAllChildren()
	end
end

local function syncAttributes()
	local stage = Stages.getById(state.stageId)
	Workspace:SetAttribute("Phase", state.phase)
	Workspace:SetAttribute("StageId", state.stageId)
	Workspace:SetAttribute("Difficulty", state.level.label)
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
	local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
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
	player:SetAttribute("UltReadyAt", data.ultReadyAt)
	player:SetAttribute("UltUntil", data.ultUntil)
	player:SetAttribute("BCellKills", math.floor(data.kills))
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

local function poseFlesh()
	local now = Workspace:GetServerTimeNow()
	if now - fleshPosedAt > 0.03 then
		fleshPosedAt = now
		Flesh.pose(fleshCopy, fleshEntries, state.stageId, now)
	end
end

-- Workspace:Raycast, but against the arena as players see it. Pass the usual exclude list.
local function castWorld(origin: Vector3, ray: Vector3, exclude: { Instance }): RaycastResult?
	poseFlesh()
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
		for _, sub in { "SpawnTunnels", "ProceduralBioVfx" } do
			local obj = arenaFolder:FindFirstChild(sub)
			if obj then
				table.insert(ex, obj)
			end
		end
	end
	-- Start just above target height so the lobby and lab ceilings are never hit.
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

local function initMagazines(classId: string, gun: string): { [string]: number }
	local mags: { [string]: number } = {}
	local def = Classes.getClass(classId)
	if def then
		for id in def.modes do
			mags[id] = (Classes.getMode(classId, id, gun) :: Classes.AmmoMode).magSize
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

local function syncLevel(player: Player, data: PlayerData)
	data.level = if state.phase == "Testing"
		then Progression.MAX
		else Progression.levelOf(Progress.dna(player, data.classId))
	-- The perks that count right now. The lab starts from the player's own and lets them try the others.
	table.clear(data.perks)
	local gun, ultimate = "", ""
	local inLab = state.phase == "Testing"
	local list: { string }, shown: { string } = {}, {}
	for _, level in Progression.CHOICE_LEVELS do
		local id = inLab and data.labPicks[data.classId .. level]
			or Progress.pick(player, data.classId, level)
		if id and id ~= "" and level <= data.level and Progression.BUILT[level] then
			data.perks[id] = true
			gun = if level == 9 then id else gun
			ultimate = if level == 10 then id else ultimate
			table.insert(list, id)
			table.insert(shown, `{level}={id}`)
		end
	end
	player:SetAttribute("Perks", table.concat(list, ","))
	if gun ~= data.gun then
		data.gun = gun
		data.magAmmo = initMagazines(data.classId, gun)
		data.reloadingUntil = 0
	end
	player:SetAttribute("Gun", gun)
	if ultimate ~= data.ultimate then
		data.ultimate, data.ultReadyAt, data.ultUntil = ultimate, 0, 0
	end
	player:SetAttribute("Ultimate", ultimate)
	if inLab then
		player:SetAttribute(`Picks_{data.classId}`, table.concat(shown, ","))
	end
	player:SetAttribute("Level", data.level)
	player:SetAttribute("Rerolls", Progression.rerolls(data.level) - data.rerollsUsed)
end

-- Every kill feeds the class that made it, and a share feeds the classes of the rest of the squad.
local function grantDna(killer: Player, worth: number)
	if state.phase == "Testing" or worth == 0 then
		return
	end
	for player, data in playerData do
		if player.Parent == Players then
			local share = if player == killer then 1 else Progression.TEAM_SHARE
			Progress.add(player, data.classId, share * worth * state.level.dna)
			syncLevel(player, data)
		end
	end
end

-- `avoid` keeps the cards a player just turned down out of the new hand, as long as enough others are left.
local function offerAdaptations(player: Player, data: PlayerData, avoid: { [string]: boolean })
	local out = table.clone(data.owned)
	for id in avoid do
		out[id] = true
	end
	local solo, mutations = #getConnectedPlayers() == 1, data.level >= 7
	local picks = Adaptations.pickThree(out, nil, data.classId, solo, mutations)
	if #picks < 3 then
		picks = Adaptations.pickThree(data.owned, nil, data.classId, solo, mutations)
	end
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

local function offerAdaptationsToAll()
	for _, player in getConnectedPlayers() do
		offerAdaptations(player, playerData[player], {})
	end
end

local function applyArenaVariation(waveIndex: number)
	if Workspace:GetAttribute("ArenaStill") then
		return
	end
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
	WaveState.startNextWave(state, #squad)
	betweenWaveTimer = 0
	applyArenaVariation(state.waveIndex)
	spawnCooldown = 0.5
	if state.objective == "active" then
		ObjectiveRules.start(G, Workspace:GetServerTimeNow())
	end
	syncAttributes()
end

-- Before a wave with an objective there is time to read what it will be.
local function warnOfObjective()
	if WaveState.hasObjective(state.waveIndex + 1, state.totalWaves) then
		ObjectiveRules.announce()
		betweenWaveTimer = math.max(betweenWaveTimer, Tuning.Objectives.Warn)
	end
end

-- What follows a wave that is over.
local function afterWave()
	if state.phase == "Adaptation" then
		offerAdaptationsToAll()
	elseif state.phase == "Waiting" then
		betweenWaveTimer = BETWEEN_WAVE_DELAY
		warnOfObjective()
	end
end

local function beginShiftWait()
	state.phase = "Waiting"
	betweenWaveTimer = WaveState.SHIFT_WAIT_DURATION
	warnOfObjective()
	applyArenaVariation(state.waveIndex + 1)
	syncAttributes()
end

-- Calls a function of the player's kit, if it has that one.
local function call(player: Player, data: PlayerData, name: string, ...: any): ...any
	local fn = Kits[data.classId][name]
	if fn then
		return fn(G, player, data, ...)
	end
	return nil
end

local function setPlayerClass(player: Player, classId: string)
	local data = playerData[player]
	if not data or not Classes.isUnlocked(classId) then
		return
	end
	call(player, data, "reset")
	data.classId = classId
	local def = Classes.getClass(classId) :: Classes.ClassDef
	data.ammoMode = def.modeOrder[1]
	data.gun = ""
	data.magAmmo = initMagazines(classId, "")
	data.reloadingUntil = 0
	data.abilityReadyAt = 0
	data.rallyUntil = 0
	data.recallKills = 0
	data.kit = {}
	player:SetAttribute("Boost", 1)
	player:SetAttribute("Chips", "")
	player:SetAttribute("Marks", "")
	player:SetAttribute("ClassId", classId)
	syncLevel(player, data)
	syncPlayerAmmo(player, data)
end

-- The server sees a fast player's head a little late, so a shot may start this far from it.
local MAX_SHOT_OFFSET = 28
local LOB_FALL = 70 -- gravity on a mortar glob

-- What shots and the hook fly through.
local function aimIgnores(char: Model?): { Instance }
	local exclude: { Instance } = { char :: any }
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
	return exclude
end

-- Every client draws these for itself: see src/client/Effects.client.luau.
local function fx(kind: string, ...: any)
	remotes.Fx:FireAllClients(kind, ...)
end

local FxProps = Assets and Assets:FindFirstChild("FxProps")

-- A lump of flesh for things that fly. Falls back to a ball when the model is missing.
local function makeGlob(name: string, size: number, color: Color3): BasePart
	local template = FxProps and FxProps:FindFirstChild("chunk")
	local glob = (if template then template:Clone() else Instance.new("Part")) :: BasePart
	local skin = glob:FindFirstChildOfClass("SurfaceAppearance")
	if skin then
		skin.Color = color
	end
	glob.Name = name
	glob.Size = Vector3.one * size
	glob.Color = color
	glob.Anchored = true
	glob.CanCollide = false
	glob.CanQuery = false
	return glob
end

-- An invisible ball that tells the clients where to weave a net or a mucus cloud.
local function makeZone(name: string, center: Vector3, radius: number, expiresAt: number): Part
	local zone = Instance.new("Part")
	zone.Name = name
	zone.Shape = Enum.PartType.Ball
	zone.Size = Vector3.one * radius * 2
	zone.Position = center
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.Transparency = 1
	zone:SetAttribute("ExpiresAt", expiresAt)
	zone.Parent = getActiveFxFolder()
	return zone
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

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- A place that belongs to a perk. Beyond `most` the player's oldest one goes.
local function addZone(
	name: string,
	owner: Player,
	pos: Vector3,
	radius: number,
	seconds: number,
	most: number
): ZoneEntity
	local expiresAt = Workspace:GetServerTimeNow() + seconds
	local mine: { ZoneEntity } = {}
	for _, zone in zones do
		if zone.owner == owner and zone.name == name then
			table.insert(mine, zone)
		end
	end
	if #mine >= most then
		mine[1].part:Destroy()
		table.remove(zones, table.find(zones, mine[1]))
	end
	local zone = {
		name = name,
		part = makeZone(name, pos, radius, expiresAt),
		owner = owner,
		pos = pos,
		radius = radius,
		expiresAt = expiresAt,
	}
	table.insert(zones, zone)
	return zone
end

-- Something heavy that flies until it meets flesh or an enemy. `burst` gets the place, the enemy and whether its weak
-- point was hit.
local function throwGlob(
	owner: Player,
	name: string,
	color: Color3,
	size: number,
	pos: Vector3,
	vel: Vector3,
	gravity: number,
	seconds: number,
	burst: (Vector3, EnemyEntity?, boolean) -> ()
)
	local part = makeGlob(name, size, color)
	part.Position = pos
	part.Parent = getActiveFxFolder()
	table.insert(globs, {
		part = part,
		owner = owner,
		pos = pos,
		vel = vel,
		gravity = gravity,
		size = size,
		expiresAt = Workspace:GetServerTimeNow() + seconds,
		burst = burst,
	})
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
		rm.part:Destroy()
		table.remove(traps, ownedTraps[1])
	end

	local expiresAt = now + CombatMath.TRAP_LIFETIME
	local radius = CombatMath.TRAP_RADIUS
		* (if data.owned.netosis_anchor then CombatMath.TRAP_ANCHOR_SIZE else 1)
	fx("blast", dropPos, radius * 0.55, Color3.fromRGB(246, 232, 168))

	local part = makeZone("NETosisTrap", dropPos, radius, expiresAt)
	part:SetAttribute("Owner", owner.UserId)
	table.insert(traps, {
		part = part,
		owner = owner,
		pos = dropPos,
		radius = radius,
		expiresAt = expiresAt,
		triggered = false,
		caught = {},
	})
end

local function playerSpots(): { Vector3 }
	local spots = {}
	for _, player in getConnectedPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			table.insert(spots, (root :: BasePart).Position)
		end
	end
	return spots
end

-- `isDummy`: it lives in the lab and counts for nothing. `real`: with the health it has in a match.
local enemyCount = 0
local function spawnEnemy(
	enemyId: string,
	customPos: Vector3?,
	isDummy: boolean?,
	real: boolean?
): EnemyEntity?
	local def = WaveState.ENEMIES[enemyId]
	if not def then
		return nil
	end
	local level = state.level
	local hp = if isDummy and not real
		then def.hp * Tuning.Lab.Health
		else math.round(def.hp * level.health)
	local scale = def.sizeScale or 2.2
	local spawnPos = customPos
	if not spawnPos then
		spawnPos = ArenaBuilder.sampleSpawn(world.spawnPoints, playerSpots())
	end

	local model = Instance.new("Model")
	model.Name = def.id
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color3FromRgb(def.color)

	local size = def.body
	if #size == 1 then
		body.Shape = Enum.PartType.Ball
	end
	body.Size = Vector3.new(size[1], size[2] or size[1], size[3] or size[1]) * scale

	-- Exposed front-facing weakpoints (-Z forward) so aiming at an approaching enemy always has a clean shot.
	local weakOffset = Vector3.new(0, def.weak[1], -def.weak[2]) * scale
	local weakSize = Vector3.one * def.weak[3] * scale

	local lookTarget = if isDummy
		then playerSpots()[1] or world.spawnPos
		else world.organPart.Position
	local baseCf = CFrame.lookAt(spawnPos, lookTarget)
	body.CFrame = baseCf
	body.Parent = model

	local visualClone: Model? = nil
	local tpl = Assets and Assets:FindFirstChild(def.asset)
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
		if def.tail then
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
	local core = FxProps and FxProps:FindFirstChild("nucleoid")
	if core and visualClone then
		-- The glowing DNA knot shows where to aim; the ball around it is its membrane and the hitbox.
		weakpoint.Material = Enum.Material.ForceField
		weakpoint.Transparency = 0
		local knot = core:Clone() :: BasePart
		knot.Size = knot.Size / math.max(knot.Size.X, knot.Size.Y) * weakSize.X * 0.92
		knot.CFrame = baseCf * CFrame.new(weakOffset - Vector3.zAxis * weakSize.X * 0.3)
		knot.Anchored = true
		knot.CanCollide = false
		knot.CanQuery = false
		knot.Parent = visualClone
	end
	weakpoint.CFrame = baseCf * CFrame.new(weakOffset)
	weakpoint.Parent = model
	weakpoint:SetAttribute("OffsetX", weakOffset.X)
	weakpoint:SetAttribute("OffsetY", weakOffset.Y)
	weakpoint:SetAttribute("OffsetZ", weakOffset.Z)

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
	enemyCount += 1
	local enemy: EnemyEntity = {
		no = enemyCount,
		model = model,
		primary = body,
		visual = visualClone,
		weakpoint = weakpoint,
		weakOffset = weakOffset,
		enemyId = def.id,
		isRod = def.rod == true,
		scale = scale,
		color = color3FromRgb(def.color),
		attackKind = def.attackKind,
		rangedRange = def.rangedRange,
		rangedDamage = def.rangedDamage * level.harm,
		rangedOrganDamage = def.rangedOrganDamage * level.harm,
		basePos = spawnPos,
		baseRot = baseCf.Rotation,
		swimAltBias = if isDummy then 0 else math.random(0, 18),
		hp = hp,
		maxHp = hp,
		baseSpeed = def.speed * level.speed,
		organDamage = def.organDamage * level.harm,
		playerDamage = def.playerDamage * level.harm,
		attackCooldown = def.attackCooldown,
		lastAttackTime = 0,
		slowUntil = 0,
		slowFactor = 1,
		rootUntil = 0,
		taggedUntil = 0,
		burnStacks = 0,
		burnUntil = 0,
		burnBy = nil,
		crosslinkUntil = 0,
		hookedAt = nil,
		hookedBy = nil,
		hookHeld = false,
		hookArrived = false,
		hookFrom = spawnPos,
		hookUntil = 0,
		hookSide = 0,
		hookRow = nil,
		trapStunnedBy = nil,
		pinnedBy = nil,
		pinnedAt = 0,
		dragTo = nil,
		isDummy = isDummy == true,
		hpFill = hpFill,
		steerSign = if math.random() < 0.5 then -1 else 1,
		swimPhase = swimPhase,
		lastCheckPos = spawnPos,
		lastProgressTime = now,
		stuckCount = 0,
		def = def,
		burstAt = nil,
		chargeAt = 0,
		chargeDir = Vector3.zero,
		worth = def.worth or 1,
		front = enemyCount * Tuning.Objectives.FrontShare % 1 < Tuning.Objectives.FrontShare,
		home = nil,
		divideAt = math.huge,
	}
	table.insert(enemies, enemy)
	return enemy
end

-- `spent`: it did what it came for, so nothing is left of it to split.
local function destroyEnemyAt(index: number, spent: boolean?)
	local enemy = enemies[index]
	table.remove(enemies, index)
	local wasDummy = enemy.isDummy
	fx("death", enemy.primary.Position, enemy.color, enemy.scale)
	enemy.model:Destroy()
	if enemy.def.trait == "split" and not spent then
		local side = enemy.baseRot.RightVector * 4
		WaveState.onEnemySplit(state, Tuning.Enemies.Buds)
		for i = 1, Tuning.Enemies.Buds do
			local bud = spawnEnemy(
				"CandidaBud",
				enemy.basePos + side * (i % 2 * 2 - 1) * math.ceil(i / 2),
				wasDummy
			) :: EnemyEntity
			bud.worth = math.min(bud.worth, enemy.worth)
		end
	end
	if not wasDummy then
		WaveState.onEnemyRemoved(state, getConnectedIds())
		afterWave()
	end
	syncAttributes()
end

-- 3D lingering circular slow net for Macrophage Mucus Trap (works mid-air & on terrain!).
local function spawnPuddle(center: Vector3, radius: number, slowFactor: number, duration: number)
	local netR = math.max(radius, CombatMath.MUCUS_NET_RADIUS)
	local expiresAt = Workspace:GetServerTimeNow() + duration
	table.insert(puddles, {
		part = makeZone("MucusTrap", center, netR, expiresAt),
		center = center,
		radius = netR,
		slowFactor = slowFactor,
		expiresAt = expiresAt,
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

local function hookEnemy(enemy: EnemyEntity, by: Player, side: number, now: number, row: number?)
	enemy.hookHeld = true
	enemy.hookArrived = false
	enemy.hookFrom = enemy.basePos
	local hooker = playerData[by]
	if hooker then
		hooker.hookAt = now
		by:SetAttribute("ChokeUntil", now + Tuning.Perks.ChokeTime)
	end
	enemy.hookedBy = by
	enemy.hookedAt = now
	enemy.hookUntil = now + 5 -- gives up if it cannot catch the player
	enemy.hookSide = side
	enemy.hookRow = row
	enemy.model:SetAttribute("HookedBy", by.UserId)
	fx("hook", by, enemy.primary.Position, enemy.model, true)
end

local function poseEnemy(enemy: EnemyEntity, rooted: boolean)
	-- One swim pose for Body, Weakpoint, TailHitbox and Visual, so hitboxes never drift off the model.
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
end

-- Heals a player, or takes health as a price: a price never kills.
local function heal(player: Player, amount: number)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		local least = math.min(1, hum.Health)
		hum.Health = math.clamp(hum.Health + amount, least, hum.MaxHealth)
	end
end

-- Puts rounds back into the magazine. That also calls off a reload the last shot has just started.
local function putBack(player: Player, data: PlayerData, rounds: number)
	local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
	if mode then
		data.magAmmo[data.ammoMode] =
			math.min(mode.magSize, (data.magAmmo[data.ammoMode] or 0) + rounds)
		data.reloadingUntil = 0
		syncPlayerAmmo(player, data)
	end
end

-- Returns the first enemy it killed.
local applyAreaBlast: (Vector3, number, number, Color3, Player, number?) -> EnemyEntity?

local function applyKillRewards(owner: Player, enemy: EnemyEntity, now: number, weak: boolean?)
	local data = playerData[owner]
	if not data then
		return
	end
	if state.phase ~= "Testing" then
		data.kills += enemy.worth
	end
	grantDna(owner, enemy.worth)
	local cDef = Classes.getClass(data.classId)
	if cDef and cDef.killHeal > 0 then
		heal(owner, cDef.killHeal)
	end
	if data.owned.engulfment_dash and now < data.rallyUntil then
		data.rallyUntil += CombatMath.RALLY_KILL_EXTEND
		G.flash(owner, "engulfment_dash")
	end
	-- A quick kill on the hook gives the hook back.
	if enemy.hookedBy == owner and CombatMath.shouldRefundHook(enemy.hookedAt, now) then
		data.abilityReadyAt = now
		if data.owned.hook_reload then
			putBack(owner, data, CombatMath.NKT_HOOK_RELOAD_SHELLS)
			G.flash(owner, "hook_reload")
		end
		if data.owned.blood_tether then
			-- 1 while it is still on its way or just here, 0 when the refund window closes.
			local window = CombatMath.NKT_HOOK_REFUND_WINDOW
			local left = (enemy.hookUntil + window - now) / (CombatMath.NKT_HOOK_HOLD + window)
			heal(owner, CombatMath.NKT_TETHER_HEAL * math.clamp(left, 0, 1))
			G.flash(owner, "blood_tether")
		end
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
			G.flash(owner, "bloodlust_momentum")
		end
	end
	-- Tissue Graft: whatever dies in it feeds it.
	for _, zone in zones do
		if
			zone.name == "TissueGraft"
			and (enemy.basePos - zone.pos).Magnitude <= zone.radius + enemy.scale
		then
			zone.radius = math.min(Tuning.Perks.GraftMost, zone.radius + Tuning.Perks.GraftGrow)
			zone.part.Size = Vector3.one * zone.radius * 2
			G.flash(zone.owner, "tissue_graft")
		end
	end
	call(owner, data, "kill", enemy, now, weak)
	if enemy.def.trait == "burst" then
		local E = Tuning.Enemies
		applyAreaBlast(enemy.basePos, E.BurstRadius, E.BurstHarm, enemy.color, owner)
	end
end

-- What each player's hits did, for the numbers that pop out of the enemies. It goes out after the step with a direct
-- hit, and otherwise ten times a second, so that burns and traps do not send something every frame.
local tallies: { [Player]: { [number]: { any } } } = {}
local tallyDue, tallySentAt = false, 0
local function tally(
	player: Player,
	enemy: EnemyEntity,
	amount: number,
	weak: boolean,
	direct: boolean
)
	if player:GetAttribute("ComfortNumbers") == "off" then
		return
	end
	local mine = tallies[player] or {}
	tallies[player] = mine
	local at = enemy.primary.Position
	local entry = mine[enemy.no] or { enemy.no, at, 0, false }
	mine[enemy.no] = entry
	entry[2], entry[3], entry[4] = at, entry[3] + amount, entry[4] or weak
	tallyDue = tallyDue or direct
end
local function sendTallies(now: number)
	if not tallyDue and now - tallySentAt < 0.1 then
		return
	end
	tallyDue, tallySentAt = false, now
	for player, mine in tallies do
		local list = {}
		for _, entry in mine do
			table.insert(list, entry)
		end
		if player.Parent then
			remotes.Damage:FireClient(player, list)
		end
	end
	table.clear(tallies)
end

-- Damage from anything but a shot. True if it killed: the enemy is then gone from the list.
local function hurtEnemy(enemy: EnemyEntity, damage: number, by: Player?, now: number): boolean
	local index = table.find(enemies, enemy)
	if not index then
		return false
	end
	enemy.hp = math.max(0, enemy.hp - damage)
	if by then
		tally(by, enemy, damage, false, damage >= 3)
	end
	updateHealthBar(enemy, now)
	if Lab.spares(enemy) or enemy.hp > 0 then
		return false
	end
	destroyEnemyAt(index)
	if by then
		applyKillRewards(by, enemy, now)
	end
	return true
end

function applyAreaBlast(
	center: Vector3,
	radius: number,
	damage: number,
	color: Color3,
	owner: Player,
	chainDepth: number?
): EnemyEntity?
	local now = Workspace:GetServerTimeNow()
	local depth = chainDepth or 0
	fx("blast", center, radius, color)
	local data = playerData[owner]
	local cascades = data and data.owned.complement_cascade and depth < CombatMath.CASCADE_MAX_DEPTH
	local chainPositions: { Vector3 } = {}
	local dead: EnemyEntity? = nil
	for _, enemy in table.clone(enemies) do
		local ePos = enemy.primary.Position
		if (ePos - center).Magnitude <= radius then
			local wasSlowed = enemy.slowUntil > now
			if hurtEnemy(enemy, damage, owner, now) then
				dead = dead or enemy
				if wasSlowed and cascades then
					table.insert(chainPositions, ePos)
				end
			end
		end
	end
	if #chainPositions > 0 then
		G.flash(owner, "complement_cascade")
	end
	for _, cp in chainPositions do
		applyAreaBlast(
			cp,
			CombatMath.CASCADE_RADIUS,
			CombatMath.CASCADE_DAMAGE,
			Color3.fromRGB(92, 212, 232),
			owner,
			depth + 1
		)
	end
	return dead
end

-- Antigen Reclaim: the drop sinks to the ground below, so a kill near the ceiling is still worth picking up.
local function dropAntigen(owner: Player, pos: Vector3, now: number)
	local ignore = aimIgnores(owner.Character :: Model)
	for _, enemy in enemies do
		table.insert(ignore, enemy.model)
	end
	local ground = castWorld(pos, Vector3.new(0, -200, 0), ignore)
	local part = makeGlob("Antigen", 2.4, Color3.fromRGB(150, 236, 120))
	part.Position = if ground then ground.Position + Vector3.new(0, 3, 0) else pos
	part.Parent = getActiveFxFolder()
	table.insert(pickups, {
		part = part,
		owner = owner,
		expiresAt = now + CombatMath.ANTIGEN_LIFETIME,
	})
end

-- Pulls a hooked enemy all the way to its hooker's face and holds it there. False once it is free again.
local function reelEnemy(enemy: EnemyEntity, dt: number, now: number): boolean
	local by = enemy.hookedBy
	local data = by and playerData[by]
	local character = by and by.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not data or data.isDead or not root or now > enemy.hookUntil then
		enemy.hookHeld = false
		enemy.lastCheckPos = enemy.basePos
		enemy.lastProgressTime = now
		enemy.model:SetAttribute("HookedBy", nil)
		return false
	end
	local face = root.Position + Vector3.new(0, 1.5, 0)
	local length = enemy.primary.Size.Z / 2
	local goal = face
		+ root.CFrame.LookVector * (length + CombatMath.NKT_HOOK_FACE_GAP + (if enemy.hookRow
			then Tuning.Perks.GripGap
			else 0))
		+ root.CFrame.RightVector * enemy.hookSide * enemy.primary.Size.X * 1.2
		+ Vector3.yAxis * (enemy.hookRow or 0) * enemy.primary.Size.Y * 1.2
	local speed = CombatMath.NKT_HOOK_PULL_SPEED
	local to = goal - enemy.basePos
	enemy.basePos += to * math.min(1, speed * dt / math.max(to.Magnitude, 0.01)) -- never divides by zero
	local look = face - enemy.basePos
	if look.Magnitude > 0.5 then
		enemy.baseRot = CFrame.lookAt(Vector3.zero, look).Rotation
	end
	enemy.hookedAt = now -- the refund window starts when it is let go
	if not enemy.hookArrived and to.Magnitude <= speed * dt + 1 then
		enemy.hookArrived = true
		enemy.hookUntil = now + CombatMath.NKT_HOOK_HOLD
		enemy.rootUntil = math.max(enemy.rootUntil, enemy.hookUntil)
		data.movedAt, data.hookAt = now, now;
		(by :: Player):SetAttribute("ChokeUntil", now + Tuning.Perks.ChokeTime)
		if data.owned.serrated_barb then
			local pulled = (enemy.basePos - enemy.hookFrom).Magnitude
			G.flash(by :: Player, "serrated_barb")
			fx("impact", enemy.basePos, Color3.fromRGB(255, 72, 96), true)
			hurtEnemy(
				enemy,
				math.min(CombatMath.NKT_BARB_MAX, pulled * CombatMath.NKT_BARB_PER_STUD),
				by,
				now
			)
		end
	end
	return true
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
	local ownerData = playerData[owner]
	local owned: { [string]: boolean } = if ownerData then ownerData.owned else {}
	if ownerData and not isChain then
		call(owner, ownerData, "hit", mode, hit, enemy, now)
	end
	if hit.slowDuration > 0 then
		enemy.slowUntil = math.max(enemy.slowUntil, now + hit.slowDuration)
		enemy.slowFactor = math.min(enemy.slowFactor, hit.slowFactor)
	end
	if hit.rootDuration > 0 then
		enemy.rootUntil = math.max(enemy.rootUntil, now + hit.rootDuration)
		for _, other in enemies do
			local apart = other.basePos - enemy.basePos
			if
				other ~= enemy
				and other.pinnedBy == owner
				and now - other.pinnedAt < CombatMath.PIN_TIME
				and apart.Magnitude < CombatMath.PIN_REACH
			then
				-- Meet in the middle, a body's width apart.
				local middle = enemy.basePos + apart / 2
				local gap = if apart.Magnitude > 6 then apart.Unit * 3 else apart / 2
				enemy.dragTo, other.dragTo = middle - gap, middle + gap
				other.rootUntil = math.max(other.rootUntil, enemy.rootUntil)
				G.flash(owner, "sticky_pseudopods")
				fx("chain", enemy.basePos, other.basePos, Color3.fromRGB(92, 212, 232))
				break
			end
		end
		enemy.pinnedBy, enemy.pinnedAt = owner, now
	end
	if hit.appliedTag then
		enemy.taggedUntil = now + 6.0
	elseif hit.detonatedMark then
		enemy.taggedUntil = 0
		G.flash(owner, "cross_presentation")
	end
	local bursts = owned.myeloperoxidase
		and hit.weakpoint
		and enemy.burnStacks >= CombatMath.BURN_MAX
	if bursts then
		enemy.burnStacks = 0
	elseif hit.burnStacks > 0 then
		enemy.burnStacks = math.min(CombatMath.BURN_MAX, enemy.burnStacks + hit.burnStacks)
		enemy.burnUntil = now + CombatMath.BURN_DURATION
		enemy.burnBy = owner
	end
	if hit.selfHealSip > 0 then
		heal(owner, hit.selfHealSip)
		G.flash(owner, "adrenal_siphon")
	end

	local wasSlowOrTagged = (enemy.slowUntil > now) or (enemy.taggedUntil > now)
	local wasWebbed = enemy.trapStunnedBy ~= nil and enemy.rootUntil > now
	local pos = enemy.primary.Position
	enemy.hp = math.max(0, enemy.hp - hit.damage)
	if hit.damage > 0 then
		tally(owner, enemy, hit.damage, hit.weakpoint, true)
	end
	updateHealthBar(enemy, now)

	if not Lab.spares(enemy) and enemy.hp <= 0 then
		destroyEnemyAt(index)
		applyKillRewards(owner, enemy, now, hit.weakpoint)
		local data = ownerData
		if data then
			if
				data.owned.rapid_phagocytosis
				and (data.magAmmo[data.ammoMode] or 0) < CombatMath.LAST_ROUNDS
			then
				putBack(owner, data, CombatMath.LAST_ROUNDS_REFUND)
				G.flash(owner, "rapid_phagocytosis")
			end
			if
				data.owned.savage_momentum
				and now - data.movedAt <= CombatMath.NKT_SAVAGE_WINDOW
			then
				heal(owner, CombatMath.NKT_SAVAGE_HEAL)
				data.savageUntil = now + CombatMath.NKT_SAVAGE_DURATION
				G.flash(owner, "savage_momentum")
				syncPlayerAmmo(owner, data)
			end
			if wasWebbed and data.owned.sticky_webbing then
				local webbed: { Model } = {}
				G.flash(owner, "sticky_webbing")
				for _, other in enemies do
					if (other.basePos - pos).Magnitude <= CombatMath.WEB_SPREAD_RADIUS then
						table.insert(webbed, other.model)
						other.rootUntil =
							math.max(other.rootUntil, now + CombatMath.WEB_SPREAD_STUN)
						other.slowUntil = math.max(
							other.slowUntil,
							now + CombatMath.WEB_SPREAD_STUN + CombatMath.TRAP_SLOW_DURATION
						)
						other.slowFactor = math.min(other.slowFactor, 0.35)
						other.trapStunnedBy = owner
					end
				end
				fx("web", pos, webbed, CombatMath.WEB_SPREAD_STUN)
			end
			-- NKT close-range aggression kills.
			local ownerRoot = owner.Character
				and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				ownerRoot
				and (pos - ownerRoot.Position).Magnitude <= CombatMath.NKT_POINT_BLANK_DIST
			then
				if data.owned.perforin_shrapnel then
					G.flash(owner, "perforin_shrapnel")
					heal(owner, -CombatMath.NKT_SHRAPNEL_COST)
					applyAreaBlast(
						pos,
						CombatMath.NKT_SHRAPNEL_RADIUS,
						CombatMath.NKT_SHRAPNEL_DAMAGE,
						Color3.fromRGB(255, 72, 96),
						owner
					)
				end
			end
			if hit.weakpoint and data.owned.antigen_tag and owner.Character then
				dropAntigen(owner, pos, now)
			end
			if hit.weakpoint and data.owned.memory_recall then
				data.recallKills += 1
				if data.recallKills >= CombatMath.BCELL_RECALL_KILLS then
					data.recallKills = 0
					putBack(owner, data, mode.magSize)
					G.flash(owner, "memory_recall")
				end
			end
			-- B-Cell Germinal Poise: while at full HP, weakpoint kills trim Clonal Strike cooldown.
			if hit.weakpoint and data.owned.germinal_poise and owner.Character then
				local hum = owner.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health >= hum.MaxHealth - 0.5 then
					data.abilityReadyAt =
						math.max(now, data.abilityReadyAt - CombatMath.BCELL_GERMINAL_CD_TRIM)
					G.flash(owner, "germinal_poise")
					syncPlayerAmmo(owner, data)
				end
			end
			-- The B-Cell's chain bullet. With Endless Chain a bolt that kills jumps on.
			if data.classId == "BCell" and (not isChain or data.owned.endless_chain) then
				local away = if ownerRoot then (pos - ownerRoot.Position).Magnitude else 0
				local left, cRadius, dmgFrac = CombatMath.getBCellChainParams(data.owned, away)
				local blue = Color3.fromRGB(92, 184, 255)
				for _, other in table.clone(enemies) do
					local ci = left > 0 and table.find(enemies, other)
					if ci and (other.primary.Position - pos).Magnitude <= cRadius then
						left -= 1
						G.flash(owner, "chain_resonance")
						if isChain then
							G.flash(owner, "endless_chain")
						elseif cRadius > CombatMath.BCELL_CHAIN_RADIUS then
							G.flash(owner, "pure_line")
						end
						local seeks = data.owned.endless_chain == true
						local goal = if seeks
							then other.weakpoint.Position
							else other.primary.Position
						fx("chain", pos, goal, blue)
						fx("blast", goal, 3.2, blue)
						local cHit = CombatMath.resolveHit(mode, data.owned, {
							kind = "enemy",
							slowed = other.slowUntil > now,
							weakpoint = seeks or data.owned.chain_resonance and hit.weakpoint,
						})
						cHit.damage = math.floor(cHit.damage * dmgFrac)
						applyEnemyDamage(ci, cHit, owner, mode, true, now)
					end
				end
			end
			if not isChain then
				if hit.weakpoint and data.owned.oxidative_burst then
					G.flash(owner, "oxidative_burst")
					applyAreaBlast(
						pos,
						CombatMath.OXIDATIVE_RADIUS,
						CombatMath.OXIDATIVE_DAMAGE,
						Color3.fromRGB(255, 190, 64),
						owner
					)
				end
				if wasSlowOrTagged and data.owned.complement_cascade then
					G.flash(owner, "complement_cascade")
					applyAreaBlast(
						pos,
						CombatMath.CASCADE_RADIUS,
						CombatMath.CASCADE_DAMAGE,
						Color3.fromRGB(92, 212, 232),
						owner,
						1
					)
				end
				if mode.id == "Phagocyte" and data.owned.phagocytic_chain then
					local spawned = 0
					for ci = #enemies, 1, -1 do
						local other = enemies[ci]
						if (other.primary.Position - pos).Magnitude <= 30 then
							-- High-clarity glowing split beam + impact pop + slow effect.
							fx("chain", pos, other.primary.Position, Color3.fromRGB(92, 238, 255))
							fx("blast", other.primary.Position, 3.8, Color3.fromRGB(92, 238, 255))
							local cHit = CombatMath.resolveHit(mode, data.owned, {
								kind = "enemy",
								slowed = other.slowUntil > now,
							})
							cHit.damage = math.floor(cHit.damage * 0.65)
							cHit.slowDuration = CombatMath.CHAIN_SLOW_DURATION
							cHit.slowFactor = CombatMath.CHAIN_SLOW_FACTOR
							applyEnemyDamage(ci, cHit, owner, mode, true, now)
							spawned += 1
							G.flash(owner, "phagocytic_chain")
							if spawned >= CombatMath.CHAIN_COUNT then
								break
							end
						end
					end
				end
			end
		end
	end
	if bursts then
		G.flash(owner, "myeloperoxidase")
		applyAreaBlast(
			pos,
			CombatMath.BURN_BLAST_RADIUS,
			CombatMath.BURN_BLAST_DAMAGE,
			Color3.fromRGB(255, 138, 42),
			owner
		)
	end
	return enemy.hp <= 0
end

-- Trap Jump and Second Wind.
local function boostOf(player: Player): number
	return (player:GetAttribute("Boost") or 1) :: number
end

local function beginReload(player: Player, data: PlayerData)
	local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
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
		mode.reloadTime / Progression.bonus(data.classId, data.level).reload,
		data.owned,
		hpRatio,
		now < data.rallyUntil
	) / boostOf(player)
	data.reloadingUntil = now + dur
	player:SetAttribute("ReloadDuration", dur)
	syncPlayerAmmo(player, data)
end

-- `from` is where the hit came from.
local function hurtPlayer(player: Player, hum: Humanoid, amount: number, now: number, from: Vector3)
	local data = playerData[player]
	if data then
		if call(player, data, "guard", amount, now) then
			return
		end
		data.lastDamagedAt = now
	end
	hum:TakeDamage(amount)
	ObjectiveRules.hurt(G, player, amount)
	remotes.Fx:FireClient(player, "hurt", amount, from)
end

-- Aspergillus goes off next to a player. Nobody gets the kill.
local function burst(index: number, now: number)
	local enemy = enemies[index]
	local at = enemy.basePos
	destroyEnemyAt(index, true)
	fx("blast", at, Tuning.Enemies.BurstRadius, enemy.color)
	for _, player in getConnectedPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			if (root.Position - at).Magnitude <= Tuning.Enemies.BurstRadius then
				hurtPlayer(player, hum, enemy.playerDamage, now, at)
			end
		end
	end
end

-- One direct hit on an enemy. Returns the word the shooter's hit marker needs.
local function landHit(
	enemy: EnemyEntity,
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	weak: boolean,
	now: number
): string
	local index = table.find(enemies, enemy)
	local hit = CombatMath.resolveHit(mode, data.owned, {
		kind = "enemy",
		slowed = enemy.slowUntil > now,
		tagged = enemy.taggedUntil > now,
		weakpoint = weak,
	})
	if index and applyEnemyDamage(index, hit, player, mode, false, now) then
		return if weak then "weakpoint_kill" else "kill"
	end
	return if weak then "weakpoint" else "hit"
end

G.enemies, G.playerData, G.traps, G.zones = enemies, playerData, traps, zones
G.fx, G.rootOf, G.glob, G.folder, G.zone = fx, rootOf, makeGlob, getActiveFxFolder, addZone
G.heal, G.hurt, G.blast, G.putBack, G.land = heal, hurtEnemy, applyAreaBlast, putBack, landHit
G.sync, G.hook, G.state, G.throw = syncPlayerAmmo, hookEnemy, state, throwGlob
G.spawn, G.setClass, G.showOwned = spawnEnemy, setPlayerClass, updateOwnedAttribute
function G.organ(): BasePart?
	return world.organPart
end
-- What a ray from the player's side of things meets, looking past the player and every enemy.
function G.cast(from: Vector3, ray: Vector3, player: Player): RaycastResult?
	local ignore = if player.Character then aimIgnores(player.Character) else {}
	for _, enemy in enemies do
		table.insert(ignore, enemy.model)
	end
	return castWorld(from, ray, ignore)
end
-- The enemy that a ray from this player hits first.
function G.enemyAt(from: Vector3, ray: Vector3, player: Player): EnemyEntity?
	local hit = castWorld(from, ray, aimIgnores(player.Character))
	local model = hit and findEnemyAncestor(hit.Instance)
	return if model then enemies[findEnemyIndexByModel(model) or 0] else nil
end
-- What the objectives need. A surface comes with the direction it faces.
function G.surface(from: Vector3, ray: Vector3): (Vector3?, Vector3?, BasePart?)
	local ignore = aimIgnores(nil)
	for _, player in getConnectedPlayers() do
		table.insert(ignore, player.Character :: any)
	end
	for _, enemy in enemies do
		table.insert(ignore, enemy.model)
	end
	local hit = castWorld(from, ray, ignore)
	if hit then
		return hit.Position, hit.Normal, hit.Instance :: BasePart
	end
	return nil, nil, nil
end
-- The height of the ground right now.
function G.floor(x: number, z: number): number
	if state.phase == "Testing" then
		return world.labCenter.Y
	end
	poseFlesh()
	local y = ArenaBuilder.getFloorY(state.stageId, x, z)
	local hit = fleshCopy:Raycast(Vector3.new(x, y + 24, z), Vector3.yAxis * -60)
	return if hit then hit.Position.Y else y
end
function G.modeOf(data: PlayerData): Classes.AmmoMode?
	return Classes.getMode(data.classId, data.ammoMode, data.gun)
end
-- An enemy outside the wave list. The wave waits for it too.
function G.extra(enemyId: string, at: Vector3?, worth: number): EnemyEntity
	local inLab = state.phase == "Testing"
	WaveState.onEnemySplit(state, if inLab then 0 else 1)
	local enemy = spawnEnemy(enemyId, at, inLab, inLab) :: EnemyEntity
	enemy.worth = worth
	return enemy
end
function G.vanish(enemy: EnemyEntity)
	local index = table.find(enemies, enemy)
	if index then
		destroyEnemyAt(index, true)
	end
end
-- Losing costs the cards, but the next hand can be dealt once more.
function G.endObjective(won: boolean)
	for player, data in if won or state.phase == "Testing" then {} else playerData do
		data.rerollsUsed -= 1
		syncLevel(player, data)
	end
	WaveState.endObjective(state, won, getConnectedIds())
	afterWave()
end
-- Something other than an enemy hurts a player.
function G.harm(player: Player, amount: number, from: Vector3)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hurtPlayer(player, hum, amount, Workspace:GetServerTimeNow(), from)
	end
end
function G.feedback(player: Player, kind: string)
	remotes.ShotFeedback:FireClient(player, kind)
end
-- A few words under the crosshair: why nothing happened, or what just did.
function G.cue(player: Player, text: string)
	remotes.Fx:FireClient(player, "cue", text)
end
-- A card just did its thing: its chip lights up for a moment.
function G.flash(player: Player, id: string)
	local data = playerData[player]
	local now = Workspace:GetServerTimeNow()
	if data and now >= (data.flashAt[id] or 0) then
		data.flashAt[id] = now + 0.15
		remotes.Fx:FireClient(player, "flash", id)
	end
end
function G.ulting(data: PlayerData, id: string, now: number): boolean
	return data.ultimate == id and now < data.ultUntil
end
function G.quickHookKill(enemy: EnemyEntity, player: Player, now: number): boolean
	return enemy.hookedBy == player and CombatMath.shouldRefundHook(enemy.hookedAt, now)
end

local function travel(group: { Player }, kind: Travel.Kind, stageId: string, difficulty: string?)
	for _, player in group do
		remotes.Travel:FireClient(
			player,
			if kind == "match"
				then "Entering patient…"
				elseif kind == "lab" then "Entering the testing lab…"
				else "Returning to the lobby…"
		)
	end
	task.spawn(function()
		Progress.save(group) -- the next server reads it on arrival
		Travel.send(group, kind, stageId, difficulty)
	end)
end
Travel.onFailed = function(player)
	remotes.Travel:FireClient(player, "The way is blocked. Please try again.", true)
end

-- The first arrival tells this server what it is, and it builds only that.
local function openServer(first: Player)
	local this = Travel.read(first)
	session = this
	WaveState.setStage(state, this.stageId, this.difficulty)
	Workspace:SetAttribute("ArenaStill", this.still)
	Workspace:SetAttribute("LayoutFrom", 1)
	Workspace:SetAttribute("LayoutTo", 1)
	world = ArenaBuilder.buildWorld(this.kind, this.stageId, {
		onOpenMenu = function(player, menu, classId)
			remotes.OpenHubMenu:FireClient(player, menu, classId)
		end,
		onPickClass = setPlayerClass,
	})
	G.world = world
	copyFlesh()
	if this.kind == "match" then
		state.phase = "Waiting"
		betweenWaveTimer = Lobby.ArriveWait
	elseif this.kind == "lab" then
		WaveState.enterTesting(state)
		Lab.open(G, world)
	end
	syncAttributes()
end

local function onPlayerReady(player: Player)
	if playerData[player] then
		return
	end
	local data: PlayerData = {
		classId = Classes.MACROPHAGE.id,
		ammoMode = Classes.MACROPHAGE.modeOrder[1],
		magAmmo = initMagazines(Classes.MACROPHAGE.id, ""),
		reloadingUntil = 0,
		owned = {},
		perks = {},
		gun = "",
		ultimate = "",
		ultReadyAt = 0,
		ultUntil = 0,
		labPicks = {},
		kit = {},
		aimSince = nil,
		hookAt = -math.huge,
		lastFireTime = 0,
		lastGolgiTime = nil,
		abilityReadyAt = 0,
		lastTrapCastTime = 0,
		reelAt = nil,
		reelUntil = 0,
		reelFar = false,
		reelCut = {},
		movedAt = -math.huge,
		recallKills = 0,
		rallyUntil = 0,
		shotCounter = 0,
		killTimes = {},
		bloodlustUntil = 0,
		kills = 0,
		lastDamagedAt = 0,
		flashAt = {},
		wpStreak = 0,
		savageUntil = 0,
		level = 1,
		rerollsUsed = 0,
		offered = {},
		offeredList = {},
		isDead = false,
		deathCount = 0,
		respawnAt = 0,
	}
	playerData[player] = data
	for name, on in Travel.comfortOf(player) :: any do
		player:SetAttribute(name, on)
	end
	player:SetAttribute("ClassId", data.classId)
	syncPlayerAmmo(player, data)
	syncPlayerLife(player, data)
	updateOwnedAttribute(player, data)
	setPlayerClass(player, Travel.classOf(player) or data.classId)
	task.spawn(function()
		Progress.load(player)
		if playerData[player] == data then
			syncLevel(player, data)
			if not Travel.classOf(player) then -- came from outside, so the switches did not travel along
				for name, on in Progress.comfort(player) do
					player:SetAttribute(name, on)
				end
			end
		end
	end)

	player.CharacterAdded:Connect(function(char)
		local spread = Vector3.new(math.random(-8, 8), 0, math.random(-4, 4))
		task.defer(function()
			if char.Parent then
				char:PivotTo(CFrame.new(getSafeSpawnPos(world.spawnPos + spread)))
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
				-- The marks stay: the player still sees them.
				d.kit, d.aimSince, d.ultUntil = { marks = d.kit.marks }, nil, 0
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
	if not session then
		openServer(player)
	end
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
	task.spawn(Progress.leave, player)
	if state.phase == "Adaptation" and WaveState.recordPick(state, player.UserId) then
		beginShiftWait()
	end
end)

game:BindToClose(function()
	Progress.save()
end)

-- Where the player looks from and to. What the client says only counts if it is close to the truth.
local function aimOf(root: BasePart, origin: any, dir: any): (Vector3, Vector3)
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	return if typeof(origin) == "Vector3" and (origin - eye).Magnitude < MAX_SHOT_OFFSET
		then origin
		else eye,
		if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector
end

-- Level 10. The kit says how long until the next one and how long this one lasts, or nothing if it cannot start.
remotes.UseUltimate.OnServerEvent:Connect(function(player, origin, dir)
	local data = playerData[player]
	local root = rootOf(player)
	local now = Workspace:GetServerTimeNow()
	if
		not data
		or not root
		or data.isDead
		or data.ultimate == ""
		or (state.phase ~= "Wave" and state.phase ~= "Testing")
	then
		return
	end
	local from, aim = aimOf(root, origin, dir)
	if call(player, data, "recast", from, aim) or now < data.ultReadyAt then
		return
	end
	local wait, seconds = call(player, data, "ultimate", from, aim, now)
	if wait then
		wait = if state.phase == "Testing" then Tuning.Perks.LabWait else wait
		data.ultUntil = now + (seconds or 0)
		data.ultReadyAt = math.max(now + wait, data.ultUntil)
		syncPlayerAmmo(player, data)
		fx("ultimate", root.Position, data.classId, data.ultimate)
	end
end)

-- Throws an enemy back from a place. It glides there and is let go on arrival.
local function shove(enemy: EnemyEntity, from: Vector3, studs: number, now: number)
	local away = (enemy.basePos - from) * Vector3.new(1, 0, 1)
	local goal = enemy.basePos
		+ (if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis) * studs
		+ Vector3.new(0, 4, 0)
	local reach = world.labRadius and world.labRadius - 6
	if enemy.isDummy and reach then -- not out of the dish
		local out = (goal - world.labCenter) * Vector3.new(1, 0, 1)
		goal -= out * math.max(0, 1 - reach / math.max(1, out.Magnitude))
	end
	enemy.dragTo = goal
	enemy.rootUntil = math.max(enemy.rootUntil, now + 0.35)
end

-- Active Abilities: Macrophage Rallying Ligands & Neutrophil HP-cost fibrous NETosis Trap.
remotes.UseAbility.OnServerEvent:Connect(function(player, origin, dir, held)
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
	if player:GetAttribute("Carrying") then
		G.cue(player, "YOUR HANDS ARE FULL")
		return
	end
	local now = Workspace:GetServerTimeNow()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
	if not mode then
		return
	end

	local from, aim = aimOf(root, origin, dir)
	if call(player, data, "ability", from, aim, now, held == true) then
		syncPlayerAmmo(player, data)
		return
	end

	if cDef.ability.id == "rallying_ligands" then
		if now < data.abilityReadyAt then
			return
		end
		data.abilityReadyAt = now + cDef.ability.cooldown
		local rallyEnd = now + CombatMath.RALLY_DURATION
		fx("rally", root.Position, CombatMath.RALLY_RADIUS)
		local planted = call(player, data, "rally")
		for _, ally in if planted then {} else getConnectedPlayers() do
			local aRoot = rootOf(ally)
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
		if data.owned.vortex_engulf then
			G.flash(player, "vortex_engulf")
			for _, enemy in enemies do
				if (enemy.basePos - root.Position).Magnitude <= CombatMath.SURGE_RADIUS then
					shove(enemy, root.Position, CombatMath.SURGE_SHOVE, now)
				end
			end
			applyAreaBlast(
				root.Position,
				CombatMath.SURGE_RADIUS,
				CombatMath.SURGE_DAMAGE,
				Color3.fromRGB(246, 226, 150),
				player
			)
		end
		syncPlayerAmmo(player, data)
	elseif cDef.ability.id == "netosis_trap" then
		-- No cooldown: costs 18 HP (0.35s debounce, won't self-kill).
		-- Launches a 3D chromatin projectile that deploys on enemy contact, terrain hit, or medium range.
		if (now - data.lastTrapCastTime) < CombatMath.NET_DEBOUNCE then
			return
		end
		local cost = cDef.ability.hpCost
			+ (if data.perks.recycle then Tuning.Perks.RecycleCost else 0)
		if not CombatMath.canPayAbilityHp(hum.Health, cost) then
			return
		end
		data.lastTrapCastTime = now
		hum.Health = math.max(1, hum.Health - cost)

		local aimDir = if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector.Unit
		local startPos = root.Position + Vector3.new(0, 1.5, 0) + aimDir * 3.0
		local orb = makeGlob("NetosisProjectile", 2.2, Color3.fromRGB(246, 232, 168))
		orb.Position = startPos
		orb.Parent = getActiveFxFolder()

		table.insert(trapProjectiles, {
			part = orb,
			owner = player,
			pos = startPos,
			dir = aimDir,
			traveled = 0,
			maxRange = CombatMath.TRAP_MAX_RANGE,
		})
	elseif cDef.ability.id == "grappling_hook" then
		if now < data.abilityReadyAt then
			return
		end
		local aimDir = if typeof(dir) == "Vector3" and dir.Magnitude > 0.01
			then dir.Unit
			else root.CFrame.LookVector.Unit
		if now - data.lastTrapCastTime < 0.25 then
			return
		end
		data.lastTrapCastTime = now
		local function readyAgain(): number
			local at = now + cDef.ability.cooldown
			return call(player, data, "spend", at, now) or at
		end
		local range = CombatMath.NKT_HOOK_RANGE
		local head = root.Position + Vector3.new(0, 1.5, 0)
		local eye = if typeof(origin) == "Vector3"
				and (origin - head).Magnitude < MAX_SHOT_OFFSET
			then origin
			else head
		local res = castWorld(eye, aimDir * range, aimIgnores(char))
		local hitPos = if res then res.Position else eye + aimDir * range
		local hitModel = if res then findEnemyAncestor(res.Instance) else nil
		local target = if hitModel then enemies[findEnemyIndexByModel(hitModel) or 0] else nil
		if not target then
			-- Forgive a near miss: take the enemy closest to the line, if nothing solid is in front of it.
			local reach = (hitPos - eye).Magnitude
			local nearest = math.huge
			for _, enemy in enemies do
				local to = enemy.primary.Position - eye
				local along = to:Dot(aimDir)
				local off = (to - aimDir * along).Magnitude - enemy.scale
				if
					along > 0
					and along < reach
					and off < math.min(nearest, CombatMath.NKT_HOOK_ASSIST)
				then
					nearest = off
					target = enemy
				end
			end
		end
		if target then
			data.abilityReadyAt = readyAgain()
			hookEnemy(target, player, 0, now)
			if data.owned.double_lash then
				for _, other in enemies do
					if
						other ~= target
						and (other.primary.Position - target.primary.Position).Magnitude
							<= CombatMath.NKT_LASH_RADIUS
					then
						hookEnemy(other, player, 1, now)
						G.flash(player, "double_lash")
						break
					end
				end
			end
			remotes.ShotFeedback:FireClient(player, "hit")
		elseif res then
			data.abilityReadyAt = readyAgain()
			data.reelAt = hitPos
			data.reelFar = (hitPos - root.Position).Magnitude >= CombatMath.NKT_BURST_FLIGHT
			data.reelUntil = now + (hitPos - eye).Magnitude / Tuning.Movement.HookSpeed + 0.7
			table.clear(data.reelCut)
			fx("hook", player, hitPos, nil, true)
		else
			fx("hook", player, hitPos, nil, false) -- out of range: the rope snaps back and costs nothing
		end
		syncPlayerAmmo(player, data)
	end
end)

remotes.SelectClass.OnServerEvent:Connect(function(player, classId)
	if state.phase == "Hub" and typeof(classId) == "string" then
		setPlayerClass(player, classId)
	end
end)

-- The client moves its own character, so it reports the moves that cards react to.
remotes.Moved.OnServerEvent:Connect(function(player, kind)
	local data = playerData[player]
	if not data or data.isDead then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if kind == "slide" or kind == "slideEnd" or kind == "walljump" then
		data.movedAt = now
	elseif kind == "aim" then
		data.aimSince = now
	elseif kind == "aimEnd" then
		data.aimSince = nil
	elseif kind == "dash" and data.owned.evasive_reload and now < data.reloadingUntil then
		data.reloadingUntil = now -- the next step fills the magazine
		G.flash(player, "evasive_reload")
	end
	if typeof(kind) == "string" then
		call(player, data, "moved", kind)
	end
end)

remotes.SetComfort.OnServerEvent:Connect(function(player, name, on)
	if Comfort.allows(name, on) then
		player:SetAttribute(name, on)
		Progress.setComfort(player, name, on)
	end
end)

remotes.ChoosePerk.OnServerEvent:Connect(function(player, classId, level, id)
	if
		(state.phase == "Hub" or state.phase == "Testing")
		and typeof(classId) == "string"
		and typeof(level) == "number"
		and typeof(id) == "string"
	then
		local data = playerData[player]
		if state.phase == "Testing" then
			if data and Progression.canPick(classId, level, math.huge, id) then
				data.labPicks[classId .. level] = id
			end
		else
			Progress.choose(player, classId, level, id)
		end
		if data and classId == data.classId then
			call(player, data, "reset")
			data.kit, data.ultUntil = {}, 0
			syncLevel(player, data)
			syncPlayerAmmo(player, data)
		end
	end
end)

remotes.RerollAdaptations.OnServerEvent:Connect(function(player)
	local data = playerData[player]
	if
		data
		and state.phase == "Adaptation"
		and #data.offeredList > 0
		and data.rerollsUsed < Progression.rerolls(data.level)
	then
		data.rerollsUsed += 1
		syncLevel(player, data)
		offerAdaptations(player, data, data.offered)
	end
end)

remotes.Lab.OnServerEvent:Connect(function(player, ...)
	if state.phase == "Testing" then
		Lab.request(G, player, ...)
	end
end)

local function returnToLobby(group: { Player })
	local going: { Player } = {}
	for _, player in group do
		if not Travel.leaving[player] then
			table.insert(going, player)
		end
	end
	if #going > 0 then
		travel(going, "lobby", state.stageId)
	end
end

remotes.ReturnToHub.OnServerEvent:Connect(function(player)
	if state.phase == "Testing" then
		returnToLobby({ player })
	elseif state.phase == "Victory" or state.phase == "Defeat" then
		returnToLobby(getConnectedPlayers())
	end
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
		call(player, data, "switched")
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

-- Tells the shooter how it went: hit, weak point or kill.
local function report(player: Player, hits: number, weak: boolean, killed: boolean)
	if hits > 0 or killed then
		remotes.ShotFeedback:FireClient(
			player,
			if killed
				then (if weak then "weakpoint_kill" else "kill")
				elseif weak then "weakpoint"
				else "hit"
		)
	end
end

local function mucus(player: Player, data: PlayerData, mode: Classes.AmmoMode, center: Vector3)
	if mode.id == "Cytokine" and data.owned.mucus_trap then
		G.flash(player, "mucus_trap")
		spawnPuddle(center, mode.splashRadius, mode.slowFactor, CombatMath.PUDDLE_DURATION)
	end
end

-- A shot that bursts at `center`. Only the enemy it hit directly can take it on the weak point. Returns how many it
-- caught and whether one of them died.
local function splash(
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	center: Vector3,
	direct: EnemyEntity?,
	weak: boolean,
	now: number
): (number, boolean)
	local caught, killed = 0, false
	-- Snapshot: a cascade kill inside the loop removes other enemies and shifts indices.
	for _, other in table.clone(enemies) do
		local index = table.find(enemies, other)
		if
			index
			and (
				other == direct
				or (other.primary.Position - center).Magnitude <= mode.splashRadius
			)
		then
			local hit = CombatMath.resolveHit(mode, data.owned, {
				kind = "enemy",
				slowed = other.slowUntil > now,
				tagged = other.taggedUntil > now,
				weakpoint = other == direct and weak,
			})
			if other ~= direct then
				hit.rootDuration = 0
			end
			caught += 1
			killed = applyEnemyDamage(index, hit, player, mode, false, now) or killed
		end
	end
	mucus(player, data, mode, center)
	return caught, killed
end

-- Cytokine Echo: instead of the usual shot, a thick beam through everything up to the next wall.
local function beamShot(
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	from: Vector3,
	dir: Vector3,
	now: number
)
	local wall = G.cast(from, dir * mode.range, player)
	local stop = if wall then wall.Position else from + dir * mode.range
	local reach = (stop - from).Magnitude
	G.flash(player, "cytokine_echo")
	fx("beam", from, stop, CombatMath.ECHO_WIDTH, color3FromRgb(mode.color), player.UserId)
	local caught, killed = 0, false
	for _, enemy in table.clone(enemies) do
		local index = table.find(enemies, enemy)
		local to = enemy.primary.Position - from
		local along = math.clamp(to:Dot(dir), 0, reach)
		if index and (to - dir * along).Magnitude <= CombatMath.ECHO_WIDTH + enemy.scale * 1.5 then
			local hit = CombatMath.resolveHit(mode, data.owned, {
				kind = "enemy",
				slowed = enemy.slowUntil > now,
			})
			hit.damage += CombatMath.ECHO_DAMAGE
			caught += 1
			killed = applyEnemyDamage(index, hit, player, mode, false, now) or killed
		end
	end
	mucus(player, data, mode, stop)
	report(player, caught, false, killed)
end

-- A Repair hit on a teammate, or on the lab's patient.
local function mend(
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	model: Instance,
	pos: Vector3,
	now: number
)
	local ally = Players:GetPlayerFromCharacter(model)
	local isAllyDummy = model:GetAttribute("IsAllyDummy") == true
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or not ((ally and ally ~= player) or isAllyDummy) then
		return
	end
	local hit = CombatMath.resolveHit(mode, data.owned, { kind = "ally" })
	call(player, data, "hit", mode, hit, nil, now)
	hum.Health = if isAllyDummy and hum.Health >= hum.MaxHealth
		then 50
		else math.min(hum.MaxHealth, hum.Health + hit.heal)
	if hit.pullCdTrim > 0 then
		G.flash(player, "repair_conduit")
		data.abilityReadyAt = math.max(now, data.abilityReadyAt - hit.pullCdTrim)
		syncPlayerAmmo(player, data)
	end
	if hit.triageDamage > 0 then
		G.flash(player, "triage_splash")
		applyAreaBlast(
			pos,
			CombatMath.TRIAGE_RADIUS,
			hit.triageDamage,
			Color3.fromRGB(150, 236, 120),
			player
		)
	end
	remotes.ShotFeedback:FireClient(player, "heal")
end

-- The mortar's shot: it flies, falls and bursts, whatever it carries.
local function lobShot(
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	from: Vector3,
	dir: Vector3
)
	local color = color3FromRgb(mode.color)
	local combo = data.kit.combo -- Combo Chamber belongs to this shot, not to the one fired when it lands
	throwGlob(
		player,
		"MortarGlob",
		color,
		2.4,
		from,
		dir * (mode.lob :: number),
		LOB_FALL,
		4,
		function(pos, direct, weak)
			local now = Workspace:GetServerTimeNow()
			local current = data.kit.combo
			data.kit.combo = combo
			fx("blast", pos, mode.splashRadius, color)
			if mode.id == "Repair" then
				for _, ally in getConnectedPlayers() do
					local root = rootOf(ally)
					if root and (root.Position - pos).Magnitude <= mode.splashRadius then
						if ally == player then
							heal(player, mode.heal * (if combo then Tuning.Perks.ComboTimes else 1))
							G.feedback(player, "heal")
						else
							mend(player, data, mode, ally.Character :: Model, pos, now)
						end
					end
				end
				local patient = Workspace:FindFirstChild("AllyDummy", true) -- in the lab
				local middle = patient and patient:FindFirstChildWhichIsA("BasePart")
				if middle and (middle.Position - pos).Magnitude <= mode.splashRadius + 3 then
					mend(player, data, mode, patient :: Instance, pos, now)
				end
			else
				local caught, killed = splash(player, data, mode, pos, direct, weak, now)
				report(player, caught, weak, killed)
			end
			if not direct then
				call(player, data, "landed", mode, pos)
			end
			data.kit.combo = current
		end
	)
end

-- The acid spray: everything in the cone that no flesh is in front of.
local function sprayShot(
	player: Player,
	data: PlayerData,
	mode: Classes.AmmoMode,
	from: Vector3,
	dir: Vector3,
	now: number
)
	fx(
		"spray",
		from + dir * 3,
		dir,
		mode.range,
		mode.cone,
		color3FromRgb(mode.color),
		player.UserId
	)
	local hits, anyWeak, anyKill = 0, false, false
	for _, enemy in table.clone(enemies) do
		local to = enemy.primary.Position - from
		local girth = enemy.scale * 1.5
		local off = math.acos(math.clamp(to.Unit:Dot(dir), -1, 1)) - math.atan2(girth, to.Magnitude)
		if
			to.Magnitude <= mode.range + girth
			and off <= (mode.cone :: number)
			and not G.cast(from, to, player)
		then
			local tip = enemy.weakpoint.Position - from
			local weak = (tip - dir * tip:Dot(dir)).Magnitude <= enemy.weakpoint.Size.X / 2 + 0.6
			local killed = string.find(landHit(enemy, player, data, mode, weak, now), "kill") ~= nil
			hits, anyWeak, anyKill = hits + 1, anyWeak or weak, anyKill or killed
		end
	end
	if hits == 0 and data.owned.adrenal_siphon then
		heal(player, -CombatMath.ADRENAL_MISS_HP)
	end
	report(player, hits, anyWeak, anyKill)
end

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
	local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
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
		mode.fireCooldown / Progression.bonus(data.classId, data.level).fire,
		(now < data.rallyUntil) or (now < data.savageUntil),
		data.owned,
		hpRatio
	) / boostOf(player)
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
		if not call(player, data, "dry") then
			beginReload(player, data)
			return
		end
		bottomless = true
	end
	data.lastFireTime = shotTime
	data.shotCounter += 1
	call(player, data, "fire", mode, now, dir.Unit)
	if not bottomless then
		data.magAmmo[data.ammoMode] = ammo - 1
		syncPlayerAmmo(player, data)
		if ammo - 1 <= 0 and not data.perks.blood_price then
			beginReload(player, data)
		end
	end

	local unitDir = dir.Unit
	local exclude = aimIgnores(char)

	local result = castWorld(origin, unitDir * mode.range, exclude)
	local endPos = if result then result.Position else origin + unitDir * mode.range
	local right = unitDir:Cross(Vector3.yAxis)
	local side = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	local up = side:Cross(unitDir).Unit
	if ObjectiveRules.shot(G, mode, origin, unitDir, (endPos - origin).Magnitude) then
		G.feedback(player, if mode.id == "Repair" then "heal" else "hit")
	end
	local muzzleStart = if (endPos - origin).Magnitude > 5.0
		then origin + unitDir * 3.0 + side * 0.45 - up * 0.32
		else origin + unitDir * 1.2

	if
		mode.id == "Cytokine"
		and data.owned.cytokine_echo
		and data.kit.echo % CombatMath.ECHO_EVERY == 0
	then
		beamShot(player, data, mode, origin, unitDir, now)
		return
	elseif mode.lob then
		lobShot(player, data, mode, origin, unitDir)
		return
	elseif mode.cone then
		sprayShot(player, data, mode, origin, unitDir, now)
		call(player, data, "shot", mode, origin, unitDir, endPos, now)
		return
	end

	-- Multi-pellet scatter shotgun path (NKT Perforin Shotgun).
	local pelletCount = mode.pellets or 1
	if pelletCount > 1 then
		local spread = mode.spreadRad or 0.09
		local count, width = call(player, data, "pellets", pelletCount, spread, now)
		pelletCount, spread = count or pelletCount, width or spread
		local anyKill, anyWeak = false, false
		-- All pellets fly at once, so each finds its enemy before any of them does damage.
		local hits: { { enemy: EnemyEntity, weak: boolean } } = {}
		for _ = 1, pelletCount do
			local sx = (math.random() - 0.5) * 2 * spread
			local sy = (math.random() - 0.5) * 2 * spread
			local pDir = (unitDir + side * sx + up * sy).Unit
			local pRes = castWorld(origin, pDir * mode.range, exclude)
			local pEnd = if pRes then pRes.Position else origin + pDir * mode.range
			fx("shot", muzzleStart, pEnd, color3FromRgb(mode.color), 0.05, player.UserId)
			local pModel = if pRes then findEnemyAncestor(pRes.Instance) else nil
			local pEnemy = if pModel then enemies[findEnemyIndexByModel(pModel) or 0] else nil
			if pRes and pEnemy then
				local pWeak = pRes.Instance.Name == "Weakpoint"
				table.insert(hits, { enemy = pEnemy, weak = pWeak })
				fx("impact", pEnd, color3FromRgb(mode.color), pWeak)
				anyWeak = anyWeak or pWeak
			end
		end
		local last = if #hits > 0 then hits[#hits].enemy.primary.Position else endPos
		for _, pellet in hits do
			local index = table.find(enemies, pellet.enemy)
			if index then
				local pHit = CombatMath.resolveHit(mode, data.owned, {
					kind = "enemy",
					slowed = pellet.enemy.slowUntil > now,
					tagged = pellet.enemy.taggedUntil > now,
					weakpoint = pellet.weak,
				})
				anyKill = applyEnemyDamage(index, pHit, player, mode, false, now) or anyKill
			end
		end
		if data.owned.point_blank_fury and #hits == pelletCount then
			local struck: { [EnemyEntity]: boolean } = {}
			for _, pellet in hits do
				struck[pellet.enemy] = true
			end
			for _ = 1, CombatMath.NKT_FURY_CHAINS do
				local nearest: EnemyEntity?, reach = nil, CombatMath.NKT_FURY_REACH
				for _, other in enemies do
					local gap = (other.primary.Position - last).Magnitude
					if gap < reach and not struck[other] then
						nearest, reach = other, gap
					end
				end
				if not nearest then
					break
				end
				local color, to = color3FromRgb(mode.color), nearest.primary.Position
				G.flash(player, "point_blank_fury")
				fx("chain", last, to, color)
				fx("impact", to, color, true)
				local pHit = CombatMath.resolveHit(mode, data.owned, { kind = "enemy" })
				pHit.damage = math.floor(pHit.damage * pelletCount * CombatMath.NKT_FURY_FRAC)
				struck[nearest], last = true, to
				local index = table.find(enemies, nearest) :: number
				anyKill = applyEnemyDamage(index, pHit, player, mode, true, now) or anyKill
			end
		end
		report(player, #hits, anyWeak, anyKill)
		return
	end

	local banks = data.perks.bank_shot
	local width = if banks then Tuning.Perks.BankWidth else 0.07
	local linger = if banks then Tuning.Perks.BankLinger else nil
	fx("shot", muzzleStart, endPos, color3FromRgb(mode.color), width, player.UserId, linger)
	if call(player, data, "shot", mode, origin, unitDir, endPos, now) then
		return
	end
	if banks and result and not findEnemyAncestor(result.Instance) then
		local normal = result.Normal
		call(player, data, "landed", mode, endPos)
		origin = endPos + normal * 0.3
		unitDir = (unitDir - normal * 2 * unitDir:Dot(normal)).Unit
		result = castWorld(origin, unitDir * mode.range, exclude)
		if not (result and findEnemyAncestor(result.Instance)) then
			-- It would miss: turn to the enemy closest to its path, if one is close enough to it.
			local path, best = unitDir, Tuning.Perks.BankSeek
			for _, enemy in enemies do
				local to = enemy.primary.Position - origin
				if
					to.Magnitude <= mode.range
					and to.Unit:Dot(path) > best
					and not G.cast(origin, to, player)
				then
					best, unitDir = to.Unit:Dot(path), to.Unit
				end
			end
			if unitDir ~= path then
				result = castWorld(origin, unitDir * mode.range, exclude)
			end
		end
		endPos = if result then result.Position else origin + unitDir * mode.range
		data.kit.banked = true
		fx("shot", origin, endPos, color3FromRgb(mode.color), width, 0, linger)
	end
	if data.owned.adrenal_siphon and not (result and findEnemyAncestor(result.Instance)) then
		heal(player, -CombatMath.ADRENAL_MISS_HP)
	end
	if not result or not result.Instance then
		return
	end

	local hitInst = result.Instance
	local hitModel = findEnemyAncestor(hitInst) or hitInst:FindFirstAncestorOfClass("Model")
	if
		not hitModel
		or not (hitModel:GetAttribute("IsEnemy") or hitModel:FindFirstChildOfClass("Humanoid"))
	then
		call(player, data, "landed", mode, endPos)
	end
	if mode.id == "Repair" then
		if hitModel then
			mend(player, data, mode, hitModel, endPos, now)
		end
		return
	end

	local enemy = if hitModel then enemies[findEnemyIndexByModel(hitModel) or 0] else nil
	if enemy then
		local weak = hitInst.Name == "Weakpoint"
		fx("impact", endPos, color3FromRgb(mode.color), weak)
		if mode.splashRadius > 0 then
			local center = enemy.primary.Position
			local caught, killed = splash(player, data, mode, center, enemy, weak, now)
			report(player, caught, weak, killed)
		else
			remotes.ShotFeedback:FireClient(player, landHit(enemy, player, data, mode, weak, now))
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

-- Beds in the lobby: who stands on the pad, the countdown on the chart, and the trip.
local waiting: { [any]: { group: { Player }, left: number? } } = {}
local function updateBeds(dt: number)
	local onBed: { [Player]: string } = {} -- who sees the comfort switches
	for _, bed in world.beds do
		local onPad: { Player } = {}
		for _, player in getConnectedPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and not Travel.leaving[player] then
				local offset = root.Position - bed.pos
				if
					Vector2.new(offset.X, offset.Z).Magnitude < bed.radius
					and math.abs(offset.Y) < 10
				then
					table.insert(onPad, player)
				end
			end
		end
		local line = waiting[bed] or { group = {}, left = nil }
		waiting[bed] = line
		line.group = Boarding.roster(line.group, onPad)
		line.left = Boarding.tick(line.left, #line.group, dt, bed.wait, Lobby.FullWait)
		if line.left == 0 then
			travel(line.group, bed.kind, bed.stageId, bed.difficulty)
			task.delay(2, bed.admit)
			line.group, line.left = {}, nil
		end
		if bed.kind == "match" then
			local still = false
			for _, p in line.group do
				still = still or p:GetAttribute("ComfortStill") == true
			end
			for _, p in line.group do
				onBed[p] = if still then "still" else "moving"
			end
		end
		local text = Boarding.sign(#line.group, line.left)
		if bed.sign.Text ~= text then
			bed.sign.Text = text
		end
	end
	for _, player in getConnectedPlayers() do
		player:SetAttribute("OnBed", onBed[player])
	end
end

-- The grappling hook's arrival: more hooks fly out at the closest enemies in sight.
local function hookAround(player: Player, at: Vector3, now: number)
	local near: { EnemyEntity } = {}
	for _, enemy in enemies do
		local to = enemy.basePos - at
		if
			to.Magnitude <= CombatMath.NKT_BURST_REACH
			and not enemy.hookHeld
			and not G.cast(at, to, player)
		then
			table.insert(near, enemy)
		end
	end
	table.sort(near, function(a, b)
		return (a.basePos - at).Magnitude < (b.basePos - at).Magnitude
	end)
	for i = 1, math.min(#near, CombatMath.NKT_BURST_HOOKS) do
		hookEnemy(near[i], player, i // 2 * (if i % 2 == 0 then 1 else -1), now)
	end
end

-- Trap Overcharge: from the enemy it caught just now through the others it holds, harder with every leap.
local function shock(trap: TrapEntity, held: { EnemyEntity }, first: EnemyEntity, now: number)
	local spark = Color3.fromRGB(239, 222, 152)
	local order = { first }
	for _, enemy in held do
		if
			enemy ~= first
			and table.find(enemies, enemy)
			and #order < CombatMath.TRAP_OVERCHARGE_MOST
		then
			table.insert(order, enemy)
		end
	end
	G.flash(trap.owner, "trap_overcharge")
	local from: Vector3? = nil
	for i, enemy in order do
		local at = enemy.primary.Position
		fx("blast", at, 5, spark)
		if from then
			fx("chain", from, at, spark)
		end
		from = at
		local times = 1 + (i - 1) * CombatMath.TRAP_OVERCHARGE_GROWTH
		hurtEnemy(enemy, CombatMath.TRAP_OVERCHARGE_DAMAGE * times, trap.owner, now)
	end
end

local SAVE_EVERY = 120
local nextSave = Workspace:GetServerTimeNow() + SAVE_EVERY

RunService.Heartbeat:Connect(function(dt)
	if not session then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now > nextSave then
		nextSave = now + SAVE_EVERY
		task.spawn(Progress.save)
	end
	if session.kind == "lobby" then
		updateBeds(dt)
	end
	if
		(state.phase == "Defeat" or state.phase == "Victory")
		and lastClearedPhase ~= state.phase
	then
		lastClearedPhase = state.phase
		reportUntil = now + Lobby.ReportTime
		clearEntities()
	elseif state.phase ~= "Defeat" and state.phase ~= "Victory" then
		lastClearedPhase = state.phase
	elseif now > reportUntil then
		reportUntil = now + 30 -- if the trip fails, try again after a while
		returnToLobby(getConnectedPlayers())
	end

	for player, data in playerData do
		if data.isDead and now >= data.respawnAt then
			data.isDead = false
			data.respawnAt = 0
			syncPlayerLife(player, data)
			task.spawn(respawnPlayerAt, player, data, world.spawnPos)
		end
		if data.reloadingUntil > 0 and now >= data.reloadingUntil then
			local mode = Classes.getMode(data.classId, data.ammoMode, data.gun)
			if mode then
				data.magAmmo[data.ammoMode] = mode.magSize
			end
			data.reloadingUntil = 0
			syncPlayerAmmo(player, data)
		end
		if data.reelAt then
			local root = player.Character
				and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if data.isDead or not root or now > data.reelUntil then
				data.reelAt = nil
				player:SetAttribute("ChokeUntil", now + Tuning.Perks.ChokeTime)
			else
				data.movedAt, data.hookAt = now, now
				if data.owned.razor_reel then
					for _, enemy in table.clone(enemies) do
						if
							not data.reelCut[enemy.model]
							and (enemy.basePos - root.Position).Magnitude
								<= CombatMath.NKT_REEL_WIDTH + enemy.scale
						then
							data.reelCut[enemy.model] = true
							G.flash(player, "razor_reel")
							fx("impact", enemy.basePos, Color3.fromRGB(255, 72, 96), true)
							enemy.slowUntil =
								math.max(enemy.slowUntil, now + CombatMath.NKT_REEL_SLOW)
							enemy.slowFactor =
								math.min(enemy.slowFactor, CombatMath.NKT_REEL_SLOW_FACTOR)
							hurtEnemy(enemy, CombatMath.NKT_REEL_CUT, player, now)
						end
					end
				end
				if (root.Position - data.reelAt).Magnitude < 12 then
					data.reelAt = nil
					player:SetAttribute("ChokeUntil", now + Tuning.Perks.ChokeTime)
					if data.owned.killer_slam then
						G.flash(player, "killer_slam")
						applyAreaBlast(
							root.Position,
							CombatMath.NKT_SLAM_RADIUS,
							CombatMath.NKT_SLAM_DAMAGE,
							Color3.fromRGB(255, 72, 96),
							player
						)
					end
					if data.reelFar then
						hookAround(player, root.Position, now)
					end
				end
			end
		end
		if (state.phase == "Wave" or state.phase == "Testing") and not data.isDead then
			local cDef = Classes.getClass(data.classId)
			if cDef and cDef.apoptosisDrain > 0 and player.Character then
				local hum = player.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local share = call(player, data, "drain", now) or 1
					if state.phase == "Testing" then
						share = math.max(0, share - 1) -- only what a card adds
					end
					local drain = cDef.apoptosisDrain * share
					hum.Health = CombatMath.applyApoptosis(hum.Health, drain, dt)
				end
			end
		end
		if not data.isDead then
			call(player, data, "step", dt, now)
			Status.update(G, player, data, now)
		end
	end

	for i = #puddles, 1, -1 do
		if now >= puddles[i].expiresAt then
			puddles[i].part:Destroy()
			table.remove(puddles, i)
		end
	end

	for i = #zones, 1, -1 do
		if now >= zones[i].expiresAt then
			zones[i].part:Destroy()
			table.remove(zones, i)
		end
	end
	for i = #pickups, 1, -1 do
		local pickup = pickups[i]
		local data = playerData[pickup.owner]
		local root = pickup.owner.Character
			and pickup.owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local taken = data
			and not data.isDead
			and root
			and (root.Position - pickup.part.Position).Magnitude <= CombatMath.ANTIGEN_REACH
		if taken then
			heal(pickup.owner, CombatMath.ANTIGEN_HEAL)
			G.flash(pickup.owner, "antigen_tag")
			data.abilityReadyAt = math.max(now, data.abilityReadyAt - CombatMath.ANTIGEN_CD_TRIM)
			syncPlayerAmmo(pickup.owner, data)
			fx("blast", pickup.part.Position, 5, pickup.part.Color)
		end
		if taken or now >= pickup.expiresAt then
			pickup.part:Destroy()
			table.remove(pickups, i)
		end
	end

	-- The organ mends 1 HP a second during a wave. What it regains between waves is up to the difficulty.
	if state.phase == "Wave" then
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

	for i = #globs, 1, -1 do
		local glob = globs[i]
		if not glob then
			continue -- a burst ended the wave and cleared the list
		end
		glob.vel -= Vector3.yAxis * glob.gravity * dt
		local step = glob.vel * dt
		local dir = step.Unit
		local wall = G.cast(glob.pos, step, glob.owner)
		local reach = if wall then (wall.Position - glob.pos).Magnitude else step.Magnitude
		local met: EnemyEntity?, weak = nil, false
		for _, enemy in enemies do
			local function near(target: Vector3, radius: number): number?
				local to = target - glob.pos
				local along = math.clamp(to:Dot(dir), 0, reach)
				return if (to - dir * along).Magnitude <= radius + glob.size / 2 then along else nil
			end
			local onWeak = near(enemy.weakpoint.Position, enemy.weakpoint.Size.X / 2)
			local along = onWeak or near(enemy.primary.Position, enemy.scale * 1.5)
			if along then
				met, weak, reach = enemy, onWeak ~= nil, along
			end
		end
		glob.pos += dir * reach
		glob.part.Position = glob.pos
		if wall or met or now >= glob.expiresAt then
			table.remove(globs, i)
			glob.part:Destroy()
			glob.burst(glob.pos, met, weak)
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
				local pd = playerData[p]
				if not rt or not h or not pd or h.Health <= 0 then
					continue
				end
				if call(p, pd, "bolt", nextPos) then
					hit = true
					break
				elseif (nextPos - rt.Position).Magnitude <= 3.6 then
					hurtPlayer(p, h, ep.damage, now, ep.pos - ep.vel)
					fx("blast", nextPos, 3.0, ep.part.Color)
					hit = true
					break
				end
			end
			local front = ObjectiveRules.front
			if not hit and front and (nextPos - front.part.Position).Magnitude <= front.radius then
				ObjectiveRules.hitFront(G, ep.organDamage)
				fx("blast", nextPos, 3.5, ep.part.Color)
				hit = true
			end
			if
				not hit
				and world.organPart
				and (nextPos - world.organPart.Position).Magnitude <= ORGAN_RADIUS
			then
				WaveState.damageOrgan(state, ep.organDamage, ep.enemyId)
				remotes.OrganHit:FireAllClients(state.stageId)
				fx("blast", nextPos, 3.5, ep.part.Color)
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
			trap.part:Destroy()
			table.remove(traps, ti)
		else
			local ownerData = playerData[trap.owner]
			local owned = if ownerData then ownerData.owned else {}
			local held: { EnemyEntity } = {}
			local caught: { EnemyEntity } = {}
			for _, enemy in enemies do
				local d = (enemy.basePos - trap.pos).Magnitude
				if d <= trap.radius + enemy.scale * 1.1 then
					table.insert(held, enemy)
					trap.triggered = true
					enemy.rootUntil = math.max(enemy.rootUntil, now + CombatMath.TRAP_STUN_DURATION)
					enemy.slowUntil = math.max(
						enemy.slowUntil,
						now + CombatMath.TRAP_STUN_DURATION + CombatMath.TRAP_SLOW_DURATION
					)
					enemy.slowFactor = math.min(enemy.slowFactor, 0.35)
					enemy.trapStunnedBy = trap.owner
					if owned.trap_overcharge and not trap.caught[enemy.model] then
						trap.caught[enemy.model] = true
						table.insert(caught, enemy)
					end
					if owned.netosis_anchor and (Lab.LabAlive or not enemy.isDummy) then
						local toCenter = trap.pos - enemy.basePos
						if toCenter.Magnitude > 1.5 then
							enemy.basePos += toCenter.Unit * math.min(toCenter.Magnitude, 8 * dt)
						end
					end
				end
			end
			for _, enemy in caught do
				shock(trap, held, enemy, now)
			end
			local hurt = if ownerData then call(trap.owner, ownerData, "trapHurt", trap) or 0 else 0
			for _, enemy in if hurt > 0 then held else {} do
				hurtEnemy(enemy, hurt * dt, trap.owner, now)
			end
		end
	end

	if state.phase == "Wave" then
		spawnCooldown -= dt
		if spawnCooldown <= 0 and #state.remainingSpawns > 0 then
			local enemyId = WaveState.popSpawn(state)
			if enemyId then
				local pack = WaveState.ENEMIES[enemyId].pack or 1
				local hole = ArenaBuilder.sampleSpawn(world.spawnPoints, playerSpots())
				spawnEnemy(enemyId, hole)
				for i = 2, pack do
					-- The rest follow while there is room. Those that had to wait come later on their own.
					if state.remainingSpawns[1] ~= enemyId or not WaveState.popSpawn(state) then
						break
					end
					local around = CFrame.Angles(0, i / pack * math.pi * 2, 0).LookVector * 5
					spawnEnemy(enemyId, hole + around + Vector3.new(0, i % 2 * 4, 0))
				end
				spawnCooldown = state.spawnInterval
				syncAttributes()
			end
		end
	elseif state.phase == "Waiting" then
		betweenWaveTimer -= dt
		if state.waveIndex == 0 and #getConnectedPlayers() >= session.squad then
			betweenWaveTimer = math.min(betweenWaveTimer, 3) -- everyone is here
		end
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
			local effRange = CombatMath.AGGRO_RANGE
				+ (if cDef then cDef.aggroBonus else 0)
				+ (data and call(p, data, "aggro") or 0)
			table.insert(
				aliveCoords,
				{ x = root.Position.X, z = root.Position.Z, aggroRange = effRange }
			)
			table.insert(alivePlayers, p)
		end
	end

	sendTallies(now)
	Lab.step(G, now)
	if state.phase == "Wave" or state.phase == "Testing" then
		ObjectiveRules.step(G, dt, now)
		if Workspace:GetAttribute("OrganHp") ~= math.floor(state.organHp) then -- it bleeds
			syncAttributes()
		end
	end
	-- What they swim for when no player is near.
	local home = if world.organPart then world.organPart.Position else world.labCenter
	local front = ObjectiveRules.front
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		if not enemy then
			continue -- a burst has taken several at once
		end
		if enemy.burnStacks > 0 and now < enemy.burnUntil then
			local burn = enemy.burnStacks * CombatMath.BURN_DPS_PER_STACK * dt
			if hurtEnemy(enemy, burn, enemy.burnBy, now) then
				continue
			end
		elseif now >= enemy.burnUntil then
			enemy.burnStacks = 0
		end

		updateHealthBar(enemy, now)

		local held = enemy.hookHeld and reelEnemy(enemy, dt, now)
		if enemy.hp <= 0 then
			continue -- the barb finished it
		end
		if enemy.dragTo then
			local to = enemy.dragTo - enemy.basePos
			enemy.basePos += to * math.min(
				1,
				CombatMath.PIN_DRAG_SPEED * dt / math.max(to.Magnitude, 0.01)
			)
			if to.Magnitude < 4 or enemy.rootUntil <= now then
				enemy.dragTo = nil
			end
		end
		if held or (enemy.isDummy and not Lab.LabAlive) then
			local rooted = held or enemy.rootUntil > now
			enemy.swimPhase += dt * (if enemy.isRod then 4.2 else 2.6) * (if rooted
				then 2.8
				elseif enemy.slowUntil > now then 0.5
				else 1.0)
			poseEnemy(enemy, rooted)
			continue
		end

		local ePos = enemy.basePos
		local targetKind, targetIdx = CombatMath.pickEnemyTarget(
			ePos.X,
			ePos.Z,
			aliveCoords,
			CombatMath.AGGRO_RANGE,
			if enemy.isDummy then 1e4 else enemy.def.sees -- the lab has no organ to go for
		)
		local goal = if front and enemy.front then front.part.Position else home
		local targetPos = goal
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
		local E = Tuning.Enemies
		local near = targetPlayer and (targetPos - ePos).Magnitude or math.huge
		if enemy.def.trait == "burst" then
			if not enemy.burstAt and near <= E.BurstReach then
				enemy.burstAt = now + E.BurstFuse
				enemy.model:SetAttribute("BurstAt", enemy.burstAt)
			elseif enemy.burstAt and now >= enemy.burstAt then
				burst(i, now)
				continue
			end
		elseif enemy.def.trait == "charge" then
			if not rooted and near <= E.ChargeReach and now - enemy.chargeAt >= E.ChargeWait then
				enemy.chargeAt = now
				enemy.model:SetAttribute("AttackKind", "ranged") -- it draws back first
				enemy.model:SetAttribute("AttackPulseAt", now)
			end
			if now - enemy.chargeAt < E.ChargeAim and near < math.huge then
				enemy.chargeDir = (targetPos - ePos).Unit
			end
		end
		local sinceCharge = now - enemy.chargeAt
		-- A tumor cell never swims, it only turns.
		local aiming = enemy.burstAt ~= nil or sinceCharge < E.ChargeAim or enemy.baseSpeed == 0
		local charging = not aiming and sinceCharge < E.ChargeAim + E.ChargeTime
		enemy.swimPhase += dt * (if enemy.isRod then 4.2 else 2.6) * (if rooted
			then 2.8
			elseif slowed then 0.5
			else 1.0)

		if not rooted then
			-- Subtle propulsion surge simulating fluid swimming bursts.
			local surge = 0.86 + 0.22 * math.sin(now * 3.8 + enemy.swimPhase)
			local speed = if charging then E.ChargeSpeed else enemy.baseSpeed * surge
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
			if horizDist > Tuning.Waves.FarFrom then
				speed *= Tuning.Waves.FarSpeed
			end
			local cruiseAlt = if targetKind == "player"
				then targetPos.Y + 2.2
				else targetPos.Y + math.clamp(
					horizDist * 0.25,
					0,
					math.max(0, enemy.swimAltBias)
				)
			local dist3D = (targetPos - ePos).Magnitude
			local holdRange = if enemy.attackKind == "ranged"
				then enemy.rangedRange * 0.65
				elseif targetPlayer then E.BiteFrom
				else 3.2
			local offset3D =
				Vector3.new(targetPos.X - ePos.X, cruiseAlt - ePos.Y, targetPos.Z - ePos.Z)

			if charging then
				offset3D = enemy.chargeDir * 40 -- straight on, even past the player
			end

			if not aiming and (charging or (dist3D > holdRange and offset3D.Magnitude > 3.2)) then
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
				local floor = if enemy.isDummy
					then home.Y
					else ArenaBuilder.getFloorY(state.stageId, nextPos.X, nextPos.Z)
						+ Flesh.floorOffset(state.stageId, nextPos.X, nextPos.Z, now)
				local minY = floor + 3.6 * enemy.scale
				local maxY = world.wallHeight - 10
				nextPos = Vector3.new(nextPos.X, math.clamp(nextPos.Y, minY, maxY), nextPos.Z)
				if enemy.isDummy then -- the glass of the dish
					local out = Vector3.new(nextPos.X - home.X, 0, nextPos.Z - home.Z)
					nextPos -= out * math.max(
						0,
						1 - (world.labRadius - 6) / math.max(1, out.Magnitude)
					)
				end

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
							local toOrg = goal - nextPos
							if toOrg.Magnitude > 1 then
								local side = Vector3.new(-toOrg.Z, 0, toOrg.X).Unit
									* enemy.steerSign
								enemy.basePos = nextPos
									+ toOrg.Unit * 10
									+ side * 14
									+ Vector3.new(0, 16, 0)
							end
						elseif enemy.stuckCount >= 3 then
							enemy.basePos =
								ArenaBuilder.sampleSpawn(world.spawnPoints, playerSpots())
							enemy.stuckCount = 0
						end
					else
						enemy.stuckCount = 0
					end
					enemy.lastCheckPos = enemy.basePos
					enemy.lastProgressTime = now
				end
			else
				-- Close enough, or aiming: turn to face the target. Standing still on purpose is not being stuck.
				enemy.lastProgressTime = now
				enemy.lastCheckPos = ePos
				local aimCf = CFrame.lookAt(ePos, targetPos)
				enemy.baseRot = enemy.baseRot:Lerp(aimCf.Rotation, math.min(1, dt * 8.0))
			end
		end

		poseEnemy(enemy, rooted)

		-- Distinct ranged projectile spit vs close-quarters melee lunge + attack animation cue.
		local distToTarget = (enemy.basePos - targetPos).Magnitude
		if enemy.attackKind == "ranged" and distToTarget <= enemy.rangedRange then
			if (now - enemy.lastAttackTime) >= enemy.attackCooldown then
				enemy.lastAttackTime = now
				enemy.model:SetAttribute("AttackKind", "ranged")
				enemy.model:SetAttribute("AttackPulseAt", now)
				local boltOrigin = enemy.weakpoint.Position
				local boltDir = (targetPos - boltOrigin).Unit
				local bolt = makeGlob("EnemyBioBolt", 1.8, enemy.color)
				bolt.Position = boltOrigin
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
					hurtPlayer(targetPlayer, hum, enemy.playerDamage, now, enemy.basePos)
				end
			end
		elseif
			front
			and enemy.front
			and (enemy.basePos - front.part.Position).Magnitude <= front.radius
		then
			ObjectiveRules.hitFront(G, enemy.organDamage)
			destroyEnemyAt(i, true)
			syncAttributes()
		elseif
			world.organPart
			and (enemy.basePos - world.organPart.Position).Magnitude <= ORGAN_RADIUS
		then
			WaveState.damageOrgan(state, enemy.organDamage, enemy.enemyId)
			remotes.OrganHit:FireAllClients(state.stageId)
			destroyEnemyAt(i, true)
			syncAttributes()
		end
	end

	syncAttributes()
end)
