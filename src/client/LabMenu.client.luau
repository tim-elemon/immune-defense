--!strict
-- The testing lab's menu: enemies, your cell and your cards, at the side so that you see what it does. It is open while
-- the local attribute LabOpen is set; the server (Lab.luau) decides what happens.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Adaptations = require(Shared:WaitForChild("Adaptations"))
local Classes = require(Shared:WaitForChild("Classes"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local Progression = require(Shared:WaitForChild("Progression"))
local Objectives = require(Shared:WaitForChild("Objectives"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Stages = require(Shared:WaitForChild("Stages"))
local L = require(Shared:WaitForChild("Tuning")).Lab
local WaveState = require(Shared:WaitForChild("WaveState"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local me = Players.LocalPlayer
local lab = Remotes.waitFor("Lab")
local WIDTH, HEIGHT, EDGE = 440, 640, 14
local INNER = WIDTH - 2 * EDGE

local gui = Instance.new("ScreenGui")
gui.Name = "LabMenu"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 4
gui.Enabled = false
gui.Parent = me:WaitForChild("PlayerGui")
UiStyle.fitToScreen(gui, Vector2.new(760, HEIGHT + 24 + 2 * UiStyle.EDGE))

local panel = UiStyle.glassPanel(
	gui,
	UDim2.fromOffset(WIDTH, HEIGHT),
	UDim2.new(0, 16 + UiStyle.EDGE, 0.5, -HEIGHT / 2),
	18,
	C.FleshBorder
)
panel.BackgroundTransparency = 0.06
panel.Active = true

-- Every button that shows a state registers how to paint itself; all are repainted when something changes.
local painters: { () -> () } = {}
local function paint()
	for _, one in painters do
		one()
	end
end

local function text(
	parent: Instance,
	words: string,
	pos: UDim2,
	size: UDim2,
	textSize: number,
	color: Color3,
	font: Enum.Font?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Position, label.Size = pos, size
	label.BackgroundTransparency = 1
	label.Font = font or UiStyle.FONT_TITLE
	label.TextSize, label.TextColor3 = textSize, color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Text = words
	label.Parent = parent
	return label
end

local function button(
	parent: Instance,
	words: string,
	x: number,
	y: number,
	w: number,
	h: number
): TextButton
	local b = Instance.new("TextButton")
	b.Position, b.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	b.BackgroundColor3 = C.FleshShadow
	b.TextColor3 = C.Text
	b.Font = UiStyle.FONT_TITLE
	b.TextSize = 13
	b.TextTruncate = Enum.TextTruncate.AtEnd
	b.Text = words
	b.Parent = parent
	UiStyle.corner(b, 9)
	return b
end

-- A button that is lit while `on()` is true.
local function lamp(b: TextButton, on: () -> boolean, color: Color3?)
	local rim = UiStyle.stroke(b, C.RoseSheen, 1.2, 0.5)
	table.insert(painters, function()
		local lit = on()
		b.BackgroundColor3 = if lit then (color or C.Health):Lerp(C.Ink, 0.45) else C.FleshShadow
		b.TextColor3 = if lit then C.Text else C.Muted
		rim.Color = if lit then color or C.Health else C.RoseSheen
		rim.Transparency = if lit then 0 else 0.6
	end)
end

-- A row of buttons of which one is chosen.
local function choice(
	parent: Instance,
	y: number,
	h: number,
	items: { { id: any, label: string } },
	get: () -> any,
	set: (any) -> ()
)
	local w = (INNER - (#items - 1) * 6) / #items
	for i, item in items do
		local b = button(parent, item.label, (i - 1) * (w + 6), y, w, h)
		lamp(b, function()
			return get() == item.id
		end, C.Accent)
		b.Activated:Connect(function()
			set(item.id)
			paint()
		end)
	end
end

local function title(parent: Instance, words: string, y: number, note: string?)
	text(parent, words, UDim2.fromOffset(2, y), UDim2.fromOffset(INNER, 18), 13, C.Gold)
	if note then
		text(
			parent,
			note,
			UDim2.fromOffset(130, y),
			UDim2.fromOffset(INNER - 132, 18),
			14,
			C.Text,
			UiStyle.FONT_BODY
		).TextXAlignment =
			Enum.TextXAlignment.Right
	end
end

-- Tabs ---------------------------------------------------------------------------------------------------------

text(panel, "TESTING LAB", UDim2.fromOffset(EDGE + 2, 12), UDim2.fromOffset(240, 26), 20, C.Text)
local close = button(panel, `{UiStyle.keyHint("[G] ")}CLOSE`, WIDTH - EDGE - 104, 10, 104, 32)
close.Activated:Connect(function()
	me:SetAttribute("LabOpen", nil)
end)

local tab = "ENEMIES"
local pages: { [string]: Frame } = {}
for i, name in { "ENEMIES", "CELL", "CARDS", "TASKS" } do
	local page = Instance.new("Frame")
	page.Position = UDim2.fromOffset(EDGE, 98)
	page.Size = UDim2.fromOffset(INNER, HEIGHT - 98 - 60)
	page.BackgroundTransparency = 1
	page.Parent = panel
	pages[name] = page
	local w = (INNER - 18) / 4
	local b = button(panel, name, EDGE + (i - 1) * (w + 6), 52, w, 36)
	b.TextSize = 15
	lamp(b, function()
		return tab == name
	end, C.Gold)
	b.Activated:Connect(function()
		tab = name
		paint()
	end)
end
table.insert(painters, function()
	for name, page in pages do
		page.Visible = name == tab
	end
end)

-- Enemies ------------------------------------------------------------------------------------------------------

local enemies = pages.ENEMIES
local picked: { [string]: boolean } = { EColi = true }
local amount, organ, level, wave = 5, "heart", "easy", 5

title(enemies, "WHO", 0)
local species = {}
for id, def in WaveState.ENEMIES do
	if not def.kin then
		table.insert(species, { id = id, label = def.label })
	end
end
table.sort(species, function(a, b)
	return a.label < b.label
end)
for i, item in species do
	local w = (INNER - 12) / 3
	local b = button(enemies, item.label, (i - 1) % 3 * (w + 6), 22 + (i - 1) // 3 * 34, w, 29)
	b.TextSize = 12
	local c = WaveState.ENEMIES[item.id].color
	lamp(b, function()
		return picked[item.id] == true
	end, Color3.new(c[1], c[2], c[3]))
	b.Activated:Connect(function()
		picked[item.id] = if picked[item.id] then nil else true
		paint()
	end)
end
local y = 22 + math.ceil(#species / 3) * 34 + 4
title(enemies, "TARGETS", y, `{L.Health}x their match health, so they last longer`)
local amounts = {}
for i, n in L.Amounts do
	amounts[i] = { id = n, label = tostring(n) }
end
choice(enemies, y + 22, 30, amounts, function()
	return amount
end, function(n)
	amount = n
end)
local spawn = button(enemies, "", 0, y + 58, INNER, 40)
spawn.TextSize = 17
lamp(spawn, function()
	spawn.Text = if next(picked) then `SPAWN {amount} · {L.Health}x HEALTH` else "PICK AN ENEMY"
	return next(picked) ~= nil
end)
spawn.Activated:Connect(function()
	local ids = {}
	for id in picked do
		table.insert(ids, id)
	end
	lab:FireServer("spawn", ids, amount)
end)

y += 112
title(enemies, "SAMPLE WAVE", y, "Same enemies and health as in a solo match")
local organs, levels = {}, {}
for i, stage in Stages.LIST do
	organs[i] = { id = stage.id, label = string.upper(stage.id) }
end
for i, one in Difficulty.LIST do
	levels[i] = { id = one.id, label = one.label }
end
choice(enemies, y + 22, 28, organs, function()
	return organ
end, function(id)
	organ = id
end)
choice(enemies, y + 55, 28, levels, function()
	return level
end, function(id)
	level = id
end)
local less = button(enemies, "−", 0, y + 88, 40, 36)
local more = button(enemies, "+", INNER - 40, y + 88, 40, 36)
less.TextSize, more.TextSize = 22, 22
local sample = button(enemies, "", 46, y + 88, INNER - 92, 36)
lamp(sample, function()
	sample.Text = `SPAWN WAVE {wave} · MATCH HEALTH`
	return true
end)
less.Activated:Connect(function()
	wave = math.max(1, wave - 1)
	paint()
end)
more.Activated:Connect(function()
	wave = math.min(#WaveState.wavesFor(organ), wave + 1)
	paint()
end)
sample.Activated:Connect(function()
	lab:FireServer("wave", organ, level, wave)
end)

y += 134
for i, switch in
	{
		{ name = "LabAlive", label = "ALIVE" },
		{ name = "LabUndying", label = "CAN'T DIE" },
		{ name = "LabFast", label = "NO COOLDOWNS" },
	}
do
	local w = (INNER - 12) / 3
	local b = button(enemies, "", (i - 1) * (w + 6), y, w, 32)
	b.TextSize = 12
	lamp(b, function()
		local on = Workspace:GetAttribute(switch.name) == true
		b.Text = if switch.name == "LabAlive" and not on
			then "STANDING STILL"
			else `{switch.label}{if on then " · ON" else ""}`
		return on
	end)
	b.Activated:Connect(function()
		lab:FireServer("switch", switch.name, Workspace:GetAttribute(switch.name) ~= true)
	end)
end
local clear = button(enemies, "", 0, y + 40, INNER, 32)
clear.Activated:Connect(function()
	lab:FireServer("clear")
end)

-- Cell and cards: built anew for every class ---------------------------------------------------------------------

local function list(page: Frame, top: number): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(0, top)
	scroll.Size = UDim2.new(1, 0, 1, -top)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = page
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	return scroll
end

-- A wide button with a name, what it does and a small word at the right.
local function row(
	scroll: ScrollingFrame,
	order: number,
	name: string,
	about: string,
	tag: string,
	color: Color3,
	on: () -> boolean
): TextButton
	local b = button(scroll, "", 0, 0, INNER - 12, 50)
	b.LayoutOrder = order
	text(b, name, UDim2.fromOffset(12, 5), UDim2.new(1, -110, 0, 16), 13, color)
	text(b, tag, UDim2.new(1, -98, 0, 5), UDim2.fromOffset(88, 16), 10, C.Muted).TextXAlignment =
		Enum.TextXAlignment.Right
	text(
		b,
		about,
		UDim2.fromOffset(12, 21),
		UDim2.new(1, -24, 0, 27),
		14,
		C.Text,
		UiStyle.FONT_BODY
	)
	lamp(b, on)
	return b
end

local classId = ""
local function owns(attribute: string, id: string): boolean
	return table.find(string.split(tostring(me:GetAttribute(attribute) or ""), ","), id) ~= nil
end

local classes = {}
for i, def in Classes.ROSTER do
	classes[i] = {
		id = def.id,
		label = if def.id == "NKT" then "NKT CELL" else string.upper(def.displayName),
	}
end
choice(pages.CELL, 0, 36, classes, function()
	return classId
end, function(id)
	lab:FireServer("class", id)
end)
local choices = list(pages.CELL, 44)

local STRENGTH = { mutation = 1, rare = 2, uncommon = 3, common = 4 }
local count = text(pages.CARDS, "", UDim2.fromOffset(2, 6), UDim2.fromOffset(240, 20), 14, C.Gold)
local none = button(pages.CARDS, "ALL OFF", INNER - 110, 0, 110, 32)
none.Activated:Connect(function()
	lab:FireServer("noCards")
end)
local cards = list(pages.CARDS, 40)

-- Tasks: any objective, as it is alone on an easy bed --------------------------------------------------------------
local tasks = list(pages.TASKS, 0)
for i, def in Objectives.LIST do
	local b = row(tasks, i, def.name, def.goal, "", C.Gold, function()
		return Workspace:GetAttribute("Objective") == def.id
	end)
	b.Activated:Connect(function()
		lab:FireServer("objective", def.id)
		me:SetAttribute("LabOpen", nil) -- the clock is running
	end)
end
local stop = button(tasks, "END THE TASK", 0, 0, INNER - 12, 34)
stop.LayoutOrder = 99
lamp(stop, function()
	return (Workspace:GetAttribute("Objective") or "") ~= ""
end, C.Danger)
stop.Activated:Connect(function()
	lab:FireServer("objective")
end)

local fixed = #painters
local function rebuild()
	classId = tostring(me:GetAttribute("ClassId") or "Macrophage")
	while #painters > fixed do
		table.remove(painters)
	end
	for _, scroll in { choices, cards } do
		for _, old in scroll:GetChildren() do
			if old:IsA("GuiObject") then
				old:Destroy()
			end
		end
	end
	local order = 0
	for _, atLevel in Progression.CHOICE_LEVELS do
		local options = table.clone(Progression.TRACKS[classId].choices[atLevel])
		if atLevel == 9 then
			table.insert(
				options,
				1,
				{ id = "", name = "Usual gun", description = "The gun you started with." }
			)
		end
		local head = text(
			choices,
			if atLevel == 9
				then "GUN"
				elseif atLevel == 10 then "ULTIMATE"
				else `PERK · LEVEL {atLevel}`,
			UDim2.new(),
			UDim2.fromOffset(INNER, 22),
			13,
			C.Gold
		)
		order += 1
		head.LayoutOrder = order
		for _, option in options do
			order += 1
			local b = row(choices, order, option.name, option.description, "", C.Text, function()
				return if option.id == ""
					then (me:GetAttribute("Gun") or "") == ""
					else owns("Perks", option.id)
			end)
			b.Activated:Connect(function()
				Remotes.waitFor("ChoosePerk"):FireServer(classId, atLevel, option.id)
			end)
		end
	end
	local all = table.clone(Adaptations.getForClass(classId))
	table.sort(all, function(a, b)
		if a.strength ~= b.strength then
			return STRENGTH[a.strength] < STRENGTH[b.strength]
		end
		return a.name < b.name
	end)
	for i, card in all do
		local tag, color = UiStyle.strengthBadge(card.strength)
		local b = row(cards, i, card.name, card.description, tag, color, function()
			return owns("OwnedAdaptationIds", card.id)
		end)
		b.Activated:Connect(function()
			lab:FireServer("card", card.id)
		end)
	end
	paint()
end

-- The way out: held for a moment, so that nobody leaves by accident -------------------------------------------------

local leave = button(panel, "", EDGE, HEIGHT - 50, INNER, 38)
leave.AutoButtonColor = false
leave.ClipsDescendants = true
local fill = Instance.new("Frame")
fill.BackgroundColor3 = C.Danger
fill.BackgroundTransparency = 0.25
fill.BorderSizePixel = 0
fill.Size = UDim2.fromScale(0, 1)
fill.Parent = leave
UiStyle.corner(fill, 9)
local words = text(leave, "HOLD TO LEAVE THE LAB", UDim2.new(), UDim2.fromScale(1, 1), 14, C.Text)
words.TextXAlignment = Enum.TextXAlignment.Center
words.ZIndex = 2
local heldSince: number? = nil
local PRESSES = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.Touch] = true,
}
leave.InputBegan:Connect(function(input)
	if PRESSES[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonA then
		heldSince = os.clock()
	end
end)
-- Letting go and sliding off both end it.
leave.InputEnded:Connect(function(input)
	if
		PRESSES[input.UserInputType]
		or input.KeyCode == Enum.KeyCode.ButtonA
		or input.UserInputType == Enum.UserInputType.MouseMovement
	then
		heldSince = nil
	end
end)

local seen = -1
RunService.RenderStepped:Connect(function()
	if not gui.Enabled then
		return
	end
	local share = if heldSince then (os.clock() - heldSince) / L.LeaveHold else 0
	fill.Size = UDim2.fromScale(math.min(1, share), 1)
	if share >= 1 then
		heldSince = nil
		me:SetAttribute("LabOpen", nil)
		Remotes.waitFor("ReturnToHub"):FireServer()
	end
	local alive = 0
	for _, enemy in Workspace:GetChildren() do
		alive += if enemy:GetAttribute("IsEnemy") then 1 else 0
	end
	if alive ~= seen then
		seen = alive
		clear.Text = `CLEAR ALL · {alive} OF {L.Most}`
	end
end)

table.insert(painters, fixed + 1, function()
	local on = 0
	for id in string.gmatch(tostring(me:GetAttribute("OwnedAdaptationIds") or ""), "[^,]+") do
		on += if id ~= "" then 1 else 0
	end
	count.Text = `{on} {if on == 1 then "CARD" else "CARDS"} ON`
end)
fixed += 1

local function open()
	local wanted = me:GetAttribute("LabOpen") == true
		and Workspace:GetAttribute("Phase") == "Testing"
	heldSince = nil
	if wanted and not gui.Enabled then
		rebuild()
	end
	gui.Enabled = wanted
end
me:GetAttributeChangedSignal("LabOpen"):Connect(open)
Workspace:GetAttributeChangedSignal("Phase"):Connect(open)
me.AttributeChanged:Connect(function(name)
	if not gui.Enabled then
		return
	elseif name == "ClassId" then
		rebuild()
	elseif name == "Perks" or name == "Gun" or name == "OwnedAdaptationIds" then
		paint()
	end
end)
Workspace.AttributeChanged:Connect(function(name)
	if gui.Enabled and (string.sub(name, 1, 3) == "Lab" or name == "Objective") then
		paint()
	end
end)
open()
