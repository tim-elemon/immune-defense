--!strict
-- Switches for players who are overwhelmed by the arena (hold it still, no tight clusters of bumps), and for how much
-- the screen shows (damage numbers, border). They show while you stand at a patient's bed. Stillness is for the whole squad, because the floor is shared;
-- the smooth look is only on this device.
local MaterialService = game:GetService("MaterialService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Comfort = require(Shared:WaitForChild("Comfort"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local me = Players.LocalPlayer
local setComfort = Remotes.waitFor("SetComfort")

local GLASS, CYAN, PALE =
	Color3.fromRGB(8, 20, 26), Color3.fromRGB(110, 226, 236), Color3.fromRGB(226, 246, 248)
local OFF = Color3.fromRGB(255, 196, 110)

-- The smooth look. The liver's pebbles become the lungs' soft folds in the liver's colours.
local PEBBLES, FOLDS = "HepaticTissue", "AlveolarMembrane"
local RUST = Color3.new(1, 0.76, 0.6)
local CLUSTERED = { Villus = true, VillusTip = true, Lipid = true, growth = true }

local function smooth(inst: Instance)
	if inst:IsA("BasePart") then
		if inst.MaterialVariant == PEBBLES then
			local folds = MaterialService:FindFirstChild(FOLDS) :: MaterialVariant?
			if folds then
				local c = inst.Color
				inst.Color = Color3.new(c.R * RUST.R, c.G * RUST.G, c.B * RUST.B)
				inst.Material = folds.BaseMaterial
				inst.MaterialVariant = FOLDS
				local pebbles = MaterialService:FindFirstChild(PEBBLES)
				if pebbles then
					(folds :: any).EmissiveTint = (pebbles :: any).EmissiveTint
				end
			end
		end
		local model = inst.Parent
		if CLUSTERED[inst.Name] or (model and CLUSTERED[model.Name]) then
			inst.LocalTransparencyModifier = 1
		end
	elseif
		inst:IsA("ParticleEmitter")
		and string.find(inst.Parent and inst.Parent.Name or "", "BubbleVent")
	then
		inst.Enabled = false
	end
end

local watching: RBXScriptConnection?
local function applyLook()
	local arena = Workspace:FindFirstChild("ImmuneArena")
	if not arena then
		return
	end
	if me:GetAttribute("ComfortSmooth") then
		watching = watching or arena.DescendantAdded:Connect(smooth)
		for _, inst in arena:GetDescendants() do
			smooth(inst)
		end
	elseif watching then
		-- Only happens in the lobby, where nothing but the growths was changed.
		watching:Disconnect()
		watching = nil
		for _, inst in arena:GetDescendants() do
			if inst:IsA("BasePart") then
				inst.LocalTransparencyModifier = 0
			end
		end
	end
end
me:GetAttributeChangedSignal("ComfortSmooth"):Connect(applyLook)
Workspace.ChildAdded:Connect(function(child)
	if child.Name == "ImmuneArena" then
		applyLook()
	end
end)
applyLook()

local gui = Instance.new("ScreenGui")
gui.Name = "ComfortSwitches"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = me:WaitForChild("PlayerGui")
UiStyle.fitToScreen(gui, Vector2.new(900, 420))

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -18 - UiStyle.EDGE)
panel.Size = UDim2.fromOffset(430, 220)
panel.BackgroundColor3 = GLASS
panel.BackgroundTransparency = 0.12
panel.Parent = gui
UiStyle.stroke(panel, CYAN, 2, 0.2)

local function label(text: string, pos: UDim2, size: UDim2, font: Enum.Font, textSize: number)
	local l = Instance.new("TextLabel")
	l.Position, l.Size = pos, size
	l.BackgroundTransparency = 1
	l.Font, l.TextSize = font, textSize
	l.TextColor3 = PALE
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = panel
	return l
end
label("COMFORT", UDim2.fromOffset(16, 8), UDim2.fromOffset(300, 20), Enum.Font.Michroma, 13).TextColor3 =
	CYAN

local function switch(y: number, text: string, attr: string): () -> ()
	label(text, UDim2.fromOffset(16, y), UDim2.fromOffset(260, 40), Enum.Font.RobotoMono, 16)
	local button = Instance.new("TextButton")
	button.Position = UDim2.fromOffset(284, y + 1)
	button.Size = UDim2.fromOffset(132, 38)
	button.BackgroundColor3 = GLASS
	button.Font = Enum.Font.Michroma
	button.TextSize = 12
	button.Parent = panel
	local rim = UiStyle.stroke(button, CYAN, 1.5, 0)
	button.Activated:Connect(function()
		local values = Comfort.VALUES[attr]
		local at = table.find(values, me:GetAttribute(attr) :: any) or 1
		setComfort:FireServer(attr, values[at % #values + 1])
	end)
	return function()
		local value = me:GetAttribute(attr) or Comfort.VALUES[attr][1]
		if typeof(value) == "string" then
			button.Text = string.upper(value)
			button.TextColor3 = if value == "off" then OFF else CYAN
			rim.Color = button.TextColor3
			return
		end
		local off = value == true
		local squad = attr == "ComfortStill" and not off and me:GetAttribute("OnBed") == "still"
		button.Text = if off then "OFF" elseif squad then "OFF FOR SQUAD" else "ON"
		button.TextColor3 = if off or squad then OFF else CYAN
		rim.Color = button.TextColor3
	end
end
local rows = {
	switch(32, "Arena movement", "ComfortStill"),
	switch(78, "Clustered textures", "ComfortSmooth"),
	switch(124, "Damage numbers", "ComfortNumbers"),
	switch(170, "Screen border", "ComfortBorder"),
}

local function refresh()
	gui.Enabled = me:GetAttribute("OnBed") ~= nil
	for _, show in rows do
		show()
	end
end
me:GetAttributeChangedSignal("OnBed"):Connect(refresh)
for attr in Comfort.VALUES do
	me:GetAttributeChangedSignal(attr):Connect(refresh)
end
refresh()
