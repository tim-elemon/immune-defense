--!strict

export type Adaptation = {
	id: string,
	classId: string,
	name: string,
	description: string,
}

local Adaptations = {}

-- 12 behavioral adaptations per class (24 total). Zero flat stat filler, zero death triggers.
Adaptations.POOL = {
	-- Macrophage (12)
	{
		id = "sticky_pseudopods",
		classId = "Macrophage",
		name = "Sticky Pseudopods",
		description = "Cytokine hits briefly pin the first pathogen struck.",
	},
	{
		id = "triage_splash",
		classId = "Macrophage",
		name = "Triage Splash",
		description = "Repair hits on a teammate pulse healing to nearby allies.",
	},
	{
		id = "phagocytic_chain",
		classId = "Macrophage",
		name = "Phagocytic Chain",
		description = "Phagocyte kills split into 2 mini-globs hitting nearby foes.",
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
	{
		id = "vortex_engulf",
		classId = "Macrophage",
		name = "Ligand Surge",
		description = "Rallying Ligands refills 35% of your magazine & knocks close foes back.",
	},
	{
		id = "cytokine_echo",
		classId = "Macrophage",
		name = "Cytokine Echo",
		description = "Every 3rd consecutive Cytokine shot triggers a bonus slow ripple.",
	},
	{
		id = "repair_conduit",
		classId = "Macrophage",
		name = "Repair Conduit",
		description = "Healing a teammate trims 3s off your Rallying Ligands cooldown.",
	},
	{
		id = "antigen_tag",
		classId = "Macrophage",
		name = "Antigen Tag",
		description = "Phagocyte weakpoint hits tag targets for bonus burst on the next hit.",
	},
	{
		id = "engulfment_dash",
		classId = "Macrophage",
		name = "Chemotactic Stride",
		description = "Kills while Rallying Ligands is active extend the buff by +1.0s.",
	},
	{
		id = "complement_cascade",
		classId = "Macrophage",
		name = "Complement Cascade",
		description = "Killing a slowed or tagged pathogen unleashes a short shockwave.",
	},

	-- Neutrophil (12 — no death triggers, no sprint-contingent cards)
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
		description = "NETosis Traps yank nearby pathogens inward when triggered.",
	},
	{
		id = "degranulation",
		classId = "Neutrophil",
		name = "Degranulation",
		description = "Reloading blasts toxic granules around you, damaging close foes.",
	},
	{
		id = "rapid_phagocytosis",
		classId = "Neutrophil",
		name = "Rapid Phagocytosis",
		description = "Kills refund 6 rounds straight back into your magazine.",
	},
	{
		id = "chloride_lance",
		classId = "Neutrophil",
		name = "Chloride Lance",
		description = "Every 5th shot pierces straight through pathogens in a line.",
	},
	{
		id = "trap_overcharge",
		classId = "Neutrophil",
		name = "Trap Overcharge",
		description = "Pathogens stunned in a NETosis Trap take shock damage when released.",
	},
	{
		id = "myeloperoxidase",
		classId = "Neutrophil",
		name = "Myeloperoxidase",
		description = "Weakpoint hits ignite a stacking burn tick on the pathogen.",
	},
	{
		id = "bloodlust_momentum",
		classId = "Neutrophil",
		name = "Bloodlust Momentum",
		description = "3 kills within 4s grant 2.5s of bottomless magazine firing.",
	},
	{
		id = "sticky_webbing",
		classId = "Neutrophil",
		name = "Sticky Webbing",
		description = "Pathogens caught in a NETosis Trap stay slowed longer afterward.",
	},
	{
		id = "catalytic_reload",
		classId = "Neutrophil",
		name = "Catalytic Reload",
		description = "Reloading under 50% HP finishes faster & knocks nearby foes back.",
	},
	{
		id = "chain_snare",
		classId = "Neutrophil",
		name = "Chain Snare",
		description = "Having 2 active NETosis Traps links them with a slowing tether.",
	},
	{
		id = "adrenal_siphon",
		classId = "Neutrophil",
		name = "Adrenal Siphon",
		description = "Weakpoint hits restore +2 HP directly without waiting for a kill.",
	},
} :: { Adaptation }

local BY_ID: { [string]: Adaptation } = {}
for _, item in Adaptations.POOL do
	BY_ID[item.id] = item
end

function Adaptations.getById(id: string): Adaptation?
	return BY_ID[id]
end

function Adaptations.getForClass(classId: string): { Adaptation }
	local out: { Adaptation } = {}
	for _, item in Adaptations.POOL do
		if item.classId == classId then
			table.insert(out, item)
		end
	end
	return out
end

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
