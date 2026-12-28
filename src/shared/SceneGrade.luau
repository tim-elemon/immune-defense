--!strict
-- Lighting, fog, bloom and colour grade for every place a player can stand in, applied by each client.
local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")

local Tuning = require(script.Parent:WaitForChild("Tuning"))

type Scene = {
	shadows: boolean,
	brightness: number, -- sun; 0 in the organs, where hub sun shadows otherwise linger as dark patches
	exposure: number,
	ambient: Color3,
	outdoor: Color3,
	fog: Color3?, -- set in the organs only; see the Atmosphere note in apply()
	fogEnd: number?,
	saturation: number,
	contrast: number,
	tint: Color3,
	bloom: number,
	bloomThreshold: number,
	bloomSize: number,
	tissue: string?, -- MaterialVariant whose capillaries glow (EnemyAnimator drives how brightly)
	glow: Color3?,
}

local rgb = Color3.fromRGB

local SCENES: { [string]: Scene } = {
	-- Cold and clinical, the opposite of the organs.
	hub = {
		shadows = true,
		brightness = 1.65,
		exposure = -0.14,
		ambient = rgb(108, 120, 132),
		outdoor = rgb(84, 96, 108),
		saturation = -0.26,
		contrast = 0.04,
		tint = rgb(240, 242, 246),
		bloom = 0.24,
		bloomThreshold = 1.45,
		bloomSize = 18,
	},
	lab = {
		shadows = false,
		brightness = 1.65,
		exposure = -0.1,
		ambient = rgb(128, 144, 156),
		outdoor = rgb(104, 120, 132),
		saturation = -0.26,
		contrast = 0.04,
		tint = rgb(240, 242, 246),
		bloom = 0.24,
		bloomThreshold = 1.45,
		bloomSize = 18,
	},
	-- Arterial crimson, lit from inside.
	heart = {
		shadows = false,
		brightness = 0,
		exposure = -0.15,
		ambient = rgb(164, 140, 146),
		outdoor = rgb(164, 140, 146),
		fog = rgb(96, 40, 50),
		fogEnd = 420,
		saturation = -0.12,
		contrast = 0.06,
		tint = rgb(255, 240, 234),
		bloom = 0.7,
		bloomThreshold = 1.6,
		bloomSize = 36,
		tissue = "CardiacTissue",
		glow = rgb(255, 60, 70),
	},
	-- Oxygenated rose and lilac, the airiest of the three.
	lungs = {
		shadows = false,
		brightness = 0,
		exposure = -0.1,
		ambient = rgb(170, 150, 164),
		outdoor = rgb(170, 150, 164),
		fog = rgb(138, 86, 116),
		fogEnd = 460,
		saturation = 0.1,
		contrast = 0.06,
		tint = rgb(255, 238, 240),
		bloom = 0.7,
		bloomThreshold = 1.6,
		bloomSize = 36,
		tissue = "AlveolarMembrane",
		glow = rgb(255, 110, 180),
	},
	-- Amber bile and rust.
	liver = {
		shadows = false,
		brightness = 0,
		exposure = -0.05,
		ambient = rgb(172, 146, 128),
		outdoor = rgb(172, 146, 128),
		fog = rgb(112, 60, 34),
		fogEnd = 440,
		saturation = -0.3,
		contrast = 0.06,
		tint = rgb(255, 242, 226),
		bloom = 0.7,
		bloomThreshold = 1.6,
		bloomSize = 36,
		tissue = "HepaticTissue",
		glow = rgb(255, 130, 40),
	},
}

local SceneGrade = {}

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")

local function effect(className: string, name: string): any
	local found = Lighting:FindFirstChild(name)
	if not found then
		found = Instance.new(className :: any)
		found.Name = name
		found.Parent = Lighting
	end
	return found
end

function SceneGrade.apply(name: string)
	local scene = SCENES[name] or SCENES.heart
	local look = Tuning.Visuals

	Lighting.ClockTime = 12
	Lighting.GlobalShadows = scene.shadows
	Lighting.Brightness = scene.brightness
	Lighting.ExposureCompensation = scene.exposure
	Lighting.Ambient = scene.ambient
	Lighting.OutdoorAmbient = scene.outdoor
	-- The sky is blue, so in the organs it must not light, reflect in or haze anything. An Atmosphere
	-- always scatters sky colour and disables Fog, so it leaves Lighting there.
	Lighting.EnvironmentDiffuseScale = if scene.fog then 0 else 0.72
	Lighting.EnvironmentSpecularScale = if scene.fog then 0.15 else 1
	Lighting.FogColor = scene.fog or rgb(128, 134, 140)
	Lighting.FogStart = 40
	Lighting.FogEnd = scene.fogEnd or 900
	if atmosphere then
		atmosphere.Parent = if scene.fog then nil else Lighting
	end

	local bloom = effect("BloomEffect", "Bloom")
	bloom.Intensity = scene.bloom * look.Bloom
	bloom.Threshold = scene.bloomThreshold
	bloom.Size = scene.bloomSize

	local grade = effect("ColorCorrectionEffect", "ImmuneGrade")
	grade.Saturation = scene.saturation * look.Grade
	grade.Contrast = scene.contrast * look.Grade
	grade.TintColor = Color3.new(1, 1, 1):Lerp(scene.tint, look.Grade)

	local tissue = scene.tissue and MaterialService:FindFirstChild(scene.tissue)
	if tissue and scene.glow then
		tissue.EmissiveTint = scene.glow
	end
end

return SceneGrade
