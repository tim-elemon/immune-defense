--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

local FOLDER_NAME = "ImmuneDefenseRemotes"
local NAMES = {
	"FireShot",
	"SwitchAmmo",
	"Reload",
	"UseAbility",
	"UseUltimate",
	"PickAdaptation",
	"OfferAdaptations",
	"ShotFeedback",
	"SelectClass",
	"LabSetClass",
	"LabToggleAdaptation",
	"LabSpawnDummy",
	"ReturnToHub",
	"OpenHubMenu",
	"Travel",
	"SetComfort",
	"ChoosePerk",
	"RerollAdaptations",
	"Moved",
	"Fx",
	"OrganHit",
}

function Remotes.getFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

function Remotes.ensureAll(): { [string]: RemoteEvent }
	local folder = Remotes.getFolder()
	local map: { [string]: RemoteEvent } = {}
	for _, name in NAMES do
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			map[name] = existing
		else
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
			map[name] = ev
		end
	end
	return map
end

function Remotes.waitFor(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
