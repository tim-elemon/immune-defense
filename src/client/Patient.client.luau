--!strict
-- The patient you are inside of. The top pill holds their heart trace, which is also the organ's health: it only
-- reaches as far as there is health left and lies flat beyond. As the organ fails it beats faster, an alarm sounds,
-- and at the end doctors fight for the patient. All of that is heard from outside, above the arena.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Patients = require(Shared:WaitForChild("Patients"))
local T = require(Shared:WaitForChild("Tuning")).Patient
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local BEAT = "rbxassetid://95404096532107"
local PEAK = 0.4 -- where in the drawn beat the spike is
local LINE = 0.7 -- height of the flat line in the drawing
local TILE, HEIGHT, READOUT = 64, 40, 74
local COLORS = {
	stable = Color3.fromRGB(150, 236, 178),
	unstable = Color3.fromRGB(255, 206, 120),
	critical = Color3.fromRGB(255, 116, 116),
	arrest = Color3.fromRGB(255, 78, 88),
}
-- Every shock is a call, "Clear!", the shock and an answer. The voice numbers are Roblox's.
local CALLS = {
	{ voice = "3", text = "We're losing them! Get the paddles!" },
	{ voice = "2", text = "Pressure is dropping! Charging to three hundred!" },
	{ voice = "7", text = "No pulse! Charging, now!" },
}
local CLEAR = { voice = "4", text = "Clear!" }
local ANSWERS = {
	{ voice = "4", text = "Nothing. Go again!" },
	{ voice = "7", text = "Come on. Stay with us!" },
	{ voice = "2", text = "Still no rhythm. Keep going!" },
}
local SAVED = { voice = "3", text = "We have a pulse! They're coming back." }

local hud = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("ImmuneHud")
local pill = hud:WaitForChild("TopPill") :: Frame
local strip = pill:WaitForChild("OrganStrip") :: Frame
local rim = pill:FindFirstChildOfClass("UIStroke") :: UIStroke

local function frame(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	color: Color3,
	clear: number
): Frame
	local f = Instance.new("Frame")
	f.Position, f.Size = position, size
	f.BackgroundColor3, f.BackgroundTransparency = color, clear
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end
local function text(parent: Instance, position: UDim2, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Position, l.Size = position, size
	l.BackgroundTransparency = 1
	l.Font, l.TextSize = UiStyle.FONT_TITLE, textSize
	l.TextColor3 = UiStyle.COLORS.Text
	l.Text = ""
	l.Parent = parent
	return l
end

local screen =
	frame(strip, UDim2.new(), UDim2.new(1, -READOUT, 1, 0), Color3.fromRGB(30, 12, 18), 0.1)
UiStyle.corner(screen, 8)
UiStyle.stroke(screen, UiStyle.COLORS.Ink, 1.2, 0.3)
local flat = frame(screen, UDim2.new(0, 0, LINE, -1), UDim2.new(1, 0, 0, 2), COLORS.arrest, 0.45)
local alive = frame(screen, UDim2.new(), UDim2.fromScale(1, 1), COLORS.stable, 0.78)
alive.ClipsDescendants = true
UiStyle.corner(alive, 8)
local trace = Instance.new("ImageLabel")
trace.BackgroundTransparency = 1
trace.Image = BEAT
trace.ScaleType = Enum.ScaleType.Tile
trace.TileSize = UDim2.fromOffset(TILE, HEIGHT)
trace.Size = UDim2.fromOffset(640, HEIGHT)
trace.Parent = alive
local left = text(screen, UDim2.fromOffset(9, 2), UDim2.fromOffset(80, 16), 13)
left.TextXAlignment = Enum.TextXAlignment.Left
local bpmText = text(strip, UDim2.new(1, -READOUT, 0, 0), UDim2.fromOffset(READOUT, 28), 26)
local bpmUnit = text(strip, UDim2.new(1, -READOUT, 0, 25), UDim2.fromOffset(READOUT, 14), 11)
bpmUnit.Text = "BPM"

local alert = UiStyle.glassPanel(
	hud,
	UDim2.fromOffset(330, 36),
	UDim2.new(0.5, -165, 0, 108 + UiStyle.EDGE),
	14,
	UiStyle.COLORS.Danger
)
alert.Name = "PatientAlert"
alert.Visible = false
local alertText = text(alert, UDim2.new(), UDim2.fromScale(1, 1), 21)
local caption =
	text(hud, UDim2.new(0.5, -260, 0, 146 + UiStyle.EDGE), UDim2.fromOffset(520, 22), 15)
caption.Name = "DoctorCaption"
UiStyle.belowObjective(alert)
UiStyle.belowObjective(caption)
caption.TextStrokeTransparency = 0.4
caption.TextColor3 = Color3.fromRGB(214, 240, 246)

local beep, alarm = Sfx.above("beep", T.Monitor), Sfx.above("alarm", 0.85 * T.Alarm)
local charge, shock = Sfx.above("charge", 0.8 * T.Doctors), Sfx.above("shock", 1.3 * T.Doctors)
local flatline = Sfx.above("flatline", 1)

local spoken: { [any]: AudioTextToSpeech } = {}
local function say(line: { voice: string, text: string })
	local voice = spoken[line]
	if voice and voice.IsLoaded and T.Doctors > 0 then
		voice.TimePosition = 0
		voice:Play()
	end
	if T.Captions then
		caption.Text = `“{line.text}”`
		task.delay(1.9, function()
			if caption.Text == `“{line.text}”` then
				caption.Text = ""
			end
		end)
	end
end

local share, condition = 1, "stable"
local bpm = 72
local jolt = 0 -- the spike a shock draws over the trace

local function failing(): boolean
	return condition == "arrest" and Workspace:GetAttribute("Phase") == "Wave"
end

local resuscitating = false
local function resuscitate()
	if resuscitating then
		return
	end
	resuscitating = true
	local round = 0
	while failing() do
		round += 1
		local started = os.clock()
		say(CALLS[(round - 1) % #CALLS + 1])
		task.wait(1.7)
		charge()
		task.wait(1.5)
		if failing() then
			say(CLEAR)
			task.wait(0.95)
			shock()
			jolt = 1
			task.wait(1.8)
		end
		if failing() then
			say(ANSWERS[(round - 1) % #ANSWERS + 1])
		end
		while failing() and os.clock() - started < T.ShockEvery do
			task.wait(0.2)
		end
		if not failing() then
			task.wait(1.5) -- a moment above the line is not a rescue yet
		end
	end
	resuscitating = false
	if Workspace:GetAttribute("Phase") == "Wave" and round > 0 then
		say(SAVED)
	end
end

local function inMatch(): boolean
	local phase = Workspace:GetAttribute("Phase")
	return phase == "Wave" or phase == "Waiting" or phase == "Adaptation"
end

local function refresh()
	local hp = (Workspace:GetAttribute("OrganHp") or 1) :: number
	local most = math.max(1, (Workspace:GetAttribute("OrganMaxHp") or 1) :: number)
	local before = share
	share = math.clamp(hp / most, 0, 1)
	local wanted
	bpm, wanted = Patients.vitals(share)
	-- Regeneration around a threshold must not ring the alarm again and again: getting better takes a little more.
	if share > before and select(2, Patients.vitals(share - 0.05)) == condition then
		wanted = condition
	end
	if wanted ~= condition then
		local worse = share < before
		condition = wanted
		if worse and condition == "critical" and Workspace:GetAttribute("Phase") == "Wave" then
			alarm()
		end
	end
	local color = COLORS[condition]
	UiStyle.tween(alive, UiStyle.FAST_TWEEN, { Size = UDim2.fromScale(share, 1) })
	if share < before then
		alive.BackgroundColor3, alive.BackgroundTransparency = Color3.new(1, 1, 1), 0.1
	end
	UiStyle.tween(
		alive,
		TweenInfo.new(0.35),
		{ BackgroundColor3 = color, BackgroundTransparency = 0.78 }
	)
	trace.ImageColor3, bpmText.TextColor3, bpmUnit.TextColor3 = color, color, color
	left.Text = `{math.ceil(share * 100)}%`

	local grave = condition == "critical" or condition == "arrest"
	alert.Visible = grave and pill.Visible and inMatch()
	alertText.Text = if condition == "arrest" then "CARDIAC ARREST" else "PATIENT CRITICAL"
	rim.Color = if grave then UiStyle.COLORS.Danger else UiStyle.COLORS.FleshBorder
	if failing() then
		task.spawn(resuscitate)
	end
end
for _, name in { "OrganHp", "OrganMaxHp", "Phase" } do
	Workspace:GetAttributeChangedSignal(name):Connect(refresh)
end
pill:GetPropertyChangedSignal("Visible"):Connect(refresh)
Workspace:GetAttributeChangedSignal("Phase"):Connect(function()
	-- The patient is lost: the monitor's last beats, then the held tone.
	if Workspace:GetAttribute("Phase") == "Defeat" then
		flatline()
	end
end)
refresh()

local at = 0
RunService.RenderStepped:Connect(function(dt)
	if not inMatch() then
		return
	end
	local before = at
	at += dt * bpm / 60
	jolt = math.max(0, jolt - dt / 0.9)
	-- A shock stops the heart for a moment, so the trace falls silent and jumps.
	local tall = 1 + 1.6 * jolt
	local edge = alive.AbsoluteSize.X
		/ math.max(0.01, strip.AbsoluteSize.X / (pill.Size.X.Offset - 36))
	trace.Position = UDim2.new(0, -((at - edge / TILE) % 1) * TILE, 0, HEIGHT * LINE * (1 - tall))
	trace.Size = UDim2.fromOffset(640, HEIGHT * tall)
	trace.TileSize = UDim2.fromOffset(TILE, HEIGHT * tall)
	if math.floor(at - PEAK) > math.floor(before - PEAK) then
		bpmText.Text = tostring(math.round(bpm + math.sin(at * 0.9) * 2))
		if jolt == 0 then
			beep(0.1 + 0.4 * (1 - share))
		end
	end
	if alert.Visible then
		local still = GuiService.ReducedMotionEnabled
		local beat = if still then 0 else math.exp(-((at - PEAK) % 1) * 5)
		alert.BackgroundColor3 = UiStyle.COLORS.Glass:Lerp(UiStyle.COLORS.Danger, 0.35 + 0.5 * beat)
	end
end)

-- Roblox limits how much speech may be made per minute, so the lines are fetched one by one, well before the end.
while not inMatch() do
	Workspace:GetAttributeChangedSignal("Phase"):Wait()
end
local lines = { CLEAR, SAVED }
for i, call in CALLS do
	table.insert(lines, i, call)
	table.insert(lines, ANSWERS[i])
end
for _, line in lines do
	local voice = Instance.new("AudioTextToSpeech")
	voice.Text, voice.VoiceId = line.text, line.voice
	voice.Speed = 1.2
	voice.Volume = 1.6 * T.Doctors
	Sfx.outside(voice)
	spoken[line] = voice
	for _ = 1, 3 do
		if voice:LoadAsync() == Enum.AssetFetchStatus.Success then
			break
		end
		task.wait(20)
	end
	task.wait(9)
end
