--!strict

local Classes = require("./Classes")

export type TargetKind = "enemy" | "organ" | "ally"

export type TargetState = {
	kind: TargetKind,
	slowed: boolean?,
	killed: boolean?,
	weakpoint: boolean?,
}

export type HitResult = {
	damage: number,
	heal: number,
	weakpoint: boolean,
	slowDuration: number,
	slowFactor: number,
	rootDuration: number,
	splashRadius: number,
	puddleDuration: number,
	triageHeal: number,
	detonatedMark: boolean,
	chainCount: number,
	oxidativeBurst: boolean,
	ammoRefund: number,
}

local CombatMath = {}

CombatMath.WEAKPOINT_MULT = 2.0
CombatMath.AGGRO_RANGE = 24
CombatMath.ROOT_DURATION = 1.25
CombatMath.NET_ROOT_DURATION = 2.0
CombatMath.PUDDLE_DURATION = 4.0
CombatMath.TRIAGE_HEAL = 10
CombatMath.MARK_BONUS_DAMAGE = 22
CombatMath.OXIDATIVE_DAMAGE = 28
CombatMath.OXIDATIVE_RADIUS = 13
CombatMath.DEGRANULATION_DAMAGE = 24
CombatMath.DEGRANULATION_RADIUS = 14
CombatMath.APOPTOSIS_DAMAGE = 75
CombatMath.APOPTOSIS_RADIUS = 22
CombatMath.CHAIN_COUNT = 2
CombatMath.AMMO_REFUND = 6
CombatMath.GOLGI_COOLDOWN = 3.0

function CombatMath.resolveHit(
	mode: Classes.AmmoMode,
	owned: { [string]: boolean },
	target: TargetState
): HitResult
	local result: HitResult = {
		damage = 0,
		heal = 0,
		weakpoint = false,
		slowDuration = 0,
		slowFactor = 1,
		rootDuration = 0,
		splashRadius = mode.splashRadius,
		puddleDuration = 0,
		triageHeal = 0,
		detonatedMark = false,
		chainCount = 0,
		oxidativeBurst = false,
		ammoRefund = 0,
	}

	if target.kind == "enemy" then
		if mode.id == "Repair" then
			return result
		end
		local dmg = mode.damage
		if target.weakpoint then
			dmg = math.floor(dmg * CombatMath.WEAKPOINT_MULT + 0.5)
			result.weakpoint = true
		end
		result.damage = dmg
		if mode.slowDuration > 0 then
			result.slowDuration = mode.slowDuration
			result.slowFactor = mode.slowFactor
			if mode.id == "Cytokine" and owned.sticky_pseudopods then
				result.rootDuration = CombatMath.ROOT_DURATION
			elseif mode.id == "NET" and owned.netosis_anchor then
				result.rootDuration = CombatMath.NET_ROOT_DURATION
			end
			if mode.id == "Cytokine" and owned.mucus_trap then
				result.puddleDuration = CombatMath.PUDDLE_DURATION
			end
		end
		if mode.id == "Phagocyte" then
			if owned.cross_presentation and target.slowed then
				result.damage += CombatMath.MARK_BONUS_DAMAGE
				result.detonatedMark = true
			end
			if owned.phagocytic_chain and target.killed then
				result.chainCount = CombatMath.CHAIN_COUNT
			end
		end
		if target.killed then
			if owned.rapid_phagocytosis then
				result.ammoRefund = CombatMath.AMMO_REFUND
			end
			if target.weakpoint and owned.oxidative_burst then
				result.oxidativeBurst = true
			end
		end
	elseif target.kind == "ally" then
		if mode.id == "Repair" then
			result.heal = mode.heal
			if owned.triage_splash then
				result.triageHeal = CombatMath.TRIAGE_HEAL
			end
		end
	end

	return result
end

function CombatMath.canFireSwitchPulse(
	owned: { [string]: boolean },
	lastPulseTime: number?,
	now: number
): boolean
	if not owned.overclocked_golgi then
		return false
	end
	if lastPulseTime == nil then
		return true
	end
	return (now - lastPulseTime) >= CombatMath.GOLGI_COOLDOWN
end

-- Returns ("player", index) if a living player is within their effective aggro range.
function CombatMath.pickEnemyTarget(
	enemyX: number,
	enemyZ: number,
	players: { { x: number, z: number, aggroRange: number? } },
	defaultAggroRange: number
): ("player" | "organ", number?)
	local bestIdx: number? = nil
	local bestDistSq = math.huge
	for i, p in players do
		local range = p.aggroRange or defaultAggroRange
		local dx = p.x - enemyX
		local dz = p.z - enemyZ
		local dSq = dx * dx + dz * dz
		if dSq <= range * range and dSq < bestDistSq then
			bestDistSq = dSq
			bestIdx = i
		end
	end
	if bestIdx then
		return "player", bestIdx
	end
	return "organ", nil
end

function CombatMath.sampleSpawnRing(
	angle01: number,
	radius01: number,
	minR: number,
	maxR: number
): (number, number)
	local theta = angle01 * math.pi * 2
	local r = minR + (maxR - minR) * radius01
	return math.cos(theta) * r, math.sin(theta) * r
end

function CombatMath.applyApoptosis(hp: number, drainPerSec: number, dt: number): number
	if drainPerSec <= 0 then
		return hp
	end
	return math.max(0, hp - drainPerSec * dt)
end

return CombatMath
