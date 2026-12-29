--!strict
-- What the Neutrophil's perks and mutations do. The run of Chemotaxis and the launch of Trap Jump live on the client
-- (Perks.client.luau). The "Boost" attribute multiplies speed, fire rate, reload and damage on both sides.
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CombatMath = require(Shared:WaitForChild("CombatMath"))
local P = require(Shared:WaitForChild("Tuning")).Perks

local GOLD = Color3.fromRGB(246, 232, 168)
local ORANGE = Color3.fromRGB(255, 170, 70)
local Kit = {}

-- The player's own trap nearest to the line of sight, if the line passes within `width` studs of its core.
local function aimedTrap(
	G: any,
	player: Player,
	origin: Vector3,
	dir: Vector3,
	reach: number,
	width: number
)
	local best: number?, bestOff = nil, width
	for i, trap in G.traps do
		local to = trap.pos - origin
		local along = to:Dot(dir)
		local off = (to - dir * along).Magnitude
		if trap.owner == player and along > 0 and along <= reach and off <= bestOff then
			best, bestOff = i, off
		end
	end
	return best
end

local function takeTrap(G: any, index: number): Vector3
	local trap = table.remove(G.traps, index)
	trap.part:Destroy()
	return trap.pos
end

function Kit.ability(G: any, player: Player, data: any, origin: Vector3, dir: Vector3): boolean
	local index = data.perks.recycle and aimedTrap(G, player, origin, dir, P.RecycleReach, 5)
	if not index then
		return false
	end
	G.fx("chain", takeTrap(G, index), G.rootOf(player).Position, GOLD)
	G.heal(player, CombatMath.NET_HP_COST)
	G.flash(player, "recycle")
	return true
end

-- Acid Spray: the traps it reaches eat what they hold from now on.
local function acidify(
	G: any,
	player: Player,
	mode: any,
	origin: Vector3,
	dir: Vector3,
	reach: number
)
	for _, trap in G.traps do
		local to = trap.pos - origin
		local wide = if to.Magnitude > trap.radius
			then math.asin(trap.radius / to.Magnitude)
			else math.pi
		if
			trap.owner == player
			and not trap.acid
			and to.Magnitude - trap.radius <= reach
			and math.acos(math.clamp(to.Unit:Dot(dir), -1, 1)) <= mode.cone + wide
		then
			trap.acid = true
			trap.part:SetAttribute("Acid", true)
		end
	end
end

function Kit.shot(
	G: any,
	player: Player,
	data: any,
	mode: any,
	origin: Vector3,
	dir: Vector3,
	stop: Vector3
): boolean
	local reach = (stop - origin).Magnitude + 3
	if mode.cone then
		acidify(G, player, mode, origin, dir, reach)
	end
	local index = data.perks.live_wire and aimedTrap(G, player, origin, dir, reach, P.WireCore)
	if index then
		G.blast(takeTrap(G, index), P.WireRadius, P.WireDamage, GOLD, player)
		G.flash(player, "live_wire")
	end
	return false
end

-- Firing with an empty magazine. True when the round is paid for.
function Kit.dry(G: any, player: Player, data: any): boolean
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not data.perks.blood_price or not hum or hum.Health <= 1 + P.BloodPrice then
		return false
	end
	G.heal(player, -P.BloodPrice)
	G.flash(player, "blood_price")
	return true
end

-- Everything a trap does over time to what it holds, in HP a second.
function Kit.trapHurt(_: any, _: Player, data: any, trap: any): number
	return (if data.perks.recycle then P.RecycleHurt else 0) + (if trap.acid then P.AcidHurt else 0)
end

function Kit.hit(_: any, player: Player, data: any, _: any, hit: any, enemy: any)
	local weakened = data.perks.chemotaxis and enemy.hp < enemy.maxHp / 2
	hit.damage = math.floor(
		hit.damage * (player:GetAttribute("Boost") or 1) * (if weakened then P.ChemoDamage else 1)
			+ 0.5
	)
end

function Kit.moved(G: any, player: Player, data: any, kind: string)
	local root = G.rootOf(player)
	if kind == "trapjump" and data.perks.trap_jump and root then
		for _, trap in G.traps do
			if
				trap.owner == player
				and (trap.pos - root.Position).Magnitude <= trap.radius + 15
			then
				data.kit.jumpUntil = Workspace:GetServerTimeNow() + P.TrapJumpTime
			end
		end
	end
	data.kit.checked = if kind == "slide"
		then {}
		elseif kind == "slideEnd" then nil
		else data.kit.checked
end

local function lowOnHealth(player: Player): boolean
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return not hum or hum.Health <= hum.MaxHealth * P.WindLow
end

-- How much of the life drain applies. What Second Wind adds never takes the last of your health.
function Kit.drain(G: any, player: Player, data: any, now: number): number
	if G.ulting(data, "overdrive", now) then
		return 0
	end
	return 1 + (if lowOnHealth(player) then 0 else (data.kit.wind or 0) * P.WindDrain)
end

-- Second Wind falls quickly without kills, or without the health to pay for it.
local function windStep(player: Player, data: any, now: number)
	local wind = data.kit.wind or 0
	if not data.owned.second_wind then
		wind = 0
	elseif
		wind > 0
		and now >= (data.kit.windFadeAt or 0)
		and (now > data.kit.windUntil or lowOnHealth(player))
	then
		wind -= math.ceil(wind * P.WindLoss)
		data.kit.windFadeAt = now + P.WindFade
	end
	data.kit.wind = wind
	local jumping = now < (data.kit.jumpUntil or 0)
	local boost = (1 + wind * P.WindBoost) * (if jumping then P.TrapJumpBoost else 1)
	player:SetAttribute("Boost", math.round(boost * 100) / 100)
end

-- Overdrive: it hurts, but it cannot kill.
function Kit.guard(G: any, player: Player, data: any, amount: number, now: number): boolean
	if not G.ulting(data, "overdrive", now) then
		return false
	end
	G.heal(player, -amount)
	return true
end

-- A small cell that hunts by itself and is gone after `bites`.
local function release(G: any, player: Player, pos: Vector3, seconds: number, bites: number)
	local zone = G.zone("HunterCell", player, pos, 1, seconds, 24)
	zone.part:Destroy()
	zone.part = G.glob("HunterCell", 1.8, ORANGE)
	zone.part.Position = pos
	zone.part.Parent = G.folder()
	zone.bites, zone.restUntil = bites, 0
end

function Kit.ultimate(G: any, player: Player, data: any, _: Vector3, _: Vector3, now: number)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local cost = if hum then hum.MaxHealth * P.BloodCost else math.huge
	if not hum or hum.Health <= cost then
		G.cue(player, "NOT ENOUGH HEALTH")
		return nil
	end
	G.heal(player, -cost)
	local at = G.rootOf(player).Position
	if data.ultimate == "great_net" then
		local organ = G.state.phase == "Wave" and G.organ()
		local middle = if organ then organ.Position - Vector3.new(0, 9, 0) else at
		G.zone("GreatNet", player, middle, P.NetRadius, P.NetTime, 1)
		return P.BloodWait, P.NetTime
	elseif data.ultimate == "swarm_call" then
		for i = 1, P.SwarmCells do
			local around = CFrame.Angles(0, i / P.SwarmCells * math.pi * 2, 0)
				* Vector3.new(5, 4, 0)
			release(G, player, at + around, P.SwarmTime, math.huge)
		end
		return P.BloodWait, P.SwarmTime
	end
	G.putBack(player, data, math.huge)
	data.bloodlustUntil = now + P.OverTime
	data.kit.overEnds = now + P.OverMost
	return P.BloodWait, P.OverTime
end

-- Great Net: a low web. Whatever swims over it sticks, however high.
local function holdNet(G: any, player: Player, now: number)
	for _, zone in G.zones do
		if zone.owner ~= player or zone.name ~= "GreatNet" then
			continue
		end
		for _, enemy in G.enemies do
			local off = enemy.basePos - zone.pos
			if Vector3.new(off.X, 0, off.Z).Magnitude <= zone.radius then
				enemy.rootUntil = math.max(enemy.rootUntil, now + 0.3)
				enemy.trapStunnedBy = player
			end
		end
	end
end

local function hunt(G: any, player: Player, dt: number, now: number)
	for _, cell in table.clone(G.zones) do
		if cell.owner ~= player or cell.name ~= "HunterCell" then
			continue
		end
		local target, nearest = nil, math.huge
		for _, enemy in G.enemies do
			local away = (enemy.basePos - cell.pos).Magnitude
			if away < nearest then
				target, nearest = enemy, away
			end
		end
		local step = P.CellSpeed * dt
		if now < cell.restUntil then
			cell.pos += Vector3.yAxis * step * 0.2 -- draws back for the next bite
		elseif target and nearest <= step + target.scale then
			G.fx("blast", target.basePos, 4, ORANGE)
			cell.bites -= 1
			cell.restUntil = now + P.SwarmRest
			cell.expiresAt = if cell.bites <= 0 then 0 else cell.expiresAt
			G.hurt(target, P.CellDamage, player, now)
		elseif target then
			cell.pos += (target.basePos - cell.pos).Unit * step
		end
		cell.part.Position = cell.pos
	end
end

function Kit.step(G: any, player: Player, data: any, dt: number, now: number)
	local root = G.rootOf(player)
	if not root then
		return
	end
	windStep(player, data, now)
	local checked = data.kit.checked
	if checked and data.perks.body_check then
		for _, enemy in table.clone(G.enemies) do
			if
				not checked[enemy.model]
				and (enemy.basePos - root.Position).Magnitude <= P.CheckReach + enemy.scale
			then
				checked[enemy.model] = true
				G.fx("impact", enemy.basePos, ORANGE, true)
				G.hurt(enemy, P.CheckDamage, player, now)
				G.putBack(player, data, P.CheckRounds)
				G.flash(player, "body_check")
				G.feedback(player, "hit")
			end
		end
	end
	holdNet(G, player, now)
	hunt(G, player, dt, now)
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number, weak: boolean?)
	if data.owned.second_wind then
		data.kit.wind = (data.kit.wind or 0) + 1
		data.kit.windUntil = now + P.WindHold
	end
	if weak and data.owned.swarm_signal then
		release(G, player, enemy.basePos, P.CellTime, 1)
		G.flash(player, "swarm_signal")
	end
	if G.ulting(data, "overdrive", now) then
		data.ultUntil = math.min(data.kit.overEnds, data.ultUntil + P.OverKill)
		data.bloodlustUntil = math.max(data.bloodlustUntil, data.ultUntil)
		G.sync(player, data)
	end
end

return Kit
