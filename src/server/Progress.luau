--!strict
-- Each player's DNA, choices and comfort switches, kept between visits. DNA is only ever added to what is stored,
-- so two servers saving the same player (one left, one entered) can never undo each other.
-- Clients read it from player attributes: Dna_<class>, Picks_<class> ("3=engulf,5=swing") and ProgressState.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Progression = require(Shared:WaitForChild("Progression"))

type Saved = {
	dna: { [string]: number },
	picks: { [string]: { [string]: string } }, -- class -> level -> choice
	comfort: { [string]: boolean | string },
}
type Profile = {
	have: Saved, -- everything the player has, stored or not
	new: Saved, -- the part that is not stored yet
	loaded: boolean,
	saving: boolean,
}

local ATTEMPTS = 3
-- Studio plays with its own progress, so testing never touches a real player's.
local STORE = if RunService:IsStudio() then "Progress_Studio" else "Progress"

local Progress = {}
local profiles: { [Player]: Profile } = {}

local function blank(): Saved
	return { dna = {}, picks = {}, comfort = {} }
end

local function key(player: Player): string
	return `User_{player.UserId}`
end

-- Adds what is new to what is stored. Also used on the copy in memory.
local function merge(into: Saved, new: Saved): Saved
	for class, dna in new.dna do
		into.dna[class] = (into.dna[class] or 0) + dna
	end
	for class, picks in new.picks do
		into.picks[class] = into.picks[class] or {}
		for level, id in picks do
			into.picks[class][level] = id
		end
	end
	for name, on in new.comfort do
		into.comfort[name] = on
	end
	return into
end

local function read(stored: any): Saved
	local saved = blank()
	if typeof(stored) == "table" then
		saved.dna = stored.dna or {}
		saved.picks = stored.picks or {}
		saved.comfort = stored.comfort or {}
	end
	return saved
end

function Progress.dna(player: Player, classId: string): number
	local p = profiles[player]
	return if p then p.have.dna[classId] or 0 else 0
end

function Progress.pick(player: Player, classId: string, level: number): string?
	local p = profiles[player]
	local picks = p and p.have.picks[classId]
	local id = picks and picks[tostring(level)]
	-- A choice that has left the game counts as none.
	return if id
			and id ~= ""
			and Progression.canPick(classId, level, math.huge, id)
		then id
		else nil
end

local function show(player: Player, classId: string)
	player:SetAttribute(`Dna_{classId}`, Progress.dna(player, classId))
	local picks = {}
	for _, level in Progression.CHOICE_LEVELS do
		local id = Progress.pick(player, classId, level)
		if id then
			table.insert(picks, `{level}={id}`)
		end
	end
	player:SetAttribute(`Picks_{classId}`, table.concat(picks, ","))
end

-- Yields. Afterwards the player's attributes are set, from the store or, when it cannot be reached, from nothing.
function Progress.load(player: Player)
	local p: Profile = { have = blank(), new = blank(), loaded = false, saving = false }
	profiles[player] = p
	player:SetAttribute("ProgressState", "loading")
	for attempt = 1, ATTEMPTS do
		local ok, stored = pcall(function()
			return DataStoreService:GetDataStore(STORE):GetAsync(key(player))
		end)
		if ok then
			p.have = merge(read(stored), p.new)
			p.loaded = true
			break
		end
		warn(`Progress of {player.UserId} did not load ({attempt}/{ATTEMPTS}): {stored}`)
		task.wait(attempt)
	end
	for _, def in Classes.ROSTER do
		show(player, def.id)
	end
	player:SetAttribute("ProgressState", if p.loaded then "ready" else "offline")
end

function Progress.comfort(player: Player): { [string]: boolean | string }
	local p = profiles[player]
	return if p then p.have.comfort else {}
end

local function put(player: Player, new: Saved)
	local p = profiles[player]
	if p then
		merge(p.have, new)
		merge(p.new, new)
	end
end

function Progress.setComfort(player: Player, name: string, on: boolean | string)
	put(player, { dna = {}, picks = {}, comfort = { [name] = on } })
end

function Progress.add(player: Player, classId: string, amount: number)
	put(player, { dna = { [classId] = amount }, picks = {}, comfort = {} })
	player:SetAttribute(`Dna_{classId}`, Progress.dna(player, classId))
end

-- Choices need the real level, so they wait until the progress has loaded.
function Progress.choose(player: Player, classId: string, level: number, id: string): boolean
	local p = profiles[player]
	local dna = Progress.dna(player, classId)
	if not p or not p.loaded or not Progression.canPick(classId, level, dna, id) then
		return false
	end
	put(player, { dna = {}, picks = { [classId] = { [tostring(level)] = id } }, comfort = {} })
	show(player, classId)
	return true
end

local function saveOne(player: Player)
	local p = profiles[player]
	while p and p.saving do
		task.wait(0.1)
	end
	if not p or not (next(p.new.dna) or next(p.new.picks) or next(p.new.comfort)) then
		return
	end
	p.saving = true
	local sent = p.new
	p.new = blank() -- what is earned while the request is on its way
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE)
				:UpdateAsync(key(player), function(stored): (any, { number })
					return merge(read(stored), sent), { player.UserId }
				end)
		end)
		if ok then
			p.have = merge(read(result), p.new)
			p.saving = false
			return
		end
		warn(`Progress of {player.UserId} was not saved ({attempt}/{ATTEMPTS}): {result}`)
		task.wait(attempt)
	end
	p.new = merge(sent, p.new) -- goes along with the next save
	p.saving = false
end

-- Yields until everybody is stored, or could not be. Without a list it is everybody this server still knows.
function Progress.save(group: { Player }?)
	local list = group or {}
	if not group then
		for player in profiles do
			table.insert(list, player)
		end
	end
	local left = #list
	for _, player in list do
		task.spawn(function()
			saveOne(player)
			left -= 1
		end)
	end
	while left > 0 do
		task.wait(0.1)
	end
end

function Progress.leave(player: Player)
	saveOne(player)
	profiles[player] = nil
end

return Progress
