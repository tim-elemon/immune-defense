-- Collects everything a player can choose or use into items.json for the notes page. Run: lune run docs/design-notes/export.luau
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Adaptations = require("../../src/shared/Adaptations")
local Classes = require("../../src/shared/Classes")
local Objectives = require("../../src/shared/Objectives")
local Progression = require("../../src/shared/Progression")

local KIND = { [3] = "Perk", [5] = "Perk", [9] = "Gun", [10] = "Ultimate" }
local items = {}
local function add(id, class, kind, name, text, tag)
	table.insert(
		items,
		{ id = id, class = class, kind = kind, name = name, text = text, tag = tag }
	)
end
for _, def in Classes.ROSTER do
	local ability = def.ability
	add(
		ability.id,
		def.id,
		"Ability",
		(string.gsub(string.lower(ability.name), "%f[%a]%a", string.upper)),
		ability.description,
		if ability.cooldown > 0 then `{ability.cooldown} s cooldown` else "No cooldown"
	)
	for _, level in Progression.CHOICE_LEVELS do
		for _, option in Progression.TRACKS[def.id].choices[level] do
			add(option.id, def.id, KIND[level], option.name, option.description, `Level {level}`)
		end
	end
	for _, card in Adaptations.getForClass(def.id) do
		local strength = string.upper(string.sub(card.strength, 1, 1))
			.. string.sub(card.strength, 2)
		add(
			card.id,
			def.id,
			"Adaptation",
			card.name,
			card.description,
			strength .. (if card.team then ", squad only" else "")
		)
	end
end
for _, def in Objectives.LIST do
	add(
		def.id,
		"Match",
		"Objective",
		(string.gsub(string.lower(def.name), "%f[%a]%a", string.upper)),
		def.goal .. ".",
		"Every third wave"
	)
end
fs.writeFile("docs/design-notes/items.json", serde.encode("json", items))
print(`{#items} items`)
