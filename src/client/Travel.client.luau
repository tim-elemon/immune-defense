--!strict
-- The black "Entering patient" screen between two servers, and the note when a trip fails.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local me = Players.LocalPlayer
local FADE = TweenInfo.new(0.45)

local gui = Instance.new("ScreenGui")
gui.Name = "TravelScreen"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = me:WaitForChild("PlayerGui")
local black = Instance.new("CanvasGroup")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new()
black.GroupTransparency = 1
black.Parent = gui
local words = Instance.new("TextLabel")
words.AnchorPoint = Vector2.new(0.5, 0.5)
words.Position = UDim2.fromScale(0.5, 0.5)
words.Size = UDim2.fromScale(0.8, 0.1)
words.BackgroundTransparency = 1
words.TextColor3 = UiStyle.COLORS.Text
words.Font = UiStyle.FONT_TITLE
words.TextSize = 34
words.Parent = black

local function show(text: string)
	words.Text = text
	gui.Enabled = true
	TweenService:Create(black, FADE, { GroupTransparency = 0 }):Play()
end
local function hide()
	local fade = TweenService:Create(black, FADE, { GroupTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			gui.Enabled = false
		end
	end)
	fade:Play()
end

-- Text while leaving; the second value is set when the trip was called off.
Remotes.waitFor("Travel").OnClientEvent:Connect(function(text: string, failed: boolean?)
	show(text)
	if failed then
		task.wait(3)
		hide()
	else
		local cover = gui:Clone()
		local group = cover:FindFirstChildOfClass("CanvasGroup") :: CanvasGroup
		group.GroupTransparency = 0
		TeleportService:SetTeleportGui(cover)
	end
end)

-- On arrival stay black until this server has built its world and put us in it.
local arriving = TeleportService:GetLocalPlayerTeleportData() :: any
if typeof(arriving) == "table" then
	words.Text = if arriving.kind == "match" then "Entering patient…" else "Scrubbing in…"
	gui.Enabled = true
	black.GroupTransparency = 0
	local cover = TeleportService:GetArrivingTeleportGui()
	if cover then
		cover:Destroy()
	end
	local start = os.clock()
	repeat
		task.wait(0.1)
	until (Workspace:GetAttribute("Phase") and me.Character and os.clock() - start > 1)
		or os.clock() - start > 15
	hide()
end
