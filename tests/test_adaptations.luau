local Adaptations = require("../src/shared/Adaptations")

local function seq(values)
	local i = 0
	return function()
		i += 1
		return values[((i - 1) % #values) + 1]
	end
end

-- Verify active adaptations per class (Macrophage 11, Neutrophil 9, BCell 9, NKT 9) and zero death-contingent cards.
local mList = Adaptations.getForClass("Macrophage")
local nList = Adaptations.getForClass("Neutrophil")
local bList = Adaptations.getForClass("BCell")
local kList = Adaptations.getForClass("NKT")
assert(#mList == 11, "expected 11 Macrophage adaptations, got " .. #mList)
assert(#nList == 9, "expected 9 Neutrophil adaptations, got " .. #nList)
assert(#bList == 9, "expected 9 BCell adaptations, got " .. #bList)
assert(#kList == 9, "expected 9 NKT adaptations, got " .. #kList)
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

print("test_adaptations ok")
