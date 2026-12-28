-- Runs the real GameServer script against stand-in Roblox services, so server bugs show up without Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Adaptations = require("../src/shared/Adaptations")
local Boarding = require("../src/shared/Boarding")
local Classes = require("../src/shared/Classes")
local CombatMath = require("../src/shared/CombatMath")
local Difficulty = require("../src/shared/Difficulty")
local Progression = require("../src/shared/Progression")
local Stages = require("../src/shared/Stages")
local Tuning = require("../src/shared/Tuning")
local WaveState = require("../src/shared/WaveState")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function newSignal()
	local handlers = {}
	return {
		Connect = function(_, fn)
			table.insert(handlers, fn)
			return { Disconnect = function() end }
		end,
		fire = function(...)
			for _, fn in handlers do
				fn(...)
			end
		end,
	}
end

local Inst = {}
local function newInst(class, name)
	return setmetatable({
		_p = { ClassName = class, Name = name or class, CFrame = CFrame.new() },
		_attr = {},
		_kids = {},
		_sig = {},
	}, {
		__index = function(self, key)
			if Inst[key] then
				return Inst[key]
			elseif key == "Position" and class == "Part" then
				return self._p.CFrame.Position
			elseif key == "Died" or key == "CharacterAdded" then
				self._sig[key] = self._sig[key] or newSignal()
				return self._sig[key]
			end
			return self._p[key]
		end,
		__newindex = function(self, key, value)
			if key == "Position" and class == "Part" then
				self._p.CFrame = CFrame.new(value)
				return
			elseif key == "Parent" then
				local old = self._p.Parent
				if old and old._kids then
					table.remove(old._kids, table.find(old._kids, self) or #old._kids + 1)
				end
				if value and value._kids then
					table.insert(value._kids, self)
				end
			end
			self._p[key] = value
		end,
	})
end
function Inst:IsA(class)
	return self.ClassName == class or (class == "BasePart" and self.ClassName == "Part")
end
function Inst:GetChildren()
	return table.clone(self._kids)
end
function Inst:GetDescendants()
	local out = {}
	for _, kid in self._kids do
		table.insert(out, kid)
		for _, d in kid:GetDescendants() do
			table.insert(out, d)
		end
	end
	return out
end
function Inst:FindFirstChild(name)
	for _, kid in self._kids do
		if kid.Name == name then
			return kid
		end
	end
	return nil
end
Inst.WaitForChild = Inst.FindFirstChild
function Inst:FindFirstChildOfClass(class)
	for _, kid in self._kids do
		if kid.ClassName == class then
			return kid
		end
	end
	return nil
end
function Inst:FindFirstAncestorOfClass(class)
	local cur = self.Parent
	while cur and cur.ClassName ~= class do
		cur = cur.Parent
	end
	return cur
end
function Inst:SetAttribute(key, value)
	self._attr[key] = value
end
function Inst:GetAttribute(key)
	return self._attr[key]
end
function Inst:Destroy()
	self.Parent = nil
end
function Inst:ClearAllChildren()
	for _, kid in self:GetChildren() do
		kid:Destroy()
	end
end
function Inst:PivotTo(cf)
	for _, d in self:GetDescendants() do
		d.CFrame = cf
	end
end
function Inst:TakeDamage(amount)
	self.Health = math.max(0, self.Health - amount)
end
function Inst.Emit() end
function Inst:SetTeleportData(data)
	self.data = data
end

-- The client's time() never matches the server's in a live game, so keep the two clocks far apart.
local SERVER_EPOCH = 1e9
local clock = 100
local spawnPos = Vector3.new(300, 0, 300)
local rayTarget = nil
local offerIds = {}

local workspace, heartbeat, fired, remotes, players, callbacks, beds, teleports
local squad, player, char, hum
local trips, tripsFail = {}, false
local store, storeFails = {}, false
local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end

local function makePlayer(id, joinData)
	local plr = newInst("Player", `Player{id}`)
	plr.UserId = id
	plr.Presence = "PlayerPresence.Connected"
	local body = newInst("Model")
	for _, partName in { "Head", "HumanoidRootPart" } do
		newInst("Part", partName).Parent = body
	end
	local humanoid = newInst("Humanoid")
	humanoid.Health, humanoid.MaxHealth = 100, 100
	humanoid.Parent = body
	body.Parent = workspace
	plr.Character = body
	plr._p.Parent = players
	function plr._p.GetJoinData()
		return { TeleportData = joinData }
	end
	return plr
end

-- Starts a server the way Roblox would: joinData is what the squad's teleport carried, nil for the lobby.
local function boot(joinData, count, forged)
	count = count or 1
	workspace = newInst("Workspace")
	function Inst.GetServerTimeNow()
		return SERVER_EPOCH + clock
	end
	function Inst.Raycast()
		return if rayTarget then { Instance = rayTarget, Position = rayTarget.Position } else nil
	end

	heartbeat = newSignal()
	fired = {}
	remotes = setmetatable({}, {
		__index = function(self, name)
			local ev = { OnServerEvent = newSignal() }
			function ev:FireClient(_, ...)
				fired[name] = { ... }
			end
			function ev:FireAllClients(...)
				fired[name] = { ... }
			end
			rawset(self, name, ev)
			return ev
		end,
	})

	players = newInst("Players")
	players.PlayerAdded, players.PlayerRemoving = newSignal(), newSignal()
	squad = {}
	for i = 1, count do
		squad[i] = makePlayer(i, joinData)
	end
	player, char, hum = squad[1], squad[1].Character, squad[1].Character:FindFirstChild("Humanoid")
	function Inst.GetPlayers()
		return squad
	end
	function Inst.GetPlayerFromCharacter()
		return nil
	end

	local organ = newInst("Part", "OrganCore")
	organ.Position = Vector3.new(-500, 0, -500)
	local arenaBuilder = {
		buildWorld = function(kind, _, cb)
			callbacks = cb
			beds = if kind == "lobby"
				then {
					{
						kind = "match",
						stageId = "liver",
						difficulty = "hard",
						pos = Vector3.zero,
						radius = 6,
						wait = 15,
						sign = newInst("TextLabel"),
						admit = function() end,
					},
				}
				else {}
			return {
				organPart = organ,
				obstacles = {},
				spawnPoints = {},
				wallHeight = 120,
				spawnPos = if kind == "lab" then Vector3.new(0, 0, 40) else Vector3.zero,
				labCenter = Vector3.zero,
				beds = beds,
			}
		end,
		sampleSpawn = function()
			return spawnPos
		end,
		getFloorY = function()
			return 0
		end,
		getVariationIndex = function()
			return 1
		end,
	}

	local modules = {
		Adaptations = setmetatable({
			pickThree = function()
				local picks = {}
				for _, id in offerIds do
					table.insert(picks, Adaptations.getById(id))
				end
				return picks
			end,
		}, { __index = Adaptations }),
		Boarding = Boarding,
		Classes = Classes,
		CombatMath = CombatMath,
		Progression = Progression,
		Flesh = {
			floorOffset = function()
				return 0
			end,
			pose = function() end,
			setLayout = function() end,
		},
		Stages = Stages,
		Tuning = Tuning,
		WaveState = WaveState,
		ArenaBuilder = arenaBuilder,
		Remotes = {
			ensureAll = function()
				return remotes
			end,
		},
	}
	local moduleFolder = {
		WaitForChild = function(_, name)
			return name
		end,
	}
	teleports = {
		TeleportInitFailed = newSignal(),
		TeleportAsync = function(_, _, group, options)
			if tripsFail then
				error("no servers")
			end
			table.insert(trips, { group = table.clone(group), options = options })
		end,
	}
	trips = {}
	local services = {
		DataStoreService = {
			GetDataStore = function()
				return {
					GetAsync = function(_, key)
						assert(not storeFails, "store down")
						return copy(store[key])
					end,
					UpdateAsync = function(_, key, change)
						assert(not storeFails, "store down")
						store[key] = copy((change(copy(store[key]))))
						return copy(store[key])
					end,
				}
			end,
		},
		Players = players,
		Workspace = workspace,
		RunService = {
			Heartbeat = heartbeat,
			IsStudio = function()
				return false
			end,
		},
		HttpService = {
			GenerateGUID = function()
				return "new-server"
			end,
		},
		TeleportService = teleports,
		ReplicatedStorage = {
			WaitForChild = function()
				return moduleFolder
			end,
			FindFirstChild = function()
				return nil
			end,
		},
	}
	local env = {
		game = {
			PlaceId = 1,
			PrivateServerId = if joinData and not forged then "reserved" else "",
			PrivateServerOwnerId = 0,
			BindToClose = function() end,
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = { Parent = moduleFolder },
		require = function(name)
			return modules[name]
		end,
		time = function()
			return clock
		end,
		-- Fixed rolls stack every lab dummy on one spot, inside each other's blast radius.
		math = setmetatable({
			random = function(low)
				return low or 0.5
			end,
		}, { __index = math }),
		task = {
			spawn = function(fn, ...)
				fn(...)
			end,
			defer = function(fn, ...)
				fn(...)
			end,
			delay = function() end,
			wait = function() end,
		},
		warn = function() end,
		Instance = { new = newInst },
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		Enum = setmetatable({}, {
			__index = function(_, enumName)
				return setmetatable({}, {
					__index = function(_, item)
						return `{enumName}.{item}`
					end,
				})
			end,
		}),
	}
	for _, name in
		{
			"Vector2",
			"Vector3",
			"CFrame",
			"Color3",
			"ColorSequence",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"NumberRange",
			"UDim",
			"UDim2",
		}
	do
		env[name] = roblox[name]
	end
	modules.Progress = luau.load(fs.readFile("src/server/Progress.luau"), {
		debugName = "Progress",
		environment = env,
	})()
	modules.Travel = luau.load(fs.readFile("src/server/Travel.luau"), {
		debugName = "Travel",
		environment = env,
	})()
	luau.load(fs.readFile("src/server/GameServer.server.luau"), {
		debugName = "GameServer",
		environment = env,
	})()
end

local function step(dt)
	clock += dt
	heartbeat.fire(dt)
end
local function send(name, ...)
	remotes[name].OnServerEvent.fire(player, ...)
end
local function phase()
	return workspace:GetAttribute("Phase")
end
local function liveEnemies()
	local out = {}
	for _, kid in workspace:GetChildren() do
		if kid:GetAttribute("IsEnemy") then
			table.insert(out, kid)
		end
	end
	return out
end
local function shoot(target)
	rayTarget = target
	send("FireShot", char:FindFirstChild("Head").Position, Vector3.zAxis)
	rayTarget = nil
end
local function clearWave()
	for _ = 1, 5000 do
		if phase() ~= "Wave" then
			return
		end
		step(0.1)
		local enemy = liveEnemies()[1]
		if enemy then
			shoot(enemy:FindFirstChild("Weakpoint"))
		end
	end
	error("wave never cleared")
end

-- Ability and buff end times must be on the clock both client and server share.
local function startMatch(class)
	boot({ kind = "match", stageId = "heart", squad = 1, classes = { ["1"] = class } })
	step(0.1)
	step(3)
end
startMatch("Macrophage")
assert(phase() == "Wave")
send("UseAbility", Vector3.zero, Vector3.zAxis)
local function remaining(attr)
	return player:GetAttribute(attr) - workspace:GetServerTimeNow()
end
assert(math.abs(remaining("AbilityReadyAt") - 14) < 0.01, "ability cooldown is not on server time")
assert(math.abs(remaining("RallyUntil") - 6) < 0.01, "rally buff is not on server time")

-- A client must not be able to drag the squad out of a wave.
send("ReturnToHub")
assert(#trips == 0, "a client ended the match for everyone")

-- Cytokine splash whose cascade kills the rest of the pack must neither error nor double-hit.
boot({ kind = "lab", stageId = "heart", squad = 1 })
for _, enemy in liveEnemies() do
	enemy.Parent = nil
end
send("LabToggleAdaptation", "complement_cascade")
send("SwitchAmmo", "Cytokine")
for _ = 1, 4 do
	send("LabSpawnDummy", "EColi")
end
local pack = liveEnemies()
assert(#pack == 4)
for _ = 1, 40 do
	if #liveEnemies() == 0 then
		break
	end
	step(2)
	shoot(liveEnemies()[1]:FindFirstChild("Body"))
end
assert(#liveEnemies() == 0, "pack should be dead")

-- Kill scaling ignores the lab and counts in a run.
send("LabSetClass", "BCell")
assert(player:GetAttribute("BCellKills") == 0, "lab kills must not feed B-Cell scaling")
offerIds = { "evasive_reload" }
startMatch("BCell")
assert(player:GetAttribute("ClassId") == "BCell", "the class chosen in the lobby must travel along")
clearWave()
assert(player:GetAttribute("BCellKills") > 0, "run kills must feed B-Cell scaling")

-- A melee hit costs health and restarts the "not been hit" clock.
step(3)
clearWave()
assert(phase() == "Adaptation")
send("PickAdaptation", "evasive_reload")
step(11)
assert(phase() == "Wave")
send("Reload")
step(3)
shoot(nil)
send("Moved", "dash")
step(0.01)
assert(player:GetAttribute("Ammo") == 5, "a dash without a reload must not fill the magazine")
send("Reload")
send("Moved", "dash")
step(0.01)
assert(player:GetAttribute("Ammo") == 6 and not player:GetAttribute("Reloading"))
spawnPos = char:FindFirstChild("HumanoidRootPart").Position + Vector3.new(4, 0, 0)
local hpBefore = hum.Health
for _ = 1, 10 do
	step(0.1)
end
assert(hum.Health < hpBefore, "expected a melee hit")

-- Reworked cards, each in a clean lab. Dummies stand where the test puts them.
local function lab(class, card, ...)
	spawnPos = Vector3.new(300, 0, 300)
	boot({ kind = "lab", stageId = "heart", squad = 1 })
	send("LabSetClass", class)
	send("LabToggleAdaptation", card)
	local list = liveEnemies()
	for _, name in { ... } do
		send("LabSpawnDummy", name)
		table.insert(list, liveEnemies()[#liveEnemies()])
	end
	return list
end
local function body(enemy)
	return enemy:FindFirstChild("Body")
end
local function weak(enemy)
	return enemy:FindFirstChild("Weakpoint")
end
local function hpBar(enemy)
	return weak(enemy)
		:FindFirstChild("EnemyStatusGui")
		:FindFirstChild("Frame")
		:FindFirstChild("Frame").Size.X.Scale
end
local function apart(a, b)
	return (body(a).Position - body(b).Position).Magnitude
end
local function killWith(part)
	local enemy = part.Parent
	for _ = 1, 60 do
		if not enemy.Parent then
			return
		end
		step(1)
		shoot(part)
	end
	error("could not kill the dummy")
end

local list = lab("Macrophage", "sticky_pseudopods")
send("SwitchAmmo", "Cytokine")
local before = apart(list[1], list[2])
shoot(body(list[1]))
step(0.4)
shoot(body(list[2]))
for _ = 1, 10 do
	step(0.05)
end
assert(before > 15 and apart(list[1], list[2]) < 12, "two pinned enemies must meet")

list = lab("Macrophage", "antigen_tag")
hum.Health = 50
char:FindFirstChild("HumanoidRootPart").Position = body(list[1]).Position + Vector3.new(0, 0, 40)
local corpse = body(list[1]).Position
killWith(weak(list[1]))
step(0.1)
assert(hum.Health == 50, "the antigen must be fetched")
char:FindFirstChild("HumanoidRootPart").Position = corpse
step(0.1)
assert(hum.Health == 50 + CombatMath.ANTIGEN_HEAL)
step(0.1)
assert(hum.Health == 50 + CombatMath.ANTIGEN_HEAL, "an antigen counts once")

list = lab("Neutrophil", "adrenal_siphon")
hum.Health = 50
shoot(weak(list[1]))
assert(hum.Health == 54)
step(1)
shoot(nil)
assert(hum.Health == 53, "a miss costs health")
hum.Health = 1
step(1)
shoot(nil)
assert(hum.Health == 1, "a price must never kill")

-- The very last round kills: it has started a reload, and the refund must call that off.
list = lab("Neutrophil", "rapid_phagocytosis")
local hitsToKill = math.ceil(
	WaveState.ENEMIES.Staphylococcus.hp * 2 / (Classes.getMode("Neutrophil", "Burst").damage * 2)
)
while player:GetAttribute("Ammo") > hitsToKill do
	step(0.1)
	shoot(nil)
end
for _ = 1, hitsToKill do
	step(0.1)
	shoot(weak(list[2]))
end
assert(not list[2].Parent)
assert(player:GetAttribute("Ammo") == CombatMath.LAST_ROUNDS_REFUND)
assert(not player:GetAttribute("Reloading"))

list = lab("Neutrophil", "myeloperoxidase", "EColi", "EColi")
for _ = 1, 5 do
	step(0.1)
	shoot(body(list[4]))
end
local neighbour = hpBar(list[5])
step(0.1)
shoot(weak(list[4]))
assert(neighbour == 1 and hpBar(list[5]) < 1, "five stacks must go off and hurt the neighbour")

list = lab("Neutrophil", "sticky_webbing", "EColi", "EColi")
local trapAt = body(list[4]).Position
char:FindFirstChild("HumanoidRootPart").Position = trapAt + Vector3.new(0, 0, 10)
killWith(body(list[4]))
assert(not list[5]:GetAttribute("IsRooted"), "no web, nothing to spread")
send("LabSpawnDummy", "EColi")
send("UseAbility", Vector3.zero, -Vector3.zAxis)
step(0.1)
step(0.1)
assert(list[5]:GetAttribute("IsRooted"))

local function shootWeakUntil(enemy)
	local shots = 0
	while enemy.Parent do
		step(1)
		shoot(weak(enemy))
		shots += 1
	end
	return shots
end
list = lab("BCell", "memory_recall", "Streptococcus")
local strep = Classes.getMode("BCell", "Antibody")
assert(WaveState.ENEMIES.Streptococcus.hp * 2 <= strep.damage * 2, "this test needs one-shot kills")
assert(shootWeakUntil(list[4]) == 1)
send("LabSpawnDummy", "Streptococcus")
assert(shootWeakUntil(liveEnemies()[1]) == 1)
assert(player:GetAttribute("Ammo") == 6, "two weak point kills in a row refill the magazine")

list = lab("NKT", "point_blank_fury")
shoot(body(list[2]))
assert(player:GetAttribute("Ammo") == 6, "all pellets hit: the shell is free")
step(1)
shoot(nil)
assert(player:GetAttribute("Ammo") == 5)

local function hookFrom(enemy, distance)
	local root = char:FindFirstChild("HumanoidRootPart")
	root.Position = body(enemy).Position + Vector3.new(0, 0, distance)
	rayTarget = body(enemy)
	send("UseAbility", root.Position, -Vector3.zAxis)
	rayTarget = nil
	for _ = 1, 12 do
		step(0.1)
	end
end
list = lab("NKT", "serrated_barb", "Klebsiella")
hookFrom(list[4], 40)
local short = 1 - hpBar(list[4])
list = lab("NKT", "serrated_barb", "Klebsiella")
hookFrom(list[4], 110)
local long = 1 - hpBar(list[4])
assert(short > 0 and long > short * 1.8, `a longer pull must hurt more: {short} / {long}`)

list = lab("NKT", "blood_tether", "Klebsiella")
hum.Health = 40
hookFrom(list[4], 40)
assert(hum.Health > 45, "a held enemy feeds its holder")
step(2)
step(0.1)
local fed = hum.Health
step(1)
assert(hum.Health == fed, "an enemy let go feeds nobody")

list = lab("NKT", "savage_momentum")
hum.Health = 50
killWith(body(list[1]))
assert(hum.Health == 50, "a kill without a move is only a kill")
while list[2].Parent do
	step(1)
	send("Moved", "slide")
	shoot(body(list[2]))
end
assert(hum.Health == 50 + CombatMath.NKT_SAVAGE_HEAL)

list = lab("NKT", "razor_reel")
local flyer = char:FindFirstChild("HumanoidRootPart")
local lane = body(list[1]).Position + Vector3.new(-9, 0, 0) -- beside it, or the hook would take the enemy
flyer.Position = lane + Vector3.new(0, 0, 60)
local far = newInst("Part", "Wall")
far.Position = lane - Vector3.new(0, 0, 60)
rayTarget = far
send("UseAbility", flyer.Position, -Vector3.zAxis)
rayTarget = nil
step(0.1)
assert(hpBar(list[1]) == 1)
flyer.Position = lane
step(0.1)
local once = hpBar(list[1])
step(0.1)
assert(once < 1 and hpBar(list[1]) == once, "a flight cuts each enemy once")

print("test_game_server ok")

-- NKT hook: a hooked enemy must end up at the player's face, terrain must reel the player to the hit point,
-- and a miss must not cost the cooldown.
boot({ kind = "lab", stageId = "heart", squad = 1 })
send("LabSetClass", "NKT")
local dummy = liveEnemies()[1]
local playerRoot = char:FindFirstChild("HumanoidRootPart")
local function gap()
	return (dummy:FindFirstChild("Body").Position - playerRoot.Position).Magnitude
end
playerRoot.Position = dummy:FindFirstChild("Body").Position + Vector3.new(0, 0, 120)
local function hook(target, dir)
	rayTarget = target
	send("UseAbility", playerRoot.Position, dir)
	rayTarget = nil
end

rayTarget = nil
send("UseAbility", playerRoot.Position, Vector3.yAxis)
assert(fired.Fx[1] == "hook" and fired.Fx[5] == false, "a miss must show the rope snapping back")
assert(remaining("AbilityReadyAt") <= 0, "a miss must not cost the cooldown")

step(1)
hook(dummy:FindFirstChild("Body"), -Vector3.zAxis)
assert(fired.Fx[4] == dummy and remaining("AbilityReadyAt") > 0)
for _ = 1, 20 do
	step(1 / 20)
end
assert(gap() < 12, `hooked enemy stopped {gap()} studs away`)
playerRoot.Position += Vector3.new(30, 0, 0)
step(0.3)
assert(gap() < 12, "a held enemy must stay with a moving player")
step(1.5)
step(0.05)
assert(dummy:GetAttribute("HookedBy") == nil, "the enemy must be let go again")

step(10)
local wall = newInst("Part", "Wall")
wall.Position = playerRoot.Position + Vector3.new(0, 150, 0)
hook(wall, Vector3.yAxis)
assert(fired.Fx[3] == wall.Position and fired.Fx[4] == nil and fired.Fx[5] == true)

print("test_game_server hook ok")

-- The lobby: a pad counts down, sends exactly the players on it, and carries their classes along.
local function stand(plr, pos)
	plr.Character:FindFirstChild("HumanoidRootPart").Position = pos
end
local FAR = Vector3.new(100, 0, 0)
boot(nil, 6)
assert(phase() == "Hub")
for i, plr in squad do
	stand(plr, if i <= 2 then Vector3.new(i, 3, 0) else FAR)
end
send("SelectClass", "BCell")
step(0.1)
assert(player:GetAttribute("ClassId") == "BCell")
callbacks.onPickClass(player, "NKT")
assert(player:GetAttribute("ClassId") == "NKT", "a cell's tube must hand out that cell")
step(10)
assert(beds[1].sign.Text == "2/4 · Entering patient in 5", beds[1].sign.Text)
stand(squad[2], FAR)
step(1)
stand(squad[1], FAR)
step(1)
assert(beds[1].sign.Text == Boarding.sign(0), "leaving the pad must stop the countdown")
stand(squad[1], Vector3.zero)
step(1)
step(14)
assert(#trips == 0, "the countdown must start again from the top")
step(1)
assert(#trips == 1 and #trips[1].group == 1 and trips[1].group[1] == player)
assert(trips[1].options.ReservedServerId == "new-server")
assert(trips[1].options.data.difficulty == "hard")
assert(trips[1].options.data.still == false)
step(20)
assert(#trips == 1, "a player on their way out must not board again")
squad[1]._p.Parent = nil

-- Six want in, four fit, and a full pad leaves sooner. One of them wants the arena still, so it is for all.
boot(nil, 6)
for _, plr in squad do
	stand(plr, Vector3.zero)
end
remotes.SetComfort.OnServerEvent.fire(squad[1], "ComfortStill", true)
remotes.SetComfort.OnServerEvent.fire(squad[1], "ClassId", true)
assert(player:GetAttribute("ClassId") == "Macrophage", "only the comfort switches may be set")
step(1)
step(5)
assert(#trips == 1 and #trips[1].group == 4)
local carried = trips[1].options.data
assert(carried.still == (table.find(trips[1].group, squad[1]) ~= nil))

-- A failed trip gives the players back their place in the lobby.
boot(nil, 1)
tripsFail = true
stand(player, Vector3.zero)
step(1)
step(15)
assert(#trips == 0 and fired.Travel[2] == true, "players must be told the trip failed")
tripsFail = false
step(1)
step(15)
assert(#trips == 1, "the pad must work again after a failed trip")

-- The match waits for the whole squad, but not for ever.
local two = { kind = "match", stageId = "lungs", squad = 2 }
boot(two, 1)
step(0.1)
step(10)
assert(phase() == "Waiting" and workspace:GetAttribute("StageId") == "lungs")
step(10)
assert(phase() == "Wave")
boot(two, 2)
step(0.1)
step(3)
assert(phase() == "Wave", "a full squad must not wait")

-- The bed decides how tough the enemies are, and the comfort switches arrive with the players.
local function waveSize(difficulty)
	boot({
		kind = "match",
		stageId = "lungs",
		squad = 1,
		difficulty = difficulty,
		still = true,
		comfort = { ["1"] = { ComfortStill = true, ComfortSmooth = true } },
	})
	step(0.1)
	step(3)
	step(1)
	assert(workspace:GetAttribute("ArenaStill") and player:GetAttribute("ComfortSmooth"))
	return workspace:GetAttribute("RemainingSpawns") + #liveEnemies()
end
assert(waveSize("hard") > waveSize("easy"), "a hard bed must have more enemies")
boot(two, 2)
step(0.1)
step(3)

-- After a lost match everyone goes home together, without pressing anything.
spawnPos = Vector3.new(-480, 0, -500) -- next to the organ
for _ = 1, 6000 do
	if phase() == "Defeat" then
		break
	end
	step(0.05)
end
assert(phase() == "Defeat")
step(0.1)
step(Tuning.Lobby.ReportTime + 1)
assert(#trips == 1 and #trips[1].group == 2)
assert(trips[1].options.ReservedServerId == nil, "home is a public lobby")

-- Data that did not come through one of our own servers is ignored.
boot({ kind = "match", stageId = "heart" }, 1, true)
assert(phase() == "Hub")

print("test_game_server lobby ok")

-- DNA: kills on a hard bed pay more, teammates share, and nothing that was stored is ever lost.
store = {}
spawnPos = Vector3.new(300, 0, 300)
local pair = { kind = "match", stageId = "heart", difficulty = "hard", squad = 2 }
boot(pair, 2)
step(0.1)
step(3)
step(1)
local prey = liveEnemies()[1]
while prey.Parent do
	step(0.4)
	shoot(prey:FindFirstChild("Weakpoint"))
end
local mine, share = squad[1]:GetAttribute("Dna_Macrophage"), squad[2]:GetAttribute("Dna_Macrophage")
local worth = Difficulty.of("heart", "hard").dna
assert(math.abs(mine - worth) < 1e-6 and math.abs(share - worth / 3) < 1e-6, `{mine} {share}`)
store.User_1 = { dna = { Macrophage = 100, NKT = 7 }, picks = {}, comfort = {} } -- another server was here meanwhile
players.PlayerRemoving.fire(squad[1])
assert(
	math.abs(store.User_1.dna.Macrophage - 100 - worth) < 1e-6 and store.User_1.dna.NKT == 7,
	"saving must add, not overwrite"
)

-- A store that is down costs nothing: the DNA goes along with the next save, and choices cannot be wiped.
storeFails = true
step(121)
assert(store.User_2 == nil)
storeFails = false
step(121)
assert(math.abs(store.User_2.dna.Macrophage - worth / 3) < 1e-6)

-- Choices: only in the lobby, only at the right level, and they come along.
Progression.BUILT[3] = true
store = { User_1 = { dna = { NKT = 400 }, picks = {}, comfort = { ComfortSmooth = true } } }
boot(nil, 1)
assert(
	player:GetAttribute("ProgressState") == "ready" and player:GetAttribute("ComfortSmooth") == true
)
send("ChoosePerk", "NKT", 3, "wall_hunter")
send("ChoosePerk", "NKT", 5, "swing")
send("ChoosePerk", "BCell", 3, "quickscope")
assert(
	player:GetAttribute("Picks_NKT") == "3=wall_hunter" and player:GetAttribute("Picks_BCell") == ""
)
stand(player, Vector3.zero)
step(1)
step(15)
assert(
	#trips == 1 and store.User_1.picks.NKT["3"] == "wall_hunter",
	"the choice must be stored before the trip"
)

-- Rerolls: two at level 8, none before level 6.
store = { User_1 = { dna = { Macrophage = 4500 }, picks = {}, comfort = {} } }
offerIds = { "mucus_trap", "sticky_pseudopods", "repair_conduit" }
startMatch("Macrophage")
assert(player:GetAttribute("Level") == 8 and player:GetAttribute("Rerolls") == 2)
send("RerollAdaptations")
assert(player:GetAttribute("Rerolls") == 2, "no reroll outside the card screen")
clearWave()
step(3)
clearWave()
assert(phase() == "Adaptation")
fired.OfferAdaptations = nil
send("RerollAdaptations")
assert(fired.OfferAdaptations and player:GetAttribute("Rerolls") == 1)
send("RerollAdaptations")
send("RerollAdaptations")
assert(player:GetAttribute("Rerolls") == 0)
print("test_game_server progress ok")
