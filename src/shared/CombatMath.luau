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
	weakpointKillHeal: number,
	pullCdTrim: number,
	echoRipple: boolean,
	echoDamage: number,
	cascadeBlast: boolean,
	chainCount: number,
	oxidativeBurst: boolean,
	ammoRefund: number,
}

local CombatMath = {}

CombatMath.WEAKPOINT_MULT = 2.0
CombatMath.AGGRO_RANGE = 24
CombatMath.ROOT_DURATION = 1.25
CombatMath.TRAP_RADIUS = 14
CombatMath.TRAP_MAX_RANGE = 52
CombatMath.TRAP_PROJ_SPEED = 78
CombatMath.TRAP_HIT_RADIUS = 5.0
CombatMath.TRAP_STUN_DURATION = 2.8
CombatMath.TRAP_LIFETIME = 14
CombatMath.TRAP_MAX_ACTIVE = 2
CombatMath.TRAP_OVERCHARGE_DAMAGE = 26
CombatMath.TRAP_SLOW_DURATION = 3.5
CombatMath.TRAP_STICKY_BONUS = 3.0
CombatMath.NET_HP_COST = 18
CombatMath.NET_DEBOUNCE = 0.35
CombatMath.RALLY_RADIUS = 42
CombatMath.RALLY_DURATION = 6.0
CombatMath.RALLY_FIRE_MULT = 1.45
CombatMath.RALLY_SPEED_MULT = 1.32
CombatMath.RALLY_RELOAD_MULT = 1.55
CombatMath.RALLY_SURGE_MAG_FRAC = 0.35
CombatMath.RALLY_KILL_EXTEND = 1.0
CombatMath.PULL_RANGE = 42
CombatMath.PULL_HALF_ANGLE_COS = 0.65
CombatMath.PULL_VORTEX_DAMAGE = 22
CombatMath.PULL_VORTEX_REFUND = 4
CombatMath.PUDDLE_DURATION = 6.0
CombatMath.MUCUS_NET_RADIUS = 11
CombatMath.TRIAGE_HEAL = 10
CombatMath.MARK_BONUS_DAMAGE = 22
CombatMath.ECHO_RIPPLE_DAMAGE = 18
CombatMath.WEAKPOINT_KILL_HEAL = 14
CombatMath.OXIDATIVE_DAMAGE = 28
CombatMath.OXIDATIVE_RADIUS = 13
CombatMath.CASCADE_DAMAGE = 26
CombatMath.CASCADE_RADIUS = 22
CombatMath.CASCADE_MAX_DEPTH = 3
CombatMath.CHAIN_COUNT = 2
CombatMath.CHAIN_SLOW_DURATION = 3.0
CombatMath.CHAIN_SLOW_FACTOR = 0.55
CombatMath.AMMO_REFUND = 6
CombatMath.BURN_DPS_PER_STACK = 4
CombatMath.BURN_DURATION = 3.5
CombatMath.ADRENAL_SIP_HP = 2
CombatMath.PULL_CD_TRIM = 3.0
CombatMath.BLOODLUST_WINDOW = 4.0
CombatMath.BLOODLUST_DURATION = 2.5
CombatMath.CATALYTIC_MAX_FIRE_BONUS = 0.75
CombatMath.CATALYTIC_MAX_RELOAD_BONUS = 0.85

-- B-Cell scaling & precision constants.
CombatMath.BCELL_ABILITY_BASE_FRAC = 0.10
CombatMath.BCELL_ABILITY_STEP_FRAC = 0.05
CombatMath.BCELL_KILLS_PER_STEP = 10
CombatMath.BCELL_CHAIN_COUNT = 1
CombatMath.BCELL_CHAIN_RADIUS = 38
CombatMath.BCELL_CHAIN_DAMAGE_FRAC = 0.75
CombatMath.BCELL_AFFINITY_PER_STACK = 0.18
CombatMath.BCELL_AFFINITY_MAX_STACKS = 3
CombatMath.BCELL_UNTOUCHED_FOCUS_TIME = 6.0
CombatMath.BCELL_UNTOUCHED_FOCUS_MULT = 1.40
CombatMath.BCELL_EVASIVE_RELOAD_TIME = 5.0
CombatMath.BCELL_EVASIVE_RELOAD_DIV = 1.40
CombatMath.BCELL_PURE_LINE_TIME = 8.0
CombatMath.BCELL_PURE_LINE_RADIUS_BONUS = 24
CombatMath.BCELL_RESONANCE_COUNT = 2
CombatMath.BCELL_RESONANCE_DAMAGE_FRAC = 0.95
CombatMath.BCELL_CLONAL_SLOW_DURATION = 3.0
CombatMath.BCELL_CLONAL_SLOW_FACTOR = 0.50
CombatMath.BCELL_CROSSLINK_BONUS = 42
CombatMath.BCELL_GERMINAL_CD_TRIM = 2.5
CombatMath.BCELL_MEMORY_REFUND = 1

function CombatMath.getBCellAbilityFrac(kills: number): number
	local steps = math.floor(math.max(0, kills) / CombatMath.BCELL_KILLS_PER_STEP)
	return math.min(
		1.0,
		CombatMath.BCELL_ABILITY_BASE_FRAC + steps * CombatMath.BCELL_ABILITY_STEP_FRAC
	)
end

function CombatMath.getBCellChainParams(
	owned: { [string]: boolean },
	undamagedSec: number
): (number, number, number)
	local count = if owned.chain_resonance
		then CombatMath.BCELL_RESONANCE_COUNT
		else CombatMath.BCELL_CHAIN_COUNT
	local dmgFrac = if owned.chain_resonance
		then CombatMath.BCELL_RESONANCE_DAMAGE_FRAC
		else CombatMath.BCELL_CHAIN_DAMAGE_FRAC
	local radius = CombatMath.BCELL_CHAIN_RADIUS
		+ (
			if owned.pure_line and undamagedSec >= CombatMath.BCELL_PURE_LINE_TIME
				then CombatMath.BCELL_PURE_LINE_RADIUS_BONUS
				else 0
		)
	return count, radius, dmgFrac
end

-- Natural Killer T-Cell (shotgun + grappling hook) constants & helpers.
CombatMath.NKT_HOOK_RANGE = 240
CombatMath.NKT_RAZOR_HOOK_RANGE = 360
CombatMath.NKT_HOOK_ASSIST = 4 -- studs an enemy may be off the crosshair and still get hooked
CombatMath.NKT_HOOK_REFUND_WINDOW = 1.0
CombatMath.NKT_HOOK_PULL_SPEED = 150
CombatMath.NKT_HOOK_FACE_GAP = 3 -- studs between your face and a pulled enemy
CombatMath.NKT_HOOK_HOLD = 0.8 -- seconds it stays stunned there
CombatMath.NKT_BARB_HOLD = 1.6 -- the same with Serrated Barb
CombatMath.NKT_LASH_RADIUS = 18
CombatMath.NKT_BLOOD_TETHER_HEAL = 16
CombatMath.NKT_POINT_BLANK_DIST = 24
CombatMath.NKT_POINT_BLANK_MULT = 1.35
CombatMath.NKT_HOOK_RELOAD_SHELLS = 2
CombatMath.NKT_SLAM_RADIUS = 18
CombatMath.NKT_SLAM_DAMAGE = 38
CombatMath.NKT_SHRAPNEL_RADIUS = 14
CombatMath.NKT_SHRAPNEL_DAMAGE = 26
CombatMath.NKT_SAVAGE_HEAL = 12
CombatMath.NKT_SAVAGE_DURATION = 2.5

function CombatMath.getHookRange(owned: { [string]: boolean }): number
	return if owned.razor_reel then CombatMath.NKT_RAZOR_HOOK_RANGE else CombatMath.NKT_HOOK_RANGE
end

function CombatMath.shouldRefundHook(hookedAt: number?, now: number): boolean
	if not hookedAt then
		return false
	end
	return (now - hookedAt) <= CombatMath.NKT_HOOK_REFUND_WINDOW and (now - hookedAt) >= 0
end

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
		weakpointKillHeal = 0,
		pullCdTrim = 0,
		echoRipple = false,
		echoDamage = 0,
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
		if owned.myeloperoxidase then
			result.burnStacks = 1
		end
		if target.weakpoint then
			dmg = math.floor(dmg * CombatMath.WEAKPOINT_MULT + 0.5)
			result.weakpoint = true
			if owned.adrenal_siphon then
				result.selfHealSip = CombatMath.ADRENAL_SIP_HP
			end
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
				result.echoDamage = CombatMath.ECHO_RIPPLE_DAMAGE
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
			if target.weakpoint and owned.antigen_tag then
				result.weakpointKillHeal = CombatMath.WEAKPOINT_KILL_HEAL
			end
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

function CombatMath.getReloadDuration(
	baseReload: number,
	owned: { [string]: boolean },
	hpRatio: number,
	rallyActive: boolean?,
	undamagedSec: number?
): (number, boolean)
	local dur = baseReload
	local catalytic = false
	if owned.catalytic_reload then
		local missing = math.clamp(1 - hpRatio, 0, 1)
		if missing > 0 then
			dur /= (1 + missing * CombatMath.CATALYTIC_MAX_RELOAD_BONUS)
			catalytic = true
		end
	end
	if
		owned.evasive_reload
		and undamagedSec
		and undamagedSec >= CombatMath.BCELL_EVASIVE_RELOAD_TIME
	then
		dur /= CombatMath.BCELL_EVASIVE_RELOAD_DIV
	end
	if rallyActive then
		dur /= CombatMath.RALLY_RELOAD_MULT
	end
	return dur, catalytic
end

function CombatMath.getEffectiveFireCooldown(
	baseCooldown: number,
	rallyActive: boolean?,
	owned: { [string]: boolean }?,
	hpRatio: number?
): number
	local cd = baseCooldown
	if rallyActive then
		cd /= CombatMath.RALLY_FIRE_MULT
	end
	if owned and owned.catalytic_reload and hpRatio then
		local missing = math.clamp(1 - hpRatio, 0, 1)
		cd /= (1 + missing * CombatMath.CATALYTIC_MAX_FIRE_BONUS)
	end
	return cd
end

-- Shots reach the server unevenly, so one may come a little early. Returns the time to store as the last
-- shot, or nil when it is too soon. An early shot is stored at its due time, so the average rate holds.
CombatMath.FIRE_EARLY_GRACE = 0.06
function CombatMath.acceptShot(now: number, lastShot: number, cooldown: number): number?
	local due = lastShot + cooldown
	return if now < due - CombatMath.FIRE_EARLY_GRACE then nil else math.max(now, due)
end

function CombatMath.canPayAbilityHp(hp: number, hpCost: number): boolean
	if hpCost <= 0 then
		return true
	end
	return hp > hpCost
end

CombatMath.BASE_RESPAWN_SECONDS = 10
CombatMath.RESPAWN_STEP_SECONDS = 5

function CombatMath.getRespawnDuration(deathCount: number): number
	local n = math.max(1, math.floor(deathCount))
	return CombatMath.BASE_RESPAWN_SECONDS + (n - 1) * CombatMath.RESPAWN_STEP_SECONDS
end

-- Shared swim pose applied identically to server hitbox (Body + Weakpoint) and client Visual.
function CombatMath.sampleSwimPose(
	phase: number,
	isRod: boolean,
	rooted: boolean
): (number, number, number, number)
	if rooted then
		return math.sin(phase * 3.2) * 0.14,
			math.cos(phase * 3.8) * 0.05,
			math.sin(phase * 4.5) * 0.07,
			math.sin(phase * 5.0) * 0.10
	elseif isRod then
		return math.sin(phase) * 0.72,
			math.cos(phase * 0.95) * 0.07,
			math.sin(phase * 1.45) * 0.16,
			math.sin(phase * 1.1) * 0.06
	end
	return math.sin(phase * 0.9) * 0.95,
		math.cos(phase * 0.85) * 0.10,
		math.sin(phase * 0.7) * 0.12,
		math.sin(phase * 0.65) * 0.14
end

-- Full 3D swimming steering: sums tangent repulsion across nearby obstacles + climbs over low cover.
function CombatMath.steerAroundObstacles3D(
	posX: number,
	posY: number,
	posZ: number,
	dirX: number,
	dirY: number,
	dirZ: number,
	obstacles: {
		{
			x: number,
			z: number,
			radius: number,
			topY: number?,
		}
	},
	steerSign: number
): (number, number, number, number)
	local totalLen = math.sqrt(dirX * dirX + dirY * dirY + dirZ * dirZ)
	if totalLen < 0.001 then
		return 0, 0, -1, steerSign
	end
	local ux, uy, uz = dirX / totalLen, math.clamp(dirY / totalLen, -0.82, 0.82), dirZ / totalLen
	local sign = if steerSign >= 0 then 1 else -1

	local avoidX, avoidY, avoidZ = 0, 0, 0
	for _, obs in obstacles do
		local dx = posX - obs.x
		local dz = posZ - obs.z
		local dist = math.sqrt(dx * dx + dz * dz)
		local detectR = obs.radius + 9.5
		if dist < detectR then
			local topY = obs.topY or 14
			-- If already swimming cleanly over a low mound, keep cruising over it.
			if posY < topY + 6 then
				local toObsX, toObsZ = obs.x - posX, obs.z - posZ
				local dot = toObsX * ux + toObsZ * uz
				if dot > -2 or dist < obs.radius + 2 then
					local weight = math.clamp((detectR - dist) / math.max(1, detectR), 0.15, 1.0)
					local nx, nz = 0, 1
					if dist > 0.05 then
						nx, nz = dx / dist, dz / dist
					end
					-- Tangent glide sideways + outward push + gentle lift over shorter cover.
					local tx, tz = -nz * sign, nx * sign
					local push = if dist < obs.radius + 2.5 then 1.35 else 0.48
					avoidX += (tx * 0.95 + nx * push) * weight
					avoidZ += (tz * 0.95 + nz * push) * weight
					if topY < 32 then
						avoidY += 0.65 * weight
					end
				end
			end
		end
	end

	local vx = ux + avoidX
	local vy = math.clamp(uy + avoidY, -0.84, 0.86)
	local vz = uz + avoidZ
	local vLen = math.sqrt(vx * vx + vy * vy + vz * vz)
	if vLen < 0.001 then
		return 0, 0, -1, sign
	end
	return vx / vLen, vy / vLen, vz / vLen, sign
end

-- Tangent-sliding obstacle steering: glides smoothly around cover without head-on stalling.
function CombatMath.steerAroundObstacles(
	posX: number,
	posZ: number,
	dirX: number,
	dirZ: number,
	obstacles: { { x: number, z: number, radius: number } },
	steerSign: number
): (number, number, number)
	local dLen = math.sqrt(dirX * dirX + dirZ * dirZ)
	if dLen < 0.001 then
		return 0, 0, steerSign
	end
	local ux, uz = dirX / dLen, dirZ / dLen
	local sign = if steerSign >= 0 then 1 else -1

	local bestGap = math.huge
	local hitOx, hitOz, hitR = 0, 0, 0
	for _, obs in obstacles do
		local dx = posX - obs.x
		local dz = posZ - obs.z
		local dist = math.sqrt(dx * dx + dz * dz)
		local detectR = obs.radius + 7.5
		if dist < detectR then
			-- Only steer if moving toward (or already inside) the obstacle.
			local toObsX, toObsZ = obs.x - posX, obs.z - posZ
			local dot = toObsX * ux + toObsZ * uz
			if (dot > 0 or dist < obs.radius) and dist < bestGap then
				bestGap = dist
				hitOx, hitOz, hitR = obs.x, obs.z, obs.radius
			end
		end
	end

	if bestGap == math.huge then
		return ux, uz, sign
	end

	local awayX, awayZ = posX - hitOx, posZ - hitOz
	local aLen = math.sqrt(awayX * awayX + awayZ * awayZ)
	if aLen < 0.01 then
		return -uz * sign, ux * sign, sign
	end
	local nx, nz = awayX / aLen, awayZ / aLen
	-- Perpendicular tangent around the obstacle; blend gently away if penetrating.
	local tx, tz = -nz * sign, nx * sign
	local push = if aLen < hitR + 1.5 then 0.85 else 0.25
	local sx = tx + nx * push + ux * 0.28
	local sz = tz + nz * push + uz * 0.28
	local sLen = math.sqrt(sx * sx + sz * sz)
	if sLen < 0.001 then
		return tx, tz, sign
	end
	return sx / sLen, sz / sLen, sign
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
