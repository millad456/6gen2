--!strict
-- EnemyDirector.luau
-- Toggleable AI director for 6gen2 with 4 orthogonal 1920s Victorian-industrial
-- placeholder archetypes, binary Undetected/Detected stealth, English voice barks,
-- red hit flash + flinch + death collapse, Decoy attraction, and Flashbulb stun.
-- Disabled by default (`EnemiesEnabled = false`).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

type ChemistryAPI = {
	EnsureRemotes: () -> {
		Folder: Folder,
		CombatHit: RemoteEvent,
		ChemistryEvent: RemoteEvent,
		InteractEvent: RemoteEvent,
		EnemyToggleEvent: RemoteEvent,
		WarpEvent: RemoteEvent,
	},
	TriggerExplosion: (pos: Vector3, radius: number, damage: number, ignoreRoot: Instance?) -> (),
	RegisterEnemyHandlers: (
		hitFn: (target: Instance, hitPos: Vector3, damage: number, kind: string, direction: Vector3?) -> boolean,
		flashFn: (origin: Vector3, direction: Vector3, maxRange: number, coneDeg: number) -> number,
		decoyFn: (position: Vector3, duration: number) -> ()
	) -> (),
	OnReset: (fn: () -> ()) -> (),
}

type Archetype = "Warden" | "Juggernaut" | "BalloonDrone" | "ExplosiveRusher"

type PartColorSnap = {
	Part: BasePart,
	Color: Color3,
	Material: Enum.Material,
}

type EnemyUnit = {
	Id: number,
	Archetype: Archetype,
	Model: Model,
	Root: BasePart,
	BodyParts: { PartColorSnap },
	BarkLabel: TextLabel,
	BarkBillboard: BillboardGui,
	BarkTimer: number,
	StateBadge: TextLabel,
	HP: number,
	MaxHP: number,
	Alive: boolean,
	AlertState: string, -- "Undetected" | "Detected"
	TimeSinceSeen: number,
	LastKnownPos: Vector3?,
	PatrolPoints: { Vector3 },
	PatrolIdx: number,
	PatrolWait: number,
	FacingYaw: number,
	BaseHoverY: number,
	BobPhase: number,
	FlankDir: number,
	FlankTimer: number,
	FireCooldown: number,
	ReloadTimer: number,
	ShotsLeft: number,
	StunTimer: number,
	FlashTimer: number,
	FlinchOffset: Vector3,
	FlinchTimer: number,
	BarkCooldown: number,
	FuseLit: boolean,
	BurnTimer: number,
}

type DecoyEntry = {
	Position: Vector3,
	Remaining: number,
	Visual: Part?,
}

local EnemyDirector = {}

local BARKS_CONTACT = {
	"Contact—eyes on the catwalk!",
	"Movement by the sluice gate!",
	"There he is—light him up!",
	"He's up on the roof!",
}
local BARKS_FLANK = {
	"Flanking left!",
	"Hold the line!",
	"Crossing! Cover me!",
	"He's holed up—flank the corner!",
}
local BARKS_RELOAD = {
	"Reloading—cover me!",
	"Dry—reloading!",
}
local BARKS_ARMOR = {
	"Armor took it—keep moving!",
	"Front plate held!",
}
local BARKS_FLASH = {
	"Flash out—shield eyes!",
	"Can't see—blinded!",
}
local BARKS_DECOY = {
	"Shoot the lantern—no, it's a fake!",
	"Watch that phantom light!",
}
local BARKS_RUSHER = {
	"Fuse is lit—clear the lane!",
	"Coming through—catch!",
}
local BARKS_LOST = {
	"Lost sight—sweeping the quay.",
	"Nothing here. Back on posts.",
}

local DEFAULT_SPAWNS: { { Archetype: Archetype, Pos: Vector3, Patrol: { Vector3 } } } = {
	{
		Archetype = "Warden",
		Pos = Vector3.new(-35, 3, 72),
		Patrol = { Vector3.new(-35, 3, 72), Vector3.new(-42, 3, 52), Vector3.new(-36, 3, 30) },
	},
	{
		Archetype = "Warden",
		Pos = Vector3.new(36, 3, 76),
		Patrol = { Vector3.new(36, 3, 76), Vector3.new(42, 3, 54), Vector3.new(38, 3, 28) },
	},
	{
		Archetype = "Juggernaut",
		Pos = Vector3.new(35, 3.8, 96),
		Patrol = { Vector3.new(35, 3.8, 96), Vector3.new(38, 3.8, 72) },
	},
	{
		Archetype = "ExplosiveRusher",
		Pos = Vector3.new(-32, 3, 94),
		Patrol = { Vector3.new(-32, 3, 94), Vector3.new(-36, 3, 68) },
	},
	{
		Archetype = "BalloonDrone",
		Pos = Vector3.new(-4, 24, 68),
		Patrol = { Vector3.new(-4, 24, 68), Vector3.new(22, 26, 26), Vector3.new(-28, 25, 22) },
	},
}

local initialized = false
local enemiesEnabled = false
local chemAPI: ChemistryAPI? = nil
local enemiesFolder: Folder? = nil
local tracerFolder: Folder? = nil

local units: { EnemyUnit } = {}
local unitByModel: { [Instance]: EnemyUnit } = {}
local activeDecoys: { DecoyEntry } = {}
local triggeredZones: { [Instance]: boolean } = {}
local nextUnitId = 1
local globalBarkCooldown = 0.0
local rng = Random.new()

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.IgnoreWater = true

-- Helpers
local function getWorldTimeScale(): number
	local attr = Workspace:GetAttribute("WorldTimeScale")
	if typeof(attr) == "number" then
		return math.clamp(attr, 0, 4)
	end
	return 1.0
end

local function getEnemiesFolder(): Folder
	if enemiesFolder and enemiesFolder.Parent then
		return enemiesFolder
	end
	local existing = Workspace:FindFirstChild("_Enemies")
	if existing and existing:IsA("Folder") then
		enemiesFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_Enemies"
	f.Parent = Workspace
	enemiesFolder = f
	return f
end

local function getTracerFolder(): Folder
	if tracerFolder and tracerFolder.Parent then
		return tracerFolder
	end
	local existing = Workspace:FindFirstChild("_EnemyTracers")
	if existing and existing:IsA("Folder") then
		tracerFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_EnemyTracers"
	f.Parent = Workspace
	tracerFolder = f
	return f
end

local function pickRandom(list: { string }): string
	return list[rng:NextInteger(1, #list)]
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame,
	root: BasePart,
	shape: Enum.PartType?,
	hitZone: string?
): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = (hitZone ~= "Deco")
	p.CanQuery = true
	p.CanTouch = false
	p.CFrame = root.CFrame * offset
	if hitZone then
		p:SetAttribute("HitZone", hitZone)
	end
	p.Parent = parent
	return p
end

local function weldVisualSnapshot(model: Model): { PartColorSnap }
	local snaps: { PartColorSnap } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			table.insert(snaps, {
				Part = desc,
				Color = desc.Color,
				Material = desc.Material,
			})
		end
	end
	return snaps
end

local function createBarkGui(headPart: BasePart, yOffset: number): (BillboardGui, TextLabel, TextLabel)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarkGui"
	bb.Size = UDim2.new(0, 220, 0, 52)
	bb.StudsOffset = Vector3.new(0, yOffset, 0)
	bb.MaxDistance = 120
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.Adornee = headPart
	bb.Parent = headPart

	local stateLbl = Instance.new("TextLabel")
	stateLbl.Name = "StateBadge"
	stateLbl.Size = UDim2.new(1, 0, 0, 18)
	stateLbl.Position = UDim2.new(0, 0, 0, 0)
	stateLbl.BackgroundTransparency = 1
	stateLbl.TextColor3 = Color3.fromRGB(238, 214, 152)
	stateLbl.TextStrokeTransparency = 0.35
	stateLbl.Font = Enum.Font.Antique
	stateLbl.TextSize = 13
	stateLbl.Text = ""
	stateLbl.Parent = bb

	local barkLbl = Instance.new("TextLabel")
	barkLbl.Name = "BarkText"
	barkLbl.Size = UDim2.new(1, 0, 0, 30)
	barkLbl.Position = UDim2.new(0, 0, 0, 18)
	barkLbl.BackgroundColor3 = Color3.fromRGB(34, 30, 36)
	barkLbl.BackgroundTransparency = 0.25
	barkLbl.TextColor3 = Color3.fromRGB(246, 232, 198)
	barkLbl.TextStrokeTransparency = 0.5
	barkLbl.Font = Enum.Font.GothamMedium
	barkLbl.TextSize = 13
	barkLbl.TextWrapped = true
	barkLbl.Visible = false
	barkLbl.Text = ""
	barkLbl.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = barkLbl

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(196, 160, 88)
	stroke.Thickness = 1.2
	stroke.Parent = barkLbl

	return bb, barkLbl, stateLbl
end

local function speak(unit: EnemyUnit, text: string, force: boolean?)
	if not unit.Alive then
		return
	end
	if not force and (globalBarkCooldown > 0 or unit.BarkCooldown > 0) then
		return
	end
	globalBarkCooldown = 1.6
	unit.BarkCooldown = 4.2
	unit.BarkTimer = 2.6
	unit.BarkLabel.Text = '"' .. text .. '"'
	unit.BarkLabel.Visible = true
	if chemAPI then
		chemAPI.EnsureRemotes().ChemistryEvent:FireAllClients("EnemyBark", {
			UnitId = unit.Id,
			Archetype = unit.Archetype,
			Text = text,
			Position = unit.Root.Position,
		})
	end
end

-- Build 4 Distinct 1920s Victorian-Industrial Placeholder Archetypes
local function buildEnemyRig(archetype: Archetype, spawnPos: Vector3): (Model, BasePart, BillboardGui, TextLabel, TextLabel, number)
	local model = Instance.new("Model")
	model.Name = archetype .. "_" .. tostring(nextUnitId)
	model:SetAttribute("Archetype", archetype)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.Transparency = 1
	root.Size = Vector3.new(2, 2, 2)
	root.CFrame = CFrame.new(spawnPos)
	root.Parent = model
	model.PrimaryPart = root

	local maxHP = 110
	local guiOffset = 4.8

	local slateCoat = Color3.fromRGB(58, 66, 86)
	local ironDark = Color3.fromRGB(72, 70, 82)
	local brass = Color3.fromRGB(198, 162, 82)
	local leather = Color3.fromRGB(84, 58, 44)
	local oxblood = Color3.fromRGB(142, 54, 48)
	local cream = Color3.fromRGB(228, 214, 182)

	if archetype == "Warden" then
		maxHP = 110
		-- Boots & Trench legs
		makePart(model, "LegL", Vector3.new(0.85, 2.2, 0.9), leather, Enum.Material.Fabric, CFrame.new(-0.5, -1.9, 0), root, nil, "Body")
		makePart(model, "LegR", Vector3.new(0.85, 2.2, 0.9), leather, Enum.Material.Fabric, CFrame.new(0.5, -1.9, 0), root, nil, "Body")
		-- Long slate trench-coat torso
		makePart(model, "Coat", Vector3.new(2.1, 2.8, 1.35), slateCoat, Enum.Material.Fabric, CFrame.new(0, 0.4, 0), root, nil, "Body")
		makePart(model, "Belt", Vector3.new(2.2, 0.32, 1.45), brass, Enum.Material.Metal, CFrame.new(0, -0.35, 0), root, nil, "Body")
		-- Brass Gas Mask Head & glowing cyan visor (Weakspot)
		makePart(model, "Head", Vector3.new(1.25, 1.25, 1.25), ironDark, Enum.Material.Metal, CFrame.new(0, 2.35, 0), root, nil, "Weakspot")
		makePart(model, "Visor", Vector3.new(0.95, 0.36, 0.25), Color3.fromRGB(98, 224, 240), Enum.Material.Neon, CFrame.new(0, 2.42, -0.62), root, nil, "Weakspot")
		makePart(model, "Snout", Vector3.new(0.55, 0.45, 0.45), brass, Enum.Material.Metal, CFrame.new(0, 2.02, -0.78) * CFrame.Angles(0, math.pi * 0.5, 0), root, Enum.PartType.Cylinder, "Weakspot")
		-- Brodie Helmet (Cylinder axis is local X -> rotate Z 90 deg to lay flat!)
		makePart(model, "Helmet", Vector3.new(0.3, 1.9, 1.9), ironDark, Enum.Material.Metal, CFrame.new(0, 3.05, 0) * CFrame.Angles(0, 0, math.pi * 0.5), root, Enum.PartType.Cylinder, "Body")
		-- Bolt Rifle
		makePart(model, "Rifle", Vector3.new(0.28, 0.35, 3.4), leather, Enum.Material.Wood, CFrame.new(0.95, 0.7, -1.25), root, nil, "Deco")
		makePart(model, "Barrel", Vector3.new(0.18, 0.18, 2.0), ironDark, Enum.Material.Metal, CFrame.new(0.95, 0.85, -2.5), root, nil, "Deco")

	elseif archetype == "Juggernaut" then
		maxHP = 420
		guiOffset = 6.2
		-- Heavy armored legs
		makePart(model, "LegL", Vector3.new(1.3, 2.6, 1.3), ironDark, Enum.Material.Metal, CFrame.new(-0.95, -2.2, 0), root, nil, "Body")
		makePart(model, "LegR", Vector3.new(1.3, 2.6, 1.3), ironDark, Enum.Material.Metal, CFrame.new(0.95, -2.2, 0), root, nil, "Body")
		-- Wide riveted boiler suit torso
		makePart(model, "Boiler", Vector3.new(3.6, 3.4, 2.5), ironDark, Enum.Material.DiamondPlate, CFrame.new(0, 0.8, 0), root, nil, "Body")
		makePart(model, "ShoulderL", Vector3.new(1.2, 1.2, 1.8), brass, Enum.Material.Metal, CFrame.new(-2.1, 2.0, 0), root, nil, "ArmorPlate")
		makePart(model, "ShoulderR", Vector3.new(1.2, 1.2, 1.8), brass, Enum.Material.Metal, CFrame.new(2.1, 2.0, 0), root, nil, "ArmorPlate")
		-- Massive Front Armor Shield (ArmorPlate deflects frontal bullets!)
		makePart(model, "FrontShield", Vector3.new(3.8, 3.6, 0.5), brass, Enum.Material.Metal, CFrame.new(0, 0.9, -1.65), root, nil, "ArmorPlate")
		-- Domed WW1 Iron Helm
		makePart(model, "Helm", Vector3.new(1.8, 1.5, 1.8), brass, Enum.Material.Metal, CFrame.new(0, 3.25, 0), root, Enum.PartType.Ball, "ArmorPlate")
		-- Exposed Crimson Furnace Weakspot Vent on Back!
		local vent = makePart(model, "FurnaceVent", Vector3.new(1.6, 1.8, 0.7), Color3.fromRGB(255, 76, 38), Enum.Material.Neon, CFrame.new(0, 1.15, 1.48), root, nil, "Weakspot")
		local vLight = Instance.new("PointLight")
		vLight.Color = Color3.fromRGB(255, 92, 42)
		vLight.Brightness = 3
		vLight.Range = 12
		vLight.Parent = vent
		-- Heavy Suppressive MG
		makePart(model, "HeavyMG", Vector3.new(0.55, 0.65, 4.0), ironDark, Enum.Material.Metal, CFrame.new(1.9, 1.1, -1.75), root, nil, "Deco")

	elseif archetype == "BalloonDrone" then
		maxHP = 160
		guiOffset = 7.4
		-- BioShock Infinite-style striped mini-dirigible balloon envelope
		makePart(model, "Envelope", Vector3.new(5.6, 5.4, 9.2), cream, Enum.Material.Fabric, CFrame.new(0, 3.2, 0), root, Enum.PartType.Ball, "Weakspot")
		makePart(model, "StripeA", Vector3.new(5.85, 5.65, 1.6), oxblood, Enum.Material.Fabric, CFrame.new(0, 3.2, 0), root, Enum.PartType.Ball, "Weakspot")
		makePart(model, "StripeF", Vector3.new(4.9, 4.7, 1.2), oxblood, Enum.Material.Fabric, CFrame.new(0, 3.2, -2.5), root, Enum.PartType.Ball, "Weakspot")
		makePart(model, "StripeR", Vector3.new(4.9, 4.7, 1.2), oxblood, Enum.Material.Fabric, CFrame.new(0, 3.2, 2.5), root, Enum.PartType.Ball, "Weakspot")
		makePart(model, "TailFin", Vector3.new(0.28, 3.2, 2.6), brass, Enum.Material.Metal, CFrame.new(0, 3.2, 4.9), root, nil, "Body")
		-- Rigging struts
		makePart(model, "StrutL", Vector3.new(0.18, 2.4, 0.18), brass, Enum.Material.Metal, CFrame.new(-1.0, 0.5, 0), root, nil, "Deco")
		makePart(model, "StrutR", Vector3.new(0.18, 2.4, 0.18), brass, Enum.Material.Metal, CFrame.new(1.0, 0.5, 0), root, nil, "Deco")
		-- Brass Gondola underneath
		makePart(model, "Gondola", Vector3.new(2.2, 1.5, 3.2), brass, Enum.Material.Metal, CFrame.new(0, -1.2, 0), root, nil, "Body")
		local lamp = makePart(model, "Searchlight", Vector3.new(0.85, 0.85, 0.5), Color3.fromRGB(255, 212, 110), Enum.Material.Neon, CFrame.new(0, -1.4, -1.65), root, Enum.PartType.Ball, "Body")
		local spot = Instance.new("SpotLight")
		spot.Color = Color3.fromRGB(255, 214, 128)
		spot.Brightness = 5
		spot.Range = 54
		spot.Angle = 48
		spot.Face = Enum.NormalId.Front
		spot.Parent = lamp

	else -- ExplosiveRusher
		maxHP = 75
		guiOffset = 4.6
		-- Hunched lean amber-ochre sapper
		makePart(model, "LegL", Vector3.new(0.65, 2.0, 0.7), leather, Enum.Material.Fabric, CFrame.new(-0.42, -1.8, 0), root, nil, "Body")
		makePart(model, "LegR", Vector3.new(0.65, 2.0, 0.7), leather, Enum.Material.Fabric, CFrame.new(0.42, -1.8, 0), root, nil, "Body")
		makePart(model, "Torso", Vector3.new(1.65, 2.2, 1.15), Color3.fromRGB(168, 112, 62), Enum.Material.Fabric, CFrame.new(0, 0.25, -0.25) * CFrame.Angles(math.rad(-14), 0, 0), root, nil, "Body")
		makePart(model, "Hood", Vector3.new(1.05, 1.05, 1.05), ironDark, Enum.Material.Metal, CFrame.new(0, 1.85, -0.6), root, Enum.PartType.Ball, "Weakspot")
		-- Strapped Glowing Powder Keg & Amber Fuse (Weakspot -> explodes immediately!)
		local keg = makePart(model, "PowderKeg", Vector3.new(1.85, 1.65, 1.65), oxblood, Enum.Material.WoodPlanks, CFrame.new(0, 0.75, 0.95) * CFrame.Angles(0, 0, math.pi * 0.5), root, Enum.PartType.Cylinder, "Weakspot")
		local fuse = makePart(model, "LiveFuse", Vector3.new(0.42, 0.9, 0.42), Color3.fromRGB(255, 178, 38), Enum.Material.Neon, CFrame.new(0, 1.95, 1.05), root, nil, "Weakspot")
		local fLight = Instance.new("PointLight")
		fLight.Color = Color3.fromRGB(255, 146, 36)
		fLight.Brightness = 3.2
		fLight.Range = 12
		fLight.Parent = fuse
		local spark = Instance.new("Fire")
		spark.Size = 2.0
		spark.Heat = 4
		spark.Color = Color3.fromRGB(255, 210, 74)
		spark.SecondaryColor = Color3.fromRGB(255, 86, 20)
		spark.Parent = fuse
		local _ = keg
	end

	local bb, barkLbl, stateLbl = createBarkGui(root, guiOffset)
	model.Parent = getEnemiesFolder()
	return model, root, bb, barkLbl, stateLbl, maxHP
end

local function spawnEnemy(archetype: Archetype, spawnPos: Vector3, patrolPoints: { Vector3 }?): EnemyUnit
	local model, root, bb, barkLbl, stateLbl, maxHP = buildEnemyRig(archetype, spawnPos)
	local pts = if patrolPoints and #patrolPoints > 0 then patrolPoints else { spawnPos }
	local unit: EnemyUnit = {
		Id = nextUnitId,
		Archetype = archetype,
		Model = model,
		Root = root,
		BodyParts = weldVisualSnapshot(model),
		BarkLabel = barkLbl,
		BarkBillboard = bb,
		BarkTimer = 0,
		StateBadge = stateLbl,
		HP = maxHP,
		MaxHP = maxHP,
		Alive = true,
		AlertState = "Undetected",
		TimeSinceSeen = 0,
		LastKnownPos = nil,
		PatrolPoints = pts,
		PatrolIdx = 1,
		PatrolWait = rng:NextNumber(0.5, 2.0),
		FacingYaw = 0,
		BaseHoverY = spawnPos.Y,
		BobPhase = rng:NextNumber(0, 6.28),
		FlankDir = if rng:NextNumber() > 0.5 then 1 else -1,
		FlankTimer = rng:NextNumber(2.0, 4.5),
		FireCooldown = rng:NextNumber(0.8, 1.8),
		ReloadTimer = 0,
		ShotsLeft = if archetype == "Juggernaut" then 18 elseif archetype == "Warden" then 6 else 4,
		StunTimer = 0,
		FlashTimer = 0,
		FlinchOffset = Vector3.zero,
		FlinchTimer = 0,
		BarkCooldown = 0,
		FuseLit = false,
		BurnTimer = 0,
	}
	nextUnitId += 1
	table.insert(units, unit)
	unitByModel[model] = unit
	return unit
end

local function fireTracer(fromPos: Vector3, toPos: Vector3, color: Color3, width: number)
	local delta = toPos - fromPos
	local dist = delta.Magnitude
	if dist < 0.2 then
		return
	end
	local beam = Instance.new("Part")
	beam.Size = Vector3.new(width, width, dist)
	beam.Color = color
	beam.Material = Enum.Material.Neon
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Transparency = 0.1
	beam.CFrame = CFrame.lookAt(fromPos + delta * 0.5, toPos)
	beam.Parent = getTracerFolder()

	task.spawn(function()
		local t = 0
		while t < 0.14 and beam.Parent do
			local dt = RunService.Heartbeat:Wait()
			t += dt * math.max(0.25, getWorldTimeScale())
			beam.Transparency = 0.1 + (t / 0.14) * 0.9
		end
		if beam.Parent then
			beam:Destroy()
		end
	end)
	Debris:AddItem(beam, 0.7)
end

local function killEnemy(unit: EnemyUnit, impulseDir: Vector3?)
	if not unit.Alive then
		return
	end
	unit.Alive = false
	unit.BarkBillboard.Enabled = false
	local pos = unit.Root.Position
	local dir = if impulseDir and impulseDir.Magnitude > 0.01 then impulseDir.Unit else Vector3.new(0, 1, 0)

	if unit.Archetype == "ExplosiveRusher" and chemAPI then
		chemAPI.TriggerExplosion(pos, 19, 130, unit.Model)
	elseif unit.Archetype == "BalloonDrone" and chemAPI then
		chemAPI.TriggerExplosion(pos, 13, 60, unit.Model)
	end

	-- Collapse/ragdoll primitive pieces cleanly
	for _, snap in unit.BodyParts do
		if snap.Part.Parent and snap.Part ~= unit.Root then
			snap.Part.Anchored = false
			snap.Part.CanCollide = true
			snap.Part.CanQuery = false
			snap.Part.AssemblyLinearVelocity = dir * rng:NextNumber(8, 20)
				+ Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(6, 16), rng:NextNumber(-10, 10))
			snap.Part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9))
		end
	end

	if chemAPI then
		chemAPI.EnsureRemotes().ChemistryEvent:FireAllClients("EnemyKilled", {
			UnitId = unit.Id,
			Archetype = unit.Archetype,
			Position = pos,
		})
	end

	Debris:AddItem(unit.Model, 4.5)
end

-- Public CombatHit Handler
function EnemyDirector.HandleCombatHit(
	target: Instance,
	hitPos: Vector3,
	damage: number,
	kind: string,
	direction: Vector3?
): boolean
	local cur: Instance? = target
	local unit: EnemyUnit? = nil
	while cur and cur ~= Workspace do
		if unitByModel[cur] then
			unit = unitByModel[cur]
			break
		end
		cur = cur.Parent
	end
	if not unit or not unit.Alive then
		return false
	end

	local zone = target:GetAttribute("HitZone")
	local mult = 1.0
	if zone == "Weakspot" then
		mult = if unit.Archetype == "Juggernaut" then 2.5 else 2.0
	elseif zone == "ArmorPlate" then
		if kind == "Explosion" or kind == "Laser" or kind == "Sawblade" then
			mult = 0.75
		else
			mult = 0.25
			speak(unit, pickRandom(BARKS_ARMOR))
		end
	end

	local finalDmg = damage * mult
	if (kind == "Flare" or kind == "Fire") and unit.Archetype == "BalloonDrone" then
		finalDmg *= 2.0
		unit.BurnTimer = 4.0
	end
	unit.HP -= finalDmg

	-- Visible Red Flash + Knockback Flinch
	unit.FlashTimer = 0.13
	for _, snap in unit.BodyParts do
		if snap.Part.Parent and snap.Part ~= unit.Root then
			snap.Part.Color = Color3.fromRGB(238, 52, 48)
		end
	end
	local rawDelta = unit.Root.Position - hitPos
	local flinchDir = if direction and direction.Magnitude > 0.01
		then direction.Unit
		elseif rawDelta.Magnitude > 0.01 then rawDelta.Unit
		else Vector3.new(0, 0, -1)
	unit.FlinchOffset = Vector3.new(flinchDir.X, 0.25, flinchDir.Z) * 0.95
	unit.FlinchTimer = 0.16

	-- Alert enemy immediately on hit
	if unit.AlertState == "Undetected" then
		unit.AlertState = "Detected"
		unit.TimeSinceSeen = 0
		speak(unit, pickRandom(BARKS_CONTACT))
	end

	if chemAPI then
		chemAPI.EnsureRemotes().ChemistryEvent:FireAllClients("EnemyHit", {
			UnitId = unit.Id,
			Position = hitPos,
			Damage = finalDmg,
			Weakspot = (zone == "Weakspot"),
			Armor = (zone == "ArmorPlate"),
		})
	end

	-- Shooting Explosive Rusher's keg detonates immediately!
	if unit.Archetype == "ExplosiveRusher" and (zone == "Weakspot" or kind == "Flare" or kind == "Fire") then
		unit.HP = 0
	end

	if unit.HP <= 0 then
		killEnemy(unit, flinchDir)
	end
	return true
end

function EnemyDirector.RegisterDecoy(position: Vector3, duration: number)
	local vis = Instance.new("Part")
	vis.Name = "DecoyBeacon"
	vis.Shape = Enum.PartType.Cylinder
	vis.Size = Vector3.new(5.5, 2.2, 2.2)
	vis.Color = Color3.fromRGB(238, 198, 118)
	vis.Material = Enum.Material.Neon
	vis.Transparency = 0.48
	vis.Anchored = true
	vis.CanCollide = false
	vis.CanQuery = false
	vis.CFrame = CFrame.new(position + Vector3.new(0, 2.75, 0)) * CFrame.Angles(0, 0, math.pi * 0.5)
	vis.Parent = getTracerFolder()

	table.insert(activeDecoys, {
		Position = position + Vector3.new(0, 2.0, 0),
		Remaining = duration,
		Visual = vis,
	})

	for _, u in units do
		if u.Alive and (u.Root.Position - position).Magnitude <= 55 then
			u.AlertState = "Detected"
			u.LastKnownPos = position
			speak(u, pickRandom(BARKS_DECOY))
		end
	end
end

function EnemyDirector.TriggerFlashbulb(origin: Vector3, direction: Vector3, maxRange: number, coneDeg: number): number
	local fwd = if direction.Magnitude > 0.01 then direction.Unit else Vector3.new(0, 0, -1)
	local cosHalf = math.cos(math.rad(coneDeg * 0.5))
	local stunned = 0

	for _, u in units do
		if u.Alive then
			local delta = u.Root.Position - origin
			local dist = delta.Magnitude
			if dist <= maxRange and dist > 0.01 then
				local dir = delta.Unit
				if dir:Dot(fwd) >= cosHalf then
					-- Check LOS ignoring enemies, tracers, and Glass/StainedGlass
					local excl: { Instance } = { getEnemiesFolder(), getTracerFolder() }
					for _, plr in Players:GetPlayers() do
						if plr.Character then table.insert(excl, plr.Character) end
					end
					for _, g in CollectionService:GetTagged("Glass") do table.insert(excl, g) end
					for _, g in CollectionService:GetTagged("StainedGlass") do table.insert(excl, g) end
					losParams.FilterDescendantsInstances = excl
					local hit = Workspace:Raycast(origin, delta, losParams)
					if not hit then
						u.StunTimer = 3.5
						u.StateBadge.Text = "BLINDED"
						u.StateBadge.TextColor3 = Color3.fromRGB(255, 240, 148)
						speak(u, pickRandom(BARKS_FLASH), true)
						stunned += 1
					end
				end
			end
		end
	end
	return stunned
end

-- Spawning / Despawning
local function clearAllEnemies()
	for _, u in units do
		if u.Model.Parent then
			u.Model:Destroy()
		end
	end
	table.clear(units)
	table.clear(unitByModel)
	table.clear(triggeredZones)
end

local function parseArchetype(raw: string?): Archetype
	if not raw then return "Warden" end
	local s = string.lower(raw)
	if string.find(s, "jug") then return "Juggernaut" end
	if string.find(s, "balloon") or string.find(s, "drone") or string.find(s, "aero") then return "BalloonDrone" end
	if string.find(s, "rush") or string.find(s, "bomb") or string.find(s, "sapper") or string.find(s, "explos") then return "ExplosiveRusher" end
	return "Warden"
end

local function spawnConfiguredSquad()
	clearAllEnemies()
	local spawns = CollectionService:GetTagged("EnemySpawn")
	if #spawns > 0 then
		for _, sp in spawns do
			local pos = if sp:IsA("BasePart") then sp.Position + Vector3.new(0, 3, 0) elseif sp:IsA("Model") then sp:GetPivot().Position + Vector3.new(0, 3, 0) else Vector3.new(0, 4, 0)
			local archAttr = sp:GetAttribute("Archetype") or sp:GetAttribute("EnemyType") or sp:GetAttribute("Role")
			local arch = parseArchetype(if typeof(archAttr) == "string" then archAttr else sp.Name)
			spawnEnemy(arch, pos, { pos })
		end
	else
		for _, cfg in DEFAULT_SPAWNS do
			spawnEnemy(cfg.Archetype, cfg.Pos, cfg.Patrol)
		end
	end
end

function EnemyDirector.SetEnabled(enabled: boolean)
	if enemiesEnabled == enabled then
		return
	end
	enemiesEnabled = enabled
	Workspace:SetAttribute("EnemiesEnabled", enabled)

	if enabled then
		spawnConfiguredSquad()
	else
		clearAllEnemies()
	end

	if chemAPI then
		chemAPI.EnsureRemotes().EnemyToggleEvent:FireAllClients(enabled)
	end
end

function EnemyDirector.IsEnabled(): boolean
	return enemiesEnabled
end

-- Targeting (Decoy > Nearest Living Player)
local function pickTarget(unit: EnemyUnit): (Vector3?, Player?, boolean, number)
	-- Check active Decoys first (high threat weight!)
	local bestDecoy: DecoyEntry? = nil
	local bestDecoyDist = 55.0
	for _, d in activeDecoys do
		local dist = (d.Position - unit.Root.Position).Magnitude
		if dist < bestDecoyDist then
			bestDecoyDist = dist
			bestDecoy = d
		end
	end
	if bestDecoy then
		return bestDecoy.Position, nil, true, bestDecoyDist
	end

	-- Nearest living player
	local bestPlr: Player? = nil
	local bestPos: Vector3? = nil
	local bestDist = math.huge
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 then
			local d = (hrp.Position - unit.Root.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestPlr = plr
				bestPos = hrp.Position
			end
		end
	end
	return bestPos, bestPlr, false, bestDist
end

local function canSeePoint(unit: EnemyUnit, targetPos: Vector3, maxRange: number): boolean
	local delta = targetPos - unit.Root.Position
	local dist = delta.Magnitude
	if dist > maxRange then
		return false
	end
	local excl: { Instance } = { getEnemiesFolder(), getTracerFolder() }
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(excl, plr.Character) end
	end
	losParams.FilterDescendantsInstances = excl
	local hit = Workspace:Raycast(unit.Root.Position + Vector3.new(0, 1.4, 0), delta, losParams)
	return hit == nil
end

local function stepEnemyUnit(u: EnemyUnit, worldDt: number)
	-- Recover hit flash color
	if u.FlashTimer > 0 then
		u.FlashTimer = math.max(0, u.FlashTimer - worldDt)
		if u.FlashTimer <= 0 then
			for _, snap in u.BodyParts do
				if snap.Part.Parent then
					snap.Part.Color = snap.Color
				end
			end
		end
	end

	-- Recover flinch
	if u.FlinchTimer > 0 then
		u.FlinchTimer = math.max(0, u.FlinchTimer - worldDt)
	else
		u.FlinchOffset = u.FlinchOffset:Lerp(Vector3.zero, math.min(1, worldDt * 14))
	end

	-- Bark cooldowns & fade
	if u.BarkCooldown > 0 then u.BarkCooldown = math.max(0, u.BarkCooldown - worldDt) end
	if u.BarkTimer > 0 then
		u.BarkTimer = math.max(0, u.BarkTimer - worldDt)
		if u.BarkTimer <= 0 then
			u.BarkLabel.Visible = false
		end
	end

	-- Burning damage (Balloon Drone hit by Flare)
	if u.BurnTimer > 0 then
		u.BurnTimer -= worldDt
		u.HP -= 22 * worldDt
		if u.HP <= 0 then
			killEnemy(u, Vector3.new(0, -1, 0))
			return
		end
	end

	-- Flashbulb Stun
	if u.StunTimer > 0 then
		u.StunTimer = math.max(0, u.StunTimer - worldDt)
		local wobble = math.sin(os.clock() * 14) * math.rad(10)
		local cf = CFrame.new(u.Root.Position + u.FlinchOffset) * CFrame.Angles(0, u.FacingYaw, wobble)
		u.Model:PivotTo(cf)
		if u.StunTimer <= 0 then
			u.StateBadge.Text = if u.AlertState == "Detected" then "DETECTED" else ""
		end
		return
	end

	local targetPos, targetPlr, isDecoy, targetDist = pickTarget(u)
	local sightRange = if u.Archetype == "BalloonDrone" then 110 elseif u.Archetype == "Juggernaut" then 75 else 90
	local hasLOS = targetPos ~= nil and canSeePoint(u, targetPos, sightRange)

	-- Strict Binary Stealth: Undetected vs Detected
	if hasLOS and targetPos then
		if u.AlertState == "Undetected" then
			u.AlertState = "Detected"
			if u.Archetype == "ExplosiveRusher" then
				speak(u, pickRandom(BARKS_RUSHER), true)
			elseif isDecoy then
				speak(u, pickRandom(BARKS_DECOY))
			else
				speak(u, pickRandom(BARKS_CONTACT))
			end
		end
		u.TimeSinceSeen = 0
		u.LastKnownPos = targetPos
	elseif u.AlertState == "Detected" then
		u.TimeSinceSeen += worldDt
		if u.TimeSinceSeen >= 14.0 then
			u.AlertState = "Undetected"
			u.LastKnownPos = nil
			speak(u, pickRandom(BARKS_LOST))
		end
	end

	u.StateBadge.Text = if u.AlertState == "Detected" then "!" else ""
	u.StateBadge.TextColor3 = if u.AlertState == "Detected" then Color3.fromRGB(245, 88, 66) else Color3.fromRGB(238, 214, 152)

	u.BobPhase += worldDt
	local curPos = u.Root.Position
	local moveVec = Vector3.zero
	local lookPos = curPos + Vector3.new(-math.sin(u.FacingYaw), 0, -math.cos(u.FacingYaw))

	if u.AlertState == "Undetected" then
		-- Patrol waypoints
		local wp = u.PatrolPoints[u.PatrolIdx]
		local toWp = wp - curPos
		local flat = Vector3.new(toWp.X, 0, toWp.Z)
		if flat.Magnitude < 2.5 then
			u.PatrolWait -= worldDt
			if u.PatrolWait <= 0 then
				u.PatrolIdx = (u.PatrolIdx % #u.PatrolPoints) + 1
				u.PatrolWait = rng:NextNumber(1.2, 2.8)
			end
		else
			local spd = if u.Archetype == "Juggernaut" then 4.5 elseif u.Archetype == "BalloonDrone" then 8.5 else 7.2
			moveVec = flat.Unit * spd * worldDt
			lookPos = wp
		end
	elseif targetPos then
		lookPos = targetPos
		local toTgt = targetPos - curPos
		local flat = Vector3.new(toTgt.X, 0, toTgt.Z)
		local flatUnit = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
		local rightUnit = Vector3.new(-flatUnit.Z, 0, flatUnit.X)

		if u.Archetype == "ExplosiveRusher" then
			-- Charge straight at target and detonate up close
			if not u.FuseLit then
				u.FuseLit = true
				speak(u, pickRandom(BARKS_RUSHER), true)
			end
			moveVec = flatUnit * 21.5 * worldDt
			if targetDist <= 5.5 then
				killEnemy(u, flatUnit)
				return
			end
		elseif u.Archetype == "BalloonDrone" then
			-- Strafe overhead in wide arc
			u.FlankTimer -= worldDt
			if u.FlankTimer <= 0 then
				u.FlankDir = -u.FlankDir
				u.FlankTimer = rng:NextNumber(2.8, 4.8)
			end
			local radialSpeed = if targetDist > 42 then 8.0 elseif targetDist < 22 then -6.0 else 0
			moveVec = (flatUnit * radialSpeed + rightUnit * (u.FlankDir * 10.0)) * worldDt
		elseif u.Archetype == "Juggernaut" then
			-- Slow inexorable advance
			if targetDist > 18 then
				moveVec = flatUnit * 6.8 * worldDt
			end
		else -- Warden Soldier flanks & strafes!
			u.FlankTimer -= worldDt
			if u.FlankTimer <= 0 then
				u.FlankDir = -u.FlankDir
				u.FlankTimer = rng:NextNumber(2.0, 4.0)
				if hasLOS then
					speak(u, pickRandom(BARKS_FLANK))
				end
			end
			local radialSpeed = if targetDist > 38 then 9.5 elseif targetDist < 16 then -7.0 else 0
			moveVec = (flatUnit * radialSpeed + rightUnit * (u.FlankDir * 11.5)) * worldDt
		end

		-- Weapon firing
		if u.Archetype ~= "ExplosiveRusher" and hasLOS and not Workspace:GetAttribute("SafeCrackActive") then
			if u.ReloadTimer > 0 then
				u.ReloadTimer -= worldDt
				if u.ReloadTimer <= 0 then
					u.ShotsLeft = if u.Archetype == "Juggernaut" then 18 elseif u.Archetype == "Warden" then 6 else 4
				end
			else
				u.FireCooldown -= worldDt
				if u.FireCooldown <= 0 then
					u.ShotsLeft -= 1
					local muzzle = curPos + Vector3.new(0, if u.Archetype == "BalloonDrone" then -1.2 else 1.2, 0)
					local spread = if u.Archetype == "Juggernaut" then 3.2 elseif u.Archetype == "BalloonDrone" then 2.4 else 1.9
					local miss = Vector3.new(rng:NextNumber(-spread, spread), rng:NextNumber(-1.0, 1.4), rng:NextNumber(-spread, spread))
					local endPt = targetPos + miss
					local tracerColor = if u.Archetype == "Juggernaut" then Color3.fromRGB(255, 166, 56) elseif u.Archetype == "BalloonDrone" then Color3.fromRGB(255, 224, 118) else Color3.fromRGB(255, 198, 96)
					fireTracer(muzzle, endPt, tracerColor, if u.Archetype == "Juggernaut" then 0.16 else 0.11)

					if not isDecoy and targetPlr and targetPlr.Character then
						local hum = targetPlr.Character:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > 0 and rng:NextNumber() < (if targetDist < 36 then 0.45 else 0.25) then
							local dmg = if u.Archetype == "BalloonDrone" then 8 elseif u.Archetype == "Juggernaut" then 5 else 6
							hum:TakeDamage(dmg)
						end
					end

					if u.ShotsLeft <= 0 then
						u.ReloadTimer = if u.Archetype == "Juggernaut" then 2.8 else 1.9
						speak(u, pickRandom(BARKS_RELOAD))
					else
						u.FireCooldown = if u.Archetype == "Juggernaut" then 0.22 elseif u.Archetype == "BalloonDrone" then 1.05 else 0.62
					end
				end
			end
		end
	end

	-- Smooth facing yaw (Juggernaut turns slowly ~55 deg/s so player can flank its back vent!)
	local desiredDir = lookPos - curPos
	local targetYaw = math.atan2(-desiredDir.X, -desiredDir.Z)
	local yawErr = targetYaw - u.FacingYaw
	if yawErr > math.pi then yawErr -= math.pi * 2 end
	if yawErr < -math.pi then yawErr += math.pi * 2 end
	local maxTurn = math.rad(if u.Archetype == "Juggernaut" then 58 else 210) * worldDt
	u.FacingYaw += math.clamp(yawErr, -maxTurn, maxTurn)

	local nextPos = curPos + moveVec
	if u.Archetype == "BalloonDrone" then
		nextPos = Vector3.new(nextPos.X, u.BaseHoverY + math.sin(u.BobPhase * 1.4) * 1.35, nextPos.Z)
	end
	local finalCF = CFrame.new(nextPos + u.FlinchOffset) * CFrame.Angles(0, u.FacingYaw, 0)
	u.Model:PivotTo(finalCF)
end

function EnemyDirector.init(chemistry: ChemistryAPI?)
	if initialized then
		return
	end
	initialized = true
	chemAPI = chemistry

	-- Default OFF in Quarter starting state!
	enemiesEnabled = false
	Workspace:SetAttribute("EnemiesEnabled", false)

	getEnemiesFolder()
	getTracerFolder()

	-- Listen to external Studio attribute flips
	Workspace:GetAttributeChangedSignal("EnemiesEnabled"):Connect(function()
		local val = Workspace:GetAttribute("EnemiesEnabled")
		if typeof(val) == "boolean" and val ~= enemiesEnabled then
			EnemyDirector.SetEnabled(val)
		end
	end)

	if chemAPI then
		chemAPI.RegisterEnemyHandlers(
			EnemyDirector.HandleCombatHit,
			EnemyDirector.TriggerFlashbulb,
			EnemyDirector.RegisterDecoy
		)
		chemAPI.OnReset(function()
			if enemiesEnabled then
				spawnConfiguredSquad()
			end
		end)

		local r = chemAPI.EnsureRemotes()
		r.EnemyToggleEvent.OnServerEvent:Connect(function(_plr: Player, desired: any)
			if typeof(desired) == "boolean" then
				EnemyDirector.SetEnabled(desired)
			else
				EnemyDirector.SetEnabled(not enemiesEnabled)
			end
		end)
	end

	-- CombatTrigger zones (activate nearby squad if EnemiesEnabled is true!)
	local function checkCombatTriggers()
		if not enemiesEnabled then
			return
		end
		for _, trig in CollectionService:GetTagged("CombatTrigger") do
			if not triggeredZones[trig] and trig:IsA("BasePart") then
				for _, plr in Players:GetPlayers() do
					local char = plr.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					if hrp and hrp:IsA("BasePart") then
						local lp = trig.CFrame:PointToObjectSpace(hrp.Position)
						local h = trig.Size * 0.5
						if math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y + 4 and math.abs(lp.Z) <= h.Z then
							triggeredZones[trig] = true
							if #units == 0 then
								spawnConfiguredSquad()
							else
								for _, u in units do
									if u.Alive and (u.Root.Position - hrp.Position).Magnitude < 90 then
										u.AlertState = "Detected"
										speak(u, pickRandom(BARKS_CONTACT))
									end
								end
							end
							break
						end
					end
				end
			end
		end
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.1)
		local worldDt = clampedDt * getWorldTimeScale()
		if worldDt <= 0 then
			return
		end

		if globalBarkCooldown > 0 then
			globalBarkCooldown = math.max(0, globalBarkCooldown - worldDt)
		end

		-- Tick decoys
		for i = #activeDecoys, 1, -1 do
			local d = activeDecoys[i]
			d.Remaining -= worldDt
			if d.Remaining <= 0 then
				if d.Visual and d.Visual.Parent then
					d.Visual:Destroy()
				end
				table.remove(activeDecoys, i)
			end
		end

		checkCombatTriggers()

		if not enemiesEnabled then
			return
		end

		for i = #units, 1, -1 do
			local u = units[i]
			if not u.Model.Parent then
				unitByModel[u.Model] = nil
				table.remove(units, i)
			elseif u.Alive then
				stepEnemyUnit(u, worldDt)
			end
		end
	end)
end

return EnemyDirector
