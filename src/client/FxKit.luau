--!strict
-- The pieces every effect is built from, in the game's inked-tissue look: torn rings, splats, twisted strands,
-- membranes and flying flesh. Everything here is local and cosmetic.
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local V = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning")).Visuals

local RING = "rbxassetid://72592224779438"
local SPLAT = "rbxassetid://88165432230275"
local STRAND = "rbxassetid://96830915674614"
local MAX_GIBS = 140

local FxKit = {}

local folder = Instance.new("Folder")
folder.Name = "ClientFx"
folder.Parent = Workspace
FxKit.folder = folder

local assets = ReplicatedStorage:FindFirstChild("Assets")
local props = assets and assets:FindFirstChild("FxProps")

local function ghost(shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end
FxKit.ghost = ghost

local origin = ghost(Enum.PartType.Block)
origin.Name = "Origin"
origin.Size = Vector3.one * 0.05
origin.Transparency = 1
origin.Parent = folder

local function numbers(...: number): NumberSequence
	local keys = {}
	local list = { ... }
	for i = 1, #list, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(list[i], list[i + 1]))
	end
	return NumberSequence.new(keys)
end

function FxKit.point(position: Vector3, life: number?): Attachment
	local point = Instance.new("Attachment")
	point.Position = position
	point.Parent = origin
	if life then
		Debris:AddItem(point, life)
	end
	return point
end

function FxKit.splatEmitter(color: Color3, size: number): ParticleEmitter
	local em = Instance.new("ParticleEmitter")
	em.Texture = SPLAT
	em.Color = ColorSequence.new(color)
	em.Size = numbers(0, size * 0.5, 0.15, size, 0.6, size * 0.8, 1, 0)
	em.Transparency = numbers(0, 0, 0.8, 0, 1, 1)
	em.Rotation = NumberRange.new(0, 360)
	em.RotSpeed = NumberRange.new(-160, 160)
	em.SpreadAngle = Vector2.new(180, 180)
	em.LightInfluence = 0.25
	em.Rate = 0
	return em
end

function FxKit.splats(position: Vector3, color: Color3, count: number, size: number, speed: number)
	local n = math.floor(count * V.Gore + 0.5)
	if n < 1 then
		return
	end
	local em = FxKit.splatEmitter(color, size)
	em.Lifetime = NumberRange.new(0.3, 0.65)
	em.Speed = NumberRange.new(speed * 0.35, speed)
	em.Drag = 2.5
	em.Acceleration = Vector3.new(0, -55, 0)
	em.Parent = FxKit.point(position, 1)
	em:Emit(n)
end

-- A jet of droplets that reaches `reach` studs.
function FxKit.spray(from: Vector3, dir: Vector3, reach: number, cone: number, color: Color3)
	local em = FxKit.splatEmitter(color, 1.5)
	em.Lifetime = NumberRange.new(0.22, 0.32)
	em.Speed = NumberRange.new(reach * 3, reach * 3.6)
	em.SpreadAngle = Vector2.one * math.deg(cone)
	em.EmissionDirection = Enum.NormalId.Front
	em.Acceleration = Vector3.new(0, -30, 0)
	local point = FxKit.point(from, 0.5)
	point.CFrame = CFrame.lookAt(from, from + dir)
	em.Parent = point
	em:Emit(math.ceil(7 * V.Gore))
end

-- A torn ring that opens to `radius` studs.
function FxKit.ring(position: Vector3, color: Color3, radius: number, life: number)
	local em = Instance.new("ParticleEmitter")
	em.Texture = RING
	em.Color = ColorSequence.new(color)
	em.Size = numbers(0, radius * 0.25, 0.35, radius * 0.8, 1, radius * 1.05)
	em.Transparency = numbers(0, 0, 0.45, 0.15, 1, 1)
	em.Rotation = NumberRange.new(0, 360)
	em.RotSpeed = NumberRange.new(-40, 40)
	em.Lifetime = NumberRange.new(life)
	em.Speed = NumberRange.new(0)
	em.LightInfluence = 0.1
	em.Rate = 0
	em.Parent = FxKit.point(position, life + 0.2)
	em:Emit(1)
end

function FxKit.light(position: Vector3, color: Color3, range: number, life: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 3.5 * V.Bloom
	light.Parent = FxKit.point(position, life)
	TweenService:Create(light, TweenInfo.new(life), { Brightness = 0 }):Play()
end

-- A thin glowing bubble that shows how far a blast reaches.
function FxKit.membrane(center: Vector3, radius: number, color: Color3, life: number)
	local ball = ghost(Enum.PartType.Ball)
	ball.Material = Enum.Material.ForceField
	ball.Color = color
	ball.Size = Vector3.one * radius * 0.5
	ball.Position = center
	ball.Parent = folder
	TweenService
		:Create(
			ball,
			TweenInfo.new(life, Enum.EasingStyle.Quint),
			{ Size = Vector3.one * radius * 2 }
		)
		:Play()
	TweenService
		:Create(ball, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(ball, life)
end

-- A twisted fibre between two attachments.
function FxKit.strand(from: Attachment, to: Attachment, color: Color3, width: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.Texture = STRAND
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = width * 4.5
	beam.TextureSpeed = 0
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(0)
	beam.Width0 = width
	beam.Width1 = width
	beam.FaceCamera = true
	beam.LightInfluence = 0.25
	beam.Brightness = 2 -- the ink in the texture darkens it from afar
	beam.Segments = 12
	beam.Parent = from
	return beam
end

-- A strand that whips from one place to another and withers.
function FxKit.lash(from: Vector3, to: Vector3, color: Color3, width: number, life: number)
	local a, b = FxKit.point(from, life), FxKit.point(to, life)
	a.CFrame = CFrame.lookAt(from, to) * CFrame.Angles(0, math.rad(90), 0)
	b.CFrame = CFrame.lookAt(to, from) * CFrame.Angles(0, math.rad(90), 0)
	local beam = FxKit.strand(a, b, color, width)
	beam.CurveSize0 = (math.random() - 0.5) * (to - from).Magnitude * 0.6
	beam.CurveSize1 = (math.random() - 0.5) * (to - from).Magnitude * 0.6
	TweenService
		:Create(beam, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Width0 = 0,
			Width1 = 0,
			CurveSize0 = 0,
			CurveSize1 = 0,
		})
		:Play()
end

-- The streak of a shot: a pale core in a coloured glow.
function FxKit.tracer(from: Vector3, to: Vector3, color: Color3, width: number, life: number?)
	local length = (to - from).Magnitude
	if length < 2 then
		return
	end
	for _, layer in { { 1, 0.05, 0.6 }, { 2.4, 0.6, 0 } } do
		local streak = ghost(Enum.PartType.Block)
		streak.Material = Enum.Material.Neon
		streak.Color = color:Lerp(Color3.new(1, 1, 1), layer[3])
		streak.Transparency = layer[2]
		streak.Size = Vector3.new(width * layer[1], width * layer[1], length)
		streak.CFrame = CFrame.lookAt((from + to) / 2, to)
		streak.Parent = folder
		TweenService:Create(streak, TweenInfo.new(life or 0.11, Enum.EasingStyle.Quad), {
			Size = Vector3.new(0.01, 0.01, length),
			Transparency = 1,
		}):Play()
		Debris:AddItem(streak, (life or 0.11) + 0.01)
	end
end

function FxKit.prop(name: string, color: Color3, size: number): BasePart?
	local template = props and props:FindFirstChild(name)
	if not template then
		return nil
	end
	local part = template:Clone() :: BasePart
	local skin = part:FindFirstChildOfClass("SurfaceAppearance")
	if skin then
		skin.Color = color
	else
		part.Color = color
	end
	part.Size *= size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

type Gib = {
	part: BasePart,
	velocity: Vector3,
	spin: Vector3,
	born: number,
	life: number,
	size: Vector3,
}
local gibs: { Gib } = {}

-- Torn-off flesh, thrown outward. Falls, spins and shrinks away.
function FxKit.gibs(
	name: string,
	position: Vector3,
	color: Color3,
	count: number,
	size: number,
	speed: number
)
	for _ = 1, math.floor(count * V.Gore + 0.5) do
		local part = if #gibs < MAX_GIBS
			then FxKit.prop(name, color, size * (0.6 + math.random() * 0.8))
			else nil
		if not part then
			return
		end
		local dir =
			Vector3.new(math.random() - 0.5, math.random() * 0.9 - 0.25, math.random() - 0.5).Unit
		part.CFrame = CFrame.new(position + dir * size)
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		part.Parent = folder
		table.insert(gibs, {
			part = part,
			velocity = dir * speed * (0.5 + math.random() * 0.6),
			spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22,
			born = time(),
			life = 0.7 + math.random() * 0.5,
			size = part.Size,
		})
	end
end

RunService.RenderStepped:Connect(function(dt)
	local now = time()
	for i = #gibs, 1, -1 do
		local g = gibs[i]
		local age = (now - g.born) / g.life
		if age >= 1 then
			g.part:Destroy()
			gibs[i] = gibs[#gibs]
			gibs[#gibs] = nil
			continue
		end
		g.velocity = g.velocity * (1 - math.min(1, dt * 1.6)) - Vector3.yAxis * 85 * dt
		g.part.CFrame = (g.part.CFrame + g.velocity * dt)
			* CFrame.Angles(g.spin.X * dt, g.spin.Y * dt, g.spin.Z * dt)
		if age > 0.55 then
			g.part.Size = g.size * math.max(0.05, 1 - (age - 0.55) / 0.45)
		end
	end
end)

task.spawn(function()
	-- Guns and enemies too, or each one shows up blank the first time it is drawn.
	ContentProvider:PreloadAsync({ RING, SPLAT, STRAND, assets or folder })
end)

return FxKit
