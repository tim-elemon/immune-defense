--!strict
-- The level 10 ultimate: its key, and a disc beside the ability that fills while it recovers. What it does is up to the
-- server, in the class's kit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local GunFeel = require(script.Parent:WaitForChild("GunFeel"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local me = Players.LocalPlayer
local hud = me:WaitForChild("PlayerGui"):WaitForChild("ImmuneHud")
local menuLayer = hud:WaitForChild("ModalCursorUnlock") :: GuiObject

local action = Instance.new("InputAction")
action.Name = "Ultimate"
action.Type = Enum.InputActionType.Bool
for _, key in { Enum.KeyCode.Q, Enum.KeyCode.ButtonR3 } do
	local binding = Instance.new("InputBinding")
	binding.KeyCode = key
	binding.Parent = action
end
action.Parent = ReplicatedStorage:WaitForChild("ImmuneDefenseControls")

-- Swallow is full: the same key spits it all out again, whatever the cooldown says.
local function full(): boolean
	return string.find(tostring(me:GetAttribute("Chips")), "swallow:", 1, true) ~= nil
end

local useRemote = Remotes.waitFor("UseUltimate")
action.Pressed:Connect(function()
	if not menuLayer.Visible and me:GetAttribute("IsDead") ~= true then
		local cf = Workspace.CurrentCamera.CFrame
		if full() then
			GunFeel.kick({ recoilKick = 0.6, recoilPitch = 0.05 }, 0)
			Sfx.play("strike_cast", 0.9)
		end
		useRemote:FireServer(cf.Position, cf.LookVector)
	end
end)

local disc = Instance.new("Frame")
disc.Name = "UltimateDisc"
disc.Position = UDim2.fromOffset(296, 66)
disc.Size = UDim2.fromOffset(78, 78)
disc.BackgroundColor3 = Color3.new(1, 1, 1)
disc.Visible = false
disc.Parent = hud:WaitForChild("Vitals")
UiStyle.corner(disc, 39)
local rim = UiStyle.stroke(disc, C.FleshBorder, 3, 0.05)
local fill = Instance.new("UIGradient")
fill.Rotation = -90 -- from the bottom up
fill.Parent = disc

local function text(size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size, label.Position = size, position
	label.BackgroundTransparency = 1
	label.Font = UiStyle.FONT_TITLE
	label.TextSize = textSize
	label.TextColor3 = C.Text
	label.TextStrokeColor3 = C.Ink
	label.TextStrokeTransparency = 0.15
	label.Parent = disc
	return label
end
local count = text(UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), 22)
local name = text(UDim2.fromOffset(120, 16), UDim2.new(0.5, 0, 1, 16), 11)
name.Name = "UltName"
local key = text(UDim2.fromOffset(26, 22), UDim2.new(0.5, 0, 0, -8), 13)
key.BackgroundTransparency = 0
key.BackgroundColor3 = C.Gold
key.TextColor3 = C.Ink
key.TextStrokeTransparency = 1
UiStyle.corner(key, 7)

local tint = C.Gold
local function refresh()
	local id = tostring(me:GetAttribute("Ultimate") or "")
	local classId = tostring(me:GetAttribute("ClassId"))
	disc.Visible = id ~= ""
	local track = Progression.TRACKS[classId]
	for _, choice in if track then track.choices[10] else {} do
		if choice.id == id then
			name.Text = string.upper(choice.name)
		end
	end
	local def = Classes.getClass(classId)
	if def then
		local c = def.modes[def.modeOrder[1]].color
		tint = Color3.new(c[1], c[2], c[3])
	end
end
me:GetAttributeChangedSignal("Ultimate"):Connect(refresh)
me:GetAttributeChangedSignal("ClassId"):Connect(refresh)
refresh()

local function number(attribute: string): number
	return (me:GetAttribute(attribute) or 0) :: number
end
local startedAt, wasReady = 0, true
me:GetAttributeChangedSignal("UltReadyAt"):Connect(function()
	startedAt = Workspace:GetServerTimeNow()
end)

RunService.RenderStepped:Connect(function()
	if not disc.Visible then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local readyAt, lasts = number("UltReadyAt"), number("UltUntil") - now
	local spits = full()
	local ready = spits or now >= readyAt
	local share = if ready then 1 else math.clamp((now - startedAt) / (readyAt - startedAt), 0, 1)
	local color = if lasts > 0 or spits
		then C.Gold
		else tint:Lerp(C.Ink, if ready then 0.25 else 0.55)
	-- A gradient needs its steps in order, a little apart.
	local edge = math.clamp(share, 0.01, 0.98)
	fill.Color = if share >= 1
		then ColorSequence.new(color)
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(edge, color),
			ColorSequenceKeypoint.new(edge + 0.01, C.Glass),
			ColorSequenceKeypoint.new(1, C.Glass),
		})
	rim.Color = if ready or lasts > 0 then C.Gold else C.FleshBorder
	count.Text = if lasts > 0
		then tostring(math.ceil(lasts))
		elseif spits then "SPIT"
		elseif ready then ""
		else tostring(math.ceil(readyAt - now))
	key.Text = UiStyle.keyHint("Q")
	key.Visible = key.Text ~= ""
	if ready and not wasReady then
		Sfx.play("chime", 0.25)
	end
	wasReady = ready
end)
