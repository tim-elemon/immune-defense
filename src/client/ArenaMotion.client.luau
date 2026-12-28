--!strict
-- Moves the living arena on this device every frame, from the shared clock.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Flesh = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Flesh"))

local entries: { Flesh.Entry } = {}

local function add(part: Instance)
	if part:IsA("BasePart") then
		table.insert(entries, Flesh.entry(part))
	end
end
CollectionService:GetInstanceAddedSignal(Flesh.TAG):Connect(add)
for _, part in CollectionService:GetTagged(Flesh.TAG) do
	add(part)
end

RunService.RenderStepped:Connect(function()
	for i = #entries, 1, -1 do
		if not entries[i].part:IsDescendantOf(Workspace) then
			entries[i] = entries[#entries]
			entries[#entries] = nil
		end
	end
	local stageId = tostring(Workspace:GetAttribute("StageId") or "heart")
	Flesh.pose(
		Workspace,
		entries,
		stageId,
		Workspace:GetServerTimeNow(),
		Workspace.CurrentCamera.CFrame.Position
	)
end)
