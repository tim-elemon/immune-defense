--!strict
-- What being hurt looks like: a red flash for every hit, and when you are nearly dead the flesh closes in from the
-- edges and beats with your heart. Health you pay or drain yourself does not flash.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local T = require(Shared:WaitForChild("Tuning")).Hurt
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local me = Players.LocalPlayer
local EDGE = "rbxassetid://80945638270378"
local FADE = 0.45 -- seconds until a flash is gone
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

local hurt = 0
Remotes.waitFor("Fx").OnClientEvent:Connect(function(kind: string, amount: number)
	if kind == "hurt" then
		hurt = math.max(hurt, math.clamp(amount / BIG_HIT, 0.45, 1))
	end
end)

local closeness, beatAt = 0, 0
RunService.RenderStepped:Connect(function(dt)
	hurt = math.max(0, hurt - dt / FADE)
	flash.ImageTransparency = 1 - 0.9 * hurt * T.Flash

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
