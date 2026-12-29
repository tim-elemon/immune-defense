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
	lob: number?, -- thrown as a glob that bursts, at this speed
	cone: number?, -- sprays everything within this half angle (radians), through enemies
	kick: number?, -- throws the shooter backwards at this speed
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
-- 1 on-kill chain bullet, and [F] Clonal Strike: tap to mark species, hold to hit every enemy of them.
Classes.BCELL = {
	id = "BCell",
	displayName = "B-CELL",
	summary = "Precision sniper. High zoom, 1 chain shot on-kill. [F] Clonal Strike: mark 3 species, strike them all.",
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
		description = "Tap to mark up to 3 species, hold to strike every one of them (25% HP + 5% per 10 kills).",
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
	summary = "Close-range scatter shotgun. Hook foes to yank them, or fly to terrain and yank three.",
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
		description = "Drag an enemy to your face, or fly to terrain: arriving there hooks the 3 closest enemies. A quick kill refunds it.",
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

-- The level 9 guns: what each changes about its class's modes. The mode ids stay, so cards and perks keep working.
local GUNS = {
	macrophage_mortar = {
		Phagocyte = {
			label = "GLOB MORTAR",
			fireCooldown = 0.8,
			magSize = 6,
			reloadTime = 1.5,
			damage = 85,
			splashRadius = 14,
			lob = 135,
			recoilPitch = 0.034,
			recoilKick = 0.34,
		},
		Cytokine = {
			label = "CYTOKINE GLOB",
			fireCooldown = 0.8,
			magSize = 5,
			reloadTime = 1.6,
			damage = 24,
			slowDuration = 4,
			splashRadius = 17,
			lob = 125,
			recoilPitch = 0.034,
			recoilKick = 0.34,
		},
		Repair = {
			label = "REPAIR GLOB",
			fireCooldown = 0.8,
			magSize = 5,
			reloadTime = 1.4,
			heal = 34,
			splashRadius = 12,
			lob = 125,
			recoilPitch = 0.024,
			recoilKick = 0.26,
		},
	},
	neutrophil_spray = {
		Burst = {
			label = "ACID SPRAY",
			color = { 0.86, 0.92, 0.24 },
			fireCooldown = 0.09,
			magSize = 60,
			reloadTime = 1.1,
			range = 48,
			damage = 10,
			cone = 0.24,
			recoilPitch = 0.004,
			recoilKick = 0.05,
			adsFov = 64,
		},
	},
	bcell_repeater = {
		Antibody = {
			label = "REPEATER",
			color = { 0.3, 0.86, 1.0 },
			fireCooldown = 0.31,
			magSize = 16,
			reloadTime = 1.2,
			range = 280,
			damage = 30,
			recoilPitch = 0.016,
			recoilKick = 0.15,
			adsFov = 48,
		},
	},
	nkt_double = {
		Perforin = {
			label = "DOUBLE BARREL",
			fireCooldown = 0.24,
			magSize = 2,
			reloadTime = 1.15,
			range = 100,
			damage = 17,
			pellets = 14,
			spreadRad = 0.2,
			kick = 62,
			recoilPitch = 0.07,
			recoilKick = 0.5,
		},
	},
} :: { [string]: { [string]: any } }
for _, def in Classes.ROSTER do
	for _, changes in GUNS do
		for id, usual in def.modes :: { [string]: any } do
			for key, value in if changes[id] then usual else {} do
				if changes[id][key] == nil then
					changes[id][key] = value
				end
			end
		end
	end
end

function Classes.getClass(classId: string): ClassDef?
	return BY_ID[classId]
end

function Classes.isUnlocked(classId: string): boolean
	local def = BY_ID[classId]
	return def ~= nil and def.unlocked
end

-- `gun` is the id of a level 9 gun; anything else means the usual one.
function Classes.getMode(classId: string, modeId: string, gun: any?): AmmoMode?
	local def = BY_ID[classId]
	if not def then
		return nil
	end
	return if GUNS[gun] and GUNS[gun][modeId] then GUNS[gun][modeId] else def.modes[modeId]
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
