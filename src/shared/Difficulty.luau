--!strict
-- How hard a match is: the organ's own toughness (Stages) times the bed's. Pure numbers, so Lune can test them.
-- Harder means more enemies first, and a little tougher and faster ones second.
local Stages = require("./Stages")

export type Level = {
	id: string,
	label: string,
	condition: string, -- how the patient's chart puts it
	color: { number },
	count: number, -- number of enemies
	health: number,
	harm: number, -- damage to players and organ
	speed: number,
	regain: number, -- share of the lost organ health that comes back between waves
	dna: number, -- per kill
}

local Difficulty = {}

Difficulty.LIST = {
	{
		id = "easy",
		label = "EASY",
		condition = "STABLE",
		color = { 0.5, 0.92, 0.68 },
		count = 1,
		health = 1,
		harm = 1,
		speed = 1,
		regain = 0.5,
		dna = 1.65,
	},
	{
		id = "medium",
		label = "MEDIUM",
		condition = "SERIOUS",
		color = { 1, 0.78, 0.36 },
		count = 1.3,
		health = 1.1,
		harm = 1.1,
		speed = 1.03,
		regain = 0.25,
		dna = 1.9,
	},
	{
		id = "hard",
		label = "HARD",
		condition = "CRITICAL",
		color = { 1, 0.38, 0.4 },
		count = 1.7,
		health = 1.25,
		harm = 1.2,
		speed = 1.06,
		regain = 0,
		dna = 1.95,
	},
} :: { Level }

-- The numbers for one organ on one bed. An unknown id counts as easy.
function Difficulty.of(stageId: string, id: string?): Level
	local bed = Difficulty.LIST[1]
	for _, level in Difficulty.LIST do
		if level.id == id then
			bed = level
		end
	end
	local organ = Stages.getById(stageId).tough
	local level = table.clone(bed)
	level.count *= organ.count
	level.health *= organ.health
	level.harm *= organ.harm
	level.speed *= organ.speed
	level.dna *= organ.dna
	return level
end

return Difficulty
