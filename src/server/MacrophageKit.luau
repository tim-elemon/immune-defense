--!strict
-- What the Macrophage's perks and mutations do. GameServer calls these by name (see `call` there); `G` is its toolbox.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared:WaitForChild("Tuning")).Perks
local WaveState = require(Shared:WaitForChild("WaveState"))

local GOLD = Color3.fromRGB(246, 226, 150)
local CYAN = Color3.fromRGB(92, 212, 232)
local Kit = {}

local function setGiant(player: Player, data: any, stacks: number)
	local grown = stacks - (data.kit.giant or 0)
	data.kit.giant = stacks
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if character and hum then
		character:ScaleTo(1 + stacks * P.GiantGrowth)
		hum.MaxHealth += grown * P.GiantHealth
		hum.Health = math.min(hum.MaxHealth, hum.Health + math.max(0, grown) * P.GiantHealth)
	end
end

-- Another class or perk: back to the usual size.
function Kit.reset(_: any, player: Player, data: any)
	if data.kit.giant then
		setGiant(player, data, 0)
	end
end

-- Studs further than usual that enemies notice this player.
function Kit.aggro(_: any, _: Player, data: any): number
	return (data.kit.giant or 0) * P.GiantAggro
end

-- Feverish enemies stay slow and burn for as long as it lasts.
local function fever(G: any, player: Player, dt: number, now: number)
	for _, enemy in table.clone(G.enemies) do
		enemy.slowUntil = math.max(enemy.slowUntil, now + 0.3)
		enemy.slowFactor = math.min(enemy.slowFactor, P.FeverSlow)
		enemy.burnStacks = math.max(enemy.burnStacks, 1)
		enemy.burnUntil = math.max(enemy.burnUntil, now + 0.3)
		enemy.burnBy = player
		G.hurt(enemy, P.FeverBurn * dt, player, now)
	end
end

function Kit.ultimate(G: any, player: Player, data: any, _: Vector3, _: Vector3, now: number)
	if data.ultimate == "fever" then
		return P.FeverWait, P.FeverTime
	elseif data.ultimate == "regenerate" then
		WaveState.healOrgan(G.state, G.state.organMaxHp * P.RegenOrgan)
		for ally, allyData in G.playerData do
			allyData.respawnAt = if allyData.isDead then now else 0
			G.heal(ally, math.huge)
		end
		return P.RegenWait
	end
	local at = G.rootOf(player).Position
	local near = {}
	for _, enemy in G.enemies do
		if (enemy.basePos - at).Magnitude <= P.SwallowReach then
			table.insert(near, enemy)
		end
	end
	if #near == 0 then
		G.cue(player, "NOBODY IN REACH")
		return nil
	end
	table.sort(near, function(a, b)
		return (a.basePos - at).Magnitude < (b.basePos - at).Magnitude
	end)
	data.kit.belly = math.min(#near, P.SwallowMost)
	for i = 1, data.kit.belly do
		G.fx("chain", near[i].basePos, at, GOLD)
		G.hurt(near[i], near[i].hp, player, now)
	end
	G.cue(player, `ATE {data.kit.belly} · PRESS AGAIN TO SPIT`)
	return P.SwallowWait
end

-- The ultimate's key while it recovers. Swallow: everything eaten comes back out.
function Kit.recast(G: any, player: Player, data: any, origin: Vector3, dir: Vector3): boolean
	local belly = data.kit.belly
	if not belly then
		return false
	end
	data.kit.belly = nil
	G.throw(
		player,
		"MortarGlob",
		GOLD,
		4,
		origin + dir * 3,
		dir * 160,
		40,
		4,
		function(pos: Vector3)
			G.blast(pos, P.SwallowRadius, belly * P.SwallowDamage, GOLD, player)
		end
	)
	return true
end

function Kit.step(G: any, player: Player, data: any, dt: number, now: number)
	local root = G.rootOf(player)
	if not root then
		return
	end
	if data.perks.engulf then
		for _, enemy in table.clone(G.enemies) do
			local to = root.Position - enemy.basePos
			if
				enemy.hp > enemy.maxHp * P.EngulfBelow
				or to.Magnitude > P.EngulfPull + enemy.scale
			then
				continue
			end
			local pull = P.EngulfSpeed * dt
			if to.Magnitude - pull > P.EngulfReach + enemy.scale * 1.5 then
				enemy.basePos += to.Unit * pull
				continue
			end
			G.fx("engulf", player, enemy.basePos, enemy.color)
			G.hurt(enemy, enemy.hp, player, now)
			G.heal(player, P.EngulfHeal)
			G.flash(player, "engulf")
			G.feedback(player, "kill")
			G.cue(player, `EATEN  +{P.EngulfHeal}`)
		end
	end
	if G.ulting(data, "fever", now) then
		fever(G, player, dt, now)
	end
	for _, zone in G.zones do
		if zone.owner ~= player then
			continue
		end
		for ally, allyData in G.playerData do
			local at = G.rootOf(ally)
			if not at or allyData.isDead or (at.Position - zone.pos).Magnitude > zone.radius then
				continue
			end
			if zone.name == "TissueGraft" then
				G.heal(ally, P.GraftHeal * dt)
			elseif zone.name == "LigandBeacon" and allyData.rallyUntil < now + 1 then
				allyData.rallyUntil = now + 1.5
				G.sync(ally, allyData)
			end
		end
	end

	local stacks = data.kit.giant or 0
	if stacks > 0 and (not data.owned.giant_cell or now > data.kit.shrinkAt) then
		data.kit.shrinkAt = now + P.GiantFade
		setGiant(player, data, if data.owned.giant_cell then stacks - 1 else 0)
	end
end

function Kit.switched(_: any, _: Player, data: any)
	data.kit.fresh = data.perks.combo_chamber
end

function Kit.fire(G: any, player: Player, data: any, mode: any)
	if mode.id == "Cytokine" then
		data.kit.echo = (data.kit.echo or 0) + 1
	end
	if data.kit.fresh then
		G.flash(player, "combo_chamber")
	end
	data.kit.combo, data.kit.fresh = data.kit.fresh, false
end

function Kit.hit(_: any, _: Player, data: any, _: any, hit: any)
	local combo = if data.kit.combo then P.ComboTimes else 1
	hit.damage = math.floor(hit.damage * combo * (1 + (data.kit.giant or 0) * P.GiantDamage) + 0.5)
	hit.heal *= combo
	hit.slowDuration *= combo
end

function Kit.landed(G: any, player: Player, data: any, mode: any, pos: Vector3)
	if mode.id ~= "Repair" or not data.perks.tissue_graft then
		return
	end
	for _, zone in G.zones do
		if zone.owner == player and (zone.pos - pos).Magnitude < zone.radius then
			return -- one is here already
		end
	end
	G.zone("TissueGraft", player, pos, P.GraftRadius, P.GraftTime, P.Grafts)
	G.flash(player, "tissue_graft")
end

-- Rallying Ligands. True when the beacon takes its place.
function Kit.rally(G: any, player: Player, data: any): boolean
	if data.perks.ligand_beacon then
		local root = G.rootOf(player)
		local above = root.Position + Vector3.new(0, 9, 0) -- out of everybody's face
		G.zone("LigandBeacon", player, above, P.BeaconRadius, P.BeaconTime, 1)
	end
	return data.perks.ligand_beacon == true
end

-- An enemy bolt near the player. True when the shield eats it.
function Kit.bolt(G: any, player: Player, data: any, pos: Vector3): boolean
	local root = G.rootOf(player)
	local to = pos - root.Position
	if
		not data.perks.opsonin_shield
		or not data.aimSince
		or data.ammoMode ~= "Repair"
		or to.Magnitude > P.ShieldReach
		or to.Unit:Dot(root.CFrame.LookVector) < P.ShieldView
	then
		return false
	end
	G.fx("impact", pos, GOLD, true)
	G.putBack(player, data, P.ShieldRounds)
	G.flash(player, "opsonin_shield")
	return true
end

local function storm(G: any, player: Player, data: any, now: number)
	data.kit.storm = (data.kit.storm or 0) + 1
	if data.kit.storm >= P.StormKills then
		data.kit.storm = 0
		G.flash(player, "cytokine_storm")
		G.cue(player, "CYTOKINE STORM")
		G.fx("blast", G.rootOf(player).Position, 60, CYAN)
		for _, enemy in G.enemies do
			enemy.rootUntil = math.max(enemy.rootUntil, now + P.StormFreeze)
		end
	end
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number)
	if data.owned.cytokine_storm and enemy.slowUntil > now and G.rootOf(player) then
		storm(G, player, data, now)
	end
	if data.owned.giant_cell then
		data.kit.shrinkAt = now + P.GiantFade
		if (data.kit.giant or 0) < P.GiantMost then
			setGiant(player, data, (data.kit.giant or 0) + 1)
		end
	end
end

return Kit
