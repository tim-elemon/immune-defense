--!strict
-- Trips between servers. One place, three kinds of server: the public lobby, a private match and a private lab.
-- The first player to arrive decides which kind a server is, from the data their teleport carried.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Comfort =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Comfort"))

export type Kind = "lobby" | "match" | "lab"
export type Session = {
	kind: Kind,
	stageId: string,
	difficulty: string?,
	still: boolean, -- somebody in the squad wants the arena to hold still
	squad: number,
}

local ATTEMPTS = 3
local Travel = {}

-- Players who are on their way out. Beds ignore them.
Travel.leaving = {} :: { [Player]: true }
Travel.onFailed = (nil :: any) :: (player: Player) -> ()

local triesLeft: { [Player]: number } = {}
local isVip = game.PrivateServerId ~= "" and game.PrivateServerOwnerId ~= 0
local isReserved = game.PrivateServerId ~= "" and not isVip

local function dataOf(player: Player): { [string]: any }?
	local data = player:GetJoinData().TeleportData :: any
	return if typeof(data) == "table" then data else nil
end

-- Teleport data can be forged by a client, but not a place on a private server we made. Studio has no server ids.
function Travel.read(player: Player): Session
	local data = dataOf(player)
	if data and (isReserved or RunService:IsStudio()) then
		if data.kind == "match" or data.kind == "lab" then
			return {
				kind = data.kind,
				stageId = tostring(data.stageId),
				difficulty = tostring(data.difficulty),
				still = data.still == true,
				squad = math.clamp(tonumber(data.squad) or 1, 1, 4),
			}
		end
	end
	return { kind = "lobby", stageId = "heart", still = false, squad = 1 }
end

-- The switches the player came with.
function Travel.comfortOf(player: Player): { [string]: Comfort.Value }
	local data = dataOf(player)
	local all = data and data.comfort
	local mine = if typeof(all) == "table" then all[tostring(player.UserId)] else nil
	local out = {}
	for name, values in Comfort.VALUES do
		local value = if typeof(mine) == "table" then mine[name] else nil
		out[name] = if Comfort.allows(name, value) then value else values[1]
	end
	return out
end

function Travel.classOf(player: Player): string?
	local data = dataOf(player)
	local class = data and typeof(data.classes) == "table" and data.classes[tostring(player.UserId)]
	return if typeof(class) == "string" then class else nil
end

local function fail(player: Player)
	Travel.leaving[player] = nil
	triesLeft[player] = nil
	if player.Parent then
		Travel.onFailed(player)
	end
end

local function go(group: { Player }, options: TeleportOptions)
	for attempt = 1, ATTEMPTS do
		local ok, problem = pcall(function()
			TeleportService:TeleportAsync(game.PlaceId, group, options)
		end)
		if ok then
			return
		end
		warn(`Trip failed ({attempt}/{ATTEMPTS}): {problem}`)
		task.wait(1)
	end
	for _, player in group do
		fail(player)
	end
end

-- Sends the group to one server together. Yields until the trip has started or failed.
function Travel.send(group: { Player }, kind: Kind, stageId: string, difficulty: string?)
	local classes: { [string]: string } = {}
	local comfort: { [string]: { [string]: any } } = {}
	local still = false
	for _, player in group do
		Travel.leaving[player] = true
		triesLeft[player] = ATTEMPTS
		classes[tostring(player.UserId)] = tostring(player:GetAttribute("ClassId"))
		local mine = {}
		for name in Comfort.VALUES do
			mine[name] = player:GetAttribute(name)
		end
		comfort[tostring(player.UserId)] = mine
		still = still or player:GetAttribute("ComfortStill") == true
	end
	local from = group[1] and dataOf(group[1])
	-- A lobby can be somebody's own private server; remember it so the group comes back to it.
	local vip = if isVip then game.PrivateServerId else from and from.vip
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({
		kind = kind,
		stageId = stageId,
		difficulty = difficulty,
		still = still,
		squad = #group,
		classes = classes,
		comfort = comfort,
		vip = vip,
	})
	if kind ~= "lobby" then
		options.ReservedServerId = HttpService:GenerateGUID(false)
	elseif typeof(vip) == "string" then
		options.VipServerId = vip
	end
	go(group, options)
end

-- A trip can also fail after it was accepted. Try again for that one player, into the same server.
TeleportService.TeleportInitFailed:Connect(function(player, result, problem, _, options)
	warn(`{player.Name}: trip failed after it started: {result.Name} {problem}`)
	local left = (triesLeft[player] or 0) - 1
	triesLeft[player] = left
	if left <= 0 or not options then
		fail(player)
		return
	end
	if options.VipServerId ~= "" and result ~= Enum.TeleportResult.Flooded then
		options.VipServerId = "" -- its owner closed it, so any public lobby will do
	end
	task.wait(if result == Enum.TeleportResult.Flooded then 15 else 1)
	go({ player }, options)
end)

return Travel
