--!strict
-- What a class earns with DNA. Every class climbs the same ten levels; only the bonuses and the choices differ, so a
-- new class needs one entry in TRACKS and nothing else here. Pure data and sums, so Lune can test it.
local Progression = {}

export type Choice = { id: string, name: string, description: string }
export type Bonus = { fire: number, move: number, reload: number } -- multipliers
export type Track = {
	small: { stat: string, text: string }, -- level 2
	large: { stat: string, text: string }, -- level 4
	choices: { [number]: { Choice } }, -- by level: pick one
}

Progression.MAX = 10
-- DNA from each level to the next. A kill is worth 1 on Easy lungs and 3 on Hard heart; a full match has about 285.
Progression.COST = { 150, 250, 400, 600, 800, 1000, 1300, 1600, 2000 }
Progression.TEAM_SHARE = 1 / 3 -- of a teammate's kill
Progression.SMALL, Progression.LARGE = 0.05, 0.10

-- Levels that ask for a choice, and the ones whose effects exist in the game yet.
Progression.CHOICE_LEVELS = { 3, 5, 9, 10 }
Progression.BUILT = {} :: { [number]: boolean }
for level = 1, 10 do
	Progression.BUILT[level] = true
end

local FIRE = { stat = "fire", text = "+5% fire rate" }
local MOVE = { stat = "move", text = "+5% move speed" }
local RELOAD = { stat = "reload", text = "+10% reload speed" }

Progression.TRACKS = {
	Macrophage = {
		small = FIRE,
		large = RELOAD,
		choices = {
			[3] = {
				{
					id = "engulf",
					name = "Engulf",
					description = "Enemies below 35% health glow. Get close and you pull them in and eat them for 12 HP.",
				},
				{
					id = "combo_chamber",
					name = "Combo Chamber",
					description = "The first shot after switching ammo counts triple.",
				},
			},
			[5] = {
				{
					id = "opsonin_shield",
					name = "Opsonin Shield",
					description = "While you aim with Repair, enemy bolts from the front each give you 4 rounds.",
				},
				{
					id = "tissue_graft",
					name = "Tissue Graft",
					description = "Repair shots on flesh plant a healing patch. Kills inside it make it grow. Two at most.",
				},
				{
					id = "ligand_beacon",
					name = "Ligand Beacon",
					description = "Rallying Ligands stays where you cast it for 12 s and buffs everyone in a wide circle.",
				},
			},
			[9] = {
				{
					id = "macrophage_mortar",
					name = "Glob Mortar",
					description = "Slow, heavy globs that burst. All three ammo types.",
				},
			},
			[10] = {
				{
					id = "fever",
					name = "Fever",
					description = "For 10 s every enemy is slow and burns away. 90 s to recover.",
				},
				{
					id = "swallow",
					name = "Swallow",
					description = "Eat up to 8 enemies near you. Use it again to spit them out as one blast. 90 s to recover.",
				},
				{
					id = "regenerate",
					name = "Regenerate",
					description = "Heal the organ by 30% and bring back the whole squad. 120 s to recover.",
				},
			},
		},
	},
	Neutrophil = {
		small = MOVE,
		large = RELOAD,
		choices = {
			[3] = {
				{
					id = "recycle",
					name = "Recycle",
					description = "Traps hurt what they hold but cost 5 HP more. Use your ability on one to take it back for 18 HP.",
				},
				{
					id = "body_check",
					name = "Body Check",
					description = "Sliding into an enemy hurts it and loads 5 rounds.",
				},
				{
					id = "chemotaxis",
					name = "Chemotaxis",
					description = "Enemies below half health glow through walls. Run 20% faster at them, hit them 20% harder.",
				},
			},
			[5] = {
				{
					id = "trap_jump",
					name = "Trap Jump",
					description = "Your own traps launch you. For 3 s you are 25% faster, also at firing, and hit 25% harder.",
				},
				{
					id = "blood_price",
					name = "Blood Price",
					description = "Keep firing with an empty magazine. Each round costs 1 HP.",
				},
				{
					id = "live_wire",
					name = "Live Wire",
					description = "Shoot your own trap to burst it.",
				},
			},
			[9] = {
				{
					id = "neutrophil_spray",
					name = "Acid Spray",
					description = "A short, wide spray through enemies. It turns your traps to acid that eats what they hold.",
				},
			},
			[10] = {
				{
					id = "great_net",
					name = "Great Net",
					description = "Web the floor around the organ for 10 s. Costs half your health.",
				},
				{
					id = "swarm_call",
					name = "Swarm Call",
					description = "Five small cells hunt for you. Costs half your health.",
				},
				{
					id = "overdrive",
					name = "Overdrive",
					description = "For 6 s you cannot die or run dry. Kills add time. Costs half your health.",
				},
			},
		},
	},
	BCell = {
		small = FIRE,
		large = RELOAD,
		choices = {
			[3] = {
				{
					id = "bank_shot",
					name = "Bank Shot",
					description = "Shots bounce off flesh once, towards an enemy near their path, and then do 60% more damage.",
				},
				{
					id = "held_breath",
					name = "Held Breath",
					description = "Aim for 1.2 s: the next shot goes through everything and hits weak points 50% harder.",
				},
				{
					id = "quickscope",
					name = "Quickscope",
					description = "Shots within 0.35 s of aiming do 45% more damage.",
				},
			},
			[5] = {
				{
					id = "antibody_spikes",
					name = "Antibody Spikes",
					description = "Shots on flesh leave a big spike that stings the first enemy near it. 4 at most, 8 with Bank Shot.",
				},
				{
					id = "most_wanted",
					name = "Most Wanted",
					description = "One species per wave is marked for you. Each kill brings Clonal Strike back 1 s sooner.",
				},
				{
					id = "airborne",
					name = "Airborne",
					description = "Aiming in the air lets you glide, and kills in the air return a dash.",
				},
			},
			[9] = {
				{
					id = "bcell_repeater",
					name = "Repeater",
					description = "Fires three times as fast and reloads quickly, with less damage and less zoom.",
				},
			},
			[10] = {
				{
					id = "antibody_storm",
					name = "Antibody Storm",
					description = "For 8 s every shot also splits to all enemies in view. 90 s to recover.",
				},
				{
					id = "plasma_turret",
					name = "Plasma Turret",
					description = "For 20 s a cell shoots what you last hit. Its shots slow and bounce on twice. 90 s to recover.",
				},
				{
					id = "perfect_match",
					name = "Perfect Match",
					description = "For 8 s enemies crawl and weak points glow through walls. 90 s to recover.",
				},
			},
		},
	},
	NKT = {
		small = MOVE,
		large = RELOAD,
		choices = {
			[3] = {
				{
					id = "flesh_shield",
					name = "Flesh Shield",
					description = "Killing a hooked enemy leaves its skin on you. It blocks the next hit. Two at most.",
				},
				{
					id = "wall_hunter",
					name = "Wall Hunter",
					description = "Shells load by themselves while you are in the air.",
				},
				{
					id = "tight_choke",
					name = "Tight Choke",
					description = "For 1.5 s after a hook your pellets fly close together.",
				},
			},
			[5] = {
				{
					id = "swing",
					name = "Swing",
					description = "Hold the hook on flesh to swing from it. Let go to fly on.",
				},
				{
					id = "throw",
					name = "Throw",
					description = "The body of an enemy killed on the hook bursts on the closest one. If that kills, it flies on.",
				},
				{
					id = "twin_hooks",
					name = "Twin Hooks",
					description = "Two hook charges.",
				},
			},
			[9] = {
				{
					id = "nkt_double",
					name = "Double Barrel",
					description = "Two huge, wide shots, then a reload. The kick throws you backwards.",
				},
			},
			[10] = {
				{
					id = "death_grip",
					name = "Death Grip",
					description = "Drag every enemy within 70 studs in front of you. Nothing hurts you for 3 s. 75 s to recover.",
				},
				{
					id = "rip_cord",
					name = "Rip Cord",
					description = "For 8 s your hook has no cooldown. 60 s to recover.",
				},
				{
					id = "execution",
					name = "Execution",
					description = "Leap through the 6 nearest enemies. Every kill adds a leap, up to 12. 75 s to recover.",
				},
			},
		},
	},
} :: { [string]: Track }

-- Level, DNA gathered towards the next one, and DNA that one needs (0 at the top).
function Progression.levelOf(dna: number): (number, number, number)
	local level = 1
	for _, cost in Progression.COST do
		if dna < cost then
			return level, dna, cost
		end
		dna -= cost
		level += 1
	end
	return level, 0, 0
end

function Progression.bonus(classId: string, level: number): Bonus
	local bonus = { fire = 1, move = 1, reload = 1 }
	local track = Progression.TRACKS[classId]
	if track and level >= 2 then
		(bonus :: any)[track.small.stat] += Progression.SMALL
	end
	if track and level >= 4 then
		(bonus :: any)[track.large.stat] += Progression.LARGE
	end
	return bonus
end

function Progression.rerolls(level: number): number
	return (if level >= 6 then 1 else 0) + (if level >= 8 then 1 else 0)
end

function Progression.canPick(classId: string, level: number, dna: number, id: string): boolean
	local track = Progression.TRACKS[classId]
	local options = track and track.choices[level]
	if not options or not Progression.BUILT[level] or Progression.levelOf(dna) < level then
		return false
	end
	for _, choice in options do
		if choice.id == id then
			return true
		end
	end
	return level == 9 and id == "" -- the usual gun
end

-- One line per level for the loadout screen.
function Progression.describe(classId: string, level: number): (string, string)
	local track = Progression.TRACKS[classId]
	if level == 2 then
		return "BOOST", track.small.text
	elseif level == 3 then
		return "PERK", "Choose one permanent perk."
	elseif level == 4 then
		return "BOOST", track.large.text
	elseif level == 5 then
		return "NEW TRICK", "Choose a new ability for your kit."
	elseif level == 6 or level == 8 then
		return "REROLL", "+1 reroll of your adaptation cards in every match."
	elseif level == 7 then
		return "MUTATIONS", "Rare mutations can appear among your adaptation cards."
	elseif level == 9 then
		return "GUN", "A different gun, if you want it."
	elseif level == 10 then
		return "ULTIMATE", "Choose one ultimate."
	end
	return "BASE", "The cell as you know it."
end

return Progression
