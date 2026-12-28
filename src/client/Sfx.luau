--!strict
-- Every game sound. They are synthesised by assets/audio/make_sfx.py, which refuses anything high-pitched:
-- no squeaks, squelches or bubble pops. Never play one faster than normal, that raises its pitch.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local S = require(Shared:WaitForChild("Tuning")).Sound

local IDS = {
	shoot = 90897126659080,
	hit = 127180965396646,
	weak = 116489201335235,
	kill = 140307617941448,
	whoosh = 71776495317051,
	land = 76997835064738,
	step = 127180965396646, -- the hit thud, very quiet
	reload = 90510651972328,
	hook = 131535615307511,
	heart = 109530376956929,
	lungs = 72234329624181,
	liver = 73598509045899,
	flatline = 84664650169570,
	beep = 79663410255395,
	chime = 77261442177365,
	vent = 106014462352099,
	room = 124400784521951,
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

-- Endless background noise.
function Sfx.loop(name: string, volume: number)
	players[name].Looping = true
	Sfx.play(name, volume)
end

-- A sound that comes from a place: heard next to the part, gone `reach` studs away. Call the result to play it.
function Sfx.at(name: string, part: Instance, volume: number, reach: number): () -> ()
	local sound = players[name]:Clone()
	sound:ClearAllChildren()
	sound.Volume = volume * S.Volume
	sound.Parent = part
	local emitter = Instance.new("AudioEmitter")
	emitter:SetDistanceAttenuation({ [0] = 1, [reach * 0.3] = 0.5, [reach] = 0 })
	emitter.Parent = part
	connect(sound, emitter)
	return function()
		sound.TimePosition = 0
		sound:Play()
	end
end

return Sfx
