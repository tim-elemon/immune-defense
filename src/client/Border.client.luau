--!strict
-- The flesh around the screen, always there: the user's drawing (assets/ui/borderleft.png, borderright.png). It leans
-- towards the colour of your class, darkens as the organ dies, breathes, and flushes red when you are hit. Its eye looks
-- around, and its tongue and tentacles sway: assets/ui/cut_border.py cuts those out and says where they go.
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
local HALVES = { "rbxassetid://97047856549100", "rbxassetid://117109391965266" }
local PARTS = "rbxassetid://94854048097947"
local CANVAS = Vector2.new(1920, 1080)
-- How far the flesh reaches into the drawing on average, as a share of its width and height.
local DRAWN = Vector2.one * 84 / CANVAS
local PLAIN, WARD, DYING, HIT =
	Color3.new(1, 1, 1),
	Color3.fromRGB(150, 196, 206),
	Color3.fromRGB(96, 70, 104),
	Color3.fromRGB(255, 40, 48)

local gui = Instance.new("ScreenGui")
gui.Name = "ScreenBorder"
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None -- to the very edge of a phone, around the camera hole too
gui.ResetOnSpawn = false
gui.DisplayOrder = -2 -- behind the HUD and what being hurt looks like
gui.Parent = me:WaitForChild("PlayerGui")

local holder = Instance.new("Frame") -- also carries what sits in the drawing: the cell and the ultimate
holder.Name = "Flesh"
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
-- A piece of the drawing that moves, with its place on the canvas and in the picture of the parts.
local function piece(at: Vector2, size: Vector2, from: Vector2): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Position = UDim2.fromScale(at.X / CANVAS.X, at.Y / CANVAS.Y)
	image.Size = UDim2.fromScale(size.X / CANVAS.X, size.Y / CANVAS.Y)
	image.BackgroundTransparency = 1
	image.Image, image.ImageRectOffset, image.ImageRectSize = PARTS, from, size
	image.Parent = holder
	table.insert(images, image)
	return image
end
local SWAY_STEP, SWAY_FRAMES, SWAY_COLUMNS = Vector2.new(132, 104), 16, 4
local sway = piece(Vector2.new(140, 902), Vector2.new(128, 100), Vector2.zero)
local EYE = Vector2.new(17, 808)
local iris = piece(EYE, Vector2.new(34, 34), Vector2.new(0, 416))

-- The drawing fills the screen, or grows past it until only a share of the flesh shows.
local rest = Vector2.one
local function fit()
	local share = B.Show
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		share *= B.Phone
	end
	if me:GetAttribute("ComfortBorder") == "thin" then
		share *= B.Thin
	end
	rest = (Vector2.one / 2 - DRAWN * share) / (Vector2.one / 2 - DRAWN)
	for _, image in images do
		image.Visible = B.Show > 0
	end
end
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
	return if c then Color3.new(c[1], c[2], c[3]) else PLAIN
end

local color, beat = PLAIN, 0
local gaze, nextGaze = Vector2.zero, 0
RunService.RenderStepped:Connect(function(dt)
	local phase = Workspace:GetAttribute("Phase")
	local target = PLAIN:Lerp(classColor(), B.ClassTint)
	local sick = 0
	if phase == "Hub" or phase == nil then
		target = WARD -- the hospital is cold and clean, and so is its frame
	elseif phase ~= "Testing" then
		local hp = (Workspace:GetAttribute("OrganHp") or 1) :: number
		sick = 1 - hp / math.max(1, (Workspace:GetAttribute("OrganMaxHp") or 1) :: number)
		target = target:Lerp(DYING, sick * 0.75)
	end
	color = color:Lerp(target, math.min(1, dt * 3))
	hurt = math.max(0, hurt - dt / 0.6)
	for _, image in images do
		image.ImageColor3 = color:Lerp(HIT, hurt * 0.85)
	end
	-- It breathes, faster in a dying organ, and tightens for a moment when you are hit.
	beat += dt * (1.1 + 2.2 * sick)
	local much = if GuiService.ReducedMotionEnabled then 0 else Tuning.Feel.Squirm
	holder.Size = UDim2.fromScale( -- never smaller than the screen
		rest.X + (0.004 + math.sin(beat) * 0.004 + (1 - hurt) * 0.012) * much,
		rest.Y + (0.007 + math.sin(beat * 0.8 + 1) * 0.007 + (1 - hurt) * 0.018) * much
	)
	if much == 0 then
		return
	end
	local frame = math.floor(os.clock() * B.SwaySpeed) % SWAY_FRAMES
	sway.ImageRectOffset =
		Vector2.new(frame % SWAY_COLUMNS * SWAY_STEP.X, frame // SWAY_COLUMNS * SWAY_STEP.Y)
	-- The eye darts to something, rests on it, and darts on.
	if os.clock() > nextGaze then
		local angle = math.random() * math.pi * 2
		gaze = Vector2.new(math.cos(angle) * 6, math.sin(angle) * 5) * math.random()
		nextGaze = os.clock() + B.GazeRest * (0.4 + math.random() * 1.2)
	end
	local goal = UDim2.fromScale((EYE.X + gaze.X) / CANVAS.X, (EYE.Y + gaze.Y) / CANVAS.Y)
	iris.Position = iris.Position:Lerp(goal, math.min(1, dt * 16))
end)
