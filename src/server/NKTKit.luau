--!strict
-- What the NKT's perks and mutations do. Swing lives on the client (Movement.luau).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared:WaitForChild("Tuning")).Perks

local RED = Color3.fromRGB(255, 72, 96)
local Kit = {}

-- A hit on its way to the player. True when a skin takes it.
function Kit.guard(G: any, player: Player, data: any, _: number, now: number): boolean
	if G.ulting(data, "execution", now) or G.ulting(data, "death_grip", now) then
		return true
	end
	if (data.kit.skins or 0) == 0 then
		return false
	end
	data.kit.skins -= 1
	G.flash(player, "flesh_shield")
	G.fx("impact", G.rootOf(player).Position, RED, true)
	return true
end

function Kit.fire(_: any, _: Player, data: any, _: any, _: number, dir: Vector3)
	data.kit.aim = dir
end

-- Throw: the body flies at the closest enemy and bursts. Whoever that kills is thrown on in turn.
local function throwBody(G: any, player: Player, enemy: any, aim: Vector3)
	local dir, nearest = aim, P.ThrowReach
	for _, other in G.enemies do
		local to = other.basePos - enemy.basePos
		if to.Magnitude > 1 and to.Magnitude < nearest then
			nearest, dir = to.Magnitude, to.Unit
		end
	end
	G.throw(
		player,
		"Corpse",
		enemy.color,
		2.6 * enemy.scale,
		enemy.basePos,
		dir * P.ThrowSpeed,
		0,
		P.ThrowTime,
		function(pos: Vector3)
			local dead = G.blast(pos, P.ThrowRadius, P.ThrowDamage, RED, player)
			if dead and #G.enemies > 0 then
				throwBody(G, player, dead, dir)
				G.flash(player, "throw")
			end
		end
	)
end

-- When the hook is ready again after a use. Twin Hooks keeps a second one waiting.
function Kit.spend(G: any, _: Player, data: any, readyAt: number, now: number): number
	if G.ulting(data, "rip_cord", now) then
		return now
	end
	if not data.perks.twin_hooks then
		return readyAt
	end
	local spare = data.kit.spareReadyAt or 0
	data.kit.spareReadyAt = readyAt
	return spare
end

function Kit.ultimate(G: any, player: Player, data: any, _: Vector3, _: Vector3, now: number)
	if data.ultimate == "rip_cord" then
		data.abilityReadyAt = now
		return P.CordWait, P.CordTime
	end
	local at = G.rootOf(player).Position
	local reach = if data.ultimate == "execution" then P.ExecReach else P.GripReach
	local near = {}
	for _, enemy in G.enemies do
		if (enemy.basePos - at).Magnitude <= reach then
			table.insert(near, enemy)
		end
	end
	if #near == 0 then
		G.cue(player, "NOBODY IN REACH")
		return nil
	elseif data.ultimate == "execution" then
		data.kit.leaps = { left = P.ExecLeaps, made = 0, struck = {}, target = nil, lands = 0 }
		return P.ExecWait, P.ExecMost -- cut short after the last leap
	end
	table.sort(near, function(a, b)
		return (a.basePos - at).Magnitude < (b.basePos - at).Magnitude
	end)
	for i, enemy in near do
		-- Rows of seven, filled from the middle: 0, 1, -1, 2, -2, 3, -3.
		local place = (i - 1) % 7
		local side = math.ceil(place / 2) * (if place % 2 == 1 then 1 else -1)
		G.hook(enemy, player, side, now, (i - 1) // 7)
		enemy.rootUntil = math.max(enemy.rootUntil, now + P.GripStun)
	end
	return P.GripWait, P.GripGuard
end

-- Execution: strike whoever was reached, then fly at the next one.
local function leap(G: any, player: Player, data: any, root: BasePart, now: number)
	local run = data.kit.leaps
	if now < run.lands then
		return
	end
	if run.target then
		G.fx("impact", run.target.basePos, RED, true)
		if G.hurt(run.target, P.ExecDamage, player, now) and run.left + run.made < P.ExecMost then
			run.left += 1
		end
		G.feedback(player, "hit")
	end
	local nearest, reach = nil, P.ExecReach
	for _, enemy in G.enemies do
		local away = (enemy.basePos - root.Position).Magnitude
		if away < reach and not run.struck[enemy.model] then
			nearest, reach = enemy, away
		end
	end
	run.target = nearest
	if run.left == 0 or not nearest then
		data.kit.leaps, data.ultUntil = nil, now
		G.sync(player, data)
		return
	end
	run.left -= 1
	run.made += 1
	run.struck[nearest.model] = true
	run.lands = now + math.max(0.22, reach / P.ExecSpeed)
	G.fx("leap", player, nearest.basePos)
end

function Kit.pellets(
	_: any,
	_: Player,
	data: any,
	count: number,
	spread: number,
	now: number
): (number, number)
	local grind = if now < (data.kit.grindUntil or 0) then data.kit.grind else 0
	return count + grind * P.GrindPellets,
		spread * (1 + grind * P.GrindSpread) * (if data.perks.tight_choke
				and now - data.hookAt <= P.ChokeTime
			then P.ChokeSpread
			else 1)
end

function Kit.step(G: any, player: Player, data: any, _: number, now: number)
	local root = G.rootOf(player)
	if data.kit.leaps and root then
		leap(G, player, data, root, now)
	end
	if data.perks.wall_hunter and root and now >= (data.kit.loadAt or 0) then
		data.kit.loadAt = now + P.HunterLoad
		if
			data.reloadingUntil == 0
			and not G.cast(root.Position, Vector3.yAxis * -P.HunterHeight, player)
		then
			local before = data.magAmmo[data.ammoMode]
			G.putBack(player, data, 1)
			if data.magAmmo[data.ammoMode] ~= before then
				G.flash(player, "wall_hunter")
			end
		end
	end

	local grind = if now < (data.kit.grindUntil or 0) then data.kit.grind else 0
	player:SetAttribute("ExtraPellets", grind * P.GrindPellets)
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number)
	if data.owned.meat_grinder then
		local grind = if now < (data.kit.grindUntil or 0) then data.kit.grind else 0
		data.kit.grind = math.min(P.GrindMost, grind + 1)
		data.kit.grindUntil = now + P.GrindTime
	end
	local root = G.rootOf(player)
	if not root or not G.quickHookKill(enemy, player, now) then
		return
	end
	if data.perks.flesh_shield then
		data.kit.skins = math.min(P.Skins, (data.kit.skins or 0) + 1)
	end
	if data.perks.throw then
		throwBody(G, player, enemy, data.kit.aim or root.CFrame.LookVector)
		G.flash(player, "throw")
	end
	if data.owned.chain_hook then
		local nearest, reach = nil, P.ChainHookReach
		for _, other in G.enemies do
			local away = (other.basePos - root.Position).Magnitude
			if away < reach and not other.hookHeld then
				nearest, reach = other, away
			end
		end
		if nearest then
			G.hook(nearest, player, 0, now)
			G.flash(player, "chain_hook")
		end
	end
end

return Kit
