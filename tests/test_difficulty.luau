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
			assert(level.health > other.health and level.harm > other.harm)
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
print("test_difficulty ok")
