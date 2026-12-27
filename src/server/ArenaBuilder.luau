--!strict

local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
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

local HUB_CENTER = Vector3.new(0, 0, 420)
local HUB_SPAWN_POS = Vector3.new(0, 4, 444)
local LAB_CENTER = Vector3.new(460, 0, 420)
local LAB_SPAWN_POS = Vector3.new(460, 4, 460)

-- Asymmetric organic perimeter radii (zero squares, zero symmetry, zero sharp corners).
local function stagePerimeterRadius(stageId: string, theta: number): number
	if stageId == "lungs" then
		-- Tri-lobed asymmetric alveolar cavern (3 unequal bulging sacs + narrowed waists).
		return 178
			+ 34 * math.sin(theta + 0.4)
			+ 48 * math.cos(3 * theta - 0.9)
			+ 24 * math.sin(2 * theta + 1.3)
			+ 16 * math.cos(5 * theta + 0.5)
	elseif stageId == "liver" then
		-- Sweeping asymmetric kidney / crescent hepatic lobe.
		return 175
			+ 52 * math.cos(theta - 0.6)
			+ 44 * math.cos(2 * theta + 0.8)
			+ 26 * math.sin(3 * theta - 0.4)
			+ 18 * math.sin(4 * theta + 1.1)
	end
	-- Heart: asymmetric twin-ventricle figure-8 / offset teardrop myocardium chamber.
	return 192
		+ 36 * math.sin(theta - 0.5)
		+ 42 * math.cos(2 * theta + 0.7)
		+ 22 * math.sin(3 * theta + 1.6)
		+ 14 * math.cos(4 * theta - 1.1)
end

local function applyBioMaterial(part: BasePart, variantName: string, fallback: Enum.Material)
	local mv = MaterialService:FindFirstChild(variantName)
	if mv and mv:IsA("MaterialVariant") then
		part.Material = mv.BaseMaterial
		part.MaterialVariant = variantName
	else
		part.Material = fallback
	end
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

-- Upright vertical cylinder (used for all curved wall columns, ribs, and organic pillars).
local function makeCylinder(
	parent: Instance,
	name: string,
	height: number,
	diameter: number,
	cf: CFrame,
	color: Color3,
	variantName: string,
	fallback: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = cf * CFrame.Angles(0, 0, math.rad(90))
	p.Anchored = true
	p.CanCollide = if canCollide ~= nil then canCollide else true
	p.Color = color
	applyBioMaterial(p, variantName, fallback or Enum.Material.SmoothPlastic)
	p.Parent = parent
	return p
end

-- Smooth organic ellipsoid (SpecialMesh Sphere for zero sharp edges anywhere).
local function makeBlob(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	variantName: string,
	fallback: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = if canCollide ~= nil then canCollide else true
	p.Color = color
	applyBioMaterial(p, variantName, fallback or Enum.Material.SmoothPlastic)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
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
	label.BackgroundTransparency = 0.25
	label.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	return label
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

-- Shared organic curved chamber builder: zero rectangles, zero sharp corners, zero sky leaks.
local function buildOrganicChamber(
	arena: Folder,
	stageId: string,
	floorColor: Color3,
	floorMat: string,
	wallColorA: Color3,
	wallColorB: Color3,
	wallMat: string,
	ribColor: Color3,
	ribMat: string,
	ceilColor: Color3,
	lightColor: Color3,
	wallHeight: number,
	obstacles: { CoverObstacle }
)
	-- Solid overlapping floor discs covering the entire asymmetric footprint cleanly.
	makeCylinder(
		arena,
		"FloorCore",
		3,
		520,
		CFrame.new(0, -1.5, 0),
		floorColor,
		floorMat,
		Enum.Material.Slate,
		true
	)

	-- Slight undulating organic tissue mounds around the edges (visual + subtle contour).
	local segs = 40
	for i = 0, segs - 1 do
		local theta = (i / segs) * math.pi * 2
		local r = stagePerimeterRadius(stageId, theta)
		local nextR = stagePerimeterRadius(stageId, theta + (math.pi * 2 / segs))
		local x, z = math.cos(theta) * r, math.sin(theta) * r
		local nx, nz =
			math.cos(theta + math.pi * 2 / segs) * nextR,
			math.sin(theta + math.pi * 2 / segs) * nextR
		local chord = Vector2.new(nx - x, nz - z).Magnitude
		-- Generous overlap guarantees zero gaps or corners anywhere along the spline.
		local diam = math.max(38, chord * 1.48)
		local hVar = wallHeight + math.sin(i * 1.7) * 8
		local wColor = if i % 2 == 0 then wallColorA else wallColorB
		makeCylinder(
			arena,
			`OrgWall_{i}`,
			hVar,
			diam,
			CFrame.new(x, hVar * 0.44, z)
				* CFrame.Angles(math.sin(i * 0.9) * 0.08, 0, math.cos(i * 1.3) * 0.08),
			wColor,
			wallMat,
			Enum.Material.Mud,
			true
		)

		-- Organic fleshy bulging pockets jutting smoothly along the lower wall base.
		if i % 2 == 0 then
			local bx, bz = math.cos(theta) * (r - 12), math.sin(theta) * (r - 12)
			local bs = 28 + (i % 5) * 6
			makeBlob(
				arena,
				`WallLobe_{i}`,
				Vector3.new(bs * 1.2, bs * 0.9, bs * 1.1),
				CFrame.new(bx, bs * 0.28 + (i % 3) * 4, bz),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				false
			)
		end

		-- Sweeping overhead muscular ribs / cartilage arches curved irregularly.
		if i % 4 == 0 then
			local rx, rz = math.cos(theta) * (r * 0.88), math.sin(theta) * (r * 0.88)
			local tilt = CFrame.lookAt(
				Vector3.new(rx, wallHeight * 0.42, rz),
				Vector3.new(0, wallHeight * 0.95, 0)
			) * CFrame.Angles(math.rad(-26), 0, 0)
			makeBlob(
				arena,
				`VaultRib_{i}`,
				Vector3.new(14 + (i % 3) * 4, wallHeight * 1.25, 18),
				tilt,
				ribColor,
				ribMat,
				Enum.Material.Leather,
				false
			)
		end

		-- Subtle soft rim illumination spaced unevenly for natural biological depth.
		if i % 7 == 1 then
			local lx, lz = math.cos(theta) * (r * 0.72), math.sin(theta) * (r * 0.72)
			local lamp = makeBlob(
				arena,
				`BioLamp_{i}`,
				Vector3.new(7, 4, 7),
				CFrame.new(lx, wallHeight * 0.68, lz),
				lightColor,
				ribMat,
				Enum.Material.Neon,
				false
			)
			lamp.Transparency = 0.25
			local pl = Instance.new("PointLight")
			pl.Color = lightColor
			pl.Brightness = 1.45
			pl.Range = 135
			pl.Parent = lamp
		end
	end

	-- Curved domed membrane ceiling made from overlapping ellipsoids (zero sky leaks).
	makeBlob(
		arena,
		"DomeCapCenter",
		Vector3.new(540, 56, 540),
		CFrame.new(0, wallHeight + 4, 0),
		ceilColor,
		wallMat,
		Enum.Material.Slate,
		false
	)
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2 + 0.35
		local rad = stagePerimeterRadius(stageId, a) * 0.58
		makeBlob(
			arena,
			`DomeLobe_{i}`,
			Vector3.new(240 + (i % 3) * 40, 62, 220 + ((i + 1) % 3) * 35),
			CFrame.new(math.cos(a) * rad, wallHeight - 4, math.sin(a) * rad),
			ceilColor,
			wallMat,
			Enum.Material.Slate,
			false
		)
	end

	-- Asymmetric organic interior cover mounds and curved stalks (never a symmetric grid).
	local coverCount = if stageId == "liver" then 11 elseif stageId == "lungs" then 9 else 10
	for i = 1, coverCount do
		local theta = (i * 2.39996)
			+ (if stageId == "lungs" then 0.8 elseif stageId == "liver" then 1.9 else 0.1)
		local frac = 0.28 + ((i * 37) % 100) / 100 * 0.44
		local cr = stagePerimeterRadius(stageId, theta) * frac
		local px, pz = math.cos(theta) * cr, math.sin(theta) * cr
		if i % 3 == 0 then
			-- Tall organic curving stalk pillar reaching to the dome ceiling.
			local d = 14 + (i % 4) * 3.5
			makeCylinder(
				arena,
				`OrganPillar_{i}`,
				wallHeight + 10,
				d,
				CFrame.new(px, wallHeight * 0.48, pz)
					* CFrame.Angles(math.sin(i) * 0.11, 0, math.cos(i) * 0.11),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				true
			)
			-- Bulging node halfway up the pillar for unmistakable organic silhouette.
			makeBlob(
				arena,
				`PillarNode_{i}`,
				Vector3.new(d * 1.45, d * 1.1, d * 1.4),
				CFrame.new(px, 14 + (i % 3) * 6, pz),
				wallColorA,
				wallMat,
				Enum.Material.Mud,
				false
			)
			table.insert(obstacles, { pos = Vector3.new(px, 0, pz), radius = d * 0.62 + 3.5 })
		else
			-- Low rounded fleshy tissue mound for tactical cover & sightline breaks.
			local w = 18 + (i % 4) * 5
			local h = 7.5 + (i % 3) * 2.2
			local len = 11 + (i % 3) * 3.5
			makeBlob(
				arena,
				`TissueMound_{i}`,
				Vector3.new(w, h * 2, len),
				CFrame.new(px, 0.5, pz) * CFrame.Angles(0, theta + 0.4, 0),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				true
			)
			table.insert(
				obstacles,
				{ pos = Vector3.new(px, 0, pz), radius = math.max(w, len) * 0.52 }
			)
		end
	end
end

local function placeOrganObjective(
	arena: Folder,
	assets: Instance?,
	stage: Stages.StageDef,
	pos: Vector3,
	pedColor: Color3,
	coreColor: Color3,
	lightColor: Color3,
	matName: string
): BasePart
	makeCylinder(
		arena,
		"OrganPedestal",
		3.0,
		18,
		CFrame.new(pos.X, 1.0, pos.Z),
		pedColor,
		matName,
		Enum.Material.Leather,
		true
	)

	local organ = makeBlob(
		arena,
		"OrganCore",
		Vector3.new(9.5, 11.5, 8.8),
		CFrame.new(pos + Vector3.new(0, 1.2, 0)),
		coreColor,
		matName,
		Enum.Material.SmoothPlastic,
		true
	)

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

	ArenaBuilder.makeLabel(organ, stage.organName, 9.0, 250, 190, true)
	return organ
end

-- Rounded cellular Hub & Testing Lab chambers (zero sharp box rooms).
local function buildRoundedRoom(
	arena: Folder,
	prefix: string,
	center: Vector3,
	rx: number,
	rz: number,
	height: number,
	floorColor: Color3,
	wallColor: Color3,
	lightColor: Color3
)
	makeCylinder(
		arena,
		`{prefix}Floor`,
		3,
		math.max(rx, rz) * 2.15,
		CFrame.new(center + Vector3.new(0, -1.5, 0)),
		floorColor,
		"BioLabMembrane",
		Enum.Material.Slate,
		true
	)
	local segs = 22
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		local x = center.X + math.cos(a) * rx
		local z = center.Z + math.sin(a) * rz
		makeCylinder(
			arena,
			`{prefix}Wall_{i}`,
			height + 4,
			22,
			CFrame.new(x, height * 0.5, z),
			wallColor,
			"BioLabMembrane",
			Enum.Material.Slate,
			true
		)
	end
	makeBlob(
		arena,
		`{prefix}Dome`,
		Vector3.new(rx * 2.45, 22, rz * 2.45),
		CFrame.new(center + Vector3.new(0, height + 2, 0)),
		Color3.fromRGB(22, 26, 38),
		"BioLabMembrane",
		Enum.Material.Slate,
		false
	)
	local lamp = makeBlob(
		arena,
		`{prefix}Lamp`,
		Vector3.new(8, 3, 8),
		CFrame.new(center + Vector3.new(0, height - 2, 0)),
		lightColor,
		"BioLabMembrane",
		Enum.Material.Neon,
		false
	)
	lamp.Transparency = 0.3
	local pl = Instance.new("PointLight")
	pl.Color = lightColor
	pl.Brightness = 1.9
	pl.Range = math.max(rx, rz) * 2.3
	pl.Parent = lamp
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

	Lighting.ClockTime = 0
	tuneBloom()
	if stage.shape == "corridors" then
		Lighting.Brightness = 1.4
		Lighting.Ambient = Color3.fromRGB(76, 88, 112)
		Lighting.OutdoorAmbient = Color3.fromRGB(54, 66, 88)
		Lighting.FogColor = Color3.fromRGB(44, 54, 72)
		Lighting.FogStart = 125
		Lighting.FogEnd = 470
		buildOrganicChamber(
			arena,
			"lungs",
			Color3.fromRGB(72, 82, 104),
			"AlveolarMembrane",
			Color3.fromRGB(118, 128, 152),
			Color3.fromRGB(142, 116, 134),
			"AlveolarMembrane",
			Color3.fromRGB(168, 126, 146),
			"CardiacRib",
			Color3.fromRGB(56, 66, 88),
			Color3.fromRGB(190, 218, 255),
			74,
			obstacles
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, 4.0, 0),
			Color3.fromRGB(132, 92, 114),
			Color3.fromRGB(224, 134, 162),
			Color3.fromRGB(195, 224, 255),
			"AlveolarMembrane"
		)
	elseif stage.shape == "hex_hall" then
		Lighting.Brightness = 1.45
		Lighting.Ambient = Color3.fromRGB(92, 54, 34)
		Lighting.OutdoorAmbient = Color3.fromRGB(64, 38, 22)
		Lighting.FogColor = Color3.fromRGB(48, 24, 14)
		Lighting.FogStart = 120
		Lighting.FogEnd = 450
		buildOrganicChamber(
			arena,
			"liver",
			Color3.fromRGB(82, 38, 26),
			"HepaticTissue",
			Color3.fromRGB(108, 48, 30),
			Color3.fromRGB(128, 60, 34),
			"HepaticTissue",
			Color3.fromRGB(148, 76, 40),
			"CardiacRib",
			Color3.fromRGB(58, 26, 18),
			Color3.fromRGB(245, 178, 112),
			78,
			obstacles
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, 4.0, 0),
			Color3.fromRGB(118, 56, 36),
			Color3.fromRGB(196, 92, 48),
			Color3.fromRGB(255, 198, 142),
			"HepaticTissue"
		)
	else
		Lighting.Brightness = 1.5
		Lighting.Ambient = Color3.fromRGB(96, 44, 58)
		Lighting.OutdoorAmbient = Color3.fromRGB(66, 28, 40)
		Lighting.FogColor = Color3.fromRGB(48, 16, 26)
		Lighting.FogStart = 120
		Lighting.FogEnd = 460
		buildOrganicChamber(
			arena,
			"heart",
			Color3.fromRGB(70, 24, 34),
			"CardiacTissue",
			Color3.fromRGB(92, 28, 42),
			Color3.fromRGB(74, 22, 34),
			"CardiacTissue",
			Color3.fromRGB(128, 42, 58),
			"CardiacRib",
			Color3.fromRGB(48, 16, 26),
			Color3.fromRGB(238, 128, 148),
			80,
			obstacles
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, 4.0, 0),
			Color3.fromRGB(136, 48, 68),
			Color3.fromRGB(218, 56, 82),
			Color3.fromRGB(255, 185, 195),
			"CardiacTissue"
		)
	end

	-- Rounded organic Hub dome with cylindrical glowing pads.
	buildRoundedRoom(
		arena,
		"Hub",
		HUB_CENTER,
		56,
		46,
		28,
		Color3.fromRGB(34, 40, 54),
		Color3.fromRGB(44, 52, 70),
		Color3.fromRGB(190, 222, 255)
	)
	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Shape = Enum.PartType.Cylinder
	hubSpawn.Size = Vector3.new(1, 13, 13)
	hubSpawn.CFrame = CFrame.new(0, 0.5, HUB_SPAWN_POS.Z) * CFrame.Angles(0, 0, math.rad(90))
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(76, 98, 128)
	applyBioMaterial(hubSpawn, "BioLabMembrane", Enum.Material.SmoothPlastic)
	hubSpawn.Parent = arena

	-- Class pads (row 1, smooth circular discs).
	local classPadInfo = {
		{ def = Classes.ROSTER[1], x = -20, z = 4, color = Color3.fromRGB(64, 178, 220) },
		{ def = Classes.ROSTER[2], x = 0, z = 4, color = Color3.fromRGB(238, 168, 58) },
		{ def = Classes.ROSTER[3], x = 20, z = 4, color = Color3.fromRGB(64, 66, 76) },
	}
	for _, info in classPadInfo do
		local def = info.def
		local pad = makeCylinder(
			arena,
			`Pad_{def.id}`,
			1,
			14,
			CFrame.new(HUB_CENTER + Vector3.new(info.x, 0.5, info.z)),
			info.color,
			"BioLabMembrane",
			if def.unlocked then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			true
		)
		if def.unlocked then
			pad.Material = Enum.Material.Neon
			pad.Transparency = 0.28
		end
		local tag = if def.unlocked then def.displayName else `{def.displayName}\n[LOCKED]`
		ArenaBuilder.makeLabel(pad, tag, 4.5, 190, 26, false)
		addPadSurfaceText(pad, tag, 32)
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
		local pad = makeCylinder(
			arena,
			`StagePad_{st.id}`,
			1,
			12,
			CFrame.new(HUB_CENTER + Vector3.new(x, 0.5, -13)),
			c,
			"BioLabMembrane",
			Enum.Material.Neon,
			true
		)
		pad.Material = Enum.Material.Neon
		pad.Transparency = if st.id == stage.id then 0.08 else 0.5
		ArenaBuilder.makeLabel(pad, `STAGE: {st.shortLabel}`, 4.2, 190, 26, false)
		addPadSurfaceText(pad, st.shortLabel, 32)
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

	-- Deploy & Testing Lab pads (front arc).
	local deployPad = makeCylinder(
		arena,
		"Pad_DEPLOY",
		1.2,
		14,
		CFrame.new(HUB_CENTER + Vector3.new(-13, 0.6, -28)),
		Color3.fromRGB(52, 210, 108),
		"BioLabMembrane",
		Enum.Material.Neon,
		true
	)
	deployPad.Material = Enum.Material.Neon
	deployPad.Transparency = 0.22
	ArenaBuilder.makeLabel(deployPad, "STEP TO DEPLOY", 4.5, 200, 26, false)
	addPadSurfaceText(deployPad, "DEPLOY", 32)
	deployPad.Touched:Connect(function(hit)
		if not callbacks.isHubPhase() then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onDeploy(plr)
		end
	end)

	local labPad = makeCylinder(
		arena,
		"Pad_TESTING_LAB",
		1.2,
		14,
		CFrame.new(HUB_CENTER + Vector3.new(13, 0.6, -28)),
		Color3.fromRGB(110, 200, 255),
		"BioLabMembrane",
		Enum.Material.Neon,
		true
	)
	labPad.Material = Enum.Material.Neon
	labPad.Transparency = 0.22
	ArenaBuilder.makeLabel(labPad, "TESTING LAB", 4.5, 190, 26, false)
	addPadSurfaceText(labPad, "TEST LAB", 32)
	labPad.Touched:Connect(function(hit)
		if not callbacks.isHubPhase() then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onEnterLab(plr)
		end
	end)

	-- Rounded organic Testing Lab dome (bright crisp visibility for inspecting scaled textured pathogens).
	buildRoundedRoom(
		arena,
		"Lab",
		LAB_CENTER,
		76,
		66,
		34,
		Color3.fromRGB(56, 64, 78),
		Color3.fromRGB(68, 78, 96),
		Color3.fromRGB(235, 242, 255)
	)
	local labExit = makeCylinder(
		arena,
		"LabExitPad",
		1,
		13,
		CFrame.new(LAB_CENTER + Vector3.new(0, 0.5, 50)),
		Color3.fromRGB(64, 132, 224),
		"BioLabMembrane",
		Enum.Material.Neon,
		true
	)
	labExit.Material = Enum.Material.Neon
	labExit.Transparency = 0.25
	ArenaBuilder.makeLabel(labExit, "RETURN TO HUB", 4.0, 190, 26, false)
	addPadSurfaceText(labExit, "HUB", 32)
	labExit.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onReturnHub(plr)
		end
	end)

	-- Friendly Allied Dummy (smooth rounded capsule style for solo Repair testing).
	local allyModel = Instance.new("Model")
	allyModel.Name = "AllyDummy"
	allyModel:SetAttribute("IsAllyDummy", true)
	local allyRoot = makeBlob(
		allyModel,
		"HumanoidRootPart",
		Vector3.new(3.2, 6.2, 3.0),
		CFrame.new(LAB_CENTER + Vector3.new(-24, 3.1, 2)),
		Color3.fromRGB(72, 220, 132),
		"BioLabMembrane",
		Enum.Material.SmoothPlastic,
		true
	)
	local allyHum = Instance.new("Humanoid")
	allyHum.MaxHealth = 100
	allyHum.Health = 50
	allyHum.Parent = allyModel
	allyModel.PrimaryPart = allyRoot
	allyModel.Parent = arena
	ArenaBuilder.makeLabel(allyRoot, "ALLY DUMMY (HEAL ME)", 4.8, 210, 80, false)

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

function ArenaBuilder.sampleSpawn(stageId: string, _minR: number, _maxR: number): Vector3
	-- Sample strictly inside the exact asymmetric spline used to construct the walls.
	local theta = math.random() * math.pi * 2
	local maxR = stagePerimeterRadius(stageId, theta)
	local r = maxR * (0.64 + math.random() * 0.22)
	return Vector3.new(math.cos(theta) * r, 3.2, math.sin(theta) * r)
end

return ArenaBuilder
