--!strict
-- What each card and perk has to tell its owner at the moment. See src/shared/Chips.luau for how it is drawn.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Chips = require(Shared:WaitForChild("Chips"))
local Classes = require(Shared:WaitForChild("Classes"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local P = require(Shared:WaitForChild("Tuning")).Perks

local Status = {}

local function on(yes: any, ends: number?): (number, number, number?)
	return if yes then 1 else 0, 1, if yes then ends else nil
end

local function zones(name: string, most: number?)
	return function(G: any, player: Player)
		local count, ends = 0, 0
		for _, zone in G.zones do
			if zone.owner == player and zone.name == name then
				count += 1
				ends = math.max(ends, zone.expiresAt)
			end
		end
		return count, most or math.max(1, count), if most or count == 0 then nil else ends
	end
end

local function traps(G: any, player: Player)
	local count = 0
	for _, trap in G.traps do
		count += if trap.owner == player then 1 else 0
	end
	return count, math.max(1, count)
end

local function anyEnemy(G: any, wanted: (any) -> boolean): boolean
	for _, enemy in G.enemies do
		if wanted(enemy) then
			return true
		end
	end
	return false
end

local function inAir(G: any, player: Player): boolean
	local root = G.rootOf(player)
	return root ~= nil and not G.cast(root.Position, Vector3.yAxis * -P.HunterHeight, player)
end

local function health(player: Player): number
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return if hum then hum.Health / hum.MaxHealth else 0
end

local function rounds(data: any): number
	return data.magAmmo[data.ammoMode] or 0
end

-- Each returns how much it has, how much it needs, and when that ends (or, with nothing yet, when it is ready).
-- Cards that are not here only flash when they trigger.
local SHOW: { [string]: (G: any, player: Player, data: any, now: number) -> (number, number, number?) } =
	{
		cytokine_echo = function(_, _, data)
			return (data.kit.echo or 0) % CombatMath.ECHO_EVERY, CombatMath.ECHO_EVERY
		end,
		engulfment_dash = function(_, _, data, now)
			return on(now < data.rallyUntil, data.rallyUntil)
		end,
		giant_cell = function(_, _, data)
			return data.kit.giant or 0, P.GiantMost
		end,
		cytokine_storm = function(_, _, data)
			return data.kit.storm or 0, P.StormKills
		end,
		engulf = function(G, player)
			local root = G.rootOf(player)
			return on(root and anyEnemy(G, function(enemy)
				return enemy.hp <= enemy.maxHp * P.EngulfBelow
					and (enemy.basePos - root.Position).Magnitude <= P.EngulfPull + enemy.scale
			end))
		end,
		combo_chamber = function(_, _, data)
			return on(data.kit.fresh)
		end,
		opsonin_shield = function(_, _, data)
			return on(data.aimSince and data.ammoMode == "Repair")
		end,
		tissue_graft = zones("TissueGraft", P.Grafts),
		ligand_beacon = zones("LigandBeacon"),
		swallow = function(_, _, data)
			return data.kit.belly or 0, data.kit.belly or 1
		end,

		netosis_anchor = traps,
		recycle = traps,
		trap_jump = function(_, _, data, now)
			local ends = data.kit.jumpUntil or 0
			return on(now < ends, ends)
		end,
		live_wire = traps,
		rapid_phagocytosis = function(_, _, data)
			return on(rounds(data) < CombatMath.LAST_ROUNDS)
		end,
		myeloperoxidase = function(G, player)
			local most = 0
			for _, enemy in G.enemies do
				most = if enemy.burnBy == player then math.max(most, enemy.burnStacks) else most
			end
			return most, CombatMath.BURN_MAX
		end,
		bloodlust_momentum = function(_, _, data, now)
			if now < data.bloodlustUntil then
				return 3, 3, data.bloodlustUntil
			end
			local recent = 0
			for _, at in data.killTimes do
				recent += if now - at <= CombatMath.BLOODLUST_WINDOW then 1 else 0
			end
			return recent, 3
		end,
		catalytic_reload = function(_, player)
			return math.floor((1 - health(player)) * 10) / 10, 1
		end,
		second_wind = function(_, _, data)
			local wind = data.kit.wind or 0
			return wind, 10, if wind > 0 then data.kit.windUntil else nil -- ten only for its sound: there is no limit
		end,
		swarm_signal = zones("HunterCell"),
		body_check = function(_, _, data)
			return on(data.kit.checked)
		end,
		chemotaxis = function(G)
			return on(anyEnemy(G, function(enemy)
				return enemy.hp < enemy.maxHp / 2
			end))
		end,
		blood_price = function(_, _, data)
			return on(rounds(data) == 0)
		end,

		affinity_maturation = function(_, _, data)
			return data.wpStreak, CombatMath.BCELL_AFFINITY_MAX_STACKS
		end,
		memory_recall = function(_, _, data)
			return data.recallKills, CombatMath.BCELL_RECALL_KILLS
		end,
		untouched_focus = function(_, _, data, now)
			local wait = CombatMath.BCELL_UNTOUCHED_FOCUS_TIME
			local ready = data.lastDamagedAt + wait
			if now >= ready then
				return 1, 1
			end
			return 0, wait, ready
		end,
		evasive_reload = function(_, _, data, now)
			return on(now < data.reloadingUntil)
		end,
		germinal_poise = function(_, player)
			return on(health(player) > 0.99)
		end,
		crosslink_shot = function(G, _, _, now)
			return on(anyEnemy(G, function(enemy)
				return enemy.crosslinkUntil > now
			end))
		end,
		held_breath = function(_, _, data, now)
			if not data.aimSince then
				return 0, 1
			end
			local ready = math.max(data.aimSince, data.kit.lastShot or 0) + P.BreathTime
			if now >= ready then
				return 1, 1
			end
			return 0, P.BreathTime, ready
		end,
		quickscope = function(_, _, data, now)
			local ends = (data.aimSince or -math.huge) + P.QuickWindow
			return on(now < ends, ends)
		end,
		antibody_spikes = function(G, player, data)
			return (zones("AntibodySpike")(G, player)),
				P.Spikes * (if data.perks.bank_shot then 2 else 1)
		end,
		most_wanted = function(_, _, data)
			return on(data.kit.wanted)
		end,
		airborne = function(G, player, data)
			return on(data.aimSince and inAir(G, player))
		end,

		savage_momentum = function(_, _, data, now)
			return on(now < data.savageUntil, data.savageUntil)
		end,
		razor_reel = function(_, _, data)
			return on(data.reelAt)
		end,
		meat_grinder = function(_, _, data, now)
			local ends = data.kit.grindUntil or 0
			if now >= ends then
				return 0, P.GrindMost
			end
			return data.kit.grind, P.GrindMost, ends
		end,
		flesh_shield = function(_, _, data)
			local skins = data.kit.skins or 0
			return skins, math.max(1, skins) -- one is already enough
		end,
		wall_hunter = function(G, player)
			return on(inAir(G, player))
		end,
		tight_choke = function(_, _, data, now)
			local ends = data.hookAt + P.ChokeTime
			return on(now < ends, ends)
		end,
		twin_hooks = function(_, _, data, now)
			local first = data.abilityReadyAt
			local second = math.max(first, data.kit.spareReadyAt or 0)
			local count = (if now >= first then 1 else 0) + (if now >= second then 1 else 0)
			if count == 0 then
				return 0, Classes.NKT.ability.cooldown, first
			end
			return count, 2
		end,
	}
Status.SHOW = SHOW

function Status.update(G: any, player: Player, data: any, now: number)
	if now < (data.kit.statusAt or 0) then
		return
	end
	data.kit.statusAt = now + 0.09
	local parts = {}
	local function add(id: string)
		local show = SHOW[id]
		if not show then
			return
		end
		local have, need, ends = show(G, player, data, now)
		if have > 0 or ends then
			table.insert(parts, Chips.write(id, { have = have, need = need, ends = ends or 0 }))
		end
	end
	for id in data.owned do
		add(id)
	end
	for id in data.perks do
		add(id)
	end
	table.sort(parts)
	local text = table.concat(parts, ";")
	if player:GetAttribute("Chips") ~= text then
		player:SetAttribute("Chips", text)
	end
end

return Status
