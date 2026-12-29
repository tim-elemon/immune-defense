--!strict
-- The giant scientist in the testing lab leans over the dish and slowly watches you. Only looks, only on this client.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local L = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning")).Lab

local NECK = Vector3.new(0, 145, -425) -- from the middle of the dish, in studs
local MOVES = { head = true, eye = true, glass_lens = true, giant = true }
local EYES = { eye_left = true, eye_right = true, head_whites = true }

type Piece = { part: BasePart, from: CFrame, size: Vector3, head: boolean, eye: boolean }

local function watch(scene: Model)
	local center = scene:GetPivot()
	local neck = center * CFrame.new(NECK)
	local pieces: { Piece } = {}
	for _, part in scene:GetChildren() do
		local group = string.match(part.Name, "^[^_]+") or ""
		if part:IsA("BasePart") and (MOVES[group] or MOVES[part.Name]) then
			table.insert(pieces, {
				part = part,
				from = neck:ToObjectSpace(part.CFrame),
				size = part.Size,
				head = group ~= "giant",
				eye = EYES[part.Name] == true,
			})
		end
	end
	local yaw, pitch = 0, -0.4
	local blinkAt = os.clock() + 3
	local step: RBXScriptConnection
	step = RunService.RenderStepped:Connect(function(dt)
		if not scene.Parent then
			step:Disconnect()
			return
		end
		local much = if GuiService.ReducedMotionEnabled then 0 else L.Watch
		local t = os.clock()
		local to = neck:PointToObjectSpace((Workspace.CurrentCamera :: Camera).CFrame.Position)
		-- The dish lies towards +Z. Large heads turn slowly; the eyes get there first.
		local wantYaw = math.clamp(math.atan2(to.X, to.Z), -0.6, 0.6) * much
		local wantPitch = math.clamp(math.atan2(to.Y - 60, math.abs(to.Z)), -0.75, -0.2)
		local pace = 1 - math.exp(-dt * 0.9)
		yaw += (wantYaw - yaw) * pace
		pitch += (wantPitch - pitch) * pace
		local breath = math.sin(t * 0.8) * much
		local body = neck * CFrame.new(0, breath * 2.5, 0) * CFrame.Angles(breath * 0.006, 0, 0)
		local head = body
			* CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(-pitch, 0, math.sin(t * 0.37) * 0.05 * much)
		if t > blinkAt + 0.14 then
			blinkAt = t + 2.5 + math.random() * 4
		end
		local shut = t > blinkAt
		for _, p in pieces do
			local at = (if p.head then head else body) * p.from
			if p.eye then
				p.part.Size = if shut then p.size * Vector3.new(1, 0.12, 1) else p.size
				if p.part.Name ~= "head_whites" then
					at *= CFrame.new((wantYaw - yaw) * 14, (wantPitch - pitch) * 14, 0)
				end
			end
			p.part.CFrame = at
		end
	end)
end

local function look(arena: Instance)
	local scene = arena:WaitForChild("LabScene", 10)
	if scene then
		task.wait(1) -- until all of it has arrived
		watch(scene :: Model)
	end
end
Workspace.ChildAdded:Connect(function(child)
	if child.Name == "ImmuneArena" then
		look(child)
	end
end)
local arena = Workspace:FindFirstChild("ImmuneArena")
if arena then
	look(arena)
end
