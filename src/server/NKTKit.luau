--!strict
-- What the NKT's perks and mutations do. Swing lives on the client (Movement.luau).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared:WaitForChild("Tuning")).Perks

local RED = Color3.fromRGB(255, 72, 96)
local Kit = {}

-- A hit on its way to the player. True when a skin takes it.
function Kit.guard(G: any, player: Player, data: any): boolean
	if (data.kit.skins or 0) == 0 then
		return false
	end
	data.kit.skins -= 1
	G.fx("impact", G.rootOf(player).Position, RED, true)
	return true
end

function Kit.fire(_: any, _: Player, data: any, _: any, _: number, dir: Vector3)
	data.kit.aim = dir
end

-- Throw: the body flies on, at the enemy closest to where the player aims.
local function throwBody(G: any, player: Player, data: any, enemy: any)
	local dir = data.kit.aim or G.rootOf(player).CFrame.LookVector
	local best = 0.8
	for _, other in G.enemies do
		local to = other.basePos - enemy.basePos
		local line = if to.Magnitude > 1 then to.Unit:Dot(data.kit.aim or dir) else 0
		if to.Magnitude <= P.ThrowReach and line > best then
			best, dir = line, to.Unit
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
			G.blast(pos, P.ThrowRadius, P.ThrowDamage, RED, player)
		end
	)
end

-- When the hook is ready again after a use. Twin Hooks keeps a second one waiting.
function Kit.spend(_: any, _: Player, data: any, readyAt: number): number
	if not data.perks.twin_hooks then
		return readyAt
	end
	local spare = data.kit.spareReadyAt or 0
	data.kit.spareReadyAt = readyAt
	return spare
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
	if data.perks.wall_hunter and root and now >= (data.kit.loadAt or 0) then
		data.kit.loadAt = now + P.HunterLoad
		if
			data.reloadingUntil == 0
			and not G.cast(root.Position, Vector3.yAxis * -P.HunterHeight, player)
		then
			G.putBack(player, data, 1)
		end
	end

	local grind = if now < (data.kit.grindUntil or 0) then data.kit.grind else 0
	player:SetAttribute("ExtraPellets", grind * P.GrindPellets)
	G.meter(
		player,
		if grind > 0
			then `MEAT GRINDER · {grind}`
			elseif data.perks.twin_hooks then `HOOKS · {(if now >= data.abilityReadyAt
				then 1
				else 0) + (if now
					>= math.max(data.abilityReadyAt, data.kit.spareReadyAt or 0)
				then 1
				else 0)}`
			elseif (data.kit.skins or 0) > 0 then `SKIN · {data.kit.skins}`
			else ""
	)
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
		throwBody(G, player, data, enemy)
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
		end
	end
end

return Kit
