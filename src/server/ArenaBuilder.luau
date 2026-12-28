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
	topY: number,
}

export type ShiftingTerrain = {
	part: BasePart,
	baseY: number,
	variantOffsetsY: { number },
	targetY: number,
	isFloor: boolean,
	radius: number,
}

export type BreathingPart = {
	part: BasePart,
	basePos: Vector3,
	phase: number,
	amp: number,
	freq: number,
}

export type SpawnPoint = {
	pos: Vector3,
	kind: "wall" | "floor" | "ceiling",
	normal: Vector3,
}

export type BuildCallbacks = {
	onSelectClass: (player: Player, classId: string) -> (),
	onSelectStage: (player: Player, stageId: string) -> (),
	onOpenMenu: (player: Player, kind: "class" | "stage") -> (),
	onDeploy: (player: Player) -> (),
	onEnterLab: (player: Player) -> (),
	onReturnHub: (player: Player) -> (),
	isHubPhase: () -> boolean,
}

export type BuiltWorld = {
	organPart: BasePart,
	obstacles: { CoverObstacle },
	shiftingTerrain: { ShiftingTerrain },
	breathingParts: { BreathingPart },
	spawnPoints: { SpawnPoint },
	wallHeight: number,
	hubCenter: Vector3,
	hubSpawnPos: Vector3,
	arenaSpawnPos: Vector3,
	labCenter: Vector3,
	labSpawnPos: Vector3,
	allyDummy: Model?,
	stagePads: { [string]: BasePart },
}

local ArenaBuilder = {}

function ArenaBuilder.getVariationIndex(waveIndex: number): number
	return ((math.max(1, waveIndex) - 1) % 4) + 1
end

local HUB_CENTER = Vector3.new(0, 0, 420)
local HUB_SPAWN_POS = Vector3.new(0, 4, 444)
local LAB_CENTER = Vector3.new(460, 0, 420)
local LAB_SPAWN_POS = Vector3.new(460, 4, 456)

-- Organ-accurate chamber silhouettes (dual-lobe Lungs, wedge dual-lobe Liver, ventricular Heart).
local function stagePerimeterRadius(stageId: string, theta: number): number
	if stageId == "lungs" then
		-- Two main lung-shaped alveolar chambers (left & right along X) joined by a bronchial bridge.
		local lobeX = math.abs(math.cos(theta))
		local bridgePinch = math.abs(math.sin(theta))
		return 104
			+ 132 * (lobeX ^ 0.65)
			- 18 * (bridgePinch ^ 1.8)
			+ 18 * math.sin(2 * theta + 0.6)
			+ 10 * math.cos(5 * theta - 0.4)
	elseif stageId == "liver" then
		-- Asymmetric hepatic wedge: broad right lobe (+X) tapering into smaller left lobe (-X).
		local rightBias = math.max(0, math.cos(theta))
		local leftBias = math.max(0, -math.cos(theta))
		return 146
			+ 86 * (rightBias ^ 0.85)
			- 18 * (leftBias ^ 1.4)
			+ 24 * math.sin(2 * theta + 0.7)
			+ 16 * math.cos(3 * theta - 0.5)
	end
	-- Ventricular Heart silhouette: wider base, asymmetric left/right chambers tapering at apex.
	return 178
		+ 42 * math.cos(theta - 0.4)
		+ 36 * math.cos(2 * theta + 0.7)
		+ 24 * math.sin(3 * theta + 1.5)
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

-- Muted emissive bloom + desaturated wine-crimson grading easy on the eyes.
local function tuneAtmosphere(tintColor: Color3)
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if not bloom then
		bloom = Instance.new("BloomEffect")
		bloom.Parent = Lighting
	end
	bloom.Intensity = 0.24
	bloom.Threshold = 1.45
	bloom.Size = 18

	local cc = Lighting:FindFirstChild("ImmuneGrade")
	if not cc or not cc:IsA("ColorCorrectionEffect") then
		if cc then
			cc:Destroy()
		end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "ImmuneGrade"
		cc.Parent = Lighting
	end
	cc.Contrast = 0.04
	cc.Saturation = -0.26
	cc.TintColor = tintColor
	Lighting.ExposureCompensation = -0.18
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

-- Smooth physical collision sphere (native PartType.Ball) when collidable so players and
-- enemies NEVER snag on invisible SpecialMesh box corners.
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
	local collide = if canCollide ~= nil then canCollide else true
	local p = Instance.new("Part")
	p.Name = name
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = collide
	p.Color = color
	applyBioMaterial(p, variantName, fallback or Enum.Material.SmoothPlastic)
	if collide then
		p.Shape = Enum.PartType.Ball
		p.Size = size
	else
		p.Size = size
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	p.Parent = parent
	return p
end

-- True smooth native sphere sunk cleanly so only its gentle upper dome emerges as walkable terrain.
local function makeHillDome(
	parent: Instance,
	name: string,
	x: number,
	surfY: number,
	z: number,
	radius: number,
	color: Color3,
	variantName: string,
	fallback: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	local d = radius * 2
	p.Size = Vector3.new(d, d, d)
	p.Position = Vector3.new(x, surfY - radius, z)
	p.Anchored = true
	p.CanCollide = true
	p.Color = color
	applyBioMaterial(p, variantName, fallback or Enum.Material.Slate)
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

-- Periodic rising translucent bloodstream bubbles drifting gently through the organ fluid.
local function addBloodstreamBubbles(parent: Instance, stageId: string, color: Color3)
	local folder = Instance.new("Folder")
	folder.Name = "BloodstreamBubbles"
	folder.Parent = parent
	local rng =
		Random.new(if stageId == "lungs" then 701 elseif stageId == "liver" then 809 else 613)
	for i = 1, 14 do
		local a = (i / 14) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local r = stagePerimeterRadius(stageId, a) * rng:NextNumber(0.24, 0.78)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local fy = ArenaBuilder.getFloorY(stageId, x, z)
		local vent = Instance.new("Part")
		vent.Name = `BubbleVent_{i}`
		vent.Size = Vector3.new(10, 1, 10)
		vent.Position = Vector3.new(x, fy + 1.5, z)
		vent.Anchored = true
		vent.CanCollide = false
		vent.CanQuery = false
		vent.Transparency = 1
		vent.Parent = folder

		local em = Instance.new("ParticleEmitter")
		em.Color = ColorSequence.new(Color3.fromRGB(244, 248, 255), color)
		em.LightEmission = 0.35
		em.LightInfluence = 0.4
		em.Shape = Enum.ParticleEmitterShape.Sphere
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.25, rng:NextNumber(0.9, 1.8)),
			NumberSequenceKeypoint.new(0.85, rng:NextNumber(1.1, 2.2)),
			NumberSequenceKeypoint.new(1, 0),
		})
		em.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.58),
			NumberSequenceKeypoint.new(0.82, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		})
		em.Lifetime = NumberRange.new(5.5, 9.5)
		em.Rate = 2.4
		em.Speed = NumberRange.new(6, 13)
		em.EmissionDirection = Enum.NormalId.Top
		em.SpreadAngle = Vector2.new(16, 16)
		em.Acceleration = Vector3.new(0, 2.4, 0)
		em.Parent = vent
	end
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
	label.Font = Enum.Font.FredokaOne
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
	lbl.Font = Enum.Font.FredokaOne
	lbl.Rotation = 90
	lbl.Text = text
	lbl.Parent = sg
end

local function addSurfacePlaque(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	bgColor: Color3?,
	textColor: Color3?
)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.MaxDistance = 80
	sg.Parent = part
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor or Color3.fromRGB(24, 34, 42)
	lbl.TextColor3 = textColor or Color3.fromRGB(236, 246, 250)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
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
		t:SetAttribute("BioPulse", "sway")
		t:SetAttribute("BioPhase", rng:NextNumber(0, math.pi * 2))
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
		v:SetAttribute("BioPulse", "swell")
		v:SetAttribute("BioPhase", rng:NextNumber(0, math.pi * 2))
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

-- Smooth analytical undulating terrain height mirroring organ anatomy.
function ArenaBuilder.getFloorY(stageId: string, x: number, z: number): number
	local phase = if stageId == "lungs" then 1.4 elseif stageId == "liver" then 2.6 else 0.3
	local dist = math.sqrt(x * x + z * z)
	local bowl = math.clamp((dist - 24) / 175, 0, 1) * 11.5
	local swell = math.sin(x * 0.032 + phase) * math.cos(z * 0.030 - phase) * 5.2
		+ math.sin((x + z) * 0.022 + phase * 0.7) * 3.4
	local crest = math.max(0, 1 - dist / 28) * 3.5
	if stageId == "lungs" then
		-- Slight twin alveolar basin dips left/right separated by the central bronchial saddle.
		local leftDip = math.exp(-(((x + 115) ^ 2 + z ^ 2) / 9800)) * -4.2
		local rightDip = math.exp(-(((x - 115) ^ 2 + z ^ 2) / 9800)) * -4.2
		local ridge = math.exp(-(x * x / 1800)) * math.clamp((math.abs(z) - 24) / 60, 0, 1) * 7.5
		return bowl + swell + crest + leftDip + rightDip + ridge
	elseif stageId == "liver" then
		-- Subtle falciform ridge gently separating right and left hepatic lobes.
		local falciform = math.exp(-(((x + 28) ^ 2) / 1400))
			* math.clamp((math.abs(z) - 26) / 55, 0, 1)
			* 6.5
		return bowl + swell + crest + falciform
	end
	return bowl + swell + crest
end

-- Non-flat vaulted organic ceiling contour matching the dome ribs and hanging lobes.
function ArenaBuilder.getCeilingY(stageId: string, x: number, z: number, wallHeight: number): number
	local phase = if stageId == "lungs" then 0.9 elseif stageId == "liver" then 2.1 else 0.4
	local dist = math.sqrt(x * x + z * z)
	local vault = math.max(0, 1 - (dist / 220) ^ 2) * 24
	local wave = math.sin(x * 0.028 + phase) * math.cos(z * 0.026 - phase) * 9.5
		+ math.cos((x - z) * 0.019 + phase) * 6.0
	return wallHeight - 10 + vault + wave
end

-- Recessed organic tunnel / cavern mouth (used in walls, floor burrows, and ceiling orifices).
local function buildSpawnTunnel(
	parent: Instance,
	name: string,
	pos: Vector3,
	normal: Vector3,
	radius: number,
	rimColor: Color3,
	rimMat: string,
	glowColor: Color3
)
	local up = if math.abs(normal.Y) > 0.9 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)
	local basis = CFrame.lookAt(pos, pos + normal, up)

	-- Thick fleshy sphincter collar framing the cavern opening.
	local collar = makeCylinder(
		parent,
		`{name}_Rim`,
		radius * 0.55,
		radius * 2.35,
		basis * CFrame.Angles(math.rad(90), 0, 0),
		rimColor,
		rimMat,
		Enum.Material.Leather,
		false
	)
	collar.CanQuery = false

	-- Outer fleshy lobes for organic irregular silhouette.
	for j = 0, 5 do
		local a = (j / 6) * math.pi * 2
		local off = Vector3.new(math.cos(a) * radius * 1.05, math.sin(a) * radius * 1.05, -1.2)
		local lobe = makeBlob(
			parent,
			`{name}_Lobe_{j}`,
			Vector3.new(radius * 0.95, radius * 0.85, radius * 1.0),
			basis * CFrame.new(off),
			rimColor,
			rimMat,
			Enum.Material.Leather,
			false
		)
		lobe.CanQuery = false
	end

	-- Deep dark abyss tunnel bore inside the rim.
	local bore = makeCylinder(
		parent,
		`{name}_Abyss`,
		radius * 0.9,
		radius * 1.65,
		basis * CFrame.new(0, 0, 0.8) * CFrame.Angles(math.rad(90), 0, 0),
		Color3.fromRGB(16, 10, 14),
		"__none__",
		Enum.Material.SmoothPlastic,
		false
	)
	bore.CanQuery = false

	-- Subtle inner bioluminescent rim cue so players can read spawn orifices.
	local cue = makeBlob(
		parent,
		`{name}_Glow`,
		Vector3.new(radius * 0.9, radius * 0.9, radius * 0.4),
		basis * CFrame.new(0, 0, 1.4),
		glowColor,
		"__none__",
		Enum.Material.Neon,
		false
	)
	cue.Transparency = 0.58
	cue.CanQuery = false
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
	obstacles: { CoverObstacle },
	shiftingTerrain: { ShiftingTerrain },
	breathingParts: { BreathingPart },
	spawnPoints: { SpawnPoint }
)
	-- Deep safety basin floor below the undulating slopes so players never see void.
	makeCylinder(
		arena,
		"FloorCore",
		4,
		540,
		CFrame.new(0, -14, 0),
		Color3.fromRGB(58, 44, 50),
		floorMat,
		Enum.Material.Slate,
		true
	)

	-- True spherical collidable hills & slopes (PartType.Ball — zero box corners, buttery walking!).
	local rngFloor =
		Random.new(if stageId == "lungs" then 501 elseif stageId == "liver" then 607 else 409)
	-- Broad gently domed central crest for the Organ & player spawn.
	local centerFloorY = ArenaBuilder.getFloorY(stageId, 0, 0)
	makeHillDome(
		arena,
		"FloorCenterCrest",
		0,
		centerFloorY,
		0,
		155,
		floorColor,
		floorMat,
		Enum.Material.Slate
	)
	for ring = 1, 3 do
		local count = if ring == 1 then 10 elseif ring == 2 then 14 else 16
		local rFrac = if ring == 1 then 0.56 elseif ring == 2 then 0.72 else 0.88
		for i = 0, count - 1 do
			local theta = (i / count) * math.pi * 2 + ring * 0.42 + rngFloor:NextNumber(-0.14, 0.14)
			local r = math.max(
				96,
				stagePerimeterRadius(stageId, theta) * (rFrac + rngFloor:NextNumber(-0.05, 0.05))
			)
			local x, z = math.cos(theta) * r, math.sin(theta) * r
			local dist = math.sqrt(x * x + z * z)
			local rad = rngFloor:NextNumber(52, 72)
			-- Ensure no shifting hill sphere ever reaches into the player spawn crest (r < 44).
			if dist - rad < 44 then
				rad = math.max(24, dist - 44)
			end
			local surfY = ArenaBuilder.getFloorY(stageId, x, z)
			if dist < 130 then
				surfY = math.min(surfY, centerFloorY + 0.8)
			end
			local hill = makeHillDome(
				arena,
				`FloorHill_{ring}_{i}`,
				x,
				surfY,
				z,
				rad,
				if (i + ring) % 2 == 0 then floorColor else ribColor,
				floorMat,
				Enum.Material.Slate
			)
			table.insert(shiftingTerrain, {
				part = hill,
				baseY = hill.Position.Y,
				variantOffsetsY = {
					0,
					math.sin(i * 1.3 + ring) * 5.2 + 1.0,
					math.cos(i * 1.7 + ring * 0.8) * 5.5 - 1.0,
					math.sin(i * 2.1 - ring * 1.2) * 4.8 + 0.5,
				},
				targetY = hill.Position.Y,
				isFloor = true,
				radius = rad,
			})
		end
	end
	for i = 1, 14 do
		local a = rngFloor:NextNumber(0, math.pi * 2)
		local r = math.max(92, stagePerimeterRadius(stageId, a) * rngFloor:NextNumber(0.46, 0.82))
		local x, z = math.cos(a) * r, math.sin(a) * r
		local surfY = ArenaBuilder.getFloorY(stageId, x, z)
		local rad = rngFloor:NextNumber(28, 40)
		local bump = makeHillDome(
			arena,
			`FloorBump_{i}`,
			x,
			surfY + 1.5,
			z,
			rad,
			ribColor,
			ribMat,
			Enum.Material.Leather
		)
		table.insert(shiftingTerrain, {
			part = bump,
			baseY = bump.Position.Y,
			variantOffsetsY = {
				0,
				math.cos(i * 1.9) * 6.5 + 2.5,
				math.sin(i * 1.5) * 6.0 - 2.5,
				math.cos(i * 2.4 + 0.7) * 7.5,
			},
			targetY = bump.Position.Y,
			isFloor = true,
			radius = rad,
		})
	end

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
		local hVar = wallHeight + math.sin(i * 1.7) * 10
		local wColor = if i % 2 == 0 then wallColorA else wallColorB
		makeCylinder(
			arena,
			`OrgWall_{i}`,
			hVar + 56,
			diam,
			CFrame.new(x, hVar * 0.56, z),
			wColor,
			wallMat,
			Enum.Material.Mud,
			true
		)

		if i % 2 == 0 then
			local bx, bz = math.cos(theta) * (r - 12), math.sin(theta) * (r - 12)
			local bs = 28 + (i % 5) * 6
			local wl = makeBlob(
				arena,
				`WallLobe_{i}`,
				Vector3.new(bs * 1.2, bs * 0.9, bs * 1.1),
				CFrame.new(bx, bs * 0.28 + (i % 3) * 10, bz),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				false
			)
			wl:SetAttribute("BioPulse", "swell")
			wl:SetAttribute("BioPhase", i * 0.63)
		end

		if i % 4 == 0 then
			local rx, rz = math.cos(theta) * (r * 0.88), math.sin(theta) * (r * 0.88)
			local tilt = CFrame.lookAt(
				Vector3.new(rx, wallHeight * 0.44, rz),
				Vector3.new(0, wallHeight * 0.96, 0)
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

		if i % 4 == 1 then
			local lx, lz = math.cos(theta) * (r * 0.72), math.sin(theta) * (r * 0.72)
			local lamp = makeBlob(
				arena,
				`BioLamp_{i}`,
				Vector3.new(7, 4, 7),
				CFrame.new(lx, wallHeight * 0.74, lz),
				lightColor,
				ribMat,
				Enum.Material.Neon,
				false
			)
			lamp.Transparency = 0.42
			local pl = Instance.new("PointLight")
			pl.Color = lightColor
			pl.Brightness = 0.92
			pl.Range = 210
			pl.Shadows = false
			pl.Parent = lamp
			if i % 8 == 1 then
				-- Volumetric beam angled organically down from selected upper bioluminescent pores.
				addVolumetricShaft(
					arena,
					`VolShaft_{i}`,
					Vector3.new(lx, wallHeight * 0.76, lz),
					Vector3.new(lx * 0.62, 0.5, lz * 0.62),
					lightColor,
					8,
					36,
					0.14
				)
			end
		end
	end

	-- Organic spawn tunnels/caverns in WALLS (8 varied elevations), FLOOR (4 burrows), and CEILING (5 orifices).
	local tunnelsFolder = Instance.new("Folder")
	tunnelsFolder.Name = "SpawnTunnels"
	tunnelsFolder.Parent = arena
	for i = 0, 7 do
		local a = (i / 8) * math.pi * 2 + 0.19
		local r = stagePerimeterRadius(stageId, a) - 18
		local elev = if i % 3 == 0 then 58 elseif i % 3 == 1 then 34 else 80
		local pos = Vector3.new(math.cos(a) * r, elev, math.sin(a) * r)
		local normal = Vector3.new(-math.cos(a), 0, -math.sin(a)).Unit
		buildSpawnTunnel(
			tunnelsFolder,
			`WallTunnel_{i}`,
			pos,
			normal,
			12,
			ribColor,
			ribMat,
			veinColor
		)
		table.insert(spawnPoints, { pos = pos + normal * 14, kind = "wall", normal = normal })
	end
	for i = 0, 3 do
		local a = (i / 4) * math.pi * 2 + 0.62
		local r = stagePerimeterRadius(stageId, a) * 0.66
		local x, z = math.cos(a) * r, math.sin(a) * r
		local fy = ArenaBuilder.getFloorY(stageId, x, z)
		local pos = Vector3.new(x, fy + 0.5, z)
		local normal = Vector3.new(0, 1, 0)
		buildSpawnTunnel(
			tunnelsFolder,
			`FloorBurrow_{i}`,
			pos,
			normal,
			11.5,
			ribColor,
			ribMat,
			veinColor
		)
		table.insert(
			spawnPoints,
			{ pos = pos + Vector3.new(0, 8, 0), kind = "floor", normal = normal }
		)
	end
	for i = 0, 4 do
		local a = (i / 5) * math.pi * 2 + 0.4
		local r = if i == 0 then 28 else stagePerimeterRadius(stageId, a) * 0.52
		local pos = Vector3.new(math.cos(a) * r, wallHeight - 10, math.sin(a) * r)
		local normal = Vector3.new(0, -1, 0)
		buildSpawnTunnel(
			tunnelsFolder,
			`CeilingCavern_{i}`,
			pos,
			normal,
			14,
			ribColor,
			ribMat,
			lightColor
		)
		table.insert(
			spawnPoints,
			{ pos = pos + Vector3.new(0, -12, 0), kind = "ceiling", normal = normal }
		)
	end

	-- Central hero volumetric light shaft bathing the organ objective.
	addVolumetricShaft(
		arena,
		"OrganVolShaft",
		Vector3.new(0, wallHeight - 2, 0),
		Vector3.new(0, 0.5, 0),
		lightColor,
		18,
		56,
		0.24
	)

	-- Solid flat outer roof slab completely sealing every arena against sky gaps.
	local roofCap = Instance.new("Part")
	roofCap.Name = "DomeCapCenter"
	roofCap.Size = Vector3.new(780, 28, 780)
	roofCap.Position = Vector3.new(0, wallHeight + 16, 0)
	roofCap.Anchored = true
	roofCap.CanCollide = true
	roofCap.CanQuery = true
	roofCap.Color = ceilColor
	roofCap.Material = Enum.Material.Slate
	roofCap.MaterialVariant = wallMat
	roofCap.Parent = arena
	-- Solid floor under-slab so no sky ever peeks beneath sloped hills or tunnel mouths.
	local floorCap = Instance.new("Part")
	floorCap.Name = "ArenaFloorCap"
	floorCap.Size = Vector3.new(780, 18, 780)
	floorCap.Position = Vector3.new(0, -24, 0)
	floorCap.Anchored = true
	floorCap.CanCollide = true
	floorCap.CanQuery = false
	floorCap.Color = ceilColor
	floorCap.Material = Enum.Material.Slate
	floorCap.MaterialVariant = wallMat
	floorCap.Parent = arena
	-- Undulating non-flat vaulted ceiling lobes, curved ribs, and organic stalactites.
	local rngCeil =
		Random.new(if stageId == "lungs" then 901 elseif stageId == "liver" then 919 else 887)
	for i = 0, 17 do
		local a = (i / 18) * math.pi * 2 + rngCeil:NextNumber(-0.14, 0.14)
		local rFrac = if i % 3 == 0 then 0.28 elseif i % 3 == 1 then 0.56 else 0.78
		local rad = stagePerimeterRadius(stageId, a) * rFrac
		local cx, cz = math.cos(a) * rad, math.sin(a) * rad
		local cy = ArenaBuilder.getCeilingY(stageId, cx, cz, wallHeight)
		local sx = rngCeil:NextNumber(86, 146)
		local sy = rngCeil:NextNumber(38, 62)
		local sz = rngCeil:NextNumber(82, 140)
		local lobe = makeBlob(
			arena,
			`DomeLobe_{i}`,
			Vector3.new(sx, sy, sz),
			CFrame.new(cx, cy + sy * 0.22, cz)
				* CFrame.Angles(rngCeil:NextNumber(-0.16, 0.16), a, rngCeil:NextNumber(-0.16, 0.16)),
			if i % 2 == 0 then ceilColor else ribColor,
			wallMat,
			Enum.Material.Slate,
			false
		)
		if i % 3 == 0 then
			lobe:SetAttribute("BioPulse", "swell")
			lobe:SetAttribute("BioPhase", i * 0.55)
		end
		table.insert(shiftingTerrain, {
			part = lobe,
			baseY = lobe.Position.Y,
			variantOffsetsY = {
				0,
				math.sin(i * 1.4) * -12.0 - 4.0,
				math.cos(i * 1.8) * 10.0 - 2.0,
				math.sin(i * 2.2 + 0.5) * -14.0,
			},
			targetY = lobe.Position.Y,
			isFloor = false,
			radius = sx * 0.5,
		})
	end
	for i = 1, 14 do
		local a = rngCeil:NextNumber(0, math.pi * 2)
		local rad = stagePerimeterRadius(stageId, a) * rngCeil:NextNumber(0.18, 0.74)
		local sx, sz = math.cos(a) * rad, math.sin(a) * rad
		local cy = ArenaBuilder.getCeilingY(stageId, sx, sz, wallHeight)
		local dropH = rngCeil:NextNumber(20, 44)
		local w = rngCeil:NextNumber(12, 24)
		local st = makeBlob(
			arena,
			`CeilingStalactite_{i}`,
			Vector3.new(w, dropH, w * rngCeil:NextNumber(0.75, 1.25)),
			CFrame.new(sx, cy - dropH * 0.22, sz)
				* CFrame.Angles(rngCeil:NextNumber(-0.12, 0.12), a, rngCeil:NextNumber(-0.12, 0.12)),
			ribColor,
			ribMat,
			Enum.Material.Leather,
			false
		)
		st:SetAttribute("BioPulse", "sway")
		st:SetAttribute("BioPhase", rngCeil:NextNumber(0, math.pi * 2))
		table.insert(shiftingTerrain, {
			part = st,
			baseY = st.Position.Y,
			variantOffsetsY = {
				0,
				math.cos(i * 1.6) * -10.0 - 5.0,
				math.sin(i * 1.9) * 8.0,
				math.cos(i * 2.5) * -12.0 - 3.0,
			},
			targetY = st.Position.Y,
			isFloor = false,
			radius = w * 0.6,
		})
	end

	-- Stationary organic interior cover arches/mounds aligned to the organ chambers.
	local coverCount = if stageId == "liver" then 9 elseif stageId == "lungs" then 8 else 8
	for i = 1, coverCount do
		local theta = (i * 2.39996)
			+ (if stageId == "lungs" then 0.8 elseif stageId == "liver" then 1.9 else 0.1)
		local frac = 0.34 + ((i * 37) % 100) / 100 * 0.24
		local r = stagePerimeterRadius(stageId, theta) * frac
		local px, pz = math.cos(theta) * r, math.sin(theta) * r
		local fy = ArenaBuilder.getFloorY(stageId, px, pz)
		local isPillar = (i % 3 == 0)
		local d = 14 + (i % 4) * 3.5
		local rad = 11 + (i % 4) * 2.2
		if isPillar then
			makeCylinder(
				arena,
				`OrganPillar_{i}`,
				wallHeight + 28,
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
				CFrame.new(px, fy + 14 + (i % 3) * 6, pz),
				wallColorA,
				wallMat,
				Enum.Material.Mud,
				false
			)
			table.insert(
				obstacles,
				{ pos = Vector3.new(px, fy, pz), radius = d * 0.65 + 4.0, topY = wallHeight }
			)
		else
			makeBlob(
				arena,
				`TissueMound_{i}`,
				Vector3.new(rad * 2, rad * 2, rad * 2),
				CFrame.new(px, fy - rad * 0.38, pz),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				true
			)
			table.insert(obstacles, {
				pos = Vector3.new(px, fy, pz),
				radius = rad + 2.5,
				topY = fy + rad * 0.62,
			})
		end
	end

	populateProceduralDetail(
		arena,
		stageId,
		wallHeight,
		ribColor,
		ribMat,
		veinColor,
		Color3.fromRGB(224, 210, 162)
	)
	addAmbientMotes(arena, Vector3.new(0, 46, 0), 155, lightColor)
	addBloodstreamBubbles(arena, stageId, lightColor)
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
		4.5,
		18,
		CFrame.new(pos.X, pos.Y - 3.6, pos.Z),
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
			visual:PivotTo(CFrame.new(pos.X, pos.Y - 2.6, pos.Z))
			visual:SetAttribute("BioPulse", "heartbeat")
			visual.Parent = arena
		end
	end

	local heartLight = Instance.new("PointLight")
	heartLight.Color = lightColor
	heartLight.Brightness = 2.4
	heartLight.Range = 210
	heartLight.Parent = organ

	return organ
end

-- Simple stylized R6-like medical researcher NPC with lab coat & ProximityPrompt.
local function buildDoctorNpc(
	parent: Instance,
	name: string,
	roleTitle: string,
	pos: Vector3,
	facePos: Vector3,
	coatAccent: Color3,
	promptAction: string,
	onTrigger: (player: Player) -> ()
): Model
	local npc = Instance.new("Model")
	npc.Name = name
	local cf = CFrame.lookAt(pos, Vector3.new(facePos.X, pos.Y, facePos.Z))

	local function part(n: string, sz: Vector3, off: CFrame, col: Color3, mat: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = n
		p.Size = sz
		p.CFrame = cf * off
		p.Anchored = true
		p.CanCollide = true
		p.Color = col
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Parent = npc
		return p
	end

	-- Lab coat torso, trousers, legs, arms, head, visor glasses, accent badge.
	part(
		"LeftLeg",
		Vector3.new(0.95, 2.0, 0.95),
		CFrame.new(-0.52, 1.0, 0),
		Color3.fromRGB(58, 72, 86)
	)
	part(
		"RightLeg",
		Vector3.new(0.95, 2.0, 0.95),
		CFrame.new(0.52, 1.0, 0),
		Color3.fromRGB(58, 72, 86)
	)
	local torso = part(
		"Torso",
		Vector3.new(2.2, 2.4, 1.2),
		CFrame.new(0, 3.2, 0),
		Color3.fromRGB(244, 248, 252)
	)
	part(
		"CoatSkirt",
		Vector3.new(2.3, 1.1, 1.3),
		CFrame.new(0, 1.9, 0),
		Color3.fromRGB(240, 245, 250)
	)
	part(
		"LeftArm",
		Vector3.new(0.85, 2.1, 0.85),
		CFrame.new(-1.55, 3.15, 0),
		Color3.fromRGB(244, 248, 252)
	)
	part(
		"RightArm",
		Vector3.new(0.85, 2.1, 0.85),
		CFrame.new(1.55, 3.15, 0),
		Color3.fromRGB(244, 248, 252)
	)
	part(
		"ScrubTie",
		Vector3.new(0.5, 1.4, 0.15),
		CFrame.new(0, 3.3, -0.62),
		coatAccent,
		Enum.Material.Neon
	)
	local head = part(
		"Head",
		Vector3.new(1.55, 1.55, 1.55),
		CFrame.new(0, 5.2, 0),
		Color3.fromRGB(224, 186, 158)
	)
	local hMesh = Instance.new("SpecialMesh")
	hMesh.MeshType = Enum.MeshType.Head
	hMesh.Scale = Vector3.new(1.1, 1.1, 1.1)
	hMesh.Parent = head
	part(
		"Glasses",
		Vector3.new(1.3, 0.34, 0.25),
		CFrame.new(0, 5.28, -0.78),
		Color3.fromRGB(64, 212, 232),
		Enum.Material.Glass
	)
	part(
		"HairCap",
		Vector3.new(1.62, 0.55, 1.62),
		CFrame.new(0, 5.75, 0.08),
		Color3.fromRGB(62, 52, 48)
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = promptAction
	prompt.ObjectText = roleTitle
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Parent = torso
	prompt.Triggered:Connect(onTrigger)

	npc.PrimaryPart = torso
	npc.Parent = parent
	return npc
end

-- Build the clean sterile Hospital / Sci-Fi Research Lab Hub + Patient Bed + Walk-In Test Tube.
local function buildHospitalHub(arena: Folder, stage: Stages.StageDef, callbacks: BuildCallbacks)
	local floor = Instance.new("Part")
	floor.Name = "HubFloor"
	floor.Size = Vector3.new(96, 2, 84)
	floor.Position = HUB_CENTER + Vector3.new(0, -1, 0)
	floor.Anchored = true
	floor.Color = Color3.fromRGB(138, 152, 166)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = arena

	-- Subtle teal floor aisle guide strip leading from spawn to the patient bed.
	local guide = Instance.new("Part")
	guide.Name = "HubAisle"
	guide.Size = Vector3.new(8, 0.08, 44)
	guide.Position = HUB_CENTER + Vector3.new(0, 0.04, 6)
	guide.Anchored = true
	guide.CanCollide = false
	guide.Color = Color3.fromRGB(112, 206, 218)
	guide.Material = Enum.Material.Neon
	guide.Transparency = 0.62
	guide.Parent = arena

	-- Sterile laboratory walls with cyan glass observation strips.
	local wallData = {
		{ Vector3.new(0, 14, -41), Vector3.new(98, 28, 2) },
		{ Vector3.new(0, 14, 41), Vector3.new(98, 28, 2) },
		{ Vector3.new(-48, 14, 0), Vector3.new(2, 28, 84) },
		{ Vector3.new(48, 14, 0), Vector3.new(2, 28, 84) },
	}
	for idx, wd in wallData do
		local w = Instance.new("Part")
		w.Name = `HubWall_{idx}`
		w.Size = wd[2]
		w.Position = HUB_CENTER + wd[1]
		w.Anchored = true
		w.Color = Color3.fromRGB(164, 178, 192)
		w.Material = Enum.Material.SmoothPlastic
		w.Parent = arena
		-- Crisp teal accent band around lab perimeter.
		local band = Instance.new("Part")
		band.Size = Vector3.new(wd[2].X + 0.2, 1.2, wd[2].Z + 0.2)
		band.Position = HUB_CENTER + Vector3.new(wd[1].X, 11, wd[1].Z)
		band.Anchored = true
		band.CanCollide = false
		band.Color = Color3.fromRGB(68, 178, 198)
		band.Material = Enum.Material.Neon
		band.Transparency = 0.40
		band.Parent = arena
	end

	-- Ceiling & soft clinical fluorescent light panels.
	local ceil = Instance.new("Part")
	ceil.Name = "HubCeiling"
	ceil.Size = Vector3.new(98, 2, 84)
	ceil.Position = HUB_CENTER + Vector3.new(0, 28, 0)
	ceil.Anchored = true
	ceil.Color = Color3.fromRGB(184, 198, 210)
	ceil.Material = Enum.Material.SmoothPlastic
	ceil.Parent = arena
	for _, lx in { -22, 0, 22 } do
		for _, lz in { -18, 14 } do
			local panel = Instance.new("Part")
			panel.Size = Vector3.new(12, 0.5, 4)
			panel.Position = HUB_CENTER + Vector3.new(lx, 26.8, lz)
			panel.Anchored = true
			panel.CanCollide = false
			panel.Color = Color3.fromRGB(222, 242, 250)
			panel.Material = Enum.Material.Neon
			panel.Transparency = 0
			panel.Parent = arena
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(214, 234, 246)
			pl.Brightness = 0.58
			pl.Range = 54
			pl.Parent = panel
		end
	end

	local hubSpawn = Instance.new("SpawnLocation")
	hubSpawn.Name = "HubSpawn"
	hubSpawn.Size = Vector3.new(8, 0.4, 8)
	hubSpawn.Position = HUB_CENTER + Vector3.new(0, 0.2, 26)
	hubSpawn.Anchored = true
	hubSpawn.Neutral = true
	hubSpawn.Color = Color3.fromRGB(92, 198, 214)
	hubSpawn.Material = Enum.Material.Neon
	hubSpawn.Transparency = 0.55
	hubSpawn.Parent = arena

	-- HIGH-FIDELITY PATIENT #07 & HOSPITAL BED (Deploy trigger lives here!).
	local bedPos = HUB_CENTER + Vector3.new(0, 0, -24)
	local function bedPart(
		n: string,
		sz: Vector3,
		off: Vector3,
		col: Color3,
		mat: Enum.Material?
	): Part
		local p = Instance.new("Part")
		p.Name = n
		p.Size = sz
		p.Position = bedPos + off
		p.Anchored = true
		p.Color = col
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Parent = arena
		return p
	end
	-- Bed frame, recessed headboard/footboard, side rails, caster legs.
	bedPart(
		"BedFrame",
		Vector3.new(8.2, 1.0, 15.4),
		Vector3.new(0, 2.2, 0),
		Color3.fromRGB(96, 114, 128),
		Enum.Material.Metal
	)
	for _, cx in { -3.5, 3.5 } do
		for _, cz in { -6.5, 6.5 } do
			bedPart(
				"BedLeg",
				Vector3.new(0.45, 2.0, 0.45),
				Vector3.new(cx, 1.1, cz),
				Color3.fromRGB(132, 146, 158),
				Enum.Material.Metal
			)
			local wheel = bedPart(
				"BedWheel",
				Vector3.new(0.65, 0.65, 0.65),
				Vector3.new(cx, 0.32, cz),
				Color3.fromRGB(36, 42, 48),
				Enum.Material.Rubber
			)
			wheel.Shape = Enum.PartType.Ball
		end
	end
	for _, sx in { -4.0, 4.0 } do
		bedPart(
			"BedRailTop",
			Vector3.new(0.22, 0.25, 8.8),
			Vector3.new(sx, 4.5, -1.6),
			Color3.fromRGB(186, 198, 210),
			Enum.Material.Metal
		)
		for _, sz in { -5.2, -1.6, 2.0 } do
			bedPart(
				"BedRailPost",
				Vector3.new(0.2, 1.8, 0.2),
				Vector3.new(sx, 3.6, sz),
				Color3.fromRGB(168, 182, 196),
				Enum.Material.Metal
			)
		end
	end
	bedPart(
		"BedHeadboard",
		Vector3.new(8.4, 5.4, 0.8),
		Vector3.new(0, 3.8, -7.5),
		Color3.fromRGB(148, 166, 180)
	)
	bedPart(
		"BedHeadPanel",
		Vector3.new(7.2, 3.2, 0.2),
		Vector3.new(0, 4.2, -7.05),
		Color3.fromRGB(108, 178, 194)
	)
	bedPart(
		"BedFootboard",
		Vector3.new(8.4, 3.4, 0.8),
		Vector3.new(0, 2.8, 7.5),
		Color3.fromRGB(148, 166, 180)
	)
	bedPart(
		"BedMattress",
		Vector3.new(7.5, 1.1, 14.0),
		Vector3.new(0, 3.2, 0),
		Color3.fromRGB(232, 238, 242)
	)
	bedPart(
		"BedPillow",
		Vector3.new(5.2, 0.95, 2.8),
		Vector3.new(0, 4.05, -5.0),
		Color3.fromRGB(248, 250, 252)
	)
	-- Articulated resting patient silhouette (gown, layered blanket, knees, arms, IV patch, O2 mask).
	local pTorso = bedPart(
		"PatientTorso",
		Vector3.new(3.1, 1.35, 3.6),
		Vector3.new(0, 4.15, -2.0),
		Color3.fromRGB(178, 212, 224),
		Enum.Material.Fabric
	)
	bedPart(
		"PatientBlanketFold",
		Vector3.new(6.9, 1.5, 1.2),
		Vector3.new(0, 4.22, -0.8),
		Color3.fromRGB(224, 236, 242),
		Enum.Material.Fabric
	)
	bedPart(
		"PatientBlanket",
		Vector3.new(6.9, 1.65, 7.6),
		Vector3.new(0, 4.15, 2.8),
		Color3.fromRGB(58, 144, 162),
		Enum.Material.Fabric
	)
	local pKnees = bedPart(
		"PatientKneeMound",
		Vector3.new(5.2, 1.2, 2.6),
		Vector3.new(0, 4.65, 2.4),
		Color3.fromRGB(52, 134, 152),
		Enum.Material.Fabric
	)
	pKnees.Shape = Enum.PartType.Ball
	for _, ax in { -2.1, 2.1 } do
		bedPart(
			"PatientArm",
			Vector3.new(0.85, 0.85, 3.6),
			Vector3.new(ax, 4.2, -1.6),
			Color3.fromRGB(218, 182, 154)
		)
	end
	bedPart(
		"PatientIvPatch",
		Vector3.new(0.95, 0.25, 0.8),
		Vector3.new(-2.1, 4.66, -0.4),
		Color3.fromRGB(246, 248, 250)
	)
	local pHead = bedPart(
		"PatientHead",
		Vector3.new(2.05, 2.05, 2.05),
		Vector3.new(0, 4.82, -4.8),
		Color3.fromRGB(218, 182, 154)
	)
	pHead.Shape = Enum.PartType.Ball
	local pHair = bedPart(
		"PatientHair",
		Vector3.new(2.15, 1.1, 2.05),
		Vector3.new(0, 5.18, -5.05),
		Color3.fromRGB(56, 46, 42)
	)
	pHair.Shape = Enum.PartType.Ball
	local o2Mask = bedPart(
		"OxygenMask",
		Vector3.new(0.95, 0.65, 0.68),
		Vector3.new(0, 4.72, -3.86),
		Color3.fromRGB(190, 236, 248),
		Enum.Material.Glass
	)
	o2Mask.Transparency = 0.35
	o2Mask.Shape = Enum.PartType.Ball

	-- Rolling IV drip stand, glowing saline bag, and tubing down to patient's left arm.
	bedPart(
		"IvBase",
		Vector3.new(2.6, 0.25, 2.6),
		Vector3.new(-6.0, 0.12, -3.6),
		Color3.fromRGB(152, 166, 178),
		Enum.Material.Metal
	)
	bedPart(
		"IvPole",
		Vector3.new(0.3, 10.5, 0.3),
		Vector3.new(-6.0, 5.25, -3.6),
		Color3.fromRGB(198, 208, 216),
		Enum.Material.Metal
	)
	bedPart(
		"IvCrossbar",
		Vector3.new(1.8, 0.2, 0.2),
		Vector3.new(-5.4, 10.2, -3.6),
		Color3.fromRGB(198, 208, 216),
		Enum.Material.Metal
	)
	bedPart(
		"IvBag",
		Vector3.new(1.1, 1.9, 0.52),
		Vector3.new(-5.0, 9.1, -3.6),
		Color3.fromRGB(128, 236, 248),
		Enum.Material.Neon
	).Transparency =
		0.22
	bedPart(
		"IvTubeTop",
		Vector3.new(0.12, 4.4, 0.12),
		Vector3.new(-4.8, 6.2, -3.4),
		Color3.fromRGB(200, 238, 248),
		Enum.Material.Glass
	)
	local ivLine = bedPart(
		"IvTubeArm",
		Vector3.new(0.12, 0.12, 3.8),
		Vector3.new(-3.45, 4.48, -1.9),
		Color3.fromRGB(200, 238, 248),
		Enum.Material.Glass
	)
	ivLine.CFrame = CFrame.lookAt(
		bedPos + Vector3.new(-3.45, 4.48, -1.9),
		bedPos + Vector3.new(-2.1, 4.62, -0.4)
	)

	-- Bedside ECG heart-rate monitor + chest lead cable.
	local mon = bedPart(
		"VitalsMonitor",
		Vector3.new(4.6, 3.4, 1.2),
		Vector3.new(7.4, 6.4, -4.6),
		Color3.fromRGB(32, 42, 52),
		Enum.Material.Metal
	)
	bedPart(
		"MonitorStand",
		Vector3.new(0.45, 5.0, 0.45),
		Vector3.new(7.4, 2.5, -4.6),
		Color3.fromRGB(178, 188, 198),
		Enum.Material.Metal
	)
	bedPart(
		"MonitorBase",
		Vector3.new(2.8, 0.3, 2.8),
		Vector3.new(7.4, 0.15, -4.6),
		Color3.fromRGB(132, 146, 158),
		Enum.Material.Metal
	)
	local ecgLead = bedPart(
		"EcgCable",
		Vector3.new(0.1, 0.1, 7.6),
		Vector3.new(3.7, 4.6, -3.3),
		Color3.fromRGB(82, 224, 152)
	)
	ecgLead.CFrame =
		CFrame.lookAt(bedPos + Vector3.new(3.7, 4.6, -3.3), bedPos + Vector3.new(0.4, 4.5, -2.0))
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.Parent = mon
	local vitals = Instance.new("TextLabel")
	vitals.Size = UDim2.fromScale(1, 1)
	vitals.BackgroundColor3 = Color3.fromRGB(12, 24, 28)
	vitals.TextColor3 = Color3.fromRGB(92, 238, 162)
	vitals.Font = Enum.Font.FredokaOne
	vitals.TextScaled = true
	vitals.Text = `PATIENT #07\nORGAN: {stage.shortLabel}\nHR 118  --/\\/\\--/\\/\\--`
	vitals.Parent = sg

	-- Deploy ProximityPrompt directly on Patient #07!
	local deployPrompt = Instance.new("ProximityPrompt")
	deployPrompt.ActionText = "Enter Patient"
	deployPrompt.ObjectText = `Patient #07 · {stage.shortLabel}`
	deployPrompt.MaxActivationDistance = 16
	deployPrompt.HoldDuration = 0
	deployPrompt.RequiresLineOfSight = false
	deployPrompt.Parent = pTorso
	deployPrompt.Triggered:Connect(function(plr)
		callbacks.onDeploy(plr)
	end)

	-- ENEMY SPECIMEN GLASS TEST TUBES (6 real pathogen models floating inside backlit fluid!).
	local specimens = {
		{
			asset = "EColiModel",
			name = "E. COLI",
			tint = Color3.fromRGB(186, 132, 238),
			x = -36,
			z = -34,
		},
		{
			asset = "StaphModel",
			name = "STAPH",
			tint = Color3.fromRGB(246, 206, 98),
			x = -24,
			z = -34,
		},
		{
			asset = "StrepModel",
			name = "STREP",
			tint = Color3.fromRGB(112, 198, 246),
			x = -12,
			z = -34,
		},
		{
			asset = "TuberculosisModel",
			name = "TB",
			tint = Color3.fromRGB(172, 224, 188),
			x = 12,
			z = -34,
		},
		{
			asset = "SalmonellaModel",
			name = "SALMONELLA",
			tint = Color3.fromRGB(238, 146, 108),
			x = 24,
			z = -34,
		},
		{
			asset = "KlebsiellaModel",
			name = "KLEBSIELLA",
			tint = Color3.fromRGB(168, 228, 118),
			x = 36,
			z = -34,
		},
	}
	local hubAssets = ReplicatedStorage:FindFirstChild("Assets")
	for _, spec in specimens do
		local sp = HUB_CENTER + Vector3.new(spec.x, 0, spec.z)
		makeCylinder(
			arena,
			`SpecBase_{spec.name}`,
			1.8,
			5.4,
			CFrame.new(sp + Vector3.new(0, 0.9, 0)),
			Color3.fromRGB(112, 128, 142),
			"__none__",
			Enum.Material.Metal,
			true
		)
		local glass = makeCylinder(
			arena,
			`SpecTube_{spec.name}`,
			11.5,
			4.6,
			CFrame.new(sp + Vector3.new(0, 7.5, 0)),
			spec.tint,
			"__none__",
			Enum.Material.Glass,
			false
		)
		glass.Transparency = 0.68
		glass.CanQuery = false
		local fluid = makeCylinder(
			arena,
			`SpecFluid_{spec.name}`,
			9.4,
			4.0,
			CFrame.new(sp + Vector3.new(0, 6.6, 0)),
			spec.tint,
			"__none__",
			Enum.Material.Neon,
			false
		)
		fluid.Transparency = 0.80
		fluid.CanQuery = false
		makeCylinder(
			arena,
			`SpecCap_{spec.name}`,
			1.2,
			5.2,
			CFrame.new(sp + Vector3.new(0, 13.7, 0)),
			Color3.fromRGB(98, 114, 128),
			"__none__",
			Enum.Material.Metal,
			false
		).CanQuery =
			false
		local tpl = hubAssets and hubAssets:FindFirstChild(spec.asset)
		if tpl and tpl:IsA("Model") then
			local clone = tpl:Clone()
			clone.Name = `Specimen_{spec.name}`
			clone:ScaleTo(clone:GetScale() * 1.15)
			clone:PivotTo(
				CFrame.new(sp + Vector3.new(0, 6.8, 0)) * CFrame.Angles(0, math.rad(15), 0)
			)
			for _, d in clone:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
				end
			end
			clone:SetAttribute("BioPulse", "sway")
			clone:SetAttribute("BioPhase", spec.x * 0.1)
			clone.Parent = arena
		end
		local plaque = Instance.new("Part")
		plaque.Name = `SpecPlaque_{spec.name}`
		plaque.Size = Vector3.new(4.2, 1.1, 0.25)
		plaque.Position = sp + Vector3.new(0, 1.1, 2.75)
		plaque.Anchored = true
		plaque.CanCollide = false
		plaque.Color = Color3.fromRGB(32, 44, 54)
		plaque.Material = Enum.Material.Metal
		plaque.Parent = arena
		addSurfacePlaque(
			plaque,
			Enum.NormalId.Back,
			spec.name,
			Color3.fromRGB(20, 30, 38),
			spec.tint
		)
	end

	-- Lively Hospital Lab Props: side bench w/ microscope, rolling medical cart, bio-cabinet, potted plant, chairs.
	local function labProp(
		n: string,
		sz: Vector3,
		off: Vector3,
		col: Color3,
		mat: Enum.Material?
	): Part
		local p = Instance.new("Part")
		p.Name = n
		p.Size = sz
		p.Position = HUB_CENTER + off
		p.Anchored = true
		p.Color = col
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Parent = arena
		return p
	end
	-- East wall bench + microscope + glowing vial rack.
	labProp(
		"LabBench",
		Vector3.new(4.8, 3.4, 18),
		Vector3.new(43, 1.7, -8),
		Color3.fromRGB(168, 186, 198)
	)
	labProp(
		"LabBenchTop",
		Vector3.new(5.2, 0.35, 18.4),
		Vector3.new(43, 3.55, -8),
		Color3.fromRGB(224, 234, 240)
	)
	labProp(
		"MicroscopeBase",
		Vector3.new(1.6, 0.35, 2.0),
		Vector3.new(43, 3.9, -12),
		Color3.fromRGB(64, 78, 92),
		Enum.Material.Metal
	)
	labProp(
		"MicroscopeArm",
		Vector3.new(0.45, 2.4, 0.45),
		Vector3.new(43.5, 5.1, -12.6),
		Color3.fromRGB(218, 226, 232),
		Enum.Material.Metal
	)
	labProp(
		"MicroscopeTube",
		Vector3.new(0.4, 1.6, 0.4),
		Vector3.new(42.8, 5.8, -11.9),
		Color3.fromRGB(48, 58, 68),
		Enum.Material.Metal
	)
	for v = -2, 2 do
		labProp(
			`BenchVial_{v}`,
			Vector3.new(0.45, 1.2, 0.45),
			Vector3.new(42.8, 4.3, -4 + v * 0.9),
			Color3.fromRGB(92, 212, 232),
			Enum.Material.Neon
		).Transparency =
			0.25
	end
	-- Rolling medical cart near patient bed.
	labProp(
		"MedCartTop",
		Vector3.new(3.2, 0.25, 4.4),
		Vector3.new(12, 3.4, -18),
		Color3.fromRGB(204, 216, 226),
		Enum.Material.Metal
	)
	labProp(
		"MedCartBot",
		Vector3.new(3.2, 0.25, 4.4),
		Vector3.new(12, 1.3, -18),
		Color3.fromRGB(168, 182, 194),
		Enum.Material.Metal
	)
	labProp(
		"MedCartBox",
		Vector3.new(1.6, 0.9, 1.6),
		Vector3.new(12, 3.95, -17.2),
		Color3.fromRGB(238, 118, 134)
	)
	-- Bio-containment storage cabinet on west wall.
	labProp(
		"BioCabinet",
		Vector3.new(4.0, 11.0, 14.0),
		Vector3.new(-44, 5.5, -14),
		Color3.fromRGB(118, 142, 158),
		Enum.Material.Metal
	)
	labProp(
		"BioCabinetDoor",
		Vector3.new(0.25, 9.2, 11.8),
		Vector3.new(-41.9, 5.5, -14),
		Color3.fromRGB(162, 218, 228),
		Enum.Material.Glass
	).Transparency =
		0.42
	-- Wall diagnostic screen echoing target organ.
	local wallMon = labProp(
		"WallDiagScreen",
		Vector3.new(1.0, 6.0, 11.0),
		Vector3.new(46.5, 11.5, 10),
		Color3.fromRGB(26, 36, 46),
		Enum.Material.Metal
	)
	local wsg = Instance.new("SurfaceGui")
	wsg.Face = Enum.NormalId.Left
	wsg.Parent = wallMon
	local wlbl = Instance.new("TextLabel")
	wlbl.Size = UDim2.fromScale(1, 1)
	wlbl.BackgroundColor3 = Color3.fromRGB(14, 26, 34)
	wlbl.TextColor3 = Color3.fromRGB(128, 232, 246)
	wlbl.Font = Enum.Font.FredokaOne
	wlbl.TextScaled = true
	wlbl.Text = `DIAGNOSTICS\n{stage.organName}\nCONTAINMENT READY`
	wlbl.Parent = wsg
	-- Waiting chairs & potted biotech fern for warmth.
	for _, cz in { 18, 26 } do
		labProp(
			`ChairSeat_{cz}`,
			Vector3.new(2.8, 0.45, 2.8),
			Vector3.new(38, 1.8, cz),
			Color3.fromRGB(68, 136, 156)
		)
		labProp(
			`ChairBack_{cz}`,
			Vector3.new(0.45, 2.6, 2.8),
			Vector3.new(39.2, 3.1, cz),
			Color3.fromRGB(58, 118, 136)
		)
		labProp(
			`ChairLeg_{cz}`,
			Vector3.new(0.4, 1.6, 0.4),
			Vector3.new(38, 0.8, cz),
			Color3.fromRGB(124, 138, 152),
			Enum.Material.Metal
		)
	end
	makeCylinder(
		arena,
		"PlanterPot",
		2.8,
		3.8,
		CFrame.new(HUB_CENTER + Vector3.new(36, 1.4, 32)),
		Color3.fromRGB(218, 224, 230),
		"__none__",
		Enum.Material.SmoothPlastic,
		true
	)
	local foliage = labProp(
		"PlanterFern",
		Vector3.new(4.4, 4.2, 4.4),
		Vector3.new(36, 4.2, 32),
		Color3.fromRGB(78, 168, 112),
		Enum.Material.Grass
	)
	foliage.Shape = Enum.PartType.Ball

	-- Class Selection NPC (left) & Level/Organ Selection NPC (right).
	buildDoctorNpc(
		arena,
		"NpcClassSelect",
		"DR. RYAN · IMMUNOLOGY",
		HUB_CENTER + Vector3.new(-20, 0, -2),
		HUB_SPAWN_POS,
		Color3.fromRGB(82, 206, 238),
		"Select Class",
		function(plr)
			callbacks.onOpenMenu(plr, "class")
		end
	)
	local classDesk = Instance.new("Part")
	classDesk.Size = Vector3.new(5.5, 3.4, 2.8)
	classDesk.Position = HUB_CENTER + Vector3.new(-20, 1.7, 2.5)
	classDesk.Anchored = true
	classDesk.Color = Color3.fromRGB(114, 148, 168)
	classDesk.Parent = arena
	addSurfacePlaque(classDesk, Enum.NormalId.Back, "DR. RYAN\nIMMUNOLOGY")

	buildDoctorNpc(
		arena,
		"NpcStageSelect",
		"DR. BERNSTEIN · DIAGNOSTICS",
		HUB_CENTER + Vector3.new(20, 0, -2),
		HUB_SPAWN_POS,
		Color3.fromRGB(238, 118, 134),
		"Diagnostic Scan",
		function(plr)
			callbacks.onOpenMenu(plr, "stage")
		end
	)
	local stageDesk = Instance.new("Part")
	stageDesk.Size = Vector3.new(5.5, 3.4, 2.8)
	stageDesk.Position = HUB_CENTER + Vector3.new(20, 1.7, 2.5)
	stageDesk.Anchored = true
	stageDesk.Color = Color3.fromRGB(114, 148, 168)
	stageDesk.Parent = arena
	addSurfacePlaque(stageDesk, Enum.NormalId.Back, "DR. BERNSTEIN\nDIAGNOSTICS")

	-- GIANT WALK-IN GLASS TEST TUBE PORTAL leading to the Testing Lab!
	local tubePos = HUB_CENTER + Vector3.new(-32, 0, 20)
	local tubeBase = makeCylinder(
		arena,
		"TestTubeBase",
		1.4,
		14,
		CFrame.new(tubePos + Vector3.new(0, 0.7, 0)),
		Color3.fromRGB(168, 182, 196),
		"__none__",
		Enum.Material.Metal,
		true
	)
	local tubeGlass = makeCylinder(
		arena,
		"TestTubeWall",
		20,
		12.6,
		CFrame.new(tubePos + Vector3.new(0, 10.6, 0)),
		Color3.fromRGB(142, 232, 246),
		"__none__",
		Enum.Material.Glass,
		false
	)
	tubeGlass.Transparency = 0.62
	tubeGlass.CanQuery = false
	local tubeCap = makeCylinder(
		arena,
		"TestTubeCap",
		1.8,
		14.2,
		CFrame.new(tubePos + Vector3.new(0, 21.2, 0)),
		Color3.fromRGB(142, 160, 176),
		"__none__",
		Enum.Material.Metal,
		false
	)
	tubeCap.CanQuery = false
	local tubeEm = Instance.new("ParticleEmitter")
	tubeEm.Color = ColorSequence.new(Color3.fromRGB(132, 242, 255), Color3.fromRGB(255, 255, 255))
	tubeEm.Size = NumberSequence.new(0.45, 0)
	tubeEm.Transparency = NumberSequence.new(0.2, 1)
	tubeEm.Rate = 20
	tubeEm.Speed = NumberRange.new(3, 7)
	tubeEm.Lifetime = NumberRange.new(2, 3.5)
	tubeEm.Parent = tubeBase
	local labSign = Instance.new("Part")
	labSign.Name = "TestTubeSign"
	labSign.Size = Vector3.new(7.4, 1.9, 0.35)
	labSign.CFrame = CFrame.new(tubePos + Vector3.new(4.2, 2.2, 5.2))
		* CFrame.Angles(0, math.rad(35), 0)
	labSign.Anchored = true
	labSign.CanCollide = false
	labSign.Color = Color3.fromRGB(36, 48, 58)
	labSign.Material = Enum.Material.Metal
	labSign.Parent = arena
	addSurfacePlaque(
		labSign,
		Enum.NormalId.Back,
		"TESTING LAB",
		Color3.fromRGB(16, 30, 38),
		Color3.fromRGB(132, 242, 255)
	)
	local trigger = Instance.new("Part")
	trigger.Name = "TestTubeTrigger"
	trigger.Size = Vector3.new(9.5, 10, 9.5)
	trigger.Position = tubePos + Vector3.new(0, 5.2, 0)
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.Transparency = 1
	trigger.Parent = arena
	trigger.Touched:Connect(function(hit)
		if not callbacks.isHubPhase() then
			return
		end
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onEnterLab(plr)
		end
	end)
end

-- Build the Testing Lab as a giant illuminated walk-in glass test tube chamber.
local function buildTestTubeLab(arena: Folder, callbacks: BuildCallbacks)
	makeCylinder(
		arena,
		"LabFloor",
		2.5,
		138,
		CFrame.new(LAB_CENTER + Vector3.new(0, -1.25, 0)),
		Color3.fromRGB(106, 134, 148),
		"__none__",
		Enum.Material.SmoothPlastic,
		true
	)
	makeCylinder(
		arena,
		"LabRimBase",
		3.5,
		144,
		CFrame.new(LAB_CENTER + Vector3.new(0, -1.85, 0)),
		Color3.fromRGB(92, 112, 126),
		"__none__",
		Enum.Material.Metal,
		true
	).Transparency =
		0.05
	-- Translucent curved glass tube walls with a soft clinical outer backdrop cylinder.
	local outer = Instance.new("Part")
	outer.Name = "LabExteriorBackdrop"
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(52, 162, 162)
	outer.CFrame = CFrame.new(LAB_CENTER + Vector3.new(0, 24, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.Material = Enum.Material.SmoothPlastic
	outer.Color = Color3.fromRGB(48, 76, 88)
	outer.Parent = arena
	local segs = 28
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		local x = LAB_CENTER.X + math.cos(a) * 66
		local z = LAB_CENTER.Z + math.sin(a) * 66
		local wall = makeCylinder(
			arena,
			`LabTubeWall_{i}`,
			42,
			18,
			CFrame.new(x, 21, z),
			Color3.fromRGB(118, 214, 232),
			"__none__",
			Enum.Material.Glass,
			true
		)
		wall.Transparency = 0.72
	end
	local lid = makeCylinder(
		arena,
		"LabCap",
		4,
		142,
		CFrame.new(LAB_CENTER + Vector3.new(0, 44, 0)),
		Color3.fromRGB(96, 116, 130),
		"__none__",
		Enum.Material.Metal,
		false
	)
	local lamp = makeBlob(
		arena,
		"LabLight",
		Vector3.new(18, 4, 18),
		CFrame.new(LAB_CENTER + Vector3.new(0, 40, 0)),
		Color3.fromRGB(204, 242, 252),
		"__none__",
		Enum.Material.Neon,
		false
	)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(204, 238, 250)
	pl.Brightness = 1.45
	pl.Range = 135
	pl.Parent = lamp
	local _ = lid

	-- Walk-in return-to-Hub mini glass tube exit.
	local exitPos = LAB_CENTER + Vector3.new(0, 0, 50)
	local exitBase = makeCylinder(
		arena,
		"LabExitPad",
		1.2,
		13,
		CFrame.new(exitPos + Vector3.new(0, 0.6, 0)),
		Color3.fromRGB(92, 222, 134),
		"__none__",
		Enum.Material.Neon,
		true
	)
	exitBase.Transparency = 0.25
	addPadSurfaceText(exitBase, "HUB", 90)
	exitBase.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onReturnHub(plr)
		end
	end)
end

function ArenaBuilder.buildWorld(stageId: string, callbacks: BuildCallbacks): BuiltWorld
	local obstacles: { CoverObstacle } = {}
	local shiftingTerrain: { ShiftingTerrain } = {}
	local breathingParts: { BreathingPart } = {}
	local spawnPoints: { SpawnPoint } = {}
	local stagePads: { [string]: BasePart } = {}
	local wallHeight = 122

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

	Lighting.ClockTime = 12
	Lighting.GlobalShadows = false
	Lighting.EnvironmentDiffuseScale = 0.72
	if stage.shape == "corridors" then
		wallHeight = 116
		tuneAtmosphere(Color3.fromRGB(242, 238, 244))
		Lighting.Brightness = 1.65
		Lighting.Ambient = Color3.fromRGB(142, 134, 148)
		Lighting.OutdoorAmbient = Color3.fromRGB(118, 110, 126)
		Lighting.FogColor = Color3.fromRGB(88, 78, 96)
		Lighting.FogStart = 180
		Lighting.FogEnd = 640
		buildOrganicChamber(
			arena,
			"lungs",
			Color3.fromRGB(186, 178, 184),
			"AlveolarMembrane",
			Color3.fromRGB(190, 182, 188),
			Color3.fromRGB(172, 162, 170),
			"AlveolarMembrane",
			Color3.fromRGB(172, 154, 164),
			"CardiacRib",
			Color3.fromRGB(102, 92, 102),
			Color3.fromRGB(206, 212, 232),
			Color3.fromRGB(178, 134, 172),
			wallHeight,
			obstacles,
			shiftingTerrain,
			breathingParts,
			spawnPoints
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, ArenaBuilder.getFloorY("lungs", 0, 0) + 4.0, 0),
			Color3.fromRGB(132, 96, 112),
			Color3.fromRGB(196, 128, 152),
			Color3.fromRGB(206, 212, 232),
			"AlveolarMembrane"
		)
	elseif stage.shape == "hex_hall" then
		wallHeight = 120
		tuneAtmosphere(Color3.fromRGB(244, 238, 232))
		Lighting.Brightness = 1.65
		Lighting.Ambient = Color3.fromRGB(146, 124, 114)
		Lighting.OutdoorAmbient = Color3.fromRGB(122, 102, 92)
		Lighting.FogColor = Color3.fromRGB(92, 72, 64)
		Lighting.FogStart = 180
		Lighting.FogEnd = 640
		buildOrganicChamber(
			arena,
			"liver",
			Color3.fromRGB(194, 178, 170),
			"HepaticTissue",
			Color3.fromRGB(192, 174, 166),
			Color3.fromRGB(176, 158, 150),
			"HepaticTissue",
			Color3.fromRGB(178, 146, 132),
			"CardiacRib",
			Color3.fromRGB(108, 82, 72),
			Color3.fromRGB(224, 194, 152),
			Color3.fromRGB(208, 144, 102),
			wallHeight,
			obstacles,
			shiftingTerrain,
			breathingParts,
			spawnPoints
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, ArenaBuilder.getFloorY("liver", 0, 0) + 4.0, 0),
			Color3.fromRGB(134, 84, 66),
			Color3.fromRGB(186, 106, 76),
			Color3.fromRGB(228, 198, 156),
			"HepaticTissue"
		)
	else
		wallHeight = 122
		tuneAtmosphere(Color3.fromRGB(244, 236, 238))
		Lighting.Brightness = 1.65
		Lighting.Ambient = Color3.fromRGB(148, 118, 126)
		Lighting.OutdoorAmbient = Color3.fromRGB(124, 96, 104)
		Lighting.FogColor = Color3.fromRGB(94, 68, 76)
		Lighting.FogStart = 180
		Lighting.FogEnd = 640
		buildOrganicChamber(
			arena,
			"heart",
			Color3.fromRGB(196, 178, 182),
			"CardiacTissue",
			Color3.fromRGB(192, 174, 178),
			Color3.fromRGB(174, 156, 162),
			"CardiacTissue",
			Color3.fromRGB(184, 154, 162),
			"CardiacRib",
			Color3.fromRGB(106, 74, 82),
			Color3.fromRGB(224, 164, 176),
			Color3.fromRGB(204, 114, 134),
			wallHeight,
			obstacles,
			shiftingTerrain,
			breathingParts,
			spawnPoints
		)
		organPart = placeOrganObjective(
			arena,
			assets,
			stage,
			Vector3.new(0, ArenaBuilder.getFloorY("heart", 0, 0) + 4.0, 0),
			Color3.fromRGB(122, 62, 76),
			Color3.fromRGB(194, 78, 98),
			Color3.fromRGB(232, 192, 200),
			"CardiacTissue"
		)
	end

	buildHospitalHub(arena, stage, callbacks)
	buildTestTubeLab(arena, callbacks)

	local allyModel = Instance.new("Model")
	allyModel.Name = "AllyDummy"
	allyModel:SetAttribute("IsAllyDummy", true)
	local allyRoot = makeBlob(
		allyModel,
		"HumanoidRootPart",
		Vector3.new(4.2, 4.2, 4.2),
		CFrame.new(LAB_CENTER + Vector3.new(-24, 2.2, 2)),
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
	addSurfacePlaque(
		allyRoot,
		Enum.NormalId.Back,
		"ALLY",
		Color3.fromRGB(28, 72, 48),
		Color3.fromRGB(220, 255, 232)
	)

	return {
		organPart = organPart,
		obstacles = obstacles,
		shiftingTerrain = shiftingTerrain,
		breathingParts = breathingParts,
		spawnPoints = spawnPoints,
		wallHeight = wallHeight,
		hubCenter = HUB_CENTER,
		hubSpawnPos = HUB_SPAWN_POS,
		arenaSpawnPos = Vector3.new(0, ArenaBuilder.getFloorY(stageId, 0, 28) + 6, 28),
		labCenter = LAB_CENTER,
		labSpawnPos = LAB_SPAWN_POS,
		allyDummy = allyModel,
		stagePads = stagePads,
	}
end

-- Clearance-checked 3D spawn sampling preferring wall tunnels, floor burrows, and ceiling caverns.
function ArenaBuilder.sampleSpawn(
	stageId: string,
	obstacles: { CoverObstacle }?,
	enemyRadius: number?,
	spawnPoints: { SpawnPoint }?
): Vector3
	if spawnPoints and #spawnPoints > 0 then
		local sp = spawnPoints[math.random(1, #spawnPoints)]
		local jitter = Vector3.new(math.random(-3, 3), math.random(-2, 2), math.random(-3, 3))
		if sp.kind == "floor" then
			jitter = Vector3.new(math.random(-3, 3), math.random(0, 4), math.random(-3, 3))
		elseif sp.kind == "ceiling" then
			jitter = Vector3.new(math.random(-4, 4), math.random(-4, 0), math.random(-4, 4))
		end
		return sp.pos + jitter
	end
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
			return Vector3.new(x, ArenaBuilder.getFloorY(stageId, x, z) + math.random(6, 48), z)
		end
	end
	local theta = math.random() * math.pi * 2
	local r = stagePerimeterRadius(stageId, theta) * 0.68
	local x, z = math.cos(theta) * r, math.sin(theta) * r
	return Vector3.new(x, ArenaBuilder.getFloorY(stageId, x, z) + 22, z)
end

return ArenaBuilder
