--!strict
-- Everything a player sees of their DNA: the loadout screen in the lobby, the small helix in a match, and the note
-- when a class levels up. The screen is open while the local attribute LoadoutOpen holds a class id.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Classes = require(Shared:WaitForChild("Classes"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")
local chooseRemote = Remotes.waitFor("ChoosePerk")
local selectRemote = Remotes.waitFor("SelectClass")
local labRemote = Remotes.waitFor("LabSetClass")

local rgb = Color3.fromRGB
local GLASS, RAISED = rgb(8, 20, 26), rgb(18, 42, 52)
local CYAN, PALE, DIM = rgb(110, 226, 236), rgb(226, 246, 248), rgb(70, 104, 114)
local AMBER = rgb(255, 206, 120)
local HEADING, READOUT = Enum.Font.Michroma, Enum.Font.RobotoMono

local function classColor(classId: string): Color3
	local def = Classes.getClass(classId) :: Classes.ClassDef
	local c = def.modes[def.modeOrder[1]].color
	return Color3.new(c[1], c[2], c[3])
end

local function dnaOf(classId: string): number
	if Workspace:GetAttribute("Phase") == "Testing" then
		return math.huge -- the lab opens every level
	end
	return (me:GetAttribute(`Dna_{classId}`) or 0) :: number
end

local function picksOf(classId: string): { [number]: string }
	local picks = {}
	for level, id in
		string.gmatch(tostring(me:GetAttribute(`Picks_{classId}`) or ""), "(%d+)=([%w_]+)")
	do
		picks[tonumber(level) :: number] = id
	end
	return picks
end

-- A strand of DNA made of rungs. Rungs light up from the start as the class gathers DNA; `turn` winds it.
type Helix = (turn: number, fill: number, color: Color3) -> ()
local function helix(
	parent: Instance,
	length: number,
	width: number,
	rungs: number,
	upright: boolean
): Helix
	local pieces: { { bar: Frame, a: Frame, b: Frame } } = {}
	local function piece(round: boolean): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.Parent = parent
		if round then
			UiStyle.corner(f, 20)
		end
		return f
	end
	for i = 1, rungs do
		pieces[i] = { bar = piece(false), a = piece(true), b = piece(true) }
	end
	local gap = length / rungs
	local function put(f: Frame, along: number, across: number, long: number, wide: number)
		-- Upright helixes fill from the bottom.
		f.Position = if upright
			then UDim2.fromOffset(width / 2 + across, length - along)
			else UDim2.fromOffset(along, width / 2 + across)
		f.Size = if upright then UDim2.fromOffset(wide, long) else UDim2.fromOffset(long, wide)
	end
	return function(turn, fill, color)
		for i, p in pieces do
			local along = (i - 0.5) * gap
			local angle = turn + i * 0.5
			local reach = math.sin(angle) * width * 0.4
			local near = math.cos(angle)
			local lit = i <= fill * rungs + 0.001
			local tint = if lit then color else DIM
			put(p.bar, along, 0, math.max(1, gap * 0.22), math.abs(reach) * 2)
			p.bar.BackgroundColor3 = tint
			p.bar.BackgroundTransparency = if lit then 0.25 else 0.6
			for side, dot in { p.a, p.b } do
				local s = if side == 1 then 1 else -1
				local size = gap * (0.85 + 0.25 * near * s)
				put(dot, along, reach * s, size, size)
				dot.BackgroundColor3 = if lit then tint:Lerp(PALE, 0.35) else tint
				dot.BackgroundTransparency = if lit then 0 else 0.35
				dot.ZIndex = if near * s > 0 then 3 else 1
			end
		end
	end
end

local function label(
	parent: Instance,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	font: Enum.Font,
	size: number,
	color: Color3
): TextLabel
	local l = Instance.new("TextLabel")
	l.Position, l.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	l.BackgroundTransparency = 1
	l.Font, l.TextSize, l.TextColor3 = font, size, color
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

local function button(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number
): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Position, b.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	b.BackgroundColor3 = GLASS
	b.AutoButtonColor = false
	b.Font, b.TextSize, b.TextColor3 = HEADING, 12, PALE
	b.Text = ""
	b.Parent = parent
	return b, UiStyle.stroke(b, CYAN, 1.5, 0.3)
end

-- The loadout screen ------------------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "Loadout"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Enabled = false
gui.Parent = playerGui
UiStyle.fitToScreen(gui, Vector2.new(1000, 540))

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(964, 510)
panel.BackgroundColor3 = GLASS
panel.BackgroundTransparency = 0.06
panel.Active = true
panel.Parent = gui
UiStyle.stroke(panel, CYAN, 2, 0.1)

local view: string? = nil -- class on screen
local chosen = 1 -- level on screen

local title = label(panel, "", 176, 18, 420, 30, HEADING, 22, PALE)
local levelText = label(panel, "", 176, 50, 420, 20, READOUT, 15, CYAN)
local offline = label(panel, "", 176, 484, 520, 18, READOUT, 13, AMBER)

local strand = Instance.new("Frame")
strand.Position = UDim2.fromOffset(38, 22)
strand.Size = UDim2.fromOffset(96, 400)
strand.BackgroundTransparency = 1
strand.Parent = panel
local turnStrand = helix(strand, 400, 96, 32, true)
local dnaText = label(panel, "", 12, 432, 148, 40, READOUT, 15, PALE)
dnaText.TextXAlignment = Enum.TextXAlignment.Center

local close = button(panel, 846, 16, 102, 40)
close.Text = "CLOSE"
close.Activated:Connect(function()
	me:SetAttribute("LoadoutOpen", nil)
end)

local become = button(panel, 704, 456, 244, 42)
become.Activated:Connect(function()
	if view then
		local inLab = Workspace:GetAttribute("Phase") == "Testing"
		(if inLab then labRemote else selectRemote):FireServer(view)
		me:SetAttribute("LoadoutOpen", nil)
	end
end)

local tabs: { [string]: TextButton } = {}
for i, def in Classes.ROSTER do
	local tab, rim = button(panel, 176 + (i - 1) * 164, 80, 156, 34)
	tab.Text = def.displayName
	tab.TextSize = 10
	rim.Color = classColor(def.id)
	tabs[def.id] = tab
	tab.Activated:Connect(function()
		me:SetAttribute("LoadoutOpen", def.id)
	end)
end

type Node = { button: TextButton, rim: UIStroke, kind: TextLabel }
local nodes: { Node } = {}
local draw: () -> ()
for level = 1, Progression.MAX do
	local b, rim = button(panel, 176 + (level - 1) * 77.6, 130, 72, 58)
	b.Text = tostring(level)
	b.TextSize = 18
	b.TextYAlignment = Enum.TextYAlignment.Top
	local kind = label(b, "", 0, 36, 72, 16, READOUT, 10, PALE)
	kind.TextXAlignment = Enum.TextXAlignment.Center
	nodes[level] = { button = b, rim = rim, kind = kind }
	b.Activated:Connect(function()
		chosen = level
		draw()
	end)
end

local about = label(panel, "", 176, 200, 770, 26, READOUT, 17, PALE)

type Card = {
	button: TextButton,
	rim: UIStroke,
	name: TextLabel,
	text: TextLabel,
	state: TextLabel,
	id: string,
}
local cards: { Card } = {}
for i = 1, 3 do
	local b, rim = button(panel, 176 + (i - 1) * 260, 236, 252, 206)
	local card: Card = {
		button = b,
		rim = rim,
		name = label(b, "", 16, 14, 220, 24, HEADING, 15, PALE),
		text = label(b, "", 16, 48, 220, 116, READOUT, 15, PALE),
		state = label(b, "", 16, 172, 220, 20, HEADING, 11, CYAN),
		id = "",
	}
	card.text.TextYAlignment = Enum.TextYAlignment.Top
	cards[i] = card
	b.Activated:Connect(function()
		if view then
			chooseRemote:FireServer(view, chosen, card.id)
		end
	end)
end

draw = function()
	local classId = view
	if not classId then
		return
	end
	local def = Classes.getClass(classId) :: Classes.ClassDef
	local color = classColor(classId)
	local level, have, need = Progression.levelOf(dnaOf(classId))
	local picks = picksOf(classId)
	title.Text = def.displayName
	title.TextColor3 = color:Lerp(PALE, 0.35)
	levelText.Text = `LEVEL {level}{if need == 0 then " · MAXIMUM" else ""}`
	dnaText.Text = if need == 0 then "DNA\nCOMPLETE" else `DNA\n{math.floor(have)} / {need}`
	offline.Text = if me:GetAttribute("ProgressState") == "offline"
		then "Your progress could not be loaded. New DNA still counts."
		else ""
	local mine = me:GetAttribute("ClassId") == classId
	become.Text = if mine then "THIS IS YOU" else "BECOME THIS CELL"
	for id, tab in tabs do
		tab.BackgroundColor3 = if id == classId then RAISED else GLASS
		tab.TextColor3 = if id == classId then PALE else DIM
	end
	for i, node in nodes do
		local kind = Progression.describe(classId, i)
		local reached = i <= level
		local open = reached
			and Progression.TRACKS[classId].choices[i]
			and Progression.BUILT[i]
			and not picks[i]
		node.kind.Text = kind
		node.button.TextColor3 = if reached then PALE else DIM
		node.kind.TextColor3 = if reached then PALE else DIM
		node.button.BackgroundColor3 = if i == chosen then RAISED else GLASS
		node.rim.Color = if open then AMBER elseif reached then color else DIM
		node.rim.Thickness = if i == chosen then 3 else 1.5
	end

	local kind, words = Progression.describe(classId, chosen)
	about.Text = `{kind}: {words}`
	local options = Progression.TRACKS[classId].choices[chosen] or {}
	local list = table.clone(options)
	if chosen == 9 then
		table.insert(
			list,
			1,
			{ id = "", name = "Usual gun", description = "The gun you started with." }
		)
	end
	for i, card in cards do
		local choice = list[i]
		card.button.Visible = choice ~= nil
		if choice then
			local taken = (picks[chosen] or "") == choice.id
			local reached = level >= chosen
			card.id = choice.id
			card.name.Text = choice.name
			card.text.Text = choice.description
			card.state.Text = if not Progression.BUILT[chosen]
				then "IN DEVELOPMENT"
				elseif not reached then `FROM LEVEL {chosen}`
				elseif taken then "EQUIPPED"
				else "CHOOSE"
			card.rim.Color = if taken and reached then color elseif reached then CYAN else DIM
			card.rim.Thickness = if taken and reached then 3 else 1.5
			card.name.TextColor3 = if reached then PALE else DIM
			card.text.TextColor3 = if reached then PALE else DIM
			card.state.TextColor3 = if taken and reached then color elseif reached then CYAN else DIM
		end
	end
end

local function open()
	local wanted = me:GetAttribute("LoadoutOpen")
	local classId = if typeof(wanted) == "string" and Classes.getClass(wanted) then wanted else nil
	if classId and classId ~= view then
		-- Start at the first choice still to make, or at the current level.
		local level = Progression.levelOf(dnaOf(classId))
		local picks = picksOf(classId)
		chosen = level
		for _, l in Progression.CHOICE_LEVELS do
			if l <= level and l ~= 9 and Progression.BUILT[l] and not picks[l] then
				chosen = l
				break
			end
		end
	end
	view = classId
	gui.Enabled = classId ~= nil
	draw()
end
me:GetAttributeChangedSignal("LoadoutOpen"):Connect(open)
Remotes.waitFor("OpenHubMenu").OnClientEvent:Connect(function(kind: string, classId: string?)
	if kind == "loadout" then
		me:SetAttribute("LoadoutOpen", classId)
	end
end)
me.AttributeChanged:Connect(function(name)
	if
		gui.Enabled
		and (string.find(name, "Dna_") or string.find(name, "Picks_") or name == "ClassId")
	then
		draw()
	end
end)

-- In a match --------------------------------------------------------------------------------------------------

local vitals = playerGui:WaitForChild("ImmuneHud"):WaitForChild("Vitals")
local meter = Instance.new("Frame")
meter.Name = "DnaMeter"
meter.Position = UDim2.fromOffset(-2, -8)
meter.Size = UDim2.fromOffset(150, 28)
meter.BackgroundColor3 = UiStyle.COLORS.Ink
meter.BackgroundTransparency = 0.3 -- bright flesh would swallow the thin rungs
meter.Parent = vitals
UiStyle.corner(meter, 14)
local rungs = Instance.new("Frame")
rungs.Position = UDim2.fromOffset(10, 3)
rungs.Size = UDim2.fromOffset(88, 22)
rungs.BackgroundTransparency = 1
rungs.Parent = meter
local levelLabel = label(meter, "", 104, 0, 44, 28, UiStyle.FONT_TITLE, 14, UiStyle.COLORS.Text)
levelLabel.TextStrokeColor3 = UiStyle.COLORS.Ink
levelLabel.TextStrokeTransparency = 0.25
local turnMeter = helix(rungs, 88, 22, 12, false)

local toastGui = Instance.new("ScreenGui")
toastGui.Name = "LevelUp"
toastGui.ResetOnSpawn = false
toastGui.IgnoreGuiInset = true
toastGui.Enabled = false
toastGui.Parent = playerGui
UiStyle.fitToScreen(toastGui, Vector2.new(900, 420))
local toast =
	UiStyle.glassPanel(toastGui, UDim2.fromOffset(430, 62), UDim2.new(0.5, -215, 0, 116), 18, nil)
local toastTitle = label(toast, "", 0, 8, 430, 24, UiStyle.FONT_TITLE, 20, UiStyle.COLORS.Gold)
local toastText = label(toast, "", 0, 33, 430, 20, UiStyle.FONT_BODY, 15, UiStyle.COLORS.Text)
toastTitle.TextXAlignment = Enum.TextXAlignment.Center
toastText.TextXAlignment = Enum.TextXAlignment.Center

local seenClass, seenLevel = me:GetAttribute("ClassId"), nil :: number?
local toasts = 0
me:GetAttributeChangedSignal("Level"):Connect(function()
	local classId, level = tostring(me:GetAttribute("ClassId")), me:GetAttribute("Level") :: number
	local rose = seenClass == classId and seenLevel ~= nil and level > seenLevel
	seenClass, seenLevel = classId, level
	-- Loading also raises the level, from 1 to what was saved.
	if
		not rose
		or Workspace:GetAttribute("Phase") == "Hub"
		or me:GetAttribute("ProgressState") == "loading"
	then
		return
	end
	while Workspace:GetAttribute("Phase") == "Adaptation" do -- the note would cover the cards
		task.wait(0.5)
	end
	local kind, words = Progression.describe(classId, level)
	toastTitle.Text = `LEVEL {level}`
	toastText.Text = if Progression.TRACKS[classId].choices[level]
		then `{kind}: choose it at your tube in the lobby.`
		else words
	toastGui.Enabled = true
	Sfx.play("chime", 0.4)
	toasts += 1
	local mine = toasts
	task.wait(4)
	if mine == toasts then
		toastGui.Enabled = false
	end
end)

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	if gui.Enabled and view then
		local _, have, need = Progression.levelOf(dnaOf(view))
		turnStrand(t * 0.9, if need == 0 then 1 else have / need, classColor(view))
	end
	if vitals.Visible then
		local classId = tostring(me:GetAttribute("ClassId") or "Macrophage")
		local level, have, need = Progression.levelOf(dnaOf(classId))
		turnMeter(t * 1.3, if need == 0 then 1 else have / need, classColor(classId))
		levelLabel.Text = `LV {level}`
	end
end)
