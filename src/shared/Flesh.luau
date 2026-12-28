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
	last: Vector3,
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
	local home = part:GetAttribute("Home") :: CFrame
	return {
		part = part,
		home = home,
		kind = part:GetAttribute("FleshKind") :: OrganMotion.Kind,
		hangs = part:GetAttribute("Hangs") == true,
		last = home.Position,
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
	local from, to, u = layoutBlend(now)
	return OrganMotion.floorHeight(stageId, x, z, now * A.Speed) * A.Motion
		+ OrganMotion.relief(from, x, z) * (1 - u)
		+ OrganMotion.relief(to, x, z) * u
end

-- With dt, also gives solid parts their real velocity, so whoever stands on them is carried along.
function Flesh.pose(world: WorldRoot, entries: { Entry }, stageId: string, now: number, dt: number?)
	local from, to, u = layoutBlend(now)
	local t = now * A.Speed
	local parts, frames = table.create(#entries), table.create(#entries)
	for i, e in entries do
		local p = e.home.Position
		local dx, dy, dz = OrganMotion.offset(stageId, e.kind, p.X, p.Y, p.Z, t)
		dx, dy, dz = dx * A.Motion, dy * A.Motion, dz * A.Motion
		if e.kind == "floor" then
			dy += OrganMotion.relief(from, p.X, p.Z) * (1 - u) + OrganMotion.relief(to, p.X, p.Z) * u
		end
		local pos = p + Vector3.new(dx, dy, dz)
		parts[i] = e.part
		frames[i] = CFrame.new(pos) * e.home.Rotation
		if e.hangs then
			frames[i] *= CFrame.Angles(
				0.07 * A.Motion * math.sin(t * 0.72 + p.X),
				0,
				0.07 * A.Motion * math.cos(t * 0.58 + p.Z)
			)
		end
		if dt and e.part.CanCollide then
			local velocity = (pos - e.last) / dt
			-- A hitch or a rebuilt arena must not fling anyone.
			e.part.AssemblyLinearVelocity = if velocity.Magnitude < 40
				then velocity
				else Vector3.zero
		end
		e.last = pos
	end
	world:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

return Flesh
