--!strict
-- Who lies in the lobby's beds: a random name and what is wrong with them. Every illness belongs to an enemy that
-- lives in that organ, so a chart is also a warning. Pure data and dice, so Lune can test it.
local T = require("./Tuning").Patient

local Patients = {}

export type Patient = { name: string, age: number, bpm: number, illnesses: { string } }

local FIRST = string.split(
	"Ada Amos Beatrix Bruno Calla Cyrus Dalia Desmond Edith Emil Farah Felix Greta Hugo Imani Ines Jonas Juno Kaia "
		.. "Kofi Leif Lucia Magnus Mina Nadia Niko Odette Omar Petra Quentin Rosa Rufus Saskia Silas Tamsin Tobias "
		.. "Uma Viktor Wren Yusuf Zelda",
	" "
)
local LAST = string.split(
	"Abara Aldous Bellweather Birch Castellan Crane Dunmore Drozd Eastling Fenwick Ferro Grimsby Halloran Holm "
		.. "Ibarra Jessop Kessler Kowal Lindqvist Marrow Mbeki Nightingale Okoro Pell Pemberton Quill Rask Sato "
		.. "Sorrel Thorne Tran Ulrich Vance Varga Whitlock Yarrow Zeller",
	" "
)

-- organ -> enemy -> illness
Patients.ILLNESSES = {
	heart = {
		Staphylococcus = "Staphylococcal endocarditis",
		Streptococcus = "Rheumatic fever",
		Salmonella = "Salmonella aortitis",
		EColi = "E. coli sepsis",
		Trypanosoma = "Chagas disease",
		Candida = "Candida endocarditis",
	},
	lungs = {
		Streptococcus = "Pneumococcal pneumonia",
		Staphylococcus = "Staphylococcal lung abscess",
		Klebsiella = "Klebsiella pneumonia",
		Tuberculosis = "Tuberculosis",
		Influenza = "Influenza",
		Aspergillus = "Invasive aspergillosis",
	},
	liver = {
		Salmonella = "Typhoid hepatitis",
		Staphylococcus = "Staphylococcal liver abscess",
		Streptococcus = "Streptococcal cholangitis",
		Klebsiella = "Klebsiella liver abscess",
		Candida = "Hepatic candidiasis",
		Entamoeba = "Amoebic liver abscess",
	},
} :: { [string]: { [string]: string } }

-- `roll(a, b)` gives a whole number from a to b.
-- `severity` is 1 for the easiest bed and 3 for the hardest.
function Patients.admit(
	stageId: string,
	severity: number,
	roll: (number, number) -> number
): Patient
	local pool: { string } = {}
	for _, illness in Patients.ILLNESSES[stageId] do
		table.insert(pool, illness)
	end
	table.sort(pool)
	local illnesses: { string } = {}
	for _ = 1, roll(math.max(1, severity - 1), math.min(2, severity)) do
		table.insert(illnesses, table.remove(pool, roll(1, #pool)) :: string)
	end
	return {
		name = `{FIRST[roll(1, #FIRST)]} {LAST[roll(1, #LAST)]}`,
		age = roll(19, 88),
		bpm = roll(56, 68) + 22 * severity, -- the sicker, the faster
		illnesses = illnesses,
	}
end

-- What the monitor shows for the share of the organ that is left: beats per minute, and how bad it is.
function Patients.vitals(share: number): (number, "stable" | "unstable" | "critical" | "arrest")
	local lost = 1 - math.clamp(share, 0, 1)
	return 72 + 108 * lost ^ 1.3,
		if share <= T.Arrest
			then "arrest"
			elseif share <= T.Critical then "critical"
			elseif share <= T.Unstable then "unstable"
			else "stable"
end

return Patients
