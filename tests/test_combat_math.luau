local Classes = require("../src/shared/Classes")
local CombatMath = require("../src/shared/CombatMath")

local phagocyte = Classes.getMode("Macrophage", "Phagocyte")
local cytokine = Classes.getMode("Macrophage", "Cytokine")
local repair = Classes.getMode("Macrophage", "Repair")
local burst = Classes.getMode("Neutrophil", "Burst")
assert(phagocyte and cytokine and repair and burst)
assert(
	Classes.getMode("Neutrophil", "NET") == nil,
	"NET gun mode must be replaced by active ability"
)
assert(Classes.MACROPHAGE.ability and Classes.MACROPHAGE.ability.id == "rallying_ligands")
assert(Classes.NEUTROPHIL.ability and Classes.NEUTROPHIL.ability.id == "netosis_trap")
assert(Classes.NEUTROPHIL.ability.cooldown == 0 and Classes.NEUTROPHIL.ability.hpCost == 18)
assert(Classes.getModeBySlot("Macrophage", 1) == "Phagocyte")
assert(Classes.getModeBySlot("Macrophage", 2) == "Cytokine")
assert(Classes.getModeBySlot("Macrophage", 3) == "Repair")

-- Weakpoint & Macrophage behavioral adaptations.
local mOwned = {
	sticky_pseudopods = true,
	triage_splash = true,
	phagocytic_chain = true,
	cross_presentation = true,
	mucus_trap = true,
	cytokine_echo = true,
	repair_conduit = true,
	antigen_tag = true,
	complement_cascade = true,
}

local c3 = CombatMath.resolveHit(cytokine, mOwned, { kind = "enemy", shotNumber = 3 })
assert(c3.echoRipple == true and c3.echoDamage == CombatMath.ECHO_RIPPLE_DAMAGE)
assert(c3.rootDuration == CombatMath.ROOT_DURATION)
assert(c3.puddleDuration == CombatMath.PUDDLE_DURATION)

local pTag = CombatMath.resolveHit(
	phagocyte,
	mOwned,
	{ kind = "enemy", weakpoint = true, slowed = true, killed = true }
)
assert(
	pTag.weakpointKillHeal == CombatMath.WEAKPOINT_KILL_HEAL
		and pTag.cascadeBlast == true
		and pTag.chainCount == CombatMath.CHAIN_COUNT
)
assert(
	pTag.damage
		== math.floor(phagocyte.damage * CombatMath.WEAKPOINT_MULT + 0.5)
			+ CombatMath.MARK_BONUS_DAMAGE
)

local rAlly = CombatMath.resolveHit(repair, mOwned, { kind = "ally" })
assert(
	rAlly.heal == repair.heal
		and rAlly.triageHeal == CombatMath.TRIAGE_HEAL
		and rAlly.pullCdTrim == CombatMath.PULL_CD_TRIM
)
assert(CombatMath.resolveHit(repair, mOwned, { kind = "organ" }).heal == 0)
assert(CombatMath.resolveHit(repair, mOwned, { kind = "enemy" }).damage == 0)

-- Neutrophil behavioral adaptations (no death cards, cut cards removed).
local nOwned = {
	oxidative_burst = true,
	rapid_phagocytosis = true,
	myeloperoxidase = true,
	adrenal_siphon = true,
	catalytic_reload = true,
}
-- Myeloperoxidase applies burn on body hits anywhere (not only weakpoint).
local nBody = CombatMath.resolveHit(burst, nOwned, { kind = "enemy", weakpoint = false })
assert(nBody.burnStacks == 1)
local n5 = CombatMath.resolveHit(
	burst,
	nOwned,
	{ kind = "enemy", weakpoint = true, killed = true, shotNumber = 5 }
)
assert(n5.burnStacks == 1 and n5.selfHealSip == CombatMath.ADRENAL_SIP_HP)
assert(n5.oxidativeBurst == true and n5.ammoRefund == CombatMath.AMMO_REFUND)

-- Catalytic Reload scales smoothly with missing HP for both reload and fire rate.
local fastReload, triggered = CombatMath.getReloadDuration(1.0, nOwned, 0.3)
local midReload = CombatMath.getReloadDuration(1.0, nOwned, 0.7)
local fullReload = CombatMath.getReloadDuration(1.0, nOwned, 1.0)
assert(triggered == true and fastReload < midReload and midReload < fullReload)
assert(CombatMath.getEffectiveFireCooldown(0.11, false, nOwned, 0.2) < 0.11)

-- Pull cone, aggro passive, spawn ring, apoptosis.
assert(CombatMath.inPullCone(0, -25, 0, -1) == true)
assert(CombatMath.inPullCone(0, 25, 0, -1) == false)
assert(CombatMath.inPullCone(0, -60, 0, -1) == false)

local ak, ai = CombatMath.pickEnemyTarget(
	0,
	0,
	{ { x = 30, z = 0, aggroRange = 24 }, { x = 35, z = 0, aggroRange = 42 } },
	24
)
assert(ak == "player" and ai == 2)
assert(CombatMath.applyApoptosis(100, 4.0, 2) == 92)
assert(CombatMath.applyApoptosis(1, 4.0, 2) == 0)

-- Rallying Ligands buffs & HP-cost NETosis Trap checks.
assert(CombatMath.canPayAbilityHp(19, 18) == true)
assert(CombatMath.canPayAbilityHp(18, 18) == false)
assert(CombatMath.getEffectiveFireCooldown(0.11, true) < 0.11)
local rallyRel = CombatMath.getReloadDuration(1.0, {}, 1.0, true)
assert(rallyRel < 1.0)
local comboRel, isCat = CombatMath.getReloadDuration(1.0, nOwned, 0.3, true)
assert(isCat == true and comboRel < rallyRel)

-- Tangent-sliding obstacle steering must deflect head-on movement sideways (no stall).
local sx, sz = CombatMath.steerAroundObstacles(0, 12, 0, -1, { { x = 0, z = 0, radius = 10 } }, 1)
assert(math.abs(sx) > 0.35, "expected tangent X deflection, got " .. sx)
assert(math.abs(sx * sx + sz * sz - 1) < 0.01, "expected unit steering vector")

-- Escalating respawn timer starts at 10s and grows each death.
assert(CombatMath.getRespawnDuration(1) == 10)
assert(CombatMath.getRespawnDuration(2) == 15)
assert(CombatMath.getRespawnDuration(3) == 20)
assert(CombatMath.getRespawnDuration(0) == 10)

-- Shared 3D swimming steering normalizes vertical dive/climb.
local vx, vy, vz = CombatMath.steerAroundObstacles3D(0, 60, 40, 0, -50, -40, {}, 1)
assert(vy < -0.35, "expected downward dive velocity, got " .. vy)
assert(math.abs(vx * vx + vy * vy + vz * vz - 1) < 0.01, "expected unit 3D vector")

-- Obstacle climb over low cover deflects upward and sideways.
local cx, cy, cz = CombatMath.steerAroundObstacles3D(
	0,
	10,
	14,
	0,
	0,
	-1,
	{ { x = 0, z = 0, radius = 10, topY = 18 } },
	1
)
assert(math.abs(cx) > 0.2 and cy > 0.1, "expected sideways + climb around mound")
assert(math.abs(cx * cx + cy * cy + cz * cz - 1) < 0.01, "expected unit 3D steer")

-- Uneven arrival never drops a shot, and a client that spams cannot beat the weapon's rate.
local lastShot, accepted = 0, 0
for shot = 1, 50 do
	local at = shot * 0.07 + (if shot % 2 == 0 then 0.02 else -0.02)
	local stored = CombatMath.acceptShot(at, lastShot, 0.07)
	assert(stored, `shot {shot} dropped`)
	lastShot = stored
end
lastShot = 0
for tick = 1, 1000 do
	local stored = CombatMath.acceptShot(tick * 0.01, lastShot, 0.1)
	if stored then
		lastShot = stored
		accepted += 1
	end
end
assert(accepted <= 101, `spam fired {accepted} shots in 10 s`)

-- Shared swim pose stays bounded and matches rooted quiver vs rod/cocci bob.
local bobY, pitch, swayYaw, roll = CombatMath.sampleSwimPose(1.1, true, false)
assert(math.abs(bobY) <= 0.75 and math.abs(pitch) <= 0.1 and math.abs(swayYaw) <= 0.2)
assert(math.abs(roll) <= 0.1)
local rBob = CombatMath.sampleSwimPose(1.1, true, true)
assert(math.abs(rBob) <= 0.15)

-- B-Cell sniper class, Clonal Strike kill scaling (+5% per 10 kills), chain & evasive reload.
local antibody = Classes.getMode("BCell", "Antibody")
assert(Classes.isUnlocked("BCell") and antibody ~= nil)
assert(Classes.BCELL.ability and Classes.BCELL.ability.id == "clonal_strike")
assert(antibody.damage > phagocyte.damage and antibody.adsFov < phagocyte.adsFov)
assert(
	antibody.fireCooldown > phagocyte.fireCooldown and antibody.reloadTime > phagocyte.reloadTime
)
assert(math.abs(CombatMath.getBCellAbilityFrac(0) - 0.10) < 0.001)
assert(math.abs(CombatMath.getBCellAbilityFrac(9) - 0.10) < 0.001)
assert(math.abs(CombatMath.getBCellAbilityFrac(10) - 0.15) < 0.001)
assert(math.abs(CombatMath.getBCellAbilityFrac(30) - 0.25) < 0.001)
assert(CombatMath.getBCellAbilityFrac(500) == 1.0)
local bCnt, bRad, bFrac = CombatMath.getBCellChainParams({}, 0)
assert(
	bCnt == 1
		and bRad == CombatMath.BCELL_CHAIN_RADIUS
		and bFrac == CombatMath.BCELL_CHAIN_DAMAGE_FRAC
)
local bCnt2, bRad2 =
	CombatMath.getBCellChainParams({ chain_resonance = true, pure_line = true }, 10)
assert(bCnt2 == 2 and bRad2 > bRad)
local slowRel = CombatMath.getReloadDuration(2.2, { evasive_reload = true }, 1.0, false, 1.0)
local evRel = CombatMath.getReloadDuration(2.2, { evasive_reload = true }, 1.0, false, 6.0)
assert(evRel < slowRel)

-- NKT shotgun class & grappling hook refund checks.
local perforin = Classes.getMode("NKT", "Perforin")
assert(Classes.isUnlocked("NKT") and perforin ~= nil and (perforin.pellets or 0) > 1)
assert(Classes.NKT.ability and Classes.NKT.ability.id == "grappling_hook")
assert(CombatMath.shouldRefundHook(10.0, 10.8) == true)
assert(CombatMath.shouldRefundHook(10.0, 11.2) == false)
assert(CombatMath.shouldRefundHook(nil, 10.0) == false)
assert(CombatMath.getHookRange({ razor_reel = true }) > CombatMath.getHookRange({}))

print("test_combat_math ok")
