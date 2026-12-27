--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local fireRemote = Remotes.waitFor("FireShot")
local switchRemote = Remotes.waitFor("SwitchAmmo")
local pickRemote = Remotes.waitFor("PickAdaptation")
local offerRemote = Remotes.waitFor("OfferAdaptations")

-- Modern Input Action System (InputContext + InputAction + InputBinding).
local inputContext = Instance.new("InputContext")
inputContext.Name = "ImmuneDefenseControls"
inputContext.Enabled = true
inputContext.Parent = ReplicatedStorage

local function makeAction(
	name: string,
	actionType: Enum.InputActionType,
	keys: { Enum.KeyCode }
): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = actionType
	action.Parent = inputContext
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	return action
end

local fireAction = makeAction(
	"Fire",
	Enum.InputActionType.Bool,
	{ Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 }
)
local prevAmmoAction =
	makeAction("PrevAmmo", Enum.InputActionType.Bool, { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 })
local nextAmmoAction =
	makeAction("NextAmmo", Enum.InputActionType.Bool, { Enum.KeyCode.E, Enum.KeyCode.ButtonR1 })

-- Minimal FPS placeholder viewmodel (chamber tint reflects active ammo mode).
local viewModel = Instance.new("Model")
viewModel.Name = "MacrophageViewModel"
local vmBody = Instance.new("Part")
vmBody.Size = Vector3.new(0.45, 0.5, 1.35)
vmBody.Anchored = true
vmBody.CanCollide = false
vmBody.Color = Color3.fromRGB(220, 224, 234)
vmBody.Material = Enum.Material.SmoothPlastic
vmBody.Parent = viewModel

local vmChamber = Instance.new("Part")
vmChamber.Size = Vector3.new(0.48, 0.24, 0.55)
vmChamber.Anchored = true
vmChamber.CanCollide = false
vmChamber.Material = Enum.Material.Neon
vmChamber.Parent = viewModel
viewModel.Parent = camera

-- Placeholder text-only HUD (no textures).
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ImmuneHud"
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

local topLabel = Instance.new("TextLabel")
topLabel.Size = UDim2.fromOffset(480, 44)
topLabel.Position = UDim2.new(0.5, -240, 0, 12)
topLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
topLabel.BackgroundTransparency = 0.25
topLabel.TextColor3 = Color3.new(1, 1, 1)
topLabel.Font = Enum.Font.GothamBold
topLabel.TextSize = 18
topLabel.Text = "LOADING..."
topLabel.Parent = screenGui

local bottomLabel = Instance.new("TextLabel")
bottomLabel.Size = UDim2.fromOffset(360, 62)
bottomLabel.Position = UDim2.new(0, 16, 1, -78)
bottomLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
bottomLabel.BackgroundTransparency = 0.25
bottomLabel.TextColor3 = Color3.new(1, 1, 1)
bottomLabel.Font = Enum.Font.GothamBold
bottomLabel.TextSize = 16
bottomLabel.TextWrapped = true
bottomLabel.Text = "MACROPHAGE"
bottomLabel.Parent = screenGui

local crosshair = Instance.new("TextLabel")
crosshair.Size = UDim2.fromOffset(24, 24)
crosshair.Position = UDim2.new(0.5, -12, 0.5, -12)
crosshair.BackgroundTransparency = 1
crosshair.TextColor3 = Color3.new(1, 1, 1)
crosshair.Font = Enum.Font.GothamBold
crosshair.TextSize = 20
crosshair.Text = "+"
crosshair.Parent = screenGui

local adaptFrame = Instance.new("Frame")
adaptFrame.Size = UDim2.fromOffset(660, 240)
adaptFrame.Position = UDim2.new(0.5, -330, 0.5, -120)
adaptFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
adaptFrame.BackgroundTransparency = 0.1
adaptFrame.Visible = false
adaptFrame.Parent = screenGui

local function setAdaptationModalOpen(open: boolean)
	adaptFrame.Visible = open
	crosshair.Visible = not open
	if open then
		player.CameraMode = Enum.CameraMode.Classic
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	else
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
end

local adaptTitle = Instance.new("TextLabel")
adaptTitle.Size = UDim2.new(1, -20, 0, 36)
adaptTitle.Position = UDim2.fromOffset(10, 8)
adaptTitle.BackgroundTransparency = 1
adaptTitle.TextColor3 = Color3.fromRGB(255, 224, 120)
adaptTitle.Font = Enum.Font.GothamBold
adaptTitle.TextSize = 20
adaptTitle.Text = "CHOOSE AN ADAPTATION"
adaptTitle.Parent = adaptFrame

local cards: { TextButton } = {}
local cardIds: { string? } = {}
for i = 1, 3 do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(200, 168)
	btn.Position = UDim2.fromOffset(18 + (i - 1) * 212, 54)
	btn.BackgroundColor3 = Color3.fromRGB(38, 44, 58)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 15
	btn.TextWrapped = true
	btn.Text = ""
	btn.Parent = adaptFrame
	btn.Activated:Connect(function()
		local id = cardIds[i]
		if id and adaptFrame.Visible then
			pickRemote:FireServer(id)
			setAdaptationModalOpen(false)
		end
	end)
	table.insert(cards, btn)
end

local function updateSwitchHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Gamepad then
		return "L1/R1: Cycle Ammo | R2: Fire"
	elseif preferred == Enum.PreferredInput.Touch then
		return "Use on-screen buttons"
	end
	return "Q/E: Cycle Ammo | LMB: Fire"
end

local function refreshHud()
	local phase = Workspace:GetAttribute("Phase") or "Waiting"
	local wave = Workspace:GetAttribute("WaveIndex") or 0
	local total = Workspace:GetAttribute("TotalWaves") or 0
	local hp = Workspace:GetAttribute("OrganHp") or 0
	local maxHp = Workspace:GetAttribute("OrganMaxHp") or 200
	local timer = Workspace:GetAttribute("AdaptationTimer") or 0

	if phase == "Adaptation" then
		topLabel.Text = `ADAPTATION PICK ({timer}s) | ORGAN {hp}/{maxHp}`
	elseif phase == "Wave" then
		topLabel.Text = `WAVE {wave}/{total} | ORGAN {hp}/{maxHp}`
	else
		topLabel.Text = `WAVE {wave}/{total} | {string.upper(tostring(phase))} | ORGAN {hp}/{maxHp}`
	end

	local modeId = tostring(player:GetAttribute("AmmoMode") or "Phagocyte")
	local mode = Classes.getMode("Macrophage", modeId)
	local label = if mode then mode.label else modeId
	local role = if mode then mode.role else ""
	if mode then
		vmChamber.Color = Color3.new(mode.color[1], mode.color[2], mode.color[3])
	end
	bottomLabel.Text = `MACROPHAGE | {label} ({role})\n{updateSwitchHint()}`
end

prevAmmoAction.Pressed:Connect(function()
	switchRemote:FireServer(-1)
end)

nextAmmoAction.Pressed:Connect(function()
	switchRemote:FireServer(1)
end)

offerRemote.OnClientEvent:Connect(function(picks)
	if not picks or #picks == 0 then
		return
	end
	for i, btn in cards do
		local item = picks[i]
		if item then
			cardIds[i] = item.id
			btn.Visible = true
			btn.Text = `{item.name}\n\n{item.description}`
		else
			cardIds[i] = nil
			btn.Visible = false
		end
	end
	setAdaptationModalOpen(true)
end)

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHud)
player:GetAttributeChangedSignal("AmmoMode"):Connect(refreshHud)
for _, attr in { "Phase", "WaveIndex", "OrganHp", "AdaptationTimer" } do
	Workspace:GetAttributeChangedSignal(attr):Connect(function()
		refreshHud()
		if attr == "Phase" and Workspace:GetAttribute("Phase") ~= "Adaptation" then
			setAdaptationModalOpen(false)
		end
	end)
end

-- Start in FPS mode.
setAdaptationModalOpen(false)
refreshHud()

RunService.RenderStepped:Connect(function()
	local cf = camera.CFrame
	vmBody.CFrame = cf * CFrame.new(0.85, -0.7, -1.6)
	vmChamber.CFrame = cf * CFrame.new(0.85, -0.45, -1.55)

	if not adaptFrame.Visible and fireAction:GetState() == true then
		fireRemote:FireServer(cf.Position + cf.LookVector * 2.0, cf.LookVector)
	end
end)
