local Adaptations = require("../src/shared/Adaptations")

-- Deterministic sequence helper.
local function seq(values)
	local i = 0
	return function()
		i += 1
		return values[((i - 1) % #values) + 1]
	end
end

local owned = {}
local picks = Adaptations.pickThree(owned, seq({ 0.1, 0.5, 0.9 }))
assert(#picks == 3, "expected 3 picks")
local seen = {}
for _, a in picks do
	assert(not seen[a.id], "duplicate adaptation picked: " .. a.id)
	seen[a.id] = true
end

-- Excludes owned cards.
owned.sticky_pseudopods = true
owned.triage_splash = true
owned.phagocytic_chain = true
owned.cross_presentation = true
local remaining = Adaptations.pickThree(owned, seq({ 0.0 }))
assert(#remaining == 2, "expected 2 remaining picks, got " .. #remaining)
for _, a in remaining do
	assert(not owned[a.id], "picked already-owned adaptation: " .. a.id)
end

-- Exhausted pool returns empty list cleanly.
owned.overclocked_golgi = true
owned.mucus_trap = true
assert(#Adaptations.pickThree(owned) == 0, "expected 0 picks when Macrophage pool exhausted")

-- Neutrophil returns its own adaptation pool.
local nPicks = Adaptations.pickThree({}, seq({ 0.1, 0.5, 0.9 }), "Neutrophil")
assert(#nPicks == 3, "expected 3 Neutrophil picks")
for _, a in nPicks do
	assert(a.classId == "Neutrophil", "expected Neutrophil adaptation, got " .. a.classId)
end

print("test_adaptations ok")
