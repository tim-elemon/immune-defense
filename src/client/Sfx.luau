--!strict
-- Every game sound. They are synthesised by assets/audio/make_sfx.py, which refuses anything high-pitched:
-- no squeaks, squelches or bubble pops. Never play one faster than normal, that raises its pitch.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local S = require(Shared:WaitForChild("Tuning")).Sound

local IDS = {
	shoot = 101507635112563,
	hit = 121142046050665,
	weak = 113492672088595,
	kill = 94080525531435,
	whoosh = 125163890820630,
	land = 114743332448782,
	step = 121142046050665, -- the hit thud, very quiet
	reload = 94878274375814,
	hook = 77609314030167,
	heart = 97709044127805,
	lungs = 83797616565641,
	liver = 118974067183693,
}

-- Roblox's own footsteps speed up with the player, which at our run speed made them a squeak. Drop its set.
local me = Players.LocalPlayer
task.spawn(function()
	me:WaitForChild("PlayerScripts"):WaitForChild("RbxCharacterSounds"):Destroy()
	local function silence(character: Model)
		local root = character:WaitForChild("HumanoidRootPart")
		for _, sound in root:GetChildren() do
			if sound:IsA("Sound") then
				sound:Destroy()
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			silence(player.Character)
		end
	end
end)

local out = Instance.new("AudioDeviceOutput")
out.Parent = Workspace
local muffle = Instance.new("AudioFilter")
muffle.FilterType = Enum.AudioFilterType.Lowpass24dB
muffle.Frequency = S.CutAbove
muffle.Parent = out

local function connect(from: Instance, to: Instance)
	local wire = Instance.new("Wire")
	wire.SourceInstance = from
	wire.TargetInstance = to
	wire.Parent = from
end
connect(muffle, out)

local players: { [string]: AudioPlayer } = {}
for name, id in IDS do
	local sound = Instance.new("AudioPlayer")
	sound.Name = `Sfx_{name}`
	sound.Asset = `rbxassetid://{id}`
	sound.Parent = Workspace
	connect(sound, muffle)
	players[name] = sound
end

local Sfx = {}

function Sfx.play(name: string, volume: number, speed: number?)
	local sound = players[name]
	sound.Volume = volume * S.Volume
	sound.PlaybackSpeed = math.min(speed or 1, 1)
	sound.TimePosition = 0
	sound:Play()
end

return Sfx
