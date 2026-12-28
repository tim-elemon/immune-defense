-- SceneGrade falls back to the heart look for an unknown name, so a missing entry would go unnoticed.
local fs = require("@lune/fs")
local Stages = require("../src/shared/Stages")

local source = fs.readFile("src/shared/SceneGrade.luau")
local names = { "hub", "lab" }
for _, stage in Stages.LIST do
	table.insert(names, stage.id)
end
assert(#names >= 5, "expected hub, lab and at least three organs")
for _, name in names do
	assert(string.find(source, `\n\t{name} = \{\n`, 1, true), `SceneGrade has no entry for {name}`)
end
print("scene grade ok")
