--!strict

export type Phase = "Hub" | "Waiting" | "Wave" | "Adaptation" | "Victory" | "Defeat"

export type EnemyDef = {
	id: string,
	label: string,
	species: string,
	hp: number,
	speed: number,
	organDamage: number,
	playerDamage: number,
	attackCooldown: number,
	color: { number },
}

export type WaveDef = {
	spawns: { { enemyId: string, count: number } },
	spawnInterval: number,
}

export type State = {
	phase: Phase,
	waveIndex: number,
	totalWaves: number,
	organHp: number,
	organMaxHp: number,
	squadSize: number,
	remainingSpawns: { string },
	spawnInterval: number,
	activeEnemies: number,
	pendingPicks: { [number]: boolean },
	adaptationTimer: number,
}

local WaveState = {}

WaveState.ADAPTATION_DURATION = 25
WaveState.ADAPTATION_EVERY_WAVES = 2
WaveState.ORGAN_NAME = "HEART (MYOCARDIUM)"
WaveState.ORGAN_MAX_HP = 220

-- Scientifically accurate bacterial species causing systemic heart/tissue infection.
WaveState.ENEMIES = {
	EColi = {
		id = "EColi",
		label = "E. COLI",
		species = "Escherichia coli (rod bacillus)",
		hp = 50,
		speed = 8.2,
		organDamage = 16,
		playerDamage = 10,
		attackCooldown = 1.0,
		color = { 0.54, 0.24, 0.68 },
	},
	Staphylococcus = {
		id = "Staphylococcus",
		label = "STAPHYLOCOCCUS",
		species = "Staphylococcus aureus (cocci cluster)",
		hp = 72,
		speed = 6.2,
		organDamage = 22,
		playerDamage = 14,
		attackCooldown = 1.15,
		color = { 0.88, 0.70, 0.18 },
	},
} :: { [string]: EnemyDef }

WaveState.WAVES = {
	{
		spawns = { { enemyId = "EColi", count = 5 } },
		spawnInterval = 1.7,
	},
	{
		spawns = { { enemyId = "EColi", count = 4 }, { enemyId = "Staphylococcus", count = 4 } },
		spawnInterval = 1.35,
	},
	{
		spawns = { { enemyId = "EColi", count = 6 }, { enemyId = "Staphylococcus", count = 6 } },
		spawnInterval = 1.05,
	},
	{
		spawns = { { enemyId = "EColi", count = 8 }, { enemyId = "Staphylococcus", count = 8 } },
		spawnInterval = 0.85,
	},
} :: { WaveDef }

function WaveState.scaleCount(baseCount: number, squadSize: number): number
	local clamped = math.clamp(squadSize, 1, 4)
	return math.max(1, math.floor(baseCount * (1 + 0.5 * (clamped - 1)) + 0.5))
end

function WaveState.new(squadSize: number): State
	return {
		phase = "Hub",
		waveIndex = 0,
		totalWaves = #WaveState.WAVES,
		organHp = WaveState.ORGAN_MAX_HP,
		organMaxHp = WaveState.ORGAN_MAX_HP,
		squadSize = math.clamp(squadSize, 1, 4),
		remainingSpawns = {},
		spawnInterval = 1.5,
		activeEnemies = 0,
		pendingPicks = {},
		adaptationTimer = 0,
	}
end

function WaveState.resetToHub(state: State, squadSize: number)
	state.phase = "Hub"
	state.waveIndex = 0
	state.organHp = WaveState.ORGAN_MAX_HP
	state.squadSize = math.clamp(squadSize, 1, 4)
	state.remainingSpawns = {}
	state.activeEnemies = 0
	state.pendingPicks = {}
	state.adaptationTimer = 0
end

function WaveState.startNextWave(state: State, squadSize: number): boolean
	if state.phase == "Victory" or state.phase == "Defeat" then
		return false
	end
	local nextIndex = state.waveIndex + 1
	local waveDef = WaveState.WAVES[nextIndex]
	if not waveDef then
		return false
	end

	state.squadSize = math.clamp(squadSize, 1, 4)
	state.waveIndex = nextIndex
	state.phase = "Wave"
	state.spawnInterval = waveDef.spawnInterval
	state.pendingPicks = {}
	state.adaptationTimer = 0
	state.remainingSpawns = {}
	state.activeEnemies = 0

	local counts: { { enemyId: string, left: number } } = {}
	local total = 0
	for _, entry in waveDef.spawns do
		local scaled = WaveState.scaleCount(entry.count, state.squadSize)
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
	if state.phase ~= "Wave" or #state.remainingSpawns == 0 then
		return nil
	end
	local enemyId = table.remove(state.remainingSpawns, 1)
	state.activeEnemies += 1
	return enemyId
end

function WaveState.damageOrgan(state: State, amount: number)
	if state.phase == "Defeat" or state.phase == "Victory" then
		return
	end
	state.organHp = math.max(0, state.organHp - math.max(0, amount))
	if state.organHp == 0 then
		state.phase = "Defeat"
		state.remainingSpawns = {}
	end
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
