--!strict

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Feel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning")).Feel

-- Inked-organic wine-crimson & cream UI theme adapted from hud.png & hudselection.png.
local UiStyle = {}

UiStyle.HUD_SLOT_IMAGE = "rbxassetid://125327624128567"
UiStyle.HUD_SLOT_SELECTED_IMAGE = "rbxassetid://109430215027860"
UiStyle.ABILITY_READY_IMAGE = "rbxassetid://127280742030273"
UiStyle.ABILITY_DOWN_IMAGE = "rbxassetid://118137008252101"
UiStyle.AMMO_EMPTY_IMAGE = "rbxassetid://130105636848314"
UiStyle.AMMO_BULLETS_IMAGE = "rbxassetid://83055074920882"

-- Hand-drawn Cell Integrity sprites replacing the flat player health bar.
UiStyle.CELL_HEALTHY_IMAGE = "rbxassetid://92443945294202"
UiStyle.CELL_SLIGHTLY_DAMAGED_IMAGE = "rbxassetid://97907492444780"
UiStyle.CELL_DAMAGED_IMAGE = "rbxassetid://118947428105654"
UiStyle.CELL_HURT_IMAGE = "rbxassetid://121129361061022"
UiStyle.CELL_CRITICAL_IMAGE = "rbxassetid://103654906534015"
UiStyle.CELL_DEAD_IMAGE = "rbxassetid://102329620900248"

-- Organic, non-robotic rounded biological typography across the entire game.
UiStyle.FONT_TITLE = Enum.Font.FredokaOne
UiStyle.FONT_BODY = Enum.Font.Nunito

function UiStyle.cellImageForRatio(ratio: number): string
	if ratio <= 0 then
		return UiStyle.CELL_DEAD_IMAGE
	elseif ratio <= 0.25 then
		return UiStyle.CELL_CRITICAL_IMAGE
	elseif ratio <= 0.50 then
		return UiStyle.CELL_HURT_IMAGE
	elseif ratio <= 0.75 then
		return UiStyle.CELL_DAMAGED_IMAGE
	elseif ratio < 0.999 then
		return UiStyle.CELL_SLIGHTLY_DAMAGED_IMAGE
	end
	return UiStyle.CELL_HEALTHY_IMAGE
end

UiStyle.COLORS = {
	Glass = Color3.fromRGB(24, 15, 20), -- deep plum-charcoal interior backing
	GlassRaised = Color3.fromRGB(40, 22, 30), -- raised wine-plum hover state
	FleshBorder = Color3.fromRGB(118, 44, 58), -- hud.png oxblood fleshy crimson
	FleshShadow = Color3.fromRGB(64, 22, 32), -- deep fold crimson
	Ink = Color3.fromRGB(18, 11, 14), -- crisp hand-inked near-black outline
	RoseSheen = Color3.fromRGB(204, 142, 154), -- glossy wet rose specular accent
	Stroke = Color3.fromRGB(154, 68, 84), -- warm fleshy rim stroke
	Text = Color3.fromRGB(248, 240, 228), -- warm bone-cream primary text
	Muted = Color3.fromRGB(186, 158, 162), -- dusty rose-taupe secondary text
	Accent = Color3.fromRGB(92, 212, 232), -- bio-cytokine cyan
	Gold = Color3.fromRGB(239, 222, 152), -- hud.png cream-yellow lipid droplet
	Health = Color3.fromRGB(92, 222, 134), -- cellular repair green
	Danger = Color3.fromRGB(232, 68, 88), -- acute inflammatory crimson
	BioPurple = Color3.fromRGB(178, 108, 238), -- phagocytic / ability violet
}

UiStyle.FAST_TWEEN = TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
UiStyle.POP_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

function UiStyle.corner(parent: Instance, radiusPx: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = parent
	return c
end

function UiStyle.stroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Glossy wet organic sheen gradient echoing the upper specular highlights on hud.png.
function UiStyle.sheen(parent: Instance): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = 125
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 228, 232)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 128, 138)),
	})
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.06),
		NumberSequenceKeypoint.new(1, 0.28),
	})
	g.Parent = parent
	return g
end

-- Tiny cream-yellow lipid droplet pips mirroring hud.png's corner accents.
function UiStyle.addDroplets(parent: Instance, zIndex: number?)
	local z = zIndex or 2
	for _, info in
		{
			{ pos = UDim2.fromOffset(7, 7), sz = UDim2.fromOffset(5, 4) },
			{ pos = UDim2.new(1, -12, 1, -11), sz = UDim2.fromOffset(4, 5) },
		}
	do
		local d = Instance.new("Frame")
		d.Position = info.pos
		d.Size = info.sz
		d.BackgroundColor3 = UiStyle.COLORS.Gold
		d.BackgroundTransparency = 0.25
		d.BorderSizePixel = 0
		d.ZIndex = z
		d.Parent = parent
		UiStyle.corner(d, 4)
		UiStyle.stroke(d, UiStyle.COLORS.Ink, 1, 0.35)
	end
end

function UiStyle.glassPanel(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	radiusPx: number?,
	accentColor: Color3?
): (Frame, UIStroke)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = UiStyle.COLORS.Glass
	f.BackgroundTransparency = 0.16
	f.BorderSizePixel = 0
	f.Parent = parent
	UiStyle.corner(f, radiusPx or 12)
	-- Outer crisp fleshy/inked rim mirroring hud.png border contrast.
	local st = UiStyle.stroke(
		f,
		accentColor or UiStyle.COLORS.FleshBorder,
		if accentColor then 2.2 else 2.0,
		if accentColor then 0.12 else 0.18
	)
	UiStyle.sheen(f)
	return f, st
end

function UiStyle.tween(inst: Instance, info: TweenInfo, props: { [string]: any })
	TweenService:Create(inst, info, props):Play()
end

-- Maps an adaptation ID to a category tag and accent color echoing the inked biological palette.
function UiStyle.adaptBadge(id: string): (string, Color3)
	if
		string.find(id, "repair")
		or string.find(id, "triage")
		or string.find(id, "siphoning")
		or string.find(id, "fever")
	then
		return "SURVIVAL", UiStyle.COLORS.Health
	elseif
		string.find(id, "trap")
		or string.find(id, "webbing")
		or string.find(id, "snare")
		or string.find(id, "anchor")
		or string.find(id, "vortex")
		or string.find(id, "engulf")
		or string.find(id, "stride")
		or string.find(id, "ligand")
	then
		return "ABILITY", UiStyle.COLORS.BioPurple
	elseif
		string.find(id, "mucus")
		or string.find(id, "sticky")
		or string.find(id, "cascade")
		or string.find(id, "echo")
	then
		return "CONTROL", UiStyle.COLORS.Accent
	elseif
		string.find(id, "burst")
		or string.find(id, "lance")
		or string.find(id, "burn")
		or string.find(id, "chain")
		or string.find(id, "myelo")
		or string.find(id, "blood")
	then
		return "OFFENSE", UiStyle.COLORS.Danger
	elseif
		string.find(id, "reload")
		or string.find(id, "degran")
		or string.find(id, "golgi")
		or string.find(id, "catalytic")
	then
		return "RELOAD", UiStyle.COLORS.Gold
	end
	return "SYNERGY", UiStyle.COLORS.Gold
end

-- A drawing that is alive: it leans and squeezes a little, wide when it is short. `width` and `height` are its size at
-- rest as a share of its parent; `seed` keeps neighbours out of step; `vigour` above 1 is for something in distress.
function UiStyle.squirm(
	gui: GuiObject,
	width: number,
	height: number,
	seed: number,
	vigour: number?
)
	local much = if GuiService.ReducedMotionEnabled then 0 else Feel.Squirm * (vigour or 1)
	local t = os.clock() + seed * 7.3
	local squeeze = (math.sin(t * 2.1) + 0.5 * math.sin(t * 3.7 + seed)) * 0.022 * much
	gui.Rotation = (math.sin(t * 1.3) + 0.6 * math.sin(t * 2.9 + seed)) * 1.5 * much
	gui.Size = UDim2.fromScale(width * (1 + squeeze), height * (1 - squeeze))
end

-- Shrinks a whole ScreenGui when the window is smaller than its largest panel. Never enlarges it.
function UiStyle.fitToScreen(gui: ScreenGui, largestPanel: Vector2)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function fit()
		local screen = gui.AbsoluteSize
		scale.Scale =
			math.clamp(math.min(screen.X / largestPanel.X, screen.Y / largestPanel.Y), 0.4, 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

-- Key names mean nothing on a touch screen, so they are dropped or replaced there.
function UiStyle.keyHint(keys: string, onTouch: string?): string
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then onTouch or ""
		else keys
end

return UiStyle
