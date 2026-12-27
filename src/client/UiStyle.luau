--!strict

local TweenService = game:GetService("TweenService")

-- Inked-organic wine-crimson & cream UI theme adapted from hud.png & hudselection.png.
local UiStyle = {}

UiStyle.HUD_SLOT_IMAGE = "rbxassetid://125327624128567"
UiStyle.HUD_SLOT_SELECTED_IMAGE = "rbxassetid://109430215027860"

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

return UiStyle
