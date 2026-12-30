--!strict
-- On-screen buttons for phones and tablets. They drive the same InputActions as keyboard and gamepad.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Classes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Classes"))
local Tuning = require(ReplicatedStorage.Shared:WaitForChild("Tuning"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local T = Tuning.Touch
-- Same speed as the TouchDelta binding in Roblox's own camera script.
local LOOK_RADIANS_PER_PIXEL = Vector2.new(0.01745, 0.01152)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("ImmuneHud")
local context = ReplicatedStorage:WaitForChild("ImmuneDefenseControls")
-- The HUD shows the crosshair exactly when the player can fight, and the unlock layer under every menu.
local crosshair = hud:WaitForChild("Crosshair") :: GuiObject
local menuLayer = hud:WaitForChild("ModalCursorUnlock") :: GuiObject

local function press(actionName: string): (boolean) -> ()
	local binding = Instance.new("InputBinding")
	binding.Name = "Touch"
	binding.Type = Enum.InputBindingType.Scriptable
	binding.Parent = context:WaitForChild(actionName)
	return function(down)
		binding:Fire(down)
	end
end
local fire, aim, dash = press("Fire"), press("ADS"), press("Dash")
local inspect, labMenu = press("InspectAdapt"), press("LabMenu")

local gui = Instance.new("ScreenGui")
gui.Name = "ImmuneTouch"
gui.ResetOnSpawn = false
gui.DisplayOrder = 1
gui.Enabled = false
gui.Parent = playerGui

-- Everything hangs off the centre of Roblox's own jump button, so the cluster fits any screen.
local cluster = Instance.new("Frame")
cluster.BackgroundTransparency = 1
cluster.Size = UDim2.fromOffset(0, 0)
cluster.Parent = gui
local clusterScale = Instance.new("UIScale")
clusterScale.Parent = cluster

type Hold = { button: GuiButton, onUp: (() -> ())?, onDrag: ((Vector3) -> ())? }
local holds: { [InputObject]: Hold } = {}

local function addButton(
	text: string,
	offset: Vector2,
	size: number,
	onDown: () -> (),
	onUp: (() -> ())?,
	onDrag: ((Vector3) -> ())?
): TextButton
	local b = Instance.new("TextButton")
	b.Name = text
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromOffset(offset.X, offset.Y)
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = C.Glass
	b.BackgroundTransparency = 0.35
	b.AutoButtonColor = false
	b.Font = UiStyle.FONT_TITLE
	b.TextColor3 = C.Text
	b.TextSize = 12
	b.Text = text
	b.Parent = cluster
	UiStyle.corner(b, size)
	UiStyle.stroke(b, C.FleshBorder, 2.5, 0.1)
	b.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			and input.UserInputState == Enum.UserInputState.Begin
		then
			holds[input] = { button = b, onUp = onUp, onDrag = onDrag }
			b.BackgroundTransparency = 0.05
			onDown()
		end
	end)
	return b
end

-- Released through the service, not the button, so a thumb that slides off still counts as holding.
UserInputService.InputEnded:Connect(function(input)
	local hold = holds[input]
	if hold then
		holds[input] = nil
		hold.button.BackgroundTransparency = 0.35
		if hold.onUp then
			hold.onUp()
		end
	end
end)
UserInputService.InputChanged:Connect(function(input)
	local hold = holds[input]
	if hold and hold.onDrag then
		hold.onDrag(input.Delta)
	end
end)

local autoFire = T.AutoFire
local fireHeld = false
addButton("FIRE", Vector2.new(-92, -14), 84, function()
	fireHeld = true
end, function()
	fireHeld = false
end, function(delta)
	local camera = Workspace.CurrentCamera
	local speed = LOOK_RADIANS_PER_PIXEL * T.FireDragLook
	local x, y = camera.CFrame:ToOrientation()
	camera.CFrame = CFrame.new(camera.CFrame.Position)
		* CFrame.fromOrientation(
			math.clamp(x - delta.Y * speed.Y, -1.35, 1.35),
			y - delta.X * speed.X,
			0
		)
end)

local aiming = false
local aimButton: TextButton
local function setAim(on: boolean)
	aiming = on
	aim(on)
	aimButton.TextColor3 = if on then C.Accent else C.Text
end
aimButton = addButton("AIM", Vector2.new(8, -82), 56, function()
	setAim(if T.AimToggle then not aiming else true)
end, function()
	if not T.AimToggle then
		setAim(false)
	end
end)

-- Roblox hides its own jump button because Movement turns the built-in jump off.
local jump = press("Jump")
addButton("JUMP", Vector2.new(0, 0), 72, function()
	jump(true)
end, function()
	jump(false)
end)

local reload, slide, ability = press("Reload"), press("Slide"), press("Ability")
addButton("RELOAD", Vector2.new(-160, -54), 50, function()
	reload(true)
end, function()
	reload(false)
end)
-- One thumb cannot hold SLIDE and press jump, so a tapped slide stays on until the next jump out of it.
local sliding = false
local wasSliding = false
local slideButton: TextButton
local function setSlide(on: boolean)
	sliding = on
	slide(on)
	slideButton.TextColor3 = if on then C.Accent else C.Text
end
slideButton = addButton("SLIDE", Vector2.new(-162, 6), 56, function()
	setSlide(if T.SlideToggle then not sliding else true)
end, function()
	if not T.SlideToggle then
		setSlide(false)
	end
end)
addButton("DASH", Vector2.new(-214, -58), 50, function()
	dash(true)
end, function()
	dash(false)
end)

local autoButton: TextButton
local function showAuto()
	autoButton.TextColor3 = if autoFire then C.Health else C.Muted
end
autoButton = addButton("AUTO", Vector2.new(-138, -106), 42, function()
	autoFire = not autoFire
	showAuto()
end)
showAuto()

-- The hand-drawn ability sprite sits on top of this button while touch is active.
local abilityButton = addButton("", Vector2.new(-72, -92), 64, function()
	ability(true)
end, function()
	ability(false)
end)

local ultimate = press("Ultimate")
local ultButton = addButton("", Vector2.new(-206, -112), 54, function()
	ultimate(true)
end, function()
	ultimate(false)
end)
local function showUlt()
	ultButton.Visible = (player:GetAttribute("Ultimate") or "") ~= ""
end
player:GetAttributeChangedSignal("Ultimate"):Connect(showUlt)
showUlt()

-- Tapping the top pill stands in for the V and G keys.
local topPill = hud:WaitForChild("TopPill") :: GuiObject
local pillButton = Instance.new("TextButton")
pillButton.Size = UDim2.fromScale(1, 1)
pillButton.BackgroundTransparency = 1
pillButton.Text = ""
pillButton.ZIndex = 5
pillButton.Parent = topPill
pillButton.Activated:Connect(function()
	local open = if Workspace:GetAttribute("Phase") == "Testing" then labMenu else inspect
	open(true)
	open(false)
end)

-- HUD pieces that would sit under the thumbs on a touch screen, with their touch layout.
local vitals = hud:WaitForChild("Vitals") :: GuiObject
local abilityCard = vitals:WaitForChild("AbilityCard") :: GuiObject
local ultDisc = player
	:WaitForChild("PlayerGui")
	:WaitForChild("ScreenBorder")
	:WaitForChild("Flesh")
	:WaitForChild("UltimateDisc") :: GuiObject
local touchLayout: { [GuiObject]: { [string]: any } } = {
	[vitals] = { Position = UDim2.fromOffset(12, 58) },
	[vitals:WaitForChild("Chips") :: GuiObject] = { Position = UDim2.fromOffset(4, 72) },
	[abilityCard] = {
		Parent = abilityButton,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.55, 0.5),
		Size = UDim2.fromScale(1.35, 1.35),
	},
	[ultDisc] = {
		Parent = ultButton,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
	},
	[abilityCard:WaitForChild("Key") :: GuiObject] = { Visible = false },
	[abilityCard:WaitForChild("AbilityName") :: GuiObject] = { Visible = false },
	[hud:WaitForChild("AmmoBeltHud") :: GuiObject] = { Position = UDim2.new(1, -262, 0, 26) },
	[hud:WaitForChild("AdaptSidebar") :: GuiObject] = { Position = UDim2.fromOffset(150, 88) },
}
local desktopLayout: { [GuiObject]: { [string]: any } } = {}
for object, props in touchLayout do
	desktopLayout[object] = {}
	for prop in props do
		desktopLayout[object][prop] = (object :: any)[prop]
	end
end

local function refresh()
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	for object, props in if touch then touchLayout else desktopLayout do
		for prop, value in props do
			(object :: any)[prop] = value
		end
	end
	pillButton.Visible = touch
	gui.Enabled = touch and crosshair.Visible
	-- Hides Roblox's thumbstick and jump button behind menus.
	GuiService.TouchControlsEnabled = not menuLayer.Visible
	if not gui.Enabled and aiming then
		setAim(false)
	end
	if not gui.Enabled and sliding then
		setSlide(false)
	end

	-- Mirrors the size rule in Roblox's own TouchJump script.
	local screen = gui.AbsoluteSize
	local small = math.min(screen.X, screen.Y) <= 500
	cluster.Position = if small then UDim2.new(1, -60, 1, -55) else UDim2.new(1, -110, 1, -150)
	clusterScale.Scale = (if small then 1 else 1.6) * T.ButtonScale
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
crosshair:GetPropertyChangedSignal("Visible"):Connect(refresh)
menuLayer:GetPropertyChangedSignal("Visible"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
refresh()

local function crosshairOnEnemy(): boolean
	local mode = Classes.getMode(
		tostring(player:GetAttribute("ClassId") or "Macrophage"),
		tostring(player:GetAttribute("AmmoMode") or "Phagocyte"),
		player:GetAttribute("Gun")
	)
	if not mode then
		return false
	end
	local ignore: { Instance } = { Workspace.CurrentCamera }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	-- Same scenery the server's shot ignores.
	local arena = Workspace:FindFirstChild("ImmuneArena")
	for _, name in { "SpawnTunnels", "ProceduralBioVfx" } do
		local folder = arena and arena:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local cf = Workspace.CurrentCamera.CFrame
	local hit = Workspace:Raycast(cf.Position, cf.LookVector * mode.range, params)
	local model: Instance? = hit and hit.Instance
	while model and model ~= Workspace do
		if model:GetAttribute("IsEnemy") then
			return true
		end
		model = model.Parent
	end
	return false
end

RunService.RenderStepped:Connect(function()
	if not gui.Enabled then
		fire(false)
		return
	end
	if sliding and T.SlideToggle and wasSliding and Movement.velocity.Y > 30 then
		setSlide(false)
	end
	wasSliding = Movement.sliding
	fire(fireHeld or (autoFire and crosshairOnEnemy()))
end)
