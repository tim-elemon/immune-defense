--!strict
-- The objectives: one task that runs beside a wave and decides whether it brings adaptations. Each entry in `rules`
-- sets its things up in `start`, and its `step` says true when it is won and false when it is lost.
-- What the players see of it comes from attributes on Workspace and from parts tagged "ObjectiveMark"
-- (src/client/Objective.client.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Flesh = require(Shared:WaitForChild("Flesh"))
local Objectives = require(Shared:WaitForChild("Objectives"))
local OrganMotion = require(Shared:WaitForChild("OrganMotion"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local T = Tuning.Objectives
local WaveState = require(Shared:WaitForChild("WaveState"))

-- A place in the arena. Walls and ceiling move piece by piece, each by the motion at its own middle, so a place there
-- is kept as it is at rest, with the piece it is on. The mounds of the floor overlap and take turns in being on top, so
-- a place on the ground looks up its height again and again. With neither, it stands still. Up is away from the surface.
type Spot = { home: CFrame, ground: boolean?, kind: OrganMotion.Kind?, middle: Vector3? }
type Thing = { part: BasePart, spot: Spot, offset: CFrame } -- the offset of the part from its foot
type Run = {
	def: Objectives.Def,
	endsAt: number,
	folder: Folder,
	things: { Thing },
	refillAt: number,
	roster: { string },
	task: string,
	[string]: any, -- whatever the objective wants to remember
}
type Rule = {
	time: number,
	lateIsWon: boolean?, -- it was about lasting that long
	start: (any, Run, number) -> (),
	step: (any, Run, number, number) -> boolean?,
}

local Rules = {
	front = nil :: { part: BasePart, radius: number }?, -- a second place for enemies to attack
}
local rules: { [string]: Rule } = {}
local run: Run? = nil
local upcoming: Objectives.Def? = nil
local used: { [string]: boolean } = {}

-- For this squad and this bed.
local function amount(G: any, alone: number, perExtra: number): number
	local bed = math.sqrt(G.state.level.count)
	return math.max(1, math.round((alone + perExtra * (G.state.squadSize - 1)) * bed))
end

-- The meshes of a prop in Assets.ObjectiveProps; the first one carries the others.
local PROPS = {
	node = { "node_body", "node_cord" },
	wound = { "wound_lips", "wound_blood" },
	artery = { "artery_wall", "artery_blood" },
	red_cell = { "red_cell" },
}
local function build(G: any, name: string, scale: number, solid: boolean): (BasePart, CFrame)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("ObjectiveProps")
	local main: BasePart?, offset = nil, CFrame.new()
	for _, partName in PROPS[name] do
		local template = props and props:FindFirstChild(partName) :: BasePart?
		if not template then
			continue
		end
		local part = template:Clone()
		local own = CFrame.new(template.Position * scale) * template.CFrame.Rotation
		part.Size = template.Size * scale
		part.CanCollide, part.CanQuery, part.CanTouch = solid, solid, false
		if main then
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1 = main, part
			weld.C0 = offset:ToObjectSpace(own)
			weld.Parent = part
			part.Massless, part.Anchored = true, false
			part.Parent = main
		else
			main, offset, part.Anchored = part, own, true
		end
	end
	return main or G.glob(name, scale * 2, Color3.fromRGB(220, 60, 70)), offset
end

local function place(G: any, r: Run, name: string, scale: number, solid: boolean, spot: Spot): Thing
	local part, offset = build(G, name, scale, solid)
	local thing = { part = part, spot = spot, offset = offset }
	part.CFrame = spot.home * offset
	part.Parent = r.folder
	table.insert(r.things, thing)
	return thing
end

local function remove(r: Run, thing: Thing)
	thing.part:Destroy()
	table.remove(r.things, table.find(r.things, thing))
end

local function mark(part: BasePart, label: string, when: string?)
	part:SetAttribute("Label", label)
	part:SetAttribute("When", when) -- "carrying" or "free": who sees it
	part:AddTag("ObjectiveMark")
end

-- Something to use with E, or the button on a phone.
local function usable(
	G: any,
	part: BasePart,
	text: string,
	hold: number,
	reach: number,
	act: (Player) -> ()
)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = text
	prompt.HoldDuration = hold
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
	prompt.MaxActivationDistance = reach
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Triggered:Connect(function(player)
		local data, root = G.playerData[player], G.rootOf(player)
		if
			part.Parent
			and data
			and not data.isDead
			and root
			and (root.Position - part.Position).Magnitude <= reach + 10
		then
			act(player)
		end
	end)
	prompt.Parent = part
end

local FLAT = Vector3.new(1, 0, 1)
local function lift(G: any, spot: Spot, now: number): Vector3
	if spot.ground then
		return Vector3.yAxis * (G.floor(spot.home.X, spot.home.Z) - spot.home.Y)
	end
	return if spot.kind and spot.middle
		then Flesh.shift(G.state.stageId, spot.kind, spot.middle, now)
		else Vector3.zero
end

local function floorAt(G: any, x: number, z: number): Spot
	return { home = CFrame.new(x, G.floor(x, z), z), ground = true }
end

-- The first surface on this way.
local function surface(G: any, from: Vector3, ray: Vector3, now: number): Spot?
	local pos, normal, part = G.surface(from, ray)
	if not pos then
		return nil
	end
	if normal.Y > 0.6 and part:GetAttribute("FleshKind") == "floor" then
		return floorAt(G, pos.X, pos.Z)
	end
	local rest = part:GetAttribute("Home") :: CFrame?
	local spot: Spot = {
		home = CFrame.identity,
		kind = part:GetAttribute("FleshKind"),
		middle = if rest then rest.Position else nil,
	}
	local home = pos - lift(G, spot, now)
	local side = if math.abs(normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	spot.home = CFrame.lookAt(home, home + normal, side) * CFrame.Angles(-math.pi / 2, 0, 0)
	return spot
end

-- A free place on the floor, `low` to `high` studs from the organ and `gap` from everything in `others`.
local function ground(G: any, others: { Spot }, low: number, high: number, gap: number): Spot
	local at = Vector3.zero
	for _ = 1, 80 do
		local angle, out = math.random() * math.pi * 2, low + math.random() * (high - low)
		at = Vector3.new(math.cos(angle) * out, 0, math.sin(angle) * out)
		local free = true
		for _, obs in G.world.obstacles do
			free = free and ((obs.pos - at) * FLAT).Magnitude > obs.radius + 9
		end
		for _, sp in G.world.spawnPoints do
			free = free and (sp.kind ~= "floor" or ((sp.pos - at) * FLAT).Magnitude > 34)
		end
		for _, other in others do
			free = free and ((other.home.Position - at) * FLAT).Magnitude > gap
		end
		if free then
			break
		end
	end
	local spot = floorAt(G, at.X, at.Z)
	table.insert(others, spot)
	return spot
end

----------------------------------------------------------------------------------------------------------------------
-- Second Front: a lymph node that half of the enemies go for.
rules.second_front = {
	time = T.FrontTime,
	lateIsWon = true,
	start = function(G, r, now)
		local node = place(G, r, "node", 5.2, true, ground(G, {}, 75, 115, 0))
		mark(node.part, "LYMPH NODE")
		r.full = (T.FrontHealth + T.FrontHealthPerExtra * (G.state.squadSize - 1))
			* G.state.level.harm
		r.left = r.full
		Rules.front = { part = node.part, radius = 12 }
	end,
	step = function(_, r)
		local share = math.max(0, r.left / r.full)
		r.things[1].part:SetAttribute("Health", share)
		r.task = `Lymph node {math.ceil(share * 100)}%`
		return if r.left <= 0 then false else nil
	end,
}
-- An enemy has reached the lymph node.
function Rules.hitFront(G: any, harm: number)
	if run and Rules.front then
		run.left -= harm
		G.fx("impact", Rules.front.part.Position, Color3.fromRGB(150, 240, 150), true)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Hemorrhage: wounds in floor, walls and ceiling that bleed until they are closed.
local WHERE = { "floor", "wall", "ceiling", "wall" }
local function close(G: any, r: Run, wound: any)
	if table.find(r.things, wound) then
		G.fx("blast", wound.part.Position, 6, Color3.fromRGB(255, 120, 110))
		G.fx("soundAt", "wound_closed", wound.part.Position)
		remove(r, wound)
	end
end
rules.hemorrhage = {
	time = T.WoundTime,
	start = function(G, r, now)
		-- Nobody can reach the ceiling with a shotgun, so it only bleeds if somebody shoots far enough.
		local far = false
		for _, data in G.playerData do
			local mode = G.modeOf(data)
			far = far or (mode ~= nil and mode.range >= 150)
		end
		r.all = amount(G, T.Wounds, T.WoundsPerExtra)
		local spots = {}
		for i = 1, r.all do
			local side = WHERE[(i - 1) % #WHERE + 1]
			local spot = ground(G, spots, 45, 130, 30)
			local from = spot.home.Position + Vector3.yAxis * math.random(10, 18)
			if side == "ceiling" and far then
				spot = surface(G, from, Vector3.yAxis * 200, now) or spot
			elseif side ~= "floor" then
				spot = surface(G, from, (from * FLAT).Unit * 420, now) or spot
			end
			local wound: any = place(G, r, "wound", 5, false, spot)
			wound.shut = 0
			mark(wound.part, "WOUND")
			usable(G, wound.part, "CLOSE THE WOUND", T.WoundHold, 16, function()
				close(G, r, wound)
			end)
		end
	end,
	step = function(G, r, dt)
		local open = #r.things
		WaveState.damageOrgan(
			G.state,
			open * T.WoundBleed * G.state.level.harm * dt,
			if open > 0 then "Hemorrhage" else nil
		)
		r.task = `{r.all - open} of {r.all} wounds closed`
		return if open == 0 then true else nil
	end,
}
-- Every shot, whatever the gun: a wound near its path heals a little. Repair does it best.
function Rules.shot(G: any, mode: any, from: Vector3, dir: Vector3, reach: number): boolean
	if not run or run.def.id ~= "hemorrhage" then
		return false
	end
	for _, wound in table.clone(run.things) :: { any } do
		local to = wound.part.Position - from
		local along = math.clamp(to:Dot(dir), 0, reach + 5)
		if (to - dir * along).Magnitude <= 5.5 then
			wound.shut += if mode.id == "Repair"
				then T.WoundRepair
				else mode.damage * (mode.pellets or 1) / T.WoundShut
			wound.part:SetAttribute("Health", math.max(0, 1 - wound.shut))
			G.fx("impact", wound.part.Position, Color3.fromRGB(255, 120, 110), false)
			if wound.shut >= 1 then
				close(G, run :: Run, wound)
			end
			return true
		end
	end
	return false
end

----------------------------------------------------------------------------------------------------------------------
-- Oxygen Run: red blood cells to carry from the arteries to the organ.
local letGo: (any, Run, Player, boolean) -> ()
local function take(G: any, r: Run, player: Player): boolean
	local root = G.rootOf(player)
	if r.carried[player] or not root then
		return false
	end
	local cell = build(G, "red_cell", 1.35, false)
	cell.Anchored, cell.Massless = false, true
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = root, cell
	weld.C0 = CFrame.new(-2.6, -0.3, -3.6) * CFrame.Angles(1.1, 0, 0.35)
	weld.Parent = cell
	cell.Parent = r.folder
	r.carried[player] = cell
	player:SetAttribute("Carrying", true)
	G.fx("soundAt", "cell_taken", root.Position)
	return true
end
function letGo(G, r, player, drop)
	local cell, root = r.carried[player], G.rootOf(player)
	if not cell then
		return
	end
	r.carried[player] = nil
	cell:Destroy()
	player:SetAttribute("Carrying", nil)
	if drop and root then
		local below = surface(G, root.Position, Vector3.yAxis * -150, Workspace:GetServerTimeNow())
		local spot: Spot = below or { home = CFrame.new(root.Position) }
		local loose = place(G, r, "red_cell", 1.6, false, spot)
		loose.offset = CFrame.new(0, 1.5, 0) * loose.offset
		mark(loose.part, "RED CELL", "free")
		usable(G, loose.part, "PICK UP", 0.15, 12, function(by)
			if take(G, r, by) then
				remove(r, loose)
			end
		end)
		G.fx("soundAt", "cell_dropped", root.Position)
	end
end
rules.oxygen_run = {
	time = T.CellTime,
	start = function(G, r, now)
		r.carried, r.brought, r.all = {}, 0, amount(G, T.Cells, T.CellsPerExtra)
		local spots = {}
		for _ = 1, T.Arteries do
			local artery = place(G, r, "artery", 4.4, true, ground(G, spots, 95, 145, 90))
			mark(artery.part, "ARTERY", "free")
			usable(G, artery.part, "TAKE A RED CELL", 0.25, 15, function(player)
				take(G, r, player)
			end)
		end
		mark(G.organ(), "BRING IT HERE", "carrying")
	end,
	step = function(G, r)
		for player in r.carried do
			local data, root = G.playerData[player], G.rootOf(player)
			if not data or data.isDead or not root then
				letGo(G, r, player, data ~= nil)
			elseif (root.Position - G.organ().Position).Magnitude <= T.CellReach then
				letGo(G, r, player, false)
				r.brought += 1
				G.fx("blast", G.organ().Position, 9, Color3.fromRGB(255, 90, 100))
				G.fx("sound", "cell_given")
			end
		end
		r.task = `{r.brought} of {r.all} red cells delivered`
		return if r.brought >= r.all then true else nil
	end,
}
-- A hard hit knocks it out of your hands.
function Rules.hurt(G: any, player: Player, harm: number)
	if run and run.carried and harm >= T.CellDrop then
		letGo(G, run, player, true)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Tumor: cells that sit still and divide. When the last one dies it comes back elsewhere, so that one volley cannot end
-- it. Only the cells it seeds are worth DNA, not the ones they divide into.
local SIT = Vector3.yAxis * 3.2 -- of their middle above the ground
local function grow(G: any, spot: Spot, worth: number, now: number)
	local cell = G.extra("TumorCell", spot.home.Position + lift(G, spot, now) + SIT, worth)
	cell.home = spot
	mark(cell.primary, "") -- so many that names would hide everything
	cell.divideAt = now + T.Divide * (0.8 + 0.4 * math.random())
end
local function seed(G: any, r: Run, now: number)
	for _ = 1, amount(G, T.Seeds, T.SeedsPerExtra) + r.spread * T.SpreadMore do
		grow(G, ground(G, r.spots, 70, 135, 45), 1, now)
	end
end
rules.tumor = {
	time = T.TumorTime,
	start = function(G, r, now)
		r.most = math.min(T.TumorCap, amount(G, T.TumorMost, T.TumorMostPerExtra))
		r.spots, r.spread = {}, 0
		seed(G, r, now)
	end,
	step = function(G, r, _, now)
		local cells = {}
		for _, enemy in G.enemies do
			if enemy.enemyId == "TumorCell" then
				table.insert(cells, enemy)
			end
		end
		local count = #cells
		for _, cell in cells do
			if cell.hookHeld or cell.dragTo then
				cell.home = nil
				continue
			end
			if not cell.home then -- it was pulled away and takes root where it is now
				local x, z = cell.basePos.X, cell.basePos.Z
				cell.home = floorAt(G, x, z)
			end
			cell.basePos = cell.home.home.Position + SIT + lift(G, cell.home, now)
			if
				now < cell.divideAt
				or count >= r.most
				or G.state.activeEnemies >= Tuning.Waves.AliveMax -- a phone cannot take more
			then
				continue
			end
			cell.divideAt = now + 1 -- no room: try again soon
			for _ = 1, 8 do
				local angle = math.random() * math.pi * 2
				local at = cell.home.home.Position
					+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * 10
				local free = at.Magnitude > 40 and at.Magnitude < 175
				for _, other in cells do
					free = free and (other.basePos - at - SIT).Magnitude > 8
				end
				if free then
					count += 1
					grow(G, floorAt(G, at.X, at.Z), 0, now)
					cell.divideAt = now + T.Divide * (0.8 + 0.4 * math.random())
					G.fx("soundAt", "tumor_split", at)
					break
				end
			end
		end
		local left = T.Spreads - r.spread
		r.task = `{count} of {r.most} tumor cells`
			.. (if left > 0 then ` · will spread {left}x` else " · the last ones")
		if count == 0 then
			if left <= 0 then
				return true
			end
			r.spread += 1
			table.clear(r.spots)
			seed(G, r, now)
			for player in G.playerData do
				G.cue(player, "THE TUMOR HAS SPREAD")
			end
			return nil
		end
		return if count >= r.most then false else nil
	end,
}

----------------------------------------------------------------------------------------------------------------------
-- Picks the next one ahead of its wave, so that the players can read what it will be.
function Rules.announce()
	local def = upcoming or Objectives.choose(used, math.random())
	if not def then -- all have had their turn
		table.clear(used)
		def = Objectives.choose(used, math.random())
	end
	upcoming = def
	Workspace:SetAttribute("NextObjective", if def then def.id else "")
end

function Rules.clear(G: any)
	local r = run
	run, Rules.front = nil, nil
	if r then
		for player in r.carried or {} do
			player:SetAttribute("Carrying", nil)
		end
		local organ = G.organ()
		if organ then
			organ:RemoveTag("ObjectiveMark")
		end
		r.folder:Destroy()
		Workspace:SetAttribute("Objective", "")
	end
end

function Rules.start(G: any, now: number)
	Rules.clear(G)
	Rules.announce()
	local def = upcoming :: Objectives.Def
	upcoming = nil
	used[def.id] = true
	local folder = Instance.new("Folder")
	folder.Name = "ImmuneObjective"
	folder.Parent = Workspace
	-- The reinforcements are the wave's own melee enemies, but not the giants.
	local roster = {}
	for _, entry in WaveState.wavesFor(G.state.stageId)[G.state.waveIndex].spawns do
		local enemy = WaveState.ENEMIES[entry.enemyId]
		if enemy.attackKind == "melee" and (enemy.worth or 1) <= 1 then
			table.insert(roster, entry.enemyId)
		end
	end
	local rule = rules[def.id]
	local r: Run = {
		def = def,
		endsAt = now + rule.time,
		folder = folder,
		things = {},
		refillAt = 0,
		roster = roster,
		task = def.goal,
	}
	run = r
	rule.start(G, r, now)
	Workspace:SetAttribute("NextObjective", "")
	Workspace:SetAttribute("ObjectiveResult", "")
	Workspace:SetAttribute("ObjectiveSpan", rule.time)
	Workspace:SetAttribute("ObjectiveEndsAt", r.endsAt)
	Workspace:SetAttribute("ObjectiveTask", r.task)
	Workspace:SetAttribute("Objective", def.id)
	G.fx("sound", "goal_start")
end

function Rules.step(G: any, dt: number, now: number)
	local r = run
	if not r then
		return
	end
	for _, thing in r.things do
		thing.part.CFrame = (thing.spot.home + lift(G, thing.spot, now)) * thing.offset
	end
	local rule = rules[r.def.id]
	local won = rule.step(G, r, dt, now)
	if won == nil and now >= r.endsAt then
		won = rule.lateIsWon == true
	end
	if Workspace:GetAttribute("ObjectiveTask") ~= r.task then
		Workspace:SetAttribute("ObjectiveTask", r.task)
	end
	if won ~= nil then
		Rules.clear(G)
		for _, enemy in table.clone(G.enemies) do
			if enemy.enemyId == "TumorCell" then
				G.vanish(enemy)
			end
		end
		Workspace:SetAttribute("ObjectiveResult", if won then "won" else "lost")
		G.fx("sound", if won then "goal_won" else "goal_lost")
		G.endObjective(won)
		return
	end

	-- Nobody clears the room first and does the task in peace.
	if #G.state.remainingSpawns == 0 and now >= r.refillAt and #r.roster > 0 then
		r.refillAt = now + T.RefillEvery
		local around = 0
		for _, enemy in G.enemies do
			around += if enemy.enemyId == "TumorCell" then 0 else 1
		end
		if around < amount(G, T.Refill, T.RefillPerExtra) then
			G.extra(r.roster[math.random(1, #r.roster)], nil, 0)
		end
	end
end

return Rules
