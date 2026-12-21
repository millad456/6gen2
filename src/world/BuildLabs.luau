--!strict
-- BuildLabs.luau
-- Builds the sunlit Victorian glass-and-iron "Royal Exhibition Pavilion" (Y = +100.0,
-- X in [396, 664], Z in [-74, 286]) housing the Central Rotunda Hub and all 5 MVP Sandbox Labs:
--   Lab 1: Optics & Heliograph Lab
--   Lab 2: Chemistry & Destruction Lab
--   Lab 3: Parkour & Verticality Lab (spiral gauntlet 01-08, Y=100..188)
--   Lab 4: Flowing Water, Locks & Cascading Mills Lab
--   Lab 5: Armory & City Museum (weapons, devices, 4 enemy rigs, 4 architectural 1:10 dioramas)

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local BuildLabs = {}

-- Exact Northern Paint palette mirror from src/client/World/Paint.luau
local P = {
	buff = Color3.fromRGB(196, 164, 112),
	buffWarm = Color3.fromRGB(208, 176, 122),
	greystone = Color3.fromRGB(148, 144, 146),
	greystoneDark = Color3.fromRGB(118, 114, 126),
	stone = Color3.fromRGB(172, 176, 184),
	cream = Color3.fromRGB(230, 222, 196),
	creamMarble = Color3.fromRGB(236, 230, 214),
	slateMarble = Color3.fromRGB(96, 104, 126),
	slateDark = Color3.fromRGB(76, 84, 108),
	brick = Color3.fromRGB(176, 112, 104),
	brickDeep = Color3.fromRGB(144, 90, 92),
	copper = Color3.fromRGB(112, 160, 140),
	copperDeep = Color3.fromRGB(78, 124, 114),
	iron = Color3.fromRGB(48, 50, 62),
	ironMid = Color3.fromRGB(88, 86, 102),
	red = Color3.fromRGB(188, 58, 54),
	redDark = Color3.fromRGB(132, 42, 44),
	green = Color3.fromRGB(58, 96, 78),
	oxblood = Color3.fromRGB(118, 52, 52),
	wood = Color3.fromRGB(152, 110, 84),
	woodDark = Color3.fromRGB(102, 70, 52),
	woodLight = Color3.fromRGB(180, 138, 98),
	walnut = Color3.fromRGB(88, 56, 42),
	gold = Color3.fromRGB(236, 194, 100),
	brass = Color3.fromRGB(200, 155, 62),
	velvet = Color3.fromRGB(112, 34, 48),
	glass = Color3.fromRGB(198, 222, 232),
	water = Color3.fromRGB(38, 92, 106),
	falls = Color3.fromRGB(154, 188, 198),
	lampGlow = Color3.fromRGB(255, 206, 124),
	crystalGlow = Color3.fromRGB(168, 238, 255),
	sparAmber = Color3.fromRGB(255, 174, 48),
	sparViolet = Color3.fromRGB(154, 84, 250),
	burlap = Color3.fromRGB(182, 156, 114),
	whitewash = Color3.fromRGB(228, 222, 204),
	ink = Color3.fromRGB(26, 20, 38),
}

local FLOOR_Y = 100.0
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
	castShadow: boolean?,
	shape: Enum.PartType?,
	reflectance: number?,
	tags: { string }?,
	attrs: { [string]: any }?,
	parent: Instance,
}

local function mkPart(o: PartOpts): Part
	local p = Instance.new("Part")
	p.Name = o.name or "Part"
	p.Size = o.size
	p.CFrame = o.cf
	p.Color = o.color
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Transparency = o.transparency or 0
	p.Anchored = true
	p.CanCollide = if o.canCollide ~= nil then o.canCollide else true
	p.CanQuery = if o.canCollide ~= nil then o.canCollide else true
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
	transparency: number?,
	canCollide: boolean?,
	tags: { string }?,
	attrs: { [string]: any }?
): Part
	return mkPart({
		name = name,
		size = Vector3.new(math.max(0.05, math.abs(x2 - x1)), math.max(0.05, math.abs(y2 - y1)), math.max(0.05, math.abs(z2 - z1))),
		cf = CFrame.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5),
		color = color,
		material = material,
		transparency = transparency,
		canCollide = canCollide,
		tags = tags,
		attrs = attrs,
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

local function mkCylBetween(parent: Instance, name: string, p1: Vector3, p2: Vector3, dia: number, color: Color3, mat: Enum.Material?, cc: boolean?)
	local len = math.max(0.05, (p2 - p1).Magnitude)
	local mid = (p1 + p2) * 0.5
	return mkPart({
		name = name,
		size = Vector3.new(len, dia, dia),
		cf = CFrame.lookAt(mid, p2) * CFrame.Angles(0, math.pi * 0.5, 0),
		color = color,
		material = mat,
		shape = Enum.PartType.Cylinder,
		canCollide = cc,
		parent = parent,
	})
end

local function mkBeamBetween(parent: Instance, name: string, p1: Vector3, p2: Vector3, w: number, h: number, color: Color3, mat: Enum.Material?, cc: boolean?)
	local len = math.max(0.05, (p2 - p1).Magnitude)
	local mid = (p1 + p2) * 0.5
	return mkPart({
		name = name,
		size = Vector3.new(w, h, len),
		cf = CFrame.lookAt(mid, p2),
		color = color,
		material = mat,
		canCollide = cc,
		parent = parent,
	})
end

local function mkLight(parent: Instance, color: Color3, brightness: number, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
	return l
end

local function mkPlacard(parent: Instance, cf: CFrame, w: number, h: number, title: string, subtitle: string?, accent: Color3?)
	local p = mkPart({
		name = "Placard",
		size = Vector3.new(w, h, 0.28),
		cf = cf,
		color = P.ink,
		canCollide = false,
		parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- +Z outward so unrotated placards face approaching South players!
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.LightInfluence = 0.25
	gui.Parent = p

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = P.ink
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent or P.brass
	stroke.Thickness = 4
	stroke.Parent = frame

	local tl = Instance.new("TextLabel")
	tl.Size = if subtitle then UDim2.fromScale(0.92, 0.54) else UDim2.fromScale(0.92, 0.82)
	tl.Position = if subtitle then UDim2.fromScale(0.04, 0.08) else UDim2.fromScale(0.04, 0.09)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.Antique
	tl.Text = title
	tl.TextColor3 = P.gold
	tl.TextScaled = true
	tl.TextWrapped = true
	tl.Parent = frame

	if subtitle then
		local sl = Instance.new("TextLabel")
		sl.Size = UDim2.fromScale(0.9, 0.28)
		sl.Position = UDim2.fromScale(0.05, 0.64)
		sl.BackgroundTransparency = 1
		sl.Font = Enum.Font.SourceSansBold
		sl.Text = subtitle
		sl.TextColor3 = P.cream
		sl.TextScaled = true
		sl.TextWrapped = true
		sl.Parent = frame
	end
	return p
end

-- Build a sunlit Crystal Palace glass-and-iron hall shell (solid marble floor, wainscoting walls, glass roof!)
local function buildConservatoryShell(parent: Instance, x1: number, z1: number, x2: number, z2: number, ceilY: number, title: string, skipWalls: { [string]: boolean }?)
	local skip = skipWalls or {}
	-- Thick solid marble slab below FLOOR_Y=100 (zero void!)
	mkBox(parent, "MarbleFloor", x1, FLOOR_Y - 3.0, z1, x2, FLOOR_Y, z2, P.creamMarble)
	-- Checkerboard slate border inlaid +0.06? Better: inset perimeter border strip proud +0.08 cleanly around edges!
	mkBox(parent, "TrimBorderN", x1 + 1, FLOOR_Y, z1 + 1, x2 - 1, FLOOR_Y + 0.08, z1 + 2.4, P.slateMarble)
	mkBox(parent, "TrimBorderS", x1 + 1, FLOOR_Y, z2 - 2.4, x2 - 1, FLOOR_Y + 0.08, z2 - 1, P.slateMarble)
	mkBox(parent, "TrimBorderW", x1 + 1, FLOOR_Y, z1 + 2.4, x1 + 2.4, FLOOR_Y + 0.08, z2 - 2.4, P.slateMarble)
	mkBox(parent, "TrimBorderE", x2 - 2.4, FLOOR_Y, z1 + 2.4, x2 - 1, FLOOR_Y + 0.08, z2 - 2.4, P.slateMarble)

	local wThick = 1.6
	local dadoH = 8.0
	local wallTop = ceilY - 4.0

	-- Helper for each cardinal wall with optional center doorway opening
	local function addWall(side: string, ax1: number, az1: number, ax2: number, az2: number)
		local doorOpen = skip[side] == true
		if not doorOpen then
			mkBox(parent, "Dado_" .. side, ax1, FLOOR_Y, az1, ax2, FLOOR_Y + dadoH, az2, P.greystone)
			mkBox(parent, "Glass_" .. side, ax1, FLOOR_Y + dadoH, az1, ax2, wallTop, az2, P.glass, Enum.Material.Glass, 0.72, true, { "Glass" })
		else
			-- Split wall left & right leaving clean 14x13 portal opening centered!
			if side == "N" or side == "S" then
				local midX = (ax1 + ax2) * 0.5
				mkBox(parent, "DadoL_" .. side, ax1, FLOOR_Y, az1, midX - 7, FLOOR_Y + dadoH, az2, P.greystone)
				mkBox(parent, "DadoR_" .. side, midX + 7, FLOOR_Y, az1, ax2, FLOOR_Y + dadoH, az2, P.greystone)
				mkBox(parent, "GlassL_" .. side, ax1, FLOOR_Y + dadoH, az1, midX - 7, wallTop, az2, P.glass, Enum.Material.Glass, 0.72, true)
				mkBox(parent, "GlassR_" .. side, midX + 7, FLOOR_Y + dadoH, az1, ax2, wallTop, az2, P.glass, Enum.Material.Glass, 0.72, true)
				mkBox(parent, "Header_" .. side, midX - 7, FLOOR_Y + 13, az1, midX + 7, wallTop, az2, P.cream)
			else
				local midZ = (az1 + az2) * 0.5
				mkBox(parent, "DadoL_" .. side, ax1, FLOOR_Y, az1, ax2, FLOOR_Y + dadoH, midZ - 7, P.greystone)
				mkBox(parent, "DadoR_" .. side, ax1, FLOOR_Y, midZ + 7, ax2, FLOOR_Y + dadoH, az2, P.greystone)
				mkBox(parent, "GlassL_" .. side, ax1, FLOOR_Y + dadoH, az1, ax2, wallTop, midZ - 7, P.glass, Enum.Material.Glass, 0.72, true)
				mkBox(parent, "GlassR_" .. side, ax1, FLOOR_Y + dadoH, midZ + 7, ax2, wallTop, az2, P.glass, Enum.Material.Glass, 0.72, true)
				mkBox(parent, "Header_" .. side, ax1, FLOOR_Y + 13, midZ - 7, ax2, wallTop, midZ + 7, P.cream)
			end
		end
	end
	addWall("N", x1, z1, x2, z1 + wThick)
	addWall("S", x1, z2 - wThick, x2, z2)
	addWall("W", x1, z1 + wThick, x1 + wThick, z2 - wThick)
	addWall("E", x2 - wThick, z1 + wThick, x2, z2 - wThick)

	-- Iron corner pilasters & cornice ring
	for _, cx in { x1 + 0.8, x2 - 0.8 } do
		for _, cz in { z1 + 0.8, z2 - 0.8 } do
			mkBox(parent, "CornerIron", cx - 1.1, FLOOR_Y, cz - 1.1, cx + 1.1, ceilY, cz + 1.1, P.copperDeep, Enum.Material.Metal)
		end
	end
	mkBox(parent, "CorniceN", x1 - 0.5, wallTop, z1 - 0.5, x2 + 0.5, ceilY, z1 + 2.0, P.iron, Enum.Material.Metal)
	mkBox(parent, "CorniceS", x1 - 0.5, wallTop, z2 - 2.0, x2 + 0.5, ceilY, z2 + 0.5, P.iron, Enum.Material.Metal)
	mkBox(parent, "CorniceW", x1 - 0.5, wallTop, z1 + 2.0, x1 + 2.0, ceilY, z2 - 2.0, P.iron, Enum.Material.Metal)
	mkBox(parent, "CorniceE", x2 - 2.0, wallTop, z1 + 2.0, x2 + 0.5, ceilY, z2 - 2.0, P.iron, Enum.Material.Metal)

	-- Sunlit Vaulted Glass Skylight Roof (with iron rib trusses)
	mkBox(parent, "GlassRoof", x1, ceilY - 0.6, z1, x2, ceilY + 0.4, z2, P.glass, Enum.Material.Glass, 0.78, true)
	local midX = (x1 + x2) * 0.5
	local midZ = (z1 + z2) * 0.5
	for rz = z1 + 14, z2 - 14, 18 do
		mkBox(parent, "RoofRib", x1 + 1, ceilY - 1.8, rz - 0.45, x2 - 1, ceilY - 0.6, rz + 0.45, P.iron, Enum.Material.Metal)
	end
	-- Warm overhead conservatory chandelier pendant
	local glow = mkPart({ name = "CeilingLamp", size = Vector3.new(3.6, 1.4, 3.6), cf = CFrame.new(midX, ceilY - 3.6, midZ), color = P.lampGlow, material = Enum.Material.Neon, canCollide = false, parent = parent })
	mkLight(glow, P.lampGlow, 2.2, 68)
	-- Interior banner sign mounted clearly on North cornice (facing South +Z into hall!)
	mkPlacard(parent, CFrame.new(midX, FLOOR_Y + 18.0, z1 + 2.2), 22, 4.2, title, "ROYAL EXHIBITION PAVILION · 1924", P.copper)
end

-- Build a connecting glass conservatory gallery walkway between two world points (solid deck, zero void!)
local function buildGlassGallery(parent: Instance, p1: Vector3, p2: Vector3, width: number, labelText: string?)
	local seg = p2 - p1
	local len = math.max(1, seg.Magnitude)
	local mid = (p1 + p2) * 0.5
	local cf = CFrame.lookAt(mid, p2)
	local m = mkModel(parent, "GlassGallery")
	mkPart({ name = "WalkFloor", size = Vector3.new(width, 2.4, len + 8), cf = cf * CFrame.new(0, -1.2, 0), color = P.creamMarble, parent = m })
	mkPart({ name = "RoofCap", size = Vector3.new(width + 0.8, 0.8, len + 8), cf = cf * CFrame.new(0, 13.8, 0), color = P.glass, material = Enum.Material.Glass, transparency = 0.72, parent = m })
	for _, s in { -1, 1 } do
		mkPart({ name = "RailWall", size = Vector3.new(0.8, 3.2, len + 8), cf = cf * CFrame.new(s * (width * 0.5 - 0.4), 1.6, 0), color = P.copperDeep, parent = m })
		mkPart({ name = "SideGlass", size = Vector3.new(0.4, 10.2, len + 8), cf = cf * CFrame.new(s * (width * 0.5 - 0.4), 8.3, 0), color = P.glass, material = Enum.Material.Glass, transparency = 0.75, parent = m })
	end
	if labelText then
		mkPlacard(m, cf * CFrame.new(0, 12.2, 0), 10, 2.6, labelText, nil, P.brass)
	end
end

-- Smooth ramp helper for Lab 3 & drop chute
local function buildSmoothRamp(parent: Instance, pLo: Vector3, pHi: Vector3, width: number, color: Color3)
	local mid = (pLo + pHi) * 0.5
	local len = math.max(0.5, (pHi - pLo).Magnitude)
	mkPart({
		name = "SmoothRamp",
		size = Vector3.new(width, 1.2, len + 0.8),
		cf = CFrame.lookAt(mid, pHi) * CFrame.new(0, -0.6, 0),
		color = color,
		tags = { "ParkourLedge" },
		parent = parent,
	})
end

function BuildLabs.build(): Folder
	local old = Workspace:FindFirstChild("RoyalExhibitionPavilion")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "RoyalExhibitionPavilion"
	root.Parent = Workspace

	local hub = mkFolder(root, "CentralRotundaHub")
	local lab1 = mkFolder(root, "Lab1_OpticsAndHeliograph")
	local lab2 = mkFolder(root, "Lab2_ChemistryAndDestruction")
	local lab3 = mkFolder(root, "Lab3_ParkourAndVerticality")
	local lab4 = mkFolder(root, "Lab4_WaterLocksAndMills")
	local lab5 = mkFolder(root, "Lab5_ArmoryAndCityMuseum")

	-- =========================================================================
	-- CENTRAL ROTUNDA HUB (X=484..556, Z=14..86, Floor=100, Dome=144)
	-- =========================================================================
	buildConservatoryShell(hub, 484, 14, 556, 86, 134, "ROYAL EXHIBITION ROTUNDA", { N = true, S = true, E = true, W = true })
	-- Grand compass rose inlaid brass ring on marble floor
	mkPart({ name = "CompassBase", size = Vector3.new(0.18, 22, 22), cf = CFrame.new(520, FLOOR_Y + 0.09, 50) * CFrame.Angles(0, 0, math.pi * 0.5), color = P.slateMarble, shape = Enum.PartType.Cylinder, parent = hub })
	mkPart({ name = "CompassBrass", size = Vector3.new(0.24, 18, 18), cf = CFrame.new(520, FLOOR_Y + 0.12, 50) * CFrame.Angles(0, 0, math.pi * 0.5), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = hub })
	-- Raised verdigris dome cupola crown peaking Y=144
	mkPart({ name = "RotundaDome", size = Vector3.new(44, 18, 44), cf = CFrame.new(520, 135, 50), color = P.copper, transparency = 0.25, shape = Enum.PartType.Ball, parent = hub })
	-- Return Golden Archway Portal straight back to Spawn Belvedere (-6, 33, +154)!
	mkBox(hub, "ReturnArchL", 515.5, FLOOR_Y, 17, 517, FLOOR_Y + 11, 18.8, P.gold, Enum.Material.Metal)
	mkBox(hub, "ReturnArchR", 523, FLOOR_Y, 17, 524.5, FLOOR_Y + 11, 18.8, P.gold, Enum.Material.Metal)
	mkPlacard(hub, CFrame.new(520, FLOOR_Y + 12.6, 18.0), 11, 2.8, "RETURN TO QUARTER", "SPAWN BELVEDERE", P.gold)
	local retPane = mkPart({
		name = "ReturnPortalSheet",
		size = Vector3.new(5.8, 10.2, 0.45),
		cf = CFrame.new(520, FLOOR_Y + 5.2, 17.9),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		transparency = 0.42,
		canCollide = false,
		tags = { "LabPortal" },
		attrs = { PortalTarget = "Spawn", TargetPos = Vector3.new(-6, 34, 154) },
		parent = hub,
	})
	mkLight(retPane, P.sparAmber, 1.8, 24)

	-- Connecting Glass Conservatory Galleries (zero gaps between Hub & all 5 Labs!)
	buildGlassGallery(hub, Vector3.new(492, FLOOR_Y, 22), Vector3.new(470, FLOOR_Y, 0), 11, "LAB 1 · OPTICS")
	buildGlassGallery(hub, Vector3.new(548, FLOOR_Y, 22), Vector3.new(572, FLOOR_Y, 4), 11, "LAB 2 · CHEMISTRY")
	buildGlassGallery(hub, Vector3.new(492, FLOOR_Y, 78), Vector3.new(476, FLOOR_Y, 102), 11, "LAB 3 · PARKOUR")
	buildGlassGallery(hub, Vector3.new(548, FLOOR_Y, 78), Vector3.new(564, FLOOR_Y, 102), 11, "LAB 4 · WATER")
	buildGlassGallery(hub, Vector3.new(520, FLOOR_Y, 86), Vector3.new(520, FLOOR_Y, 204), 18, "LAB 5 · ARMORY & MUSEUM")

	-- =========================================================================
	-- LAB 1: OPTICS & HELIOGRAPH LAB (X=396..480, Z=-74..10, Ceil=130)
	-- =========================================================================
	buildConservatoryShell(lab1, 396, -74, 480, 10, 130, "LAB 1 · OPTICS & HELIOGRAPH", { S = true, E = true })
	-- Roof Oculus Heliostat Emitter (primary sunlight beam!)
	local emitter = mkPart({
		name = "HeliostatEmitter",
		size = Vector3.new(3.6, 3.6, 3.6),
		cf = CFrame.new(438, 125.0, -60),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		tags = { "ElectricSource", "ChronoGoldKey" },
		attrs = { BeamDir = Vector3.new(0, -0.35, 0.94), Intensity = 1.4 },
		parent = lab1,
	})
	mkLight(emitter, P.sparAmber, 2.5, 52)
	-- Station A: 3 Flat Rotatable Mirrors + 1 Concave + 1 Convex Curved Mirror
	for i, mp in {
		{ x = 408, z = -48, kind = "Flat", fl = 0, label = "FLAT MIRROR 1" },
		{ x = 418, z = -34, kind = "Flat", fl = 0, label = "FLAT MIRROR 2" },
		{ x = 428, z = -22, kind = "Flat", fl = 0, label = "FLAT MIRROR 3" },
		{ x = 408, z = -24, kind = "Concave", fl = 16, label = "CONCAVE FOCUS" },
		{ x = 428, z = -46, kind = "Convex", fl = -14, label = "CONVEX SPREAD" },
	} do
		mkBox(lab1, "MirrorPedestal_" .. i, mp.x - 1.6, FLOOR_Y, mp.z - 1.6, mp.x + 1.6, FLOOR_Y + 4.0, mp.z + 1.6, P.walnut)
		local mTag = if mp.kind == "Flat" then "FlatMirror" else "CurvedMirror"
		mkPart({
			name = "Mirror_" .. mp.kind .. "_" .. i,
			size = Vector3.new(5.2, 6.2, 0.45),
			cf = CFrame.new(mp.x, FLOOR_Y + 7.2, mp.z) * CFrame.Angles(0, math.rad((i - 2) * 28), 0),
			color = if mp.kind == "Flat" then P.creamMarble else P.crystalGlow,
			material = Enum.Material.Glass,
			reflectance = 0.85,
			tags = { "OpticsMirror", mTag, "Metal" },
			attrs = { MirrorCurve = mp.kind, FocalLength = mp.fl, Reflectivity = 0.92, Rotatable = true },
			parent = lab1,
		})
	end
	mkPlacard(lab1, CFrame.new(418, FLOOR_Y + 12.2, -56), 14, 2.6, "STATION A · MIRRORS", "3 FLAT · CONCAVE · CONVEX")

	-- Station B: Convex Ignition Lens (+Wood target) & Concave Spreading Lens
	mkBox(lab1, "LensRail", 442, FLOOR_Y, -48, 474, FLOOR_Y + 1.0, -45, P.brass, Enum.Material.Metal)
	mkPart({
		name = "ConvexIgnitionLens",
		size = Vector3.new(4.8, 4.8, 1.1),
		cf = CFrame.new(450, FLOOR_Y + 5.8, -46.5) * CFrame.Angles(0, math.pi * 0.5, 0),
		color = P.crystalGlow,
		material = Enum.Material.Glass,
		transparency = 0.35,
		shape = Enum.PartType.Cylinder,
		tags = { "OpticsLens", "ConvexLens", "Glass" },
		attrs = { FocalLength = 14, IntensityGain = 2.4 },
		parent = lab1,
	})
	mkBox(lab1, "BurnableWoodTarget", 447.5, FLOOR_Y + 1.0, -32.5, 452.5, FLOOR_Y + 8.0, -30.5, P.wood, Enum.Material.Wood, 0, true, { "Wood" }, { Flammability = 1.0, IgnitionTemp = 100 })
	mkPart({
		name = "ConcaveSpreadLens",
		size = Vector3.new(4.8, 4.8, 0.9),
		cf = CFrame.new(466, FLOOR_Y + 5.8, -46.5) * CFrame.Angles(0, math.pi * 0.5, 0),
		color = P.glass,
		material = Enum.Material.Glass,
		transparency = 0.35,
		shape = Enum.PartType.Cylinder,
		tags = { "OpticsLens", "ConcaveLens", "Glass" },
		attrs = { FocalLength = -12, SpreadAngleDeg = 22 },
		parent = lab1,
	})
	mkPlacard(lab1, CFrame.new(458, FLOOR_Y + 12.2, -56), 14, 2.6, "STATION B · LENSES", "CONVEX IGNITE · CONCAVE SPREAD")

	-- Station C: Red / Blue / Gold Stained Glass Filter Panels
	for i, sg in {
		{ x = 410, col = Color3.fromRGB(228, 54, 54), name = "StainedGlass_Red" },
		{ x = 422, col = Color3.fromRGB(58, 128, 240), name = "StainedGlass_Blue" },
		{ x = 434, col = Color3.fromRGB(246, 198, 48), name = "StainedGlass_Gold" },
	} do
		mkBox(lab1, sg.name .. "_FrameL", sg.x - 3.2, FLOOR_Y, -10, sg.x - 2.6, FLOOR_Y + 10.5, -9.2, P.iron, Enum.Material.Metal)
		mkBox(lab1, sg.name .. "_FrameR", sg.x + 2.6, FLOOR_Y, -10, sg.x + 3.2, FLOOR_Y + 10.5, -9.2, P.iron, Enum.Material.Metal)
		mkPart({
			name = sg.name,
			size = Vector3.new(5.2, 8.8, 0.36),
			cf = CFrame.new(sg.x, FLOOR_Y + 5.6, -9.6),
			color = sg.col,
			material = Enum.Material.Glass,
			transparency = 0.32,
			tags = { "StainedGlass", "Glass" },
			attrs = { TintColor = sg.col, HP = 25 },
			parent = lab1,
		})
	end
	mkPlacard(lab1, CFrame.new(422, FLOOR_Y + 12.2, -16), 14, 2.4, "STATION C · FILTERS", "CRIMSON · COBALT · AMBER GLASS")

	-- Station D: Diamond Filter Prism Stand + Semicircular Arc of 5 Crystal Receivers!
	mkBox(lab1, "DiamondStand", 456, FLOOR_Y, -12, 460, FLOOR_Y + 4.4, -8, P.brass, Enum.Material.Metal)
	local prism = mkPart({
		name = "DiamondFilterPrism",
		size = Vector3.new(3.6, 3.6, 3.6),
		cf = CFrame.new(458, FLOOR_Y + 6.8, -10) * CFrame.Angles(math.rad(45), math.rad(45), 0),
		color = P.crystalGlow,
		material = Enum.Material.Neon,
		transparency = 0.2,
		tags = { "DiamondFilter", "Glass", "ChronoGoldKey" },
		attrs = { SplitCount = 7, FanSpreadDeg = 28, ChromaticShift = true },
		parent = lab1,
	})
	mkLight(prism, P.crystalGlow, 1.8, 28)
	for i = 1, 5 do
		local ang = math.rad(-56 + (i - 1) * 28)
		local rx = 458 + math.sin(ang) * 16
		local rz = -10 + math.cos(ang) * 16
		mkBox(lab1, "RecPedestal_" .. i, rx - 1.1, FLOOR_Y, rz - 1.1, rx + 1.1, FLOOR_Y + 4.6, rz + 1.1, P.greystone)
		mkPart({
			name = "OpticsReceiver_" .. i,
			size = Vector3.new(2.0, 2.6, 2.0),
			cf = CFrame.new(rx, FLOOR_Y + 6.2, rz),
			color = P.copper,
			material = Enum.Material.Neon,
			tags = { "OpticsReceiver", "OpticalSensor" },
			attrs = { Powered = false, Index = i },
			parent = lab1,
		})
	end
	mkPlacard(lab1, CFrame.new(458, FLOOR_Y + 12.2, -16), 14, 2.4, "STATION D · DIAMOND PRISM", "7-RAY SHOTGUN REFRACTION")
	-- Lab 1 Pass Vault Door
	mkBox(lab1, "Lab1VaultDoor", 398.2, FLOOR_Y, -38, 400.2, FLOOR_Y + 12, -28, P.brass, Enum.Material.Metal, 0, true, { "MillDoor" })

	-- =========================================================================
	-- LAB 2: CHEMISTRY & DESTRUCTION LAB (X=560..664, Z=-74..18, Ceil=130)
	-- =========================================================================
	buildConservatoryShell(lab2, 560, -74, 664, 18, 130, "LAB 2 · CHEMISTRY & DESTRUCTION", { S = true, W = true })
	-- Brick safety curbs dividing 4 bays cleanly
	mkBox(lab2, "BayCurbV", 613, FLOOR_Y, -70, 615, FLOOR_Y + 2.6, 14, P.brick)
	mkBox(lab2, "BayCurbH", 564, FLOOR_Y, -22, 660, FLOOR_Y + 2.6, -20, P.brick)

	-- Bay A (NW): Wood crates, barricades, Gunpowder Barrel Chain, Glass Windows & 18 Bottles!
	for i, bp in {
		Vector3.new(572, FLOOR_Y + 2.2, -62),
		Vector3.new(581, FLOOR_Y + 2.2, -59),
		Vector3.new(590, FLOOR_Y + 2.2, -56),
		Vector3.new(599, FLOOR_Y + 2.2, -54),
		Vector3.new(578, FLOOR_Y + 2.2, -44),
		Vector3.new(588, FLOOR_Y + 2.2, -42),
	} do
		mkPart({
			name = "GunpowderBarrel_" .. i,
			size = Vector3.new(4.4, 3.0, 3.0),
			cf = CFrame.new(bp) * CFrame.Angles(0, 0, math.pi * 0.5),
			color = P.redDark,
			material = Enum.Material.Wood,
			shape = Enum.PartType.Cylinder,
			tags = { "Gunpowder", "Wood", "Levitatable" },
			attrs = { FuseDelay = 0.16, BlastRadius = 18, Damage = 150 },
			parent = lab2,
		})
	end
	for _, cp in { Vector3.new(570, FLOOR_Y + 2.0, -34), Vector3.new(574, FLOOR_Y + 2.0, -34), Vector3.new(572, FLOOR_Y + 5.8, -34), Vector3.new(598, FLOOR_Y + 2.0, -32) } do
		mkPart({ name = "WoodCrate", size = Vector3.new(3.8, 3.8, 3.8), cf = CFrame.new(cp), color = P.wood, material = Enum.Material.Wood, tags = { "Wood", "Levitatable" }, parent = lab2 })
	end
	-- Bottle shelf with 16 shatterable glass apothecary bottles
	mkBox(lab2, "BottleShelf", 566, FLOOR_Y, -68, 594, FLOOR_Y + 4.4, -66, P.woodDark, Enum.Material.Wood, 0, true, { "Wood" })
	for b = 0, 15 do
		mkPart({
			name = "GlassBottle_" .. (b + 1),
			size = Vector3.new(0.75, 1.8, 0.75),
			cf = CFrame.new(568 + b * 1.65, FLOOR_Y + 5.3, -67),
			color = if b % 3 == 0 then P.copper elseif b % 3 == 1 then P.sparAmber else P.glass,
			material = Enum.Material.Glass,
			transparency = 0.25,
			tags = { "Glass", "Levitatable" },
			attrs = { HP = 10 },
			parent = lab2,
		})
	end
	mkPlacard(lab2, CFrame.new(588, FLOOR_Y + 12.0, -70), 16, 2.4, "BAY A · FIRE & POWDER", "WOOD · GUNPOWDER · GLASS")

	-- Bay B (NE): Recessed Water Trough + Metal Bridge Electricity Circuit!
	mkBox(lab2, "TroughWallN", 622, FLOOR_Y - 2.5, -60, 654, FLOOR_Y + 0.8, -58, P.stone)
	mkBox(lab2, "TroughWallS", 622, FLOOR_Y - 2.5, -34, 654, FLOOR_Y + 0.8, -32, P.stone)
	mkBox(lab2, "TroughBed", 622, FLOOR_Y - 2.8, -60, 654, FLOOR_Y - 2.2, -32, P.slateDark)
	mkPart({
		name = "Lab2WaterTrough",
		size = Vector3.new(30, 1.4, 24),
		cf = CFrame.new(638, FLOOR_Y - 1.0, -46),
		color = P.water,
		material = Enum.Material.Glass,
		transparency = 0.24,
		canCollide = false,
		tags = { "Water" },
		attrs = { SurfaceY = FLOOR_Y - 0.3, VolumeId = "Lab2Trough", Conductivity = 0.85 },
		parent = lab2,
	})
	mkBox(lab2, "MetalBridge", 634, FLOOR_Y + 1.0, -60, 642, FLOOR_Y + 1.6, -32, P.ironMid, Enum.Material.Metal, 0, true, { "Metal" })
	local l2Coil = mkPart({
		name = "ArcCoilPylon",
		size = Vector3.new(2.8, 6.2, 2.8),
		cf = CFrame.new(626, FLOOR_Y + 3.2, -46),
		color = P.sparAmber,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		tags = { "ElectricSource", "Metal" },
		attrs = { Powered = true },
		parent = lab2,
	})
	mkLight(l2Coil, P.sparAmber, 2.0, 32)
	mkPart({
		name = "Lab2CircuitReceiver",
		size = Vector3.new(2.4, 5.2, 2.4),
		cf = CFrame.new(652, FLOOR_Y + 2.8, -46),
		color = P.copper,
		material = Enum.Material.Metal,
		tags = { "ElectricReceiver", "Metal" },
		attrs = { Powered = false },
		parent = lab2,
	})
	for i = 1, 3 do
		mkPart({ name = "ConductionBlock_" .. i, size = Vector3.new(3.0, 2.2, 3.0), cf = CFrame.new(624 + i * 6, FLOOR_Y + 2.8, -28), color = P.brass, material = Enum.Material.Metal, tags = { "Metal", "Levitatable" }, parent = lab2 })
	end
	mkPlacard(lab2, CFrame.new(638, FLOOR_Y + 12.0, -70), 16, 2.4, "BAY B · HYDRO-ELECTRICITY", "WATER + METAL CIRCUIT")

	-- Bay C (SW): Destructible Cover, Glass Panes & F.E.A.R. Impact Targets
	for i = 0, 2 do
		mkBox(lab2, "CoverPillar_" .. i, 572 + i * 12, FLOOR_Y, -10, 576 + i * 12, FLOOR_Y + 6.5, -8, P.brick)
		mkPart({ name = "ImpactGlass_" .. i, size = Vector3.new(6.8, 7.2, 0.35), cf = CFrame.new(580 + i * 12, FLOOR_Y + 3.6, -2), color = P.glass, material = Enum.Material.Glass, transparency = 0.35, tags = { "Glass" }, attrs = { HP = 15 }, parent = lab2 })
		mkPart({ name = "SteelGong_" .. i, size = Vector3.new(0.45, 4.2, 4.2), cf = CFrame.new(574 + i * 12, FLOOR_Y + 5.8, 8) * CFrame.Angles(0, math.pi * 0.5, 0), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, tags = { "Metal" }, parent = lab2 })
	end
	mkPlacard(lab2, CFrame.new(588, FLOOR_Y + 12.0, -18), 16, 2.4, "BAY C · IMPACT RANGE", "PLASTER · GLASS · STEEL GONGS")

	-- Bay D (SE): Sandbag MountCover for Lewis Gun + Levitator Shield & Sawblade Rack!
	mkBox(lab2, "SandbagWallBase", 624, FLOOR_Y, -12, 642, FLOOR_Y + 3.8, -8.5, P.burlap, Enum.Material.Fabric, 0, true, { "MountCover" }, { MountHeight = 3.8, MountYawLimit = 55 })
	-- Lewis Gun resting silhouette on sandbags
	mkBox(lab2, "LewisStock", 632.5, FLOOR_Y + 3.9, -10.8, 633.5, FLOOR_Y + 4.7, -8.2, P.woodDark, Enum.Material.Wood)
	mkCylBetween(lab2, "LewisBarrel", Vector3.new(633, FLOOR_Y + 4.4, -10.6), Vector3.new(633, FLOOR_Y + 4.4, -6.2), 0.58, P.iron, Enum.Material.Metal, false)
	mkPart({ name = "LewisPanMag", size = Vector3.new(0.42, 2.0, 2.0), cf = CFrame.new(633, FLOOR_Y + 4.95, -9.2) * CFrame.Angles(0, 0, math.pi * 0.5), color = P.ironMid, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = lab2 })
	-- Pop-up targets downrange
	for tx = 625, 643, 6 do
		mkBox(lab2, "TinTarget", tx - 1.4, FLOOR_Y, 6, tx + 1.4, FLOOR_Y + 5.6, 6.4, P.red, Enum.Material.Metal, 0, true, { "Metal" })
	end
	-- Levitator Ordnance Rack: 3 Riot Shields (with corner cutout!) + 4 Steel Sawblades!
	mkBox(lab2, "OrdnanceRack", 648, FLOOR_Y, -15, 658, FLOOR_Y + 1.6, 8, P.iron, Enum.Material.Metal)
	for i = 0, 2 do
		mkPart({
			name = "RiotShield_" .. (i + 1),
			size = Vector3.new(3.4, 5.2, 0.38),
			cf = CFrame.new(650.5, FLOOR_Y + 4.2, -12 + i * 5.0),
			color = P.ironMid,
			material = Enum.Material.Metal,
			tags = { "Shield", "MetalShield", "Metal", "Levitatable" },
			attrs = { Durability = 100, MaxDurability = 100 },
			parent = lab2,
		})
	end
	for i = 0, 3 do
		mkPart({
			name = "Sawblade_" .. (i + 1),
			size = Vector3.new(0.28, 3.2, 3.2),
			cf = CFrame.new(655.5, FLOOR_Y + 3.4, -12 + i * 5.2),
			color = P.gold,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			tags = { "Sawblade", "Metal", "Levitatable" },
			attrs = { SawbladeSpinDmg = 75 },
			parent = lab2,
		})
	end
	mkPlacard(lab2, CFrame.new(640, FLOOR_Y + 12.0, -18), 16, 2.4, "BAY D · BIPOD & LEVITATOR", "SANDBAGS · SHIELDS · SAWBLADES")

	-- =========================================================================
	-- LAB 3: PARKOUR & VERTICALITY LAB (X=396..490, Z=94..194, Ceil=196)
	-- Continuous spiral gauntlet 01 -> 08 rising Y=100 to Y=188!
	-- =========================================================================
	buildConservatoryShell(lab3, 396, 94, 490, 194, 196, "LAB 3 · PARKOUR & VERTICALITY", { N = true, E = true })
	-- Forgiving padded safety mat across floor
	mkBox(lab3, "SafetyMat", 402, FLOOR_Y + 0.05, 102, 484, FLOOR_Y + 0.45, 186, P.green, Enum.Material.Fabric)
	-- 01: Smooth ramp + crouch-slide bar (4.0 clearance!)
	buildSmoothRamp(lab3, Vector3.new(416, FLOOR_Y, 108), Vector3.new(416, FLOOR_Y + 3.0, 122), 9, P.cream)
	mkBox(lab3, "SlideBar_01", 410, FLOOR_Y + 4.0, 130, 422, FLOOR_Y + 8.5, 132, P.brick)
	mkPlacard(lab3, CFrame.new(416, FLOOR_Y + 10.5, 130), 8, 2.0, "01 · SLIDE GATE")
	-- 02: Balcony mantle (Y=100 -> 108)
	mkBox(lab3, "Balcony_02", 410, FLOOR_Y, 140, 424, FLOOR_Y + 8.0, 152, P.buff, nil, 0, true, { "ParkourLedge" })
	mkPlacard(lab3, CFrame.new(417, FLOOR_Y + 12.0, 146), 8, 2.0, "02 · MANTLE")
	-- 03: Twin staggered ClimbLamps (Y=108 -> 132)
	for i, lp in { Vector3.new(418, FLOOR_Y + 8, 160), Vector3.new(430, FLOOR_Y + 18, 166) } do
		mkCylBetween(lab3, "LampPost_03_" .. i, lp, lp + Vector3.new(0, 13.5, 0), 0.72, P.iron, Enum.Material.Metal, true)
		mkPart({
			name = "ClimbLampVol_03_" .. i,
			size = Vector3.new(13.5, 2.2, 2.2),
			cf = CFrame.new(lp + Vector3.new(0, 6.75, 0)) * CFrame.Angles(0, 0, math.pi * 0.5),
			color = P.brass,
			shape = Enum.PartType.Cylinder,
			transparency = 1,
			canCollide = false,
			tags = { "ClimbLamp" },
			attrs = { BottomY = lp.Y, TopPerchY = lp.Y + 13.5 },
			parent = lab3,
		})
	end
	mkBox(lab3, "MidDeck_03", 434, FLOOR_Y + 30.8, 158, 448, FLOOR_Y + 32.0, 174, P.stone, nil, 0, true, { "ParkourLedge" })
	-- 04: Parallel Wall-Run & Wall-Kick Canyon (28-stud panels spaced 12 studs apart!)
	mkBox(lab3, "WallRunA_04", 448, FLOOR_Y + 32, 126, 449.2, FLOOR_Y + 46, 154, P.whitewash, nil, 0, true, { "WallRun" }, { AllowWallKick = true })
	mkBox(lab3, "WallRunB_04", 461.2, FLOOR_Y + 36, 126, 462.4, FLOOR_Y + 50, 154, P.whitewash, nil, 0, true, { "WallRun" }, { AllowWallKick = true })
	mkBox(lab3, "WallRunExit_04", 448, FLOOR_Y + 43, 114, 464, FLOOR_Y + 44.2, 126, P.stone, nil, 0, true, { "ParkourLedge" })
	-- 05: Overhead chalked mantle ladder (Y=144 -> 156)
	for i = 0, 2 do
		mkBox(lab3, "LedgeBar_05_" .. i, 448, FLOOR_Y + 48 + i * 4.2, 108 - i * 3, 464, FLOOR_Y + 49 + i * 4.2, 109.2 - i * 3, P.brass, Enum.Material.Metal, 0, true, { "ParkourLedge" })
	end
	-- 06: Double Grapple Anchor Swing (36-stud span!)
	for i, gp in { Vector3.new(470, FLOOR_Y + 62, 116), Vector3.new(470, FLOOR_Y + 66, 152) } do
		local g = mkPart({
			name = "GrappleHook_06_" .. i,
			size = Vector3.new(2.8, 2.8, 1.0),
			cf = CFrame.new(gp),
			color = P.gold,
			material = Enum.Material.Neon,
			canCollide = false,
			tags = { "GrapplePoint", "ChronoGoldKey" },
			attrs = { MaxRange = 58 },
			parent = lab3,
		})
		mkLight(g, P.gold, 1.2, 20)
	end
	-- 07: Pitched slate roof run (Y=164 -> 174)
	buildSmoothRamp(lab3, Vector3.new(470, FLOOR_Y + 64, 160), Vector3.new(452, FLOOR_Y + 74, 180), 10, P.slateDark)
	-- 08: Mini-Warehouse skylight climb-out onto Summit Weenie Bell (Y=188!)
	mkBox(lab3, "SummitDeck_08", 426, FLOOR_Y + 86.5, 170, 446, FLOOR_Y + 88.0, 186, P.copper, nil, 0, true, { "ParkourLedge" })
	mkPart({ name = "SummitBell", size = Vector3.new(4.2, 4.2, 4.2), cf = CFrame.new(436, FLOOR_Y + 91.5, 178), color = P.gold, material = Enum.Material.Neon, shape = Enum.PartType.Cylinder, parent = lab3 })
	mkPlacard(lab3, CFrame.new(436, FLOOR_Y + 94.0, 172), 12, 2.4, "08 · SUMMIT BELL!", "Y = 188")
	-- Smooth drop-chute slide straight back down toward 01
	buildSmoothRamp(lab3, Vector3.new(426, FLOOR_Y + 87, 174), Vector3.new(406, FLOOR_Y + 1, 114), 6.0, P.copper)

	-- =========================================================================
	-- LAB 4: FLOWING WATER, LOCKS & CASCADING MILLS LAB (X=550..654, Z=94..194, Ceil=146)
	-- =========================================================================
	buildConservatoryShell(lab4, 550, 94, 654, 194, 146, "LAB 4 · WATER, LOCKS & MILLS", { N = true, W = true })
	-- Section A: Cutaway Glass-Walled Lock Basin (X=556..604, Z=102..186)
	mkBox(lab4, "Lab4LowerBed", 558, FLOOR_Y - 6, 152, 600, FLOOR_Y - 5, 186, P.slateDark)
	mkBox(lab4, "Lab4UpperBed", 558, FLOOR_Y - 6, 102, 600, FLOOR_Y + 4, 128, P.slateDark)
	mkBox(lab4, "Lab4LockGlassW", 557, FLOOR_Y - 5, 102, 558, FLOOR_Y + 10, 186, P.glass, Enum.Material.Glass, 0.55, true)
	mkBox(lab4, "Lab4LockGlassE", 600, FLOOR_Y - 5, 102, 601, FLOOR_Y + 10, 186, P.glass, Enum.Material.Glass, 0.55, true)
	mkPart({ name = "Lab4LowerWater", size = Vector3.new(42, 1.0, 34), cf = CFrame.new(579, FLOOR_Y - 4.0, 169), color = P.water, material = Enum.Material.Glass, transparency = 0.25, canCollide = false, tags = { "Water" }, attrs = { SurfaceY = FLOOR_Y - 4.0 }, parent = lab4 })
	mkPart({ name = "Lab4UpperWater", size = Vector3.new(42, 4.0, 26), cf = CFrame.new(579, FLOOR_Y + 6.0, 115), color = P.water, material = Enum.Material.Glass, transparency = 0.25, canCollide = false, tags = { "Water" }, attrs = { SurfaceY = FLOOR_Y + 8.0 }, parent = lab4 })
	-- Interactive Lock Chamber rising -4 (96.0) <-> +8 (108.0)!
	mkPart({
		name = "Lab4LockChamberWater",
		size = Vector3.new(42, 2.0, 24),
		cf = CFrame.new(579, FLOOR_Y - 4.0, 140),
		color = P.falls,
		material = Enum.Material.Glass,
		transparency = 0.24,
		canCollide = false,
		tags = { "CanalLockWater", "Water" },
		attrs = { LowY = 96.0, HighY = 108.0, LockId = "Lab4Lock" },
		parent = lab4,
	})
	mkBox(lab4, "Lab4SouthGate", 558, FLOOR_Y - 5, 151.4, 600, FLOOR_Y + 9, 152.6, P.woodDark, Enum.Material.Wood, 0, true, { "LockGate" }, { LockId = "Lab4Lock" })
	mkBox(lab4, "Lab4NorthGate", 558, FLOOR_Y - 5, 127.4, 600, FLOOR_Y + 9, 128.6, P.woodDark, Enum.Material.Wood, 0, true, { "LockGate" }, { LockId = "Lab4Lock" })
	-- 3 Labeled Sluice Valve Pedestals (FILL / DRAIN / EQUALIZE)
	for i, sv in { { z = 132, act = "Fill" }, { z = 140, act = "Equalize" }, { z = 148, act = "Drain" } } do
		mkBox(lab4, "ValvePed_" .. sv.act, 553, FLOOR_Y, sv.z - 1.2, 556, FLOOR_Y + 3.2, sv.z + 1.2, P.greystone)
		mkPart({ name = "Lab4Sluice_" .. sv.act, size = Vector3.new(0.45, 2.4, 2.4), cf = CFrame.new(554.5, FLOOR_Y + 4.0, sv.z) * CFrame.Angles(0, 0, math.pi * 0.5), color = P.brass, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, tags = { "SluiceValve", "Metal" }, attrs = { LockId = "Lab4Lock", Action = sv.act }, parent = lab4 })
	end
	-- Drivable Lab 4 Canal Boat
	local lb = mkModel(lab4, "Lab4CanalBoat", { "CanalBoat", "MovingPlatform", "Wood" }, { LockId = "Lab4Lock" })
	local lbFloor = mkPart({ name = "Hull", size = Vector3.new(6.8, 0.7, 13.0), cf = CFrame.new(579, 96.4, 169), color = P.woodDark, material = Enum.Material.Wood, parent = lb })
	for _, sx in { -3.2, 3.2 } do
		mkPart({ name = "Side", size = Vector3.new(0.55, 2.0, 13.0), cf = CFrame.new(579 + sx, 97.4, 169), color = P.wood, material = Enum.Material.Wood, parent = lb })
	end
	lb.PrimaryPart = lbFloor

	-- Section B: 3 Cascading Overshot WaterWheels driving Lift, Portcullis Gate & Ferry Platform!
	mkBox(lab4, "AqueductTrough", 616, FLOOR_Y + 22, 102, 640, FLOOR_Y + 25, 118, P.glass, Enum.Material.Glass, 0.45, true)
	for i, wdef in {
		{ z = 122, dia = 14, id = "LabWheel1" },
		{ z = 146, dia = 16, id = "LabWheel2" },
		{ z = 172, dia = 18, id = "LabWheel3" },
	} do
		local wM = mkModel(lab4, wdef.id, { "WaterWheel", "Wood" }, { MillId = wdef.id, WheelDiameter = wdef.dia, RotationAxis = "X" })
		local cPos = Vector3.new(626, FLOOR_Y + 10 + (3 - i) * 3, wdef.z)
		mkPart({ name = "Axle", size = Vector3.new(12, 1.3, 1.3), cf = CFrame.new(cPos), color = P.iron, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, parent = wM })
		local r = wdef.dia * 0.5
		for sp = 0, 7 do
			local a = (sp / 8) * math.pi * 2
			mkBeamBetween(wM, "Spoke", cPos, cPos + Vector3.new(0, math.sin(a) * r, math.cos(a) * r), 0.5, 0.5, P.woodDark, Enum.Material.Wood, false)
			mkPart({ name = "Paddle", size = Vector3.new(3.4, 0.35, 2.0), cf = CFrame.new(cPos + Vector3.new(0, math.sin(a) * r, math.cos(a) * r)) * CFrame.Angles(-a, 0, 0), color = P.wood, material = Enum.Material.Wood, canCollide = false, parent = wM })
		end
		wM.PrimaryPart = wM:FindFirstChild("Axle") :: BasePart?
	end
	mkPart({ name = "Lab4CargoLift", size = Vector3.new(8.0, 1.0, 8.0), cf = CFrame.new(642, FLOOR_Y + 1.0, 122), color = P.woodLight, material = Enum.Material.Wood, tags = { "MillLift", "MovingPlatform", "Wood" }, attrs = { MillId = "LabWheel1", LowY = 101, HighY = 124 }, parent = lab4 })
	mkPart({ name = "Lab4PortcullisGate", size = Vector3.new(1.2, 10.5, 9.0), cf = CFrame.new(642, FLOOR_Y + 5.5, 146), color = P.iron, material = Enum.Material.Metal, tags = { "MillDoor", "Metal" }, attrs = { MillId = "LabWheel2", OpenOffsetY = 9.5 }, parent = lab4 })
	mkPart({ name = "Lab4CableFerry", size = Vector3.new(9.0, 1.0, 9.0), cf = CFrame.new(642, FLOOR_Y + 12.0, 172), color = P.brass, material = Enum.Material.Metal, tags = { "MillPlatform", "MovingPlatform", "Metal" }, attrs = { MillId = "LabWheel3", TravelX = -16 }, parent = lab4 })

	-- =========================================================================
	-- LAB 5: ARMORY & CITY MUSEUM (X=476..564, Z=204..286, Ceil=128)
	-- =========================================================================
	buildConservatoryShell(lab5, 476, 204, 564, 286, 128, "LAB 5 · ARMORY & CITY MUSEUM", { N = true })

	-- North Gallery: 9 Velvet-Lined Weapon Pedestals + 4 Left-Hand Device Pedestals
	local weapons = {
		"KNIFE", "MAUSER C96", "AKIMBO MAUSER", "MP 18", "THOMPSON",
		"TRENCH GUN", "ROSS MK. III", "LEWIS GUN", "HELIOGRAPH",
	}
	for i, wName in weapons do
		local x = 486 + (i - 1) * 8.5
		local z = 216
		mkBox(lab5, "WepPed_" .. i, x - 2.2, FLOOR_Y, z - 2.2, x + 2.2, FLOOR_Y + 3.4, z + 2.2, P.walnut)
		mkBox(lab5, "WepVelvet_" .. i, x - 2.0, FLOOR_Y + 3.4, z - 2.0, x + 2.0, FLOOR_Y + 3.7, z + 2.0, P.velvet)
		mkPart({ name = "WeaponDisplay_" .. wName, size = Vector3.new(0.7, 0.9, 3.0), cf = CFrame.new(x, FLOOR_Y + 4.4, z) * CFrame.Angles(0, math.rad(25), 0), color = if wName == "HELIOGRAPH" then P.brass else P.iron, material = Enum.Material.Metal, parent = lab5 })
		mkPlacard(lab5, CFrame.new(x, FLOOR_Y + 1.8, z + 2.38), 3.8, 1.3, wName, nil, P.gold)
	end
	local devices = { "CHRONO-CRYSTAL", "LEVITATOR FORK", "GRAPPLE WINCH", "FLARE / FLASH / DECOY" }
	for i, dName in devices do
		local x = 492 + (i - 1) * 18
		local z = 232
		mkBox(lab5, "DevPed_" .. i, x - 2.6, FLOOR_Y, z - 2.6, x + 2.6, FLOOR_Y + 3.4, z + 2.6, P.walnut)
		mkPart({
			name = "DevIcon_" .. i,
			size = Vector3.new(1.8, 2.2, 1.8),
			cf = CFrame.new(x, FLOOR_Y + 5.0, z),
			color = if i == 1 then P.sparViolet elseif i == 2 then P.sparAmber else P.brass,
			material = if i <= 2 then Enum.Material.Neon else Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			parent = lab5,
		})
		mkPlacard(lab5, CFrame.new(x, FLOOR_Y + 1.8, z + 2.75), 5.0, 1.3, dName, "LEFT-HAND (RMB)", P.copper)
	end

	-- East Gallery: 4 Inert Enemy Prototype Alcoves with 6 ft calibration rulers!
	local enemies = {
		{ name = "WARDEN SOLDIER", body = P.slateDark, accent = Color3.fromRGB(92, 224, 240), h = 6.2 },
		{ name = "JUGGERNAUT", body = P.iron, accent = P.red, h = 7.4 },
		{ name = "BALLOON DRONE", body = P.buffWarm, accent = P.sparAmber, h = 8.4 },
		{ name = "EXPLOSIVE RUSHER", body = P.brickDeep, accent = Color3.fromRGB(255, 86, 48), h = 5.6 },
	}
	for i, en in enemies do
		local ez = 222 + (i - 1) * 16.5
		local ex = 554
		mkBox(lab5, "EnemyRuler_" .. i, ex + 4.0, FLOOR_Y, ez - 3.5, ex + 4.4, FLOOR_Y + 7.8, ez + 3.5, P.cream)
		mkBox(lab5, "EnemyPlinth_" .. i, ex - 3.0, FLOOR_Y, ez - 3.2, ex + 3.0, FLOOR_Y + 0.8, ez + 3.2, P.greystone)
		mkPart({ name = "EnemyTorso_" .. i, size = Vector3.new(2.6, en.h * 0.52, 1.8), cf = CFrame.new(ex, FLOOR_Y + 0.8 + en.h * 0.52, ez), color = en.body, parent = lab5 })
		mkPart({ name = "EnemyAccent_" .. i, size = Vector3.new(1.5, 1.5, 1.5), cf = CFrame.new(ex, FLOOR_Y + 0.8 + en.h * 0.86, ez), color = en.accent, material = Enum.Material.Neon, shape = Enum.PartType.Ball, parent = lab5 })
		mkPlacard(lab5, CFrame.new(ex - 3.15, FLOOR_Y + 1.4, ez) * CFrame.Angles(0, -math.pi * 0.5, 0), 5.6, 1.4, en.name, "INERT PROTOTYPE", en.accent)
	end

	-- Central Hall: 4 Architectural 1:10 Scale Dioramas under glass cloches!
	local function mkDioramaBase(cx: number, cz: number, title: string, sub: string): Vector3
		mkBox(lab5, "DioPlinth_" .. title, cx - 5.2, FLOOR_Y, cz - 5.2, cx + 5.2, FLOOR_Y + 3.5, cz + 5.2, P.walnut)
		mkBox(lab5, "DioGlass_" .. title, cx - 4.8, FLOOR_Y + 3.5, cz - 4.8, cx + 4.8, FLOOR_Y + 12.8, cz + 4.8, P.glass, Enum.Material.Glass, 0.84, false)
		mkPlacard(lab5, CFrame.new(cx, FLOOR_Y + 1.8, cz + 5.4), 7.2, 1.5, title, sub, P.gold)
		return Vector3.new(cx, FLOOR_Y + 3.5, cz)
	end
	-- Diorama 1: Toronto Bay-and-Gable Townhouse
	local d1 = mkDioramaBase(496, 256, "TORONTO BAY & GABLE", "1:10 SCALE MODEL")
	mkBox(lab5, "Dio1Body", d1.X - 2.2, d1.Y, d1.Z - 2.0, d1.X + 2.2, d1.Y + 4.2, d1.Z + 2.0, P.brick)
	mkBox(lab5, "Dio1Bay", d1.X - 1.4, d1.Y, d1.Z + 1.8, d1.X + 0.6, d1.Y + 4.0, d1.Z + 2.8, P.buffWarm)
	mkPart({ name = "Dio1Roof", size = Vector3.new(4.8, 2.2, 4.8), cf = CFrame.new(d1 + Vector3.new(0, 5.2, 0)) * CFrame.Angles(0, math.rad(45), 0), color = P.slateDark, parent = lab5 })
	-- Diorama 2: Montreal Plex
	local d2 = mkDioramaBase(514, 256, "MONTREAL PLEX", "1:10 SCALE MODEL")
	mkBox(lab5, "Dio2Body", d2.X - 2.6, d2.Y, d2.Z - 2.2, d2.X + 2.6, d2.Y + 5.4, d2.Z + 2.2, P.greystone)
	mkBox(lab5, "Dio2Cornice", d2.X - 2.8, d2.Y + 5.2, d2.Z - 2.4, d2.X + 2.8, d2.Y + 5.8, d2.Z + 2.4, P.cream)
	mkBeamBetween(lab5, "Dio2Stair", d2 + Vector3.new(-1.8, 0.2, 2.6), d2 + Vector3.new(1.4, 3.6, 2.4), 0.5, 0.35, P.iron, Enum.Material.Metal, false)
	-- Diorama 3: Dominion Exchange Clocktower
	local d3 = mkDioramaBase(496, 274, "CLOCKTOWER SPIRE", "1:12 SCALE MODEL")
	mkBox(lab5, "Dio3Shaft", d3.X - 1.4, d3.Y, d3.Z - 1.4, d3.X + 1.4, d3.Y + 5.8, d3.Z + 1.4, P.buffWarm)
	mkPart({ name = "Dio3Clock", size = Vector3.new(1.6, 1.6, 0.2), cf = CFrame.new(d3 + Vector3.new(0, 4.8, 1.5)), color = P.lampGlow, material = Enum.Material.Neon, parent = lab5 })
	mkCylBetween(lab5, "Dio3Spire", d3 + Vector3.new(0, 5.8, 0), d3 + Vector3.new(0, 8.6, 0), 1.8, P.copper, nil, false)
	-- Diorama 4: No. 1908 Double-Decker Tram & Viaduct Arch
	local d4 = mkDioramaBase(514, 274, "TRAM NO. 1908 & ARCH", "1:10 SCALE MODEL")
	mkBox(lab5, "Dio4PierL", d4.X - 3.6, d4.Y, d4.Z - 1.4, d4.X - 2.0, d4.Y + 3.0, d4.Z + 1.4, P.brickDeep)
	mkBox(lab5, "Dio4PierR", d4.X + 2.0, d4.Y, d4.Z - 1.4, d4.X + 3.6, d4.Y + 3.0, d4.Z + 1.4, P.brickDeep)
	mkBox(lab5, "Dio4Deck", d4.X - 3.8, d4.Y + 2.6, d4.Z - 1.5, d4.X + 3.8, d4.Y + 3.2, d4.Z + 1.5, P.brick)
	mkBox(lab5, "Dio4Tram", d4.X - 2.2, d4.Y + 3.3, d4.Z - 0.8, d4.X + 2.2, d4.Y + 5.2, d4.Z + 0.8, P.red)
	mkBox(lab5, "Dio4Roof", d4.X - 2.1, d4.Y + 5.2, d4.Z - 0.85, d4.X + 2.1, d4.Y + 5.6, d4.Z + 0.85, P.cream)

	print("[BuildLabs] Royal Exhibition Pavilion (Central Rotunda + Labs 1-5) built cleanly.")
	return root
end

return BuildLabs
