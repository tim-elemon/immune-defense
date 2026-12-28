--!strict

export type StageDef = {
	id: string,
	organName: string,
	shortLabel: string,
	shape: string,
	organMaxHp: number,
	padColor: { number },
	enemies: { string },
	spawnMinR: number,
	spawnMaxR: number,
}

local Stages = {}

Stages.LIST = {
	{
		id = "heart",
		organName = "HEART (MYOCARDIUM)",
		shortLabel = "HEART",
		shape = "circular",
		organMaxHp = 360,
		padColor = { 0.86, 0.24, 0.34 },
		enemies = { "Staphylococcus", "Streptococcus", "Salmonella", "EColi" },
		spawnMinR = 115,
		spawnMaxR = 165,
	},
	{
		id = "lungs",
		organName = "LUNGS (ALVEOLAR CAVERN)",
		shortLabel = "LUNGS",
		shape = "corridors",
		organMaxHp = 380,
		padColor = { 0.56, 0.72, 0.88 },
		enemies = { "Streptococcus", "Staphylococcus", "Klebsiella", "Tuberculosis" },
		spawnMinR = 105,
		spawnMaxR = 148,
	},
	{
		id = "liver",
		organName = "LIVER (HEPATIC SINUSOIDS)",
		shortLabel = "LIVER",
		shape = "hex_hall",
		organMaxHp = 400,
		padColor = { 0.72, 0.38, 0.22 },
		enemies = { "Salmonella", "Staphylococcus", "Streptococcus", "Klebsiella" },
		spawnMinR = 105,
		spawnMaxR = 145,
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
