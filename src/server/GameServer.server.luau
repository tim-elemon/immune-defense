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
	enemyId: string,
	hp: number,
	maxHp: number,
	baseSpeed: number,
	organDamage: number,
	lane: { Vector3 },
	waypointIndex: number,
	slowUntil: number,
	slowFactor: number,
	rootUntil: number,
	label: TextLabel,
}

type ProjectileEntity = {
	part: BasePart,
	owner: Player,
	mode: Classes.AmmoMode,
	position: Vector3,
	velocity: Vector3,
	radius: number,
	bornAt: number,
	maxLife: number,
	isChain: boolean,
}

type PuddleEntity = {
	part: BasePart,
	center: Vector3,
	radius: number,
	slowFactor: number,
	expiresAt: number,
}

type PlayerData = {
	classId: string,
	ammoMode: string,
	owned: { [string]: boolean },
	lastFireTime: number,
	lastGolgiTime: number?,
	offered: { [string]: boolean },
	offeredList: { string },
}

local playerData: { [Player]: PlayerData } = {}
local enemies: { EnemyEntity } = {}
local projectiles: { ProjectileEntity } = {}
local puddles: { PuddleEntity } = {}
local state = WaveState.new(1)
local spawnCooldown = 0
local betweenWaveTimer = 0
local BETWEEN_WAVE_DELAY = 3.0
local ORGAN_POS = Vector3.new(0, 3.5, 0)
local ORGAN_RADIUS = 6.5
local LANES: { { Vector3 } } = {
	{ Vector3.new(0, 2, -90), Vector3.new(0, 2, -45), Vector3.new(0, 2, 0) },
	{ Vector3.new(-68, 2, -70), Vector3.new(-32, 2, -32), Vector3.new(0, 2, 0) },
	{ Vector3.new(68, 2, -70), Vector3.new(32, 2, -32), Vector3.new(0, 2, 0) },
}
local nextLane = 1

local function color3FromRgb(c: { number }): Color3
	return Color3.new(c[1], c[2], c[3])
end

local function makeLabel(parent: BasePart, text: string, offsetY: number): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(140, 28)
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

-- Simple untextured arena blockout (labeled Parts) built once if missing.
local function ensureArena(): BasePart
	local existing = Workspace:FindFirstChild("ImmuneArena")
	if existing then
		local existingOrgan = existing:FindFirstChild("OrganCore")
		if existingOrgan and existingOrgan:IsA("BasePart") then
			return existingOrgan
		end
	end

	local arena = Instance.new("Folder")
	arena.Name = "ImmuneArena"
	arena.Parent = Workspace

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Size = Vector3.new(180, 2, 160)
	floor.Position = Vector3.new(0, -1, -30)
	floor.Anchored = true
	floor.Color = Color3.fromRGB(48, 34, 42)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = arena

	for i, lane in LANES do
		for j = 1, #lane - 1 do
			local a = lane[j]
			local b = lane[j + 1]
			local segLen = (b - a).Magnitude
			local strip = Instance.new("Part")
			strip.Name = `Lane{i}_Seg{j}`
			strip.Size = Vector3.new(10, 0.3, segLen)
			strip.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -1.85, 0)
			strip.Anchored = true
			strip.Color = Color3.fromRGB(92, 52, 68)
			strip.Material = Enum.Material.SmoothPlastic
			strip.Parent = arena
		end
		local marker = Instance.new("Part")
		marker.Name = `Spawn{i}`
		marker.Size = Vector3.new(10, 1, 10)
		marker.Position = lane[1] - Vector3.new(0, 1.5, 0)
		marker.Anchored = true
		marker.Color = Color3.fromRGB(115, 42, 130)
		marker.Material = Enum.Material.SmoothPlastic
		marker.Parent = arena
		makeLabel(marker, `SPAWN / LANE {i}`, 3)
	end

	local pedestal = Instance.new("Part")
	pedestal.Name = "OrganPedestal"
	pedestal.Shape = Enum.PartType.Cylinder
	pedestal.Size = Vector3.new(2, 10, 10)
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
	makeLabel(organ, "ORGAN", 5)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SquadSpawn"
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Position = Vector3.new(0, 0.5, 22)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(185, 195, 210)
	spawn.Parent = arena
	makeLabel(spawn, "SQUAD SPAWN", 3)

	return organ
end

local organPart = ensureArena()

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
	local lane = LANES[nextLane]
	nextLane = (nextLane % #LANES) + 1

	local model = Instance.new("Model")
	model.Name = def.id

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color3FromRgb(def.color)
	if def.id == "Bacterium" then
		body.Shape = Enum.PartType.Cylinder
		body.Size = Vector3.new(4.2, 2.2, 2.2)
	else
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(2.2, 2.2, 2.2)
	end
	body.Position = lane[1]
	body.Parent = model
	model.PrimaryPart = body
	model.Parent = Workspace

	local label = makeLabel(body, `{def.label} ({def.hp})`, 2.6)
	table.insert(enemies, {
		model = model,
		primary = body,
		enemyId = def.id,
		hp = def.hp,
		maxHp = def.hp,
		baseSpeed = def.speed,
		organDamage = def.organDamage,
		lane = lane,
		waypointIndex = 2,
		slowUntil = 0,
		slowFactor = 1,
		rootUntil = 0,
		label = label,
	})
end

local function spawnProjectile(
	owner: Player,
	mode: Classes.AmmoMode,
	origin: Vector3,
	direction: Vector3,
	isChain: boolean
)
	local part = Instance.new("Part")
	part.Name = `Glob_{mode.id}`
	part.Shape = Enum.PartType.Ball
	part.Size = if isChain then Vector3.new(0.8, 0.8, 0.8) else Vector3.new(1.2, 1.2, 1.2)
	part.Position = origin
	part.Anchored = true
	part.CanCollide = false
	part.Material = Enum.Material.Neon
	part.Color = color3FromRgb(mode.color)
	part.Parent = Workspace

	local speed = if isChain then mode.speed * 0.9 else mode.speed
	table.insert(projectiles, {
		part = part,
		owner = owner,
		mode = mode,
		position = origin,
		velocity = direction.Unit * speed,
		radius = if isChain then 1.8 else 2.2,
		bornAt = time(),
		maxLife = 2.5,
		isChain = isChain,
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

local function applyEnemyDamage(
	index: number,
	hit: CombatMath.HitResult,
	owner: Player,
	mode: Classes.AmmoMode,
	isChain: boolean,
	now: number
)
	local enemy = enemies[index]
	if not enemy then
		return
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
			for _, other in enemies do
				local delta = other.primary.Position - pos
				if delta.Magnitude > 0.1 and delta.Magnitude <= 28 then
					spawnProjectile(owner, mode, pos, delta.Unit, true)
					spawned += 1
					if spawned >= CombatMath.CHAIN_COUNT then
						break
					end
				end
			end
		end
	end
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
		if (enemy.primary.Position - root.Position).Magnitude <= 14 then
			local hit = CombatMath.resolveHit(fromMode, data.owned, {
				kind = "enemy",
				slowed = enemy.slowUntil > now,
			})
			if hit.damage > 0 or hit.slowDuration > 0 then
				applyEnemyDamage(i, hit, player, fromMode, true, now)
			end
		end
	end
	if fromMode.id == "Repair" then
		for _, other in getConnectedPlayers() do
			if other ~= player and other.Character then
				local oRoot = other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = other.Character:FindFirstChildOfClass("Humanoid")
				if oRoot and hum and (oRoot.Position - root.Position).Magnitude <= 14 then
					hum.Health = math.min(hum.MaxHealth, hum.Health + fromMode.heal)
				end
			end
		end
	end
end

local function onPlayerReady(player: Player)
	if playerData[player] then
		return
	end
	local data: PlayerData = {
		classId = Classes.MACROPHAGE.id,
		ammoMode = Classes.MACROPHAGE.modeOrder[1],
		owned = {},
		lastFireTime = 0,
		lastGolgiTime = nil,
		offered = {},
		offeredList = {},
	}
	playerData[player] = data
	player:SetAttribute("ClassId", data.classId)
	player:SetAttribute("AmmoMode", data.ammoMode)
	updateOwnedAttribute(player, data)

	if state.phase == "Waiting" and state.waveIndex == 0 then
		startWaveIfReady()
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
	if state.phase == "Adaptation" then
		if WaveState.recordPick(state, player.UserId) then
			startWaveIfReady()
		end
	end
end)

remotes.SwitchAmmo.OnServerEvent:Connect(function(player, deltaOrMode)
	local data = playerData[player]
	if not data then
		return
	end
	local prev = data.ammoMode
	local nextMode = prev
	if typeof(deltaOrMode) == "number" then
		local step = if deltaOrMode >= 0 then 1 else -1
		nextMode = Classes.cycleMode(data.classId, prev, step)
	elseif typeof(deltaOrMode) == "string" and Classes.isValidMode(data.classId, deltaOrMode) then
		nextMode = deltaOrMode
	end
	if nextMode ~= prev then
		data.ammoMode = nextMode
		player:SetAttribute("AmmoMode", nextMode)
		triggerGolgiPulse(player, data, prev, time())
	end
end)

remotes.FireShot.OnServerEvent:Connect(function(player, origin, dir)
	local data = playerData[player]
	if not data or state.phase ~= "Wave" then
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
	if (now - data.lastFireTime) < mode.fireCooldown then
		return
	end
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head or (origin - head.Position).Magnitude > 14 then
		return
	end
	data.lastFireTime = now
	spawnProjectile(player, mode, origin, dir, false)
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
					local autoId = data.offeredList[1]
					data.owned[autoId] = true
					data.offered = {}
					data.offeredList = {}
					updateOwnedAttribute(player, data)
					WaveState.recordPick(state, player.UserId)
				end
			end
			startWaveIfReady()
		end
	end

	-- Expire slow puddles.
	for i = #puddles, 1, -1 do
		if now >= puddles[i].expiresAt then
			puddles[i].part:Destroy()
			table.remove(puddles, i)
		end
	end

	-- Advance enemies along lane waypoints toward the Organ.
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		local target = enemy.lane[enemy.waypointIndex] or organPart.Position
		if enemy.rootUntil <= now then
			local speed = enemy.baseSpeed
			if enemy.slowUntil > now then
				speed *= enemy.slowFactor
			else
				enemy.slowFactor = 1
			end
			for _, puddle in puddles do
				local pPos = enemy.primary.Position
				local flatDist =
					Vector2.new(pPos.X - puddle.center.X, pPos.Z - puddle.center.Z).Magnitude
				if flatDist <= puddle.radius then
					speed *= puddle.slowFactor
					break
				end
			end
			local offset = target - enemy.primary.Position
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			if flatOffset.Magnitude <= 2.0 then
				if enemy.waypointIndex < #enemy.lane then
					enemy.waypointIndex += 1
				end
			else
				local step = flatOffset.Unit * speed * dt
				local nextPos = enemy.primary.Position + step
				enemy.primary.CFrame = CFrame.lookAt(nextPos, nextPos + flatOffset.Unit)
			end
		end

		if (enemy.primary.Position - organPart.Position).Magnitude <= ORGAN_RADIUS then
			WaveState.damageOrgan(state, enemy.organDamage)
			destroyEnemyAt(i)
			syncAttributes()
		end
	end

	-- Advance projectiles and resolve hits via CombatMath.
	for i = #projectiles, 1, -1 do
		local proj = projectiles[i]
		local removeProj = false
		if (now - proj.bornAt) >= proj.maxLife then
			removeProj = true
		else
			proj.position += proj.velocity * dt
			proj.part.Position = proj.position

			local ownerData = playerData[proj.owner]
			local owned = if ownerData then ownerData.owned else {}

			if proj.mode.id == "Repair" then
				for _, ally in getConnectedPlayers() do
					if ally ~= proj.owner and ally.Character then
						local aRoot = ally.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						local hum = ally.Character:FindFirstChildOfClass("Humanoid")
						if aRoot and hum and (aRoot.Position - proj.position).Magnitude <= 3.5 then
							local hit = CombatMath.resolveHit(proj.mode, owned, { kind = "ally" })
							hum.Health = math.min(hum.MaxHealth, hum.Health + hit.heal)
							if hit.triageHeal > 0 then
								for _, other in getConnectedPlayers() do
									if other ~= ally and other.Character then
										local oRoot = other.Character:FindFirstChild(
											"HumanoidRootPart"
										) :: BasePart?
										local oHum =
											other.Character:FindFirstChildOfClass("Humanoid")
										if
											oRoot
											and oHum
											and (oRoot.Position - aRoot.Position).Magnitude
												<= 14
										then
											oHum.Health = math.min(
												oHum.MaxHealth,
												oHum.Health + hit.triageHeal
											)
										end
									end
								end
							end
							removeProj = true
							break
						end
					end
				end
			else
				for ei = #enemies, 1, -1 do
					local enemy = enemies[ei]
					if (enemy.primary.Position - proj.position).Magnitude <= proj.radius + 1.5 then
						local hitPos = enemy.primary.Position
						local hit = CombatMath.resolveHit(proj.mode, owned, {
							kind = "enemy",
							slowed = enemy.slowUntil > now,
						})
						if hit.splashRadius > 0 then
							for si = #enemies, 1, -1 do
								local other = enemies[si]
								if
									(other.primary.Position - hitPos).Magnitude <= hit.splashRadius
								then
									local sHit = CombatMath.resolveHit(proj.mode, owned, {
										kind = "enemy",
										slowed = other.slowUntil > now,
									})
									-- Sticky Pseudopods pins only the primary enemy hit.
									if si ~= ei then
										sHit.rootDuration = 0
									end
									applyEnemyDamage(
										si,
										sHit,
										proj.owner,
										proj.mode,
										proj.isChain,
										now
									)
								end
							end
						else
							applyEnemyDamage(ei, hit, proj.owner, proj.mode, proj.isChain, now)
						end
						if hit.puddleDuration > 0 then
							spawnPuddle(
								hitPos,
								proj.mode.splashRadius,
								proj.mode.slowFactor,
								hit.puddleDuration
							)
						end
						removeProj = true
						break
					end
				end
			end
		end

		if removeProj then
			proj.part:Destroy()
			table.remove(projectiles, i)
		end
	end

	syncAttributes()
end)

syncAttributes()
