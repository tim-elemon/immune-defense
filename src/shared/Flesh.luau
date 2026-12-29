--!strict
-- Poses the arena's living parts from OrganMotion. Parts carry the tag "Flesh" and their resting CFrame, and
-- keep still in the replicated world: each client moves its own copy, the server moves a private one for hit tests.
local Workspace = game:GetService("Workspace")

local OrganMotion = require(script.Parent:WaitForChild("OrganMotion"))
local A = require(script.Parent:WaitForChild("Tuning")).Arena

local Flesh = {}
Flesh.TAG = "Flesh"

export type Entry = {
	part: BasePart,
	home: CFrame,
	kind: OrganMotion.Kind,
	hangs: boolean,
	solid: boolean,
	moved: Vector3, -- last offset from home, and when
	movedAt: number,
}

function Flesh.mark(part: BasePart, kind: OrganMotion.Kind, hangs: boolean?)
	part:SetAttribute("Home", part.CFrame)
	part:SetAttribute("FleshKind", kind)
	part:SetAttribute("Hangs", hangs == true)
	part:AddTag(Flesh.TAG)
end

-- Fixes a decoration to the flesh it grows on. The engine then moves it for free.
function Flesh.attach(piece: BasePart, flesh: BasePart)
	local weld = Instance.new("Weld")
	weld.Part0 = flesh
	weld.Part1 = piece
	weld.C0 = flesh.CFrame:ToObjectSpace(piece.CFrame)
	weld.Parent = piece
	piece.Massless = true
	piece.Anchored = false
end

function Flesh.entry(part: BasePart): Entry
	return {
		part = part,
		home = part:GetAttribute("Home") :: CFrame,
		kind = part:GetAttribute("FleshKind") :: OrganMotion.Kind,
		hangs = part:GetAttribute("Hangs") == true,
		solid = part.CanCollide,
		moved = Vector3.zero,
		movedAt = 0,
	}
end

-- Starts the slow move to another floor layout, for everyone.
function Flesh.setLayout(layout: number, now: number)
	Workspace:SetAttribute("LayoutFrom", Workspace:GetAttribute("LayoutTo") or 1)
	Workspace:SetAttribute("LayoutTo", layout)
	Workspace:SetAttribute("LayoutAt", now)
end

local function layoutBlend(now: number): (number, number, number)
	local u = (now - ((Workspace:GetAttribute("LayoutAt") or 0) :: number)) / A.LayoutTime
	u = math.clamp(u, 0, 1)
	return (Workspace:GetAttribute("LayoutFrom") or 1) :: number,
		(Workspace:GetAttribute("LayoutTo") or 1) :: number,
		u * u * (3 - 2 * u)
end

-- How far the floor at (x, z) is above its resting height right now.
function Flesh.floorOffset(stageId: string, x: number, z: number, now: number): number
	if Workspace:GetAttribute("ArenaStill") then
		return 0
	end
	local from, to, u = layoutBlend(now)
	return OrganMotion.floorHeight(stageId, x, z, now * A.Speed) * A.Motion
		+ OrganMotion.relief(from, x, z) * (1 - u)
		+ OrganMotion.relief(to, x, z) * u
end

-- The same for any point of living flesh: how far it is from its resting place right now.
function Flesh.shift(stageId: string, kind: OrganMotion.Kind, p: Vector3, now: number): Vector3
	if kind == "floor" then
		return Vector3.yAxis * Flesh.floorOffset(stageId, p.X, p.Z, now)
	elseif Workspace:GetAttribute("ArenaStill") then
		return Vector3.zero
	end
	local x, y, z = OrganMotion.offset(stageId, kind, p.X, p.Y, p.Z, now * A.Speed)
	return Vector3.new(x, y, z) * A.Motion
end

local NEAR = 110

-- Pass `viewer` on a client: distant flesh then moves every second frame, and solid flesh nearby gets its real
-- velocity, so whoever stands on it is carried along.
local turn = 0
function Flesh.pose(
	world: WorldRoot,
	entries: { Entry },
	stageId: string,
	now: number,
	viewer: Vector3?
)
	-- Somebody in the squad turned the movement off: everything stays at its resting place.
	if Workspace:GetAttribute("ArenaStill") then
		return
	end
	local from, to, u = layoutBlend(now)
	local t = now * A.Speed
	local parts, frames = {}, {}
	turn = 1 - turn
	for i, e in entries do
		local p = e.home.Position
		local near = viewer ~= nil and (p - viewer).Magnitude < NEAR
		if viewer and not near and i % 2 == turn then
			continue
		end
		local dx, dy, dz = OrganMotion.offset(stageId, e.kind, p.X, p.Y, p.Z, t)
		dx, dy, dz = dx * A.Motion, dy * A.Motion, dz * A.Motion
		if e.kind == "floor" then
			dy += OrganMotion.relief(from, p.X, p.Z) * (1 - u) + OrganMotion.relief(to, p.X, p.Z) * u
		end
		local move = Vector3.new(dx, dy, dz)
		local frame = e.home + move
		if e.hangs then
			frame *= CFrame.Angles(
				0.07 * A.Motion * math.sin(t * 0.72 + p.X),
				0,
				0.07 * A.Motion * math.cos(t * 0.58 + p.Z)
			)
		end
		table.insert(parts, e.part)
		table.insert(frames, frame)
		if near and e.solid and now > e.movedAt then
			local velocity = (move - e.moved) / (now - e.movedAt)
			-- A hitch or a rebuilt arena must not fling anyone.
			e.part.AssemblyLinearVelocity = if velocity.Magnitude < 40
				then velocity
				else Vector3.zero
		end
		e.moved = move
		e.movedAt = now
	end
	world:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

return Flesh
