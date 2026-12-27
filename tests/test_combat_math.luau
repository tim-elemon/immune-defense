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

local aHeal = CombatMath.resolveHit(repair, all, { kind = "ally" })
assert(aHeal.heal == repair.heal and aHeal.triageHeal == CombatMath.TRIAGE_HEAL)

local oNoHeal = CombatMath.resolveHit(repair, all, { kind = "organ" })
assert(oNoHeal.heal == 0 and oNoHeal.triageHeal == 0)

assert(CombatMath.canFireSwitchPulse({}, nil, 10) == false)
assert(CombatMath.canFireSwitchPulse(all, nil, 10) == true)
assert(CombatMath.canFireSwitchPulse(all, 10, 11) == false)
assert(CombatMath.canFireSwitchPulse(all, 10, 13.5) == true)

print("test_combat_math ok")
