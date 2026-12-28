--!strict
-- What the Neutrophil's perks and mutations do. Chemotaxis and Trap Jump live on the client (Perks.client.luau).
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
	return true
end

function Kit.shot(
	G: any,
	player: Player,
	data: any,
	_: any,
	origin: Vector3,
	dir: Vector3,
	stop: Vector3
): boolean
	local reach = (stop - origin).Magnitude + 3
	local index = data.perks.live_wire and aimedTrap(G, player, origin, dir, reach, P.WireCore)
	if index then
		G.blast(takeTrap(G, index), P.WireRadius, P.WireDamage, GOLD, player)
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
	return true
end

function Kit.moved(_: any, _: Player, data: any, kind: string)
	data.kit.checked = if kind == "slide"
		then {}
		elseif kind == "slideEnd" then nil
		else data.kit.checked
end

-- How much of the life drain applies.
function Kit.drain(G: any, player: Player, data: any): number
	local root = G.rootOf(player)
	if not data.owned.second_wind or not root then
		return 1
	end
	local near = 0
	for _, enemy in G.enemies do
		near += if (enemy.basePos - root.Position).Magnitude <= P.WindReach then 1 else 0
	end
	return if near >= P.WindEnemies then 0 else 1
end

local function release(G: any, player: Player, data: any, pos: Vector3, now: number)
	local part = G.glob("HunterCell", 1.8, ORANGE)
	part.Position = pos
	part.Parent = G.folder()
	data.kit.cells = data.kit.cells or {}
	table.insert(data.kit.cells, { part = part, pos = pos, diesAt = now + P.CellTime })
end

function Kit.step(G: any, player: Player, data: any, dt: number, now: number)
	local root = G.rootOf(player)
	if not root then
		return
	end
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
				G.feedback(player, "hit")
			end
		end
	end
	local cells = data.kit.cells or {}
	for i = #cells, 1, -1 do
		local cell = cells[i]
		local target, nearest = nil, math.huge
		for _, enemy in G.enemies do
			local away = (enemy.basePos - cell.pos).Magnitude
			if away < nearest then
				target, nearest = enemy, away
			end
		end
		local step = P.CellSpeed * dt
		if target and nearest <= step + target.scale then
			G.fx("blast", target.basePos, 4, ORANGE)
			G.hurt(target, P.CellDamage, player, now)
			cell.diesAt = 0
		elseif target then
			cell.pos += (target.basePos - cell.pos).Unit * step
			cell.part.Position = cell.pos
		end
		if now >= cell.diesAt or not cell.part.Parent then
			cell.part:Destroy()
			table.remove(cells, i)
		end
	end
end

function Kit.kill(G: any, player: Player, data: any, enemy: any, now: number, weak: boolean?)
	if weak and data.owned.swarm_signal then
		release(G, player, data, enemy.basePos, now)
	end
end

return Kit
