--!strict
-- First-person right-hand combat, viewmodel rig, mechanical reloads, ADS/scope,
-- Lewis bipod mount, Heliograph OpticsMath laser, F.E.A.R. impact FX, and procedural audio.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local OpticsMath = require(Shared:WaitForChild("OpticsMath"))

local Models = require(script.Parent.Models)
local Reloads = require(script.Parent.Reloads)

type WeaponData = Weapons.Weapon
type BuiltModel = Models.Built

export type ExternalLeftHandState = {
	holdingDiamond: boolean?,
	holdingLens: boolean?,
	holdingShield: boolean?,
	heldPart: BasePart?,
	hideLeftHand: boolean?,
}

export type CombatDeps = {
	TimeScale: any?,
	ParkourController: any?,
	onStateChanged: ((state: any) -> ())?,
	onBeforeReload: (() -> ())?,
}

type ShellCase = {
	part: Part,
	vel: Vector3,
	angVel: Vector3,
	age: number,
	life: number,
	bounces: number,
	active: boolean,
}

type BeamVisual = {
	part: Part,
	light: PointLight?,
}

type AfterglowItem = {
	part: Part,
	age: number,
	life: number,
	baseTrans: number,
}

local WEAPON_ORDER: { string } = {
	"knife",
	"mauser",
	"akimbo",
	"mp18",
	"annihilator",
	"trenchgun",
	"ross",
	"lewis",
	"heliograph",
}

local KEY_TO_WEAPON: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.One] = "knife",
	[Enum.KeyCode.Two] = "mauser",
	[Enum.KeyCode.Three] = "akimbo",
	[Enum.KeyCode.Four] = "mp18",
	[Enum.KeyCode.Five] = "annihilator",
	[Enum.KeyCode.Six] = "trenchgun",
	[Enum.KeyCode.Seven] = "ross",
	[Enum.KeyCode.Eight] = "lewis",
	[Enum.KeyCode.Nine] = "heliograph",
}

-- Procedural Victorian brass Heliograph viewmodel spec (since Guns.luau does not include it).
local HELIOGRAPH_SPEC: Models.Spec = {
	pieces = {
		{ "c", Vector3.new(0.24, 0.24, 0.72), Vector3.new(0, 0.14, -0.45), nil, "brass", "metal" },
		{ "c", Vector3.new(0.28, 0.28, 0.08), Vector3.new(0, 0.14, -0.14), nil, "copper", "metal" },
		{ "c", Vector3.new(0.29, 0.29, 0.06), Vector3.new(0, 0.14, -0.48), nil, "copper", "metal" },
		{ "c", Vector3.new(0.32, 0.32, 0.1), Vector3.new(0, 0.14, -0.82), nil, "brass", "metal" },
		{ "c", Vector3.new(0.22, 0.22, 0.05), Vector3.new(0, 0.14, -0.87), nil, "spar", "neon", "lens" },
		{ "s", Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 0.14, -0.32), nil, "spar", "neon", "core" },
		{ "b", Vector3.new(0.12, 0.22, 0.26), Vector3.new(0, 0.06, -0.12), nil, "blued", "metal" },
		{ "b", Vector3.new(0.1, 0.32, 0.13), Vector3.new(0, -0.16, 0.05), Vector3.new(-16, 0, 0), "walnut", "wood" },
		{ "b", Vector3.new(0.03, 0.07, 0.18), Vector3.new(0, -0.05, -0.1), nil, "brass", "metal" },
		{ "y", Vector3.new(0.14, 0.08, 0.14), Vector3.new(0, 0.3, -0.36), nil, "brass", "metal" },
		{ "b", Vector3.new(0.08, 0.14, 0.08), Vector3.new(-0.14, 0.14, -0.78), nil, "glass", "glass", "prism" },
		{ "b", Vector3.new(0.03, 0.03, 0.56), Vector3.new(0.13, 0.14, -0.52), nil, "copper", "metal" },
		{ "b", Vector3.new(0.03, 0.03, 0.56), Vector3.new(-0.13, 0.14, -0.52), nil, "copper", "metal" },
		{ "b", Vector3.new(0.06, 0.03, 0.28), Vector3.new(0, 0.29, -0.6), nil, "steel", "metal" },
	},
	grip = CFrame.new(0, -0.14, 0.06),
	fore = CFrame.new(-0.04, -0.04, -0.48),
	muzzle = Vector3.new(0, 0.14, -0.92),
	sight = 0.28,
	hip = CFrame.new(0.56, -0.62, -1.2),
	aim = CFrame.new(0, -0.24, -0.95),
	eject = Vector3.new(0.1, 0.16, -0.2),
}

local MAX_SHELLS = 28
local MAX_AFTERGLOW = 32
local MAX_SCORCH = 72
local GRAVITY = 120
local BASE_FOV = 78
local STANDING_SPEED_THRESHOLD = 1.5
local MOUNT_SEARCH_RANGE = 7.2
local HELIO_TICK_INTERVAL = 0.1
local HELIO_MAX_CHARGE = 6.0
local HELIO_RECHARGE_PER_SEC = 1.8

-- Internal built-in Roblox sounds wrapped in pcall so zero asset-ID errors ever occur.
local SOUND_RECIPES: { [string]: { { id: string, pitch: number, vol: number, delay: number?, dist: number? } } } = {
	mauser = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.85, vol = 0.55 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 1.5, vol = 0.35, delay = 0.015 },
	},
	akimbo = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.92, vol = 0.5 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 1.65, vol = 0.3, delay = 0.015 },
	},
	mp18 = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 1.15, vol = 0.48 },
		{ id = "rbxasset://sounds/button.wav", pitch = 0.55, vol = 0.28 },
	},
	annihilator = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.78, vol = 0.58 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 1.2, vol = 0.32 },
	},
	trenchgun = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.46, vol = 0.85 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 0.58, vol = 0.6, delay = 0.01 },
	},
	ross = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.42, vol = 0.9 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 0.72, vol = 0.65, delay = 0.012 },
	},
	lewis = {
		{ id = "rbxasset://sounds/snap.wav", pitch = 0.56, vol = 0.68 },
		{ id = "rbxasset://sounds/collide.wav", pitch = 0.88, vol = 0.42 },
	},
	knife = {
		{ id = "rbxasset://sounds/button.wav", pitch = 1.9, vol = 0.32 },
	},
	boltBack = { { id = "rbxasset://sounds/button.wav", pitch = 1.3, vol = 0.3 } },
	boltHome = { { id = "rbxasset://sounds/snap.wav", pitch = 1.8, vol = 0.35 } },
	rossBack = { { id = "rbxasset://sounds/button.wav", pitch = 1.05, vol = 0.34 } },
	rossHome = { { id = "rbxasset://sounds/snap.wav", pitch = 1.5, vol = 0.4 } },
	magCatch = { { id = "rbxasset://sounds/button.wav", pitch = 1.75, vol = 0.25 } },
	magOut = { { id = "rbxasset://sounds/collide.wav", pitch = 1.35, vol = 0.25 } },
	magIn = { { id = "rbxasset://sounds/snap.wav", pitch = 1.35, vol = 0.35 } },
	drumIn = { { id = "rbxasset://sounds/snap.wav", pitch = 1.1, vol = 0.4 } },
	panOff = { { id = "rbxasset://sounds/collide.wav", pitch = 0.95, vol = 0.3 } },
	panOn = { { id = "rbxasset://sounds/snap.wav", pitch = 0.85, vol = 0.42 } },
	clipIn = { { id = "rbxasset://sounds/button.wav", pitch = 1.5, vol = 0.28 } },
	clipOut = { { id = "rbxasset://sounds/snap.wav", pitch = 2.0, vol = 0.25 } },
	rounds = { { id = "rbxasset://sounds/button.wav", pitch = 1.95, vol = 0.22 } },
	grab = { { id = "rbxasset://sounds/button.wav", pitch = 0.9, vol = 0.18 } },
	slap = { { id = "rbxasset://sounds/snap.wav", pitch = 1.25, vol = 0.4 } },
	shell = { { id = "rbxasset://sounds/button.wav", pitch = 1.2, vol = 0.28 } },
	pump = { { id = "rbxasset://sounds/collide.wav", pitch = 1.1, vol = 0.4 } },
	clink = { { id = "rbxasset://sounds/electronicpingshort.wav", pitch = 2.4, vol = 0.14 } },
	dryClick = { { id = "rbxasset://sounds/button.wav", pitch = 2.2, vol = 0.28 } },
	beamHum = { { id = "rbxasset://sounds/electronicpingshort.wav", pitch = 0.65, vol = 0.22 } },
	hitTick = { { id = "rbxasset://sounds/snap.wav", pitch = 2.35, vol = 0.24 } },
	headshot = { { id = "rbxasset://sounds/electronicpingshort.wav", pitch = 1.85, vol = 0.32 } },
	glass = { { id = "rbxasset://sounds/collide.wav", pitch = 2.2, vol = 0.42 } },
	wood = { { id = "rbxasset://sounds/collide.wav", pitch = 0.85, vol = 0.32 } },
	metal = { { id = "rbxasset://sounds/electronicpingshort.wav", pitch = 1.55, vol = 0.26 } },
	bipod = { { id = "rbxasset://sounds/collide.wav", pitch = 0.72, vol = 0.45 } },
	none = {},
}

local player = Players.LocalPlayer
local CombatController = {}

local started = false
local deps: CombatDeps = {}
local timeScaleModule: any = nil
local combatHitRemote: RemoteEvent? = nil

local fxFolder: Folder? = nil
local viewFolder: Folder? = nil
local soundFolder: Folder? = nil
local soundGroup: SoundGroup? = nil
local slowEq: EqualizerSoundEffect? = nil
local envReverb: ReverbSoundEffect? = nil
local audioOutputAvailable = false

-- Current weapon & combat state
local weaponId = "mauser"
local ammoByWeapon: { [string]: number } = {}
local reserveByWeapon: { [string]: number } = {}
local fireCooldown = 0
local firingHeld = false
local akimboLeftNext = false
local bloomDeg = 0
local boltBack = 0
local boltSlideAmt = 0
local muzzleFlashTimer = 0
local muzzleLight: PointLight? = nil
local muzzleStar: Part? = nil
local meleeTimer = 0
local meleeSide = 1

-- Reload & action cycle state
local reloading = false
local reloadPhase = 0
local reloadShellsLeft = 0
local reloadDry = false
local reloadCuesFired: { [number]: boolean } = {}
local reloadTossedFired: { [number]: boolean } = {}
local reloadCancelRequested = false

local cycling = false
local cyclePhase = 0
local cycleWeaponId = ""
local cycleDuration = 0.45
local cycleCuesFired: { [number]: boolean } = {}
local cycleEjectFired = false

-- ADS / scope / bipod state
local aiming = false
local aimBlend = 0
local currentFov = BASE_FOV
local bipodMounted = false
local bipodMountPart: BasePart? = nil
local bipodMountTrans = 0

-- Heliograph state
local heliographCharge = HELIO_MAX_CHARGE
local heliographTickAccum = 0
local diamondModeToggle = false
local heliographBeamActive = false
local beamPool: { BeamVisual } = {}
local afterglowPool: { AfterglowItem } = {}
local scorchParts: { Part } = {}
local scorchIndex = 1

-- External left-hand coordination
local externalLeft: ExternalLeftHandState = {}
local beforeReloadCallback: (() -> ())? = nil

-- Viewmodels & hands
local gunBuilt: BuiltModel? = nil
local akimboBuilt: BuiltModel? = nil
local rightHand: BuiltModel? = nil
local leftHand: BuiltModel? = nil

-- Motion / recoil / camera springs
local recoilPitch = 0
local recoilYaw = 0
local recoilKick = 0
local camPunchPitch = 0
local camPunchYaw = 0
local camShake = 0
local swayX = 0
local swayY = 0
local bobPhase = 0
local lastCamLook = -Vector3.zAxis
local lastRenderPos = Vector3.zero
local currentSpreadDeg = 0

-- Shell casing pool
local shells: { ShellCase } = {}
local shellIndex = 1

-- Reticle / telescope overlay GUI
local overlayGui: ScreenGui? = nil
local scopeFrame: Frame? = nil
local hitMarker: Frame? = nil
local hitMarkerTimer = 0
local hitMarkerColor = Color3.fromRGB(255, 240, 210)
local crosshairFrame: Frame? = nil

local connections: { RBXScriptConnection } = {}
local stateEmitTimer = 0

local function rotateGroupAboutCenter(built: BuiltModel, gName: string, rot: CFrame): CFrame
	local parts = built.parts[gName]
	if not parts or #parts == 0 then
		return rot
	end
	local sum = Vector3.zero
	for _, p in parts do
		local w = p:FindFirstChildOfClass("Weld")
		if w then
			sum += w.C0.Position
		end
	end
	local center = sum / #parts
	return CFrame.new(center) * rot * CFrame.new(-center)
end
local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function getWorldScale(): number
	local ts = deps.TimeScale or timeScaleModule
	if typeof(ts) == "table" then
		if typeof(ts.worldScale) == "number" then
			return math.clamp(ts.worldScale, 0.05, 2.0)
		end
		if typeof(ts.getWorldScale) == "function" then
			local ok, val = pcall(ts.getWorldScale)
			if ok and typeof(val) == "number" then
				return math.clamp(val, 0.05, 2.0)
			end
		end
	elseif typeof(ts) == "number" then
		return math.clamp(ts, 0.05, 2.0)
	end
	if workspace:GetAttribute("SlowTimeActive") == true then
		return 0.30
	end
	return 1.0
end

local function getWeapon(id: string?): WeaponData
	local key = id or weaponId
	return Weapons[key] or Weapons.mauser
end

local function getSpec(id: string): Models.Spec
	if id == "heliograph" then
		return HELIOGRAPH_SPEC
	end
	local spec = Models.guns[id]
	if spec then
		return spec
	end
	return Models.guns.mauser
end

local function resolveRemotes()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes then
		local hit = remotes:FindFirstChild("CombatHit")
		if hit and hit:IsA("RemoteEvent") then
			combatHitRemote = hit
		end
	end
end

local function fireCombatHit(payload: { [string]: any })
	if not combatHitRemote then
		resolveRemotes()
	end
	if combatHitRemote then
		pcall(function()
			combatHitRemote:FireServer(payload)
		end)
	end
end

local function setupFolders()
	if not fxFolder or not fxFolder.Parent then
		local existing = workspace:FindFirstChild("CombatFX")
		if existing and existing:IsA("Folder") then
			fxFolder = existing
		else
			local f = Instance.new("Folder")
			f.Name = "CombatFX"
			f.Parent = workspace
			fxFolder = f
		end
	end
	if not viewFolder or not viewFolder.Parent then
		local f = Instance.new("Folder")
		f.Name = "ViewmodelRig"
		f.Parent = workspace.CurrentCamera or workspace
		viewFolder = f
	end
	if not soundFolder or not soundFolder.Parent then
		local f = Instance.new("Folder")
		f.Name = "CombatAudio"
		f.Parent = SoundService
		soundFolder = f
	end
	if not soundGroup or not soundGroup.Parent then
		local g = Instance.new("SoundGroup")
		g.Name = "CombatSFX"
		g.Volume = 1.0
		g.Parent = SoundService
		soundGroup = g

		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = 0
		eq.MidGain = 0
		eq.LowGain = 0
		eq.Parent = g
		slowEq = eq

		local rev = Instance.new("ReverbSoundEffect")
		rev.DecayTime = 0.65
		rev.WetLevel = -18
		rev.DryLevel = 0
		rev.Parent = g
		envReverb = rev

		-- Probe Audio API availability safely (never errors on older Studio flags).
		pcall(function()
			local probe = Instance.new("AudioEqualizer")
			probe:Destroy()
		end)
	end
end

local function updateAcousticSpace(camPos: Vector3)
	if not envReverb then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if player and player.Character then
		table.insert(ignore, player.Character)
	end
	if fxFolder then
		table.insert(ignore, fxFolder)
	end
	params.FilterDescendantsInstances = ignore
	local upHit = workspace:Raycast(camPos, Vector3.yAxis * 26, params)
	if upHit then
		envReverb.DecayTime = 1.45
		envReverb.WetLevel = -10
	else
		envReverb.DecayTime = 0.55
		envReverb.WetLevel = -20
	end
end

function CombatController.playCue(soundName: string, pos: Vector3?, pitchMul: number?, volMul: number?)
	local recipe = SOUND_RECIPES[soundName]
	if not recipe or #recipe == 0 then
		return
	end
	if not soundFolder then
		setupFolders()
	end
	local wScale = getWorldScale()
	local pitchBase = (pitchMul or 1) * (0.96 + math.random() * 0.08) * lerp(0.6, 1.0, wScale)
	local volBase = volMul or 1

	for _, layer in recipe do
		local function trigger()
			pcall(function()
				local s = Instance.new("Sound")
				s.SoundId = layer.id
				s.Volume = math.clamp(layer.vol * volBase, 0, 1.5)
				s.PlaybackSpeed = math.clamp(layer.pitch * pitchBase, 0.25, 4.0)
				s.SoundGroup = soundGroup
				if pos and fxFolder then
					local anchor = Instance.new("Part")
					anchor.Size = Vector3.new(0.1, 0.1, 0.1)
					anchor.Position = pos
					anchor.Anchored = true
					anchor.CanCollide = false
					anchor.CanQuery = false
					anchor.CanTouch = false
					anchor.Transparency = 1
					anchor.Parent = fxFolder
					s.RollOffMaxDistance = layer.dist or 90
					s.Parent = anchor
					s:Play()
					Debris:AddItem(anchor, 1.8)
				else
					s.Parent = soundFolder
					s:Play()
					Debris:AddItem(s, 1.8)
				end
			end)
		end
		if layer.delay and layer.delay > 0 then
			task.delay(layer.delay, trigger)
		else
			trigger()
		end
	end
end

function CombatController.addCameraShake(amount: number)
	camShake = math.min(2.2, camShake + amount)
end

local function createOverlayUI()
	if overlayGui and overlayGui.Parent then
		return
	end
	local pgui = player and player:FindFirstChildOfClass("PlayerGui")
	if not pgui then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatOverlay"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Parent = pgui
	overlayGui = gui

	-- Crisp center reticle (hidden while scoped)
	local ch = Instance.new("Frame")
	ch.Name = "Crosshair"
	ch.AnchorPoint = Vector2.new(0.5, 0.5)
	ch.Position = UDim2.fromScale(0.5, 0.5)
	ch.Size = UDim2.fromOffset(4, 4)
	ch.BackgroundColor3 = Color3.fromRGB(255, 244, 210)
	ch.BorderSizePixel = 0
	ch.Parent = gui
	local chCorner = Instance.new("UICorner")
	chCorner.CornerRadius = UDim.new(1, 0)
	chCorner.Parent = ch
	local chStroke = Instance.new("UIStroke")
	chStroke.Color = Color3.fromRGB(20, 16, 12)
	chStroke.Thickness = 1
	chStroke.Transparency = 0.25
	chStroke.Parent = ch
	crosshairFrame = ch

	-- Hit confirmation X flash
	local hm = Instance.new("Frame")
	hm.Name = "HitMarker"
	hm.AnchorPoint = Vector2.new(0.5, 0.5)
	hm.Position = UDim2.fromScale(0.5, 0.5)
	hm.Size = UDim2.fromOffset(22, 22)
	hm.BackgroundTransparency = 1
	hm.Visible = false
	hm.Parent = gui
	for _, spec in {
		{ pos = UDim2.fromScale(0.18, 0.18), rot = 45 },
		{ pos = UDim2.fromScale(0.82, 0.18), rot = -45 },
		{ pos = UDim2.fromScale(0.18, 0.82), rot = -45 },
		{ pos = UDim2.fromScale(0.82, 0.82), rot = 45 },
	} do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = spec.pos
		bar.Size = UDim2.fromOffset(2, 8)
		bar.Rotation = spec.rot
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.fromRGB(255, 240, 200)
		bar.Parent = hm
	end
	hitMarker = hm

	-- Victorian brass telescope reticle overlay for Ross Mk III Rifle
	local sf = Instance.new("Frame")
	sf.Name = "RossTelescope"
	sf.Size = UDim2.fromScale(1, 1)
	sf.BackgroundTransparency = 1
	sf.Visible = false
	sf.Parent = gui

	local ring = Instance.new("Frame")
	ring.Name = "LensRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.72, 0.72)
	ring.SizeConstraint = Enum.SizeConstraint.RelativeYY
	ring.BackgroundTransparency = 1
	ring.Parent = sf

	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(1, 0)
	rc.Parent = ring

	local maskStroke = Instance.new("UIStroke")
	maskStroke.Color = Color3.fromRGB(10, 9, 8)
	maskStroke.Thickness = 600
	maskStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	maskStroke.Parent = ring

	local brassBezel = Instance.new("Frame")
	brassBezel.AnchorPoint = Vector2.new(0.5, 0.5)
	brassBezel.Position = UDim2.fromScale(0.5, 0.5)
	brassBezel.Size = UDim2.fromScale(0.73, 0.73)
	brassBezel.SizeConstraint = Enum.SizeConstraint.RelativeYY
	brassBezel.BackgroundTransparency = 1
	brassBezel.Parent = sf
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = brassBezel
	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(182, 140, 68)
	bStroke.Thickness = 6
	bStroke.Parent = brassBezel

	-- Hairlines + Victorian range stadia
	local hLine = Instance.new("Frame")
	hLine.AnchorPoint = Vector2.new(0.5, 0.5)
	hLine.Position = UDim2.fromScale(0.5, 0.5)
	hLine.Size = UDim2.new(1, 0, 0, 2)
	hLine.BackgroundColor3 = Color3.fromRGB(18, 16, 14)
	hLine.BorderSizePixel = 0
	hLine.Parent = ring

	local vLine = Instance.new("Frame")
	vLine.AnchorPoint = Vector2.new(0.5, 0.5)
	vLine.Position = UDim2.fromScale(0.5, 0.5)
	vLine.Size = UDim2.new(0, 2, 1, 0)
	vLine.BackgroundColor3 = Color3.fromRGB(18, 16, 14)
	vLine.BorderSizePixel = 0
	vLine.Parent = ring

	for _, frac in { 0.56, 0.62, 0.68, 0.74 } do
		local tick = Instance.new("Frame")
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.fromScale(0.5, frac)
		tick.Size = UDim2.fromOffset(if frac == 0.62 or frac == 0.74 then 28 else 16, 2)
		tick.BackgroundColor3 = Color3.fromRGB(18, 16, 14)
		tick.BorderSizePixel = 0
		tick.Parent = ring
	end

	local scopeLabel = Instance.new("TextLabel")
	scopeLabel.AnchorPoint = Vector2.new(0.5, 1)
	scopeLabel.Position = UDim2.fromScale(0.5, 0.86)
	scopeLabel.Size = UDim2.fromOffset(220, 22)
	scopeLabel.BackgroundTransparency = 1
	scopeLabel.Font = Enum.Font.Antique
	scopeLabel.TextSize = 16
	scopeLabel.TextColor3 = Color3.fromRGB(220, 185, 110)
	scopeLabel.Text = "WARNER & SWASEY · 5x"
	scopeLabel.Parent = sf

	scopeFrame = sf
end

local function flashHitMarker(isHeadshot: boolean)
	hitMarkerTimer = 0.14
	hitMarkerColor = if isHeadshot then Color3.fromRGB(255, 200, 82) else Color3.fromRGB(255, 244, 215)
	if hitMarker then
		for _, child in hitMarker:GetChildren() do
			if child:IsA("Frame") then
				child.BackgroundColor3 = hitMarkerColor
			end
		end
		hitMarker.Visible = true
	end
	CombatController.playCue(if isHeadshot then "headshot" else "hitTick")
end

local function initShellPool()
	if not fxFolder or #shells > 0 then
		return
	end
	for i = 1, MAX_SHELLS do
		local p = Instance.new("Part")
		p.Name = "ShellCase_" .. i
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.12, 0.04, 0.04)
		p.Color = Color3.fromRGB(196, 152, 68)
		p.Material = Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Parent = fxFolder
		table.insert(shells, {
			part = p,
			vel = Vector3.zero,
			angVel = Vector3.zero,
			age = 0,
			life = 3.5,
			bounces = 0,
			active = false,
		})
	end
end

local function ejectShell(id: string, gunRootCF: CFrame)
	local caseDef = Reloads.case[id]
	if not caseDef or not fxFolder then
		return
	end
	initShellPool()
	local s = shells[shellIndex]
	shellIndex = (shellIndex % #shells) + 1

	local spec = getSpec(id)
	local ejectPos = gunRootCF:PointToWorldSpace(spec.eject or Vector3.new(0.1, 0.14, -0.3))
	s.part.Size = caseDef.size
	s.part.Color = if caseDef.hull then Color3.fromRGB(158, 36, 26) else Color3.fromRGB(204, 158, 72)
	s.part.Transparency = 0
	s.part.CFrame = CFrame.new(ejectPos) * gunRootCF.Rotation
	local jitter = Vector3.new((math.random() - 0.5) * 3, (math.random() - 0.5) * 2.5, (math.random() - 0.5) * 2)
	s.vel = gunRootCF:VectorToWorldSpace(caseDef.way + jitter)
	s.angVel = Vector3.new(math.random(-28, 28), math.random(-24, 24), math.random(-32, 32))
	s.age = 0
	s.life = 4.2
	s.bounces = 0
	s.active = true
end

local function tossGroupProp(groupName: string, localVel: Vector3)
	if not gunBuilt or not fxFolder then
		return
	end
	local parts = gunBuilt.parts[groupName]
	if not parts or #parts == 0 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Tossed_" .. groupName
	local cloneRoot: BasePart? = nil
	for _, src in parts do
		local c = src:Clone()
		for _, ch in c:GetChildren() do
			if ch:IsA("JointInstance") then
				ch:Destroy()
			end
		end
		c.Anchored = false
		c.CanCollide = true
		c.CanQuery = false
		c.CanTouch = false
		c.LocalTransparencyModifier = 0
		c.AssemblyLinearVelocity = cam.CFrame:VectorToWorldSpace(localVel)
		c.AssemblyAngularVelocity = Vector3.new(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12))
		c.Parent = model
		if not cloneRoot then
			cloneRoot = c
		end
	end
	model.Parent = fxFolder
	Debris:AddItem(model, 4.5)
end

local function spawnImpactFX(hitPart: BasePart?, hitPos: Vector3, hitNormal: Vector3, isGunBeam: boolean?)
	if not fxFolder then
		return
	end
	local wScale = getWorldScale()
	local isGlass = hitPart ~= nil and (OpticsMath.hasTag(hitPart, "Glass") or OpticsMath.hasTag(hitPart, "StainedGlass"))
	local isWood = hitPart ~= nil and (OpticsMath.hasTag(hitPart, "Wood") or hitPart.Material == Enum.Material.Wood or hitPart.Material == Enum.Material.WoodPlanks)
	local isMetal = hitPart ~= nil and (OpticsMath.hasTag(hitPart, "Metal") or hitPart.Material == Enum.Material.Metal or hitPart.Material == Enum.Material.DiamondPlate or hitPart.Material == Enum.Material.CorrodedMetal)
	local isStone = hitPart ~= nil and (OpticsMath.hasTag(hitPart, "Stone") or hitPart.Material == Enum.Material.Concrete or hitPart.Material == Enum.Material.Brick or hitPart.Material == Enum.Material.Slate or hitPart.Material == Enum.Material.Cobblestone)

	local anchor = Instance.new("Part")
	anchor.Name = "ImpactFX"
	anchor.Size = Vector3.new(0.12, 0.12, 0.12)
	anchor.CFrame = CFrame.lookAt(hitPos, hitPos + hitNormal)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = fxFolder

	if isGlass then
		local tint = if hitPart then hitPart.Color else Color3.fromRGB(220, 240, 248)
		for _ = 1, 7 do
			local shard = Instance.new("WedgePart")
			shard.Size = Vector3.new(0.06, 0.22 + math.random() * 0.24, 0.18 + math.random() * 0.22)
			shard.Color = tint
			shard.Material = Enum.Material.Glass
			shard.Transparency = 0.25
			shard.CFrame = CFrame.new(hitPos + hitNormal * 0.12)
			shard.Anchored = false
			shard.CanCollide = true
			shard.CanQuery = false
			shard.CanTouch = false
			local spread = Vector3.new(math.random(-12, 12), math.random(2, 14), math.random(-12, 12))
			shard.AssemblyLinearVelocity = (hitNormal * 10 + spread) * math.max(0.35, wScale)
			shard.AssemblyAngularVelocity = Vector3.new(math.random(-20, 20), math.random(-20, 20), math.random(-20, 20))
			shard.Parent = fxFolder
			Debris:AddItem(shard, 1.8 / math.max(0.3, wScale))
		end
		if not isGunBeam then
			CombatController.playCue("glass", hitPos)
		end
	elseif isWood then
		for _ = 1, 5 do
			local chip = Instance.new("Part")
			chip.Size = Vector3.new(0.06, 0.08, 0.28 + math.random() * 0.22)
			chip.Color = if hitPart then hitPart.Color else Color3.fromRGB(115, 72, 42)
			chip.Material = Enum.Material.Wood
			chip.CFrame = CFrame.new(hitPos + hitNormal * 0.1)
			chip.Anchored = false
			chip.CanCollide = false
			chip.CanQuery = false
			chip.AssemblyLinearVelocity = (hitNormal * 12 + Vector3.new(math.random(-10, 10), math.random(3, 12), math.random(-10, 10))) * math.max(0.35, wScale)
			chip.AssemblyAngularVelocity = Vector3.new(math.random(-18, 18), math.random(-18, 18), math.random(-18, 18))
			chip.Parent = fxFolder
			Debris:AddItem(chip, 1.1 / math.max(0.3, wScale))
		end
		if not isGunBeam then
			CombatController.playCue("wood", hitPos)
		end
	elseif isMetal or isStone then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 185), Color3.fromRGB(255, 130, 42))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
		pe.Lifetime = NumberRange.new(0.14 / math.max(0.3, wScale), 0.34 / math.max(0.3, wScale))
		pe.Speed = NumberRange.new(10 * wScale, 28 * wScale)
		pe.SpreadAngle = Vector2.new(55, 55)
		pe.Acceleration = Vector3.new(0, -45 * wScale, 0)
		pe.Rate = 0
		pe.Parent = anchor
		pe:Emit(if isMetal then 16 else 9)
		if isMetal and not isGunBeam then
			CombatController.playCue("metal", hitPos)
		end
	else
		-- Paper/dust puff (classic F.E.A.R. gunfight debris)
		for _ = 1, 3 do
			local sheet = Instance.new("Part")
			sheet.Size = Vector3.new(0.24, 0.01, 0.32)
			sheet.Color = Color3.fromRGB(238, 228, 200)
			sheet.Material = Enum.Material.SmoothPlastic
			sheet.CFrame = CFrame.new(hitPos + hitNormal * 0.15)
			sheet.Anchored = false
			sheet.CanCollide = false
			sheet.CanQuery = false
			sheet.AssemblyLinearVelocity = (hitNormal * 6 + Vector3.new(math.random(-6, 6), math.random(4, 10), math.random(-6, 6))) * math.max(0.35, wScale)
			sheet.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
			sheet.Parent = fxFolder
			Debris:AddItem(sheet, 1.5 / math.max(0.3, wScale))
		end
	end

	-- Puff of dust/smoke
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(
		if isWood then Color3.fromRGB(165, 130, 92) else Color3.fromRGB(190, 182, 168)
	)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1.15) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(0.35 / math.max(0.3, wScale), 0.7 / math.max(0.3, wScale))
	dust.Speed = NumberRange.new(2 * wScale, 7 * wScale)
	dust.SpreadAngle = Vector2.new(45, 45)
	dust.Rate = 0
	dust.Parent = anchor
	dust:Emit(5)

	Debris:AddItem(anchor, 1.4 / math.max(0.3, wScale))
end

local function stampScorch(pos: Vector3, normal: Vector3, size: number)
	if not fxFolder then
		return
	end
	local part = scorchParts[scorchIndex]
	if not part then
		part = Instance.new("Part")
		part.Name = "ScorchMark"
		part.Color = Color3.fromRGB(18, 15, 12)
		part.Material = Enum.Material.Slate
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = fxFolder
		scorchParts[scorchIndex] = part
	end
	scorchIndex = (scorchIndex % MAX_SCORCH) + 1
	part.Size = Vector3.new(size, size, 0.03)
	part.Transparency = 0.2
	part.CFrame = CFrame.lookAt(pos + normal * 0.025, pos + normal)
end

local function spawnTracer(fromPos: Vector3, toPos: Vector3, color: Color3?)
	if not fxFolder then
		return
	end
	local dist = (toPos - fromPos).Magnitude
	if dist < 0.5 then
		return
	end
	local p = Instance.new("Part")
	p.Name = "Tracer"
	p.Size = Vector3.new(0.055, 0.055, math.min(dist, 22))
	p.Color = color or Color3.fromRGB(255, 226, 150)
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 0.15
	p.CFrame = CFrame.lookAt(fromPos:Lerp(toPos, 0.35), toPos)
	p.Parent = fxFolder

	local wScale = getWorldScale()
	local life = math.clamp(0.08 / math.max(0.25, wScale), 0.06, 0.35)
	Debris:AddItem(p, life)
	task.spawn(function()
		local elapsed = 0
		while elapsed < life and p.Parent do
			elapsed += RunService.RenderStepped:Wait()
			local alpha = math.clamp(elapsed / life, 0, 1)
			p.Transparency = 0.15 + alpha * 0.85
			local travel = fromPos:Lerp(toPos, math.clamp(0.25 + alpha * 0.75, 0, 1))
			p.CFrame = CFrame.lookAt(travel, toPos)
		end
	end)
end

local function getOrCreateBeamVisual(index: number): BeamVisual
	local bv = beamPool[index]
	if bv and bv.part.Parent then
		return bv
	end
	setupFolders()
	local part = Instance.new("Part")
	part.Name = "HelioBeam_" .. index
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = fxFolder
	local light: PointLight? = nil
	if index <= 12 then
		local pl = Instance.new("PointLight")
		pl.Range = 14
		pl.Brightness = 0
		pl.Parent = part
		light = pl
	end
	bv = { part = part, light = light }
	beamPool[index] = bv
	return bv
end

local function hideBeamPool()
	for _, bv in beamPool do
		if bv.part.Parent then
			bv.part.Transparency = 1
			if bv.light then
				bv.light.Brightness = 0
			end
		end
	end
end

local function spawnAfterglow(fromPos: Vector3, toPos: Vector3, color: Color3, width: number)
	if not fxFolder then
		return
	end
	local len = (toPos - fromPos).Magnitude
	if len < 0.4 then
		return
	end
	if #afterglowPool >= MAX_AFTERGLOW then
		local oldest = table.remove(afterglowPool, 1)
		if oldest and oldest.part.Parent then
			oldest.part:Destroy()
		end
	end
	local p = Instance.new("Part")
	p.Name = "HelioAfterglow"
	p.Size = Vector3.new(width * 0.65, width * 0.65, len)
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = 0.55
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = CFrame.lookAt((fromPos + toPos) * 0.5, toPos)
	p.Parent = fxFolder
	table.insert(afterglowPool, { part = p, age = 0, life = 0.55, baseTrans = 0.55 })
end

local function rebuildViewmodel()
	setupFolders()
	if gunBuilt then
		gunBuilt.model:Destroy()
		gunBuilt = nil
	end
	if akimboBuilt then
		akimboBuilt.model:Destroy()
		akimboBuilt = nil
	end
	if not viewFolder then
		return
	end

	local spec = getSpec(weaponId)
	gunBuilt = Models.build("RightWeapon_" .. weaponId, spec, viewFolder)

	-- Hide transient reload props and bipod by default.
	for _, hiddenGroup in { "clip", "rounds", "shell", "bipod" } do
		Models.setGroupVisible(gunBuilt, hiddenGroup, false)
	end
	if weaponId == "lewis" and bipodMounted then
		Models.setGroupVisible(gunBuilt, "bipod", true)
	end

	if weaponId == "akimbo" then
		local leftSpec = table.clone(spec)
		leftSpec.hip = CFrame.new(-0.72, -0.6, -1.45)
		akimboBuilt = Models.build("LeftWeapon_akimbo", leftSpec, viewFolder)
		for _, hiddenGroup in { "clip", "rounds", "shell" } do
			Models.setGroupVisible(akimboBuilt, hiddenGroup, false)
		end
	end

	if not rightHand or not rightHand.model.Parent then
		rightHand = Models.hand("RightHand", false, viewFolder)
	end
	if not leftHand or not leftHand.model.Parent then
		leftHand = Models.hand("LeftHand", true, viewFolder)
	end

	if not muzzleStar or not muzzleStar.Parent then
		local ms = Instance.new("Part")
		ms.Name = "MuzzleFlashStar"
		ms.Shape = Enum.PartType.Ball
		ms.Size = Vector3.new(0.45, 0.45, 0.45)
		ms.Color = Color3.fromRGB(255, 224, 140)
		ms.Material = Enum.Material.Neon
		ms.Anchored = true
		ms.CanCollide = false
		ms.CanQuery = false
		ms.CanTouch = false
		ms.CastShadow = false
		ms.Transparency = 1
		ms.Parent = viewFolder
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 210, 130)
		pl.Range = 14
		pl.Brightness = 0
		pl.Parent = ms
		muzzleStar = ms
		muzzleLight = pl
	end

	-- Reset open-bolt position per weapon definition.
	local boltSpec = Reloads.bolt[weaponId]
	local mag = ammoByWeapon[weaponId] or 0
	if boltSpec then
		boltSlideAmt = if boltSpec.open then (if mag > 0 then 1 else 0) else (if boltSpec.hold and mag == 0 then 1 else 0)
	else
		boltSlideAmt = 0
	end
end

function CombatController.getIgnoredInstances(): { Instance }
	local list: { Instance } = {}
	if player and player.Character then
		table.insert(list, player.Character)
	end
	if viewFolder then
		table.insert(list, viewFolder)
	end
	if fxFolder then
		table.insert(list, fxFolder)
	end
	if externalLeft.heldPart and externalLeft.heldPart.Parent then
		table.insert(list, externalLeft.heldPart)
	end
	return list
end

local function makeRaycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.FilterDescendantsInstances = CombatController.getIgnoredInstances()
	return params
end

local function getPlayerPlanarSpeedAndGrounded(): (number, boolean)
	local char = player and player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hrp:IsA("BasePart") then
		return 0, true
	end
	local v = hrp.AssemblyLinearVelocity
	local planar = Vector2.new(v.X, v.Z).Magnitude
	local grounded = true
	if deps.ParkourController and typeof(deps.ParkourController.getState) == "function" then
		local ok, pst = pcall(deps.ParkourController.getState)
		if ok and pst and typeof(pst.grounded) == "boolean" then
			grounded = pst.grounded
		end
	elseif hum then
		grounded = hum.FloorMaterial ~= Enum.Material.Air
	end
	return planar, grounded
end

local function computeCurrentSpreadDeg(w: WeaponData): number
	if w.mode == "melee" or w.mode == "beam" then
		return 0
	end
	local planarSpeed, grounded = getPlayerPlanarSpeedAndGrounded()
	local isMoving = planarSpeed >= STANDING_SPEED_THRESHOLD
	local spread = 0

	if w.id == "trenchgun" then
		spread = if aiming then w.spread.aim else w.spread.hip
	elseif not isMoving and grounded then
		-- Pinpoint unscoped accuracy when standing still!
		spread = if w.scope and aiming then w.spread.aim else 0
	elseif w.runSpread and (isMoving or not grounded) then
		-- Only Ross Mk III Rifle and Lewis Gun suffer run/air penalty.
		spread = w.runSpread + (if not grounded then 2.5 else 0)
	else
		-- All other guns retain crisp run-and-gun accuracy.
		spread = 0
	end

	spread += bloomDeg
	if bipodMounted and w.mount then
		spread *= w.mount.spread
	end
	return spread
end

local function applySpreadToDir(dir: Vector3, spreadDeg: number): Vector3
	if spreadDeg <= 0.001 then
		return dir.Unit
	end
	local rad = math.rad(spreadDeg)
	local r = math.sqrt(math.random()) * math.tan(rad)
	local theta = math.random() * math.pi * 2
	local ref = if math.abs(dir.Y) > 0.92 then Vector3.xAxis else Vector3.yAxis
	local right = dir:Cross(ref).Unit
	local up = right:Cross(dir).Unit
	return (dir + right * (math.cos(theta) * r) + up * (math.sin(theta) * r)).Unit
end

local function findNearestMountCover(): BasePart?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = MOUNT_SEARCH_RANGE
	for _, inst in CollectionService:GetTagged("MountCover") do
		if inst:IsA("BasePart") then
			local d = (inst.Position - cam.CFrame.Position).Magnitude
			if d < bestDist then
				bestDist = d
				best = inst
			end
		end
	end
	return best
end

local function toggleBipodMount()
	if weaponId ~= "lewis" then
		return
	end
	if bipodMounted then
		bipodMounted = false
		bipodMountPart = nil
		bipodMountTrans = 0.28
		if gunBuilt then
			Models.setGroupVisible(gunBuilt, "bipod", false)
		end
		CombatController.playCue("bipod", nil, 1.15, 0.7)
		return
	end
	local cover = findNearestMountCover()
	if cover then
		bipodMounted = true
		bipodMountPart = cover
		bipodMountTrans = 0.30
		if gunBuilt then
			Models.setGroupVisible(gunBuilt, "bipod", true)
		end
		CombatController.playCue("bipod", nil, 0.9, 1.0)
	else
		CombatController.playCue("dryClick", nil, 0.8)
	end
end

local function isEnemyPart(part: BasePart): (boolean, boolean, Model?)
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model ~= (player and player.Character) then
		local hum = model:FindFirstChildOfClass("Humanoid")
		local isEnemy = CollectionService:HasTag(model, "Enemy") or hum ~= nil
		if isEnemy then
			local isHead = string.find(string.lower(part.Name), "head") ~= nil
				or CollectionService:HasTag(part, "Weakspot")
			return true, isHead, model
		end
	end
	return false, false, nil
end

local function applyDamageFallback(model: Model, dmg: number)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		-- Authoritative damage runs on server via CombatHit; keep client clean without double-damage.
		if not combatHitRemote then
			pcall(function()
				hum:TakeDamage(dmg)
			end)
		end
	end
end

local function castBallisticRay(w: WeaponData, origin: Vector3, dir: Vector3, muzzleWorldPos: Vector3)
	local params = makeRaycastParams()
	local maxBodies = w.pierceBodies or 0
	local maxWood = w.pierceWood or 0
	local bodiesPierced = 0
	local woodPierced = 0
	local remaining = w.reach
	local curOrigin = origin
	local endTracer = origin + dir * math.min(w.reach, 260)

	local hitsAllowed = 1 + maxBodies + maxWood
	for _ = 1, hitsAllowed do
		local result = workspace:Raycast(curOrigin, dir * remaining, params)
		if not result then
			break
		end
		local hitPart = if result.Instance:IsA("BasePart") then result.Instance else nil
		endTracer = result.Position
		if not hitPart then
			break
		end

		local dist = (result.Position - origin).Magnitude
		local dmg = w.damage
		if w.falloff then
			local t = math.clamp((dist - w.falloff.from) / math.max(w.falloff.to - w.falloff.from, 1e-4), 0, 1)
			dmg *= 1 + (w.falloff.least - 1) * t
		end

		local enemyHit, isHead, enemyModel = isEnemyPart(hitPart)
		if enemyHit and isHead then
			dmg *= w.headshot
		end
		if enemyHit and enemyModel then
			flashHitMarker(isHead)
			applyDamageFallback(enemyModel, dmg)
		end

		spawnImpactFX(hitPart, result.Position, result.Normal, false)
		stampScorch(result.Position, result.Normal, 0.22)

		fireCombatHit({
			weaponId = w.id,
			kind = "bullet",
			origin = origin,
			hitPos = result.Position,
			hitNormal = result.Normal,
			hitPart = hitPart,
			damage = dmg,
			distance = dist,
			isHeadshot = isHead,
			force = w.force or 1.0,
			breaksCover = w.breaksCover == true,
		})

		local canPierceWood = woodPierced < maxWood and OpticsMath.hasTag(hitPart, "Wood")
		local canPierceBody = bodiesPierced < maxBodies and enemyHit
		local isGlass = OpticsMath.hasTag(hitPart, "Glass") or OpticsMath.hasTag(hitPart, "StainedGlass")
		local traveled = (result.Position - curOrigin).Magnitude
		if canPierceWood or canPierceBody or isGlass then
			if canPierceWood then
				woodPierced += 1
			elseif canPierceBody then
				bodiesPierced += 1
			end
			local newFilter = params.FilterDescendantsInstances
			table.insert(newFilter, hitPart)
			params.FilterDescendantsInstances = newFilter
			curOrigin = result.Position + dir * 0.08
			remaining -= traveled + 0.08
			if remaining <= 1 then
				break
			end
		else
			break
		end
	end

	spawnTracer(muzzleWorldPos, endTracer, if w.id == "ross" then Color3.fromRGB(255, 244, 200) else nil)
end

local function emitMuzzleFX(w: WeaponData, muzzleCF: CFrame)
	local feel = Reloads.feel[w.id]
	if feel and muzzleStar and muzzleLight then
		muzzleFlashTimer = 0.045
		muzzleStar.CFrame = muzzleCF * CFrame.Angles(0, 0, math.random() * math.pi * 2)
		local sz = 0.28 * feel.flash
		muzzleStar.Size = Vector3.new(sz, sz, sz)
		muzzleStar.Transparency = 0.1
		muzzleLight.Brightness = feel.light * 0.65
		muzzleLight.Range = 10 + feel.light * 1.4
	end
	if fxFolder then
		local anchor = Instance.new("Part")
		anchor.Size = Vector3.new(0.1, 0.1, 0.1)
		anchor.CFrame = muzzleCF
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Parent = fxFolder
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(210, 205, 192))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0.95) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		local wScale = getWorldScale()
		smoke.Lifetime = NumberRange.new(0.28 / math.max(0.3, wScale), 0.55 / math.max(0.3, wScale))
		smoke.Speed = NumberRange.new(2 * wScale, 6 * wScale)
		smoke.SpreadAngle = Vector2.new(25, 25)
		smoke.Rate = 0
		smoke.Parent = anchor
		smoke:Emit(if w.id == "trenchgun" then 7 else 3)
		Debris:AddItem(anchor, 1.0 / math.max(0.3, wScale))
	end
end

local function startCycle(w: WeaponData)
	local act = Reloads.cycle[w.id]
	if not act then
		return
	end
	cycling = true
	cyclePhase = 0
	cycleWeaponId = w.id
	cycleDuration = if w.id == "trenchgun" and firingHeld and w.slamInterval
		then w.slamInterval
		else math.max(w.interval, 0.42)
	cycleCuesFired = {}
	cycleEjectFired = false
end

function CombatController.isLeftHandBusy(): boolean
	if weaponId == "akimbo" then
		return true
	end
	if reloading then
		return true
	end
	if cycling and cycleWeaponId == "trenchgun" then
		return true
	end
	if bipodMountTrans > 0.01 then
		return true
	end
	return false
end

local function emitState()
	if deps.onStateChanged then
		deps.onStateChanged(CombatController.getState())
	end
end

function CombatController.reload(): boolean
	local w = getWeapon(weaponId)
	if not w.reload or w.reload.kind == "cell" or w.mode == "melee" then
		return false
	end
	if reloading then
		return false
	end
	local cur = ammoByWeapon[weaponId] or 0
	local res = reserveByWeapon[weaponId] or 0
	if cur >= w.magazine or res <= 0 then
		return false
	end

	-- Let LeftHandDevices gently release held Levitator object so reload never soft-locks.
	if beforeReloadCallback then
		pcall(beforeReloadCallback)
	elseif deps.onBeforeReload then
		pcall(deps.onBeforeReload)
	end

	aiming = false
	cycling = false
	reloading = true
	reloadPhase = 0
	reloadDry = (cur == 0)
	reloadShellsLeft = math.min(w.magazine - cur, res)
	reloadCuesFired = {}
	reloadTossedFired = {}
	reloadCancelRequested = false
	emitState()
	return true
end

function CombatController.fireOnce(): boolean
	local cam = workspace.CurrentCamera
	if not cam then
		return false
	end
	local w = getWeapon(weaponId)

	-- Allow interrupting Trench Gun shell reload cleanly once >= 1 shell is loaded.
	if reloading then
		if w.id == "trenchgun" and (ammoByWeapon[weaponId] or 0) > 0 then
			reloadCancelRequested = true
		end
		return false
	end
	if cycling or fireCooldown > 0 then
		return false
	end

	if w.mode == "melee" then
		fireCooldown = w.interval
		meleeTimer = 0.28
		meleeSide = -meleeSide
		CombatController.playCue("knife")
		local params = makeRaycastParams()
		local result = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * w.reach, params)
		if result and result.Instance:IsA("BasePart") then
			local hitPart = result.Instance
			local enemyHit, isHead, enemyModel = isEnemyPart(hitPart)
			local dmg = w.damage
			if enemyHit and enemyModel then
				-- Silent backstab bonus when striking behind target.
				local targetRoot = enemyModel:FindFirstChild("HumanoidRootPart")
				if targetRoot and targetRoot:IsA("BasePart") and cam.CFrame.LookVector:Dot(targetRoot.CFrame.LookVector) > 0.35 then
					dmg *= 2.5
				end
				flashHitMarker(isHead or dmg > w.damage)
				applyDamageFallback(enemyModel, dmg)
			end
			spawnImpactFX(hitPart, result.Position, result.Normal, false)
			fireCombatHit({
				weaponId = w.id,
				kind = "melee",
				origin = cam.CFrame.Position,
				hitPos = result.Position,
				hitNormal = result.Normal,
				hitPart = hitPart,
				damage = dmg,
				distance = (result.Position - cam.CFrame.Position).Magnitude,
				isHeadshot = isHead,
				force = 0.8,
			})
		end
		return true
	end

	if w.mode == "beam" then
		-- Heliograph fires continuously in updateHeliograph; fireOnce signals readiness.
		return heliographCharge > 0.05
	end

	local mag = ammoByWeapon[weaponId] or 0
	if mag <= 0 then
		CombatController.playCue("dryClick")
		fireCooldown = 0.22
		CombatController.reload()
		return false
	end

	ammoByWeapon[weaponId] = mag - 1
	local interval = w.interval
	if w.id == "trenchgun" and firingHeld and w.slamInterval then
		interval = w.slamInterval
	end
	if bipodMounted and w.mount then
		interval *= w.mount.rate
	end
	fireCooldown = interval

	local useLeftAkimbo = false
	if w.id == "akimbo" then
		useLeftAkimbo = akimboLeftNext
		akimboLeftNext = not akimboLeftNext
	end

	local shooter = if useLeftAkimbo and akimboBuilt then akimboBuilt else gunBuilt
	local muzzleCF = if shooter
		then shooter.root.CFrame * CFrame.new(shooter.spec.muzzle)
		else cam.CFrame * CFrame.new(0.4, -0.3, -1.6)

	local spreadDeg = computeCurrentSpreadDeg(w)
	currentSpreadDeg = spreadDeg
	local origin = cam.CFrame.Position
	local forward = cam.CFrame.LookVector

	for _ = 1, w.pellets do
		local dir = applySpreadToDir(forward, spreadDeg)
		castBallisticRay(w, origin, dir, muzzleCF.Position)
	end

	-- Bloom, recoil, view punch & audio
	local recScale = if bipodMounted and w.mount then w.mount.recoil else 1.0
	bloomDeg = math.min(5.0, bloomDeg + w.spread.bloom * recScale)
	recoilPitch += w.recoil.up * recScale
	recoilYaw += (math.random() - 0.5) * 2 * w.recoil.side * recScale
	recoilKick += w.recoil.kick * recScale

	local feel = Reloads.feel[w.id]
	if feel then
		camPunchPitch += feel.punch * 0.55 * recScale
		camPunchYaw += (math.random() - 0.5) * 0.9 * feel.punch * 0.25 * recScale
		camShake = math.min(1.8, camShake + feel.shake * recScale)
	end

	emitMuzzleFX(w, muzzleCF)
	CombatController.playCue(w.id)

	-- Bolt blowback & casing ejection
	local boltSpec = Reloads.bolt[w.id]
	local nextMag = ammoByWeapon[weaponId] or 0
	if boltSpec then
		boltBack = 1.0
		boltSlideAmt = if boltSpec.open then (if nextMag > 0 then 1 else 0) else (if boltSpec.hold and nextMag == 0 then 1 else 0)
		if shooter then
			ejectShell(w.id, shooter.root.CFrame)
		end
	elseif Reloads.cycle[w.id] then
		startCycle(w)
	end

	emitState()
	return true
end

function CombatController.equipWeapon(idOrIndex: string | number)
	local targetId: string? = nil
	if typeof(idOrIndex) == "number" then
		targetId = WEAPON_ORDER[math.clamp(math.floor(idOrIndex), 1, #WEAPON_ORDER)]
	elseif Weapons[idOrIndex] then
		targetId = idOrIndex
	end
	if not targetId or targetId == weaponId then
		return
	end

	if bipodMounted then
		bipodMounted = false
		bipodMountPart = nil
		bipodMountTrans = 0
	end
	reloading = false
	cycling = false
	aiming = false
	firingHeld = false
	heliographBeamActive = false
	hideBeamPool()

	weaponId = targetId
	bloomDeg = 0
	fireCooldown = 0.16
	rebuildViewmodel()
	CombatController.playCue("grab", nil, 1.15, 0.7)
	emitState()
end

function CombatController.cycleWeapon(dir: number)
	local curIdx = table.find(WEAPON_ORDER, weaponId) or 1
	local nextIdx = ((curIdx - 1 + dir) % #WEAPON_ORDER) + 1
	CombatController.equipWeapon(WEAPON_ORDER[nextIdx])
end

function CombatController.toggleDiamondMode(): boolean
	diamondModeToggle = not diamondModeToggle
	CombatController.playCue("dryClick", nil, if diamondModeToggle then 1.8 else 1.2)
	emitState()
	return diamondModeToggle
end

function CombatController.setExternalLeftHandState(state: ExternalLeftHandState)
	externalLeft = state
end

function CombatController.setBeforeReloadCallback(fn: (() -> ())?)
	beforeReloadCallback = fn
end

function CombatController.getMuzzleWorldCFrame(): CFrame
	local cam = workspace.CurrentCamera
	if gunBuilt then
		return gunBuilt.root.CFrame * CFrame.new(gunBuilt.spec.muzzle)
	end
	return if cam then cam.CFrame * CFrame.new(0.4, -0.3, -1.6) else CFrame.new()
end

function CombatController.getState()
	local w = getWeapon(weaponId)
	local busyReason: string? = nil
	if weaponId == "akimbo" then
		busyReason = "Akimbo"
	elseif reloading then
		busyReason = "Reloading"
	elseif cycling and cycleWeaponId == "trenchgun" then
		busyReason = "Pumping"
	elseif bipodMountTrans > 0.01 then
		busyReason = "Mounting"
	end
	return {
		weaponId = weaponId,
		weaponName = w.name,
		ammo = ammoByWeapon[weaponId] or 0,
		maxAmmo = w.magazine,
		reserve = reserveByWeapon[weaponId] or 0,
		isReloading = reloading,
		isPumping = cycling and cycleWeaponId == "trenchgun",
		isAiming = aiming,
		isScoped = aiming and w.scope == true and aimBlend > 0.75,
		isMounted = bipodMounted,
		leftHandBusy = CombatController.isLeftHandBusy(),
		busyReason = busyReason,
		diamondMode = diamondModeToggle or externalLeft.holdingDiamond == true,
		heliographCharge = heliographCharge,
		heliographMax = HELIO_MAX_CHARGE,
		spreadDeg = currentSpreadDeg,
		weapons = WEAPON_ORDER,
	}
end

local function updateHeliograph(dt: number, worldDt: number)
	local cam = workspace.CurrentCamera
	if weaponId ~= "heliograph" or not firingHeld or reloading or not cam then
		heliographBeamActive = false
		hideBeamPool()
		heliographCharge = math.min(HELIO_MAX_CHARGE, heliographCharge + HELIO_RECHARGE_PER_SEC * dt)
		return
	end
	if heliographCharge <= 0.02 then
		heliographBeamActive = false
		hideBeamPool()
		return
	end

	heliographBeamActive = true
	heliographCharge = math.max(0, heliographCharge - dt)

	local w = getWeapon("heliograph")
	local useDiamond = diamondModeToggle or externalLeft.holdingDiamond == true
	local holdingLens = externalLeft.holdingLens == true
	local muzzleWorld = CombatController.getMuzzleWorldCFrame().Position

	local ignore = CombatController.getIgnoredInstances()
	-- Note: we intentionally keep OpticsLens / DiamondFilter out of exclude list if it's in world;
	-- when held by left hand we trigger lens/diamond boost right at the beam origin cleanly.
	local segments = OpticsMath.trace(cam.CFrame.Position, cam.CFrame.LookVector, {
		maxBounces = 10,
		maxSegments = 32,
		maxLength = w.reach,
		initialColor = if holdingLens then Color3.fromRGB(255, 245, 198) else OpticsMath.DEFAULT_COLOR,
		initialWidth = if holdingLens then 0.2 else 0.24,
		initialIntensity = if holdingLens then 2.25 else 1.0,
		initialCanIgnite = holdingLens,
		diamondMode = useDiamond,
		ignore = ignore,
		fireReceiverEvents = true,
	})

	-- Render neon beam segments
	local usedCount = 0
	for i, seg in segments do
		usedCount += 1
		local drawFrom = if i == 1 and not useDiamond then muzzleWorld else seg.from
		if i <= 7 and useDiamond and (seg.from - cam.CFrame.Position).Magnitude < 0.5 then
			drawFrom = muzzleWorld
		end
		local length = (seg.to - drawFrom).Magnitude
		if length > 0.05 then
			local bv = getOrCreateBeamVisual(usedCount)
			local thickness = math.clamp(seg.width * (0.85 + 0.15 * math.sin(os.clock() * 48 + i)), 0.06, 2.2)
			bv.part.Size = Vector3.new(thickness, thickness, length)
			bv.part.Color = seg.color
			bv.part.Transparency = 0.08
			bv.part.CFrame = CFrame.lookAt((drawFrom + seg.to) * 0.5, seg.to)
			if bv.light then
				bv.light.Color = seg.color
				bv.light.Brightness = math.min(4.5, seg.intensity * 1.4)
				bv.light.Range = 10 + seg.width * 18
			end
			if math.random() < 0.35 then
				spawnAfterglow(drawFrom, seg.to, seg.color, thickness)
			end
		end
	end
	for i = usedCount + 1, #beamPool do
		local bv = beamPool[i]
		if bv.part.Parent then
			bv.part.Transparency = 1
			if bv.light then
				bv.light.Brightness = 0
			end
		end
	end

	-- Authoritative damage & ignition ticks at 10 Hz scaled by worldDt
	heliographTickAccum += worldDt
	if heliographTickAccum >= HELIO_TICK_INTERVAL then
		heliographTickAccum -= HELIO_TICK_INTERVAL
		CombatController.playCue("beamHum", nil, if useDiamond then 1.35 else 1.0, 0.55)
		local hitAnyEnemy = false
		local hitHead = false
		for _, seg in segments do
			local hitPart = seg.hitPart
			local hitPos = seg.hitPos
			local hitNormal = seg.hitNormal
			if hitPart and hitPos and hitNormal then
				local totalDist = seg.distance or (hitPos - cam.CFrame.Position).Magnitude
				local tickDmg = OpticsMath.computeBeamDamage(w.damage, seg.intensity, totalDist)
				local enemyHit, isHead, enemyModel = isEnemyPart(hitPart)
				if enemyHit and enemyModel then
					hitAnyEnemy = true
					if isHead then
						hitHead = true
					end
					applyDamageFallback(enemyModel, tickDmg)
				end
				if seg.canIgnite or seg.intensity >= 1.5 then
					stampScorch(hitPos, hitNormal, 0.35)
					spawnImpactFX(hitPart, hitPos, hitNormal, true)
				end
				fireCombatHit({
					weaponId = "heliograph",
					kind = if useDiamond then "diamond" else "beam",
					origin = seg.from,
					hitPos = hitPos,
					hitNormal = hitNormal,
					hitPart = hitPart,
					damage = tickDmg,
					distance = totalDist,
					isHeadshot = isHead,
					canIgnite = seg.canIgnite,
					beamColor = seg.color,
					intensity = seg.intensity,
					isReceiver = seg.isReceiver,
					receiverMatched = seg.receiverMatched,
				})
			end
		end
		if hitAnyEnemy then
			flashHitMarker(hitHead)
		end
	end
end

local function updateReload(dt: number)
	local w = getWeapon(weaponId)
	local rel = w.reload
	if not reloading or not rel then
		return
	end
	local action = Reloads.reload[weaponId]
	if not action then
		reloading = false
		return
	end

	local prevPhase = reloadPhase
	if rel.kind == "magazine" then
		local dur = if reloadPhase < 1 then rel.seconds else (rel.cock or 0.35)
		reloadPhase += dt / math.max(dur, 0.08)
		if prevPhase < 1 and reloadPhase >= 1 then
			local take = math.min(w.magazine - (ammoByWeapon[weaponId] or 0), reserveByWeapon[weaponId] or 0)
			ammoByWeapon[weaponId] = (ammoByWeapon[weaponId] or 0) + take
			reserveByWeapon[weaponId] = (reserveByWeapon[weaponId] or 0) - take
			if not reloadDry then
				reloading = false
				emitState()
				return
			end
		end
		if reloadPhase >= 2 then
			reloading = false
			emitState()
		end
	else
		-- clip or shell: 0-1 lead, 1-2 load, 2-3 close action
		local dur = if reloadPhase < 1 then (rel.lead or 0.3)
			elseif reloadPhase < 2 then rel.seconds
			else (rel.cock or 0.35)
		reloadPhase += dt / math.max(dur, 0.08)

		if rel.kind == "shell" and prevPhase < 1.9 and reloadPhase >= 1.9 then
			if (ammoByWeapon[weaponId] or 0) < w.magazine and (reserveByWeapon[weaponId] or 0) > 0 then
				ammoByWeapon[weaponId] = (ammoByWeapon[weaponId] or 0) + 1
				reserveByWeapon[weaponId] = (reserveByWeapon[weaponId] or 0) - 1
				reloadShellsLeft -= 1
				emitState()
			end
		end
		if rel.kind == "shell" and reloadPhase >= 2.0 then
			if reloadShellsLeft > 0 and not reloadCancelRequested and (reserveByWeapon[weaponId] or 0) > 0 then
				reloadPhase = 1.0
				reloadCuesFired = {}
			end
		end
		if rel.kind == "clip" and prevPhase < 2 and reloadPhase >= 2 then
			local take = math.min(w.magazine - (ammoByWeapon[weaponId] or 0), reserveByWeapon[weaponId] or 0)
			ammoByWeapon[weaponId] = (ammoByWeapon[weaponId] or 0) + take
			reserveByWeapon[weaponId] = (reserveByWeapon[weaponId] or 0) - take
			emitState()
		end
		if reloadPhase >= 3 then
			reloading = false
			reloadCancelRequested = false
			emitState()
		end
	end

	-- Fire mechanical reload audio cues & toss empty clips/mags
	for i, cue in action.cues do
		if not reloadCuesFired[i] and reloadPhase >= cue[1] then
			reloadCuesFired[i] = true
			CombatController.playCue(cue[2])
			if cue[3] then
				camShake = math.min(1.2, camShake + cue[3] * 0.06)
			end
		end
	end
	if action.tossed then
		for i, item in action.tossed do
			if not reloadTossedFired[i] and reloadPhase >= item[1] then
				reloadTossedFired[i] = true
				tossGroupProp(item[2], item[3])
			end
		end
	end
end

local function updateCycle(dt: number)
	if not cycling then
		return
	end
	local action = Reloads.cycle[cycleWeaponId]
	if not action then
		cycling = false
		return
	end
	cyclePhase += dt / math.max(cycleDuration, 0.2)
	for i, cue in action.cues do
		if not cycleCuesFired[i] and cyclePhase >= cue[1] then
			cycleCuesFired[i] = true
			CombatController.playCue(cue[2])
			if cue[3] then
				camShake = math.min(1.2, camShake + cue[3] * 0.05)
			end
		end
	end
	if action.eject and not cycleEjectFired and cyclePhase >= action.eject then
		cycleEjectFired = true
		if gunBuilt then
			ejectShell(cycleWeaponId, gunBuilt.root.CFrame)
		end
	end
	if cyclePhase >= 1 then
		cycling = false
	end
end

local function updateShellsAndAfterglow(worldDt: number)
	local params = makeRaycastParams()
	for _, s in shells do
		if not s.active then
			continue
		end
		s.age += worldDt
		if s.age >= s.life then
			s.active = false
			s.part.Transparency = 1
			continue
		end
		local pos = s.part.Position
		s.vel += Vector3.new(0, -GRAVITY * worldDt, 0)
		local step = s.vel * worldDt
		local hit = workspace:Raycast(pos, step, params)
		if hit then
			local n = hit.Normal
			s.vel = (s.vel - 2 * s.vel:Dot(n) * n) * 0.48
			s.angVel *= 0.6
			s.bounces += 1
			pos = hit.Position + n * 0.03
			if s.bounces <= 2 then
				CombatController.playCue("clink", pos, 0.9 + math.random() * 0.35, 0.7)
			end
		else
			pos += step
		end
		local rot = CFrame.Angles(s.angVel.X * worldDt, s.angVel.Y * worldDt, s.angVel.Z * worldDt)
		s.part.CFrame = CFrame.new(pos) * s.part.CFrame.Rotation * rot
		if s.age > s.life - 0.8 then
			s.part.Transparency = math.clamp((s.age - (s.life - 0.8)) / 0.8, 0, 1)
		end
	end

	for i = #afterglowPool, 1, -1 do
		local item = afterglowPool[i]
		item.age += worldDt
		if item.age >= item.life or not item.part.Parent then
			if item.part.Parent then
				item.part:Destroy()
			end
			table.remove(afterglowPool, i)
		else
			item.part.Transparency = item.baseTrans + (1 - item.baseTrans) * (item.age / item.life)
		end
	end
end

local function resolveAnchorCF(anchorName: string, built: BuiltModel, isRight: boolean): CFrame
	local spec = built.spec
	if anchorName == "grip" then
		return built.root.CFrame * spec.grip
	elseif anchorName == "fore" then
		if spec.fore then
			local grpCF = CFrame.new()
			if spec.foreGroup and built.groups[spec.foreGroup] then
				grpCF = built.groups[spec.foreGroup].weld.C0
			end
			return built.root.CFrame * grpCF * spec.fore
		end
		return built.root.CFrame * (if isRight then spec.grip else CFrame.new(-0.28, -0.36, 0.1))
	elseif anchorName == "belt" then
		return built.root.CFrame * CFrame.new(-0.55, -0.78, 0.25)
	end
	local weaponAnchors = Reloads.anchors[weaponId]
	local anchor = weaponAnchors and weaponAnchors[anchorName]
	if anchor then
		local grpCF = CFrame.new()
		if anchor.group and built.groups[anchor.group] then
			grpCF = built.groups[anchor.group].weld.C0
		end
		return built.root.CFrame * grpCF * CFrame.new(anchor.at)
	end
	return built.root.CFrame * spec.grip
end

local function onRenderStepped(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if viewFolder and viewFolder.Parent ~= cam then
		viewFolder.Parent = cam
	end
	if not gunBuilt then
		rebuildViewmodel()
	end

	local w = getWeapon(weaponId)
	local wScale = getWorldScale()
	local worldDt = dt * wScale

	-- Update Slow-Time audio filter
	if slowEq then
		slowEq.HighGain = lerp(slowEq.HighGain, if wScale < 0.7 then -14 else 0, math.min(1, dt * 10))
		slowEq.MidGain = lerp(slowEq.MidGain, if wScale < 0.7 then -4 else 0, math.min(1, dt * 10))
	end

	-- Cooldowns & timers
	fireCooldown = math.max(0, fireCooldown - dt)
	bloomDeg = math.max(0, bloomDeg - dt * 5.2)
	boltBack = math.max(0, boltBack - dt * 14)
	bipodMountTrans = math.max(0, bipodMountTrans - dt)
	meleeTimer = math.max(0, meleeTimer - dt)
	camShake = math.max(0, camShake - dt * 5.5)

	-- Auto-unmount Lewis Gun if moved far away from cover
	if bipodMounted and bipodMountPart then
		if not bipodMountPart.Parent or (bipodMountPart.Position - cam.CFrame.Position).Magnitude > MOUNT_SEARCH_RANGE + 2.5 then
			bipodMounted = false
			bipodMountPart = nil
			if gunBuilt then
				Models.setGroupVisible(gunBuilt, "bipod", false)
			end
			emitState()
		end
	end

	-- Continuous auto/slamfire handling
	if firingHeld and not reloading and (w.mode == "auto" or (w.mode == "pump" and w.slamInterval ~= nil)) then
		CombatController.fireOnce()
	end

	updateReload(dt)
	updateCycle(dt)
	updateHeliograph(dt, worldDt)
	updateShellsAndAfterglow(worldDt)

	-- Update recoil & camera springs
	local settle = w.recoil.settle
	local damp = math.exp(-settle * dt)
	recoilPitch *= damp
	recoilYaw *= damp
	recoilKick *= damp
	camPunchPitch *= math.exp(-12 * dt)
	camPunchYaw *= math.exp(-12 * dt)

	-- Sway from camera look delta & walk bob
	local lookVec = cam.CFrame.LookVector
	local lookDelta = lookVec - lastCamLook
	lastCamLook = lookVec
	local camRightDelta = lookDelta:Dot(cam.CFrame.RightVector)
	local camUpDelta = lookDelta:Dot(cam.CFrame.UpVector)
	swayX = lerp(swayX, math.clamp(-camRightDelta * 1.4, -0.14, 0.14), math.min(1, dt * 12))
	swayY = lerp(swayY, math.clamp(-camUpDelta * 1.4, -0.14, 0.14), math.min(1, dt * 12))

	local planarSpeed, grounded = getPlayerPlanarSpeedAndGrounded()
	if planarSpeed > 1.5 and grounded then
		bobPhase += dt * (6 + planarSpeed * 0.28)
	else
		bobPhase += dt * 1.6
	end
	local bobAmp = if aiming then 0.006 else (if planarSpeed > 1.5 and grounded then 0.032 else 0.008)
	local bobCF = CFrame.new(math.cos(bobPhase * 0.5) * bobAmp, math.abs(math.sin(bobPhase * 0.5)) * bobAmp * 0.85, 0)

	-- Smooth ADS blend & FOV
	local canAim = (w.aimFov ~= nil) and not reloading
	local targetAim = if aiming and canAim then 1 else 0
	aimBlend = lerp(aimBlend, targetAim, math.min(1, dt * 13))
	local targetFov = if targetAim == 1 and w.aimFov then w.aimFov else BASE_FOV
	currentFov = lerp(currentFov, targetFov, math.min(1, dt * 11))
	cam.FieldOfView = currentFov

	-- Ross scope overlay + steadying breath sway
	local scoped = w.scope == true and aimBlend > 0.72
	if scopeFrame then
		scopeFrame.Visible = scoped
	end
	if crosshairFrame then
		crosshairFrame.Visible = not scoped
	end
	if hitMarker then
		if hitMarkerTimer > 0 then
			hitMarkerTimer -= dt
			hitMarker.Visible = true
		else
			hitMarker.Visible = false
		end
	end

	-- Position viewmodel rig
	if gunBuilt then
		local spec = gunBuilt.spec
		Models.setVisible(gunBuilt, not scoped)

		local hipCF = spec.hip
		local aimCF = spec.aim or hipCF
		local baseCF = hipCF:Lerp(aimCF, aimBlend)

		-- Reload or cycle animation pose
		local animPose = CFrame.new()
		local activeAction = if reloading then Reloads.reload[weaponId]
			elseif cycling then Reloads.cycle[cycleWeaponId]
			else nil
		local activePhase = if reloading then reloadPhase else cyclePhase

		if reloading and Reloads.present[weaponId] then
			local p = Reloads.present[weaponId]
			local presentBlend = math.sin(math.clamp(reloadPhase / 2.2, 0, 1) * math.pi)
			animPose *= CFrame.new(p * presentBlend * 0.6)
		end
		if activeAction then
			animPose *= Reloads.sample(activeAction.pose, activePhase)
		end

		-- Melee slash arc
		local slashCF = CFrame.new()
		if meleeTimer > 0 then
			local t = 1 - (meleeTimer / 0.28)
			local arc = math.sin(t * math.pi)
			slashCF = CFrame.new(-arc * 0.55 * meleeSide, -arc * 0.12, -arc * 0.42)
				* CFrame.Angles(math.rad(-arc * 22), math.rad(arc * 68 * meleeSide), math.rad(arc * 45 * meleeSide))
		end

		local recoilCF = CFrame.new(0, 0, recoilKick)
			* CFrame.Angles(math.rad(recoilPitch), math.rad(recoilYaw), math.rad(recoilYaw * 0.8))

		local swayCF = CFrame.new(swayX * (1 - aimBlend * 0.75), swayY * (1 - aimBlend * 0.75), 0)
		if bipodMounted then
			swayCF *= CFrame.new(0, -0.03, 0.04)
		end

		local shakeCF = CFrame.new(
			(math.random() - 0.5) * camShake * 0.035,
			(math.random() - 0.5) * camShake * 0.035,
			0
		) * CFrame.Angles(math.rad(camPunchPitch * 0.15), math.rad(camPunchYaw * 0.15), 0)

		gunBuilt.root.CFrame = cam.CFrame * baseCF * bobCF * swayCF * animPose * slashCF * recoilCF * shakeCF

		-- Animate moving groups (bolt, mag, clip, rounds, shell, pump, hammer, Heliograph prism)
		for gName, gData in gunBuilt.groups do
			if activeAction and activeAction.groups[gName] then
				gData.weld.C0 = gData.rest * Reloads.sample(activeAction.groups[gName], activePhase)
			elseif gName == "bolt" and Reloads.bolt[weaponId] then
				local travel = Reloads.bolt[weaponId].travel
				local slide = math.clamp(boltSlideAmt + boltBack * 0.9, 0, 1)
				if Reloads.bolt[weaponId].open then
					slide = math.clamp(boltSlideAmt - boltBack * 0.95, 0, 1)
				end
				gData.weld.C0 = gData.rest * CFrame.new(0, 0, slide * travel)
			elseif gName == "prism" and weaponId == "heliograph" then
				local targetRot = if (diamondModeToggle or externalLeft.holdingDiamond == true) then math.rad(45) else 0
				gData.weld.C0 = gData.rest * rotateGroupAboutCenter(gunBuilt, gName, CFrame.Angles(0, targetRot, targetRot * 0.5))
			elseif gName == "core" and weaponId == "heliograph" then
				local spin = if heliographBeamActive then os.clock() * 8 else os.clock() * 1.4
				gData.weld.C0 = gData.rest * rotateGroupAboutCenter(gunBuilt, gName, CFrame.Angles(0, spin, spin * 0.5))
			else
				gData.weld.C0 = gData.rest
			end

			if gName == "bipod" and weaponId == "lewis" then
				Models.setGroupVisible(gunBuilt, "bipod", bipodMounted)
			elseif activeAction and activeAction.shown and activeAction.shown[gName] then
				Models.setGroupVisible(gunBuilt, gName, Reloads.inside(activeAction.shown[gName], activePhase))
			elseif activeAction and activeAction.hidden and activeAction.hidden[gName] then
				Models.setGroupVisible(gunBuilt, gName, not Reloads.inside(activeAction.hidden[gName], activePhase))
			elseif gName == "clip" or gName == "rounds" or gName == "shell" then
				Models.setGroupVisible(gunBuilt, gName, false)
			end
		end

		-- Akimbo left pistol
		if akimboBuilt then
			Models.setVisible(akimboBuilt, true)
			local leftRecoil = if akimboLeftNext then CFrame.new() else recoilCF
			akimboBuilt.root.CFrame = cam.CFrame * akimboBuilt.spec.hip * bobCF * swayCF * animPose * leftRecoil
		end

		-- Gloved right & left hands
		if rightHand then
			Models.setVisible(rightHand, not scoped)
			if activeAction and activeAction.right then
				local a, b, alpha = Reloads.reach(activeAction.right, activePhase, "grip")
				rightHand.root.CFrame = resolveAnchorCF(a, gunBuilt, true):Lerp(resolveAnchorCF(b, gunBuilt, true), alpha)
			else
				rightHand.root.CFrame = gunBuilt.root.CFrame * spec.grip
			end
		end

		if leftHand then
			local hideForDevice = externalLeft.hideLeftHand == true and not CombatController.isLeftHandBusy()
			if akimboBuilt then
				Models.setVisible(leftHand, not scoped)
				leftHand.root.CFrame = akimboBuilt.root.CFrame * akimboBuilt.spec.grip
			elseif hideForDevice or scoped then
				Models.setVisible(leftHand, false)
			elseif activeAction and activeAction.left then
				Models.setVisible(leftHand, true)
				local a, b, alpha = Reloads.reach(activeAction.left, activePhase, "fore")
				leftHand.root.CFrame = resolveAnchorCF(a, gunBuilt, false):Lerp(resolveAnchorCF(b, gunBuilt, false), alpha)
			elseif spec.fore then
				Models.setVisible(leftHand, true)
				leftHand.root.CFrame = resolveAnchorCF("fore", gunBuilt, false)
			else
				Models.setVisible(leftHand, false)
			end
		end
	end

	-- Muzzle flash fade
	if muzzleFlashTimer > 0 and muzzleStar and muzzleLight then
		muzzleFlashTimer -= dt
		if muzzleFlashTimer <= 0 then
			muzzleStar.Transparency = 1
			muzzleLight.Brightness = 0
		end
	end

	-- Periodic acoustic check & HUD state broadcast
	if (cam.CFrame.Position - lastRenderPos).Magnitude > 6 then
		lastRenderPos = cam.CFrame.Position
		updateAcousticSpace(lastRenderPos)
	end
	stateEmitTimer += dt
	if stateEmitTimer >= 0.1 then
		stateEmitTimer = 0
		emitState()
	end
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		firingHeld = true
		local w = getWeapon(weaponId)
		if w.mode ~= "beam" then
			CombatController.fireOnce()
		end
		return
	end

	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local kc = input.KeyCode
	local mappedWeapon = KEY_TO_WEAPON[kc]
	if mappedWeapon then
		CombatController.equipWeapon(mappedWeapon)
	elseif kc == Enum.KeyCode.Q or kc == Enum.KeyCode.Z then
		local w = getWeapon(weaponId)
		if w.aimFov then
			aiming = not aiming
			emitState()
		end
	elseif kc == Enum.KeyCode.R then
		CombatController.reload()
	elseif kc == Enum.KeyCode.F then
		toggleBipodMount()
	elseif kc == Enum.KeyCode.X then
		if weaponId == "heliograph" then
			CombatController.toggleDiamondMode()
		end
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		firingHeld = false
	end
end

function CombatController.start(passedDeps: CombatDeps?)
	if started then
		return
	end
	started = true
	deps = passedDeps or {}
	if deps.onBeforeReload then
		beforeReloadCallback = deps.onBeforeReload
	end

	-- Optional dynamic lookup of TimeScale if not passed via deps
	if not deps.TimeScale then
		local tsInst = Shared:FindFirstChild("TimeScale")
		if tsInst and tsInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, tsInst)
			if ok then
				timeScaleModule = mod
			end
		end
	end

	-- Initialize ammo pools from Weapons.luau
	for id, w in Weapons do
		ammoByWeapon[id] = w.magazine
		reserveByWeapon[id] = w.reserve
	end

	resolveRemotes()
	setupFolders()
	createOverlayUI()
	rebuildViewmodel()

	table.insert(connections, UserInputService.InputBegan:Connect(onInputBegan))
	table.insert(connections, UserInputService.InputEnded:Connect(onInputEnded))
	table.insert(connections, RunService.RenderStepped:Connect(onRenderStepped))

	if player then
		table.insert(connections, player.CharacterAdded:Connect(function()
			bipodMounted = false
			bipodMountPart = nil
			reloading = false
			cycling = false
			aiming = false
			for id, w in Weapons do
				ammoByWeapon[id] = w.magazine
				reserveByWeapon[id] = w.reserve
			end
			createOverlayUI()
			rebuildViewmodel()
			emitState()
		end))
	end

	emitState()
end

function CombatController.destroy()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	hideBeamPool()
	if viewFolder then
		viewFolder:Destroy()
		viewFolder = nil
	end
	if overlayGui then
		overlayGui:Destroy()
		overlayGui = nil
	end
	started = false
end

return CombatController
