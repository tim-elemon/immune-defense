local Patients = require("../src/shared/Patients")
local Stages = require("../src/shared/Stages")

for _, stage in Stages.LIST do
	local known = Patients.ILLNESSES[stage.id]
	for enemy in known do
		assert(table.find(stage.enemies, enemy), `{enemy} does not live in the {stage.id}`)
	end
	for _, enemy in stage.enemies do
		assert(known[enemy], `{enemy} causes nothing in the {stage.id}`)
	end
	local names, seenTwo = {}, false
	for i = 1, 300 do
		local severity = i % 3 + 1
		local p = Patients.admit(stage.id, severity, math.random)
		assert(severity ~= 1 or #p.illnesses == 1)
		assert(severity ~= 3 or #p.illnesses == 2)
		assert(string.match(p.name, "^%a+ %a+$"), p.name)
		assert(#p.illnesses == 1 or #p.illnesses == 2)
		assert(p.illnesses[1] ~= p.illnesses[2], "the same illness twice")
		assert(p.bpm >= 60 and p.bpm <= 134, tostring(p.bpm))
		names[p.name] = true
		seenTwo = seenTwo or #p.illnesses == 2
	end
	local count = 0
	for _ in names do
		count += 1
	end
	assert(count > 150 and seenTwo, "patients should differ")
end
print("test_patients ok")
