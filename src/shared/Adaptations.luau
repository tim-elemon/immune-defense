--!strict

export type Adaptation = {
	id: string,
	name: string,
	description: string,
}

local Adaptations = {}

Adaptations.POOL = {
	{
		id = "sticky_pseudopods",
		name = "Sticky Pseudopods",
		description = "Cytokine hits briefly pin the first enemy in place.",
	},
	{
		id = "triage_splash",
		name = "Triage Splash",
		description = "Repair hits on a teammate pulse healing to other nearby allies.",
	},
	{
		id = "phagocytic_chain",
		name = "Phagocytic Chain",
		description = "Phagocyte kills split into 2 mini-globs targeting nearby foes.",
	},
	{
		id = "cross_presentation",
		name = "Cross-Presentation",
		description = "Phagocyte detonates a burst mark on Cytokine-slowed enemies.",
	},
	{
		id = "overclocked_golgi",
		name = "Overclocked Golgi",
		description = "Switching ammo fires a free pulse of the previous mode (3s CD).",
	},
	{
		id = "mucus_trap",
		name = "Mucus Trap",
		description = "Cytokine splashes leave a lingering slow puddle on the floor.",
	},
} :: { Adaptation }

local BY_ID: { [string]: Adaptation } = {}
for _, item in Adaptations.POOL do
	BY_ID[item.id] = item
end

function Adaptations.getById(id: string): Adaptation?
	return BY_ID[id]
end

-- Returns up to 3 distinct adaptations not already in ownedSet.
-- rng: optional () -> number in [0, 1) for deterministic tests.
function Adaptations.pickThree(
	ownedSet: { [string]: boolean },
	rng: (() -> number)?
): { Adaptation }
	local available: { Adaptation } = {}
	for _, item in Adaptations.POOL do
		if not ownedSet[item.id] then
			table.insert(available, item)
		end
	end

	local nextRand = rng or math.random
	local count = math.min(3, #available)
	local picks: { Adaptation } = {}
	for i = 1, count do
		local j = i + math.floor(nextRand() * (#available - i + 1))
		if j > #available then
			j = #available
		end
		available[i], available[j] = available[j], available[i]
		table.insert(picks, available[i])
	end
	return picks
end

return Adaptations
