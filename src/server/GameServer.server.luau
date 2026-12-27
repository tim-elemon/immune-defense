--!strict

local Lighting = game:GetService("Lighting")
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
local Assets = ReplicatedStorage:FindFirstChild("Assets")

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
	hpFill: Frame,
	hpBarBg: Frame,
}

type PuddleEntity = {
	part: BasePart,
	center: Vector3,
	radius: number,
	slowFactor: number,
	expiresAt: number,
}

type FxEntity = {
	part: BasePart,
	expiresAt: number,
}

type CoverObstacle = {
	pos: Vector3,
	radius: number,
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
local fxParts: { FxEntity } = {}
local obstacles: { CoverObstacle } = {}
local classPads: { [string]: BasePart } = {}
local state = WaveState.new(1)
local spawnCooldown = 0
local betweenWaveTimer = 0
local deployDebounce = 0
local BETWEEN_WAVE_DELAY = 3.0
local ORGAN_POS = Vector3.new(0, 4.0, 0)
local ORGAN_RADIUS = 7.0
local ARENA_RADIUS = 190
local SPAWN_MIN_R = 115
local SPAWN_MAX_R = 165
local ARENA_SPAWN_POS = Vector3.new(0, 4, 28)
local HUB_CENTER = Vector3.new(0, 0, 310)
local HUB_SPAWN_POS = Vector3.new(0, 4, 326)

local function color3FromRgb(c: { number }): Color3
	return Color3.new(c[1], c[2], c[3])
end

local function makeLabel(
	parent: BasePart,
	text: string,
	offsetY: number,
	width: number?,
	maxDist: number?,
	alwaysOnTop: boolean?
): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width or 170, 28)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = if alwaysOnTop ~= nil then alwaysOnTop else true
	if maxDist then
		gui.MaxDistance = maxDist
	end
	gui.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 12, 16)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	return label
end

-- Compact diegetic health bar above enemies (no text name tags).
local function makeHealthBar(parent: BasePart, offsetY: number): (Frame, Frame)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(88, 12)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 180
	gui.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(24, 14, 18)
	bg.BorderSizePixel = 1
	bg.BorderColor3 = Color3.fromRGB(10, 6, 8)
	bg.Parent = gui

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(80, 224, 108)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	return bg, fill
end

local function updateHealthBar(enemy: EnemyEntity, now: number)
	local ratio = math.clamp(enemy.hp / math.max(1, enemy.maxHp), 0, 1)
	enemy.hpFill.Size = UDim2.fromScale(ratio, 1)
	if enemy.rootUntil > now then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(120, 232, 255)
	elseif enemy.slowUntil > now then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(72, 182, 245)
	elseif ratio > 0.5 then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(80, 224, 108)
	elseif ratio > 0.25 then
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(242, 194, 62)
	else
		enemy.hpFill.BackgroundColor3 = Color3.fromRGB(238, 68, 68)
	end
end

local selectClass: (player: Player, classId: string) -> ()
local deploySquad: (player: Player) -> ()

-- Large enclosed "Pathogenic"-inspired organic chamber with cover pillars + physical Hub pads.
local function buildWorld(): BasePart
	table.clear(obstacles)
	table.clear(classPads)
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

	Lighting.ClockTime = 0
	Lighting.Brightness = 2.2
	Lighting.Ambient = Color3.fromRGB(118, 58, 72)
	Lighting.OutdoorAmbient = Color3.fromRGB(82, 36, 48)
	Lighting.FogColor = Color3.fromRGB(54, 18, 28)
	Lighting.FogStart = 110
	Lighting.FogEnd = 440

	local arena = Instance.new("Folder")
	arena.Name = "ImmuneArena"
	arena.Parent = Workspace

	local floor = Instance.new("Part")
	floor.Name = "ArenaFloor"
	floor.Shape = Enum.PartType.Cylinder
	floor.Size = Vector3.new(2, ARENA_RADIUS * 2, ARENA_RADIUS * 2)
	floor.CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90))
	floor.Anchored = true
	floor.Color = Color3.fromRGB(64, 24, 34)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = arena

	-- 20-segment enclosed curved tissue walls + overhead ribs + solid ceiling (zero sky visible).
	local segs = 20
	local wallWidth = (2 * math.pi * ARENA_RADIUS / segs) + 10
	for i = 0, segs - 1 do
		local theta = (i / segs) * math.pi * 2
		local x = math.cos(theta) * (ARENA_RADIUS - 2)
		local z = math.sin(theta) * (ARENA_RADIUS - 2)
		local wall = Instance.new("Part")
		wall.Name = `MembraneWall_{i}`
		wall.Size = Vector3.new(wallWidth, 88, 10)
		wall.CFrame = CFrame.lookAt(Vector3.new(x, 42, z), Vector3.new(0, 42, 0))
		wall.Anchored = true
		wall.Color = if i % 2 == 0 then Color3.fromRGB(80, 25, 38) else Color3.fromRGB(66, 20, 32)
		wall.Material = Enum.Material.SmoothPlastic
		wall.Parent = arena

		local rib = Instance.new("Part")
		rib.Name = `TissueRib_{i}`
		rib.Size = Vector3.new(8, 94, 16)
		rib.CFrame = CFrame.lookAt(Vector3.new(x * 0.94, 44, z * 0.94), Vector3.new(0, 44, 0))
			* CFrame.Angles(math.rad(-12), 0, 0)
		rib.Anchored = true
		rib.Color = Color3.fromRGB(112, 38, 52)
		rib.Material = Enum.Material.SmoothPlastic
		rib.Parent = arena
	end

	local ceiling = Instance.new("Part")
	ceiling.Name = "ChamberCeiling"
	ceiling.Shape = Enum.PartType.Cylinder
	ceiling.Size = Vector3.new(6, (ARENA_RADIUS + 20) * 2, (ARENA_RADIUS + 20) * 2)
	ceiling.CFrame = CFrame.new(0, 84, 0) * CFrame.Angles(0, 0, math.rad(90))
	ceiling.Anchored = true
	ceiling.Color = Color3.fromRGB(48, 16, 26)
	ceiling.Material = Enum.Material.SmoothPlastic
	ceiling.Parent = arena

	-- Organic interior cover: inner low myocardium ridges, mid tall trabeculae pillars, outer barriers.
	for i = 0, 3 do
		local theta = (i / 4) * math.pi * 2 + math.pi / 4
		local pos = Vector3.new(math.cos(theta) * 48, 3.5, math.sin(theta) * 48)
		local wall = Instance.new("Part")
		wall.Name = `MyocardiumCover_{i}`
		wall.Size = Vector3.new(24, 7, 5)
		wall.CFrame = CFrame.lookAt(pos, Vector3.new(0, 3.5, 0))
		wall.Anchored = true
		wall.Color = Color3.fromRGB(118, 42, 56)
		wall.Material = Enum.Material.SmoothPlastic
		wall.Parent = arena
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 8.5 })
	end

	for i = 0, 5 do
		local theta = (i / 6) * math.pi * 2
		local pos = Vector3.new(math.cos(theta) * 90, 42, math.sin(theta) * 90)
		local pillar = Instance.new("Part")
		pillar.Name = `TrabeculaePillar_{i}`
		pillar.Size = Vector3.new(12, 86, 12)
		pillar.CFrame = CFrame.lookAt(pos, Vector3.new(0, 42, 0))
		pillar.Anchored = true
		pillar.Color = Color3.fromRGB(98, 30, 44)
		pillar.Material = Enum.Material.SmoothPlastic
		pillar.Parent = arena
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(235, 118, 138)
		glow.Brightness = 2.4
		glow.Range = 95
		glow.Parent = pillar
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 9.0 })
	end

	for i = 0, 5 do
		local theta = (i / 6) * math.pi * 2 + math.pi / 6
		local pos = Vector3.new(math.cos(theta) * 134, 4, math.sin(theta) * 134)
		local ridge = Instance.new("Part")
		ridge.Name = `ValveBarrier_{i}`
		ridge.Size = Vector3.new(22, 8, 6)
		ridge.CFrame = CFrame.lookAt(pos, Vector3.new(0, 4, 0))
		ridge.Anchored = true
		ridge.Color = Color3.fromRGB(88, 28, 42)
		ridge.Material = Enum.Material.SmoothPlastic
		ridge.Parent = arena
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 8.0 })
	end

	local heartLight = Instance.new("PointLight")
	heartLight.Color = Color3.fromRGB(255, 185, 195)
	heartLight.Brightness = 4.8
	heartLight.Range = 220

	-- Overhead fill lights scaled for the 380-stud enclosed chamber.
	for i = 0, 3 do
		local theta = (i / 4) * math.pi * 2
		local lamp = Instance.new("Part")
		lamp.Name = `ChamberLight_{i}`
		lamp.Size = Vector3.new(2, 2, 2)
		lamp.Position = Vector3.new(math.cos(theta) * 125, 70, math.sin(theta) * 125)
		lamp.Anchored = true
		lamp.CanCollide = false
		lamp.CanQuery = false
		lamp.Transparency = 1
		lamp.Parent = arena
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(235, 130, 148)
		pl.Brightness = 3.0
		pl.Range = 135
		pl.Parent = lamp
	end

	local pedestal = Instance.new("Part")
	pedestal.Name = "OrganPedestal"
	pedestal.Shape = Enum.PartType.Cylinder
	pedestal.Size = Vector3.new(2.2, 13, 13)
	pedestal.CFrame = CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, math.rad(90))
	pedestal.Anchored = true
	pedestal.Color = Color3.fromRGB(136, 48, 68)
	pedestal.Material = Enum.Material.SmoothPlastic
	pedestal.Parent = arena

	local organ = Instance.new("Part")
	organ.Name = "OrganCore"
	organ.Shape = Enum.PartType.Ball
	organ.Size = Vector3.new(6.8, 8.0, 6.2)
	organ.Position = ORGAN_POS
	organ.Anchored = true
	organ.Color = Color3.fromRGB(218, 56, 82)
	organ.Material = Enum.Material.SmoothPlastic
	organ.Parent = arena
	local organTemplate = Assets and Assets:FindFirstChild("OrganModel")
	if organTemplate and organTemplate:IsA("Model") then
		organ.Transparency = 1
		local visual = organTemplate:Clone()
		visual.Name = "OrganVisual"
		visual:PivotTo(CFrame.new(0, 1.0, 0))
		visual.Parent = arena
	end
	heartLight.Parent = organ
	makeLabel(organ, WaveState.ORGAN_NAME, 8.0, 220)

	-- Enclosed physical Class Hub room with step-on class & DEPLOY pads (no menu!).
	local hubFloor = Instance.new("Part")
	hubFloor.Name = "HubFloor"
	hubFloor.Size = Vector3.new(80, 2, 60)
	hubFloor.Position = HUB_CENTER + Vector3.new(0, -1, 0)
	hubFloor.Anchored = true
	hubFloor.Color = Color3.fromRGB(36, 42, 54)
	hubFloor.Material = Enum.Material.SmoothPlastic
	hubFloor.Parent = arena

	local hubCeil = hubFloor:Clone()
	hubCeil.Name = "HubCeiling"
	hubCeil.Position = HUB_CENTER + Vector3.new(0, 24, 0)
	hubCeil.Color = Color3.fromRGB(24, 28, 38)
	hubCeil.Parent = arena

	local function hubWall(name: string, size: Vector3, offset: Vector3)
		local w = Instance.new("Part")
		w.Name = name
		w.Size = size
		w.Position = HUB_CENTER + offset
		w.Anchored = true
		w.Color = Color3.fromRGB(48, 56, 70)
		w.Material = Enum.Material.SmoothPlastic
		w.Parent = arena
		return w
	end
	hubWall("HubWallN", Vector3.new(80, 26, 2), Vector3.new(0, 12, -30))
	hubWall("HubWallS", Vector3.new(80, 26, 2), Vector3.new(0, 12, 30))
	hubWall("HubWallE", Vector3.new(2, 26, 60), Vector3.new(40, 12, 0))
	hubWall("HubWallW", Vector3.new(2, 26, 60), Vector3.new(-40, 12, 0))

	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Size = Vector3.new(12, 1, 12)
	hubSpawn.Position = Vector3.new(0, 0.5, HUB_SPAWN_POS.Z)
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(92, 114, 142)
	hubSpawn.Parent = arena
	local hubLight = Instance.new("PointLight")
	hubLight.Color = Color3.fromRGB(200, 222, 255)
	hubLight.Brightness = 3.0
	hubLight.Range = 85
	hubLight.Parent = hubSpawn

	local padOffsets = {
		{ def = Classes.ROSTER[1], x = -18, z = -4, color = Color3.fromRGB(64, 178, 220) },
		{ def = Classes.ROSTER[2], x = 0, z = -4, color = Color3.fromRGB(238, 168, 58) },
		{ def = Classes.ROSTER[3], x = 18, z = -4, color = Color3.fromRGB(64, 64, 72) },
	}
	for _, info in padOffsets do
		local def = info.def
		local pad = Instance.new("Part")
		pad.Name = `Pad_{def.id}`
		pad.Size = Vector3.new(12, 1.0, 12)
		pad.Position = HUB_CENTER + Vector3.new(info.x, 0.5, info.z)
		pad.Anchored = true
		pad.Color = info.color
		pad.Material = if def.unlocked then Enum.Material.Neon else Enum.Material.SmoothPlastic
		pad.Transparency = if def.unlocked then 0.25 else 0
		pad.Parent = arena
		local tag = if def.unlocked then def.displayName else `{def.displayName}\n[LOCKED]`
		makeLabel(pad, tag, 4.5, 190, 26, false)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Top
		sg.MaxDistance = 30
		sg.Parent = pad
		local sl = Instance.new("TextLabel")
		sl.Size = UDim2.fromScale(1, 1)
		sl.BackgroundTransparency = 1
		sl.TextColor3 = Color3.new(1, 1, 1)
		sl.TextScaled = true
		sl.Font = Enum.Font.GothamBold
		sl.Text = tag
		sl.Parent = sg
		classPads[def.id] = pad
		if def.unlocked then
			pad.Touched:Connect(function(hit)
				if state.phase ~= "Hub" then
					return
				end
				local plr = Players:GetPlayerFromCharacter(hit.Parent)
				if plr then
					selectClass(plr, def.id)
				end
			end)
		end
	end

	local deployPad = Instance.new("Part")
	deployPad.Name = "Pad_DEPLOY"
	deployPad.Size = Vector3.new(16, 1.2, 10)
	deployPad.Position = HUB_CENTER + Vector3.new(0, 0.6, -20)
	deployPad.Anchored = true
	deployPad.Color = Color3.fromRGB(52, 210, 104)
	deployPad.Material = Enum.Material.Neon
	deployPad.Transparency = 0.2
	deployPad.Parent = arena
	makeLabel(deployPad, "STEP TO DEPLOY", 4.5, 200, 26, false)
	local dsg = Instance.new("SurfaceGui")
	dsg.Face = Enum.NormalId.Top
	dsg.MaxDistance = 30
	dsg.Parent = deployPad
	local dsl = Instance.new("TextLabel")
	dsl.Size = UDim2.fromScale(1, 1)
	dsl.BackgroundTransparency = 1
	dsl.TextColor3 = Color3.new(1, 1, 1)
	dsl.TextScaled = true
	dsl.Font = Enum.Font.GothamBold
	dsl.Text = "DEPLOY"
	dsl.Parent = dsg
	deployPad.Touched:Connect(function(hit)
		if state.phase ~= "Hub" or (time() - deployDebounce) < 1.5 then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			deployDebounce = time()
			deploySquad(plr)
		end
	end)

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
	for _, t in fxParts do
		t.part:Destroy()
	end
	table.clear(fxParts)
end

local function syncAttributes()
	Workspace:SetAttribute("Phase", state.phase)
	Workspace:SetAttribute("WaveIndex", state.waveIndex)
	Workspace:SetAttribute("TotalWaves", state.totalWaves)
	Workspace:SetAttribute("OrganName", WaveState.ORGAN_NAME)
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

local function startWaveIfReady()
	local squad = getConnectedPlayers()
	if #squad == 0 then
		return
	end
	WaveState.startNextWave(state, #squad)
	spawnCooldown = 0.5
	syncAttributes()
end

selectClass = function(player: Player, classId: string)
	local data = playerData[player]
	if not data or state.phase ~= "Hub" or not Classes.isUnlocked(classId) then
		return
	end
	if data.classId == classId then
		return
	end
	data.classId = classId
	local def = Classes.getClass(classId) :: Classes.ClassDef
	data.ammoMode = def.modeOrder[1]
	data.magAmmo = initMagazines(classId)
	data.reloadingUntil = 0
	player:SetAttribute("ClassId", classId)
	syncPlayerAmmo(player, data)
end

deploySquad = function(player: Player)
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
	table.insert(fxParts, { part = part, expiresAt = time() + 0.06 })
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
	part.Transparency = 0.55
	part.Parent = Workspace
	table.insert(fxParts, { part = part, expiresAt = time() + 0.16 })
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
	if def.id == "EColi" then
		body.Size = Vector3.new(2.2, 2.2, 4.4)
		weakOffset = Vector3.new(0, 0.25, -2.1)
		weakSize = Vector3.new(1.45, 1.45, 1.45)
	else
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(3.2, 3.2, 3.2)
		weakOffset = Vector3.new(0, 1.45, 0)
		weakSize = Vector3.new(1.4, 1.4, 1.4)
	end
	body.CFrame = CFrame.lookAt(spawnPos, Vector3.new(ORGAN_POS.X, spawnPos.Y, ORGAN_POS.Z))
	body.Parent = model

	local templateName = if def.id == "EColi" then "EColiModel" else "StaphModel"
	local template = Assets and Assets:FindFirstChild(templateName)
	local visual: Model? = nil
	if template and template:IsA("Model") then
		body.Transparency = 1
		local clone = template:Clone()
		clone.Name = "Visual"
		clone:PivotTo(body.CFrame)
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanQuery = true
				d.CanCollide = false
				d.Anchored = true
			end
		end
		clone.Parent = model
		visual = clone
	end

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

	local hpBarBg, hpFill = makeHealthBar(body, 3.1)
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
		hpFill = hpFill,
		hpBarBg = hpBarBg,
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

local function applyAreaBlast(
	center: Vector3,
	radius: number,
	damage: number,
	color: Color3,
	owner: Player
)
	spawnBlastFx(center, radius, color)
	for i = #enemies, 1, -1 do
		local enemy = enemies[i]
		if (enemy.primary.Position - center).Magnitude <= radius then
			enemy.hp = math.max(0, enemy.hp - damage)
			updateHealthBar(enemy, time())
			if enemy.hp <= 0 then
				destroyEnemyAt(i)
				local data = playerData[owner]
				local cDef = data and Classes.getClass(data.classId)
				if cDef and cDef.killHeal > 0 and owner.Character then
					local hum = owner.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						hum.Health = math.min(hum.MaxHealth, hum.Health + cDef.killHeal)
					end
				end
			end
		end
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
	enemy.hp = math.max(0, enemy.hp - hit.damage)
	updateHealthBar(enemy, now)

	if enemy.hp <= 0 then
		local pos = enemy.primary.Position
		destroyEnemyAt(index)
		local data = playerData[owner]
		if data then
			local cDef = Classes.getClass(data.classId)
			if cDef and cDef.killHeal > 0 and owner.Character then
				local hum = owner.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health = math.min(hum.MaxHealth, hum.Health + cDef.killHeal)
				end
			end
			if data.owned.rapid_phagocytosis then
				data.magAmmo[data.ammoMode] = math.min(
					mode.magSize,
					(data.magAmmo[data.ammoMode] or 0) + CombatMath.AMMO_REFUND
				)
				syncPlayerAmmo(owner, data)
			end
			if not isChain and hit.weakpoint and data.owned.oxidative_burst then
				applyAreaBlast(
					pos,
					CombatMath.OXIDATIVE_RADIUS,
					CombatMath.OXIDATIVE_DAMAGE,
					Color3.fromRGB(255, 190, 64),
					owner
				)
			end
			if not isChain and mode.id == "Phagocyte" and data.owned.phagocytic_chain then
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
	if now < data.reloadingUntil or (data.magAmmo[data.ammoMode] or 0) >= mode.magSize then
		return
	end
	data.reloadingUntil = now + mode.reloadTime
	syncPlayerAmmo(player, data)

	if data.owned.degranulation and player.Character then
		local root = player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			applyAreaBlast(
				root.Position,
				CombatMath.DEGRANULATION_RADIUS,
				CombatMath.DEGRANULATION_DAMAGE,
				Color3.fromRGB(255, 130, 64),
				player
			)
		end
	end
end

local function bindCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.Died:Connect(function()
		local data = playerData[player]
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if data and root and data.owned.apoptosis_bomb then
			applyAreaBlast(
				root.Position,
				CombatMath.APOPTOSIS_RADIUS,
				CombatMath.APOPTOSIS_DAMAGE,
				Color3.fromRGB(255, 84, 64),
				player
			)
		end
	end)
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

	player.CharacterAdded:Connect(function(char)
		bindCharacter(player, char)
		if state.phase == "Wave" or state.phase == "Waiting" then
			task.defer(function()
				char:PivotTo(CFrame.new(ARENA_SPAWN_POS))
			end)
		end
	end)
	if player.Character then
		bindCharacter(player, player.Character)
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
		startWaveIfReady()
	end
end)

remotes.SelectClass.OnServerEvent:Connect(function(player, classId)
	if typeof(classId) == "string" then
		selectClass(player, classId)
	end
end)

remotes.DeployToLevel.OnServerEvent:Connect(function(player)
	deploySquad(player)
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

	local unitDir = dir.Unit
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { char }
	for _, p in puddles do
		table.insert(exclude, p.part)
	end
	for _, t in fxParts do
		table.insert(exclude, t.part)
	end
	rayParams.FilterDescendantsInstances = exclude

	local result = Workspace:Raycast(origin, unitDir * mode.range, rayParams)
	local endPos = if result then result.Position else origin + unitDir * mode.range
	spawnTracer(origin + unitDir * 1.4, endPos, color3FromRgb(mode.color))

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

	for player, data in playerData do
		if data.reloadingUntil > 0 and now >= data.reloadingUntil then
			local mode = Classes.getMode(data.classId, data.ammoMode)
			if mode then
				data.magAmmo[data.ammoMode] = mode.magSize
			end
			data.reloadingUntil = 0
			syncPlayerAmmo(player, data)
		end

		if state.phase == "Wave" then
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
			updateHealthBar(enemy, now)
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
				-- Soft push-out around interior cover obstacles so enemies never clip through walls.
				for _, obs in obstacles do
					local away = Vector3.new(nextPos.X - obs.pos.X, 0, nextPos.Z - obs.pos.Z)
					local d = away.Magnitude
					if d > 0.01 and d < obs.radius then
						nextPos += away.Unit * (obs.radius - d)
					end
				end
				local cf = CFrame.lookAt(nextPos, nextPos + flatOffset.Unit)
				enemy.primary.CFrame = cf
				local vis = enemy.model:FindFirstChild("Visual")
				if vis and vis:IsA("Model") then
					vis:PivotTo(cf)
				end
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
