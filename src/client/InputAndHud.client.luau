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
local reloadRemote = Remotes.waitFor("Reload")
local pickRemote = Remotes.waitFor("PickAdaptation")
local offerRemote = Remotes.waitFor("OfferAdaptations")
local feedbackRemote = Remotes.waitFor("ShotFeedback")
local returnHubRemote = Remotes.waitFor("ReturnToHub")

-- Modern Audio API (AudioPlayer -> Wire -> AudioDeviceOutput) with squishy/organic SFX.
local audioOut = Instance.new("AudioDeviceOutput")
audioOut.Parent = Workspace

local function makeSfx(name: string, assetId: string, volume: number, speed: number?): AudioPlayer
	local ap = Instance.new("AudioPlayer")
	ap.Name = name
	ap.Asset = assetId
	ap.Volume = volume
	if speed then
		ap.PlaybackSpeed = speed
	end
	ap.Parent = Workspace
	local wire = Instance.new("Wire")
	wire.SourceInstance = ap
	wire.TargetInstance = audioOut
	wire.Parent = ap
	return ap
end

local sfxShoot = makeSfx("ShootSfx", "rbxassetid://9113663566", 0.55, 1.65) -- Wet squishy splat/pop (ProSoundEffects)
local sfxHit = makeSfx("HitSfx", "rbxassetid://9114635920", 0.55, 1.2) -- Organic wet impact
local sfxWeak = makeSfx("WeakpointSfx", "rbxassetid://89379271486236", 0.65, 1.1) -- Critical flesh hit
local sfxKill = makeSfx("KillSfx", "rbxassetid://9114540316", 0.62, 1.0) -- User-approved organic pop kill SFX
local sfxReload = makeSfx("ReloadSfx", "rbxassetid://114352839378110", 0.5, 1.0) -- Crunchy mag reload

local function playSfx(ap: AudioPlayer)
	pcall(function()
		ap.TimePosition = 0
		ap:Play()
	end)
end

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
local adsAction = makeAction(
	"ADS",
	Enum.InputActionType.Bool,
	{ Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonL2 }
)
local sprintAction = makeAction(
	"Sprint",
	Enum.InputActionType.Bool,
	{ Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 }
)
local reloadAction =
	makeAction("Reload", Enum.InputActionType.Bool, { Enum.KeyCode.R, Enum.KeyCode.ButtonX })
local prevAmmoAction =
	makeAction("PrevAmmo", Enum.InputActionType.Bool, { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 })
local nextAmmoAction =
	makeAction("NextAmmo", Enum.InputActionType.Bool, { Enum.KeyCode.E, Enum.KeyCode.ButtonR1 })

-- Tactile FPS weapon viewmodel (uses imported Sculta MacrophageGunModel when available).
local Assets = ReplicatedStorage:FindFirstChild("Assets")
local gunTemplate = Assets and Assets:FindFirstChild("MacrophageGunModel")
local customVm: Model? = nil
local customChamber: BasePart? = nil
if gunTemplate and gunTemplate:IsA("Model") then
	local clone = gunTemplate:Clone()
	clone.Name = "ImmuneViewModel"
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
		end
	end
	local ch = clone:FindFirstChild("chamber", true)
	if ch and ch:IsA("BasePart") then
		customChamber = ch
	end
	clone.Parent = camera
	customVm = clone
end

local viewModel = Instance.new("Model")
viewModel.Name = "ImmuneViewModelFallback"

local function vmPart(size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Color = color
	p.Material = material
	p.Parent = viewModel
	return p
end

local vmReceiver = vmPart(
	Vector3.new(0.28, 0.32, 1.35),
	Color3.fromRGB(218, 224, 236),
	Enum.Material.SmoothPlastic
)
local vmBarrel =
	vmPart(Vector3.new(0.14, 0.14, 0.72), Color3.fromRGB(110, 120, 138), Enum.Material.Metal)
local vmChamber =
	vmPart(Vector3.new(0.30, 0.14, 0.44), Color3.fromRGB(242, 108, 64), Enum.Material.Neon)
local vmMuzzleFlash =
	vmPart(Vector3.new(0.28, 0.28, 0.28), Color3.fromRGB(255, 236, 150), Enum.Material.Neon)
vmMuzzleFlash.Transparency = 1
if customVm then
	vmReceiver.Transparency = 1
	vmBarrel.Transparency = 1
	vmChamber.Transparency = 1
end
viewModel.Parent = camera

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ImmuneHud"
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

-- Invisible Modal = true button unlocks the mouse cursor reliably inside LockFirstPerson.
local modalUnlock = Instance.new("TextButton")
modalUnlock.Name = "ModalCursorUnlock"
modalUnlock.Size = UDim2.fromScale(1, 1)
modalUnlock.BackgroundTransparency = 1
modalUnlock.Text = ""
modalUnlock.Modal = true
modalUnlock.Active = false
modalUnlock.Visible = false
modalUnlock.ZIndex = 0
modalUnlock.Parent = screenGui

local topLabel = Instance.new("TextLabel")
topLabel.Size = UDim2.fromOffset(540, 42)
topLabel.Position = UDim2.new(0.5, -270, 0, 12)
topLabel.BackgroundColor3 = Color3.fromRGB(18, 12, 16)
topLabel.BackgroundTransparency = 0.22
topLabel.TextColor3 = Color3.new(1, 1, 1)
topLabel.Font = Enum.Font.GothamBold
topLabel.TextSize = 18
topLabel.Text = "HUB"
topLabel.Parent = screenGui

local hubHint = Instance.new("TextLabel")
hubHint.Size = UDim2.fromOffset(540, 48)
hubHint.Position = UDim2.new(0.5, -270, 1, -66)
hubHint.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
hubHint.BackgroundTransparency = 0.2
hubHint.TextColor3 = Color3.new(1, 1, 1)
hubHint.Font = Enum.Font.GothamBold
hubHint.TextSize = 16
hubHint.Text = ""
hubHint.Visible = false
hubHint.Parent = screenGui

local bottomLabel = Instance.new("TextLabel")
bottomLabel.Size = UDim2.fromOffset(320, 48)
bottomLabel.Position = UDim2.new(0.5, -160, 1, -132)
bottomLabel.BackgroundColor3 = Color3.fromRGB(18, 12, 16)
bottomLabel.BackgroundTransparency = 0.35
bottomLabel.TextColor3 = Color3.new(1, 1, 1)
bottomLabel.Font = Enum.Font.GothamBold
bottomLabel.TextSize = 13
bottomLabel.TextWrapped = true
bottomLabel.Text = ""
bottomLabel.Parent = screenGui

local ammoLabel = Instance.new("TextLabel")
ammoLabel.Size = UDim2.fromOffset(136, 56)
ammoLabel.Position = UDim2.new(1, -152, 1, -72)
ammoLabel.BackgroundColor3 = Color3.fromRGB(18, 12, 16)
ammoLabel.BackgroundTransparency = 0.22
ammoLabel.TextColor3 = Color3.new(1, 1, 1)
ammoLabel.Font = Enum.Font.GothamBold
ammoLabel.TextSize = 24
ammoLabel.Text = "24 / 24"
ammoLabel.Parent = screenGui

-- Bottom-center weapon/ammo hotbar showing all available modes and the active selection.
local hotbarFrame = Instance.new("Frame")
hotbarFrame.Name = "WeaponHotbar"
hotbarFrame.Size = UDim2.fromOffset(500, 62)
hotbarFrame.Position = UDim2.new(0.5, -250, 1, -76)
hotbarFrame.BackgroundTransparency = 1
hotbarFrame.Visible = false
hotbarFrame.Parent = screenGui

local hotbarSlots: { Frame } = {}
local function rebuildHotbar(classId: string, activeModeId: string)
	for _, slot in hotbarSlots do
		slot:Destroy()
	end
	table.clear(hotbarSlots)
	local def = Classes.getClass(classId)
	if not def then
		return
	end
	local count = #def.modeOrder
	local slotW = 128
	local gap = 8
	local totalW = count * slotW + math.max(0, count - 1) * gap
	hotbarFrame.Size = UDim2.fromOffset(totalW, 64)
	hotbarFrame.Position = UDim2.new(0.5, -totalW / 2, 1, -78)
	for i, modeId in def.modeOrder do
		local mode = def.modes[modeId]
		local isActive = (modeId == activeModeId)
		local accent = Color3.new(mode.color[1], mode.color[2], mode.color[3])

		local slot = Instance.new("Frame")
		slot.Size = UDim2.fromOffset(slotW, if isActive then 62 else 52)
		slot.Position = UDim2.fromOffset((i - 1) * (slotW + gap), if isActive then 0 else 10)
		slot.BackgroundColor3 = if isActive
			then Color3.fromRGB(32, 34, 42)
			else Color3.fromRGB(16, 16, 22)
		slot.BackgroundTransparency = if isActive then 0.08 else 0.3
		slot.BorderSizePixel = if isActive then 3 else 1
		slot.BorderColor3 = if isActive then accent else Color3.fromRGB(70, 74, 86)
		slot.Parent = hotbarFrame

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 5)
		bar.BackgroundColor3 = accent
		bar.BorderSizePixel = 0
		bar.Parent = slot

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -8, 1, -8)
		lbl.Position = UDim2.fromOffset(4, 6)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = if isActive then Color3.new(1, 1, 1) else Color3.fromRGB(175, 178, 188)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextWrapped = true
		lbl.Text = if isActive
			then `[{i}] {mode.label}\n{mode.role} • ACTIVE`
			else `[{i}] {mode.label}\n{mode.role}`
		lbl.Parent = slot

		table.insert(hotbarSlots, slot)
	end
end

local crosshair = Instance.new("TextLabel")
crosshair.Size = UDim2.fromOffset(24, 24)
crosshair.Position = UDim2.new(0.5, -12, 0.5, -12)
crosshair.BackgroundTransparency = 1
crosshair.TextColor3 = Color3.new(1, 1, 1)
crosshair.Font = Enum.Font.GothamBold
crosshair.TextSize = 20
crosshair.Text = "+"
crosshair.Parent = screenGui

local hitmarker = Instance.new("TextLabel")
hitmarker.Size = UDim2.fromOffset(48, 48)
hitmarker.Position = UDim2.new(0.5, -24, 0.5, -24)
hitmarker.BackgroundTransparency = 1
hitmarker.TextColor3 = Color3.new(1, 1, 1)
hitmarker.Font = Enum.Font.GothamBlack
hitmarker.TextSize = 28
hitmarker.Text = "X"
hitmarker.Visible = false
hitmarker.Parent = screenGui

-- Adaptation Modal with explicit select -> CONFIRM flow.
local adaptFrame = Instance.new("Frame")
adaptFrame.Size = UDim2.fromOffset(660, 300)
adaptFrame.Position = UDim2.new(0.5, -330, 0.5, -150)
adaptFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
adaptFrame.BackgroundTransparency = 0.08
adaptFrame.Visible = false
adaptFrame.ZIndex = 2
adaptFrame.Parent = screenGui

local adaptTitle = Instance.new("TextLabel")
adaptTitle.Size = UDim2.new(1, -20, 0, 36)
adaptTitle.Position = UDim2.fromOffset(10, 8)
adaptTitle.BackgroundTransparency = 1
adaptTitle.TextColor3 = Color3.fromRGB(255, 224, 120)
adaptTitle.Font = Enum.Font.GothamBold
adaptTitle.TextSize = 20
adaptTitle.Text = "CHOOSE AN ADAPTATION"
adaptTitle.ZIndex = 3
adaptTitle.Parent = adaptFrame

local selectedAdaptId: string? = nil
local cardIds: { string? } = {}
local cards: { TextButton } = {}

local confirmBtn = Instance.new("TextButton")
confirmBtn.Size = UDim2.fromOffset(220, 46)
confirmBtn.Position = UDim2.new(0.5, -110, 1, -60)
confirmBtn.BackgroundColor3 = Color3.fromRGB(70, 74, 84)
confirmBtn.TextColor3 = Color3.fromRGB(200, 200, 210)
confirmBtn.Font = Enum.Font.GothamBold
confirmBtn.TextSize = 18
confirmBtn.Text = "SELECT A CARD"
confirmBtn.Active = false
confirmBtn.Modal = true
confirmBtn.ZIndex = 3
confirmBtn.Parent = adaptFrame

local function updateAdaptHighlight()
	for i, btn in cards do
		local isSel = (cardIds[i] ~= nil and cardIds[i] == selectedAdaptId)
		btn.BackgroundColor3 = if isSel
			then Color3.fromRGB(72, 108, 148)
			else Color3.fromRGB(38, 44, 58)
		btn.BorderSizePixel = if isSel then 3 else 1
		btn.BorderColor3 = if isSel
			then Color3.fromRGB(255, 220, 96)
			else Color3.fromRGB(80, 88, 106)
	end
	if selectedAdaptId then
		confirmBtn.Active = true
		confirmBtn.BackgroundColor3 = Color3.fromRGB(235, 178, 52)
		confirmBtn.TextColor3 = Color3.fromRGB(16, 16, 20)
		confirmBtn.Text = "CONFIRM"
	else
		confirmBtn.Active = false
		confirmBtn.BackgroundColor3 = Color3.fromRGB(70, 74, 84)
		confirmBtn.TextColor3 = Color3.fromRGB(200, 200, 210)
		confirmBtn.Text = "SELECT A CARD"
	end
end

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
	btn.ZIndex = 3
	btn.Parent = adaptFrame
	btn.Activated:Connect(function()
		local id = cardIds[i]
		if id and adaptFrame.Visible then
			selectedAdaptId = id
			updateAdaptHighlight()
		end
	end)
	table.insert(cards, btn)
end

local endBtn = Instance.new("TextButton")
endBtn.Size = UDim2.fromOffset(260, 56)
endBtn.Position = UDim2.new(0.5, -130, 0.5, 40)
endBtn.BackgroundColor3 = Color3.fromRGB(64, 128, 220)
endBtn.TextColor3 = Color3.new(1, 1, 1)
endBtn.Font = Enum.Font.GothamBold
endBtn.TextSize = 20
endBtn.Text = "RETURN TO HUB"
endBtn.Visible = false
endBtn.Modal = true
endBtn.ZIndex = 3
endBtn.Parent = screenGui
endBtn.Activated:Connect(function()
	returnHubRemote:FireServer()
end)

local function isModalOpen(): boolean
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	return (phase == "Adaptation" and adaptFrame.Visible)
		or (phase == "Victory")
		or (phase == "Defeat")
end

local function syncCameraLock()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local inHub = (phase == "Hub")
	local modalOpen = isModalOpen()
	endBtn.Visible = (phase == "Victory" or phase == "Defeat")
	modalUnlock.Visible = modalOpen
	hubHint.Visible = inHub
	hotbarFrame.Visible = not inHub
	crosshair.Visible = (not inHub and not modalOpen)
	bottomLabel.Visible = not inHub
	ammoLabel.Visible = not inHub

	local vmTrans = if inHub then 1 else 0
	if customVm then
		for _, d in customVm:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = vmTrans
			end
		end
	else
		vmReceiver.Transparency = vmTrans
		vmBarrel.Transparency = vmTrans
		vmChamber.Transparency = vmTrans
	end
	if inHub then
		vmMuzzleFlash.Transparency = 1
	end

	if inHub or modalOpen then
		player.CameraMode = Enum.CameraMode.Classic
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

confirmBtn.Activated:Connect(function()
	if selectedAdaptId and adaptFrame.Visible then
		pickRemote:FireServer(selectedAdaptId)
		selectedAdaptId = nil
		adaptFrame.Visible = false
		syncCameraLock()
	end
end)

local function updateSwitchHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Gamepad then
		return "L1/R1: Cycle | R2: Fire | L2: ADS | L3: Sprint | X: Reload"
	elseif preferred == Enum.PreferredInput.Touch then
		return "On-screen controls"
	end
	return "Q/E: Cycle | LMB: Fire | RMB: ADS | Shift: Sprint | R: Reload"
end

local function refreshHud()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local wave = Workspace:GetAttribute("WaveIndex") or 0
	local total = Workspace:GetAttribute("TotalWaves") or 0
	local organName = tostring(Workspace:GetAttribute("OrganName") or "HEART (MYOCARDIUM)")
	local hp = Workspace:GetAttribute("OrganHp") or 0
	local maxHp = Workspace:GetAttribute("OrganMaxHp") or 220
	local timer = Workspace:GetAttribute("AdaptationTimer") or 0

	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local classDef = Classes.getClass(classId)
	local classLabel = if classDef then classDef.displayName else string.upper(classId)

	if phase == "Hub" then
		topLabel.Text = `CLASS HUB — {organName}`
		hubHint.Text = `SELECTED: {classLabel}  |  Step on a class pad, then DEPLOY`
	elseif phase == "Adaptation" then
		topLabel.Text = `ADAPTATION PICK ({timer}s) | {organName} {hp}/{maxHp}`
	elseif phase == "Wave" then
		topLabel.Text = `WAVE {wave}/{total} | {organName} {hp}/{maxHp}`
	else
		topLabel.Text =
			`WAVE {wave}/{total} | {string.upper(tostring(phase))} | {organName} {hp}/{maxHp}`
	end

	local modeId = tostring(player:GetAttribute("AmmoMode") or "Phagocyte")
	local mode = Classes.getMode(classId, modeId)
	if mode then
		local mc = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		vmChamber.Color = mc
		if customChamber then
			customChamber.Color = mc
		end
	end
	local extra = if classDef and classDef.apoptosisDrain > 0 then " [DRAINING]" else ""
	bottomLabel.Text = `{classLabel}{extra}\n{updateSwitchHint()}`
	rebuildHotbar(classId, modeId)

	local ammo = player:GetAttribute("Ammo") or 0
	local maxAmmo = player:GetAttribute("MaxAmmo") or 0
	local reloading = player:GetAttribute("Reloading") == true
	ammoLabel.Text = if reloading then "RELOADING" else `{ammo} / {maxAmmo}`
end

local hitmarkerUntil = 0
local muzzleFlashUntil = 0
local recoilOffset = 0
local localFireCooldown = 0
local adsAlpha = 0
local sprintAlpha = 0

feedbackRemote.OnClientEvent:Connect(function(kind: string)
	hitmarkerUntil = time() + 0.14
	hitmarker.Visible = true
	if kind == "weakpoint_kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 36
		playSfx(sfxWeak)
		playSfx(sfxKill)
	elseif kind == "kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 32
		playSfx(sfxKill)
	elseif kind == "weakpoint" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 220, 72)
		hitmarker.TextSize = 34
		playSfx(sfxWeak)
	elseif kind == "heal" then
		hitmarker.TextColor3 = Color3.fromRGB(80, 240, 128)
		hitmarker.TextSize = 28
		playSfx(sfxHit)
	else
		hitmarker.TextColor3 = Color3.new(1, 1, 1)
		hitmarker.TextSize = 26
		playSfx(sfxHit)
	end
end)

prevAmmoAction.Pressed:Connect(function()
	switchRemote:FireServer(-1)
end)
nextAmmoAction.Pressed:Connect(function()
	switchRemote:FireServer(1)
end)
reloadAction.Pressed:Connect(function()
	reloadRemote:FireServer()
end)

player:GetAttributeChangedSignal("Reloading"):Connect(function()
	if player:GetAttribute("Reloading") == true then
		playSfx(sfxReload)
	end
	refreshHud()
end)

offerRemote.OnClientEvent:Connect(function(picks)
	if not picks or #picks == 0 then
		return
	end
	selectedAdaptId = nil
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
	adaptFrame.Visible = true
	updateAdaptHighlight()
	syncCameraLock()
end)

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHud)
for _, attr in { "ClassId", "AmmoMode", "Ammo", "MaxAmmo" } do
	player:GetAttributeChangedSignal(attr):Connect(refreshHud)
end
for _, attr in { "Phase", "WaveIndex", "OrganHp", "AdaptationTimer", "OrganName" } do
	Workspace:GetAttributeChangedSignal(attr):Connect(function()
		refreshHud()
		if attr == "Phase" then
			if Workspace:GetAttribute("Phase") ~= "Adaptation" then
				adaptFrame.Visible = false
			end
			syncCameraLock()
		end
	end)
end

syncCameraLock()
refreshHud()

RunService.RenderStepped:Connect(function(dt)
	local now = time()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local modalOpen = isModalOpen()
	local inCombat = (phase == "Wave" or phase == "Waiting")
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local mode = Classes.getMode(classId, tostring(player:GetAttribute("AmmoMode") or "Phagocyte"))

	if modalOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local aiming = inCombat and not modalOpen and adsAction:GetState() == true
	local wantsSprint = inCombat
		and not modalOpen
		and not aiming
		and sprintAction:GetState() == true
	local moving = hum ~= nil and hum.MoveDirection.Magnitude > 0.1
	local sprinting = wantsSprint and moving
	if hum then
		hum.WalkSpeed = if sprinting then 25 elseif aiming then 11 else 16
	end

	adsAlpha += ((if aiming then 1 else 0) - adsAlpha) * math.min(1, dt * 16)
	sprintAlpha += ((if sprinting then 1 else 0) - sprintAlpha) * math.min(1, dt * 12)
	local baseFov = 75 + sprintAlpha * 7
	camera.FieldOfView = if mode then (baseFov + (mode.adsFov - baseFov) * adsAlpha) else baseFov

	recoilOffset = math.max(0, recoilOffset - dt * 1.4)
	if now >= hitmarkerUntil then
		hitmarker.Visible = false
	end
	vmMuzzleFlash.Transparency = if now < muzzleFlashUntil then 0.1 else 1

	local cf = camera.CFrame
	local hipPos = Vector3.new(0.72, -0.52, -1.5)
	local adsPos = Vector3.new(0.0, -0.34, -1.25)
	local sprintTilt = sprintAlpha * 0.28
	local vmOffset = hipPos:Lerp(adsPos, adsAlpha)
		+ Vector3.new(sprintAlpha * 0.16, -sprintAlpha * 0.08, recoilOffset)
	local vmCf = cf
		* CFrame.new(vmOffset)
		* CFrame.Angles(recoilOffset * 0.65 - sprintTilt * 0.3, sprintTilt, -sprintTilt * 0.4)
	if customVm then
		customVm:PivotTo(vmCf * CFrame.Angles(0, math.rad(180), 0))
	else
		vmReceiver.CFrame = vmCf
		vmBarrel.CFrame = vmCf * CFrame.new(0, 0.04, -0.82)
		vmChamber.CFrame = vmCf * CFrame.new(0, 0.18, -0.1)
	end
	vmMuzzleFlash.CFrame = vmCf * CFrame.new(0, 0.04, -1.25)

	if localFireCooldown > 0 then
		localFireCooldown -= dt
	end
	if
		inCombat
		and not modalOpen
		and fireAction:GetState() == true
		and localFireCooldown <= 0
		and player:GetAttribute("Reloading") ~= true
		and (player:GetAttribute("Ammo") or 0) > 0
		and mode
	then
		localFireCooldown = mode.fireCooldown
		muzzleFlashUntil = now + 0.045
		recoilOffset = math.min(0.28, recoilOffset + mode.recoilKick)
		camera.CFrame = cf * CFrame.Angles(mode.recoilPitch * (1 - adsAlpha * 0.35), 0, 0)
		playSfx(sfxShoot)
		fireRemote:FireServer(cf.Position, cf.LookVector)
	end
end)
