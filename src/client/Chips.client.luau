--!strict
-- A row of small chips above the ability: which cards and perks work right now, how far along they are, and a flash when
-- one triggers. Dim: waiting. Filling ring: progress. Lit: working. Also writes the same into the [V] list.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Chips = require(Shared:WaitForChild("Chips"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tuning = require(Shared:WaitForChild("Tuning")).Chips
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.COLORS
local me = Players.LocalPlayer
local SIZE = 34
local FLASH = 0.45

local row = Instance.new("Frame")
row.Name = "Chips"
row.AnchorPoint = Vector2.new(0, 1)
row.Position = UDim2.fromOffset(4, -14)
row.Size = UDim2.fromOffset(300, SIZE + 12)
row.BackgroundTransparency = 1
row.Visible = Tuning.Size > 0
row.Parent = me:WaitForChild("PlayerGui"):WaitForChild("ImmuneHud"):WaitForChild("Vitals")
local scale = Instance.new("UIScale")
scale.Scale = math.max(Tuning.Size, 0.01)
scale.Parent = row
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 10)
layout.Parent = row

type Chip = {
	frame: Frame,
	face: Frame,
	icon: TextLabel,
	count: TextLabel,
	word: TextLabel,
	halves: { UIGradient },
	bump: UIScale,
}

local function label(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Size, text.Position = size, position
	text.BackgroundTransparency = 1
	text.Font = UiStyle.FONT_TITLE
	text.TextSize = textSize
	text.TextColor3 = C.Text
	text.TextStrokeColor3 = C.Ink
	text.TextStrokeTransparency = 0.2
	text.ZIndex = 4
	text.Parent = parent
	return text
end

local function make(): Chip
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(SIZE, SIZE + 12)
	frame.BackgroundTransparency = 1
	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromOffset(SIZE / 2, SIZE / 2)
	disc.Size = UDim2.fromOffset(SIZE, SIZE)
	disc.BackgroundColor3 = C.Ink
	disc.BackgroundTransparency = 0.35
	disc.Parent = frame
	UiStyle.corner(disc, SIZE)
	local bump = Instance.new("UIScale")
	bump.Parent = disc

	-- The ring is a gold disc behind the face, cut in two halves. Turning a half's gradient uncovers it.
	local halves = {}
	for side = 0, 1 do
		local window = Instance.new("Frame")
		window.Size = UDim2.fromScale(0.5, 1)
		window.Position = UDim2.fromScale(0.5 - side * 0.5, 0)
		window.BackgroundTransparency = 1
		window.ClipsDescendants = true
		window.ZIndex = 2
		window.Parent = disc
		local half = Instance.new("Frame")
		half.Size = UDim2.fromScale(2, 1)
		half.Position = UDim2.fromScale(side - 1, 0)
		half.BackgroundColor3 = C.Gold
		half.ZIndex = 2
		half.Parent = window
		UiStyle.corner(half, SIZE)
		local cut = Instance.new("UIGradient")
		cut.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		cut.Parent = half
		table.insert(halves, cut)
	end
	local face = Instance.new("Frame")
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.new(1, -7, 1, -7)
	face.ZIndex = 3
	face.Parent = disc
	UiStyle.corner(face, SIZE)
	return {
		frame = frame,
		face = face,
		bump = bump,
		halves = halves,
		icon = label(disc, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), 15),
		count = label(disc, UDim2.fromOffset(22, 14), UDim2.fromScale(0.94, 0.1), 13),
		word = label(
			frame,
			UDim2.fromOffset(SIZE + 12, 10),
			UDim2.fromOffset(SIZE / 2, SIZE + 7),
			9
		),
	}
end

local chips: { [string]: Chip } = {}
local flashed: { [string]: number } = {}

-- Every pickup and buff has a sound of its own. It waits a moment, so that the kill that caused it does not cover it.
local AFTER_KILL = 0.08
local restUntil: { [string]: number } = {}
local function sound(id: string, speed: number)
	local cue = Chips.SOUND[id]
	if os.clock() < (restUntil[id] or 0) then
		return
	end
	restUntil[id] = os.clock() + (cue.rest or 0.1)
	task.delay(AFTER_KILL, Sfx.cue, id, cue.volume, speed)
end
Remotes.waitFor("Fx").OnClientEvent:Connect(function(kind: string, id: string)
	if kind == "flash" then
		flashed[id] = os.clock()
		for name, cue in Chips.SOUND do
			if cue.on == "flash" and (cue.card or name) == id then
				sound(name, 1)
			end
		end
	end
end)

local function ids(attribute: string): { string }
	local out = {}
	for id in string.gmatch(tostring(me:GetAttribute(attribute) or ""), "[%w_]+") do
		table.insert(out, id)
	end
	return out
end

-- Perks first, then cards in the order they were picked.
local mine: { string } = {}
local function gather()
	mine = ids("Perks")
	table.move(ids("OwnedAdaptationIds"), 1, 99, #mine + 1, mine)
end
me:GetAttributeChangedSignal("Perks"):Connect(gather)
me:GetAttributeChangedSignal("OwnedAdaptationIds"):Connect(gather)
gather()

local states: { [string]: Chips.State } = {}
local function read()
	local before, now = states, Workspace:GetServerTimeNow()
	states = Chips.read(tostring(me:GetAttribute("Chips") or ""))
	for id, state in states do
		local heard, speed = Chips.heard(id, before[id], state, now)
		if heard then
			sound(id, speed)
		end
	end
end
me:GetAttributeChangedSignal("Chips"):Connect(read)
read()

-- The busiest ones get a place. They keep their order, so nothing jumps around.
local function choose(now: number): { string }
	local ranked = {}
	for order, id in mine do
		if not Chips.LOOK[id] or (id == "swallow" and not states[id]) then
			continue
		end
		local lit, share = Chips.show(states[id], now)
		local recent = os.clock() - (flashed[id] or -math.huge) < 2
		local rank = if lit or recent then 2 elseif share > 0 then 1 else 0
		table.insert(ranked, { id = id, order = order, rank = rank })
	end
	table.sort(ranked, function(a, b)
		return if a.rank == b.rank then a.order < b.order else a.rank > b.rank
	end)
	local out = {}
	for i = 1, math.min(#ranked, Tuning.Most) do
		out[i] = ranked[i].id
	end
	return out
end

local function draw(id: string, order: number, now: number)
	local chip = chips[id]
	if not chip then
		chip = make()
		chip.icon.Text, chip.word.Text = Chips.LOOK[id][1], Chips.LOOK[id][2]
		chip.frame.Parent = row
		chips[id] = chip
	end
	local lit, share, count = Chips.show(states[id], now)
	local glow = math.max(0, 1 - (os.clock() - (flashed[id] or -math.huge)) / FLASH)
	local bright = lit or glow > 0
	chip.frame.LayoutOrder = order
	chip.bump.Scale = 1 + glow * 0.35
	chip.face.BackgroundColor3 = (if lit then C.FleshBorder else C.Ink):Lerp(C.Gold, glow)
	chip.icon.TextTransparency = if bright then 0 elseif share > 0 then 0.2 else 0.5
	chip.word.TextTransparency = if bright then 0 elseif share > 0 then 0.1 else 0.3
	chip.word.TextColor3 = if bright then C.Gold else C.Text
	chip.count.Text = count
	-- A lit chip that will end shows how it runs out only by its number; the ring stays whole.
	local turn = (if lit then 1 else share) * 360
	chip.halves[1].Rotation = math.clamp(turn, 0, 180)
	chip.halves[2].Rotation = math.clamp(turn, 180, 360)
end

RunService.RenderStepped:Connect(function()
	local now = Workspace:GetServerTimeNow()
	local shown = {}
	for _, id in if row.Visible and me:GetAttribute("IsDead") ~= true then choose(now) else {} do
		shown[id] = true
		draw(id, table.find(mine, id) :: number, now)
	end
	for id, chip in chips do
		if not shown[id] then
			chip.frame:Destroy()
			chips[id] = nil
		end
	end
	for _, text in CollectionService:GetTagged("CardState") do
		local id = tostring(text:GetAttribute("Card"))
		local lit, share, count = Chips.show(states[id], now)
		text.Text = if not Chips.LOOK[id]
			then "ALWAYS ON"
			elseif lit then "WORKING"
			elseif
				share > 0
				and count ~= ""
				and states[id].have > 0
			then `{count} / {states[id].need}`
			elseif share > 0 then "CHARGING"
			else "WAITING"
		text.TextColor3 = if lit then C.Gold elseif share > 0 then C.Text else C.Muted
	end
end)
