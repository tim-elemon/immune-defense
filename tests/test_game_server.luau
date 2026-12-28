-- Runs the real GameServer script against stand-in Roblox services, so server bugs show up without Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Adaptations = require("../src/shared/Adaptations")
local Classes = require("../src/shared/Classes")
local CombatMath = require("../src/shared/CombatMath")
local Stages = require("../src/shared/Stages")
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

-- The client's time() never matches the server's in a live game, so keep the two clocks far apart.
local SERVER_EPOCH = 1e9
local clock = 100
local spawnPos = Vector3.new(300, 0, 300)
local rayTarget = nil
local offerIds = {}

local workspace = newInst("Workspace")
function Inst.GetServerTimeNow()
	return SERVER_EPOCH + clock
end
function Inst.Raycast()
	return if rayTarget then { Instance = rayTarget, Position = rayTarget.Position } else nil
end

local heartbeat = newSignal()
local fired = {}
local remotes = setmetatable({}, {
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

local player = newInst("Player")
player.UserId = 1
player.Presence = "PlayerPresence.Connected"
local char = newInst("Model")
for _, partName in { "Head", "HumanoidRootPart" } do
	newInst("Part", partName).Parent = char
end
local hum = newInst("Humanoid")
hum.Health, hum.MaxHealth = 100, 100
hum.Parent = char
char.Parent = workspace
player.Character = char

local players = newInst("Players")
player._p.Parent = players
players.PlayerAdded, players.PlayerRemoving = newSignal(), newSignal()
function Inst.GetPlayers()
	return { player }
end
function Inst.GetPlayerFromCharacter()
	return nil
end

local organ = newInst("Part", "OrganCore")
organ.Position = Vector3.new(-500, 0, -500)
local callbacks
local arenaBuilder = {
	buildWorld = function(_, cb)
		callbacks = cb
		return {
			organPart = organ,
			obstacles = {},
			spawnPoints = {},
			wallHeight = 120,
			hubSpawnPos = Vector3.zero,
			arenaSpawnPos = Vector3.zero,
			labCenter = Vector3.zero,
			labSpawnPos = Vector3.new(0, 0, 40),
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
	Classes = Classes,
	CombatMath = CombatMath,
	Flesh = {
		floorOffset = function()
			return 0
		end,
		pose = function() end,
		setLayout = function() end,
	},
	Stages = Stages,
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
local services = {
	Players = players,
	Workspace = workspace,
	RunService = { Heartbeat = heartbeat },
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
	},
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
luau.load(fs.readFile("src/server/GameServer.server.luau"), {
	debugName = "GameServer",
	environment = env,
})()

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
callbacks.onDeploy(player)
assert(phase() == "Wave")
send("UseAbility", Vector3.zero, Vector3.zAxis)
local function remaining(attr)
	return player:GetAttribute(attr) - workspace:GetServerTimeNow()
end
assert(math.abs(remaining("AbilityReadyAt") - 14) < 0.01, "ability cooldown is not on server time")
assert(math.abs(remaining("RallyUntil") - 6) < 0.01, "rally buff is not on server time")

-- A client must not be able to drag the squad out of a wave.
send("EnterTestingLab")
assert(phase() == "Wave", "a client moved the squad to the lab mid-wave")

-- Cytokine splash whose cascade kills the rest of the pack must neither error nor double-hit.
callbacks.onReturnHub(player)
step(2)
callbacks.onEnterLab(player)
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

-- Kill scaling ignores the lab, counts in a run, and starts again next run.
send("LabSetClass", "BCell")
assert(player:GetAttribute("BCellKills") == 0, "lab kills must not feed B-Cell scaling")
callbacks.onReturnHub(player)
step(2)
offerIds = { "evasive_reload" }
callbacks.onDeploy(player)
clearWave()
assert(player:GetAttribute("BCellKills") > 0, "run kills must feed B-Cell scaling")

-- Melee hits must break the "avoid damage" adaptations.
step(3)
clearWave()
assert(phase() == "Adaptation")
send("PickAdaptation", "evasive_reload")
step(11)
assert(phase() == "Wave")
local function reloadDuration()
	shoot(nil)
	send("Reload")
	local dur = player:GetAttribute("ReloadDuration")
	step(3)
	return dur
end
local baseReload = Classes.getMode("BCell", "Antibody").reloadTime
assert(reloadDuration() < baseReload, "evasive reload should be active while undamaged")
spawnPos = char:FindFirstChild("HumanoidRootPart").Position + Vector3.new(4, 0, 0)
local hpBefore = hum.Health
step(1)
assert(hum.Health < hpBefore, "expected a melee hit")
step(1)
assert(reloadDuration() == baseReload, "a melee hit must cancel Evasive Reload")

callbacks.onReturnHub(player)
step(2)
callbacks.onDeploy(player)
assert(player:GetAttribute("BCellKills") == 0, "B-Cell scaling must reset each run")

print("test_game_server ok")

-- NKT hook: a hooked enemy must end up at the player's face, terrain must reel the player to the hit point,
-- and a miss must not cost the cooldown.
callbacks.onReturnHub(player)
step(2)
callbacks.onEnterLab(player)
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
