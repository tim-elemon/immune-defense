-- Runs the real GameServer script against stand-in Roblox services, so server bugs show up without Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Adaptations = require("../src/shared/Adaptations")
local Boarding = require("../src/shared/Boarding")
local Chips = require("../src/shared/Chips")
local Classes = require("../src/shared/Classes")
local CombatMath = require("../src/shared/CombatMath")
local Comfort = require("../src/shared/Comfort")
local Difficulty = require("../src/shared/Difficulty")
local Objectives = require("../src/shared/Objectives")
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
			elseif key == "Died" or key == "CharacterAdded" or key == "Triggered" then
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
function Inst:FindFirstChildWhichIsA(class)
	for _, kid in self._kids do
		if kid:IsA(class) then
			return kid
		end
	end
	return nil
end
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
function Inst.AddTag() end
function Inst.RemoveTag() end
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
function Inst:ScaleTo(scale)
	self._p.Scale = scale
end
function Inst:SetTeleportData(data)
	self.data = data
end

-- The client's time() never matches the server's in a live game, so keep the two clocks far apart.
local SERVER_EPOCH = 1e9
local clock = 100
local spawnPos = Vector3.new(300, 0, 300)
local rayTarget = nil
local offerIds = {}

local flashes, cue = {}, nil -- which cards said they triggered, over the whole run; the last words under the crosshair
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
local roll = nil -- what random() says instead of the middle
local function boot(joinData, count, forged)
	count = count or 1
	Tuning.Lab.Gap = 22
	workspace = newInst("Workspace")
	function Inst.GetServerTimeNow()
		return SERVER_EPOCH + clock
	end
	function Inst.Raycast()
		return if rayTarget
			then {
				Instance = rayTarget,
				Position = rayTarget.Position,
				Normal = rayTarget.Normal or Vector3.zAxis,
			}
			else nil
	end

	heartbeat = newSignal()
	fired = {}
	remotes = setmetatable({}, {
		__index = function(self, name)
			local ev = { OnServerEvent = newSignal() }
			function ev:FireClient(_, kind, ...)
				if name == "Fx" and kind == "flash" then
					flashes[...] = (flashes[...] or 0) + 1
				elseif name == "Fx" and kind == "cue" then
					cue = ...
				else
					fired[name] = { kind, ... }
				end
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
				organPart = if kind == "lab" then nil else organ,
				obstacles = {},
				spawnPoints = {},
				wallHeight = 120,
				spawnPos = if kind == "lab" then Vector3.new(0, 0, 40) else Vector3.zero,
				labCenter = Vector3.zero,
				labRadius = 150,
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
		Chips = Chips,
		Classes = Classes,
		CombatMath = CombatMath,
		Difficulty = Difficulty,
		Progression = Progression,
		Comfort = Comfort,
		Flesh = {
			floorOffset = function()
				return 0
			end,
			pose = function() end,
			shift = function()
				return Vector3.zero
			end,
			setLayout = function() end,
		},
		Objectives = Objectives,
		OrganMotion = {},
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
		math = setmetatable({
			random = function(low)
				return low or if roll then roll() else 0.5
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
	local own = { "Progress", "Travel", "Status", "ObjectiveRules", "Lab" }
	for _, def in Classes.ROSTER do
		table.insert(own, `{def.id}Kit`)
	end
	for _, kit in own do
		modules[kit] = luau.load(fs.readFile(`src/server/{kit}.luau`), {
			debugName = kit,
			environment = env,
		})()
	end
	luau.load(fs.readFile("src/server/GameServer.server.luau"), {
		debugName = "GameServer",
		environment = env,
	})()
	Tuning.Lab.Gap = 0 -- what a test adds stands on one spot, inside each other's blast radius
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
-- What the player's status chip for this card says it has.
local function chip(id)
	local state = Chips.read(player:GetAttribute("Chips") or "")[id]
	return if state then state.have else 0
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

-- Everything of the running objective that has a prompt, as { part, prompt }.
local function usables()
	local out = {}
	local folder = workspace:FindFirstChild("ImmuneObjective")
	for _, part in if folder then folder:GetChildren() else {} do
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			table.insert(out, { part = part, prompt = prompt })
		end
	end
	return out
end
local function use(thing)
	char:FindFirstChild("HumanoidRootPart").Position = thing.part.Position
	thing.prompt.Triggered.fire(player)
end
-- Clears this wave and starts the next one with this objective. All other waves in this file have none.
Tuning.Objectives.Every = 99
local function toObjective(id)
	Tuning.Objectives.Every, Tuning.Objectives.Only = 1, id
	clearWave()
	assert(workspace:GetAttribute("NextObjective") == id, "it must be announced in the pause")
	step(3)
	assert(phase() == "Waiting", "there must be time to read it")
	step(4)
	assert(phase() == "Wave" and workspace:GetAttribute("Objective") == id)
	Tuning.Objectives.Every = 99
end
-- Wins an objective, the only way to an adaptation.
local function earnCard()
	toObjective("hemorrhage")
	local root = char:FindFirstChild("HumanoidRootPart")
	local at = root.Position
	for _, wound in usables() do
		use(wound)
	end
	step(0.1)
	root.Position = at
	assert(workspace:GetAttribute("ObjectiveResult") == "won")
	clearWave()
	assert(phase() == "Adaptation")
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
send("Lab", "card", "complement_cascade")
send("SwitchAmmo", "Cytokine")
for _ = 1, 4 do
	send("Lab", "spawn", { "EColi" }, 1)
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
send("Lab", "class", "BCell")
assert(player:GetAttribute("BCellKills") == 0, "lab kills must not feed B-Cell scaling")
offerIds = { "evasive_reload" }
startMatch("BCell")
assert(player:GetAttribute("ClassId") == "BCell", "the class chosen in the lobby must travel along")
earnCard()
assert(player:GetAttribute("BCellKills") > 0, "run kills must feed B-Cell scaling")

-- A melee hit costs health and restarts the "not been hit" clock.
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
for _ = 1, 20 do
	step(0.1)
end
assert(hum.Health < hpBefore, "expected a melee hit")

-- Reworked cards, each in a clean lab. Dummies stand where the test puts them.
local function lab(class, card, ...)
	spawnPos = Vector3.new(300, 0, 300)
	boot({ kind = "lab", stageId = "heart", squad = 1 })
	send("Lab", "class", class)
	send("Lab", "card", card)
	local list = liveEnemies()
	for _, name in { ... } do
		send("Lab", "spawn", { name }, 1)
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

-- Perks and mutations. In the lab every perk can be tried.
local P = Tuning.Perks
local function perkLab(class, level, perk, ...)
	local out = lab(class, "none", ...)
	send("ChoosePerk", class, level, perk)
	assert(player:GetAttribute("Perks") == perk, `{perk} is not on`)
	return out
end
local root = function()
	return char:FindFirstChild("HumanoidRootPart")
end
local function moveTo(enemy, offset)
	root().Position = body(enemy).Position + offset
end
local function away()
	root().Position = Vector3.new(0, 0, 400)
end

-- Damage numbers: a weak point hit says so, hits on one enemy between two messages add up, and "off" sends nothing.
local list = lab("Macrophage", "sticky_pseudopods")
send("SwitchAmmo", "Phagocyte")
step(1)
fired.Damage = nil
shoot(weak(list[2]))
assert(not fired.Damage, "it goes out with the next step")
step(0.01)
local told = fired.Damage[1][1]
local phagocyte = Classes.getMode("Macrophage", "Phagocyte")
assert(told[4] == true and told[3] == phagocyte.damage * CombatMath.WEAKPOINT_MULT)
step(1)
shoot(body(list[2]))
step(0.01)
assert(fired.Damage[1][1][1] == told[1] and fired.Damage[1][1][4] == false, "the same enemy")
send("SetComfort", "ComfortNumbers", "enormous")
assert(player:GetAttribute("ComfortNumbers") == "medium", "only the values on offer")
send("SetComfort", "ComfortNumbers", "off")
fired.Damage = nil
step(1)
shoot(body(list[2]))
step(0.2)
assert(fired.Damage == nil and player:GetAttribute("ComfortNumbers") == "off")
send("SetComfort", "ComfortNumbers", "small")

list = lab("Macrophage", "sticky_pseudopods")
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

list = lab("Neutrophil", "trap_overcharge", "EColi")
char:FindFirstChild("HumanoidRootPart").Position = body(list[4]).Position + Vector3.new(0, 0, 10)
send("UseAbility", Vector3.zero, -Vector3.zAxis)
step(0.1)
step(0.1)
local shocked = hpBar(list[4])
step(0.1)
assert(shocked < 1 and hpBar(list[4]) == shocked, "one shock, on the catch")

-- With company in the trap it leaps on, harder every time.
send("Lab", "clear")
for _ = 1, 3 do
	send("Lab", "spawn", { "Klebsiella" }, 1)
end
step(20)
root().Position = body(liveEnemies()[1]).Position + Vector3.new(0, 0, 10)
send("UseAbility", root().Position, -Vector3.zAxis)
step(0.1)
step(0.1)
local lost = 0
for _, enemy in liveEnemies() do
	lost += (1 - hpBar(enemy)) * WaveState.ENEMIES.Klebsiella.hp * Tuning.Lab.Health
end
-- Three catches in one moment, each shock runs through all three: 1 + 1.5 + 2 times.
local one3 = CombatMath.TRAP_OVERCHARGE_DAMAGE * 4.5
assert(math.abs(lost - one3 * 3) < 2, `{lost} of {one3 * 3}`)

list = lab("Neutrophil", "netosis_anchor")
send("UseAbility", root().Position, Vector3.yAxis)
for _ = 1, 10 do
	step(0.1)
end
local wide = workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("NETosisTrap").Size.X
assert(wide == CombatMath.TRAP_RADIUS * 2 * CombatMath.TRAP_ANCHOR_SIZE)

list = lab("Neutrophil", "sticky_webbing", "EColi", "EColi")
local trapAt = body(list[4]).Position
char:FindFirstChild("HumanoidRootPart").Position = trapAt + Vector3.new(0, 0, 10)
killWith(body(list[4]))
assert(not list[5]:GetAttribute("IsRooted"), "no web, nothing to spread")
send("Lab", "spawn", { "EColi" }, 1)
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
send("Lab", "spawn", { "Streptococcus" }, 1)
assert(shootWeakUntil(liveEnemies()[1]) == 1)
step(1)
shoot(nil)
assert(player:GetAttribute("Ammo") == 3 and chip("memory_recall") == 2, "a miss does not matter")
send("Lab", "spawn", { "Streptococcus" }, 1)
assert(shootWeakUntil(liveEnemies()[1]) == 1)
assert(player:GetAttribute("Ammo") == 6, "the third weak point kill refills the magazine")

-- The endless chain goes for weak points: twice the damage of an ordinary chain bullet.
local function chained(card)
	local dummies = lab("BCell", card, "Streptococcus", "Klebsiella")
	root().Position = body(dummies[4]).Position + Vector3.new(0, 0, 40)
	send("Lab", "clear")
	spawnPos = Vector3.new(300, 0, 300)
	send("Lab", "spawn", { "Streptococcus" }, 1)
	send("Lab", "spawn", { "Klebsiella" }, 1)
	local first, second = liveEnemies()[1], liveEnemies()[2]
	killWith(weak(first))
	return 1 - hpBar(second)
end
local usual = chained("pure_line")
assert(usual > 0 and math.abs(chained("endless_chain") - usual * 2) < 0.01)

-- All pellets on one enemy: the blast leaps on to three more, not four, and the shell is spent.
list = lab(
	"NKT",
	"point_blank_fury",
	"Klebsiella",
	"Klebsiella",
	"Klebsiella",
	"Klebsiella",
	"Klebsiella"
)
send("Lab", "clear")
for _ = 1, 5 do
	send("Lab", "spawn", { "Klebsiella" }, 1)
end
list = liveEnemies()
step(1)
shoot(body(list[1]))
local reached = 0
for _, enemy in list do
	reached += if hpBar(enemy) < 1 then 1 else 0
end
assert(reached == 1 + CombatMath.NKT_FURY_CHAINS, `{reached} were hit`)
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

-- Hooks an enemy in from 40 studs and finishes it `wait` seconds after it has arrived.
local function hookKill(enemy, wait)
	step(10)
	assert(enemy.Parent)
	hookFrom(enemy, 40)
	step(wait)
	rayTarget = weak(enemy)
	send("FireShot", char:FindFirstChild("Head").Position, -Vector3.zAxis) -- back towards the others
	rayTarget = nil
	assert(not enemy.Parent, "this test needs a kill")
end
list = lab("NKT", "blood_tether", "Streptococcus", "Streptococcus")
local function fedBy(enemy, wait)
	hum.Health = 40
	hookKill(enemy, wait)
	return hum.Health - 40
end
local quick, slow = fedBy(list[4], 0), fedBy(list[5], 0.5)
assert(quick > slow and slow > 0, `a faster kill must heal more: {quick} / {slow}`)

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
assert(list[1]:GetAttribute("IsSlowed"), "and slows it")

-- Flying all the way to a wall hooks the three closest enemies; a short hop hooks nobody.
local function flyTo(goal, distance)
	root().Position = goal + Vector3.new(0, 0, distance)
	far.Position = goal
	rayTarget = far
	send("UseAbility", root().Position, -Vector3.zAxis)
	rayTarget = nil
	root().Position = goal + Vector3.new(0, 0, 5)
	step(0.1)
	local n = 0
	for _, enemy in liveEnemies() do
		n += if enemy:GetAttribute("HookedBy") == 1 then 1 else 0
	end
	return n
end
list = lab("NKT", "none", "EColi", "EColi")
assert(flyTo(body(list[2]).Position + Vector3.new(0, 30, 0), 20) == 0, "too short")
step(10)
assert(flyTo(body(list[2]).Position + Vector3.new(0, 30, 0), 80) == CombatMath.NKT_BURST_HOOKS)

list = perkLab("Macrophage", 3, "engulf")
away()
while hpBar(list[2]) > P.EngulfBelow do
	step(1)
	shoot(body(list[2]))
end
hum.Health = 50
step(0.1)
assert(list[2].Parent, "too far away to eat")
moveTo(list[2], Vector3.new(0, 0, 5))
step(0.1)
assert(not list[2].Parent and hum.Health == 50 + P.EngulfHeal)

list = perkLab("Macrophage", 3, "combo_chamber")
step(1)
shoot(body(list[2]))
local plain = 1 - hpBar(list[2])
send("SwitchAmmo", "Cytokine")
send("SwitchAmmo", "Phagocyte")
step(1)
shoot(body(list[2]))
local doubled = 1 - hpBar(list[2]) - plain
step(1)
shoot(body(list[2]))
local after = 1 - hpBar(list[2]) - plain - doubled
assert(math.abs(doubled - plain * P.ComboTimes) < 1e-3 and math.abs(after - plain) < 1e-3)

list = perkLab("Macrophage", 5, "tissue_graft")
send("SwitchAmmo", "Repair")
local flesh = newInst("Part", "Flesh")
local spot = Vector3.new(60, 0, 60)
for i = 0, 2 do
	flesh.Position = spot + Vector3.new(i * 30, 0, 0)
	step(1)
	shoot(flesh)
end
root().Position = spot
hum.Health = 50
step(1)
assert(hum.Health == 50, "only two patches, the oldest is gone")
root().Position = spot + Vector3.new(60, 0, 0)
step(1)
assert(hum.Health == 50 + P.GraftHeal)
local graft = workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("TissueGraft")
flesh.Position = body(list[2]).Position
step(1)
shoot(flesh)
send("SwitchAmmo", "Phagocyte")
killWith(body(list[2]))
local grew = false
for _, part in workspace:FindFirstChild("ImmuneActiveFx"):GetChildren() do
	grew = grew or part.Name == "TissueGraft" and part.Size.X == (P.GraftRadius + P.GraftGrow) * 2
end
assert(grew and graft, "a kill inside makes the patch grow")

list = perkLab("Macrophage", 5, "ligand_beacon")
root().Position = spot
step(1)
send("UseAbility", root().Position, Vector3.zAxis)
step(0.1)
assert(player:GetAttribute("RallyUntil") > workspace:GetServerTimeNow())
away()
step(2)
assert(player:GetAttribute("RallyUntil") < workspace:GetServerTimeNow(), "the beacon stays behind")
root().Position = spot
step(0.1)
assert(player:GetAttribute("RallyUntil") > workspace:GetServerTimeNow())

list = lab("Macrophage", "giant_cell")
killWith(body(list[1]))
assert(char.Scale == 1 + P.GiantGrowth and hum.MaxHealth == 100 + P.GiantHealth)
step(P.GiantFade + 0.1)
assert(char.Scale == 1 and hum.MaxHealth == 100, "a giant without kills shrinks")
killWith(body(list[2]))
send("Lab", "class", "NKT")
assert(char.Scale == 1 and hum.MaxHealth == 100, "and so does one that changes class")

-- Every third Cytokine shot is a beam that hurts everything on its line, whatever stands in front.
list = lab("Macrophage", "cytokine_echo")
send("SwitchAmmo", "Cytokine")
local pierced = body(list[2]).Position
for i = 1, 3 do
	step(1)
	char:FindFirstChild("Head").Position = pierced + Vector3.new(0, 0, 60)
	assert(hpBar(list[2]) == 1, "two ordinary misses first")
	send("FireShot", char:FindFirstChild("Head").Position, -Vector3.zAxis)
	assert(chip("cytokine_echo") == i - 1)
end
assert(fired.Fx and hpBar(list[2]) < 1)

-- Ligand Surge hurts and throws back whoever is near, and nobody else.
list = lab("Macrophage", "vortex_engulf")
moveTo(list[2], Vector3.new(0, 0, 12))
local wasAt = body(list[2]).Position
send("UseAbility", root().Position, Vector3.zAxis)
assert(hpBar(list[2]) < 1)
for _ = 1, 5 do
	step(0.1)
end
local thrownBack = (body(list[2]).Position - wasAt).Magnitude
assert(thrownBack > CombatMath.SURGE_SHOVE * 0.7, `thrown {thrownBack} studs`)

list = lab("Macrophage", "cytokine_storm")
send("SwitchAmmo", "Cytokine")
local melted = 0
while melted < P.StormKills do
	assert(not list[1]:GetAttribute("IsRooted"), "too early")
	step(1)
	shoot(body(list[2]))
	if not list[2].Parent then
		melted += 1
		send("Lab", "spawn", { "Streptococcus" }, 1)
		list[2] = liveEnemies()[#liveEnemies()]
	end
end
step(0.1)
assert(list[1]:GetAttribute("IsRooted"), "the storm must freeze everybody")

list = perkLab("Neutrophil", 3, "recycle")
moveTo(list[1], Vector3.new(0, 60, 40))
hum.Health = 60
send("UseAbility", root().Position, Vector3.yAxis)
for _ = 1, 10 do
	step(0.1)
end
local function trapCount()
	local n = 0
	for _, part in workspace:FindFirstChild("ImmuneActiveFx"):GetChildren() do
		n += if part.Name == "NETosisTrap" then 1 else 0
	end
	return n
end
assert(trapCount() == 1 and hum.Health == 60 - 18 - P.RecycleCost)
send("UseAbility", root().Position, Vector3.yAxis)
assert(trapCount() == 0 and hum.Health == 60 - P.RecycleCost, "the usual price comes back")

-- Such a trap hurts what it holds, and so does one the acid has hit.
local function trapHurts(level, perk, spray)
	local dummies = perkLab("Neutrophil", level, perk, "Klebsiella")
	hum.Health = 100
	moveTo(dummies[4], Vector3.new(0, 0, 12))
	send("UseAbility", root().Position, -Vector3.zAxis)
	step(0.1)
	step(0.1)
	if spray then
		char:FindFirstChild("Head").Position = root().Position
		send("FireShot", root().Position, -Vector3.zAxis)
	end
	local start = hpBar(dummies[4])
	for _ = 1, 10 do
		step(0.1)
	end
	return (start - hpBar(dummies[4])) * WaveState.ENEMIES.Klebsiella.hp * Tuning.Lab.Health
end
assert(math.abs(trapHurts(3, "recycle") - P.RecycleHurt) < 1)
assert(math.abs(trapHurts(9, "neutrophil_spray", true) - P.AcidHurt) < 1)
assert(trapHurts(9, "neutrophil_spray") == 0)

-- Chemotaxis: harder on the weakened.
list = perkLab("Neutrophil", 3, "chemotaxis", "Klebsiella")
step(1)
shoot(body(list[4]))
local healthy = 1 - hpBar(list[4])
while hpBar(list[4]) >= 0.5 do
	step(1)
	shoot(body(list[4]))
end
local halved = hpBar(list[4])
step(1)
shoot(body(list[4]))
assert(math.abs((halved - hpBar(list[4])) / healthy - P.ChemoDamage) < 0.06)

-- Trap Jump: three seconds of everything, but only from a trap that is really there.
list = perkLab("Neutrophil", 5, "trap_jump", "Klebsiella")
step(0.1)
send("Moved", "trapjump")
step(0.1)
assert(player:GetAttribute("Boost") == 1, "no trap, no boost")
send("UseAbility", root().Position, Vector3.yAxis)
for _ = 1, 10 do
	step(0.1)
end
root().Position = workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("NETosisTrap").Position
send("Moved", "trapjump")
step(0.1)
assert(player:GetAttribute("Boost") == P.TrapJumpBoost and chip("trap_jump") == 1)
shoot(body(list[4]))
send("Reload")
assert(
	math.abs(player:GetAttribute("ReloadDuration") * P.TrapJumpBoost * 1.1 - 1) < 0.01,
	"a boost also reloads faster"
)
step(P.TrapJumpTime)
step(0.1)
assert(player:GetAttribute("Boost") == 1)

-- Second Wind: no cap, a price, and never deadly.
list = lab("Neutrophil", "second_wind")
send("Lab", "clear")
for i = 1, 14 do
	send("Lab", "spawn", { "Streptococcus" }, 1)
	hum.Health = 100
	local target = liveEnemies()[1]
	while target.Parent do
		step(0.1)
		shoot(weak(target))
	end
	step(0.01)
	assert(player:GetAttribute("Boost") >= 1 + i * P.WindBoost - 0.01, `{i} kills`)
end
hum.Health = 100
step(1)
assert(hum.Health < 100 - 4 * 14 * P.WindDrain + 1, "a stack has to be paid for")
step(P.WindHold)
for _ = 1, 60 do
	step(0.1)
end
assert(player:GetAttribute("Boost") == 1 and hum.Health > 0, "it falls quickly without kills")

list = perkLab("Neutrophil", 3, "body_check")
moveTo(list[2], Vector3.new(0, 0, 8))
for _ = 1, 10 do
	step(0.1)
	shoot(nil)
end
local had = player:GetAttribute("Ammo")
step(0.1)
assert(hpBar(list[2]) == 1)
send("Moved", "slide")
step(0.1)
step(0.1)
assert(math.abs(hpBar(list[2]) - (1 - P.CheckDamage / 152)) < 1e-3, "one check per slide")
assert(player:GetAttribute("Ammo") == had + P.CheckRounds)

list = perkLab("Neutrophil", 5, "blood_price")
for _ = 1, 40 do
	step(0.1)
	shoot(nil)
end
assert(player:GetAttribute("Ammo") == 0 and not player:GetAttribute("Reloading"))
assert(hum.Health == 100 - 4 * P.BloodPrice, `four rounds paid with health, {hum.Health}`)

list = perkLab("Neutrophil", 5, "live_wire")
moveTo(list[2], Vector3.new(0, 0, 40))
send("UseAbility", root().Position, -Vector3.zAxis)
for _ = 1, 10 do
	step(0.1)
end
assert(trapCount() == 1 and hpBar(list[2]) == 1)
rayTarget = nil
local head = char:FindFirstChild("Head")
head.Position = root().Position
send("FireShot", head.Position, -Vector3.zAxis)
assert(trapCount() == 0 and hpBar(list[2]) < 1, "a shot at the core bursts the trap")

list = lab("Neutrophil", "swarm_signal")
killWith(weak(list[1]))
for _ = 1, 20 do
	step(0.1)
end
assert(math.min(hpBar(list[2]), hpBar(list[3])) < 1, "the hunter cell must find somebody")

list = perkLab("BCell", 3, "bank_shot")
local mirror = newInst("Part", "Flesh")
mirror.Position = Vector3.new(0, 0, 50)
step(1)
shoot(body(list[2]))
local direct = 1 - hpBar(list[2])
list = perkLab("BCell", 3, "bank_shot")
step(1)
local casts = 0
rayTarget = setmetatable({}, {
	__index = function(_, key)
		if key == "Position" then
			return if casts < 2 then mirror.Position else body(list[2]).Position
		end
		return mirror[key]
	end,
})
local realRaycast = Inst.Raycast
function Inst.Raycast()
	casts += 1
	local at = if casts <= 2 then mirror else body(list[2])
	return { Instance = at, Position = at.Position, Normal = -Vector3.zAxis }
end
send("FireShot", char:FindFirstChild("Head").Position, Vector3.zAxis)
Inst.Raycast = realRaycast
rayTarget = nil
assert(
	math.abs(1 - hpBar(list[2]) - direct * P.BankDamage) < 0.01,
	`a bounced shot hits harder: {direct} / {1 - hpBar(list[2])}`
)

list = perkLab("BCell", 3, "quickscope")
step(1)
send("Moved", "aim")
step(0.2)
shoot(body(list[2]))
assert(math.abs(1 - hpBar(list[2]) - direct * P.QuickDamage) < 0.01)

list = perkLab("BCell", 3, "held_breath")
local line = body(list[2]).Position
char:FindFirstChild("Head").Position = line - Vector3.new(0, 0, 60)
send("Moved", "aim")
step(0.5)
send("FireShot", char:FindFirstChild("Head").Position, Vector3.zAxis)
assert(hpBar(list[2]) == 1, "too early: an ordinary miss")
step(1.5)
send("FireShot", char:FindFirstChild("Head").Position, Vector3.zAxis)
assert(not list[2].Parent or hpBar(list[2]) < 1, "a held breath goes through")

-- Together with weak points: the held breath hits them harder.
local function breathOn(aimAt, seconds)
	local dummies = perkLab("BCell", 3, "held_breath", "Entamoeba")
	send("Lab", "clear")
	send("Lab", "spawn", { "Entamoeba" }, 1)
	local target = liveEnemies()[1]
	send("Moved", "aim")
	step(seconds)
	local at = if aimAt == "weak" then weak(target) else body(target)
	char:FindFirstChild("Head").Position = at.Position - Vector3.new(0, 0, 60)
	rayTarget = at
	send("FireShot", char:FindFirstChild("Head").Position, Vector3.zAxis)
	rayTarget = nil
	return 1 - hpBar(target)
end
local short2, held = breathOn("weak", 0.6), breathOn("weak", 2)
assert(math.abs(held / short2 - P.BreathWeak) < 0.02, `{short2} / {held}`)

-- A bounced shot that would miss turns to an enemy near its path, but not to one far off it.
local function bank(offset)
	local dummies = perkLab("BCell", 3, "bank_shot")
	send("ChoosePerk", "BCell", 5, "antibody_spikes")
	send("Lab", "clear")
	send("Lab", "spawn", { "Klebsiella" }, 1)
	local target = liveEnemies()[1]
	mirror.Position = body(target).Position + Vector3.new(offset, 0, 100)
	local eye = mirror.Position - Vector3.new(0, 0, 60)
	char:FindFirstChild("Head").Position = eye
	step(1)
	local real, n = Inst.Raycast, 0
	-- First the mirror, which throws the shot straight back. After that only a ray at the enemy meets it.
	function Inst.Raycast(_, from, ray)
		n += 1
		if n <= 2 then
			return { Instance = mirror, Position = mirror.Position, Normal = -Vector3.zAxis }
		end
		local to = body(target).Position - from
		if ray.Unit:Dot(to.Unit) > 0.9999 and ray.Magnitude > to.Magnitude + 1 then
			return {
				Instance = body(target),
				Position = body(target).Position,
				Normal = Vector3.zAxis,
			}
		end
		return nil
	end
	send("FireShot", eye, Vector3.zAxis)
	Inst.Raycast = real
	local spikes = 0
	for _, part in workspace:FindFirstChild("ImmuneActiveFx"):GetChildren() do
		spikes += if part.Name == "AntibodySpike" then 1 else 0
	end
	assert(spikes == 1, "and a spike stays where it bounced")
	return hpBar(target) < 1
end
assert(bank(25) and not bank(90))

list = perkLab("BCell", 5, "antibody_spikes")
flesh.Position = body(list[2]).Position + Vector3.new(0, -5, 0)
step(1)
shoot(flesh)
step(0.1)
step(0.1)
assert(math.abs(1 - hpBar(list[2]) - P.SpikeDamage / 152) < 0.01, "a spike stings once")

-- Most Wanted: every enemy of one species, and a second off the strike for each.
list = perkLab("BCell", 5, "most_wanted", "EColi", "EColi", "Staphylococcus", "Streptococcus")
step(0.1)
local wanted, others = {}, {}
for _, enemy in liveEnemies() do
	table.insert(if enemy:GetAttribute("Wanted1") then wanted else others, enemy)
end
assert(#wanted >= 2 and string.find(cue, "MOST WANTED"))
for _, enemy in others do
	assert(enemy.Name ~= wanted[1].Name)
end
root().Position = body(others[1]).Position + Vector3.new(0, 0, 40)
send("UseAbility", root().Position, -Vector3.zAxis)
send("UseAbility", root().Position, -Vector3.zAxis, true)
step(1.5)
local function trimmed(enemy)
	local readyAt = player:GetAttribute("AbilityReadyAt")
	killWith(weak(enemy))
	return readyAt - player:GetAttribute("AbilityReadyAt")
end
assert(trimmed(wanted[1]) == P.WantedTrim)
local other = nil
for _, enemy in others do
	other = if enemy.Parent then enemy else other
end
assert(trimmed(other) == 0)

local function strikeKinds(card)
	local dummies = lab("BCell", card)
	root().Position = body(dummies[1]).Position + Vector3.new(0, 0, 40)
	step(1)
	send("UseAbility", root().Position, -Vector3.zAxis, true)
	assert(remaining("AbilityReadyAt") <= 0 and cue == "NOTHING MARKED")
	send("UseAbility", root().Position, Vector3.yAxis)
	assert(cue == "NO TARGET")
	-- Aiming at any part of an enemy counts, however far its middle is from the crosshair.
	rayTarget = weak(dummies[1])
	send("UseAbility", root().Position, Vector3.yAxis)
	assert(player:GetAttribute("Marks") == dummies[1].Name)
	send("UseAbility", root().Position, Vector3.yAxis)
	rayTarget = nil
	assert(player:GetAttribute("Marks") == "", "a second tap takes it off")
	-- Four species: beyond the limit the oldest mark gives way. The bud shares the mark of the yeast.
	for _, name in { "Candida", "CandidaBud" } do
		send("Lab", "spawn", { name }, 1)
		table.insert(dummies, liveEnemies()[#liveEnemies()])
	end
	for i = 1, 4 do
		root().Position = body(dummies[i]).Position + Vector3.new(0, 0, 30)
		local eye = root().Position
		send("UseAbility", eye, (body(dummies[i]).Position - eye).Unit)
	end
	assert(remaining("AbilityReadyAt") <= 0, "marking is free")
	send("UseAbility", root().Position, Vector3.zAxis, true)
	assert(remaining("AbilityReadyAt") > 15 and player:GetAttribute("Marks") == "")
	assert(hpBar(dummies[4]) == 1, "the antibodies are still in the air")
	send("UseAbility", root().Position, Vector3.zAxis, true)
	assert(cue == "NOTHING MARKED")
	for _ = 1, 15 do
		step(0.1)
	end
	assert(string.find(cue, "STRUCK"))
	local struck = 0
	for _, enemy in dummies do
		struck += if hpBar(enemy) < 0.76 then 1 else 0
	end
	return struck
end
assert(strikeKinds("clonal_echo") == 4, "three species and the bud")
assert(strikeKinds("isotype_switch") == 5, "a fourth mark")
send("UseAbility", root().Position, (body(liveEnemies()[1]).Position - root().Position).Unit)
assert(player:GetAttribute("Marks") ~= "")
-- The marks on the screen outlive the player, so they must still count.
player.CharacterAdded.fire(char)
hum.Health = 0
hum.Died.fire()
player.LoadCharacter = function() end
step(2)
hum.Health = 100
step(20)
send("UseAbility", root().Position, Vector3.zAxis, true)
assert(player:GetAttribute("Marks") == "" and remaining("AbilityReadyAt") > 15, cue)
send("UseAbility", root().Position, (body(liveEnemies()[1]).Position - root().Position).Unit)
send("Lab", "class", "NKT")
assert(player:GetAttribute("Marks") == "")

list = perkLab("NKT", 5, "twin_hooks")
hookFrom(list[2], 40)
assert(remaining("AbilityReadyAt") <= 0, "the second hook must be ready")
step(3)
hookFrom(list[2], 40)
assert(remaining("AbilityReadyAt") > 0, "both hooks are used up")

list = perkLab("NKT", 5, "throw")
Tuning.Lab.Ahead = -40 -- on the player's side of the others, which are 40 studs ahead of it
send("Lab", "spawn", { "Streptococcus" }, 1)
Tuning.Lab.Ahead = 40
list[4] = liveEnemies()[4]
hookKill(list[4], 0)
local thrown = workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("Corpse")
local from = thrown.Position
step(0.1)
assert((thrown.Position - from).Magnitude > 10 and #liveEnemies() == 3)
for _ = 1, 15 do
	step(0.1)
end
assert(not thrown.Parent, "it must burst")
local burst = 0
for _, enemy in list do
	burst += if not enemy.Parent or hpBar(enemy) < 1 then 1 else 0
end
assert(burst > 1, "the burst must hurt somebody else")

-- Whoever the burst kills is thrown on, at the closest one that is left.
list = perkLab("NKT", 5, "throw")
send("Lab", "clear")
local gapWas = Tuning.Lab.Ahead
local row = {}
for i, kind in { "Streptococcus", "CandidaBud", "Klebsiella" } do
	Tuning.Lab.Ahead = 10 + i * 40
	send("Lab", "spawn", { kind }, 1)
	row[i] = liveEnemies()[i]
end
Tuning.Lab.Ahead = gapWas
hookKill(row[1], 0)
for _ = 1, 30 do
	step(0.1)
end
assert(not row[2].Parent and hpBar(row[3]) < 1, "the bud must be thrown on at the last one")

list = perkLab("NKT", 3, "wall_hunter")
step(1)
shoot(nil)
step(0.6)
assert(player:GetAttribute("Ammo") == 6, "in the air a shell loads by itself")

list = lab("NKT", "chain_hook")
moveTo(list[2], Vector3.new(0, 0, 30))
hookFrom(list[2], 30)
for _ = 1, 10 do
	if list[2].Parent then
		step(0.7)
		if not list[2]:GetAttribute("HookedBy") then
			step(7)
			hookFrom(list[2], 30)
		end
		shoot(weak(list[2]))
	end
end
assert(list[1]:GetAttribute("HookedBy") == 1 or list[3]:GetAttribute("HookedBy") == 1)

list = lab("NKT", "meat_grinder")
killWith(body(list[1]))
step(0.1)
assert(player:GetAttribute("ExtraPellets") == P.GrindPellets)
step(P.GrindTime)
step(0.1)
assert(player:GetAttribute("ExtraPellets") == 0)

-- Level 9 guns: same ammo types, other numbers, and the usual gun comes back.
local function hurtCount(dummies)
	local n = 0
	for _, enemy in dummies do
		n += if not enemy.Parent or hpBar(enemy) < 1 then 1 else 0
	end
	return n
end
local function shootFrom(at, dir)
	rayTarget = nil
	root().Position = at
	char:FindFirstChild("Head").Position = at
	send("FireShot", at, dir)
end
list = perkLab("Macrophage", 9, "macrophage_mortar")
assert(player:GetAttribute("Gun") == "macrophage_mortar" and player:GetAttribute("MaxAmmo") == 6)
shootFrom(body(list[2]).Position + Vector3.new(0, 1, 25), -Vector3.zAxis)
assert(hurtCount(list) == 0, "the glob has to fly there first")
for _ = 1, 10 do
	step(0.05)
end
assert(hurtCount(list) >= 1 and hpBar(list[2]) < 1)
send("SwitchAmmo", "Repair")
hum.Health = 40
step(1)
shootFrom(Vector3.new(0, 0, 400), -Vector3.zAxis)
rayTarget = newInst("Part", "Flesh")
rayTarget.Position = Vector3.new(0, 0, 392)
step(0.05)
rayTarget = nil
assert(hum.Health > 40, "a repair glob heals its owner too")
local patient = newInst("Model", "AllyDummy")
patient:SetAttribute("IsAllyDummy", true)
local belly, life = newInst("Part"), newInst("Humanoid")
belly.Position = Vector3.new(100, 0, 392)
life.Health, life.MaxHealth = 50, 100
belly.Parent, life.Parent, patient.Parent = patient, patient, workspace
step(1)
shootFrom(Vector3.new(100, 0, 400), -Vector3.zAxis)
rayTarget = belly
step(0.05)
rayTarget = nil
assert(life.Health > 50, "and the lab's patient")
send("ChoosePerk", "Macrophage", 9, "")
assert(player:GetAttribute("Gun") == "" and player:GetAttribute("MaxAmmo") ~= 5)

list = perkLab("Neutrophil", 9, "neutrophil_spray")
moveTo(list[2], Vector3.zero)
local behind = root().Position
local extra = Vector3.new(0, 0, 14)
shootFrom(behind + extra * 2, -Vector3.zAxis)
assert(hpBar(list[2]) < 1, "the spray reaches 28 studs")
step(1)
local sprayed = hpBar(list[2])
shootFrom(behind + extra * 4, -Vector3.zAxis)
step(1)
shootFrom(behind + extra, Vector3.zAxis)
assert(hpBar(list[2]) == sprayed, "not out of range, and not behind the player")

list = perkLab("NKT", 9, "nkt_double")
assert(player:GetAttribute("MaxAmmo") == 2)
send("Lab", "class", "BCell")
assert(player:GetAttribute("Gun") == "", "another class has its own gun")

-- Level 10. Each ultimate does its one thing, and then has to recover.
local function ult(class, id, ...)
	local dummies = perkLab(class, 10, id, ...)
	assert(player:GetAttribute("Ultimate") == id)
	moveTo(dummies[2], Vector3.new(0, 0, 30))
	step(0.1)
	return dummies
end
local function useUlt()
	send("UseUltimate", root().Position, -Vector3.zAxis)
end
local function run(seconds)
	for _ = 1, math.round(seconds / 0.1) do
		step(0.1)
	end
end

list = ult("Macrophage", "fever", "Entamoeba")
useUlt()
assert(remaining("UltUntil") == P.FeverTime and remaining("UltReadyAt") >= P.FeverTime)
run(2)
assert(hpBar(list[4]) < 1 and list[4]:GetAttribute("IsSlowed"), "a fever slows and burns")
run(P.FeverTime + 4)
local cooled = hpBar(list[4])
run(1)
assert(hpBar(list[4]) == cooled and not list[4]:GetAttribute("IsSlowed"), "and then it is over")
local readyAgain = player:GetAttribute("UltReadyAt")
useUlt()
useUlt()
assert(player:GetAttribute("UltReadyAt") - workspace:GetServerTimeNow() >= P.FeverTime)
assert(readyAgain < player:GetAttribute("UltReadyAt"))

list = ult("Macrophage", "swallow", "EColi", "EColi")
away()
useUlt()
assert(remaining("UltReadyAt") <= 0, "nobody near: it costs nothing")
assert(cue == "NOBODY IN REACH")
moveTo(list[2], Vector3.new(0, 0, 10))
useUlt()
local eaten = 5 - #liveEnemies()
step(0.1)
assert(
	eaten >= 1
		and chip("swallow") == eaten
		and select(2, string.gsub(player:GetAttribute("Chips"), "swallow", "")) == 1
)
send("Lab", "spawn", { "Klebsiella" }, 1)
local victim = liveEnemies()[#liveEnemies()]
step(1)
shootFrom(body(victim).Position + Vector3.new(0, 1, 30), -Vector3.zAxis)
assert(chip("swallow") == eaten and hpBar(victim) == 1, "shooting does not spit")
assert(remaining("UltReadyAt") > 0)
send("UseUltimate", body(victim).Position + Vector3.new(0, 1, 30), -Vector3.zAxis)
run(1)
assert(not victim.Parent or hpBar(victim) < 1, "the same key spits it all out")
step(0.1)
assert(chip("swallow") == 0)

list = ult("Macrophage", "regenerate")
hum.Health = 12
useUlt()
assert(hum.Health == hum.MaxHealth)

list = ult("Neutrophil", "great_net")
hum.Health = hum.MaxHealth * P.BloodCost
useUlt()
assert(remaining("UltReadyAt") <= 0, "it may not cost the last of your health")
hum.Health = hum.MaxHealth
useUlt()
assert(hum.Health == hum.MaxHealth * (1 - P.BloodCost))
step(0.1)
step(0.1)
assert(list[2]:GetAttribute("IsRooted"))
run(P.NetTime + 0.5)
assert(not list[2]:GetAttribute("IsRooted"))

list = ult("Neutrophil", "swarm_call", "Klebsiella")
useUlt()
local cells = 0
for _, part in workspace:FindFirstChild("ImmuneActiveFx"):GetChildren() do
	cells += if part.Name == "HunterCell" then 1 else 0
end
assert(cells == P.SwarmCells)
run(P.SwarmTime + 0.5)
assert(
	#liveEnemies() < 4
		and not workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("HunterCell")
)

list = ult("Neutrophil", "overdrive")
useUlt()
local loaded = player:GetAttribute("Ammo")
local lasts = player:GetAttribute("UltUntil")
step(0.1)
shoot(nil)
assert(player:GetAttribute("Ammo") == loaded, "it never runs dry")
killWith(weak(list[1]))
assert(player:GetAttribute("UltUntil") > lasts, "a kill adds time")

list = ult("BCell", "antibody_storm")
useUlt()
local mid = body(list[2]).Position
step(1)
shootFrom(mid + Vector3.new(0, 1, 90), -Vector3.zAxis)
assert(hurtCount(list) == 3, "everybody in view is hit")

list = ult("BCell", "plasma_turret", "Klebsiella")
useUlt()
run(P.TurretEvery + 0.1)
assert(hurtCount(list) == 1 + P.TurretBounces, "its shots bounce on")
assert(list[2]:GetAttribute("IsSlowed"))
run(P.TurretTime - 1.5)
run(1.5)
assert(not workspace:FindFirstChild("ImmuneActiveFx"):FindFirstChild("PlasmaTurret"))

list = ult("BCell", "perfect_match")
useUlt()
step(0.1)
step(0.1)
assert(list[1]:GetAttribute("IsSlowed") and list[3]:GetAttribute("IsSlowed"))

list = ult("NKT", "death_grip")
moveTo(list[2], Vector3.new(0, 0, 40))
useUlt()
for _, enemy in list do
	assert(enemy:GetAttribute("HookedBy") == 1)
end
run(0.6)
for _, enemy in list do
	assert((body(enemy).Position - root().Position).Magnitude < 20, "they all end up in front")
end

list = ult("NKT", "rip_cord")
useUlt()
hookFrom(list[2], 40)
assert(remaining("AbilityReadyAt") <= 0, "no cooldown while it lasts")
run(P.CordTime)
hookFrom(list[2], 40)
assert(remaining("AbilityReadyAt") > 0)

list = ult("NKT", "execution", "EColi", "EColi", "EColi", "EColi", "EColi")
useUlt()
step(0.1)
assert(fired.Fx[1] == "leap" or #liveEnemies() < 8)
run(6)
assert(#liveEnemies() == 0, `six leaps and one more for every kill: {#liveEnemies()} left`)
assert(remaining("UltUntil") <= 0)

print("test_game_server ok")

-- NKT hook: a hooked enemy must end up at the player's face, terrain must reel the player to the hit point,
-- and a miss must not cost the cooldown.
boot({ kind = "lab", stageId = "heart", squad = 1 })
send("Lab", "class", "NKT")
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
		comfort = {
			["1"] = {
				ComfortStill = true,
				ComfortSmooth = true,
				ComfortNumbers = "large",
				ComfortBorder = 7,
			},
		},
	})
	step(0.1)
	step(3)
	step(1)
	assert(workspace:GetAttribute("ArenaStill") and player:GetAttribute("ComfortSmooth"))
	assert(player:GetAttribute("ComfortNumbers") == "large", "the switches travel along")
	assert(player:GetAttribute("ComfortBorder") == "thick", "forged ones do not")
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
earnCard()
assert(phase() == "Adaptation")
fired.OfferAdaptations = nil
send("RerollAdaptations")
assert(fired.OfferAdaptations and player:GetAttribute("Rerolls") == 1)
send("RerollAdaptations")
send("RerollAdaptations")
assert(player:GetAttribute("Rerolls") == 0)
print("test_game_server progress ok")

-- Perks that need real attackers, with progress from the store.
local function matchAs(class, level, perk)
	store = {
		User_1 = {
			dna = { [class] = 1e5 },
			picks = { [class] = { [tostring(level)] = perk } },
			comfort = {},
		},
	}
	spawnPos = Vector3.new(300, 0, 300)
	startMatch(class)
	step(1)
	assert(player:GetAttribute("Perks") == perk)
	return liveEnemies()[1]
end
-- In a wave Second Wind adds to the usual drain, but only down to the last of your health.
store = { User_1 = { dna = { Neutrophil = 1e5 }, picks = {}, comfort = {} } }
offerIds = { "second_wind" }
startMatch("Neutrophil")
earnCard()
send("PickAdaptation", "second_wind")
step(11)
step(1)
hum.Health = 80
step(1)
assert(hum.Health < 80, "it drains until the first kill")
prey = liveEnemies()[1]
while prey.Parent do
	step(0.1)
	shoot(weak(prey))
end
hum.Health = 80
step(1)
assert(math.abs(80 - hum.Health - 4 * (1 + P.WindDrain)) < 0.01, `{80 - hum.Health} in a second`)
hum.Health = 100 * P.WindLow
step(1)
assert(math.abs(100 * P.WindLow - hum.Health - 4) < 0.01, "the extra drain stops there")

-- A skin from a hooked kill takes the next bite, and only that one.
matchAs("NKT", 3, "flesh_shield")
prey = liveEnemies()[1]
while prey.Parent do
	if not prey:GetAttribute("HookedBy") then
		step(7)
		hookFrom(prey, 20)
	end
	step(0.5)
	shoot(weak(prey))
end
step(0.1)
assert(chip("flesh_shield") == 1)
hum.Health = 100
fired.Fx = nil
local flashed = false
for _ = 1, 300 do
	flashed = flashed or (fired.Fx ~= nil and fired.Fx[1] == "hurt")
	if chip("flesh_shield") == 0 then
		break
	end
	local near = liveEnemies()[1]
	if near then
		root().Position = body(near).Position + Vector3.new(0, 0, 4)
	end
	step(0.1)
end
assert(chip("flesh_shield") == 0 and hum.Health == 100, "the skin takes the bite")
assert(not flashed, "a blocked bite must not flash the screen")
for _ = 1, 40 do
	root().Position = body(liveEnemies()[1]).Position + Vector3.new(0, 0, 4)
	step(0.1)
	flashed = flashed or fired.Fx[1] == "hurt"
end
assert(hum.Health < 100 and flashed)

-- Enemy bolts become ammo while the shield is up.
matchAs("Macrophage", 5, "opsonin_shield")
Tuning.Waves.Ranged = 1 -- nobody shoots in the first wave, everybody in the second
clearWave()
step(3)
step(1)
assert(liveEnemies()[1].Name == "EColi")
send("SwitchAmmo", "Repair")
for _ = 1, 5 do
	step(0.3)
	shoot(nil)
end
local rounds = player:GetAttribute("Ammo")
send("Moved", "aim")
local caught = false
for _ = 1, 400 do
	step(0.05)
	local facing = char:FindFirstChild("HumanoidRootPart")
	local folder = workspace:FindFirstChild("ImmuneActiveFx")
	local bolt = folder and folder:FindFirstChild("EnemyBioBolt")
	local near = liveEnemies()[1]
	if bolt then
		facing.CFrame = CFrame.lookAt(bolt.Position + Vector3.new(0, 0, 6), bolt.Position)
	elseif near then
		facing.Position = near:FindFirstChild("Body").Position + Vector3.new(0, 0, 20)
	end
	if player:GetAttribute("Ammo") > rounds then
		caught = true
		break
	end
end
assert(caught, "the shield must turn a bolt into rounds")
Tuning.Waves.Ranged = 0.08

-- A biter stays in front of the player and is not thrown about by the rescue for stuck enemies.
startMatch("Macrophage")
step(1)
local biter = liveEnemies()[1]
root().Position = body(biter).Position + Vector3.new(0, 0, 20)
local bitten = false
for _ = 1, 400 do
	step(0.05)
	bitten = hum.Health < 100
	if bitten then
		break
	end
end
assert(bitten)
for _ = 1, 40 do
	step(0.05) -- it bites from the edge of its reach, then comes closer
end
for _ = 1, 60 do
	hum.Health = 100
	local was = body(biter).Position
	step(0.05)
	local gap = (body(biter).Position - root().Position).Magnitude
	assert(gap > 4 and gap < 9.5, `bites from {gap} studs`)
	assert((body(biter).Position - was).Magnitude < 2, "it must not jump")
end

-- The special enemies, each alone in a heart.
local heart = Stages.getById("heart")
local mix = heart.mix
local E = Tuning.Enemies
local function only(id)
	heart.mix = { { id = id, from = 1, share = 1 } }
	store, spawnPos = {}, Vector3.new(300, 0, 300)
	startMatch("Macrophage")
	step(1)
	return liveEnemies()
end

-- A dead Candida leaves buds, buds leave nothing.
local candida = only("Candida")[1]
local count = #liveEnemies()
killWith(body(candida))
local buds = 0
for _, enemy in liveEnemies() do
	buds += if enemy.Name == "CandidaBud" then 1 else 0
end
assert(buds == E.Buds and #liveEnemies() >= count - 1 + E.Buds, `{buds} buds`)
clearWave()
assert(phase() == "Waiting", "the wave ends once the buds are gone")

-- Aspergillus swells before it goes off: whoever leaves in time is safe, whoever stays is not.
for _, stays in { false, true } do
	local bomber = only("Aspergillus")[1]
	hum.Health = 100
	for _ = 1, 10 do
		if bomber:GetAttribute("BurstAt") then
			break
		end
		root().Position = body(bomber).Position + Vector3.new(0, 0, E.BurstReach - 3)
		step(0.05)
	end
	assert(bomber:GetAttribute("BurstAt") and hum.Health == 100)
	if not stays then
		root().Position += Vector3.new(0, 0, 60)
	end
	for _ = 1, 20 do
		step(0.05)
	end
	assert(not bomber.Parent and (hum.Health < 100) == stays)
end

-- Shot in time, it takes its neighbours along.
list = lab("Macrophage", "sticky_pseudopods", "Aspergillus", "Staphylococcus")
assert(apart(list[4], list[5]) < E.BurstRadius, "this test needs neighbours")
killWith(body(list[4]))
assert(hpBar(list[5]) < 1 and hum.Health == 100, "its burst hurts its own kind, not the players")

-- Trypanosoma stares first, then comes much faster than it swims, in a straight line.
local tryp = only("Trypanosoma")[1]
root().Position = body(tryp).Position + Vector3.new(0, 0, E.ChargeReach - 10)
step(0.05)
local still = body(tryp).Position
step(0.2)
assert((body(tryp).Position - still).Magnitude < 3, "it aims before it charges")
for _ = 1, 12 do
	step(0.05)
end
local from = body(tryp).Position
for _ = 1, 5 do
	step(0.05)
end
local speed = (body(tryp).Position - from).Magnitude / 0.25
assert(speed > E.ChargeSpeed * 0.7, `charges at {speed} studs a second`)
heart.mix = mix

-- Overdrive takes the bites but never the last point of health.
matchAs("Neutrophil", 10, "overdrive")
send("UseUltimate", root().Position, Vector3.zAxis)
assert(remaining("UltUntil") > 0)
hum.Health = 2
for _ = 1, 50 do
	local near = liveEnemies()[1]
	if near then
		root().Position = body(near).Position + Vector3.new(0, 0, 4)
	end
	step(0.1)
end
assert(remaining("UltUntil") > 0 and hum.Health == 1, `bitten, but alive: {hum.Health}`)

-- Death Grip: nothing hurts while it holds, and then it does again.
matchAs("NKT", 10, "death_grip")
root().Position = body(liveEnemies()[1]).Position + Vector3.new(0, 0, 20)
send("UseUltimate", root().Position, Vector3.zAxis)
assert(remaining("UltUntil") == P.GripGuard)
hum.Health = 100
for i = 1, 80 do
	local near = liveEnemies()[1]
	if near and not near:GetAttribute("HookedBy") then
		root().Position = body(near).Position + Vector3.new(0, 0, 4)
	end
	step(0.1)
	assert(hum.Health == 100 or remaining("UltUntil") <= 0, "hurt during Death Grip")
end
assert(hum.Health < 100, "this test needs a bite")

-- A giant draws enemies from further away.
store, offerIds, spawnPos = {}, { "giant_cell" }, Vector3.new(300, 0, 300)
startMatch("Macrophage")
earnCard()
send("PickAdaptation", "giant_cell")
step(11)
local function follows()
	local enemy = liveEnemies()[1]
	local side = Vector3.new(24, 0, 24) -- 34 studs away, on the far side from the organ
	hum.Health = 100
	root().Position = body(enemy).Position + side
	step(0.5)
	return (body(enemy).Position - root().Position).Magnitude < side.Magnitude
end
step(1)
assert(not follows(), "too far away for an ordinary cell")
for _ = 1, 6 do
	killWith(weak(liveEnemies()[1]))
	step(0.5)
end
assert(chip("giant_cell") >= 4 and follows(), "a giant is noticed from further away")

-- A perk that has left the game counts as no choice at all.
store = {
	User_1 = {
		dna = { Macrophage = 1e5 },
		picks = { Macrophage = { ["3"] = "bedside_manner", ["5"] = "tissue_graft" } },
		comfort = {},
	},
}
boot({ kind = "match", stageId = "lungs", squad = 1, classes = { ["1"] = "Macrophage" } })
step(0.1)
assert(player:GetAttribute("Perks") == "tissue_graft", player:GetAttribute("Perks"))

-- Regenerate calls a dead teammate back at once.
store = {
	User_1 = {
		dna = { Macrophage = 1e5 },
		picks = { Macrophage = { ["10"] = "regenerate" } },
		comfort = {},
	},
}
boot({ kind = "match", stageId = "lungs", squad = 2, classes = { ["1"] = "Macrophage" } }, 2)
step(0.1)
step(3)
squad[2].CharacterAdded.fire(squad[2].Character)
squad[2].LoadCharacter = function() end
squad[2].Character:FindFirstChild("Humanoid").Died.fire()
step(0.1)
assert(phase() == "Wave" and squad[2]:GetAttribute("IsDead"))
send("UseUltimate", root().Position, Vector3.zAxis)
step(0.1)
assert(not squad[2]:GetAttribute("IsDead"))
-- The objectives. A wave waits for its own; the cards come only from winning.
local TO = Tuning.Objectives
local function objective(id, class)
	store, spawnPos, offerIds = {}, Vector3.new(300, 0, 300), { "giant_cell" }
	startMatch(class or "Macrophage")
	stand(player, Vector3.new(0, 0, 40))
	toObjective(id)
	hum.Health = 100
end
local function dna()
	return player:GetAttribute("Dna_Macrophage")
end
local function result()
	return workspace:GetAttribute("ObjectiveResult")
end
local function named(id)
	local out = {}
	for _, enemy in liveEnemies() do
		if enemy.Name == id then
			table.insert(out, enemy)
		end
	end
	return out
end

-- Hemorrhage: open wounds bleed, shots and hands close them, and nobody clears the room first.
objective("hemorrhage")
assert(#usables() == TO.Wounds)
local organHp = workspace:GetAttribute("OrganHp")
for _ = 1, 10 do
	step(0.5)
end
local bled = organHp - workspace:GetAttribute("OrganHp")
-- The organ mends 1 HP a second meanwhile.
local lost = 5 * (TO.Wounds * TO.WoundBleed * Difficulty.of("heart").harm - 1)
assert(math.abs(bled - lost) <= 1.5, `bled {bled}`)
usables()[1].prompt.Triggered.fire(player) -- from the other side of the room
assert(#usables() == TO.Wounds, "a forged use from far away must not count")
for _ = 1, 60 do
	if #usables() < TO.Wounds then
		break
	end
	step(0.5)
	local wound = usables()[1].part
	char:FindFirstChild("Head").Position = wound.Position - Vector3.zAxis * 30
	shoot(nil)
end
assert(#usables() < TO.Wounds, "shots must close a wound")
for _ = 1, 400 do
	if #workspace:GetChildren() == 0 or result() ~= "" then
		break
	end
	step(0.1)
	for _, enemy in liveEnemies() do
		killWith(weak(enemy))
	end
end
assert(result() == "lost", "time runs out")
clearWave()
assert(phase() == "Waiting" and player:GetAttribute("Rerolls") == 1, "a loss brings one reroll")
assert(workspace:GetAttribute("OwnedAdaptationIds") == nil)

-- Reinforcements keep a wave going but are worth nothing.
objective("second_front")
local function killAll()
	for _, enemy in liveEnemies() do
		killWith(weak(enemy))
	end
end
while workspace:GetAttribute("RemainingSpawns") > 0 do
	step(0.1)
	killAll()
end
killAll() -- the last ones of the wave itself
step(3)
assert(#liveEnemies() > 0 and phase() == "Wave", "reinforcements must keep coming")
local paid = dna()
assert(paid > 0)
killAll()
assert(dna() == paid, "stalling must not pay")
for _ = 1, 800 do
	if result() ~= "" then
		break
	end
	step(0.1)
	killAll()
end
assert(result() == "won", "the lymph node lasted")
clearWave()
assert(phase() == "Adaptation")

-- Half of the enemies go for the lymph node, and it falls if nobody helps.
TO.FrontHealth = 50 -- the organ is so far away here that few reinforcements come
objective("second_front")
local node = workspace:FindFirstChild("ImmuneObjective"):GetChildren()[1]
spawnPos = node.Position + Vector3.new(30, 0, 0)
stand(player, Vector3.new(0, 0, -400))
for _ = 1, 600 do
	if result() ~= "" then
		break
	end
	step(0.1)
end
assert(result() == "lost", `node: {node:GetAttribute("Health")}`)

-- Oxygen Run: full hands use no ability, a hard hit empties them, the organ takes the cell.
objective("oxygen_run")
use(usables()[1])
assert(player:GetAttribute("Carrying"))
cue = nil
send("UseAbility", root().Position, Vector3.zAxis)
assert(cue == "YOUR HANDS ARE FULL")
assert(workspace:GetAttribute("ObjectiveTask") == `0 of {TO.Cells} red cells delivered`)
player.CharacterAdded.fire(char)
hum.Health = 0
hum.Died.fire()
step(0.1)
assert(not player:GetAttribute("Carrying"), "the dead carry nothing")
assert(#usables() == TO.Arteries + 1, "the cell must lie where it fell")

-- Small bites are fine, a hard hit is not.
for _, limit in { 1000, 1 } do
	TO.CellDrop = limit
	objective("oxygen_run")
	use(usables()[1])
	spawnPos = root().Position + Vector3.new(4, 0, 0)
	local before = hum.Health
	for _ = 1, 60 do
		step(0.1)
		if hum.Health < before then
			break
		end
	end
	assert(hum.Health < before, "this test needs a bite")
	assert((player:GetAttribute("Carrying") == true) == (limit == 1000), `drop at {limit}`)
end
TO.CellDrop = 15

objective("oxygen_run")
for n = 1, TO.Cells do
	use(usables()[1])
	stand(player, Vector3.new(-500, 0, -495))
	step(0.1)
	assert(not player:GetAttribute("Carrying"))
	assert(n == TO.Cells or string.find(workspace:GetAttribute("ObjectiveTask"), `{n} of`))
end
assert(result() == "won")

-- Tumor: it divides, only the first cells pay, all dead wins, too many loses.
TO.Divide, TO.DivideFirst = 1000, 1000 -- so that only the spreading adds cells
objective("tumor")
paid = dna()
for spread = 0, TO.Spreads do
	assert(result() == "", "killing them all at once must not end it")
	local cells = named("TumorCell")
	assert(#cells == TO.Seeds + spread * TO.SpreadMore, `{#cells} cells after spreading {spread}x`)
	for _, cell in cells do
		killWith(weak(cell))
	end
	step(0.1)
end
TO.Divide, TO.DivideFirst = 14, 2.5
assert(dna() > paid and result() == "won")

-- However fast you are, each cell that has just come divides before you have been to all of them.
objective("tumor")
step(0.1)
local first = #named("TumorCell")
for _ = 1, 35 do
	step(0.1)
end
assert(#named("TumorCell") == first * 2, `{#named("TumorCell")} of {first}`)

-- The stand-in for random() always says the middle, so a cell can only divide to one side.
objective("tumor")
TO.TumorMost = 5
objective("tumor")
for _ = 1, 400 do
	if result() ~= "" then
		break
	end
	step(0.1)
end
assert(result() == "lost", "they fill the room")
assert(#named("TumorCell") == 0, "the rest must not block the wave")
TO.TumorMost = 16
clearWave()
assert(phase() == "Waiting")

-- Gene Splice: the right partner fills a gap, a wrong one costs time.
local GOES_WITH = { A = "T", T = "A", C = "G", G = "C" }
local function asked()
	return string.sub(workspace:GetAttribute("ObjectiveTask"), -2, -2)
end
local function pad(base)
	for _, thing in usables() do
		if thing.prompt.ActionText == `PLACE {base}` then
			return thing
		end
	end
	error("no such base")
end
for _, copy in { "DNA", "RNA copy" } do
	TO.RnaChance = if copy == "DNA" then 0 else 1
	GOES_WITH.A = if copy == "DNA" then "T" else "U" -- RNA has no T
	objective("gene_splice")
	assert(#usables() == 4)
	local ends = workspace:GetAttribute("ObjectiveEndsAt")
	step(0.5)
	use(pad(if GOES_WITH[asked()] == "C" then "G" else "C"))
	assert(
		workspace:GetAttribute("ObjectiveEndsAt") == ends - TO.GapSlip
			and string.find(cue, "MUTATION")
	)
	local gaps =
		tonumber(string.match(workspace:GetAttribute("ObjectiveTask"), `^{copy}: 0 of (%d+)`))
	assert(gaps >= TO.Gaps)
	for i = 1, gaps do
		assert(result() == "")
		step(0.5)
		local before = asked()
		use(pad(GOES_WITH[before]))
		step(0.01)
		if i < gaps then
			assert(asked() ~= before, "you always have to move")
			use(pad(GOES_WITH[before]))
			assert(
				workspace:GetAttribute("ObjectiveEndsAt") == ends - TO.GapSlip,
				"a double press is no mistake"
			)
		end
	end
	assert(result() == "won")
end

-- Nerve Relay: the signal goes on when the next nerve is reached in time, and falls back when it is not.
math.randomseed(3)
roll = math.random -- otherwise all nerves would stand in one place
objective("nerve_relay")
local function takeable()
	local out = {}
	for _, thing in usables() do
		if thing.prompt.Enabled then
			table.insert(out, thing)
		end
	end
	return out
end
local nerves = usables()
assert(#nerves > TO.Nerves and #takeable() == 1)
use(takeable()[1])
step(0.1)
assert(#takeable() == 0)
for _ = 1, 200 do
	step(0.1)
	hum.Health = 100
	if #takeable() > 0 then
		break
	end
end
assert(takeable()[1] == nil or takeable()[1].part == nerves[1].part)
assert(#takeable() == 1 and cue == "THE SIGNAL FADED")
use(takeable()[1])
for i = 2, #nerves do
	assert(result() == "")
	root().Position = nerves[i].part.Position
	step(0.1)
end
assert(result() == "won")

roll = nil

-- Plaque: it grows back when nobody shoots, and steady fire breaks it.
objective("plaque")
local function deposits()
	return workspace:FindFirstChild("ImmuneObjective"):GetChildren()
end
local function shootAt(part)
	local at = part.Position + Vector3.new(0, 0, 30)
	root().Position = at
	char:FindFirstChild("Head").Position = at
	send("SwitchAmmo", "Phagocyte")
	send("FireShot", at, -Vector3.zAxis)
end
assert(#deposits() >= TO.Plaques)
local first = deposits()[1]
shootAt(first)
step(0.1)
local after = first:GetAttribute("Health")
assert(after and after < 1)
step(TO.PlaqueWait + 0.2)
for _ = 1, 20 do
	step(0.1)
end
assert(first:GetAttribute("Health") == nil, "it must grow back")
TO.PlaqueHealth = 20
for _, one in deposits() do
	for _ = 1, 4 do
		if one.Parent then
			step(1)
			shootAt(one)
		end
	end
end
step(0.1)
TO.PlaqueHealth = 480
assert(result() == "won")

-- Pacemaker: only somebody close steadies it, and the beats hurt whoever stays on the ground.
objective("pacemaker")
local pacer = workspace:FindFirstChild("ImmuneObjective"):GetChildren()[1]
local function wait(seconds, from)
	for _ = 1, seconds * 10 do
		root().Position = from()
		char:FindFirstChild("Head").Position = root().Position
		for _, enemy in liveEnemies() do
			enemy.Parent = workspace
		end
		step(0.1)
	end
end
wait(2, function()
	return pacer.Position + Vector3.new(80, 0, 0)
end)
assert(pacer:GetAttribute("Health") == 0, "it needs somebody close")
fired = {}
wait(2, function()
	return pacer.Position + Vector3.new(12, 60, 0)
end)
local steady = pacer:GetAttribute("Health")
assert(math.abs(steady - 2 / TO.PaceHold) < 0.01, `{steady}`)
hum.Health = 100
rayTarget = newInst("Part", "Ground") -- something under the feet
rayTarget.Position = Vector3.zero
wait(8, function()
	hum.Health = 100
	return pacer.Position + Vector3.new(12, 3, 0)
end)
rayTarget = nil
assert(
	pacer:GetAttribute("Health") < steady + 8 / TO.PaceHold - TO.PaceSlip,
	"a beat must cost progress"
)
wait(TO.PaceHold, function()
	hum.Health = 100
	return if pacer.Parent then pacer.Position + Vector3.new(12, 60, 0) else Vector3.zero
end)
assert(result() == "won")

-- The testing lab starts any of them, without a wave and without a reward.
for _, def in Objectives.LIST do
	boot({ kind = "lab", stageId = "heart", squad = 1 })
	local rerolls = player:GetAttribute("Rerolls")
	send("Lab", "objective", def.id)
	assert(workspace:GetAttribute("Objective") == def.id)
	for _ = 1, 20 do
		step(0.1)
	end
	assert(phase() == "Testing" and player:GetAttribute("Rerolls") == rerolls, def.id)
	send("Lab", "objective", "nonsense")
	assert(workspace:GetAttribute("Objective") == "" and #usables() == 0)
end
print("test_game_server objectives ok")

-- Every Macrophage card and perk triggers in an ordinary wave, for somebody who just plays.
local function playWave(id, seconds)
	local before = flashes[id] or 0
	local most = 0
	for i = 1, seconds * 5 do
		if i % 10 == 1 then
			send("SwitchAmmo", if i % 20 == 1 then "Cytokine" else "Phagocyte")
		end
		local list = liveEnemies()
		local enemy = list[i % 2 + 1] or list[1]
		if enemy then
			moveTo(enemy, Vector3.new(0, 0, 14))
			char:FindFirstChild("Head").Position = root().Position
			shoot(if i % 3 == 0 then weak(enemy) else body(enemy))
		end
		if i % 25 == 0 then
			send("UseAbility", root().Position, Vector3.zAxis)
		end
		hum.Health = 60
		step(0.2)
		most = math.max(most, chip(id))
		if (flashes[id] or 0) > before then
			return true, most
		end
	end
	return false, most
end
local quiet = {}
for _, card in Adaptations.getForClass("Macrophage") do
	if card.team then
		continue
	end
	store = {}
	offerIds = { card.id }
	startMatch("Macrophage")
	earnCard()
	send("PickAdaptation", card.id)
	step(11)
	local worked, most = playWave(card.id, 60)
	if not worked and most == 0 then
		table.insert(quiet, card.id)
	end
end
for level, ids in { [3] = { "engulf", "combo_chamber" }, [5] = { "ligand_beacon" } } do
	for _, id in ids do
		matchAs("Macrophage", level, id)
		local worked, most = playWave(id, 60)
		if not worked and most == 0 then
			table.insert(quiet, id)
		end
	end
end
assert(#quiet == 0, table.concat(quiet, " "))

-- A chip that nothing ever lights would look like a broken card.
local source = ""
for _, name in
	{ "GameServer.server", "Status", "MacrophageKit", "NeutrophilKit", "BCellKit", "NKTKit" }
do
	source ..= fs.readFile(`src/server/{name}.luau`)
end
for id in Chips.LOOK do
	assert(
		string.find(source, `, "{id}")`, 1, true) or string.find(source, `\t{id} = `, 1, true),
		`{id} has a chip, but nothing drives it`
	)
end
for _, card in Adaptations.POOL do
	assert(Chips.LOOK[card.id] or card.id == "isotype_switch", `{card.id} has no chip`)
end
-- Every pickup and buff sound exists and belongs to a chip; it plays once when a card lights up or gains a step.
local CueTimes = require("../src/shared/CueTimes")
for id, sound in Chips.SOUND do
	assert(CueTimes[id] and Chips.LOOK[sound.card or id], `{id} has no sound or no chip`)
end
do
	local function heard(id, before, after)
		return Chips.heard(
			id,
			before and Chips.read(id .. before)[id],
			Chips.read(id .. after)[id],
			5
		)
	end
	assert(
		heard("held_breath", ":0:1.2:6.0", ":1:1:0")
			and not heard("held_breath", ":1:1:0", ":1:1:0")
	)
	assert(not heard("held_breath", nil, ":0:1.2:6.0"))
	assert(heard("giant_cell", nil, ":1:12:0") and not heard("giant_cell", ":4:12:0", ":3:12:0"))
	assert(select(2, heard("affinity_maturation", ":2:3:0", ":3:3:0")) == 1)
	assert(not heard("antigen_tag", nil, ":1:1:0")) -- comes with its flash
end
assert(not Chips.show(nil, 0) and Chips.show(Chips.read("a:2:5:9.0").a, 7))
local _, share, words =
	Chips.show(Chips.read(Chips.write("a", { have = 0, need = 6, ends = 10 })).a, 7)
assert(share == 0.5 and words == "3", "a wait fills up")
print("test_game_server perks ok")

-- The testing lab's menu.
list = lab("Macrophage", "none")
local L = Tuning.Lab
L.Gap = 14
send("Lab", "spawn", { "EColi", "Candida", "nonsense" }, 10)
assert(#liveEnemies() == 13, "ten in all, whatever the number of species")
local kinds = {}
for i, one in liveEnemies() do
	kinds[one.Name] = (kinds[one.Name] or 0) + 1
	for j, other in liveEnemies() do
		assert(i == j or apart(one, other) > 9, "they must not stand in each other")
	end
end
assert(kinds.EColi == 6 and kinds.Candida == 5 and kinds.Staphylococcus == 1)
for _, bad in { 0, -5, 7, 1e9, 0 / 0, "10" } do
	send("Lab", "spawn", { "EColi" }, bad)
end
send("Lab", "spawn", { "nonsense" }, 10)
send("Lab", "spawn", "EColi", 10)
send("Lab", "wave", "heart", "easy", 99)
send("Lab", "nonsense")
send("Lab")
assert(#liveEnemies() == 13, "bad requests must do nothing")
send("Lab", "spawn", { "EColi" }, 20)
send("Lab", "spawn", { "EColi" }, 20)
assert(#liveEnemies() == L.Most and string.find(cue, "NO ROOM"))
send("Lab", "clear")
assert(#liveEnemies() == 0)
send("Lab", "wave", "liver", "hard", 6)
assert(#liveEnemies() > 10 and #liveEnemies() <= L.Most)
kinds = {}
for _, one in liveEnemies() do
	kinds[one.Name] = true
end
assert(next(kinds, (next(kinds))), "a sample wave is mixed")

-- Still ones stay, live ones come and bite, and there is no organ to swim for.
send("Lab", "clear")
root().Position = Vector3.zero
spawnPos = Vector3.new(0, 10, -60)
send("Lab", "spawn", { "EColi" }, 1)
local one = liveEnemies()[1]
local stood = body(one).Position
run(2)
assert((body(one).Position - stood).Magnitude < 3 and hum.Health == 100)
send("Lab", "switch", "LabAlive", true)
send("Lab", "spawn", { "Trypanosoma", "Influenza" }, 5)
assert(workspace:GetAttribute("LabAlive") == true)
run(12)
assert(hum.Health < 100, "live enemies must attack")
hum.Health = 0
run(4)
send("Lab", "switch", "LabAlive", false)
send("Lab", "switch", "open", 1)
send("Lab", "clear")

-- Nobody dies when told not to, and cooldowns can be switched off.
list = perkLab("BCell", 10, "antibody_storm")
send("Lab", "switch", "LabUndying", true)
for _ = 1, 12 do
	step(1)
	shoot(weak(list[1]))
end
step(0.1)
assert(list[1].Parent and hpBar(list[1]) > 0, "it heals back to full instead of dying")
send("Lab", "switch", "LabUndying", false)
killWith(body(list[1]))
send("UseUltimate", root().Position, -Vector3.zAxis)
assert(remaining("UltReadyAt") > 0)
send("Lab", "switch", "LabFast", true)
step(0.1)
assert(remaining("UltReadyAt") <= 0)
send("Lab", "card", "crosslink_shot")
send("Lab", "noCards")
assert(player:GetAttribute("OwnedAdaptationIds") == "")

-- None of it works in a match.
startMatch("Macrophage")
send("Lab", "switch", "LabUndying", true)
send("Lab", "clear")
send("Lab", "card", "giant_cell")
assert(player:GetAttribute("OwnedAdaptationIds") ~= "giant_cell")
assert(workspace:GetAttribute("LabUndying") ~= true)
print("test_game_server lab ok")
