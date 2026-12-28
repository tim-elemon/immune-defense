--!strict
-- The lobby: a medical lab where squads gather, pick a cell and step up to a patient.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boarding = require(Shared:WaitForChild("Boarding"))
local Stages = require(Shared:WaitForChild("Stages"))
local T = require(Shared:WaitForChild("Tuning")).Lobby

export type Bed = {
	kind: "match" | "lab",
	stageId: string,
	pos: Vector3,
	radius: number,
	wait: number,
	sign: TextLabel,
	pad: BasePart,
}

local LobbyBuilder = {}

local BED_GAP = 15
local BAY = math.max(46, T.BedsPerOrgan * BED_GAP + 1)
local HALF_X, HALF_Z, HEIGHT = BAY * 1.5 + 8, 60, 30
LobbyBuilder.SPAWN_POS = Vector3.new(0, 4, 34)

local CREAM, INK = Color3.fromRGB(248, 240, 228), Color3.fromRGB(18, 11, 14)

-- One line of history for each patient, repeated if there are more beds than lines.
local CHARTS: { [string]: { string } } = {
	heart = {
		"Chest pain since Tuesday",
		"Pulse jumps when nobody is looking",
		"Says it is only heartburn",
	},
	lungs = {
		"Coughing for nine days",
		"Short of breath on the stairs",
		"Shares a flat with two pigeons",
	},
	liver = {
		"Skin a little too yellow",
		"Ate at the harbour, regrets it",
		"Fever that comes back at night",
	},
}

local function block(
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
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function line(
	parent: Instance,
	text: string,
	y: number,
	height: number,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.05, y)
	label.Size = UDim2.fromScale(0.9, height)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = parent
	return label
end

local function board(part: BasePart, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.MaxDistance = 160
	gui.Parent = part
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = INK
	back.BorderSizePixel = 0
	back.Parent = gui
	return gui
end

-- The disc a squad waits on. Its rim takes the organ's colour.
local function waitingPad(parent: Instance, pos: Vector3, radius: number, color: Color3): BasePart
	local rim = block(
		parent,
		"PadRim",
		Vector3.new(0.3, radius * 2, radius * 2),
		CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.Neon
	)
	rim.Shape = Enum.PartType.Cylinder
	local top = block(
		parent,
		"PadTop",
		Vector3.new(0.4, radius * 2 - 0.9, radius * 2 - 0.9),
		CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(214, 226, 232)
	)
	top.Shape = Enum.PartType.Cylinder
	return rim
end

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

local function buildBed(
	parent: Folder,
	stage: Stages.StageDef,
	number: number,
	chart: string,
	x: number
): Bed
	local color = Color3.new(stage.padColor[1], stage.padColor[2], stage.padColor[3])
	local model = Instance.new("Model")
	model.Name = `Patient{number}`
	model.Parent = parent
	local head = -HALF_Z + 4
	block(
		model,
		"Mattress",
		Vector3.new(6, 1.4, 11),
		CFrame.new(x, 2.6, head + 7),
		Color3.fromRGB(226, 234, 238)
	)
	block(
		model,
		"Blanket",
		Vector3.new(6.2, 1.5, 6.5),
		CFrame.new(x, 2.75, head + 9.2),
		color:Lerp(Color3.new(1, 1, 1), 0.35),
		Enum.Material.Fabric
	)
	block(
		model,
		"Frame",
		Vector3.new(6.6, 1, 11.6),
		CFrame.new(x, 1.4, head + 7),
		Color3.fromRGB(120, 138, 152),
		Enum.Material.Metal
	)
	local sign = block(
		model,
		"Chart",
		Vector3.new(11, 6, 0.5),
		CFrame.new(x, 12, -HALF_Z + 1.4),
		Color3.fromRGB(70, 88, 102)
	)
	local gui = board(sign, Enum.NormalId.Back)
	line(gui, `PATIENT {string.format("%02d", number)} · {stage.shortLabel}`, 0.06, 0.26, CREAM)
	line(gui, `“{chart}”`, 0.36, 0.2, CREAM:Lerp(INK, 0.3))
	local status = line(gui, Boarding.sign(0), 0.64, 0.28, color:Lerp(Color3.new(1, 1, 1), 0.35))

	local pos = Vector3.new(x, 0, head + 21)
	return {
		kind = "match",
		stageId = stage.id,
		pos = pos,
		radius = 6,
		wait = T.Wait,
		sign = status,
		pad = waitingPad(model, pos, 6, color),
	}
end

local function buildLabTube(parent: Folder): Bed
	local pos = Vector3.new(0, 0, HALF_Z - 9)
	local glow = Color3.fromRGB(112, 226, 240)
	local glass = block(
		parent,
		"LabTube",
		Vector3.new(18, 13, 13),
		CFrame.new(pos + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		glow,
		Enum.Material.Glass
	)
	glass.Shape = Enum.PartType.Cylinder
	glass.Transparency = 0.7
	glass.CanCollide = false
	local sign = block(
		parent,
		"LabSign",
		Vector3.new(14, 4, 0.5),
		CFrame.new(0, 21, HALF_Z - 1.4),
		Color3.fromRGB(70, 88, 102)
	)
	local gui = board(sign, Enum.NormalId.Front)
	line(gui, "TESTING LAB", 0.08, 0.42, CREAM)
	return {
		kind = "lab",
		stageId = "heart",
		pos = pos,
		radius = 6,
		wait = T.LabWait,
		sign = line(gui, Boarding.sign(0), 0.56, 0.36, glow),
		pad = waitingPad(parent, pos, 6, glow),
	}
end

function LobbyBuilder.build(arena: Folder, onOpenMenu: (Player, "class" | "stage") -> ()): { Bed }
	local wallColor = Color3.fromRGB(186, 200, 210)
	block(
		arena,
		"LobbyFloor",
		Vector3.new(HALF_X * 2, 2, HALF_Z * 2),
		CFrame.new(0, -1, 0),
		Color3.fromRGB(150, 166, 178)
	)
	block(
		arena,
		"LobbyCeiling",
		Vector3.new(HALF_X * 2, 2, HALF_Z * 2),
		CFrame.new(0, HEIGHT + 1, 0),
		wallColor
	)
	for _, side in { -1, 1 } do
		block(
			arena,
			"LobbyWall",
			Vector3.new(HALF_X * 2, HEIGHT, 2),
			CFrame.new(0, HEIGHT / 2, side * HALF_Z),
			wallColor
		)
		block(
			arena,
			"LobbyWall",
			Vector3.new(2, HEIGHT, HALF_Z * 2),
			CFrame.new(side * HALF_X, HEIGHT / 2, 0),
			wallColor
		)
	end
	for x = -1, 1 do
		for z = -1, 1 do
			local lamp = block(
				arena,
				"Lamp",
				Vector3.new(14, 0.4, 4),
				CFrame.new(x * BAY, HEIGHT - 0.3, z * 36),
				Color3.fromRGB(226, 244, 250),
				Enum.Material.Neon
			)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(214, 234, 246)
			light.Brightness = 0.6
			light.Range = 56
			light.Parent = lamp
		end
	end

	local beds: { Bed } = {}
	for i, stage in Stages.LIST do
		for n = 1, T.BedsPerOrgan do
			local x = (i - 2) * BAY + (n - (T.BedsPerOrgan + 1) / 2) * BED_GAP
			local charts = CHARTS[stage.id]
			local chart = charts[(n - 1) % #charts + 1]
			table.insert(beds, buildBed(arena, stage, #beds + 1, chart, x))
		end
	end
	table.insert(beds, buildLabTube(arena))

	buildDoctorNpc(
		arena,
		"DrRyan",
		"DR. RYAN · IMMUNOLOGY",
		Vector3.new(-HALF_X + 16, 0, 16),
		LobbyBuilder.SPAWN_POS,
		Color3.fromRGB(82, 206, 238),
		"Choose your cell",
		function(player)
			onOpenMenu(player, "class")
		end
	)
	buildDoctorNpc(
		arena,
		"DrBernstein",
		"DR. BERNSTEIN · DIAGNOSTICS",
		Vector3.new(BAY / 2, 0, -14),
		LobbyBuilder.SPAWN_POS,
		Color3.fromRGB(238, 118, 134),
		"Read the charts",
		function(player)
			onOpenMenu(player, "stage")
		end
	)
	return beds
end

return LobbyBuilder
