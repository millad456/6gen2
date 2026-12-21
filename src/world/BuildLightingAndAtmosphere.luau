--!strict
-- BuildLightingAndAtmosphere.luau
-- Configures the golden-amber October dusk "Northern Paint" lighting stack for `6gen2`
-- (St. Laurent Lock Quarter + Royal Exhibition Pavilion) and builds distant non-overlapping
-- Laurentian ridge silhouettes around the N/W/S horizon (leaving East clear for Labs 1-5).
--
-- Safe to run directly in Roblox Studio Edit mode via execute_luau OR require() from a builder.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local BuildLightingAndAtmosphere = {}

-- Exact Northern Paint RGB palette mirror from src/client/World/Paint.luau
BuildLightingAndAtmosphere.Palette = {
	buff = Color3.fromRGB(196, 164, 112),
	buffWarm = Color3.fromRGB(208, 176, 122),
	buffShade = Color3.fromRGB(180, 148, 104),
	greystone = Color3.fromRGB(148, 144, 146),
	greystoneLight = Color3.fromRGB(160, 156, 154),
	greystoneDark = Color3.fromRGB(134, 130, 140),
	plum = Color3.fromRGB(102, 92, 118),
	cream = Color3.fromRGB(228, 218, 188),
	green = Color3.fromRGB(58, 96, 78),
	oxblood = Color3.fromRGB(118, 52, 52),
	stone = Color3.fromRGB(172, 176, 184),
	dark = Color3.fromRGB(136, 144, 166),
	brick = Color3.fromRGB(152, 86, 76),
	brickWarm = Color3.fromRGB(164, 96, 80),
	brickDeep = Color3.fromRGB(128, 72, 70),
	cobble = Color3.fromRGB(122, 118, 128),
	copper = Color3.fromRGB(122, 164, 142),
	copperDeep = Color3.fromRGB(98, 138, 130),
	slate = Color3.fromRGB(142, 150, 182),
	iron = Color3.fromRGB(48, 48, 60),
	ironLight = Color3.fromRGB(94, 90, 106),
	red = Color3.fromRGB(190, 66, 60),
	wood = Color3.fromRGB(152, 110, 84),
	woodDark = Color3.fromRGB(114, 80, 62),
	leather = Color3.fromRGB(172, 136, 112),
	gold = Color3.fromRGB(236, 194, 100),
	brass = Color3.fromRGB(200, 155, 60),
	pane = Color3.fromRGB(44, 48, 70),
	falls = Color3.fromRGB(150, 168, 172),
	foam = Color3.fromRGB(218, 228, 230),
	sky = Color3.fromRGB(226, 212, 152),
	dusk = Color3.fromRGB(222, 168, 150),
	zenith = Color3.fromRGB(92, 98, 148),
	cloud = Color3.fromRGB(86, 98, 126),
	cliff = Color3.fromRGB(122, 116, 134),
	cliffWarm = Color3.fromRGB(164, 150, 160),
	grass = Color3.fromRGB(136, 146, 96),
	water = Color3.fromRGB(34, 62, 68),
	waterGlow = Color3.fromRGB(56, 92, 92),
	lampGlow = Color3.fromRGB(255, 196, 108),
	sparAmber = Color3.fromRGB(255, 168, 48),
	sparViolet = Color3.fromRGB(148, 82, 248),
	mapleCrimson = Color3.fromRGB(148, 38, 34),
	mapleOrange = Color3.fromRGB(176, 74, 32),
	mapleAmber = Color3.fromRGB(192, 124, 38),
	mapleGold = Color3.fromRGB(196, 152, 54),
	pine = Color3.fromRGB(44, 72, 62),
	ink = Color3.fromRGB(26, 20, 38),
}

local EFFECT_NAMES = {
	"NorthernPaintAtmosphere",
	"NorthernPaintBloom",
	"NorthernPaintSunRays",
	"NorthernPaintGrade",
	"NorthernPaintSky",
}

local function clearExistingLightingObjects()
	for _, name in EFFECT_NAMES do
		local found = Lighting:FindFirstChild(name)
		if found then
			found:Destroy()
		end
	end
	-- Remove default bare Atmosphere/Sky/ColorCorrection/Bloom/SunRays to avoid double-stacking
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Atmosphere")
			or child:IsA("BloomEffect")
			or child:IsA("SunRaysEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("Sky")
		then
			child:Destroy()
		end
	end
end

local function makeHorizonPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Transparency = transparency or 0
	p.Parent = parent
	return p
end

local function buildHorizonSilhouettes()
	local old = Workspace:FindFirstChild("NorthernPaintBackdrop")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "NorthernPaintBackdrop"
	folder.Parent = Workspace

	local rng = Random.new(19241018)

	-- Broad, low, rounded Laurentian rolling hills wrapped ONLY around North (-Z), West (-X), and South (+Z)
	-- in deep twilight indigo so the Clocktower spire silhouettes cleanly against the dusk sky and the
	-- Royal Exhibition Pavilion far East (X in [396, 664], Z in [-74, 286]) remains completely clear.
	local ridgeBands = {
		{ radius = 350, minCenterY = -30, maxCenterY = -10, minH = 116, maxH = 166, minW = 175, maxW = 250, depth = 128, color = Color3.fromRGB(50, 44, 76), count = 16 },
		{ radius = 500, minCenterY = -38, maxCenterY = -14, minH = 152, maxH = 212, minW = 240, maxW = 340, depth = 162, color = Color3.fromRGB(38, 34, 62), count = 18 },
	}

	local stepCount = 0
	for bandIdx, band in ridgeBands do
		local angleMin = math.rad(115) -- 0 = +X, 90 = +Z, 180 = -X, 270 = -Z
		local angleMax = math.rad(322) -- Stops cleanly North-East, clear of X > 250!
		for i = 0, band.count - 1 do
			local t = i / math.max(1, band.count - 1)
			local theta = angleMin + (angleMax - angleMin) * t + rng:NextNumber(-0.04, 0.04)
			local r = band.radius + rng:NextNumber(-20, 26)
			local x = math.cos(theta) * r
			local z = math.sin(theta) * r
			-- Extra guard: never encroach into East Pavilion corridor
			if x > 240 then
				continue
			end
			local h = rng:NextNumber(band.minH, band.maxH)
			local w = rng:NextNumber(band.minW, band.maxW)
			local d = band.depth * rng:NextNumber(0.88, 1.16)
			local y = rng:NextNumber(band.minCenterY, band.maxCenterY)
			local yaw = math.atan2(-x, -z) + rng:NextNumber(-0.22, 0.22)
			local shadeShift = rng:NextNumber(-0.04, 0.04)
			local c = Color3.new(
				math.clamp(band.color.R + shadeShift * 0.5, 0, 1),
				math.clamp(band.color.G + shadeShift * 0.4, 0, 1),
				math.clamp(band.color.B + shadeShift * 0.6, 0, 1)
			)
			-- Broad smooth ellipsoid hill via SpecialMesh Sphere (non-uniformly scaled, zero sawtooth spikes!)
			local hill = makeHorizonPart(
				folder,
				string.format("DistantHill_%d_%d", bandIdx, i),
				Vector3.new(w, h, d),
				CFrame.new(x, y, z) * CFrame.Angles(0, yaw, rng:NextNumber(-0.03, 0.03)),
				c
			)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = hill

			stepCount += 1
			if stepCount % 16 == 0 then
				task.wait()
			end
		end
	end

	-- Deep autumn valley floor plane far outside playable chasm to eliminate any low-angle sky glimpse
	local valleyFloor = makeHorizonPart(
		folder,
		"DistantValleyFloor",
		Vector3.new(860, 8, 980),
		CFrame.new(-80, -44, -20),
		Color3.fromRGB(36, 32, 56),
		0
	)
	valleyFloor.CanCollide = false
end

function BuildLightingAndAtmosphere.build()
	clearExistingLightingObjects()

	-- Core moody golden-amber October dusk sun position (dramatic low rake across waterfall, viaduct & clocktower)
	Lighting.ClockTime = 17.4
	Lighting.GeographicLatitude = 45.5
	Lighting.Brightness = 2.0
	Lighting.Ambient = Color3.fromRGB(46, 40, 72)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 58, 88)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 184, 118)
	Lighting.ColorShift_Bottom = Color3.fromRGB(42, 34, 64)
	Lighting.EnvironmentDiffuseScale = 0.58
	Lighting.EnvironmentSpecularScale = 0.44
	Lighting.ExposureCompensation = -0.25
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.FogStart = 180
	Lighting.FogEnd = 1350
	Lighting.FogColor = Color3.fromRGB(46, 40, 72)

	pcall(function()
		Lighting.Technology = Enum.Technology.Future
	end)

	-- Painted Sky (uses clean celestial settings compatible with zero external asset IDs)
	local sky = Instance.new("Sky")
	sky.Name = "NorthernPaintSky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 18
	sky.MoonAngularSize = 10
	sky.StarCount = 700
	sky.Parent = Lighting

	-- Warm golden-amber horizon haze fading into rich twilight indigo decay
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "NorthernPaintAtmosphere"
	atmosphere.Density = 0.36
	atmosphere.Offset = 0.18
	atmosphere.Color = Color3.fromRGB(214, 152, 118)
	atmosphere.Decay = Color3.fromRGB(76, 60, 102)
	atmosphere.Glare = 0.38
	atmosphere.Haze = 2.6
	atmosphere.Parent = Lighting

	-- Subtle warm lantern glow, zero whiteout
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "NorthernPaintBloom"
	bloom.Enabled = true
	bloom.Intensity = 0.28
	bloom.Size = 16
	bloom.Threshold = 1.45
	bloom.Parent = Lighting

	-- Low golden cataract crepuscular rays
	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Name = "NorthernPaintSunRays"
	sunRays.Enabled = true
	sunRays.Intensity = 0.10
	sunRays.Spread = 0.58
	sunRays.Parent = Lighting

	-- Northern Paint grading (crisp chiaroscuro, warm highlights, deep indigo shadows)
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "NorthernPaintGrade"
	grade.Enabled = true
	grade.Brightness = -0.02
	grade.Contrast = 0.14
	grade.Saturation = 0.08
	grade.TintColor = Color3.fromRGB(255, 240, 224)
	grade.Parent = Lighting

	-- Default atmospheric state attributes consumed by AtmosphereFx client module
	Workspace:SetAttribute("Raining", false)
	if Workspace:GetAttribute("TimeScale") == nil then
		Workspace:SetAttribute("TimeScale", 1.0)
	end

	buildHorizonSilhouettes()
	print("[BuildLightingAndAtmosphere] Northern Paint golden dusk (ClockTime=17.4) configured.")
end

return BuildLightingAndAtmosphere
