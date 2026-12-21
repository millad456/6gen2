--!strict
-- Single-button RMB Left-Hand Device system + E-key Pickup/Interact for 6gen2.
-- Devices: SlowTime, Levitator, Grapple, Flare, Flashbulb, Decoy, Bouncer.
-- Strictly respects CombatController.isLeftHandBusy().

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Models = require(script.Parent.Models)
local CombatController = require(script.Parent.CombatController)

export type DeviceInfo = {
	id: string,
	name: string,
}

export type LeftHandDeps = {
	TimeScale: any?,
	ParkourController: any?,
	handlesChronoVisuals: boolean?,
	onStateChanged: ((state: any) -> ())?,
	onPickup: ((kind: string, part: BasePart) -> ())?,
}

type Projectile = {
	kind: "flare" | "flashbulb" | "bouncer" | "sawblade" | "grappleHook",
	part: Part,
	pos: Vector3,
	vel: Vector3,
	age: number,
	life: number,
	bounces: number,
	maxBounces: number,
	stuck: boolean,
	light: PointLight?,
	tickAccum: number,
	refPart: BasePart?,
	origAnchored: boolean?,
	origCanCollide: boolean?,
}

type DecoyEntry = {
	model: Model,
	root: Part,
	ring: Part,
	age: number,
	life: number,
}

local DEVICES: { DeviceInfo } = {
	{ id = "SlowTime", name = "Chrono-Crystal" },
	{ id = "Levitator", name = "Levitator" },
	{ id = "Grapple", name = "Brass Grapple" },
	{ id = "Flare", name = "Flare Gun" },
	{ id = "Flashbulb", name = "Flashbulb" },
	{ id = "Decoy", name = "Lantern Decoy" },
	{ id = "Bouncer", name = "Bouncer Grenade" },
}

-- Procedural Chrono-Crystal viewmodel spec (not in Models.devices).
local SLOWTIME_SPEC: Models.Spec = {
	pieces = {
		{ "y", Vector3.new(0.24, 0.14, 0.24), Vector3.new(0, -0.02, -0.04), nil, "brass", "metal" },
		{ "s", Vector3.new(0.22, 0.28, 0.22), Vector3.new(0, 0.14, -0.04), nil, "spar", "neon", "crystal" },
		{ "x", Vector3.new(0.03, 0.36, 0.36), Vector3.new(0, 0.14, -0.04), nil, "copper", "metal", "ring" },
		{ "c", Vector3.new(0.14, 0.14, 0.06), Vector3.new(0, -0.1, -0.04), nil, "brass", "metal" },
	},
	grip = CFrame.new(0, -0.08, 0.12),
	muzzle = Vector3.new(0, 0.14, -0.2),
	sight = 0,
	hip = CFrame.new(-0.62, -0.54, -1.28),
}

local LEVITABLE_TAGS = { "Levitatable", "Shield", "Sawblade", "OpticsLens", "DiamondFilter", "Pickup" }
local INTERACT_TAGS = { "Interactable", "Pickup", "Valve", "Switch", "WeaponPedestal", "Door", "Medkit", "Ammo" }

local DOUBLE_CLICK_WINDOW = 0.26
local HOLD_THRESHOLD = 0.22
local PULL_RANGE = 38
local HOLD_DISTANCE = 5.0
local THROW_SPEED = 62
local PUNT_SPEED = 122
local GRAPPLE_MAX_RANGE = 75
local BOUNCER_FUSE = 3.0
local BOUNCER_RESTITUTION = 0.68
local FLARE_MAX_RESERVE = 8
local WORLD_GRAVITY = 196.2

local player = Players.LocalPlayer
local LeftHandDevices = {}

local started = false
local deps: LeftHandDeps = {}
local timeScaleModule: any = nil
local parkourModule: any = nil
local chemistryRemote: RemoteEvent? = nil
local combatHitRemote: RemoteEvent? = nil
local interactRemote: RemoteEvent? = nil

local fxFolder: Folder? = nil
local viewFolder: Folder? = nil
local deviceBuilt: Models.Built? = nil
local deviceHand: Models.Built? = nil
local deviceIndex = 1
local slowTimeActive = false
local cooldown = 0
local flareReserve = FLARE_MAX_RESERVE
local recoilKick = 0
local lockoutFlash = 0

-- RMB gesture disambiguation
local rmbDown = false
local rmbPressTime = 0
local lastTapTime = -10
local rmbHoldActive = false

-- Levitator state
local heldPart: BasePart? = nil
local heldOrigAnchored = false
local heldOrigCanCollide = true
local heldTag = ""
local heldPulling = false
local levCandidate: BasePart? = nil
local levHighlight: Highlight? = nil
local tetherBeam: Beam? = nil
local tetherA0: Attachment? = nil
local tetherA1: Attachment? = nil

-- Grapple state
local grappling = false
local grapplePoint: BasePart? = nil
local grappleAnchorPos = Vector3.zero
local grappleRopeLength = 0
local grappleBeam: Beam? = nil
local grappleA0: Attachment? = nil
local grappleA1: Attachment? = nil
local grappleCandidate: BasePart? = nil

-- Active world projectiles & deco
local projectiles: { Projectile } = {}
local activeDecoy: DecoyEntry? = nil
local bouncerArcDots: { Part } = {}

-- Screen FX & interact prompt UI
local deviceGui: ScreenGui? = nil
local flashEdge: Frame? = nil
local flashAlpha = 0
local interactLabel: TextLabel? = nil
local interactTarget: Instance? = nil
local chronoCC: ColorCorrectionEffect? = nil

local connections: { RBXScriptConnection } = {}
local stateEmitTimer = 0

local function getCurrentDevice(): DeviceInfo
	return DEVICES[deviceIndex]
end

local function getWorldScale(): number
	local ts = deps.TimeScale or timeScaleModule
	if typeof(ts) == "table" then
		if typeof(ts.worldScale) == "number" then
			return math.clamp(ts.worldScale, 0.05, 2.0)
		end
		if typeof(ts.getWorldScale) == "function" then
			local ok, v = pcall(ts.getWorldScale)
			if ok and typeof(v) == "number" then
				return math.clamp(v, 0.05, 2.0)
			end
		end
	end
	return if slowTimeActive then 0.30 else 1.0
end

local function resolveRemotes()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes then
		local ch = remotes:FindFirstChild("ChemistryEvent")
		if ch and ch:IsA("RemoteEvent") then
			chemistryRemote = ch
		end
		local hit = remotes:FindFirstChild("CombatHit")
		if hit and hit:IsA("RemoteEvent") then
			combatHitRemote = hit
		end
		local wi = remotes:FindFirstChild("WorldInteract")
		if wi and wi:IsA("RemoteEvent") then
			interactRemote = wi
		end
	end
end

local function fireRemoteByName(name: string, payload: { [string]: any })
	resolveRemotes()
	local target: RemoteEvent? = if name == "ChemistryEvent" then chemistryRemote
		elseif name == "CombatHit" then combatHitRemote
		elseif name == "WorldInteract" then interactRemote
		else nil
	if target then
		pcall(function()
			target:FireServer(payload)
		end)
	end
end

local function hasAnyTag(inst: Instance, tags: { string }): string?
	for _, t in tags do
		if CollectionService:HasTag(inst, t) then
			return t
		end
		if inst.Parent and inst.Parent:IsA("Model") and CollectionService:HasTag(inst.Parent, t) then
			return t
		end
	end
	return nil
end

local function ensureFolders()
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
		f.Name = "LeftDeviceRig"
		f.Parent = workspace.CurrentCamera or workspace
		viewFolder = f
	end
end

local function ensureUI()
	if deviceGui and deviceGui.Parent then
		return
	end
	local pgui = player and player:FindFirstChildOfClass("PlayerGui")
	if not pgui then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "LeftHandUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 16
	gui.Parent = pgui
	deviceGui = gui

	local fe = Instance.new("Frame")
	fe.Name = "FlashEdge"
	fe.Size = UDim2.fromScale(1, 1)
	fe.BackgroundColor3 = Color3.fromRGB(255, 250, 232)
	fe.BackgroundTransparency = 1
	fe.BorderSizePixel = 0
	fe.ZIndex = 1
	fe.Parent = gui
	flashEdge = fe

	local lbl = Instance.new("TextLabel")
	lbl.Name = "InteractPrompt"
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(0.5, 0.62)
	lbl.Size = UDim2.fromOffset(260, 28)
	lbl.BackgroundColor3 = Color3.fromRGB(24, 20, 16)
	lbl.BackgroundTransparency = 0.25
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Antique
	lbl.TextSize = 18
	lbl.TextColor3 = Color3.fromRGB(240, 212, 148)
	lbl.Text = ""
	lbl.Visible = false
	lbl.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = lbl
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(178, 136, 64)
	stroke.Thickness = 1.5
	stroke.Parent = lbl
	interactLabel = lbl
end

local function ensureHighlightAndBeams()
	ensureFolders()
	if not levHighlight or not levHighlight.Parent then
		local h = Instance.new("Highlight")
		h.Name = "LevitatorTargetHighlight"
		h.FillColor = Color3.fromRGB(255, 210, 110)
		h.FillTransparency = 0.72
		h.OutlineColor = Color3.fromRGB(255, 232, 152)
		h.OutlineTransparency = 0.1
		h.Enabled = false
		h.Parent = fxFolder
		levHighlight = h
	end

	if not tetherBeam or not tetherBeam.Parent then
		local p0 = Instance.new("Part")
		p0.Size = Vector3.new(0.05, 0.05, 0.05)
		p0.Anchored = true
		p0.CanCollide = false
		p0.CanQuery = false
		p0.Transparency = 1
		p0.Parent = fxFolder
		local p1 = p0:Clone()
		p1.Parent = fxFolder

		tetherA0 = Instance.new("Attachment")
		tetherA0.Parent = p0
		tetherA1 = Instance.new("Attachment")
		tetherA1.Parent = p1

		local b = Instance.new("Beam")
		b.Name = "LevitatorTether"
		b.Attachment0 = tetherA0
		b.Attachment1 = tetherA1
		b.Width0 = 0.14
		b.Width1 = 0.22
		b.Color = ColorSequence.new(Color3.fromRGB(255, 224, 138), Color3.fromRGB(240, 175, 62))
		b.LightEmission = 1
		b.Transparency = NumberSequence.new(0.2)
		b.Enabled = false
		b.Parent = p0
		tetherBeam = b
	end

	if not grappleBeam or not grappleBeam.Parent then
		local g0 = Instance.new("Part")
		g0.Size = Vector3.new(0.05, 0.05, 0.05)
		g0.Anchored = true
		g0.CanCollide = false
		g0.CanQuery = false
		g0.Transparency = 1
		g0.Parent = fxFolder
		local g1 = g0:Clone()
		g1.Parent = fxFolder

		grappleA0 = Instance.new("Attachment")
		grappleA0.Parent = g0
		grappleA1 = Instance.new("Attachment")
		grappleA1.Parent = g1

		local gb = Instance.new("Beam")
		gb.Name = "GrappleCable"
		gb.Attachment0 = grappleA0
		gb.Attachment1 = grappleA1
		gb.Width0 = 0.09
		gb.Width1 = 0.09
		gb.Color = ColorSequence.new(Color3.fromRGB(190, 152, 78))
		gb.Segments = 12
		gb.Enabled = false
		gb.Parent = g0
		grappleBeam = gb
	end
end

local function rebuildDeviceModel()
	ensureFolders()
	if deviceBuilt then
		deviceBuilt.model:Destroy()
		deviceBuilt = nil
	end
	if not viewFolder then
		return
	end
	local dev = getCurrentDevice()
	local modelKey = string.lower(dev.id)
	local spec = if dev.id == "SlowTime" then SLOWTIME_SPEC else Models.devices[modelKey]
	if spec then
		deviceBuilt = Models.build("LeftDevice_" .. dev.id, spec, viewFolder)
	end
	if not deviceHand or not deviceHand.model.Parent then
		deviceHand = Models.hand("LeftDeviceHand", true, viewFolder)
	end
end

local function emitState()
	if deps.onStateChanged then
		deps.onStateChanged(LeftHandDevices.getState())
	end
end

local function getDeviceMuzzlePos(): Vector3
	local cam = workspace.CurrentCamera
	if deviceBuilt then
		return (deviceBuilt.root.CFrame * CFrame.new(deviceBuilt.spec.muzzle)).Position
	end
	return if cam then (cam.CFrame * CFrame.new(-0.6, -0.45, -1.5)).Position else Vector3.zero
end

local function makeRayParams(extraIgnore: BasePart?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local list = CombatController.getIgnoredInstances()
	if viewFolder then
		table.insert(list, viewFolder)
	end
	if heldPart then
		table.insert(list, heldPart)
	end
	if extraIgnore then
		table.insert(list, extraIgnore)
	end
	params.FilterDescendantsInstances = list
	return params
end

local function getPlayerHRP(): BasePart?
	local char = player and player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return if hrp and hrp:IsA("BasePart") then hrp else nil
end

local function addVelocityImpulse(impulse: Vector3)
	local pc = deps.ParkourController or parkourModule
	if pc and typeof(pc.addVelocityImpulse) == "function" then
		local ok = pcall(pc.addVelocityImpulse, impulse)
		if ok then
			return
		end
	end
	local hrp = getPlayerHRP()
	if hrp then
		hrp.AssemblyLinearVelocity = hrp.AssemblyLinearVelocity + impulse
	end
end

-- === Chrono-Crystal (SlowTime) ===
local function applyChronoFallbackVisual(active: boolean)
	if deps.handlesChronoVisuals then
		return
	end
	if Lighting:FindFirstChild("ChronoColorCorrection") and not chronoCC then
		return
	end
	if not chronoCC then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "LeftHandChronoFallback"
		cc.Saturation = 0
		cc.Contrast = 0
		cc.Brightness = 0
		cc.TintColor = Color3.fromRGB(255, 255, 255)
		cc.Parent = Lighting
		chronoCC = cc
	end
	if active then
		chronoCC.Saturation = -0.82
		chronoCC.Contrast = 0.22
		chronoCC.TintColor = Color3.fromRGB(238, 224, 195)
	else
		chronoCC.Saturation = 0
		chronoCC.Contrast = 0
		chronoCC.TintColor = Color3.fromRGB(255, 255, 255)
	end
end

local function toggleSlowTime()
	slowTimeActive = not slowTimeActive
	local ts = deps.TimeScale or timeScaleModule
	if ts and typeof(ts.setSlowTime) == "function" then
		pcall(ts.setSlowTime, slowTimeActive)
	end
	workspace:SetAttribute("SlowTimeActive", slowTimeActive)
	applyChronoFallbackVisual(slowTimeActive)
	CombatController.playCue("headshot", nil, if slowTimeActive then 0.55 else 1.15, 0.9)
	recoilKick = 0.14
	emitState()
end

-- === Levitator ===
local function updateHeldExternalState()
	CombatController.setExternalLeftHandState({
		holdingDiamond = heldPart ~= nil and heldTag == "DiamondFilter",
		holdingLens = heldPart ~= nil and heldTag == "OpticsLens",
		holdingShield = heldPart ~= nil and heldTag == "Shield",
		heldPart = heldPart,
		hideLeftHand = true,
	})
end

local function collectPickup(part: BasePart)
	local kind = tostring(part:GetAttribute("PickupKind") or part:GetAttribute("ItemName") or part.Name)
	CombatController.playCue("clipIn", nil, 1.4, 0.9)
	if deps.onPickup then
		pcall(deps.onPickup, kind, part)
	end
	fireRemoteByName("WorldInteract", {
		kind = "pickup",
		target = part,
		pickupKind = kind,
		position = part.Position,
	})
	local bindable = part:FindFirstChild("Interact")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player)
	end
end

local function updateShieldVisuals(part: BasePart)
	local dur = tonumber(part:GetAttribute("Durability")) or 100
	local maxDur = tonumber(part:GetAttribute("MaxDurability")) or 100
	local ratio = math.clamp(dur / math.max(maxDur, 1), 0, 1)
	if ratio > 0.7 then
		part.Material = Enum.Material.Metal
		part.Color = Color3.fromRGB(110, 114, 122)
	elseif ratio > 0.4 then
		part.Material = Enum.Material.CorrodedMetal
		part.Color = Color3.fromRGB(98, 92, 82)
	elseif ratio > 0.1 then
		part.Material = Enum.Material.CorrodedMetal
		part.Color = Color3.fromRGB(122, 82, 62)
	elseif dur <= 0 then
		CombatController.playCue("glass", part.Position, 0.72, 1.0)
		LeftHandDevices.releaseHeldObject(false)
		part.Transparency = 0.65
		part.CanCollide = false
	end
end

local function spawnSawbladeProjectile(part: BasePart, startPos: Vector3, launchVel: Vector3)
	part.CanCollide = false
	part.Anchored = true
	table.insert(projectiles, {
		kind = "sawblade",
		part = part :: Part,
		pos = startPos,
		vel = launchVel,
		age = 0,
		life = 6.0,
		bounces = 0,
		maxBounces = 3,
		stuck = false,
		light = nil,
		tickAccum = 0,
		refPart = part,
		origAnchored = heldOrigAnchored,
		origCanCollide = heldOrigCanCollide,
	})
end

function LeftHandDevices.releaseHeldObject(launch: boolean?)
	if not heldPart then
		return
	end
	local part = heldPart
	local tag = heldTag
	heldPart = nil
	heldPulling = false
	heldTag = ""
	if tetherBeam then
		tetherBeam.Enabled = false
	end

	local cam = workspace.CurrentCamera
	if part.Parent then
		if launch and cam then
			local dir = cam.CFrame.LookVector
			if tag == "Sawblade" then
				spawnSawbladeProjectile(part, part.Position, dir * (THROW_SPEED * 1.35))
				CombatController.playCue("metal", nil, 1.4, 0.9)
				recoilKick = 0.22
			elseif tag == "OpticsLens" or tag == "DiamondFilter" then
				-- Keep puzzle optics anchored wherever released so player can aim them mid-air!
				part.Anchored = true
				part.CanCollide = heldOrigCanCollide
			else
				part.Anchored = false
				part.CanCollide = heldOrigCanCollide
				part.AssemblyLinearVelocity = dir * THROW_SPEED
				CombatController.playCue("magOut", nil, 0.85, 0.8)
				recoilKick = 0.18
			end
		else
			-- Gentle drop (e.g., player pressed R to reload while holding prop)
			part.Anchored = heldOrigAnchored
			part.CanCollide = heldOrigCanCollide
			if not part.Anchored then
				part.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
	updateHeldExternalState()
	emitState()
end

local function findLevitateTarget(): (BasePart?, string?)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil, nil
	end
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	local best: BasePart? = nil
	local bestTag: string? = nil
	local bestScore = -1

	for _, tag in LEVITABLE_TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			local part: BasePart? = nil
			if inst:IsA("BasePart") then
				part = inst
			elseif inst:IsA("Model") then
				part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
			end
			if part and part.Parent then
				local toPart = part.Position - origin
				local dist = toPart.Magnitude
				if dist > 0.5 and dist <= PULL_RANGE then
					local dot = look:Dot(toPart.Unit)
					if dot > 0.90 then
						local score = dot * 2.0 - (dist / PULL_RANGE) * 0.45
						if score > bestScore then
							bestScore = score
							best = part
							bestTag = tag
						end
					end
				end
			end
		end
	end
	return best, bestTag
end

local function grabPart(part: BasePart, tag: string, pulling: boolean)
	heldPart = part
	heldTag = tag
	heldPulling = pulling
	heldOrigAnchored = part.Anchored
	heldOrigCanCollide = part.CanCollide
	part.Anchored = true
	part.CanCollide = false
	CombatController.playCue("headshot", nil, 0.92, 0.65)
	updateHeldExternalState()
	emitState()
end

local function triggerTelekineticPunt()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	recoilKick = 0.34
	cooldown = 0.65
	CombatController.addCameraShake(0.35)
	CombatController.playCue("trenchgun", nil, 1.35, 0.65)

	-- Shockwave ring FX
	ensureFolders()
	if fxFolder then
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Ball
		ring.Size = Vector3.new(1, 1, 1)
		ring.Color = Color3.fromRGB(255, 224, 140)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.35
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CFrame = CFrame.new(origin + look * 3.2)
		ring.Parent = fxFolder
		Debris:AddItem(ring, 0.25)
		task.spawn(function()
			local t = 0
			while t < 0.25 and ring.Parent do
				t += RunService.RenderStepped:Wait()
				local a = t / 0.25
				ring.Size = Vector3.new(1 + a * 9, 1 + a * 9, 1 + a * 9)
				ring.Transparency = 0.35 + a * 0.65
			end
		end)
	end

	-- Launch held object at punt speed if holding one
	if heldPart then
		local part = heldPart
		local tag = heldTag
		heldPart = nil
		heldPulling = false
		heldTag = ""
		if tetherBeam then
			tetherBeam.Enabled = false
		end
		if tag == "Sawblade" then
			spawnSawbladeProjectile(part, part.Position, look * PUNT_SPEED)
		else
			part.Anchored = false
			part.CanCollide = heldOrigCanCollide
			part.AssemblyLinearVelocity = look * PUNT_SPEED
		end
		updateHeldExternalState()
		emitState()
		return
	end

	-- Otherwise blast any levitatable / unanchored parts in front cone
	for _, tag in LEVITABLE_TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			local part: BasePart? = if inst:IsA("BasePart") then inst elseif inst:IsA("Model") then (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")) else nil
			if part then
				local delta = part.Position - origin
				if delta.Magnitude > 1e-4 and delta.Magnitude <= 24 and look:Dot(delta.Unit) > 0.78 then
					if tag == "Sawblade" then
						spawnSawbladeProjectile(part, part.Position, look * PUNT_SPEED)
					elseif not part.Anchored or tag == "Levitatable" then
						part.Anchored = false
						part.AssemblyLinearVelocity = look * PUNT_SPEED + Vector3.yAxis * 14
					end
					fireRemoteByName("CombatHit", {
						weaponId = "levitator_punt",
						kind = "punt",
						origin = origin,
						hitPos = part.Position,
						hitNormal = -look,
						hitPart = part,
						damage = 28,
						force = 2.5,
					})
				end
			end
		end
	end
end

-- === Grapple ===
local function findGrappleTarget(): BasePart?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	local best: BasePart? = nil
	local bestScore = -1
	for _, inst in CollectionService:GetTagged("GrapplePoint") do
		local part: BasePart? = if inst:IsA("BasePart") then inst elseif inst:IsA("Model") then (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")) else nil
		if part then
			local maxR = tonumber(part:GetAttribute("MaxRange")) or GRAPPLE_MAX_RANGE
			local toP = part.Position - origin
			local dist = toP.Magnitude
			if dist >= 6 and dist <= maxR then
				local dot = look:Dot(toP.Unit)
				if dot > 0.86 then
					local score = dot * 2 - (dist / maxR) * 0.25
					if score > bestScore then
						bestScore = score
						best = part
					end
				end
			end
		end
	end
	return best
end

local function startGrapple()
	local target = findGrappleTarget()
	local hrp = getPlayerHRP()
	if not target or not hrp then
		CombatController.playCue("dryClick", nil, 0.9)
		return
	end
	grappling = true
	grapplePoint = target
	grappleAnchorPos = target.Position
	grappleRopeLength = (hrp.Position - grappleAnchorPos).Magnitude
	recoilKick = 0.24
	CombatController.playCue("boltHome", nil, 0.8, 0.95)
	if grappleBeam then
		grappleBeam.Enabled = true
	end
	emitState()
end

local function stopGrapple(boost: boolean)
	if not grappling then
		return
	end
	grappling = false
	grapplePoint = nil
	if grappleBeam then
		grappleBeam.Enabled = false
	end
	if boost then
		local cam = workspace.CurrentCamera
		local fwd = if cam then cam.CFrame.LookVector else Vector3.zero
		addVelocityImpulse(Vector3.new(fwd.X * 14, 18, fwd.Z * 14))
		CombatController.playCue("knife", nil, 1.35, 0.7)
	end
	cooldown = 0.45
	emitState()
end

-- === Flare Gun ===
local function fireFlare()
	if flareReserve <= 0 then
		CombatController.playCue("dryClick")
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureFolders()
	if not fxFolder then
		return
	end
	flareReserve -= 1
	cooldown = 1.0
	recoilKick = 0.26
	CombatController.playCue("trenchgun", nil, 1.7, 0.55)

	local p = Instance.new("Part")
	p.Name = "FlareProjectile"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.28, 0.28, 0.28)
	p.Color = Color3.fromRGB(255, 72, 42)
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CFrame = CFrame.new(getDeviceMuzzlePos())
	p.Parent = fxFolder

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 86, 48)
	pl.Range = 42
	pl.Brightness = 3.5
	pl.Parent = p

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(255, 110, 80), Color3.fromRGB(140, 60, 50))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1.8) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.5, 1.1)
	smoke.Speed = NumberRange.new(1, 3)
	smoke.Rate = 18
	smoke.Parent = p

	table.insert(projectiles, {
		kind = "flare",
		part = p,
		pos = getDeviceMuzzlePos(),
		vel = cam.CFrame.LookVector * 96 + Vector3.yAxis * 6,
		age = 0,
		life = 9.0,
		bounces = 0,
		maxBounces = 0,
		stuck = false,
		light = pl,
		tickAccum = 0,
		refPart = nil,
		origAnchored = nil,
		origCanCollide = nil,
	})
	emitState()
end

-- === Flashbulb ===
local function throwFlashbulb()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureFolders()
	if not fxFolder then
		return
	end
	cooldown = 3.2
	recoilKick = 0.2
	CombatController.playCue("glass", nil, 1.4, 0.5)

	local p = Instance.new("Part")
	p.Name = "FlashbulbOrb"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.32, 0.32, 0.32)
	p.Color = Color3.fromRGB(255, 250, 224)
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Position = getDeviceMuzzlePos()
	p.Parent = fxFolder

	table.insert(projectiles, {
		kind = "flashbulb",
		part = p,
		pos = getDeviceMuzzlePos(),
		vel = cam.CFrame.LookVector * 52 + Vector3.yAxis * 10,
		age = 0,
		life = 0.52,
		bounces = 0,
		maxBounces = 1,
		stuck = false,
		light = nil,
		tickAccum = 0,
		refPart = nil,
		origAnchored = nil,
		origCanCollide = nil,
	})
	emitState()
end

local function detonateFlashbulb(pos: Vector3)
	CombatController.playCue("ross", nil, 2.2, 0.6)
	CombatController.addCameraShake(0.28)
	flashAlpha = 0.35

	if fxFolder then
		local orb = Instance.new("Part")
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(2, 2, 2)
		orb.Color = Color3.fromRGB(255, 255, 240)
		orb.Material = Enum.Material.Neon
		orb.Transparency = 0.1
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.Position = pos
		orb.Parent = fxFolder
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 252, 232)
		pl.Range = 55
		pl.Brightness = 8
		pl.Parent = orb
		Debris:AddItem(orb, 0.38)
		task.spawn(function()
			local t = 0
			while t < 0.35 and orb.Parent do
				t += RunService.RenderStepped:Wait()
				local a = t / 0.35
				orb.Size = Vector3.new(2 + a * 18, 2 + a * 18, 2 + a * 18)
				orb.Transparency = 0.1 + a * 0.9
				pl.Brightness = 8 * (1 - a)
			end
		end)
	end

	-- Stun nearby enemies within 30 studs
	for _, enemy in CollectionService:GetTagged("Enemy") do
		local root = if enemy:IsA("Model") then (enemy.PrimaryPart or enemy:FindFirstChild("HumanoidRootPart")) else nil
		if root and root:IsA("BasePart") then
			local dist = (root.Position - pos).Magnitude
			if dist <= 30 then
				pcall(function()
					enemy:SetAttribute("StunnedUntil", os.clock() + 3.5)
				end)
				fireRemoteByName("CombatHit", {
					weaponId = "flashbulb",
					kind = "flash_stun",
					origin = pos,
					hitPos = root.Position,
					hitNormal = if (pos - root.Position).Magnitude > 1e-4 then (pos - root.Position).Unit else Vector3.yAxis,
					hitPart = root,
					damage = 0,
					stunDuration = 3.5,
					distance = dist,
				})
			end
		end
	end
end

-- === Decoy ===
local function deployDecoy()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureFolders()
	if not fxFolder then
		return
	end
	if activeDecoy and activeDecoy.model.Parent then
		activeDecoy.model:Destroy()
		activeDecoy = nil
	end

	cooldown = 6.0
	recoilKick = 0.18
	CombatController.playCue("magIn", nil, 0.78, 0.9)

	local params = makeRayParams()
	local throwDir = cam.CFrame.LookVector
	local hit = workspace:Raycast(cam.CFrame.Position, throwDir * 24 + Vector3.new(0, -14, 0), params)
	local deployPos = if hit then hit.Position + Vector3.yAxis * 0.9 else cam.CFrame.Position + throwDir * 12

	local model = Instance.new("Model")
	model.Name = "LanternDecoy"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.85, 1.3, 0.85)
	root.Color = Color3.fromRGB(178, 134, 62)
	root.Material = Enum.Material.Metal
	root.Anchored = true
	root.CanCollide = false
	root.Position = deployPos
	root.Parent = model
	model.PrimaryPart = root

	local bulb = Instance.new("Part")
	bulb.Shape = Enum.PartType.Ball
	bulb.Size = Vector3.new(0.55, 0.55, 0.55)
	bulb.Color = Color3.fromRGB(255, 224, 148)
	bulb.Material = Enum.Material.Neon
	bulb.Anchored = true
	bulb.CanCollide = false
	bulb.Position = deployPos + Vector3.yAxis * 0.9
	bulb.Parent = model

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 214, 128)
	pl.Range = 28
	pl.Brightness = 3
	pl.Parent = bulb

	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.08, 4.2, 4.2)
	ring.Color = Color3.fromRGB(240, 198, 110)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.55
	ring.Anchored = true
	ring.CanCollide = false
	ring.CFrame = CFrame.new(deployPos - Vector3.yAxis * 0.75) * CFrame.Angles(0, 0, math.pi * 0.5)
	ring.Parent = model

	CollectionService:AddTag(model, "Decoy")
	model:SetAttribute("Active", true)
	model:SetAttribute("ThreatWeight", 2.8)
	model:SetAttribute("AggroRadius", 55)
	model.Parent = fxFolder

	activeDecoy = { model = model, root = root, ring = ring, age = 0, life = 9.0 }
	fireRemoteByName("CombatHit", {
		weaponId = "decoy",
		kind = "decoy_deploy",
		origin = deployPos,
		hitPos = deployPos,
		hitNormal = Vector3.yAxis,
		hitPart = root,
		damage = 0,
	})
	emitState()
end

-- === Bouncer Grenade ===
local function ensureBouncerArcDots()
	ensureFolders()
	if #bouncerArcDots > 0 or not fxFolder then
		return
	end
	for i = 1, 18 do
		local d = Instance.new("Part")
		d.Name = "ArcDot_" .. i
		d.Shape = Enum.PartType.Ball
		d.Size = Vector3.new(0.16, 0.16, 0.16)
		d.Color = Color3.fromRGB(242, 198, 108)
		d.Material = Enum.Material.Neon
		d.Transparency = 1
		d.Anchored = true
		d.CanCollide = false
		d.CanQuery = false
		d.Parent = fxFolder
		table.insert(bouncerArcDots, d)
	end
end

local function hideBouncerArc()
	for _, d in bouncerArcDots do
		if d.Parent then
			d.Transparency = 1
		end
	end
end

local function drawBouncerArc()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureBouncerArcDots()
	local params = makeRayParams()
	local pos = getDeviceMuzzlePos()
	local vel = cam.CFrame.LookVector * 58 + Vector3.yAxis * 14
	local stepDt = 0.085
	for i, dot in bouncerArcDots do
		vel += Vector3.new(0, -WORLD_GRAVITY * stepDt, 0)
		local delta = vel * stepDt
		local hit = workspace:Raycast(pos, delta, params)
		if hit then
			local n = hit.Normal
			vel = (vel - (1 + BOUNCER_RESTITUTION) * vel:Dot(n) * n) * 0.85
			pos = hit.Position + n * 0.25
		else
			pos += delta
		end
		dot.Position = pos
		dot.Transparency = 0.2 + (i / #bouncerArcDots) * 0.65
	end
end

local function throwBouncer()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureFolders()
	if not fxFolder then
		return
	end
	hideBouncerArc()
	cooldown = 0.9
	recoilKick = 0.24
	CombatController.playCue("slap", nil, 0.85, 0.7)

	local p = Instance.new("Part")
	p.Name = "BouncerGrenade"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.62, 0.62, 0.62)
	p.Color = Color3.fromRGB(76, 82, 56)
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Position = getDeviceMuzzlePos()
	p.Parent = fxFolder

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 110, 48)
	pl.Range = 8
	pl.Brightness = 1.5
	pl.Parent = p

	table.insert(projectiles, {
		kind = "bouncer",
		part = p,
		pos = getDeviceMuzzlePos(),
		vel = cam.CFrame.LookVector * 58 + Vector3.yAxis * 14,
		age = 0,
		life = BOUNCER_FUSE,
		bounces = 0,
		maxBounces = 99,
		stuck = false,
		light = pl,
		tickAccum = 0,
		refPart = nil,
		origAnchored = nil,
		origCanCollide = nil,
	})
	emitState()
end

local function explodeBouncer(pos: Vector3)
	CombatController.playCue("ross", pos, 0.48, 1.2)
	CombatController.addCameraShake(0.95)
	if fxFolder then
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(2, 2, 2)
		ball.Color = Color3.fromRGB(255, 168, 56)
		ball.Material = Enum.Material.Neon
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.Position = pos
		ball.Parent = fxFolder
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 160, 50)
		pl.Range = 36
		pl.Brightness = 7
		pl.Parent = ball
		Debris:AddItem(ball, 0.4)
		task.spawn(function()
			local t = 0
			while t < 0.38 and ball.Parent do
				t += RunService.RenderStepped:Wait()
				local a = t / 0.38
				ball.Size = Vector3.new(2 + a * 16, 2 + a * 16, 2 + a * 16)
				ball.Transparency = a
				pl.Brightness = 7 * (1 - a)
			end
		end)
	end

	fireRemoteByName("ChemistryEvent", {
		kind = "Explode",
		position = pos,
		radius = 18,
		innerRadius = 5,
		damage = 120,
		source = "Bouncer",
	})
	fireRemoteByName("CombatHit", {
		weaponId = "bouncer",
		kind = "explosion",
		origin = pos,
		hitPos = pos,
		hitNormal = Vector3.yAxis,
		damage = 120,
		radius = 18,
	})
end

-- === E-Key Interact / Pickup ===
local function findInteractable(): (Instance?, string?)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil, nil
	end
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	local best: Instance? = nil
	local bestLabel: string? = nil
	local bestDist = 9.5

	for _, tag in INTERACT_TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			local pos: Vector3? = nil
			if inst:IsA("BasePart") then
				pos = inst.Position
			elseif inst:IsA("Model") then
				local pp = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
				pos = if pp then pp.Position else nil
			end
			if pos then
				local delta = pos - origin
				local d = delta.Magnitude
				if d > 1e-4 and d < bestDist and look:Dot(delta.Unit) > 0.55 then
					bestDist = d
					best = inst
					local custom = inst:GetAttribute("PromptText") or inst:GetAttribute("InteractLabel")
					bestLabel = if typeof(custom) == "string" then custom else ("[E] " .. tag .. " · " .. inst.Name)
				end
			end
		end
	end
	return best, bestLabel
end

local function performInteract()
	local target, _ = findInteractable()
	if not target then
		return
	end
	local part: BasePart? = if target:IsA("BasePart") then target elseif target:IsA("Model") then (target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart")) else nil
	CombatController.playCue("grab", nil, 1.25, 0.55)
	if CollectionService:HasTag(target, "WeaponPedestal") then
		local wid = target:GetAttribute("WeaponId")
		if typeof(wid) == "string" then
			CombatController.equipWeapon(wid)
		end
	end
	if part and (CollectionService:HasTag(target, "Pickup") or CollectionService:HasTag(target, "Medkit") or CollectionService:HasTag(target, "Ammo")) then
		collectPickup(part)
	else
		fireRemoteByName("WorldInteract", {
			kind = "interact",
			target = target,
			position = if part then part.Position else Vector3.zero,
		})
		local bindable = target:FindFirstChild("Interact")
		if bindable and bindable:IsA("BindableEvent") then
			bindable:Fire(player)
		end
	end
end

-- === Main Loop ===
local function updateProjectiles(worldDt: number)
	local params = makeRayParams()
	for i = #projectiles, 1, -1 do
		local pr = projectiles[i]
		pr.age += worldDt
		if pr.age >= pr.life or not pr.part.Parent then
			if pr.kind == "flashbulb" then
				detonateFlashbulb(pr.pos)
			elseif pr.kind == "bouncer" then
				explodeBouncer(pr.pos)
			elseif pr.kind == "sawblade" and pr.part.Parent then
				pr.part.Anchored = pr.origAnchored or false
				pr.part.CanCollide = pr.origCanCollide ~= false
				pr.part = nil :: any
			end
			if pr.part and pr.part.Parent then
				pr.part:Destroy()
			end
			table.remove(projectiles, i)
			continue
		end

		if pr.kind == "flare" then
			if pr.light then
				pr.light.Brightness = 2.8 + math.sin(pr.age * 28) * 0.9
			end
			if pr.stuck then
				continue
			end
			pr.vel += Vector3.new(0, -38 * worldDt, 0)
			local step = pr.vel * worldDt
			local hit = workspace:Raycast(pr.pos, step, params)
			if hit then
				pr.pos = hit.Position + hit.Normal * 0.14
				pr.stuck = true
				pr.part.Position = pr.pos
				fireRemoteByName("ChemistryEvent", {
					kind = "Ignite",
					position = pr.pos,
					normal = hit.Normal,
					part = hit.Instance,
					source = "Flare",
					radius = 6,
					heat = 150,
				})
				fireRemoteByName("CombatHit", {
					weaponId = "flare",
					kind = "flare",
					origin = pr.pos,
					hitPos = pr.pos,
					hitNormal = hit.Normal,
					hitPart = hit.Instance,
					damage = 12,
				})
			else
				pr.pos += step
				pr.part.Position = pr.pos
			end
		elseif pr.kind == "flashbulb" then
			pr.vel += Vector3.new(0, -64 * worldDt, 0)
			local step = pr.vel * worldDt
			local hit = workspace:Raycast(pr.pos, step, params)
			if hit then
				detonateFlashbulb(hit.Position + hit.Normal * 0.3)
				pr.part:Destroy()
				table.remove(projectiles, i)
			else
				pr.pos += step
				pr.part.Position = pr.pos
			end
		elseif pr.kind == "bouncer" then
			-- Deterministic sub-stepped sphere-bounce & slope-rolling physics
			local substeps = 3
			local sdt = worldDt / substeps
			for _ = 1, substeps do
				pr.vel += Vector3.new(0, -WORLD_GRAVITY * sdt, 0)
				local step = pr.vel * sdt
				local hit = workspace:Raycast(pr.pos, step, params)
				if hit then
					local n = hit.Normal
					local vn = pr.vel:Dot(n)
					if math.abs(vn) < 8 and n.Y > 0.55 then
						-- Smooth slope rolling without micro-jitter
						pr.vel = (pr.vel - vn * n) * (0.95 ^ (sdt * 60))
					else
						pr.vel = (pr.vel - (1 + BOUNCER_RESTITUTION) * vn * n) * 0.85
						pr.bounces += 1
						CombatController.playCue("clink", hit.Position, 0.72 + pr.bounces * 0.05, 0.65)
					end
					pr.pos = hit.Position + n * 0.32
				else
					pr.pos += step
				end
			end
			pr.part.Position = pr.pos
			local freq = 2.0 + (pr.age / pr.life) * 10
			pr.tickAccum += worldDt
			if pr.tickAccum >= 1 / freq then
				pr.tickAccum = 0
				CombatController.playCue("dryClick", pr.pos, 1.3 + (pr.age / pr.life) * 0.9, 0.45)
			end
			if pr.light then
				pr.light.Brightness = 1.2 + math.abs(math.sin(pr.age * freq * math.pi)) * 3.5
			end
		elseif pr.kind == "sawblade" then
			if pr.stuck then
				continue
			end
			local step = pr.vel * worldDt
			local hit = workspace:Raycast(pr.pos, step, params)
			if hit then
				local hitPart = if hit.Instance:IsA("BasePart") then hit.Instance else nil
				local isWood = hitPart ~= nil and CollectionService:HasTag(hitPart, "Wood")
				local enemyModel = hitPart and hitPart:FindFirstAncestorOfClass("Model")
				local isEnemy = enemyModel ~= nil and (CollectionService:HasTag(enemyModel, "Enemy") or enemyModel:FindFirstChildOfClass("Humanoid") ~= nil)
				if isEnemy then
					fireRemoteByName("CombatHit", {
						weaponId = "sawblade",
						kind = "sawblade",
						origin = pr.pos,
						hitPos = hit.Position,
						hitNormal = hit.Normal,
						hitPart = hitPart,
						damage = 75,
						force = 1.9,
					})
					CombatController.playCue("metal", hit.Position, 1.8, 0.85)
				elseif isWood then
					pr.stuck = true
					pr.pos = hit.Position
					pr.part.CFrame = CFrame.new(pr.pos) * pr.part.CFrame.Rotation
					CombatController.playCue("wood", hit.Position, 0.75, 0.9)
					pr.life = pr.age + 2.5
					continue
				else
					pr.bounces += 1
					if pr.bounces > pr.maxBounces then
						pr.stuck = true
						pr.life = pr.age + 1.5
						continue
					end
					pr.vel = (pr.vel - 2 * pr.vel:Dot(hit.Normal) * hit.Normal) * 0.78
					pr.pos = hit.Position + hit.Normal * 0.45
					CombatController.playCue("metal", hit.Position, 1.5, 0.7)
				end
			else
				pr.pos += step
			end
			pr.part.CFrame = CFrame.new(pr.pos) * pr.part.CFrame.Rotation * CFrame.Angles(0, 52 * worldDt, 0)
		end
	end
end

local function rotateGroupAboutCenter(built: Models.Built, gName: string, rot: CFrame): CFrame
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

local function onRenderStepped(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if viewFolder and viewFolder.Parent ~= cam then
		viewFolder.Parent = cam
	end
	ensureHighlightAndBeams()

	local wScale = getWorldScale()
	local worldDt = dt * wScale
	cooldown = math.max(0, cooldown - dt)
	recoilKick = math.max(0, recoilKick - dt * 2.2)
	lockoutFlash = math.max(0, lockoutFlash - dt)

	local dev = getCurrentDevice()
	local busy = CombatController.isLeftHandBusy()

	-- RMB hold transition check (for Levitator & Bouncer arc preview)
	if rmbDown and not busy and not rmbHoldActive then
		if os.clock() - rmbPressTime >= HOLD_THRESHOLD then
			if dev.id == "Levitator" and not heldPart then
				local tgt, tgtTag = findLevitateTarget()
				if tgt and tgtTag then
					rmbHoldActive = true
					grabPart(tgt, tgtTag, false)
				end
			elseif dev.id == "Bouncer" then
				rmbHoldActive = true
			end
		end
	end
	if rmbDown and dev.id == "Bouncer" and not busy then
		drawBouncerArc()
	else
		hideBouncerArc()
	end

	-- Update Levitator target highlight & held object spring
	if dev.id == "Levitator" and not busy and not heldPart then
		local cand, _ = findLevitateTarget()
		levCandidate = cand
		if levHighlight then
			levHighlight.Adornee = cand
			levHighlight.Enabled = cand ~= nil
		end
	elseif dev.id == "Grapple" and not busy and not grappling then
		local gCand = findGrappleTarget()
		grappleCandidate = gCand
		if levHighlight then
			levHighlight.Adornee = gCand
			levHighlight.FillColor = Color3.fromRGB(220, 175, 90)
			levHighlight.Enabled = gCand ~= nil
		end
	else
		levCandidate = nil
		grappleCandidate = nil
		if levHighlight then
			levHighlight.Enabled = false
		end
	end

	if heldPart then
		if not heldPart.Parent then
			LeftHandDevices.releaseHeldObject(false)
		else
			local targetOffset = Vector3.new(-0.35, -0.25, -HOLD_DISTANCE)
			if heldTag == "Shield" then
				-- Lower-left cutout offset so right-hand gun shoots cleanly past!
				targetOffset = Vector3.new(-0.98, -0.58, -4.6)
				updateShieldVisuals(heldPart)
			elseif heldTag == "OpticsLens" or heldTag == "DiamondFilter" then
				-- Align in front of camera for Heliograph laser synergy!
				targetOffset = Vector3.new(-0.1, -0.05, -3.4)
			elseif heldTag == "Sawblade" then
				targetOffset = Vector3.new(-0.75, -0.35, -4.2)
			end
			local targetPos = cam.CFrame:PointToWorldSpace(targetOffset)
			local rate = if heldPulling then 22 else 16
			local nextPos = heldPart.Position:Lerp(targetPos, math.min(1, dt * rate))
			local rot = cam.CFrame.Rotation
			if heldTag == "Sawblade" then
				rot = rot * CFrame.Angles(0, os.clock() * 12, math.pi * 0.5)
			end
			heldPart.CFrame = CFrame.new(nextPos) * rot

			if heldPulling and (heldPart.Position - targetPos).Magnitude < 1.2 then
				if heldTag == "Pickup" then
					local p = heldPart
					LeftHandDevices.releaseHeldObject(false)
					collectPickup(p)
				else
					heldPulling = false
				end
			end

			if tetherBeam and tetherA0 and tetherA1 then
				local p0 = tetherA0.Parent
				local p1 = tetherA1.Parent
				if p0 and p0:IsA("BasePart") then
					p0.Position = getDeviceMuzzlePos()
				end
				if p1 and p1:IsA("BasePart") then
					p1.Position = heldPart.Position
				end
				tetherBeam.Enabled = true
			end
		end
	end

	-- Real pendulum Grapple physics
	if grappling then
		local hrp = getPlayerHRP()
		if not hrp or not grapplePoint or not grapplePoint.Parent then
			stopGrapple(false)
		else
			local rVec = hrp.Position - grappleAnchorPos
			local dist = rVec.Magnitude
			local rHat = if dist > 1e-4 then rVec / dist else -Vector3.yAxis
			grappleRopeLength = math.max(8, math.min(grappleRopeLength - 18 * dt, dist))

			local vel = hrp.AssemblyLinearVelocity
			local vr = vel:Dot(rHat)
			local tangentDelta = Vector3.zero
			if vr > 0 then
				tangentDelta -= rHat * vr
			end
			-- Subtle upward winch pull + A/D tangential pump
			local pullDir = -rHat
			tangentDelta += (pullDir * 32 + Vector3.yAxis * 16) * dt
			local steer = (if UserInputService:IsKeyDown(Enum.KeyCode.D) then 1 else 0)
				- (if UserInputService:IsKeyDown(Enum.KeyCode.A) then 1 else 0)
			if steer ~= 0 then
				tangentDelta += cam.CFrame.RightVector * (steer * 22 * dt)
			end
			addVelocityImpulse(tangentDelta)

			if grappleBeam and grappleA0 and grappleA1 then
				local g0 = grappleA0.Parent
				local g1 = grappleA1.Parent
				if g0 and g0:IsA("BasePart") then
					g0.Position = getDeviceMuzzlePos()
				end
				if g1 and g1:IsA("BasePart") then
					g1.Position = grappleAnchorPos
				end
				grappleBeam.Enabled = true
			end
		end
	end

	-- Update decoy beacon
	if activeDecoy then
		activeDecoy.age += worldDt
		if activeDecoy.age >= activeDecoy.life or not activeDecoy.model.Parent then
			if activeDecoy.model.Parent then
				activeDecoy.model:Destroy()
			end
			activeDecoy = nil
		else
			activeDecoy.ring.Size = Vector3.new(0.08, 3.6 + math.sin(activeDecoy.age * 5) * 0.9, 3.6 + math.sin(activeDecoy.age * 5) * 0.9)
		end
	end

	updateProjectiles(worldDt)

	-- Update flash edge fade
	if flashEdge then
		flashAlpha = math.max(0, flashAlpha - dt * 2.1)
		flashEdge.BackgroundTransparency = 1 - flashAlpha
	end

	-- Update E-key interact prompt
	if interactLabel then
		local t, lbl = findInteractable()
		interactTarget = t
		if t and lbl then
			interactLabel.Text = lbl
			interactLabel.Visible = true
		else
			interactLabel.Visible = false
		end
	end

	-- Position left-hand device viewmodel (hidden while CombatController owns left hand)
	local showDevice = not busy
	CombatController.setExternalLeftHandState({
		holdingDiamond = heldPart ~= nil and heldTag == "DiamondFilter",
		holdingLens = heldPart ~= nil and heldTag == "OpticsLens",
		holdingShield = heldPart ~= nil and heldTag == "Shield",
		heldPart = heldPart,
		hideLeftHand = showDevice,
	})

	if deviceBuilt then
		Models.setVisible(deviceBuilt, showDevice)
		local bob = math.sin(os.clock() * 2.6) * 0.015
		local lockoutNudge = if lockoutFlash > 0 then math.sin(lockoutFlash * 42) * 0.03 else 0
		deviceBuilt.root.CFrame = cam.CFrame * deviceBuilt.spec.hip * CFrame.new(lockoutNudge, bob, recoilKick)

		for gName, gData in deviceBuilt.groups do
			if gName == "crystal" or gName == "ring" then
				local speed = if slowTimeActive then 7.5 elseif heldPart then 6.0 else 1.5
				gData.weld.C0 = gData.rest * rotateGroupAboutCenter(deviceBuilt, gName, CFrame.Angles(0, os.clock() * speed, os.clock() * speed * 0.35))
			elseif gName == "key" then
				gData.weld.C0 = gData.rest * rotateGroupAboutCenter(deviceBuilt, gName, CFrame.Angles(0, os.clock() * (if rmbDown then 10 else 0.5), 0))
			else
				gData.weld.C0 = gData.rest
			end
		end

		if deviceHand then
			Models.setVisible(deviceHand, showDevice)
			deviceHand.root.CFrame = deviceBuilt.root.CFrame * deviceBuilt.spec.grip
		end
	end

	stateEmitTimer += dt
	if stateEmitTimer >= 0.12 then
		stateEmitTimer = 0
		emitState()
	end
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode == Enum.KeyCode.C then
			LeftHandDevices.cycleDevice(-1)
		elseif input.KeyCode == Enum.KeyCode.V then
			LeftHandDevices.cycleDevice(1)
		elseif input.KeyCode == Enum.KeyCode.E then
			performInteract()
		elseif input.KeyCode == Enum.KeyCode.Space and grappling then
			stopGrapple(true)
		end
		return
	end

	if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
		return
	end

	if CombatController.isLeftHandBusy() then
		lockoutFlash = 0.25
		CombatController.playCue("dryClick", nil, 0.72, 0.7)
		emitState()
		return
	end

	local now = os.clock()
	local isDoubleClick = (now - lastTapTime) <= DOUBLE_CLICK_WINDOW
	lastTapTime = now
	rmbDown = true
	rmbPressTime = now
	rmbHoldActive = false

	local dev = getCurrentDevice()
	if dev.id == "Levitator" and isDoubleClick then
		triggerTelekineticPunt()
		rmbHoldActive = true
		return
	end
	if cooldown > 0 then
		CombatController.playCue("dryClick", nil, 1.4, 0.5)
		return
	end

	if dev.id == "SlowTime" then
		toggleSlowTime()
	elseif dev.id == "Grapple" then
		startGrapple()
	elseif dev.id == "Flare" then
		fireFlare()
	elseif dev.id == "Flashbulb" then
		throwFlashbulb()
	elseif dev.id == "Decoy" then
		deployDecoy()
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
		return
	end
	local wasDown = rmbDown
	rmbDown = false
	if not wasDown then
		return
	end

	local dev = getCurrentDevice()
	if dev.id == "Grapple" and grappling then
		stopGrapple(true)
	elseif dev.id == "Bouncer" and not CombatController.isLeftHandBusy() and cooldown <= 0 then
		throwBouncer()
	elseif dev.id == "Levitator" then
		local heldDur = os.clock() - rmbPressTime
		if heldPart and rmbHoldActive and heldDur >= HOLD_THRESHOLD then
			-- Release from Hold -> launch forward!
			LeftHandDevices.releaseHeldObject(true)
		elseif not rmbHoldActive then
			-- Tap -> pull targeted object toward player (or release if already holding)
			if heldPart then
				LeftHandDevices.releaseHeldObject(true)
			else
				local tgt, tgtTag = findLevitateTarget()
				if tgt and tgtTag then
					grabPart(tgt, tgtTag, true)
				end
			end
		end
	end
	rmbHoldActive = false
end

function LeftHandDevices.cycleDevice(dir: number)
	if grappling then
		stopGrapple(false)
	end
	if heldPart then
		LeftHandDevices.releaseHeldObject(false)
	end
	deviceIndex = ((deviceIndex - 1 + dir) % #DEVICES) + 1
	rebuildDeviceModel()
	CombatController.playCue("grab", nil, 1.28, 0.65)
	emitState()
end

function LeftHandDevices.selectDevice(idOrIndex: string | number)
	local targetIdx: number? = nil
	if typeof(idOrIndex) == "number" then
		targetIdx = math.clamp(math.floor(idOrIndex), 1, #DEVICES)
	else
		for i, d in DEVICES do
			if string.lower(d.id) == string.lower(idOrIndex) or string.lower(d.name) == string.lower(idOrIndex) then
				targetIdx = i
				break
			end
		end
	end
	if not targetIdx or targetIdx == deviceIndex then
		return
	end
	if grappling then
		stopGrapple(false)
	end
	if heldPart then
		LeftHandDevices.releaseHeldObject(false)
	end
	deviceIndex = targetIdx
	rebuildDeviceModel()
	CombatController.playCue("grab", nil, 1.28, 0.65)
	emitState()
end

function LeftHandDevices.getDevices(): { DeviceInfo }
	return DEVICES
end

function LeftHandDevices.getHeldPart(): BasePart?
	return heldPart
end

function LeftHandDevices.isHoldingObject(): boolean
	return heldPart ~= nil
end

function LeftHandDevices.getState()
	local dev = getCurrentDevice()
	return {
		deviceId = dev.id,
		deviceName = dev.name,
		devices = DEVICES,
		active = (dev.id == "SlowTime" and slowTimeActive) or grappling or heldPart ~= nil,
		lockedOut = CombatController.isLeftHandBusy(),
		cooldown = cooldown,
		flareReserve = flareReserve,
		heldObjectName = if heldPart then heldPart.Name else nil,
		heldObjectTag = if heldPart then heldTag else nil,
		slowTimeActive = slowTimeActive,
		grappling = grappling,
		activeDecoy = activeDecoy ~= nil,
		interactTarget = if interactTarget then interactTarget.Name else nil,
	}
end

function LeftHandDevices.start(passedDeps: LeftHandDeps?)
	if started then
		return
	end
	started = true
	deps = passedDeps or {}

	if not deps.TimeScale then
		local tsInst = Shared:FindFirstChild("TimeScale")
		if tsInst and tsInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, tsInst)
			if ok then
				timeScaleModule = mod
			end
		end
	end
	if not deps.ParkourController then
		local pcInst = script.Parent.Parent:FindFirstChild("Parkour")
		local modInst = pcInst and pcInst:FindFirstChild("ParkourController")
		if modInst and modInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, modInst)
			if ok then
				parkourModule = mod
			end
		end
	end

	resolveRemotes()
	ensureFolders()
	ensureUI()
	ensureHighlightAndBeams()
	rebuildDeviceModel()

	-- Zero soft-lock: gently release held Levitator object if player presses R to reload.
	CombatController.setBeforeReloadCallback(function()
		if heldPart then
			LeftHandDevices.releaseHeldObject(false)
		end
	end)

	table.insert(connections, UserInputService.InputBegan:Connect(onInputBegan))
	table.insert(connections, UserInputService.InputEnded:Connect(onInputEnded))
	table.insert(connections, RunService.RenderStepped:Connect(onRenderStepped))

	if player then
		table.insert(connections, player.CharacterAdded:Connect(function()
			stopGrapple(false)
			LeftHandDevices.releaseHeldObject(false)
			flareReserve = FLARE_MAX_RESERVE
			ensureUI()
			rebuildDeviceModel()
			emitState()
		end))
	end

	emitState()
end

function LeftHandDevices.destroy()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	LeftHandDevices.releaseHeldObject(false)
	stopGrapple(false)
	if viewFolder then
		viewFolder:Destroy()
		viewFolder = nil
	end
	if deviceGui then
		deviceGui:Destroy()
		deviceGui = nil
	end
	if chronoCC then
		chronoCC:Destroy()
		chronoCC = nil
	end
	started = false
end

return LeftHandDevices
