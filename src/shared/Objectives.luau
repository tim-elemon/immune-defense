--!strict
-- The tasks that come with some waves. What each one does is in src/server/ObjectiveRules.luau, its numbers in
-- Tuning.Objectives.
local T = require("./Tuning").Objectives

export type Def = { id: string, name: string, goal: string }

local Objectives = {}

Objectives.LIST = {
	{ id = "second_front", name = "SECOND FRONT", goal = "Protect the lymph node" },
	{
		id = "hemorrhage",
		name = "HEMORRHAGE",
		goal = "Close the wounds by hand, or shoot them shut",
	},
	{
		id = "oxygen_run",
		name = "OXYGEN RUN",
		goal = "Carry red blood cells from the arteries to the organ",
	},
	{ id = "tumor", name = "TUMOR", goal = "Kill every tumor cell, also where it spreads to" },
	{
		id = "gene_splice",
		name = "GENE SPLICE",
		goal = "Bring the strand its partners: C with G, A with T (in RNA: A with U)",
	},
	{
		id = "nerve_relay",
		name = "NERVE RELAY",
		goal = "Carry the signal from nerve to nerve before it fades",
	},
	{
		id = "plaque",
		name = "PLAQUE",
		goal = "Break the deposits. They grow back when you stop shooting",
	},
	{
		id = "pacemaker",
		name = "PACEMAKER",
		goal = "Stay close to it, and jump over its beats",
	},
} :: { Def }

function Objectives.getById(id: string): Def?
	for _, def in Objectives.LIST do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- One that has not come up in this match. `roll` is a random number from 0 to 1.
function Objectives.choose(used: { [string]: boolean }, roll: number): Def?
	local left = {}
	for _, def in Objectives.LIST do
		if def.id == T.Only then
			return def
		elseif not used[def.id] then
			table.insert(left, def)
		end
	end
	return left[math.clamp(math.ceil(roll * #left), 1, math.max(1, #left))]
end

return Objectives
