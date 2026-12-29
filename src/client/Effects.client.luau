--!strict
-- Draws what the server announces: kills, blasts, abilities, the hook, traps and everybody else's shots.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Classes = require(Shared:WaitForChild("Classes"))
local CueTimes = require(Shared:WaitForChild("CueTimes"))
local Perks = require(Shared:WaitForChild("Tuning")).Perks
local FxKit = require(script.Parent:WaitForChild("FxKit"))
local GunFeel = require(script.Parent:WaitForChild("GunFeel"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local me = Players.LocalPlayer
local GOLD = Color3.fromRGB(246, 226, 150)
local BLUE = Color3.fromRGB(110, 190, 255)
local GREEN = Color3.fromRGB(120, 226, 130)
local CYAN = Color3.fromRGB(96, 220, 232)
local ROPE = Color3.fromRGB(255, 148, 138)
local ACID = Color3.fromRGB(196, 226, 62)
local CLAW_SPEED = 700

local function tail(part: BasePart, color: Color3, width: number, rate: number)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position, b.Position = Vector3.new(0, width / 2, 0), Vector3.new(0, -width / 2, 0)
	a.Parent, b.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Lifetime = 0.28
	trail.FaceCamera = true
	trail.LightInfluence = 0.2
	trail.Parent = part
	local drips = FxKit.splatEmitter(color, 0.8)
	drips.Rate = rate
	drips.Lifetime = NumberRange.new(0.25, 0.45)
	drips.Speed = NumberRange.new(1, 5)
	drips.Acceleration = Vector3.new(0, -20, 0)
	drips.Parent = part
end

local weave: (BasePart, number, number, Color3, number, boolean) -> ()
local handOf: (Player) -> Vector3?

local draw: { [string]: (...any) -> () } = {}

function draw.shot(
	from: Vector3,
	to: Vector3,
	color: Color3,
	width: number,
	shooter: number,
	life: number?
)
	if shooter ~= me.UserId then -- GunFeel already drew your own
		FxKit.tracer(from, to, color, width, life)
	end
end

function draw.spray(
	from: Vector3,
	dir: Vector3,
	reach: number,
	cone: number,
	color: Color3,
	shooter: number
)
	if shooter ~= me.UserId then
		FxKit.spray(from, dir, reach, cone, color)
	end
end

function draw.impact(position: Vector3, color: Color3, weak: boolean)
	FxKit.splats(position, if weak then GOLD else color, if weak then 7 else 3, 1.1, 26)
	if weak then
		FxKit.ring(position, GOLD, 3.2, 0.22)
	end
end

function draw.blast(center: Vector3, radius: number, color: Color3)
	FxKit.ring(center, color, radius, 0.34)
	FxKit.splats(center, color, math.clamp(radius, 4, 14), 0.8 + radius * 0.09, radius * 4)
	if radius > 6 then
		FxKit.membrane(center, radius, color, 0.4)
		FxKit.light(center, color, radius * 2, 0.3)
	end
end

function draw.death(center: Vector3, color: Color3, scale: number)
	FxKit.ring(center, color:Lerp(Color3.new(1, 1, 1), 0.35), 4.6 * scale, 0.36)
	FxKit.splats(center, color, 14, 1.15 * scale, 24 * scale)
	FxKit.gibs("chunk", center, color, 6, 0.75 * scale, 24 * scale)
	FxKit.gibs("shred", center, color:Lerp(Color3.new(1, 1, 1), 0.2), 6, 1.1 * scale, 18 * scale)
	FxKit.gibs("nucleoid", center, Color3.new(1, 1, 1), 1, 0.8 * scale, 9 * scale)
	FxKit.light(center, color, 14 * scale, 0.28)
end

function draw.chain(from: Vector3, to: Vector3, color: Color3)
	FxKit.lash(from, to, color, 0.9, 0.38)
end

-- Clonal Strike: antibodies burst out of the thrower's hand, swing wide and stab one marked enemy each.
function draw.volley(owner: Player, targets: { Model }, gap: number)
	local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local camera = Workspace.CurrentCamera
	local look = if owner == me then camera.CFrame else root.CFrame
	local from = (look * CFrame.new(0, -0.6, -4)).Position
	FxKit.ring(from, BLUE, 7, 0.3)
	FxKit.light(from, BLUE, 26, 0.3)
	if owner == me then
		Sfx.play("strike_cast", 0.9)
		GunFeel.kick({ recoilKick = 0.5, recoilPitch = 0.035 }, 0)
	end
	for i, target in targets do
		local body = target.PrimaryPart
		local antibody = FxKit.prop("antibody", BLUE, 1.7)
		if not body or not antibody then
			continue
		end
		-- They fan out like the ribs of a hand, so ten of them do not look like one.
		local turn = (i - 0.5) / #targets * math.pi * 2
		local swing = look:VectorToWorldSpace(Vector3.new(math.cos(turn), math.sin(turn), 0))
		local bend = from + look.LookVector * 12 + swing * 14
		local goal, born, flight = body.Position, time(), Perks.StrikeFly + (i - 1) * gap
		tail(antibody, BLUE, 0.9, 0)
		antibody.Position = from
		antibody.Parent = FxKit.folder
		local follow: RBXScriptConnection
		follow = RunService.RenderStepped:Connect(function()
			local age = time() - born
			if age > flight + 0.12 then
				follow:Disconnect()
				antibody:Destroy()
				return
			end
			goal = if body.Parent then body.Position else goal
			local along = math.min(1, age / flight) ^ 1.6
			local a, b = from:Lerp(bend, along), bend:Lerp(goal, along)
			local at, way = a:Lerp(b, along), b - a
			if way.Magnitude > 0.1 then
				-- The importer turned it around: its arms are at the back.
				antibody.CFrame = CFrame.lookAt(at, at - way) * CFrame.Angles(0, 0, turn + age * 14)
			end
		end)
	end
end

-- One of them gets there.
function draw.strike(target: Vector3)
	Sfx.play("strike_hit", 0.7)
	FxKit.ring(target, Color3.new(1, 1, 1), 5, 0.16)
	draw.blast(target, 7.5, BLUE)
	FxKit.gibs("antibody", target, BLUE, 5, 0.4, 30)
end

-- Engulf: what is left of an enemy goes down in one gulp.
function draw.engulf(owner: Player, from: Vector3, color: Color3)
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	if owner == me then
		Sfx.play("gulp", 0.8)
	end
	FxKit.ring(from, GOLD, 5, 0.25)
	for i = 1, 5 do
		local bite = FxKit.prop("chunk", color, 1.6)
		if not bite then
			return
		end
		local start = from
			+ Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 4
		local size, born = bite.Size, time() + i * 0.02
		bite.Position = start
		bite.Parent = FxKit.folder
		local follow: RBXScriptConnection
		follow = RunService.RenderStepped:Connect(function()
			local along = math.clamp((time() - born) / 0.22, 0, 1)
			if along >= 1 or not root.Parent then
				follow:Disconnect()
				bite:Destroy()
				return
			end
			-- Into the mouth, which is just below the camera.
			bite.Position = start:Lerp(root.Position + Vector3.new(0, 0.5, 0), along * along)
			bite.Size = size * (1 - along * 0.6)
		end)
	end
end

-- Somebody uses their ultimate. A wide, slow ring: big enough to notice, thin enough to see through.
function draw.ultimate(center: Vector3, classId: string, id: string)
	local def = Classes.getClass(classId) :: Classes.ClassDef
	local first = def.modes[def.modeOrder[1]].color
	local color = Color3.new(first[1], first[2], first[3])
	FxKit.ring(center - Vector3.yAxis * 2, color, 34, 0.7)
	FxKit.membrane(center, 30, color, 0.7)
	FxKit.splats(center, color, 16, 1.1, 60)
	if CueTimes[id] then -- the ones that last
		Sfx.cue(id, 1)
	else
		Sfx.play("land", 0.9)
	end
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Rallying Ligands: a wave of signal molecules, with a strand to every ally it reaches.
function draw.rally(center: Vector3, radius: number)
	FxKit.membrane(center, radius, GOLD, 0.7)
	FxKit.ring(center - Vector3.yAxis * 2, GOLD, radius * 0.7, 0.55)
	FxKit.splats(center, GOLD, 18, 0.9, 60)
	for _, ally in Players:GetPlayers() do
		local root = rootOf(ally)
		if root and (root.Position - center).Magnitude <= radius then
			if ally == me then
				Sfx.cue("rally", 0.8)
			end
			FxKit.lash(center - Vector3.yAxis * 1.5, root.Position - Vector3.yAxis, GOLD, 0.8, 0.6)
		end
	end
end

-- A beat of the pacemaker: a low wall of light that runs outward over the ground. The server checks who jumped it.
local beatWalls = RaycastParams.new()
beatWalls.FilterType = Enum.RaycastFilterType.Include
local BEAT_PIECES = 30
function draw.beat(center: Vector3, reach: number, life: number)
	draw.soundAt("pace_beat", center)
	FxKit.light(center, GOLD, 34, 0.35)
	beatWalls.FilterDescendantsInstances = { Workspace:FindFirstChild("ImmuneArena") :: Instance }
	local pieces = {}
	for i = 1, BEAT_PIECES do
		local piece = FxKit.ghost(Enum.PartType.Block)
		piece.Material = Enum.Material.Neon
		piece.Color = GOLD
		piece.Parent = FxKit.folder
		pieces[i] = piece
	end
	local born = time()
	local run: RBXScriptConnection
	run = RunService.RenderStepped:Connect(function()
		local share = (time() - born) / life
		if share >= 1 then
			run:Disconnect()
		end
		local radius = reach * share
		for i, piece in pieces do
			if share >= 1 then
				piece:Destroy()
				continue
			end
			local angle = i / BEAT_PIECES * math.pi * 2
			local at = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
			local floor = Workspace:Raycast(at + Vector3.yAxis * 14, Vector3.yAxis * -50, beatWalls)
			piece.Size = Vector3.new(radius * 2 * math.pi / BEAT_PIECES * 1.05 + 0.2, 1.6, 0.5)
			piece.CFrame = CFrame.lookAt(
				Vector3.new(at.X, if floor then floor.Position.Y + 0.8 else at.Y - 4, at.Z),
				Vector3.new(center.X, if floor then floor.Position.Y + 0.8 else at.Y - 4, center.Z)
			)
			piece.Transparency = 0.15 + 0.6 * share * share
		end
	end)
end

-- Cytokine Echo: a thick round beam, with rings running down it.
function draw.beam(eye: Vector3, to: Vector3, radius: number, color: Color3, shooter: number)
	local own = shooter == me.UserId
	local from = if own then handOf(me) :: Vector3 else eye
	local way = to - from
	if way.Magnitude < 8 then
		way = (if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis) * 8
	end
	if own then
		Sfx.cue("cytokine_echo", 1)
		GunFeel.kick({ recoilKick = 0.7, recoilPitch = 0.045 }, 0)
	end
	for _, layer in { { 0.3, 0, 0.75, 0 }, { 1, 0.6, 0.15, 7 } } do
		local rod = FxKit.ghost(Enum.PartType.Cylinder)
		local wide = radius * 0.8 * layer[1]
		local skip = way.Unit * (if own then layer[4] else 0) -- the glow starts past your crosshair
		rod.Material = Enum.Material.Neon
		rod.Color = color:Lerp(Color3.new(1, 1, 1), layer[3])
		rod.Transparency = layer[2]
		rod.Size = Vector3.new((way - skip).Magnitude, wide, wide)
		rod.CFrame = CFrame.lookAt(from + (way + skip) * 0.5, from + way)
			* CFrame.Angles(0, math.rad(90), 0)
		rod.Parent = FxKit.folder
		TweenService:Create(rod, TweenInfo.new(0.42, Enum.EasingStyle.Quad), {
			Size = Vector3.new(rod.Size.X, 0.05, 0.05),
			Transparency = 1,
		}):Play()
		task.delay(0.45, rod.Destroy, rod)
	end
	for along = 14, math.min(way.Magnitude, 130), 14 do
		task.delay(along / 900, FxKit.ring, from + way.Unit * along, color, radius, 0.3)
	end
	draw.blast(from + way, radius * 1.6, color)
end

-- Sticky Webbing: strands shoot out of the corpse and wrap whoever they reach for as long as they are stuck.
function draw.web(center: Vector3, targets: { Model }, seconds: number)
	draw.blast(center, 9, GOLD)
	local born = time()
	for _, target in targets do
		local body = target.PrimaryPart
		if not body then
			continue
		end
		local cocoon = FxKit.ghost(Enum.PartType.Ball)
		cocoon.Transparency = 1
		cocoon.Size = Vector3.one
		cocoon.Position = body.Position
		cocoon:SetAttribute("ExpiresAt", Workspace:GetServerTimeNow() + seconds)
		cocoon.Parent = FxKit.folder
		weave(cocoon, body.Size.Magnitude * 0.62, 12, GOLD, 0.8, false)
		local root, tip = FxKit.point(center, seconds), FxKit.point(center, seconds)
		for side = -1, 1 do -- three strands, bent apart
			local strand = FxKit.strand(root, tip, GOLD, 1.1 - math.abs(side) * 0.4)
			strand.CurveSize0 = side * 5
			strand.CurveSize1 = side * -5
		end
		local follow: RBXScriptConnection
		follow = RunService.RenderStepped:Connect(function()
			local age = time() - born
			if age > seconds or not body.Parent then
				follow:Disconnect()
				cocoon:Destroy()
				root:Destroy()
				tip:Destroy()
				return
			end
			cocoon.Position = body.Position
			tip.Position = center:Lerp(body.Position, math.min(1, age / 0.16) ^ 0.5)
		end)
	end
end

type Hook = {
	owner: Player,
	claw: BasePart?,
	hand: Attachment,
	tip: Attachment,
	from: Vector3,
	position: Vector3, -- of the anchor, relative to `part` when there is one
	part: BasePart?,
	enemy: Model?,
	hit: boolean,
	born: number,
	flight: number,
	rope: Beam,
	landed: boolean,
}
local hooks: { Hook } = {}

function handOf(player: Player): Vector3?
	if player == me then
		return (Workspace.CurrentCamera.CFrame * CFrame.new(0.78, -0.55, -2.6)).Position
	end
	local root = rootOf(player)
	return root and (root.CFrame * CFrame.new(1, 0.6, -2)).Position
end

local function dropHook(i: number)
	local h = hooks[i]
	h.hand:Destroy()
	h.tip:Destroy()
	if h.claw then
		h.claw:Destroy()
	end
	table.remove(hooks, i)
end

local solid = RaycastParams.new()
solid.FilterType = Enum.RaycastFilterType.Include

function draw.hook(owner: Player, position: Vector3, enemy: Model?, hit: boolean)
	local from = handOf(owner)
	if not from then
		return
	end
	local part: BasePart? = nil
	local anchor = position
	if hit and not enemy then
		-- The flesh moves, so hold on to the piece of it that was hit.
		local arena = Workspace:FindFirstChild("ImmuneArena")
		solid.FilterDescendantsInstances = { arena }
		local toward = (position - from).Unit * ((position - from).Magnitude + 10)
		local found = arena and Workspace:Raycast(from, toward, solid)
		if found and (found.Position - position).Magnitude < 14 then
			part = found.Instance :: BasePart
			anchor = found.Instance.CFrame:PointToObjectSpace(found.Position)
			-- Stop where the body fits, not inside the surface, or a grazing shot snags on the way.
			local room = found.Position + found.Normal * (1.6 + 1.6 * math.abs(found.Normal.Y))
			if owner == me then
				Movement.reel(part, part.CFrame:PointToObjectSpace(room))
			end
		elseif owner == me then
			Movement.reel(nil, position - (position - from).Unit * 3)
		end
	end
	local hand, tip = FxKit.point(from), FxKit.point(from)
	local claw = FxKit.prop("claw", Color3.new(1, 1, 1), 1.5)
	if claw then
		claw.Parent = FxKit.folder
	end
	table.insert(hooks, {
		owner = owner,
		claw = claw,
		hand = hand,
		tip = tip,
		from = from,
		position = anchor,
		part = part,
		enemy = enemy,
		hit = hit,
		born = time(),
		flight = math.max(0.05, (position - from).Magnitude / CLAW_SPEED),
		rope = FxKit.strand(hand, tip, ROPE, 0.5),
		landed = false,
	})
	local before = hooks[#hooks - 1]
	if owner == me and not (before and before.born == time()) then -- Death Grip throws many at once
		Sfx.play("hook", 0.5)
	end
end

-- Execution: from one enemy to the next.
function draw.leap(owner: Player, position: Vector3)
	local from = handOf(owner)
	if from then
		FxKit.lash(from, position, ROPE, 0.9, 0.3)
	end
	if owner == me then
		Movement.reel(nil, position, Perks.ExecSpeed)
		Sfx.play("whoosh", 0.5)
	end
end

-- A few words under the crosshair: why nothing happened, or what just did.
local cueGui = Instance.new("ScreenGui")
cueGui.Name = "Cue"
cueGui.ResetOnSpawn = false
cueGui.IgnoreGuiInset = true
cueGui.Parent = me:WaitForChild("PlayerGui")
UiStyle.fitToScreen(cueGui, Vector2.new(900, 420))
local cue = Instance.new("TextLabel")
cue.AnchorPoint = Vector2.new(0.5, 0)
cue.Position = UDim2.new(0.5, 0, 0.5, 66)
cue.Size = UDim2.fromOffset(360, 20)
cue.BackgroundTransparency = 1
cue.Font = UiStyle.FONT_TITLE
cue.TextSize = 15
cue.TextColor3 = UiStyle.COLORS.Text
cue.TextStrokeColor3 = UiStyle.COLORS.Ink
cue.TextTransparency, cue.TextStrokeTransparency = 1, 1
cue.Parent = cueGui
function draw.cue(text: string)
	cue.Text = text
	cue.TextTransparency, cue.TextStrokeTransparency = 0, 0.25
	TweenService:Create(
		cue,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
end

-- A sound for everybody, or one that is heard less from far away.
function draw.sound(name: string)
	Sfx.cue(name, 0.9)
end
function draw.soundAt(name: string, at: Vector3)
	local far = (Workspace.CurrentCamera.CFrame.Position - at).Magnitude
	if far < 180 then
		Sfx.cue(name, 0.9 * (1 - far / 180) ^ 1.5)
	end
end

local function updateHooks()
	for i = #hooks, 1, -1 do
		local h = hooks[i]
		local hand = handOf(h.owner)
		local age = time() - h.born
		local goal: Vector3? = if h.part and h.part.Parent
			then h.part.CFrame:PointToWorldSpace(h.position)
			else h.position
		local done = age > 5 and not (h.owner == me and Movement.reeling)
		if h.enemy then
			local body = h.enemy.PrimaryPart
			goal = if h.enemy.Parent and body then body.Position else nil
			-- The attribute may arrive a moment after the rope does.
			done = done or (age > 0.4 and h.enemy:GetAttribute("HookedBy") ~= h.owner.UserId)
		elseif not h.hit then
			done = age > h.flight * 2
		elseif h.owner == me then
			done = done or not Movement.reeling
		elseif hand and goal then
			done = done or (hand - goal).Magnitude < 8
		end
		if done or not hand or not goal then
			dropHook(i)
			continue
		end
		local out = age / h.flight
		if out > 1 and not h.hit then
			out = 2 - out
		end
		local tip = hand:Lerp(goal, math.clamp(out, 0, 1))
		if out >= 1 and not h.landed then
			h.landed = true
			FxKit.splats(goal, ROPE, 8, 1.2, 26)
			FxKit.ring(goal, ROPE, 3.4, 0.24)
		end
		local line = if (goal - hand).Magnitude > 0.1 then (goal - hand).Unit else Vector3.zAxis
		h.hand.Position = hand
		h.tip.Position = tip
		-- The rope whips while it flies and goes taut once it bites.
		local slack = math.max(0, 1 - age / (h.flight + 0.25)) * 5
		h.hand.Axis = line
		h.tip.Axis = line
		h.rope.CurveSize0 = 0
		h.rope.CurveSize1 = 0
		h.hand.CFrame = CFrame.lookAt(hand, hand + line) * CFrame.Angles(0, math.rad(90), 0)
		h.tip.CFrame = CFrame.lookAt(tip, tip - line) * CFrame.Angles(0, math.rad(90), 0)
		if slack > 0 then
			h.hand.CFrame *= CFrame.Angles(0, 0, math.sin(age * 40) * 0.12 * slack)
			h.rope.CurveSize0 = (tip - hand).Magnitude * 0.3
			h.rope.CurveSize1 = -(tip - hand).Magnitude * 0.3
		end
		if h.claw then
			h.claw.CFrame = CFrame.lookAt(tip, tip - line)
		end
	end
end

-- Traps and flying globs are real parts on the server; dress them up when they arrive.
type Tangle = {
	part: BasePart,
	points: { { at: Attachment, goal: Vector3, phase: number } },
	beads: { BasePart },
	expiresAt: number,
}
local tangles: { Tangle } = {}

function weave(
	part: BasePart,
	radius: number,
	count: number,
	color: Color3,
	width: number,
	beads: boolean
)
	local tangle: Tangle = {
		part = part,
		points = {},
		beads = {},
		expiresAt = (part:GetAttribute("ExpiresAt") or math.huge) :: number,
	}
	local core = Instance.new("Attachment")
	core.Parent = part
	for i = 1, count do
		local y = 1 - 2 * (i - 0.5) / count
		local around = i * 2.39996 + math.random() * 0.5
		local flat = math.sqrt(1 - y * y)
		local goal = Vector3.new(math.cos(around) * flat, y, math.sin(around) * flat)
			* radius
			* (0.8 + math.random() * 0.2)
		local at = Instance.new("Attachment")
		at.CFrame = CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		at.Parent = part
		table.insert(tangle.points, { at = at, goal = goal, phase = math.random() * 6 })
		local spoke = FxKit.strand(core, at, color, width)
		spoke.CurveSize0 = (math.random() - 0.5) * radius * 0.8
		spoke.CurveSize1 = (math.random() - 0.5) * radius * 0.8
		for _, back in { 1, 3 } do
			local other = tangle.points[i - back]
			if other then
				local web = FxKit.strand(at, other.at, color, width * 0.8)
				web.CurveSize0 = (math.random() - 0.5) * radius * 0.5
				web.CurveSize1 = (math.random() - 0.5) * radius * 0.5
			end
		end
		if beads then
			local bead = FxKit.prop("chunk", GOLD, 0.9 + math.random() * 0.5)
			if bead then
				bead.Parent = part
				table.insert(tangle.beads, bead)
			end
		end
	end
	table.insert(tangles, tangle)
end

local function updateTangles(dt: number)
	local now = Workspace:GetServerTimeNow()
	for i = #tangles, 1, -1 do
		local t = tangles[i]
		if not t.part.Parent then
			table.remove(tangles, i)
			continue
		end
		-- Springs open, trembles, and shrivels in its last second.
		local size = math.clamp(t.expiresAt - now, 0, 1)
		for j, p in t.points do
			local shake = Vector3.new(
				math.sin(now * 3 + p.phase),
				math.cos(now * 2.6 + p.phase),
				math.sin(now * 2.2 - p.phase)
			) * 0.25
			p.at.Position = p.at.Position:Lerp((p.goal + shake) * size, math.min(1, dt * 14))
			local bead = t.beads[j]
			if bead then
				bead.CFrame = CFrame.new(t.part.Position + p.at.Position)
					* CFrame.Angles(p.phase, p.phase * 2, 0)
			end
		end
	end
end

local function shell(zone: BasePart, color: Color3)
	local ball = FxKit.ghost(Enum.PartType.Ball)
	ball.Material = Enum.Material.ForceField
	ball.Color = color
	ball.Transparency = 0.35
	ball.Size = zone.Size
	ball.CFrame = zone.CFrame
	ball.Parent = zone
	zone:GetPropertyChangedSignal("Size"):Connect(function()
		TweenService:Create(ball, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Size = zone.Size })
			:Play()
	end)
end

-- Acid Spray: the trap turns the colour of the acid and starts to drip.
local function sour(trap: BasePart)
	for _, thing in trap:GetDescendants() do
		if thing:IsA("Beam") then
			thing.Color = ColorSequence.new(ACID)
		elseif thing:IsA("BasePart") then
			thing.Color = ACID
		end
	end
	local drops = FxKit.splatEmitter(ACID, 1.5)
	drops.Shape = Enum.ParticleEmitterShape.Sphere
	drops.Rate = 26
	drops.Lifetime = NumberRange.new(0.5, 1)
	drops.Speed = NumberRange.new(0, 2)
	drops.Acceleration = Vector3.new(0, -16, 0)
	drops.Parent = trap
end

-- Great Net: a spider's web draped over the floor, which moves, so every knot is laid on it again each frame.
local NET_SPOKES, NET_RINGS = 14, 4
local nets: { [BasePart]: { { at: Attachment, off: Vector3 } } } = {}
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Exclude
ground.RespectCanCollide = true

local function layNet(part: BasePart)
	local knots = {}
	for ringNo = 1, NET_RINGS do
		for spoke = 1, NET_SPOKES do
			local a = spoke / NET_SPOKES * math.pi * 2
			local far = part.Size.X / 2 * (0.25 + 0.75 * ringNo / NET_RINGS)
			local at = Instance.new("Attachment")
			at.Parent = part
			table.insert(knots, { at = at, off = Vector3.new(math.cos(a), 0, math.sin(a)) * far })
		end
	end
	for i, knot in knots do
		local beside = knots[if i % NET_SPOKES == 0 then i - NET_SPOKES + 1 else i + 1]
		for _, other in { beside, knots[i + NET_SPOKES] or beside } do
			local line = FxKit.strand(knot.at, other.at, GOLD, 0.7)
			line.Segments = 1
		end
	end
	nets[part] = knots
end

local function updateNets()
	for part, knots in nets do
		if not part.Parent then
			nets[part] = nil
			continue
		end
		local skip: { Instance } = {}
		for _, player in Players:GetPlayers() do
			table.insert(skip, player.Character :: any)
		end
		ground.FilterDescendantsInstances = skip
		for _, knot in knots do
			local above = part.Position + knot.off + Vector3.new(0, 14, 0)
			local floor = Workspace:Raycast(above, Vector3.new(0, -60, 0), ground)
			knot.at.WorldPosition = if floor
				then floor.Position + Vector3.new(0, 0.3, 0)
				else part.Position + knot.off
		end
	end
end

-- A place players stand in: a small knot in the middle, a thin skin and rising motes, so it never blocks the view.
local function patch(part: BasePart, color: Color3)
	weave(part, 2.2, 7, color, 0.5, false)
	shell(part, color)
	local motes = FxKit.splatEmitter(color, 0.6)
	motes.Shape = Enum.ParticleEmitterShape.Sphere
	motes.Rate = part.Size.X
	motes.Lifetime = NumberRange.new(1, 1.6)
	motes.Speed = NumberRange.new(0, 1)
	motes.Acceleration = Vector3.new(0, 7, 0)
	motes.Parent = part
end

local function dress(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	if part.Name == "NETosisTrap" then
		weave(part, part.Size.X / 2, 16, GOLD, 1, true)
		shell(part, GOLD)
		part:GetAttributeChangedSignal("Acid"):Once(function()
			sour(part)
		end)
	elseif part.Name == "MucusTrap" then
		weave(part, part.Size.X / 2, 9, CYAN, 1.3, false)
		shell(part, CYAN)
		local drops = FxKit.splatEmitter(CYAN, 1.8)
		drops.Shape = Enum.ParticleEmitterShape.Sphere
		drops.Rate = 16
		drops.Lifetime = NumberRange.new(0.8, 1.4)
		drops.Speed = NumberRange.new(0, 1)
		drops.Acceleration = Vector3.new(0, -4, 0)
		drops.Parent = part
	elseif part.Name == "TissueGraft" then
		patch(part, GREEN)
	elseif part.Name == "LigandBeacon" then
		patch(part, GOLD)
	elseif part.Name == "AntibodySpike" then
		weave(part, 7, 9, BLUE, 1.1, false)
		local spike = FxKit.prop("antibody", BLUE, 6)
		if spike then
			spike.CFrame = CFrame.new(part.Position)
				* CFrame.Angles(math.rad(90), math.random() * 6, 0)
			spike.Parent = part
		end
	elseif part.Name == "GreatNet" then
		layNet(part)
	elseif part.Name == "PlasmaTurret" then
		weave(part, 2, 9, BLUE, 0.5, false)
		tail(part, BLUE, 1.2, 8)
	elseif part.Name == "HunterCell" or part.Name == "Antigen" then
		weave(part, 1.8, 5, part.Color, 0.35, false)
		tail(part, part.Color, 1.2, 14)
	elseif part.Name == "Corpse" or part.Name == "MortarGlob" then
		tail(part, part.Color, part.Size.X * 0.8, 26)
	elseif part.Name == "NetosisProjectile" then
		weave(part, 1.9, 6, GOLD, 0.4, false)
		tail(part, GOLD, 1.6, 18)
	elseif part.Name == "EnemyBioBolt" then
		tail(part, part.Color, 1.4, 22)
	end
end

local function watch(folder: Instance)
	folder.ChildAdded:Connect(dress)
	for _, part in folder:GetChildren() do
		dress(part)
	end
end
Workspace.ChildAdded:Connect(function(child)
	if child.Name == "ImmuneActiveFx" then
		watch(child)
	end
end)
local existing = Workspace:FindFirstChild("ImmuneActiveFx")
if existing then
	watch(existing)
end

-- Rallied cells shed ligands for as long as the buff lasts.
local function updateRally()
	local now = Workspace:GetServerTimeNow()
	for _, ally in Players:GetPlayers() do
		local root = rootOf(ally)
		if not root then
			continue
		end
		local motes = root:FindFirstChild("RallyMotes") :: ParticleEmitter?
		local on = ((ally:GetAttribute("RallyUntil") or 0) :: number) > now
		if on and not motes then
			local new = FxKit.splatEmitter(GOLD, 0.45)
			new.Name = "RallyMotes"
			new.Rate = 16
			new.Lifetime = NumberRange.new(0.5, 0.9)
			new.Speed = NumberRange.new(3, 9)
			new.Acceleration = Vector3.new(0, 14, 0)
			new.Parent = root
		elseif motes then
			motes.Enabled = on
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	updateHooks()
	updateTangles(dt)
	updateNets()
end)
task.spawn(function()
	while task.wait(0.2) do
		updateRally()
	end
end)

Remotes.waitFor("Fx").OnClientEvent:Connect(function(kind: string, ...: any)
	if draw[kind] then -- "hurt" is for Hurt.client.luau
		draw[kind](...)
	end
end)
