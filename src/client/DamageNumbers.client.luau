--!strict
-- The numbers that pop out of what you hit. Only your own damage, sent by the server in small batches. Everything that
-- hits one enemy in quick succession adds up in one number, so that fast guns and burns do not make a cloud.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local N = require(Shared:WaitForChild("Tuning")).Numbers
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local me = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "DamageNumbers"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = -1 -- behind the HUD
gui.Parent = me:WaitForChild("PlayerGui")

type Number = {
	label: TextLabel,
	enemy: number,
	at: Vector3,
	amount: number,
	weak: boolean,
	born: number,
	hitAt: number,
	lean: number,
}
local shown: { Number } = {}
local spare: { TextLabel } = {}

local function newLabel(): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(160, 60)
	label.BackgroundTransparency = 1
	label.Font = UiStyle.FONT_TITLE
	label.TextStrokeColor3 = C.Ink
	label.Parent = gui
	return label
end

local function drop(i: number)
	local n = table.remove(shown, i) :: Number
	n.label.Visible = false
	table.insert(spare, n.label)
end

Remotes.waitFor("Damage").OnClientEvent:Connect(function(hits: { any })
	local now = os.clock()
	for _, hit in hits do
		local enemy, at, amount, weak = hit[1], hit[2], hit[3], hit[4]
		local n: Number? = nil
		for _, other in shown do
			if other.enemy == enemy and now - other.hitAt < N.Merge then
				n = other
			end
		end
		if not n then
			if #shown >= N.Most then
				drop(1)
			end
			n = {
				label = table.remove(spare) or newLabel(),
				enemy = enemy,
				at = at,
				amount = 0,
				weak = false,
				born = now,
				hitAt = now,
				lean = math.random() * 2 - 1,
			}
			table.insert(shown, n :: Number)
		end
		local number = n :: Number
		number.at, number.hitAt = at, now
		number.amount += amount
		number.weak = weak -- the latest hit decides, so that a string of body shots does not stay gold
	end
end)

RunService.RenderStepped:Connect(function()
	local now, camera = os.clock(), Workspace.CurrentCamera
	local choice = me:GetAttribute("ComfortNumbers")
	local size = N.Size
		* (if choice == "large" then N.Large elseif choice == "small" then N.Small else 1)
	for i = #shown, 1, -1 do
		local n = shown[i]
		local age = now - n.hitAt
		if age > N.Life then
			drop(i)
			continue
		end
		local spot = camera:WorldToViewportPoint(n.at + Vector3.new(0, 2.5, 0))
		local label = n.label
		label.Visible = spot.Z > 0
		if spot.Z <= 0 then
			continue
		end
		local gone = math.max(0, (age - N.Life * 0.55) / (N.Life * 0.45))
		local pop = 1 + 0.5 * math.max(0, 1 - age / 0.12)
		local rise = 14 + 34 * (1 - (1 - math.min(1, age / N.Life)) ^ 2)
		-- Bigger for a bigger share of a pathogen, but never tiny or huge.
		local weight = math.clamp(0.8 + math.log10(math.max(1, n.amount)) * 0.22, 0.8, 1.45)
		label.Position = UDim2.fromOffset(spot.X + n.lean * (16 + 14 * age), spot.Y - rise)
		label.TextSize = size * weight * pop * (if n.weak then 1.3 else 1)
		label.TextColor3 = if n.weak then C.Gold else C.Text
		label.Rotation = n.lean * 7
		label.Text = tostring(math.max(1, math.round(n.amount)))
		label.TextTransparency, label.TextStrokeTransparency = gone, 0.1 + gone * 0.9
	end
end)
