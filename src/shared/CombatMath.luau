--!strict

local Classes = require("./Classes")

export type TargetKind = "enemy" | "organ" | "ally"

export type TargetState = {
	kind: TargetKind,
	slowed: boolean?,
	tagged: boolean?,
	killed: boolean?,
	weakpoint: boolean?,
	shotNumber: number?,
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
	appliedTag: boolean,
	pierce: boolean,
	burnStacks: number,
	selfHealSip: number,
	pullCdTrim: number,
	echoRipple: boolean,
	cascadeBlast: boolean,
	chainCount: number,
	oxidativeBurst: boolean,
	ammoRefund: number,
}

local CombatMath = {}

CombatMath.WEAKPOINT_MULT = 2.0
CombatMath.AGGRO_RANGE = 24
CombatMath.ROOT_DURATION = 1.25
CombatMath.TRAP_RADIUS = 12
CombatMath.TRAP_STUN_DURATION = 2.8
CombatMath.TRAP_LIFETIME = 12
CombatMath.TRAP_MAX_ACTIVE = 2
CombatMath.TRAP_OVERCHARGE_DAMAGE = 26
CombatMath.TRAP_SLOW_DURATION = 3.5
CombatMath.TRAP_STICKY_BONUS = 3.0
CombatMath.PULL_RANGE = 42
CombatMath.PULL_HALF_ANGLE_COS = 0.65
CombatMath.PULL_VORTEX_DAMAGE = 22
CombatMath.PULL_VORTEX_REFUND = 4
CombatMath.PUDDLE_DURATION = 4.0
CombatMath.TRIAGE_HEAL = 10
CombatMath.MARK_BONUS_DAMAGE = 22
CombatMath.TAG_BONUS_DAMAGE = 18
CombatMath.OXIDATIVE_DAMAGE = 28
CombatMath.OXIDATIVE_RADIUS = 13
CombatMath.CASCADE_DAMAGE = 24
CombatMath.CASCADE_RADIUS = 12
CombatMath.DEGRANULATION_DAMAGE = 24
CombatMath.DEGRANULATION_RADIUS = 14
CombatMath.CHAIN_COUNT = 2
CombatMath.AMMO_REFUND = 6
CombatMath.GOLGI_COOLDOWN = 3.0
CombatMath.BURN_DPS_PER_STACK = 4
CombatMath.BURN_DURATION = 3.5
CombatMath.ADRENAL_SIP_HP = 2
CombatMath.PULL_CD_TRIM = 3.0
CombatMath.BLOODLUST_WINDOW = 4.0
CombatMath.BLOODLUST_DURATION = 2.5
CombatMath.CATALYTIC_RELOAD_MULT = 0.55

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
		appliedTag = false,
		pierce = false,
		burnStacks = 0,
		selfHealSip = 0,
		pullCdTrim = 0,
		echoRipple = false,
		cascadeBlast = false,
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
			if owned.adrenal_siphon then
				result.selfHealSip = CombatMath.ADRENAL_SIP_HP
			end
			if owned.myeloperoxidase then
				result.burnStacks = 1
			end
			if mode.id == "Phagocyte" and owned.antigen_tag then
				result.appliedTag = true
			end
		end
		if target.tagged then
			dmg += CombatMath.TAG_BONUS_DAMAGE
			result.detonatedMark = true
		end
		result.damage = dmg
		if mode.slowDuration > 0 then
			result.slowDuration = mode.slowDuration
			result.slowFactor = mode.slowFactor
			if mode.id == "Cytokine" and owned.sticky_pseudopods then
				result.rootDuration = CombatMath.ROOT_DURATION
			end
			if mode.id == "Cytokine" and owned.mucus_trap then
				result.puddleDuration = CombatMath.PUDDLE_DURATION
			end
			if
				mode.id == "Cytokine"
				and owned.cytokine_echo
				and target.shotNumber
				and (target.shotNumber % 3 == 0)
			then
				result.echoRipple = true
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
		if
			mode.id == "Burst"
			and owned.chloride_lance
			and target.shotNumber
			and (target.shotNumber % 5 == 0)
		then
			result.pierce = true
		end
		if target.killed then
			if owned.rapid_phagocytosis then
				result.ammoRefund = CombatMath.AMMO_REFUND
			end
			if target.weakpoint and owned.oxidative_burst then
				result.oxidativeBurst = true
			end
			if (target.slowed or target.tagged) and owned.complement_cascade then
				result.cascadeBlast = true
			end
		end
	elseif target.kind == "ally" then
		if mode.id == "Repair" then
			result.heal = mode.heal
			if owned.triage_splash then
				result.triageHeal = CombatMath.TRIAGE_HEAL
			end
			if owned.repair_conduit then
				result.pullCdTrim = CombatMath.PULL_CD_TRIM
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

function CombatMath.getReloadDuration(
	baseReload: number,
	owned: { [string]: boolean },
	hpRatio: number
): (number, boolean)
	if owned.catalytic_reload and hpRatio < 0.5 then
		return baseReload * CombatMath.CATALYTIC_RELOAD_MULT, true
	end
	return baseReload, false
end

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

-- Returns whether a target offset is inside Macrophage's forward Phagocytic Pull cone.
function CombatMath.inPullCone(dx: number, dz: number, fx: number, fz: number): boolean
	local distSq = dx * dx + dz * dz
	if distSq < 0.01 or distSq > CombatMath.PULL_RANGE * CombatMath.PULL_RANGE then
		return false
	end
	local d = math.sqrt(distSq)
	local fLen = math.sqrt(fx * fx + fz * fz)
	if fLen < 0.01 then
		return false
	end
	local dot = (dx * fx + dz * fz) / (d * fLen)
	return dot >= CombatMath.PULL_HALF_ANGLE_COS
end

return CombatMath
