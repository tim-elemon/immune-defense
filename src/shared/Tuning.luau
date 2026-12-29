--!strict
-- One place for the look-and-feel choices that are still open. Change a value, Rojo syncs, replay.
local Tuning = {}

Tuning.Touch = {
	AutoFire = false, -- starting state of the on-screen AUTO button (fires while the crosshair is on an enemy)
	SlideToggle = true, -- true: tap SLIDE and it holds until you jump or tap again; false: hold it
	AimToggle = true, -- true: tap AIM to stay zoomed; false: hold it
	FireDragLook = 1, -- how fast dragging off FIRE turns the camera (0 turns it off)
	ButtonScale = 1,
}

-- Speeds are studs per second. The hub always uses a calm HubSpeed walk without slide, dash or wall jump.
Tuning.Movement = {
	RunSpeed = 38,
	AimSpeed = 26,
	HubSpeed = 24,
	GroundAccel = 260, -- how hard the ground run starts and turns; lower feels heavier
	GroundStop = 130, -- how hard you brake when you let go of the keys; lower slides further
	AirAccel = 150, -- steering strength in the air
	-- Speed above a run fades by this share per second: 1 loses about two thirds of the extra in a second.
	GroundDrag = 1.1,
	AirDrag = 0.12,
	MaxSpeed = 95, -- sliding and jumping build up to this; a dash or a swing may go over it for a moment
	OverDrag = 2.5, -- how quickly that part above MaxSpeed fades
	WalkableSlope = 58, -- steeper ground (degrees) counts as a wall you can jump off

	JumpSpeed = 64,
	AutoHop = true, -- holding jump keeps hopping; false: one jump per press
	JumpBuffer = 0.14, -- a jump pressed this early still happens on contact
	Coyote = 0.12, -- a jump pressed this late after leaving a ledge or wall still counts
	SurfaceLift = 1, -- how much of a rising surface's speed a jump off it keeps

	SlideSpeed = 56, -- slowest slide; faster landings keep their speed
	SlideTurn = 110,
	SlideDrag = 0.25, -- share of the speed above SlideSpeed lost per second
	SlideSlopePull = 70, -- speed gained per second on a slope that drops 1 stud per stud
	SlideJumpBoost = 6, -- speed added by jumping out of a slide
	SlideJumpSpeed = 56,

	WallJumps = 4, -- before you must touch the ground
	WallJumpUp = 58,
	WallJumpPush = 46,
	WallJumpSteer = 16, -- how much the held direction bends a wall jump
	WallReach = 3.6,
	WallFallSpeed = 16, -- fall speed while pushing against a wall

	Dashes = 2, -- 0 turns the dash off
	DashSpeed = 120, -- you keep it afterwards, and it fades like any other speed
	DashTime = 0.14, -- how long a dash flies dead straight
	DashRefill = 1.1, -- seconds per dash

	HookSpeed = 150, -- how fast the grapple flies you to what it hit
	HookStop = 1.5, -- it lets go this close to the spot
	SwingReel = 14, -- how fast the rope shortens while you swing
	SwingSteer = 60,
	SwingMax = 130,
	HookExit = 30, -- speed you keep on arrival; jump on the way to let go early and keep it all
}

-- 1 is the intended strength for each of these and 0 turns it off (useful for motion sickness).
Tuning.Feel = {
	Recoil = 1, -- camera kick per shot, most of which settles back
	GunKick = 1,
	GunSway = 1, -- the gun trailing behind your aim and movement
	Bob = 1,
	Tilt = 1, -- camera lean when strafing, sliding and jumping off walls
	Landing = 1,
	SpeedFov = 1,
	FieldOfView = 84,
	Squirm = 1, -- how much the hand-drawn HUD wriggles; also off with Roblox's Reduce Motion setting
}

-- The small status chips above the ability: which cards and perks work right now.
Tuning.Chips = {
	Size = 1, -- 0 hides them
	Most = 6, -- at once; the busy ones come first
}

-- The lobby and the trip to a patient. Times are in seconds.
Tuning.Lobby = {
	Wait = 15, -- from the first player on a bed's pad until the trip
	FullWait = 5, -- the same once the pad is full
	LabWait = 5,
	ArriveWait = 20, -- a match waits this long for the rest of the squad to load
	ReportTime = 12, -- how long the final report stays before everyone goes back to the lobby
}

-- The testing lab.
Tuning.Lab = {
	Most = 40, -- enemies at once
	Amounts = { 1, 5, 10, 20 }, -- how many one press of SPAWN brings
	Health = 2, -- times their usual health, so there is something to shoot at; a sample wave is as strong as the real one
	Glass = 110, -- studs from the floor to the rim; nobody gets over it
	Ahead = 40, -- studs in front of you where the first one stands
	Gap = 14, -- studs between them
	LeaveHold = 1, -- seconds to hold LEAVE THE LAB
	Watch = 1, -- how much the scientist follows you and sways; 0 holds them still
}

Tuning.Sound = {
	Volume = 1,
	Guns = 1, -- your own shots against everything else
	Cards = 1, -- the sounds of pickups and buffs; 0 is silent
	Ward = 1, -- the lobby's beeps, ventilators, chime and hum; 0 is silent
	CutAbove = 16000, -- nothing above this pitch (Hz) is ever heard; lower is more muffled
}

-- The patient you are inside of. Shares are of the organ's full health.
Tuning.Patient = {
	Unstable = 0.65, -- the trace turns amber
	Critical = 0.4, -- alarm and PATIENT CRITICAL
	Arrest = 0.22, -- the doctors reach for the defibrillator
	ShockEvery = 14, -- seconds from one shock to the next
	Monitor = 1, -- loudness of the beeps, which also grow louder as the organ fails; 0 is silent
	Doctors = 1, -- loudness of voices and shocks
	Alarm = 1,
	Outside = 1500, -- how much of their sound (Hz) gets through the body; lower is more muffled
	Height = 170, -- studs above the organ these sounds come from
	Captions = true, -- what the doctors say, in writing
}

-- What you see and hear when you are hurt.
Tuning.Hurt = {
	Flash = 1, -- strength of the red flash; 0 turns it off
	Low = 0.35, -- share of your health where the edge closes in and your heart beats
	Edge = 1, -- strength of that edge
	Heartbeat = 1, -- loudness
}

-- How many enemies come and from how far. One "share" is the wave list in WaveState, multiplied by the difficulty.
Tuning.Waves = {
	Ranged = 0.08, -- share of a wave that shoots; it was about 0.15
	Solo = 0.6, -- share of the wave list one player faces
	PerExtraPlayer = 0.5, -- added for each teammate
	AliveSolo = 20, -- the most enemies alive at once; the others wait until some have died
	AlivePerExtraPlayer = 10,
	AliveMax = 60, -- however hard the match is; lower it if phones struggle
	SafeDistance = 135, -- studs between the organ and the nearest hole enemies come out of
	PlayerDistance = 70, -- holes closer than this to a player stay shut
	FarFrom = 125, -- enemies further than this from their target swim FarSpeed times as fast
	FarSpeed = 1.6,
}

-- What the special enemies do. Distances in studs, times in seconds.
Tuning.Enemies = {
	BiteFrom = 7, -- everybody stops this far from a player instead of filling the screen; a bite reaches 9.5
	BurstReach = 13, -- Aspergillus starts to swell this close to a player
	BurstFuse = 0.7, -- time to get away
	BurstRadius = 17,
	BurstHarm = 45, -- to other enemies, when a player shoots it
	ChargeReach = 60, -- Trypanosoma
	ChargeAim = 0.55, -- stands still and stares before it charges
	ChargeTime = 0.8,
	ChargeSpeed = 85,
	ChargeWait = 3.5,
	Buds = 2, -- that a dead Candida leaves behind
}

-- The living arena. All players and the server must share these values.
Tuning.Arena = {
	Motion = 1, -- how far floor, walls and ceiling move; 0 holds them still
	Speed = 1, -- how fast
	LayoutTime = 7, -- seconds the floor takes to change shape between waves
}

-- Things to climb and jump off in every organ. A plain jump is about 10 studs high.
Tuning.Climb = {
	WallPairs = 6, -- pairs of parallel walls to wall-jump up between
	WallGap = 17, -- studs between the two
	WallLow = 28, -- height of the lower wall
	WallHigh = 42,
	ShelfStep = 8, -- each shelf around a pillar is this much higher than the last
	Shelves = 6, -- per pillar
}

-- 1 is the intended look for each of these and 0 turns that layer off.
Tuning.Visuals = {
	Grade = 1, -- organ colour grade: saturation, contrast and tint
	Bloom = 1, -- glow around veins, lipid beads, lamps and weakpoints
	VeinGlow = 1.2, -- brightness of the capillaries inside the wall material
	VeinPulse = 0.5, -- how far that brightness swings with the heartbeat
	LightShafts = 1, -- opacity of the baked light shafts
	Gore = 1, -- amount of flesh, membrane and splats from hits, kills and blasts; lower it if phones struggle
	Detail = 1, -- amount of villi, capillaries, tendons and beads; lower it if phones struggle
}

-- Perks (levels 3 and 5) and mutations (level 7 cards). Distances in studs, times in seconds.
Tuning.Perks = {
	-- Macrophage
	EngulfBelow = 0.35, -- share of health
	EngulfReach = 7,
	EngulfPull = 18, -- from here an edible enemy is drawn in
	EngulfSpeed = 60,
	EngulfHeal = 12,
	OrganReach = 15, -- how close to the organ a Repair shot must land
	OrganHeal = 1, -- HP per Repair shot
	ShieldReach = 11,
	ShieldRounds = 2,
	Grafts = 2,
	GraftRadius = 10,
	GraftTime = 20,
	GraftHeal = 6, -- HP per second
	BeaconRadius = 26,
	BeaconTime = 12,
	GiantMost = 12, -- kills that count
	GiantDamage = 0.04, -- each
	GiantGrowth = 0.025,
	GiantFade = 5, -- seconds without a kill until one is lost
	StormKills = 15, -- of slowed enemies
	StormFreeze = 4,
	-- Neutrophil
	RecycleReach = 90,
	CheckReach = 9,
	CheckDamage = 30,
	CheckRounds = 5,
	ChemoSpeed = 1.2,
	TrapJumpUp = 105,
	BloodPrice = 1, -- HP per round
	WireCore = 3.5,
	WireRadius = 17,
	WireDamage = 55,
	WindTime = 4,
	WindSpeed = 1.15,
	CellSpeed = 85,
	CellDamage = 40,
	CellTime = 6,
	-- B-Cell
	Marks = 3, -- species Clonal Strike can hold
	MarkView = 0.97, -- cosine of how far from the crosshair an enemy can be marked
	HoldTime = 0.4, -- hold the ability this long to detonate
	StrikeFly = 0.32, -- seconds until the first antibody lands
	StrikeGap = 0.07, -- and from one to the next
	StrikeSpan = 0.7, -- however many there are, they all land within this
	BankDamage = 1.6,
	BreathTime = 1.2,
	QuickWindow = 0.4, -- 0.35 plus a little for the network
	QuickDamage = 1.45,
	Spikes = 4,
	SpikeReach = 9,
	SpikeTime = 40,
	SpikeDamage = 50,
	SpikeSlow = 2,
	AirborneFall = 14, -- fall speed while aiming in the air
	-- NKT
	Skins = 2, -- hits Flesh Shield can store
	HunterLoad = 0.5, -- seconds per shell
	HunterHeight = 6.5, -- of your middle above the ground to count as in the air
	ChokeTime = 1.5,
	ChokeSpread = 0.35,
	ThrowTime = 1.2,
	ThrowSpeed = 170,
	ThrowReach = 120, -- how far away the next enemy may be to be aimed at
	ThrowRadius = 16,
	ThrowDamage = 45,
	ChainHookReach = 75,
	GrindMost = 5,
	GrindTime = 3,
	GrindPellets = 2, -- per quick kill
	GrindSpread = 0.12,
	-- Ultimates, level 10. "Wait" is the seconds until the next one.
	LabWait = 5, -- in the testing lab
	FeverWait = 90,
	FeverTime = 10,
	FeverSlow = 0.5, -- share of their speed
	FeverBurn = 3, -- burn stacks, 4 damage a second each
	SwallowWait = 90,
	SwallowMost = 8,
	SwallowReach = 45,
	SwallowDamage = 45, -- of the blast, for each enemy inside
	SwallowRadius = 26,
	RegenWait = 90,
	RegenOrgan = 0.3,
	BloodCost = 0.5, -- share of full health the Neutrophil pays
	BloodWait = 15,
	NetTime = 10,
	NetRadius = 60,
	SwarmCells = 5,
	SwarmTime = 12,
	SwarmRest = 0.6, -- seconds between two bites of one cell
	OverTime = 6,
	OverKill = 0.8, -- seconds a kill adds
	OverMost = 12, -- seconds in all
	StormWait = 90,
	StormTime = 8,
	StormShare = 0.6, -- of the shot's damage
	StormView = 0.64, -- cosine of half the view it covers
	TurretWait = 90,
	TurretTime = 20,
	TurretEvery = 0.5,
	TurretDamage = 24,
	TurretReach = 150,
	MatchWait = 90,
	MatchTime = 8,
	MatchSlow = 0.2,
	GripWait = 75,
	GripReach = 70,
	GripGap = 11, -- further from your face than one enemy on the hook
	GripStun = 2.5, -- seconds, the flight included
	CordWait = 75,
	CordTime = 8,
	ExecWait = 75,
	ExecLeaps = 6,
	ExecMost = 12,
	ExecDamage = 160,
	ExecReach = 140,
	ExecSpeed = 330,
}

return Tuning
