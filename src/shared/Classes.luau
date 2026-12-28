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
	pellets: number?,
	spreadRad: number?,
}

export type AbilityDef = {
	id: string,
	name: string,
	cooldown: number,
	duration: number,
	hpCost: number,
	description: string,
}

export type ClassDef = {
	id: string,
	displayName: string,
	summary: string,
	unlocked: boolean,
	apoptosisDrain: number,
	killHeal: number,
	aggroBonus: number,
	ability: AbilityDef?,
	modeOrder: { string },
	modes: { [string]: AmmoMode },
}

local Classes = {}

Classes.MACROPHAGE = {
	id = "Macrophage",
	displayName = "MACROPHAGE",
	summary = "Versatile rifle. [1] Damage [2] CC [3] Heal. [F] Rallying Ligands.",
	unlocked = true,
	apoptosisDrain = 0,
	killHeal = 0,
	aggroBonus = 0,
	ability = {
		id = "rallying_ligands",
		name = "RALLYING LIGANDS",
		cooldown = 14.0,
		duration = 6.0,
		hpCost = 0,
		description = "Buff you & nearby allies: faster fire rate, move speed, and reload.",
	},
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

-- Neutrophil: aggressive rapid-fire SMG, short lifespan drain, strong kill-heal, pulls aggro.
-- NET crowd control is now a deployable active stun trap [F].
Classes.NEUTROPHIL = {
	id = "Neutrophil",
	displayName = "NEUTROPHIL",
	summary = "Short-lived aggressor. Fast drain, big kill-heal, pulls aggro. [F] NETosis Trap.",
	unlocked = true,
	apoptosisDrain = 4.0,
	killHeal = 22,
	aggroBonus = 18,
	ability = {
		id = "netosis_trap",
		name = "NETOSIS TRAP",
		cooldown = 0,
		duration = 0,
		hpCost = 18,
		description = "Costs 18 HP (no CD). Deploy a chromatin web snare (max 2).",
	},
	modeOrder = { "Burst" },
	modes = {
		Burst = {
			id = "Burst",
			label = "OXIDATIVE SMG",
			role = "Aggression",
			color = { 1.0, 0.68, 0.22 },
			fireCooldown = 0.07,
			magSize = 36,
			reloadTime = 1.0,
			range = 185,
			damage = 14,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.014,
			recoilKick = 0.1,
			adsFov = 58,
		},
	},
} :: ClassDef

-- B-Cell: scaling precision antibody sniper. Slow ROF/reload, high damage & zoom,
-- 1 on-kill chain bullet, and [F] Clonal Strike hitting all enemies of a targeted species.
Classes.BCELL = {
	id = "BCell",
	displayName = "B-CELL",
	summary = "Precision sniper. High zoom, 1 chain shot on-kill. [F] Clonal Strike (species-wide).",
	unlocked = true,
	apoptosisDrain = 0,
	killHeal = 0,
	aggroBonus = 0,
	ability = {
		id = "clonal_strike",
		name = "CLONAL STRIKE",
		cooldown = 16.0,
		duration = 0,
		hpCost = 0,
		description = "Target a species to hit all of them on the map (10% HP + 5% per 10 kills).",
	},
	modeOrder = { "Antibody" },
	modes = {
		Antibody = {
			id = "Antibody",
			label = "ANTIBODY SNIPER",
			role = "Precision",
			color = { 0.36, 0.72, 1.0 },
			fireCooldown = 0.95,
			magSize = 6,
			reloadTime = 2.2,
			range = 360,
			damage = 72,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.036,
			recoilKick = 0.28,
			adsFov = 30,
		},
	},
} :: ClassDef

-- Natural Killer T-Cell: extreme aggression close-range shotgun + Grappling Hook.
-- Hooks you to terrain or yanks enemies to you; killing a hooked enemy within 1s refunds the hook cooldown.
Classes.NKT = {
	id = "NKT",
	displayName = "NATURAL KILLER T",
	summary = "Close-range scatter shotgun. Hook terrain to launch, hook foes to yank.",
	unlocked = true,
	apoptosisDrain = 0,
	killHeal = 0,
	aggroBonus = 0,
	ability = {
		id = "grappling_hook",
		name = "GRAPPLING HOOK",
		cooldown = 6.5,
		duration = 0,
		hpCost = 0,
		description = "Hook terrain to fly all the way to it, or drag an enemy to your face. Kill it there to refund the cooldown.",
	},
	modeOrder = { "Perforin" },
	modes = {
		Perforin = {
			id = "Perforin",
			label = "PERFORIN SHOTGUN",
			role = "Shotgun",
			color = { 1.0, 0.28, 0.38 },
			fireCooldown = 0.62,
			magSize = 6,
			reloadTime = 1.45,
			range = 82,
			damage = 16,
			pellets = 7,
			spreadRad = 0.095,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
			recoilPitch = 0.042,
			recoilKick = 0.30,
			adsFov = 62,
		},
	},
} :: ClassDef

Classes.ROSTER = {
	Classes.MACROPHAGE,
	Classes.NEUTROPHIL,
	Classes.BCELL,
	Classes.NKT,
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

function Classes.getModeBySlot(classId: string, slotIndex: number): string?
	local def = BY_ID[classId]
	if not def then
		return nil
	end
	return def.modeOrder[slotIndex]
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
