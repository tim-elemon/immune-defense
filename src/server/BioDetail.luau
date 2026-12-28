--!strict
-- ProceduralModel generator for the small living detail in an organ: hanging tendons, glowing
-- capillaries that climb the walls, villi and lipid beads. Seeded, so a stage always looks the same.
-- Every repeated piece shares one mesh and material, so the engine draws them as instances.
-- Nothing here collides or blocks shots. Pieces are fixed to the flesh they grow on and move with it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Flesh = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Flesh"))

local BioDetail = {}

BioDetail.Attributes = {
	Seed = 1013,
	Density = 1,
	TissueColor = Color3.fromRGB(184, 154, 162),
	TissueVariant = "CardiacRib",
	VillusColor = Color3.fromRGB(210, 150, 156),
	VillusVariant = "CardiacTissue",
	VeinColor = Color3.fromRGB(255, 70, 84),
	LipidColor = Color3.fromRGB(255, 214, 130),
}

type Params = {
	Size: Vector3,
	Attributes: typeof(BioDetail.Attributes),
	Pause: (self: any) -> (),
}

function BioDetail.OnGenerate(params: Params, target: Instance)
	local arena = Workspace:FindFirstChild("ImmuneArena")
	local flesh = arena and arena:FindFirstChild("Flesh")
	if not arena or not flesh then
		return
	end
	local a = params.Attributes
	local rng = Random.new(a.Seed)
	local height = params.Size.Y

	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	local surfaces = RaycastParams.new()
	surfaces.FilterType = Enum.RaycastFilterType.Include
	walls:AddToFilter(flesh:WaitForChild("Wall"))
	surfaces:AddToFilter({ flesh:WaitForChild("Wall"), flesh:WaitForChild("Floor") })
	for _, part in arena:GetChildren() do
		if string.find(part.Name, "OrganPillar_", 1, true) == 1 then
			surfaces:AddToFilter(part)
		end
	end

	local function wallAt(angle: number, y: number): RaycastResult?
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 400
		return Workspace:Raycast(Vector3.new(0, y, 0), out, walls)
	end

	local function finish(
		part: BasePart,
		name: string,
		color: Color3,
		variant: string?,
		host: Instance?
	)
		part.Name = name
		part.Color = color
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = if variant then Enum.Material.Leather else Enum.Material.Neon
		part.MaterialVariant = variant or ""
		if host and host:IsA("BasePart") and host:HasTag(Flesh.TAG) then
			Flesh.attach(part, host)
		end
		part.Parent = target
	end

	local function bead(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		variant: string?,
		host: Instance?
	): Part
		local part = Instance.new("Part")
		part.Size = size
		part.CFrame = cf
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
		finish(part, name, color, variant, host)
		return part
	end

	-- Tendons hanging from the vault, every third one with a glistening droplet at its tip.
	for i = 1, math.round(34 * a.Density) do
		params:Pause()
		local angle = rng:NextNumber(0, math.pi * 2)
		local reach = rng:NextNumber(0.28, 0.9)
		local length = rng:NextNumber(14, 34)
		local width = rng:NextNumber(1.8, 4.2)
		local tilt = CFrame.Angles(rng:NextNumber(-0.14, 0.14), 0, rng:NextNumber(-0.14, 0.14))
		local wall = wallAt(angle, height * 0.5)
		if wall then
			local x, z = wall.Position.X * reach, wall.Position.Z * reach
			local cf = CFrame.new(x, height - length * 0.36, z) * tilt
			local size = Vector3.new(width, length, width)
			local tendon = bead("Tendon", size, cf, a.TissueColor, a.TissueVariant)
			Flesh.mark(tendon, "ceiling", true)
			if i % 3 == 0 then
				local tip = cf * CFrame.new(0, -length * 0.5, 0)
				bead(
					"Droplet",
					Vector3.new(0.8, 1.1, 0.8) * width * 0.5,
					tip,
					a.LipidColor,
					nil,
					tendon
				)
			end
		end
	end

	-- Capillaries: short glowing cylinders chained up the real wall surface, forking as they climb.
	-- The heading drifts instead of jumping, so they curve like vessels rather than zigzag.
	local function capillary(angle: number, y: number, width: number, steps: number, turn: number)
		local last: Vector3? = nil
		for _ = 1, steps do
			params:Pause()
			local hit = wallAt(angle, y)
			local point = if hit then hit.Position + hit.Normal * width * 0.2 else nil
			if last and point then
				local part = Instance.new("Part")
				part.Shape = Enum.PartType.Cylinder
				part.Size = Vector3.new((point - last).Magnitude + width * 0.7, width, width)
				part.CFrame = CFrame.lookAt((point + last) / 2, point)
					* CFrame.Angles(0, math.pi / 2, 0)
				finish(part, "Capillary", a.VeinColor, nil, hit and hit.Instance)
				if width > 0.6 and rng:NextNumber() < 0.16 then
					capillary(angle, y, width * 0.6, 7, -turn + rng:NextNumber(-0.01, 0.01))
				end
			end
			last = point
			turn = math.clamp(turn + rng:NextNumber(-0.007, 0.007), -0.016, 0.016)
			angle += turn
			y += rng:NextNumber(3, 4.5)
			width *= 0.95
		end
	end
	local strands = math.round(16 * a.Density)
	for i = 1, strands do
		local angle = (i / strands) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		capillary(angle, rng:NextNumber(4, 14), rng:NextNumber(1, 1.5), rng:NextInteger(12, 20), 0)
	end

	-- A random spot on a wall, pillar, mound or the central crest, clear of the organ and spawn.
	local function randomSpot(): RaycastResult?
		local angle = rng:NextNumber(0, math.pi * 2)
		if rng:NextNumber() < 0.6 then
			return wallAt(angle, rng:NextNumber(6, 58))
		end
		local r = rng:NextNumber(38, 130)
		local from = Vector3.new(math.cos(angle) * r, height * 0.8, math.sin(angle) * r)
		local hit = Workspace:Raycast(from, Vector3.new(0, -height, 0), surfaces)
		return if hit and hit.Normal.Y > 0.35 then hit else nil
	end

	local function spread(spot: RaycastResult, distance: number): RaycastResult?
		local basis = CFrame.lookAt(spot.Position, spot.Position + spot.Normal)
		local offset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), 0) * distance
		return Workspace:Raycast(
			(basis * CFrame.new(offset)).Position + spot.Normal * 6,
			spot.Normal * -14,
			surfaces
		)
	end

	-- CFrame at a surface point with +Y along the normal, leaning a little at random.
	local function upright(hit: RaycastResult): CFrame
		return CFrame.lookAt(hit.Position, hit.Position + hit.Normal)
			* CFrame.Angles(-math.pi / 2, 0, 0)
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			* CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3))
	end

	-- Villi: one shared Sculta mesh, cloned in clusters. Every fourth cluster has glowing tips.
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local model = assets and assets:FindFirstChild("VillusModel")
	local villus = model and model:FindFirstChildWhichIsA("MeshPart", true)
	if villus then
		for i = 1, math.round(45 * a.Density) do
			params:Pause()
			local spot = randomSpot()
			if spot then
				local onGround = spot.Normal.Y > 0.35
				for _ = 1, 9 do
					local hit = spread(spot, if onGround then 1.6 else 2.8)
					if hit then
						local tall = if onGround then rng:NextNumber(2, 4) else rng:NextNumber(4, 8)
						local cf = upright(hit)
						local part = villus:Clone()
						part.Size = Vector3.new(tall * 0.3, tall, tall * 0.2)
						part.CFrame = cf * CFrame.new(0, tall * 0.45, 0)
						finish(part, "Villus", a.VillusColor, a.VillusVariant, hit.Instance)
						if i % 4 == 0 then
							local size = Vector3.one * tall * 0.1
							bead(
								"VillusTip",
								size,
								cf * CFrame.new(0, tall * 0.95, 0),
								a.LipidColor,
								nil,
								hit.Instance
							)
						end
					end
				end
			end
		end
	end

	-- Lipid beads: small clumps of glowing fat globules pressed into the tissue.
	for _ = 1, math.round(26 * a.Density) do
		params:Pause()
		local spot = randomSpot()
		if spot then
			for _ = 1, 3 do
				local hit = spread(spot, 1.8)
				if hit then
					local s = rng:NextNumber(0.7, 2)
					bead(
						"Lipid",
						Vector3.new(s, s * 0.7, s),
						upright(hit),
						a.LipidColor,
						nil,
						hit.Instance
					)
				end
			end
		end
	end
end

return BioDetail
