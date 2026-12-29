--!strict
-- The B-Cell's ability: a tap marks the species under the crosshair, holding it strikes all marked ones. Shows the marks,
-- on the enemies (only to this player) and above the ability icon. The server decides what is marked and struck.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local P = require(Shared:WaitForChild("Tuning")).Perks
local Remotes = require(Shared:WaitForChild("Remotes"))
local WaveState = require(Shared:WaitForChild("WaveState"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local me = Players.LocalPlayer
local hud = me:WaitForChild("PlayerGui"):WaitForChild("ImmuneHud")
local menuLayer = hud:WaitForChild("ModalCursorUnlock") :: GuiObject
local action = ReplicatedStorage:WaitForChild("ImmuneDefenseControls"):WaitForChild("Ability")
local useRemote = Remotes.waitFor("UseAbility")

local slots = Instance.new("Frame")
slots.Name = "Marks"
slots.Position = UDim2.fromOffset(158, -4) -- right of the level strip
slots.Size = UDim2.fromOffset(280, 18)
slots.BackgroundTransparency = 1
slots.Parent = hud:WaitForChild("Vitals")
local row = Instance.new("UIListLayout")
row.FillDirection = Enum.FillDirection.Horizontal
row.Padding = UDim.new(0, 4)
row.Parent = slots

local bar = Instance.new("Frame") -- fills while the ability is held
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0.5, 34)
bar.Size = UDim2.fromOffset(64, 6)
bar.BackgroundColor3 = C.Ink
bar.BackgroundTransparency = 0.3
bar.Visible = false
bar.Parent = hud
UiStyle.corner(bar, 3)
local fill = Instance.new("Frame")
fill.BackgroundColor3 = C.Accent
fill.BorderSizePixel = 0
fill.Parent = bar
UiStyle.corner(fill, 3)

local marked: { [string]: boolean } = {}
local tags: { [Instance]: BillboardGui } = {}

local function tag(enemy: Instance)
	local def = WaveState.ENEMIES[enemy.Name]
	local on = def and marked[def.kin or def.id] == true
	local gui = tags[enemy]
	if on and not gui then
		local new = Instance.new("BillboardGui")
		new.Name = "CloneMark"
		new.AlwaysOnTop = true
		new.LightInfluence = 0
		new.Size = UDim2.fromOffset(20, 20)
		new.StudsOffsetWorldSpace = Vector3.new(0, 1.6 * def.sizeScale + 1, 0)
		local gem = Instance.new("Frame")
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		gem.Position = UDim2.fromScale(0.5, 0.5)
		gem.Size = UDim2.fromScale(0.62, 0.62)
		gem.Rotation = 45
		gem.BackgroundColor3 = C.Accent
		gem.Parent = new
		UiStyle.stroke(gem, C.Ink, 1.5, 0.1)
		new.Adornee = enemy:WaitForChild("Body", 5) :: BasePart -- on a model alone it would not show
		new.Parent = enemy
		tags[enemy] = new
	elseif gui and not on then
		gui:Destroy()
		tags[enemy] = nil
	end
end

local function tagAll()
	for _, enemy in Workspace:GetChildren() do
		if enemy:GetAttribute("IsEnemy") then
			tag(enemy)
		end
	end
end
Workspace.ChildAdded:Connect(function(child)
	if child:GetAttribute("IsEnemy") then
		tag(child)
	end
end)
Workspace.ChildRemoved:Connect(function(child)
	tags[child] = nil
end)

local function refresh()
	table.clear(marked)
	for _, old in slots:GetChildren() do
		if old:IsA("GuiObject") then
			old:Destroy()
		end
	end
	local isB = me:GetAttribute("ClassId") == "BCell"
	local list = string.split(tostring(me:GetAttribute("Marks") or ""), ",")
	local owned = tostring(me:GetAttribute("OwnedAdaptationIds") or "")
	local most = P.Marks + (if string.find(owned, "isotype_switch") then 1 else 0)
	for i = 1, if isB then most else 0 do
		local def = WaveState.ENEMIES[list[i] or ""]
		local slot = Instance.new("TextLabel")
		slot.Size = UDim2.fromOffset(44, 18)
		slot.AutomaticSize = Enum.AutomaticSize.X
		slot.BackgroundColor3 = if def then C.Accent else C.Ink
		slot.BackgroundTransparency = if def then 0.1 else 0.55
		slot.TextColor3 = C.Ink
		slot.Font = UiStyle.FONT_TITLE
		slot.TextSize = 10
		slot.Text = if def then ` {def.label} ` else ""
		slot.LayoutOrder = i
		slot.Parent = slots
		UiStyle.corner(slot, 9)
		UiStyle.stroke(slot, C.Accent, 1, if def then 0.1 else 0.6)
		if def then
			marked[def.id] = true
		end
	end
	tagAll()
end
for _, name in { "ClassId", "Marks", "OwnedAdaptationIds" } do
	me:GetAttributeChangedSignal(name):Connect(refresh)
end
refresh()

local heldSince: number? = nil
local function use(held: boolean)
	heldSince = nil
	local cf = (Workspace.CurrentCamera :: Camera).CFrame
	useRemote:FireServer(cf.Position, cf.LookVector, held)
end
local function free(): boolean
	return me:GetAttribute("ClassId") == "BCell"
		and me:GetAttribute("IsDead") ~= true
		and not menuLayer.Visible
end
action.Pressed:Connect(function()
	heldSince = if free() then os.clock() else nil
end)
action.Released:Connect(function()
	if heldSince and free() then
		use(false)
	end
	heldSince = nil
end)

RunService.RenderStepped:Connect(function()
	local time = if heldSince and free() then os.clock() - heldSince else 0
	bar.Visible = time > 0.1 -- a tap never shows it
	fill.Size = UDim2.fromScale(math.min(1, time / P.HoldTime), 1)
	if time >= P.HoldTime then
		use(true)
	end
end)
