--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Classes = require(Shared:WaitForChild("Classes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local fireRemote = Remotes.waitFor("FireShot")
local switchRemote = Remotes.waitFor("SwitchAmmo")
local reloadRemote = Remotes.waitFor("Reload")
local abilityRemote = Remotes.waitFor("UseAbility")
local pickRemote = Remotes.waitFor("PickAdaptation")
local offerRemote = Remotes.waitFor("OfferAdaptations")
local feedbackRemote = Remotes.waitFor("ShotFeedback")
local labClassRemote = Remotes.waitFor("LabSetClass")
local labToggleRemote = Remotes.waitFor("LabToggleAdaptation")
local labDummyRemote = Remotes.waitFor("LabSpawnDummy")
local returnHubRemote = Remotes.waitFor("ReturnToHub")

-- Modern Audio API (AudioPlayer -> Wire -> AudioDeviceOutput), balanced weakpoint kill volume.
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

local sfxShoot = makeSfx("ShootSfx", "rbxassetid://9113663566", 0.42, 1.65)
local sfxHit = makeSfx("HitSfx", "rbxassetid://9114635920", 0.40, 1.2)
local sfxWeak = makeSfx("WeakpointSfx", "rbxassetid://89379271486236", 0.34, 1.1)
local sfxKill = makeSfx("KillSfx", "rbxassetid://9114540316", 0.36, 1.0)
local sfxReload = makeSfx("ReloadSfx", "rbxassetid://114352839378110", 0.42, 1.0)

local function playSfx(ap: AudioPlayer, volOverride: number?)
	pcall(function()
		if volOverride then
			ap.Volume = volOverride
		end
		ap.TimePosition = 0
		ap:Play()
	end)
end

-- Modern Input Action System (1/2/3 direct + MouseWheel + F ability + Tab/B Lab menu).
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
local abilityAction =
	makeAction("Ability", Enum.InputActionType.Bool, { Enum.KeyCode.F, Enum.KeyCode.ButtonY })
local slot1Action = makeAction("Slot1", Enum.InputActionType.Bool, { Enum.KeyCode.One })
local slot2Action = makeAction("Slot2", Enum.InputActionType.Bool, { Enum.KeyCode.Two })
local slot3Action = makeAction("Slot3", Enum.InputActionType.Bool, { Enum.KeyCode.Three })
local padPrevAction = makeAction("PadPrev", Enum.InputActionType.Bool, { Enum.KeyCode.ButtonL1 })
local padNextAction = makeAction("PadNext", Enum.InputActionType.Bool, { Enum.KeyCode.ButtonR1 })
local labMenuAction =
	makeAction("LabMenu", Enum.InputActionType.Bool, { Enum.KeyCode.Tab, Enum.KeyCode.B })

-- Per-class organic weapon viewmodels (cloned from ReplicatedStorage.Assets when imported).
local Assets = ReplicatedStorage:FindFirstChild("Assets")
local vmModels: { [string]: Model } = {}
local vmChambers: { [string]: BasePart } = {}

local function loadViewModel(classId: string, modelName: string)
	local tpl = Assets and Assets:FindFirstChild(modelName)
	if not (tpl and tpl:IsA("Model")) then
		return
	end
	local clone = tpl:Clone()
	clone.Name = `VM_{classId}`
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
		end
	end
	local ch = clone:FindFirstChild("chamber", true)
	if ch and ch:IsA("BasePart") then
		vmChambers[classId] = ch
	end
	clone.Parent = camera
	vmModels[classId] = clone
end

loadViewModel("Macrophage", "MacrophageGunModel")
loadViewModel("Neutrophil", "NeutrophilSmgModel")

local fallbackVm = Instance.new("Model")
fallbackVm.Name = "ImmuneViewModelFallback"
local function vmPart(size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Color = color
	p.Material = material
	p.Parent = fallbackVm
	return p
end
local vmReceiver =
	vmPart(Vector3.new(0.28, 0.30, 1.3), Color3.fromRGB(218, 224, 236), Enum.Material.SmoothPlastic)
local vmChamber =
	vmPart(Vector3.new(0.26, 0.14, 0.42), Color3.fromRGB(242, 108, 64), Enum.Material.Neon)
local vmMuzzleFlash =
	vmPart(Vector3.new(0.24, 0.24, 0.24), Color3.fromRGB(255, 236, 150), Enum.Material.Neon)
vmMuzzleFlash.Transparency = 1
fallbackVm.Parent = camera

-- Root ScreenGui + modal backdrop blur (Hades / RIVALS glass overlay feel).
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ImmuneHud"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = player:WaitForChild("PlayerGui")

local modalBlur = Instance.new("BlurEffect")
modalBlur.Name = "ImmuneModalBlur"
modalBlur.Size = 0
modalBlur.Enabled = true
modalBlur.Parent = Lighting

local modalUnlock = Instance.new("TextButton")
modalUnlock.Name = "ModalCursorUnlock"
modalUnlock.Size = UDim2.fromScale(1, 1)
modalUnlock.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
modalUnlock.BackgroundTransparency = 0.52
modalUnlock.Text = ""
modalUnlock.Modal = true
modalUnlock.Active = false
modalUnlock.Visible = false
modalUnlock.ZIndex = 1
modalUnlock.Parent = screenGui

-- TOP CENTER: Compact floating wave & organ capsule pill.
local topPill, topStroke =
	UiStyle.glassPanel(screenGui, UDim2.fromOffset(520, 58), UDim2.new(0.5, -260, 0, 18), 16, nil)

local topTitle = Instance.new("TextLabel")
topTitle.Size = UDim2.new(1, -28, 0, 22)
topTitle.Position = UDim2.fromOffset(14, 7)
topTitle.BackgroundTransparency = 1
topTitle.TextColor3 = C.Text
topTitle.Font = Enum.Font.GothamBlack
topTitle.TextSize = 15
topTitle.TextXAlignment = Enum.TextXAlignment.Left
topTitle.Text = "HUB"
topTitle.Parent = topPill

local enemyBadge = Instance.new("TextLabel")
enemyBadge.Size = UDim2.fromOffset(112, 20)
enemyBadge.Position = UDim2.new(1, -124, 0, 8)
enemyBadge.BackgroundColor3 = C.Danger
enemyBadge.BackgroundTransparency = 0.2
enemyBadge.TextColor3 = C.Text
enemyBadge.Font = Enum.Font.GothamBold
enemyBadge.TextSize = 11
enemyBadge.Text = "0 LEFT"
enemyBadge.Parent = topPill
UiStyle.corner(enemyBadge, 10)

local organBarBg = Instance.new("Frame")
organBarBg.Size = UDim2.new(1, -28, 0, 10)
organBarBg.Position = UDim2.fromOffset(14, 36)
organBarBg.BackgroundColor3 = Color3.fromRGB(34, 38, 52)
organBarBg.BorderSizePixel = 0
organBarBg.Parent = topPill
UiStyle.corner(organBarBg, 5)

local organBarFill = Instance.new("Frame")
organBarFill.Size = UDim2.fromScale(1, 1)
organBarFill.BackgroundColor3 = Color3.fromRGB(238, 68, 98)
organBarFill.BorderSizePixel = 0
organBarFill.Parent = organBarBg
UiStyle.corner(organBarFill, 5)
local organGrad = Instance.new("UIGradient")
organGrad.Color = ColorSequence.new(Color3.fromRGB(255, 110, 134), Color3.fromRGB(218, 42, 72))
organGrad.Parent = organBarFill

local organHpText = Instance.new("TextLabel")
organHpText.Size = UDim2.new(1, 0, 1, 0)
organHpText.BackgroundTransparency = 1
organHpText.TextColor3 = C.Text
organHpText.Font = Enum.Font.GothamBold
organHpText.TextSize = 9
organHpText.Text = ""
organHpText.Parent = organBarBg

-- HUB BOTTOM STRIP: Clean rounded pill guiding pad navigation.
local hubStrip = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(500, 46),
	UDim2.new(0.5, -250, 1, -66),
	14,
	C.Accent
)
hubStrip.Visible = false

local hubHint = Instance.new("TextLabel")
hubHint.Size = UDim2.new(1, -24, 1, 0)
hubHint.Position = UDim2.fromOffset(12, 0)
hubHint.BackgroundTransparency = 1
hubHint.TextColor3 = C.Text
hubHint.Font = Enum.Font.GothamBold
hubHint.TextSize = 14
hubHint.Text = ""
hubHint.Parent = hubStrip

-- BOTTOM LEFT: Player Health card + square Ability tile with vertical cooldown wipe.
local combatLeft = Instance.new("Frame")
combatLeft.Size = UDim2.fromOffset(296, 68)
combatLeft.Position = UDim2.new(0, 22, 1, -90)
combatLeft.BackgroundTransparency = 1
combatLeft.Visible = false
combatLeft.Parent = screenGui

local hpCard, hpStroke =
	UiStyle.glassPanel(combatLeft, UDim2.fromOffset(204, 66), UDim2.fromOffset(0, 1), 14, C.Health)

local classChip = Instance.new("TextLabel")
classChip.Size = UDim2.new(1, -24, 0, 18)
classChip.Position = UDim2.fromOffset(12, 8)
classChip.BackgroundTransparency = 1
classChip.TextColor3 = C.Muted
classChip.Font = Enum.Font.GothamBold
classChip.TextSize = 11
classChip.TextXAlignment = Enum.TextXAlignment.Left
classChip.Text = "MACROPHAGE"
classChip.Parent = hpCard

local playerHpValue = Instance.new("TextLabel")
playerHpValue.Size = UDim2.fromOffset(82, 22)
playerHpValue.Position = UDim2.new(1, -94, 0, 6)
playerHpValue.BackgroundTransparency = 1
playerHpValue.TextColor3 = C.Text
playerHpValue.Font = Enum.Font.GothamBlack
playerHpValue.TextSize = 17
playerHpValue.TextXAlignment = Enum.TextXAlignment.Right
playerHpValue.Text = "100"
playerHpValue.Parent = hpCard

local playerHpBg = Instance.new("Frame")
playerHpBg.Size = UDim2.new(1, -24, 0, 14)
playerHpBg.Position = UDim2.fromOffset(12, 38)
playerHpBg.BackgroundColor3 = Color3.fromRGB(32, 38, 50)
playerHpBg.BorderSizePixel = 0
playerHpBg.Parent = hpCard
UiStyle.corner(playerHpBg, 7)

local playerHpFill = Instance.new("Frame")
playerHpFill.Size = UDim2.fromScale(1, 1)
playerHpFill.BackgroundColor3 = C.Health
playerHpFill.BorderSizePixel = 0
playerHpFill.Parent = playerHpBg
UiStyle.corner(playerHpFill, 7)

local abilityCard, abilityStroke =
	UiStyle.glassPanel(combatLeft, UDim2.fromOffset(82, 66), UDim2.fromOffset(214, 1), 14, C.Gold)
abilityCard.ClipsDescendants = true

local abilityWipe = Instance.new("Frame")
abilityWipe.AnchorPoint = Vector2.new(0, 1)
abilityWipe.Position = UDim2.fromScale(0, 1)
abilityWipe.Size = UDim2.fromScale(1, 0)
abilityWipe.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
abilityWipe.BackgroundTransparency = 0.25
abilityWipe.BorderSizePixel = 0
abilityWipe.Parent = abilityCard

local abilityKey = Instance.new("TextLabel")
abilityKey.Size = UDim2.fromOffset(22, 18)
abilityKey.Position = UDim2.fromOffset(6, 5)
abilityKey.BackgroundColor3 = C.Gold
abilityKey.TextColor3 = Color3.fromRGB(16, 18, 24)
abilityKey.Font = Enum.Font.GothamBlack
abilityKey.TextSize = 11
abilityKey.Text = "F"
abilityKey.ZIndex = 2
abilityKey.Parent = abilityCard
UiStyle.corner(abilityKey, 6)

local abilityName = Instance.new("TextLabel")
abilityName.Size = UDim2.new(1, -10, 0, 26)
abilityName.Position = UDim2.fromOffset(5, 24)
abilityName.BackgroundTransparency = 1
abilityName.TextColor3 = C.Text
abilityName.Font = Enum.Font.GothamBold
abilityName.TextSize = 10
abilityName.TextWrapped = true
abilityName.Text = "ABILITY"
abilityName.ZIndex = 2
abilityName.Parent = abilityCard

local abilityCdText = Instance.new("TextLabel")
abilityCdText.Size = UDim2.new(1, -8, 0, 14)
abilityCdText.Position = UDim2.new(0, 4, 1, -18)
abilityCdText.BackgroundTransparency = 1
abilityCdText.TextColor3 = C.Gold
abilityCdText.Font = Enum.Font.GothamBlack
abilityCdText.TextSize = 11
abilityCdText.Text = "READY"
abilityCdText.ZIndex = 2
abilityCdText.Parent = abilityCard

-- BOTTOM CENTER: Sleek RIVALS-style Ammo Hotbar + subtle micro keybind strip.
local hotbarFrame = Instance.new("Frame")
hotbarFrame.Name = "WeaponHotbar"
hotbarFrame.BackgroundTransparency = 1
hotbarFrame.Visible = false
hotbarFrame.Parent = screenGui

local keyStrip = Instance.new("TextLabel")
keyStrip.Size = UDim2.fromOffset(420, 18)
keyStrip.Position = UDim2.new(0.5, -210, 1, -24)
keyStrip.BackgroundTransparency = 1
keyStrip.TextColor3 = C.Muted
keyStrip.Font = Enum.Font.GothamBold
keyStrip.TextSize = 11
keyStrip.Text = "1-3 / SCROLL: AMMO   ·   RMB: ADS   ·   SHIFT: SPRINT   ·   R: RELOAD"
keyStrip.Visible = false
keyStrip.Parent = screenGui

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
	local slotW = 122
	local gap = 10
	local totalW = count * slotW + math.max(0, count - 1) * gap
	hotbarFrame.Size = UDim2.fromOffset(totalW, 60)
	hotbarFrame.Position = UDim2.new(0.5, -totalW / 2, 1, -90)
	for i, modeId in def.modeOrder do
		local mode = def.modes[modeId]
		local isActive = (modeId == activeModeId)
		local accent = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		local slot, st = UiStyle.glassPanel(
			hotbarFrame,
			UDim2.fromOffset(slotW, if isActive then 58 else 48),
			UDim2.fromOffset((i - 1) * (slotW + gap), if isActive then 0 else 10),
			12,
			if isActive then accent else nil
		)
		slot.BackgroundTransparency = if isActive then 0.14 else 0.42
		st.Thickness = if isActive then 2 else 1
		st.Transparency = if isActive then 0.05 else 0.72

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, -18, 0, 3)
		topBar.Position = UDim2.fromOffset(9, 4)
		topBar.BackgroundColor3 = accent
		topBar.BackgroundTransparency = if isActive then 0 else 0.45
		topBar.BorderSizePixel = 0
		topBar.Parent = slot
		UiStyle.corner(topBar, 2)

		local keyPill = Instance.new("TextLabel")
		keyPill.Size = UDim2.fromOffset(18, 16)
		keyPill.Position = UDim2.fromOffset(8, 12)
		keyPill.BackgroundColor3 = if isActive then accent else Color3.fromRGB(40, 46, 62)
		keyPill.TextColor3 = if isActive then Color3.fromRGB(14, 16, 22) else C.Muted
		keyPill.Font = Enum.Font.GothamBlack
		keyPill.TextSize = 10
		keyPill.Text = tostring(i)
		keyPill.Parent = slot
		UiStyle.corner(keyPill, 5)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -34, 0, 20)
		lbl.Position = UDim2.fromOffset(30, 10)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = if isActive then C.Text else C.Muted
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextSize = 11
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = string.upper(mode.label)
		lbl.Parent = slot

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -16, 0, 14)
		sub.Position = UDim2.fromOffset(8, if isActive then 34 else 28)
		sub.BackgroundTransparency = 1
		sub.TextColor3 = if isActive then accent else C.Muted
		sub.Font = Enum.Font.GothamBold
		sub.TextSize = 10
		sub.Text = if isActive then "EQUIPPED" else mode.role
		sub.Parent = slot

		table.insert(hotbarSlots, slot)
	end
end

-- BOTTOM RIGHT: High-contrast Ammo Telemetry card + reload sweep bar.
local ammoCard, ammoStroke =
	UiStyle.glassPanel(screenGui, UDim2.fromOffset(162, 66), UDim2.new(1, -184, 1, -90), 14, nil)
ammoCard.Visible = false

local ammoBig = Instance.new("TextLabel")
ammoBig.Size = UDim2.fromOffset(84, 40)
ammoBig.Position = UDim2.fromOffset(14, 6)
ammoBig.BackgroundTransparency = 1
ammoBig.TextColor3 = C.Text
ammoBig.Font = Enum.Font.GothamBlack
ammoBig.TextSize = 34
ammoBig.TextXAlignment = Enum.TextXAlignment.Right
ammoBig.Text = "24"
ammoBig.Parent = ammoCard

local ammoRes = Instance.new("TextLabel")
ammoRes.Size = UDim2.fromOffset(52, 22)
ammoRes.Position = UDim2.fromOffset(102, 20)
ammoRes.BackgroundTransparency = 1
ammoRes.TextColor3 = C.Muted
ammoRes.Font = Enum.Font.GothamBold
ammoRes.TextSize = 16
ammoRes.TextXAlignment = Enum.TextXAlignment.Left
ammoRes.Text = "/ 24"
ammoRes.Parent = ammoCard

local ammoBarBg = Instance.new("Frame")
ammoBarBg.Size = UDim2.new(1, -28, 0, 6)
ammoBarBg.Position = UDim2.fromOffset(14, 49)
ammoBarBg.BackgroundColor3 = Color3.fromRGB(34, 38, 52)
ammoBarBg.BorderSizePixel = 0
ammoBarBg.Parent = ammoCard
UiStyle.corner(ammoBarBg, 3)

local ammoBarFill = Instance.new("Frame")
ammoBarFill.Size = UDim2.fromScale(1, 1)
ammoBarFill.BackgroundColor3 = C.Accent
ammoBarFill.BorderSizePixel = 0
ammoBarFill.Parent = ammoBarBg
UiStyle.corner(ammoBarFill, 3)

-- Minimal crisp tactical crosshair + dynamic hitmarker.
local crosshairDot = Instance.new("Frame")
crosshairDot.Size = UDim2.fromOffset(4, 4)
crosshairDot.AnchorPoint = Vector2.new(0.5, 0.5)
crosshairDot.Position = UDim2.fromScale(0.5, 0.5)
crosshairDot.BackgroundColor3 = Color3.new(1, 1, 1)
crosshairDot.BorderSizePixel = 0
crosshairDot.Parent = screenGui
UiStyle.corner(crosshairDot, 2)
UiStyle.stroke(crosshairDot, Color3.new(0, 0, 0), 1, 0.5)

local hitmarker = Instance.new("TextLabel")
hitmarker.Size = UDim2.fromOffset(44, 44)
hitmarker.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarker.Position = UDim2.fromScale(0.5, 0.5)
hitmarker.BackgroundTransparency = 1
hitmarker.TextColor3 = Color3.new(1, 1, 1)
hitmarker.Font = Enum.Font.GothamBlack
hitmarker.TextSize = 26
hitmarker.Text = "×"
hitmarker.Visible = false
hitmarker.Parent = screenGui

-- ADAPTATION PICKER: Hades / RIVALS tarot card overlay with CanvasGroup fade.
local adaptGroup = Instance.new("CanvasGroup")
adaptGroup.Size = UDim2.fromOffset(740, 400)
adaptGroup.AnchorPoint = Vector2.new(0.5, 0.5)
adaptGroup.Position = UDim2.fromScale(0.5, 0.5)
adaptGroup.BackgroundTransparency = 1
adaptGroup.Visible = false
adaptGroup.ZIndex = 3
adaptGroup.Parent = screenGui

local adaptHeader = Instance.new("TextLabel")
adaptHeader.Size = UDim2.new(1, 0, 0, 32)
adaptHeader.Position = UDim2.fromOffset(0, 0)
adaptHeader.BackgroundTransparency = 1
adaptHeader.TextColor3 = C.Text
adaptHeader.Font = Enum.Font.GothamBlack
adaptHeader.TextSize = 24
adaptHeader.Text = "SELECT AN ADAPTATION"
adaptHeader.Parent = adaptGroup

local adaptSub = Instance.new("TextLabel")
adaptSub.Size = UDim2.new(1, 0, 0, 20)
adaptSub.Position = UDim2.fromOffset(0, 30)
adaptSub.BackgroundTransparency = 1
adaptSub.TextColor3 = C.Gold
adaptSub.Font = Enum.Font.GothamBold
adaptSub.TextSize = 13
adaptSub.Text = "25s remaining"
adaptSub.Parent = adaptGroup

local cardRow = Instance.new("Frame")
cardRow.Size = UDim2.new(1, 0, 0, 260)
cardRow.Position = UDim2.fromOffset(0, 62)
cardRow.BackgroundTransparency = 1
cardRow.Parent = adaptGroup

local rowLayout = Instance.new("UIListLayout")
rowLayout.FillDirection = Enum.FillDirection.Horizontal
rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
rowLayout.Padding = UDim.new(0, 22)
rowLayout.Parent = cardRow

local selectedAdaptId: string? = nil
local cardIds: { string? } = {}
local cardButtons: { TextButton } = {}
local cardStrokes: { UIStroke } = {}
local cardBadges: { TextLabel } = {}
local cardTitles: { TextLabel } = {}
local cardDescs: { TextLabel } = {}
local cardAccents: { Color3 } = {}

local confirmBtn = Instance.new("TextButton")
confirmBtn.Size = UDim2.fromOffset(232, 48)
confirmBtn.AnchorPoint = Vector2.new(0.5, 0)
confirmBtn.Position = UDim2.new(0.5, 0, 1, -54)
confirmBtn.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
confirmBtn.TextColor3 = C.Muted
confirmBtn.Font = Enum.Font.GothamBlack
confirmBtn.TextSize = 16
confirmBtn.Text = "CHOOSE A CARD"
confirmBtn.Active = false
confirmBtn.Modal = true
confirmBtn.Parent = adaptGroup
UiStyle.corner(confirmBtn, 24)
local confirmStroke = UiStyle.stroke(confirmBtn, C.Stroke, 1.5, 0.6)

local function updateAdaptHighlight()
	for i, btn in cardButtons do
		local isSel = (cardIds[i] ~= nil and cardIds[i] == selectedAdaptId)
		local acc = cardAccents[i] or C.Gold
		UiStyle.tween(btn, UiStyle.FAST_TWEEN, {
			Size = if isSel then UDim2.fromOffset(226, 256) else UDim2.fromOffset(214, 240),
			BackgroundColor3 = if isSel then Color3.fromRGB(30, 36, 52) else C.Glass,
		})
		cardStrokes[i].Color = if isSel then acc else C.Stroke
		cardStrokes[i].Thickness = if isSel then 2.5 else 1.2
		cardStrokes[i].Transparency = if isSel then 0 else 0.62
	end
	if selectedAdaptId then
		confirmBtn.Active = true
		confirmBtn.BackgroundColor3 = C.Gold
		confirmBtn.TextColor3 = Color3.fromRGB(16, 18, 24)
		confirmBtn.Text = "CONFIRM ADAPTATION"
		confirmStroke.Color = C.Gold
		confirmStroke.Transparency = 0
	else
		confirmBtn.Active = false
		confirmBtn.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
		confirmBtn.TextColor3 = C.Muted
		confirmBtn.Text = "CHOOSE A CARD"
		confirmStroke.Color = C.Stroke
		confirmStroke.Transparency = 0.65
	end
end

for i = 1, 3 do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(214, 240)
	btn.BackgroundColor3 = C.Glass
	btn.BackgroundTransparency = 0.14
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = cardRow
	UiStyle.corner(btn, 16)
	local st = UiStyle.stroke(btn, C.Stroke, 1.2, 0.62)
	UiStyle.sheen(btn)

	local badge = Instance.new("TextLabel")
	badge.Size = UDim2.fromOffset(104, 22)
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = UDim2.new(0.5, 0, 0, 18)
	badge.BackgroundColor3 = C.Accent
	badge.TextColor3 = Color3.fromRGB(12, 14, 20)
	badge.Font = Enum.Font.GothamBlack
	badge.TextSize = 10
	badge.Text = "TRAIT"
	badge.Parent = btn
	UiStyle.corner(badge, 11)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -28, 0, 48)
	title.Position = UDim2.fromOffset(14, 54)
	title.BackgroundTransparency = 1
	title.TextColor3 = C.Text
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 17
	title.TextWrapped = true
	title.Text = ""
	title.Parent = btn

	local desc = Instance.new("TextLabel")
	desc.Size = UDim2.new(1, -30, 0, 96)
	desc.Position = UDim2.fromOffset(15, 108)
	desc.BackgroundTransparency = 1
	desc.TextColor3 = C.Muted
	desc.Font = Enum.Font.GothamMedium
	desc.TextSize = 13
	desc.TextWrapped = true
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.Text = ""
	desc.Parent = btn

	local pickCue = Instance.new("TextLabel")
	pickCue.Size = UDim2.new(1, -20, 0, 18)
	pickCue.Position = UDim2.new(0, 10, 1, -28)
	pickCue.BackgroundTransparency = 1
	pickCue.TextColor3 = C.Muted
	pickCue.Font = Enum.Font.GothamBold
	pickCue.TextSize = 10
	pickCue.Text = "CLICK TO SELECT"
	pickCue.Parent = btn

	btn.Activated:Connect(function()
		local id = cardIds[i]
		if id and adaptGroup.Visible then
			selectedAdaptId = id
			updateAdaptHighlight()
		end
	end)
	btn.MouseEnter:Connect(function()
		if cardIds[i] ~= selectedAdaptId then
			UiStyle.tween(btn, UiStyle.FAST_TWEEN, { BackgroundColor3 = C.GlassRaised })
		end
	end)
	btn.MouseLeave:Connect(function()
		if cardIds[i] ~= selectedAdaptId then
			UiStyle.tween(btn, UiStyle.FAST_TWEEN, { BackgroundColor3 = C.Glass })
		end
	end)

	table.insert(cardButtons, btn)
	table.insert(cardStrokes, st)
	table.insert(cardBadges, badge)
	table.insert(cardTitles, title)
	table.insert(cardDescs, desc)
end

-- TESTING LAB GLASS DRAWER ([TAB / B]): class switcher, direct 6-species spawn row, clean toggle list.
local labFrame = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(590, 470),
	UDim2.new(0.5, -295, 0.5, -235),
	18,
	C.Accent
)
labFrame.BackgroundTransparency = 0.1
labFrame.Visible = false
labFrame.ZIndex = 4

local labTitle = Instance.new("TextLabel")
labTitle.Size = UDim2.new(1, -120, 0, 28)
labTitle.Position = UDim2.fromOffset(20, 14)
labTitle.BackgroundTransparency = 1
labTitle.TextColor3 = C.Text
labTitle.Font = Enum.Font.GothamBlack
labTitle.TextSize = 18
labTitle.TextXAlignment = Enum.TextXAlignment.Left
labTitle.Text = "TESTING LAB"
labTitle.ZIndex = 5
labTitle.Parent = labFrame

local labKeyHint = Instance.new("TextLabel")
labKeyHint.Size = UDim2.fromOffset(120, 22)
labKeyHint.Position = UDim2.new(1, -138, 0, 17)
labKeyHint.BackgroundColor3 = Color3.fromRGB(36, 42, 58)
labKeyHint.TextColor3 = C.Muted
labKeyHint.Font = Enum.Font.GothamBold
labKeyHint.TextSize = 11
labKeyHint.Text = "[TAB / B] CLOSE"
labKeyHint.ZIndex = 5
labKeyHint.Parent = labFrame
UiStyle.corner(labKeyHint, 8)

local labClassBtnM = Instance.new("TextButton")
labClassBtnM.Size = UDim2.fromOffset(168, 34)
labClassBtnM.Position = UDim2.fromOffset(20, 52)
labClassBtnM.BackgroundColor3 = Color3.fromRGB(40, 128, 168)
labClassBtnM.TextColor3 = C.Text
labClassBtnM.Font = Enum.Font.GothamBlack
labClassBtnM.TextSize = 13
labClassBtnM.Text = "MACROPHAGE"
labClassBtnM.Modal = true
labClassBtnM.ZIndex = 5
labClassBtnM.Parent = labFrame
UiStyle.corner(labClassBtnM, 10)
labClassBtnM.Activated:Connect(function()
	labClassRemote:FireServer("Macrophage")
end)

local labClassBtnN = Instance.new("TextButton")
labClassBtnN.Size = UDim2.fromOffset(168, 34)
labClassBtnN.Position = UDim2.fromOffset(198, 52)
labClassBtnN.BackgroundColor3 = Color3.fromRGB(184, 124, 34)
labClassBtnN.TextColor3 = C.Text
labClassBtnN.Font = Enum.Font.GothamBlack
labClassBtnN.TextSize = 13
labClassBtnN.Text = "NEUTROPHIL"
labClassBtnN.ZIndex = 5
labClassBtnN.Parent = labFrame
UiStyle.corner(labClassBtnN, 10)
labClassBtnN.Activated:Connect(function()
	labClassRemote:FireServer("Neutrophil")
end)

local labCountBadge = Instance.new("TextLabel")
labCountBadge.Size = UDim2.fromOffset(194, 34)
labCountBadge.Position = UDim2.fromOffset(376, 52)
labCountBadge.BackgroundColor3 = Color3.fromRGB(30, 36, 50)
labCountBadge.TextColor3 = C.Gold
labCountBadge.Font = Enum.Font.GothamBold
labCountBadge.TextSize = 12
labCountBadge.Text = "0 ACTIVE ADAPTATIONS"
labCountBadge.ZIndex = 5
labCountBadge.Parent = labFrame
UiStyle.corner(labCountBadge, 10)

local spawnRow = Instance.new("Frame")
spawnRow.Size = UDim2.new(1, -40, 0, 32)
spawnRow.Position = UDim2.fromOffset(20, 96)
spawnRow.BackgroundTransparency = 1
spawnRow.ZIndex = 5
spawnRow.Parent = labFrame

local spawnLayout = Instance.new("UIListLayout")
spawnLayout.FillDirection = Enum.FillDirection.Horizontal
spawnLayout.Padding = UDim.new(0, 6)
spawnLayout.Parent = spawnRow

local spawnSpecs = {
	{ id = "EColi", label = "+ E.COLI" },
	{ id = "Staphylococcus", label = "+ STAPH" },
	{ id = "Streptococcus", label = "+ STREP" },
	{ id = "Tuberculosis", label = "+ TB" },
	{ id = "Salmonella", label = "+ SALM" },
	{ id = "Klebsiella", label = "+ KLEB" },
}
for _, sp in spawnSpecs do
	local sb = Instance.new("TextButton")
	sb.Size = UDim2.fromOffset(86, 30)
	sb.BackgroundColor3 = Color3.fromRGB(58, 38, 78)
	sb.TextColor3 = C.Text
	sb.Font = Enum.Font.GothamBold
	sb.TextSize = 10
	sb.Text = sp.label
	sb.ZIndex = 5
	sb.Parent = spawnRow
	UiStyle.corner(sb, 8)
	UiStyle.stroke(sb, C.BioPurple, 1, 0.45)
	sb.Activated:Connect(function()
		labDummyRemote:FireServer(sp.id)
	end)
end

local labScroll = Instance.new("ScrollingFrame")
labScroll.Size = UDim2.new(1, -40, 1, -198)
labScroll.Position = UDim2.fromOffset(20, 138)
labScroll.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
labScroll.BackgroundTransparency = 0.25
labScroll.BorderSizePixel = 0
labScroll.CanvasSize = UDim2.new(0, 0, 0, 620)
labScroll.ScrollBarThickness = 5
labScroll.ZIndex = 5
labScroll.Parent = labFrame
UiStyle.corner(labScroll, 12)

local labHubBtn = Instance.new("TextButton")
labHubBtn.Size = UDim2.fromOffset(220, 38)
labHubBtn.AnchorPoint = Vector2.new(0.5, 1)
labHubBtn.Position = UDim2.new(0.5, 0, 1, -14)
labHubBtn.BackgroundColor3 = Color3.fromRGB(48, 118, 214)
labHubBtn.TextColor3 = C.Text
labHubBtn.Font = Enum.Font.GothamBlack
labHubBtn.TextSize = 14
labHubBtn.Text = "RETURN TO HUB"
labHubBtn.ZIndex = 5
labHubBtn.Parent = labFrame
UiStyle.corner(labHubBtn, 19)
labHubBtn.Activated:Connect(function()
	labFrame.Visible = false
	returnHubRemote:FireServer()
end)

local function parseOwnedSet(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local raw = tostring(player:GetAttribute("OwnedAdaptationIds") or "")
	for id in string.gmatch(raw, "[^,]+") do
		set[id] = true
	end
	return set
end

local function rebuildLabList()
	for _, ch in labScroll:GetChildren() do
		ch:Destroy()
	end
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local list = Adaptations.getForClass(classId)
	local owned = parseOwnedSet()
	local activeCount = 0
	for _, item in list do
		if owned[item.id] then
			activeCount += 1
		end
	end
	labCountBadge.Text = `{activeCount} ACTIVE ADAPTATIONS`
	labScroll.CanvasSize = UDim2.new(0, 0, 0, #list * 48 + 10)
	for i, item in list do
		local has = owned[item.id] == true
		local tag, tagColor = UiStyle.adaptBadge(item.id)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -18, 0, 42)
		b.Position = UDim2.fromOffset(8, (i - 1) * 48 + 6)
		b.BackgroundColor3 = if has then Color3.fromRGB(28, 66, 48) else Color3.fromRGB(26, 30, 42)
		b.TextColor3 = C.Text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextWrapped = true
		b.Text = `    [{if has then "ON" else "OFF"}]  {item.name}  —  {item.description}`
		b.ZIndex = 6
		b.Parent = labScroll
		UiStyle.corner(b, 10)
		UiStyle.stroke(
			b,
			if has then C.Health else tagColor,
			if has then 1.5 else 1,
			if has then 0.2 else 0.72
		)
		b.Activated:Connect(function()
			labToggleRemote:FireServer(item.id)
		end)
		-- Avoid unused warning on tag label helper by prefixing cleanly.
		b:SetAttribute("TraitTag", tag)
	end
end

-- VICTORY / DEFEAT OVERLAY CARD.
local endCard, endStroke = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(400, 190),
	UDim2.new(0.5, -200, 0.5, -95),
	18,
	C.Gold
)
endCard.Visible = false
endCard.ZIndex = 4

local endTitle = Instance.new("TextLabel")
endTitle.Size = UDim2.new(1, -24, 0, 48)
endTitle.Position = UDim2.fromOffset(12, 24)
endTitle.BackgroundTransparency = 1
endTitle.TextColor3 = C.Text
endTitle.Font = Enum.Font.GothamBlack
endTitle.TextSize = 32
endTitle.Text = "VICTORY"
endTitle.ZIndex = 5
endTitle.Parent = endCard

local endSub = Instance.new("TextLabel")
endSub.Size = UDim2.new(1, -24, 0, 24)
endSub.Position = UDim2.fromOffset(12, 74)
endSub.BackgroundTransparency = 1
endSub.TextColor3 = C.Muted
endSub.Font = Enum.Font.GothamBold
endSub.TextSize = 14
endSub.Text = ""
endSub.ZIndex = 5
endSub.Parent = endCard

local endBtn = Instance.new("TextButton")
endBtn.Size = UDim2.fromOffset(220, 44)
endBtn.AnchorPoint = Vector2.new(0.5, 1)
endBtn.Position = UDim2.new(0.5, 0, 1, -24)
endBtn.BackgroundColor3 = Color3.fromRGB(48, 118, 214)
endBtn.TextColor3 = C.Text
endBtn.Font = Enum.Font.GothamBlack
endBtn.TextSize = 16
endBtn.Text = "RETURN TO HUB"
endBtn.Modal = true
endBtn.ZIndex = 5
endBtn.Parent = endCard
UiStyle.corner(endBtn, 22)
endBtn.Activated:Connect(function()
	returnHubRemote:FireServer()
end)

local function isModalOpen(): boolean
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	return (phase == "Adaptation" and adaptGroup.Visible)
		or (phase == "Testing" and labFrame.Visible)
		or (phase == "Victory")
		or (phase == "Defeat")
end

local function syncCameraLock()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local inHub = (phase == "Hub")
	local isEnd = (phase == "Victory" or phase == "Defeat")
	local modalOpen = isModalOpen()

	endCard.Visible = isEnd
	if isEnd then
		endTitle.Text = if phase == "Victory" then "ORGAN PROTECTED" else "ORGAN FAILED"
		endTitle.TextColor3 = if phase == "Victory" then C.Health else C.Danger
		endStroke.Color = endTitle.TextColor3
		endSub.Text = tostring(Workspace:GetAttribute("OrganName") or "")
	end

	modalUnlock.Visible = modalOpen
	UiStyle.tween(modalBlur, UiStyle.FAST_TWEEN, { Size = if modalOpen then 12 else 0 })

	hubStrip.Visible = inHub
	topPill.Visible = not modalOpen
	combatLeft.Visible = not inHub and not modalOpen
	hotbarFrame.Visible = not inHub and not modalOpen
	keyStrip.Visible = not inHub and not modalOpen
	ammoCard.Visible = not inHub and not modalOpen
	crosshairDot.Visible = (not inHub and not modalOpen)
	if phase ~= "Testing" then
		labFrame.Visible = false
	end

	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	for cid, m in vmModels do
		local show = (not inHub and cid == classId)
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = if show then 0 else 1
			end
		end
	end
	local hasCustom = vmModels[classId] ~= nil
	local fbTrans = if not inHub and not hasCustom then 0 else 1
	vmReceiver.Transparency = fbTrans
	vmChamber.Transparency = fbTrans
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
	if selectedAdaptId and adaptGroup.Visible then
		pickRemote:FireServer(selectedAdaptId)
		selectedAdaptId = nil
		adaptGroup.Visible = false
		syncCameraLock()
	end
end)

local function refreshHud()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local wave = (Workspace:GetAttribute("WaveIndex") or 0) :: number
	local total = (Workspace:GetAttribute("TotalWaves") or 0) :: number
	local organName = tostring(Workspace:GetAttribute("OrganName") or "HEART (MYOCARDIUM)")
	local hp = (Workspace:GetAttribute("OrganHp") or 0) :: number
	local maxHp = math.max(1, (Workspace:GetAttribute("OrganMaxHp") or 280) :: number)
	local activeE = (Workspace:GetAttribute("ActiveEnemies") or 0) :: number
	local remSpawns = (Workspace:GetAttribute("RemainingSpawns") or 0) :: number
	local timer = (Workspace:GetAttribute("AdaptationTimer") or 0) :: number
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local classDef = Classes.getClass(classId)
	local classLabel = if classDef then classDef.displayName else string.upper(classId)

	local hpRatio = math.clamp(hp / maxHp, 0, 1)
	UiStyle.tween(organBarFill, UiStyle.FAST_TWEEN, { Size = UDim2.fromScale(hpRatio, 1) })
	organHpText.Text = `{hp} / {maxHp}`

	if phase == "Hub" then
		topTitle.Text = `CLASS HUB  ·  {organName}`
		enemyBadge.Visible = false
		organBarBg.Visible = false
		topPill.Size = UDim2.fromOffset(520, 38)
		hubHint.Text = `{classLabel}  ·  Step on Class / Stage / Deploy / Lab pads`
	elseif phase == "Testing" then
		topTitle.Text = `TESTING LAB  ·  [TAB / B] MENU`
		enemyBadge.Visible = false
		organBarBg.Visible = false
		topPill.Size = UDim2.fromOffset(520, 38)
	elseif phase == "Adaptation" then
		topTitle.Text = `ADAPTATION  ·  WAVE {wave}/{total}`
		enemyBadge.Visible = true
		enemyBadge.Text = `{timer}s`
		enemyBadge.BackgroundColor3 = C.Gold
		organBarBg.Visible = true
		topPill.Size = UDim2.fromOffset(520, 58)
		adaptSub.Text = `{timer}s remaining  ·  Select 1 of 3`
	else
		topTitle.Text = `{organName}  ·  WAVE {wave}/{total}`
		enemyBadge.Visible = true
		enemyBadge.Text = `{activeE + remSpawns} LEFT`
		enemyBadge.BackgroundColor3 = C.Danger
		organBarBg.Visible = true
		topPill.Size = UDim2.fromOffset(520, 58)
	end

	local modeId = tostring(player:GetAttribute("AmmoMode") or "Phagocyte")
	local mode = Classes.getMode(classId, modeId)
	if mode then
		local mc = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		vmChamber.Color = mc
		local cCh = vmChambers[classId]
		if cCh then
			cCh.Color = mc
		end
		ammoBarFill.BackgroundColor3 = mc
		ammoStroke.Color = mc
		ammoStroke.Transparency = 0.45
	end
	classChip.Text = if classDef and classDef.apoptosisDrain > 0
		then `{classLabel}  ·  DRAINING`
		else classLabel
	classChip.TextColor3 = if classDef and classDef.apoptosisDrain > 0 then C.Gold else C.Muted
	if classDef and classDef.ability then
		abilityName.Text = string.upper(classDef.ability.name)
	end
	rebuildHotbar(classId, modeId)

	local ammo = (player:GetAttribute("Ammo") or 0) :: number
	local maxAmmo = math.max(1, (player:GetAttribute("MaxAmmo") or 1) :: number)
	local reloading = player:GetAttribute("Reloading") == true
	ammoBig.Text = if reloading then "RLD" else tostring(ammo)
	ammoBig.TextColor3 = if reloading
		then C.Gold
		elseif ammo <= math.ceil(maxAmmo * 0.25) then C.Danger
		else C.Text
	ammoRes.Text = `/ {maxAmmo}`
	if not reloading then
		UiStyle.tween(
			ammoBarFill,
			UiStyle.FAST_TWEEN,
			{ Size = UDim2.fromScale(ammo / maxAmmo, 1) }
		)
	end
	topStroke.Color = if hpRatio < 0.3 then C.Danger else C.Stroke
	topStroke.Transparency = if hpRatio < 0.3 then 0.2 else 0.72

	if phase == "Testing" and labFrame.Visible then
		rebuildLabList()
	end
end

local hitmarkerUntil = 0
local muzzleFlashUntil = 0
local recoilOffset = 0
local localFireCooldown = 0
local adsAlpha = 0
local sprintAlpha = 0
local reloadStartedAt = 0

feedbackRemote.OnClientEvent:Connect(function(kind: string)
	hitmarkerUntil = time() + 0.14
	hitmarker.Visible = true
	if kind == "weakpoint_kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 36
		playSfx(sfxWeak, 0.26)
		task.delay(0.05, function()
			playSfx(sfxKill, 0.34)
		end)
	elseif kind == "kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 32
		playSfx(sfxKill, 0.36)
	elseif kind == "weakpoint" then
		hitmarker.TextColor3 = C.Gold
		hitmarker.TextSize = 34
		playSfx(sfxWeak, 0.34)
	elseif kind == "heal" then
		hitmarker.TextColor3 = C.Health
		hitmarker.TextSize = 28
		playSfx(sfxHit, 0.38)
	else
		hitmarker.TextColor3 = Color3.new(1, 1, 1)
		hitmarker.TextSize = 26
		playSfx(sfxHit, 0.40)
	end
end)

local function selectSlot(idx: number)
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local modeId = Classes.getModeBySlot(classId, idx)
	if modeId then
		switchRemote:FireServer(modeId)
	end
end

slot1Action.Pressed:Connect(function()
	selectSlot(1)
end)
slot2Action.Pressed:Connect(function()
	selectSlot(2)
end)
slot3Action.Pressed:Connect(function()
	selectSlot(3)
end)
padPrevAction.Pressed:Connect(function()
	switchRemote:FireServer(-1)
end)
padNextAction.Pressed:Connect(function()
	switchRemote:FireServer(1)
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if processed or isModalOpen() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local dir = if input.Position.Z > 0 then -1 else 1
		switchRemote:FireServer(dir)
	end
end)
reloadAction.Pressed:Connect(function()
	reloadRemote:FireServer()
end)
abilityAction.Pressed:Connect(function()
	if not isModalOpen() then
		local cf = camera.CFrame
		abilityRemote:FireServer(cf.Position, cf.LookVector)
	end
end)
labMenuAction.Pressed:Connect(function()
	if Workspace:GetAttribute("Phase") == "Testing" then
		labFrame.Visible = not labFrame.Visible
		if labFrame.Visible then
			rebuildLabList()
		end
		syncCameraLock()
	end
end)

player:GetAttributeChangedSignal("Reloading"):Connect(function()
	if player:GetAttribute("Reloading") == true then
		reloadStartedAt = time()
		playSfx(sfxReload)
	end
	refreshHud()
end)

offerRemote.OnClientEvent:Connect(function(picks)
	if not picks or #picks == 0 then
		return
	end
	selectedAdaptId = nil
	for i, btn in cardButtons do
		local item = picks[i]
		if item then
			cardIds[i] = item.id
			local tag, acc = UiStyle.adaptBadge(item.id)
			cardAccents[i] = acc
			btn.Visible = true
			cardBadges[i].Text = tag
			cardBadges[i].BackgroundColor3 = acc
			cardTitles[i].Text = item.name
			cardDescs[i].Text = item.description
		else
			cardIds[i] = nil
			btn.Visible = false
		end
	end
	adaptGroup.GroupTransparency = 1
	adaptGroup.Visible = true
	UiStyle.tween(adaptGroup, UiStyle.POP_TWEEN, { GroupTransparency = 0 })
	updateAdaptHighlight()
	syncCameraLock()
end)

for _, attr in { "ClassId", "AmmoMode", "Ammo", "MaxAmmo", "OwnedAdaptationIds" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		refreshHud()
		if attr == "ClassId" then
			syncCameraLock()
		end
	end)
end
for _, attr in
	{
		"Phase",
		"WaveIndex",
		"OrganHp",
		"AdaptationTimer",
		"OrganName",
		"ActiveEnemies",
		"RemainingSpawns",
	}
do
	Workspace:GetAttributeChangedSignal(attr):Connect(function()
		refreshHud()
		if attr == "Phase" then
			if Workspace:GetAttribute("Phase") ~= "Adaptation" then
				adaptGroup.Visible = false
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
	local inCombat = (phase == "Wave" or phase == "Waiting" or phase == "Testing")
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local classDef = Classes.getClass(classId)
	local mode = Classes.getMode(classId, tostring(player:GetAttribute("AmmoMode") or "Phagocyte"))

	if modalOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and combatLeft.Visible then
		local r = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		playerHpFill.Size = UDim2.fromScale(r, 1)
		playerHpValue.Text = tostring(math.ceil(hum.Health))
		local hpCol = if r > 0.55 then C.Health elseif r > 0.25 then C.Gold else C.Danger
		playerHpFill.BackgroundColor3 = hpCol
		hpStroke.Color = hpCol
		hpStroke.Transparency = if r < 0.3 then 0.1 else 0.5
	end

	-- Update active ability vertical cooldown wipe & border glow.
	if classDef and classDef.ability and combatLeft.Visible then
		local readyAt = (player:GetAttribute("AbilityReadyAt") or 0) :: number
		local rem = math.max(0, readyAt - now)
		local cdMax = math.max(0.1, classDef.ability.cooldown)
		abilityWipe.Size = UDim2.fromScale(1, math.clamp(rem / cdMax, 0, 1))
		if rem <= 0.05 then
			abilityCdText.Text = "READY"
			abilityCdText.TextColor3 = C.Gold
			abilityStroke.Color = C.Gold
			abilityStroke.Transparency = 0.2
		else
			abilityCdText.Text = string.format("%.1fs", rem)
			abilityCdText.TextColor3 = C.Muted
			abilityStroke.Color = C.Stroke
			abilityStroke.Transparency = 0.72
		end
	end

	-- Reload sweep bar animation.
	if player:GetAttribute("Reloading") == true and mode then
		local frac = math.clamp((now - reloadStartedAt) / math.max(0.1, mode.reloadTime), 0, 1)
		ammoBarFill.Size = UDim2.fromScale(frac, 1)
	end

	local aiming = inCombat and not modalOpen and adsAction:GetState() == true
	local sprinting = inCombat
		and not modalOpen
		and not aiming
		and sprintAction:GetState() == true
		and hum ~= nil
		and hum.MoveDirection.Magnitude > 0.1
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

	-- Clear ADS sightline: weapon sits comfortably below the crosshair with zero view blockage.
	local cf = camera.CFrame
	local hipPos = Vector3.new(0.82, -0.68, -1.65)
	local adsPos = Vector3.new(0.0, -0.84, -1.75)
	local sprintTilt = sprintAlpha * 0.28
	local vmOffset = hipPos:Lerp(adsPos, adsAlpha)
		+ Vector3.new(sprintAlpha * 0.14, -sprintAlpha * 0.08, recoilOffset)
	local vmCf = cf
		* CFrame.new(vmOffset)
		* CFrame.Angles(recoilOffset * 0.55 - sprintTilt * 0.3, sprintTilt, -sprintTilt * 0.4)

	local activeVm = vmModels[classId]
	if activeVm then
		activeVm:PivotTo(vmCf * CFrame.Angles(0, math.rad(180), 0))
	else
		vmReceiver.CFrame = vmCf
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
		recoilOffset = math.min(0.24, recoilOffset + mode.recoilKick)
		camera.CFrame = cf * CFrame.Angles(mode.recoilPitch * (1 - adsAlpha * 0.35), 0, 0)
		playSfx(sfxShoot)
		fireRemote:FireServer(cf.Position, cf.LookVector)
	end
end)
