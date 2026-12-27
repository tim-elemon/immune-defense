local Classes = require("../src/shared/Classes")
local CombatMath = require("../src/shared/CombatMath")

local phagocyte = Classes.getMode("Macrophage", "Phagocyte")
local cytokine = Classes.getMode("Macrophage", "Cytokine")
local repair = Classes.getMode("Macrophage", "Repair")
assert(phagocyte and cytokine and repair, "missing Macrophage modes")

-- Mode cycling wraps both directions.
assert(Classes.cycleMode("Macrophage", "Phagocyte", 1) == "Cytokine")
assert(Classes.cycleMode("Macrophage", "Repair", 1) == "Phagocyte")
assert(Classes.cycleMode("Macrophage", "Phagocyte", -1) == "Repair")

-- Base mode hits without adaptations.
local r1 = CombatMath.resolveHit(phagocyte, {}, { kind = "enemy" })
assert(r1.damage == phagocyte.damage and r1.heal == 0)

local r2 = CombatMath.resolveHit(cytokine, {}, { kind = "enemy" })
assert(r2.slowDuration > 0 and r2.rootDuration == 0 and r2.puddleDuration == 0)

local r3 = CombatMath.resolveHit(repair, {}, { kind = "enemy" })
assert(r3.damage == 0 and r3.heal == 0, "Repair must not damage enemies")

local r4 = CombatMath.resolveHit(repair, {}, { kind = "organ" })
assert(r4.heal == 0 and r4.triageHeal == 0, "Repair must heal teammates only, not Organ")

local r5 = CombatMath.resolveHit(repair, {}, { kind = "ally" })
assert(r5.heal == repair.heal and r5.triageHeal == 0)

-- Adaptations alter behavior cleanly.
local all = {
	sticky_pseudopods = true,
	triage_splash = true,
	phagocytic_chain = true,
	cross_presentation = true,
	overclocked_golgi = true,
	mucus_trap = true,
}

local cHit = CombatMath.resolveHit(cytokine, all, { kind = "enemy" })
assert(cHit.rootDuration == CombatMath.ROOT_DURATION)
assert(cHit.puddleDuration == CombatMath.PUDDLE_DURATION)

local pMark =
	CombatMath.resolveHit(phagocyte, all, { kind = "enemy", slowed = true, killed = true })
assert(pMark.detonatedMark == true)
assert(pMark.damage == phagocyte.damage + CombatMath.MARK_BONUS_DAMAGE)
assert(pMark.chainCount == CombatMath.CHAIN_COUNT)

local pNoMark =
	CombatMath.resolveHit(phagocyte, all, { kind = "enemy", slowed = false, killed = false })
assert(pNoMark.detonatedMark == false and pNoMark.chainCount == 0)

-- Weakpoint multiplier applies cleanly (2x) and flags weakpoint=true.
local pWeak = CombatMath.resolveHit(phagocyte, {}, { kind = "enemy", weakpoint = true })
assert(pWeak.weakpoint == true)
assert(pWeak.damage == math.floor(phagocyte.damage * CombatMath.WEAKPOINT_MULT + 0.5))

local pWeakMark =
	CombatMath.resolveHit(phagocyte, all, { kind = "enemy", slowed = true, weakpoint = true })
assert(pWeakMark.weakpoint == true and pWeakMark.detonatedMark == true)
assert(
	pWeakMark.damage
		== math.floor(phagocyte.damage * CombatMath.WEAKPOINT_MULT + 0.5)
			+ CombatMath.MARK_BONUS_DAMAGE
)

-- Enemy targeting: prefers closest player in aggro range, else organ.
local kind1, idx1 = CombatMath.pickEnemyTarget(0, 0, { { x = 30, z = 0 }, { x = 15, z = 0 } }, 24)
assert(kind1 == "player" and idx1 == 2)
local kind2, idx2 = CombatMath.pickEnemyTarget(0, 0, { { x = 40, z = 0 }, { x = 0, z = 30 } }, 24)
assert(kind2 == "organ" and idx2 == nil)

-- Spawn ring produces points within [minR, maxR].
local sx, sz = CombatMath.sampleSpawnRing(0.25, 0.5, 60, 80)
local dist = math.sqrt(sx * sx + sz * sz)
assert(dist >= 69.9 and dist <= 70.1, "expected radius ~70, got " .. dist)

-- Neutrophil modes, aggro passive, & adaptations.
local burst = Classes.getMode("Neutrophil", "Burst")
local net = Classes.getMode("Neutrophil", "NET")
assert(burst and net, "missing Neutrophil modes")
assert(Classes.isUnlocked("Neutrophil") == true)
assert(Classes.NEUTROPHIL.aggroBonus > 0, "Neutrophil must have aggro range passive")
assert(Classes.NEUTROPHIL.apoptosisDrain > 1.5 and Classes.NEUTROPHIL.killHeal > 12)
local nOwned = {
	oxidative_burst = true,
	netosis_anchor = true,
	rapid_phagocytosis = true,
}
local nHit =
	CombatMath.resolveHit(burst, nOwned, { kind = "enemy", weakpoint = true, killed = true })
assert(nHit.oxidativeBurst == true and nHit.ammoRefund == CombatMath.AMMO_REFUND)
assert(nHit.damage == math.floor(burst.damage * CombatMath.WEAKPOINT_MULT + 0.5))
local netHit = CombatMath.resolveHit(net, nOwned, { kind = "enemy" })
assert(netHit.rootDuration == CombatMath.NET_ROOT_DURATION)
local ak, ai = CombatMath.pickEnemyTarget(
	0,
	0,
	{ { x = 30, z = 0, aggroRange = 24 }, { x = 35, z = 0, aggroRange = 42 } },
	24
)
assert(ak == "player" and ai == 2)
assert(CombatMath.applyApoptosis(100, 4.0, 2) == 92)
assert(CombatMath.applyApoptosis(1, 4.0, 2) == 0)

local aHeal = CombatMath.resolveHit(repair, all, { kind = "ally" })
assert(aHeal.heal == repair.heal and aHeal.triageHeal == CombatMath.TRIAGE_HEAL)

local oNoHeal = CombatMath.resolveHit(repair, all, { kind = "organ" })
assert(oNoHeal.heal == 0 and oNoHeal.triageHeal == 0)

assert(CombatMath.canFireSwitchPulse({}, nil, 10) == false)
assert(CombatMath.canFireSwitchPulse(all, nil, 10) == true)
assert(CombatMath.canFireSwitchPulse(all, 10, 11) == false)
assert(CombatMath.canFireSwitchPulse(all, 10, 13.5) == true)

print("test_combat_math ok")
