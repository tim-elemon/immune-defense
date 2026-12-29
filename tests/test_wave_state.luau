local Objectives = require("../src/shared/Objectives")
local Stages = require("../src/shared/Stages")
local WaveState = require("../src/shared/WaveState")

local function drainWave(st, players)
	repeat
		while WaveState.popSpawn(st) do
		end
		assert(st.activeEnemies <= st.maxAlive)
		WaveState.onEnemyRemoved(st, players)
	until st.activeEnemies == 0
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

-- Few enemies shoot, everybody in the mix turns up on time, and packs stay together.
for _, stage in Stages.LIST do
	local seen = {}
	for n, wave in WaveState.wavesFor(stage.id) do
		local all, shooters = 0, 0
		for _, s in wave.spawns do
			seen[s.enemyId] = seen[s.enemyId] or n
			all += s.count
			shooters += if WaveState.ENEMIES[s.enemyId].attackKind == "ranged" then s.count else 0
		end
		assert(n > 1 or shooters == 0, "nobody shoots in the first wave")
		assert(shooters / all <= 0.1, `{stage.id} wave {n}: {shooters} of {all} shoot`)
		assert(n < 3 or shooters > 0, `{stage.id} wave {n} has no shooter`)
	end
	for _, m in stage.mix do
		assert(
			seen[m.id] == m.from,
			`{m.id} should first be in wave {m.from} of the {stage.id}, not {seen[m.id]}`
		)
	end
end
local flu = WaveState.new(2)
WaveState.setStage(flu, "lungs")
for _ = 1, 3 do
	WaveState.startNextWave(flu, 2)
end
local first = table.find(flu.remainingSpawns, "Influenza") :: number
for i = first, first + WaveState.ENEMIES.Influenza.pack - 1 do
	assert(flu.remainingSpawns[i] == "Influenza", "a pack must come out together")
end

-- A wave goes on while the buds of its last enemy live.
local split = WaveState.new(1)
WaveState.startNextWave(split, 1)
split.remainingSpawns, split.activeEnemies = {}, 1
WaveState.onEnemySplit(split, 2)
WaveState.onEnemyRemoved(split, { 1 })
WaveState.onEnemyRemoved(split, { 1 })
assert(split.phase == "Wave")
WaveState.onEnemyRemoved(split, { 1 })
assert(split.phase == "Waiting")

-- Testing phase ignores organ damage.
WaveState.enterTesting(st)
assert(st.phase == "Testing")
WaveState.damageOrgan(st, 999)
assert(st.phase == "Testing")

-- A whole match in the lungs: 15 waves, an objective every third one but not in the last, the organ keeps its wounds.
st = WaveState.new(2)
WaveState.setStage(st, "lungs")
assert(st.stageId == "lungs" and st.organHp == Stages.getById("lungs").organMaxHp)
local adaptCount = 0
assert(st.totalWaves == 15)
for w = 1, 15 do
	assert(WaveState.startNextWave(st, 2))
	if w == 1 then
		assert(st.remainingSpawns[1] == "Streptococcus")
		WaveState.damageOrgan(st, 40)
		local afterDmg = st.organHp
		WaveState.healOrgan(st, 5)
		assert(st.organHp == afterDmg + 5)
	elseif w == 2 then
		assert(st.organHp < st.organMaxHp, "organ must not auto-heal to full between waves")
	end
	assert((st.objective == "active") == (w % 3 == 0 and w < 15))
	if w == 6 then -- won while enemies are left: the cards come once those are dead
		WaveState.endObjective(st, true, { 1, 2 })
		assert(st.phase == "Wave")
	end
	drainWave(st, { 1, 2 })
	if st.objective == "active" then
		assert(st.phase == "Wave", "a wave must wait for its objective")
		WaveState.endObjective(st, w ~= 9, { 1, 2 })
	end
	if w == 15 then
		assert(st.phase == "Victory")
	elseif w % 3 == 0 and w ~= 9 then
		adaptCount += 1
		assert(st.phase == "Adaptation")
		assert(WaveState.recordPick(st, 1) == false)
		assert(WaveState.recordPick(st, 2) == true)
	else
		assert(st.phase == "Waiting")
	end
end
assert(adaptCount == 3, "only a won objective brings adaptations: " .. adaptCount)

-- Killing-blow pathogen tracking and medical fatality reports.
local stFail = WaveState.new(1)
WaveState.setStage(stFail, "lungs")
assert(WaveState.startNextWave(stFail, 1))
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

-- No objective twice before all have been played.
local used = {}
for n = 1, #Objectives.LIST do
	local def = Objectives.choose(used, n / #Objectives.LIST) :: any
	assert(def and not used[def.id])
	used[def.id] = true
end
assert(Objectives.choose(used, 0.5) == nil)
assert(Objectives.choose({}, 0) and Objectives.choose({}, 1))

print("test_wave_state ok")
