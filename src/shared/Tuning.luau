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

return Tuning
