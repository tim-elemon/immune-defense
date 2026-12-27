--!strict

local Classes = require("./Classes")

export type TargetKind = "enemy" | "organ" | "ally"

export type TargetState = {
	kind: TargetKind,
	slowed: boolean?,
	killed: boolean?,
}

export type HitResult = {
	damage: number,
	heal: number,
	slowDuration: number,
	slowFactor: number,
	rootDuration: number,
	splashRadius: number,
	puddleDuration: number,
	triageHeal: number,
	detonatedMark: boolean,
	chainCount: number,
}

local CombatMath = {}

CombatMath.ROOT_DURATION = 1.25
CombatMath.PUDDLE_DURATION = 4.0
CombatMath.TRIAGE_HEAL = 10
CombatMath.MARK_BONUS_DAMAGE = 22
CombatMath.CHAIN_COUNT = 2
CombatMath.GOLGI_COOLDOWN = 3.0

function CombatMath.resolveHit(
	mode: Classes.AmmoMode,
	owned: { [string]: boolean },
	target: TargetState
): HitResult
	local result: HitResult = {
		damage = 0,
		heal = 0,
		slowDuration = 0,
		slowFactor = 1,
		rootDuration = 0,
		splashRadius = mode.splashRadius,
		puddleDuration = 0,
		triageHeal = 0,
		detonatedMark = false,
		chainCount = 0,
	}

	if target.kind == "enemy" then
		if mode.id == "Repair" then
			return result
		end
		result.damage = mode.damage
		if mode.slowDuration > 0 then
			result.slowDuration = mode.slowDuration
			result.slowFactor = mode.slowFactor
			if owned.sticky_pseudopods then
				result.rootDuration = CombatMath.ROOT_DURATION
			end
			if owned.mucus_trap then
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

-- Returns whether Overclocked Golgi fires a free pulse of fromMode.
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

return CombatMath
