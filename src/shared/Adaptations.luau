--!strict

-- Commons are plainly weaker or come with a price; rares are strong and show up less, so drawing one feels good.
-- Mutations change what a class is. They turn up from level 7, and seldom.
export type Strength = "common" | "uncommon" | "rare" | "mutation"

export type Adaptation = {
	id: string,
	classId: string,
	name: string,
	description: string,
	strength: Strength,
	team: boolean?, -- needs a teammate, so a solo player never sees it
}

local Adaptations = {}

-- How often a card of each strength is drawn, compared with the others.
Adaptations.WEIGHT = { common = 10, uncommon = 6, rare = 2.5, mutation = 1.5 }

-- Every card changes how you play. No plain stat bonuses, nothing that triggers on your own death.
Adaptations.POOL = {
	-- Macrophage
	{
		id = "sticky_pseudopods",
		classId = "Macrophage",
		name = "Sticky Pseudopods",
		description = "Cytokine pins the enemy it hits. Pin two and they drag each other together.",
		strength = "uncommon",
	},
	{
		id = "triage_splash",
		classId = "Macrophage",
		name = "Triage Splash",
		description = "Healing a teammate also hurts every enemy in a wide circle around them.",
		strength = "common",
		team = true,
	},
	{
		id = "phagocytic_chain",
		classId = "Macrophage",
		name = "Phagocytic Chain",
		description = "Phagocyte kills split into two globs that hit and slow nearby enemies.",
		strength = "rare",
	},
	{
		id = "cross_presentation",
		classId = "Macrophage",
		name = "Cross-Presentation",
		description = "Phagocyte hits on slowed enemies do 22 extra damage.",
		strength = "uncommon",
	},
	{
		id = "mucus_trap",
		classId = "Macrophage",
		name = "Mucus Trap",
		description = "Cytokine splashes leave a slowing net behind.",
		strength = "uncommon",
	},
	{
		id = "vortex_engulf",
		classId = "Macrophage",
		name = "Ligand Surge",
		description = "Rallying Ligands also sends out a wave that hurts enemies and throws them back.",
		strength = "common",
	},
	{
		id = "cytokine_echo",
		classId = "Macrophage",
		name = "Cytokine Echo",
		description = "Every third Cytokine shot is a thick beam that hurts everything in its way.",
		strength = "common",
	},
	{
		id = "repair_conduit",
		classId = "Macrophage",
		name = "Repair Conduit",
		description = "Healing a teammate brings Rallying Ligands back 3 s sooner.",
		strength = "common",
		team = true,
	},
	{
		id = "antigen_tag",
		classId = "Macrophage",
		name = "Antigen Reclaim",
		description = "Weak point kills drop an antigen. Pick it up for 25 HP and 4 s of ability recharge.",
		strength = "uncommon",
	},
	{
		id = "engulfment_dash",
		classId = "Macrophage",
		name = "Chemotactic Stride",
		description = "Kills during Rallying Ligands make it last 1 s longer.",
		strength = "rare",
	},
	{
		id = "complement_cascade",
		classId = "Macrophage",
		name = "Complement Cascade",
		description = "Killing a slowed enemy sets off a huge shockwave that can chain.",
		strength = "rare",
	},

	-- Neutrophil
	{
		id = "oxidative_burst",
		classId = "Neutrophil",
		name = "Oxidative Burst",
		description = "Weak point kills explode.",
		strength = "uncommon",
	},
	{
		id = "netosis_anchor",
		classId = "Neutrophil",
		name = "NETosis Anchor",
		description = "NETosis Traps are half as wide again and pull enemies towards their middle.",
		strength = "common",
	},
	{
		id = "rapid_phagocytosis",
		classId = "Neutrophil",
		name = "Rapid Phagocytosis",
		description = "Kills with the last 10 rounds of a magazine put 12 back.",
		strength = "uncommon",
	},
	{
		id = "trap_overcharge",
		classId = "Neutrophil",
		name = "Trap Overcharge",
		description = "A NETosis Trap shocks what it catches. The shock leaps to all it holds, stronger every time.",
		strength = "common",
	},
	{
		id = "myeloperoxidase",
		classId = "Neutrophil",
		name = "Myeloperoxidase",
		description = "Hits stack burns, up to five. A weak point hit on five sets them all off.",
		strength = "rare",
	},
	{
		id = "bloodlust_momentum",
		classId = "Neutrophil",
		name = "Bloodlust Momentum",
		description = "Three kills within 4 s: fire for 2.5 s without using ammo.",
		strength = "rare",
	},
	{
		id = "sticky_webbing",
		classId = "Neutrophil",
		name = "Sticky Webbing",
		description = "Killing an enemy caught in a web spreads the web to the ones around it.",
		strength = "uncommon",
	},
	{
		id = "catalytic_reload",
		classId = "Neutrophil",
		name = "Catalytic Reload",
		description = "The lower your health, the faster you fire and reload.",
		strength = "uncommon",
	},
	{
		id = "adrenal_siphon",
		classId = "Neutrophil",
		name = "Adrenal Siphon",
		description = "Weak point hits heal 4 HP, but every shot that misses costs 1 HP.",
		strength = "common",
	},

	-- B-Cell
	{
		id = "affinity_maturation",
		classId = "BCell",
		name = "Affinity Maturation",
		description = "Weak point hits in a row do more and more damage, up to three.",
		strength = "uncommon",
	},
	{
		id = "memory_recall",
		classId = "BCell",
		name = "Memory Recall",
		description = "Every third weak point kill refills the magazine.",
		strength = "rare",
	},
	{
		id = "untouched_focus",
		classId = "BCell",
		name = "Untouched Focus",
		description = "Shots do 40% more damage while you have not been hit for 6 s.",
		strength = "uncommon",
	},
	{
		id = "evasive_reload",
		classId = "BCell",
		name = "Evasive Reload",
		description = "Dash during a reload to finish it at once.",
		strength = "uncommon",
	},
	{
		id = "chain_resonance",
		classId = "BCell",
		name = "Chain Resonance",
		description = "The chain bullet from a kill jumps to two enemies and hits harder.",
		strength = "rare",
	},
	{
		id = "clonal_echo",
		classId = "BCell",
		name = "Clonal Echo",
		description = "Clonal Strike also slows everything it hits.",
		strength = "common",
	},
	{
		id = "germinal_poise",
		classId = "BCell",
		name = "Germinal Poise",
		description = "At full health, weak point kills bring Clonal Strike back 2.5 s sooner.",
		strength = "common",
	},
	{
		id = "crosslink_shot",
		classId = "BCell",
		name = "Crosslink Shot",
		description = "Clonal Strike marks its targets. Your next shot on each does 42 extra damage.",
		strength = "common",
	},
	{
		id = "pure_line",
		classId = "BCell",
		name = "Pure Line",
		description = "Kills from more than 120 studs away double the reach of the chain bullet.",
		strength = "common",
	},

	-- Natural Killer T-Cell
	{
		id = "blood_tether",
		classId = "NKT",
		name = "Blood Tether",
		description = "Killing a hooked enemy heals up to 30 HP. The faster you do it, the more.",
		strength = "common",
	},
	{
		id = "serrated_barb",
		classId = "NKT",
		name = "Serrated Barb",
		description = "Hooked enemies are hurt on arrival: the longer the pull, the more.",
		strength = "common",
	},
	{
		id = "double_lash",
		classId = "NKT",
		name = "Double Lash",
		description = "The hook also drags in a second enemy close to the first.",
		strength = "uncommon",
	},
	{
		id = "point_blank_fury",
		classId = "NKT",
		name = "Point-Blank Fury",
		description = "If every pellet of a shell hits, the blast leaps on to the 3 closest enemies.",
		strength = "rare",
	},
	{
		id = "hook_reload",
		classId = "NKT",
		name = "Hook Reload",
		description = "Killing a hooked enemy loads 2 shells.",
		strength = "uncommon",
	},
	{
		id = "killer_slam",
		classId = "NKT",
		name = "Killer Slam",
		description = "Hooking to a wall lands you with a shockwave.",
		strength = "common",
	},
	{
		id = "perforin_shrapnel",
		classId = "NKT",
		name = "Perforin Shrapnel",
		description = "Close kills erupt in a huge blast, but each one costs you 4 HP.",
		strength = "rare",
	},
	{
		id = "savage_momentum",
		classId = "NKT",
		name = "Savage Momentum",
		description = "Kills right after a slide, wall jump or hook heal 12 HP and speed up your fire.",
		strength = "uncommon",
	},
	{
		id = "razor_reel",
		classId = "NKT",
		name = "Razor Reel",
		description = "Hooking to a wall cuts and slows every enemy you fly past.",
		strength = "uncommon",
	},

	-- Mutations
	{
		id = "giant_cell",
		classId = "Macrophage",
		name = "Giant Cell",
		description = "Kills make you grow, up to 12 times: 4% damage, 5 health and more attention each. 5 s without one shrinks you.",
		strength = "mutation",
	},
	{
		id = "cytokine_storm",
		classId = "Macrophage",
		name = "Cytokine Storm",
		description = "Kill 10 slowed enemies and the whole room freezes for 4 s.",
		strength = "mutation",
	},
	{
		id = "second_wind",
		classId = "Neutrophil",
		name = "Second Wind",
		description = "Kills stack without end: 4% speed, fire rate, reload and damage each, but a faster life drain. No kills, no stack.",
		strength = "mutation",
	},
	{
		id = "swarm_signal",
		classId = "Neutrophil",
		name = "Swarm Signal",
		description = "Weak point kills release a small cell that hunts the next enemy.",
		strength = "mutation",
	},
	{
		id = "endless_chain",
		classId = "BCell",
		name = "Endless Chain",
		description = "The chain bullet always finds the weak point, and jumps on for as long as it kills.",
		strength = "mutation",
	},
	{
		id = "isotype_switch",
		classId = "BCell",
		name = "Isotype Switch",
		description = "You can mark a fourth species for Clonal Strike.",
		strength = "mutation",
	},
	{
		id = "chain_hook",
		classId = "NKT",
		name = "Chain Hook",
		description = "Killing a hooked enemy hooks the next one by itself.",
		strength = "mutation",
	},
	{
		id = "meat_grinder",
		classId = "NKT",
		name = "Meat Grinder",
		description = "Each kill within 3 s of the last adds pellets to your blast and widens it, up to five times.",
		strength = "mutation",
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

-- Draws up to three different cards, the stronger ones less often.
function Adaptations.pickThree(
	ownedSet: { [string]: boolean },
	rng: (() -> number)?,
	classId: string?,
	solo: boolean?,
	mutations: boolean?
): { Adaptation }
	local available: { Adaptation } = {}
	local total = 0
	for _, item in Adaptations.getForClass(classId or "Macrophage") do
		if
			not ownedSet[item.id]
			and not (solo and item.team)
			and (mutations or item.strength ~= "mutation")
		then
			table.insert(available, item)
			total += Adaptations.WEIGHT[item.strength]
		end
	end

	local nextRand = rng or math.random
	local picks: { Adaptation } = {}
	while #picks < 3 and #available > 0 do
		local left = nextRand() * total
		local at = 1
		while at < #available and left >= Adaptations.WEIGHT[available[at].strength] do
			left -= Adaptations.WEIGHT[available[at].strength]
			at += 1
		end
		local item = table.remove(available, at) :: Adaptation
		total -= Adaptations.WEIGHT[item.strength]
		table.insert(picks, item)
	end
	return picks
end

return Adaptations
