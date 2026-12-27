--!strict

local TweenService = game:GetService("TweenService")

-- Shared modern dark-glass UI helpers inspired by RIVALS, Pressure, and Hades-style card pickers.
local UiStyle = {}

UiStyle.COLORS = {
	Glass = Color3.fromRGB(16, 18, 26),
	GlassRaised = Color3.fromRGB(24, 28, 40),
	Stroke = Color3.fromRGB(220, 232, 255),
	Text = Color3.fromRGB(244, 246, 252),
	Muted = Color3.fromRGB(160, 170, 192),
	Accent = Color3.fromRGB(72, 214, 245),
	Gold = Color3.fromRGB(255, 200, 72),
	Health = Color3.fromRGB(64, 224, 128),
	Danger = Color3.fromRGB(244, 68, 92),
	BioPurple = Color3.fromRGB(164, 108, 246),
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

function UiStyle.sheen(parent: Instance): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = 135
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(1, 0.36),
	})
	g.Parent = parent
	return g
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
	f.BackgroundTransparency = 0.28
	f.BorderSizePixel = 0
	f.Parent = parent
	UiStyle.corner(f, radiusPx or 12)
	local st = UiStyle.stroke(
		f,
		accentColor or UiStyle.COLORS.Stroke,
		if accentColor then 1.5 else 1,
		if accentColor then 0.35 else 0.72
	)
	UiStyle.sheen(f)
	return f, st
end

function UiStyle.tween(inst: Instance, info: TweenInfo, props: { [string]: any })
	TweenService:Create(inst, info, props):Play()
end

-- Maps an adaptation ID/name to a readable category tag and accent color for tarot-style cards.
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
		or string.find(id, "pull")
		or string.find(id, "vortex")
		or string.find(id, "engulf")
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

return UiStyle
