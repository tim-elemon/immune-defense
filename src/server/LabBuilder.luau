--!strict
-- The testing lab: a petri dish on a scientist's bench, under a microscope. Everything in sight is one sculpt
-- (assets/sculta/lab_scene.sculta) that already stands in place; this file colours it and makes the dish solid.
-- Client/LabScene lets the scientist watch. Only colonies, floor and glass can be touched.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GLASS_HEIGHT =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning")).Lab.Glass

local LabBuilder = {}

LabBuilder.CENTER = Vector3.new(460, 0, 420) -- the middle of the dish floor
LabBuilder.RADIUS = 150
LabBuilder.SPAWN_POS = LabBuilder.CENTER + Vector3.new(0, 4, 90)
local SCALE = 10 -- studs per unit of the sculpt

local rgb = Color3.fromRGB
local GLASS = Enum.Material.Glass
type Look = { color: Color3, material: Enum.Material?, clear: number? }
-- By part name, or by the word before the underscore.
local LOOKS: { [string]: Look } = {
	dish = { color = rgb(204, 236, 240), clear = 0.72 }, -- no Glass material: it would hide the flasks behind it,
	colonyA = { color = rgb(238, 228, 200) },
	colonyB = { color = rgb(222, 108, 92) },
	colonyC = { color = rgb(124, 172, 112) },
	colonyD = { color = rgb(164, 124, 194) },
	foldA = { color = rgb(220, 146, 172) },
	scope_body = { color = rgb(222, 230, 234) },
	scope_dark = { color = rgb(52, 64, 74) },
	scope_brass = { color = rgb(204, 162, 90) },
	light_lens = { color = rgb(255, 250, 230), material = Enum.Material.Neon },
	light_beam = { color = rgb(255, 250, 230), material = Enum.Material.Neon, clear = 0.95 },
	giant_coat = { color = rgb(232, 238, 242) },
	giant_trim = { color = rgb(196, 212, 222) },
	giant_neck = { color = rgb(206, 150, 120) },
	giant_gloves = { color = rgb(92, 150, 214) },
	head_skin = { color = rgb(214, 160, 128) },
	head_cap = { color = rgb(104, 184, 190) },
	head_mask = { color = rgb(150, 208, 214) },
	head_goggles = { color = rgb(44, 54, 64) },
	head_brows = { color = rgb(74, 48, 38) },
	head_whites = { color = rgb(250, 250, 246) },
	eye = { color = rgb(48, 32, 28) },
	glass = { color = rgb(214, 238, 242), material = GLASS, clear = 0.7 },
	fluid_flask = { color = rgb(226, 88, 142), clear = 0.15 },
	fluid_tubes = { color = rgb(96, 204, 160), clear = 0.15 },
	rack = { color = rgb(178, 134, 94) },
	tool_pipette = { color = rgb(58, 120, 200) },
	tool_tip = { color = rgb(226, 236, 240), clear = 0.4 },
	tool_pencil = { color = rgb(238, 184, 66) },
	ally_body = { color = rgb(116, 214, 152) },
	ally_core = { color = rgb(48, 126, 104) },
	ally_plaster = { color = rgb(240, 210, 174) },
	paper = { color = rgb(244, 238, 222) },
}

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CastShadow = false
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

-- What makes the glass solid: a ring of walls as high as the rim you see, and an invisible lid on top of it.
local function fence(parent: Instance)
	local sides, thick = 40, 20
	local width = 2 * math.pi * (LabBuilder.RADIUS + thick) / sides + 2
	for i = 1, sides do
		local wall = block(
			parent,
			"DishWall",
			Vector3.new(width, GLASS_HEIGHT + thick, thick),
			CFrame.new(LabBuilder.CENTER)
				* CFrame.Angles(0, i / sides * math.pi * 2, 0)
				* CFrame.new(0, (GLASS_HEIGHT + thick) / 2, -LabBuilder.RADIUS - thick / 2),
			Color3.new()
		)
		wall.Transparency = 1
	end
	local lid = block(
		parent,
		"DishLid",
		Vector3.new(340, thick, 340),
		CFrame.new(LabBuilder.CENTER + Vector3.yAxis * (GLASS_HEIGHT + thick / 2)),
		Color3.new()
	)
	lid.Transparency = 1
	lid.CanQuery = false
end

-- What the scientist wrote on the bottom of the dish.
local function writing(floor: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right -- the top of a standing cylinder
	gui.CanvasSize = Vector2.new(1000, 1000)
	gui.LightInfluence = 1
	gui.Parent = floor
	for i, text in { "TRIAL 47", "immune response" } do
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		-- The canvas lies a quarter turn off, so "down" on the floor is its x axis.
		label.Position = UDim2.fromScale(0.5 - (0.1 + i * 0.05), 0.5)
		label.Size = UDim2.fromScale(0.6, 0.1)
		label.Rotation = 90
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.PermanentMarker
		label.TextSize = if i == 1 then 60 else 34
		label.TextColor3 = rgb(70, 60, 110)
		label.TextTransparency = 0.6
		label.Text = text
		label.Parent = gui
	end
end

-- A wounded cell to practise healing on: the server gives it 50 health again once it is full.
local function ally(parent: Instance, source: Instance?)
	local model = if source then source:Clone() :: Model else Instance.new("Model")
	model.Name = "AllyDummy"
	model:SetAttribute("IsAllyDummy", true)
	model:ScaleTo(1.5)
	model:PivotTo(CFrame.new(LabBuilder.CENTER + Vector3.new(-34, 0, 62)))
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = LOOKS[part.Name].color
		end
	end
	local hum = Instance.new("Humanoid")
	hum.EvaluateStateMachine = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.MaxHealth, hum.Health = 100, 50
	hum.Parent = model
	model.Parent = parent
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(8, 1.8)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 140
	gui.Adornee = model:FindFirstChildWhichIsA("BasePart")
	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.55)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.TextColor3 = rgb(200, 250, 214)
	name.TextStrokeTransparency = 0.3
	name.Text = "WOUNDED ALLY"
	name.Parent = gui
	local back = Instance.new("Frame")
	back.Position = UDim2.fromScale(0.1, 0.65)
	back.Size = UDim2.fromScale(0.8, 0.3)
	back.BackgroundColor3 = rgb(24, 15, 20)
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = rgb(92, 222, 134)
	fill.Parent = back
	local function show()
		fill.Size = UDim2.fromScale(hum.Health / hum.MaxHealth, 1)
	end
	hum.HealthChanged:Connect(show)
	show()
	gui.Parent = model
end

function LabBuilder.build(
	arena: Folder
): ({ { pos: Vector3, radius: number, topY: number } }, { any })
	local center = LabBuilder.CENTER
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local source = assets and assets:FindFirstChild("Lab")
	local obstacles = {}
	if source and source:IsA("Model") then
		local scene = source:Clone()
		scene.Name = "LabScene"
		scene.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		scene:ScaleTo(SCALE)
		scene:PivotTo(CFrame.new(center))
		for _, part in scene:GetChildren() do
			if not part:IsA("BasePart") then
				continue
			end
			local group = string.match(part.Name, "^[^_]+") or ""
			local look = LOOKS[part.Name] or LOOKS[group] or LOOKS.paper
			if part.Name == "dish_rim" then
				-- Sculpted low; pulled up here, so that you always see what stops you.
				local bottom = part.Position.Y - part.Size.Y / 2
				local height = center.Y + GLASS_HEIGHT - bottom
				part.Size = Vector3.new(part.Size.X, height, part.Size.Z)
				part.Position = Vector3.new(part.Position.X, bottom + height / 2, part.Position.Z)
			end
			local solid = string.find(group, "^colony") ~= nil or string.find(group, "^fold") ~= nil
			part.Color = look.color
			part.Material = look.material or Enum.Material.SmoothPlastic
			part.Transparency = look.clear or 0
			part.CanCollide, part.CanQuery, part.CanTouch = solid, solid, false
			if solid then
				table.insert(obstacles, {
					pos = part.Position,
					radius = math.max(part.Size.X, part.Size.Z) / 2,
					topY = part.Position.Y + part.Size.Y / 2,
				})
			end
		end
		scene.Parent = arena
	else
		warn("ReplicatedStorage.Assets.Lab is missing: the dish is empty")
	end

	-- The jelly the colonies grow on.
	local floor = block(
		arena,
		"Agar",
		Vector3.new(6, LabBuilder.RADIUS * 2 + 4, LabBuilder.RADIUS * 2 + 4),
		CFrame.new(center - Vector3.yAxis * 3) * CFrame.Angles(0, 0, math.rad(90)),
		rgb(238, 214, 164)
	)
	floor.Shape = Enum.PartType.Cylinder
	writing(floor)
	fence(arena)

	-- The room around the bench: far away and hazy, and nobody can get there.
	local room = Instance.new("Model")
	room.Name = "Room"
	room.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the walls are further away than streaming reaches
	local function far(name: string, size: Vector3, at: Vector3, color: Color3)
		local p = block(room, name, size, CFrame.new(center + at), color)
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		return p
	end
	far("Bench", Vector3.new(1700, 30, 1000), Vector3.new(0, -25, 135), rgb(176, 196, 206))
	far("BenchEdge", Vector3.new(1700, 60, 12), Vector3.new(0, -42, -371), rgb(112, 136, 150))
	local wall = rgb(150, 172, 182)
	far("Ground", Vector3.new(2040, 20, 2040), Vector3.new(0, -420, 0), rgb(96, 116, 128))
	far("Ceiling", Vector3.new(2040, 20, 2040), Vector3.new(0, 900, 0), rgb(198, 212, 218))
	for _, side in { -1, 1 } do
		far("Wall", Vector3.new(20, 1320, 2040), Vector3.new(side * 1010, 240, 0), wall)
		far("Wall", Vector3.new(2040, 1320, 20), Vector3.new(0, 240, side * 1010), wall)
		for row = -1, 1 do
			far(
				"Lamp",
				Vector3.new(90, 8, 420),
				Vector3.new(side * 420, 888, row * 560),
				rgb(240, 250, 252)
			).Material =
				Enum.Material.Neon
		end
		-- Shelves behind the scientist, full of boxes and bottles too far away to make out.
		for shelf = 0, 2 do
			far(
				"Shelf",
				Vector3.new(620, 14, 110),
				Vector3.new(side * 600, 130 + shelf * 190, -940),
				rgb(104, 128, 142)
			)
			for box = 1, 6 do
				local size = Vector3.new(
					50 + (box * 37 + shelf * 23) % 38,
					60 + (box * 53 + shelf * 41) % 80,
					70
				)
				far(
					"Box",
					size,
					Vector3.new(side * 600 - 340 + box * 97, 137 + shelf * 190 + size.Y / 2, -940),
					Color3.fromHSV(((box * 5 + shelf * 7 + side) % 12) / 12, 0.22, 0.72)
				)
			end
		end
	end
	room.Parent = arena

	ally(arena, assets and assets:FindFirstChild("LabAlly"))

	-- Where live enemies come from: over the rim, on every side.
	local holes = {}
	for i = 1, 16 do
		local dir = CFrame.Angles(0, i / 16 * math.pi * 2, 0).LookVector
		table.insert(
			holes,
			{ pos = center + dir * 128 + Vector3.yAxis * 30, kind = "wall", normal = -dir }
		)
	end
	return obstacles, holes
end

return LabBuilder
