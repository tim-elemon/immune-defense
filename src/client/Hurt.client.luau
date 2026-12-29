--!strict
-- What being hurt looks like: the screen flashes red, the edge flares where the hit came from, the view is knocked
-- aside and there is a thud. When you are nearly dead the flesh closes in from the edges and beats with your heart.
-- Health you pay or drain yourself does none of this.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local T = require(Shared:WaitForChild("Tuning")).Hurt
local GunFeel = require(script.Parent:WaitForChild("GunFeel"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local me = Players.LocalPlayer
local EDGE = "rbxassetid://80945638270378"
local FADE = 0.55 -- seconds until a flash is gone from the edges
local FULL_FADE = 0.2 -- and from the whole screen
local BIG_HIT = 22 -- damage that flashes at full strength

local gui = Instance.new("ScreenGui")
gui.Name = "HurtEdge"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = -1 -- behind the HUD
gui.Parent = me:WaitForChild("PlayerGui")

local function edge(color: Color3): ImageLabel
	local image = Instance.new("ImageLabel")
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = EDGE
	image.ImageColor3 = color
	image.ImageTransparency = 1
	image.Parent = gui
	return image
end
local dying, flash = edge(Color3.fromRGB(150, 16, 34)), edge(Color3.fromRGB(255, 40, 52))

-- The same edge once more, but only on the side the hit came from.
local flare = edge(Color3.fromRGB(255, 62, 40))
local fromSide = Instance.new("UIGradient")
fromSide.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.55, 1),
	NumberSequenceKeypoint.new(0.85, 0),
	NumberSequenceKeypoint.new(1, 0),
})
fromSide.Parent = flare
local whole = Instance.new("Frame")
whole.Size = UDim2.fromScale(1, 1)
whole.BackgroundColor3 = Color3.fromRGB(224, 16, 30)
whole.BackgroundTransparency = 1
whole.BorderSizePixel = 0
whole.Parent = gui

local hurt, full, fullAt = 0, 0, 0
Remotes.waitFor("Fx").OnClientEvent:Connect(function(kind: string, amount: number, from: Vector3?)
	if kind ~= "hurt" then
		return
	end
	local strength = math.clamp(amount / BIG_HIT, 0.45, 1)
	hurt = math.max(hurt, strength)
	if os.clock() - fullAt >= T.Apart then
		full, fullAt = strength, os.clock()
	end
	Sfx.cue("hurt", (0.5 + 0.5 * strength) * T.Thud, 1.06 - 0.12 * strength)
	fromSide.Enabled = from ~= nil
	local side, behind = 0, 0
	if from then
		local cf = Workspace.CurrentCamera.CFrame
		local to = cf:VectorToObjectSpace(from - cf.Position)
		local flat = Vector2.new(to.X, to.Z)
		if flat.Magnitude > 0.1 then
			side, behind = flat.Unit.X, flat.Unit.Y
			-- The top of the screen is ahead of you, the bottom behind.
			fromSide.Rotation = math.deg(math.atan2(behind, side))
		end
	end
	GunFeel.jolt(side, -behind, strength * T.Jolt)
end)

local closeness, beatAt = 0, 0
RunService.RenderStepped:Connect(function(dt)
	hurt = math.max(0, hurt - dt / FADE)
	full = math.max(0, full - dt / FULL_FADE)
	flash.ImageTransparency = 1 - 0.9 * hurt * T.Flash
	flare.ImageTransparency = 1 - math.min(1, 1.3 * hurt) * T.Flash
	whole.BackgroundTransparency = 1 - T.Full * full * T.Flash

	local character = me.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local share = if humanoid then humanoid.Health / math.max(1, humanoid.MaxHealth) else 1
	-- 0 at the threshold, 1 at death's door. A dead player watches the organ with a clear view.
	local target = if share > 0 and share < T.Low then 0.35 + 0.65 * (1 - share / T.Low) else 0
	closeness += (target - closeness) * math.min(1, dt * 5)
	if closeness < 0.01 then
		dying.ImageTransparency = 1
		beatAt = 0
		return
	end
	beatAt += dt * (62 + 58 * closeness) / 60
	if beatAt >= 1 and target > 0 then
		beatAt %= 1
		Sfx.play("pulse", (0.45 + 0.35 * closeness) * T.Heartbeat)
	end
	-- Two soft pushes per beat, in time with the sound; a steady edge for players who want less motion.
	local push = if GuiService.ReducedMotionEnabled
		then 0
		else math.exp(-beatAt * 9) + 0.6 * math.exp(-math.abs(beatAt - 0.25) * 14)
	dying.ImageTransparency = 1 - math.min(1, 0.75 * closeness + 0.22 * push) * T.Edge
	dying.Size =
		UDim2.fromScale(1.16 - 0.1 * closeness - 0.05 * push, 1.16 - 0.1 * closeness - 0.05 * push)
end)
