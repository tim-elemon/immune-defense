local Adaptations = require("../src/shared/Adaptations")

local function seq(values)
	local i = 0
	return function()
		i += 1
		return values[((i - 1) % #values) + 1]
	end
end

-- Verify active adaptations per class (two of each class are mutations) and zero death-contingent cards.
local mList = Adaptations.getForClass("Macrophage")
local nList = Adaptations.getForClass("Neutrophil")
local bList = Adaptations.getForClass("BCell")
local kList = Adaptations.getForClass("NKT")
assert(#mList == 13, "expected 13 Macrophage adaptations, got " .. #mList)
assert(#nList == 11, "expected 11 Neutrophil adaptations, got " .. #nList)
assert(#bList == 11, "expected 11 BCell adaptations, got " .. #bList)
assert(#kList == 11, "expected 11 NKT adaptations, got " .. #kList)
assert(Adaptations.getById("apoptosis_bomb") == nil, "apoptosis_bomb must be removed")
assert(Adaptations.getById("overclocked_golgi") == nil, "overclocked_golgi must be removed")
assert(Adaptations.getById("degranulation") == nil, "degranulation must be removed")
assert(Adaptations.getById("chloride_lance") == nil, "chloride_lance must be removed")
assert(Adaptations.getById("chain_snare") == nil, "chain_snare must be removed")
for _, a in Adaptations.POOL do
	local lower = string.lower(a.description)
	assert(not string.find(lower, "dying"), "no death-contingent adaptations: " .. a.id)
end

local owned = {}
local picks = Adaptations.pickThree(owned, seq({ 0.1, 0.5, 0.9 }), "Macrophage")
assert(#picks == 3, "expected 3 picks")
local seen = {}
for _, a in picks do
	assert(not seen[a.id], "duplicate adaptation picked: " .. a.id)
	assert(a.classId == "Macrophage")
	seen[a.id] = true
end

for _, a in mList do
	owned[a.id] = true
end
assert(#Adaptations.pickThree(owned, nil, "Macrophage") == 0)

local nPicks = Adaptations.pickThree({}, seq({ 0.1, 0.5, 0.9 }), "Neutrophil")
assert(#nPicks == 3)
for _, a in nPicks do
	assert(a.classId == "Neutrophil")
end

-- Nothing that needs a teammate for a solo player, and stronger cards turn up less often.
local drawn = { common = 0, uncommon = 0, rare = 0 }
local kinds = { common = 0, uncommon = 0, rare = 0 }
for _, a in mList do
	kinds[a.strength] = (kinds[a.strength] or 0) + (if a.team then 0 else 1)
end
for _ = 1, 4000 do
	for _, a in Adaptations.pickThree({}, nil, "Macrophage", true) do
		assert(not a.team, `{a.id} was offered to a solo player`)
		assert(a.strength ~= "mutation", "mutations wait for level 7")
		drawn[a.strength] += 1
	end
end
local function each(strength)
	return drawn[strength] / kinds[strength]
end
assert(
	each("common") > each("uncommon") * 1.15 and each("uncommon") > each("rare") * 1.5,
	`{each("common")} / {each("uncommon")} / {each("rare")}`
)

local mutations = 0
for _ = 1, 2000 do
	for _, a in Adaptations.pickThree({}, nil, "NKT", false, true) do
		mutations += if a.strength == "mutation" then 1 else 0
	end
end
assert(mutations > 100 and mutations < 1000, `{mutations} mutations in 2000 hands`)

print("test_adaptations ok")
