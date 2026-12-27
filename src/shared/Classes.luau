--!strict

export type AmmoMode = {
	id: string,
	label: string,
	role: string,
	color: { number },
	fireCooldown: number,
	speed: number,
	damage: number,
	heal: number,
	slowDuration: number,
	slowFactor: number,
	splashRadius: number,
}

export type ClassDef = {
	id: string,
	displayName: string,
	modeOrder: { string },
	modes: { [string]: AmmoMode },
}

local Classes = {}

Classes.MACROPHAGE = {
	id = "Macrophage",
	displayName = "MACROPHAGE",
	modeOrder = { "Phagocyte", "Cytokine", "Repair" },
	modes = {
		Phagocyte = {
			id = "Phagocyte",
			label = "PHAGOCYTE",
			role = "Damage",
			color = { 0.95, 0.42, 0.25 },
			fireCooldown = 0.28,
			speed = 110,
			damage = 28,
			heal = 0,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
		},
		Cytokine = {
			id = "Cytokine",
			label = "CYTOKINE",
			role = "Crowd Control",
			color = { 0.28, 0.78, 0.95 },
			fireCooldown = 0.45,
			speed = 88,
			damage = 8,
			heal = 0,
			slowDuration = 3.0,
			slowFactor = 0.45,
			splashRadius = 7,
		},
		Repair = {
			id = "Repair",
			label = "REPAIR",
			role = "Healing",
			color = { 0.32, 0.9, 0.48 },
			fireCooldown = 0.38,
			speed = 96,
			damage = 0,
			heal = 16,
			slowDuration = 0,
			slowFactor = 1,
			splashRadius = 0,
		},
	},
} :: ClassDef

local BY_ID: { [string]: ClassDef } = {
	Macrophage = Classes.MACROPHAGE,
}

function Classes.getClass(classId: string): ClassDef?
	return BY_ID[classId]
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
	local nextIndex = ((index - 1 + delta) % #order) + 1
	return order[nextIndex]
end

return Classes
