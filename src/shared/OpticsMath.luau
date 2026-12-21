--!strict
-- Pure-Luau real-time Heliograph Laser raytracer for 6gen2.
-- Supports specular/parabolic mirrors, convex/concave lenses, stained glass tinting,
-- diamond filter 7-ray shotgun fan refraction, and color-keyed optical receivers.

local CollectionService = game:GetService("CollectionService")

export type Segment = {
	from: Vector3,
	to: Vector3,
	color: Color3,
	width: number,
	intensity: number,
	canIgnite: boolean,
	hitPart: BasePart?,
	hitPos: Vector3?,
	hitNormal: Vector3?,
	distance: number?,
	isReceiver: boolean?,
	receiverMatched: boolean?,
}

export type ReceiverHitCallback = (
	part: BasePart,
	matched: boolean,
	color: Color3,
	intensity: number,
	hitPos: Vector3
) -> ()

export type TraceOptions = {
	maxBounces: number?,
	maxSegments: number?,
	maxLength: number?,
	initialColor: Color3?,
	initialWidth: number?,
	initialIntensity: number?,
	initialCanIgnite: boolean?,
	diamondMode: boolean?,
	diamondSplitCount: number?,
	diamondSpreadDeg: number?,
	ignore: { Instance }?,
	raycastParams: RaycastParams?,
	fireReceiverEvents: boolean?,
	onReceiverHit: ReceiverHitCallback?,
}

type RayJob = {
	origin: Vector3,
	direction: Vector3,
	color: Color3,
	width: number,
	intensity: number,
	canIgnite: boolean,
	bounces: number,
	pathDist: number,
	splits: number,
}

local DEFAULT_COLOR = Color3.fromRGB(255, 232, 168)
local DEFAULT_MAX_BOUNCES = 10
local DEFAULT_MAX_SEGMENTS = 36
local DEFAULT_MAX_LENGTH = 300
local DEFAULT_DIAMOND_COUNT = 7
local DEFAULT_DIAMOND_SPREAD_DEG = 28
local DEFAULT_COLOR_TOLERANCE = 0.45
local MAX_SPLITS_PER_BRANCH = 1
local PASS_THROUGH_EPS = 0.06
local REFLECT_EPS = 0.04
local IGNITION_INTENSITY_THRESHOLD = 1.65

local PRISM_COLORS: { Color3 } = {
	Color3.fromRGB(255, 245, 210), -- center white-gold
	Color3.fromRGB(255, 115, 95),  -- red-amber
	Color3.fromRGB(255, 195, 90),  -- orange-gold
	Color3.fromRGB(235, 255, 120), -- yellow-lime
	Color3.fromRGB(115, 255, 195), -- emerald-cyan
	Color3.fromRGB(115, 185, 255), -- sky-sapphire
	Color3.fromRGB(205, 130, 255), -- violet
}

local OpticsMath = {}

OpticsMath.DEFAULT_COLOR = DEFAULT_COLOR
OpticsMath.IGNITION_INTENSITY_THRESHOLD = IGNITION_INTENSITY_THRESHOLD

local receiverListeners: { ReceiverHitCallback } = {}

function OpticsMath.onReceiverHit(callback: ReceiverHitCallback): () -> ()
	table.insert(receiverListeners, callback)
	return function()
		local idx = table.find(receiverListeners, callback)
		if idx then
			table.remove(receiverListeners, idx)
		end
	end
end

function OpticsMath.hasTag(inst: Instance, tag: string): boolean
	if CollectionService:HasTag(inst, tag) then
		return true
	end
	local parent = inst.Parent
	if parent and parent:IsA("Model") and CollectionService:HasTag(parent, tag) then
		return true
	end
	return false
end

local function getTaggedSource(part: BasePart, ...: string): (Instance?, string?)
	for i = 1, select("#", ...) do
		local tag = select(i, ...) :: string
		if CollectionService:HasTag(part, tag) then
			return part, tag
		end
	end
	local parent = part.Parent
	if parent and parent:IsA("Model") then
		for i = 1, select("#", ...) do
			local tag = select(i, ...) :: string
			if CollectionService:HasTag(parent, tag) then
				return parent, tag
			end
		end
	end
	return nil, nil
end

local function getAttr(part: BasePart, source: Instance?, name: string): any
	local v = part:GetAttribute(name)
	if v ~= nil then
		return v
	end
	if source and source ~= part then
		return source:GetAttribute(name)
	end
	return nil
end

local function safeUnit(v: Vector3, fallback: Vector3): Vector3
	local mag = v.Magnitude
	if mag < 1e-5 then
		return fallback
	end
	return v / mag
end

function OpticsMath.reflect(dir: Vector3, normal: Vector3): Vector3
	local d = safeUnit(dir, -Vector3.zAxis)
	local n = safeUnit(normal, Vector3.yAxis)
	return safeUnit(d - 2 * d:Dot(n) * n, n)
end

function OpticsMath.colorDistance(a: Color3, b: Color3): number
	local dr = a.R - b.R
	local dg = a.G - b.G
	local db = a.B - b.B
	return math.sqrt(dr * dr + dg * dg + db * db)
end

function OpticsMath.isReceiverColorMatch(beamColor: Color3, requiredColor: Color3, tolerance: number?): boolean
	return OpticsMath.colorDistance(beamColor, requiredColor) <= (tolerance or DEFAULT_COLOR_TOLERANCE)
end

-- Exact diffusion curve: high close-range prism shotgun burst, dissipates smoothly with distance.
function OpticsMath.computeBeamDamage(baseDmgPerTick: number, intensity: number, totalPathDist: number): number
	local diffuseFactor = 1 / (1 + (math.max(totalPathDist, 0) / 38) ^ 1.65)
	return baseDmgPerTick * math.max(intensity, 0) * diffuseFactor
end

local function orthonormalBasis(forward: Vector3): (Vector3, Vector3)
	local ref = if math.abs(forward.Y) > 0.92 then Vector3.xAxis else Vector3.yAxis
	local right = safeUnit(forward:Cross(ref), Vector3.xAxis)
	local up = safeUnit(right:Cross(forward), Vector3.yAxis)
	return right, up
end

local function tintMultiply(beamColor: Color3, glassColor: Color3): Color3
	return Color3.new(
		math.clamp(beamColor.R * glassColor.R * 1.12, 0, 1),
		math.clamp(beamColor.G * glassColor.G * 1.12, 0, 1),
		math.clamp(beamColor.B * glassColor.B * 1.12, 0, 1)
	)
end

local function prismTint(baseColor: Color3, rayIndex: number): Color3
	local spectral = PRISM_COLORS[((rayIndex - 1) % #PRISM_COLORS) + 1]
	return Color3.new(
		math.clamp(baseColor.R * 0.52 + spectral.R * 0.48, 0, 1),
		math.clamp(baseColor.G * 0.52 + spectral.G * 0.48, 0, 1),
		math.clamp(baseColor.B * 0.52 + spectral.B * 0.48, 0, 1)
	)
end

-- Generates a 7-ray (or custom N-ray) shotgun fan: 1 center ray + outer hexagonal ring.
function OpticsMath.getDiamondFanDirections(dir: Vector3, count: number?, spreadDeg: number?): { Vector3 }
	local n = math.max(1, math.floor(count or DEFAULT_DIAMOND_COUNT))
	local forward = safeUnit(dir, -Vector3.zAxis)
	if n == 1 then
		return { forward }
	end

	local halfAngle = math.rad(spreadDeg or DEFAULT_DIAMOND_SPREAD_DEG) * 0.5
	local right, up = orthonormalBasis(forward)
	local dirs: { Vector3 } = { forward }
	local ringCount = n - 1
	local tanSpread = math.tan(halfAngle)

	for i = 0, ringCount - 1 do
		local theta = (i / ringCount) * math.pi * 2
		local radial = right * math.cos(theta) + up * math.sin(theta)
		table.insert(dirs, safeUnit(forward + radial * tanSpread, forward))
	end
	return dirs
end

local function buildRaycastParams(options: TraceOptions): RaycastParams
	if options.raycastParams then
		return options.raycastParams
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	if options.ignore and #options.ignore > 0 then
		params.FilterDescendantsInstances = options.ignore
	else
		params.FilterDescendantsInstances = {}
	end
	return params
end

local function getOpticalCenter(part: BasePart, source: Instance?): Vector3
	if source and source:IsA("Model") and source.PrimaryPart then
		return source.PrimaryPart.Position
	end
	return part.Position
end

local function getPartAxisAligned(part: BasePart, incomingDir: Vector3, hitNormal: Vector3, source: Instance?): Vector3
	local customAxis = getAttr(part, source, "AxisNormal")
	local axis: Vector3
	if typeof(customAxis) == "Vector3" and customAxis.Magnitude > 1e-4 then
		axis = customAxis.Unit
	else
		axis = safeUnit(hitNormal, part.CFrame.LookVector)
	end
	-- For refractive lenses, orient axis forward along incoming ray direction.
	if axis:Dot(incomingDir) < 0 then
		axis = -axis
	end
	return axis
end

local function computeMirrorReflection(
	part: BasePart,
	source: Instance?,
	dir: Vector3,
	hitPos: Vector3,
	hitNormal: Vector3,
	intensity: number,
	canIgnite: boolean
): (Vector3, number, boolean)
	local n = safeUnit(hitNormal, Vector3.yAxis)
	if n:Dot(dir) > 0 then
		n = -n
	end

	local focalRaw = getAttr(part, source, "FocalLength")
	local mirrorCurve = getAttr(part, source, "MirrorCurve")
	local reflectivity = tonumber(getAttr(part, source, "Reflectivity")) or 0.94

	if typeof(focalRaw) == "number" and math.abs(focalRaw) > 0.1 then
		local focalLength = focalRaw
		if mirrorCurve == "Convex" and focalLength > 0 then
			focalLength = -focalLength
		end
		local center = getOpticalCenter(part, source)
		local customAxis = getAttr(part, source, "AxisNormal")
		local axis = if typeof(customAxis) == "Vector3" and customAxis.Magnitude > 1e-4
			then customAxis.Unit
			else n
		if axis:Dot(dir) > 0 then
			axis = -axis
		end
		local rel = hitPos - center
		local tangentOffset = rel - axis * rel:Dot(axis)
		-- Parabolic normal perturbation: positive FocalLength tilts inward (concave focus).
		local curvedNormal = safeUnit(axis - tangentOffset / (2 * focalLength), axis)
		local reflected = OpticsMath.reflect(dir, curvedNormal)

		local nextIntensity = intensity * reflectivity
		local nextIgnite = canIgnite
		if focalLength > 0 then
			local gain = tonumber(getAttr(part, source, "IntensityGain")) or 1.45
			nextIntensity = math.min(6.0, nextIntensity * gain)
			if nextIntensity >= IGNITION_INTENSITY_THRESHOLD then
				nextIgnite = true
			end
		else
			nextIntensity = math.max(0.2, nextIntensity * 0.8)
		end
		return reflected, nextIntensity, nextIgnite
	end

	return OpticsMath.reflect(dir, n), math.max(0.08, intensity * reflectivity), canIgnite
end

local function emitReceiver(
	part: BasePart,
	source: Instance?,
	matched: boolean,
	color: Color3,
	intensity: number,
	hitPos: Vector3,
	options: TraceOptions
)
	if options.onReceiverHit then
		options.onReceiverHit(part, matched, color, intensity, hitPos)
	end
	if options.fireReceiverEvents then
		if matched then
			pcall(function()
				part:SetAttribute("Activated", true)
				part:SetAttribute("LastHitColor", color)
				part:SetAttribute("LastHitIntensity", intensity)
				part:SetAttribute("LastHitTime", os.clock())
				if source and source ~= part then
					source:SetAttribute("Activated", true)
					source:SetAttribute("LastHitTime", os.clock())
				end
			end)
		end
		for _, listener in receiverListeners do
			listener(part, matched, color, intensity, hitPos)
		end
	end
end

-- Traces a Heliograph laser beam through Workspace up to maxBounces reflections/refractions.
function OpticsMath.trace(origin: Vector3, direction: Vector3, options: TraceOptions?): { Segment }
	local opts: TraceOptions = options or {}
	local maxBounces = opts.maxBounces or DEFAULT_MAX_BOUNCES
	local maxSegments = opts.maxSegments or DEFAULT_MAX_SEGMENTS
	local maxLength = opts.maxLength or DEFAULT_MAX_LENGTH
	local baseColor = opts.initialColor or DEFAULT_COLOR
	local baseWidth = opts.initialWidth or 0.24
	local baseIntensity = opts.initialIntensity or 1.0
	local baseIgnite = if opts.initialCanIgnite ~= nil then opts.initialCanIgnite else false
	local forward = safeUnit(direction, -Vector3.zAxis)
	local params = buildRaycastParams(opts)

	local segments: { Segment } = {}
	local queue: { RayJob } = {}

	if opts.diamondMode then
		local fanCount = opts.diamondSplitCount or DEFAULT_DIAMOND_COUNT
		local spreadDeg = opts.diamondSpreadDeg or DEFAULT_DIAMOND_SPREAD_DEG
		local dirs = OpticsMath.getDiamondFanDirections(forward, fanCount, spreadDeg)
		for i, fanDir in dirs do
			table.insert(queue, {
				origin = origin,
				direction = fanDir,
				color = prismTint(baseColor, i),
				width = math.max(0.08, baseWidth * 0.72),
				intensity = baseIntensity * 0.85,
				canIgnite = baseIgnite,
				bounces = 0,
				pathDist = 0,
				splits = 1,
			})
		end
	else
		table.insert(queue, {
			origin = origin,
			direction = forward,
			color = baseColor,
			width = baseWidth,
			intensity = baseIntensity,
			canIgnite = baseIgnite,
			bounces = 0,
			pathDist = 0,
			splits = 0,
		})
	end

	local head = 1
	while head <= #queue and #segments < maxSegments do
		local job = queue[head]
		head += 1

		local remaining = maxLength - job.pathDist
		if remaining <= 0.05 then
			continue
		end

		local result = workspace:Raycast(job.origin, job.direction * remaining, params)
		if not result then
			local endpoint = job.origin + job.direction * remaining
			table.insert(segments, {
				from = job.origin,
				to = endpoint,
				color = job.color,
				width = job.width,
				intensity = job.intensity,
				canIgnite = job.canIgnite,
				hitPart = nil,
				hitPos = nil,
				hitNormal = nil,
				distance = job.pathDist + remaining,
			})
			continue
		end

		local hitInst = result.Instance
		local hitPart: BasePart? = if hitInst:IsA("BasePart") then hitInst else nil
		local hitPos = result.Position
		local hitNormal = safeUnit(result.Normal, -job.direction)
		local segDist = (hitPos - job.origin).Magnitude
		local totalDist = job.pathDist + segDist

		local isReceiver = false
		local receiverMatched: boolean? = nil

		if hitPart then
			local recvSource = getTaggedSource(hitPart, "OpticsReceiver", "OpticalSensor")
			if recvSource then
				isReceiver = true
				local reqColor = getAttr(hitPart, recvSource, "RequiredColor")
				local tol = tonumber(getAttr(hitPart, recvSource, "ColorTolerance")) or DEFAULT_COLOR_TOLERANCE
				if typeof(reqColor) == "Color3" then
					receiverMatched = OpticsMath.isReceiverColorMatch(job.color, reqColor, tol)
				else
					receiverMatched = true
				end
				emitReceiver(hitPart, recvSource, receiverMatched == true, job.color, job.intensity, hitPos, opts)
			end
		end

		table.insert(segments, {
			from = job.origin,
			to = hitPos,
			color = job.color,
			width = job.width,
			intensity = job.intensity,
			canIgnite = job.canIgnite,
			hitPart = hitPart,
			hitPos = hitPos,
			hitNormal = hitNormal,
			distance = totalDist,
			isReceiver = if isReceiver then true else nil,
			receiverMatched = receiverMatched,
		})

		if not hitPart or job.bounces >= maxBounces or #segments >= maxSegments then
			continue
		end

		-- Pass silently through shattered glass so beams pierce broken panes.
		if (OpticsMath.hasTag(hitPart, "Glass") or OpticsMath.hasTag(hitPart, "StainedGlass"))
			and hitPart:GetAttribute("Shattered") == true
		then
			table.insert(queue, {
				origin = hitPos + job.direction * PASS_THROUGH_EPS,
				direction = job.direction,
				color = job.color,
				width = job.width,
				intensity = job.intensity,
				canIgnite = job.canIgnite,
				bounces = job.bounces,
				pathDist = totalDist,
				splits = job.splits,
			})
			continue
		end

		-- 1. Mirrors (flat or curved/parabolic via FocalLength attribute)
		local mirrorSource, _mirrorTag = getTaggedSource(hitPart, "OpticsMirror", "FlatMirror", "CurvedMirror")
		if mirrorSource then
			local reflDir, nextIntensity, nextIgnite = computeMirrorReflection(
				hitPart,
				mirrorSource,
				job.direction,
				hitPos,
				hitNormal,
				job.intensity,
				job.canIgnite
			)
			table.insert(queue, {
				origin = hitPos + hitNormal * REFLECT_EPS,
				direction = reflDir,
				color = job.color,
				width = job.width,
				intensity = nextIntensity,
				canIgnite = nextIgnite,
				bounces = job.bounces + 1,
				pathDist = totalDist,
				splits = job.splits,
			})
			continue
		end

		-- 2. Lenses (Convex focuses & ignites Wood; Concave widens beam)
		local lensSource, lensTag = getTaggedSource(hitPart, "OpticsLens", "ConvexLens", "ConcaveLens")
		if lensSource then
			local lensTypeAttr = getAttr(hitPart, lensSource, "LensType")
			local isConcave = lensTypeAttr == "Concave" or lensTag == "ConcaveLens"
			local axis = getPartAxisAligned(hitPart, job.direction, hitNormal, lensSource)
			local center = getOpticalCenter(hitPart, lensSource)
			local rel = hitPos - center
			local offset = rel - axis * rel:Dot(axis)
			local focalAttr = tonumber(getAttr(hitPart, lensSource, "FocalLength"))
			local passOrigin = hitPos + job.direction * PASS_THROUGH_EPS

			if isConcave then
				local focalMag = math.max(math.abs(focalAttr or 12), 2)
				local spreadDir = safeUnit(job.direction + offset / focalMag, job.direction)
				table.insert(queue, {
					origin = passOrigin,
					direction = spreadDir,
					color = job.color,
					width = math.min(2.4, job.width * 1.95),
					intensity = math.max(0.15, job.intensity * 0.65),
					canIgnite = false,
					bounces = job.bounces + 1,
					pathDist = totalDist,
					splits = job.splits,
				})
			else
				local gain = tonumber(getAttr(hitPart, lensSource, "IntensityGain")) or 2.2
				local focalMag = math.max(math.abs(focalAttr or 16), 2)
				local nextDir = job.direction
				if offset.Magnitude > 0.15 and focalAttr and focalAttr > 0 then
					local focalPoint = center + axis * focalMag
					nextDir = safeUnit(focalPoint - hitPos, job.direction)
				end
				table.insert(queue, {
					origin = passOrigin,
					direction = nextDir,
					color = Color3.new(
						math.min(1, job.color.R * 1.1),
						math.min(1, job.color.G * 1.05),
						math.min(1, job.color.B * 0.95)
					),
					width = math.max(0.08, job.width * 0.72),
					intensity = math.min(6.0, job.intensity * gain),
					canIgnite = true,
					bounces = job.bounces + 1,
					pathDist = totalDist,
					splits = job.splits,
				})
			end
			continue
		end

		-- 3. Diamond Filter (7-ray shotgun fan refraction)
		local diamondSource = getTaggedSource(hitPart, "DiamondFilter")
		if diamondSource then
			if job.splits < MAX_SPLITS_PER_BRANCH then
				local splitCount = tonumber(getAttr(hitPart, diamondSource, "SplitCount")) or DEFAULT_DIAMOND_COUNT
				local spreadDeg = tonumber(getAttr(hitPart, diamondSource, "FanSpreadDeg")) or DEFAULT_DIAMOND_SPREAD_DEG
				local fanDirs = OpticsMath.getDiamondFanDirections(job.direction, splitCount, spreadDeg)
				local passOrigin = hitPos + job.direction * PASS_THROUGH_EPS
				for i, fanDir in fanDirs do
					if #queue - head + 1 + #segments >= maxSegments then
						break
					end
					table.insert(queue, {
						origin = passOrigin,
						direction = fanDir,
						color = prismTint(job.color, i),
						width = math.max(0.07, job.width * 0.7),
						intensity = job.intensity * 0.85,
						canIgnite = job.canIgnite,
						bounces = job.bounces + 1,
						pathDist = totalDist,
						splits = job.splits + 1,
					})
				end
			else
				table.insert(queue, {
					origin = hitPos + job.direction * PASS_THROUGH_EPS,
					direction = job.direction,
					color = job.color,
					width = job.width,
					intensity = job.intensity * 0.8,
					canIgnite = job.canIgnite,
					bounces = job.bounces + 1,
					pathDist = totalDist,
					splits = job.splits,
				})
			end
			continue
		end

		-- 4. Stained Glass (tints beam color, passes through)
		local stainedSource = getTaggedSource(hitPart, "StainedGlass")
		if stainedSource then
			local attrTint = getAttr(hitPart, stainedSource, "TintColor")
			local tint = if typeof(attrTint) == "Color3" then attrTint else hitPart.Color
			table.insert(queue, {
				origin = hitPos + job.direction * PASS_THROUGH_EPS,
				direction = job.direction,
				color = tintMultiply(job.color, tint),
				width = job.width,
				intensity = math.max(0.12, job.intensity * 0.94),
				canIgnite = job.canIgnite,
				bounces = job.bounces + 1,
				pathDist = totalDist,
				splits = job.splits,
			})
			continue
		end

		-- 5. Clear Glass (transmits cleanly)
		local glassSource = getTaggedSource(hitPart, "Glass")
		if glassSource then
			table.insert(queue, {
				origin = hitPos + job.direction * PASS_THROUGH_EPS,
				direction = job.direction,
				color = job.color,
				width = job.width,
				intensity = math.max(0.12, job.intensity * 0.96),
				canIgnite = job.canIgnite,
				bounces = job.bounces + 1,
				pathDist = totalDist,
				splits = job.splits,
			})
			continue
		end
	end

	return segments
end

return OpticsMath
