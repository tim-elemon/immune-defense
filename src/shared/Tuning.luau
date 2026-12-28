--!strict
-- One place for the look-and-feel choices that are still open. Change a value, Rojo syncs, replay.
local Tuning = {}

Tuning.Touch = {
	AutoFire = false, -- starting state of the on-screen AUTO button (fires while the crosshair is on an enemy)
	AutoSprint = true, -- sprint whenever moving (aiming and crouching still slow you); false: always walk
	AimToggle = true, -- true: tap AIM to stay zoomed; false: hold it
	FireDragLook = 1, -- how fast dragging off FIRE turns the camera (0 turns it off)
	ButtonScale = 1,
}

-- 1 is the intended look for each of these and 0 turns that layer off.
Tuning.Visuals = {
	Grade = 1, -- organ colour grade: saturation, contrast and tint
	Bloom = 1, -- glow around veins, lipid beads, lamps and weakpoints
	VeinGlow = 1.2, -- brightness of the capillaries inside the wall material
	VeinPulse = 0.5, -- how far that brightness swings with the heartbeat
	LightShafts = 1, -- opacity of the baked light shafts
	Detail = 1, -- amount of villi, capillaries, tendons and beads; lower it if phones struggle
}

return Tuning
