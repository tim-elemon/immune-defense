--!strict

local MaterialService = game:GetService("MaterialService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Flesh = require(Shared:WaitForChild("Flesh"))
local OrganMotion = require(Shared:WaitForChild("OrganMotion"))
local Stages = require(Shared:WaitForChild("Stages"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local LobbyBuilder = require(script.Parent:WaitForChild("LobbyBuilder"))

export type CoverObstacle = {
	pos: Vector3,
	radius: number,
	topY: number,
}

export type SpawnPoint = {
	pos: Vector3,
	kind: "wall" | "floor" | "ceiling",
	normal: Vector3,
}

export type BuildCallbacks = {
	onOpenMenu: (player: Player, kind: "class" | "stage" | "loadout", classId: string?) -> (),
	onPickClass: (player: Player, classId: string) -> (),
	onReturnLobby: (player: Player) -> (),
}

export type BuiltWorld = {
	spawnPos: Vector3,
	organPart: BasePart, -- only in a match
	obstacles: { CoverObstacle },
	spawnPoints: { SpawnPoint },
	wallHeight: number,
	labCenter: Vector3,
	beds: { LobbyBuilder.Bed }, -- only in the lobby
}

local ArenaBuilder = {}

function ArenaBuilder.getVariationIndex(waveIndex: number): number
	return ((math.max(1, waveIndex) - 1) % 4) + 1
end

local LAB_CENTER = Vector3.new(460, 0, 420)
local LAB_SPAWN_POS = Vector3.new(460, 4, 456)

-- The silhouettes below keep their shape, but no wall is closer to the organ than about MIN_RADIUS.
local MIN_RADIUS = 190

-- Organ-accurate chamber silhouettes (dual-lobe Lungs, wedge dual-lobe Liver, ventricular Heart).
local function stagePerimeterRadius(stageId: string, theta: number): number
	if stageId == "lungs" then
		-- Two main lung-shaped alveolar chambers (left & right along X) joined by a bronchial bridge.
		local lobeX = math.abs(math.cos(theta))
		local bridgePinch = math.abs(math.sin(theta))
		return MIN_RADIUS
			+ 0.7
				* (32 + 132 * (lobeX ^ 0.65) - 18 * (bridgePinch ^ 1.8) + 18 * math.sin(
					2 * theta + 0.6
				) + 10 * math.cos(5 * theta - 0.4))
	elseif stageId == "liver" then
		-- Asymmetric hepatic wedge: broad right lobe (+X) tapering into smaller left lobe (-X).
		local rightBias = math.max(0, math.cos(theta))
		local leftBias = math.max(0, -math.cos(theta))
		return MIN_RADIUS
			+ 0.8
				* (23 + 86 * (rightBias ^ 0.85) - 18 * (leftBias ^ 1.4) + 24 * math.sin(
					2 * theta + 0.7
				) + 16 * math.cos(3 * theta - 0.5))
	end
	-- Ventricular Heart silhouette: wider base, asymmetric left/right chambers tapering at apex.
	return MIN_RADIUS
		+ 0.8
			* (57 + 42 * math.cos(theta - 0.4) + 36 * math.cos(2 * theta + 0.7) + 24 * math.sin(
				3 * theta + 1.5
			) + 14 * math.cos(4 * theta - 1.1))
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

-- Falloff, streaks and dust are baked into this texture (assets/textures/bake_pbr.py), so a shaft
-- costs one quad and no shadow-casting light.
local LIGHT_SHAFT_TEXTURE = "rbxassetid://111117466731984"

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
	beam.Texture = LIGHT_SHAFT_TEXTURE
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureLength = 1
	beam.TextureSpeed = 0.015
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 12 -- opacity is sampled per segment end, so one segment would be invisible
	local fade = 1 - peakAlpha * Tuning.Visuals.LightShafts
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

-- Small living detail, built by the BioDetail generator from these attributes.
local function addProceduralDetail(
	arena: Folder,
	stageId: string,
	wallHeight: number,
	tissueColor: Color3,
	tissueVariant: string,
	villusColor: Color3,
	villusVariant: string,
	veinColor: Color3
)
	local detail = Instance.new("ProceduralModel")
	detail.Name = "ProceduralBioVfx"
	detail.Size = Vector3.new(660, wallHeight, 660)
	detail:SetAttribute(
		"Seed",
		if stageId == "lungs" then 2027 elseif stageId == "liver" then 3039 else 1013
	)
	detail:SetAttribute("Density", Tuning.Visuals.Detail)
	detail:SetAttribute("TissueColor", tissueColor)
	detail:SetAttribute("TissueVariant", tissueVariant)
	detail:SetAttribute("VillusColor", villusColor)
	detail:SetAttribute("VillusVariant", villusVariant)
	detail:SetAttribute("VeinColor", veinColor)
	detail.Generator = script.Parent.BioDetail
	detail.Parent = arena
end

-- Smooth analytical undulating terrain height mirroring organ anatomy.
function ArenaBuilder.getFloorY(stageId: string, x: number, z: number): number
	local phase = if stageId == "lungs" then 1.4 elseif stageId == "liver" then 2.6 else 0.3
	local dist = math.sqrt(x * x + z * z)
	local bowl = math.clamp((dist - 24) / 240, 0, 1) * 11.5
	local swell = math.sin(x * 0.032 + phase) * math.cos(z * 0.030 - phase) * 5.2
		+ math.sin((x + z) * 0.022 + phase * 0.7) * 3.4
	local crest = math.max(0, 1 - dist / 28) * 3.5
	if stageId == "lungs" then
		-- Slight twin alveolar basin dips left/right separated by the central bronchial saddle.
		local leftDip = math.exp(-(((x + 160) ^ 2 + z ^ 2) / 16000)) * -4.2
		local rightDip = math.exp(-(((x - 160) ^ 2 + z ^ 2) / 16000)) * -4.2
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
	local vault = math.max(0, 1 - (dist / 310) ^ 2) * 24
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
	glowColor: Color3,
	kind: OrganMotion.Kind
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

	Flesh.mark(collar, kind)
	for _, piece in parent:GetChildren() do
		if
			piece:IsA("BasePart")
			and piece ~= collar
			and string.find(piece.Name, `{name}_`, 1, true) == 1
		then
			Flesh.attach(piece, collar)
		end
	end
end

local function buildWallPair(
	arena: Folder,
	number: number,
	middle: CFrame, -- on the floor between the two, which run along its Z
	color: Color3,
	variant: string,
	foldColor: Color3,
	foldVariant: string,
	obstacles: { CoverObstacle }
)
	local C = Tuning.Climb
	local thick, length, root = 9, 38, 34 -- `root` reaches below the moving floor
	for side, height in { C.WallLow, C.WallHigh } do
		local x = (if side == 1 then -1 else 1) * (C.WallGap + thick) / 2
		local tall = height + root
		local cf = middle * CFrame.new(x, (height - root) / 2, 0)
		local wall = Instance.new("Part")
		wall.Name = `ClimbWall_{number}_{side}`
		wall.Size = Vector3.new(thick, tall, length)
		wall.CFrame = cf
		wall.Anchored = true
		wall.Color = color
		applyBioMaterial(wall, variant, Enum.Material.Leather)
		wall.Parent = arena
		for _, z in { -length / 2, length / 2 } do
			local tip = cf * CFrame.new(0, -0.05, z)
			makeCylinder(arena, "ClimbTip", tall, thick, tip, color, variant, nil, true)
		end
		-- Folds that only soften the flat sides. The surface you jump off stays flat.
		for f = -1, 1 do
			local fold = makeBlob(
				arena,
				"ClimbFold",
				Vector3.new(thick + 2.4, tall * (0.8 - 0.1 * math.abs(f)), 15),
				cf * CFrame.new(0, -2 - 3 * f, f * 12.5) * CFrame.Angles(0.12 * f, 0, 0),
				foldColor,
				foldVariant,
				nil,
				false
			)
			fold.CanQuery = false
		end
	end
	for _, z in { -15, 0, 15 } do
		table.insert(obstacles, {
			pos = (middle * CFrame.new(0, 0, z)).Position,
			radius = C.WallGap / 2 + thick + 2,
			topY = middle.Y + C.WallHigh,
		})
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
	obstacles: { CoverObstacle },
	spawnPoints: { SpawnPoint }
)
	-- Deep safety basin floor below the undulating slopes so players never see void.
	makeCylinder(
		arena,
		"FloorCore",
		4,
		700,
		CFrame.new(0, -30, 0),
		Color3.fromRGB(58, 44, 50),
		floorMat,
		Enum.Material.Slate,
		true
	)

	local flesh = Instance.new("Folder")
	flesh.Name = "Flesh"
	flesh.Parent = arena
	local function layer(name: string): Folder
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = flesh
		return folder
	end
	local floorFlesh, wallFlesh, ceilingFlesh = layer("Floor"), layer("Wall"), layer("Ceiling")

	-- One continuous floor: big spheres on a tight grid, each riding the same height field (OrganMotion).
	local rng =
		Random.new(if stageId == "lungs" then 501 elseif stageId == "liver" then 607 else 409)
	local gap = 38
	for row = -11, 11 do
		for col = -10, 10 do
			local x = (col + (row % 2) * 0.5) * gap + rng:NextNumber(-3, 3)
			local z = row * gap * 0.866 + rng:NextNumber(-3, 3)
			local radius = rng:NextNumber(79, 95)
			if
				math.sqrt(x * x + z * z)
				< stagePerimeterRadius(stageId, math.atan2(z, x)) + gap * 0.5
			then
				local ribbed = rng:NextNumber() < 0.22
				local mound = makeHillDome(
					floorFlesh,
					"FloorFlesh",
					x,
					ArenaBuilder.getFloorY(stageId, x, z) + 0.6,
					z,
					radius,
					floorColor:Lerp(ribColor, rng:NextNumber()),
					if ribbed then ribMat else floorMat,
					if ribbed then Enum.Material.Leather else Enum.Material.Slate
				)
				Flesh.mark(mound, "floor")
			end
		end
	end

	-- Walls: rows of bulges, offset like bricks, so the outline swells and pinches at every height. The tall
	-- cylinders behind them never move and keep the arena sealed.
	local theta, column = 0, 0
	while theta < math.pi * 2 - 0.08 do
		for row = 0, 3 do
			local radius = rng:NextNumber(33, 41)
			local y = -4 + row * 32 + (column % 2) * 16
			local r = stagePerimeterRadius(stageId, theta) - 24 - rng:NextNumber(0, 6) + radius
			local ribbed = rng:NextNumber() < 0.3
			local bulge = makeBlob(
				wallFlesh,
				"WallFlesh",
				Vector3.one * radius * 2,
				CFrame.new(math.cos(theta) * r, y, math.sin(theta) * r)
					* CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0),
				if ribbed then ribColor else wallColorA:Lerp(wallColorB, rng:NextNumber()),
				if ribbed then ribMat else wallMat,
				if ribbed then Enum.Material.Leather else Enum.Material.Mud,
				true
			)
			Flesh.mark(bulge, "wall")
		end
		-- Even spacing along an outline that is not a circle.
		local r = stagePerimeterRadius(stageId, theta)
		local slope = (stagePerimeterRadius(stageId, theta + 0.01) - r) / 0.01
		theta += 42 / math.sqrt(r * r + slope * slope)
		column += 1
	end

	local segs = 40
	for i = 0, segs - 1 do
		local theta = (i / segs) * math.pi * 2
		local r = stagePerimeterRadius(stageId, theta)
		local nextR = stagePerimeterRadius(stageId, theta + (math.pi * 2 / segs))
		local back = 24 -- behind the moving bulges
		local x, z = math.cos(theta) * (r + back), math.sin(theta) * (r + back)
		local nx, nz =
			math.cos(theta + math.pi * 2 / segs) * (nextR + back),
			math.sin(theta + math.pi * 2 / segs) * (nextR + back)
		local chord = Vector2.new(nx - x, nz - z).Magnitude
		local diam = math.max(38, chord * 1.4)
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

		if i % 4 == 0 then
			local rx, rz = math.cos(theta) * (r * 0.88), math.sin(theta) * (r * 0.88)
			local tilt = CFrame.lookAt(
				Vector3.new(rx, wallHeight * 0.44, rz),
				Vector3.new(0, wallHeight * 0.96, 0)
			) * CFrame.Angles(math.rad(-26), 0, 0)
			local rib = makeBlob(
				ceilingFlesh,
				`VaultRib_{i}`,
				Vector3.new(14 + (i % 3) * 4, wallHeight * 1.25, 18),
				tilt,
				ribColor,
				ribMat,
				Enum.Material.Leather,
				false
			)
			Flesh.mark(rib, "wall")
		end

		if i % 4 == 1 then
			local lx, lz = math.cos(theta) * (r * 0.72), math.sin(theta) * (r * 0.72)
			local lamp = makeBlob(
				arena,
				`BioLamp_{i}`,
				Vector3.new(7, 4, 7),
				CFrame.new(lx, wallHeight * 0.74, lz),
				lightColor:Lerp(veinColor, 0.5),
				"__none__",
				Enum.Material.Neon,
				false
			)
			lamp.Transparency = 0.2
			Flesh.mark(lamp, "ceiling", true)
			local pl = Instance.new("PointLight")
			pl.Color = lightColor
			pl.Brightness = 2.2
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
					10,
					44,
					0.55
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
		local r = stagePerimeterRadius(stageId, a) - 29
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
			veinColor,
			"wall"
		)
		table.insert(spawnPoints, { pos = pos + normal * 14, kind = "wall", normal = normal })
	end
	for i = 0, 3 do
		local a = (i / 4) * math.pi * 2 + 0.62
		local r = math.max(Tuning.Waves.SafeDistance, stagePerimeterRadius(stageId, a) * 0.66)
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
			veinColor,
			"floor"
		)
		table.insert(
			spawnPoints,
			{ pos = pos + Vector3.new(0, 8, 0), kind = "floor", normal = normal }
		)
	end
	for i = 0, 4 do
		local a = (i / 5) * math.pi * 2 + 0.4
		local r = math.max(Tuning.Waves.SafeDistance, stagePerimeterRadius(stageId, a) * 0.6)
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
			lightColor,
			"ceiling"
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
		22,
		64,
		0.75
	)

	-- Solid flat outer roof slab completely sealing every arena against sky gaps.
	local roofCap = Instance.new("Part")
	roofCap.Name = "DomeCapCenter"
	roofCap.Size = Vector3.new(880, 28, 880)
	roofCap.Position = Vector3.new(0, wallHeight + 16, 0)
	roofCap.Anchored = true
	roofCap.CanCollide = true
	roofCap.CanQuery = true
	roofCap.Color = ceilColor
	applyBioMaterial(roofCap, wallMat, Enum.Material.Slate)
	roofCap.Parent = arena
	-- Solid floor under-slab so no sky ever peeks beneath sloped hills or tunnel mouths.
	local floorCap = Instance.new("Part")
	floorCap.Name = "ArenaFloorCap"
	floorCap.Size = Vector3.new(880, 18, 880)
	floorCap.Position = Vector3.new(0, -42, 0)
	floorCap.Anchored = true
	floorCap.CanCollide = true
	floorCap.CanQuery = false
	floorCap.Color = ceilColor
	applyBioMaterial(floorCap, wallMat, Enum.Material.Slate)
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
		local sx = rngCeil:NextNumber(118, 198)
		local sy = rngCeil:NextNumber(38, 62)
		local sz = rngCeil:NextNumber(112, 190)
		local lobe = makeBlob(
			ceilingFlesh,
			`DomeLobe_{i}`,
			Vector3.new(sx, sy, sz),
			CFrame.new(cx, cy + sy * 0.22, cz)
				* CFrame.Angles(rngCeil:NextNumber(-0.16, 0.16), a, rngCeil:NextNumber(-0.16, 0.16)),
			if i % 2 == 0 then ceilColor else ribColor,
			wallMat,
			Enum.Material.Slate,
			false
		)
		Flesh.mark(lobe, "ceiling")
	end
	for i = 1, 20 do
		local a = rngCeil:NextNumber(0, math.pi * 2)
		local rad = stagePerimeterRadius(stageId, a) * rngCeil:NextNumber(0.18, 0.74)
		local sx, sz = math.cos(a) * rad, math.sin(a) * rad
		local cy = ArenaBuilder.getCeilingY(stageId, sx, sz, wallHeight)
		local dropH = rngCeil:NextNumber(20, 44)
		local w = rngCeil:NextNumber(12, 24)
		local st = makeBlob(
			ceilingFlesh,
			`CeilingStalactite_{i}`,
			Vector3.new(w, dropH, w * rngCeil:NextNumber(0.75, 1.25)),
			CFrame.new(sx, cy - dropH * 0.22, sz)
				* CFrame.Angles(rngCeil:NextNumber(-0.12, 0.12), a, rngCeil:NextNumber(-0.12, 0.12)),
			ribColor,
			ribMat,
			Enum.Material.Leather,
			false
		)
		Flesh.mark(st, "ceiling", true)
	end

	-- Cover: pillars stand still, mounds ride the floor.
	local coverCount = if stageId == "liver" then 13 else 12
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
				{ pos = Vector3.new(px, fy, pz), radius = d * 0.5 + 16, topY = wallHeight }
			)
			-- Shelves winding up the pillar like bracket fungus, one plain jump apart.
			for step = 1, Tuning.Climb.Shelves do
				local a = i + step * 1.75
				local out = d * 0.5 + 5
				local shelf = makeCylinder(
					arena,
					`PillarShelf_{i}_{step}`,
					4,
					23 + (step % 2) * 3,
					CFrame.new(
						px + math.cos(a) * out,
						fy - 2 + step * Tuning.Climb.ShelfStep,
						pz + math.sin(a) * out
					),
					if step % 2 == 0 then wallColorA else ribColor,
					if step % 2 == 0 then wallMat else ribMat,
					Enum.Material.Leather,
					true
				)
				shelf.CastShadow = false
				local belly = makeBlob(
					arena,
					"ShelfBelly",
					Vector3.new(shelf.Size.Y * 1.08, 9, shelf.Size.Z * 1.08),
					CFrame.new(shelf.Position - Vector3.yAxis * 2.9),
					shelf.Color,
					shelf.MaterialVariant,
					Enum.Material.Leather,
					false
				)
				belly.CanQuery = false
			end
		else
			local cover = makeBlob(
				floorFlesh,
				`TissueMound_{i}`,
				Vector3.new(rad * 2, rad * 2, rad * 2),
				CFrame.new(px, fy - rad * 0.38, pz),
				ribColor,
				ribMat,
				Enum.Material.Leather,
				true
			)
			Flesh.mark(cover, "floor")
			table.insert(obstacles, {
				pos = Vector3.new(px, fy, pz),
				radius = rad + 2.5,
				topY = fy + rad * 0.62,
			})
		end
	end

	-- Pairs of parallel walls, one lower than the other, to wall-jump up between. They stand clear of the cover,
	-- the holes enemies come out of, and the space around the organ.
	local placed = 0
	for _ = 1, 400 do
		if placed >= Tuning.Climb.WallPairs then
			break
		end
		local theta = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(80, stagePerimeterRadius(stageId, theta) - 62)
		local spot = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		local clear = true
		for _, obs in obstacles do
			clear = clear and (obs.pos * Vector3.new(1, 0, 1) - spot).Magnitude > obs.radius + 33
		end
		for _, sp in spawnPoints do
			clear = clear and (sp.pos * Vector3.new(1, 0, 1) - spot).Magnitude > 48
		end
		if clear then
			placed += 1
			buildWallPair(
				arena,
				placed,
				CFrame.new(spot + Vector3.yAxis * ArenaBuilder.getFloorY(stageId, spot.X, spot.Z))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
				wallColorA,
				wallMat,
				ribColor,
				ribMat,
				obstacles
			)
		end
	end

	addProceduralDetail(
		arena,
		stageId,
		wallHeight,
		ribColor,
		ribMat,
		ribColor:Lerp(veinColor, 0.3):Lerp(Color3.new(), 0.5),
		wallMat,
		veinColor
	)
	addAmbientMotes(arena, Vector3.new(0, 46, 0), 215, lightColor)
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
	addPadSurfaceText(exitBase, "LOBBY", 90)
	exitBase.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr then
			callbacks.onReturnLobby(plr)
		end
	end)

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
end

function ArenaBuilder.buildWorld(
	kind: string,
	stageId: string,
	callbacks: BuildCallbacks
): BuiltWorld
	local obstacles: { CoverObstacle } = {}
	local spawnPoints: { SpawnPoint } = {}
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

	if kind ~= "match" then
		local beds: { LobbyBuilder.Bed } = {}
		if kind == "lobby" then
			beds = LobbyBuilder.build(arena, callbacks)
		else
			buildTestTubeLab(arena, callbacks)
		end
		return {
			spawnPos = if kind == "lobby" then LobbyBuilder.SPAWN_POS else LAB_SPAWN_POS,
			organPart = nil :: any,
			obstacles = obstacles,
			spawnPoints = spawnPoints,
			wallHeight = wallHeight,
			labCenter = LAB_CENTER,
			beds = beds,
		}
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local stage = Stages.getById(stageId)
	local organPart: BasePart

	if stage.shape == "corridors" then
		wallHeight = 116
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
			Color3.fromRGB(236, 104, 176),
			wallHeight,
			obstacles,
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
			Color3.fromRGB(255, 104, 30),
			wallHeight,
			obstacles,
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
			Color3.fromRGB(255, 62, 78),
			wallHeight,
			obstacles,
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

	return {
		spawnPos = Vector3.new(0, ArenaBuilder.getFloorY(stageId, 0, 28) + 6, 28),
		organPart = organPart,
		obstacles = obstacles,
		spawnPoints = spawnPoints,
		wallHeight = wallHeight,
		labCenter = LAB_CENTER,
		beds = {},
	}
end

-- A random hole in the wall, floor or ceiling, away from the players as long as there is one.
function ArenaBuilder.sampleSpawn(spawnPoints: { SpawnPoint }, players: { Vector3 }): Vector3
	local free = {}
	for _, sp in spawnPoints do
		local near = false
		for _, pos in players do
			near = near or (sp.pos - pos).Magnitude < Tuning.Waves.PlayerDistance
		end
		if not near then
			table.insert(free, sp)
		end
	end
	local from = if #free > 0 then free else spawnPoints
	local sp = from[math.random(1, #from)]
	local jitter = Vector3.new(math.random(-3, 3), math.random(-2, 2), math.random(-3, 3))
	if sp.kind == "floor" then
		jitter = Vector3.new(math.random(-3, 3), math.random(0, 4), math.random(-3, 3))
	elseif sp.kind == "ceiling" then
		jitter = Vector3.new(math.random(-4, 4), math.random(-4, 0), math.random(-4, 4))
	end
	return sp.pos + jitter
end

return ArenaBuilder
