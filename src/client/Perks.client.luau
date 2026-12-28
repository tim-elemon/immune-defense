--!strict
-- The client's half of the perks: what only this player sees (glows, the small meter) and what moves them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local P, M = Tuning.Perks, Tuning.Movement
local me = Players.LocalPlayer
local movedRemote = Remotes.waitFor("Moved")

local perks: { [string]: boolean } = {}
local function readPerks()
	table.clear(perks)
	for id in string.gmatch(tostring(me:GetAttribute("Perks") or ""), "[%w_]+") do
		perks[id] = true
	end
	Movement.canSwing = perks.swing == true
end
me:GetAttributeChangedSignal("Perks"):Connect(readPerks)
readPerks()

-- A line under the crosshair for whatever the class is counting.
local gui = Instance.new("ScreenGui")
gui.Name = "PerkMeter"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = me:WaitForChild("PlayerGui")
UiStyle.fitToScreen(gui, Vector2.new(900, 420))
local meter = Instance.new("TextLabel")
meter.AnchorPoint = Vector2.new(0.5, 0)
meter.Position = UDim2.new(0.5, 0, 0.5, 44)
meter.Size = UDim2.fromOffset(320, 20)
meter.BackgroundTransparency = 1
meter.Font = UiStyle.FONT_TITLE
meter.TextSize = 14
meter.TextColor3 = UiStyle.COLORS.Gold
meter.TextStrokeColor3 = UiStyle.COLORS.Ink
meter.TextStrokeTransparency = 0.25
meter.Text = ""
meter.Parent = gui

-- Enemies this player may see through walls.
local glows: { [Model]: Highlight } = {}
local function glow(enemy: Model, color: Color3?)
	local light = glows[enemy]
	if color and not light then
		light = Instance.new("Highlight")
		light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		light.FillTransparency = 0.55
		light.OutlineTransparency = 0.1
		light.FillColor, light.OutlineColor = color, color
		light.Parent = enemy
		glows[enemy] = light
	elseif light and not color then
		light:Destroy()
		glows[enemy] = nil
	end
end

-- Perfect Match: a ring on every weak point, through walls, for the whole squad.
local rings: { [Instance]: BillboardGui } = {}
local function ring(weak: Instance, on: boolean)
	if on and not rings[weak] then
		local gui = Instance.new("BillboardGui")
		gui.Name = "WeakRing"
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Size = UDim2.new(3.4, 8, 3.4, 8) -- the pixels keep it visible from afar
		gui.Parent = weak
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromScale(0.7, 0.7)
		dot.BackgroundColor3 = UiStyle.COLORS.Gold
		dot.BackgroundTransparency = 0.65
		dot.Parent = gui
		UiStyle.corner(dot, 200)
		UiStyle.stroke(dot, UiStyle.COLORS.Gold, 3, 0)
		rings[weak] = gui
	elseif rings[weak] and not on then
		rings[weak]:Destroy()
		rings[weak] = nil
	end
end

local function matching(): boolean
	local now = Workspace:GetServerTimeNow()
	for _, ally in Players:GetPlayers() do
		if
			ally:GetAttribute("Ultimate") == "perfect_match"
			and now < ((ally:GetAttribute("UltUntil") or 0) :: number)
		then
			return true
		end
	end
	return false
end

Remotes.waitFor("ShotFeedback").OnClientEvent:Connect(function(kind: string)
	if perks.airborne and not Movement.grounded and string.find(kind, "kill") then
		Movement.dashes = math.min(M.Dashes, Movement.dashes + 1)
	end
end)

local wasSliding, wasAiming, aimedAt = false, false, 0
local launchedAt = 0
local HOT = math.cos(math.rad(35))

RunService.RenderStepped:Connect(function()
	if wasSliding and not Movement.sliding then
		movedRemote:FireServer("slideEnd")
	end
	wasSliding = Movement.sliding
	if Movement.aiming ~= wasAiming then
		wasAiming = Movement.aiming
		aimedAt = os.clock()
		movedRemote:FireServer(if wasAiming then "aim" else "aimEnd")
	end
	Movement.fallLimit = if perks.airborne and Movement.aiming then P.AirborneFall else math.huge

	local character = me.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local fighting = not Movement.calm and root ~= nil and me:GetAttribute("IsDead") ~= true
	local text = tostring(me:GetAttribute("Meter") or "")
	if perks.held_breath and Movement.aiming then
		text = if os.clock() - aimedAt >= P.BreathTime then "BREATH HELD" else ""
	end
	meter.Text = if fighting then text else ""

	local chasing = false
	local match = matching()
	if perks.chemotaxis or perks.most_wanted or match or next(glows) or next(rings) then
		for _, enemy in Workspace:GetChildren() do
			if not enemy:IsA("Model") or not enemy:GetAttribute("IsEnemy") then
				continue
			end
			local weak = enemy:FindFirstChild("Weakpoint")
			if weak then
				ring(weak, match)
			end
			local hurt = perks.chemotaxis and enemy:GetAttribute("Hurt") == true
			local wanted = enemy:GetAttribute("WantedBy") == me.UserId
			glow(
				enemy,
				if hurt then UiStyle.COLORS.Danger elseif wanted then UiStyle.COLORS.Gold else nil
			)
			if hurt and root and enemy.PrimaryPart then
				local to = (enemy.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
				local go = Movement.velocity * Vector3.new(1, 0, 1)
				chasing = chasing
					or (go.Magnitude > 5 and to.Magnitude > 1 and to.Unit:Dot(go.Unit) > HOT)
			end
		end
		for enemy in glows do
			if not enemy.Parent then
				glows[enemy] = nil
			end
		end
		for weak in rings do
			if not weak:IsDescendantOf(Workspace) then
				rings[weak] = nil
			end
		end
	end
	local windy = Workspace:GetServerTimeNow() < ((me:GetAttribute("WindUntil") or 0) :: number)
	Movement.perkMult = (if chasing then P.ChemoSpeed else 1) * (if windy then P.WindSpeed else 1)

	if perks.trap_jump and root and fighting and os.clock() - launchedAt > 0.8 then
		local folder = Workspace:FindFirstChild("ImmuneActiveFx")
		for _, trap in if folder then folder:GetChildren() else {} do
			if
				trap.Name == "NETosisTrap"
				and trap:GetAttribute("Owner") == me.UserId
				and ((trap :: BasePart).Position - root.Position).Magnitude
					< (trap :: BasePart).Size.X * 0.3
			then
				launchedAt = os.clock()
				Movement.launch(
					Movement.velocity * Vector3.new(1, 0, 1) + Vector3.yAxis * P.TrapJumpUp
				)
				break
			end
		end
	end
end)
