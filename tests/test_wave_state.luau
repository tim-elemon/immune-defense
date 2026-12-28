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
	assert(#stage.enemies >= 4, "expected at least 4 enemy types on " .. stage.id)
	for _, eid in stage.enemies do
		assert(WaveState.ENEMIES[eid] ~= nil, "missing enemy def: " .. eid)
	end
end

-- Testing phase ignores organ damage.
WaveState.enterTesting(st)
assert(st.phase == "Testing")
WaveState.damageOrgan(st, 999)
assert(st.phase == "Testing")

-- Lungs stage progression (10 waves, adaptation every 2 waves = 4 picks, organ persists across waves).
WaveState.resetToHub(st, 2)
WaveState.setStage(st, "lungs")
assert(st.stageId == "lungs" and st.organHp == Stages.getById("lungs").organMaxHp)
local adaptCount = 0
for w = 1, 10 do
	assert(WaveState.startNextWave(st, 2, if w == 1 then "lungs" else nil))
	if w == 1 then
		assert(st.remainingSpawns[1] == "Streptococcus")
		WaveState.damageOrgan(st, 40)
		local afterDmg = st.organHp
		WaveState.healOrgan(st, 5)
		assert(st.organHp == afterDmg + 5)
	elseif w == 2 then
		assert(st.organHp < st.organMaxHp, "organ must not auto-heal to full between waves")
	end
	drainWave(st, { 1, 2 })
	if w == 10 then
		assert(st.phase == "Victory")
	elseif w % 2 == 0 then
		adaptCount += 1
		assert(st.phase == "Adaptation")
		assert(WaveState.recordPick(st, 1) == false)
		assert(WaveState.recordPick(st, 2) == true)
	else
		assert(st.phase == "Waiting")
	end
end
assert(adaptCount == 4, "expected 4 adaptation picks across 10 waves, got " .. adaptCount)

-- Killing-blow pathogen tracking and medical fatality reports.
local stFail = WaveState.new(1)
assert(WaveState.startNextWave(stFail, 1, "lungs"))
WaveState.damageOrgan(stFail, 20, "Streptococcus")
assert(stFail.lastOrganAttackerId == "Streptococcus")
WaveState.damageOrgan(stFail, 999, "Tuberculosis")
assert(stFail.phase == "Defeat" and stFail.lastOrganAttackerId == "Tuberculosis")
WaveState.damageOrgan(stFail, 50, "EColi")
assert(stFail.lastOrganAttackerId == "Tuberculosis", "must ignore hits after Defeat")
local head, det = WaveState.getFatalityReport("lungs", stFail.lastOrganAttackerId)
assert(head:lower():find("tuberculosis") ~= nil, "expected tuberculosis headline: " .. head)
assert(det:lower():find("mycobacterium") ~= nil, "expected scientific detail: " .. det)
for eid in WaveState.ENEMIES do
	local h, d = WaveState.getFatalityReport("heart", eid)
	assert(#h > 10 and #d > 10)
	assert(h:lower():find("level") == nil and h:lower():find("game") == nil)
end
local fh, fd = WaveState.getFatalityReport("heart", nil)
assert(fh:lower():find("succumbed") ~= nil and #fd > 10)
WaveState.resetToHub(stFail, 1)
assert(stFail.lastOrganAttackerId == nil)

print("test_wave_state ok")
