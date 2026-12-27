local WaveState = require("../src/shared/WaveState")

local function drainWave(st, players)
	while WaveState.popSpawn(st) do
	end
	while st.activeEnemies > 0 do
		WaveState.onEnemyRemoved(st, players)
	end
end

-- Squad scaling 1..4 clamps cleanly.
assert(WaveState.scaleCount(4, 1) == 4)
assert(WaveState.scaleCount(4, 2) == 6)
assert(WaveState.scaleCount(4, 4) == 10)
assert(WaveState.scaleCount(4, 9) == 10)

local st = WaveState.new(2)
assert(st.phase == "Hub" and st.totalWaves == 4)
assert(WaveState.ENEMIES.Spore == nil, "Spore must be removed")
assert(WaveState.ENEMIES.EColi and WaveState.ENEMIES.Staphylococcus, "missing accurate species")
local players = { 101, 202 }

-- Wave 1 clear -> Waiting (adaptation only every 2 waves).
assert(WaveState.startNextWave(st, 2))
assert(st.phase == "Wave" and st.waveIndex == 1)
assert(#st.remainingSpawns == WaveState.scaleCount(5, 2))
drainWave(st, players)
assert(st.phase == "Waiting")

-- Wave 2 clear -> Adaptation with both players pending.
assert(WaveState.startNextWave(st, 2))
assert(st.waveIndex == 2)
drainWave(st, players)
assert(st.phase == "Adaptation")
assert(WaveState.recordPick(st, 101) == false)
assert(WaveState.recordPick(st, 202) == true)

-- Wave 3 clear -> Waiting; also verify adaptation timer expiry logic directly.
assert(WaveState.startNextWave(st, 2))
drainWave(st, players)
assert(st.phase == "Waiting")

-- Wave 4 clear -> Victory -> resetToHub.
assert(WaveState.startNextWave(st, 2))
drainWave(st, players)
assert(st.phase == "Victory")
WaveState.resetToHub(st, 2)
assert(st.phase == "Hub" and st.waveIndex == 0 and st.organHp == st.organMaxHp)

-- Organ damage / heal / defeat path.
local st2 = WaveState.new(1)
WaveState.startNextWave(st2, 1)
WaveState.damageOrgan(st2, 50)
assert(st2.organHp == st2.organMaxHp - 50)
WaveState.healOrgan(st2, 999)
assert(st2.organHp == st2.organMaxHp)
WaveState.damageOrgan(st2, 9999)
assert(st2.phase == "Defeat" and st2.organHp == 0)
assert(WaveState.startNextWave(st2, 1) == false)

-- Timer expiry on Adaptation phase.
local st3 = WaveState.new(1)
WaveState.startNextWave(st3, 1)
drainWave(st3, { 1 })
WaveState.startNextWave(st3, 1)
drainWave(st3, { 1 })
assert(st3.phase == "Adaptation")
assert(WaveState.tickAdaptation(st3, 5) == false)
assert(WaveState.tickAdaptation(st3, WaveState.ADAPTATION_DURATION) == true)

print("test_wave_state ok")
