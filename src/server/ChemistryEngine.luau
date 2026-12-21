--!strict
-- ChemistryEngine.luau
-- Server-authoritative BotW-style systemic chemistry & destruction engine for 6gen2.
-- Also owns creation of ReplicatedStorage.Remotes (CombatHit, ChemistryEvent,
-- InteractEvent, EnemyToggleEvent, WarpEvent).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

export type RemoteSet = {
	Folder: Folder,
	CombatHit: RemoteEvent,
	ChemistryEvent: RemoteEvent,
	InteractEvent: RemoteEvent,
	EnemyToggleEvent: RemoteEvent,
	WarpEvent: RemoteEvent,
}

export type WaterQueryFn = (pos: Vector3) -> (number?, string?)
export type EnemyHitFn = (target: Instance, hitPos: Vector3, damage: number, kind: string, direction: Vector3?) -> boolean
export type EnemyFlashFn = (origin: Vector3, direction: Vector3, maxRange: number, coneDeg: number) -> number
export type EnemyDecoyFn = (position: Vector3, duration: number) -> ()

type OriginalSnapshot = {
	CFrame: CFrame,
	Size: Vector3,
	Color: Color3,
	Material: Enum.Material,
	Transparency: number,
	CanCollide: boolean,
	CanQuery: boolean,
	CanTouch: boolean,
	Anchored: boolean,
}

type WoodState = {
	Part: BasePart,
	Root: Instance,
	Original: OriginalSnapshot,
	HP: number,
	MaxHP: number,
	Heat: number,
	IgnitionTemp: number,
	Fuel: number,
	MaxFuel: number,
	State: string, -- "Dry" | "Wet" | "Burning" | "Charred" | "Broken"
	BreakOnBurn: boolean,
	FireObj: Fire?,
	LightObj: PointLight?,
	SmokeObj: Smoke?,
	CharTimer: number,
}

type GlassState = {
	Part: BasePart,
	Root: Instance,
	Original: OriginalSnapshot,
	HP: number,
	MaxHP: number,
	TintColor: Color3,
	IsStained: boolean,
	Shattered: boolean,
}

type GunpowderState = {
	Part: BasePart,
	Root: Instance,
	ModelParts: { { Part: BasePart, Original: OriginalSnapshot } },
	Original: OriginalSnapshot,
	Heat: number,
	FuseDelay: number,
	BlastRadius: number,
	Damage: number,
	Triggered: boolean,
	FuseRemaining: number,
	Detonated: boolean,
	FuseSpark: Fire?,
	FuseLight: PointLight?,
}

type DestructibleState = {
	Part: BasePart,
	Root: Instance,
	Original: OriginalSnapshot,
	HP: number,
	MaxHP: number,
	Broken: boolean,
}

type ConductNode = {
	Part: BasePart,
	Root: Instance,
	NodeType: string, -- "Source" | "Metal" | "Water" | "Receiver"
	Powered: boolean,
	OriginalColor: Color3,
	OriginalMaterial: Enum.Material,
}

type ArcVisual = {
	Attach0: Attachment,
	Attach1: Attachment,
	Beam: Beam,
	Key: string,
}

type ReceiverDoorState = {
	Part: BasePart,
	ClosedCF: CFrame,
	OpenCF: CFrame,
	Alpha: number,
}

local ChemistryEngine = {}

-- Constants
local CHEMISTRY_TICK_SEC = 0.10
local ELECTRIC_TICK_SEC = 0.20
local FIRE_SPREAD_RADIUS = 8.5
local HEAT_PER_SEC_DRY = 38.0
local HEAT_PER_SEC_RAIN = 9.0
local COOL_PER_SEC_DRY = 5.5
local COOL_PER_SEC_RAIN = 16.0
local MAX_BURNING_PARTS = 120
local MAX_CONDUCT_GAP = 16.0
local MAX_CONDUCT_HOPS = 64
local WATER_SHOCK_DAMAGE = 8.0
local WATER_SHOCK_INTERVAL = 0.55

local TAGS = {
	Wood = "Wood",
	Glass = "Glass",
	StainedGlass = "StainedGlass",
	Gunpowder = "Gunpowder",
	Metal = "Metal",
	Water = "Water",
	ElectricSource = "ElectricSource",
	ElectricReceiver = "ElectricReceiver",
	Destructible = "Destructible",
}

local initialized = false
local remotes: RemoteSet? = nil
local fxFolder: Folder? = nil
local arcFolder: Folder? = nil

-- Registries
local woodMap: { [BasePart]: WoodState } = {}
local glassMap: { [BasePart]: GlassState } = {}
local gunpowderMap: { [BasePart]: GunpowderState } = {}
local destructibleMap: { [BasePart]: DestructibleState } = {}
local metalMap: { [BasePart]: ConductNode } = {}
local waterMap: { [BasePart]: ConductNode } = {}
local sourceMap: { [BasePart]: ConductNode } = {}
local receiverMap: { [BasePart]: ConductNode } = {}
local receiverDoors: { [BasePart]: { ReceiverDoorState } } = {}
local activeArcs: { [string]: ArcVisual } = {}
local nodeIds: { [BasePart]: number } = {}
local nextNodeId = 1
local gunRootLookup: { [Instance]: GunpowderState } = {}
local burningCount = 0

local function getNodeId(part: BasePart): number
	local id = nodeIds[part]
	if id then
		return id
	end
	id = nextNodeId
	nextNodeId += 1
	nodeIds[part] = id
	return id
end

-- Callbacks / Integrations
local waterQueryFn: WaterQueryFn? = nil
local enemyHitFn: EnemyHitFn? = nil
local enemyFlashFn: EnemyFlashFn? = nil
local enemyDecoyFn: EnemyDecoyFn? = nil
local resetListeners: { () -> () } = {}

-- Accumulators
local chemAccum = 0.0
local elecAccum = 0.0
local shockAccum = 0.0
local arcJitterSeed = 0.0
local rng = Random.new()

-- Helpers
local function getWorldTimeScale(): number
	local attr = Workspace:GetAttribute("WorldTimeScale")
	if typeof(attr) == "number" then
		return math.clamp(attr, 0, 4)
	end
	return 1.0
end

local function ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureRemoteEvent(parent: Folder, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = parent
	return ev
end

function ChemistryEngine.EnsureRemotes(): RemoteSet
	if remotes then
		return remotes
	end
	local folder = ensureFolder(ReplicatedStorage, "Remotes")
	local set: RemoteSet = {
		Folder = folder,
		CombatHit = ensureRemoteEvent(folder, "CombatHit"),
		ChemistryEvent = ensureRemoteEvent(folder, "ChemistryEvent"),
		InteractEvent = ensureRemoteEvent(folder, "InteractEvent"),
		EnemyToggleEvent = ensureRemoteEvent(folder, "EnemyToggleEvent"),
		WarpEvent = ensureRemoteEvent(folder, "WarpEvent"),
	}
	remotes = set
	return set
end

local function snapshotPart(part: BasePart): OriginalSnapshot
	return {
		CFrame = part.CFrame,
		Size = part.Size,
		Color = part.Color,
		Material = part.Material,
		Transparency = part.Transparency,
		CanCollide = part.CanCollide,
		CanQuery = part.CanQuery,
		CanTouch = part.CanTouch,
		Anchored = part.Anchored,
	}
end

local function restoreSnapshot(part: BasePart, snap: OriginalSnapshot)
	if not part.Parent then
		return
	end
	part.Anchored = snap.Anchored
	part.AssemblyLinearVelocity = Vector3.zero
	part.AssemblyAngularVelocity = Vector3.zero
	part.CFrame = snap.CFrame
	part.Size = snap.Size
	part.Color = snap.Color
	part.Material = snap.Material
	part.Transparency = snap.Transparency
	part.CanCollide = snap.CanCollide
	part.CanQuery = snap.CanQuery
	part.CanTouch = snap.CanTouch
end

local function collectBaseParts(inst: Instance): { BasePart }
	local out: { BasePart } = {}
	if inst:IsA("BasePart") then
		table.insert(out, inst)
	elseif inst:IsA("Model") then
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				table.insert(out, desc)
			end
		end
	end
	return out
end

local function pickPrimaryPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	elseif inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart
		end
		local biggest: BasePart? = nil
		local bestVol = -1
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				local vol = desc.Size.X * desc.Size.Y * desc.Size.Z
				if vol > bestVol then
					bestVol = vol
					biggest = desc
				end
			end
		end
		return biggest
	end
	return nil
end

local function getAttrNum(inst: Instance, altInst: Instance?, names: { string }, fallback: number): number
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "number" then
			return v
		end
		if altInst then
			local v2 = altInst:GetAttribute(n)
			if typeof(v2) == "number" then
				return v2
			end
		end
	end
	return fallback
end

local function getAttrBool(inst: Instance, altInst: Instance?, names: { string }, fallback: boolean): boolean
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "boolean" then
			return v
		end
		if altInst then
			local v2 = altInst:GetAttribute(n)
			if typeof(v2) == "boolean" then
				return v2
			end
		end
	end
	return fallback
end

local function getAttrStr(inst: Instance, altInst: Instance?, names: { string }): string?
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "string" and v ~= "" then
			return v
		end
		if altInst then
			local v2 = altInst:GetAttribute(n)
			if typeof(v2) == "string" and v2 ~= "" then
				return v2
			end
		end
	end
	return nil
end

local function nearestPointOnBox(part: BasePart, worldPoint: Vector3): Vector3
	local localPt = part.CFrame:PointToObjectSpace(worldPoint)
	local half = part.Size * 0.5
	local clamped = Vector3.new(
		math.clamp(localPt.X, -half.X, half.X),
		math.clamp(localPt.Y, -half.Y, half.Y),
		math.clamp(localPt.Z, -half.Z, half.Z)
	)
	return part.CFrame:PointToWorldSpace(clamped)
end

local function boxGapPoints(a: BasePart, b: BasePart): (number, Vector3, Vector3)
	local pB = nearestPointOnBox(b, a.Position)
	local pA = nearestPointOnBox(a, pB)
	pB = nearestPointOnBox(b, pA)
	pA = nearestPointOnBox(a, pB)
	return (pB - pA).Magnitude, pA, pB
end

local function getFxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = ensureFolder(Workspace, "_ChemistryFX")
	return fxFolder :: Folder
end

local function getArcFolder(): Folder
	if arcFolder and arcFolder.Parent then
		return arcFolder
	end
	arcFolder = ensureFolder(getFxFolder(), "ElectricArcs")
	return arcFolder :: Folder
end

local function broadcastChem(kind: string, payload: { [string]: any })
	local r = ChemistryEngine.EnsureRemotes()
	payload.Kind = kind
	r.ChemistryEvent:FireAllClients(kind, payload)
end

-- Visual Debris / Steam / Explosion FX
local function spawnDebrisChunk(
	pos: Vector3,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	velocity: Vector3,
	lifetime: number
)
	local chunk = Instance.new("Part")
	chunk.Size = size
	chunk.Color = color
	chunk.Material = material
	chunk.Transparency = transparency
	chunk.CanCollide = true
	chunk.CanQuery = false
	chunk.CanTouch = false
	chunk.Anchored = false
	chunk.CFrame = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
	chunk.Parent = getFxFolder()
	chunk.AssemblyLinearVelocity = velocity
	chunk.AssemblyAngularVelocity = Vector3.new(
		rng:NextNumber(-14, 14),
		rng:NextNumber(-14, 14),
		rng:NextNumber(-14, 14)
	)
	Debris:AddItem(chunk, lifetime)
end

local function spawnSteamBurst(pos: Vector3)
	local holder = Instance.new("Part")
	holder.Size = Vector3.new(0.5, 0.5, 0.5)
	holder.Position = pos
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Parent = getFxFolder()

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(238, 242, 246), Color3.fromRGB(210, 222, 232))
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 4.8),
	})
	emitter.Lifetime = NumberRange.new(0.9, 1.6)
	emitter.Speed = NumberRange.new(4, 10)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, 8, 0)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(16)

	Debris:AddItem(holder, 2.2)
end

local function spawnSparkBurst(pos: Vector3, color: Color3, count: number)
	local holder = Instance.new("Part")
	holder.Size = Vector3.new(0.3, 0.3, 0.3)
	holder.Position = pos
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Parent = getFxFolder()

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.fromRGB(255, 250, 220))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.38),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	emitter.Lifetime = NumberRange.new(0.18, 0.42)
	emitter.Speed = NumberRange.new(10, 28)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -45, 0)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)

	Debris:AddItem(holder, 0.8)
end

local function spawnExplosionVisual(pos: Vector3, radius: number)
	local root = Instance.new("Part")
	root.Size = Vector3.new(1, 1, 1)
	root.Shape = Enum.PartType.Ball
	root.Color = Color3.fromRGB(255, 168, 56)
	root.Material = Enum.Material.Neon
	root.Transparency = 0.08
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Position = pos
	root.Parent = getFxFolder()

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 72)
	light.Brightness = 8
	light.Range = math.clamp(radius * 2.2, 20, 60)
	light.Parent = root

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 96)),
		ColorSequenceKeypoint.new(0.3, Color3.fromRGB(72, 62, 58)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(36, 32, 36)),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(0.5, radius * 0.55),
		NumberSequenceKeypoint.new(1, radius * 0.85),
	})
	smoke.Lifetime = NumberRange.new(1.0, 2.2)
	smoke.Speed = NumberRange.new(8, 28)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Acceleration = Vector3.new(0, 12, 0)
	smoke.Drag = 2.5
	smoke.Rate = 0
	smoke.Parent = root
	smoke:Emit(28)

	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 224, 120), Color3.fromRGB(255, 92, 36))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	embers.Lifetime = NumberRange.new(0.35, 0.9)
	embers.Speed = NumberRange.new(18, 48)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Acceleration = Vector3.new(0, -52, 0)
	embers.Rate = 0
	embers.Parent = root
	embers:Emit(26)

	task.spawn(function()
		local elapsed = 0
		local dur = 0.34
		while elapsed < dur and root.Parent do
			local dt = RunService.Heartbeat:Wait()
			elapsed += dt
			local t = math.clamp(elapsed / dur, 0, 1)
			local s = 2 + (radius * 1.45) * (1 - (1 - t) ^ 2)
			root.Size = Vector3.new(s, s, s)
			root.Transparency = 0.08 + t * 0.92
			light.Brightness = 8 * (1 - t)
		end
		if root.Parent then
			root.Transparency = 1
			light.Enabled = false
		end
	end)

	for i = 1, 10 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.35, 1.3), rng:NextNumber(-1, 1)).Unit
		local isIron = i <= 3
		spawnDebrisChunk(
			pos + dir * 1.2,
			isIron and Vector3.new(0.35, 0.35, 1.4) or Vector3.new(0.4, 0.25, 1.5),
			isIron and Color3.fromRGB(68, 66, 74) or Color3.fromRGB(92, 62, 42),
			isIron and Enum.Material.Metal or Enum.Material.WoodPlanks,
			0,
			dir * rng:NextNumber(22, 48),
			rng:NextNumber(1.6, 2.8)
		)
	end

	Debris:AddItem(root, 2.8)
end

local function hasNearbyWater(pos: Vector3, part: BasePart?): boolean
	if waterQueryFn then
		local wy = waterQueryFn(pos)
		if wy and pos.Y <= wy + 0.8 then
			return true
		end
	end
	for wPart, _ in waterMap do
		if wPart.Parent then
			local localPt = wPart.CFrame:PointToObjectSpace(pos)
			local half = wPart.Size * 0.5
			if
				math.abs(localPt.X) <= half.X + 0.5
				and math.abs(localPt.Z) <= half.Z + 0.5
				and localPt.Y <= half.Y + 0.6
				and localPt.Y >= -half.Y - 1.5
			then
				return true
			end
			if part then
				local topY = wPart.Position.Y + wPart.Size.Y * 0.5
				local bottomPartY = part.Position.Y - part.Size.Y * 0.5
				if
					math.abs(part.Position.X - wPart.Position.X) <= (part.Size.X + wPart.Size.X) * 0.5
					and math.abs(part.Position.Z - wPart.Position.Z) <= (part.Size.Z + wPart.Size.Z) * 0.5
					and bottomPartY <= topY + 0.3
					and part.Position.Y + part.Size.Y * 0.5 >= wPart.Position.Y - wPart.Size.Y * 0.5
				then
					return true
				end
			end
		end
	end
	return false
end

-- Fire Control
local function extinguishWood(st: WoodState, spawnSteam: boolean)
	if st.FireObj then
		st.FireObj:Destroy()
		st.FireObj = nil
	end
	if st.LightObj then
		st.LightObj:Destroy()
		st.LightObj = nil
	end
	if st.SmokeObj then
		st.SmokeObj:Destroy()
		st.SmokeObj = nil
	end
	if st.State == "Burning" then
		burningCount = math.max(0, burningCount - 1)
	end
	st.Heat = 0
	if st.State ~= "Broken" and st.State ~= "Charred" then
		st.State = spawnSteam and "Wet" or "Dry"
		st.Part:SetAttribute("State", st.State)
		CollectionService:RemoveTag(st.Part, "Burning")
	end
	if spawnSteam and st.Part.Parent then
		spawnSteamBurst(st.Part.Position + Vector3.new(0, st.Part.Size.Y * 0.25, 0))
		broadcastChem("Steam", { Position = st.Part.Position })
	end
end

local function igniteWood(st: WoodState)
	if st.State == "Burning" or st.State == "Broken" or st.State == "Charred" then
		return
	end
	if burningCount >= MAX_BURNING_PARTS then
		return
	end
	if hasNearbyWater(st.Part.Position, st.Part) then
		spawnSteamBurst(st.Part.Position)
		return
	end
	st.State = "Burning"
	st.Heat = math.max(st.Heat, st.IgnitionTemp)
	st.Part:SetAttribute("State", "Burning")
	CollectionService:AddTag(st.Part, "Burning")
	burningCount += 1

	local maxDim = math.max(st.Part.Size.X, st.Part.Size.Y, st.Part.Size.Z)
	local fire = Instance.new("Fire")
	fire.Size = math.clamp(maxDim * 1.4, 3, 14)
	fire.Heat = math.clamp(maxDim * 1.2, 4, 14)
	fire.Color = Color3.fromRGB(255, 162, 54)
	fire.SecondaryColor = Color3.fromRGB(215, 62, 24)
	fire.Parent = st.Part
	st.FireObj = fire

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 152, 62)
	light.Brightness = 2.6
	light.Range = math.clamp(14 + maxDim * 1.8, 16, 36)
	light.Parent = st.Part
	st.LightObj = light

	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(58, 52, 50)
	smoke.Opacity = 0.25
	smoke.Size = math.clamp(maxDim * 0.7, 1.5, 6)
	smoke.RiseVelocity = 4.5
	smoke.Parent = st.Part
	st.SmokeObj = smoke

	broadcastChem("FireStart", { Part = st.Part, Position = st.Part.Position })
end

local function breakWood(st: WoodState, impulseDir: Vector3?)
	if st.State == "Broken" then
		return
	end
	extinguishWood(st, false)
	st.State = "Broken"
	st.Part:SetAttribute("State", "Broken")
	st.Part:SetAttribute("Broken", true)

	local pos = st.Part.Position
	local color = st.Part.Color
	local size = st.Part.Size
	local dir = if impulseDir and impulseDir.Magnitude > 0.01 then impulseDir.Unit else Vector3.new(0, 1, 0)

	st.Part.Transparency = 1
	st.Part.CanCollide = false
	st.Part.CanQuery = false
	st.Part.CanTouch = false

	local splinters = 8
	for _ = 1, splinters do
		local jitter = Vector3.new(
			rng:NextNumber(-size.X * 0.35, size.X * 0.35),
			rng:NextNumber(-size.Y * 0.35, size.Y * 0.35),
			rng:NextNumber(-size.Z * 0.35, size.Z * 0.35)
		)
		local vel = dir * rng:NextNumber(10, 26)
			+ Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(8, 22), rng:NextNumber(-14, 14))
		spawnDebrisChunk(
			pos + jitter,
			Vector3.new(rng:NextNumber(0.22, 0.45), rng:NextNumber(0.18, 0.36), rng:NextNumber(0.9, 2.2)),
			color,
			Enum.Material.WoodPlanks,
			0,
			vel,
			rng:NextNumber(1.8, 3.2)
		)
	end

	broadcastChem("WoodBreak", { Position = pos, Color = color })
end

-- Glass Shatter
local function shatterGlass(st: GlassState, impulseDir: Vector3?)
	if st.Shattered then
		return
	end
	st.Shattered = true
	st.Part:SetAttribute("Shattered", true)
	st.Part.Transparency = 1
	st.Part.CanCollide = false
	st.Part.CanQuery = false
	st.Part.CanTouch = false

	local pos = st.Part.Position
	local size = st.Part.Size
	local dir = if impulseDir and impulseDir.Magnitude > 0.01 then impulseDir.Unit else Vector3.new(0, 0.5, 1).Unit

	local count = if st.IsStained then 12 else 10
	for _ = 1, count do
		local offset = Vector3.new(
			rng:NextNumber(-size.X * 0.4, size.X * 0.4),
			rng:NextNumber(-size.Y * 0.4, size.Y * 0.4),
			rng:NextNumber(-size.Z * 0.4, size.Z * 0.4)
		)
		local shardVel = dir * rng:NextNumber(8, 22)
			+ Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(3, 14), rng:NextNumber(-12, 12))
		spawnDebrisChunk(
			pos + offset,
			Vector3.new(rng:NextNumber(0.35, 1.0), rng:NextNumber(0.35, 1.0), 0.12),
			st.TintColor,
			Enum.Material.Glass,
			if st.IsStained then 0.28 else 0.45,
			shardVel,
			rng:NextNumber(1.6, 2.8)
		)
	end

	broadcastChem("Shatter", {
		Position = pos,
		Color = st.TintColor,
		IsStained = st.IsStained,
	})
end

-- General Destructible Break
local function breakDestructible(st: DestructibleState, impulseDir: Vector3?)
	if st.Broken then
		return
	end
	st.Broken = true
	st.Part:SetAttribute("Broken", true)
	st.Part.Transparency = 1
	st.Part.CanCollide = false
	st.Part.CanQuery = false
	st.Part.CanTouch = false

	local pos = st.Part.Position
	local color = st.Part.Color
	local mat = st.Part.Material
	local dir = if impulseDir and impulseDir.Magnitude > 0.01 then impulseDir.Unit else Vector3.new(0, 1, 0)
	for _ = 1, 7 do
		local vel = dir * rng:NextNumber(8, 22)
			+ Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(6, 18), rng:NextNumber(-12, 12))
		spawnDebrisChunk(
			pos + Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(-0.4, 0.6), rng:NextNumber(-0.6, 0.6)),
			Vector3.new(rng:NextNumber(0.35, 0.9), rng:NextNumber(0.3, 0.8), rng:NextNumber(0.35, 0.9)),
			color,
			mat,
			0,
			vel,
			rng:NextNumber(1.6, 2.8)
		)
	end
	broadcastChem("Debris", { Position = pos, Color = color })
end

-- Gunpowder Trigger & Explosion
local function triggerGunpowder(st: GunpowderState, customDelay: number?)
	if st.Triggered or st.Detonated then
		return
	end
	st.Triggered = true
	st.FuseRemaining = math.max(0, customDelay or st.FuseDelay)
	st.Part:SetAttribute("Triggered", true)
	if st.Root ~= st.Part then
		st.Root:SetAttribute("Triggered", true)
	end

	if st.FuseRemaining > 0.02 and st.Part.Parent then
		local fire = Instance.new("Fire")
		fire.Size = 3.5
		fire.Heat = 6
		fire.Color = Color3.fromRGB(255, 220, 96)
		fire.SecondaryColor = Color3.fromRGB(255, 92, 24)
		fire.Parent = st.Part
		st.FuseSpark = fire

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 68)
		light.Brightness = 4
		light.Range = 14
		light.Parent = st.Part
		st.FuseLight = light
	end
end

function ChemistryEngine.TriggerExplosion(pos: Vector3, radius: number, damage: number, ignoreRoot: Instance?)
	local rad = math.max(4, radius)
	spawnExplosionVisual(pos, rad)
	broadcastChem("Explosion", { Position = pos, Radius = rad, Damage = damage })

	-- Damage & ignite nearby wood
	for wPart, wSt in woodMap do
		if wPart.Parent and wSt.State ~= "Broken" then
			local dist = (nearestPointOnBox(wPart, pos) - pos).Magnitude
			if dist <= rad * 1.15 then
				local falloff = math.clamp(1 - (dist / (rad * 1.15)), 0.15, 1)
				local outDir = (wPart.Position - pos)
				if dist <= rad * 0.72 then
					wSt.HP -= damage * falloff
					if wSt.HP <= 0 then
						breakWood(wSt, outDir)
					else
						igniteWood(wSt)
					end
				else
					wSt.Heat += 120 * falloff
					if wSt.Heat >= wSt.IgnitionTemp then
						igniteWood(wSt)
					end
				end
			end
		end
	end

	-- Shatter nearby glass & stained glass
	for gPart, gSt in glassMap do
		if gPart.Parent and not gSt.Shattered then
			local dist = (nearestPointOnBox(gPart, pos) - pos).Magnitude
			if dist <= rad * 1.25 then
				shatterGlass(gSt, gPart.Position - pos)
			end
		end
	end

	-- Break destructibles
	for dPart, dSt in destructibleMap do
		if dPart.Parent and not dSt.Broken then
			local dist = (nearestPointOnBox(dPart, pos) - pos).Magnitude
			if dist <= rad then
				local falloff = math.clamp(1 - (dist / rad), 0.2, 1)
				dSt.HP -= damage * falloff
				if dSt.HP <= 0 then
					breakDestructible(dSt, dPart.Position - pos)
				end
			end
		end
	end

	-- Staggered chain-explosions on neighboring gunpowder barrels
	local chainIdx = 0
	for bPart, bSt in gunpowderMap do
		if bPart.Parent and not bSt.Triggered and not bSt.Detonated and bSt.Root ~= ignoreRoot then
			local dist = (bPart.Position - pos).Magnitude
			if dist <= rad * 1.30 then
				chainIdx += 1
				local stagger = 0.11 + math.min(0.45, dist / math.max(rad, 1) * 0.16) + chainIdx * 0.04
				triggerGunpowder(bSt, stagger)
			end
		end
	end

	-- Damage enemies via EnemyDirector callback
	if enemyHitFn then
		local hitModels: { [Instance]: boolean } = {}
		local enemiesFolder = Workspace:FindFirstChild("_Enemies")
		if enemiesFolder then
			for _, enemy in enemiesFolder:GetChildren() do
				if enemy:IsA("Model") and enemy ~= ignoreRoot and not hitModels[enemy] then
					local pivotPos = enemy:GetPivot().Position
					local dist = (pivotPos - pos).Magnitude
					if dist <= rad then
						hitModels[enemy] = true
						local falloff = math.clamp(1 - (dist / rad), 0.2, 1)
						enemyHitFn(enemy, pivotPos, damage * falloff, "Explosion", (pivotPos - pos))
					end
				end
			end
		end
	end

	-- Gentle player knockback & capped blast damage (never unfair in Safe Crack)
	if not Workspace:GetAttribute("SafeCrackActive") then
		for _, plr in Players:GetPlayers() do
			local char = plr.Character
			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 then
					local dist = (hrp.Position - pos).Magnitude
					if dist <= rad then
						local falloff = math.clamp(1 - (dist / rad), 0.15, 1)
						local dir = (hrp.Position - pos)
						local push = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, 1, 0)
						hrp.AssemblyLinearVelocity += (push * 26 + Vector3.new(0, 14, 0)) * falloff
						-- Soft cap on self-blast so barrel testing stays fun
						hum:TakeDamage(math.min(55, damage * 0.45 * falloff))
					end
				end
			end
		end
	end
end

local function detonateGunpowder(st: GunpowderState)
	if st.Detonated then
		return
	end
	st.Detonated = true
	if st.FuseSpark then
		st.FuseSpark:Destroy()
		st.FuseSpark = nil
	end
	if st.FuseLight then
		st.FuseLight:Destroy()
		st.FuseLight = nil
	end
	local pos = st.Part.Position
	for _, entry in st.ModelParts do
		if entry.Part.Parent then
			entry.Part.Transparency = 1
			entry.Part.CanCollide = false
			entry.Part.CanQuery = false
			entry.Part.CanTouch = false
		end
	end
	st.Part:SetAttribute("Detonated", true)
	ChemistryEngine.TriggerExplosion(pos, st.BlastRadius, st.Damage, st.Root)
end

-- Registration
local function registerWood(inst: Instance)
	for _, part in collectBaseParts(inst) do
		if woodMap[part] then
			continue
		end
		local maxHP = getAttrNum(part, inst, { "MaxHP", "HP" }, 60)
		local fuel = getAttrNum(part, inst, { "FuelSec", "Fuel" }, 14)
		local st: WoodState = {
			Part = part,
			Root = inst,
			Original = snapshotPart(part),
			HP = maxHP,
			MaxHP = maxHP,
			Heat = getAttrNum(part, inst, { "Heat" }, 0),
			IgnitionTemp = getAttrNum(part, inst, { "IgnitionTemp" }, 100),
			Fuel = fuel,
			MaxFuel = fuel,
			State = getAttrStr(part, inst, { "State" }) or "Dry",
			BreakOnBurn = getAttrBool(part, inst, { "BreakOnBurn" }, false),
			FireObj = nil,
			LightObj = nil,
			SmokeObj = nil,
			CharTimer = 0,
		}
		woodMap[part] = st
		if st.State == "Burning" then
			st.State = "Dry"
			igniteWood(st)
		end
	end
end

local function registerGlass(inst: Instance, isStained: boolean)
	for _, part in collectBaseParts(inst) do
		if glassMap[part] then
			continue
		end
		local tintAttr = part:GetAttribute("TintColor")
		if typeof(tintAttr) ~= "Color3" then
			tintAttr = inst:GetAttribute("TintColor")
		end
		local tint: Color3 = if typeof(tintAttr) == "Color3" then tintAttr else part.Color
		local hp = getAttrNum(part, inst, { "MaxHP", "HP" }, 15)
		glassMap[part] = {
			Part = part,
			Root = inst,
			Original = snapshotPart(part),
			HP = hp,
			MaxHP = hp,
			TintColor = tint,
			IsStained = isStained,
			Shattered = false,
		}
	end
end

local function registerGunpowder(inst: Instance)
	if gunRootLookup[inst] then
		return
	end
	local primary = pickPrimaryPart(inst)
	if not primary then
		return
	end
	local entries: { { Part: BasePart, Original: OriginalSnapshot } } = {}
	for _, p in collectBaseParts(inst) do
		table.insert(entries, { Part = p, Original = snapshotPart(p) })
	end
	local st: GunpowderState = {
		Part = primary,
		Root = inst,
		ModelParts = entries,
		Original = snapshotPart(primary),
		Heat = 0,
		FuseDelay = getAttrNum(primary, inst, { "FuseDelay" }, 0.14),
		BlastRadius = getAttrNum(primary, inst, { "BlastRadius", "Radius" }, 20),
		Damage = getAttrNum(primary, inst, { "Damage" }, 150),
		Triggered = false,
		FuseRemaining = 0,
		Detonated = false,
		FuseSpark = nil,
		FuseLight = nil,
	}
	gunRootLookup[inst] = st
	for _, entry in entries do
		gunpowderMap[entry.Part] = st
	end
end

local function registerDestructible(inst: Instance)
	for _, part in collectBaseParts(inst) do
		if destructibleMap[part] then
			continue
		end
		local maxHP = getAttrNum(part, inst, { "MaxHP", "HP" }, 50)
		destructibleMap[part] = {
			Part = part,
			Root = inst,
			Original = snapshotPart(part),
			HP = maxHP,
			MaxHP = maxHP,
			Broken = false,
		}
	end
end

local function registerConduct(inst: Instance, nodeType: string, targetMap: { [BasePart]: ConductNode })
	local parts = collectBaseParts(inst)
	if nodeType == "Source" or nodeType == "Receiver" then
		local primary = pickPrimaryPart(inst)
		if primary then
			parts = { primary }
		end
	end
	for _, part in parts do
		if targetMap[part] then
			continue
		end
		targetMap[part] = {
			Part = part,
			Root = inst,
			NodeType = nodeType,
			Powered = false,
			OriginalColor = part.Color,
			OriginalMaterial = part.Material,
		}
	end
end

local function registerTagInstance(tag: string, inst: Instance)
	if tag == TAGS.Wood then
		registerWood(inst)
	elseif tag == TAGS.Glass then
		registerGlass(inst, false)
	elseif tag == TAGS.StainedGlass then
		registerGlass(inst, true)
	elseif tag == TAGS.Gunpowder then
		registerGunpowder(inst)
	elseif tag == TAGS.Metal then
		registerConduct(inst, "Metal", metalMap)
	elseif tag == TAGS.Water then
		registerConduct(inst, "Water", waterMap)
	elseif tag == TAGS.ElectricSource then
		registerConduct(inst, "Source", sourceMap)
	elseif tag == TAGS.ElectricReceiver then
		registerConduct(inst, "Receiver", receiverMap)
	elseif tag == TAGS.Destructible then
		registerDestructible(inst)
	end
end

local function unregisterTagInstance(tag: string, inst: Instance)
	local parts = collectBaseParts(inst)
	if tag == TAGS.Wood then
		for _, p in parts do
			local st = woodMap[p]
			if st then
				extinguishWood(st, false)
				woodMap[p] = nil
			end
		end
	elseif tag == TAGS.Glass or tag == TAGS.StainedGlass then
		for _, p in parts do
			glassMap[p] = nil
		end
	elseif tag == TAGS.Gunpowder then
		local st = gunRootLookup[inst]
		if st then
			if st.FuseSpark then
				st.FuseSpark:Destroy()
			end
			if st.FuseLight then
				st.FuseLight:Destroy()
			end
			for _, e in st.ModelParts do
				gunpowderMap[e.Part] = nil
			end
			gunRootLookup[inst] = nil
		end
	elseif tag == TAGS.Metal then
		for _, p in parts do
			metalMap[p] = nil
		end
	elseif tag == TAGS.Water then
		for _, p in parts do
			waterMap[p] = nil
		end
	elseif tag == TAGS.ElectricSource then
		for _, p in parts do
			sourceMap[p] = nil
		end
	elseif tag == TAGS.ElectricReceiver then
		for _, p in parts do
			receiverMap[p] = nil
			receiverDoors[p] = nil
		end
	elseif tag == TAGS.Destructible then
		for _, p in parts do
			destructibleMap[p] = nil
		end
	end
end

-- Linked Doors / Lamps for ElectricReceiver
local function findLinkedDoorsForReceiver(node: ConductNode): { ReceiverDoorState }
	local cached = receiverDoors[node.Part]
	if cached then
		return cached
	end
	local list: { ReceiverDoorState } = {}
	local linkId = getAttrStr(node.Part, node.Root, { "LinkId", "TargetId", "CircuitId", "DoorId" })
	local objVal = node.Part:FindFirstChild("Target") or node.Root:FindFirstChild("Target") or node.Part:FindFirstChild("LinkedDoor")
	if objVal and objVal:IsA("ObjectValue") and objVal.Value then
		for _, p in collectBaseParts(objVal.Value) do
			local offAttr = p:GetAttribute("OpenOffset")
			local offset = if typeof(offAttr) == "Vector3" then offAttr else Vector3.new(0, 11, 0)
			table.insert(list, { Part = p, ClosedCF = p.CFrame, OpenCF = p.CFrame + offset, Alpha = 0 })
		end
	end
	if linkId then
		for _, tagName in { "ElectricDoor", "ElectricGate", "LockedDoor", "VaultDoor" } do
			for _, inst in CollectionService:GetTagged(tagName) do
				local dLink = getAttrStr(inst, inst.Parent, { "LinkId", "TargetId", "CircuitId", "DoorId" })
				if dLink == linkId then
					for _, p in collectBaseParts(inst) do
						local offAttr = p:GetAttribute("OpenOffset")
						local offset = if typeof(offAttr) == "Vector3" then offAttr else Vector3.new(0, 11, 0)
						table.insert(list, { Part = p, ClosedCF = p.CFrame, OpenCF = p.CFrame + offset, Alpha = 0 })
					end
				end
			end
		end
	end
	receiverDoors[node.Part] = list
	return list
end

local function updateReceiverVisuals(node: ConductNode, powered: boolean)
	node.Part:SetAttribute("Powered", powered)
	if node.Root ~= node.Part then
		node.Root:SetAttribute("Powered", powered)
	end
	local lampColor = Color3.fromRGB(110, 210, 255)
	if powered then
		node.Part.Color = lampColor
		node.Part.Material = Enum.Material.Neon
	else
		node.Part.Color = node.OriginalColor
		node.Part.Material = node.OriginalMaterial
	end
	for _, desc in node.Root:GetDescendants() do
		if desc:IsA("Light") then
			desc.Enabled = powered
		elseif desc:IsA("BasePart") and desc ~= node.Part then
			local lname = string.lower(desc.Name)
			if string.find(lname, "lamp") or string.find(lname, "bulb") or string.find(lname, "indicator") or string.find(lname, "glow") then
				desc.Color = if powered then Color3.fromRGB(255, 206, 108) else Color3.fromRGB(68, 66, 72)
				desc.Material = if powered then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

-- Electric Arc Beam management
local function getOrCreateArc(key: string, pA: Vector3, pB: Vector3): ArcVisual
	local existing = activeArcs[key]
	if existing and existing.Attach0.Parent and existing.Attach1.Parent and existing.Beam.Parent then
		existing.Attach0.WorldPosition = pA
		existing.Attach1.WorldPosition = pB
		return existing
	end
	local folder = getArcFolder()
	local anchorPart = folder:FindFirstChild("_ArcRoot")
	if not anchorPart or not anchorPart:IsA("BasePart") then
		local ap = Instance.new("Part")
		ap.Name = "_ArcRoot"
		ap.Size = Vector3.new(0.1, 0.1, 0.1)
		ap.CFrame = CFrame.new(0, 0, 0)
		ap.Anchored = true
		ap.CanCollide = false
		ap.CanQuery = false
		ap.CanTouch = false
		ap.Transparency = 1
		ap.Parent = folder
		anchorPart = ap
	end

	local a0 = Instance.new("Attachment")
	a0.WorldPosition = pA
	a0.Parent = anchorPart

	local a1 = Instance.new("Attachment")
	a1.WorldPosition = pB
	a1.Parent = anchorPart

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(110, 190, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(210, 148, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 190, 255)),
	})
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 8
	beam.Width0 = 0.28
	beam.Width1 = 0.22
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.5, 0.0),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	beam.Parent = anchorPart

	local visual: ArcVisual = { Attach0 = a0, Attach1 = a1, Beam = beam, Key = key }
	activeArcs[key] = visual
	return visual
end

local function stepElectricityBFS()
	local conductables: { ConductNode } = {}
	for _, n in metalMap do
		if n.Part.Parent then
			n.Powered = false
			table.insert(conductables, n)
		end
	end
	for _, n in waterMap do
		if n.Part.Parent then
			n.Powered = false
			table.insert(conductables, n)
		end
	end
	for _, n in receiverMap do
		if n.Part.Parent then
			n.Powered = false
			table.insert(conductables, n)
		end
	end

	local queue: { { Node: ConductNode, Hops: number } } = {}
	local visited: { [BasePart]: boolean } = {}
	local activeKeys: { [string]: boolean } = {}
	arcJitterSeed += 1

	for sPart, sNode in sourceMap do
		if sPart.Parent then
			local active = getAttrBool(sPart, sNode.Root, { "Active", "Enabled", "SourceOn" }, true)
			sNode.Powered = active
			sPart:SetAttribute("Electrified", active)
			if active then
				visited[sPart] = true
				table.insert(queue, { Node = sNode, Hops = 0 })
			end
		end
	end

	local head = 1
	local arcCount = 0
	local maxArcs = 48
	while head <= #queue do
		local item = queue[head]
		head += 1
		local curr = item.Node
		if item.Hops >= MAX_CONDUCT_HOPS then
			continue
		end
		-- Receivers are terminals (still power them, don't jump further unless also tagged Metal)
		if curr.NodeType == "Receiver" then
			continue
		end
		for _, cand in conductables do
			if not visited[cand.Part] and cand.Part ~= curr.Part then
				-- Skip shattered/broken parts if any
				local gSt = glassMap[cand.Part]
				if gSt and gSt.Shattered then
					continue
				end
				local gap, pA, pB = boxGapPoints(curr.Part, cand.Part)
				if gap <= MAX_CONDUCT_GAP then
					visited[cand.Part] = true
					cand.Powered = true
					table.insert(queue, { Node = cand, Hops = item.Hops + 1 })

					if arcCount < maxArcs then
						arcCount += 1
						local key = tostring(getNodeId(curr.Part)) .. "->" .. tostring(getNodeId(cand.Part))
						activeKeys[key] = true
						local arc = getOrCreateArc(key, pA, pB)
						arc.Beam.CurveSize0 = rng:NextNumber(-1.4, 1.4)
						arc.Beam.CurveSize1 = rng:NextNumber(-1.4, 1.4)
						arc.Beam.Width0 = rng:NextNumber(0.20, 0.42)
						arc.Beam.Width1 = rng:NextNumber(0.16, 0.36)
					end
				end
			end
		end
	end

	-- Prune inactive arcs
	for key, vis in activeArcs do
		if not activeKeys[key] then
			vis.Beam:Destroy()
			vis.Attach0:Destroy()
			vis.Attach1:Destroy()
			activeArcs[key] = nil
		end
	end

	-- Apply electrified tags/attributes & notify receivers
	for _, n in metalMap do
		if n.Part.Parent then
			n.Part:SetAttribute("Electrified", n.Powered)
			if n.Powered then
				CollectionService:AddTag(n.Part, "Electrified")
			else
				CollectionService:RemoveTag(n.Part, "Electrified")
			end
		end
	end
	for _, n in waterMap do
		if n.Part.Parent then
			n.Part:SetAttribute("Electrified", n.Powered)
			if n.Powered then
				CollectionService:AddTag(n.Part, "Electrified")
			else
				CollectionService:RemoveTag(n.Part, "Electrified")
			end
		end
	end
	for rPart, rNode in receiverMap do
		if rPart.Parent then
			local prev = rPart:GetAttribute("Powered") == true
			if prev ~= rNode.Powered then
				updateReceiverVisuals(rNode, rNode.Powered)
				broadcastChem("ElectricPowered", { Part = rPart, Powered = rNode.Powered })
			end
		end
	end
end

local function stepReceiverDoors(worldDt: number)
	for rPart, rNode in receiverMap do
		local doors = receiverDoors[rPart]
		if rPart.Parent then
			if not doors then
				doors = findLinkedDoorsForReceiver(rNode)
			end
			if doors and #doors > 0 then
				local target = if rNode.Powered then 1.0 else 0.0
				for _, d in doors do
					if d.Part.Parent and d.Alpha ~= target then
						local speed = 0.85 * worldDt
						if d.Alpha < target then
							d.Alpha = math.min(target, d.Alpha + speed)
						else
							d.Alpha = math.max(target, d.Alpha - speed)
						end
						local smooth = d.Alpha * d.Alpha * (3 - 2 * d.Alpha)
						d.Part.CFrame = d.ClosedCF:Lerp(d.OpenCF, smooth)
					end
				end
			end
		end
	end
end

local function stepWaterShock()
	if Workspace:GetAttribute("SafeCrackActive") then
		return
	end
	for wPart, wNode in waterMap do
		if wNode.Powered and wPart.Parent then
			for _, plr in Players:GetPlayers() do
				local char = plr.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 then
					local localPt = wPart.CFrame:PointToObjectSpace(hrp.Position)
					local half = wPart.Size * 0.5
					if
						math.abs(localPt.X) <= half.X + 0.5
						and math.abs(localPt.Z) <= half.Z + 0.5
						and localPt.Y <= half.Y + 2.5
						and localPt.Y >= -half.Y - 1.0
					then
						hum:TakeDamage(WATER_SHOCK_DAMAGE)
						spawnSparkBurst(hrp.Position - Vector3.new(0, 2, 0), Color3.fromRGB(120, 200, 255), 8)
					end
				end
			end
		end
	end
end

-- Public Wet Volume Hook (called by WaterAndMachinery when canal locks rise!)
function ChemistryEngine.ApplyWetVolume(minPt: Vector3, maxPt: Vector3, waterY: number)
	for wPart, st in woodMap do
		if wPart.Parent and st.State == "Burning" then
			local p = wPart.Position
			if p.X >= minPt.X - 1 and p.X <= maxPt.X + 1 and p.Z >= minPt.Z - 1 and p.Z <= maxPt.Z + 1 and p.Y <= waterY + 1.2 then
				extinguishWood(st, true)
			end
		end
	end
	for _, st in gunRootLookup do
		if st.Triggered and not st.Detonated and st.Part.Parent then
			local p = st.Part.Position
			if p.X >= minPt.X - 1 and p.X <= maxPt.X + 1 and p.Z >= minPt.Z - 1 and p.Z <= maxPt.Z + 1 and p.Y <= waterY + 1.0 then
				st.Triggered = false
				if st.FuseSpark then
					st.FuseSpark:Destroy()
					st.FuseSpark = nil
				end
				if st.FuseLight then
					st.FuseLight:Destroy()
					st.FuseLight = nil
				end
				spawnSteamBurst(p)
			end
		end
	end
end

-- Combat Hit Entry Point (handles bullets, lasers, flares, sawblades, grenades, flashbulbs, decoys)
function ChemistryEngine.HandleCombatHit(
	target: Instance?,
	position: Vector3?,
	damage: number?,
	kind: string?,
	direction: Vector3?,
	extra: { [string]: any }?
)
	local hitKind = kind or "Bullet"
	local dmg = damage or 25
	local hitPos = position

	if hitKind == "Flashbulb" then
		local origin = hitPos or Vector3.zero
		local dir = direction or Vector3.new(0, 0, -1)
		local range = if extra and typeof(extra.Range) == "number" then extra.Range else 32
		local cone = if extra and typeof(extra.ConeDeg) == "number" then extra.ConeDeg else 72
		if enemyFlashFn then
			enemyFlashFn(origin, dir, range, cone)
		end
		broadcastChem("Flashbulb", { Position = origin, Direction = dir })
		return
	end

	if hitKind == "Decoy" then
		local pos = hitPos or Vector3.zero
		local dur = if extra and typeof(extra.Duration) == "number" then extra.Duration else 9.0
		if enemyDecoyFn then
			enemyDecoyFn(pos, dur)
		end
		broadcastChem("Decoy", { Position = pos, Duration = dur })
		return
	end

	if hitKind == "Explosion" then
		if hitPos then
			local rad = if extra and typeof(extra.Radius) == "number" then extra.Radius else 20
			ChemistryEngine.TriggerExplosion(hitPos, rad, dmg, nil)
		end
		return
	end

	if hitKind == "Water" or hitKind == "Extinguish" then
		if hitPos then
			spawnSteamBurst(hitPos)
			ChemistryEngine.ApplyWetVolume(hitPos - Vector3.new(5, 5, 5), hitPos + Vector3.new(5, 5, 5), hitPos.Y + 5)
		end
		return
	end

	if not target then
		if (hitKind == "Flare" or hitKind == "Fire") and hitPos then
			for wPart, wSt in woodMap do
				if wPart.Parent and (nearestPointOnBox(wPart, hitPos) - hitPos).Magnitude <= 4.5 then
					igniteWood(wSt)
				end
			end
			for bPart, bSt in gunpowderMap do
				if bPart.Parent and (bPart.Position - hitPos).Magnitude <= 5.0 then
					triggerGunpowder(bSt, 0.12)
				end
			end
		end
		return
	end

	-- Enemy hit takes priority if target belongs to an enemy rig
	local enemiesFolder = Workspace:FindFirstChild("_Enemies")
	if enemyHitFn and enemiesFolder and target:IsDescendantOf(enemiesFolder) then
		local hitEnemy = enemyHitFn(target, hitPos or (if target:IsA("BasePart") then target.Position else Vector3.zero), dmg, hitKind, direction)
		if hitEnemy then
			return
		end
	end

	local targetPart: BasePart? = if target:IsA("BasePart") then target else pickPrimaryPart(target)
	if not targetPart then
		return
	end
	local pos = hitPos or targetPart.Position

	-- Gunpowder barrels
	local gunSt = gunpowderMap[targetPart]
	if gunSt and not gunSt.Detonated then
		local delaySec = if hitKind == "Bullet" or hitKind == "Sawblade" or hitKind == "Grenade" then 0.04 else gunSt.FuseDelay
		triggerGunpowder(gunSt, delaySec)
		spawnSparkBurst(pos, Color3.fromRGB(255, 192, 82), 10)
		return
	end

	-- Glass & StainedGlass shatter immediately on ballistic/heavy impact
	local glassSt = glassMap[targetPart]
	if glassSt and not glassSt.Shattered then
		shatterGlass(glassSt, direction)
		return
	end

	-- Wood
	local woodSt = woodMap[targetPart]
	if woodSt and woodSt.State ~= "Broken" then
		if hitKind == "Flare" or hitKind == "Fire" then
			igniteWood(woodSt)
			return
		elseif hitKind == "Laser" or hitKind == "Heliograph" then
			woodSt.Heat += 145 * 0.25
			spawnSparkBurst(pos, Color3.fromRGB(255, 184, 86), 5)
			if woodSt.Heat >= woodSt.IgnitionTemp then
				igniteWood(woodSt)
			end
			if dmg > 0 then
				woodSt.HP -= dmg * 0.35
				if woodSt.HP <= 0 then
					breakWood(woodSt, direction)
				end
			end
			return
		else
			woodSt.HP -= dmg
			spawnSparkBurst(pos, Color3.fromRGB(206, 162, 108), 5)
			if woodSt.HP <= 0 then
				breakWood(woodSt, direction)
			end
			return
		end
	end

	-- Destructible
	local destSt = destructibleMap[targetPart]
	if destSt and not destSt.Broken then
		destSt.HP -= dmg
		spawnSparkBurst(pos, Color3.fromRGB(228, 212, 180), 6)
		if destSt.HP <= 0 then
			breakDestructible(destSt, direction)
		end
		return
	end

	-- Metal spark ping
	if metalMap[targetPart] then
		spawnSparkBurst(pos, Color3.fromRGB(255, 214, 128), 9)
	end
end

-- Simulation Step (scaled strictly by WorldTimeScale)
local function stepChemistry(worldDt: number)
	local raining = Workspace:GetAttribute("Raining") == true
	local burningParts: { WoodState } = {}

	for wPart, st in woodMap do
		if not wPart.Parent or st.State == "Broken" or st.State == "Charred" then
			continue
		end
		if st.State == "Burning" then
			if hasNearbyWater(wPart.Position, wPart) then
				extinguishWood(st, true)
			else
				table.insert(burningParts, st)
				st.Fuel -= worldDt
				if st.Fuel <= 0 then
					extinguishWood(st, false)
					st.State = "Charred"
					st.Part:SetAttribute("State", "Charred")
					st.Part.Color = Color3.fromRGB(48, 42, 40)
					st.Part.Material = Enum.Material.Slate
					if st.BreakOnBurn then
						breakWood(st, Vector3.new(0, 0.3, 0))
					end
				end
			end
		elseif st.Heat > 0 then
			local cool = if raining then COOL_PER_SEC_RAIN else COOL_PER_SEC_DRY
			st.Heat = math.max(0, st.Heat - cool * worldDt)
		end
	end

	-- Spread fire from active burning wood to nearby Wood / Gunpowder
	if #burningParts > 0 then
		local heatRate = if raining then HEAT_PER_SEC_RAIN else HEAT_PER_SEC_DRY
		for _, burner in burningParts do
			local bPos = burner.Part.Position
			for targetPart, targetSt in woodMap do
				if targetPart ~= burner.Part and targetPart.Parent and targetSt.State ~= "Burning" and targetSt.State ~= "Broken" and targetSt.State ~= "Charred" then
					local gap = boxGapPoints(burner.Part, targetPart)
					if gap <= FIRE_SPREAD_RADIUS then
						if targetSt.State == "Wet" then
							-- Slow dry-out before heating
							targetSt.Heat += heatRate * 0.25 * worldDt
							if targetSt.Heat >= 15 then
								targetSt.State = "Dry"
								targetSt.Part:SetAttribute("State", "Dry")
							end
						else
							targetSt.Heat += heatRate * worldDt
							if targetSt.Heat >= targetSt.IgnitionTemp then
								igniteWood(targetSt)
							end
						end
					end
				end
			end
			for _, gSt in gunRootLookup do
				if not gSt.Triggered and not gSt.Detonated and gSt.Part.Parent then
					local gap = (gSt.Part.Position - bPos).Magnitude
					if gap <= FIRE_SPREAD_RADIUS + 2.0 then
						gSt.Heat += heatRate * 1.45 * worldDt
						if gSt.Heat >= 65 then
							triggerGunpowder(gSt, gSt.FuseDelay)
						end
					end
				end
			end
		end
	end

	-- Tick Gunpowder staggered fuses (scaled by worldDt -> dramatic slow-mo chain!)
	local toDetonate: { GunpowderState } = {}
	for _, gSt in gunRootLookup do
		if gSt.Triggered and not gSt.Detonated then
			gSt.FuseRemaining -= worldDt
			if gSt.FuseRemaining <= 0 then
				table.insert(toDetonate, gSt)
			end
		end
	end
	for _, gSt in toDetonate do
		detonateGunpowder(gSt)
	end
end

-- Public Reset (Loop Reset / Lab 2 Bay Reset)
function ChemistryEngine.ResetAll()
	for _, st in woodMap do
		extinguishWood(st, false)
		restoreSnapshot(st.Part, st.Original)
		st.HP = st.MaxHP
		st.Heat = 0
		st.Fuel = st.MaxFuel
		st.State = "Dry"
		st.Part:SetAttribute("State", "Dry")
		st.Part:SetAttribute("Broken", false)
	end
	for _, st in glassMap do
		restoreSnapshot(st.Part, st.Original)
		st.HP = st.MaxHP
		st.Shattered = false
		st.Part:SetAttribute("Shattered", false)
	end
	for _, st in gunRootLookup do
		if st.FuseSpark then
			st.FuseSpark:Destroy()
			st.FuseSpark = nil
		end
		if st.FuseLight then
			st.FuseLight:Destroy()
			st.FuseLight = nil
		end
		for _, entry in st.ModelParts do
			restoreSnapshot(entry.Part, entry.Original)
		end
		st.Heat = 0
		st.Triggered = false
		st.FuseRemaining = 0
		st.Detonated = false
		st.Part:SetAttribute("Triggered", false)
		st.Part:SetAttribute("Detonated", false)
	end
	for _, st in destructibleMap do
		restoreSnapshot(st.Part, st.Original)
		st.HP = st.MaxHP
		st.Broken = false
		st.Part:SetAttribute("Broken", false)
	end
	for _, listener in resetListeners do
		pcall(listener)
	end
	broadcastChem("Reset", {})
end

-- Integration Hooks
function ChemistryEngine.RegisterWaterQuery(fn: WaterQueryFn)
	waterQueryFn = fn
end

function ChemistryEngine.RegisterEnemyHandlers(hitFn: EnemyHitFn, flashFn: EnemyFlashFn, decoyFn: EnemyDecoyFn)
	enemyHitFn = hitFn
	enemyFlashFn = flashFn
	enemyDecoyFn = decoyFn
end

function ChemistryEngine.OnReset(fn: () -> ())
	table.insert(resetListeners, fn)
end

function ChemistryEngine.GetStats(): { [string]: number }
	local wc, gc, pc, mc, wtc, sc, rc, dc = 0, 0, 0, 0, 0, 0, 0, 0
	for _ in woodMap do wc += 1 end
	for _ in glassMap do gc += 1 end
	for _ in gunRootLookup do pc += 1 end
	for _ in metalMap do mc += 1 end
	for _ in waterMap do wtc += 1 end
	for _ in sourceMap do sc += 1 end
	for _ in receiverMap do rc += 1 end
	for _ in destructibleMap do dc += 1 end
	return {
		Wood = wc,
		Glass = gc,
		Gunpowder = pc,
		Metal = mc,
		Water = wtc,
		ElectricSource = sc,
		ElectricReceiver = rc,
		Destructible = dc,
	}
end

-- Init
function ChemistryEngine.init()
	if initialized then
		return
	end
	initialized = true

	local r = ChemistryEngine.EnsureRemotes()
	getFxFolder()
	getArcFolder()

	-- Default time-scale attributes if not already present
	if Workspace:GetAttribute("WorldTimeScale") == nil then
		Workspace:SetAttribute("WorldTimeScale", 1.0)
	end
	if Workspace:GetAttribute("LoopTimeScale") == nil then
		Workspace:SetAttribute("LoopTimeScale", 1.0)
	end

	-- Register existing & future tagged objects
	for _, tag in TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			registerTagInstance(tag, inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
			registerTagInstance(tag, inst)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst: Instance)
			unregisterTagInstance(tag, inst)
		end)
	end

	-- Listen to CombatHit from clients (flexible dict or positional args)
	r.CombatHit.OnServerEvent:Connect(function(_player: Player, arg1: any, arg2: any, arg3: any, arg4: any, arg5: any)
		if typeof(arg1) == "table" then
			local target = arg1.Target or arg1.Part or arg1.Instance or arg1.target
			local pos = arg1.Position or arg1.HitPos or arg1.hitPos or arg1.position
			local dmg = arg1.Damage or arg1.Dmg or arg1.damage or arg1.dmg
			local kind = arg1.Kind or arg1.Type or arg1.kind or arg1.type or arg1.Weapon
			local dir = arg1.Direction or arg1.Normal or arg1.direction or arg1.normal
			ChemistryEngine.HandleCombatHit(
				if typeof(target) == "Instance" then target else nil,
				if typeof(pos) == "Vector3" then pos else nil,
				if typeof(dmg) == "number" then dmg else nil,
				if typeof(kind) == "string" then kind else nil,
				if typeof(dir) == "Vector3" then dir else nil,
				arg1
			)
		else
			ChemistryEngine.HandleCombatHit(
				if typeof(arg1) == "Instance" then arg1 else nil,
				if typeof(arg2) == "Vector3" then arg2 else nil,
				if typeof(arg3) == "number" then arg3 else nil,
				if typeof(arg4) == "string" then arg4 else nil,
				if typeof(arg5) == "Vector3" then arg5 else nil,
				nil
			)
		end
	end)

	-- Optional direct ChemistryEvent calls from clients (e.g., Flare, Flashbulb, Decoy, Reset)
	r.ChemistryEvent.OnServerEvent:Connect(function(_player: Player, action: any, payload: any)
		if typeof(action) ~= "string" then
			return
		end
		local data = if typeof(payload) == "table" then payload else {}
		if action == "Reset" then
			ChemistryEngine.ResetAll()
		elseif action == "Ignite" and typeof(data.Part) == "Instance" then
			local p = if data.Part:IsA("BasePart") then data.Part else pickPrimaryPart(data.Part)
			if p and woodMap[p] then
				igniteWood(woodMap[p])
			elseif p and gunpowderMap[p] then
				triggerGunpowder(gunpowderMap[p], nil)
			end
		elseif action == "Extinguish" and typeof(data.Position) == "Vector3" then
			ChemistryEngine.HandleCombatHit(nil, data.Position, 0, "Extinguish", nil, data)
		elseif action == "Explode" and typeof(data.Position) == "Vector3" then
			ChemistryEngine.TriggerExplosion(
				data.Position,
				if typeof(data.Radius) == "number" then data.Radius else 20,
				if typeof(data.Damage) == "number" then data.Damage else 150,
				nil
			)
		elseif action == "Flashbulb" then
			ChemistryEngine.HandleCombatHit(
				nil,
				if typeof(data.Position) == "Vector3" then data.Position else nil,
				0,
				"Flashbulb",
				if typeof(data.Direction) == "Vector3" then data.Direction else nil,
				data
			)
		elseif action == "Decoy" then
			ChemistryEngine.HandleCombatHit(
				nil,
				if typeof(data.Position) == "Vector3" then data.Position else nil,
				0,
				"Decoy",
				nil,
				data
			)
		end
	end)

	-- Initial Electricity BFS pass
	pcall(stepElectricityBFS)

	-- Main Simulation Heartbeat
	RunService.Heartbeat:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.1)
		local worldDt = clampedDt * getWorldTimeScale()
		if worldDt <= 0 then
			return
		end

		chemAccum += worldDt
		if chemAccum >= CHEMISTRY_TICK_SEC then
			local stepDt = chemAccum
			chemAccum = 0
			stepChemistry(stepDt)
		end

		elecAccum += worldDt
		if elecAccum >= ELECTRIC_TICK_SEC then
			elecAccum = 0
			stepElectricityBFS()
		end

		stepReceiverDoors(worldDt)

		shockAccum += worldDt
		if shockAccum >= WATER_SHOCK_INTERVAL then
			shockAccum = 0
			stepWaterShock()
		end
	end)
end

return ChemistryEngine
