--!strict

local Difficulty = require("./Difficulty")
local Stages = require("./Stages")
local W = require("./Tuning").Waves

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
}

export type WaveDef = {
	spawns: { { enemyId: string, count: number } },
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
}

local WaveState = {}

WaveState.ADAPTATION_DURATION = 25
WaveState.SHIFT_WAIT_DURATION = 10
WaveState.ADAPTATION_EVERY_WAVES = 2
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
	},
} :: { [string]: EnemyDef }

-- 4 species per organ stage, weighted heavily toward aggressive melee (~75% melee / ~25% ranged).
local function buildWavesForStage(stageId: string): { WaveDef }
	local st = Stages.getById(stageId)
	local e1 = st.enemies[1]
	local e2 = st.enemies[2]
	local e3 = st.enemies[3] or e1
	local e4 = st.enemies[4] or e2
	return {
		{
			spawns = {
				{ enemyId = e1, count = 4 },
				{ enemyId = e2, count = 3 },
				{ enemyId = e4, count = 1 },
			},
			spawnInterval = 0.90,
		},
		{
			spawns = {
				{ enemyId = e1, count = 4 },
				{ enemyId = e2, count = 4 },
				{ enemyId = e3, count = 3 },
				{ enemyId = e4, count = 2 },
			},
			spawnInterval = 0.78,
		},
		{
			spawns = {
				{ enemyId = e1, count = 6 },
				{ enemyId = e2, count = 5 },
				{ enemyId = e3, count = 5 },
				{ enemyId = e4, count = 2 },
			},
			spawnInterval = 0.68,
		},
		{
			spawns = {
				{ enemyId = e1, count = 7 },
				{ enemyId = e2, count = 6 },
				{ enemyId = e3, count = 6 },
				{ enemyId = e4, count = 3 },
			},
			spawnInterval = 0.60,
		},
		{
			spawns = {
				{ enemyId = e1, count = 8 },
				{ enemyId = e2, count = 7 },
				{ enemyId = e3, count = 7 },
				{ enemyId = e4, count = 4 },
			},
			spawnInterval = 0.54,
		},
		{
			spawns = {
				{ enemyId = e1, count = 9 },
				{ enemyId = e2, count = 8 },
				{ enemyId = e3, count = 8 },
				{ enemyId = e4, count = 5 },
			},
			spawnInterval = 0.48,
		},
		{
			spawns = {
				{ enemyId = e1, count = 10 },
				{ enemyId = e2, count = 9 },
				{ enemyId = e3, count = 10 },
				{ enemyId = e4, count = 5 },
			},
			spawnInterval = 0.44,
		},
		{
			spawns = {
				{ enemyId = e1, count = 12 },
				{ enemyId = e2, count = 10 },
				{ enemyId = e3, count = 10 },
				{ enemyId = e4, count = 6 },
			},
			spawnInterval = 0.40,
		},
		{
			spawns = {
				{ enemyId = e1, count = 14 },
				{ enemyId = e2, count = 12 },
				{ enemyId = e3, count = 12 },
				{ enemyId = e4, count = 6 },
			},
			spawnInterval = 0.36,
		},
		{
			spawns = {
				{ enemyId = e1, count = 16 },
				{ enemyId = e2, count = 14 },
				{ enemyId = e3, count = 14 },
				{ enemyId = e4, count = 8 },
			},
			spawnInterval = 0.32,
		},
	}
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
		totalWaves = 10,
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

function WaveState.startNextWave(state: State, squadSize: number): boolean
	if state.phase == "Victory" or state.phase == "Defeat" then
		return false
	end
	local waves = buildWavesForStage(state.stageId)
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
	state.remainingSpawns = {}
	state.activeEnemies = 0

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
				table.insert(state.remainingSpawns, c.enemyId)
				c.left -= 1
				total -= 1
			end
		end
	end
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
}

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

function WaveState.onEnemyRemoved(state: State, playerIds: { number })
	if state.phase ~= "Wave" then
		return
	end
	state.activeEnemies = math.max(0, state.activeEnemies - 1)
	if state.activeEnemies == 0 and #state.remainingSpawns == 0 then
		if state.waveIndex >= state.totalWaves then
			state.phase = "Victory"
		elseif state.waveIndex % WaveState.ADAPTATION_EVERY_WAVES == 0 then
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
