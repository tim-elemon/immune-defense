--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Stages = require(Shared:WaitForChild("Stages"))

export type CoverObstacle = {
	pos: Vector3,
	radius: number,
}

export type BuildCallbacks = {
	onSelectClass: (player: Player, classId: string) -> (),
	onSelectStage: (player: Player, stageId: string) -> (),
	onDeploy: (player: Player) -> (),
	onEnterLab: (player: Player) -> (),
	onReturnHub: (player: Player) -> (),
	isHubPhase: () -> boolean,
}

export type BuiltWorld = {
	organPart: BasePart,
	obstacles: { CoverObstacle },
	hubCenter: Vector3,
	hubSpawnPos: Vector3,
	arenaSpawnPos: Vector3,
	labCenter: Vector3,
	labSpawnPos: Vector3,
	allyDummy: Model?,
	stagePads: { [string]: BasePart },
}

local ArenaBuilder = {}

local HUB_CENTER = Vector3.new(0, 0, 380)
local HUB_SPAWN_POS = Vector3.new(0, 4, 398)
local LAB_CENTER = Vector3.new(420, 0, 380)
local LAB_SPAWN_POS = Vector3.new(420, 4, 415)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

function ArenaBuilder.makeLabel(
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

local function tuneBloom()
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.16
		bloom.Threshold = 1.85
		bloom.Size = 14
	end
	Lighting.ExposureCompensation = -0.35
end

local function addPadSurfaceText(pad: BasePart, text: string, maxDist: number)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.MaxDistance = maxDist
	sg.Parent = pad
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextScaled = true
	lbl.Font = Enum.Font.GothamBold
	lbl.Rotation = 90
	lbl.Text = text
	lbl.Parent = sg
end

local function placeOrganObjective(
	arena: Folder,
	assets: Instance?,
	stage: Stages.StageDef,
	pos: Vector3,
	pedColor: Color3,
	coreColor: Color3,
	lightColor: Color3
): BasePart
	local ped = Instance.new("Part")
	ped.Name = "OrganPedestal"
	ped.Shape = Enum.PartType.Cylinder
	ped.Size = Vector3.new(2.2, 13, 13)
	ped.CFrame = CFrame.new(pos.X, 1.1, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	ped.Anchored = true
	ped.Color = pedColor
	ped.Material = Enum.Material.SmoothPlastic
	ped.Parent = arena

	local organ = Instance.new("Part")
	organ.Name = "OrganCore"
	organ.Shape = Enum.PartType.Ball
	organ.Size = Vector3.new(6.8, 8.0, 6.2)
	organ.Position = pos
	organ.Anchored = true
	organ.Color = coreColor
	organ.Material = Enum.Material.SmoothPlastic
	organ.Parent = arena

	if stage.id == "heart" then
		local organTpl = assets and assets:FindFirstChild("OrganModel")
		if organTpl and organTpl:IsA("Model") then
			organ.Transparency = 1
			local visual = organTpl:Clone()
			visual.Name = "OrganVisual"
			visual:PivotTo(CFrame.new(pos.X, 1.0, pos.Z))
			visual.Parent = arena
		end
	end

	local heartLight = Instance.new("PointLight")
	heartLight.Color = lightColor
	heartLight.Brightness = 2.0
	heartLight.Range = 200
	heartLight.Parent = organ

	ArenaBuilder.makeLabel(organ, stage.organName, 8.0, 240, 180, true)
	return organ
end

-- Stage 1: Large enclosed ribbed crimson circular chamber.
local function buildHeartArena(
	arena: Folder,
	assets: Instance?,
	stage: Stages.StageDef,
	obstacles: { CoverObstacle }
): BasePart
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.5
	Lighting.Ambient = Color3.fromRGB(92, 44, 56)
	Lighting.OutdoorAmbient = Color3.fromRGB(64, 28, 38)
	Lighting.FogColor = Color3.fromRGB(48, 16, 26)
	Lighting.FogStart = 110
	Lighting.FogEnd = 440
	tuneBloom()

	local r = 190
	local floor = Instance.new("Part")
	floor.Name = "ArenaFloor"
	floor.Shape = Enum.PartType.Cylinder
	floor.Size = Vector3.new(2, r * 2, r * 2)
	floor.CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90))
	floor.Anchored = true
	floor.Color = Color3.fromRGB(64, 24, 34)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = arena

	local segs = 20
	local wallWidth = (2 * math.pi * r / segs) + 10
	for i = 0, segs - 1 do
		local theta = (i / segs) * math.pi * 2
		local x, z = math.cos(theta) * (r - 2), math.sin(theta) * (r - 2)
		makePart(
			arena,
			`MembraneWall_{i}`,
			Vector3.new(wallWidth, 88, 10),
			CFrame.lookAt(Vector3.new(x, 42, z), Vector3.new(0, 42, 0)),
			if i % 2 == 0 then Color3.fromRGB(80, 25, 38) else Color3.fromRGB(66, 20, 32)
		)
		makePart(
			arena,
			`TissueRib_{i}`,
			Vector3.new(8, 94, 16),
			CFrame.lookAt(Vector3.new(x * 0.94, 44, z * 0.94), Vector3.new(0, 44, 0))
				* CFrame.Angles(math.rad(-12), 0, 0),
			Color3.fromRGB(112, 38, 52)
		)
	end

	local ceiling = Instance.new("Part")
	ceiling.Name = "ChamberCeiling"
	ceiling.Shape = Enum.PartType.Cylinder
	ceiling.Size = Vector3.new(6, (r + 20) * 2, (r + 20) * 2)
	ceiling.CFrame = CFrame.new(0, 84, 0) * CFrame.Angles(0, 0, math.rad(90))
	ceiling.Anchored = true
	ceiling.Color = Color3.fromRGB(48, 16, 26)
	ceiling.Material = Enum.Material.SmoothPlastic
	ceiling.Parent = arena

	for i = 0, 3 do
		local theta = (i / 4) * math.pi * 2 + math.pi / 4
		local pos = Vector3.new(math.cos(theta) * 48, 3.5, math.sin(theta) * 48)
		makePart(
			arena,
			`MyocardiumCover_{i}`,
			Vector3.new(24, 7, 5),
			CFrame.lookAt(pos, Vector3.new(0, 3.5, 0)),
			Color3.fromRGB(118, 42, 56)
		)
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 8.5 })
	end
	for i = 0, 5 do
		local theta = (i / 6) * math.pi * 2
		local pos = Vector3.new(math.cos(theta) * 90, 42, math.sin(theta) * 90)
		local p = makePart(
			arena,
			`TrabeculaePillar_{i}`,
			Vector3.new(12, 86, 12),
			CFrame.lookAt(pos, Vector3.new(0, 42, 0)),
			Color3.fromRGB(98, 30, 44)
		)
		local g = Instance.new("PointLight")
		g.Color = Color3.fromRGB(235, 118, 138)
		g.Brightness = 1.3
		g.Range = 95
		g.Parent = p
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 9.0 })
	end
	for i = 0, 5 do
		local theta = (i / 6) * math.pi * 2 + math.pi / 6
		local pos = Vector3.new(math.cos(theta) * 134, 4, math.sin(theta) * 134)
		makePart(
			arena,
			`ValveBarrier_{i}`,
			Vector3.new(22, 8, 6),
			CFrame.lookAt(pos, Vector3.new(0, 4, 0)),
			Color3.fromRGB(88, 28, 42)
		)
		table.insert(obstacles, { pos = Vector3.new(pos.X, 0, pos.Z), radius = 8.0 })
	end
	for i = 0, 3 do
		local theta = (i / 4) * math.pi * 2
		local lamp = makePart(
			arena,
			`ChamberLight_{i}`,
			Vector3.new(2, 2, 2),
			CFrame.new(math.cos(theta) * 125, 70, math.sin(theta) * 125),
			Color3.new(1, 1, 1)
		)
		lamp.Transparency = 1
		lamp.CanCollide = false
		lamp.CanQuery = false
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(235, 130, 148)
		pl.Brightness = 1.6
		pl.Range = 135
		pl.Parent = lamp
	end

	return placeOrganObjective(
		arena,
		assets,
		stage,
		Vector3.new(0, 4.0, 0),
		Color3.fromRGB(136, 48, 68),
		Color3.fromRGB(218, 56, 82),
		Color3.fromRGB(255, 185, 195)
	)
end

-- Stage 2: Non-circular branched alveolar cross-corridor cavern (pale rose / slate-blue).
local function buildLungsArena(
	arena: Folder,
	assets: Instance?,
	stage: Stages.StageDef,
	obstacles: { CoverObstacle }
): BasePart
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.4
	Lighting.Ambient = Color3.fromRGB(72, 86, 108)
	Lighting.OutdoorAmbient = Color3.fromRGB(50, 62, 80)
	Lighting.FogColor = Color3.fromRGB(44, 54, 72)
	Lighting.FogStart = 120
	Lighting.FogEnd = 460
	tuneBloom()

	local floorColor = Color3.fromRGB(68, 78, 98)
	local wallColor = Color3.fromRGB(116, 128, 152)
	local ceilColor = Color3.fromRGB(52, 62, 82)
	local ribColor = Color3.fromRGB(168, 126, 144)

	-- Cross-shaped bronchial corridors (~340 x 320 studs).
	makePart(arena, "LungsFloorNS", Vector3.new(120, 2, 340), CFrame.new(0, -1, 0), floorColor)
	makePart(arena, "LungsFloorEW", Vector3.new(340, 2, 120), CFrame.new(0, -1, 0), floorColor)
	makePart(arena, "LungsCeilNS", Vector3.new(140, 4, 360), CFrame.new(0, 68, 0), ceilColor)
	makePart(arena, "LungsCeilEW", Vector3.new(360, 4, 140), CFrame.new(0, 68, 0), ceilColor)

	-- Outer walls enclosing the cross shape with zero sky leaks.
	makePart(arena, "WallN", Vector3.new(124, 72, 8), CFrame.new(0, 34, -170), wallColor)
	makePart(arena, "WallS", Vector3.new(124, 72, 8), CFrame.new(0, 34, 170), wallColor)
	makePart(arena, "WallE", Vector3.new(8, 72, 124), CFrame.new(170, 34, 0), wallColor)
	makePart(arena, "WallW", Vector3.new(8, 72, 124), CFrame.new(-170, 34, 0), wallColor)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			makePart(
				arena,
				`CornerA_{sx}_{sz}`,
				Vector3.new(8, 72, 114),
				CFrame.new(sx * 62, 34, sz * 116),
				wallColor
			)
			makePart(
				arena,
				`CornerB_{sx}_{sz}`,
				Vector3.new(114, 72, 8),
				CFrame.new(sx * 116, 34, sz * 62),
				wallColor
			)
			local arch = makePart(
				arena,
				`AlveolarColumn_{sx}_{sz}`,
				Vector3.new(14, 70, 14),
				CFrame.new(sx * 54, 34, sz * 54),
				ribColor
			)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(190, 218, 255)
			l.Brightness = 1.3
			l.Range = 120
			l.Parent = arch
			table.insert(obstacles, { pos = Vector3.new(sx * 54, 0, sz * 54), radius = 10 })
		end
	end

	-- Low bronchial septum baffles inside corridors.
	for _, off in { Vector3.new(0, 4, -84), Vector3.new(0, 4, 84) } do
		makePart(arena, "BronchialCover", Vector3.new(26, 8, 6), CFrame.new(off), ribColor)
		table.insert(obstacles, { pos = Vector3.new(off.X, 0, off.Z), radius = 8.5 })
	end
	for _, off in { Vector3.new(-88, 4, 0), Vector3.new(88, 4, 0) } do
		makePart(arena, "BronchialCoverSide", Vector3.new(6, 8, 26), CFrame.new(off), ribColor)
		table.insert(obstacles, { pos = Vector3.new(off.X, 0, off.Z), radius = 8.5 })
	end

	return placeOrganObjective(
		arena,
		assets,
		stage,
		Vector3.new(0, 4.0, 0),
		Color3.fromRGB(132, 92, 114),
		Color3.fromRGB(224, 134, 162),
		Color3.fromRGB(195, 224, 255)
	)
end

-- Stage 3: Non-circular elongated hexagonal pillared Liver sinusoid hall.
local function buildLiverArena(
	arena: Folder,
	assets: Instance?,
	stage: Stages.StageDef,
	obstacles: { CoverObstacle }
): BasePart
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.45
	Lighting.Ambient = Color3.fromRGB(88, 52, 34)
	Lighting.OutdoorAmbient = Color3.fromRGB(62, 36, 22)
	Lighting.FogColor = Color3.fromRGB(48, 24, 14)
	Lighting.FogStart = 110
	Lighting.FogEnd = 430
	tuneBloom()

	local floorColor = Color3.fromRGB(78, 36, 26)
	local wallColor = Color3.fromRGB(98, 46, 32)
	local colColor = Color3.fromRGB(142, 74, 42)
	local ceilColor = Color3.fromRGB(54, 26, 18)

	-- Elongated sinusoid hall (360 x 230 studs, rectangular with angled end walls).
	makePart(arena, "LiverFloor", Vector3.new(360, 2, 230), CFrame.new(0, -1, 0), floorColor)
	makePart(arena, "LiverCeil", Vector3.new(380, 4, 250), CFrame.new(0, 74, 0), ceilColor)
	makePart(arena, "WallN", Vector3.new(364, 78, 8), CFrame.new(0, 37, -115), wallColor)
	makePart(arena, "WallS", Vector3.new(364, 78, 8), CFrame.new(0, 37, 115), wallColor)
	makePart(arena, "WallE", Vector3.new(8, 78, 234), CFrame.new(180, 37, 0), wallColor)
	makePart(arena, "WallW", Vector3.new(8, 78, 234), CFrame.new(-180, 37, 0), wallColor)

	-- Grid of hepatocyte sinusoid columns forming tactical lanes & cover.
	for _, x in { -110, -52, 52, 110 } do
		for _, z in { -60, 60 } do
			local col = makePart(
				arena,
				`HepatocyteCol_{x}_{z}`,
				Vector3.new(14, 76, 14),
				CFrame.new(x, 37, z),
				colColor
			)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(245, 168, 108)
			l.Brightness = 1.2
			l.Range = 95
			l.Parent = col
			table.insert(obstacles, { pos = Vector3.new(x, 0, z), radius = 10 })
		end
	end
	for _, z in { -44, 44 } do
		makePart(arena, "BileBaffle", Vector3.new(28, 7, 6), CFrame.new(0, 3.5, z), colColor)
		table.insert(obstacles, { pos = Vector3.new(0, 0, z), radius = 8.5 })
	end

	return placeOrganObjective(
		arena,
		assets,
		stage,
		Vector3.new(0, 4.0, 0),
		Color3.fromRGB(118, 56, 36),
		Color3.fromRGB(186, 86, 48),
		Color3.fromRGB(255, 198, 142)
	)
end

function ArenaBuilder.buildWorld(stageId: string, callbacks: BuildCallbacks): BuiltWorld
	local obstacles: { CoverObstacle } = {}
	local stagePads: { [string]: BasePart } = {}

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

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local stage = Stages.getById(stageId)
	local organPart: BasePart
	if stage.shape == "corridors" then
		organPart = buildLungsArena(arena, assets, stage, obstacles)
	elseif stage.shape == "hex_hall" then
		organPart = buildLiverArena(arena, assets, stage, obstacles)
	else
		organPart = buildHeartArena(arena, assets, stage, obstacles)
	end

	-- Physical enclosed Class & Stage Hub (walkable pads, proximity-only labels).
	makePart(
		arena,
		"HubFloor",
		Vector3.new(96, 2, 74),
		CFrame.new(HUB_CENTER + Vector3.new(0, -1, 0)),
		Color3.fromRGB(36, 42, 54)
	)
	makePart(
		arena,
		"HubCeiling",
		Vector3.new(96, 2, 74),
		CFrame.new(HUB_CENTER + Vector3.new(0, 26, 0)),
		Color3.fromRGB(24, 28, 38)
	)
	makePart(
		arena,
		"HubWallN",
		Vector3.new(96, 28, 2),
		CFrame.new(HUB_CENTER + Vector3.new(0, 13, -37)),
		Color3.fromRGB(48, 56, 70)
	)
	makePart(
		arena,
		"HubWallS",
		Vector3.new(96, 28, 2),
		CFrame.new(HUB_CENTER + Vector3.new(0, 13, 37)),
		Color3.fromRGB(48, 56, 70)
	)
	makePart(
		arena,
		"HubWallE",
		Vector3.new(2, 28, 74),
		CFrame.new(HUB_CENTER + Vector3.new(48, 13, 0)),
		Color3.fromRGB(48, 56, 70)
	)
	makePart(
		arena,
		"HubWallW",
		Vector3.new(2, 28, 74),
		CFrame.new(HUB_CENTER + Vector3.new(-48, 13, 0)),
		Color3.fromRGB(48, 56, 70)
	)

	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Size = Vector3.new(12, 1, 12)
	hubSpawn.Position = Vector3.new(0, 0.5, HUB_SPAWN_POS.Z)
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(92, 114, 142)
	hubSpawn.Parent = arena
	local hl = Instance.new("PointLight")
	hl.Color = Color3.fromRGB(200, 222, 255)
	hl.Brightness = 2.0
	hl.Range = 115
	hl.Parent = hubSpawn

	-- Class pads (row 1).
	local classPadInfo = {
		{ def = Classes.ROSTER[1], x = -20, z = 2, color = Color3.fromRGB(64, 178, 220) },
		{ def = Classes.ROSTER[2], x = 0, z = 2, color = Color3.fromRGB(238, 168, 58) },
		{ def = Classes.ROSTER[3], x = 20, z = 2, color = Color3.fromRGB(64, 64, 72) },
	}
	for _, info in classPadInfo do
		local def = info.def
		local pad = makePart(
			arena,
			`Pad_{def.id}`,
			Vector3.new(13, 1, 13),
			CFrame.new(HUB_CENTER + Vector3.new(info.x, 0.5, info.z)),
			info.color,
			if def.unlocked then Enum.Material.Neon else Enum.Material.SmoothPlastic
		)
		pad.Transparency = if def.unlocked then 0.25 else 0
		local tag = if def.unlocked then def.displayName else `{def.displayName}\n[LOCKED]`
		ArenaBuilder.makeLabel(pad, tag, 4.5, 190, 26, false)
		addPadSurfaceText(pad, tag, 30)
		if def.unlocked then
			pad.Touched:Connect(function(hit)
				if not callbacks.isHubPhase() then
					return
				end
				local plr = Players:GetPlayerFromCharacter(hit.Parent)
				if plr then
					callbacks.onSelectClass(plr, def.id)
				end
			end)
		end
	end

	-- Stage select pads (row 2).
	for i, st in Stages.LIST do
		local x = (i - 2) * 20
		local c = Color3.new(st.padColor[1], st.padColor[2], st.padColor[3])
		local pad = makePart(
			arena,
			`StagePad_{st.id}`,
			Vector3.new(13, 1, 10),
			CFrame.new(HUB_CENTER + Vector3.new(x, 0.5, -14)),
			c,
			Enum.Material.Neon
		)
		pad.Transparency = if st.id == stage.id then 0.05 else 0.45
		ArenaBuilder.makeLabel(pad, `STAGE: {st.shortLabel}`, 4.2, 190, 26, false)
		addPadSurfaceText(pad, st.shortLabel, 30)
		stagePads[st.id] = pad
		pad.Touched:Connect(function(hit)
			if not callbacks.isHubPhase() then
				return
			end
			local plr = Players:GetPlayerFromCharacter(hit.Parent)
			if plr then
				callbacks.onSelectStage(plr, st.id)
			end
		end)
	end

	-- Deploy pad + Testing Lab pad (front row).
	local deployPad = makePart(
		arena,
		"Pad_DEPLOY",
		Vector3.new(18, 1.2, 10),
		CFrame.new(HUB_CENTER + Vector3.new(-12, 0.6, -28)),
		Color3.fromRGB(52, 210, 104),
		Enum.Material.Neon
	)
	deployPad.Transparency = 0.2
	ArenaBuilder.makeLabel(deployPad, "STEP TO DEPLOY", 4.5, 200, 26, false)
	addPadSurfaceText(deployPad, "DEPLOY", 30)
	deployPad.Touched:Connect(function(hit)
		if not callbacks.isHubPhase() then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onDeploy(plr)
		end
	end)

	local labPad = makePart(
		arena,
		"Pad_TESTING_LAB",
		Vector3.new(18, 1.2, 10),
		CFrame.new(HUB_CENTER + Vector3.new(14, 0.6, -28)),
		Color3.fromRGB(160, 215, 255),
		Enum.Material.Neon
	)
	labPad.Transparency = 0.2
	ArenaBuilder.makeLabel(labPad, "TESTING LAB", 4.5, 190, 26, false)
	addPadSurfaceText(labPad, "TEST LAB", 30)
	labPad.Touched:Connect(function(hit)
		if not callbacks.isHubPhase() then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onEnterLab(plr)
		end
	end)

	-- Enclosed Testing Lab sandbox range (bright clean lighting, friendly Ally Dummy for solo Repair testing).
	makePart(
		arena,
		"LabFloor",
		Vector3.new(140, 2, 120),
		CFrame.new(LAB_CENTER + Vector3.new(0, -1, 0)),
		Color3.fromRGB(58, 66, 78)
	)
	makePart(
		arena,
		"LabCeil",
		Vector3.new(140, 2, 120),
		CFrame.new(LAB_CENTER + Vector3.new(0, 32, 0)),
		Color3.fromRGB(40, 46, 56)
	)
	makePart(
		arena,
		"LabWallN",
		Vector3.new(140, 34, 2),
		CFrame.new(LAB_CENTER + Vector3.new(0, 16, -60)),
		Color3.fromRGB(76, 86, 102)
	)
	makePart(
		arena,
		"LabWallS",
		Vector3.new(140, 34, 2),
		CFrame.new(LAB_CENTER + Vector3.new(0, 16, 60)),
		Color3.fromRGB(76, 86, 102)
	)
	makePart(
		arena,
		"LabWallE",
		Vector3.new(2, 34, 120),
		CFrame.new(LAB_CENTER + Vector3.new(70, 16, 0)),
		Color3.fromRGB(76, 86, 102)
	)
	makePart(
		arena,
		"LabWallW",
		Vector3.new(2, 34, 120),
		CFrame.new(LAB_CENTER + Vector3.new(-70, 16, 0)),
		Color3.fromRGB(76, 86, 102)
	)
	local labLamp = makePart(
		arena,
		"LabLight",
		Vector3.new(2, 2, 2),
		CFrame.new(LAB_CENTER + Vector3.new(0, 26, 0)),
		Color3.new(1, 1, 1)
	)
	labLamp.Transparency = 1
	labLamp.CanCollide = false
	labLamp.CanQuery = false
	local ll = Instance.new("PointLight")
	ll.Color = Color3.fromRGB(235, 242, 255)
	ll.Brightness = 1.5
	ll.Range = 140
	ll.Parent = labLamp

	local labExit = makePart(
		arena,
		"LabExitPad",
		Vector3.new(14, 1, 10),
		CFrame.new(LAB_CENTER + Vector3.new(0, 0.5, 48)),
		Color3.fromRGB(64, 128, 220),
		Enum.Material.Neon
	)
	labExit.Transparency = 0.25
	ArenaBuilder.makeLabel(labExit, "RETURN TO HUB", 4.0, 190, 26, false)
	addPadSurfaceText(labExit, "HUB", 30)
	labExit.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onReturnHub(plr)
		end
	end)

	-- Friendly Allied Dummy for solo-testing Repair, Triage Splash, and Repair Conduit.
	local allyModel = Instance.new("Model")
	allyModel.Name = "AllyDummy"
	allyModel:SetAttribute("IsAllyDummy", true)
	local allyRoot = makePart(
		allyModel,
		"HumanoidRootPart",
		Vector3.new(2.4, 5.2, 2.0),
		CFrame.new(LAB_CENTER + Vector3.new(-24, 2.6, 12)),
		Color3.fromRGB(80, 212, 132)
	)
	local allyHum = Instance.new("Humanoid")
	allyHum.MaxHealth = 100
	allyHum.Health = 50
	allyHum.Parent = allyModel
	allyModel.PrimaryPart = allyRoot
	allyModel.Parent = arena
	ArenaBuilder.makeLabel(allyRoot, "ALLY DUMMY (HEAL ME)", 4.2, 200, 60, false)

	return {
		organPart = organPart,
		obstacles = obstacles,
		hubCenter = HUB_CENTER,
		hubSpawnPos = HUB_SPAWN_POS,
		arenaSpawnPos = Vector3.new(0, 4, 28),
		labCenter = LAB_CENTER,
		labSpawnPos = LAB_SPAWN_POS,
		allyDummy = allyModel,
		stagePads = stagePads,
	}
end

function ArenaBuilder.sampleSpawn(stageId: string, minR: number, maxR: number): Vector3
	local stage = Stages.getById(stageId)
	if stage.shape == "corridors" then
		-- Lungs cross-corridors: spawn deep inside one of the 4 bronchial arms.
		local arm = math.random(1, 4)
		local depth = 112 + math.random() * 40
		local across = (math.random() * 2 - 1) * 42
		if arm == 1 then
			return Vector3.new(across, 2.2, -depth)
		elseif arm == 2 then
			return Vector3.new(across, 2.2, depth)
		elseif arm == 3 then
			return Vector3.new(depth, 2.2, across)
		else
			return Vector3.new(-depth, 2.2, across)
		end
	elseif stage.shape == "hex_hall" then
		-- Liver hall (360 x 230): spawn inside outer ends/edges well inside the walls.
		if math.random() < 0.65 then
			local sx = if math.random() < 0.5 then -1 else 1
			return Vector3.new(sx * (120 + math.random() * 42), 2.2, (math.random() * 2 - 1) * 94)
		else
			local sz = if math.random() < 0.5 then -1 else 1
			return Vector3.new((math.random() * 2 - 1) * 145, 2.2, sz * (78 + math.random() * 20))
		end
	end
	local theta = math.random() * math.pi * 2
	local r = minR + math.random() * (maxR - minR)
	return Vector3.new(math.cos(theta) * r, 2.2, math.sin(theta) * r)
end

return ArenaBuilder
