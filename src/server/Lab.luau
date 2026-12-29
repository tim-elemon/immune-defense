--!strict
-- The testing lab's rules: what the lab menu (LabMenu.client.luau) may ask for, and the switches that bend the game.
-- Everybody in the lab shares the switches; they are attributes on Workspace so that each menu shows them.
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local Objectives = require(Shared:WaitForChild("Objectives"))
local L = require(Shared:WaitForChild("Tuning")).Lab
local WaveState = require(Shared:WaitForChild("WaveState"))
local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local ObjectiveRules = require(script.Parent:WaitForChild("ObjectiveRules"))

local Lab = {
	LabAlive = false, -- enemies move and attack
	LabUndying = false, -- enemies heal back to full instead of dying
	LabFast = false, -- abilities and ultimates are ready again at once
}

local world: any
local COLUMNS = { 0, -1, 1, -2, 2 } -- the middle first

-- The next free place in front of the players: rows of five, further and further away, on
-- top of low mounds and never in a wall.
local function freeSpot(G: any, front: CFrame): Vector3
	local center = world.labCenter
	for i = 0, 59 do
		local row, column = i // #COLUMNS, COLUMNS[i % #COLUMNS + 1]
		local flat = front * CFrame.new(column * L.Gap, 0, -L.Ahead - row * L.Gap)
		local spot = Vector3.new(flat.X, center.Y + 6.5, flat.Z)
		if (spot - center).Magnitude > world.labRadius - 12 then
			continue
		end
		local taken = false
		for _, obs in world.obstacles do
			if Vector2.new(spot.X - obs.pos.X, spot.Z - obs.pos.Z).Magnitude < obs.radius + 5 then
				spot = Vector3.new(spot.X, math.max(spot.Y, obs.topY + 6), spot.Z)
				taken = taken or obs.topY > center.Y + 25
			end
		end
		for _, enemy in G.enemies do
			local away = enemy.basePos - spot
			taken = taken or Vector2.new(away.X, away.Z).Magnitude < L.Gap * 0.7
		end
		if not taken then
			return spot
		end
	end
	return ArenaBuilder.sampleSpawn(world.spawnPoints, {})
end

local function add(G: any, player: Player?, ids: { string }, real: boolean)
	local root = player and G.rootOf(player)
	local at = if root then root.CFrame else CFrame.lookAt(world.spawnPos, world.labCenter)
	local look = Vector3.new(at.LookVector.X, 0, at.LookVector.Z)
	local front = CFrame.lookAt(
		at.Position,
		at.Position + (if look.Magnitude > 0.1 then look else -Vector3.zAxis)
	)
	for _, id in ids do
		if #G.enemies >= L.Most then
			if player then
				G.cue(player, `NO ROOM FOR MORE THAN {L.Most}`)
			end
			return
		end
		local spot = if Lab.LabAlive
			then ArenaBuilder.sampleSpawn(world.spawnPoints, { at.Position })
			else freeSpot(G, front)
		G.spawn(id, spot, true, real)
	end
end

local act: { [string]: (any, Player, any, ...any) -> () } = {}

function act.class(G, player, data, classId)
	if typeof(classId) == "string" then
		G.setClass(player, classId)
		table.clear(data.owned)
		G.showOwned(player, data)
	end
end

function act.card(G, player, data, id)
	if typeof(id) == "string" and Adaptations.getById(id) then
		data.owned[id] = if data.owned[id] then nil else true
		G.showOwned(player, data)
	end
end

function act.noCards(G, player, data)
	table.clear(data.owned)
	G.showOwned(player, data)
end

-- `count` enemies in all, taken in turn from the chosen species.
function act.spawn(G, player, _, species, count)
	if typeof(species) ~= "table" or not table.find(L.Amounts, count) then
		return
	end
	local known = {}
	for id in WaveState.ENEMIES do
		if table.find(species, id) then
			table.insert(known, id)
		end
	end
	table.sort(known)
	local ids = {}
	for i = 1, if #known > 0 then count else 0 do
		ids[i] = known[(i - 1) % #known + 1]
	end
	G.state.level = Difficulty.of("heart")
	add(G, player, ids, false)
end

-- The first enemies of a real wave, as strong as they are there.
function act.wave(G, player, _, stageId, difficulty, number)
	if
		typeof(stageId) ~= "string"
		or typeof(difficulty) ~= "string"
		or typeof(number) ~= "number"
	then
		return
	end
	local wave = WaveState.wavesFor(stageId)[number]
	if wave then
		G.state.level = Difficulty.of(stageId, difficulty)
		add(G, player, WaveState.lineUp(wave, WaveState.crowd(1, G.state.level)), true)
	end
end

function act.clear(G)
	for _, enemy in G.enemies do
		enemy.model:Destroy()
	end
	table.clear(G.enemies)
end

-- An objective as it is in a match. Without a known id it only ends the running one.
function act.objective(G, _, _, id)
	act.clear(G)
	if typeof(id) == "string" and Objectives.getById(id) then
		G.state.level = Difficulty.of("heart")
		ObjectiveRules.start(G, Workspace:GetServerTimeNow(), id)
	else
		ObjectiveRules.clear(G)
	end
end

function act.switch(_, _, _, name, on)
	if typeof(name) == "string" and typeof(Lab[name]) == "boolean" and typeof(on) == "boolean" then
		Lab[name] = on
		Workspace:SetAttribute(name, on)
	end
end

function Lab.open(G: any, built: any)
	world = built
	add(G, nil, { "EColi", "Staphylococcus", "Streptococcus" }, false)
end

function Lab.request(G: any, player: Player, action: any, ...: any)
	local data = G.playerData[player]
	if world and data and typeof(action) == "string" and act[action] then
		act[action](G, player, data, ...)
	end
end

-- True if this enemy would have died but may not: it starts over with full health.
function Lab.spares(enemy: any): boolean
	if enemy.hp > 0 or not enemy.isDummy or not Lab.LabUndying then
		return false
	end
	enemy.hp = enemy.maxHp
	return true
end

-- Keeps everybody ready when there are no cooldowns.
function Lab.step(G: any, now: number)
	for player, data in if Lab.LabFast then G.playerData else {} do
		if data.abilityReadyAt > now or data.ultReadyAt > now then
			data.abilityReadyAt, data.ultReadyAt = 0, 0
			G.sync(player, data)
		end
	end
end

return Lab
