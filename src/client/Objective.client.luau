--!strict
-- The objective on screen: a panel with the task and the time, pointers to everything that matters for it, and the
-- button to use things with (E, or a tap on a phone). The server says what is going on through attributes on Workspace
-- and parts tagged "ObjectiveMark" (ObjectiveRules.luau).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Objectives = require(Shared:WaitForChild("Objectives"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))
local C = UiStyle.COLORS

local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("ImmuneHud")
local crosshair = hud:WaitForChild("Crosshair") :: GuiObject -- shown exactly while you can fight
local topPill = hud:WaitForChild("TopPill") :: GuiObject

local gui = Instance.new("ScreenGui")
gui.Name = "ObjectiveHud"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 2 -- above the touch buttons, below every menu
gui.Parent = playerGui
UiStyle.fitToScreen(gui, Vector2.new(1000, 530))
-- The pointers use real screen places, so nothing may scale them.
local pointers = Instance.new("ScreenGui")
pointers.Name = "ObjectivePointers"
pointers.IgnoreGuiInset = true
pointers.ResetOnSpawn = false
pointers.DisplayOrder = -1
pointers.Parent = playerGui

local function label(
	parent: Instance,
	size: number,
	color: Color3,
	font: Enum.Font,
	at: UDim2,
	box: UDim2
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font, l.TextSize, l.TextColor3 = font, size, color
	l.TextStrokeColor3, l.TextStrokeTransparency = C.Ink, 0.3
	l.Position, l.Size = at, box
	l.Text = ""
	l.Parent = parent
	return l
end

----------------------------------------------------------------------------------------------------------------------
-- The panel under the patient monitor.
local WIDTH, HEIGHT = 350, 60
local panel, rim = UiStyle.glassPanel(
	gui,
	UDim2.fromOffset(WIDTH, HEIGHT),
	UDim2.new(0.5, -WIDTH / 2, 0, UiStyle.EDGE + 112),
	14,
	C.Gold
)
panel.Visible = false
local name =
	label(panel, 17, C.Gold, UiStyle.FONT_TITLE, UDim2.fromOffset(16, 7), UDim2.new(1, -90, 0, 20))
local task_ =
	label(panel, 14, C.Text, UiStyle.FONT_BODY, UDim2.fromOffset(16, 28), UDim2.new(1, -30, 0, 18))
name.TextXAlignment, task_.TextXAlignment = Enum.TextXAlignment.Left, Enum.TextXAlignment.Left
local clock =
	label(panel, 22, C.Text, UiStyle.FONT_TITLE, UDim2.new(1, -76, 0, 5), UDim2.fromOffset(62, 24))
clock.TextXAlignment = Enum.TextXAlignment.Right
local track = Instance.new("Frame")
track.Position, track.Size = UDim2.new(0, 16, 1, -10), UDim2.new(1, -32, 0, 4)
track.BackgroundColor3, track.BorderSizePixel = C.FleshShadow, 0
track.Parent = panel
UiStyle.corner(track, 2)
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(1, 1)
fill.BackgroundColor3, fill.BorderSizePixel = C.Gold, 0
fill.Parent = track
UiStyle.corner(fill, 2)

-- The name grows in big when it begins, so that nobody misses it.
local shout = label(
	gui,
	44,
	C.Gold,
	UiStyle.FONT_TITLE,
	UDim2.new(0.5, -300, 0.3, 0),
	UDim2.fromOffset(600, 50)
)
local under = label(
	gui,
	19,
	C.Text,
	UiStyle.FONT_BODY,
	UDim2.new(0.5, -300, 0.3, 50),
	UDim2.fromOffset(600, 26)
)
shout.TextTransparency, shout.TextStrokeTransparency = 1, 1
under.TextTransparency, under.TextStrokeTransparency = 1, 1
local function announce(title: string, text: string, color: Color3)
	shout.Text, under.Text, shout.TextColor3 = title, text, color
	shout.TextSize = 26
	TweenService:Create(shout, UiStyle.POP_TWEEN, { TextSize = 44 }):Play()
	for _, l in { shout, under } do
		l.TextTransparency, l.TextStrokeTransparency = 0, 0.2
		TweenService:Create(
			l,
			TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.6),
			{ TextTransparency = 1, TextStrokeTransparency = 1 }
		):Play()
	end
end

Workspace:GetAttributeChangedSignal("Objective"):Connect(function()
	local def = Objectives.getById(tostring(Workspace:GetAttribute("Objective")))
	if def then
		announce(def.name, def.goal, C.Gold)
	end
end)
local function inLab(): boolean
	return Workspace:GetAttribute("Phase") == "Testing"
end
Workspace:GetAttributeChangedSignal("ObjectiveResult"):Connect(function()
	local result = Workspace:GetAttribute("ObjectiveResult")
	if result == "won" then
		announce("OBJECTIVE COMPLETE", if inLab() then "" else "Clear the wave to adapt", C.Health)
	elseif result == "lost" then
		announce(
			"OBJECTIVE FAILED",
			if inLab() then "" else "No adaptation, but you get one more reroll next time",
			C.Danger
		)
	end
end)

local function drawPanel()
	local def = Objectives.getById(tostring(Workspace:GetAttribute("Objective")))
	local next_ = Objectives.getById(tostring(Workspace:GetAttribute("NextObjective")))
	panel.Visible = (topPill.Visible or inLab() and crosshair.Visible)
		and (def ~= nil or next_ ~= nil)
	hud:SetAttribute("ObjectiveShown", panel.Visible)
	if def then
		local span = math.max(1, (Workspace:GetAttribute("ObjectiveSpan") or 1) :: number)
		local ends = (Workspace:GetAttribute("ObjectiveEndsAt") or 0) :: number
		local left = math.max(0, ends - Workspace:GetServerTimeNow())
		name.Text, task_.Text = def.name, tostring(Workspace:GetAttribute("ObjectiveTask"))
		clock.Text = string.format("%d:%02d", left // 60, left % 60)
		clock.TextColor3 = if left < 15 then C.Danger else C.Text
		fill.Size = UDim2.fromScale(math.clamp(left / span, 0, 1), 1)
		rim.Color = if left < 15 then C.Danger else C.Gold
	elseif next_ then
		name.Text, task_.Text, clock.Text = `NEXT: {next_.name}`, next_.goal, ""
		fill.Size = UDim2.fromScale(0, 1)
		rim.Color = C.Gold
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Pointers: a drop over each place, which waits at the edge of the screen while the place is out of sight.
type Pointer = {
	part: BasePart,
	frame: Frame,
	drop: Frame,
	text: TextLabel,
	bar: Frame,
	left: Frame,
}
local shown: { [Instance]: Pointer } = {}

local function point(part: Instance)
	if not part:IsA("BasePart") or shown[part] then
		return
	end
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(160, 60)
	frame.BackgroundTransparency = 1
	frame.Parent = pointers
	local drop = Instance.new("Frame")
	drop.AnchorPoint, drop.Position = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.5, 0)
	drop.Size, drop.Rotation = UDim2.fromOffset(15, 15), 45
	drop.BackgroundColor3, drop.BorderSizePixel = C.Gold, 0
	drop.Parent = frame
	UiStyle.corner(drop, 4)
	UiStyle.stroke(drop, C.Ink, 2.5, 0)
	local text =
		label(frame, 13, C.Text, UiStyle.FONT_TITLE, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 16))
	local bar = Instance.new("Frame")
	bar.AnchorPoint, bar.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 44)
	bar.Size = UDim2.fromOffset(74, 7)
	bar.BackgroundColor3, bar.BorderSizePixel = C.Ink, 0
	bar.Parent = frame
	UiStyle.corner(bar, 4)
	local left = Instance.new("Frame")
	left.Size, left.BorderSizePixel = UDim2.fromScale(1, 1), 0
	left.Parent = bar
	UiStyle.corner(left, 4)
	shown[part] = { part = part, frame = frame, drop = drop, text = text, bar = bar, left = left }
end
local function forget(part: Instance)
	if shown[part] then
		shown[part].frame:Destroy()
		shown[part] = nil
	end
end
CollectionService:GetInstanceAddedSignal("ObjectiveMark"):Connect(point)
CollectionService:GetInstanceRemovedSignal("ObjectiveMark"):Connect(forget)
for _, part in CollectionService:GetTagged("ObjectiveMark") do
	point(part)
end

local TILES = 110
local function drawPointers()
	pointers.Enabled = crosshair.Visible
	if not pointers.Enabled then
		return
	end
	local camera = Workspace.CurrentCamera
	local screen = pointers.AbsoluteSize
	local middle = screen / 2
	local k = panel.AbsoluteSize.X / WIDTH -- the rest of the HUD shrinks this much on small screens
	local margin = Vector2.new(UiStyle.EDGE + 60, UiStyle.EDGE + 50) * k
	local carrying = me:GetAttribute("Carrying") == true
	for part, p in shown do
		local when = part:GetAttribute("When")
		p.frame.Visible = when == nil or (when == "carrying") == carrying
		if not p.frame.Visible then
			continue
		end
		local at = p.part.Position + Vector3.yAxis * (p.part.Size.Y / 2 + 3)
		local spot = camera:WorldToViewportPoint(at)
		local to = Vector2.new(spot.X, spot.Y) - middle
		if spot.Z < 0 then
			to = Vector2.new(-to.X, math.abs(to.Y) + screen.Y) -- behind you: at the lower edge
		end
		-- Below, the pointers stay clear of the ammo tiles.
		local room = middle - margin - Vector2.new(0, if to.Y > 0 then TILES * k else 0)
		local over = math.max(math.abs(to.X) / room.X, math.abs(to.Y) / room.Y, 0.001)
		local away = over > 1
		if away then
			to /= over
		end
		p.frame.Position = UDim2.fromOffset(middle.X + to.X, middle.Y + to.Y)
		p.drop.BackgroundColor3 = if away then C.RoseSheen else C.Gold
		local far = (camera.CFrame.Position - p.part.Position).Magnitude
		local called = part:GetAttribute("Label")
		-- One without a name is an enemy, which carries its own name when it is near.
		p.frame.Visible = called ~= "" or away or far > 70
		local letter = #tostring(called) == 1 -- a base of the Gene Splice, to be read from afar
		p.text.TextSize = if letter then 24 else 13
		p.text.Text = if called == "" or letter
			then called :: string
			else `{called}  {math.round(far / 3.6)}m`
		local health = part:GetAttribute("Health") :: number?
		p.bar.Visible = health ~= nil
		if health then
			p.left.Size = UDim2.fromScale(health, 1)
			p.left.BackgroundColor3 = C.Danger:Lerp(C.Health, health)
		end
	end
end

----------------------------------------------------------------------------------------------------------------------
-- The use button. It stands under the crosshair, where a thumb reaches it too.
local use = Instance.new("TextButton")
use.AnchorPoint = Vector2.new(0.5, 0)
use.Position = UDim2.new(0.5, 0, 0.5, 58)
use.Size = UDim2.fromOffset(230, 42)
use.BackgroundColor3, use.BackgroundTransparency = C.Glass, 0.16
use.AutoButtonColor = false
use.Text = ""
use.Visible = false
use.Parent = gui
UiStyle.corner(use, 14)
UiStyle.stroke(use, C.Gold, 2, 0.1)
local done = Instance.new("Frame")
done.Size = UDim2.fromScale(0, 1)
done.BackgroundColor3, done.BackgroundTransparency, done.BorderSizePixel = C.Gold, 0.45, 0
done.Parent = use
UiStyle.corner(done, 14)
local what =
	label(use, 16, C.Text, UiStyle.FONT_TITLE, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

local prompt: ProximityPrompt?
local filling: Tween?
local function stopFilling()
	if filling then
		filling:Cancel()
		filling = nil
	end
	done.Size = UDim2.fromScale(0, 1)
end
ProximityPromptService.PromptShown:Connect(function(shownPrompt)
	if shownPrompt.Style == Enum.ProximityPromptStyle.Custom then
		prompt = shownPrompt
		stopFilling()
		-- The dash button is close on a phone, and there is no key to name.
		use.Size = UDim2.fromOffset(if UiStyle.keyHint("E") == "" then 200 else 230, 42)
		what.Text = `{UiStyle.keyHint("[E]  ", "")}{shownPrompt.ActionText}`
	end
end)
ProximityPromptService.PromptHidden:Connect(function(hidden)
	if prompt == hidden then
		prompt = nil
		stopFilling()
	end
end)
ProximityPromptService.PromptButtonHoldBegan:Connect(function(held)
	if held == prompt then
		stopFilling()
		filling = TweenService:Create(
			done,
			TweenInfo.new(held.HoldDuration, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(1, 1) }
		);
		(filling :: Tween):Play()
	end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(stopFilling)

local pressed: { prompt: ProximityPrompt, input: InputObject }?
use.InputBegan:Connect(function(input)
	if prompt and input.UserInputType == Enum.UserInputType.Touch then
		pressed = { prompt = prompt, input = input }
		prompt:InputHoldBegin()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if pressed and pressed.input == input then
		pressed.prompt:InputHoldEnd()
		pressed = nil
	end
end)

RunService.RenderStepped:Connect(function()
	drawPanel()
	drawPointers()
	use.Visible = prompt ~= nil
		and crosshair.Visible
		and not (prompt.ActionText == "TAKE A RED CELL" and me:GetAttribute("Carrying") == true)
end)
