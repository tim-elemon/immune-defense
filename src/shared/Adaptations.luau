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
		description = "Phagocyte kills split into 2 clear slowing mini-globs hitting nearby foes.",
	},
	{
		id = "cross_presentation",
		classId = "Macrophage",
		name = "Cross-Presentation",
		description = "Phagocyte detonates a burst mark on Cytokine-slowed enemies.",
	},
	{
		id = "mucus_trap",
		classId = "Macrophage",
		name = "Mucus Trap",
		description = "Cytokine splashes deploy a lingering 3D slowing net.",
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
		description = "Every 3rd consecutive Cytokine shot emits a damaging slow ripple.",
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
		name = "Antigen Reclaim",
		description = "Weakpoint kills restore +14 HP directly.",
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
		description = "Killing a slowed pathogen unleashes a large, chainable shockwave.",
	},

	-- Neutrophil (9 — cut Degranulation, Chloride Lance, Chain Snare)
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
		id = "rapid_phagocytosis",
		classId = "Neutrophil",
		name = "Rapid Phagocytosis",
		description = "Kills refund 6 rounds straight back into your magazine.",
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
		description = "Hits anywhere ignite a stacking burn tick on the pathogen.",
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
		description = "Fire rate and reload speed scale faster the lower your health is.",
	},
	{
		id = "adrenal_siphon",
		classId = "Neutrophil",
		name = "Adrenal Siphon",
		description = "Weakpoint hits restore +2 HP directly without waiting for a kill.",
	},

	-- B-Cell (9 — focused on rewarding precision & avoiding damage)
	{
		id = "affinity_maturation",
		classId = "BCell",
		name = "Affinity Maturation",
		description = "Consecutive weakpoint hits amplify weakpoint damage (up to 3 stacks).",
	},
	{
		id = "memory_recall",
		classId = "BCell",
		name = "Memory Recall",
		description = "Weakpoint kills refund 1 round straight back into your magazine.",
	},
	{
		id = "untouched_focus",
		classId = "BCell",
		name = "Untouched Focus",
		description = "Avoid damage for 6s to empower your next shot with +40% bonus damage.",
	},
	{
		id = "evasive_reload",
		classId = "BCell",
		name = "Evasive Reload",
		description = "Avoid damage for 5s and your reload completes 40% faster.",
	},
	{
		id = "chain_resonance",
		classId = "BCell",
		name = "Chain Resonance",
		description = "On-kill chain bullet jumps to 2 foes and deals stronger damage.",
	},
	{
		id = "clonal_echo",
		classId = "BCell",
		name = "Clonal Echo",
		description = "Clonal Strike also slows every struck pathogen of that species.",
	},
	{
		id = "germinal_poise",
		classId = "BCell",
		name = "Germinal Poise",
		description = "While at full HP, weakpoint kills trim 2.5s off Clonal Strike cooldown.",
	},
	{
		id = "crosslink_shot",
		classId = "BCell",
		name = "Crosslink Shot",
		description = "Clonal Strike marks targets so your next sniper hit deals bonus damage.",
	},
	{
		id = "pure_line",
		classId = "BCell",
		name = "Pure Line",
		description = "Stay undamaged for 8s to extend on-kill chain bullet jump range.",
	},

	-- Natural Killer T-Cell (9 — extreme aggression & grappling hook options)
	{
		id = "blood_tether",
		classId = "NKT",
		name = "Blood Tether",
		description = "Hooking an enemy restores +16 HP directly on impact.",
	},
	{
		id = "serrated_barb",
		classId = "NKT",
		name = "Serrated Barb",
		description = "Hooked enemies take bleed ticks and heavy stun while being yanked.",
	},
	{
		id = "double_lash",
		classId = "NKT",
		name = "Double Lash",
		description = "Hooking an enemy also yanks a nearby pathogen along with them.",
	},
	{
		id = "point_blank_fury",
		classId = "NKT",
		name = "Point-Blank Fury",
		description = "Shotgun pellets hitting within 24 studs deal +35% bonus damage.",
	},
	{
		id = "hook_reload",
		classId = "NKT",
		name = "Hook Reload",
		description = "Refunding a hook kill also reloads 2 shells straight into your shotgun.",
	},
	{
		id = "killer_slam",
		classId = "NKT",
		name = "Killer Slam",
		description = "Zipping to terrain unleashes a shockwave on arrival near enemies.",
	},
	{
		id = "perforin_shrapnel",
		classId = "NKT",
		name = "Perforin Shrapnel",
		description = "Close-range kills erupt into a crimson burst damaging nearby foes.",
	},
	{
		id = "savage_momentum",
		classId = "NKT",
		name = "Savage Momentum",
		description = "Close-range kills heal +12 HP and briefly boost fire rate.",
	},
	{
		id = "razor_reel",
		classId = "NKT",
		name = "Razor Reel",
		description = "Hook range increases greatly and yanks enemies much tighter.",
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
