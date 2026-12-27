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
	onDeploy: (player: Player) -> (),
	onEnterLab: (player: Player) -> (),
	onReturnHub: (player: Player) -> (),
	isHubPhase: () -> boolean,
}

export type BuiltWorld = {
	organPart: BasePart,
	obstacles: { CoverObstacle },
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

-- Smooth analytical undulating terrain height so floor hills, slopes, and bumps have no flat planes.
function ArenaBuilder.getFloorY(stageId: string, x: number, z: number): number
	local phase = if stageId == "lungs" then 1.4 elseif stageId == "liver" then 2.6 else 0.3
	local dist = math.sqrt(x * x + z * z)
	local bowl = math.clamp((dist - 22) / 170, 0, 1) * 11.0
	local swell = math.sin(x * 0.032 + phase) * math.cos(z * 0.030 - phase) * 5.2
		+ math.sin((x + z) * 0.022 + phase * 0.7) * 3.4
	local crest = math.max(0, 1 - dist / 28) * 3.5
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
	makeHillDome(
		arena,
		"FloorCenterCrest",
		0,
		ArenaBuilder.getFloorY(stageId, 0, 0),
		0,
		155,
		floorColor,
		floorMat,
		Enum.Material.Slate
	)
	for ring = 1, 3 do
		local count = if ring == 1 then 10 elseif ring == 2 then 14 else 16
		local rFrac = if ring == 1 then 0.30 elseif ring == 2 then 0.58 else 0.84
		for i = 0, count - 1 do
			local theta = (i / count) * math.pi * 2 + ring * 0.42 + rngFloor:NextNumber(-0.14, 0.14)
			local r = stagePerimeterRadius(stageId, theta)
				* (rFrac + rngFloor:NextNumber(-0.06, 0.06))
			local x, z = math.cos(theta) * r, math.sin(theta) * r
			local surfY = ArenaBuilder.getFloorY(stageId, x, z)
			local rad = rngFloor:NextNumber(88, 128)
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
			-- Give outer ring hills a very gentle slow breathing heave (organic terrain movement).
			if ring == 2 and i % 3 == 0 then
				table.insert(breathingParts, {
					part = hill,
					basePos = hill.Position,
					phase = rngFloor:NextNumber(0, math.pi * 2),
					amp = 1.65,
					freq = 0.72,
				})
			end
		end
	end
	-- Gentle low breathing floor cushions (shallow slope so players glide straight over without jumping).
	for i = 1, 14 do
		local a = rngFloor:NextNumber(0, math.pi * 2)
		local r = stagePerimeterRadius(stageId, a) * rngFloor:NextNumber(0.24, 0.80)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local surfY = ArenaBuilder.getFloorY(stageId, x, z)
		local rad = rngFloor:NextNumber(34, 48)
		local bump = makeHillDome(
			arena,
			`FloorBump_{i}`,
			x,
			surfY + 2.2,
			z,
			rad,
			ribColor,
			ribMat,
			Enum.Material.Leather
		)
		if i % 2 == 0 then
			table.insert(breathingParts, {
				part = bump,
				basePos = bump.Position,
				phase = rngFloor:NextNumber(0, math.pi * 2),
				amp = 1.35,
				freq = 0.95,
			})
		end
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
			hVar + 18,
			diam,
			CFrame.new(x, hVar * 0.42, z)
				* CFrame.Angles(math.sin(i * 0.9) * 0.08, 0, math.cos(i * 1.3) * 0.08),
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

		if i % 7 == 1 then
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
			lamp.Transparency = 0.35
			local pl = Instance.new("PointLight")
			pl.Color = lightColor
			pl.Brightness = 1.35
			pl.Range = 165
			pl.Parent = lamp
			-- Volumetric beam angled organically down from selected upper bioluminescent pores.
			addVolumetricShaft(
				arena,
				`VolShaft_{i}`,
				Vector3.new(lx, wallHeight * 0.76, lz),
				Vector3.new(lx * 0.62, 0.5, lz * 0.62),
				lightColor,
				8,
				36,
				0.18
			)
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

	-- Outer safety cap well above the sculpted vaulted cavern ceiling.
	makeBlob(
		arena,
		"DomeCapCenter",
		Vector3.new(560, 48, 560),
		CFrame.new(0, wallHeight + 34, 0),
		ceilColor,
		wallMat,
		Enum.Material.Slate,
		false
	)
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
	end

	-- Asymmetric organic interior cover mounds and curved stalks (true smooth Ball mounds!).
	local coverCount = if stageId == "liver" then 9 elseif stageId == "lungs" then 8 else 8
	for i = 1, coverCount do
		local theta = (i * 2.39996)
			+ (if stageId == "lungs" then 0.8 elseif stageId == "liver" then 1.9 else 0.1)
		local frac = 0.30 + ((i * 37) % 100) / 100 * 0.22
		local cr = stagePerimeterRadius(stageId, theta) * frac
		local px, pz = math.cos(theta) * cr, math.sin(theta) * cr
		local fy = ArenaBuilder.getFloorY(stageId, px, pz)
		if i % 3 == 0 then
			local d = 14 + (i % 4) * 3.5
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
			local rad = 11 + (i % 4) * 2.2
			local mound = makeBlob(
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
			local _ = mound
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

	Lighting.ClockTime = 0
	if stage.shape == "corridors" then
		wallHeight = 116
		tuneAtmosphere(Color3.fromRGB(238, 232, 238))
		Lighting.Brightness = 1.4
		Lighting.Ambient = Color3.fromRGB(82, 74, 86)
		Lighting.OutdoorAmbient = Color3.fromRGB(58, 52, 62)
		Lighting.FogColor = Color3.fromRGB(46, 40, 50)
		Lighting.FogStart = 135
		Lighting.FogEnd = 490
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
		tuneAtmosphere(Color3.fromRGB(242, 232, 224))
		Lighting.Brightness = 1.42
		Lighting.Ambient = Color3.fromRGB(88, 66, 56)
		Lighting.OutdoorAmbient = Color3.fromRGB(64, 48, 40)
		Lighting.FogColor = Color3.fromRGB(48, 34, 28)
		Lighting.FogStart = 130
		Lighting.FogEnd = 480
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
		tuneAtmosphere(Color3.fromRGB(242, 232, 234))
		Lighting.Brightness = 1.45
		Lighting.Ambient = Color3.fromRGB(88, 60, 68)
		Lighting.OutdoorAmbient = Color3.fromRGB(64, 42, 48)
		Lighting.FogColor = Color3.fromRGB(48, 28, 34)
		Lighting.FogStart = 130
		Lighting.FogEnd = 485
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
