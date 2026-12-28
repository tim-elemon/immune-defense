--!strict
-- Weight and feedback for the gun and camera: springs for recoil, sway and landings, plus the shooter's own
-- tracers and splats, drawn at once instead of after a round trip to the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MoveMath = require(Shared:WaitForChild("MoveMath"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local F = Tuning.Feel
local M = Tuning.Movement
local GunFeel = {}

type Spring = { x: number, v: number, freq: number, damping: number }
local function newSpring(freq: number, damping: number): Spring
	return { x = 0, v = 0, freq = freq, damping = damping }
end
local kickBack = newSpring(5, 0.55)
local kickTurn = newSpring(4.5, 0.4)
local recoilPitch = newSpring(1.8, 0.7)
local recoilYaw = newSpring(1.8, 0.7)
local swayYaw = newSpring(3.4, 0.55)
local swayPitch = newSpring(3.4, 0.55)
local driftX = newSpring(2.6, 0.6)
local driftY = newSpring(2.6, 0.5)
local dip = newSpring(2.8, 0.5)
local roll = newSpring(3, 0.8)

local function advance(s: Spring, target: number, dt: number): number
	s.x, s.v = MoveMath.spring(s.x, s.v, target, s.freq, s.damping, dt)
	return s.x
end

local lastLook = Vector3.zAxis
local lastPitch, lastYaw = 0, 0
local pips: { Frame } = {}

-- Call after the camera script has run. Turns the camera and returns the gun's offset from it.
function GunFeel.update(dt: number, camera: Camera, ads: number, inCombat: boolean): CFrame
	local cf = camera.CFrame
	local x, y = cf:ToOrientation()
	local lx, ly = CFrame.lookAlong(Vector3.zero, lastLook):ToOrientation()
	local turnY = math.atan2(math.sin(y - ly), math.cos(y - ly)) / dt
	local turnX = (x - lx) / dt
	local localVelocity = cf:VectorToObjectSpace(Movement.velocity)
	local strafe = math.clamp(localVelocity.X / M.RunSpeed, -1.6, 1.6)

	-- Recoil is added to the aim, then most of it is taken back as the spring settles.
	local pitch, yaw = advance(recoilPitch, 0, dt), advance(recoilYaw, 0, dt)
	local lean = -strafe * 0.028
	if Movement.sliding then
		lean += 0.07
	end
	lean += Movement.wallSide * 0.09
	advance(roll, if inCombat then lean * F.Tilt * (1 - ads * 0.6) else 0, dt)
	advance(dip, 0, dt)
	if inCombat then
		cf = CFrame.new(cf.Position + Vector3.new(0, dip.x, 0))
			* CFrame.fromOrientation(
				math.clamp(x + pitch - lastPitch, -1.39, 1.39),
				y + yaw - lastYaw,
				0
			)
		lastLook = cf.LookVector
		camera.CFrame = cf * CFrame.Angles(0, 0, roll.x)
	else
		lastLook = cf.LookVector
	end
	lastPitch, lastYaw = pitch, yaw
	for i, pip in pips do
		pip.BackgroundTransparency = if Movement.dashes >= i then 0.1 else 0.75
	end

	local hip = 1 - ads * 0.8
	local sway = F.GunSway * hip
	advance(swayYaw, math.clamp(-turnY * 0.022, -0.16, 0.16) * sway, dt)
	advance(swayPitch, math.clamp(-turnX * 0.022, -0.13, 0.13) * sway, dt)
	advance(driftX, -strafe * 0.07 * sway, dt)
	advance(driftY, math.clamp(-localVelocity.Y * 0.0022, -0.13, 0.16) * sway, dt)
	advance(kickBack, 0, dt)
	advance(kickTurn, 0, dt)
	return CFrame.new(
		driftX.x + swayYaw.x * 0.6,
		driftY.x + swayPitch.x * 0.4 + dip.x * 0.25,
		kickBack.x
	) * CFrame.Angles(kickTurn.x + swayPitch.x, swayYaw.x, -strafe * 0.05 * sway)
end

-- A velocity that makes a spring peak near `size`.
local function punch(s: Spring, size: number)
	s.v += size * s.freq * 2 * math.pi * 1.6
end

function GunFeel.kick(mode: any, ads: number)
	punch(kickBack, mode.recoilKick * F.GunKick)
	punch(kickTurn, mode.recoilKick * 0.45 * F.GunKick * (1 - ads * 0.5))
	local climb = 1.5 * mode.recoilPitch * F.Recoil * (1 - ads * 0.35)
	punch(recoilPitch, climb)
	punch(recoilYaw, climb * 0.35 * (math.random() * 2 - 1))
end

function GunFeel.onMove(kind: string, strength: number)
	if kind == "land" then
		punch(dip, -math.clamp((strength - 12) / 90, 0, 1) * 1.6 * F.Landing)
	elseif kind == "jump" or kind == "walljump" then
		punch(kickTurn, -0.08 * F.GunSway)
	elseif kind == "slide" or kind == "dash" then
		punch(kickBack, 0.12 * F.GunSway)
	end
end

-- One dot under the crosshair per dash, dim while it refills.
function GunFeel.addDashPips(crosshair: Frame)
	for i = 1, M.Dashes do
		local pip = Instance.new("Frame")
		pip.AnchorPoint = Vector2.new(0.5, 0.5)
		pip.Position = UDim2.new(0.5, (i - (M.Dashes + 1) / 2) * 12, 0.5, 20)
		pip.Size = UDim2.fromOffset(6, 6)
		pip.BackgroundColor3 = UiStyle.COLORS.Gold
		pip.BorderSizePixel = 0
		pip.Parent = crosshair
		UiStyle.corner(pip, 3)
		pips[i] = pip
	end
end

-- Extra field of view from speed above a normal run.
function GunFeel.speedFov(): number
	local speed = Vector3.new(Movement.velocity.X, 0, Movement.velocity.Z).Magnitude
	return math.clamp((speed - M.RunSpeed) / (M.MaxSpeed - M.RunSpeed), 0, 1) * 16 * F.SpeedFov
end

local fx = Instance.new("Folder")
fx.Name = "LocalShotFx"
fx.Parent = Workspace

local function glow(color: Color3, transparency: number, life: number, goal: any): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	goal.Transparency = 1
	local tween = TweenService:Create(part, TweenInfo.new(life, Enum.EasingStyle.Quad), goal)
	tween.Completed:Once(function()
		part:Destroy()
	end)
	task.defer(tween.Play, tween)
	return part
end

local function trace(from: Vector3, to: Vector3, color: Color3, width: number, splat: boolean)
	local length = (to - from).Magnitude
	if length > 2 then
		for _, layer in { { 1, 0.05, 0.6 }, { 2.4, 0.6, 0 } } do
			local size = Vector3.new(width * layer[1], width * layer[1], length)
			local streak = glow(
				color:Lerp(Color3.new(1, 1, 1), layer[3]),
				layer[2],
				0.11,
				{ Size = Vector3.new(0.01, 0.01, length) }
			)
			streak.Size = size
			streak.CFrame = CFrame.lookAt((from + to) / 2, to)
			streak.Parent = fx
		end
	end
	if splat then
		local ball = glow(color, 0.15, 0.2, { Size = Vector3.one * 1.8 })
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 0.4
		ball.Position = to
		ball.Parent = fx
	end
end

-- Cosmetic copy of the server's shot. Pellets land in slightly different spots; damage is the server's.
function GunFeel.fire(mode: any, aim: CFrame, muzzle: Vector3)
	local ignore: { Instance } = { fx, Workspace.CurrentCamera }
	local arena = Workspace:FindFirstChild("ImmuneArena")
	for _, item in
		{
			Players.LocalPlayer.Character or false,
			Workspace:FindFirstChild("ImmuneActiveFx") or false,
			arena and arena:FindFirstChild("SpawnTunnels") or false,
			arena and arena:FindFirstChild("ProceduralBioVfx") or false,
		} :: { any }
	do
		if item then
			table.insert(ignore, item)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local color = Color3.new(mode.color[1], mode.color[2], mode.color[3])
	local pellets = mode.pellets or 1
	local spread = if pellets > 1 then mode.spreadRad or 0.09 else 0
	for _ = 1, pellets do
		local dir = (aim * CFrame.Angles(
			(math.random() * 2 - 1) * spread,
			(math.random() * 2 - 1) * spread,
			0
		)).LookVector
		local hit = Workspace:Raycast(aim.Position, dir * mode.range, params)
		trace(
			muzzle,
			if hit then hit.Position else aim.Position + dir * mode.range,
			color,
			if pellets > 1 then 0.05 else 0.07,
			hit ~= nil
		)
	end
end

-- The server draws every shot for everyone. The shooter already drew their own.
local function hideOwn(folder: Instance)
	folder.ChildAdded:Connect(function(child)
		if
			child:GetAttribute("Shooter") == Players.LocalPlayer.UserId and child:IsA("BasePart")
		then
			child.LocalTransparencyModifier = 1
		end
	end)
end
local activeFx = Workspace:FindFirstChild("ImmuneActiveFx")
if activeFx then
	hideOwn(activeFx)
end
Workspace.ChildAdded:Connect(function(child)
	if child.Name == "ImmuneActiveFx" then
		hideOwn(child)
	end
end)

return GunFeel
