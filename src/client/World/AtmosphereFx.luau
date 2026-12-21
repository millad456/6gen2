--!strict
-- AtmosphereFx.luau
-- Lightweight 6th-gen (PS2/PS3) stylized autumn maple leaves & optional rain streak ribbons
-- bound directly to TimeScale (slowing to 0.30x in Chrono-Crystal and freezing at 0.00x in Safe Cracks).
-- Caches an overhead raycast to suppress both leaves and rain indoors (buildings, Vaults, Pavilion Labs).

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AtmosphereFx = {}

type LeafNode = {
	part: BasePart,
	offset: Vector3,
	vel: Vector3,
	phase: number,
	spinRate: Vector3,
	baseSize: Vector3,
	swayAmp: number,
}

type RainNode = {
	part: BasePart,
	offset: Vector3,
	speed: number,
}

local LEAF_COUNT = 42
local RAIN_COUNT = 22
local LEAF_HALF_EXTENT = Vector3.new(44, 24, 44)
local RAIN_HALF_EXTENT = Vector3.new(26, 20, 26)
local INDOOR_RAY_INTERVAL = 0.12
local INDOOR_CHECK_HEIGHT = 48.0

-- Exact autumn maple palette matching Paint.luau
local LEAF_COLORS = {
	Color3.fromRGB(190, 66, 60), -- crimson
	Color3.fromRGB(206, 78, 64), -- burnt vermilion
	Color3.fromRGB(216, 118, 48), -- sugar orange
	Color3.fromRGB(232, 164, 72), -- warm amber
	Color3.fromRGB(236, 194, 100), -- maple gold
}

local fxFolder: Folder? = nil
local connection: RBXScriptConnection? = nil
local leaves: { LeafNode } = {}
local raindrops: { RainNode } = {}
local rng = Random.new(1924)

local overrideTimeScale: number? = nil
local overrideRain: boolean? = nil
local indoorTimer = 0
local isIndoors = false
local indoorAlpha = 0 -- 0 = outdoors visible, 1 = indoors hidden
local simClock = 0

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function getEffectiveTimeScale(): number
	if overrideTimeScale ~= nil then
		return math.max(0, overrideTimeScale)
	end
	local attr = Workspace:GetAttribute("TimeScale")
	if typeof(attr) == "number" then
		return math.max(0, attr)
	end
	return 1.0
end

local function getRainEnabled(): boolean
	if overrideRain ~= nil then
		return overrideRain
	end
	local attr = Workspace:GetAttribute("Raining")
	return attr == true
end

local function wrapCoord(v: number, half: number): number
	local span = half * 2
	if v > half then
		return v - span
	elseif v < -half then
		return v + span
	end
	return v
end

local function makeFxFolder(): Folder
	local existing = Workspace:FindFirstChild("LocalAtmosphereFx")
	if existing and existing:IsA("Folder") then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "LocalAtmosphereFx"
	folder.Parent = Workspace
	return folder
end

local function createPools(parent: Folder)
	table.clear(leaves)
	table.clear(raindrops)

	for i = 1, LEAF_COUNT do
		local p = Instance.new("Part")
		p.Name = "MapleLeaf_" .. tostring(i)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = LEAF_COLORS[(i % #LEAF_COLORS) + 1]
		local s = rng:NextNumber(0.48, 0.92)
		local sz = Vector3.new(s, 0.08, s * 1.18)
		p.Size = sz
		p.Transparency = 0.08
		p.Parent = parent

		table.insert(leaves, {
			part = p,
			offset = Vector3.new(
				rng:NextNumber(-LEAF_HALF_EXTENT.X, LEAF_HALF_EXTENT.X),
				rng:NextNumber(-LEAF_HALF_EXTENT.Y, LEAF_HALF_EXTENT.Y),
				rng:NextNumber(-LEAF_HALF_EXTENT.Z, LEAF_HALF_EXTENT.Z)
			),
			vel = Vector3.new(
				rng:NextNumber(2.8, 6.2), -- steady golden dusk west-to-east breeze
				rng:NextNumber(-3.6, -1.9),
				rng:NextNumber(1.2, 3.8)
			),
			phase = rng:NextNumber(0, math.pi * 2),
			spinRate = Vector3.new(
				rng:NextNumber(1.2, 3.0),
				rng:NextNumber(0.8, 2.4),
				rng:NextNumber(1.0, 2.8)
			),
			baseSize = sz,
			swayAmp = rng:NextNumber(1.6, 3.8),
		})
	end

	for i = 1, RAIN_COUNT do
		local r = Instance.new("Part")
		r.Name = "RainStreak_" .. tostring(i)
		r.Anchored = true
		r.CanCollide = false
		r.CanQuery = false
		r.CanTouch = false
		r.CastShadow = false
		r.Material = Enum.Material.SmoothPlastic
		r.Color = Color3.fromRGB(186, 202, 224)
		r.Size = Vector3.new(0.06, rng:NextNumber(4.4, 7.2), 0.06)
		r.Transparency = 1
		r.Parent = parent

		table.insert(raindrops, {
			part = r,
			offset = Vector3.new(
				rng:NextNumber(-RAIN_HALF_EXTENT.X, RAIN_HALF_EXTENT.X),
				rng:NextNumber(-RAIN_HALF_EXTENT.Y, RAIN_HALF_EXTENT.Y),
				rng:NextNumber(-RAIN_HALF_EXTENT.Z, RAIN_HALF_EXTENT.Z)
			),
			speed = rng:NextNumber(58, 76),
		})
	end
end

local function checkIndoors(camPos: Vector3, parent: Folder): boolean
	-- Fast coordinate guard for Edinburgh Vaults & subterranean cistern (Y < -9)
	if camPos.Y < -9 and camPos.X > 28 and camPos.X < 122 then
		return true
	end
	-- Fast guard for Royal Exhibition Pavilion Labs (all glass-roofed indoor labs at X > 388)
	if camPos.X > 388 and camPos.X < 672 and camPos.Z > -82 and camPos.Z < 294 and camPos.Y < 194 then
		return true
	end

	local ignoreList: { Instance } = { parent }
	rayParams.FilterDescendantsInstances = ignoreList
	local hit = Workspace:Raycast(camPos, Vector3.new(0, INDOOR_CHECK_HEIGHT, 0), rayParams)
	if hit and hit.Instance and hit.Instance.CanCollide then
		-- Ignore slender tree canopy leaves/branches; only treat solid masonry/roofs as indoors
		local name = hit.Instance.Name
		if string.find(name, "Maple", 1, true) or string.find(name, "Canopy", 1, true) or string.find(name, "Leaf", 1, true) then
			return false
		end
		return true
	end
	return false
end

local function step(realDt: number)
	local cam = Workspace.CurrentCamera
	local folder = fxFolder
	if not cam or not folder then
		return
	end

	local clampedReal = math.min(realDt, 0.1)
	local timeScale = getEffectiveTimeScale()
	local worldDt = clampedReal * timeScale
	simClock += worldDt

	local camPos = cam.CFrame.Position

	indoorTimer -= clampedReal
	if indoorTimer <= 0 then
		indoorTimer = INDOOR_RAY_INTERVAL
		isIndoors = checkIndoors(camPos, folder)
	end

	local targetIndoorAlpha = if isIndoors then 1 else 0
	indoorAlpha += (targetIndoorAlpha - indoorAlpha) * math.min(1, clampedReal * 7.5)

	local leafTrans = math.clamp(0.08 + indoorAlpha * 0.92, 0, 1)
	local leavesVisible = leafTrans < 0.98

	for _, node in leaves do
		if worldDt > 0 then
			local curlX = math.sin(simClock * 1.45 + node.phase) * node.swayAmp
			local curlZ = math.cos(simClock * 1.15 + node.phase * 1.3) * node.swayAmp * 0.7
			node.offset += Vector3.new(node.vel.X + curlX, node.vel.Y, node.vel.Z + curlZ) * worldDt
			node.offset = Vector3.new(
				wrapCoord(node.offset.X, LEAF_HALF_EXTENT.X),
				wrapCoord(node.offset.Y, LEAF_HALF_EXTENT.Y),
				wrapCoord(node.offset.Z, LEAF_HALF_EXTENT.Z)
			)
		end

		node.part.Transparency = leafTrans
		if leavesVisible then
			local worldPos = camPos + node.offset
			local rot = CFrame.Angles(
				simClock * node.spinRate.X + node.phase,
				simClock * node.spinRate.Y + node.phase * 0.5,
				simClock * node.spinRate.Z
			)
			node.part.CFrame = CFrame.new(worldPos) * rot
		end
	end

	local rainOn = getRainEnabled()
	local rainTrans = if rainOn then math.clamp(0.58 + indoorAlpha * 0.42, 0, 1) else 1
	local rainVisible = rainTrans < 0.98
	local rainTilt = CFrame.Angles(math.rad(-11), 0, math.rad(14))

	for _, drop in raindrops do
		if rainOn and worldDt > 0 then
			drop.offset += Vector3.new(12.5, -drop.speed, 6.2) * worldDt
			drop.offset = Vector3.new(
				wrapCoord(drop.offset.X, RAIN_HALF_EXTENT.X),
				wrapCoord(drop.offset.Y, RAIN_HALF_EXTENT.Y),
				wrapCoord(drop.offset.Z, RAIN_HALF_EXTENT.Z)
			)
		end

		drop.part.Transparency = rainTrans
		if rainVisible then
			drop.part.CFrame = CFrame.new(camPos + drop.offset) * rainTilt
		end
	end
end

function AtmosphereFx.start()
	if connection then
		return
	end
	local folder = makeFxFolder()
	fxFolder = folder
	createPools(folder)
	connection = RunService.RenderStepped:Connect(step)
end

function AtmosphereFx.stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if fxFolder then
		fxFolder:Destroy()
		fxFolder = nil
	end
	table.clear(leaves)
	table.clear(raindrops)
end

function AtmosphereFx.setRainEnabled(enabled: boolean?)
	overrideRain = enabled
end

function AtmosphereFx.setTimeScale(scale: number?)
	overrideTimeScale = scale
end

return AtmosphereFx
