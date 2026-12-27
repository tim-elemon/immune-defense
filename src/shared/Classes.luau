--!strict

export type AmmoMode = {
	id: string,
	label: string,
	role: string,
	color: { number },
	fireCooldown: number,
	magSize: number,
	reloadTime: number,
	range: number,
	damage: number,
	heal: number,
	slowDuration: number,
	slowFactor: number,
	splashRadius: number,
	recoilPitch: number,
	recoilKick: number,
	adsFov: number,
}

export type ClassDef = {
	id: string,
	displayName: string,
	summary: string,
	unlocked: boolean,
	apoptosisDrain: number,
	killHeal: number,
	aggroBonus: number,
	modeOrder: { string },
	modes: { [string]: AmmoMode },
}

local Classes = {}

Classes.MACROPHAGE = {
	id = "Macrophage",
	displayName = "MACROPHAGE",
	summary = "Versatile rifle. Cycles Damage, CC, and Ally Heal ammo.",
	unlocked = true,
	apoptosisDrain = 0,
	killHeal = 0,
	aggroBonus = 0,
	modeOrder = { "Phagocyte", "Cytokine", "Repair" },
	modes = {
		Phagocyte = {
			id = "Phagocyte",
			label = "PHAGOCYTE",
			role = "Damage",
			color = { 0.95, 0.42, 0.25 },
			fireCooldown = 0.11,
			magSize = 24,
			reloadTime = 1.2,
			range = 240,
			damage = 20,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.012,
			recoilKick = 0.14,
			adsFov = 54,
		},
		Cytokine = {
			id = "Cytokine",
			label = "CYTOKINE",
			role = "Crowd Control",
			color = { 0.28, 0.78, 0.95 },
			fireCooldown = 0.34,
			magSize = 10,
			reloadTime = 1.4,
			range = 190,
			damage = 10,
			heal = 0,
			slowDuration = 3.0,
			slowFactor = 0.45,
			splashRadius = 8,
			recoilPitch = 0.022,
			recoilKick = 0.22,
			adsFov = 58,
		},
		Repair = {
			id = "Repair",
			label = "REPAIR",
			role = "Ally Heal",
			color = { 0.32, 0.9, 0.48 },
			fireCooldown = 0.22,
			magSize = 12,
			reloadTime = 1.1,
			range = 150,
			damage = 0,
			heal = 18,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.008,
			recoilKick = 0.09,
			adsFov = 60,
		},
	},
} :: ClassDef

Classes.NEUTROPHIL = {
	id = "Neutrophil",
	displayName = "NEUTROPHIL",
	summary = "Short-lived aggressor. Fast drain, big kill-heal, pulls enemy aggro. SMG + NET.",
	unlocked = true,
	apoptosisDrain = 4.0,
	killHeal = 22,
	aggroBonus = 18,
	modeOrder = { "Burst", "NET" },
	modes = {
		Burst = {
			id = "Burst",
			label = "OXIDATIVE SMG",
			role = "Aggression",
			color = { 1.0, 0.68, 0.22 },
			fireCooldown = 0.075,
			magSize = 32,
			reloadTime = 1.0,
			range = 180,
			damage = 14,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.015,
			recoilKick = 0.11,
			adsFov = 58,
		},
		NET = {
			id = "NET",
			label = "NETOSIS TRAP",
			role = "Snare",
			color = { 0.92, 0.92, 0.72 },
			fireCooldown = 0.55,
			magSize = 6,
			reloadTime = 1.35,
			range = 140,
			damage = 12,
			heal = 0,
			slowDuration = 3.5,
			slowFactor = 0.35,
			splashRadius = 11,
			recoilPitch = 0.026,
			recoilKick = 0.24,
			adsFov = 60,
		},
	},
} :: ClassDef

Classes.ROSTER = {
	Classes.MACROPHAGE,
	Classes.NEUTROPHIL,
	{
		id = "BCell",
		displayName = "B-CELL",
		summary = "Coming soon — precision antibody marksman.",
		unlocked = false,
		apoptosisDrain = 0,
		killHeal = 0,
		aggroBonus = 0,
		modeOrder = {},
		modes = {},
	},
} :: { ClassDef }

local BY_ID: { [string]: ClassDef } = {}
for _, def in Classes.ROSTER do
	BY_ID[def.id] = def
end

function Classes.getClass(classId: string): ClassDef?
	return BY_ID[classId]
end

function Classes.isUnlocked(classId: string): boolean
	local def = BY_ID[classId]
	return def ~= nil and def.unlocked
end

function Classes.getMode(classId: string, modeId: string): AmmoMode?
	local def = BY_ID[classId]
	if not def then
		return nil
	end
	return def.modes[modeId]
end

function Classes.isValidMode(classId: string, modeId: string): boolean
	return Classes.getMode(classId, modeId) ~= nil
end

function Classes.cycleMode(classId: string, currentModeId: string, delta: number): string
	local def = BY_ID[classId]
	assert(def ~= nil, "Unknown class: " .. classId)
	local order = def.modeOrder
	local index = 1
	for i, id in order do
		if id == currentModeId then
			index = i
			break
		end
	end
	return order[((index - 1 + delta) % #order) + 1]
end

return Classes
