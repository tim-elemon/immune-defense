--!strict

local Difficulty = require("./Difficulty")
local Stages = require("./Stages")
local Tuning = require("./Tuning")
local W = Tuning.Waves

export type Phase = "Hub" | "Testing" | "Waiting" | "Wave" | "Adaptation" | "Victory" | "Defeat"

export type EnemyDef = {
	id: string,
	label: string,
	species: string,
	hp: number,
	speed: number,
	organDamage: number,
	playerDamage: number,
	attackCooldown: number,
	attackKind: "melee" | "ranged",
	rangedRange: number,
	rangedDamage: number,
	rangedOrganDamage: number,
	sizeScale: number,
	color: { number },
	asset: string, -- its model in ReplicatedStorage.Assets
	body: { number }, -- hitbox before sizeScale; one number is a ball
	weak: { number }, -- weak point: height, how far forward, size
	rod: boolean?, -- swims like a rod
	tail: boolean?, -- long enough to be shot at
	-- What it does besides swimming and biting. Numbers in Tuning.Enemies.
	trait: ("burst" | "charge" | "split" | "divide")?,
	sees: number?, -- hunts players: notices them from this many studs further away
	pack: number?, -- this many come out of a hole together and take one place in the wave
	worth: number?, -- of a whole kill, for DNA and kill counts
	kin: string?, -- shares the B-Cell's mark with this species
}

export type WaveDef = {
	spawns: { { enemyId: string, count: number } }, -- a pack counts as one
	spawnInterval: number,
}

export type State = {
	phase: Phase,
	stageId: string,
	waveIndex: number,
	totalWaves: number,
	organHp: number,
	organMaxHp: number,
	squadSize: number,
	remainingSpawns: { string },
	spawnInterval: number,
	maxAlive: number,
	activeEnemies: number,
	pendingPicks: { [number]: boolean },
	adaptationTimer: number,
	lastOrganAttackerId: string?,
	level: Difficulty.Level,
	objective: "active" | "won" | "lost" | nil, -- of this wave
}

local WaveState = {}

WaveState.ADAPTATION_DURATION = 25
WaveState.SHIFT_WAIT_DURATION = 10
WaveState.ORGAN_NAME = "HEART (MYOCARDIUM)"
WaveState.ORGAN_MAX_HP = 360

-- Scientifically accurate pathogens mapped across Heart, Lungs, and Liver stages.
WaveState.ENEMIES = {
	EColi = {
		id = "EColi",
		label = "E. COLI",
		species = "Escherichia coli (ranged skirmisher)",
		hp = 50,
		speed = 8.6,
		organDamage = 12,
		playerDamage = 8,
		attackCooldown = 3.8,
		attackKind = "ranged",
		rangedRange = 64,
		rangedDamage = 5,
		rangedOrganDamage = 7,
		sizeScale = 2.2,
		color = { 0.54, 0.24, 0.68 },
		asset = "EColiModel",
		body = { 2.2, 2.2, 4.4 },
		weak = { 0.08, 1.85, 1.85 },
		rod = true,
		tail = true,
	},
	Staphylococcus = {
		id = "Staphylococcus",
		label = "STAPHYLOCOCCUS",
		species = "Staphylococcus aureus (heavy melee)",
		hp = 76,
		speed = 6.6,
		organDamage = 22,
		playerDamage = 15,
		attackCooldown = 1.2,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.35,
		color = { 0.88, 0.70, 0.18 },
		asset = "StaphModel",
		body = { 3.2 },
		weak = { 0.12, 1.35, 1.95 },
	},
	Streptococcus = {
		id = "Streptococcus",
		label = "STREPTOCOCCUS",
		species = "Streptococcus pneumoniae (fast melee)",
		hp = 46,
		speed = 9.8,
		organDamage = 13,
		playerDamage = 10,
		attackCooldown = 0.92,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.2,
		color = { 0.36, 0.68, 0.86 },
		asset = "StrepModel",
		body = { 2.0, 2.0, 3.8 },
		weak = { 0.08, 1.65, 1.70 },
	},
	Tuberculosis = {
		id = "Tuberculosis",
		label = "TUBERCULOSIS",
		species = "Mycobacterium tuberculosis (ranged mortar)",
		hp = 98,
		speed = 5.8,
		organDamage = 18,
		playerDamage = 12,
		attackCooldown = 4.4,
		attackKind = "ranged",
		rangedRange = 72,
		rangedDamage = 6,
		rangedOrganDamage = 9,
		sizeScale = 2.3,
		color = { 0.72, 0.84, 0.76 },
		asset = "TuberculosisModel",
		body = { 1.6, 1.6, 5.2 },
		weak = { 0.08, 2.20, 1.55 },
		rod = true,
	},
	Salmonella = {
		id = "Salmonella",
		label = "SALMONELLA",
		species = "Salmonella enterica (flanking melee)",
		hp = 48,
		speed = 10.8,
		organDamage = 16,
		playerDamage = 12,
		attackCooldown = 0.88,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.2,
		color = { 0.88, 0.42, 0.24 },
		asset = "SalmonellaModel",
		body = { 2.0, 2.0, 4.2 },
		weak = { 0.08, 1.78, 1.70 },
		rod = true,
		tail = true,
	},
	Klebsiella = {
		id = "Klebsiella",
		label = "KLEBSIELLA",
		species = "Klebsiella pneumoniae (acid spitter)",
		hp = 90,
		speed = 6.8,
		organDamage = 18,
		playerDamage = 13,
		attackCooldown = 4.0,
		attackKind = "ranged",
		rangedRange = 56,
		rangedDamage = 6,
		rangedOrganDamage = 8,
		sizeScale = 2.35,
		color = { 0.62, 0.76, 0.32 },
		asset = "KlebsiellaModel",
		body = { 2.8, 2.8, 4.8 },
		weak = { 0.10, 2.05, 1.95 },
	},
	Influenza = {
		id = "Influenza",
		label = "INFLUENZA",
		species = "Influenza A virus (swarm)",
		hp = 16,
		speed = 15,
		organDamage = 5,
		playerDamage = 5,
		attackCooldown = 1.0,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 1.15,
		color = { 0.12, 0.68, 0.64 },
		asset = "InfluenzaModel",
		body = { 3.2 },
		weak = { 0.05, 1.20, 1.90 },
		pack = 4,
		worth = 0.25,
	},
	Aspergillus = {
		id = "Aspergillus",
		label = "ASPERGILLUS",
		species = "Aspergillus fumigatus (bursts into spores)",
		hp = 58,
		speed = 12.5,
		organDamage = 26,
		playerDamage = 24,
		attackCooldown = 1.0,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.1,
		color = { 0.36, 0.58, 0.44 },
		asset = "AspergillusModel",
		body = { 3.4, 3.4, 4.0 },
		weak = { 0.05, 1.65, 1.90 },
		trait = "burst",
		sees = 36,
	},
	Entamoeba = {
		id = "Entamoeba",
		label = "ENTAMOEBA",
		species = "Entamoeba histolytica (giant)",
		hp = 300,
		speed = 4.8,
		organDamage = 60,
		playerDamage = 30,
		attackCooldown = 1.6,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.7,
		color = { 0.40, 0.36, 0.78 },
		asset = "EntamoebaModel",
		body = { 5.6, 3.4, 5.0 },
		weak = { 0.10, 2.20, 2.10 },
		worth = 2,
	},
	Candida = {
		id = "Candida",
		label = "CANDIDA",
		species = "Candida albicans (splits into buds)",
		hp = 70,
		speed = 7.6,
		organDamage = 18,
		playerDamage = 12,
		attackCooldown = 1.1,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.2,
		color = { 0.94, 0.84, 0.68 },
		asset = "CandidaModel",
		body = { 3.0, 3.0, 4.0 },
		weak = { 0.05, 1.80, 1.80 },
		trait = "split",
		worth = 0.5,
	},
	CandidaBud = {
		id = "CandidaBud",
		kin = "Candida",
		label = "BUD",
		species = "Candida albicans (bud)",
		hp = 18,
		speed = 11.5,
		organDamage = 6,
		playerDamage = 6,
		attackCooldown = 1.0,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 1.1,
		color = { 0.94, 0.84, 0.68 },
		asset = "CandidaModel",
		body = { 3.0, 3.0, 4.0 },
		weak = { 0.05, 1.80, 1.80 },
		worth = 0.25,
	},
	Trypanosoma = {
		id = "Trypanosoma",
		label = "TRYPANOSOMA",
		species = "Trypanosoma cruzi (charges)",
		hp = 64,
		speed = 8.4,
		organDamage = 20,
		playerDamage = 18,
		attackCooldown = 1.4,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.0,
		color = { 0.20, 0.72, 0.42 },
		asset = "TrypanosomaModel",
		body = { 2.2, 2.2, 6.0 },
		weak = { 0.05, 2.70, 1.60 },
		rod = true,
		trait = "charge",
		sees = 56,
	},
	-- Only in the Tumor objective. It sits where it grew and divides (ObjectiveRules).
	TumorCell = {
		id = "TumorCell",
		label = "TUMOR CELL",
		species = "Carcinoma (divides)",
		hp = 110, -- two sniper shots to the body, one to the core
		speed = 0,
		organDamage = 0,
		playerDamage = 12,
		attackCooldown = 1.3,
		attackKind = "melee",
		rangedRange = 0,
		rangedDamage = 0,
		rangedOrganDamage = 0,
		sizeScale = 2.4,
		color = { 0.62, 0.38, 0.72 },
		asset = "TumorModel",
		body = { 3.2 },
		weak = { 0.05, 1.45, 1.80 },
		trait = "divide",
	},
} :: { [string]: EnemyDef }

-- How many come in each wave and how fast. Which ones is up to the organ's `mix`.
local TOTALS = { 8, 11, 14, 17, 20, 23, 26, 29, 32, 35, 38, 41, 44, 48, 52 }
local INTERVALS =
	{ 0.90, 0.82, 0.74, 0.68, 0.62, 0.57, 0.53, 0.50, 0.47, 0.44, 0.42, 0.40, 0.37, 0.34, 0.32 }

-- Shares `total` out by weight, in whole enemies.
local function deal(total: number, pool: { Stages.Mix }): { { enemyId: string, count: number } }
	local weight, given, sofar = 0, 0, 0
	for _, m in pool do
		weight += m.share
	end
	local out = {}
	for _, m in pool do
		sofar += m.share
		local upto = math.round(total * sofar / weight)
		if upto > given then
			table.insert(out, { enemyId = m.id, count = upto - given })
			given = upto
		end
	end
	return out
end

function WaveState.wavesFor(stageId: string): { WaveDef }
	local waves = {}
	for n, total in TOTALS do
		local pools: { [string]: { Stages.Mix } } = { melee = {}, ranged = {} }
		for _, m in Stages.getById(stageId).mix do
			if n >= m.from then
				table.insert(pools[WaveState.ENEMIES[m.id].attackKind], m)
			end
		end
		local shooters = if #pools.ranged > 0 then math.round(total * W.Ranged) else 0
		local spawns = deal(total - shooters, pools.melee)
		table.move(deal(shooters, pools.ranged), 1, #pools.ranged, #spawns + 1, spawns)
		waves[n] = { spawns = spawns, spawnInterval = INTERVALS[n] }
	end
	return waves
end

-- How many times the wave list a squad faces.
function WaveState.crowd(squadSize: number, level: Difficulty.Level): number
	return (W.Solo + W.PerExtraPlayer * (math.clamp(squadSize, 1, 4) - 1)) * level.count
end

function WaveState.new(squadSize: number): State
	return {
		phase = "Hub",
		stageId = "heart",
		waveIndex = 0,
		totalWaves = #TOTALS,
		organHp = WaveState.ORGAN_MAX_HP,
		organMaxHp = WaveState.ORGAN_MAX_HP,
		squadSize = math.clamp(squadSize, 1, 4),
		remainingSpawns = {},
		spawnInterval = 1.5,
		maxAlive = W.AliveMax,
		activeEnemies = 0,
		pendingPicks = {},
		adaptationTimer = 0,
		lastOrganAttackerId = nil,
		level = Difficulty.of("heart"),
		objective = nil,
	}
end

function WaveState.setStage(state: State, stageId: string, difficulty: string?)
	local def = Stages.getById(stageId)
	state.stageId = def.id
	state.level = Difficulty.of(def.id, difficulty)
	state.organMaxHp = def.organMaxHp
	state.organHp = def.organMaxHp
	state.lastOrganAttackerId = nil
end

function WaveState.enterTesting(state: State)
	state.phase = "Testing"
	state.waveIndex = 0
	state.remainingSpawns = {}
	state.activeEnemies = 0
	state.pendingPicks = {}
	state.adaptationTimer = 0
end

-- Every enemy of a wave in the order they come, the species taking turns. `crowd` multiplies the list.
function WaveState.lineUp(waveDef: WaveDef, crowd: number): { string }
	local line = {}
	local counts: { { enemyId: string, left: number } } = {}
	local total = 0
	for _, entry in waveDef.spawns do
		local scaled = math.max(1, math.round(entry.count * crowd))
		table.insert(counts, { enemyId = entry.enemyId, left = scaled })
		total += scaled
	end
	while total > 0 do
		for _, c in counts do
			if c.left > 0 then
				for _ = 1, WaveState.ENEMIES[c.enemyId].pack or 1 do
					table.insert(line, c.enemyId)
				end
				c.left -= 1
				total -= 1
			end
		end
	end
	return line
end

-- The last wave is a plain fight: a card won there would come too late.
function WaveState.hasObjective(wave: number, total: number): boolean
	return wave > 0 and wave < total and wave % Tuning.Objectives.Every == 0
end

function WaveState.startNextWave(state: State, squadSize: number): boolean
	if state.phase == "Victory" or state.phase == "Defeat" then
		return false
	end
	local waves = WaveState.wavesFor(state.stageId)
	state.totalWaves = #waves
	local nextIndex = state.waveIndex + 1
	local waveDef = waves[nextIndex]
	if not waveDef then
		return false
	end

	if state.waveIndex > 0 then
		WaveState.healOrgan(state, (state.organMaxHp - state.organHp) * state.level.regain)
	end
	state.squadSize = math.clamp(squadSize, 1, 4)
	state.waveIndex = nextIndex
	state.phase = "Wave"
	local crowd = WaveState.crowd(state.squadSize, state.level)
	state.spawnInterval = waveDef.spawnInterval / crowd -- a bigger wave comes in faster, not for longer
	state.maxAlive = math.min(
		W.AliveMax,
		math.round(
			(W.AliveSolo + W.AlivePerExtraPlayer * (state.squadSize - 1)) * state.level.count
		)
	)
	state.pendingPicks = {}
	state.adaptationTimer = 0
	state.activeEnemies = 0
	state.remainingSpawns = WaveState.lineUp(waveDef, crowd)
	state.objective = if WaveState.hasObjective(nextIndex, state.totalWaves) then "active" else nil
	return true
end

function WaveState.popSpawn(state: State): string?
	if
		state.phase ~= "Wave"
		or #state.remainingSpawns == 0
		or state.activeEnemies >= state.maxAlive
	then
		return nil
	end
	local enemyId = table.remove(state.remainingSpawns, 1)
	state.activeEnemies += 1
	return enemyId
end

-- Enemies outside the wave list, such as the buds of a dead one. Call this before the parent is removed, or the wave may end too early.
function WaveState.onEnemySplit(state: State, count: number)
	state.activeEnemies += count
end

function WaveState.damageOrgan(state: State, amount: number, attackerEnemyId: string?)
	if state.phase == "Defeat" or state.phase == "Victory" or state.phase == "Testing" then
		return
	end
	if amount > 0 and attackerEnemyId and attackerEnemyId ~= "" then
		state.lastOrganAttackerId = attackerEnemyId
	end
	state.organHp = math.max(0, state.organHp - math.max(0, amount))
	if state.organHp == 0 then
		state.phase = "Defeat"
		state.remainingSpawns = {}
	end
end

local FATALITY_REPORTS: { [string]: { headline: string, detail: string } } = {
	Tuberculosis = {
		headline = "The patient has died of tuberculosis",
		detail = "Mycobacterium tuberculosis caused irreversible tissue cavitation and hypoxia.",
	},
	EColi = {
		headline = "The patient has died of E. coli sepsis",
		detail = "Escherichia coli triggered acute bacteremia and systemic organ failure.",
	},
	Staphylococcus = {
		headline = "The patient has died of staphylococcal shock",
		detail = "Staphylococcus aureus breached the tissue barrier, leading to acute necrosis.",
	},
	Streptococcus = {
		headline = "The patient has died of streptococcal infection",
		detail = "Streptococcus pneumoniae induced fatal inflammatory consolidation.",
	},
	Salmonella = {
		headline = "The patient has died of systemic salmonellosis",
		detail = "Salmonella enterica overwhelmed host defenses with invasive septic shock.",
	},
	Klebsiella = {
		headline = "The patient has died of Klebsiella infection",
		detail = "Klebsiella pneumoniae caused rapid necrotizing tissue collapse.",
	},
	Influenza = {
		headline = "The patient has died of influenza",
		detail = "Influenza A virus destroyed the airway lining, leading to respiratory failure.",
	},
	Aspergillus = {
		headline = "The patient has died of invasive aspergillosis",
		detail = "Aspergillus fumigatus grew into the blood vessels and caused fatal hemorrhage.",
	},
	TumorCell = {
		headline = "The patient has died of cancer",
		detail = "A malignant tumor outgrew the healthy tissue and took over the organ.",
	},
	Hemorrhage = {
		headline = "The patient has bled to death",
		detail = "Too many open wounds led to hemorrhagic shock and circulatory collapse.",
	},
	Entamoeba = {
		headline = "The patient has died of an amoebic abscess",
		detail = "Entamoeba histolytica dissolved the surrounding tissue until the abscess ruptured.",
	},
	Candida = {
		headline = "The patient has died of invasive candidiasis",
		detail = "Candida albicans entered the bloodstream and seeded abscesses in several organs.",
	},
	Trypanosoma = {
		headline = "The patient has died of Chagas disease",
		detail = "Trypanosoma cruzi destroyed the muscle fibers and caused fatal organ failure.",
	},
}
FATALITY_REPORTS.CandidaBud = FATALITY_REPORTS.Candida

function WaveState.getFatalityReport(_stageId: string, enemyId: string?): (string, string)
	local report = if enemyId then FATALITY_REPORTS[enemyId] else nil
	if report then
		return report.headline, report.detail
	end
	return "The patient has succumbed to infection",
		"Pathogen load exceeded host immune containment capacity."
end

function WaveState.healOrgan(state: State, amount: number)
	if state.phase == "Defeat" or state.phase == "Victory" then
		return
	end
	state.organHp = math.min(state.organMaxHp, state.organHp + math.max(0, amount))
end

-- The wave is over once everything is dead and its objective is won or lost. Only a won one brings adaptations.
local function endIfOver(state: State, playerIds: { number })
	if state.activeEnemies > 0 or #state.remainingSpawns > 0 or state.objective == "active" then
		return
	end
	if state.waveIndex >= state.totalWaves then
		state.phase = "Victory"
	elseif state.objective == "won" then
		state.phase = "Adaptation"
		state.adaptationTimer = WaveState.ADAPTATION_DURATION
		state.pendingPicks = {}
		for _, userId in playerIds do
			state.pendingPicks[userId] = true
		end
	else
		state.phase = "Waiting"
	end
end

function WaveState.onEnemyRemoved(state: State, playerIds: { number })
	if state.phase == "Wave" then
		state.activeEnemies = math.max(0, state.activeEnemies - 1)
		endIfOver(state, playerIds)
	end
end

function WaveState.endObjective(state: State, won: boolean, playerIds: { number })
	if state.phase == "Wave" and state.objective == "active" then
		state.objective = if won then "won" else "lost"
		endIfOver(state, playerIds)
	end
end

function WaveState.recordPick(state: State, userId: number): boolean
	if state.phase ~= "Adaptation" then
		return false
	end
	state.pendingPicks[userId] = nil
	return next(state.pendingPicks) == nil
end

function WaveState.tickAdaptation(state: State, dt: number): boolean
	if state.phase ~= "Adaptation" then
		return false
	end
	state.adaptationTimer = math.max(0, state.adaptationTimer - dt)
	return state.adaptationTimer == 0
end

return WaveState
