local Adaptations = require("../src/shared/Adaptations")
local Classes = require("../src/shared/Classes")
local Progression = require("../src/shared/Progression")

local total = 0
for i, cost in Progression.COST do
	assert(Progression.levelOf(total) == i)
	local level, have, need = Progression.levelOf(total + cost - 0.5)
	assert(level == i and need == cost and math.abs(have - (cost - 0.5)) < 1e-6)
	total += cost
end
assert(
	Progression.levelOf(total) == Progression.MAX
		and Progression.levelOf(total + 9999) == Progression.MAX
)

-- Every class climbs the whole ladder with its own choices, and no name is used twice.
local seen = {}
for _, def in Classes.ROSTER do
	local track = assert(Progression.TRACKS[def.id], `{def.id} has no levels`)
	for _, level in Progression.CHOICE_LEVELS do
		-- The Macrophage's third perk was taken out and has no replacement yet.
		local most = if level == 9 then 1 elseif level == 3 and def.id == "Macrophage" then 2 else 3
		assert(#track.choices[level] == most, `{def.id} level {level}`)
		for _, choice in track.choices[level] do
			assert(not seen[choice.id] and not Adaptations.getById(choice.id), choice.id)
			assert(#choice.description <= 100, `{choice.name}: too long for its card`)
			seen[choice.id] = true
		end
	end
	local one, two, four =
		Progression.bonus(def.id, 1), Progression.bonus(def.id, 2), Progression.bonus(def.id, 4)
	assert(one.fire * one.move * one.reload == 1)
	assert(math.abs(two.fire * two.move * two.reload - 1.05) < 1e-6)
	assert(math.abs(four.fire * four.move * four.reload - 1.05 * 1.1) < 1e-6)
end
assert(Progression.rerolls(5) == 0 and Progression.rerolls(6) == 1 and Progression.rerolls(10) == 2)

-- A client can only pick what its level allows.
Progression.BUILT[3] = true
local atThree = Progression.COST[1] + Progression.COST[2]
assert(Progression.canPick("NKT", 3, atThree, "wall_hunter"))
assert(not Progression.canPick("NKT", 3, atThree - 1, "wall_hunter"))
assert(not Progression.canPick("NKT", 3, atThree, "engulf"), "a perk of another class")
assert(
	not Progression.canPick("NKT", 4, 1e9, "wall_hunter")
		and not Progression.canPick("Nobody", 3, 1e9, "swing")
)
print("test_progression ok")
