--!strict
-- Brings the lobby to life: heart monitors that trace and beep, breathing patients, turning specimens, room noise.
-- Only runs its loop on a lobby server.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))
local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local me = Players.LocalPlayer
local VOLUME = Tuning.Sound.Ward
local BEAT, BREATH = "rbxassetid://95404096532107", "rbxassetid://132813666037566"
local PEAK = 0.4 -- where in the drawn beat the spike is
local GREEN, AMBER = Color3.fromRGB(120, 255, 190), Color3.fromRGB(255, 206, 120)
local VENT_CYCLE = 3.7 -- length of the ventilator sound

if not Workspace:GetAttribute("Phase") then
	Workspace:GetAttributeChangedSignal("Phase"):Wait()
end
if Workspace:GetAttribute("Phase") ~= "Hub" then
	return
end

type Trace = { image: ImageLabel, tile: number }
type Monitor = {
	screen: BasePart,
	beat: Trace,
	breath: Trace,
	bpm: TextLabel,
	at: number,
	beep: () -> (),
}
type Idle = {
	inst: PVInstance,
	kind: string,
	home: CFrame,
	size: Vector3,
	seed: number,
	sound: (() -> ())?,
	cycle: number,
}

local WIDTH, HEIGHT = 290, 210

local function trace(
	parent: Instance,
	image: string,
	y: number,
	height: number,
	tile: number,
	color: Color3
): Trace
	local clip = Instance.new("Frame")
	clip.Position = UDim2.fromOffset(0, y)
	clip.Size = UDim2.fromOffset(200, height)
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.Parent = parent
	local label = Instance.new("ImageLabel")
	label.Size = UDim2.new(0, 200 + tile, 1, 0)
	label.BackgroundTransparency = 1
	label.Image = image
	label.ImageColor3 = color
	label.ScaleType = Enum.ScaleType.Tile
	label.TileSize = UDim2.fromOffset(tile, height)
	label.Parent = clip
	return { image = label, tile = tile }
end

local function reading(parent: Instance, name: string, y: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(204, y)
	label.Size = UDim2.fromOffset(80, 24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.RobotoMono
	label.TextSize = 20
	label.TextColor3 = color
	label.Text = name
	label.Parent = parent
	local value = label:Clone()
	value.Position = UDim2.fromOffset(204, y + 24)
	value.Size = UDim2.fromOffset(80, 46)
	value.Font = Enum.Font.Michroma
	value.TextSize = 30
	value.Parent = parent
	return value
end

local monitors: { [Instance]: Monitor } = {}
local function addMonitor(screen: Instance)
	if not screen:IsA("BasePart") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(WIDTH, HEIGHT)
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Parent = screen
	local bpm = reading(gui, "BPM", 12, GREEN)
	reading(gui, "SpO2", 116, AMBER).Text = tostring(math.random(88, 97))
	monitors[screen] = {
		screen = screen,
		beat = trace(gui, BEAT, 8, 110, 110, GREEN),
		breath = trace(gui, BREATH, 122, 80, 160, AMBER),
		bpm = bpm,
		at = math.random(),
		beep = Sfx.at("beep", screen, 0.22 * VOLUME, 38),
	}
end

local idles: { [Instance]: Idle } = {}
local function addIdle(inst: Instance)
	if not inst:IsA("PVInstance") then
		return
	end
	local kind = tostring(inst:GetAttribute("Idle"))
	idles[inst] = {
		inst = inst,
		kind = kind,
		home = inst:GetPivot(),
		size = if inst:IsA("BasePart") then inst.Size else Vector3.one,
		seed = inst:GetPivot().X * 0.7 + inst:GetPivot().Z * 0.3,
		sound = if kind == "pump" then Sfx.at("vent", inst, 0.3 * VOLUME, 34) else nil,
		cycle = 0,
	}
end

-- The tube of the cell you are wears a tag and shines brighter.
local function markMine(tube: Instance)
	local mine = tube:GetAttribute("ClassId") == me:GetAttribute("ClassId")
	local tag = tube:FindFirstChild("Yours", true)
	if tag and tag:IsA("TextLabel") then
		local dna = me:GetAttribute(`Dna_{tube:GetAttribute("ClassId")}`)
		local level = if typeof(dna) == "number" then Progression.levelOf(dna) else 1
		tag.Text = `{if mine then "THIS IS YOU · " else ""}LEVEL {level}`
	end
	local light = tube:FindFirstChildWhichIsA("PointLight", true)
	if light then
		light.Brightness = if mine then 3.5 else 1.2
	end
end

local function watch(tag: string, add: (Instance) -> (), store: { [Instance]: any }?)
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	for _, inst in CollectionService:GetTagged(tag) do
		task.spawn(add, inst)
	end
	if store then
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			store[inst] = nil
		end)
	end
end
watch("HeartMonitor", addMonitor, monitors)
watch("LobbyIdle", addIdle, idles)
watch("CellTube", function(tube)
	markMine(tube)
	-- With streaming, a tube's plate and light may arrive after the tube.
	tube.DescendantAdded:Connect(function()
		task.defer(markMine, tube)
	end)
end)
me.AttributeChanged:Connect(function(name)
	if name == "ClassId" or name == "ProgressState" then
		for _, tube in CollectionService:GetTagged("CellTube") do
			markMine(tube)
		end
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local eye = Workspace.CurrentCamera.CFrame.Position
	for _, m in monitors do
		local rate = ((m.screen:GetAttribute("Bpm") or 80) :: number) / 60
		local before = m.at
		m.at += dt * rate
		if (m.screen.Position - eye).Magnitude < 90 then
			-- `at` counts beats at the right edge of the screen, where the spike appears as the beep sounds.
			m.beat.image.Position =
				UDim2.fromOffset(-((m.at - 200 / m.beat.tile) % 1) * m.beat.tile, 0)
			m.breath.image.Position = UDim2.fromOffset(-((m.at * 0.22) % 1) * m.breath.tile, 0)
			local text =
				tostring(math.round(rate * 60 + math.sin(now * 0.7 + m.screen.Position.X) * 2))
			if m.bpm.Text ~= text then
				m.bpm.Text = text
			end
			if math.floor(m.at - PEAK) > math.floor(before - PEAK) then
				m.beep()
			end
		end
	end
	for _, it in idles do
		local t = now + it.seed
		if it.kind == "breathe" then
			it.inst:PivotTo(it.home + Vector3.new(0, 0.05 * math.sin(t * 1.7), 0))
		elseif it.kind == "float" then
			it.inst:PivotTo(
				CFrame.new(it.home.Position + Vector3.new(0, 0.35 * math.sin(t * 0.8), 0))
					* CFrame.Angles(0, t * 0.35, 0)
					* it.home.Rotation
					* CFrame.Angles(0.08 * math.sin(t * 0.6), 0, 0)
			)
		elseif it.kind == "spin" then
			local speed = if it.inst:IsA("BasePart") then 14 else 0.5
			it.inst:PivotTo(
				CFrame.new(it.home.Position) * CFrame.Angles(0, t * speed, 0) * it.home.Rotation
			)
		elseif it.kind == "pump" and it.inst:IsA("BasePart") then
			local phase = t % VENT_CYCLE / VENT_CYCLE
			-- Squeezed for the breath in, refilled slowly.
			local full = if phase < 0.4
				then 1 - 0.55 * phase / 0.4
				else 0.45 + 0.55 * (phase - 0.4) / 0.6
			it.inst.Size = it.size * Vector3.new(1, full, 1)
			it.inst.CFrame = it.home - Vector3.new(0, it.size.Y * (1 - full) / 2, 0)
			if math.floor(t / VENT_CYCLE) ~= it.cycle and it.sound then
				it.cycle = math.floor(t / VENT_CYCLE)
				it.sound()
			end
		end
	end
end)

Sfx.loop("room", 0.35 * VOLUME)
while true do
	task.wait(math.random(35, 70))
	Sfx.play("chime", 0.16 * VOLUME)
end
