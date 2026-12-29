--!strict
-- Every game sound. They are synthesised by assets/audio/make_sfx.py, which refuses anything with a high pitch:
-- no squeaks, squelches or bubble pops. Never play one faster than normal, that raises its pitch.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CueTimes = require(Shared:WaitForChild("CueTimes"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local S = Tuning.Sound

local IDS = {
	gun_Macrophage = 87615039417429,
	gun_Neutrophil = 124619454588365,
	gun_BCell = 88380476225135,
	gun_NKT = 110712166520716,
	gun_macrophage_mortar = 101666682668426,
	gun_neutrophil_spray = 108465010929478,
	gun_bcell_repeater = 82676430165757,
	gun_nkt_double = 108240217792208,
	hit = 85104445466635,
	weak = 127804572967614,
	kill = 89848463272041,
	gulp = 92964814026381,
	strike_cast = 103358152944290,
	strike_hit = 108586629891199,
	whoosh = 78432040715013,
	land = 106423285688749,
	step = 127180965396646, -- a soft thud: footsteps should not crack
	reload = 70969558609542,
	hook = 124077584601916,
	heart = 89344777619476,
	lungs = 127469869554392,
	liver = 128100524990138,
	flatline = 84664650169570,
	alarm = 90291887976077,
	charge = 122859532632060,
	shock = 127992178018396,
	pulse = 82457526383421,
	beep = 79663410255395,
	chime = 77261442177365,
	vent = 106014462352099,
	room = 124400784521951,
	cues = 122598780384293, -- all pickups, buffs, hits on you and objectives in one file, see Sfx.cue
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
-- Shots, hits and kills land on top of each other. Without a limit the sum would crackle.
local limiter = Instance.new("AudioLimiter")
limiter.MaxLevel = -1
limiter.Parent = out
connect(muffle, limiter)
connect(limiter, out)

-- A few copies of each, so that the next shot does not cut off the one before it.
local VOICES = 4
local players: { [string]: { AudioPlayer } } = {}
local nextVoice: { [string]: number } = {}
for name, id in IDS do
	players[name] = {}
	nextVoice[name] = 0
	for i = 1, VOICES do
		local sound = Instance.new("AudioPlayer")
		sound.Name = `Sfx_{name}`
		sound.Asset = `rbxassetid://{id}`
		sound.Parent = Workspace
		connect(sound, muffle)
		players[name][i] = sound
	end
end

local Sfx = {}

function Sfx.play(name: string, volume: number, speed: number?)
	nextVoice[name] = nextVoice[name] % VOICES + 1
	local sound = players[name][nextVoice[name]]
	sound.Volume = volume * S.Volume
	sound.PlaybackSpeed = math.min(speed or 1, 1)
	sound.TimePosition = 0
	sound:Play()
end

-- A pickup or a buff: one piece of the file that holds them all.
function Sfx.cue(name: string, volume: number, speed: number?)
	local from, to = CueTimes[name][1], CueTimes[name][2]
	local sound = players.cues[nextVoice.cues % VOICES + 1]
	sound.PlaybackRegion = NumberRange.new(from, to)
	Sfx.play("cues", volume * S.Cards, speed)
	sound.TimePosition = from
end

-- Endless background noise.
function Sfx.loop(name: string, volume: number)
	Sfx.play(name, volume)
	players[name][nextVoice[name]].Looping = true
end

-- A sound that comes from a place: heard next to the part, gone `reach` studs away. Call the result to play it.
function Sfx.at(name: string, part: Instance, volume: number, reach: number): () -> ()
	local sound = players[name][1]:Clone()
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

-- Sounds from outside the body: dull, echoing, and high above the organ. Built the first time it is needed.
local body: AudioFilter?
function Sfx.outside(source: AudioPlayer | AudioTextToSpeech)
	if not body then
		local P = Tuning.Patient
		local above = Instance.new("Part")
		above.Name = "OutsideTheBody"
		above.Anchored, above.CanCollide, above.CanQuery, above.CanTouch = true, false, false, false
		above.Transparency = 1
		above.Size = Vector3.one
		above.Position = Vector3.new(0, P.Height, 0)
		above.Parent = Workspace
		local wall = Instance.new("AudioFilter")
		wall.FilterType = Enum.AudioFilterType.Lowpass24dB
		wall.Frequency = P.Outside
		wall.Parent = above
		local echo = Instance.new("AudioReverb")
		echo.DecayTime = 2.2
		echo.WetLevel = -5
		echo.DryLevel = -2
		echo.Parent = above
		local emitter = Instance.new("AudioEmitter")
		emitter:SetDistanceAttenuation({ [0] = 1, [P.Height] = 1, [P.Height * 3] = 0.5 })
		emitter.Parent = above
		connect(wall, echo)
		connect(echo, emitter)
		body = wall
	end
	source.Parent = Workspace
	connect(source, body :: AudioFilter)
end

-- One of the game's own sounds from outside. Call the result to play it.
function Sfx.above(name: string, volume: number): (number?) -> ()
	local sound = Instance.new("AudioPlayer")
	sound.Asset = `rbxassetid://{IDS[name]}`
	Sfx.outside(sound)
	return function(share: number?)
		sound.Volume = volume * (share or 1) * S.Volume
		sound.TimePosition = 0
		sound:Play()
	end
end

return Sfx
