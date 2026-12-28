--!strict
-- The lobby: a medical lab where squads gather, pick a cell and step up to a patient. Props are clones of
-- ReplicatedStorage.Assets.Lobby; each stands on its pivot and faces +Z. Client/Lobby brings the room to life.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boarding = require(Shared:WaitForChild("Boarding"))
local Classes = require(Shared:WaitForChild("Classes"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local Patients = require(Shared:WaitForChild("Patients"))
local Stages = require(Shared:WaitForChild("Stages"))
local T = require(Shared:WaitForChild("Tuning")).Lobby

export type Bed = {
	kind: "match" | "lab",
	stageId: string,
	difficulty: string?,
	pos: Vector3,
	radius: number,
	wait: number,
	sign: TextLabel,
	admit: () -> (), -- the squad left with this patient; the next one takes the bed
}

export type Callbacks = {
	onOpenMenu: (Player, "class" | "stage" | "loadout", string?) -> (),
	onPickClass: (Player, string) -> (),
}

local LobbyBuilder = {}

local BED_GAP = 15
local WARD_COUNT = #Stages.LIST
local BAY = #Difficulty.LIST * BED_GAP + 1
local HALF_X, HALF_Z, HEIGHT = BAY * WARD_COUNT / 2 + 8, 60, 30 -- one ward wider per organ
LobbyBuilder.SPAWN_POS = Vector3.new(0, 4, 34)

local rgb = Color3.fromRGB
local PALE, CYAN, INK = rgb(226, 246, 248), rgb(110, 226, 236), rgb(8, 20, 26)
local WALL, TRIM, STEEL = rgb(150, 172, 180), rgb(80, 120, 132), rgb(70, 90, 100)
local HEADING, READOUT = Enum.Font.Michroma, Enum.Font.RobotoMono

-- Middle of ward i. Half numbers are the borders between wards.
local function wardX(i: number): number
	return (i - (WARD_COUNT + 1) / 2) * BAY
end
local MID_BORDER = wardX(math.ceil(WARD_COUNT / 2) + 0.5)

local WARDS = { heart = "CARDIOLOGY", lungs = "PULMONOLOGY", liver = "HEPATOLOGY" }

local CELLS: { { id: string, model: string, gun: string, line: string } } = {
	{
		id = "Macrophage",
		model = "mac",
		gun = "MacrophageGunModel",
		line = "Rifle that also heals",
	},
	{
		id = "Neutrophil",
		model = "neutro",
		gun = "NeutrophilSmgModel",
		line = "SMG that feeds on kills",
	},
	{
		id = "BCell",
		model = "b",
		gun = "BCellSniperModel",
		line = "Antibody sniper",
	},
	{ id = "NKT", model = "nkt", gun = "NktShotgunModel", line = "Shotgun and hook" },
}

local SPECIMENS: { { model: string, name: string, line: string, tint: Color3 } } = {
	{ model = "EColiModel", name = "E. COLI", line = "Quick swimmer", tint = rgb(186, 132, 238) },
	{ model = "StaphModel", name = "STAPH", line = "Comes in clusters", tint = rgb(246, 206, 98) },
	{ model = "StrepModel", name = "STREP", line = "Grows in chains", tint = rgb(112, 198, 246) },
	{
		model = "TuberculosisModel",
		name = "TUBERCULOSIS",
		line = "Slow and waxy",
		tint = rgb(172, 224, 188),
	},
	{
		model = "SalmonellaModel",
		name = "SALMONELLA",
		line = "Whips its tails",
		tint = rgb(238, 146, 108),
	},
	{
		model = "KlebsiellaModel",
		name = "KLEBSIELLA",
		line = "Thick capsule",
		tint = rgb(168, 228, 118),
	},
	{
		model = "InfluenzaModel",
		name = "INFLUENZA",
		line = "Hunts in packs",
		tint = rgb(96, 226, 212),
	},
	{
		model = "AspergillusModel",
		name = "ASPERGILLUS",
		line = "Bursts near you",
		tint = rgb(255, 164, 92),
	},
	{
		model = "EntamoebaModel",
		name = "ENTAMOEBA",
		line = "Slow and huge",
		tint = rgb(156, 148, 250),
	},
	{
		model = "CandidaModel",
		name = "CANDIDA",
		line = "Splits when killed",
		tint = rgb(246, 224, 188),
	},
	{
		model = "TrypanosomaModel",
		name = "TRYPANOSOMA",
		line = "Charges at you",
		tint = rgb(108, 236, 152),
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
	p.CastShadow = false
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A standing cylinder; `y` is its foot.
local function column(
	parent: Instance,
	name: string,
	radius: number,
	height: number,
	foot: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local p = block(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(foot + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local assets = ReplicatedStorage:FindFirstChild("Assets")

local function place(
	source: Instance?,
	name: string,
	parent: Instance,
	cf: CFrame,
	scale: number
): Model
	if not source or not source:IsA("Model") then
		warn(`Lobby model {name} is missing`)
		return Instance.new("Model")
	end
	local model = source:Clone()
	model:ScaleTo(model:GetScale() * scale)
	model:PivotTo(cf)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	model.Parent = parent
	return model
end

local function prop(name: string, parent: Instance, cf: CFrame, scale: number?): Model
	local home = assets and assets:FindFirstChild("Lobby")
	return place(home and home:FindFirstChild(name), name, parent, cf, scale or 1)
end

local function tint(model: Model, partName: string, color: Color3)
	local part = model:FindFirstChild(partName)
	local skin = part and part:FindFirstChildOfClass("SurfaceAppearance")
	if skin then
		skin.Color = color
	end
end

-- Client/Lobby moves everything with this tag: "float", "spin", "breathe" or "pump".
local function idle(inst: Instance?, kind: string)
	if inst then
		inst:SetAttribute("Idle", kind)
		CollectionService:AddTag(inst, "LobbyIdle")
	end
end

local function line(
	parent: Instance,
	text: string,
	y: number,
	height: number,
	color: Color3,
	font: Enum.Font?,
	align: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.05, y)
	label.Size = UDim2.fromScale(0.9, height)
	label.Font = font or HEADING
	label.TextScaled = true
	label.TextColor3 = color
	label.TextXAlignment = align or Enum.TextXAlignment.Center
	label.Text = text
	label.Parent = parent
	return label
end

-- A dark glass display with a lit edge.
local function display(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	edge: Color3
): Frame
	local part = block(parent, name, size, cf, INK)
	part.CanCollide = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.MaxDistance = 160
	gui.LightInfluence = 0
	gui.Parent = part
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = INK
	back.BorderSizePixel = 0
	back.Parent = gui
	local rim = Instance.new("UIStroke")
	rim.Color = edge
	rim.Thickness = 5
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	rim.Parent = back
	return back
end

-- The disc a squad waits on. Its rim takes the organ's colour.
local function waitingPad(parent: Instance, pos: Vector3, radius: number, color: Color3): Part
	column(parent, "PadRim", radius, 0.3, pos, color, Enum.Material.Neon)
	return column(
		parent,
		"PadTop",
		radius - 0.45,
		0.4,
		pos,
		rgb(64, 84, 94),
		Enum.Material.DiamondPlate
	)
end

-- A word on the pad, upright for someone walking towards the beds.
local function padText(pad: Part, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.CanvasSize = Vector2.new(500, 500)
	gui.MaxDistance = 160
	gui.LightInfluence = 0
	gui.Parent = pad
	local label = line(gui, text, 0.36, 0.28, color)
	label.Rotation = 90
end

local function buildDoctor(
	parent: Instance,
	name: string,
	role: string,
	pos: Vector3,
	face: Vector3,
	hair: Color3,
	accent: Color3,
	action: string,
	onTrigger: (player: Player) -> ()
)
	local cf = CFrame.lookAt(pos, Vector3.new(face.X, pos.Y, face.Z)) * CFrame.Angles(0, math.pi, 0)
	local doctor = prop("doctor", parent, cf, 0.86)
	doctor.Name = name
	tint(doctor, "doctor_hair", hair)
	tint(doctor, "doctor_kit", accent)
	idle(doctor, "breathe")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = role
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Parent = doctor:FindFirstChild("doctor_coat")
	prompt.Triggered:Connect(onTrigger)
end

local function buildBed(
	parent: Folder,
	stage: Stages.StageDef,
	severity: number, -- 1 is the easiest bed
	number: number,
	x: number
): Bed
	local level = Difficulty.LIST[severity]
	local levelColor = Color3.new(level.color[1], level.color[2], level.color[3])
	local color = Color3.new(stage.padColor[1], stage.padColor[2], stage.padColor[3])
	local bright = color:Lerp(PALE, 0.4)
	local model = Instance.new("Model")
	model.Name = `Patient{number}`
	model.Parent = parent
	local at = Vector3.new(x, 0, -HALF_Z + 8.6)

	local bed = prop("bed", model, CFrame.new(at))
	tint(bed, "bed_blanket", bright)
	tint(bed, "bed_patient", rgb(255, 255, 255):Lerp(rgb(158, 186, 132), (severity - 1) * 0.42))
	idle(bed:FindFirstChild("bed_blanket"), "breathe")
	idle(bed:FindFirstChild("bed_patient"), "breathe")

	local monitor = prop("monitor", model, CFrame.new(at + Vector3.new(-5.7, 0, -3.6)))
	local screen = block(
		monitor,
		"Screen",
		Vector3.new(2.9, 2.1, 0.1),
		monitor:GetPivot() * CFrame.new(0.35, 8, 0.53),
		INK
	)
	CollectionService:AddTag(screen, "HeartMonitor")

	prop("iv", model, CFrame.new(at + Vector3.new(5, 0, 0.4)))
	if stage.id == "lungs" then
		local vent = prop("vent", model, CFrame.new(at + Vector3.new(5.3, 0, -5.4)))
		idle(vent:FindFirstChild("vent_bellows"), "pump")
	end
	local lamp = prop("lamp", model, CFrame.new(at + Vector3.new(5.2, HEIGHT - at.Y, 1)), 2)
	local bulbs = lamp:FindFirstChild("lamp_bulbs")
	local glow = Instance.new("SpotLight")
	glow.Face = Enum.NormalId.Bottom
	glow.Angle = 70
	glow.Range = 32
	glow.Brightness = 0.45
	glow.Color = rgb(232, 248, 252)
	glow.Parent = bulbs

	-- What the patient has is already growing out of the wall behind them.
	local lean = CFrame.Angles(0, 0, math.rad((number * 47) % 36 - 18))
	prop("growth", model, CFrame.new(x, 1.5, -HALF_Z + 1.2) * lean, 0.75 + severity * 0.4)
	if level.id == "hard" then
		for _, side in { -1, 1 } do
			local spot = CFrame.new(x + side * 5.4, 9, -HALF_Z + 1.2)
			prop("growth", model, spot * CFrame.Angles(0, 0, side * 0.7), 0.8)
		end
	end

	local board = display(
		model,
		"Chart",
		Vector3.new(12.4, 7.4, 0.4),
		CFrame.new(x, 14.6, -HALF_Z + 2.2) * CFrame.Angles(math.rad(8), 0, 0),
		bright
	)
	local left = Enum.TextXAlignment.Left
	line(board, `{level.label} · {level.condition}`, 0.05, 0.11, levelColor, HEADING, left).Size =
		UDim2.fromScale(0.55, 0.11)
	local vitals = line(board, "", 0.06, 0.09, bright, READOUT, Enum.TextXAlignment.Right)
	vitals.Position, vitals.Size = UDim2.fromScale(0.6, 0.06), UDim2.fromScale(0.35, 0.09)
	local name = line(board, "", 0.2, 0.18, PALE, HEADING, left)
	local illnesses = {
		line(board, "", 0.42, 0.13, PALE, READOUT, left),
		line(board, "", 0.55, 0.13, PALE, READOUT, left),
	}
	local rule = Instance.new("Frame")
	rule.Position = UDim2.fromScale(0.05, 0.73)
	rule.Size = UDim2.fromScale(0.9, 0.008)
	rule.BackgroundColor3 = bright
	rule.BorderSizePixel = 0
	rule.Parent = board
	local status = line(board, Boarding.sign(0), 0.78, 0.14, bright)

	local function admit()
		local patient = Patients.admit(stage.id, severity, math.random)
		name.Text = string.upper(patient.name)
		vitals.Text = `AGE {patient.age}  {patient.bpm} BPM`
		for i, label in illnesses do
			label.Text = if patient.illnesses[i] then `+ {patient.illnesses[i]}` else ""
		end
		screen:SetAttribute("Bpm", patient.bpm)
	end
	admit()

	local pos = Vector3.new(x, 0, -HALF_Z + 25)
	padText(waitingPad(model, pos, 6, color), level.label, levelColor)
	return {
		kind = "match",
		stageId = stage.id,
		difficulty = level.id,
		pos = pos,
		radius = 6,
		wait = T.Wait,
		sign = status,
		admit = admit,
	}
end

-- One ward per organ: a wing of beds between two glazed screens, under its name.
local function buildWard(parent: Folder, stage: Stages.StageDef, x: number)
	local color = Color3.new(stage.padColor[1], stage.padColor[2], stage.padColor[3])
	local bright = color:Lerp(PALE, 0.4)
	block(
		parent,
		"WardFloor",
		Vector3.new(BAY - 1, 0.1, 21),
		CFrame.new(x, 0.05, -HALF_Z + 11.5),
		color:Lerp(WALL, 0.72)
	)
	block(
		parent,
		"WardLight",
		Vector3.new(BAY - 3, 0.35, 0.35),
		CFrame.new(x, 21.2, -HALF_Z + 1.4),
		bright,
		Enum.Material.Neon
	)
	local board = display(
		parent,
		"WardSign",
		Vector3.new(30, 5.4, 0.4),
		CFrame.new(x, 25.6, -HALF_Z + 24.5),
		bright
	)
	line(board, WARDS[stage.id], 0.1, 0.52, PALE)
	line(board, `{stage.shortLabel} WARD`, 0.64, 0.28, bright, READOUT)
	-- Wayfinding stripe from the middle of the room, as on any hospital floor. It passes between the work islands.
	local lane = (x / BAY) * 2.4
	local from, bend = Vector3.new(lane, 0.06, 24), Vector3.new(lane, 0.06, -6)
	local to = Vector3.new(x, 0.06, -27)
	for _, leg in { { from, bend }, { bend, to } } do
		local length = (leg[2] - leg[1]).Magnitude
		if length > 1 then
			local stripe = block(
				parent,
				"FloorStripe",
				Vector3.new(1.3, 0.06, length + 0.6),
				CFrame.lookAt((leg[1] + leg[2]) / 2, leg[2]),
				color
			)
			stripe.CanCollide = false
		end
	end
end

type Tube = { model: Model, middle: CFrame, front: CFrame }

-- A specimen tube on the floor at `cf`, facing its +Z. Returns the middle of its fluid.
local function buildTube(
	parent: Instance,
	name: string,
	cf: CFrame,
	scale: number,
	tall: number,
	color: Color3
): Tube
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	prop("tube", model, cf, scale)
	local foot = cf.Position + Vector3.new(0, 1.9 * scale, 0)
	-- The cap was sculpted on the floor like the base, so it is lifted onto the glass here.
	local cap = model:FindFirstChild("tube_cap", true)
	if cap and cap:IsA("BasePart") then
		cap.CFrame += Vector3.new(0, 1.9 * scale + tall, 0)
	end
	local glass = column(model, "Glass", 3 * scale, tall, foot, color:Lerp(PALE, 0.5))
	glass.Transparency = 0.76
	glass.Reflectance = 0.08
	column(model, "Glow", 2.8 * scale, 0.12, foot, color, Enum.Material.Neon)
	local top = foot + Vector3.new(0, tall + 4.6 * scale, 0)
	column(model, "Pipe", 0.95 * scale, HEIGHT - top.Y, top, STEEL)

	local middle = cf.Rotation + foot + Vector3.new(0, tall / 2, 0)
	local source = block(
		model,
		"Bubbles",
		Vector3.new(3, 0.2, 3) * scale,
		CFrame.new(foot + Vector3.new(0, 0.4, 0)),
		color
	)
	source.Transparency = 1
	source.CanCollide = false
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bubbles.Color = ColorSequence.new(color:Lerp(PALE, 0.5))
	bubbles.Size = NumberSequence.new(0.22, 0.4)
	bubbles.Transparency = NumberSequence.new(0.35, 0.9)
	bubbles.Speed = NumberRange.new(2, 3)
	bubbles.Lifetime = NumberRange.new((tall - 1) / 3)
	bubbles.SpreadAngle = Vector2.zero
	bubbles.Rate = 5
	bubbles.Parent = source
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 16
	light.Brightness = 1.2
	light.Parent = glass
	return {
		model = model,
		middle = middle,
		front = cf * CFrame.new(0, 2.3 * scale, 4.7 * scale) * CFrame.Angles(math.rad(-28), 0, 0),
	}
end

local function buildCellTube(
	parent: Folder,
	cell: typeof(CELLS[1]),
	cf: CFrame,
	callbacks: Callbacks
)
	local def = Classes.getClass(cell.id) :: Classes.ClassDef
	local c = def.modes[def.modeOrder[1]].color
	local color = Color3.new(c[1], c[2], c[3])
	local tube = buildTube(parent, `Cell_{cell.id}`, cf, 1.35, 14, color)
	-- The cells were sculpted hovering 3 studs above their pivot.
	idle(prop(cell.model, tube.model, tube.middle * CFrame.new(0, -1.7, 0), 1.2), "float")
	local gun = assets and assets:FindFirstChild(cell.gun)
	idle(place(gun, cell.gun, tube.model, tube.middle * CFrame.new(0, -4.6, 0), 2.7), "spin")

	local plate = display(tube.model, "Plate", Vector3.new(8.4, 4.2, 0.25), tube.front, color)
	line(plate, def.displayName, 0.08, 0.3, PALE)
	line(plate, cell.line, 0.4, 0.26, color:Lerp(PALE, 0.4), READOUT)
	local yours = line(plate, "", 0.72, 0.18, CYAN)
	yours.Name = "Yours"
	tube.model:SetAttribute("ClassId", cell.id)
	CollectionService:AddTag(tube.model, "CellTube")

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Become this cell"
	prompt.ObjectText = def.displayName
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = tube.model:FindFirstChild("Plate")
	prompt.Triggered:Connect(function(player)
		callbacks.onPickClass(player, cell.id)
	end)
	local loadout = prompt:Clone()
	loadout.ActionText = "DNA and loadout"
	loadout.KeyboardKeyCode = Enum.KeyCode.Q
	loadout.GamepadKeyCode = Enum.KeyCode.ButtonY
	loadout.UIOffset = Vector2.new(0, 84)
	loadout.Parent = prompt.Parent
	loadout.Triggered:Connect(function(player)
		callbacks.onOpenMenu(player, "loadout", cell.id)
	end)
end

local function buildSpecimenTube(parent: Folder, specimen: typeof(SPECIMENS[1]), cf: CFrame)
	local tube = buildTube(parent, `Specimen_{specimen.name}`, cf, 0.84, 11, specimen.tint)
	local source = assets and assets:FindFirstChild(specimen.model)
	-- Rods stand upright in the glass, or they would poke through it.
	local long = source and source:IsA("Model") and source:GetExtentsSize().Z > 5
	local pose = if long then CFrame.Angles(math.rad(72), 0, 0) else CFrame.identity
	-- The amoeba is wider than the glass.
	local size = if source and source:IsA("Model") then source:GetExtentsSize() else Vector3.one
	local fit = math.min(1.05, 5 / math.max(size.X, size.Y))
	idle(place(source, specimen.model, tube.model, tube.middle * pose, fit), "float")
	local plate =
		display(tube.model, "Plate", Vector3.new(5.8, 2.5, 0.25), tube.front, specimen.tint)
	line(plate, specimen.name, 0.14, 0.4, PALE)
	line(plate, specimen.line, 0.56, 0.3, specimen.tint:Lerp(PALE, 0.4), READOUT)
end

local function buildDoor(
	parent: Folder,
	x: number,
	title: string,
	note: string,
	color: Color3
): TextLabel
	local cf = CFrame.new(x, 0, HALF_Z - 2.4) * CFrame.Angles(0, math.pi, 0)
	local dark = block(
		parent,
		"DoorDark",
		Vector3.new(14, 15.4, 0.4),
		cf * CFrame.new(0, 7.7, -1),
		rgb(6, 12, 16)
	)
	dark.CanCollide = false
	prop("door", parent, cf)
	block(
		parent,
		"DoorLight",
		Vector3.new(13, 0.4, 0.4),
		cf * CFrame.new(0, 17.4, 0.6),
		color,
		Enum.Material.Neon
	)
	local board =
		display(parent, "DoorSign", Vector3.new(15, 4, 0.4), cf * CFrame.new(0, 20.2, 0.8), color)
	line(board, title, 0.12, 0.44, PALE)
	return line(board, note, 0.62, 0.26, color, READOUT)
end

local function buildLabPad(parent: Folder): Bed
	local pos = Vector3.new(0, 0, HALF_Z - 11)
	local sign = buildDoor(parent, 0, "TESTING LAB", Boarding.sign(0), CYAN)
	waitingPad(parent, pos, 6, CYAN)
	return {
		kind = "lab",
		stageId = "heart",
		pos = pos,
		radius = 6,
		wait = T.LabWait,
		sign = sign,
		admit = function() end,
	}
end

local function buildRoom(parent: Folder)
	local size = Vector3.new(HALF_X * 2, 2, HALF_Z * 2)
	block(
		parent,
		"LobbyFloor",
		size,
		CFrame.new(0, -1, 0),
		rgb(104, 126, 136),
		Enum.Material.CeramicTiles
	)
	block(parent, "LobbyCeiling", size, CFrame.new(0, HEIGHT + 1, 0), WALL)
	-- Each wall: pale upper half, tiled lower half with a lit rail, and pillars.
	local function wall(cf: CFrame, length: number)
		block(
			parent,
			"LobbyWall",
			Vector3.new(length, HEIGHT, 2),
			cf * CFrame.new(0, HEIGHT / 2, 0),
			WALL
		)
		block(
			parent,
			"WallTiles",
			Vector3.new(length, 8, 0.4),
			cf * CFrame.new(0, 4, 1.1),
			TRIM,
			Enum.Material.CeramicTiles
		)
		block(
			parent,
			"WallRail",
			Vector3.new(length, 0.3, 0.6),
			cf * CFrame.new(0, 8.1, 1.2),
			CYAN,
			Enum.Material.Neon
		)
		block(parent, "WallSeam", Vector3.new(length, 0.5, 0.3), cf * CFrame.new(0, 19, 1.1), STEEL)
		local pipe = block(
			parent,
			"WallPipe",
			Vector3.new(length, 0.9, 0.9),
			cf * CFrame.new(0, 27, 2.2),
			TRIM
		)
		pipe.Shape = Enum.PartType.Cylinder
		local count = math.round(length / 23)
		for i = 0, count do
			local x = -length / 2 + length * i / count
			block(
				parent,
				"Pillar",
				Vector3.new(2, HEIGHT, 1.6),
				cf * CFrame.new(x, HEIGHT / 2, 1.2),
				STEEL:Lerp(WALL, 0.45)
			)
		end
	end
	wall(CFrame.new(0, 0, -HALF_Z), HALF_X * 2)
	wall(CFrame.new(0, 0, HALF_Z) * CFrame.Angles(0, math.pi, 0), HALF_X * 2)
	wall(CFrame.new(-HALF_X, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), HALF_Z * 2)
	wall(CFrame.new(HALF_X, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), HALF_Z * 2)

	-- Glazed screens between the wards.
	for i = 1, WARD_COUNT - 1 do
		local x = wardX(i + 0.5)
		block(
			parent,
			"ScreenFoot",
			Vector3.new(0.8, 5, 21),
			CFrame.new(x, 2.5, -HALF_Z + 11.5),
			TRIM
		)
		local pane = block(
			parent,
			"ScreenPane",
			Vector3.new(0.3, 7, 21),
			CFrame.new(x, 8.5, -HALF_Z + 11.5),
			CYAN
		)
		pane.Transparency = 0.78
		block(
			parent,
			"ScreenPost",
			Vector3.new(1.2, 13, 1.2),
			CFrame.new(x, 6.5, -HALF_Z + 22),
			STEEL
		)
	end

	-- Ceiling: beams, ducts and long lamps.
	for i = -2, 2 do
		block(
			parent,
			"Beam",
			Vector3.new(HALF_X * 2, 1.4, 2),
			CFrame.new(0, HEIGHT - 0.7, i * 24),
			STEEL
		)
	end
	for i = 1, WARD_COUNT - 1 do
		local duct = block(
			parent,
			"Duct",
			Vector3.new(3, 3, HALF_Z * 2),
			CFrame.new(wardX(i + 0.5), HEIGHT - 3, 0),
			STEEL
		)
		duct.CanCollide = false
	end
	for i = 1, WARD_COUNT do
		for z = -1, 1 do
			local lamp = block(
				parent,
				"Lamp",
				Vector3.new(16, 0.4, 3),
				CFrame.new(wardX(i), HEIGHT - 1.6, z * 36 + 6),
				rgb(226, 246, 250),
				Enum.Material.Neon
			)
			local light = Instance.new("PointLight")
			light.Color = rgb(206, 236, 246)
			light.Brightness = 0.5
			light.Range = 60
			light.Parent = lamp
		end
	end
end

-- Two work islands with instruments, cabinets by the doors and notices on the wall.
local function buildFurniture(parent: Folder)
	for _, side in { -1, 1 } do
		local island = CFrame.new(side * 27, 0, 6)
		for _, face in { -1, 1 } do
			local cf = island * CFrame.Angles(0, face * math.pi / 2, 0) * CFrame.new(0, 0, 2.3)
			prop("bench", parent, cf)
			prop("scope", parent, cf * CFrame.new(-3.4, 3.8, 0.7) * CFrame.Angles(0, 0.4, 0), 0.8)
			if face == side then
				local spinner = prop("centrifuge", parent, cf * CFrame.new(3.6, 3.8, 0.4), 0.7)
				idle(spinner:FindFirstChild("centrifuge_rotor"), "spin")
			end
		end
		for i = 0, 1 do
			prop(
				"cabinet",
				parent,
				CFrame.new(side * (15 + i * 7.2), 0, HALF_Z - 3.2) * CFrame.Angles(0, math.pi, 0)
			)
		end
		prop("iv", parent, CFrame.new(side * 32, 0, HALF_Z - 5) * CFrame.Angles(0, 2.4, 0))
	end
	local notices = {
		{ "WASH YOUR MEMBRANE", "before and after every patient" },
		{ "NO SPORES PAST THIS POINT", "declare all cultures at the desk" },
		{ "FEVER IS A TOOL", "use it wisely" },
		{ "LOST AN ORGANELLE?", "ask Dr. Ryan" },
	}
	for i, notice in notices do
		local side = if i % 2 == 0 then 1 else -1
		local z = if i <= 2 then 48 else -48 -- between the pillars
		local cf = CFrame.new(side * (HALF_X - 1.6), 14, z)
			* CFrame.Angles(0, -side * math.pi / 2, 0)
		local board = display(parent, "Notice", Vector3.new(13, 5.4, 0.3), cf, TRIM)
		line(board, notice[1], 0.16, 0.36, PALE)
		line(board, notice[2], 0.56, 0.28, CYAN, READOUT)
	end
end

function LobbyBuilder.build(arena: Folder, callbacks: Callbacks): { Bed }
	buildRoom(arena)
	buildFurniture(arena)

	local beds: { Bed } = {}
	for i, stage in Stages.LIST do
		local bay = wardX(i)
		buildWard(arena, stage, bay)
		for n = 1, #Difficulty.LIST do
			local x = bay + (n - (#Difficulty.LIST + 1) / 2) * BED_GAP
			table.insert(beds, buildBed(arena, stage, n, #beds + 1, x))
		end
	end
	table.insert(beds, buildLabPad(arena))
	-- Nothing behind these yet: the walls are free for the next features.
	buildDoor(arena, -BAY, "WING B", "SEALED: QUARANTINE", rgb(238, 178, 92))
	buildDoor(arena, BAY, "WING C", "SEALED: UNDER CONSTRUCTION", rgb(238, 178, 92))

	for i, cell in CELLS do
		local cf = CFrame.new(-HALF_X + 9, 0, -21 + (i - 1) * 15) * CFrame.Angles(0, math.pi / 2, 0)
		buildCellTube(arena, cell, cf, callbacks)
	end
	for i, specimen in SPECIMENS do
		local cf = CFrame.new(HALF_X - 7, 0, -29 + (i - 1) * 7) * CFrame.Angles(0, -math.pi / 2, 0)
		buildSpecimenTube(arena, specimen, cf)
	end

	buildDoctor(
		arena,
		"DrRyan",
		"DR. RYAN · IMMUNOLOGY",
		Vector3.new(-HALF_X + 21, 0, 34),
		LobbyBuilder.SPAWN_POS,
		rgb(92, 70, 58),
		CYAN,
		"Compare the cells",
		function(player)
			callbacks.onOpenMenu(player, "class")
		end
	)
	buildDoctor(
		arena,
		"DrBernstein",
		"DR. BERNSTEIN · DIAGNOSTICS",
		Vector3.new(MID_BORDER, 0, -30),
		LobbyBuilder.SPAWN_POS,
		rgb(236, 236, 240),
		rgb(238, 118, 134),
		"What lives in each organ",
		function(player)
			callbacks.onOpenMenu(player, "stage")
		end
	)
	return beds
end

return LobbyBuilder
