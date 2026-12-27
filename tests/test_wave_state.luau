local Stages = require("../src/shared/Stages")
local WaveState = require("../src/shared/WaveState")

local function drainWave(st, players)
	while WaveState.popSpawn(st) do
	end
	while st.activeEnemies > 0 do
		WaveState.onEnemyRemoved(st, players)
	end
end

assert(#Stages.LIST == 3)
assert(Stages.getById("heart").shape == "circular")
assert(Stages.getById("lungs").shape == "corridors")
assert(Stages.getById("liver").shape == "hex_hall")

local st = WaveState.new(2)
assert(st.phase == "Hub" and st.stageId == "heart")
assert(WaveState.ENEMIES.Spore == nil)
for _, stage in Stages.LIST do
	for _, eid in stage.enemies do
		assert(WaveState.ENEMIES[eid] ~= nil, "missing enemy def: " .. eid)
	end
end

-- Testing phase ignores organ damage.
WaveState.enterTesting(st)
assert(st.phase == "Testing")
WaveState.damageOrgan(st, 999)
assert(st.phase == "Testing")

-- Lungs stage progression.
WaveState.resetToHub(st, 2)
WaveState.setStage(st, "lungs")
assert(st.stageId == "lungs" and st.organHp == Stages.getById("lungs").organMaxHp)
assert(WaveState.startNextWave(st, 2, "lungs"))
assert(st.remainingSpawns[1] == "Streptococcus")
drainWave(st, { 1, 2 })
assert(st.phase == "Waiting")
assert(WaveState.startNextWave(st, 2))
drainWave(st, { 1, 2 })
assert(st.phase == "Adaptation")
assert(WaveState.recordPick(st, 1) == false)
assert(WaveState.recordPick(st, 2) == true)
assert(WaveState.startNextWave(st, 2))
drainWave(st, { 1, 2 })
assert(WaveState.startNextWave(st, 2))
drainWave(st, { 1, 2 })
assert(st.phase == "Victory")

print("test_wave_state ok")
