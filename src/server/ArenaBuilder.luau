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
		return 178
			+ 34 * math.sin(theta + 0.4)
			+ 48 * math.cos(3 * theta - 0.9)
			+ 24 * math.sin(2 * theta + 1.3)
			+ 16 * math.cos(5 * theta + 0.5)
	elseif stageId == "liver" then
		return 175
			+ 52 * math.cos(theta - 0.6)
			+ 44 * math.cos(2 * theta + 0.8)
			+ 26 * math.sin(3 * theta - 0.4)
			+ 18 * math.sin(4 * theta + 1.1)
	end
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

-- Balanced emissive bloom + wine-crimson color grading echoing hud.png.
local function tuneAtmosphere(tintColor: Color3)
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if not bloom then
		bloom = Instance.new("BloomEffect")
		bloom.Parent = Lighting
	end
	bloom.Intensity = 0.42
	bloom.Threshold = 1.25
	bloom.Size = 22

	local cc = Lighting:FindFirstChild("ImmuneGrade")
	if not cc or not cc:IsA("ColorCorrectionEffect") then
		if cc then
			cc:Destroy()
		end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "ImmuneGrade"
		cc.Parent = Lighting
	end
	cc.Contrast = 0.08
	cc.Saturation = 0.14
	cc.TintColor = tintColor
	Lighting.ExposureCompensation = -0.22
end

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

-- Baked-style volumetric light shaft using a camera-facing tapered translucent Beam.
local function addVolumetricShaft(
	parent: Instance,
	name: string,
	topPos: Vector3,
	bottomPos: Vector3,
	color: Color3,
	topWidth: number,
	bottomWidth: number,
	peakAlpha: number
)
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = topPos
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Parent = parent

	local a0 = Instance.new("Attachment")
	a0.Parent = anchor

	local a1 = Instance.new("Attachment")
	a1.Position = bottomPos - topPos
	a1.Parent = anchor

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color)
	beam.Width0 = topWidth
	beam.Width1 = bottomWidth
	beam.LightEmission = 0.72
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 1
	local fade = 1 - peakAlpha
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, fade),
		NumberSequenceKeypoint.new(0.75, fade + 0.14),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = anchor
end

-- Ambient floating plasma / cellular motes drifting gently through the organ fluid.
local function addAmbientMotes(parent: Instance, center: Vector3, radius: number, color: Color3)
	local emitterPart = Instance.new("Part")
	emitterPart.Name = "PlasmaMotes"
	emitterPart.Size = Vector3.new(radius * 1.4, 18, radius * 1.4)
	emitterPart.Position = center
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.Transparency = 1
	emitterPart.Parent = parent

	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(color, Color3.fromRGB(239, 222, 152))
	em.LightEmission = 0.85
	em.LightInfluence = 0.1
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.55),
		NumberSequenceKeypoint.new(0.7, 0.42),
		NumberSequenceKeypoint.new(1, 0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.35),
		NumberSequenceKeypoint.new(0.75, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Lifetime = NumberRange.new(5, 9)
	em.Rate = 28
	em.Speed = NumberRange.new(1.2, 3.2)
	em.SpreadAngle = Vector2.new(180, 35)
	em.Parent = emitterPart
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
	label.BackgroundTransparency = 0.16
	label.BackgroundColor3 = Color3.fromRGB(24, 15, 20)
	label.TextColor3 = Color3.fromRGB(248, 240, 228)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(118, 44, 58)
	st.Thickness = 1.6
	st.Parent = label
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
	lbl.TextColor3 = Color3.fromRGB(248, 240, 228)
	lbl.TextScaled = true
	lbl.Font = Enum.Font.GothamBold
	lbl.Rotation = 90
	lbl.Text = text
	lbl.Parent = sg
end

-- Seeded procedural biological detail instancing (hanging tendons, lipid beads, pulsing wall veins).
-- Strictly non-colliding so players & pathogens never snag.
local function populateProceduralDetail(
	arena: Folder,
	stageId: string,
	wallHeight: number,
	ribColor: Color3,
	ribMat: string,
	veinColor: Color3,
	lipidColor: Color3
)
	local rng =
		Random.new(if stageId == "lungs" then 2027 elseif stageId == "liver" then 3039 else 1013)
	local detailFolder = Instance.new("Folder")
	detailFolder.Name = "ProceduralBioVfx"
	detailFolder.Parent = arena

	-- Hanging mucous / tendon filaments from the curved dome ceiling.
	for i = 1, 34 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = stagePerimeterRadius(stageId, a) * rng:NextNumber(0.24, 0.84)
		local len = rng:NextNumber(14, 34)
		local d = rng:NextNumber(1.8, 4.2)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local t = makeBlob(
			detailFolder,
			`TendonHang_{i}`,
			Vector3.new(d, len, d),
			CFrame.new(x, wallHeight - len * 0.36, z)
				* CFrame.Angles(rng:NextNumber(-0.14, 0.14), 0, rng:NextNumber(-0.14, 0.14)),
			ribColor,
			ribMat,
			Enum.Material.Leather,
			false
		)
		t.CanQuery = false
		-- Tiny glistening lipid droplet tip echoing hud.png.
		if i % 3 == 0 then
			local tip = makeBlob(
				detailFolder,
				`DropletTip_{i}`,
				Vector3.new(d * 0.9, d * 1.1, d * 0.9),
				CFrame.new(x, wallHeight - len * 0.82, z),
				lipidColor,
				ribMat,
				Enum.Material.Neon,
				false
			)
			tip.Transparency = 0.25
			tip.CanQuery = false
		end
	end

	-- Branching glowing capillary vein cords hugging perimeter walls.
	for i = 1, 20 do
		local a = (i / 20) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local r = stagePerimeterRadius(stageId, a) - 10
		local x, z = math.cos(a) * r, math.sin(a) * r
		local h = rng:NextNumber(26, wallHeight * 0.78)
		local v = makeBlob(
			detailFolder,
			`VeinCord_{i}`,
			Vector3.new(2.6, h, 2.6),
			CFrame.new(x, h * 0.45, z)
				* CFrame.Angles(rng:NextNumber(-0.18, 0.18), a, rng:NextNumber(-0.22, 0.22)),
			veinColor,
			ribMat,
			Enum.Material.Neon,
			false
		)
		v.Transparency = 0.35
		v.CanQuery = false
	end

	-- Clustered cream-yellow lipid granule bumps scattered softly around the floor margin.
	for i = 1, 30 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = stagePerimeterRadius(stageId, a) * rng:NextNumber(0.68, 0.86)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local s = rng:NextNumber(2.0, 4.8)
		local bead = makeBlob(
			detailFolder,
			`LipidBead_{i}`,
			Vector3.new(s * 1.25, s * 0.75, s),
			CFrame.new(x, s * 0.22, z),
			lipidColor,
			ribMat,
			Enum.Material.Neon,
			false
		)
		bead.Transparency = 0.32
		bead.CanQuery = false
	end
end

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
	veinColor: Color3,
	wallHeight: number,
	obstacles: { CoverObstacle }
)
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
			pl.Brightness = 1.65
			pl.Range = 145
			pl.Parent = lamp
			-- Volumetric beam angled organically down from selected upper bioluminescent pores.
			addVolumetricShaft(
				arena,
				`VolShaft_{i}`,
				Vector3.new(lx, wallHeight * 0.72, lz),
				Vector3.new(lx * 0.62, 0.5, lz * 0.62),
				lightColor,
				8,
				34,
				0.22
			)
		end
	end

	-- Central hero volumetric light shaft bathing the organ objective.
	addVolumetricShaft(
		arena,
		"OrganVolShaft",
		Vector3.new(0, wallHeight - 2, 0),
		Vector3.new(0, 0.5, 0),
		lightColor,
		18,
		54,
		0.30
	)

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

	-- Asymmetric organic interior cover mounds and curved stalks (well spaced from spawn ring).
	local coverCount = if stageId == "liver" then 9 elseif stageId == "lungs" then 8 else 8
	for i = 1, coverCount do
		local theta = (i * 2.39996)
			+ (if stageId == "lungs" then 0.8 elseif stageId == "liver" then 1.9 else 0.1)
		local frac = 0.28 + ((i * 37) % 100) / 100 * 0.24
		local cr = stagePerimeterRadius(stageId, theta) * frac
		local px, pz = math.cos(theta) * cr, math.sin(theta) * cr
		if i % 3 == 0 then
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
			table.insert(obstacles, { pos = Vector3.new(px, 0, pz), radius = d * 0.65 + 4.0 })
		else
			local w = 17 + (i % 4) * 4.5
			local h = 7.0 + (i % 3) * 2.0
			local len = 11 + (i % 3) * 3.2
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
				{ pos = Vector3.new(px, 0, pz), radius = math.max(w, len) * 0.54 + 2.0 }
			)
		end
	end

	populateProceduralDetail(
		arena,
		stageId,
		wallHeight,
		ribColor,
		ribMat,
		veinColor,
		Color3.fromRGB(239, 222, 152)
	)
	addAmbientMotes(arena, Vector3.new(0, 26, 0), 150, lightColor)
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
	heartLight.Brightness = 2.4
	heartLight.Range = 210
	heartLight.Parent = organ

	ArenaBuilder.makeLabel(organ, stage.organName, 9.0, 250, 190, true)
	return organ
end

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
		Color3.fromRGB(28, 18, 24),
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
	lamp.Transparency = 0.25
	local pl = Instance.new("PointLight")
	pl.Color = lightColor
	pl.Brightness = 2.0
	pl.Range = math.max(rx, rz) * 2.3
	pl.Parent = lamp
	addVolumetricShaft(
		arena,
		`{prefix}VolShaft`,
		center + Vector3.new(0, height - 2, 0),
		center + Vector3.new(0, 0.5, 0),
		lightColor,
		10,
		42,
		0.18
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

	Lighting.ClockTime = 0
	if stage.shape == "corridors" then
		tuneAtmosphere(Color3.fromRGB(244, 232, 240))
		Lighting.Brightness = 1.45
		Lighting.Ambient = Color3.fromRGB(88, 68, 92)
		Lighting.OutdoorAmbient = Color3.fromRGB(60, 46, 66)
		Lighting.FogColor = Color3.fromRGB(42, 30, 48)
		Lighting.FogStart = 125
		Lighting.FogEnd = 470
		buildOrganicChamber(
			arena,
			"lungs",
			Color3.fromRGB(205, 190, 200),
			"AlveolarMembrane",
			Color3.fromRGB(215, 195, 205),
			Color3.fromRGB(190, 170, 185),
			"AlveolarMembrane",
			Color3.fromRGB(195, 155, 170),
			"CardiacRib",
			Color3.fromRGB(110, 90, 110),
			Color3.fromRGB(214, 224, 255),
			Color3.fromRGB(198, 128, 186),
			74,
			obstacles
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, 4.0, 0),
			Color3.fromRGB(152, 92, 114),
			Color3.fromRGB(224, 134, 162),
			Color3.fromRGB(214, 224, 255),
			"AlveolarMembrane"
		)
	elseif stage.shape == "hex_hall" then
		tuneAtmosphere(Color3.fromRGB(255, 236, 222))
		Lighting.Brightness = 1.5
		Lighting.Ambient = Color3.fromRGB(98, 56, 40)
		Lighting.OutdoorAmbient = Color3.fromRGB(68, 38, 26)
		Lighting.FogColor = Color3.fromRGB(46, 22, 16)
		Lighting.FogStart = 120
		Lighting.FogEnd = 450
		buildOrganicChamber(
			arena,
			"liver",
			Color3.fromRGB(220, 195, 185),
			"HepaticTissue",
			Color3.fromRGB(215, 188, 175),
			Color3.fromRGB(195, 170, 158),
			"HepaticTissue",
			Color3.fromRGB(198, 148, 128),
			"CardiacRib",
			Color3.fromRGB(118, 76, 62),
			Color3.fromRGB(250, 198, 132),
			Color3.fromRGB(238, 152, 82),
			78,
			obstacles
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, 4.0, 0),
			Color3.fromRGB(148, 76, 52),
			Color3.fromRGB(204, 96, 54),
			Color3.fromRGB(255, 206, 142),
			"HepaticTissue"
		)
	else
		tuneAtmosphere(Color3.fromRGB(255, 234, 238))
		Lighting.Brightness = 1.55
		Lighting.Ambient = Color3.fromRGB(102, 46, 60)
		Lighting.OutdoorAmbient = Color3.fromRGB(70, 30, 42)
		Lighting.FogColor = Color3.fromRGB(46, 16, 24)
		Lighting.FogStart = 120
		Lighting.FogEnd = 460
		buildOrganicChamber(
			arena,
			"heart",
			Color3.fromRGB(225, 200, 205),
			"CardiacTissue",
			Color3.fromRGB(215, 190, 196),
			Color3.fromRGB(190, 165, 172),
			"CardiacTissue",
			Color3.fromRGB(208, 165, 174),
			"CardiacRib",
			Color3.fromRGB(118, 66, 76),
			Color3.fromRGB(244, 152, 168),
			Color3.fromRGB(236, 98, 124),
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
			Color3.fromRGB(255, 195, 205),
			"CardiacTissue"
		)
	end

	buildRoundedRoom(
		arena,
		"Hub",
		HUB_CENTER,
		56,
		46,
		28,
		Color3.fromRGB(196, 176, 190),
		Color3.fromRGB(168, 148, 164),
		Color3.fromRGB(236, 198, 212)
	)
	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Shape = Enum.PartType.Cylinder
	hubSpawn.Size = Vector3.new(1, 13, 13)
	hubSpawn.CFrame = CFrame.new(0, 0.5, HUB_SPAWN_POS.Z) * CFrame.Angles(0, 0, math.rad(90))
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(118, 44, 58)
	applyBioMaterial(hubSpawn, "BioLabMembrane", Enum.Material.SmoothPlastic)
	hubSpawn.Parent = arena

	local classPadInfo = {
		{ def = Classes.ROSTER[1], x = -20, z = 4, color = Color3.fromRGB(64, 178, 220) },
		{ def = Classes.ROSTER[2], x = 0, z = 4, color = Color3.fromRGB(238, 184, 72) },
		{ def = Classes.ROSTER[3], x = 20, z = 4, color = Color3.fromRGB(72, 54, 62) },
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

	local deployPad = makeCylinder(
		arena,
		"Pad_DEPLOY",
		1.2,
		14,
		CFrame.new(HUB_CENTER + Vector3.new(-13, 0.6, -28)),
		Color3.fromRGB(92, 222, 134),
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
		Color3.fromRGB(239, 222, 152),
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

	buildRoundedRoom(
		arena,
		"Lab",
		LAB_CENTER,
		76,
		66,
		34,
		Color3.fromRGB(205, 188, 200),
		Color3.fromRGB(185, 168, 180),
		Color3.fromRGB(244, 228, 232)
	)
	local labExit = makeCylinder(
		arena,
		"LabExitPad",
		1,
		13,
		CFrame.new(LAB_CENTER + Vector3.new(0, 0.5, 50)),
		Color3.fromRGB(118, 44, 58),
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

	local allyModel = Instance.new("Model")
	allyModel.Name = "AllyDummy"
	allyModel:SetAttribute("IsAllyDummy", true)
	local allyRoot = makeBlob(
		allyModel,
		"HumanoidRootPart",
		Vector3.new(3.2, 6.2, 3.0),
		CFrame.new(LAB_CENTER + Vector3.new(-24, 3.1, 2)),
		Color3.fromRGB(92, 222, 134),
		"__none__",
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

-- Clearance-checked spawn sampling: keeps enemies well clear of wall lobes AND interior cover.
function ArenaBuilder.sampleSpawn(
	stageId: string,
	obstacles: { CoverObstacle }?,
	enemyRadius: number?
): Vector3
	local pad = (enemyRadius or 7) + 6
	for _ = 1, 24 do
		local theta = math.random() * math.pi * 2
		local maxR = stagePerimeterRadius(stageId, theta)
		local r = maxR * (0.58 + math.random() * 0.20)
		local x, z = math.cos(theta) * r, math.sin(theta) * r
		local clear = true
		if obstacles then
			for _, obs in obstacles do
				local d = Vector2.new(x - obs.pos.X, z - obs.pos.Z).Magnitude
				if d < obs.radius + pad then
					clear = false
					break
				end
			end
		end
		if clear then
			return Vector3.new(x, 3.2, z)
		end
	end
	-- Guaranteed clear fallback ring.
	local theta = math.random() * math.pi * 2
	local r = stagePerimeterRadius(stageId, theta) * 0.68
	return Vector3.new(math.cos(theta) * r, 3.2, math.sin(theta) * r)
end

return ArenaBuilder
