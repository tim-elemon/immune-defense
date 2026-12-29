--!strict
-- The flesh around the screen, always there. It takes the colour of your class, darkens as the organ dies, breathes,
-- and flushes red when you are hit. The two halves are drawings (assets/ui/border_*.png); any others of that size fit.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local B = Tuning.Border

local me = Players.LocalPlayer
local HALVES = { "rbxassetid://102797460905169", "rbxassetid://133748372618941" }
-- How far the flesh reaches into the drawing on average, as a share of its width and height.
local DRAWN = Vector2.new(84 / 1920, 84 / 1080)
local FLESH, WARD, HIT =
	Color3.fromRGB(196, 92, 104), Color3.fromRGB(128, 168, 176), Color3.fromRGB(255, 34, 44)

local gui = Instance.new("ScreenGui")
gui.Name = "ScreenBorder"
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None -- to the very edge of a phone, around the camera hole too
gui.ResetOnSpawn = false
gui.DisplayOrder = -2 -- behind the HUD and what being hurt looks like
gui.Parent = me:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.AnchorPoint = Vector2.new(0.5, 0.5)
holder.Position = UDim2.fromScale(0.5, 0.5)
holder.BackgroundTransparency = 1
holder.Parent = gui
local images: { ImageLabel } = {}
for i, id in HALVES do
	local image = Instance.new("ImageLabel")
	image.Position = UDim2.fromScale((i - 1) / 2, 0)
	image.Size = UDim2.new(0.5, 2 - i, 1, 0) -- the left one reaches a pixel under the right one, against a seam
	image.BackgroundTransparency = 1
	image.Image = id
	image.Parent = holder
	images[i] = image
end

-- The drawing grows past the screen until only as much of the flesh shows as it should.
local rest = Vector2.one
local function fit()
	local screen = gui.AbsoluteSize
	if screen.X < 10 or screen.Y < 10 then
		return
	end
	local width = B.Width * math.clamp(math.min(screen.X / 1000, screen.Y / 530), 0.4, 1)
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		width *= B.Phone
	end
	if me:GetAttribute("ComfortBorder") == "thin" then
		width *= B.Thin
	end
	rest = Vector2.new(
		(0.5 - width / screen.X) / (0.5 - DRAWN.X),
		(0.5 - width / screen.Y) / (0.5 - DRAWN.Y)
	)
	gui.Enabled = B.Width > 0
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
me:GetAttributeChangedSignal("ComfortBorder"):Connect(fit)
fit()

local hurt = 0
Remotes.waitFor("Fx").OnClientEvent:Connect(function(kind: string)
	if kind == "hurt" then
		hurt = 1
	end
end)

local function classColor(): Color3
	local def = Classes.getClass(tostring(me:GetAttribute("ClassId")))
	local c = def and def.modes[def.modeOrder[1]].color
	return if c then Color3.new(c[1], c[2], c[3]) else FLESH
end

local color, beat = FLESH, 0
RunService.RenderStepped:Connect(function(dt)
	local phase = Workspace:GetAttribute("Phase")
	local target = FLESH:Lerp(classColor(), B.ClassTint):Lerp(Color3.new(), 0.18)
	local sick = 0
	if phase == "Hub" or phase == nil then
		target = WARD -- the hospital is cold and clean, and so is its frame
	elseif phase ~= "Testing" then
		local hp = (Workspace:GetAttribute("OrganHp") or 1) :: number
		sick = 1 - hp / math.max(1, (Workspace:GetAttribute("OrganMaxHp") or 1) :: number)
		target = target:Lerp(Color3.fromRGB(60, 22, 40), sick * 0.75)
	end
	color = color:Lerp(target, math.min(1, dt * 3))
	hurt = math.max(0, hurt - dt / 0.6)
	for _, image in images do
		image.ImageColor3 = color:Lerp(HIT, hurt * 0.85)
	end
	-- It breathes, faster in a dying organ, and tightens for a moment when you are hit.
	beat += dt * (1.1 + 2.2 * sick)
	local much = if GuiService.ReducedMotionEnabled then 0 else Tuning.Feel.Squirm
	holder.Size = UDim2.fromScale(
		rest.X + (math.sin(beat) * 0.004 - hurt * 0.012) * much,
		rest.Y + (math.sin(beat * 0.8 + 1) * 0.007 - hurt * 0.02) * much
	)
end)
