--!strict

export type Adaptation = {
	id: string,
	classId: string,
	name: string,
	description: string,
}

local Adaptations = {}

Adaptations.POOL = {
	-- Macrophage adaptations
	{
		id = "sticky_pseudopods",
		classId = "Macrophage",
		name = "Sticky Pseudopods",
		description = "Cytokine hits briefly pin the first enemy in place.",
	},
	{
		id = "triage_splash",
		classId = "Macrophage",
		name = "Triage Splash",
		description = "Repair hits on a teammate pulse healing to other nearby allies.",
	},
	{
		id = "phagocytic_chain",
		classId = "Macrophage",
		name = "Phagocytic Chain",
		description = "Phagocyte kills split into 2 mini-globs targeting nearby foes.",
	},
	{
		id = "cross_presentation",
		classId = "Macrophage",
		name = "Cross-Presentation",
		description = "Phagocyte detonates a burst mark on Cytokine-slowed enemies.",
	},
	{
		id = "overclocked_golgi",
		classId = "Macrophage",
		name = "Overclocked Golgi",
		description = "Switching ammo fires a free pulse of the previous mode (3s CD).",
	},
	{
		id = "mucus_trap",
		classId = "Macrophage",
		name = "Mucus Trap",
		description = "Cytokine splashes leave a lingering slow puddle on the floor.",
	},
	-- Neutrophil adaptations
	{
		id = "oxidative_burst",
		classId = "Neutrophil",
		name = "Oxidative Burst",
		description = "Weakpoint kills explode, damaging nearby pathogens.",
	},
	{
		id = "netosis_anchor",
		classId = "Neutrophil",
		name = "NETosis Anchor",
		description = "NETosis traps pin struck pathogens in place briefly.",
	},
	{
		id = "degranulation",
		classId = "Neutrophil",
		name = "Degranulation",
		description = "Reloading blasts toxic granules around you, damaging close foes.",
	},
	{
		id = "chemotaxis_surge",
		classId = "Neutrophil",
		name = "Chemotaxis Surge",
		description = "Hits landed while sprinting trigger a bonus burst shock.",
	},
	{
		id = "apoptosis_bomb",
		classId = "Neutrophil",
		name = "Apoptosis Bomb",
		description = "Dying triggers a massive final blast around your cell.",
	},
	{
		id = "rapid_phagocytosis",
		classId = "Neutrophil",
		name = "Rapid Phagocytosis",
		description = "Kills refund 6 rounds straight back into your magazine.",
	},
} :: { Adaptation }

local BY_ID: { [string]: Adaptation } = {}
for _, item in Adaptations.POOL do
	BY_ID[item.id] = item
end

function Adaptations.getById(id: string): Adaptation?
	return BY_ID[id]
end

-- Returns up to 3 distinct unowned adaptations for classId (defaults to Macrophage).
function Adaptations.pickThree(
	ownedSet: { [string]: boolean },
	rng: (() -> number)?,
	classId: string?
): { Adaptation }
	local targetClass = classId or "Macrophage"
	local available: { Adaptation } = {}
	for _, item in Adaptations.POOL do
		if item.classId == targetClass and not ownedSet[item.id] then
			table.insert(available, item)
		end
	end

	local nextRand = rng or math.random
	local count = math.min(3, #available)
	local picks: { Adaptation } = {}
	for i = 1, count do
		local j = math.min(#available, i + math.floor(nextRand() * (#available - i + 1)))
		available[i], available[j] = available[j], available[i]
		table.insert(picks, available[i])
	end
	return picks
end

return Adaptations
