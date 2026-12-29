local Difficulty = require("../src/shared/Difficulty")
local Stages = require("../src/shared/Stages")
local WaveState = require("../src/shared/WaveState")

-- Every organ is harder than the one before it, and every bed harder than the bed before it.
for i, stage in Stages.LIST do
	for n, bed in Difficulty.LIST do
		local level = Difficulty.of(stage.id, bed.id)
		local easier = {}
		if n > 1 then
			table.insert(easier, Difficulty.of(stage.id, Difficulty.LIST[n - 1].id))
		end
		if i > 1 then
			table.insert(easier, Difficulty.of(Stages.LIST[i - 1].id, bed.id))
		end
		for _, other in easier do
			assert(
				level.count > other.count
					and level.health > other.health
					and level.harm > other.harm
			)
			assert(level.speed > other.speed and level.dna > other.dna)
		end
	end
end
assert(Difficulty.LIST[1].health == 1, "working out a level must not change the table")
assert(Difficulty.of("lungs", "nonsense").id == "easy", "forged data must not break a match")

-- Between waves the organ regains only its share.
for id, regained in { easy = 50, medium = 25, hard = 0 } do
	local st = WaveState.new(1)
	WaveState.setStage(st, "heart", id)
	WaveState.startNextWave(st, 1)
	WaveState.damageOrgan(st, 100, "EColi")
	WaveState.startNextWave(st, 1)
	assert(st.organHp == st.organMaxHp - 100 + regained, `{id}: {st.organHp}`)
end

-- Enemies in a whole match.
local function total(stageId, id, squad)
	local st = WaveState.new(squad)
	WaveState.setStage(st, stageId, id)
	local n, most = 0, 0
	for _ = 1, #WaveState.wavesFor(stageId) do
		assert(WaveState.startNextWave(st, squad))
		for _, id in st.remainingSpawns do
			n += 1 / (WaveState.ENEMIES[id].pack or 1)
		end
		most = math.max(most, st.maxAlive)
	end
	return n, most
end
for _, stage in Stages.LIST do
	for _, bed in Difficulty.LIST do
		local last = 0
		for squad = 1, 4 do
			local n, most = total(stage.id, bed.id, squad)
			assert(
				n > last * 1.2,
				`{stage.id} {bed.id}: {squad} players must face clearly more than {squad - 1}`
			)
			assert(
				squad == 1 or n / squad < last / (squad - 1),
				"each player's own share must shrink with company"
			)
			assert(most <= 60, "too many at once for a phone")
			last = n
		end
	end
end
local easy, hard = total("lungs", "easy", 1), total("heart", "hard", 1)
assert(easy < 437 * 0.65 and hard > easy * 1.8, `solo: {easy} easy, {hard} hard`)
print("test_difficulty ok")
