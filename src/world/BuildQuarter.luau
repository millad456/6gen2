--!strict
-- BuildQuarter.luau
-- Builds the complete 5-layer St. Laurent Lock Quarter ("Chute-Royale") for `6gen2`
-- inside Workspace.StLaurentQuarter using the exact Northern Paint colour palette.
--
-- Architectural guarantees:
--   - Zero z-fighting (all trim/mullions/rails/posters offset >= 0.20 studs)
--   - Zero void gaps (solid bedrock, thick embankments, watertight vault roof, real ground floors)
--   - Non-grid organic composition (curved quays, angled townhouses & plexes, stepped roofs)
--   - Unobstructed golden-dusk Spawn Belvedere hero sightline (-6, 32, +154) looking -Z
--   - Full CollectionService tagging + periodic task.wait() yielding for Studio Edit mode safety

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local BuildQuarter = {}

-- Exact Northern Paint palette matching src/client/World/Paint.luau
local P = {
	buff = Color3.fromRGB(196, 164, 112),
	buffWarm = Color3.fromRGB(208, 176, 122),
	buffShade = Color3.fromRGB(172, 136, 100),
	greystone = Color3.fromRGB(148, 144, 146),
	greystoneLight = Color3.fromRGB(168, 164, 160),
	greystoneDark = Color3.fromRGB(122, 118, 130),
	plum = Color3.fromRGB(102, 92, 118),
	cream = Color3.fromRGB(228, 218, 188),
	creamLight = Color3.fromRGB(238, 228, 198),
	green = Color3.fromRGB(58, 96, 78),
	oxblood = Color3.fromRGB(118, 52, 52),
	stone = Color3.fromRGB(172, 176, 184),
	stoneDark = Color3.fromRGB(136, 144, 166),
	brick = Color3.fromRGB(152, 86, 76),
	brickWarm = Color3.fromRGB(164, 96, 80),
	brickDeep = Color3.fromRGB(128, 72, 70),
	brickSalmon = Color3.fromRGB(168, 98, 82),
	cobble = Color3.fromRGB(122, 118, 128),
	cobbleAlt = Color3.fromRGB(134, 128, 136),
	copper = Color3.fromRGB(112, 160, 140),
	copperDeep = Color3.fromRGB(82, 128, 118),
	slate = Color3.fromRGB(116, 124, 154),
	slateDark = Color3.fromRGB(84, 90, 118),
	iron = Color3.fromRGB(46, 46, 58),
	ironMid = Color3.fromRGB(78, 76, 92),
	red = Color3.fromRGB(186, 62, 56),
	redDark = Color3.fromRGB(122, 34, 34),
	wood = Color3.fromRGB(148, 106, 80),
	woodDark = Color3.fromRGB(106, 74, 56),
	woodLight = Color3.fromRGB(176, 134, 94),
	gold = Color3.fromRGB(236, 194, 100),
	brass = Color3.fromRGB(198, 152, 62),
	pane = Color3.fromRGB(42, 48, 70),
	falls = Color3.fromRGB(152, 176, 184),
	foam = Color3.fromRGB(224, 234, 236),
	cliff = Color3.fromRGB(116, 112, 128),
	cliffWarm = Color3.fromRGB(148, 136, 144),
	cliffDark = Color3.fromRGB(88, 86, 104),
	grass = Color3.fromRGB(124, 136, 90),
	water = Color3.fromRGB(34, 68, 76),
	waterDeep = Color3.fromRGB(26, 50, 62),
	lampGlow = Color3.fromRGB(255, 196, 104),
	warmWindow = Color3.fromRGB(246, 188, 98),
	clockGlow = Color3.fromRGB(255, 224, 154),
	sparAmber = Color3.fromRGB(255, 176, 52),
	sparViolet = Color3.fromRGB(152, 86, 250),
	whitewash = Color3.fromRGB(222, 214, 196),
	mapleCrimson = Color3.fromRGB(148, 38, 34),
	mapleOrange = Color3.fromRGB(176, 74, 32),
	mapleAmber = Color3.fromRGB(192, 124, 38),
	mapleGold = Color3.fromRGB(196, 152, 54),
	pine = Color3.fromRGB(46, 76, 66),
	ink = Color3.fromRGB(26, 20, 38),
	tar = Color3.fromRGB(64, 62, 74),
}

local TRIM_OFFSET = 0.24 -- strictly >= 0.15 to prevent any z-fighting
local yieldCounter = 0

local function tickYield()
	yieldCounter += 1
	if yieldCounter % 48 == 0 then
		task.wait()
	end
end

local function tagList(inst: Instance, tags: { string }?)
	if not tags then
		return
	end
	for _, t in tags do
		CollectionService:AddTag(inst, t)
	end
end

local function attrMap(inst: Instance, attrs: { [string]: any }?)
	if not attrs then
		return
	end
	for k, v in attrs do
		inst:SetAttribute(k, v)
	end
end

type PartOpts = {
	name: string?,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	castShadow: boolean?,
	shape: Enum.PartType?,
	reflectance: number?,
	tags: { string }?,
	attrs: { [string]: any }?,
	parent: Instance,
}

-- Infer tactile Victorian Roblox material from palette color/part name when no explicit material is passed
local function defaultMaterialFor(name: string, color: Color3): Enum.Material
	if
		color == P.brick
		or color == P.brickWarm
		or color == P.brickDeep
		or color == P.brickSalmon
		or color == P.oxblood
	then
		return Enum.Material.Brick
	end
	if color == P.cobble or color == P.cobbleAlt then
		return Enum.Material.Cobblestone
	end
	if color == P.copper or color == P.copperDeep then
		return Enum.Material.CorrodedMetal
	end
	if color == P.slate or color == P.slateDark or color == P.tar then
		return Enum.Material.Slate
	end
	if color == P.cliff or color == P.cliffWarm or color == P.cliffDark then
		return Enum.Material.Rock
	end
	if color == P.grass then
		return Enum.Material.LeafyGrass
	end
	if color == P.iron or color == P.ironMid or color == P.brass or color == P.gold then
		return Enum.Material.Metal
	end
	if
		color == P.greystone
		or color == P.greystoneLight
		or color == P.greystoneDark
		or color == P.stone
		or color == P.stoneDark
	then
		return Enum.Material.Slate
	end
	if
		color == P.buff
		or color == P.buffWarm
		or color == P.buffShade
		or color == P.cream
		or color == P.creamLight
		or color == P.whitewash
	then
		return Enum.Material.Limestone
	end
	if string.find(name, "Roof", 1, true) then
		return Enum.Material.Slate
	end
	if color == P.wood or color == P.woodDark or color == P.woodLight then
		return Enum.Material.WoodPlanks
	end
	return Enum.Material.Slate
end

local function mkPart(o: PartOpts): Part
	local p = Instance.new("Part")
	p.Name = o.name or "Part"
	p.Size = o.size
	p.CFrame = o.cf
	p.Color = o.color
	p.Material = o.material or defaultMaterialFor(p.Name, o.color)
	p.Transparency = o.transparency or 0
	p.Anchored = true
	p.CanCollide = if o.canCollide ~= nil then o.canCollide else true
	p.CanQuery = if o.canQuery ~= nil then o.canQuery else p.CanCollide
	p.CanTouch = false
	p.CastShadow = if o.castShadow ~= nil then o.castShadow else true
	if o.shape then
		p.Shape = o.shape
	end
	if o.reflectance then
		p.Reflectance = o.reflectance
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	tagList(p, o.tags)
	attrMap(p, o.attrs)
	p.Parent = o.parent
	tickYield()
	return p
end

local function mkBox(
	parent: Instance,
	name: string,
	x1: number,
	y1: number,
	z1: number,
	x2: number,
	y2: number,
	z2: number,
	color: Color3,
	material: Enum.Material?,
	tags: { string }?,
	attrs: { [string]: any }?
): Part
	local sx = math.max(0.05, math.abs(x2 - x1))
	local sy = math.max(0.05, math.abs(y2 - y1))
	local sz = math.max(0.05, math.abs(z2 - z1))
	local cx = (x1 + x2) * 0.5
	local cy = (y1 + y2) * 0.5
	local cz = (z1 + z2) * 0.5
	return mkPart({
		name = name,
		size = Vector3.new(sx, sy, sz),
		cf = CFrame.new(cx, cy, cz),
		color = color,
		material = material,
		tags = tags,
		attrs = attrs,
		parent = parent,
	})
end

local function mkWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?,
	tags: { string }?
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material or defaultMaterialFor(name, color)
	w.Anchored = true
	w.CanCollide = if canCollide ~= nil then canCollide else true
	w.CanQuery = w.CanCollide
	w.CanTouch = false
	w.CastShadow = true
	tagList(w, tags)
	w.Parent = parent
	tickYield()
	return w
end

local function mkCylBetween(
	parent: Instance,
	name: string,
	p1: Vector3,
	p2: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?,
	tags: { string }?
): Part
	local span = (p2 - p1)
	local len = span.Magnitude
	if len < 0.01 then
		len = 0.01
	end
	local mid = (p1 + p2) * 0.5
	local cf = CFrame.lookAt(mid, p2) * CFrame.Angles(0, math.pi * 0.5, 0)
	return mkPart({
		name = name,
		size = Vector3.new(len, diameter, diameter),
		cf = cf,
		color = color,
		material = material,
		shape = Enum.PartType.Cylinder,
		canCollide = canCollide,
		tags = tags,
		parent = parent,
	})
end

local function mkBeamBetween(
	parent: Instance,
	name: string,
	p1: Vector3,
	p2: Vector3,
	width: number,
	height: number,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?,
	tags: { string }?
): Part
	local len = math.max(0.05, (p2 - p1).Magnitude)
	local mid = (p1 + p2) * 0.5
	return mkPart({
		name = name,
		size = Vector3.new(width, height, len),
		cf = CFrame.lookAt(mid, p2),
		color = color,
		material = material,
		canCollide = canCollide,
		tags = tags,
		parent = parent,
	})
end

local function mkFolder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function mkModel(parent: Instance, name: string, tags: { string }?, attrs: { [string]: any }?): Model
	local m = Instance.new("Model")
	m.Name = name
	tagList(m, tags)
	attrMap(m, attrs)
	m.Parent = parent
	return m
end

local function mkSurfaceSign(
	parent: BasePart,
	face: Enum.NormalId,
	title: string,
	subtitle: string?,
	bgColor: Color3,
	textColor: Color3,
	accentColor: Color3?
)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.LightInfluence = 0.6
	gui.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = bgColor
	bg.BorderSizePixel = 0
	bg.Parent = gui

	if accentColor then
		local border = Instance.new("UIStroke")
		border.Color = accentColor
		border.Thickness = 4
		border.Parent = bg
	end

	local lbl = Instance.new("TextLabel")
	lbl.Size = if subtitle then UDim2.fromScale(0.92, 0.54) else UDim2.fromScale(0.92, 0.84)
	lbl.Position = if subtitle then UDim2.fromScale(0.04, 0.1) else UDim2.fromScale(0.04, 0.08)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Antique
	lbl.Text = title
	lbl.TextColor3 = textColor
	lbl.TextScaled = true
	lbl.TextWrapped = true
	lbl.Parent = bg

	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.fromScale(0.9, 0.28)
		sub.Position = UDim2.fromScale(0.05, 0.64)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.SourceSansBold
		sub.Text = subtitle
		sub.TextColor3 = accentColor or textColor
		sub.TextScaled = true
		sub.TextWrapped = true
		sub.Parent = bg
	end
end

local function mkPointLight(parent: Instance, color: Color3, brightness: number, range: number, shadows: boolean?)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = if shadows ~= nil then shadows else false
	l.Parent = parent
	return l
end

-- Smooth collision ramp underneath non-colliding decorative stepped treads (zero toe-snagging!)
local function buildSmoothStair(
	parent: Instance,
	pStart: Vector3, -- bottom center
	pEnd: Vector3, -- top center
	width: number,
	treadColor: Color3,
	railColor: Color3?,
	solidUnder: boolean?
)
	local stairModel = mkModel(parent, "SmoothStair")
	local flat = Vector3.new(pEnd.X - pStart.X, 0, pEnd.Z - pStart.Z)
	local run = math.max(1, flat.Magnitude)
	local rise = pEnd.Y - pStart.Y
	local absRise = math.abs(rise)
	local dir = flat.Unit
	local right = Vector3.new(-dir.Z, 0, dir.X)

	local lo, hi = pStart, pEnd
	if rise < 0 then
		lo, hi = pEnd, pStart
	end
	local upDir = Vector3.new(hi.X - lo.X, 0, hi.Z - lo.Z).Unit
	local upLen = Vector3.new(hi.X - lo.X, 0, hi.Z - lo.Z).Magnitude
	local slopeLen = math.sqrt(upLen * upLen + absRise * absRise)
	local pitch = math.atan2(absRise, upLen)

	local treadMat = if treadColor == P.ironMid
		then Enum.Material.Metal
		elseif treadColor == P.woodLight or treadColor == P.woodDark or treadColor == P.wood then Enum.Material.WoodPlanks
		else Enum.Material.Cobblestone

	-- Continuous invisible-feel solid angled collision slab sitting exactly along tread nosings
	local slabThick = 1.6
	local mid = (lo + hi) * 0.5
	local upCF = CFrame.lookAt(mid, hi) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, -slabThick * 0.5, 0)
	-- Align ramp correctly using lookAt along slope vector directly!
	local slopeCF = CFrame.lookAt(mid, Vector3.new(hi.X, hi.Y, hi.Z)) * CFrame.new(0, -slabThick * 0.5, 0)
	mkPart({
		name = "CollisionRamp",
		size = Vector3.new(width, slabThick, slopeLen + 0.6),
		cf = slopeCF,
		color = treadColor:Lerp(P.stoneDark, 0.25),
		material = treadMat,
		parent = stairModel,
	})
	local _ = upCF

	-- Solid masonry support block underneath when requested (no floating stairs!)
	if solidUnder then
		local baseY = lo.Y - 4.0
		local underMid = (lo + hi) * 0.5
		local steps = math.max(4, math.floor(upLen / 6))
		for i = 0, steps - 1 do
			local t = (i + 0.5) / steps
			local pt = lo:Lerp(hi, t)
			local h = math.max(1.2, pt.Y - baseY - 0.6)
			mkPart({
				name = "StairFoundation",
				size = Vector3.new(width - 0.3, h, upLen / steps + 0.6),
				cf = CFrame.lookAt(Vector3.new(pt.X, baseY + h * 0.5, pt.Z), Vector3.new(hi.X, baseY + h * 0.5, hi.Z)),
				color = P.greystoneDark,
				parent = stairModel,
			})
		end
		local _ = underMid
	end

	-- Decorative non-colliding stepped stone treads recessed cleanly inside collision ramp envelope
	local stepCount = math.clamp(math.floor(absRise / 0.85), 3, 36)
	local stepRun = upLen / stepCount
	local stepRise = absRise / stepCount
	for i = 0, stepCount - 1 do
		local t = (i + 0.5) / stepCount
		local sp = lo:Lerp(hi, t)
		mkPart({
			name = "Tread",
			size = Vector3.new(width - 0.3, stepRise + 0.4, stepRun + 0.12),
			cf = CFrame.lookAt(Vector3.new(sp.X, sp.Y - stepRise * 0.55 - 0.08, sp.Z), Vector3.new(hi.X, sp.Y - stepRise * 0.55 - 0.08, hi.Z)),
			color = if i % 2 == 0 then treadColor else treadColor:Lerp(P.stoneDark, 0.12),
			material = treadMat,
			canCollide = false,
			canQuery = false,
			castShadow = false,
			parent = stairModel,
		})
	end

	if railColor then
		local rOff = width * 0.5 + 0.25
		for _, side in { -1, 1 } do
			local a = lo + right * (side * rOff) + Vector3.new(0, 3.2, 0)
			local b = hi + right * (side * rOff) + Vector3.new(0, 3.2, 0)
			mkBeamBetween(stairModel, "Handrail", a, b, 0.28, 0.32, railColor, Enum.Material.Metal, true)
			local postCount = math.max(2, math.floor(run / 9) + 1)
			for i = 0, postCount do
				local pt = lo:Lerp(hi, i / postCount) + right * (side * rOff)
				mkPart({
					name = "RailPost",
					size = Vector3.new(0.28, 3.6, 0.28),
					cf = CFrame.new(pt.X, pt.Y + 1.6, pt.Z),
					color = railColor,
					material = Enum.Material.Metal,
					parent = stairModel,
				})
			end
		end
	end
	local _ = upDir
	return stairModel
end

-- Recessed symmetrical window bay (frame + lintel + projecting sill + mullions, ZERO z-fighting!)
local function buildWindowBay(
	parent: Instance,
	centerCF: CFrame, -- front wall outer surface center, +Z pointing OUTWARD away from wall
	width: number,
	height: number,
	warmLit: boolean,
	trimColor: Color3,
	frameColor: Color3?
)
	local m = mkModel(parent, "WindowBay")
	local fCol = frameColor or P.cream
	local paneCol = if warmLit then P.warmWindow else P.pane
	local paneMat = if warmLit then Enum.Material.Neon else Enum.Material.Glass

	-- Dark recessed backing panel (slightly proud of wall face at +0.06, surrounded by deeper trim at +0.26..+0.48)
	mkPart({
		name = "Pane",
		size = Vector3.new(width - 0.5, height - 0.5, 0.14),
		cf = centerCF * CFrame.new(0, 0, 0.12),
		color = paneCol,
		material = paneMat,
		transparency = if warmLit then 0.08 else 0.18,
		canCollide = false,
		castShadow = false,
		tags = if not warmLit then { "Glass" } else nil,
		parent = m,
	})
	-- Outer jambs (+0.32 outward)
	local jW = 0.42
	for _, s in { -1, 1 } do
		mkPart({
			name = "Jamb",
			size = Vector3.new(jW, height + 0.1, 0.48),
			cf = centerCF * CFrame.new(s * (width * 0.5 - jW * 0.25), 0, 0.30),
			color = fCol,
			canCollide = false,
			parent = m,
		})
	end
	-- Top projecting lintel (+0.44 outward)
	mkPart({
		name = "Lintel",
		size = Vector3.new(width + 0.9, 0.72, 0.64),
		cf = centerCF * CFrame.new(0, height * 0.5 + 0.34, 0.36),
		color = trimColor,
		canCollide = false,
		parent = m,
	})
	-- Projecting stone sill (+0.52 outward)
	mkPart({
		name = "Sill",
		size = Vector3.new(width + 0.75, 0.48, 0.86),
		cf = centerCF * CFrame.new(0, -height * 0.5 - 0.22, 0.44),
		color = trimColor,
		canCollide = true,
		parent = m,
	})
	-- Thin cross mullions cleanly offset in front of pane (+0.26 outward, zero overlap!)
	mkPart({
		name = "MullionV",
		size = Vector3.new(0.18, height - 0.4, 0.16),
		cf = centerCF * CFrame.new(0, 0, 0.27),
		color = fCol,
		canCollide = false,
		castShadow = false,
		parent = m,
	})
	mkPart({
		name = "MullionH",
		size = Vector3.new(width - 0.4, 0.18, 0.16),
		cf = centerCF * CFrame.new(0, height * 0.12, 0.27),
		color = fCol,
		canCollide = false,
		castShadow = false,
		parent = m,
	})
	return m
end

-- Real recessed doorway with stone stoop steps, jambs, transom glass & oak double door
local function buildRecessedDoor(
	parent: Instance,
	floorCF: CFrame, -- bottom center on wall plane, +Z pointing OUTWARD
	width: number,
	height: number,
	doorColor: Color3,
	surroundColor: Color3,
	withStoop: boolean?
)
	local m = mkModel(parent, "RecessedDoor")
	local transomH = 1.6
	local doorH = height - transomH

	-- Recessed door leaf (inside frame)
	mkPart({
		name = "DoorPanel",
		size = Vector3.new(width - 0.6, doorH, 0.35),
		cf = floorCF * CFrame.new(0, doorH * 0.5, 0.16),
		color = doorColor,
		material = Enum.Material.Wood,
		tags = { "Wood" },
		parent = m,
	})
	-- Brass handles
	for _, s in { -0.35, 0.35 } do
		mkPart({
			name = "Knob",
			size = Vector3.new(0.22, 0.22, 0.28),
			cf = floorCF * CFrame.new(s, 3.6, 0.44),
			color = P.brass,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = m,
		})
	end
	-- Warm glowing transom pane
	mkPart({
		name = "Transom",
		size = Vector3.new(width - 0.6, transomH - 0.25, 0.20),
		cf = floorCF * CFrame.new(0, doorH + transomH * 0.5, 0.22),
		color = P.warmWindow,
		material = Enum.Material.Neon,
		transparency = 0.12,
		canCollide = false,
		parent = m,
	})
	-- Thick projecting jambs & arched-feel lintel cornice
	for _, s in { -1, 1 } do
		mkPart({
			name = "DoorJamb",
			size = Vector3.new(0.75, height + 0.2, 0.85),
			cf = floorCF * CFrame.new(s * (width * 0.5 + 0.22), height * 0.5, 0.42),
			color = surroundColor,
			parent = m,
		})
	end
	mkPart({
		name = "DoorCornice",
		size = Vector3.new(width + 2.2, 0.95, 1.3),
		cf = floorCF * CFrame.new(0, height + 0.45, 0.62),
		color = surroundColor,
		parent = m,
	})
	if withStoop then
		mkPart({
			name = "StoopLanding",
			size = Vector3.new(width + 2.4, 0.8, 2.8),
			cf = floorCF * CFrame.new(0, 0.4, 1.6),
			color = P.stone,
			parent = m,
		})
		mkPart({
			name = "StoopStep",
			size = Vector3.new(width + 2.8, 0.42, 1.5),
			cf = floorCF * CFrame.new(0, 0.21, 3.65),
			color = P.stoneDark,
			parent = m,
		})
	end
	return m
end

-- Painterly 6th-gen Autumn Sugar Maple tree (layered asymmetric foliage clusters + fallen leaf pile)
local function buildMapleTree(parent: Instance, basePos: Vector3, scale: number, paletteIdx: number, seed: number)
	local rng = Random.new(seed)
	local m = mkModel(parent, "AutumnMaple")
	local leafSets = {
		{ P.mapleCrimson, P.mapleOrange, P.redDark },
		{ P.mapleOrange, P.mapleAmber, P.mapleCrimson },
		{ P.mapleAmber, P.mapleGold, P.mapleOrange },
		{ P.mapleGold, P.mapleAmber, P.mapleOrange },
	}
	local palette = leafSets[(paletteIdx % #leafSets) + 1]

	local barkCol = Color3.fromRGB(70, 50, 38)
	local trunkH = 9.5 * scale
	local leanX = rng:NextNumber(-0.7, 0.7) * scale
	local leanZ = rng:NextNumber(-0.7, 0.7) * scale
	local topTrunk = basePos + Vector3.new(leanX, trunkH, leanZ)

	-- Root flare embedded firmly -0.6 studs below ground (zero floating!)
	mkCylBetween(m, "RootFlare", basePos + Vector3.new(0, -0.8, 0), basePos + Vector3.new(0, 2.2 * scale, 0), 2.1 * scale, barkCol, Enum.Material.Wood)
	mkCylBetween(m, "Trunk", basePos + Vector3.new(0, 1.2 * scale, 0), topTrunk, 1.45 * scale, barkCol, Enum.Material.Wood, true, { "Wood" })

	local branchCount = 4
	for b = 1, branchCount do
		local ang = (b / branchCount) * math.pi * 2 + rng:NextNumber(-0.35, 0.35)
		local reach = rng:NextNumber(4.0, 6.2) * scale
		local bStart = basePos:Lerp(topTrunk, rng:NextNumber(0.62, 0.92))
		local bEnd = bStart + Vector3.new(math.cos(ang) * reach, rng:NextNumber(3.4, 5.8) * scale, math.sin(ang) * reach)
		mkCylBetween(m, "Branch", bStart, bEnd, 0.65 * scale, barkCol, Enum.Material.Wood, false)

		-- Multi-layered painterly foliage pads (overlapping angled flattened shapes, never single spheres)
		for l = 1, 2 do
			local cSize = Vector3.new(
				rng:NextNumber(5.4, 7.8) * scale,
				rng:NextNumber(3.4, 4.8) * scale,
				rng:NextNumber(5.0, 7.4) * scale
			)
			local cOff = Vector3.new(rng:NextNumber(-1.4, 1.4) * scale, rng:NextNumber(-0.5, 1.6) * scale, rng:NextNumber(-1.4, 1.4) * scale)
			mkPart({
				name = "MapleCanopyCluster",
				size = cSize,
				cf = CFrame.new(bEnd + cOff) * CFrame.Angles(rng:NextNumber(-0.22, 0.22), rng:NextNumber(0, math.pi), rng:NextNumber(-0.22, 0.22)),
				color = palette[((b + l) % #palette) + 1],
				material = Enum.Material.LeafyGrass,
				shape = Enum.PartType.Ball,
				canCollide = false,
				canQuery = false,
				castShadow = true,
				parent = m,
			})
		end
	end
	-- Crown apex cluster
	mkPart({
		name = "MapleCanopyCrown",
		size = Vector3.new(8.2 * scale, 5.2 * scale, 7.8 * scale),
		cf = CFrame.new(topTrunk + Vector3.new(0, 5.6 * scale, 0)) * CFrame.Angles(0.08, rng:NextNumber(0, 3), -0.06),
		color = palette[1],
		material = Enum.Material.LeafyGrass,
		shape = Enum.PartType.Ball,
		canCollide = false,
		canQuery = false,
		castShadow = true,
		parent = m,
	})

	-- Grounded fallen autumn leaf drift (+0.18 proud above cobble so ZERO z-fighting!)
	for d = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(1.8, 4.6) * scale
		local driftPos = basePos + Vector3.new(math.cos(a) * r, 0.19 + d * 0.03, math.sin(a) * r)
		mkPart({
			name = "LeafPile",
			size = Vector3.new(rng:NextNumber(2.6, 4.4) * scale, 0.24, rng:NextNumber(2.0, 3.6) * scale),
			cf = CFrame.new(driftPos) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			color = palette[(d % #palette) + 1],
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			castShadow = false,
			tags = { "Wood" },
			parent = m,
		})
	end
	return m
end

-- Dark northern pine tree framing cliffs & headwaters gorge
local function buildPineTree(parent: Instance, basePos: Vector3, scale: number, seed: number)
	local rng = Random.new(seed)
	local m = mkModel(parent, "NorthernPine")
	local barkCol = Color3.fromRGB(68, 48, 38)
	mkCylBetween(m, "Trunk", basePos + Vector3.new(0, -1.0, 0), basePos + Vector3.new(0, 12 * scale, 0), 1.3 * scale, barkCol, Enum.Material.Wood)
	for tier = 1, 3 do
		local y = basePos.Y + (4.5 + tier * 3.6) * scale
		local r = (6.8 - tier * 1.55) * scale
		mkPart({
			name = "PineTier",
			size = Vector3.new(r, 4.4 * scale, r),
			cf = CFrame.new(basePos.X, y, basePos.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			color = if tier % 2 == 0 then P.pine else P.green:Lerp(P.slateDark, 0.3),
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			parent = m,
		})
	end
end

-- Climbable 14-stud Victorian cast-iron gooseneck street lamp (tagged ClimbLamp!)
local function buildClimbLamp(parent: Instance, basePos: Vector3, armDir: Vector3)
	local m = mkModel(parent, "StreetLamp")
	local flatDir = Vector3.new(armDir.X, 0, armDir.Z)
	if flatDir.Magnitude < 0.01 then
		flatDir = Vector3.new(1, 0, 0)
	else
		flatDir = flatDir.Unit
	end

	-- Stepped cast-iron plinth embedded -0.3 into ground
	mkPart({
		name = "Plinth",
		size = Vector3.new(1.8, 2.2, 1.8),
		cf = CFrame.new(basePos.X, basePos.Y + 0.8, basePos.Z),
		color = P.iron,
		material = Enum.Material.Metal,
		tags = { "Metal" },
		parent = m,
	})
	-- Main fluted pole
	mkCylBetween(
		m,
		"Post",
		basePos + Vector3.new(0, 1.4, 0),
		basePos + Vector3.new(0, 12.6, 0),
		0.68,
		P.iron,
		Enum.Material.Metal,
		true,
		{ "Metal" }
	)
	-- Crossbar climbing rungs at +7.0 and +11.6 (diegetic parkour affordance in rubbed brass!)
	local right = Vector3.new(-flatDir.Z, 0, flatDir.X)
	for _, h in { 7.0, 11.6 } do
		mkCylBetween(
			m,
			"ClimbRung",
			basePos + Vector3.new(0, h, 0) - right * 1.15,
			basePos + Vector3.new(0, h, 0) + right * 1.15,
			0.24,
			P.brass,
			Enum.Material.Metal,
			true
		)
	end
	-- Gooseneck arm & warm amber lantern globe
	local armTop = basePos + Vector3.new(0, 13.8, 0) + flatDir * 1.4
	local lanternPos = armTop + flatDir * 1.4 - Vector3.new(0, 0.8, 0)
	mkCylBetween(m, "NeckA", basePos + Vector3.new(0, 12.4, 0), armTop, 0.36, P.iron, Enum.Material.Metal)
	mkCylBetween(m, "NeckB", armTop, lanternPos + Vector3.new(0, 0.9, 0), 0.30, P.iron, Enum.Material.Metal)
	-- Lantern cap
	mkPart({
		name = "LanternCap",
		size = Vector3.new(1.5, 0.45, 1.5),
		cf = CFrame.new(lanternPos + Vector3.new(0, 0.75, 0)),
		color = P.iron,
		material = Enum.Material.Metal,
		parent = m,
	})
	local globe = mkPart({
		name = "LanternGlobe",
		size = Vector3.new(1.05, 1.35, 1.05),
		cf = CFrame.new(lanternPos),
		color = P.lampGlow,
		material = Enum.Material.Neon,
		castShadow = false,
		parent = m,
	})
	mkPointLight(globe, P.lampGlow, 1.6, 26, false)

	-- Invisible ClimbLamp hit cylinder matching spec (14.0 H, BottomY / TopPerchY attrs)
	mkPart({
		name = "ClimbLampVolume",
		size = Vector3.new(14.0, 2.2, 2.2),
		cf = CFrame.new(basePos + Vector3.new(0, 7.0, 0)) * CFrame.Angles(0, 0, math.pi * 0.5),
		color = P.brass,
		shape = Enum.PartType.Cylinder,
		transparency = 1,
		canCollide = false,
		canQuery = true,
		castShadow = false,
		tags = { "ClimbLamp" },
		attrs = {
			TopPerchY = basePos.Y + 13.5,
			BottomY = basePos.Y,
		},
		parent = m,
	})
	return m
end

local function buildBench(parent: Instance, cf: CFrame)
	local m = mkModel(parent, "CastIronBench")
	for _, x in { -2.2, 2.2 } do
		mkPart({ name = "LegF", size = Vector3.new(0.28, 1.8, 0.28), cf = cf * CFrame.new(x, 0.9, 0.65), color = P.iron, material = Enum.Material.Metal, parent = m })
		mkPart({ name = "LegB", size = Vector3.new(0.28, 3.0, 0.28), cf = cf * CFrame.new(x, 1.5, -0.7), color = P.iron, material = Enum.Material.Metal, parent = m })
	end
	mkPart({ name = "Seat", size = Vector3.new(5.4, 0.28, 1.7), cf = cf * CFrame.new(0, 1.75, 0), color = P.woodDark, material = Enum.Material.Wood, tags = { "Wood" }, parent = m })
	mkPart({ name = "Back", size = Vector3.new(5.4, 1.2, 0.24), cf = cf * CFrame.new(0, 2.65, -0.72) * CFrame.Angles(math.rad(-10), 0, 0), color = P.wood, material = Enum.Material.Wood, tags = { "Wood" }, parent = m })
end

local function buildFenceRun(parent: Instance, p1: Vector3, p2: Vector3, height: number?)
	local h = height or 3.1
	local m = mkModel(parent, "WroughtIronFence")
	local len = (p2 - p1).Magnitude
	local dir = (p2 - p1).Unit
	-- Top & bottom rails
	mkBeamBetween(m, "TopRail", p1 + Vector3.new(0, h, 0), p2 + Vector3.new(0, h, 0), 0.26, 0.24, P.iron, Enum.Material.Metal, true)
	mkBeamBetween(m, "BotRail", p1 + Vector3.new(0, 0.5, 0), p2 + Vector3.new(0, 0.5, 0), 0.24, 0.22, P.iron, Enum.Material.Metal, true)
	local picketCount = math.max(2, math.floor(len / 1.4))
	for i = 0, picketCount do
		local pt = p1 + dir * (len * i / picketCount)
		local isPost = (i == 0 or i == picketCount or i % 8 == 0)
		mkPart({
			name = if isPost then "FencePost" else "Picket",
			size = if isPost then Vector3.new(0.42, h + 0.5, 0.42) else Vector3.new(0.16, h + 0.15, 0.16),
			cf = CFrame.new(pt.X, pt.Y + h * 0.5, pt.Z),
			color = P.iron,
			material = Enum.Material.Metal,
			canCollide = isPost,
			parent = m,
		})
	end
end

local function buildPosterBoard(parent: Instance, cf: CFrame, width: number, height: number, title: string, subtitle: string, bg: Color3, fg: Color3, accent: Color3)
	local board = mkPart({
		name = "PosterBoard",
		size = Vector3.new(width, height, 0.26),
		cf = cf * CFrame.new(0, 0, TRIM_OFFSET),
		color = P.woodDark,
		material = Enum.Material.Wood,
		canCollide = false,
		tags = { "Wood" },
		parent = parent,
	})
	mkSurfaceSign(board, Enum.NormalId.Back, title, subtitle, bg, fg, accent)
	return board
end

-- Toronto Bay-and-Gable Townhouse (angled, non-grid, recessed stoop & bay window, pitched slate gable)
local function buildBayAndGable(parent: Instance, cf: CFrame, width: number, depth: number, brickCol: Color3, trimCol: Color3, gableCol: Color3, name: string)
	local house = mkModel(parent, name)
	local eaveY = 24.0
	local peakY = 34.0

	local isBrickHouse = (brickCol == P.brick or brickCol == P.brickWarm or brickCol == P.brickDeep or brickCol == P.brickSalmon)
	local bodyMat = if isBrickHouse then Enum.Material.Brick else Enum.Material.Limestone

	-- Solid rusticated limestone plinth extending -2.0 below ground (zero void!)
	mkPart({
		name = "Plinth",
		size = Vector3.new(width + 0.5, 5.2, depth + 0.5),
		cf = cf * CFrame.new(0, 0.6, 0),
		color = P.greystone,
		material = Enum.Material.Slate,
		parent = house,
	})
	-- Main brick mass (solid habitable ground & upper floors)
	mkPart({
		name = "Body",
		size = Vector3.new(width, eaveY - 3.0, depth),
		cf = cf * CFrame.new(0, 3.0 + (eaveY - 3.0) * 0.5, 0),
		color = brickCol,
		material = bodyMat,
		parent = house,
	})
	-- Corner stone pilasters (+0.28 proud, wrapping corners!)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			mkPart({
				name = "CornerPilaster",
				size = Vector3.new(1.2, eaveY - 2.6, 1.2),
				cf = cf * CFrame.new(sx * (width * 0.5 - 0.3), 3.0 + (eaveY - 3.0) * 0.5, sz * (depth * 0.5 - 0.3)),
				color = trimCol,
				parent = house,
			})
		end
	end
	-- Horizontal stone belt course (+0.28 proud)
	mkPart({
		name = "BeltCourse",
		size = Vector3.new(width + 0.7, 0.75, depth + 0.7),
		cf = cf * CFrame.new(0, 12.6, 0),
		color = trimCol,
		parent = house,
	})
	-- Steep pitched slate roof (front/back slopes built from clean opposing WedgeParts)
	local roofH = peakY - eaveY
	local roofOverhang = 1.4
	for _, s in { -1, 1 } do
		local wCF = cf * CFrame.new(0, eaveY + roofH * 0.5, s * (depth * 0.25 + roofOverhang * 0.25))
			* CFrame.Angles(0, if s > 0 then 0 else math.pi, 0)
		mkWedge(
			house,
			"SlateRoof",
			Vector3.new(width + 1.2, roofH, depth * 0.5 + roofOverhang * 0.5),
			wCF,
			P.slateDark
		)
	end
	-- Front-facing projecting Bay-and-Gable wing (+Z is front!)
	local bayW = width * 0.48
	local bayX = -width * 0.22
	mkPart({
		name = "BayWing",
		size = Vector3.new(bayW, 21.0, 2.8),
		cf = cf * CFrame.new(bayX, 13.5, depth * 0.5 + 1.4),
		color = brickCol:Lerp(P.buffWarm, 0.14),
		material = bodyMat,
		parent = house,
	})
	-- Chamfered bay corners
	for _, s in { -1, 1 } do
		mkPart({
			name = "BayChamfer",
			size = Vector3.new(1.8, 20.6, 2.0),
			cf = cf * CFrame.new(bayX + s * (bayW * 0.46), 13.4, depth * 0.5 + 1.8) * CFrame.Angles(0, s * math.rad(35), 0),
			color = trimCol,
			parent = house,
		})
	end
	-- Front steep gable triangle over the bay
	local gH = 9.2
	for _, s in { -1, 1 } do
		mkWedge(
			house,
			"FrontGableSlope",
			Vector3.new(4.8, gH, bayW * 0.5 + 0.6),
			cf * CFrame.new(bayX + s * (bayW * 0.25 + 0.15), eaveY + gH * 0.5, depth * 0.5 + 1.4)
				* CFrame.Angles(0, if s > 0 then -math.pi * 0.5 else math.pi * 0.5, 0),
			gableCol
		)
	end
	-- Ornate white/cream gingerbread bargeboard trim (+0.28 proud of gable!)
	for _, s in { -1, 1 } do
		mkBeamBetween(
			house,
			"Bargeboard",
			(cf * CFrame.new(bayX + s * (bayW * 0.56), eaveY - 0.2, depth * 0.5 + 3.95)).Position,
			(cf * CFrame.new(bayX, eaveY + gH + 0.3, depth * 0.5 + 3.95)).Position,
			0.45,
			0.62,
			P.cream,
			Enum.Material.Wood
		)
	end
	-- Parkour ledge & snow-guard plank along eave
	mkPart({
		name = "EaveWalkPlank",
		size = Vector3.new(width + 0.4, 0.42, 2.6),
		cf = cf * CFrame.new(0, eaveY + 0.25, depth * 0.5 + 1.2),
		color = P.wood,
		material = Enum.Material.WoodPlanks,
		tags = { "ParkourLedge", "Wood" },
		parent = house,
	})
	-- Symmetrical recessed windows inside Bay + beside doorway
	buildWindowBay(house, cf * CFrame.new(bayX, 7.6, depth * 0.5 + 2.8), bayW * 0.62, 5.8, true, trimCol)
	buildWindowBay(house, cf * CFrame.new(bayX, 17.8, depth * 0.5 + 2.8), bayW * 0.62, 6.2, true, trimCol)
	buildWindowBay(house, cf * CFrame.new(bayX, 27.6, depth * 0.5 + 2.0), 2.8, 3.6, true, trimCol)
	buildWindowBay(house, cf * CFrame.new(width * 0.26, 17.8, depth * 0.5), 4.0, 6.2, false, trimCol)
	-- Ground floor recessed doorway + stoop
	buildRecessedDoor(house, cf * CFrame.new(width * 0.26, 0.2, depth * 0.5), 4.8, 8.8, P.oxblood, trimCol, true)
	-- Brick chimney + clay pots
	mkPart({
		name = "Chimney",
		size = Vector3.new(2.8, 12.0, 2.8),
		cf = cf * CFrame.new(width * 0.34, peakY - 1.5, -depth * 0.22),
		color = P.brickDeep,
		parent = house,
	})
	mkPart({
		name = "ChimneyCap",
		size = Vector3.new(3.4, 0.7, 3.4),
		cf = cf * CFrame.new(width * 0.34, peakY + 4.6, -depth * 0.22),
		color = P.stone,
		parent = house,
	})
	return house
end

-- Montreal Triplex ("Plex") with iconic external black wrought-iron staircase & flat parkour roof
local function buildMontrealPlex(parent: Instance, cf: CFrame, width: number, depth: number, wallCol: Color3, corniceCol: Color3, shopTitle: string?, shopSub: string?, name: string)
	local plex = mkModel(parent, name)
	local h = 34.0

	local isBrickPlex = (wallCol == P.brick or wallCol == P.brickDeep or wallCol == P.brickWarm or wallCol == P.oxblood)
	local plexBodyMat = if isBrickPlex then Enum.Material.Brick else Enum.Material.Slate

	-- Solid base plinth down -2.0 studs
	mkPart({
		name = "Plinth",
		size = Vector3.new(width + 0.5, 4.6, depth + 0.5),
		cf = cf * CFrame.new(0, 0.3, 0),
		color = P.greystoneDark,
		material = Enum.Material.Slate,
		parent = plex,
	})
	-- Main triplex masonry volume
	mkPart({
		name = "Body",
		size = Vector3.new(width, h - 2.6, depth),
		cf = cf * CFrame.new(0, 2.6 + (h - 2.6) * 0.5, 0),
		color = wallCol,
		material = plexBodyMat,
		parent = plex,
	})
	-- Pressed-tin dentil cornice parapet (+0.55 proud)
	mkPart({
		name = "Cornice",
		size = Vector3.new(width + 1.1, 1.8, depth + 1.1),
		cf = cf * CFrame.new(0, h + 0.2, 0),
		color = corniceCol,
		parent = plex,
	})
	-- Flat tar parkour rooftop parapet lip (low rim for MountCover & ParkourLedge!)
	mkPart({
		name = "RoofDeck",
		size = Vector3.new(width - 0.6, 0.6, depth - 0.6),
		cf = cf * CFrame.new(0, h - 0.2, 0),
		color = P.tar,
		tags = { "ParkourLedge" },
		parent = plex,
	})
	for _, s in { -1, 1 } do
		mkPart({
			name = "SideParapet",
			size = Vector3.new(1.0, 2.4, depth),
			cf = cf * CFrame.new(s * (width * 0.5 - 0.4), h + 1.2, 0),
			color = wallCol:Lerp(P.greystoneDark, 0.2),
			material = plexBodyMat,
			parent = plex,
		})
	end
	mkPart({
		name = "FrontParapet",
		size = Vector3.new(width, 2.6, 1.0),
		cf = cf * CFrame.new(0, h + 1.3, depth * 0.5 - 0.4),
		color = corniceCol,
		tags = { "MountCover", "ParkourLedge" },
		parent = plex,
	})
	-- Recessed 2nd- & 3rd-floor cantilevered wrought-iron balconies (+Z is street front!)
	for _, flY in { 11.8, 22.8 } do
		mkPart({
			name = "BalconyDeck",
			size = Vector3.new(width * 0.86, 0.5, 4.0),
			cf = cf * CFrame.new(0, flY, depth * 0.5 + 2.0),
			color = P.iron,
			material = Enum.Material.Metal,
			tags = { "ParkourLedge", "Metal" },
			parent = plex,
		})
		-- Railing
		mkPart({
			name = "BalconyRail",
			size = Vector3.new(width * 0.86, 0.28, 0.28),
			cf = cf * CFrame.new(0, flY + 3.0, depth * 0.5 + 3.88),
			color = P.iron,
			material = Enum.Material.Metal,
			tags = { "Metal" },
			parent = plex,
		})
		for i = -4, 4 do
			mkPart({
				name = "BalconyBaluster",
				size = Vector3.new(0.16, 2.8, 0.16),
				cf = cf * CFrame.new(i * (width * 0.095), flY + 1.5, depth * 0.5 + 3.88),
				color = P.iron,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = plex,
			})
		end
	end
	-- Iconic External Curved/Switchback Black Wrought-Iron Staircases (walkable smoothly!)
	buildSmoothStair(
		plex,
		(cf * CFrame.new(-width * 0.34, 0.2, depth * 0.5 + 5.6)).Position,
		(cf * CFrame.new(width * 0.18, 12.0, depth * 0.5 + 3.4)).Position,
		3.0,
		P.ironMid,
		P.iron,
		false
	)
	buildSmoothStair(
		plex,
		(cf * CFrame.new(width * 0.26, 12.0, depth * 0.5 + 3.4)).Position,
		(cf * CFrame.new(-width * 0.24, 23.0, depth * 0.5 + 3.4)).Position,
		2.8,
		P.ironMid,
		P.iron,
		false
	)
	-- Symmetrical front facade windows & doors across 3 floors
	for _, bx in { -width * 0.26, width * 0.26 } do
		buildWindowBay(plex, cf * CFrame.new(bx, 17.0, depth * 0.5), 3.8, 5.6, (bx > 0), P.cream, P.iron)
		buildWindowBay(plex, cf * CFrame.new(bx, 28.0, depth * 0.5), 3.8, 5.6, (bx < 0), P.cream, P.iron)
	end
	buildRecessedDoor(plex, cf * CFrame.new(0, 12.0, depth * 0.5), 4.0, 8.2, P.green, P.cream, false)
	buildRecessedDoor(plex, cf * CFrame.new(0, 23.0, depth * 0.5), 4.0, 8.0, P.oxblood, P.cream, false)
	-- Ground floor storefront awning or double residential entry
	if shopTitle then
		buildRecessedDoor(plex, cf * CFrame.new(-width * 0.2, 0.2, depth * 0.5), 4.6, 8.8, P.green, P.cream, false)
		buildWindowBay(plex, cf * CFrame.new(width * 0.2, 5.6, depth * 0.5), 5.8, 6.2, true, P.cream, P.brass)
		mkPart({
			name = "StoreAwning",
			size = Vector3.new(width * 0.92, 0.36, 4.2),
			cf = cf * CFrame.new(0, 9.6, depth * 0.5 + 2.0) * CFrame.Angles(math.rad(18), 0, 0),
			color = P.redDark,
			material = Enum.Material.Fabric,
			parent = plex,
		})
		local sign = mkPart({
			name = "ShopSign",
			size = Vector3.new(width * 0.84, 2.0, 0.32),
			cf = cf * CFrame.new(0, 10.6, depth * 0.5 + 0.5),
			color = P.ink,
			parent = plex,
		})
		mkSurfaceSign(sign, Enum.NormalId.Back, shopTitle, shopSub, P.ink, P.gold, P.brass)
	else
		buildRecessedDoor(plex, cf * CFrame.new(0, 0.2, depth * 0.5), 5.2, 9.0, P.oxblood, P.cream, true)
		buildWindowBay(plex, cf * CFrame.new(-width * 0.3, 5.8, depth * 0.5), 3.4, 5.2, true, P.cream, P.iron)
		buildWindowBay(plex, cf * CFrame.new(width * 0.3, 5.8, depth * 0.5), 3.4, 5.2, false, P.cream, P.iron)
	end
	return plex
end

-- Build a spoked timber-and-iron waterwheel rotating around the X axis (centered at wheelPos)
local function buildWaterWheel(parent: Instance, name: string, centerPos: Vector3, diameter: number, width: number, millId: string): Model
	local wheel = mkModel(parent, name, { "WaterWheel", "Wood" }, {
		MillId = millId,
		WheelDiameter = diameter,
		WheelRadius = diameter * 0.5,
		RotationAxis = "X",
		Omega = 1.0,
	})
	local r = diameter * 0.5
	local spokeCount = 12

	-- Central iron axle
	mkPart({
		name = "Axle",
		size = Vector3.new(width + 3.8, 1.4, 1.4),
		cf = CFrame.new(centerPos),
		color = P.iron,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		tags = { "Metal" },
		parent = wheel,
	})
	for i = 0, spokeCount - 1 do
		local a = (i / spokeCount) * math.pi * 2
		local y = math.sin(a) * r
		local z = math.cos(a) * r
		-- Spoke
		mkBeamBetween(
			wheel,
			"Spoke",
			centerPos + Vector3.new(0, 0, 0),
			centerPos + Vector3.new(0, y, z),
			0.55,
			0.55,
			P.woodDark,
			Enum.Material.Wood,
			false
		)
		-- Rim segments on both wheel faces
		for _, sx in { -width * 0.44, width * 0.44 } do
			mkPart({
				name = "Rim",
				size = Vector3.new(0.55, 0.95, diameter * math.pi / spokeCount + 0.35),
				cf = CFrame.new(centerPos + Vector3.new(sx, y, z)) * CFrame.Angles(-a, 0, 0),
				color = P.iron,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = wheel,
			})
		end
		-- Wooden paddle bucket
		mkPart({
			name = "Paddle",
			size = Vector3.new(width, 0.36, 2.2),
			cf = CFrame.new(centerPos + Vector3.new(0, y, z)) * CFrame.Angles(-a + math.rad(18), 0, 0),
			color = P.wood,
			material = Enum.Material.Wood,
			canCollide = false,
			parent = wheel,
		})
	end
	wheel.PrimaryPart = wheel:FindFirstChild("Axle") :: BasePart?
	return wheel
end

-- Build rotating brass/iron jib grapple crane with gleaming brass pulley ring (GrapplePoint tag!)
local function buildGrappleCrane(parent: Instance, name: string, basePos: Vector3, hookPos: Vector3)
	local crane = mkModel(parent, name)
	local dx = hookPos.X - basePos.X
	local dz = hookPos.Z - basePos.Z
	local yaw = math.atan2(dx, dz)
	local jibLen = math.max(10, Vector3.new(dx, 0, dz).Magnitude)
	local mastTop = Vector3.new(basePos.X, hookPos.Y + 9.0, basePos.Z)
	local jibTip = Vector3.new(hookPos.X, hookPos.Y + 5.5, hookPos.Z)

	-- Masonry pier footing
	mkPart({
		name = "CraneBase",
		size = Vector3.new(5.6, 3.0, 5.6),
		cf = CFrame.new(basePos + Vector3.new(0, 1.0, 0)) * CFrame.Angles(0, yaw, 0),
		color = P.greystoneDark,
		parent = crane,
	})
	-- Iron lattice mast
	mkBeamBetween(crane, "Mast", basePos + Vector3.new(0, 1.5, 0), mastTop, 1.5, 1.5, P.iron, Enum.Material.Metal, true, { "Metal" })
	-- Angled boom jib
	mkBeamBetween(crane, "Jib", basePos + Vector3.new(0, 6.0, 0), jibTip, 1.2, 1.2, P.ironMid, Enum.Material.Metal, true, { "Metal" })
	-- Tie-rod cable
	mkCylBetween(crane, "TieRod", mastTop, jibTip, 0.3, P.iron, Enum.Material.Metal, false)
	-- Hanging brass hoist chain
	mkCylBetween(crane, "Chain", jibTip, hookPos, 0.32, P.brass, Enum.Material.Metal, false)
	-- Gleaming Brass Grapple Pulley Ring (exact spec coords, tagged GrapplePoint!)
	local hook = mkPart({
		name = "GrapplePulleyRing",
		size = Vector3.new(2.8, 2.8, 0.9),
		cf = CFrame.new(hookPos) * CFrame.Angles(0, yaw, 0),
		color = P.gold,
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		tags = { "GrapplePoint", "ChronoGoldKey" },
		attrs = { MaxRange = 58 },
		parent = crane,
	})
	mkPointLight(hook, P.gold, 1.3, 18, false)
	return crane
end

-- Build a curved cobblestone road ribbon with deep solid embankment base plunging down to Y = bottomY (ZERO void!)
local function buildCurvedRoad(parent: Instance, name: string, pts: { Vector3 }, width: number, bottomY: number, roadCol: Color3, curbCol: Color3)
	local f = mkFolder(parent, name)
	-- Subtle raised curb edges cleanly framing the street deck with zero coplanar overlap
	for i = 1, #pts - 1 do
		local a = pts[i]
		local b = pts[i + 1]
		local seg = b - a
		local flat = Vector3.new(seg.X, 0, seg.Z)
		local len = flat.Magnitude
		local mid = (a + b) * 0.5
		local rise = b.Y - a.Y
		local slopeLen = math.sqrt(len * len + rise * rise)
		local pitch = math.atan2(rise, len)
		local slopeCF = CFrame.lookAt(mid + Vector3.new(0, (i % 2) * 0.03, 0), b + Vector3.new(0, (i % 2) * 0.03, 0)) * CFrame.new(0, -1.0, 0)
		local _ = pitch

		-- Walkable cobble road deck overlapping neighbor by +1.6 studs
		mkPart({
			name = "RoadDeck_" .. i,
			size = Vector3.new(width, 2.0, slopeLen + 2.2),
			cf = slopeCF,
			color = if i % 2 == 0 then roadCol else roadCol:Lerp(P.cobbleAlt, 0.5),
			material = Enum.Material.Cobblestone,
			parent = f,
		})
		-- Deep solid masonry embankment wall underneath straight down to bottomY (watertight!)
		local topY = math.min(a.Y, b.Y) - 0.8
		if topY > bottomY then
			local h = topY - bottomY
			mkPart({
				name = "Embankment_" .. i,
				size = Vector3.new(width - 0.2, h, len + 2.6),
				cf = CFrame.lookAt(Vector3.new(mid.X, bottomY + h * 0.5, mid.Z), Vector3.new(b.X, bottomY + h * 0.5, b.Z)),
				color = P.greystoneDark,
				material = Enum.Material.Rock,
				parent = f,
			})
		end
		-- Side raised limestone curbs (+0.26 proud!)
		local right = CFrame.lookAt(mid, b).RightVector
		for _, s in { -1, 1 } do
			mkPart({
				name = "Curb",
				size = Vector3.new(0.85, 0.68, slopeLen + 1.4),
				cf = CFrame.lookAt(mid + right * (s * (width * 0.5 + 0.3)), b + right * (s * (width * 0.5 + 0.3))) * CFrame.new(0, 0.14, 0),
				color = curbCol,
				tags = { "ParkourLedge" },
				parent = f,
			})
		end
	end
	return f
end

-- Helper: build semicircular brick arch voussoir ring between X1..X2 spanning Z1..Z2, soffit peak at peakY
local function buildArchSpan(parent: Instance, name: string, x1: number, x2: number, z1: number, z2: number, springY: number, deckY: number)
	local m = mkModel(parent, name)
	local cx = (x1 + x2) * 0.5
	local span = x2 - x1
	local radius = span * 0.5
	local depth = z2 - z1
	local cz = (z1 + z2) * 0.5
	local soffitTop = deckY - 3.6
	local segs = 12
	local archRise = math.max(4.0, soffitTop - springY)

	-- Spandrel brick infill left & right above arch curve up to deck soffit
	for i = 0, segs - 1 do
		local t0 = i / segs
		local t1 = (i + 1) / segs
		local a0 = math.pi * t0
		local a1 = math.pi * t1
		local am = (a0 + a1) * 0.5
		local px = cx - math.cos(am) * radius
		local py = springY + math.sin(am) * archRise
		local segW = (span / segs) + 0.55

		-- Solid spandrel fill column from arch ring up cleanly to deck underside (Y = deckY - 1.0)
		local fillH = math.max(1.2, (deckY - 1.0) - py)
		mkPart({
			name = "SpandrelFill",
			size = Vector3.new(segW, fillH, depth),
			cf = CFrame.new(px, py + fillH * 0.5, cz),
			color = P.brickDeep,
			material = Enum.Material.Brick,
			parent = m,
		})
		-- Dressed limestone voussoir trim rings proud +0.26 on BOTH south/north faces
		local ringCol = if i == 5 or i == 6 then P.cream else P.stone
		for _, sz in { z1 - TRIM_OFFSET, z2 + TRIM_OFFSET } do
			mkPart({
				name = "Voussoir",
				size = Vector3.new(segW + 0.35, 1.35, 0.55),
				cf = CFrame.new(px, py, sz) * CFrame.Angles(0, 0, math.atan2(math.cos(am) * archRise, math.sin(am) * radius)),
				color = ringCol,
				canCollide = false,
				parent = m,
			})
		end
	end
end

function BuildQuarter.build(): Folder
	local old = Workspace:FindFirstChild("StLaurentQuarter")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "StLaurentQuarter"
	root.Parent = Workspace

	local l0 = mkFolder(root, "Layer0_CanalAndVaults")
	local l1 = mkFolder(root, "Layer1_StreetsAndHouses")
	local l2 = mkFolder(root, "Layer2_WaterfallMillsWarehouse")
	local l3 = mkFolder(root, "Layer3_ViaductTramAndParkour")
	local l4 = mkFolder(root, "Layer4_Clocktower")
	local spawnFolder = mkFolder(root, "SpawnBelvedere")
	local envFolder = mkFolder(root, "GorgeAndFoliage")

	-- =========================================================================
	-- MASTER BEDROCK & PERIMETER GORGE CLIFFS (ZERO VOID GUARANTEED!)
	-- =========================================================================
	mkBox(envFolder, "MasterBedrock", -210, -36, -172, 210, -28, 196, P.cliffDark, Enum.Material.Slate)

	-- Gorge rock cliff masses tightly enclosing West, North (behind Clocktower bastion Z<-142!), East, and South lip
	mkBox(envFolder, "NorthCliffCenter", -196, -28, -172, 196, 86, -142, P.cliffDark, Enum.Material.Rock)
	mkBox(envFolder, "NorthCliffWestPeak", -196, -28, -142, -56, 94, -106, P.cliff, Enum.Material.Rock)
	mkBox(envFolder, "NorthCliffEastPeak", 44, -28, -142, 196, 82, -96, P.cliff, Enum.Material.Rock)
	mkBox(envFolder, "WestCliffOuter", -202, -28, -108, -116, 78, 30, P.cliff, Enum.Material.Rock)
	mkBox(envFolder, "WestCliffSouth", -202, -28, 60, -148, 68, 174, P.cliffDark, Enum.Material.Rock)
	mkBox(envFolder, "EastCliffOuter", 128, -28, -104, 202, 74, 28, P.cliff, Enum.Material.Rock)
	mkBox(envFolder, "EastCliffSouth", 128, -28, 62, 202, 62, 174, P.cliffDark, Enum.Material.Rock)
	mkBox(envFolder, "SouthCanyonLipW", -202, -28, 166, -18, 28, 196, P.cliffDark, Enum.Material.Rock)
	mkBox(envFolder, "SouthCanyonLipE", 28, -28, 166, 202, 26, 196, P.cliffDark, Enum.Material.Rock)
	-- Framed stone sea-arch spanning South Canal exit so horizon stays rich behind player
	mkBox(envFolder, "SouthCanalBridgeLip", -22, 10, 172, 34, 22, 194, P.greystoneDark)

	-- Stepped grassy cliff shelves for organic painterly silhouettes
	mkBox(envFolder, "WestShelfA", -134, 62, -116, -98, 72, -82, P.grass)
	mkBox(envFolder, "WestShelfB", -124, 34, -84, -102, 42, -46, P.cliffWarm)
	mkBox(envFolder, "EastShelfA", 118, 16, -96, 146, 36, -42, P.grass)
	mkBox(envFolder, "ClocktowerBackdropTerrace", -52, 24, -144, 52, 46, -134, P.cliffWarm)

	-- =========================================================================
	-- LAYER 0: CANAL WATERWAY, LOCK CHAMBER, BOAT, VAULTS & MINERS' CELLAR
	-- =========================================================================
	-- Solid stone canal bed below Lower Canal & Lock (Y=-17..-12 = 5.0 studs solid above Siphon!)
	mkBox(l0, "LowerCanalBed", -22, -17, 18, 30, -12, 178, P.greystoneDark)
	-- Lower Canal South Basin navigable water (Y=-5.0)
	mkPart({
		name = "LowerCanalWater",
		size = Vector3.new(44, 7.0, 108),
		cf = CFrame.new(4, -8.5, 122),
		color = P.water,
		material = Enum.Material.Glass,
		transparency = 0.28,
		canCollide = false,
		canQuery = false,
		castShadow = false,
		reflectance = 0.25,
		tags = { "Water" },
		attrs = { SurfaceY = -5.0, VolumeId = "LowerCanal" },
		parent = l0,
	})
	-- Subtle warm reflection shim along lower canal edges
	mkBox(l0, "LowerBankWest", -26, -12, 68, -16, 0.0, 172, P.greystone)
	mkBox(l0, "LowerBankEast", 16, -12, 68, 28, 0.0, 108, P.greystone)
	mkBox(l0, "LowerBankEastCurve", 22, -12, 104, 34, 0.0, 172, P.greystone)
	-- Coping lips along banks (offset +0.25 up)
	mkBox(l0, "LowerCopingWest", -17.4, 0.0, 68, -15.6, 0.55, 168, P.stone, nil, { "MountCover" })
	mkBox(l0, "LowerCopingEast", 15.6, 0.0, 68, 17.4, 0.55, 106, P.stone, nil, { "MountCover" })

	-- Lock Chamber (X=-16..+16, Z=20..68) directly underneath Grand Central Viaduct Arch D!
	mkBox(l0, "LockWallWest", -22, -12, 20, -16, 9.0, 68, P.greystone)
	mkBox(l0, "LockWallEast", 16, -12, 20, 22, 9.0, 68, P.greystone)
	mkBox(l0, "LockCopingWest", -22.2, 9.0, 20, -15.8, 9.65, 68, P.stone, nil, { "ParkourLedge" })
	mkBox(l0, "LockCopingEast", 15.8, 9.0, 20, 22.2, 9.65, 68, P.stone, nil, { "ParkourLedge" })
	-- Lock Chamber Water (raises -5.0 <-> +8.0!)
	mkPart({
		name = "LockChamberWater",
		size = Vector3.new(32, 7.0, 48),
		cf = CFrame.new(0, -8.5, 44),
		color = P.water:Lerp(P.falls, 0.16),
		material = Enum.Material.Glass,
		transparency = 0.25,
		canCollide = false,
		canQuery = false,
		castShadow = false,
		reflectance = 0.28,
		tags = { "CanalLockWater", "Water" },
		attrs = { LowY = -5.0, HighY = 8.0, LockId = "MainLock", WaterLevel = 0.0 },
		parent = l0,
	})
	-- Double-leaf Mitre Lock Gates (South Z=68, North Z=20)
	local function buildMitreGate(zPos: number, gateId: string, yTop: number)
		for _, s in { -1, 1 } do
			local gate = mkModel(l0, gateId .. (if s < 0 then "_W" else "_E"), { "LockGate", "Wood" }, { LockId = "MainLock", GateSide = gateId })
			local gCF = CFrame.new(s * 8.0, (yTop - 12) * 0.5, zPos + (if zPos > 40 then 1.0 else -1.0)) * CFrame.Angles(0, s * math.rad(-14), 0)
			mkPart({ name = "TimberLeaf", size = Vector3.new(16.6, yTop + 12, 1.5), cf = gCF, color = P.woodDark, material = Enum.Material.WoodPlanks, parent = gate })
			for _, hy in { -3.5, 2.0, 7.5 } do
				if hy < yTop then
					mkPart({ name = "IronStrap", size = Vector3.new(16.8, 0.55, 1.82), cf = gCF * CFrame.new(0, hy - (yTop - 12) * 0.5, 0), color = P.iron, material = Enum.Material.Metal, parent = gate })
				end
			end
			-- White balance beam protruding above coping
			mkPart({ name = "BalanceBeam", size = Vector3.new(19.0, 1.1, 1.2), cf = gCF * CFrame.new(s * 1.6, (yTop + 12) * 0.5 + 0.65, 0), color = P.whitewash, material = Enum.Material.WoodPlanks, parent = gate })
		end
	end
	buildMitreGate(68, "SouthLockGate", 9.0)
	buildMitreGate(20, "NorthLockGate", 9.2)

	-- Interactive brass Sluice Valve handwheels along lock copings
	for _, vp in {
		{ pos = Vector3.new(-19.5, 9.65, 62), mode = "Drain" },
		{ pos = Vector3.new(19.5, 9.65, 62), mode = "Equalize" },
		{ pos = Vector3.new(-19.5, 9.65, 26), mode = "Fill" },
		{ pos = Vector3.new(19.5, 9.65, 26), mode = "OpenNorth" },
	} do
		mkPart({ name = "ValvePost", size = Vector3.new(0.8, 3.2, 0.8), cf = CFrame.new(vp.pos + Vector3.new(0, 1.6, 0)), color = P.iron, material = Enum.Material.Metal, parent = l0 })
		mkPart({
			name = "SluiceWheel_" .. vp.mode,
			size = Vector3.new(0.45, 2.6, 2.6),
			cf = CFrame.new(vp.pos + Vector3.new(0, 3.4, 0)) * CFrame.Angles(0, 0, math.pi * 0.5),
			color = P.brass,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			tags = { "SluiceValve", "Metal" },
			attrs = { LockId = "MainLock", Action = vp.mode },
			parent = l0,
		})
	end

	-- Upper Canal Basin (Z=-50..+20, bed Y=+1.0, water Y=+8.0)
	mkBox(l0, "UpperCanalBed", -20, -12, -50, 20, 1.0, 20, P.greystoneDark)
	mkBox(l0, "UpperBankWest", -26, -12, -50, -18, 9.4, 20, P.greystone)
	mkBox(l0, "UpperBankEast", 18, -12, -50, 28, 9.4, 20, P.greystone)
	mkPart({
		name = "UpperCanalWater",
		size = Vector3.new(36, 7.0, 70),
		cf = CFrame.new(0, 4.5, -15),
		color = P.water,
		material = Enum.Material.Glass,
		transparency = 0.25,
		canCollide = false,
		canQuery = false,
		castShadow = false,
		reflectance = 0.26,
		tags = { "Water" },
		attrs = { SurfaceY = 8.0, VolumeId = "UpperCanal" },
		parent = l0,
	})

	-- Drivable Wooden Canal Skiff floating squarely at Y=-5.0 inside South Lock approach!
	local boat = mkModel(l0, "CanalSkiff", { "CanalBoat", "MovingPlatform", "Wood" }, { LockId = "MainLock", MaxSpeed = 22 })
	local bOrigin = Vector3.new(0, -4.6, 86)
	local hullFloor = mkPart({ name = "HullFloor", size = Vector3.new(7.4, 0.7, 16.0), cf = CFrame.new(bOrigin), color = P.woodDark, material = Enum.Material.WoodPlanks, parent = boat })
	for _, sx in { -3.55, 3.55 } do
		mkPart({ name = "HullSide", size = Vector3.new(0.65, 2.2, 16.0), cf = CFrame.new(bOrigin + Vector3.new(sx, 1.1, 0)), color = P.wood, material = Enum.Material.WoodPlanks, parent = boat })
	end
	mkPart({ name = "Stern", size = Vector3.new(7.4, 2.2, 0.7), cf = CFrame.new(bOrigin + Vector3.new(0, 1.1, 7.8)), color = P.woodDark, material = Enum.Material.WoodPlanks, parent = boat })
	mkWedge(boat, "BowProw", Vector3.new(7.4, 2.4, 4.2), CFrame.new(bOrigin + Vector3.new(0, 1.2, -10.0)) * CFrame.Angles(0, math.pi, 0), P.wood, Enum.Material.WoodPlanks)
	mkPart({ name = "BenchMid", size = Vector3.new(6.8, 0.45, 1.8), cf = CFrame.new(bOrigin + Vector3.new(0, 1.4, 0.5)), color = P.woodLight, material = Enum.Material.WoodPlanks, parent = boat })
	local seat = Instance.new("VehicleSeat")
	seat.Name = "HelmSeat"
	seat.Size = Vector3.new(2.2, 0.6, 2.0)
	seat.CFrame = CFrame.new(bOrigin + Vector3.new(0, 1.5, 5.2))
	seat.Color = P.oxblood
	seat.Material = Enum.Material.Wood
	seat.Anchored = true
	seat.MaxSpeed = 22
	seat.Parent = boat
	-- Brass bow lantern
	mkCylBetween(boat, "LanternHook", bOrigin + Vector3.new(0, 2.1, -9.8), bOrigin + Vector3.new(0, 5.4, -10.4), 0.24, P.brass, Enum.Material.Metal)
	local bLantern = mkPart({ name = "BowLantern", size = Vector3.new(0.8, 1.1, 0.8), cf = CFrame.new(bOrigin + Vector3.new(0, 4.7, -10.8)), color = P.lampGlow, material = Enum.Material.Neon, parent = boat })
	mkPointLight(bLantern, P.lampGlow, 1.5, 24, false)
	boat.PrimaryPart = hullFloor

	-- Mooring bollards along Lower Canal quays
	for _, bz in { 76, 92, 114, 134 } do
		for _, bx in { -16.8, 16.8 } do
			mkPart({ name = "MooringBollard", size = Vector3.new(2.0, 1.1, 1.1), cf = CFrame.new(bx, 1.2, bz) * CFrame.Angles(0, 0, math.pi * 0.5), color = P.iron, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = l0 })
		end
	end

	-- -------------------------------------------------------------------------
	-- EDINBURGH VAULTS UNDERGROUND STONE CISTERN (X=32..118, Z=-40..102, Y=-28..-12)
	-- -------------------------------------------------------------------------
	-- Outer solid masonry vault perimeter walls (with doorways into Siphon Z=74..86 & Public Stair Z=52..54!)
	mkBox(l0, "VaultFloorBase", 30, -30, -42, 120, -28, 96, P.greystoneDark)
	mkBox(l0, "VaultWestWallN", 28, -28, -42, 32, -12, 74, P.brickDeep) -- 10+ studs solid limestone from canal!
	mkBox(l0, "VaultWestWallS", 28, -28, 86, 32, -12, 96, P.brickDeep)
	mkBox(l0, "VaultEastWall", 116, -28, -42, 120, -12, 96, P.brickDeep)
	mkBox(l0, "VaultNorthWall", 28, -28, -42, 120, -12, -38, P.brickDeep)
	mkBox(l0, "VaultSouthWall", 28, -28, 92, 120, -12, 96, P.brickDeep)

	-- Hydro-Voltaic Puzzle Chamber (X=32..74, Z=4..52, conductive water at Y=-27.2)
	mkPart({
		name = "HydroPuzzleWater",
		size = Vector3.new(40, 0.9, 46),
		cf = CFrame.new(52, -27.6, 28),
		color = P.waterDeep,
		material = Enum.Material.Glass,
		transparency = 0.25,
		canCollide = false,
		castShadow = false,
		tags = { "Water" },
		attrs = { SurfaceY = -27.2, VolumeId = "EdinburghCistern", Conductive = true },
		parent = l0,
	})
	-- Raised dry flagstone islands (Y=-25.5)
	mkBox(l0, "HydroIslandStart", 33, -28, 6, 48, -25.5, 20, P.stone)
	mkBox(l0, "HydroIslandMid", 49, -28, 22, 62, -25.5, 34, P.stone)
	mkBox(l0, "HydroIslandExit", 58, -28, 38, 72, -25.5, 51, P.stone)
	-- Exposed copper floor busbar channels (Metal)
	mkBox(l0, "BusbarA", 40, -25.4, 18, 42, -25.15, 24, P.brass, Enum.Material.Metal, { "Metal" })
	mkBox(l0, "BusbarB", 54, -25.4, 34, 56, -25.15, 42, P.brass, Enum.Material.Metal, { "Metal" })
	-- Two movable iron coal-grates (Levitatable + Metal) to bridge busbar gaps!
	for i, gp in { Vector3.new(44, -24.7, 14), Vector3.new(56, -24.7, 26) } do
		mkPart({
			name = "CoalGrateBridge_" .. i,
			size = Vector3.new(6.2, 0.85, 4.4),
			cf = CFrame.new(gp),
			color = P.ironMid,
			material = Enum.Material.Metal,
			tags = { "Metal", "Levitatable" },
			parent = l0,
		})
	end
	-- Overhead glowing copper arc-coil substation source (ElectricSource!)
	local coil = mkPart({
		name = "SubstationCoilSource",
		size = Vector3.new(2.8, 5.2, 2.8),
		cf = CFrame.new(39, -21.5, 11),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		tags = { "ElectricSource", "Metal" },
		attrs = { Powered = true, Voltage = 1 },
		parent = l0,
	})
	mkPointLight(coil, P.sparAmber, 2.0, 32, false)
	-- ElectricReceiver vault junction box unlocking East Station Freight Lift + Miners' Cellar door!
	local rx = mkPart({
		name = "VaultElectricReceiver",
		size = Vector3.new(2.2, 3.6, 1.4),
		cf = CFrame.new(70.5, -21.5, 46),
		color = P.copper,
		material = Enum.Material.Metal,
		tags = { "ElectricReceiver", "Metal" },
		attrs = { TargetDoor = "MinersVaultDoor", Powered = false },
		parent = l0,
	})
	mkPointLight(rx, P.copper, 1.2, 22, false)
	-- Groined brick piers supporting East Quay vault arches
	for _, vz in { -22, 4, 28, 52 } do
		mkBox(l0, "VaultArchRib", 32, -16, vz - 1.5, 72, -12, vz + 1.5, P.brick)
		mkBox(l0, "VaultPierCol", 32, -28, vz - 1.6, 36, -15, vz + 1.6, P.brickDeep)
	end
	-- Union Miners' Secret Meeting Cellar (X=72..114, Z=54..92, Dry Floor=-24.0)
	mkBox(l0, "MinersCellarFloor", 72, -28, 54, 116, -24, 92, P.greystone)
	-- Divider wall leaves X=74..86 OPEN cleanly for the Public Vault Entrance Stair landing!
	mkBox(l0, "MinersDividerWallW", 70, -24, 52, 74, -12, 54, P.brickDeep)
	mkBox(l0, "MinersDividerWallE", 86, -24, 52, 116, -12, 54, P.brickDeep)
	-- Step ramp connecting Miners' Cellar (-24) smoothly into Vault corridor (-26) & Hydro Island
	buildSmoothStair(l0, Vector3.new(72, -26.0, 58), Vector3.new(76, -24.0, 58), 6.0, P.stone, nil, false)
	-- Cutaway entrance doorway between Hydro chamber and Miners' Cellar (at Z=52..54, X=72..78?) -> add archway west side
	-- Warm sanctuary lantern
	local cellarLamp = mkPart({ name = "CellarLantern", size = Vector3.new(1.4, 1.6, 1.4), cf = CFrame.new(92, -15.5, 72), color = P.lampGlow, material = Enum.Material.Neon, parent = l0 })
	mkPointLight(cellarLamp, P.lampGlow, 2.4, 42, false)
	-- Long plank trestle meeting table + benches
	mkBox(l0, "MeetingTableTop", 84, -20.8, 69, 100, -20.2, 74, P.wood, Enum.Material.Wood, { "Wood" })
	for _, lx in { 86, 98 } do
		mkBox(l0, "TableLeg", lx - 0.4, -24, 69.8, lx + 0.4, -20.8, 73.2, P.woodDark, Enum.Material.Wood)
	end
	-- Rotary Mimeograph Press + damp strike leaflets
	mkBox(l0, "MimeographStand", 104, -24, 66, 109, -20.5, 70, P.woodDark, Enum.Material.Wood)
	mkPart({ name = "MimeographDrum", size = Vector3.new(2.2, 1.6, 1.6), cf = CFrame.new(106.5, -19.5, 68), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = l0 })
	mkBox(l0, "LeafletStack", 88, -20.2, 70, 91, -19.6, 72.5, P.creamLight, Enum.Material.SmoothPlastic, { "Wood" })
	-- Chalkboard & crimson strike posters inside cellar
	local chalk = mkPart({ name = "CellarChalkboard", size = Vector3.new(8.5, 4.4, 0.3), cf = CFrame.new(94, -18.5, 91.5), color = P.ink, parent = l0 })
	mkSurfaceSign(chalk, Enum.NormalId.Front, "16:58 — SLUICE VALVE B", "LOCAL 47 · NO MASTERS OF THE CLOCK", P.ink, P.whitewash, P.red)
	buildPosterBoard(l0, CFrame.new(82, -18.5, 54.4), 5.6, 4.2, "LOCKOUT AT SHAFT 4", "FERMETURE AU PUITS 4 — LANTERNE ROUGE", P.cream, P.ink, P.red)
	-- Union Charter brass lockbox
	mkBox(l0, "UnionCharterLockbox", 98, -20.2, 70.5, 100, -19.0, 72.5, P.brass, Enum.Material.Metal)

	-- Under-Canal Inverted Brick Siphon (X=-48..32, Z=74..86, Floor=-26, Ceiling=-17 => 5.0 studs solid masonry below -12 canal!)
	mkBox(l0, "SiphonFloor", -52, -28, 72, 34, -26, 88, P.greystoneDark)
	mkBox(l0, "SiphonNorthWall", -52, -26, 72, 34, -17, 74, P.brickDeep)
	mkBox(l0, "SiphonSouthWall", -52, -26, 86, 34, -17, 88, P.brickDeep)
	mkBox(l0, "SiphonCeiling", -52, -17, 72, 34, -12, 88, P.brick) -- exact 5.0 studs below canal bed Y=-12!
	-- Vault connector corridor from Hydro chamber (Z=52) down to Siphon (Z=74) & Miners' Cellar
	mkBox(l0, "VaultCorridorFloor", 32, -28, 52, 48, -26, 86, P.greystone)
	mkBox(l0, "VaultCorridorCeiling", 30, -12, 52, 74, 0, 96, P.greystoneDark) -- solid lid below SE East Quay!
	mkBox(l0, "MinersCellarCeiling", 74, -12, 52, 120, 0, 96, P.greystoneDark)
	-- Lanterns along siphon tunnel so it looks atmospheric and readable
	for _, sx in { -36, -12, 12 } do
		local sl = mkPart({ name = "SiphonBulb", size = Vector3.new(0.8, 0.8, 0.8), cf = CFrame.new(sx, -18.2, 80), color = P.lampGlow, material = Enum.Material.Neon, parent = l0 })
		mkPointLight(sl, P.lampGlow, 1.0, 22, false)
	end
	-- Secret Spiral/Angled Hearth Escape Stair from Miners' Cellar (-24) -> SE Plex #1 rear vestibule (Y=0)
	buildSmoothStair(l0, Vector3.new(72, -23.8, 70), Vector3.new(58, 0.1, 70), 4.8, P.woodDark, P.iron, false)
	-- West Quay Cistern Wellhouse (Shortcut #2 emerging from Siphon at X=-48, Z=78!)
	buildSmoothStair(l0, Vector3.new(-46, -25.8, 80), Vector3.new(-46, 0.1, 62), 5.0, P.stone, P.iron, false)
	local well = mkModel(l0, "WestCisternWellhouse")
	mkBox(well, "WellBase", -51, 0, 59, -41, 1.0, 66, P.greystone)
	for _, sx in { -50, -42 } do
		for _, sz in { 60, 65 } do
			mkBox(well, "WellCol", sx - 0.4, 1.0, sz - 0.4, sx + 0.4, 9.0, sz + 0.4, P.iron, Enum.Material.Metal)
		end
	end
	mkPart({ name = "WellDome", size = Vector3.new(10.5, 4.2, 7.8), cf = CFrame.new(-46, 10.2, 62.5), color = P.copper, shape = Enum.PartType.Ball, parent = well })

	-- Public Vault Entrance Stair descending cleanly under Viaduct Arch F (X=75..85, Z=18..52 -> Y=-24!)
	buildSmoothStair(l0, Vector3.new(80, 0.1, 19), Vector3.new(80, -23.8, 53), 8.0, P.stone, P.iron, false)
	-- Iron archway entrance banner at East Alley top of Vault Stair
	mkBox(l0, "VaultEntryPillarW", 74.5, 0, 17, 76, 10.5, 19, P.greystone)
	mkBox(l0, "VaultEntryPillarE", 84, 0, 17, 85.5, 10.5, 19, P.greystone)
	local vSign = mkBox(l0, "VaultEntryLintel", 74.5, 9.5, 17, 85.5, 12.0, 19, P.ink)
	mkSurfaceSign(vSign, Enum.NormalId.Back, "EDINBURGH VAULTS", "CISTERNE · STAIRWAY DOWN", P.ink, P.gold, P.copper)
	mkSurfaceSign(vSign, Enum.NormalId.Front, "EDINBURGH VAULTS", "CISTERNE · STAIRWAY DOWN", P.ink, P.gold, P.copper)
	buildFenceRun(l0, Vector3.new(75, 0, 20), Vector3.new(75, 0, 35), 3.2)
	buildFenceRun(l0, Vector3.new(85, 0, 20), Vector3.new(85, 0, 35), 3.2)

	-- =========================================================================
	-- LAYER 1: CURVED COBBLESTONE QUAYS, FOOTBRIDGE, HOUSES & STREET LIFE
	-- =========================================================================
	-- West Quay Promenade ("Rue des Meuniers") curving neatly under Arch C (X=-53..-31)
	buildCurvedRoad(l1, "WestQuayStreet", {
		Vector3.new(-32, 0.0, 138),
		Vector3.new(-32, 0.0, 106),
		Vector3.new(-34, 0.0, 78),
		Vector3.new(-42, 0.0, 58),
		Vector3.new(-42, 0.0, 34),
		Vector3.new(-38, 4.0, 14),
		Vector3.new(-36, 8.0, -4),
		Vector3.new(-38, 16.0, -26),
	}, 14.5, -12, P.cobble, P.stone)

	-- East Quay Promenade ("King Edward Wharf") curving neatly under Arch E (X=+31..+55)
	buildCurvedRoad(l1, "EastQuayStreet", {
		Vector3.new(34, 0.0, 140),
		Vector3.new(38, 0.0, 102),
		Vector3.new(41, 0.0, 70),
		Vector3.new(43, 0.0, 46),
		Vector3.new(41, 2.0, 24),
		Vector3.new(42, 8.0, 6),
		Vector3.new(48, 16.0, -20),
	}, 15.0, -12, P.cobble, P.stone)

	-- Non-overlapping solid East/West plaza fills (top Y=-0.10 so Cobble Quays sit cleanly proud with ZERO z-fighting!)
	mkBox(l1, "EastPlazaSouth", 42, -12, 96, 128, -0.1, 168, P.cobble)
	mkBox(l1, "EastPlazaFarEast", 120, -12, 54, 128, -0.1, 96, P.cobble)
	mkBox(l1, "EastPlazaNorthStrip", 44, -12, -46, 128, 15.9, 18, P.cobble)
	mkBox(l1, "EastAlleyWestStrip", 46, -12, 18, 74.5, -0.1, 52, P.cobble)
	mkBox(l1, "EastAlleyEastStrip", 85.5, -12, 18, 128, -0.1, 54, P.cobble)
	mkBox(l1, "WestPlazaFill", -148, -12, 58, -36, -0.1, 168, P.cobble)
	-- Step fill under Lockmaster terrace so West Bank between canal & NW row is solid
	mkBox(l1, "LockmasterTerrace", -40, -12, -16, -20, 8.0, 16, P.greystone)

	-- South Cast-Iron Hogback Footbridge (Z=102, X=-24..+26, arch crown Y=9.5 => 14.5 studs above Y=-5 water!)
	local bridge = mkModel(l1, "SouthHogbackFootbridge")
	local bridgeSegs = 12
	for i = 0, bridgeSegs - 1 do
		local t0 = i / bridgeSegs
		local t1 = (i + 1) / bridgeSegs
		local x0 = -24 + t0 * 50
		local x1 = -24 + t1 * 50
		local y0 = 0.2 + math.sin(t0 * math.pi) * 9.3
		local y1 = 0.2 + math.sin(t1 * math.pi) * 9.3
		local p0 = Vector3.new(x0, y0, 102)
		local p1 = Vector3.new(x1, y1, 102)
		mkBeamBetween(bridge, "Deck", p0, p1, 8.4, 0.9, P.wood, Enum.Material.WoodPlanks, true, { "Wood" })
		for _, sz in { -4.1, 4.1 } do
			mkBeamBetween(bridge, "ArchRib", p0 + Vector3.new(0, -0.8, sz), p1 + Vector3.new(0, -0.8, sz), 0.75, 1.35, P.iron, Enum.Material.Metal, true, { "Metal" })
			mkBeamBetween(bridge, "RailTop", p0 + Vector3.new(0, 3.1, sz), p1 + Vector3.new(0, 3.1, sz), 0.32, 0.32, P.iron, Enum.Material.Metal, true, { "Metal" })
			mkBeamBetween(bridge, "RailMid", p0 + Vector3.new(0, 1.6, sz), p1 + Vector3.new(0, 1.6, sz), 0.2, 0.2, P.ironMid, Enum.Material.Metal, false)
			mkBeamBetween(bridge, "Post", p0 + Vector3.new(0, 0, sz), p0 + Vector3.new(0, 3.1, sz), 0.26, 0.26, P.iron, Enum.Material.Metal, false)
		end
	end
	for _, bx in { -24.5, 26.5 } do
		for _, bz in { 97.6, 106.4 } do
			mkBox(bridge, "BridgePier", bx - 1.2, 0, bz - 1.2, bx + 1.2, 5.2, bz + 1.2, P.greystone)
			local lamp = mkPart({ name = "BridgeGlobe", size = Vector3.new(1.3, 1.3, 1.3), cf = CFrame.new(bx, 6.0, bz), color = P.lampGlow, material = Enum.Material.Neon, shape = Enum.PartType.Ball, parent = bridge })
			mkPointLight(lamp, P.lampGlow, 1.2, 22, false)
		end
	end

	-- SW Toronto Bay-and-Gable Row (4 angled non-grid houses along West Quay curve!)
	buildBayAndGable(l1, CFrame.new(-54, 0, 118) * CFrame.Angles(0, math.rad(96), 0), 17, 16, P.brickSalmon, P.cream, P.buffWarm, "BayGable_SW1")
	buildBayAndGable(l1, CFrame.new(-55, 0, 100) * CFrame.Angles(0, math.rad(92), 0), 16, 16, P.buff, P.creamLight, P.brick, "BayGable_SW2")
	buildBayAndGable(l1, CFrame.new(-56, 0, 82) * CFrame.Angles(0, math.rad(86), 0), 16.5, 16, P.brick, P.stone, P.buffWarm, "BayGable_SW3")
	buildBayAndGable(l1, CFrame.new(-58, 0, 66) * CFrame.Angles(0, math.rad(82), 0), 15.5, 15, P.buffWarm, P.cream, P.brickDeep, "BayGable_SW4")
	-- NW Bay-and-Gable Row (2 townhouses north of viaduct, Z=4..30)
	buildBayAndGable(l1, CFrame.new(-50, 0, 22) * CFrame.Angles(0, math.rad(95), 0), 16, 14, P.brickWarm, P.cream, P.buff, "BayGable_NW1")
	buildBayAndGable(l1, CFrame.new(-51, 0, 6) * CFrame.Angles(0, math.rad(88), 0), 15, 14, P.buff, P.creamLight, P.brick, "BayGable_NW2")

	-- SE Montreal Plex Row (3 greystone & terracotta triplexes with exterior iron stairs!)
	buildMontrealPlex(l1, CFrame.new(63, 0, 110) * CFrame.Angles(0, math.rad(-95), 0), 18, 17, P.greystone, P.cream, nil, nil, "MontrealPlex_SE1")
	buildMontrealPlex(l1, CFrame.new(64, 0, 90) * CFrame.Angles(0, math.rad(-90), 0), 18.5, 17, P.brickDeep, P.stone, nil, nil, "MontrealPlex_SE2")
	buildMontrealPlex(l1, CFrame.new(63, 0, 70) * CFrame.Angles(0, math.rad(-84), 0), 18, 17, P.greystoneLight, P.cream, "BOULANGERIE ST-DENIS", "PAIN CHAUD · CELLAR HEARTH", "MontrealPlex_SE3")
	-- NE Montreal Plex Storefront Row (2 narrow triplexes, clear of viaduct Z=35 and 8-stud lane X=58..66!)
	buildMontrealPlex(l1, CFrame.new(49, 0, 24) * CFrame.Angles(0, math.rad(-94), 0), 15.5, 14, P.oxblood, P.cream, "QUINCAILLERIE", "OUTILS & QUAY HARDWARE", "MontrealPlex_NE1")
	buildMontrealPlex(l1, CFrame.new(49, 0, 8) * CFrame.Angles(0, math.rad(-86), 0), 15.5, 14, P.greystone, P.stone, "CAFÉ DU CANAL", "OUVERT 1924", "MontrealPlex_NE2")

	-- Grounded Street Life: Gooseneck ClimbLamps, benches, strike poster kiosk, apple crates
	for _, lp in {
		{ Vector3.new(-26, 0, 128), Vector3.new(1, 0, 0) },
		{ Vector3.new(-26, 0, 96), Vector3.new(1, 0, 0) },
		{ Vector3.new(-35, 0, 68), Vector3.new(1, 0, 0) },
		{ Vector3.new(-35, 0, 28), Vector3.new(1, 0, 0) },
		{ Vector3.new(28, 0, 126), Vector3.new(-1, 0, 0) },
		{ Vector3.new(29, 0, 94), Vector3.new(-1, 0, 0) },
		{ Vector3.new(33, 0, 68), Vector3.new(-1, 0, 0) },
		{ Vector3.new(34, 2, 22), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-22, 36, -64), Vector3.new(1, 0, 0) },
		{ Vector3.new(24, 36, -64), Vector3.new(-1, 0, 0) },
		{ Vector3.new(-14, 32, 144), Vector3.new(1, 0, -1) },
	} do
		buildClimbLamp(l1, lp[1], lp[2])
	end

	buildBench(l1, CFrame.new(-25, 0, 112) * CFrame.Angles(0, math.rad(90), 0))
	buildBench(l1, CFrame.new(28, 0, 112) * CFrame.Angles(0, math.rad(-90), 0))
	buildBench(l1, CFrame.new(-24, 0, 82) * CFrame.Angles(0, math.rad(90), 0))
	buildBench(l1, CFrame.new(0, 36, -54) * CFrame.Angles(0, 0, 0))

	-- Street timber kiosk carrying 1924 Dominion Expo & Strike posters
	mkBox(l1, "PosterKiosk", -26, 0, 120, -23.5, 7.6, 124, P.woodDark, Enum.Material.Wood, { "Wood" })
	mkBox(l1, "PosterKioskCap", -26.4, 7.6, 119.6, -23.1, 8.3, 124.4, P.copper)
	buildPosterBoard(l1, CFrame.new(-23.5, 4.4, 122) * CFrame.Angles(0, math.pi * 0.5, 0), 3.6, 4.6, "EXPOSITION 1924", "LOCKOUT AT SHAFT 4!", P.cream, P.ink, P.red)
	-- Street wooden crates & barrels near wharf
	for _, cp in { Vector3.new(24, 1.4, 76), Vector3.new(26.8, 1.4, 78.2), Vector3.new(24.8, 4.0, 77), Vector3.new(-22, 1.4, 70) } do
		mkPart({ name = "CargoCrate", size = Vector3.new(2.8, 2.8, 2.8), cf = CFrame.new(cp) * CFrame.Angles(0, math.rad(14), 0), color = P.wood, material = Enum.Material.Wood, tags = { "Wood", "Levitatable" }, parent = l1 })
	end

	-- =========================================================================
	-- LAYER 2: 4-STAGE WATERFALL, 3 CASCADING MILLS, LOCKMASTER HOUSE, TERRACE & WAREHOUSE
	-- =========================================================================
	-- Tier 1 Headwaters Gorge (Y=74, Z=-108..-84)
	mkBox(l2, "FallsLip1", -114, 42, -112, -56, 73, -84, P.cliffDark, Enum.Material.Rock)
	mkPart({ name = "FallsPool1", size = Vector3.new(40, 2.0, 26), cf = CFrame.new(-84, 73.6, -96), color = P.water, material = Enum.Material.Glass, transparency = 0.25, canCollide = false, tags = { "Water" }, parent = l2 })
	-- Tier 1 -> Tier 2 vertical cascade sheet (Y=74 -> 42)
	local fall1 = mkPart({ name = "WaterfallSheet1", size = Vector3.new(30, 32, 3.0), cf = CFrame.new(-84, 58, -82.5) * CFrame.Angles(math.rad(-8), 0, 0), color = P.falls, material = Enum.Material.Glass, transparency = 0.22, canCollide = false, tags = { "Water" }, parent = l2 })
	local mist1 = Instance.new("ParticleEmitter")
	mist1.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist1.Color = ColorSequence.new(P.foam)
	mist1.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 14) })
	mist1.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	mist1.Lifetime = NumberRange.new(1.6, 2.8)
	mist1.Rate = 8
	mist1.Speed = NumberRange.new(2, 5)
	mist1.Parent = fall1

	-- Tier 2 Upper Cascade Shelf (Y=42, Z=-82..-54)
	mkBox(l2, "FallsShelf2", -112, 18, -84, -60, 41, -50, P.cliff, Enum.Material.Rock)
	mkPart({ name = "FallsPool2", size = Vector3.new(36, 2.0, 30), cf = CFrame.new(-84, 41.6, -68), color = P.water, material = Enum.Material.Glass, transparency = 0.24, canCollide = false, tags = { "Water" }, parent = l2 })
	mkPart({ name = "FallsFoam2", size = Vector3.new(26, 0.5, 8), cf = CFrame.new(-84, 42.7, -80), color = P.foam, material = Enum.Material.SmoothPlastic, transparency = 0.18, canCollide = false, parent = l2 })
	-- Tier 2 -> Tier 3 vertical cascade sheet (Y=42 -> 18)
	mkPart({ name = "WaterfallSheet2", size = Vector3.new(26, 25, 3.0), cf = CFrame.new(-80, 30, -49) * CFrame.Angles(math.rad(-10), 0, 0), color = P.falls, material = Enum.Material.Glass, transparency = 0.22, canCollide = false, tags = { "Water" }, parent = l2 })

	-- Tier 3 Middle Mist Basin (Y=18, Z=-48..-16)
	mkBox(l2, "FallsShelf3", -104, -12, -50, -56, 17, -14, P.cliffDark, Enum.Material.Rock)
	mkPart({ name = "FallsPool3", size = Vector3.new(34, 2.0, 32), cf = CFrame.new(-78, 17.6, -32), color = P.water, material = Enum.Material.Glass, transparency = 0.24, canCollide = false, tags = { "Water" }, parent = l2 })
	mkPart({ name = "FallsFoam3", size = Vector3.new(24, 0.5, 8), cf = CFrame.new(-80, 18.7, -46), color = P.foam, material = Enum.Material.SmoothPlastic, transparency = 0.18, canCollide = false, parent = l2 })
	-- Tier 3 -> Tailrace cascade sheet (Y=18 -> 5)
	mkPart({ name = "WaterfallSheet3", size = Vector3.new(14, 15, 2.5), cf = CFrame.new(-76, 11, -13) * CFrame.Angles(math.rad(-14), 0, 0), color = P.falls, material = Enum.Material.Glass, transparency = 0.2, canCollide = false, tags = { "Water" }, parent = l2 })

	-- Tier 4 Lower Tailrace Channel (center X=-76, flowing straight through Viaduct Arch B X=-89..-63!)
	mkBox(l2, "TailraceBed", -84, -12, -14, -68, -6, 62, P.greystoneDark)
	mkBox(l2, "TailraceWallW", -87, -12, -14, -83, 5, 58, P.cliffDark)
	mkPart({
		name = "TailraceWater",
		size = Vector3.new(13, 2.4, 74),
		cf = CFrame.new(-76, 0.2, 23) * CFrame.Angles(math.rad(-7), 0, 0),
		color = P.water:Lerp(P.falls, 0.25),
		material = Enum.Material.Glass,
		transparency = 0.24,
		canCollide = false,
		tags = { "Water" },
		parent = l2,
	})
	mkBox(l2, "TailraceOutfall", -83, -12, 58, -69, -4, 70, P.greystoneDark)

	-- 3 Stepped Cascading Water Mills beside the Falls
	local function buildMill(name: string, x1: number, yFloor: number, z1: number, x2: number, z2: number, wallH: number, wheelDia: number, millId: string, bodyCol: Color3)
		local mill = mkModel(l2, name)
		local cx = (x1 + x2) * 0.5
		local cz = (z1 + z2) * 0.5
		local w = x2 - x1
		local d = z2 - z1
		-- Solid masonry foundation down to -12
		mkBox(mill, "Foundation", x1, -12, z1, x2, yFloor, z2, P.greystoneDark)
		-- Main timber/brick millhouse
		mkBox(mill, "Body", x1, yFloor, z1, x2, yFloor + wallH, z2, bodyCol)
		-- Pitched slate roof
		local rH = 9.0
		for _, s in { -1, 1 } do
			mkWedge(mill, "Roof", Vector3.new(d + 1.6, rH, w * 0.5 + 0.8), CFrame.new(cx + s * (w * 0.25 + 0.2), yFloor + wallH + rH * 0.5, cz) * CFrame.Angles(0, if s > 0 then -math.pi * 0.5 else math.pi * 0.5, 0), P.slateDark)
		end
		-- Warm mill windows on South face
		buildWindowBay(mill, CFrame.new(cx - w * 0.22, yFloor + wallH * 0.55, z2), 3.6, 5.2, true, P.cream, P.iron)
		buildWindowBay(mill, CFrame.new(cx + w * 0.22, yFloor + wallH * 0.55, z2), 3.6, 5.2, true, P.cream, P.iron)
		-- Wooden flume feeding wheel on West wall
		mkBox(mill, "Flume", x1 - 12, yFloor + wheelDia * 0.72, cz - 2.2, x1 + 0.4, yFloor + wheelDia * 0.72 + 2.2, cz + 2.2, P.woodDark, Enum.Material.WoodPlanks, { "Wood" })
		mkPart({ name = "FlumeWater", size = Vector3.new(12, 0.9, 3.4), cf = CFrame.new(x1 - 5.8, yFloor + wheelDia * 0.72 + 2.3, cz), color = P.falls, material = Enum.Material.Glass, transparency = 0.2, canCollide = false, parent = mill })
		-- Spoked WaterWheel mounted squarely on West wall
		buildWaterWheel(mill, name .. "_Wheel", Vector3.new(x1 - 2.6, yFloor + wheelDia * 0.36, cz), wheelDia, 3.6, millId)
		return mill
	end
	buildMill("UpperGristMill", -68, 38, -84, -44, -58, 19, 16, "UpperMill", P.buff)
	buildMill("MiddleSawmill", -60, 18, -48, -36, -22, 19, 18, "MiddleMill", P.brick)
	buildMill("LowerDynamoMill", -68, 4, -10, -48, 20, 18, 14, "LowerMill", P.brickDeep)
	-- Mill-driven mechanisms: Quarry Lift (Upper Mill), Counterweight Gate (Middle Mill), Glowing Dynamo (Lower Mill)
	mkPart({
		name = "QuarryCableLift",
		size = Vector3.new(6.8, 0.9, 6.8),
		cf = CFrame.new(-40, 38.5, -72),
		color = P.woodLight,
		material = Enum.Material.Wood,
		tags = { "MillLift", "MovingPlatform", "Wood" },
		attrs = { MillId = "UpperMill", LowY = 38.5, HighY = 56.5 },
		parent = l2,
	})
	mkPart({
		name = "SawmillCounterweightDoor",
		size = Vector3.new(1.4, 11.0, 7.6),
		cf = CFrame.new(-35.2, 23.5, -35),
		color = P.stone,
		tags = { "MillDoor" },
		attrs = { MillId = "MiddleMill", OpenOffsetY = 10.5 },
		parent = l2,
	})
	local dyn = mkPart({
		name = "LowerMillDynamoCore",
		size = Vector3.new(4.2, 5.2, 4.2),
		cf = CFrame.new(-58, 10, 6),
		color = P.copper,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		tags = { "ElectricSource", "Metal" },
		attrs = { MillId = "LowerMill", Powered = true },
		parent = l2,
	})
	mkPointLight(dyn, P.copper, 1.8, 26, false)

	-- Lockmaster's Stone Cottage overlooking Upper Canal Basin
	local lHouse = mkModel(l2, "LockmastersHouse")
	mkBox(lHouse, "Body", -38, 8, -12, -22, 20, 10, P.greystone)
	for _, s in { -1, 1 } do
		mkWedge(lHouse, "Roof", Vector3.new(23.2, 6.2, 8.8), CFrame.new(-30, 23.1, -1 + s * 4.4) * CFrame.Angles(0, if s > 0 then 0 else math.pi, 0), P.slateDark)
	end
	buildWindowBay(lHouse, CFrame.new(-22, 13.5, 0) * CFrame.Angles(0, math.pi * 0.5, 0), 4.2, 4.8, true, P.cream, P.brass)
	buildRecessedDoor(lHouse, CFrame.new(-30, 8.1, 10), 4.4, 8.2, P.green, P.cream, false)

	-- Dominion Terrace Upper Promenade (X=-38..+44, Z=-84..-48, Y=36!)
	mkBox(l2, "DominionTerraceFoundation", -38, 0, -84, 44, 36, -48, P.greystone)
	mkBox(l2, "DominionTerraceCap", -38.4, 35.8, -84.4, 44.4, 36.4, -47.6, P.stone)
	buildFenceRun(l2, Vector3.new(-36, 36.4, -48.2), Vector3.new(42, 36.4, -48.2), 3.1)
	-- Flanking smooth stone staircases connecting Dominion Terrace down to Upper Canal towpaths!
	buildSmoothStair(l2, Vector3.new(-28, 36.2, -48), Vector3.new(-28, 8.2, -14), 7.5, P.stone, P.iron, true)
	buildSmoothStair(l2, Vector3.new(30, 36.2, -48), Vector3.new(30, 8.2, -14), 7.5, P.stone, P.iron, true)
	-- Stepped plaza link up to Clocktower Acropolis (Y=36 -> 40)
	buildSmoothStair(l2, Vector3.new(0, 36.2, -80), Vector3.new(0, 40.0, -90), 16.0, P.cream, P.brass, true)

	-- -------------------------------------------------------------------------
	-- EXPLORABLE HIGH-CEILING ST. LAURENT FREIGHT & GRAIN WAREHOUSE (X=66..118, Z=-46..16)
	-- -------------------------------------------------------------------------
	local wh = mkModel(l2, "StLaurentWarehouse")
	-- Solid foundation (-12..16) & Ground cargo floor (Y=16)
	mkBox(wh, "Foundation", 66, -12, -46, 118, 16, 16, P.greystoneDark)
	-- Thick 3.0-stud brick exterior walls (leaving 14x12 cargo doorway open on West wall at Z=-25..-11, Y=16..28!)
	mkBox(wh, "WestWallNorth", 66, 16, -46, 69, 50, -25, P.brick)
	mkBox(wh, "WestWallSouth", 66, 16, -11, 69, 50, 16, P.brick)
	mkBox(wh, "WestWallHeader", 66, 28, -25, 69, 50, -11, P.brick) -- overhead above cargo bay!
	mkBox(wh, "EastWall", 115, 16, -46, 118, 50, 16, P.brickDeep)
	mkBox(wh, "NorthWall", 66, 16, -46, 118, 50, -43, P.brick)
	mkBox(wh, "SouthWall", 66, 16, 13, 118, 50, 16, P.brickDeep)
	-- High-ceiling open timber Mezzanine floor (Y=34, leaves grand vertical shaft open on West side!)
	mkBox(wh, "MezzanineDeck", 86, 33, -43, 115, 34.4, 13, P.wood, Enum.Material.WoodPlanks, { "Wood" })
	-- Sloped smooth interior freight ramp up from cargo floor (Y=16) to Mezzanine (Y=34)
	buildSmoothStair(wh, Vector3.new(78, 16.1, -38), Vector3.new(90, 34.2, -14), 6.2, P.woodLight, P.iron, false)
	-- Pitched roof leaving a skylight climb-out hole around (X=94, Z=-8)!
	mkBox(wh, "RoofNorth", 65.5, 50, -47, 119, 51.8, -14, P.slateDark)
	mkBox(wh, "RoofSouth", 65.5, 50, -2, 119, 51.8, 17, P.slateDark)
	mkBox(wh, "RoofWestStrip", 65.5, 50, -14, 88, 51.8, -2, P.slateDark)
	mkBox(wh, "RoofEastStrip", 100, 50, -14, 119, 51.8, -2, P.slateDark)
	-- Skylight curb frame around climb-out hatch (+94, 50, -8)
	mkPart({ name = "SkylightRim", size = Vector3.new(12.6, 1.4, 12.6), cf = CFrame.new(94, 52.3, -8), color = P.copper, transparency = 0.65, canCollide = false, tags = { "Glass" }, parent = wh })
	-- Timber crate stack & brick wall-kick chimney leading straight out the skylight!
	mkBox(wh, "ClimbCrate1", 89, 34.4, -12, 94, 38.8, -7, P.wood, Enum.Material.Wood, { "Wood", "ParkourLedge" })
	mkBox(wh, "ClimbCrate2", 92, 38.8, -10, 97, 43.2, -5, P.woodLight, Enum.Material.Wood, { "Wood", "ParkourLedge" })
	mkPart({ name = "InteriorWallKickPanel", size = Vector3.new(1.0, 14.0, 12.0), cf = CFrame.new(99.5, 44.0, -8), color = P.whitewash, tags = { "WallRun" }, attrs = { AllowWallKick = true }, parent = wh })
	-- Warm interior warehouse hanging lanterns
	for _, lz in { -28, 0 } do
		local wl = mkPart({ name = "WarehouseLamp", size = Vector3.new(1.8, 1.6, 1.8), cf = CFrame.new(82, 36, lz), color = P.lampGlow, material = Enum.Material.Neon, parent = wh })
		mkPointLight(wl, P.lampGlow, 2.2, 46, false)
	end
	-- Exterior 56-stud Warehouse WALL-RUN FACADE (X=65.4, Z=-42..+14, Y=38..48) in readable whitewash + iron brackets!
	mkPart({
		name = "WarehouseWallRunFacade",
		size = Vector3.new(0.55, 10.0, 56.0),
		cf = CFrame.new(65.5, 43.0, -14.0),
		color = P.whitewash,
		tags = { "WallRun" },
		attrs = { MinSpeed = 16, AllowWallKick = true },
		parent = wh,
	})
	for bz = -38, 10, 8 do
		mkPart({ name = "WallRunBracket", size = Vector3.new(0.75, 0.45, 3.6), cf = CFrame.new(65.2, 38.6, bz), color = P.brass, material = Enum.Material.Metal, canCollide = false, parent = wh })
	end
	-- Cantilevered Timber Hoist Balcony at south end of wall-run (+58, 46, +18)
	mkBox(wh, "HoistBalcony", 54, 45.2, 14, 65.5, 46.2, 22, P.wood, Enum.Material.WoodPlanks, { "ParkourLedge", "Wood" })

	-- =========================================================================
	-- LAYER 3: BRICK-AND-IRON TRAM VIADUCT, STATION TOWERS, TRAM NO. 1908 & CRANES
	-- =========================================================================
	local vZ1, vZ2 = 35, 57
	local deckY = 48.0
	-- Viaduct Deck continuous slab (X=-182..+182 incl. hidden brick turnbacks behind towers!)
	mkBox(l3, "ViaductDeckSlab", -182, deckY - 3.6, vZ1, 182, deckY, vZ2, P.brickDeep)
	-- Limestone cornice stringcourses proud +0.30 on both north/south faces
	mkBox(l3, "ViaductCorniceS", -148, deckY - 0.8, vZ2, 148, deckY + 0.5, vZ2 + 0.65, P.cream)
	mkBox(l3, "ViaductCorniceN", -148, deckY - 0.8, vZ1 - 0.65, 148, deckY + 0.5, vZ1, P.cream)
	-- Parapet walls (top Y=52.5, tagged MountCover!)
	mkBox(l3, "ViaductParapetS", -120, deckY, vZ2 - 1.2, 120, 52.5, vZ2 + 0.25, P.brick, nil, { "MountCover", "ParkourLedge" })
	mkBox(l3, "ViaductParapetN", -120, deckY, vZ1 - 0.25, 120, 52.5, vZ1 + 1.2, P.brick, nil, { "MountCover", "ParkourLedge" })
	mkBox(l3, "ParapetCapS", -120, 52.5, vZ2 - 1.45, 120, 53.0, vZ2 + 0.5, P.stone)
	mkBox(l3, "ParapetCapN", -120, 52.5, vZ1 - 0.5, 120, 53.0, vZ1 + 1.45, P.stone)

	-- Exact Viaduct Pier Table matching docs/01-world-and-quarter-design.md
	local piers = {
		{ x1 = -99, x2 = -89, yBot = 14, name = "Pier1_WestRock" },
		{ x1 = -63, x2 = -53, yBot = -2, name = "Pier2_WestCutwater" },
		{ x1 = -31, x2 = -21, yBot = -12, name = "Pier3_CanalWest" },
		{ x1 = 21, x2 = 31, yBot = -12, name = "Pier4_CanalEast" },
		{ x1 = 55, x2 = 65, yBot = -2, name = "Pier5_EastLane" },
		{ x1 = 89, x2 = 99, yBot = 10, name = "Pier6_EastTerrace" },
	}
	for _, pier in piers do
		mkBox(l3, pier.name, pier.x1, pier.yBot, vZ1, pier.x2, deckY - 3.6, vZ2, P.brickDeep)
		mkBox(l3, pier.name .. "_Cap", pier.x1 - 0.5, 22, vZ1 - 0.35, pier.x2 + 0.5, 23.2, vZ2 + 0.35, P.stone)
		-- Triangular cutwater prow on canal piers
		if pier.yBot <= -10 then
			local cx = (pier.x1 + pier.x2) * 0.5
			mkPart({ name = "CutwaterS", size = Vector3.new(8.5, 18, 4.0), cf = CFrame.new(cx, -3, vZ2 + 1.8) * CFrame.Angles(0, math.rad(45), 0), color = P.greystone, parent = l3 })
		end
	end
	-- Exact Curved Vaulted Brick Arches A through G!
	buildArchSpan(l3, "ArchA_UpperMill", -120, -99, vZ1, vZ2, 33, deckY)
	buildArchSpan(l3, "ArchB_Tailrace", -89, -63, vZ1, vZ2, 31, deckY)
	buildArchSpan(l3, "ArchC_WestQuay", -53, -31, vZ1, vZ2, 32, deckY)
	buildArchSpan(l3, "ArchD_GrandCanal", -21, 21, vZ1, vZ2, 26, deckY)
	buildArchSpan(l3, "ArchE_EastQuay", 31, 55, vZ1, vZ2, 32, deckY)
	buildArchSpan(l3, "ArchF_EastAlley", 65, 89, vZ1, vZ2, 32, deckY)
	buildArchSpan(l3, "ArchG_EastTerrace", 99, 120, vZ1, vZ2, 34, deckY)

	-- Double Steel Rails (Westbound Z=41.5, Eastbound Z=50.5, gauge 4.7, raised +0.4 cleanly above deckY=48.0 -> rail crown 48.4!)
	for _, trackZ in { 41.5, 50.5 } do
		for sx = -170, 170, 4 do
			mkPart({ name = "Sleeper", size = Vector3.new(1.1, 0.22, 6.2), cf = CFrame.new(sx, deckY + 0.08, trackZ), color = P.woodDark, material = Enum.Material.Wood, canCollide = false, parent = l3 })
		end
		for _, offZ in { -2.35, 2.35 } do
			mkBox(l3, "SteelRail", -178, deckY + 0.16, trackZ + offZ - 0.18, 178, deckY + 0.4, trackZ + offZ + 0.18, P.ironMid, Enum.Material.Metal, { "Metal" })
		end
	end
	-- Overhead Copper Catenary Outer Portal Arches (mounted at parapets Z=35.6 & Z=56.4 — ZERO track-center clipping!)
	mkCylBetween(l3, "CatenaryWireEB", Vector3.new(-150, 67.5, 50.5), Vector3.new(150, 67.5, 50.5), 0.18, P.copper, Enum.Material.Metal, false)
	mkCylBetween(l3, "CatenaryWireWB", Vector3.new(-150, 67.5, 41.5), Vector3.new(150, 67.5, 41.5), 0.18, P.copper, Enum.Material.Metal, false)
	for mx = -112, 112, 28 do
		mkCylBetween(l3, "CatenaryMastN", Vector3.new(mx, deckY + 4.2, 35.6), Vector3.new(mx, 68.5, 35.6), 0.55, P.iron, Enum.Material.Metal, true)
		mkCylBetween(l3, "CatenaryMastS", Vector3.new(mx, deckY + 4.2, 56.4), Vector3.new(mx, 68.5, 56.4), 0.55, P.iron, Enum.Material.Metal, true)
		mkBeamBetween(l3, "CatenaryPortalBeam", Vector3.new(mx, 67.9, 35.4), Vector3.new(mx, 67.9, 56.6), 0.42, 0.48, P.iron, Enum.Material.Metal, false)
	end

	-- Twin Symmetrical Brick Station Towers (±120..±148, Z=32..60, Apex Y=82!)
	for _, side in { -1, 1 } do
		local x1 = if side < 0 then -148 else 120
		local x2 = if side < 0 then -120 else 148
		local cx = (x1 + x2) * 0.5
		local tw = mkModel(l3, if side < 0 then "WestStationTower" else "EastStationTower")
		mkBox(tw, "LowerPier", x1, 18, 32, x2, 48, 60, P.brickDeep)
		-- Open track portal through Y=48..64 (walls only on North/South Z faces!)
		mkBox(tw, "PortalWallN", x1, 48, 32, x2, 66, 36.5, P.brick)
		mkBox(tw, "PortalWallS", x1, 48, 55.5, x2, 66, 60, P.brick)
		mkBox(tw, "UpperCornice", x1 - 0.8, 65.5, 31.2, x2 + 0.8, 67.6, 60.8, P.cream)
		-- Steep Verdigris Copper Hip Roof + Glowing Cupola Lantern (Apex Y=82!)
		mkBox(tw, "RoofBlock", x1 + 2, 67.6, 34, x2 - 2, 74.0, 58, P.copper)
		mkBox(tw, "CupolaBase", cx - 5, 74.0, 41, cx + 5, 77.5, 51, P.cream)
		local lantern = mkPart({ name = "CupolaGlow", size = Vector3.new(6.8, 3.2, 6.8), cf = CFrame.new(cx, 79.0, 46), color = P.lampGlow, material = Enum.Material.Neon, parent = tw })
		mkPointLight(lantern, P.lampGlow, 1.8, 38, false)
		mkPart({ name = "CupolaCap", size = Vector3.new(8.2, 2.2, 8.2), cf = CFrame.new(cx, 81.4, 46), color = P.copperDeep, parent = tw })
		-- Glowing Clock Medallion on South face
		local med = mkPart({ name = "StationClock", size = Vector3.new(0.5, 7.6, 7.6), cf = CFrame.new(cx, 60.5, 60.3) * CFrame.Angles(0, math.pi * 0.5, 0), color = P.clockGlow, material = Enum.Material.Neon, shape = Enum.PartType.Cylinder, parent = tw })
		mkPointLight(med, P.clockGlow, 0.9, 20, false)
		-- Hidden brick turnback pocket behind outer tower face
		local tbX1 = if side < 0 then -182 else 148
		local tbX2 = if side < 0 then -148 else 182
		mkBox(tw, "TurnbackRoof", tbX1, 64, 34, tbX2, 67, 58, P.brickDeep)
		mkBox(tw, "TurnbackWallN", tbX1, 48, 32, tbX2, 66, 35, P.brickDeep)
		mkBox(tw, "TurnbackWallS", tbX1, 48, 57, tbX2, 66, 60, P.brickDeep)
		mkBox(tw, "TurnbackEnd", if side < 0 then -183 else 181, 48, 32, if side < 0 then -181 else 183, 66, 60, P.ink)

		-- East Station houses the Vault Freight Lift shortcut!
		if side > 0 then
			mkPart({
				name = "EastStationFreightLift",
				size = Vector3.new(7.0, 0.9, 7.0),
				cf = CFrame.new(114, 0.6, 46),
				color = P.brass,
				material = Enum.Material.Metal,
				tags = { "MillLift", "MovingPlatform", "ElectricReceiver" },
				attrs = { LowY = 0.6, HighY = 48.2, Powered = false },
				parent = tw,
			})
		end
	end

	-- NO. 1908 CRIMSON-AND-CREAM DOUBLE-DECKER TRAM (centered across Arch D X=-2, Z=50.5!)
	local tram = mkModel(l3, "TramCar_1908", { "TramCar", "MovingPlatform" }, { TrackZ = 50.5, MinX = -152, MaxX = 152, CruiseSpeed = 16, DwellSec = 4 })
	local tx, tz = -2, 50.5
	local railCrownY = 48.4
	local chassis = mkPart({ name = "Chassis", size = Vector3.new(36.0, 1.2, 9.4), cf = CFrame.new(tx, railCrownY + 1.4, tz), color = P.iron, material = Enum.Material.Metal, parent = tram })
	-- 4 flanged bogie wheel pairs sitting SQUARELY on rail crowns (radius 0.8 -> center Y = railCrownY + 0.8!)
	for _, wx in { -12.8, -8.8, 8.8, 12.8 } do
		for _, wz in { -2.35, 2.35 } do
			mkPart({
				name = "BogieWheel",
				size = Vector3.new(0.48, 1.6, 1.6),
				cf = CFrame.new(tx + wx, railCrownY + 0.8, tz + wz) * CFrame.Angles(0, math.pi * 0.5, 0),
				color = P.ironMid,
				material = Enum.Material.Metal,
				shape = Enum.PartType.Cylinder,
				parent = tram,
			})
		end
	end
	-- Lower crimson saloon + cream window belt + warm glowing interior tungsten!
	mkPart({ name = "LowerSaloonBase", size = Vector3.new(32.0, 3.0, 9.2), cf = CFrame.new(tx, 51.8, tz), color = P.red, material = Enum.Material.SmoothPlastic, parent = tram })
	mkPart({ name = "LowerCreamBelt", size = Vector3.new(32.2, 0.55, 9.45), cf = CFrame.new(tx, 53.3, tz), color = P.cream, material = Enum.Material.SmoothPlastic, parent = tram })
	-- Lower windows framed with crimson mullions
	for _, wz in { -4.45, 4.45 } do
		mkPart({ name = "LowerGlowGlass", size = Vector3.new(27.0, 3.2, 0.2), cf = CFrame.new(tx, 55.1, tz + wz), color = P.warmWindow, material = Enum.Material.Neon, transparency = 0.28, parent = tram })
		for px = -12, 12, 4 do
			mkPart({ name = "SaloonPillar", size = Vector3.new(0.65, 3.8, 0.52), cf = CFrame.new(tx + px, 55.2, tz + wz), color = P.cream, material = Enum.Material.SmoothPlastic, parent = tram })
		end
	end
	-- Upper deck floor & low crimson sideboards (open-sided upper sightseeing deck!)
	mkPart({ name = "UpperDeckFloor", size = Vector3.new(35.6, 0.75, 9.4), cf = CFrame.new(tx, 57.5, tz), color = P.woodDark, material = Enum.Material.WoodPlanks, parent = tram })
	for _, wz in { -4.45, 4.45 } do
		mkPart({ name = "UpperSideboard", size = Vector3.new(28.0, 2.2, 0.42), cf = CFrame.new(tx, 58.9, tz + wz), color = P.red, material = Enum.Material.SmoothPlastic, parent = tram })
		mkPart({ name = "UpperTrim", size = Vector3.new(28.2, 0.35, 0.58), cf = CFrame.new(tx, 60.1, tz + wz), color = P.gold, material = Enum.Material.Metal, parent = tram })
		for px = -12, 12, 6 do
			mkPart({ name = "CanopyPost", size = Vector3.new(0.35, 4.0, 0.35), cf = CFrame.new(tx + px, 61.8, tz + wz), color = P.brass, material = Enum.Material.Metal, parent = tram })
		end
	end
	-- Rear open spiral iron staircase linking Lower Platform -> Upper Deck!
	buildSmoothStair(tram, Vector3.new(tx - 17.0, 50.4, tz - 2.6), Vector3.new(tx - 14.5, 57.8, tz + 2.6), 2.4, P.ironMid, P.brass, false)
	-- Tram Numberboards, Warm Headlamp & Outer Climbable Canopy Roof (Y=64.6!) + Bow Collector touching Y=67.5 wire!
	mkPart({ name = "CanopyRoof", size = Vector3.new(30.0, 0.85, 9.6), cf = CFrame.new(tx, 64.15, tz), color = P.cream, material = Enum.Material.SmoothPlastic, tags = { "ParkourLedge" }, parent = tram })
	local headLamp = mkPart({ name = "Headlamp", size = Vector3.new(0.6, 1.8, 1.8), cf = CFrame.new(tx + 18.0, 52.0, tz), color = P.lampGlow, material = Enum.Material.Neon, shape = Enum.PartType.Cylinder, parent = tram })
	mkPointLight(headLamp, P.lampGlow, 2.2, 36, false)
	local nb = mkPart({ name = "Numberboard", size = Vector3.new(0.3, 1.4, 5.2), cf = CFrame.new(tx + 15.2, 63.0, tz), color = P.ink, parent = tram })
	mkSurfaceSign(nb, Enum.NormalId.Right, "NO. 1908 · DOMINION", nil, P.ink, P.gold, P.brass)
	mkCylBetween(tram, "BowCollectorL", Vector3.new(tx, 64.5, tz - 1.2), Vector3.new(tx - 1.2, 67.5, tz - 0.8), 0.2, P.brass, Enum.Material.Metal, false)
	mkCylBetween(tram, "BowCollectorR", Vector3.new(tx, 64.5, tz + 1.2), Vector3.new(tx - 1.2, 67.5, tz + 0.8), 0.2, P.brass, Enum.Material.Metal, false)
	mkCylBetween(tram, "BowBar", Vector3.new(tx - 1.2, 67.5, tz - 1.8), Vector3.new(tx - 1.2, 67.5, tz + 1.8), 0.24, P.copper, Enum.Material.Metal, false)
	tram.PrimaryPart = chassis

	-- 3 Rotating Brass/Iron Jib Grapple Cranes (exact blueprint coordinates!)
	buildGrappleCrane(l3, "GrappleCrane_SE_Belvedere", Vector3.new(28, 0, 134), Vector3.new(22, 38, 126))
	buildGrappleCrane(l3, "GrappleCrane_CanalCross", Vector3.new(-36, 48, 35), Vector3.new(-38, 60, 16))
	buildGrappleCrane(l3, "GrappleCrane_UpperGorge", Vector3.new(46, 36, -48), Vector3.new(18, 62, -24))

	-- Iron Suspension Footbridge linking Upper Grist Mill (-44) to Clocktower West Terrace (-18, Z=-68, Y=56)!
	local susp = mkModel(l3, "UpperMillSuspensionBridge")
	for _, bz in { -70.6, -65.4 } do
		mkCylBetween(susp, "Cable", Vector3.new(-44, 62, bz), Vector3.new(-18, 62, bz), 0.3, P.iron, Enum.Material.Metal, false)
	end
	mkBox(susp, "BridgeDeck", -44, 55.4, -70.6, -18, 56.2, -65.4, P.wood, Enum.Material.WoodPlanks, { "Wood", "ParkourLedge" })
	buildFenceRun(susp, Vector3.new(-44, 56.2, -70.4), Vector3.new(-18, 56.2, -70.4), 2.8)
	buildFenceRun(susp, Vector3.new(-44, 56.2, -65.6), Vector3.new(-18, 56.2, -65.6), 2.8)

	-- =========================================================================
	-- LAYER 4: GRAND SYMMETRICAL DOMINION EXCHANGE CLOCKTOWER (X=0, Z=-110, Y=38..159!)
	-- =========================================================================
	local ctX, ctZ = 0, -110
	local ctRaise = 14 -- Elevated shaft so clock faces & verdigris spire command the skyline above the Viaduct!
	-- Acropolis Stone Bastion
	mkBox(l4, "AcropolisBastion", -32, 0, -138, 32, 39.6, -82, P.greystoneDark)
	mkBox(l4, "AcropolisDeck", -32.6, 39.6, -138.6, 32.6, 40.4, -81.4, P.stone)
	-- Tier 1: Portico Base & Grand Hall (36x36, Y=40..68) with 4 symmetrical arch openings!
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			-- Solid corner buttress turrets with verdigris copper conical caps
			local bx, bz = ctX + sx * 15, ctZ + sz * 15
			mkBox(l4, "CornerButtress", bx - 4.5, 40, bz - 4.5, bx + 4.5, 72, bz + 4.5, P.buff)
			mkPart({ name = "TurretTrim", size = Vector3.new(9.8, 1.2, 9.8), cf = CFrame.new(bx, 72.4, bz), color = P.cream, parent = l4 })
			mkPart({ name = "TurretCap", size = Vector3.new(7.4, 7.0, 7.4), cf = CFrame.new(bx, 76.2, bz) * CFrame.Angles(0, math.rad(45), 0), color = P.copper, material = Enum.Material.CorrodedMetal, parent = l4 })
		end
	end
	mkBox(l4, "PorticoUpperCollar", -18, 56, -128, 18, 68, -92, P.buffWarm)
	mkBox(l4, "PorticoCornice", -19.2, 67.4, -129.2, 19.2, 69.2, -90.8, P.cream)
	-- Giant glowing brass Grand Pendulum inside the Portico Hall (visible through the arches!)
	mkCylBetween(l4, "PendulumRod", Vector3.new(ctX, 60, ctZ), Vector3.new(ctX, 45, ctZ), 0.7, P.brass, Enum.Material.Metal, false)
	local bob = mkPart({ name = "PendulumBob", size = Vector3.new(2.2, 7.2, 7.2), cf = CFrame.new(ctX, 44.5, ctZ) * CFrame.Angles(0, math.pi * 0.5, 0), color = P.gold, material = Enum.Material.Neon, shape = Enum.PartType.Cylinder, parent = l4 })
	mkPointLight(bob, P.gold, 1.8, 36, false)

	-- Tier 2: Main Banded Clock Shaft (26x26, Y=68..106) with red brick & buff sandstone banding!
	local shaftTopY = 92 + ctRaise
	mkBox(l4, "ClockShaft", -13, 68, -123, 13, shaftTopY, -97, P.buff)
	for _, bandY in { 72, 78, 84, 90, 96, 102 } do
		mkBox(l4, "ShaftBand", -13.35, bandY, -123.35, 13.35, bandY + 1.8, -96.65, P.brickDeep, Enum.Material.Brick)
		mkBox(l4, "StringCourse", -13.7, bandY + 1.8, -123.7, 13.7, bandY + 2.4, -96.3, P.cream)
	end
	for _, dir in { Vector3.new(0, 0, 1), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0) } do
		local wPos = Vector3.new(ctX, 80 + ctRaise * 0.5, ctZ) + dir * 13.4
		local wCF = CFrame.lookAt(wPos, wPos - dir) -- +Z strictly OUTWARD from wall!
		buildWindowBay(l4, wCF, 3.6, 16.0, true, P.cream, P.iron)
	end

	-- Tier 3: Illuminated Clock Chamber (28x28, Y=106..126) + Iron Observation Balcony (36x36 at Y=106!)
	mkBox(l4, "ObservationBalcony", -18, 91.2 + ctRaise, -128, 18, 92.4 + ctRaise, -92, P.stone, Enum.Material.Slate, { "ParkourLedge" })
	buildFenceRun(l4, Vector3.new(-17.8, 92.4 + ctRaise, -92.2), Vector3.new(17.8, 92.4 + ctRaise, -92.2), 3.0)
	buildFenceRun(l4, Vector3.new(-17.8, 92.4 + ctRaise, -127.8), Vector3.new(17.8, 92.4 + ctRaise, -127.8), 3.0)
	buildFenceRun(l4, Vector3.new(-17.8, 92.4 + ctRaise, -127.8), Vector3.new(-17.8, 92.4 + ctRaise, -92.2), 3.0)
	buildFenceRun(l4, Vector3.new(17.8, 92.4 + ctRaise, -127.8), Vector3.new(17.8, 92.4 + ctRaise, -92.2), 3.0)

	mkBox(l4, "ClockChamber", -14, 92.4 + ctRaise, -124, 14, 112 + ctRaise, -96, P.buffWarm)
	mkBox(l4, "ClockChamberCornice", -15.2, 111.4 + ctRaise, -125.2, 15.2, 113.0 + ctRaise, -94.8, P.cream)

	-- FOUR 16-stud illuminated opal-amber clock faces (N/S/E/W) set to 11:55 with rotating hand tags!
	for _, faceDef in {
		{ name = "South", dir = Vector3.new(0, 0, 1) },
		{ name = "North", dir = Vector3.new(0, 0, -1) },
		{ name = "East", dir = Vector3.new(1, 0, 0) },
		{ name = "West", dir = Vector3.new(-1, 0, 0) },
	} do
		local faceCenter = Vector3.new(ctX, 102.5 + ctRaise, ctZ) + faceDef.dir * 14.35
		-- +Z strictly OUTWARD along faceDef.dir!
		local faceCF = CFrame.lookAt(faceCenter, faceCenter - faceDef.dir)
		-- Brass bezel ring proud behind face
		mkPart({ name = "ClockBezel_" .. faceDef.name, size = Vector3.new(0.65, 17.6, 17.6), cf = faceCF * CFrame.Angles(0, math.pi * 0.5, 0), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = l4 })
		-- Glowing amber-opal clock dial
		local dial = mkPart({ name = "ClockFace_" .. faceDef.name, size = Vector3.new(0.4, 15.8, 15.8), cf = faceCF * CFrame.new(0, 0, 0.25) * CFrame.Angles(0, math.pi * 0.5, 0), color = P.clockGlow, material = Enum.Material.Neon, shape = Enum.PartType.Cylinder, parent = l4 })
		if faceDef.name == "South" then
			mkPointLight(dial, P.clockGlow, 1.8, 56, false)
		end
		-- 12 crisp radial tick marks proud of dial (+0.52)
		for hr = 0, 11 do
			local a = (hr / 12) * math.pi * 2
			mkPart({
				name = "Tick",
				size = Vector3.new(0.45, 1.5, 0.2),
				cf = faceCF * CFrame.new(math.sin(a) * 6.5, math.cos(a) * 6.5, 0.52) * CFrame.Angles(0, 0, -a),
				color = P.ink,
				canCollide = false,
				parent = l4,
			})
		end
		-- Articulated Hour Hand (pointing slightly before 12:00 = 11:55 -> -3 deg? Actually 11:55 hour = -2.5°, minute = -30°!)
		mkPart({
			name = "ClockHourHand_" .. faceDef.name,
			size = Vector3.new(0.55, 4.6, 0.26),
			cf = faceCF * CFrame.new(0, 0, 0.68) * CFrame.Angles(0, 0, math.rad(4)) * CFrame.new(0, 1.9, 0),
			color = P.ink,
			canCollide = false,
			tags = { "ClockHourHand" },
			attrs = { ClockFace = faceDef.name, Pivot = faceCenter + faceDef.dir * 0.68 },
			parent = l4,
		})
		mkPart({
			name = "ClockMinuteHand_" .. faceDef.name,
			size = Vector3.new(0.36, 6.4, 0.26),
			cf = faceCF * CFrame.new(0, 0, 0.88) * CFrame.Angles(0, 0, math.rad(30)) * CFrame.new(0, 2.7, 0),
			color = P.ink,
			canCollide = false,
			tags = { "ClockMinuteHand" },
			attrs = { ClockFace = faceDef.name, Pivot = faceCenter + faceDef.dir * 0.88 },
			parent = l4,
		})
	end

	-- Tier 4: Victorian Ironwork Belfry (20x20, Y=126..139) housing the Grand Carillon Bell!
	mkBox(l4, "BelfryFloor", -10.5, 112.8 + ctRaise, -120.5, 10.5, 113.8 + ctRaise, -99.5, P.iron, Enum.Material.Metal)
	for _, sx in { -9.2, 9.2 } do
		for _, sz in { -119.2, -100.8 } do
			mkPart({ name = "BelfryCol", size = Vector3.new(1.6, 11.2, 1.6), cf = CFrame.new(sx, 118.6 + ctRaise, sz), color = P.iron, material = Enum.Material.Metal, parent = l4 })
		end
	end
	mkBox(l4, "BelfryCornice", -10.8, 123.6 + ctRaise, -120.8, 10.8, 125.0 + ctRaise, -99.2, P.copper, Enum.Material.CorrodedMetal)
	-- Grand Oxidized Bronze Carillon Bell
	mkPart({ name = "CarillonBell", size = Vector3.new(6.8, 6.6, 6.8), cf = CFrame.new(ctX, 118.8 + ctRaise, ctZ), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = l4 })
	local bGlow = mkPart({ name = "BelfryLantern", size = Vector3.new(2.2, 2.2, 2.2), cf = CFrame.new(ctX, 115.6 + ctRaise, ctZ), color = P.lampGlow, material = Enum.Material.Neon, shape = Enum.PartType.Ball, parent = l4 })
	mkPointLight(bGlow, P.lampGlow, 1.8, 48, false)

	-- Tier 5: Verdigris Copper Octagonal Taper Spire & Maple-Leaf Finial reaching EXACTLY Y=159.0!
	for i = 0, 5 do
		local yBot = 125.0 + ctRaise + i * 2.5
		local r = 9.8 - i * 1.45
		mkPart({
			name = "SpireTier_" .. i,
			size = Vector3.new(r * 2, 2.7, r * 2),
			cf = CFrame.new(ctX, yBot + 1.25, ctZ) * CFrame.Angles(0, math.rad(i % 2 == 0 and 0 or 45), 0),
			color = if i % 2 == 0 then P.copper else P.copperDeep,
			material = Enum.Material.CorrodedMetal,
			parent = l4,
		})
	end
	mkCylBetween(l4, "SpireNeedle", Vector3.new(ctX, 139.8 + ctRaise, ctZ), Vector3.new(ctX, 145.0 + ctRaise, ctZ), 0.72, P.gold, Enum.Material.Metal, false)
	mkPart({ name = "FinialOrb", size = Vector3.new(1.8, 1.8, 1.8), cf = CFrame.new(ctX, 142.2 + ctRaise, ctZ), color = P.gold, material = Enum.Material.Neon, shape = Enum.PartType.Ball, parent = l4 })
	mkPart({ name = "MapleWindVane", size = Vector3.new(3.8, 1.2, 0.28), cf = CFrame.new(ctX + 1.2, 144.6 + ctRaise, ctZ), color = P.gold, material = Enum.Material.Metal, parent = l4 })

	-- =========================================================================
	-- SPAWN BELVEDERE (-6, 32.5, +154) LOOKING -Z + FRACTURED RIFT + PORTAL ARCH
	-- =========================================================================
	-- Solid cobblestone viewing deck supported by stone piers dropping to Y=-12 (ZERO floating!)
	mkBox(spawnFolder, "BelvedereDeck", -18, 29.6, 140, 18, 32.0, 166, P.greystoneDark, Enum.Material.Cobblestone)
	mkBox(spawnFolder, "BelvedereTile", -17.6, 31.8, 140.4, 17.6, 32.15, 165.6, P.cobble, Enum.Material.Cobblestone)
	for _, px in { -15.5, 15.5 } do
		mkBox(spawnFolder, "BelvederePier", px - 2.2, -12, 141.5, px + 2.2, 29.6, 164.5, P.greystoneDark, Enum.Material.Slate)
	end
	-- Low riveted iron balustrade along Z=140.5 (top Y=35.0 so player eye at 36.5 sees ENTIRE valley unobstructed!)
	buildFenceRun(spawnFolder, Vector3.new(-17.4, 32.1, 140.6), Vector3.new(17.4, 32.1, 140.6), 2.9)
	buildFenceRun(spawnFolder, Vector3.new(17.4, 32.1, 140.6), Vector3.new(17.4, 32.1, 164.8), 2.9)
	buildFenceRun(spawnFolder, Vector3.new(-17.4, 32.1, 150.2), Vector3.new(-17.4, 32.1, 164.8), 2.9)

	-- SpawnLocation squarely at (-6, 32.5, 154) facing North (-Z)!
	local spLoc = Instance.new("SpawnLocation")
	spLoc.Name = "QuarterSpawn"
	spLoc.Size = Vector3.new(6, 0.5, 6)
	spLoc.CFrame = CFrame.new(-6, 32.5, 154)
	spLoc.Anchored = true
	spLoc.Neutral = true
	spLoc.Transparency = 1
	spLoc.CanCollide = false
	spLoc.Parent = spawnFolder

	-- Atmospheric Fractured Temporal Rift ("Crack in Time") at (+10, 36, +144) — clear of center sightline!
	local riftCenter = Vector3.new(10, 36.4, 144)
	local crackModel = mkModel(spawnFolder, "CrackInTime_Belvedere", { "SafeCrack", "SafeCrackZone", "ChronoGoldKey" })
	-- Invisible SafeCrack / SafeCrackZone trigger volume at exact (+10, 36, +144)
	local riftTrigger = mkPart({
		name = "TimeCrackTrigger",
		size = Vector3.new(3.6, 8.0, 3.6),
		cf = CFrame.new(10, 36, 144),
		color = P.sparAmber,
		transparency = 1,
		canCollide = false,
		canQuery = true,
		castShadow = false,
		tags = { "SafeCrack", "SafeCrackZone", "ChronoGoldKey" },
		attrs = { Radius = 7.0, SafeCrackId = "BelvedereCrack" },
		parent = crackModel,
	})
	-- Low dark-slate stone plinth grounding the rift on the Belvedere cobble deck
	mkPart({
		name = "RiftPlinth",
		size = Vector3.new(3.0, 0.85, 3.0),
		cf = CFrame.new(10, 32.55, 144),
		color = P.slateDark,
		material = Enum.Material.Slate,
		parent = crackModel,
	})
	-- Slender vertical jagged amber-violet crystalline rift (3 angled thin Neon shard blades, Transparency = 0.15)
	mkPart({
		name = "RiftShardPrimary",
		size = Vector3.new(1.15, 8.0, 0.22),
		cf = CFrame.new(riftCenter) * CFrame.Angles(math.rad(3), math.rad(-18), math.rad(5)),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		transparency = 0.15,
		canCollide = false,
		castShadow = false,
		parent = crackModel,
	})
	mkPart({
		name = "RiftShardSecondary",
		size = Vector3.new(0.76, 7.2, 0.20),
		cf = CFrame.new(riftCenter + Vector3.new(0.18, -0.15, 0.08)) * CFrame.Angles(math.rad(-4), math.rad(-8), math.rad(-9)),
		color = P.sparViolet,
		material = Enum.Material.Neon,
		transparency = 0.15,
		canCollide = false,
		castShadow = false,
		parent = crackModel,
	})
	mkPart({
		name = "RiftShardSliver",
		size = Vector3.new(0.52, 6.2, 0.16),
		cf = CFrame.new(riftCenter + Vector3.new(-0.22, 0.35, -0.06)) * CFrame.Angles(math.rad(6), math.rad(14), math.rad(13)),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		transparency = 0.15,
		canCollide = false,
		castShadow = false,
		parent = crackModel,
	})
	-- 5 small floating dark-slate fractured stone shards hovering around the rift
	for _, sd in {
		{ off = Vector3.new(-1.35, 1.9, 0.45), size = Vector3.new(0.45, 0.95, 0.38), rot = Vector3.new(22, 35, -18) },
		{ off = Vector3.new(1.25, 2.35, -0.55), size = Vector3.new(0.38, 0.82, 0.34), rot = Vector3.new(-16, -42, 24) },
		{ off = Vector3.new(-1.45, -1.35, -0.4), size = Vector3.new(0.52, 0.72, 0.42), rot = Vector3.new(14, -20, 32) },
		{ off = Vector3.new(1.4, -0.75, 0.65), size = Vector3.new(0.42, 0.88, 0.32), rot = Vector3.new(-28, 18, -14) },
		{ off = Vector3.new(0.15, -2.55, 1.15), size = Vector3.new(0.48, 0.62, 0.44), rot = Vector3.new(12, 54, -26) },
	} do
		mkPart({
			name = "RiftStoneShard",
			size = sd.size,
			cf = CFrame.new(riftCenter + sd.off) * CFrame.Angles(math.rad(sd.rot.X), math.rad(sd.rot.Y), math.rad(sd.rot.Z)),
			color = P.slateDark,
			material = Enum.Material.Slate,
			canCollide = false,
			castShadow = false,
			parent = crackModel,
		})
	end
	-- Soft translucent golden aura ring framing the rift (Transparency = 0.72)
	mkPart({
		name = "RiftAuraRing",
		size = Vector3.new(0.14, 5.4, 5.4),
		cf = CFrame.new(riftCenter) * CFrame.Angles(0, math.rad(72), 0),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		transparency = 0.72,
		canCollide = false,
		castShadow = false,
		parent = crackModel,
	})
	mkPointLight(riftTrigger, P.sparAmber, 1.35, 20, false)

	-- Royal Exhibition Pavilion Portal Archway at (+14, 32, +148) (links to Labs 1-5 at X=520, Y=100, Z=50!)
	local arch = mkModel(spawnFolder, "ExhibitionPavilionArch")
	mkBox(arch, "ArchPillarN", 13.0, 32.0, 143.0, 15.2, 42.5, 145.0, P.gold, Enum.Material.Metal)
	mkBox(arch, "ArchPillarS", 13.0, 32.0, 151.0, 15.2, 42.5, 153.0, P.gold, Enum.Material.Metal)
	local archHeader = mkBox(arch, "ArchHeader", 12.8, 42.0, 142.8, 15.4, 44.8, 153.2, P.copper)
	mkSurfaceSign(archHeader, Enum.NormalId.Left, "EXHIBITION PAVILION", "LABS 1–5 · PRESS E", P.ink, P.gold, P.copper)
	local portalPane = mkPart({
		name = "PortalSheet",
		size = Vector3.new(0.45, 9.6, 6.2),
		cf = CFrame.new(14.1, 36.9, 148),
		color = P.clockGlow,
		material = Enum.Material.Neon,
		transparency = 0.45,
		canCollide = false,
		tags = { "LabPortal" },
		attrs = { PortalTarget = "LabHub", TargetPos = Vector3.new(520, 102, 50) },
		parent = arch,
	})
	mkPointLight(portalPane, P.clockGlow, 1.8, 22, false)

	-- Curved Belvedere Citizen Descent Ramp sweeping gently down to West Quay (-12, 32, 144 -> -28, 0, 78)
	buildCurvedRoad(spawnFolder, "BelvedereDescentRamp", {
		Vector3.new(-15, 32.0, 146),
		Vector3.new(-22, 24.5, 132),
		Vector3.new(-29, 16.0, 115),
		Vector3.new(-32, 7.5, 96),
		Vector3.new(-32, 0.1, 78),
	}, 9.5, -12, P.cobbleAlt, P.cream)
	-- Fluttering crimson 1924 strike banner along descent ramp
	buildPosterBoard(spawnFolder, CFrame.new(-21.5, 29.0, 138) * CFrame.Angles(0, math.rad(35), 0), 5.4, 3.2, "LOCKOUT · 1924", "CHUTE-ROYALE · 16:55", P.redDark, P.creamLight, P.gold)

	-- =========================================================================
	-- 24+ PAINTERLY AUTUMN SUGAR MAPLE TREES & NORTHERN PINES (FRAMING VISTAS!)
	-- =========================================================================
	local mapleSpots = {
		-- Framing Spawn Belvedere far outer LEFT & RIGHT only (never within X in [-24, 24], Z in [136, 172]!)
		{ Vector3.new(-42, 0, 146), 1.05, 0 },
		{ Vector3.new(44, 0, 146), 0.95, 2 },
		-- West Quay & Ramp autumn canopy
		{ Vector3.new(-36, 0, 134), 1.1, 1 },
		{ Vector3.new(-42, 0, 110), 0.95, 0 },
		{ Vector3.new(-41, 0, 90), 1.0, 3 },
		{ Vector3.new(-43, 0, 62), 0.95, 1 },
		{ Vector3.new(-38, 8, 12), 1.05, 2 },
		{ Vector3.new(-44, 16, -24), 1.15, 0 },
		-- East Quay & Montreal Plexes
		{ Vector3.new(36, 0, 132), 1.0, 2 },
		{ Vector3.new(47, 0, 120), 1.1, 0 },
		{ Vector3.new(48, 0, 98), 0.95, 3 },
		{ Vector3.new(49, 0, 74), 1.0, 1 },
		{ Vector3.new(46, 0, 58), 0.9, 2 },
		{ Vector3.new(38, 2, 18), 0.95, 0 },
		{ Vector3.new(58, 16, -12), 1.1, 3 },
		-- Dominion Terrace & Acropolis flanks framing Clocktower!
		{ Vector3.new(-33, 36.2, -56), 1.15, 0 },
		{ Vector3.new(-28, 36.2, -74), 1.05, 2 },
		{ Vector3.new(34, 36.2, -56), 1.2, 1 },
		{ Vector3.new(28, 36.2, -76), 1.0, 3 },
		-- Waterfall cliffs & headwaters autumn blaze!
		{ Vector3.new(-106, 73, -92), 1.3, 0 },
		{ Vector3.new(-62, 73, -96), 1.15, 2 },
		{ Vector3.new(-106, 41, -72), 1.15, 1 },
		{ Vector3.new(-98, 41, -56), 1.05, 3 },
		{ Vector3.new(-98, 17, -34), 1.1, 0 },
		{ Vector3.new(112, 16, -54), 1.15, 2 },
	}
	for i, sp in mapleSpots do
		buildMapleTree(envFolder, sp[1], sp[2], sp[3], 1924 + i * 37)
	end
	for i, pp in {
		Vector3.new(-110, 73, -102), Vector3.new(-96, 73, -108), Vector3.new(-68, 73, -106),
		Vector3.new(-126, 62, -96), Vector3.new(124, 36, -68), Vector3.new(136, 36, -82),
		Vector3.new(-42, 40, -126), Vector3.new(42, 40, -126),
	} do
		buildPineTree(envFolder, pp, 1.2 + (i % 3) * 0.25, 4000 + i * 19)
	end

	print("[BuildQuarter] St. Laurent Lock Quarter (5 layers, Zero-Void, Zero-Clipping) built cleanly.")
	return root
end

return BuildQuarter
