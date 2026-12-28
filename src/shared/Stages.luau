--!strict

export type StageDef = {
	id: string,
	organName: string,
	shortLabel: string,
	shape: string,
	organMaxHp: number,
	padColor: { number },
	enemies: { string },
	-- multiplies the numbers of every bed in this organ (Difficulty)
	tough: { count: number, health: number, harm: number, speed: number, dna: number },
}

local Stages = {}

-- From the easiest organ to the hardest. The lobby shows them in this order, left to right.
Stages.LIST = {
	{
		id = "lungs",
		organName = "LUNGS (ALVEOLAR CAVERN)",
		shortLabel = "LUNGS",
		shape = "corridors",
		organMaxHp = 380,
		padColor = { 0.56, 0.72, 0.88 },
		enemies = { "Streptococcus", "Staphylococcus", "Klebsiella", "Tuberculosis" },
		tough = { count = 1, health = 1, harm = 1, speed = 1, dna = 1 },
	},
	{
		id = "liver",
		organName = "LIVER (HEPATIC SINUSOIDS)",
		shortLabel = "LIVER",
		shape = "hex_hall",
		organMaxHp = 400,
		padColor = { 0.72, 0.38, 0.22 },
		enemies = { "Salmonella", "Staphylococcus", "Streptococcus", "Klebsiella" },
		tough = { count = 1.1, health = 1.1, harm = 1.1, speed = 1.04, dna = 1.14 },
	},
	{
		id = "heart",
		organName = "HEART (MYOCARDIUM)",
		shortLabel = "HEART",
		shape = "circular",
		organMaxHp = 360,
		padColor = { 0.86, 0.24, 0.34 },
		enemies = { "Staphylococcus", "Streptococcus", "Salmonella", "EColi" },
		tough = { count = 1.2, health = 1.2, harm = 1.15, speed = 1.08, dna = 1.25 },
	},
} :: { StageDef }

local BY_ID: { [string]: StageDef } = {}
for _, s in Stages.LIST do
	BY_ID[s.id] = s
end

function Stages.getById(id: string): StageDef
	return BY_ID[id] or Stages.LIST[1]
end

return Stages
