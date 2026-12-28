--!strict

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Remove Roblox's default top-right health bar (replaced by hand-drawn Cell Integrity sprite).
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Classes = require(Shared:WaitForChild("Classes"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local GunFeel = require(script.Parent:WaitForChild("GunFeel"))
local FxKit = require(script.Parent:WaitForChild("FxKit"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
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
local openMenuRemote = Remotes.waitFor("OpenHubMenu")
local selectClassRemote = Remotes.waitFor("SelectClass")
local organHitRemote = Remotes.waitFor("OrganHit")

-- Modern Input Action System.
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
local dashAction =
	makeAction("Dash", Enum.InputActionType.Bool, { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 })
local slideAction = makeAction(
	"Slide",
	Enum.InputActionType.Bool,
	{ Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB }
)
local jumpAction =
	makeAction("Jump", Enum.InputActionType.Bool, { Enum.KeyCode.Space, Enum.KeyCode.ButtonA })
local reloadAction =
	makeAction("Reload", Enum.InputActionType.Bool, { Enum.KeyCode.R, Enum.KeyCode.ButtonX })
local abilityAction =
	makeAction("Ability", Enum.InputActionType.Bool, { Enum.KeyCode.F, Enum.KeyCode.ButtonY })
local slot1Action = makeAction("Slot1", Enum.InputActionType.Bool, { Enum.KeyCode.One })
local slot2Action = makeAction("Slot2", Enum.InputActionType.Bool, { Enum.KeyCode.Two })
local slot3Action = makeAction("Slot3", Enum.InputActionType.Bool, { Enum.KeyCode.Three })
local inspectAdaptAction = makeAction("InspectAdapt", Enum.InputActionType.Bool, { Enum.KeyCode.V })
local padPrevAction = makeAction("PadPrev", Enum.InputActionType.Bool, { Enum.KeyCode.ButtonL1 })
local padNextAction = makeAction("PadNext", Enum.InputActionType.Bool, { Enum.KeyCode.ButtonR1 })
local labMenuAction =
	makeAction("LabMenu", Enum.InputActionType.Bool, { Enum.KeyCode.G, Enum.KeyCode.B })

local Assets = ReplicatedStorage:FindFirstChild("Assets")
local vmModels: { [string]: Model } = {}
local vmChambers: { [string]: BasePart } = {}
-- Barrel tips, measured on the models. Measure again if a gun is resculpted or rescaled.
local MUZZLES: { [string]: Vector3 } = {
	Macrophage = Vector3.new(0, 0.03, -1.35),
	Neutrophil = Vector3.new(0, -0.08, -0.87),
	BCell = Vector3.new(0, 0.52, -1.66),
	NKT = Vector3.new(0, 0.54, -1.37),
	macrophage_mortar = Vector3.new(0, 0.09, -1.26),
	neutrophil_spray = Vector3.new(0, -0.01, -0.86),
	bcell_repeater = Vector3.new(0, 0.61, -1.29),
	nkt_double = Vector3.new(0, 0.55, -1.18),
}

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
		elseif d:IsA("SurfaceAppearance") then
			d.Color = Color3.fromRGB(205, 198, 200) -- bone burns out to white this close to the camera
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
loadViewModel("BCell", "BCellSniperModel")
loadViewModel("NKT", "NktShotgunModel")
loadViewModel("macrophage_mortar", "MacrophageMortarModel")
loadViewModel("neutrophil_spray", "NeutrophilSprayModel")
loadViewModel("bcell_repeater", "BCellRepeaterModel")
loadViewModel("nkt_double", "NktDoubleModel")

-- What the player holds: the level 9 gun, or the class's usual one.
local function gunNow(): string
	local gun = tostring(player:GetAttribute("Gun"))
	return if vmModels[gun] then gun else tostring(player:GetAttribute("ClassId") or "Macrophage")
end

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
local muzzleLight = Instance.new("PointLight")
muzzleLight.Color = vmMuzzleFlash.Color
muzzleLight.Brightness = 3
muzzleLight.Range = 14
muzzleLight.Enabled = false
muzzleLight.Parent = vmMuzzleFlash
local muzzleSplat = FxKit.splatEmitter(vmMuzzleFlash.Color, 1.1)
muzzleSplat.Lifetime = NumberRange.new(0.06)
muzzleSplat.Speed = NumberRange.new(0)
muzzleSplat.LockedToPart = true
muzzleSplat.LightInfluence = 0
muzzleSplat.Parent = vmMuzzleFlash
fallbackVm.Parent = camera

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ImmuneHud"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = player:WaitForChild("PlayerGui")
UiStyle.fitToScreen(screenGui, Vector2.new(1000, 530))

local modalBlur = Instance.new("BlurEffect")
modalBlur.Name = "ImmuneModalBlur"
modalBlur.Size = 0
modalBlur.Enabled = true
modalBlur.Parent = Lighting

local modalUnlock = Instance.new("TextButton")
modalUnlock.Name = "ModalCursorUnlock"
modalUnlock.Size = UDim2.fromScale(1, 1)
modalUnlock.BackgroundColor3 = Color3.fromRGB(16, 8, 12)
modalUnlock.BackgroundTransparency = 0.50
modalUnlock.Text = ""
modalUnlock.Modal = true
modalUnlock.Visible = false
modalUnlock.ZIndex = 1
modalUnlock.Parent = screenGui

-- TOP CENTER: Inked-organic wave & organ capsule pill.
local topPill, topStroke =
	UiStyle.glassPanel(screenGui, UDim2.fromOffset(520, 58), UDim2.new(0.5, -260, 0, 18), 16, nil)
topPill.Name = "TopPill"
UiStyle.addDroplets(topPill, 2)

local topTitle = Instance.new("TextLabel")
topTitle.Size = UDim2.new(1, -148, 0, 22)
topTitle.Position = UDim2.fromOffset(18, 7)
topTitle.BackgroundTransparency = 1
topTitle.TextColor3 = C.Text
topTitle.Font = UiStyle.FONT_TITLE
topTitle.TextSize = 15
topTitle.TextXAlignment = Enum.TextXAlignment.Left
topTitle.Text = ""
topTitle.Parent = topPill

local enemyBadge = Instance.new("TextLabel")
enemyBadge.Size = UDim2.fromOffset(108, 20)
enemyBadge.Position = UDim2.new(1, -124, 0, 8)
enemyBadge.BackgroundColor3 = C.Danger
enemyBadge.BackgroundTransparency = 0.14
enemyBadge.TextColor3 = C.Text
enemyBadge.Font = UiStyle.FONT_TITLE
enemyBadge.TextSize = 11
enemyBadge.Text = "0 LEFT"
enemyBadge.Parent = topPill
UiStyle.corner(enemyBadge, 10)
UiStyle.stroke(enemyBadge, C.Ink, 1.2, 0.25)

local organBarBg = Instance.new("Frame")
organBarBg.Size = UDim2.new(1, -36, 0, 11)
organBarBg.Position = UDim2.fromOffset(18, 36)
organBarBg.BackgroundColor3 = Color3.fromRGB(36, 18, 24)
organBarBg.BorderSizePixel = 0
organBarBg.Parent = topPill
UiStyle.corner(organBarBg, 6)
UiStyle.stroke(organBarBg, C.Ink, 1, 0.4)

local organBarFill = Instance.new("Frame")
organBarFill.Size = UDim2.fromScale(1, 1)
organBarFill.BackgroundColor3 = Color3.fromRGB(224, 64, 92)
organBarFill.BorderSizePixel = 0
organBarFill.Parent = organBarBg
UiStyle.corner(organBarFill, 6)
local organGrad = Instance.new("UIGradient")
organGrad.Color = ColorSequence.new(Color3.fromRGB(246, 118, 138), Color3.fromRGB(168, 38, 62))
organGrad.Parent = organBarFill

local organHpText = Instance.new("TextLabel")
organHpText.Size = UDim2.new(1, 0, 1, 0)
organHpText.BackgroundTransparency = 1
organHpText.TextColor3 = C.Text
organHpText.Font = UiStyle.FONT_TITLE
organHpText.TextSize = 9
organHpText.Text = ""
organHpText.Parent = organBarBg

-- RALLYING LIGANDS buff indicator chip directly under top pill.
local rallyChip = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(220, 24),
	UDim2.new(0.5, -110, 0, 82),
	12,
	C.Gold
)
rallyChip.Visible = false
local rallyText = Instance.new("TextLabel")
rallyText.Size = UDim2.fromScale(1, 1)
rallyText.BackgroundTransparency = 1
rallyText.TextColor3 = C.Gold
rallyText.Font = UiStyle.FONT_TITLE
rallyText.TextSize = 11
rallyText.Text = "RALLYING LIGANDS · 6.0s"
rallyText.Parent = rallyChip

local SharedStages = require(Shared:WaitForChild("Stages"))
local SharedWaves = require(Shared:WaitForChild("WaveState"))

-- BOTTOM LEFT: Borderless, numberless, barless floating "Cell Integrity:" sprite + [F] Ability.
local combatLeft = Instance.new("Frame")
combatLeft.Name = "Vitals"
combatLeft.Size = UDim2.fromOffset(316, 176)
combatLeft.Position = UDim2.new(0, 22, 1, -188)
combatLeft.BackgroundTransparency = 1
combatLeft.Visible = false
combatLeft.Parent = screenGui

local integrityTitle = Instance.new("TextLabel")
integrityTitle.Size = UDim2.fromOffset(118, 20)
integrityTitle.Position = UDim2.fromOffset(5, 26)
integrityTitle.BackgroundTransparency = 1
integrityTitle.TextColor3 = C.Text
integrityTitle.TextStrokeColor3 = C.Ink
integrityTitle.TextStrokeTransparency = 0.25
integrityTitle.Font = UiStyle.FONT_TITLE
integrityTitle.TextSize = 14
integrityTitle.Text = "Cell Integrity:"
integrityTitle.Parent = combatLeft

local cellIcon = Instance.new("ImageLabel")
cellIcon.AnchorPoint = Vector2.new(0.5, 0.5)
cellIcon.Position = UDim2.fromOffset(64, 108)
cellIcon.BackgroundTransparency = 1
cellIcon.ScaleType = Enum.ScaleType.Stretch
cellIcon.Image = UiStyle.CELL_HEALTHY_IMAGE
cellIcon.Parent = combatLeft

-- Hand-drawn organic sphincter ability indicator (abilityready.png / abilitydown.png).
local abilityCard = Instance.new("Frame")
abilityCard.Name = "AbilityCard"
abilityCard.Size = UDim2.fromOffset(156, 156)
abilityCard.Position = UDim2.fromOffset(134, 14)
abilityCard.BackgroundTransparency = 1
abilityCard.Parent = combatLeft

local abilityImg = Instance.new("ImageLabel")
abilityImg.Size = UDim2.fromScale(1, 1)
abilityImg.AnchorPoint = Vector2.new(0.5, 0.5)
abilityImg.Position = UDim2.fromScale(0.5, 0.5)
abilityImg.BackgroundTransparency = 1
abilityImg.ScaleType = Enum.ScaleType.Stretch
abilityImg.Image = UiStyle.ABILITY_READY_IMAGE
abilityImg.Parent = abilityCard

local abilityKey = Instance.new("TextLabel")
abilityKey.Name = "Key"
abilityKey.Size = UDim2.fromOffset(26, 22)
abilityKey.AnchorPoint = Vector2.new(0.5, 0.5)
abilityKey.Position = UDim2.fromScale(0.45, 0.14)
abilityKey.BackgroundColor3 = C.Gold
abilityKey.TextColor3 = C.Ink
abilityKey.Font = UiStyle.FONT_TITLE
abilityKey.TextSize = 13
abilityKey.Text = "F"
abilityKey.ZIndex = 2
abilityKey.Parent = abilityCard
UiStyle.corner(abilityKey, 7)

local abilityName = Instance.new("TextLabel")
abilityName.Name = "AbilityName"
abilityName.Size = UDim2.new(1, 12, 0, 16)
abilityName.AnchorPoint = Vector2.new(0.5, 0)
abilityName.Position = UDim2.new(0.45, 0, 1, -18)
abilityName.BackgroundTransparency = 1
abilityName.TextColor3 = C.Text
abilityName.TextStrokeColor3 = C.Ink
abilityName.TextStrokeTransparency = 0.2
abilityName.Font = UiStyle.FONT_TITLE
abilityName.TextSize = 11
abilityName.Text = "ABILITY"
abilityName.ZIndex = 2
abilityName.Parent = abilityCard

local abilityCdText = Instance.new("TextLabel")
abilityCdText.Size = UDim2.fromOffset(68, 26)
abilityCdText.AnchorPoint = Vector2.new(0.5, 0.5)
abilityCdText.Position = UDim2.fromScale(0.45, 0.48)
abilityCdText.BackgroundTransparency = 1
abilityCdText.TextColor3 = C.Gold
abilityCdText.TextStrokeColor3 = C.Ink
abilityCdText.TextStrokeTransparency = 0.1
abilityCdText.Font = UiStyle.FONT_TITLE
abilityCdText.TextSize = 20
abilityCdText.Text = ""
abilityCdText.ZIndex = 2
abilityCdText.Parent = abilityCard

-- BOTTOM CENTER: Custom inked-organic hotbar slots using hud.png & hudselection.png!
local hotbarFrame = Instance.new("Frame")
hotbarFrame.Name = "WeaponHotbar"
hotbarFrame.BackgroundTransparency = 1
hotbarFrame.Visible = false
hotbarFrame.Parent = screenGui

local keyStrip = Instance.new("TextLabel")
keyStrip.Size = UDim2.fromOffset(560, 18)
keyStrip.Position = UDim2.new(0.5, -280, 1, -22)
keyStrip.BackgroundTransparency = 1
keyStrip.TextColor3 = C.Muted
keyStrip.Font = UiStyle.FONT_TITLE
keyStrip.TextSize = 11
keyStrip.Text = "1-3/WHEEL: AMMO  ·  RMB: ADS  ·  SHIFT: DASH  ·  C/CTRL: SLIDE  ·  R: RELOAD"
keyStrip.Visible = false
keyStrip.Parent = screenGui

-- LEFT SIDEBAR: Selected adaptations tracker (auto-hides when empty, in Hub, modals, or death).
local adaptSidebar = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(214, 34),
	UDim2.new(0, 20, 0, 108),
	14,
	C.FleshBorder
)
adaptSidebar.Name = "AdaptSidebar"
adaptSidebar.Visible = false
local sidebarHeader = Instance.new("TextLabel")
sidebarHeader.Size = UDim2.new(1, -20, 0, 18)
sidebarHeader.Position = UDim2.fromOffset(12, 7)
sidebarHeader.BackgroundTransparency = 1
sidebarHeader.TextColor3 = C.Gold
sidebarHeader.Font = UiStyle.FONT_TITLE
sidebarHeader.TextSize = 10
sidebarHeader.TextXAlignment = Enum.TextXAlignment.Left
sidebarHeader.Text = `ADAPTATIONS{UiStyle.keyHint("  [V]")}`
sidebarHeader.Parent = adaptSidebar

-- Owned adaptations inspector modal (open via [V] during shift wait or combat).
local ownedModal = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(560, 400),
	UDim2.new(0.5, -280, 0.5, -200),
	18,
	C.Gold
)
ownedModal.Visible = false
ownedModal.ZIndex = 9
UiStyle.addDroplets(ownedModal, 9)
local omTitle = Instance.new("TextLabel")
omTitle.Size = UDim2.new(1, -130, 0, 28)
omTitle.Position = UDim2.fromOffset(20, 14)
omTitle.BackgroundTransparency = 1
omTitle.TextColor3 = C.Gold
omTitle.Font = UiStyle.FONT_TITLE
omTitle.TextSize = 20
omTitle.TextXAlignment = Enum.TextXAlignment.Left
omTitle.Text = "ACTIVE ADAPTATIONS"
omTitle.ZIndex = 10
omTitle.Parent = ownedModal
local omClose = Instance.new("TextButton")
omClose.Size = UDim2.fromOffset(110, 38)
omClose.Position = UDim2.new(1, -122, 0, 8)
omClose.BackgroundColor3 = C.FleshShadow
omClose.TextColor3 = C.Text
omClose.Font = UiStyle.FONT_TITLE
omClose.TextSize = 11
omClose.Text = `{UiStyle.keyHint("[V] ")}CLOSE`
omClose.Modal = true
omClose.ZIndex = 10
omClose.Parent = ownedModal
UiStyle.corner(omClose, 8)
local omScroll = Instance.new("ScrollingFrame")
omScroll.Size = UDim2.new(1, -32, 1, -64)
omScroll.Position = UDim2.fromOffset(16, 50)
omScroll.BackgroundTransparency = 1
omScroll.ScrollBarThickness = 5
omScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
omScroll.CanvasSize = UDim2.fromOffset(0, 0)
omScroll.ZIndex = 10
omScroll.Parent = ownedModal
local omLayout = Instance.new("UIListLayout")
omLayout.Padding = UDim.new(0, 6)
omLayout.Parent = omScroll
local sidebarList = Instance.new("Frame")
sidebarList.Size = UDim2.new(1, -16, 1, -30)
sidebarList.Position = UDim2.fromOffset(8, 26)
sidebarList.BackgroundTransparency = 1
sidebarList.Parent = adaptSidebar
local sidebarLayout = Instance.new("UIListLayout")
sidebarLayout.SortOrder = Enum.SortOrder.LayoutOrder
sidebarLayout.Padding = UDim.new(0, 4)
sidebarLayout.Parent = sidebarList

local hotbarSlots: { GuiButton } = {}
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
	local slotW = 104
	local gap = 10
	local totalW = count * slotW + math.max(0, count - 1) * gap
	hotbarFrame.Size = UDim2.fromOffset(totalW, 108)
	hotbarFrame.Position = UDim2.new(0.5, -totalW / 2, 1, -124)

	for i, modeId in def.modeOrder do
		local mode =
			Classes.getMode(classId, modeId, player:GetAttribute("Gun")) :: Classes.AmmoMode
		local isActive = (modeId == activeModeId)
		local accent = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		local sz = if isActive then 104 else 90
		local slot = Instance.new("TextButton")
		slot.Text = ""
		slot.Activated:Connect(function()
			switchRemote:FireServer(modeId)
		end)
		slot.Size = UDim2.fromOffset(sz, sz)
		slot.Position = UDim2.fromOffset(
			(i - 1) * (slotW + gap) + (if isActive then 0 else 7),
			if isActive then 0 else 10
		)
		slot.BackgroundTransparency = 1
		slot.Parent = hotbarFrame

		-- Dark translucent plum interior backing inside the fleshy cutout for high text contrast.
		local back = Instance.new("Frame")
		back.Size = UDim2.new(0.76, 0, 0.76, 0)
		back.AnchorPoint = Vector2.new(0.5, 0.5)
		back.Position = UDim2.fromScale(0.5, 0.5)
		back.BackgroundColor3 = if isActive then Color3.fromRGB(36, 20, 28) else C.Glass
		back.BackgroundTransparency = if isActive then 0.10 else 0.24
		back.BorderSizePixel = 0
		back.ZIndex = 1
		back.Parent = slot
		UiStyle.corner(back, 10)
		if isActive then
			UiStyle.stroke(back, accent, 2, 0.18)
		end

		-- User's custom inked-organic frame (hud.png / hudselection.png with tendrils!).
		local frameImg = Instance.new("ImageLabel")
		frameImg.Name = "Flesh"
		frameImg.AnchorPoint = Vector2.new(0.5, 0.5)
		frameImg.Position = UDim2.fromScale(0.5, 0.5)
		frameImg.Size = UDim2.fromScale(0.96, 1)
		frameImg.BackgroundTransparency = 1
		frameImg.ScaleType = Enum.ScaleType.Stretch
		frameImg.Image = if isActive
			then UiStyle.HUD_SLOT_SELECTED_IMAGE
			else UiStyle.HUD_SLOT_IMAGE
		frameImg.ZIndex = 2
		frameImg.Parent = slot

		local keyPill = Instance.new("TextLabel")
		keyPill.Size = UDim2.fromOffset(20, 17)
		keyPill.AnchorPoint = Vector2.new(0.5, 0)
		keyPill.Position = UDim2.new(0.5, 0, 0.20, 0)
		keyPill.BackgroundColor3 = if isActive then accent else Color3.fromRGB(48, 28, 36)
		keyPill.TextColor3 = if isActive then C.Ink else C.Text
		keyPill.Font = UiStyle.FONT_TITLE
		keyPill.TextSize = 10
		keyPill.Text = tostring(i)
		keyPill.ZIndex = 3
		keyPill.Parent = slot
		UiStyle.corner(keyPill, 6)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.72, 0, 0, 24)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.fromScale(0.5, 0.58)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = if isActive then C.Text else C.Muted
		lbl.Font = UiStyle.FONT_TITLE
		lbl.TextSize = if isActive then 11 else 10
		lbl.TextWrapped = true
		lbl.Text = string.upper(mode.label)
		lbl.ZIndex = 3
		lbl.Parent = slot

		table.insert(hotbarSlots, slot)
	end
end

-- BOTTOM RIGHT: Hand-drawn cartridge belt (zero numbers, zero "ammo" text).
local AMMO_W, AMMO_H = 148, 270
local AMMO_BOTTOM_Y = math.round(AMMO_H * 0.7617)
local AMMO_TOP_FRACS =
	{ 0.7076, 0.6643, 0.6264, 0.5830, 0.5415, 0.4910, 0.4440, 0.3935, 0.3448, 0.2798, 0.2166 }

local ammoCard = Instance.new("Frame")
ammoCard.Name = "AmmoBeltHud"
ammoCard.Size = UDim2.fromOffset(AMMO_W, AMMO_H)
ammoCard.Position = UDim2.new(1, -100, 1, -248)
ammoCard.BackgroundTransparency = 1
ammoCard.Visible = false
ammoCard.Parent = screenGui

local ammoSwell = Instance.new("UIScale")
ammoSwell.Parent = ammoCard

local ammoBeltImg = Instance.new("ImageLabel")
ammoBeltImg.Size = UDim2.fromScale(1, 1)
ammoBeltImg.BackgroundTransparency = 1
ammoBeltImg.ScaleType = Enum.ScaleType.Stretch
ammoBeltImg.Image = UiStyle.AMMO_EMPTY_IMAGE
ammoBeltImg.ZIndex = 1
ammoBeltImg.Parent = ammoCard

local ammoBulletsClip = Instance.new("Frame")
ammoBulletsClip.Name = "BulletsClip"
ammoBulletsClip.AnchorPoint = Vector2.new(0, 1)
ammoBulletsClip.Position = UDim2.fromOffset(0, AMMO_BOTTOM_Y)
ammoBulletsClip.Size = UDim2.fromOffset(AMMO_W, AMMO_BOTTOM_Y - math.round(AMMO_H * 0.2166))
ammoBulletsClip.BackgroundTransparency = 1
ammoBulletsClip.ClipsDescendants = true
ammoBulletsClip.ZIndex = 2
ammoBulletsClip.Parent = ammoCard

local ammoBulletsImg = Instance.new("ImageLabel")
ammoBulletsImg.Size = UDim2.fromOffset(AMMO_W, AMMO_H)
ammoBulletsImg.Position = UDim2.fromOffset(0, -math.round(AMMO_H * 0.2166))
ammoBulletsImg.BackgroundTransparency = 1
ammoBulletsImg.ScaleType = Enum.ScaleType.Stretch
ammoBulletsImg.Image = UiStyle.AMMO_BULLETS_IMAGE
ammoBulletsImg.ZIndex = 2
ammoBulletsImg.Parent = ammoBulletsClip

local lastShownBullets = -1
local function setAmmoBulletsVisible(count: number)
	local n = math.clamp(count, 0, #AMMO_TOP_FRACS)
	if n == lastShownBullets then
		return
	end
	lastShownBullets = n
	local topY = if n == 0 then AMMO_BOTTOM_Y else math.round(AMMO_H * AMMO_TOP_FRACS[n])
	ammoBulletsClip.Size = UDim2.fromOffset(AMMO_W, math.max(0, AMMO_BOTTOM_Y - topY))
	ammoBulletsImg.Position = UDim2.fromOffset(0, -topY)
end

local crosshairDot = Instance.new("Frame")
crosshairDot.Name = "Crosshair"
crosshairDot.Size = UDim2.fromOffset(4, 4)
crosshairDot.AnchorPoint = Vector2.new(0.5, 0.5)
crosshairDot.Position = UDim2.fromScale(0.5, 0.5)
crosshairDot.BackgroundColor3 = C.Text
crosshairDot.BorderSizePixel = 0
crosshairDot.Parent = screenGui

-- Minimalist B-Cell optical sniper reticle overlay shown while zoomed in ADS.
local sniperScope = Instance.new("Frame")
sniperScope.Name = "BCellScope"
sniperScope.Size = UDim2.fromOffset(300, 300)
sniperScope.AnchorPoint = Vector2.new(0.5, 0.5)
sniperScope.Position = UDim2.fromScale(0.5, 0.5)
sniperScope.BackgroundTransparency = 1
sniperScope.Visible = false
sniperScope.Parent = screenGui
UiStyle.corner(sniperScope, 150)
UiStyle.stroke(sniperScope, C.Accent, 2.5, 0.18)
local scopeH = Instance.new("Frame")
scopeH.Size = UDim2.new(1, 0, 0, 1)
scopeH.Position = UDim2.fromScale(0, 0.5)
scopeH.BackgroundColor3 = C.Accent
scopeH.BackgroundTransparency = 0.35
scopeH.BorderSizePixel = 0
scopeH.Parent = sniperScope
local scopeV = Instance.new("Frame")
scopeV.Size = UDim2.new(0, 1, 1, 0)
scopeV.Position = UDim2.fromScale(0.5, 0)
scopeV.BackgroundColor3 = C.Accent
scopeV.BackgroundTransparency = 0.35
scopeV.BorderSizePixel = 0
scopeV.Parent = sniperScope
UiStyle.corner(crosshairDot, 2)
GunFeel.addDashPips(crosshairDot)
UiStyle.stroke(crosshairDot, C.Ink, 1, 0.35)

local hitmarker = Instance.new("TextLabel")
hitmarker.Size = UDim2.fromOffset(44, 44)
hitmarker.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarker.Position = UDim2.fromScale(0.5, 0.5)
hitmarker.BackgroundTransparency = 1
hitmarker.TextColor3 = C.Gold
hitmarker.Font = UiStyle.FONT_TITLE
hitmarker.TextSize = 26
hitmarker.Text = "×"
hitmarker.Visible = false
hitmarker.Parent = screenGui

-- ADAPTATION PICKER: inked-organic tarot cards.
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
adaptHeader.BackgroundTransparency = 1
adaptHeader.TextColor3 = C.Text
adaptHeader.Font = UiStyle.FONT_TITLE
adaptHeader.TextSize = 24
adaptHeader.Text = "SELECT AN ADAPTATION"
adaptHeader.Parent = adaptGroup

local adaptSub = Instance.new("TextLabel")
adaptSub.Size = UDim2.new(1, 0, 0, 20)
adaptSub.Position = UDim2.fromOffset(0, 30)
adaptSub.BackgroundTransparency = 1
adaptSub.TextColor3 = C.Gold
adaptSub.Font = UiStyle.FONT_TITLE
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
confirmBtn.Size = UDim2.fromOffset(236, 48)
confirmBtn.AnchorPoint = Vector2.new(0.5, 0)
confirmBtn.Position = UDim2.new(0.5, 0, 1, -54)
confirmBtn.BackgroundColor3 = C.FleshShadow
confirmBtn.TextColor3 = C.Muted
confirmBtn.Font = UiStyle.FONT_TITLE
confirmBtn.TextSize = 16
confirmBtn.Text = "CHOOSE A CARD"
confirmBtn.Active = false
confirmBtn.Modal = true
confirmBtn.Parent = adaptGroup
UiStyle.corner(confirmBtn, 24)
local confirmStroke = UiStyle.stroke(confirmBtn, C.FleshBorder, 2, 0.25)

-- A block, because this script is close to Luau's limit of 200 locals.
do
	local reroll = confirmBtn:Clone()
	reroll.Size = UDim2.fromOffset(150, 48)
	reroll.Position = UDim2.new(1, -92, 1, -54)
	reroll.TextColor3 = C.Gold
	reroll.TextSize = 14
	reroll.Active = true
	reroll.Parent = adaptGroup
	reroll.Activated:Connect(function()
		Remotes.waitFor("RerollAdaptations"):FireServer()
	end)
	local function show()
		local left = (player:GetAttribute("Rerolls") or 0) :: number
		reroll.Visible = left > 0
		reroll.Text = `REROLL · {left}`
	end
	player:GetAttributeChangedSignal("Rerolls"):Connect(show)
	show()
end

local function updateAdaptHighlight()
	for i, btn in cardButtons do
		local isSel = (cardIds[i] ~= nil and cardIds[i] == selectedAdaptId)
		local acc = cardAccents[i] or C.Gold
		UiStyle.tween(btn, UiStyle.FAST_TWEEN, {
			Size = if isSel then UDim2.fromOffset(226, 256) else UDim2.fromOffset(214, 240),
			BackgroundColor3 = if isSel then Color3.fromRGB(48, 22, 32) else C.Glass,
		})
		cardStrokes[i].Color = if isSel then acc else C.FleshBorder
		cardStrokes[i].Thickness = if isSel then 3 else 2
		cardStrokes[i].Transparency = if isSel then 0 else 0.18
	end
	if selectedAdaptId then
		confirmBtn.Active = true
		confirmBtn.BackgroundColor3 = C.Gold
		confirmBtn.TextColor3 = C.Ink
		confirmBtn.Text = "CONFIRM ADAPTATION"
		confirmStroke.Color = C.Gold
		confirmStroke.Transparency = 0
	else
		confirmBtn.Active = false
		confirmBtn.BackgroundColor3 = C.FleshShadow
		confirmBtn.TextColor3 = C.Muted
		confirmBtn.Text = "CHOOSE A CARD"
		confirmStroke.Color = C.FleshBorder
		confirmStroke.Transparency = 0.25
	end
end

for i = 1, 3 do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(214, 240)
	btn.BackgroundColor3 = C.Glass
	btn.BackgroundTransparency = 0.10
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = cardRow
	UiStyle.corner(btn, 16)
	local st = UiStyle.stroke(btn, C.FleshBorder, 2, 0.18)
	UiStyle.sheen(btn)
	UiStyle.addDroplets(btn, 2)

	local badge = Instance.new("TextLabel")
	badge.Size = UDim2.fromOffset(104, 22)
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = UDim2.new(0.5, 0, 0, 18)
	badge.BackgroundColor3 = C.Gold
	badge.TextColor3 = C.Ink
	badge.Font = UiStyle.FONT_TITLE
	badge.TextSize = 10
	badge.Text = "TRAIT"
	badge.Parent = btn
	UiStyle.corner(badge, 11)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -28, 0, 48)
	title.Position = UDim2.fromOffset(14, 54)
	title.BackgroundTransparency = 1
	title.TextColor3 = C.Text
	title.Font = UiStyle.FONT_TITLE
	title.TextSize = 17
	title.TextWrapped = true
	title.Text = ""
	title.Parent = btn

	local desc = Instance.new("TextLabel")
	desc.Size = UDim2.new(1, -30, 0, 96)
	desc.Position = UDim2.fromOffset(15, 108)
	desc.BackgroundTransparency = 1
	desc.TextColor3 = C.Muted
	desc.Font = UiStyle.FONT_BODY
	desc.TextSize = 13
	desc.TextWrapped = true
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.Text = ""
	desc.Parent = btn

	local pickCue = Instance.new("TextLabel")
	pickCue.Size = UDim2.new(1, -20, 0, 18)
	pickCue.Position = UDim2.new(0, 10, 1, -28)
	pickCue.BackgroundTransparency = 1
	pickCue.TextColor3 = C.RoseSheen
	pickCue.Font = UiStyle.FONT_TITLE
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

-- TESTING LAB DRAWER ([TAB / B]).
local labFrame = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(590, 470),
	UDim2.new(0.5, -295, 0.5, -235),
	18,
	C.FleshBorder
)
UiStyle.addDroplets(labFrame, 5)
labFrame.BackgroundTransparency = 0.08
labFrame.Visible = false
labFrame.ZIndex = 4

local labTitle = Instance.new("TextLabel")
labTitle.Size = UDim2.new(1, -120, 0, 28)
labTitle.Position = UDim2.fromOffset(20, 14)
labTitle.BackgroundTransparency = 1
labTitle.TextColor3 = C.Text
labTitle.Font = UiStyle.FONT_TITLE
labTitle.TextSize = 18
labTitle.TextXAlignment = Enum.TextXAlignment.Left
labTitle.Text = "TESTING LAB"
labTitle.ZIndex = 5
labTitle.Parent = labFrame

local labKeyHint = Instance.new("TextButton")
labKeyHint.Size = UDim2.fromOffset(120, 38)
labKeyHint.Position = UDim2.new(1, -132, 0, 8)
labKeyHint.BackgroundColor3 = C.FleshShadow
labKeyHint.TextColor3 = C.Text
labKeyHint.Font = UiStyle.FONT_TITLE
labKeyHint.TextSize = 11
labKeyHint.Text = `{UiStyle.keyHint("[G / B] ")}CLOSE`
labKeyHint.ZIndex = 5
labKeyHint.Parent = labFrame
UiStyle.corner(labKeyHint, 8)

local labClassBtnM = Instance.new("TextButton")
labClassBtnM.Size = UDim2.fromOffset(92, 34)
labClassBtnM.Position = UDim2.fromOffset(18, 52)
labClassBtnM.BackgroundColor3 = Color3.fromRGB(48, 128, 158)
labClassBtnM.TextColor3 = C.Text
labClassBtnM.Font = UiStyle.FONT_TITLE
labClassBtnM.TextSize = 10
labClassBtnM.Text = "MACRO"
labClassBtnM.Modal = true
labClassBtnM.ZIndex = 5
labClassBtnM.Parent = labFrame
UiStyle.corner(labClassBtnM, 10)
labClassBtnM.Activated:Connect(function()
	labClassRemote:FireServer("Macrophage")
end)

local labClassBtnN = Instance.new("TextButton")
labClassBtnN.Size = UDim2.fromOffset(92, 34)
labClassBtnN.Position = UDim2.fromOffset(116, 52)
labClassBtnN.BackgroundColor3 = Color3.fromRGB(168, 106, 36)
labClassBtnN.TextColor3 = C.Text
labClassBtnN.Font = UiStyle.FONT_TITLE
labClassBtnN.TextSize = 10
labClassBtnN.Text = "NEUTRO"
labClassBtnN.ZIndex = 5
labClassBtnN.Parent = labFrame
UiStyle.corner(labClassBtnN, 10)
labClassBtnN.Activated:Connect(function()
	labClassRemote:FireServer("Neutrophil")
end)

local labClassBtnB = Instance.new("TextButton")
labClassBtnB.Size = UDim2.fromOffset(76, 34)
labClassBtnB.Position = UDim2.fromOffset(214, 52)
labClassBtnB.BackgroundColor3 = Color3.fromRGB(58, 108, 188)
labClassBtnB.TextColor3 = C.Text
labClassBtnB.Font = UiStyle.FONT_TITLE
labClassBtnB.TextSize = 10
labClassBtnB.Text = "B-CELL"
labClassBtnB.ZIndex = 5
labClassBtnB.Parent = labFrame
UiStyle.corner(labClassBtnB, 10)
labClassBtnB.Activated:Connect(function()
	labClassRemote:FireServer("BCell")
end)

local labClassBtnK = Instance.new("TextButton")
labClassBtnK.Size = UDim2.fromOffset(72, 34)
labClassBtnK.Position = UDim2.fromOffset(296, 52)
labClassBtnK.BackgroundColor3 = Color3.fromRGB(168, 42, 62)
labClassBtnK.TextColor3 = C.Text
labClassBtnK.Font = UiStyle.FONT_TITLE
labClassBtnK.TextSize = 10
labClassBtnK.Text = "NKT"
labClassBtnK.ZIndex = 5
labClassBtnK.Parent = labFrame
UiStyle.corner(labClassBtnK, 10)
labClassBtnK.Activated:Connect(function()
	labClassRemote:FireServer("NKT")
end)

local labCountBadge = Instance.new("TextLabel")
labCountBadge.Size = UDim2.fromOffset(194, 34)
labCountBadge.Position = UDim2.fromOffset(376, 52)
labCountBadge.BackgroundColor3 = C.FleshShadow
labCountBadge.TextColor3 = C.Gold
labCountBadge.Font = UiStyle.FONT_TITLE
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
	sb.BackgroundColor3 = C.FleshShadow
	sb.TextColor3 = C.Text
	sb.Font = UiStyle.FONT_TITLE
	sb.TextSize = 10
	sb.Text = sp.label
	sb.ZIndex = 5
	sb.Parent = spawnRow
	UiStyle.corner(sb, 8)
	UiStyle.stroke(sb, C.RoseSheen, 1.2, 0.35)
	sb.Activated:Connect(function()
		labDummyRemote:FireServer(sp.id)
	end)
end

local labScroll = Instance.new("ScrollingFrame")
labScroll.Size = UDim2.new(1, -40, 1, -198)
labScroll.Position = UDim2.fromOffset(20, 138)
labScroll.BackgroundColor3 = Color3.fromRGB(16, 10, 14)
labScroll.BackgroundTransparency = 0.2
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
labHubBtn.BackgroundColor3 = C.FleshBorder
labHubBtn.TextColor3 = C.Text
labHubBtn.Font = UiStyle.FONT_TITLE
labHubBtn.TextSize = 14
labHubBtn.Text = "RETURN TO LOBBY"
labHubBtn.ZIndex = 5
labHubBtn.Parent = labFrame
UiStyle.corner(labHubBtn, 19)
UiStyle.stroke(labHubBtn, C.Ink, 1.5, 0.2)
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
		local tag, tagColor = UiStyle.strengthBadge(item.strength)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -18, 0, 42)
		b.Position = UDim2.fromOffset(8, (i - 1) * 48 + 6)
		b.BackgroundColor3 = if has then Color3.fromRGB(36, 72, 48) else Color3.fromRGB(32, 18, 24)
		b.TextColor3 = C.Text
		b.Font = UiStyle.FONT_TITLE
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
			if has then 1.8 else 1.2,
			if has then 0.15 else 0.55
		)
		b.Activated:Connect(function()
			labToggleRemote:FireServer(item.id)
		end)
		b:SetAttribute("TraitTag", tag)
	end
end

do
	local perksBtn = labKeyHint:Clone()
	perksBtn.Position = UDim2.new(1, -262, 0, 8)
	perksBtn.Text = "PERKS"
	perksBtn.TextColor3 = C.Gold
	perksBtn.Parent = labFrame
	perksBtn.Activated:Connect(function()
		labFrame.Visible = false
		player:SetAttribute("LoadoutOpen", player:GetAttribute("ClassId"))
	end)
end

-- VICTORY / FATALITY REPORT CARD (biological medical framing).
local endCard, endStroke = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(490, 214),
	UDim2.new(0.5, -245, 0.5, -107),
	18,
	C.Gold
)
UiStyle.addDroplets(endCard, 5)
endCard.Visible = false
endCard.ZIndex = 4

local endTitle = Instance.new("TextLabel")
endTitle.Size = UDim2.new(1, -36, 0, 60)
endTitle.Position = UDim2.fromOffset(18, 22)
endTitle.BackgroundTransparency = 1
endTitle.TextColor3 = C.Text
endTitle.Font = UiStyle.FONT_TITLE
endTitle.TextSize = 25
endTitle.TextWrapped = true
endTitle.Text = "INFECTION CLEARED"
endTitle.ZIndex = 5
endTitle.Parent = endCard

local endSub = Instance.new("TextLabel")
endSub.Size = UDim2.new(1, -40, 0, 46)
endSub.Position = UDim2.fromOffset(20, 86)
endSub.BackgroundTransparency = 1
endSub.TextColor3 = C.Muted
endSub.Font = UiStyle.FONT_BODY
endSub.TextSize = 15
endSub.TextWrapped = true
endSub.Text = ""
endSub.ZIndex = 5
endSub.Parent = endCard

local endBtn = Instance.new("TextButton")
endBtn.Size = UDim2.fromOffset(220, 44)
endBtn.AnchorPoint = Vector2.new(0.5, 1)
endBtn.Position = UDim2.new(0.5, 0, 1, -24)
endBtn.BackgroundColor3 = C.FleshBorder
endBtn.TextColor3 = C.Text
endBtn.Font = UiStyle.FONT_TITLE
endBtn.TextSize = 16
endBtn.Text = "RETURN TO LOBBY"
endBtn.Modal = true
endBtn.ZIndex = 5
endBtn.Parent = endCard
UiStyle.corner(endBtn, 22)
endBtn.Activated:Connect(function()
	returnHubRemote:FireServer()
end)

-- DEATH & SPECTATE OVERLAY (blocks all actions except spectating while dead).
local deathCard, _deathStroke = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(420, 146),
	UDim2.new(0.5, -210, 1, -184),
	18,
	C.Danger
)
UiStyle.addDroplets(deathCard, 5)
deathCard.Visible = false
deathCard.ZIndex = 6

local deathTitle = Instance.new("TextLabel")
deathTitle.Size = UDim2.new(1, -24, 0, 34)
deathTitle.Position = UDim2.fromOffset(12, 12)
deathTitle.BackgroundTransparency = 1
deathTitle.TextColor3 = C.Danger
deathTitle.Font = UiStyle.FONT_TITLE
deathTitle.TextSize = 26
deathTitle.Text = "LEUKOCYTE LYSED"
deathTitle.ZIndex = 7
deathTitle.Parent = deathCard

local deathTimerLbl = Instance.new("TextLabel")
deathTimerLbl.Size = UDim2.new(1, -24, 0, 28)
deathTimerLbl.Position = UDim2.fromOffset(12, 46)
deathTimerLbl.BackgroundTransparency = 1
deathTimerLbl.TextColor3 = C.Gold
deathTimerLbl.Font = UiStyle.FONT_TITLE
deathTimerLbl.TextSize = 20
deathTimerLbl.Text = "RESPAWNING IN 10s"
deathTimerLbl.ZIndex = 7
deathTimerLbl.Parent = deathCard

local spectateTargetLbl = Instance.new("TextLabel")
spectateTargetLbl.Size = UDim2.new(1, -24, 0, 22)
spectateTargetLbl.Position = UDim2.fromOffset(12, 80)
spectateTargetLbl.BackgroundTransparency = 1
spectateTargetLbl.TextColor3 = C.Text
spectateTargetLbl.Font = UiStyle.FONT_TITLE
spectateTargetLbl.TextSize = 13
spectateTargetLbl.Text = "SPECTATING: ORGAN VIEW"
spectateTargetLbl.ZIndex = 7
spectateTargetLbl.Parent = deathCard

local spectateCycleBtn = Instance.new("TextButton")
spectateCycleBtn.Size = UDim2.fromOffset(220, 26)
spectateCycleBtn.AnchorPoint = Vector2.new(0.5, 1)
spectateCycleBtn.Position = UDim2.new(0.5, 0, 1, -12)
spectateCycleBtn.BackgroundColor3 = C.FleshShadow
spectateCycleBtn.TextColor3 = C.Muted
spectateCycleBtn.Font = UiStyle.FONT_TITLE
spectateCycleBtn.TextSize = 11
spectateCycleBtn.Text = `{UiStyle.keyHint("[A / D] ")}SWITCH SPECTATE`
spectateCycleBtn.ZIndex = 7
spectateCycleBtn.Parent = deathCard
UiStyle.corner(spectateCycleBtn, 13)

local spectateIdx = 1
local spectateOrbitAngle = 0
local function isDeadState(): boolean
	return player:GetAttribute("IsDead") == true
end

local function getSpectateTargets(): { Player }
	local list: { Player } = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p:GetAttribute("IsDead") ~= true then
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function cycleSpectate(step: number)
	local targets = getSpectateTargets()
	if #targets > 0 then
		spectateIdx = ((spectateIdx - 1 + step) % #targets) + 1
	else
		spectateIdx = 1
	end
end

spectateCycleBtn.Activated:Connect(function()
	if isDeadState() then
		cycleSpectate(1)
	end
end)

local syncCameraLock: () -> ()

local function makeModelViewport(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	modelName: string?,
	camDist: number,
	tintBg: Color3?
): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Size = size
	vp.Position = pos
	vp.BackgroundColor3 = tintBg or Color3.fromRGB(20, 14, 18)
	vp.BackgroundTransparency = 0.15
	vp.BorderSizePixel = 0
	vp.Ambient = Color3.fromRGB(210, 210, 220)
	vp.LightColor = Color3.fromRGB(255, 245, 235)
	vp.Parent = parent
	UiStyle.corner(vp, 12)
	UiStyle.stroke(vp, C.FleshBorder, 1.4, 0.3)

	local cam = Instance.new("Camera")
	cam.FieldOfView = 45
	cam.Parent = vp
	vp.CurrentCamera = cam

	local tpl = modelName and Assets and Assets:FindFirstChild(modelName)
	if tpl and tpl:IsA("Model") then
		local clone = tpl:Clone()
		clone:PivotTo(CFrame.Angles(0, math.rad(135), 0))
		clone.Parent = vp
		local _, sz = clone:GetBoundingBox()
		local d = math.max(sz.X, sz.Y, sz.Z, 1) * camDist
		cam.CFrame = CFrame.lookAt(Vector3.new(d * 0.72, d * 0.34, d * 0.85), Vector3.zero)
	end
	return vp
end

-- HUB NPC MENU: CLASS SELECTION (Dr. Ryan) — 4 crisp cards with separated Weapon/Passive/Ability lines.
local classMenu = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(980, 512),
	UDim2.new(0.5, -490, 0.5, -256),
	20,
	C.Accent
)
UiStyle.addDroplets(classMenu, 5)
classMenu.Visible = false
classMenu.ZIndex = 5

local cmTitle = Instance.new("TextLabel")
cmTitle.Size = UDim2.new(1, -140, 0, 34)
cmTitle.Position = UDim2.fromOffset(24, 16)
cmTitle.BackgroundTransparency = 1
cmTitle.TextColor3 = C.Text
cmTitle.Font = UiStyle.FONT_TITLE
cmTitle.TextSize = 24
cmTitle.TextXAlignment = Enum.TextXAlignment.Left
cmTitle.Text = "DR. RYAN  ·  SELECT IMMUNE CLASS"
cmTitle.ZIndex = 6
cmTitle.Parent = classMenu

local cmClose = Instance.new("TextButton")
cmClose.Size = UDim2.fromOffset(110, 40)
cmClose.Position = UDim2.new(1, -128, 0, 12)
cmClose.BackgroundColor3 = C.FleshShadow
cmClose.TextColor3 = C.Text
cmClose.Font = UiStyle.FONT_TITLE
cmClose.TextSize = 13
cmClose.Text = "CLOSE"
cmClose.Modal = true
cmClose.ZIndex = 6
cmClose.Parent = classMenu
UiStyle.corner(cmClose, 12)

local classModelNames = {
	Macrophage = "MacrophageGunModel",
	Neutrophil = "NeutrophilSmgModel",
	BCell = "BCellSniperModel",
	NKT = "NktShotgunModel",
}
local classPassives = {
	Macrophage = "Versatile 3-mode weapon\n[1] Damage  [2] CC  [3] Heal",
	Neutrophil = "Short lifespan (-4 HP/s)\nStrong kill-heal & pulls aggro",
	BCell = "Chain shot on-kill (1 target)\n+5% Ability DMG per 10 kills",
	NKT = "High close-range scatter\nHook kill <1s refunds CD",
}
for idx, cDef in Classes.ROSTER do
	local card = UiStyle.glassPanel(
		classMenu,
		UDim2.fromOffset(226, 428),
		UDim2.fromOffset(20 + (idx - 1) * 238, 62),
		16,
		if cDef.unlocked then C.Accent else C.FleshShadow
	)
	card.ZIndex = 6
	local vp = makeModelViewport(
		card,
		UDim2.new(1, -24, 0, 112),
		UDim2.fromOffset(12, 12),
		classModelNames[cDef.id],
		1.22,
		Color3.fromRGB(22, 32, 40)
	)
	vp.ZIndex = 7

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -24, 0, 26)
	nameLbl.Position = UDim2.fromOffset(12, 130)
	nameLbl.BackgroundTransparency = 1
	nameLbl.TextColor3 = if cDef.unlocked then C.Text else C.Muted
	nameLbl.Font = UiStyle.FONT_TITLE
	nameLbl.TextSize = 16
	nameLbl.Text = cDef.displayName
	nameLbl.ZIndex = 7
	nameLbl.Parent = card

	local div1 = Instance.new("Frame")
	div1.Size = UDim2.new(1, -24, 0, 1)
	div1.Position = UDim2.fromOffset(12, 158)
	div1.BackgroundColor3 = C.FleshBorder
	div1.BorderSizePixel = 0
	div1.ZIndex = 7
	div1.Parent = card

	local passHdr = Instance.new("TextLabel")
	passHdr.Size = UDim2.new(1, -24, 0, 16)
	passHdr.Position = UDim2.fromOffset(12, 164)
	passHdr.BackgroundTransparency = 1
	passHdr.TextColor3 = C.Accent
	passHdr.Font = UiStyle.FONT_TITLE
	passHdr.TextSize = 13
	passHdr.TextXAlignment = Enum.TextXAlignment.Left
	passHdr.Text = "WEAPON & PASSIVE"
	passHdr.ZIndex = 7
	passHdr.Parent = card

	local passLbl = Instance.new("TextLabel")
	passLbl.Size = UDim2.new(1, -24, 0, 44)
	passLbl.Position = UDim2.fromOffset(12, 182)
	passLbl.BackgroundTransparency = 1
	passLbl.TextColor3 = C.Text
	passLbl.Font = UiStyle.FONT_BODY
	passLbl.TextSize = 14
	passLbl.TextWrapped = true
	passLbl.TextXAlignment = Enum.TextXAlignment.Left
	passLbl.TextYAlignment = Enum.TextYAlignment.Top
	passLbl.Text = classPassives[cDef.id] or cDef.summary
	passLbl.ZIndex = 7
	passLbl.Parent = card

	local abHdr = Instance.new("TextLabel")
	abHdr.Size = UDim2.new(1, -24, 0, 16)
	abHdr.Position = UDim2.fromOffset(12, 232)
	abHdr.BackgroundTransparency = 1
	abHdr.TextColor3 = C.Gold
	abHdr.Font = UiStyle.FONT_TITLE
	abHdr.TextSize = 13
	abHdr.TextXAlignment = Enum.TextXAlignment.Left
	abHdr.Text = if cDef.ability then `{UiStyle.keyHint("[F] ")}{cDef.ability.name}` else "ABILITY"
	abHdr.ZIndex = 7
	abHdr.Parent = card

	local abCost = Instance.new("TextLabel")
	abCost.Size = UDim2.new(1, -24, 0, 16)
	abCost.Position = UDim2.fromOffset(12, 249)
	abCost.BackgroundTransparency = 1
	abCost.TextColor3 = C.Muted
	abCost.Font = UiStyle.FONT_BODY
	abCost.TextSize = 13
	abCost.TextXAlignment = Enum.TextXAlignment.Left
	abCost.Text = if cDef.ability
		then (if cDef.ability.hpCost > 0
			then `Cost: {cDef.ability.hpCost} HP  ·  No Cooldown`
			else `Cooldown: {cDef.ability.cooldown}s`)
		else ""
	abCost.ZIndex = 7
	abCost.Parent = card

	local abDesc = Instance.new("TextLabel")
	abDesc.Size = UDim2.new(1, -24, 0, 92)
	abDesc.Position = UDim2.fromOffset(12, 268)
	abDesc.BackgroundTransparency = 1
	abDesc.TextColor3 = C.Text
	abDesc.Font = UiStyle.FONT_BODY
	abDesc.TextSize = 14
	abDesc.TextWrapped = true
	abDesc.TextXAlignment = Enum.TextXAlignment.Left
	abDesc.TextYAlignment = Enum.TextYAlignment.Top
	abDesc.Text = if cDef.ability then cDef.ability.description else ""
	abDesc.ZIndex = 7
	abDesc.Parent = card

	local pickBtn = Instance.new("TextButton")
	pickBtn.Size = UDim2.fromOffset(92, 38)
	pickBtn.Position = UDim2.new(0, 14, 1, -50)
	pickBtn.BackgroundColor3 = if cDef.unlocked then C.Health else C.FleshShadow
	pickBtn.TextColor3 = if cDef.unlocked then C.Ink else C.Muted
	pickBtn.Font = UiStyle.FONT_TITLE
	pickBtn.TextSize = 15
	pickBtn.Text = if cDef.unlocked then "SELECT" else "LOCKED"
	pickBtn.Active = cDef.unlocked
	pickBtn.ZIndex = 7
	pickBtn.Parent = card
	UiStyle.corner(pickBtn, 14)
	local loadoutBtn = pickBtn:Clone()
	loadoutBtn.Position = UDim2.new(0, 114, 1, -50)
	loadoutBtn.Size = UDim2.fromOffset(98, 38)
	loadoutBtn.BackgroundColor3 = C.Accent
	loadoutBtn.Text = "LOADOUT"
	loadoutBtn.Parent = card
	loadoutBtn.Activated:Connect(function()
		classMenu.Visible = false
		player:SetAttribute("LoadoutOpen", cDef.id)
	end)
	if cDef.unlocked then
		pickBtn.Activated:Connect(function()
			selectClassRemote:FireServer(cDef.id)
			classMenu.Visible = false
			syncCameraLock()
		end)
	end
end

-- LOBBY MENU: what lives in each organ (Dr. Bernstein). Patients are chosen at their beds.
local stageMenu = UiStyle.glassPanel(
	screenGui,
	UDim2.fromOffset(820, 490),
	UDim2.new(0.5, -410, 0.5, -245),
	20,
	C.Danger
)
UiStyle.addDroplets(stageMenu, 5)
stageMenu.Visible = false
stageMenu.ZIndex = 5

local smTitle = Instance.new("TextLabel")
smTitle.Size = UDim2.new(1, -140, 0, 34)
smTitle.Position = UDim2.fromOffset(24, 16)
smTitle.BackgroundTransparency = 1
smTitle.TextColor3 = C.Text
smTitle.Font = UiStyle.FONT_TITLE
smTitle.TextSize = 24
smTitle.TextXAlignment = Enum.TextXAlignment.Left
smTitle.Text = "DR. BERNSTEIN  ·  DIAGNOSTIC SCAN"
smTitle.ZIndex = 6
smTitle.Parent = stageMenu

local smClose = Instance.new("TextButton")
smClose.Size = UDim2.fromOffset(110, 40)
smClose.Position = UDim2.new(1, -128, 0, 12)
smClose.BackgroundColor3 = C.FleshShadow
smClose.TextColor3 = C.Text
smClose.Font = UiStyle.FONT_TITLE
smClose.TextSize = 13
smClose.Text = "CLOSE"
smClose.Modal = true
smClose.ZIndex = 6
smClose.Parent = stageMenu
UiStyle.corner(smClose, 12)

local enemyAssetMap = {
	EColi = "EColiModel",
	Staphylococcus = "StaphModel",
	Streptococcus = "StrepModel",
	Tuberculosis = "TuberculosisModel",
	Salmonella = "SalmonellaModel",
	Klebsiella = "KlebsiellaModel",
}
local stageBgMap = {
	heart = Color3.fromRGB(78, 30, 42),
	lungs = Color3.fromRGB(56, 48, 66),
	liver = Color3.fromRGB(76, 44, 34),
}

local function addStylizedOrganPreview(vp: ViewportFrame, stageId: string)
	local m = Instance.new("Model")
	local function addPart(sz: Vector3, pos: Vector3, col: Color3, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Shape = shape or Enum.PartType.Ball
		p.Size = sz
		p.Position = pos
		p.Anchored = true
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = m
	end
	if stageId == "lungs" then
		addPart(
			Vector3.new(2.2, 3.2, 2.0),
			Vector3.new(-1.35, -0.2, 0),
			Color3.fromRGB(214, 152, 168)
		)
		addPart(
			Vector3.new(2.2, 3.2, 2.0),
			Vector3.new(1.35, -0.2, 0),
			Color3.fromRGB(214, 152, 168)
		)
		addPart(
			Vector3.new(0.75, 2.0, 0.75),
			Vector3.new(0, 1.5, 0),
			Color3.fromRGB(232, 206, 212),
			Enum.PartType.Cylinder
		)
	elseif stageId == "liver" then
		addPart(Vector3.new(3.6, 2.2, 2.2), Vector3.new(-0.7, 0.1, 0), Color3.fromRGB(168, 86, 62))
		addPart(
			Vector3.new(2.3, 1.8, 1.8),
			Vector3.new(1.4, -0.2, 0.1),
			Color3.fromRGB(186, 98, 72)
		)
	end
	m.Parent = vp
	if vp.CurrentCamera then
		vp.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 7.2), Vector3.zero)
	end
end

for idx, stDef in SharedStages.LIST do
	local baseCol = Color3.new(stDef.padColor[1], stDef.padColor[2], stDef.padColor[3])
	local card = UiStyle.glassPanel(
		stageMenu,
		UDim2.fromOffset(248, 344),
		UDim2.fromOffset(22 + (idx - 1) * 264, 62),
		16,
		baseCol
	)
	card.ZIndex = 6

	-- Stylized miniature arena preview swatch.
	local arenaVp = makeModelViewport(
		card,
		UDim2.new(1, -24, 0, 92),
		UDim2.fromOffset(12, 10),
		if stDef.id == "heart" then "OrganModel" else nil,
		1.95,
		stageBgMap[stDef.id]
	)
	arenaVp.ZIndex = 7
	if stDef.id ~= "heart" then
		addStylizedOrganPreview(arenaVp, stDef.id)
	end
	local shapeTag = Instance.new("TextLabel")
	shapeTag.Size = UDim2.new(1, -12, 0, 22)
	shapeTag.Position = UDim2.fromOffset(6, 64)
	shapeTag.BackgroundTransparency = 0.35
	shapeTag.BackgroundColor3 = C.Ink
	shapeTag.TextColor3 = C.Text
	shapeTag.Font = UiStyle.FONT_TITLE
	shapeTag.TextSize = 12
	shapeTag.Text = `{stDef.shortLabel}  ·  HP {stDef.organMaxHp}`
	shapeTag.ZIndex = 8
	shapeTag.Parent = arenaVp
	UiStyle.corner(shapeTag, 8)

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, -24, 0, 18)
	header.Position = UDim2.fromOffset(12, 106)
	header.BackgroundTransparency = 1
	header.TextColor3 = C.Gold
	header.Font = UiStyle.FONT_TITLE
	header.TextSize = 11
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Text = "ENCOUNTERED PATHOGENS:"
	header.ZIndex = 7
	header.Parent = card

	-- 4 pathogen rows with miniature 3D ViewportFrame previews + MELEE/RANGED badge.
	for ei, eid in stDef.enemies do
		local eDef = SharedWaves.ENEMIES[eid]
		if eDef then
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -24, 0, 34)
			row.Position = UDim2.fromOffset(12, 128 + (ei - 1) * 38)
			row.BackgroundColor3 = Color3.fromRGB(28, 18, 24)
			row.BorderSizePixel = 0
			row.ZIndex = 7
			row.Parent = card
			UiStyle.corner(row, 8)
			local eVp = makeModelViewport(
				row,
				UDim2.fromOffset(30, 30),
				UDim2.fromOffset(2, 2),
				enemyAssetMap[eid],
				1.3,
				Color3.fromRGB(20, 14, 18)
			)
			eVp.ZIndex = 8
			local eLbl = Instance.new("TextLabel")
			eLbl.Size = UDim2.new(1, -94, 1, 0)
			eLbl.Position = UDim2.fromOffset(38, 0)
			eLbl.BackgroundTransparency = 1
			eLbl.TextColor3 = C.Text
			eLbl.Font = UiStyle.FONT_TITLE
			eLbl.TextSize = 11
			eLbl.TextXAlignment = Enum.TextXAlignment.Left
			eLbl.TextTruncate = Enum.TextTruncate.AtEnd
			eLbl.Text = eDef.label
			eLbl.ZIndex = 8
			eLbl.Parent = row
			local badge = Instance.new("TextLabel")
			badge.Size = UDim2.fromOffset(50, 18)
			badge.Position = UDim2.new(1, -54, 0.5, -9)
			badge.BackgroundColor3 = if eDef.attackKind == "ranged" then C.BioPurple else C.Danger
			badge.TextColor3 = C.Text
			badge.Font = UiStyle.FONT_BODY
			badge.TextSize = 9
			badge.Text = string.upper(eDef.attackKind)
			badge.ZIndex = 8
			badge.Parent = row
			UiStyle.corner(badge, 6)
		end
	end
end

local deployHint = Instance.new("TextLabel")
deployHint.Size = UDim2.new(1, -48, 0, 34)
deployHint.AnchorPoint = Vector2.new(0.5, 1)
deployHint.Position = UDim2.new(0.5, 0, 1, -26)
deployHint.BackgroundTransparency = 1
deployHint.TextColor3 = C.Gold
deployHint.Font = UiStyle.FONT_TITLE
deployHint.TextSize = 15
deployHint.Text = "Step onto the pad at a patient's bed to begin."
deployHint.ZIndex = 6
deployHint.Parent = stageMenu

-- Tapping outside a menu closes it. Active panels keep taps on their own background from counting.
for _, panel in { classMenu, stageMenu, labFrame, ownedModal } do
	panel.Active = true
	modalUnlock.Activated:Connect(function()
		panel.Visible = false
		syncCameraLock()
	end)
end
modalUnlock.Activated:Connect(function()
	player:SetAttribute("LoadoutOpen", nil)
end)
labKeyHint.Activated:Connect(function()
	labFrame.Visible = false
	syncCameraLock()
end)
cmClose.Activated:Connect(function()
	classMenu.Visible = false
	syncCameraLock()
end)
smClose.Activated:Connect(function()
	stageMenu.Visible = false
	syncCameraLock()
end)

local function isModalOpen(): boolean
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	return (phase == "Adaptation" and adaptGroup.Visible)
		or (phase == "Testing" and labFrame.Visible)
		or (phase == "Hub" and (classMenu.Visible or stageMenu.Visible))
		or player:GetAttribute("LoadoutOpen") ~= nil
		or ownedModal.Visible
		or (phase == "Victory")
		or (phase == "Defeat")
end

local function rebuildOwnedModal()
	for _, ch in omScroll:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	local list: { string } = {}
	for id in parseOwnedSet() do
		table.insert(list, id)
	end
	table.sort(list)
	if #list == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 36)
		empty.BackgroundTransparency = 1
		empty.TextColor3 = C.Muted
		empty.Font = UiStyle.FONT_BODY
		empty.TextSize = 14
		empty.Text = "No adaptations selected yet."
		empty.ZIndex = 11
		empty.Parent = omScroll
		return
	end
	for _, id in list do
		local aDef = Adaptations.getById(id)
		if aDef then
			local tag, col = UiStyle.strengthBadge(aDef.strength)
			local row = UiStyle.glassPanel(omScroll, UDim2.new(1, -6, 0, 62), UDim2.new(), 12, col)
			row.ZIndex = 11
			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -24, 0, 20)
			title.Position = UDim2.fromOffset(12, 6)
			title.BackgroundTransparency = 1
			title.TextColor3 = col
			title.Font = UiStyle.FONT_TITLE
			title.TextSize = 13
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.Text = `{aDef.name}  ·  {tag}`
			title.ZIndex = 12
			title.Parent = row
			local desc = Instance.new("TextLabel")
			desc.Size = UDim2.new(1, -24, 0, 30)
			desc.Position = UDim2.fromOffset(12, 26)
			desc.BackgroundTransparency = 1
			desc.TextColor3 = C.Text
			desc.Font = UiStyle.FONT_BODY
			desc.TextSize = 12
			desc.TextWrapped = true
			desc.TextXAlignment = Enum.TextXAlignment.Left
			desc.Text = aDef.description
			desc.ZIndex = 12
			desc.Parent = row
		end
	end
end

omClose.Activated:Connect(function()
	ownedModal.Visible = false
	syncCameraLock()
end)

syncCameraLock = function()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local inHub = (phase == "Hub")
	local isEnd = (phase == "Victory" or phase == "Defeat")
	local dead = isDeadState()
	local modalOpen = isModalOpen()

	deathCard.Visible = dead and not isEnd
	endCard.Visible = isEnd
	if isEnd then
		local organName = tostring(Workspace:GetAttribute("OrganName") or "ORGAN")
		if phase == "Victory" then
			endTitle.Text = "Infection Cleared"
			endTitle.TextColor3 = C.Health
			endStroke.Color = C.Health
			endSub.Text = `Patient stabilized — {organName} preserved.`
		else
			local killer = tostring(Workspace:GetAttribute("LastOrganKiller") or "")
			local headline, detail = SharedWaves.getFatalityReport(
				tostring(Workspace:GetAttribute("StageId") or ""),
				killer
			)
			endTitle.Text = headline
			endTitle.TextColor3 = C.Danger
			endStroke.Color = C.Danger
			endSub.Text = detail
		end
	end

	require(Shared:WaitForChild("SceneGrade")).apply(
		if inHub
			then "hub"
			elseif phase == "Testing" then "lab"
			else tostring(Workspace:GetAttribute("StageId") or "heart")
	)

	modalUnlock.Visible = modalOpen
	UiStyle.tween(modalBlur, UiStyle.FAST_TWEEN, { Size = if modalOpen then 12 else 0 })

	-- Zero top/bottom HUD chrome in Hub, and minimal text during combat.
	topPill.Visible = not inHub and not modalOpen
	combatLeft.Visible = not inHub and not modalOpen and not dead
	hotbarFrame.Visible = not inHub and not modalOpen and not dead
	keyStrip.Visible = false
	ammoCard.Visible = not inHub and not modalOpen and not dead
	crosshairDot.Visible = (not inHub and not modalOpen and not dead)
	if modalOpen or dead or inHub then
		rallyChip.Visible = false
		adaptSidebar.Visible = false
	end
	if phase ~= "Testing" then
		labFrame.Visible = false
	end
	if not inHub then
		classMenu.Visible = false
		stageMenu.Visible = false
	end

	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	for cid, m in vmModels do
		local show = (not inHub and not dead and cid == gunNow())
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = if show then 0 else 1
			end
		end
	end
	local hasCustom = vmModels[gunNow()] ~= nil
	local fbTrans = if not inHub and not dead and not hasCustom then 0 else 1
	vmReceiver.Transparency = fbTrans
	vmChamber.Transparency = fbTrans

	-- Always escape Scriptable organ-orbit spectate camera once alive / back in Hub!
	if not dead then
		spectateOrbitAngle = 0
		camera.CameraType = Enum.CameraType.Custom
		local ownHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if ownHum then
			camera.CameraSubject = ownHum
		end
	end
	if inHub or modalOpen or dead then
		player.CameraMode = Enum.CameraMode.Classic
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if hum and not isDeadState() then
		spectateOrbitAngle = 0
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = hum
	end
	syncCameraLock()
end)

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

	local hpRatio = math.clamp(hp / maxHp, 0, 1)
	UiStyle.tween(organBarFill, UiStyle.FAST_TWEEN, { Size = UDim2.fromScale(hpRatio, 1) })
	organHpText.Text = `{hp} / {maxHp}`

	if phase == "Hub" then
		enemyBadge.Visible = false
		organBarBg.Visible = false
	elseif phase == "Testing" then
		topTitle.Text = `TESTING LAB · {UiStyle.keyHint("[G / B]", "TAP FOR MENU")}`
		enemyBadge.Visible = false
		organBarBg.Visible = false
		topPill.Size = UDim2.fromOffset(260, 36)
		topPill.Position = UDim2.new(0.5, -130, 0, 18)
	elseif phase == "Waiting" then
		local wt = (Workspace:GetAttribute("ShiftWaitTimer") or 0) :: number
		topTitle.Text = if wave == 0
			then "WAITING FOR THE SQUAD"
			else `{if Workspace:GetAttribute("ArenaStill")
				then "NEXT WAVE"
				else "SHIFTING ARENA"} · {UiStyle.keyHint("[V]", "TAP FOR")} ADAPTATIONS`
		enemyBadge.Visible = true
		enemyBadge.Text = `{wt}s`
		enemyBadge.BackgroundColor3 = C.Accent
		enemyBadge.TextColor3 = C.Ink
		organBarBg.Visible = true
		topPill.Size = UDim2.fromOffset(440, 56)
		topPill.Position = UDim2.new(0.5, -220, 0, 18)
	elseif phase == "Adaptation" then
		topTitle.Text = `ADAPTATION · {wave}/{total}`
		enemyBadge.Visible = true
		enemyBadge.Text = `{timer}s`
		enemyBadge.BackgroundColor3 = C.Gold
		enemyBadge.TextColor3 = C.Ink
		organBarBg.Visible = true
		topPill.Size = UDim2.fromOffset(440, 56)
		topPill.Position = UDim2.new(0.5, -220, 0, 18)
		adaptSub.Text = `{timer}s · Select 1`
	else
		topTitle.Text =
			`{organName} · {Workspace:GetAttribute("Difficulty") or ""} · {wave}/{total}`
		enemyBadge.Visible = true
		enemyBadge.Text = `{activeE + remSpawns}`
		enemyBadge.BackgroundColor3 = C.Danger
		enemyBadge.TextColor3 = C.Text
		organBarBg.Visible = true
		topPill.Size = UDim2.fromOffset(440, 56)
		topPill.Position = UDim2.new(0.5, -220, 0, 18)
	end

	local modeId = tostring(player:GetAttribute("AmmoMode") or "Phagocyte")
	local mode = Classes.getMode(classId, modeId, player:GetAttribute("Gun"))
	if mode then
		local mc = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		vmChamber.Color = mc
		local cCh = vmChambers[gunNow()]
		if cCh then
			cCh.Color = mc
		end
	end
	if classDef and classDef.ability then
		abilityName.Text = string.upper(classDef.ability.name)
	end
	rebuildHotbar(classId, modeId)

	local ammo = (player:GetAttribute("Ammo") or 0) :: number
	local maxAmmo = math.max(1, (player:GetAttribute("MaxAmmo") or 1) :: number)
	local reloading = player:GetAttribute("Reloading") == true
	if not reloading then
		local ratio = math.clamp(ammo / maxAmmo, 0, 1)
		local shown = if ratio <= 0 then 0 else math.ceil(ratio * #AMMO_TOP_FRACS - 1e-4)
		setAmmoBulletsVisible(shown)
	end
	topStroke.Color = if hpRatio < 0.3 then C.Danger else C.FleshBorder
	topStroke.Transparency = if hpRatio < 0.3 then 0.05 else 0.18

	if phase == "Testing" and labFrame.Visible then
		rebuildLabList()
	end

	-- Refresh left-side active adaptations sidebar.
	for _, ch in sidebarList:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	local ownedList: { string } = {}
	for id in parseOwnedSet() do
		table.insert(ownedList, id)
	end
	table.sort(ownedList)
	local showSide = (phase ~= "Hub") and not isModalOpen() and not isDeadState() and #ownedList > 0
	adaptSidebar.Visible = showSide
	if showSide then
		local maxRows = math.min(#ownedList, 10)
		adaptSidebar.Size = UDim2.fromOffset(214, 32 + maxRows * 22)
		for idx = 1, maxRows do
			local aDef = Adaptations.getById(ownedList[idx])
			if aDef then
				local _, dotColor = UiStyle.strengthBadge(aDef.strength)
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, 0, 0, 18)
				row.BackgroundTransparency = 1
				row.LayoutOrder = idx
				row.Parent = sidebarList

				local dot = Instance.new("Frame")
				dot.Size = UDim2.fromOffset(8, 8)
				dot.Position = UDim2.fromOffset(4, 5)
				dot.BackgroundColor3 = dotColor
				dot.BorderSizePixel = 0
				dot.Parent = row
				UiStyle.corner(dot, 4)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -18, 1, 0)
				lbl.Position = UDim2.fromOffset(17, 0)
				lbl.BackgroundTransparency = 1
				lbl.TextColor3 = C.Text
				lbl.Font = UiStyle.FONT_TITLE
				lbl.TextSize = 11
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.Text = aDef.name
				lbl.Parent = row
			end
		end
	end
end

local hitmarkerUntil = 0
local muzzleFlashUntil = 0
local localFireCooldown = 0
local adsAlpha = 0
local slideAlpha = 0
local bobPhase = 0
local speedFov = 0
local reloadStartedAt = 0

feedbackRemote.OnClientEvent:Connect(function(kind: string)
	hitmarkerUntil = time() + 0.14
	hitmarker.Visible = true
	if kind == "weakpoint_kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 36
		Sfx.play("weak", 0.45)
		Sfx.play("kill", 0.75)
	elseif kind == "kill" then
		hitmarker.TextColor3 = Color3.fromRGB(255, 72, 64)
		hitmarker.TextSize = 32
		Sfx.play("kill", 0.65)
	elseif kind == "weakpoint" then
		hitmarker.TextColor3 = C.Gold
		hitmarker.TextSize = 34
		Sfx.play("weak", 0.5)
	elseif kind == "heal" then
		hitmarker.TextColor3 = C.Health
		hitmarker.TextSize = 28
		Sfx.play("hit", 0.35, 0.8)
	else
		hitmarker.TextColor3 = C.Text
		hitmarker.TextSize = 26
		Sfx.play("hit", 0.45)
	end
end)

local function selectSlot(idx: number)
	if isDeadState() then
		return
	end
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
	if isDeadState() then
		cycleSpectate(-1)
		return
	end
	switchRemote:FireServer(-1)
end)
padNextAction.Pressed:Connect(function()
	if isDeadState() then
		cycleSpectate(1)
		return
	end
	switchRemote:FireServer(1)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not isDeadState() then
		return
	end
	if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left then
		cycleSpectate(-1)
	elseif input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
		cycleSpectate(1)
	end
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if processed or isModalOpen() or isDeadState() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local dir = if input.Position.Z > 0 then -1 else 1
		switchRemote:FireServer(dir)
	end
end)
reloadAction.Pressed:Connect(function()
	if not isDeadState() and not isModalOpen() then
		reloadRemote:FireServer()
	end
end)
abilityAction.Pressed:Connect(function()
	if not isModalOpen() and not isDeadState() then
		local cf = camera.CFrame
		abilityRemote:FireServer(cf.Position, cf.LookVector)
	end
end)
dashAction.Pressed:Connect(Movement.dash)
Movement.hookHeld = function()
	return abilityAction:GetState() == true
end
Movement.slideHeld = function()
	return slideAction:GetState() == true
end
Movement.jumpHeld = function()
	return jumpAction:GetState() == true
end
Movement.onEvent = function(kind, strength)
	GunFeel.onMove(kind, strength)
	if kind ~= "land" and kind ~= "jump" then
		Remotes.waitFor("Moved"):FireServer(kind)
	end
	if kind == "slide" or kind == "walljump" then
		Sfx.play("whoosh", 0.3, 0.8)
	elseif kind == "dash" then
		Sfx.play("whoosh", 0.45)
	elseif kind == "hooked" or (kind == "land" and strength > 40) then
		Sfx.play("land", 0.45)
	end
end
labMenuAction.Pressed:Connect(function()
	if Workspace:GetAttribute("Phase") == "Testing" and not isDeadState() then
		labFrame.Visible = not labFrame.Visible
		if labFrame.Visible then
			rebuildLabList()
		end
		syncCameraLock()
	end
end)

-- The patient is lost: the monitor's last beats, then the held tone.
Workspace:GetAttributeChangedSignal("Phase"):Connect(function()
	if Workspace:GetAttribute("Phase") == "Defeat" then
		Sfx.play("flatline", 0.5)
	end
end)

inspectAdaptAction.Pressed:Connect(function()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	if phase ~= "Hub" and phase ~= "Victory" and phase ~= "Defeat" and not isDeadState() then
		ownedModal.Visible = not ownedModal.Visible
		if ownedModal.Visible then
			rebuildOwnedModal()
		end
		syncCameraLock()
	end
end)

organHitRemote.OnClientEvent:Connect(function(stageId: string)
	Sfx.play(if stageId == "lungs" or stageId == "liver" then stageId else "heart", 0.7)
end)

player:GetAttributeChangedSignal("Reloading"):Connect(function()
	if player:GetAttribute("Reloading") == true then
		reloadStartedAt = time()
		Sfx.play("reload", 0.45)
		task.delay(0.68, function()
			if player:GetAttribute("Reloading") == true then
				Sfx.play("land", 0.3)
			end
		end)
	end
	refreshHud()
end)

openMenuRemote.OnClientEvent:Connect(function(kind: string)
	if Workspace:GetAttribute("Phase") ~= "Hub" then
		return
	end
	classMenu.Visible = (kind == "class")
	stageMenu.Visible = (kind == "stage")
	syncCameraLock()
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
			local tag, acc = UiStyle.strengthBadge(item.strength)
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

player:GetAttributeChangedSignal("LoadoutOpen"):Connect(function()
	syncCameraLock()
end)
for _, attr in
	{
		"ClassId",
		"Gun",
		"AmmoMode",
		"Ammo",
		"MaxAmmo",
		"OwnedAdaptationIds",
		"RallyUntil",
		"IsDead",
		"RespawnAt",
	}
do
	player:GetAttributeChangedSignal(attr):Connect(function()
		refreshHud()
		if attr == "ClassId" or attr == "Gun" or attr == "IsDead" then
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
		"ShiftWaitTimer",
		"OrganName",
		"ActiveEnemies",
		"RemainingSpawns",
		"LastOrganKiller",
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
	local serverNow = Workspace:GetServerTimeNow()
	local phase = Workspace:GetAttribute("Phase") or "Hub"
	local modalOpen = isModalOpen()
	local dead = isDeadState()
	local inCombat = (phase == "Wave" or phase == "Waiting" or phase == "Testing") and not dead
	local classId = tostring(player:GetAttribute("ClassId") or "Macrophage")
	local classDef = Classes.getClass(classId)
	local gun = gunNow()
	local mode = Classes.getMode(
		classId,
		tostring(player:GetAttribute("AmmoMode") or "Phagocyte"),
		player:GetAttribute("Gun")
	)

	-- Spectate-only camera & live countdown while dead during active match (never sticks in Hub/End).
	if dead and phase ~= "Hub" and phase ~= "Victory" and phase ~= "Defeat" then
		Movement.enabled = false
		local rem = math.max(
			0,
			((player:GetAttribute("RespawnAt") or 0) :: number) - Workspace:GetServerTimeNow()
		)
		deathTimerLbl.Text = `RECOVERY IN {math.ceil(rem)}s`
		local targets = getSpectateTargets()
		if #targets > 0 then
			spectateIdx = ((spectateIdx - 1) % #targets) + 1
			local t = targets[spectateIdx]
			local tHum = t.Character and t.Character:FindFirstChildOfClass("Humanoid")
			if tHum then
				camera.CameraType = Enum.CameraType.Custom
				camera.CameraSubject = tHum
				spectateTargetLbl.Text = `SPECTATING: {string.upper(t.Name)}`
			end
		else
			spectateOrbitAngle += dt * 0.28
			local arena = Workspace:FindFirstChild("ImmuneArena")
			local organ = arena and arena:FindFirstChild("OrganCore") :: BasePart?
			local center = if organ then organ.Position else Vector3.new(0, 12, 0)
			camera.CameraType = Enum.CameraType.Scriptable
			local camPos = center
				+ Vector3.new(
					math.cos(spectateOrbitAngle) * 76,
					32,
					math.sin(spectateOrbitAngle) * 76
				)
			camera.CFrame = CFrame.lookAt(camPos, center)
			spectateTargetLbl.Text = "SPECTATING: ORGAN VIEW"
		end
		return
	elseif camera.CameraType == Enum.CameraType.Scriptable then
		spectateOrbitAngle = 0
		camera.CameraType = Enum.CameraType.Custom
		local ownHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if ownHum then
			camera.CameraSubject = ownHum
		end
	end

	local rallyRem = math.max(0, ((player:GetAttribute("RallyUntil") or 0) :: number) - serverNow)
	local rallyActive = rallyRem > 0.05
	rallyChip.Visible = inCombat and not modalOpen and rallyActive
	if rallyActive then
		rallyText.Text = `RALLYING LIGANDS · {string.format("%.1fs", rallyRem)}`
	end

	if modalOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and combatLeft.Visible then
		local r = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		cellIcon.Image = UiStyle.cellImageForRatio(r)
		local pulse = if r <= 0.25 then 1 + math.sin(now * 10) * 0.08 else 1
		-- The drawing is 364 x 379; 118 pixels tall in this 316 x 176 corner. The worse it feels, the more it writhes.
		local tall = 118 * pulse
		UiStyle.squirm(cellIcon, tall * 0.96 / 316, tall / 176, 1, 1 + (1 - r) * 1.2)
	end

	if hotbarFrame.Visible then
		for i, slot in hotbarSlots do
			UiStyle.squirm(slot:FindFirstChild("Flesh") :: GuiObject, 0.96, 1, 2 + i, 0.8)
		end
	end
	-- The belt cannot turn, because Roblox stops clipping its bullets then. It sways and swells instead.
	if ammoCard.Visible then
		local sway = if GuiService.ReducedMotionEnabled then 0 else Tuning.Feel.Squirm
		-- Not Position: TouchControls moves the belt on phones.
		ammoCard.AnchorPoint = Vector2.new(math.sin(now * 1.4) * 0.015 * sway, 0)
		ammoSwell.Scale = 1 + math.sin(now * 2.2) * 0.012 * sway
	end

	-- Update [F] Ability graphic (hand-drawn organic sphincter: open ready vs closed cooldown).
	if classDef and classDef.ability and combatLeft.Visible then
		if classDef.ability.hpCost > 0 then
			local canPay = hum ~= nil
				and CombatMath.canPayAbilityHp(hum.Health, classDef.ability.hpCost)
			abilityImg.Image = if canPay
				then UiStyle.ABILITY_READY_IMAGE
				else UiStyle.ABILITY_DOWN_IMAGE
			local pulse = if canPay then 1 + math.sin(now * 4.5) * 0.04 else 1
			UiStyle.squirm(abilityImg, pulse, pulse * 0.8, 2)
			abilityCdText.Text = `-{classDef.ability.hpCost}`
			abilityCdText.TextColor3 = if canPay then C.Danger else C.Muted
		else
			local readyAt = (player:GetAttribute("AbilityReadyAt") or 0) :: number
			local rem = math.max(0, readyAt - serverNow)
			local isReady = rem <= 0.05
			abilityImg.Image = if isReady
				then UiStyle.ABILITY_READY_IMAGE
				else UiStyle.ABILITY_DOWN_IMAGE
			local pulse = if isReady then 1 + math.sin(now * 4.5) * 0.05 else 1
			UiStyle.squirm(abilityImg, pulse, pulse * 0.8, 2)
			if isReady and classId == "BCell" then
				local pct = (player:GetAttribute("BCellAbilityPct") or 10) :: number
				abilityCdText.Text = `{pct}%`
				abilityCdText.TextColor3 = C.Accent
			else
				abilityCdText.Text = if isReady then "" else string.format("%.0f", math.ceil(rem))
				abilityCdText.TextColor3 = C.Text
			end
		end
	end

	local reloading = player:GetAttribute("Reloading") == true
	local reloadPos = Vector3.zero
	local reloadRot = CFrame.identity
	if reloading and mode then
		local serverDur = player:GetAttribute("ReloadDuration") :: number?
		local dur = if serverDur and serverDur > 0.05
			then serverDur
			elseif rallyActive then mode.reloadTime / CombatMath.RALLY_RELOAD_MULT
			else mode.reloadTime
		local t = math.clamp((now - reloadStartedAt) / math.max(0.1, dur), 0, 1)
		setAmmoBulletsVisible(math.floor(t * #AMMO_TOP_FRACS + 0.001))

		-- Multi-stage organic peristaltic reload animation (dip -> squeeze/pulse refill -> hydraulic snap).
		if t < 0.28 then
			local u = t / 0.28
			local s = u * u * (3 - 2 * u)
			reloadPos = Vector3.new(-0.24 * s, -0.34 * s, 0.16 * s)
			reloadRot = CFrame.Angles(-0.52 * s, 0.22 * s, 0.56 * s)
		elseif t < 0.72 then
			local u = (t - 0.28) / 0.44
			local pulse = math.sin(u * math.pi * 4)
			local throb = math.sin(u * math.pi)
			reloadPos = Vector3.new(
				-0.24 + pulse * 0.05,
				-0.34 - throb * 0.08 + pulse * 0.04,
				0.16 + pulse * 0.11
			)
			reloadRot =
				CFrame.Angles(-0.52 + pulse * 0.14, 0.22 - pulse * 0.10, 0.56 + pulse * 0.16)
		else
			local u = (t - 0.72) / 0.28
			local settle = 1 - u
			-- Subtle upward pump thrust + overshoot back to crisp hip/ADS lock.
			local thrust = math.sin(u * math.pi)
			reloadPos = Vector3.new(
				-0.24 * settle,
				-0.34 * settle + thrust * 0.14,
				0.16 * settle - thrust * 0.18
			)
			reloadRot = CFrame.Angles(
				-0.52 * settle + thrust * 0.18,
				0.22 * settle,
				0.56 * settle - thrust * 0.14
			)
		end

		-- Chamber fluid drain/refill glow pulse.
		local cCh = vmChambers[gunNow()]
		local baseCol = Color3.new(mode.color[1], mode.color[2], mode.color[3])
		local glowFactor = if t < 0.28
			then 0.25 + (1 - t / 0.28) * 0.45
			elseif t < 0.72 then 0.25 + ((t - 0.28) / 0.44) * 0.95
			else 1.0 + math.sin((t - 0.72) / 0.28 * math.pi) * 0.45
		local pulsedCol = Color3.new(
			math.clamp(baseCol.R * glowFactor, 0, 1),
			math.clamp(baseCol.G * glowFactor, 0, 1),
			math.clamp(baseCol.B * glowFactor, 0, 1)
		)
		vmChamber.Color = pulsedCol
		if cCh then
			cCh.Color = pulsedCol
		end
	end

	local aiming = inCombat and not modalOpen and not reloading and adsAction:GetState() == true
	Movement.enabled = not modalOpen and not dead
	Movement.calm = not inCombat
	Movement.aiming = aiming
	local bonus = Progression.bonus(classId, (player:GetAttribute("Level") or 1) :: number)
	Movement.speedMult = bonus.move * (if rallyActive then CombatMath.RALLY_SPEED_MULT else 1)
	local sliding = Movement.sliding
	local moving = Movement.grounded and Movement.velocity.Magnitude > 4

	adsAlpha += ((if aiming then 1 else 0) - adsAlpha) * math.min(1, dt * 16)
	slideAlpha += ((if sliding then 1 else 0) - slideAlpha) * math.min(1, dt * 16)

	-- Light head bob on the ground, almost gone while aiming.
	local lastStep = bobPhase // math.pi
	bobPhase += dt * (if moving and not sliding then 13 else 1.5)
	if moving and not sliding and bobPhase // math.pi > lastStep then
		Sfx.play("step", 0.13, 0.85 + math.random() * 0.15)
	end
	local bobScale = (1 - adsAlpha * 0.85)
		* (if moving and not sliding then 1 else 0)
		* Tuning.Feel.Bob
	local bobY = math.abs(math.sin(bobPhase)) * 0.12 * bobScale
	local bobX = math.cos(bobPhase * 0.5) * 0.08 * bobScale
	if hum then
		hum.CameraOffset = if inCombat
			then Vector3.new(bobX, slideAlpha * -2.15 + bobY, 0)
			else Vector3.zero
	end

	speedFov += (GunFeel.speedFov() - speedFov) * math.min(1, dt * 9)
	local baseFov = Tuning.Feel.FieldOfView + speedFov + (if rallyActive then 4 else 0)
	camera.FieldOfView = if mode then (baseFov + (mode.adsFov - baseFov) * adsAlpha) else baseFov
	local scopedIn = inCombat and not modalOpen and gun == "BCell" and adsAlpha > 0.65
	sniperScope.Visible = scopedIn
	if vmModels.BCell then
		for _, d in vmModels.BCell:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = if scopedIn
						or gun ~= "BCell"
						or not inCombat
						or modalOpen
					then 1
					else (if string.find(string.lower(d.Name), "lens", 1, true)
						then 0.25
						else 0)
			end
		end
	end

	if now >= hitmarkerUntil then
		hitmarker.Visible = false
	end
	muzzleLight.Enabled = now < muzzleFlashUntil

	local gunOffset = GunFeel.update(dt, camera, adsAlpha, inCombat)
	local cf = camera.CFrame
	local hipPos = Vector3.new(0.82, -0.68, -1.65)
	local adsPos = Vector3.new(0.0, -0.84, -1.75)
	local slideTilt = slideAlpha * 0.28
	local vmCf = cf
		* CFrame.new(
			hipPos:Lerp(adsPos, adsAlpha)
				+ Vector3.new(-slideAlpha * 0.10 + bobX * 0.4, -slideAlpha * 0.14 + bobY * 0.4, 0)
				+ reloadPos
		)
		* gunOffset
		* CFrame.Angles(slideTilt * 0.15, 0, -slideTilt * 0.65)
		* reloadRot

	local activeVm = vmModels[gun]
	if activeVm then
		activeVm:PivotTo(vmCf * CFrame.Angles(0, math.rad(180), 0))
	else
		vmReceiver.CFrame = vmCf
		vmChamber.CFrame = vmCf * CFrame.new(0, 0.18, -0.1)
	end
	vmMuzzleFlash.CFrame = vmCf * CFrame.new(MUZZLES[gun] or MUZZLES.Macrophage)

	if localFireCooldown > 0 then
		localFireCooldown -= dt
	end
	if
		inCombat
		and not modalOpen
		and fireAction:GetState() == true
		and localFireCooldown <= 0
		and player:GetAttribute("Reloading") ~= true
		and ((player:GetAttribute("Ammo") or 0) > 0 or (string.find(
			tostring(player:GetAttribute("Perks")),
			"blood_price"
		) and hum and hum.Health > 2))
		and mode
	then
		local savageActive = serverNow < ((player:GetAttribute("SavageUntil") or 0) :: number)
		-- Adding keeps the leftover part of a frame, so fire rate does not depend on frame rate.
		localFireCooldown += CombatMath.getEffectiveFireCooldown(
			mode.fireCooldown / bonus.fire,
			rallyActive or savageActive,
			parseOwnedSet(),
			if hum then hum.Health / math.max(1, hum.MaxHealth) else 1
		)
		muzzleFlashUntil = now + 0.045
		GunFeel.kick(mode, adsAlpha)
		GunFeel.fire(mode, cf, vmMuzzleFlash.Position)
		muzzleSplat.Color = ColorSequence.new(vmChamber.Color:Lerp(Color3.new(1, 1, 1), 0.35))
		muzzleSplat:Emit(1)
		Sfx.play(`gun_{gun}`, 0.75 * Tuning.Sound.Guns, 0.95 + math.random() * 0.05)
		fireRemote:FireServer(cf.Position, cf.LookVector)
		if mode.kick then
			Movement.launch(Movement.velocity - cf.LookVector * mode.kick)
		end
	end
end)
