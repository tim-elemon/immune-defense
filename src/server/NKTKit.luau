--!strict
-- What the NKT's perks and mutations do. Swing lives on the client (Movement.luau).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared:WaitForChild("Tuning")).Perks

local RED = Color3.fromRGB(255, 72, 96)
local Kit = {}

local function heldBy(G: any, player: Player): any
	for _, enemy in G.enemies do
		if enemy.hookHeld and enemy.hookArrived and enemy.hookedBy == player then
			return enemy
		end
	end
	return nil
end

-- Extra seconds a hooked enemy stays in your grip.
function Kit.hold(_: any, _: Player, data: any): number
	return (if data.perks.flesh_shield then P.ShieldHold else 0)
		+ (if data.perks.throw then P.ThrowHold else 0)
end

-- Damage on its way to the player. True when the enemy in their grip takes it instead.
function Kit.guard(G: any, player: Player, data: any, amount: number, now: number): boolean
	local enemy = data.perks.flesh_shield and heldBy(G, player)
	if enemy then
		G.fx("impact", enemy.basePos, RED, false)
		G.hurt(enemy, amount * P.ShieldTakes, player, now)
	end
	return enemy ~= nil and enemy ~= false
end

function Kit.ability(
	G: any,
	player: Player,
	data: any,
	_: Vector3,
	dir: Vector3,
	now: number
): boolean
	local enemy = data.perks.throw and heldBy(G, player)
	if not enemy then
		return false
	end
	enemy.hookHeld = false
	enemy.model:SetAttribute("HookedBy", nil)
	enemy.rootUntil = now + P.ThrowTime + 0.2 -- flies, does not swim
	data.kit.thrown = { enemy = enemy, dir = dir, landsAt = now + P.ThrowTime }
	return true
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

function Kit.step(G: any, player: Player, data: any, dt: number, now: number)
	local thrown = data.kit.thrown
	if thrown then
		local enemy = thrown.enemy
		local step = thrown.dir * P.ThrowSpeed * dt
		local lands = now >= thrown.landsAt or enemy.hp <= 0
		for _, other in G.enemies do
			lands = lands
				or (
					other ~= enemy
					and (other.basePos - enemy.basePos).Magnitude
						<= (other.scale + enemy.scale) * 1.4
				)
		end
		lands = lands or G.cast(enemy.basePos, step + thrown.dir * enemy.scale, player) ~= nil
		if lands then
			data.kit.thrown = nil
			G.hurt(enemy, P.ThrowSelf, player, now)
			G.blast(enemy.basePos, P.ThrowRadius, P.ThrowDamage, RED, player)
		else
			enemy.basePos += step
		end
	end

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
	if data.owned.chain_hook and root and G.quickHookKill(enemy, player, now) then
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
