--!strict
-- What the B-Cell's precision cards, perks and mutations do. Airborne lives on the client (Perks.client.luau).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local P = require(Shared:WaitForChild("Tuning")).Perks

local BLUE = Color3.fromRGB(92, 184, 255)
local BETTER = { hit = 1, weakpoint = 2, kill = 3, weakpoint_kill = 4 }
local Kit = {}

function Kit.fire(_: any, _: Player, data: any, _: any, now: number)
	local aimed = if data.aimSince then now - data.aimSince else 0
	data.kit.quick = data.perks.quickscope and data.aimSince and aimed <= P.QuickWindow
	data.kit.breath = data.perks.held_breath
		and data.aimSince
		and now - math.max(data.aimSince, data.kit.lastShot or 0) >= P.BreathTime
	data.kit.lastShot = now
	data.kit.banked = false
end

function Kit.hit(_: any, _: Player, data: any, _: any, hit: any, enemy: any, now: number)
	local times = 1
	if hit.weakpoint then
		if data.owned.affinity_maturation then
			times += data.wpStreak * CombatMath.BCELL_AFFINITY_PER_STACK
		end
		data.wpStreak = math.min(CombatMath.BCELL_AFFINITY_MAX_STACKS, data.wpStreak + 1)
	else
		data.wpStreak = 0
	end
	if
		data.owned.untouched_focus
		and now - data.lastDamagedAt >= CombatMath.BCELL_UNTOUCHED_FOCUS_TIME
	then
		times *= CombatMath.BCELL_UNTOUCHED_FOCUS_MULT
	end
	times *= if data.kit.quick then P.QuickDamage else 1
	times *= if data.kit.banked then P.BankDamage else 1
	hit.damage = math.floor(hit.damage * times + 0.5)
	if enemy.crosslinkUntil > now then
		hit.damage += CombatMath.BCELL_CROSSLINK_BONUS
		enemy.crosslinkUntil = 0
	end
end

-- Held Breath: the shot ignores flesh and hits everything on its line.
function Kit.shot(
	G: any,
	player: Player,
	data: any,
	mode: any,
	origin: Vector3,
	dir: Vector3,
	stop: Vector3,
	now: number
): boolean
	if not data.kit.breath then
		return false
	end
	G.fx("shot", stop, origin + dir * mode.range, BLUE, 0.3, 0)
	local best = nil
	for _, enemy in table.clone(G.enemies) do
		local function off(point: Vector3): number
			local to = point - origin
			local along = to:Dot(dir)
			return if along > 0 and along <= mode.range
				then (to - dir * along).Magnitude
				else math.huge
		end
		local weak = off(enemy.weakpoint.Position) <= enemy.weakpoint.Size.X / 2 + 0.4
		if weak or off(enemy.primary.Position) <= enemy.scale * 1.5 then
			G.fx("impact", enemy.primary.Position, BLUE, weak)
			local kind = G.land(enemy, player, data, mode, weak, now)
			best = if best == nil or BETTER[kind] > BETTER[best] then kind else best
		end
	end
	if best then
		G.feedback(player, best)
	end
	return true
end

function Kit.landed(G: any, player: Player, data: any, _: any, pos: Vector3)
	if data.perks.antibody_spikes then
		G.zone("AntibodySpike", player, pos, P.SpikeReach, P.SpikeTime, P.Spikes)
	end
end

function Kit.step(G: any, player: Player, data: any, _: number, now: number)
	for i = #G.zones, 1, -1 do
		local zone = G.zones[i]
		if zone.owner ~= player or zone.name ~= "AntibodySpike" then
			continue
		end
		for _, enemy in G.enemies do
			if (enemy.basePos - zone.pos).Magnitude <= zone.radius + enemy.scale then
				zone.expiresAt = 0
				G.fx("chain", zone.pos, enemy.basePos, BLUE)
				enemy.slowUntil = math.max(enemy.slowUntil, now + P.SpikeSlow)
				enemy.slowFactor = math.min(enemy.slowFactor, CombatMath.BCELL_CLONAL_SLOW_FACTOR)
				G.hurt(enemy, P.SpikeDamage, player, now)
				break
			end
		end
	end
	if data.perks.most_wanted and data.kit.wantedWave ~= G.state.waveIndex and #G.enemies > 0 then
		data.kit.wantedWave = G.state.waveIndex
		local enemy = G.enemies[math.random(1, #G.enemies)]
		data.kit.wanted = enemy
		enemy.model:SetAttribute("WantedBy", player.UserId)
	end
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number)
	if data.kit.wanted == enemy then
		data.kit.wanted = nil
		data.abilityReadyAt = now
		G.fx("blast", enemy.basePos, 8, BLUE)
		G.sync(player, data)
	end
end

return Kit
