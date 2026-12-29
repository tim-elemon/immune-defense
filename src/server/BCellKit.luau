--!strict
-- What the B-Cell's precision cards, perks and mutations do. Airborne lives on the client (Perks.client.luau).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local P = require(Shared:WaitForChild("Tuning")).Perks
local WaveState = require(Shared:WaitForChild("WaveState"))

local BLUE = Color3.fromRGB(92, 184, 255)
local BETTER = { hit = 1, weakpoint = 2, kill = 3, weakpoint_kill = 4 }
local Kit = {}

local function speciesOf(enemyId: string): string
	return WaveState.ENEMIES[enemyId].kin or enemyId
end

-- Marks the species under the crosshair, or else the closest one to it. Once more takes the mark off; a new one beyond the limit replaces the oldest.
local function mark(G: any, player: Player, data: any, origin: Vector3, dir: Vector3)
	local target, best = G.enemyAt(origin, dir * 400, player), P.MarkView
	for _, enemy in if target then {} else G.enemies do
		local to = enemy.primary.Position - origin
		local along = to:Dot(dir)
		-- From its edge: up close the middle of a big one can be far from where you aim at it.
		local off = ((to - dir * along).Magnitude - enemy.scale * 1.5) / along
		if along > 0 and off < best then
			target, best = enemy, off
		end
	end
	if not target then
		G.cue(player, "NO TARGET")
		return
	end
	local marks = data.kit.marks or {}
	local species = speciesOf(target.enemyId)
	local at = table.find(marks, species)
	if at then
		table.remove(marks, at)
	else
		table.insert(marks, species)
		while #marks > P.Marks + (if data.owned.isotype_switch then 1 else 0) do
			table.remove(marks, 1)
		end
	end
	data.kit.marks = marks
	player:SetAttribute("Marks", table.concat(marks, ","))
end

-- Clonal Strike: a tap marks, holding strikes every enemy of the marked species.
function Kit.ability(
	G: any,
	player: Player,
	data: any,
	origin: Vector3,
	dir: Vector3,
	now: number,
	held: boolean
): boolean
	if not held then
		mark(G, player, data, origin, dir)
		return true
	end
	local marks = data.kit.marks or {}
	local struck = {}
	for _, enemy in G.enemies do
		if table.find(marks, speciesOf(enemy.enemyId)) then
			table.insert(struck, enemy)
		end
	end
	if now < data.abilityReadyAt or #struck == 0 then
		G.cue(
			player,
			if #marks == 0
				then "NOTHING MARKED"
				elseif #struck == 0 then "NONE LEFT TO STRIKE"
				else "NOT READY"
		)
		return true
	end
	-- They fly out together and land one after the other, the closest first.
	table.sort(struck, function(a, b)
		return (a.basePos - origin).Magnitude < (b.basePos - origin).Magnitude
	end)
	local gap = math.min(P.StrikeGap, P.StrikeSpan / #struck)
	local flight = { ready = now + Classes.BCELL.ability.cooldown, all = #struck, killed = 0 }
	local models = {}
	for i, enemy in struck do
		flight[i] = { enemy = enemy, at = now + P.StrikeFly + (i - 1) * gap }
		models[i] = enemy.model
	end
	data.kit.flight = flight
	data.abilityReadyAt = flight.ready
	data.kit.marks = {}
	player:SetAttribute("Marks", "")
	G.fx("volley", player, models, gap)
	return true
end

-- The antibodies of a Clonal Strike that have arrived by now.
local function landStrikes(G: any, player: Player, data: any, now: number)
	local flight = data.kit.flight
	while flight[1] and now >= flight[1].at do
		local enemy = table.remove(flight, 1).enemy
		if not table.find(G.enemies, enemy) then
			continue -- somebody else killed it first
		end
		G.fx("strike", enemy.primary.Position)
		if data.owned.clonal_echo then
			enemy.slowUntil = math.max(enemy.slowUntil, now + CombatMath.BCELL_CLONAL_SLOW_DURATION)
			enemy.slowFactor = math.min(enemy.slowFactor, CombatMath.BCELL_CLONAL_SLOW_FACTOR)
			G.flash(player, "clonal_echo")
		end
		if data.owned.crosslink_shot then
			enemy.crosslinkUntil = now + 8
		end
		local share = CombatMath.getBCellAbilityFrac(data.kills)
		local dead = G.hurt(enemy, math.ceil(enemy.maxHp * share), player, now)
		flight.killed += if dead then 1 else 0
		G.feedback(player, if dead then "kill" else "weakpoint")
	end
	if #flight == 0 then
		data.kit.flight = nil
		-- After the kills, so the Most Wanted cannot hand the strike back while it is still going on.
		data.abilityReadyAt = flight.ready
		G.sync(player, data)
		G.cue(
			player,
			`STRUCK {flight.all}`
				.. (if flight.killed > 0 then ` · KILLED {flight.killed}` else "")
		)
	end
end

function Kit.fire(_: any, _: Player, data: any, _: any, now: number)
	local aimed = if data.aimSince then now - data.aimSince else 0
	data.kit.quick = data.perks.quickscope and data.aimSince and aimed <= P.QuickWindow
	data.kit.breath = data.perks.held_breath
		and data.aimSince
		and now - math.max(data.aimSince, data.kit.lastShot or 0) >= P.BreathTime
	data.kit.lastShot = now
	data.kit.banked = false
end

function Kit.hit(G: any, player: Player, data: any, _: any, hit: any, enemy: any, now: number)
	data.kit.lastHit = enemy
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
	if data.kit.quick then
		G.flash(player, "quickscope")
	end
	if data.kit.banked then
		G.flash(player, "bank_shot")
	end
	times *= if data.kit.quick then P.QuickDamage else 1
	times *= if data.kit.banked then P.BankDamage else 1
	times *= if data.kit.breath and hit.weakpoint then P.BreathWeak else 1
	hit.damage = math.floor(hit.damage * times + 0.5)
	if enemy.crosslinkUntil > now then
		hit.damage += CombatMath.BCELL_CROSSLINK_BONUS
		enemy.crosslinkUntil = 0
		G.flash(player, "crosslink_shot")
	end
end

function Kit.ultimate(G: any, player: Player, data: any, _: Vector3, dir: Vector3, _: number)
	if data.ultimate == "antibody_storm" then
		return P.StormWait, P.StormTime
	elseif data.ultimate == "perfect_match" then
		return P.MatchWait, P.MatchTime
	end
	local at = G.rootOf(player).Position
	local ahead = Vector3.new(dir.X, 0, dir.Z) * 16
	local wall = G.cast(at, ahead, player)
	local spot = (if wall then at else at + ahead) + Vector3.new(0, 1, 0)
	G.zone("PlasmaTurret", player, spot, 3, P.TurretTime, 1)
	return P.TurretWait, P.TurretTime
end

-- Antibody Storm: the shot also splits to everyone in view. The one it hits directly gets both.
local function split(G: any, player: Player, mode: any, origin: Vector3, dir: Vector3, now: number)
	local hits = 0
	for _, enemy in table.clone(G.enemies) do
		local to = enemy.basePos - origin
		if
			to.Magnitude <= mode.range
			and to.Unit:Dot(dir) >= P.StormView
			and not G.cast(origin, to, player)
		then
			hits += 1
			G.fx("shot", origin + dir * 4 - Vector3.yAxis, enemy.basePos, BLUE, 0.12, 0)
			G.hurt(enemy, mode.damage * P.StormShare, player, now)
		end
	end
	if hits > 0 then
		G.feedback(player, "hit")
	end
end

-- The turret's shot slows, and goes on to the closest enemies it has not hit yet.
local function turretShot(G: any, player: Player, from: Vector3, first: any, now: number)
	local target, struck = first, {}
	for _ = 0, P.TurretBounces do
		local at = target.basePos
		struck[target] = true
		G.fx("shot", from, at, BLUE, 0.14, 0)
		G.fx("impact", at, BLUE, false)
		target.slowUntil = math.max(target.slowUntil, now + P.TurretSlow)
		target.slowFactor = math.min(target.slowFactor, CombatMath.BCELL_CLONAL_SLOW_FACTOR)
		G.hurt(target, P.TurretDamage, player, now)
		local nearest, reach = nil, P.TurretBounceReach
		for _, other in G.enemies do
			local away = (other.basePos - at).Magnitude
			if
				away < reach
				and not struck[other]
				and not G.cast(at, other.basePos - at, player)
			then
				nearest, reach = other, away
			end
		end
		if not nearest then
			return
		end
		from, target = at, nearest
	end
end

-- Shoots what the player last hit while it can see it, otherwise whatever is closest.
local function turretStep(G: any, player: Player, data: any, zone: any, now: number)
	if now < (zone.nextShot or 0) then
		return
	end
	zone.nextShot = now + P.TurretEvery
	local near = {}
	for _, enemy in G.enemies do
		if (enemy.basePos - zone.pos).Magnitude <= P.TurretReach then
			table.insert(near, enemy)
		end
	end
	local function far(enemy: any): number
		return if enemy == data.kit.lastHit then 0 else (enemy.basePos - zone.pos).Magnitude
	end
	table.sort(near, function(a, b)
		return far(a) < far(b)
	end)
	for _, enemy in near do
		if not G.cast(zone.pos, enemy.basePos - zone.pos, player) then
			turretShot(G, player, zone.pos, enemy, now)
			return
		end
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
	if G.ulting(data, "antibody_storm", now) then
		split(G, player, mode, origin, dir, now)
	end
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
		G.flash(player, "held_breath")
		G.feedback(player, best)
	end
	return true
end

local function spikesOf(data: any): number
	return P.Spikes * (if data.perks.bank_shot then 2 else 1)
end

function Kit.landed(G: any, player: Player, data: any, _: any, pos: Vector3)
	if data.perks.antibody_spikes then
		G.zone("AntibodySpike", player, pos, P.SpikeReach, P.SpikeTime, spikesOf(data))
	end
end

-- Most Wanted: one species of the wave, whether it is here already or still on its way.
local function wantedStep(G: any, player: Player, data: any)
	local kinds, alive = {}, {}
	for _, enemy in G.enemies do
		alive[speciesOf(enemy.enemyId)] = true
	end
	-- The lab has no waves, so there the next one is chosen when nobody is left.
	local over = G.state.phase == "Testing" and not alive[data.kit.wanted]
	if data.kit.wantedWave ~= G.state.waveIndex or over then
		for _, id in G.state.remainingSpawns do
			alive[speciesOf(id)] = true
		end
		for species in alive do
			table.insert(kinds, species)
		end
		data.kit.wantedWave = G.state.waveIndex
		data.kit.wanted = kinds[math.random(1, #kinds)]
		G.cue(player, `MOST WANTED: {string.upper(WaveState.ENEMIES[data.kit.wanted].label)}`)
	end
	local mark = `Wanted{player.UserId}`
	for _, enemy in G.enemies do
		local wanted = speciesOf(enemy.enemyId) == data.kit.wanted
		if (enemy.model:GetAttribute(mark) == true) ~= wanted then
			enemy.model:SetAttribute(mark, wanted)
		end
	end
end

function Kit.step(G: any, player: Player, data: any, _: number, now: number)
	if data.kit.flight then
		landStrikes(G, player, data, now)
	end
	for _, enemy in if G.ulting(data, "perfect_match", now) then G.enemies else {} do
		enemy.slowUntil = math.max(enemy.slowUntil, now + 0.3)
		enemy.slowFactor = math.min(enemy.slowFactor, P.MatchSlow)
	end
	for i = #G.zones, 1, -1 do
		local zone = G.zones[i]
		if zone.owner == player and zone.name == "PlasmaTurret" then
			turretStep(G, player, data, zone, now)
		end
		if zone.owner ~= player or zone.name ~= "AntibodySpike" then
			continue
		end
		for _, enemy in G.enemies do
			if (enemy.basePos - zone.pos).Magnitude <= zone.radius + enemy.scale then
				zone.expiresAt = 0
				G.fx("chain", zone.pos, enemy.basePos, BLUE)
				G.flash(player, "antibody_spikes")
				enemy.slowUntil = math.max(enemy.slowUntil, now + P.SpikeSlow)
				enemy.slowFactor = math.min(enemy.slowFactor, CombatMath.BCELL_CLONAL_SLOW_FACTOR)
				G.hurt(enemy, P.SpikeDamage, player, now)
				break
			end
		end
	end
	if data.perks.most_wanted and #G.enemies > 0 then
		wantedStep(G, player, data)
	end
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number)
	if data.perks.most_wanted and speciesOf(enemy.enemyId) == data.kit.wanted then
		G.flash(player, "most_wanted")
		data.abilityReadyAt = math.max(now, data.abilityReadyAt - P.WantedTrim)
		G.fx("blast", enemy.basePos, 8, BLUE)
		G.sync(player, data)
	end
end

return Kit
