--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Classes = require(Shared:WaitForChild("Classes"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local WaveState = require(Shared:WaitForChild("WaveState"))

local remotes = Remotes.ensureAll()

type EnemyEntity = {
	model: Model,
	primary: BasePart,
	weakpoint: BasePart,
	enemyId: string,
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
	label: TextLabel,
}

type PuddleEntity = {
	part: BasePart,
	center: Vector3,
	radius: number,
	slowFactor: number,
	expiresAt: number,
}

type TracerEntity = {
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
	offered: { [string]: boolean },
	offeredList: { string },
}

local playerData: { [Player]: PlayerData } = {}
local enemies: { EnemyEntity } = {}
local puddles: { PuddleEntity } = {}
local tracers: { TracerEntity } = {}
local state = WaveState.new(1)
local spawnCooldown = 0
local betweenWaveTimer = 0
local BETWEEN_WAVE_DELAY = 3.0
local ORGAN_POS = Vector3.new(0, 3.5, 0)
local ORGAN_RADIUS = 6.5
local SPAWN_MIN_R = 62
local SPAWN_MAX_R = 86
local ARENA_SPAWN_POS = Vector3.new(0, 4, 24)
local HUB_SPAWN_POS = Vector3.new(0, 4, 260)

local function color3FromRgb(c: { number }): Color3
	return Color3.new(c[1], c[2], c[3])
end

local function makeLabel(parent: BasePart, text: string, offsetY: number, width: number?): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width or 150, 28)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = true
	gui.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	return label
end

-- Untextured open bio-arena (no lanes) + separate class Hub platform.
local function buildWorld(): BasePart
	local old = Workspace:FindFirstChild("ImmuneArena")
	if old then
		old:Destroy()
	end
	local defaultSpawn = Workspace:FindFirstChild("SpawnLocation")
	if defaultSpawn then
		defaultSpawn:Destroy()
	end
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Position = Vector3.new(0, -100, 0)
		baseplate.Transparency = 1
		baseplate.CanCollide = false
	end
	local arena = Instance.new("Folder")
	arena.Name = "ImmuneArena"
	arena.Parent = Workspace

	local floor = Instance.new("Part")
	floor.Name = "ArenaFloor"
	floor.Shape = Enum.PartType.Cylinder
	floor.Size = Vector3.new(2, 200, 200)
	floor.CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90))
	floor.Anchored = true
	floor.Color = Color3.fromRGB(48, 34, 42)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = arena

	local pedestal = Instance.new("Part")
	pedestal.Name = "OrganPedestal"
	pedestal.Shape = Enum.PartType.Cylinder
	pedestal.Size = Vector3.new(2, 11, 11)
	pedestal.CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90))
	pedestal.Anchored = true
	pedestal.Color = Color3.fromRGB(140, 62, 82)
	pedestal.Material = Enum.Material.SmoothPlastic
	pedestal.Parent = arena

	local organ = Instance.new("Part")
	organ.Name = "OrganCore"
	organ.Shape = Enum.PartType.Ball
	organ.Size = Vector3.new(6, 7, 5.5)
	organ.Position = ORGAN_POS
	organ.Anchored = true
	organ.Color = Color3.fromRGB(220, 66, 92)
	organ.Material = Enum.Material.SmoothPlastic
	organ.Parent = arena
	makeLabel(organ, "ORGAN", 5.2)

	-- Class-selection Hub room separated from the arena.
	local hubFloor = Instance.new("Part")
	hubFloor.Name = "HubFloor"
	hubFloor.Size = Vector3.new(64, 2, 48)
	hubFloor.Position = Vector3.new(0, -1, HUB_SPAWN_POS.Z)
	hubFloor.Anchored = true
	hubFloor.Color = Color3.fromRGB(36, 42, 54)
	hubFloor.Material = Enum.Material.SmoothPlastic
	hubFloor.Parent = arena

	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Size = Vector3.new(12, 1, 12)
	hubSpawn.Position = Vector3.new(0, 0.5, HUB_SPAWN_POS.Z)
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(110, 130, 160)
	hubSpawn.Parent = arena
	makeLabel(hubSpawn, "CLASS HUB", 4)

	local backSign = Instance.new("Part")
	backSign.Name = "HubBanner"
	backSign.Size = Vector3.new(26, 6, 1)
	backSign.Position = Vector3.new(0, 6, HUB_SPAWN_POS.Z - 20)
	backSign.Anchored = true
	backSign.Color = Color3.fromRGB(58, 70, 92)
	backSign.Material = Enum.Material.SmoothPlastic
	backSign.Parent = arena
	makeLabel(backSign, "IMMUNE DEFENSE — SELECT CLASS", 0, 260)

	return organ
end

local organPart = buildWorld()

local function clearEntities()
	for _, e in enemies do
		e.model:Destroy()
	end
	table.clear(enemies)
	for _, p in puddles do
		p.part:Destroy()
	end
	table.clear(puddles)
	for _, t in tracers do
		t.part:Destroy()
	end
	table.clear(tracers)
end

local function syncAttributes()
	Workspace:SetAttribute("Phase", state.phase)
	Workspace:SetAttribute("WaveIndex", state.waveIndex)
	Workspace:SetAttribute("TotalWaves", state.totalWaves)
	Workspace:SetAttribute("OrganHp", math.floor(state.organHp))
	Workspace:SetAttribute("OrganMaxHp", state.organMaxHp)
	Workspace:SetAttribute("ActiveEnemies", state.activeEnemies)
	Workspace:SetAttribute("RemainingSpawns", #state.remainingSpawns)
	Workspace:SetAttribute("AdaptationTimer", math.ceil(state.adaptationTimer))
end

local function syncPlayerAmmo(player: Player, data: PlayerData)
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	player:SetAttribute("AmmoMode", data.ammoMode)
	player:SetAttribute("Ammo", data.magAmmo[data.ammoMode] or mode.magSize)
	player:SetAttribute("MaxAmmo", mode.magSize)
	player:SetAttribute("Reloading", time() < data.reloadingUntil)
end

local function getConnectedPlayers(): { Player }
	local list: { Player } = {}
	for player in playerData do
		if player.Parent == Players then
			table.insert(list, player)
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

local function teleportSquad(targetPos: Vector3)
	local squad = getConnectedPlayers()
	for i, player in squad do
		local char = player.Character
		if char then
			local spread = Vector3.new(((i - 1) - (#squad - 1) / 2) * 5, 0, 0)
			char:PivotTo(CFrame.new(targetPos + spread))
			local hum = char:FindFirstChildOfClass("Humanoid")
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
	local names: { string } = {}
	for id, has in data.owned do
		if has then
			local def = Adaptations.getById(id)
			table.insert(names, if def then def.name else id)
		end
	end
	table.sort(names)
	player:SetAttribute("OwnedAdaptations", table.concat(names, ", "))
end

local function offerAdaptationsToAll()
	for _, player in getConnectedPlayers() do
		local data = playerData[player]
		local picks = Adaptations.pickThree(data.owned)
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

local function startWaveIfReady()
	local squad = getConnectedPlayers()
	if #squad == 0 then
		return
	end
	WaveState.startNextWave(state, #squad)
	spawnCooldown = 0.5
	syncAttributes()
end

local function spawnTracer(a: Vector3, b: Vector3, color: Color3)
	local dist = (b - a).Magnitude
	if dist < 0.1 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Tracer"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.15
	part.Size = Vector3.new(0.14, 0.14, dist)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part.Parent = Workspace
	table.insert(tracers, { part = part, expiresAt = time() + 0.06 })
end

local function destroyEnemyAt(index: number)
	local enemy = enemies[index]
	table.remove(enemies, index)
	enemy.model:Destroy()
	WaveState.onEnemyRemoved(state, getConnectedIds())
	if state.phase == "Adaptation" then
		offerAdaptationsToAll()
	elseif state.phase == "Waiting" then
		betweenWaveTimer = BETWEEN_WAVE_DELAY
	end
	syncAttributes()
end

local function spawnEnemy(enemyId: string)
	local def = WaveState.ENEMIES[enemyId]
	if not def then
		return
	end
	local sx, sz =
		CombatMath.sampleSpawnRing(math.random(), math.random(), SPAWN_MIN_R, SPAWN_MAX_R)
	local spawnPos = Vector3.new(sx, 2.2, sz)

	local model = Instance.new("Model")
	model.Name = def.id

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color3FromRgb(def.color)
	local weakOffset: Vector3
	local weakSize: Vector3
	if def.id == "Bacterium" then
		body.Size = Vector3.new(2.4, 2.4, 4.4)
		weakOffset = Vector3.new(0, 0.25, -2.1)
		weakSize = Vector3.new(1.5, 1.5, 1.5)
	else
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(2.4, 2.4, 2.4)
		weakOffset = Vector3.new(0, 1.15, 0)
		weakSize = Vector3.new(1.25, 1.25, 1.25)
	end
	body.CFrame = CFrame.lookAt(spawnPos, Vector3.new(ORGAN_POS.X, spawnPos.Y, ORGAN_POS.Z))
	body.Parent = model

	-- High-contrast weakpoint core rewards precision aiming (2x damage + audio ping).
	local weakpoint = Instance.new("Part")
	weakpoint.Name = "Weakpoint"
	weakpoint.Shape = Enum.PartType.Ball
	weakpoint.Size = weakSize
	weakpoint.Anchored = true
	weakpoint.CanCollide = false
	weakpoint.Material = Enum.Material.Neon
	weakpoint.Color = Color3.fromRGB(255, 224, 96)
	weakpoint.CFrame = body.CFrame * CFrame.new(weakOffset)
	weakpoint.Parent = model
	weakpoint:SetAttribute("OffsetX", weakOffset.X)
	weakpoint:SetAttribute("OffsetY", weakOffset.Y)
	weakpoint:SetAttribute("OffsetZ", weakOffset.Z)

	model.PrimaryPart = body
	model:SetAttribute("IsEnemy", true)
	model.Parent = Workspace

	local label = makeLabel(body, `{def.label} ({def.hp})`, 2.8)
	table.insert(enemies, {
		model = model,
		primary = body,
		weakpoint = weakpoint,
		enemyId = def.id,
		hp = def.hp,
		maxHp = def.hp,
		baseSpeed = def.speed,
		organDamage = def.organDamage,
		playerDamage = def.playerDamage,
		attackCooldown = def.attackCooldown,
		lastAttackTime = 0,
		slowUntil = 0,
		slowFactor = 1,
		rootUntil = 0,
		label = label,
	})
end

local function spawnPuddle(center: Vector3, radius: number, slowFactor: number, duration: number)
	local part = Instance.new("Part")
	part.Name = "MucusTrap"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.3, radius * 2, radius * 2)
	part.CFrame = CFrame.new(center.X, 0.2, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 0.45
	part.Color = Color3.fromRGB(70, 200, 240)
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = Workspace
	table.insert(puddles, {
		part = part,
		center = Vector3.new(center.X, 0, center.Z),
		radius = radius,
		slowFactor = slowFactor,
		expiresAt = time() + duration,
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
	enemy.hp = math.max(0, enemy.hp - hit.damage)
	local status = if enemy.rootUntil > now
		then " [PIN]"
		elseif enemy.slowUntil > now then " [SLOW]"
		else ""
	local def = WaveState.ENEMIES[enemy.enemyId]
	enemy.label.Text = `{def.label} ({math.ceil(enemy.hp)}){status}`

	if enemy.hp <= 0 then
		local pos = enemy.primary.Position
		destroyEnemyAt(index)
		local data = playerData[owner]
		if data and not isChain and mode.id == "Phagocyte" and data.owned.phagocytic_chain then
			local spawned = 0
			for ci = #enemies, 1, -1 do
				local other = enemies[ci]
				if (other.primary.Position - pos).Magnitude <= 28 then
					spawnTracer(pos, other.primary.Position, color3FromRgb(mode.color))
					local cHit = CombatMath.resolveHit(mode, data.owned, {
						kind = "enemy",
						slowed = other.slowUntil > now,
					})
					cHit.damage = math.floor(cHit.damage * 0.65)
					applyEnemyDamage(ci, cHit, owner, mode, true, now)
					spawned += 1
					if spawned >= CombatMath.CHAIN_COUNT then
						break
					end
				end
			end
		end
		return true
	end
	return false
end

local function triggerGolgiPulse(player: Player, data: PlayerData, fromModeId: string, now: number)
	if not CombatMath.canFireSwitchPulse(data.owned, data.lastGolgiTime, now) then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local fromMode = Classes.getMode(data.classId, fromModeId)
	if not root or not fromMode then
		return
	end
	data.lastGolgiTime = now
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		if (enemy.primary.Position - root.Position).Magnitude <= 16 then
			local hit = CombatMath.resolveHit(fromMode, data.owned, {
				kind = "enemy",
				slowed = enemy.slowUntil > now,
			})
			if hit.damage > 0 or hit.slowDuration > 0 then
				applyEnemyDamage(i, hit, player, fromMode, true, now)
			end
		end
	end
end

local function beginReload(player: Player, data: PlayerData)
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	local now = time()
	if now < data.reloadingUntil then
		return
	end
	if (data.magAmmo[data.ammoMode] or 0) >= mode.magSize then
		return
	end
	data.reloadingUntil = now + mode.reloadTime
	syncPlayerAmmo(player, data)
end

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
		offered = {},
		offeredList = {},
	}
	playerData[player] = data
	player:SetAttribute("ClassId", data.classId)
	syncPlayerAmmo(player, data)
	updateOwnedAttribute(player, data)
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
		startWaveIfReady()
	end
end)

remotes.SelectClass.OnServerEvent:Connect(function(player, classId)
	local data = playerData[player]
	if not data or state.phase ~= "Hub" or typeof(classId) ~= "string" then
		return
	end
	if not Classes.isUnlocked(classId) then
		return
	end
	data.classId = classId
	local def = Classes.getClass(classId) :: Classes.ClassDef
	data.ammoMode = def.modeOrder[1]
	data.magAmmo = initMagazines(classId)
	data.reloadingUntil = 0
	player:SetAttribute("ClassId", classId)
	syncPlayerAmmo(player, data)
end)

remotes.DeployToLevel.OnServerEvent:Connect(function(player)
	if not playerData[player] or state.phase ~= "Hub" then
		return
	end
	clearEntities()
	for _, p in getConnectedPlayers() do
		local d = playerData[p]
		d.owned = {}
		d.offered = {}
		d.offeredList = {}
		d.magAmmo = initMagazines(d.classId)
		d.reloadingUntil = 0
		updateOwnedAttribute(p, d)
		syncPlayerAmmo(p, d)
	end
	teleportSquad(ARENA_SPAWN_POS)
	startWaveIfReady()
end)

remotes.ReturnToHub.OnServerEvent:Connect(function(player)
	if not playerData[player] then
		return
	end
	if state.phase ~= "Victory" and state.phase ~= "Defeat" then
		return
	end
	clearEntities()
	WaveState.resetToHub(state, #getConnectedPlayers())
	teleportSquad(HUB_SPAWN_POS)
	syncAttributes()
end)

remotes.SwitchAmmo.OnServerEvent:Connect(function(player, deltaOrMode)
	local data = playerData[player]
	if not data then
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
		triggerGolgiPulse(player, data, prev, time())
	end
end)

remotes.Reload.OnServerEvent:Connect(function(player)
	local data = playerData[player]
	if data then
		beginReload(player, data)
	end
end)

remotes.FireShot.OnServerEvent:Connect(function(player, origin, dir)
	local data = playerData[player]
	if not data or (state.phase ~= "Wave" and state.phase ~= "Waiting") then
		return
	end
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then
		return
	end
	local mode = Classes.getMode(data.classId, data.ammoMode)
	if not mode then
		return
	end
	local now = time()
	if now < data.reloadingUntil or (now - data.lastFireTime) < mode.fireCooldown then
		return
	end
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head or (origin - head.Position).Magnitude > 14 then
		return
	end
	local ammo = data.magAmmo[data.ammoMode] or mode.magSize
	if ammo <= 0 then
		beginReload(player, data)
		return
	end

	data.lastFireTime = now
	data.magAmmo[data.ammoMode] = ammo - 1
	syncPlayerAmmo(player, data)
	if ammo - 1 <= 0 then
		beginReload(player, data)
	end

	-- Crisp hitscan raycast (Modern Warfare responsiveness) + short neon tracer streak.
	local unitDir = dir.Unit
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { char }
	for _, p in puddles do
		table.insert(exclude, p.part)
	end
	for _, t in tracers do
		table.insert(exclude, t.part)
	end
	rayParams.FilterDescendantsInstances = exclude

	local result = Workspace:Raycast(origin, unitDir * mode.range, rayParams)
	local endPos = if result then result.Position else origin + unitDir * mode.range
	local muzzleOffset = origin + unitDir * 1.4
	spawnTracer(muzzleOffset, endPos, color3FromRgb(mode.color))

	if not result or not result.Instance then
		return
	end

	local hitInst = result.Instance
	local hitModel = hitInst:FindFirstAncestorOfClass("Model")
	if mode.id == "Repair" then
		if hitModel then
			local targetPlayer = Players:GetPlayerFromCharacter(hitModel)
			if targetPlayer and targetPlayer ~= player then
				local hum = hitModel:FindFirstChildOfClass("Humanoid")
				if hum then
					local hit = CombatMath.resolveHit(mode, data.owned, { kind = "ally" })
					hum.Health = math.min(hum.MaxHealth, hum.Health + hit.heal)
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
				weakpoint = isWeak,
			})
			local killed = false
			if hit.splashRadius > 0 then
				for si = #enemies, 1, -1 do
					local other = enemies[si]
					if (other.primary.Position - hitPos).Magnitude <= hit.splashRadius then
						local sHit = CombatMath.resolveHit(mode, data.owned, {
							kind = "enemy",
							slowed = other.slowUntil > now,
							weakpoint = (si == ei) and isWeak,
						})
						if si ~= ei then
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
		startWaveIfReady()
	end
	syncAttributes()
end)

RunService.Heartbeat:Connect(function(dt)
	local now = time()

	-- Finish reloads when reload timer expires.
	for player, data in playerData do
		if data.reloadingUntil > 0 and now >= data.reloadingUntil then
			local mode = Classes.getMode(data.classId, data.ammoMode)
			if mode then
				data.magAmmo[data.ammoMode] = mode.magSize
			end
			data.reloadingUntil = 0
			syncPlayerAmmo(player, data)
		end
	end

	-- Expire tracers & puddles.
	for i = #tracers, 1, -1 do
		if now >= tracers[i].expiresAt then
			tracers[i].part:Destroy()
			table.remove(tracers, i)
		end
	end
	for i = #puddles, 1, -1 do
		if now >= puddles[i].expiresAt then
			puddles[i].part:Destroy()
			table.remove(puddles, i)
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
			startWaveIfReady()
		end
	end

	-- Gather alive player positions for close-range aggro.
	local squad = getConnectedPlayers()
	local aliveCoords: { { x: number, z: number } } = {}
	local alivePlayers: { Player } = {}
	for _, p in squad do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			table.insert(aliveCoords, { x = root.Position.X, z = root.Position.Z })
			table.insert(alivePlayers, p)
		end
	end

	-- Advance enemies directly toward Organ, or aggro nearest close-range player.
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		local ePos = enemy.primary.Position
		local targetKind, targetIdx =
			CombatMath.pickEnemyTarget(ePos.X, ePos.Z, aliveCoords, CombatMath.AGGRO_RANGE)
		local targetPos = organPart.Position
		local targetPlayer: Player? = nil
		if targetKind == "player" and targetIdx then
			targetPlayer = alivePlayers[targetIdx]
			local root = targetPlayer.Character
				and targetPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				targetPos = root.Position
			end
		end

		if enemy.rootUntil <= now then
			local speed = enemy.baseSpeed
			if enemy.slowUntil > now then
				speed *= enemy.slowFactor
			else
				enemy.slowFactor = 1
			end
			for _, puddle in puddles do
				if
					Vector2.new(ePos.X - puddle.center.X, ePos.Z - puddle.center.Z).Magnitude
					<= puddle.radius
				then
					speed *= puddle.slowFactor
					break
				end
			end
			local flatOffset = Vector3.new(targetPos.X - ePos.X, 0, targetPos.Z - ePos.Z)
			if flatOffset.Magnitude > 3.2 then
				local nextPos = ePos + flatOffset.Unit * speed * dt
				local cf = CFrame.lookAt(nextPos, nextPos + flatOffset.Unit)
				enemy.primary.CFrame = cf
				local ox = (enemy.weakpoint:GetAttribute("OffsetX") or 0) :: number
				local oy = (enemy.weakpoint:GetAttribute("OffsetY") or 0) :: number
				local oz = (enemy.weakpoint:GetAttribute("OffsetZ") or 0) :: number
				enemy.weakpoint.CFrame = cf * CFrame.new(ox, oy, oz)
			end
		end

		if targetKind == "player" and targetPlayer and targetPlayer.Character then
			local root = targetPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
			if root and hum and (enemy.primary.Position - root.Position).Magnitude <= 5.2 then
				if (now - enemy.lastAttackTime) >= enemy.attackCooldown then
					enemy.lastAttackTime = now
					hum:TakeDamage(enemy.playerDamage)
				end
			end
		elseif (enemy.primary.Position - organPart.Position).Magnitude <= ORGAN_RADIUS then
			WaveState.damageOrgan(state, enemy.organDamage)
			destroyEnemyAt(i)
			syncAttributes()
		end
	end

	syncAttributes()
end)

syncAttributes()
