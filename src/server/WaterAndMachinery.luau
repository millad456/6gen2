--!strict
-- WaterAndMachinery.luau
-- Deterministic server controller for Canal Locks, Sluice Valves, Drivable Canal Boats,
-- Cascading Water Mills (wheels, lifts, platforms, doors), Double-Decker Tram No. 1908,
-- and Clocktower Hands (synced to the 5-minute loop 11:55 -> 12:00) in both
-- St. Laurent Lock Quarter and Lab 4.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	ApplyWetVolume: (minPt: Vector3, maxPt: Vector3, waterY: number) -> (),
	RegisterWaterQuery: (fn: (pos: Vector3) -> (number?, string?)) -> (),
	OnReset: (fn: () -> ()) -> (),
}

type LockState = {
	Id: string,
	WaterPart: BasePart,
	InitialCF: CFrame,
	InitialSize: Vector3,
	LowY: number,
	HighY: number,
	BedY: number,
	MoveOnly: boolean,
	Level: number, -- 0.0 (low) .. 1.0 (high)
	TargetLevel: number,
	FillDuration: number,
	State: string, -- "Lowered" | "Filling" | "Raised" | "Draining"
	Gates: { GateState },
}

type GateState = {
	Inst: Instance,
	Part: BasePart,
	ClosedPivot: CFrame,
	OpenPivot: CFrame,
	IsModel: boolean,
	Role: string, -- "Upper" | "Lower" | "Any"
	Alpha: number, -- 0 closed, 1 open
	TargetAlpha: number,
	Speed: number,
	LockId: string?,
}

type ValveState = {
	Inst: Instance,
	Part: BasePart,
	BasePivot: CFrame,
	IsModel: boolean,
	LinkId: string?,
	Action: string, -- "TOGGLE" | "FILL" | "DRAIN" | "EQUALIZE" | "SLUICE"
	Open: boolean,
	SpinAngle: number,
	TargetSpin: number,
	LastUse: number,
	LinkedLock: LockState?,
}

type WheelState = {
	Inst: Instance,
	Part: BasePart,
	BasePivot: CFrame,
	IsModel: boolean,
	SpinAxis: Vector3,
	LinkId: string?,
	MaxOmega: number,
	Omega: number,
	Phase: number,
	SluiceOpen: boolean,
	DynamoPart: BasePart?,
}

type MillLiftState = {
	Inst: Instance,
	Part: BasePart,
	BasePivot: CFrame,
	TopPivot: CFrame,
	IsModel: boolean,
	LinkId: string?,
	Alpha: number,
	Dir: number,
	Speed: number,
	LastPivot: CFrame,
	CarrySize: Vector3,
	Wheel: WheelState?,
}

type MillPlatformState = {
	Inst: Instance,
	Part: BasePart,
	StartPivot: CFrame,
	EndPivot: CFrame,
	IsModel: boolean,
	LinkId: string?,
	Alpha: number,
	Dir: number,
	Speed: number,
	LastPivot: CFrame,
	CarrySize: Vector3,
	Wheel: WheelState?,
}

type MillDoorState = {
	Inst: Instance,
	Part: BasePart,
	ClosedPivot: CFrame,
	OpenPivot: CFrame,
	IsModel: boolean,
	LinkId: string?,
	Alpha: number,
	Speed: number,
	Wheel: WheelState?,
}

type BoatState = {
	Inst: Instance,
	Primary: BasePart,
	IsModel: boolean,
	Seat: VehicleSeat?,
	Pilot: Player?,
	BasePivot: CFrame,
	HalfSize: Vector3,
	FloatOffset: number,
	HeightY: number,
	VelY: number,
	SpeedFwd: number,
	Yaw: number,
	BobPhase: number,
	LastPivot: CFrame,
	CurrentPivot: CFrame,
	CarrySize: Vector3,
}

type TramWheel = {
	Part: BasePart,
	Radius: number,
	Angle: number,
	LocalOffset: CFrame,
	BaseLocalAxis: Vector3,
}

type TramState = {
	Inst: Instance,
	Primary: BasePart,
	IsModel: boolean,
	BasePivot: CFrame,
	BaseX: number,
	MinX: number,
	MaxX: number,
	Dir: number, -- +1 eastbound, -1 westbound
	PosX: number,
	Speed: number,
	CruiseSpeed: number,
	AccelDist: number,
	DwellDuration: number,
	DwellTimer: number,
	LastPivot: CFrame,
	CarrySize: Vector3,
	Wheels: { TramWheel },
}

type ClockHandState = {
	Inst: Instance,
	Part: BasePart,
	IsModel: boolean,
	BasePivot: CFrame,
	HubPos: Vector3,
	FaceNormal: Vector3,
	IsHour: boolean,
}

type PendulumState = {
	Inst: Instance,
	BasePivot: CFrame,
	IsModel: boolean,
	Axis: Vector3,
	AmplitudeRad: number,
	Period: number,
	Phase: number,
}

local WaterAndMachinery = {}

local initialized = false
local chemAPI: ChemistryAPI? = nil

local locks: { LockState } = {}
local lockByPart: { [BasePart]: LockState } = {}
local gates: { GateState } = {}
local valves: { ValveState } = {}
local valveByInst: { [Instance]: ValveState } = {}
local wheels: { WheelState } = {}
local millLifts: { MillLiftState } = {}
local millPlatforms: { MillPlatformState } = {}
local millDoors: { MillDoorState } = {}
local boats: { BoatState } = {}
local boatByInst: { [Instance]: BoatState } = {}
local trams: { TramState } = {}
local clockHands: { ClockHandState } = {}
local pendulums: { PendulumState } = {}
local staticWaters: { BasePart } = {}

local DEFAULT_LOOP_DURATION = 300.0
local internalLoopRemaining = DEFAULT_LOOP_DURATION
local simTime = 0.0
local carriedPlayersThisFrame: { [Player]: boolean } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

-- Utility Helpers
local function getWorldTimeScale(): number
	local attr = Workspace:GetAttribute("WorldTimeScale")
	if typeof(attr) == "number" then
		return math.clamp(attr, 0, 4)
	end
	return 1.0
end

local function getLoopTimeScale(): number
	local attr = Workspace:GetAttribute("LoopTimeScale")
	if typeof(attr) == "number" then
		return math.clamp(attr, 0, 4)
	end
	if Workspace:GetAttribute("SafeCrackActive") == true then
		return 0
	end
	return 1.0
end

local function getPrimaryPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	elseif inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart
		end
		local best: BasePart? = nil
		local bestVol = -1
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				local v = desc.Size.X * desc.Size.Y * desc.Size.Z
				if v > bestVol then
					bestVol = v
					best = desc
				end
			end
		end
		return best
	end
	return nil
end

local function getPivot(inst: Instance): CFrame
	if inst:IsA("Model") then
		return inst:GetPivot()
	elseif inst:IsA("BasePart") then
		return inst.CFrame
	end
	return CFrame.identity
end

local function setPivot(inst: Instance, cf: CFrame)
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	elseif inst:IsA("BasePart") then
		inst.CFrame = cf
	end
end

local function getBoundingSize(inst: Instance): Vector3
	if inst:IsA("Model") then
		local _, sz = inst:GetBoundingBox()
		return sz
	elseif inst:IsA("BasePart") then
		return inst.Size
	end
	return Vector3.new(4, 4, 4)
end

local function getAttrNum(inst: Instance, alt: Instance?, names: { string }, fallback: number): number
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "number" then
			return v
		end
		if alt then
			local v2 = alt:GetAttribute(n)
			if typeof(v2) == "number" then
				return v2
			end
		end
	end
	return fallback
end

local function getAttrStr(inst: Instance, alt: Instance?, names: { string }): string?
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "string" and v ~= "" then
			return v
		end
		if alt then
			local v2 = alt:GetAttribute(n)
			if typeof(v2) == "string" and v2 ~= "" then
				return v2
			end
		end
	end
	return nil
end

local function getAttrVec3(inst: Instance, alt: Instance?, names: { string }): Vector3?
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "Vector3" then
			return v
		end
		if alt then
			local v2 = alt:GetAttribute(n)
			if typeof(v2) == "Vector3" then
				return v2
			end
		end
	end
	return nil
end

local function getAttrBool(inst: Instance, alt: Instance?, names: { string }, fallback: boolean): boolean
	for _, n in names do
		local v = inst:GetAttribute(n)
		if typeof(v) == "boolean" then
			return v
		end
		if alt then
			local v2 = alt:GetAttribute(n)
			if typeof(v2) == "boolean" then
				return v2
			end
		end
	end
	return fallback
end

local function pickThinAxisLocal(size: Vector3): Vector3
	if size.X <= size.Y and size.X <= size.Z then
		return Vector3.new(1, 0, 0)
	elseif size.Z <= size.X and size.Z <= size.Y then
		return Vector3.new(0, 0, 1)
	end
	return Vector3.new(0, 1, 0)
end

local function parseAxisAttr(inst: Instance, size: Vector3): Vector3
	local raw = inst:GetAttribute("SpinAxis") or inst:GetAttribute("Axis")
	if typeof(raw) == "Vector3" and raw.Magnitude > 0.01 then
		return raw.Unit
	elseif typeof(raw) == "string" then
		local s = string.upper(raw)
		if s == "X" then return Vector3.new(1, 0, 0) end
		if s == "Y" then return Vector3.new(0, 1, 0) end
		if s == "Z" then return Vector3.new(0, 0, 1) end
	end
	return pickThinAxisLocal(size)
end

local function extractYaw(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

-- Safe Passenger Carry (translation + yaw only so camera horizon never tilts unexpectedly)
local function carryPlayersOnPlatform(
	oldCF: CFrame,
	newCF: CFrame,
	carrySize: Vector3,
	excludeInst: Instance
)
	local posDelta = newCF.Position - oldCF.Position
	if posDelta.Magnitude < 0.0001 and oldCF.LookVector:Dot(newCF.LookVector) > 0.99999 then
		return
	end
	if posDelta.Magnitude > 14 then
		return
	end
	local yawDelta = extractYaw(newCF) - extractYaw(oldCF)
	-- Wrap shortest angle
	if yawDelta > math.pi then yawDelta -= math.pi * 2 end
	if yawDelta < -math.pi then yawDelta += math.pi * 2 end

	local half = carrySize * 0.5
	for _, plr in Players:GetPlayers() do
		if carriedPlayersThisFrame[plr] then
			continue
		end
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 and not hum.Sit then
			local rel = oldCF:PointToObjectSpace(hrp.Position)
			if
				math.abs(rel.X) <= half.X + 1.4
				and math.abs(rel.Z) <= half.Z + 1.4
				and rel.Y >= -half.Y - 2.0
				and rel.Y <= half.Y + 8.5
			then
				-- Confirm downward proximity to deck so jumping far overhead doesn't snag
				carriedPlayersThisFrame[plr] = true
				local rotatedRel = CFrame.Angles(0, yawDelta, 0):PointToWorldSpace(hrp.Position - oldCF.Position)
				local targetPos = newCF.Position + rotatedRel
				local curRot = hrp.CFrame.Rotation
				hrp.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, yawDelta, 0) * curRot
				local _ = excludeInst
			end
		end
	end
end

-- Single-source-of-truth Water Surface Height lookup
function WaterAndMachinery.GetWaterSurfaceY(pos: Vector3): (number?, string?)
	-- 1. Check dynamic CanalLockWater chambers first
	for _, lk in locks do
		local wp = lk.WaterPart
		if wp.Parent then
			local localPt = wp.CFrame:PointToObjectSpace(pos)
			local half = wp.Size * 0.5
			if math.abs(localPt.X) <= half.X + 0.6 and math.abs(localPt.Z) <= half.Z + 0.6 then
				local surfY = if lk.MoveOnly
					then lk.LowY + (lk.HighY - lk.LowY) * lk.Level
					else lk.BedY + math.max(0.5, (lk.LowY + (lk.HighY - lk.LowY) * lk.Level) - lk.BedY)
				return surfY, lk.Id
			end
		end
	end

	-- 2. Check static Water-tagged parts
	local bestY: number? = nil
	local bestId: string? = nil
	for _, wp in staticWaters do
		if wp.Parent and not lockByPart[wp] then
			local localPt = wp.CFrame:PointToObjectSpace(pos)
			local half = wp.Size * 0.5
			if math.abs(localPt.X) <= half.X + 0.6 and math.abs(localPt.Z) <= half.Z + 0.6 then
				local topY = wp.Position.Y + half.Y
				if math.abs(pos.Y - topY) <= 22 and (bestY == nil or topY > bestY) then
					bestY = topY
					bestId = wp.Name
				end
			end
		end
	end
	if bestY ~= nil then
		return bestY, bestId
	end

	-- 3. Known district canal coordinates fallback (Quarter & Lab 4)
	if pos.X >= -22 and pos.X <= 30 and pos.Y < 25 then
		if pos.Z >= 68 and pos.Z <= 180 then
			return -5.0, "QuarterLowerCanal"
		elseif pos.Z >= -58 and pos.Z <= 20 then
			return 8.0, "QuarterUpperCanal"
		end
	elseif pos.X >= 550 and pos.X <= 610 and pos.Y >= 85 and pos.Y <= 125 then
		if pos.Z >= 145 and pos.Z <= 194 then
			return 96.0, "Lab4LowerBasin"
		elseif pos.Z >= 96 and pos.Z <= 120 then
			return 108.0, "Lab4UpperBasin"
		end
	end
	return nil, nil
end

local function isSameDistrict(a: Vector3, b: Vector3): boolean
	local aLab = a.X > 360
	local bLab = b.X > 360
	return aLab == bLab
end

-- Registration: Locks
local function registerLock(inst: Instance)
	local wp = getPrimaryPart(inst)
	if not wp or lockByPart[wp] then
		return
	end
	local pos = wp.Position
	local topY = pos.Y + wp.Size.Y * 0.5
	local bottomY = pos.Y - wp.Size.Y * 0.5
	local isLab4 = pos.X > 360 and pos.Y > 60
	local defaultLow = if isLab4 then 96.0 else if pos.X > -30 and pos.X < 30 and pos.Z > 12 and pos.Z < 75 then -5.0 else topY
	local defaultHigh = if isLab4 then 108.0 else if pos.X > -30 and pos.X < 30 and pos.Z > 12 and pos.Z < 75 then 8.0 else topY + 12.0

	local lowY = getAttrNum(wp, inst, { "LowY", "MinY", "LowerY" }, defaultLow)
	local highY = getAttrNum(wp, inst, { "HighY", "MaxY", "UpperY" }, defaultHigh)
	local bedY = getAttrNum(wp, inst, { "BedY", "FloorY" }, math.min(bottomY, lowY - 5.0))
	local startRaised = getAttrBool(wp, inst, { "StartRaised" }, false)
	local moveOnly = getAttrBool(wp, inst, { "MoveOnly" }, wp.Size.Y <= 1.2)
	local id = getAttrStr(wp, inst, { "LockId", "LinkId", "Id", "VolumeId" }) or wp.Name

	local lk: LockState = {
		Id = id,
		WaterPart = wp,
		InitialCF = wp.CFrame,
		InitialSize = wp.Size,
		LowY = lowY,
		HighY = highY,
		BedY = bedY,
		MoveOnly = moveOnly,
		Level = if startRaised then 1.0 else 0.0,
		TargetLevel = if startRaised then 1.0 else 0.0,
		FillDuration = getAttrNum(wp, inst, { "FillDuration", "Duration" }, 7.0),
		State = if startRaised then "Raised" else "Lowered",
		Gates = {},
	}
	wp.CanCollide = false
	table.insert(locks, lk)
	lockByPart[wp] = lk
end

local function registerGate(inst: Instance)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, g in gates do
		if g.Inst == inst then
			return
		end
	end
	local isModel = inst:IsA("Model")
	local basePivot = getPivot(inst)
	local openOffset = getAttrVec3(part, inst, { "OpenOffset", "SlideOffset" })
	local swingDeg = part:GetAttribute("SwingAngleDeg") or inst:GetAttribute("SwingAngleDeg")
	local lname = string.lower(inst.Name)
	local gateType = string.lower(getAttrStr(part, inst, { "GateType" }) or "")

	local openPivot: CFrame
	if typeof(swingDeg) == "number" or gateType == "swing" or gateType == "mitre" or string.find(lname, "left") or string.find(lname, "right") or string.find(lname, "mitre") then
		local deg = if typeof(swingDeg) == "number" then swingDeg else 72
		local sign = if string.find(lname, "right") then -1 else 1
		local halfX = part.Size.X * 0.5
		local hingeWorld = basePivot:PointToWorldSpace(Vector3.new(if sign > 0 then -halfX else halfX, 0, 0))
		local relToHinge = CFrame.new(hingeWorld):ToObjectSpace(basePivot)
		openPivot = CFrame.new(hingeWorld) * CFrame.Angles(0, math.rad(deg * sign), 0) * relToHinge
	elseif openOffset then
		openPivot = basePivot + openOffset
	else
		openPivot = basePivot + Vector3.new(0, -math.max(8, part.Size.Y - 1.5), 0)
	end

	local role = "Any"
	local sideAttr = string.upper(getAttrStr(part, inst, { "Side", "Role", "End" }) or "")
	if sideAttr == "UPPER" or sideAttr == "NORTH" or string.find(lname, "upper") or string.find(lname, "north") then
		role = "Upper"
	elseif sideAttr == "LOWER" or sideAttr == "SOUTH" or string.find(lname, "lower") or string.find(lname, "south") then
		role = "Lower"
	end

	table.insert(gates, {
		Inst = inst,
		Part = part,
		ClosedPivot = basePivot,
		OpenPivot = openPivot,
		IsModel = isModel,
		Role = role,
		Alpha = 0,
		TargetAlpha = 0,
		Speed = getAttrNum(part, inst, { "Speed" }, 0.75),
		LockId = getAttrStr(part, inst, { "LockId", "LinkId", "SluiceId" }),
	})
end

local function attachValvePrompt(v: ValveState)
	if v.Part:FindFirstChildOfClass("ProximityPrompt") or (v.IsModel and v.Inst:FindFirstChildWhichIsA("ProximityPrompt", true)) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = v.Action == "SLUICE" and "Sluice Valve" or "Lock Valve"
	prompt.ActionText = if v.Action == "FILL" then "Fill Lock" elseif v.Action == "DRAIN" then "Drain Lock" elseif v.Action == "EQUALIZE" then "Equalize & Open" else "Operate Valve"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.Parent = v.Part
	prompt.Triggered:Connect(function(plr: Player)
		WaterAndMachinery.Interact(plr, v.Inst)
	end)
end

local function registerValve(inst: Instance)
	if valveByInst[inst] then
		return
	end
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	local lname = string.lower(inst.Name)
	local actAttr = string.upper(getAttrStr(part, inst, { "Action", "Mode", "ValveMode" }) or "")
	local action = "TOGGLE"
	if actAttr ~= "" then
		action = actAttr
	elseif string.find(lname, "fill") then
		action = "FILL"
	elseif string.find(lname, "drain") then
		action = "DRAIN"
	elseif string.find(lname, "equal") then
		action = "EQUALIZE"
	elseif string.find(lname, "mill") or string.find(lname, "divert") or string.find(lname, "flume") then
		action = "SLUICE"
	end

	local v: ValveState = {
		Inst = inst,
		Part = part,
		BasePivot = getPivot(inst),
		IsModel = inst:IsA("Model"),
		LinkId = getAttrStr(part, inst, { "LinkId", "LockId", "SluiceId", "MillId", "GroupId" }),
		Action = action,
		Open = getAttrBool(part, inst, { "Open", "StartOpen" }, true),
		SpinAngle = 0,
		TargetSpin = 0,
		LastUse = 0,
		LinkedLock = nil,
	}
	table.insert(valves, v)
	valveByInst[inst] = v
	valveByInst[part] = v
	attachValvePrompt(v)
end

local function registerWheel(inst: Instance)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, w in wheels do
		if w.Inst == inst then
			return
		end
	end
	local sz = getBoundingSize(inst)
	local axis = parseAxisAttr(inst, sz)
	local w: WheelState = {
		Inst = inst,
		Part = part,
		BasePivot = getPivot(inst),
		IsModel = inst:IsA("Model"),
		SpinAxis = axis,
		LinkId = getAttrStr(part, inst, { "MillId", "LinkId", "SluiceId", "WheelId" }),
		MaxOmega = getAttrNum(part, inst, { "Speed", "MaxOmega", "Omega" }, 1.45),
		Omega = 0,
		Phase = 0,
		SluiceOpen = getAttrBool(part, inst, { "UpstreamOpen", "SluiceOpen", "Open" }, true),
		DynamoPart = nil,
	}
	-- Optional link to an ElectricSource dynamo nearby / sharing MillId
	for _, src in CollectionService:GetTagged("ElectricSource") do
		local sp = getPrimaryPart(src)
		if sp and isSameDistrict(sp.Position, part.Position) then
			local sLink = getAttrStr(sp, src, { "MillId", "LinkId", "WheelId" })
			if (sLink and w.LinkId and sLink == w.LinkId) or (sp.Position - part.Position).Magnitude < 28 then
				w.DynamoPart = sp
				break
			end
		end
	end
	table.insert(wheels, w)
end

local function registerMillLift(inst: Instance)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, l in millLifts do
		if l.Inst == inst then
			return
		end
	end
	local base = getPivot(inst)
	local offset = getAttrVec3(part, inst, { "TravelVector", "MoveOffset", "OpenOffset" })
	local riseH = getAttrNum(part, inst, { "TravelHeight", "RiseHeight", "Height" }, 22)
	local topCF = if offset then base + offset else base + Vector3.new(0, riseH, 0)
	local highAttr = part:GetAttribute("HighY") or inst:GetAttribute("HighY")
	if typeof(highAttr) == "number" then
		topCF = CFrame.new(base.Position.X, highAttr, base.Position.Z) * base.Rotation
	end
	local sz = getBoundingSize(inst)
	table.insert(millLifts, {
		Inst = inst,
		Part = part,
		BasePivot = base,
		TopPivot = topCF,
		IsModel = inst:IsA("Model"),
		LinkId = getAttrStr(part, inst, { "MillId", "LinkId", "WheelId" }),
		Alpha = 0,
		Dir = 1,
		Speed = getAttrNum(part, inst, { "Speed" }, 0.24),
		LastPivot = base,
		CarrySize = Vector3.new(math.max(4, sz.X), math.max(1, sz.Y), math.max(4, sz.Z)),
		Wheel = nil,
	})
end

local function registerMillPlatform(inst: Instance)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, mp in millPlatforms do
		if mp.Inst == inst then
			return
		end
	end
	local startCF = getPivot(inst)
	local offset = getAttrVec3(part, inst, { "TravelVector", "MoveOffset", "Offset" }) or Vector3.new(20, 0, 0)
	local sz = getBoundingSize(inst)
	table.insert(millPlatforms, {
		Inst = inst,
		Part = part,
		StartPivot = startCF,
		EndPivot = startCF + offset,
		IsModel = inst:IsA("Model"),
		LinkId = getAttrStr(part, inst, { "MillId", "LinkId", "WheelId" }),
		Alpha = 0,
		Dir = 1,
		Speed = getAttrNum(part, inst, { "Speed" }, 0.26),
		LastPivot = startCF,
		CarrySize = Vector3.new(math.max(4, sz.X), math.max(1, sz.Y), math.max(4, sz.Z)),
		Wheel = nil,
	})
end

local function registerMillDoor(inst: Instance)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, md in millDoors do
		if md.Inst == inst then
			return
		end
	end
	local base = getPivot(inst)
	local offset = getAttrVec3(part, inst, { "OpenOffset", "MoveOffset" }) or Vector3.new(0, 12, 0)
	table.insert(millDoors, {
		Inst = inst,
		Part = part,
		ClosedPivot = base,
		OpenPivot = base + offset,
		IsModel = inst:IsA("Model"),
		LinkId = getAttrStr(part, inst, { "MillId", "LinkId", "WheelId" }),
		Alpha = 0,
		Speed = getAttrNum(part, inst, { "Speed" }, 0.55),
		Wheel = nil,
	})
end

local function registerBoat(inst: Instance)
	if boatByInst[inst] then
		return
	end
	local primary = getPrimaryPart(inst)
	if not primary then
		return
	end
	local isModel = inst:IsA("Model")
	local baseCF = getPivot(inst)
	local sz = getBoundingSize(inst)
	local seat = inst:FindFirstChildWhichIsA("VehicleSeat", true)

	local waterY = WaterAndMachinery.GetWaterSurfaceY(baseCF.Position)
	local floatOffset = if waterY then (baseCF.Position.Y - waterY) else 0.75

	local b: BoatState = {
		Inst = inst,
		Primary = primary,
		IsModel = isModel,
		Seat = seat,
		Pilot = nil,
		BasePivot = baseCF,
		HalfSize = sz * 0.5,
		FloatOffset = math.clamp(floatOffset, -0.5, 2.5),
		HeightY = baseCF.Position.Y,
		VelY = 0,
		SpeedFwd = 0,
		Yaw = extractYaw(baseCF),
		BobPhase = 0,
		LastPivot = baseCF,
		CurrentPivot = baseCF,
		CarrySize = Vector3.new(math.max(5, sz.X), math.max(3, sz.Y), math.max(8, sz.Z)),
	}
	-- Anchor parts inside boat for deterministic zero-jitter kinematic movement
	if isModel then
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
			end
		end
	else
		primary.Anchored = true
	end

	-- Add gentle helm prompt when there is no VehicleSeat
	if not seat then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = "Canal Boat"
		prompt.ActionText = "Pilot Boat"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 11
		prompt.HoldDuration = 0
		prompt.Parent = primary
		prompt.Triggered:Connect(function(plr: Player)
			if b.Pilot == plr then
				b.Pilot = nil
				prompt.ActionText = "Pilot Boat"
			else
				b.Pilot = plr
				prompt.ActionText = "Leave Helm"
			end
		end)
	end

	table.insert(boats, b)
	boatByInst[inst] = b
	boatByInst[primary] = b
end

local function registerTram(inst: Instance)
	local primary = getPrimaryPart(inst)
	if not primary then
		return
	end
	for _, t in trams do
		if t.Inst == inst then
			return
		end
	end
	local isModel = inst:IsA("Model")
	local baseCF = getPivot(inst)
	local sz = getBoundingSize(inst)
	local wheelsList: { TramWheel } = {}

	if isModel then
		for _, desc in inst:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				local lname = string.lower(desc.Name)
				if string.find(lname, "wheel") then
					local r = math.max(0.6, math.max(desc.Size.Y, desc.Size.Z) * 0.5)
					table.insert(wheelsList, {
						Part = desc,
						Radius = r,
						Angle = 0,
						LocalOffset = baseCF:ToObjectSpace(desc.CFrame),
						BaseLocalAxis = pickThinAxisLocal(desc.Size),
					})
				end
			end
		end
	else
		primary.Anchored = true
	end

	local minX = getAttrNum(primary, inst, { "MinX", "WestX" }, -134)
	local maxX = getAttrNum(primary, inst, { "MaxX", "EastX" }, 134)
	local startX = baseCF.Position.X
	table.insert(trams, {
		Inst = inst,
		Primary = primary,
		IsModel = isModel,
		BasePivot = baseCF,
		BaseX = startX,
		MinX = math.min(minX, maxX),
		MaxX = math.max(minX, maxX),
		Dir = 1,
		PosX = math.clamp(startX, math.min(minX, maxX), math.max(minX, maxX)),
		Speed = 0,
		CruiseSpeed = getAttrNum(primary, inst, { "CruiseSpeed", "Speed" }, 16.0),
		AccelDist = 30.0,
		DwellDuration = getAttrNum(primary, inst, { "StationDwell", "DwellSec" }, 4.0),
		DwellTimer = 0.0,
		LastPivot = baseCF,
		CarrySize = Vector3.new(math.max(12, sz.X), math.max(12, sz.Y), math.max(8, sz.Z)),
		Wheels = wheelsList,
	})
end

local function registerClockHand(inst: Instance, isHour: boolean)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	for _, ch in clockHands do
		if ch.Inst == inst then
			return
		end
	end
	local isModel = inst:IsA("Model")
	local basePivot = getPivot(inst)
	local sz = getBoundingSize(inst)

	-- Detect outward face normal pointing away from Clocktower center (0, 102, -110) or attribute
	local faceAttr = getAttrVec3(part, inst, { "FaceNormal", "Normal", "Axis" })
	local normal: Vector3
	if faceAttr and faceAttr.Magnitude > 0.01 then
		normal = faceAttr.Unit
	else
		local thin = pickThinAxisLocal(sz)
		local worldThin = basePivot:VectorToWorldSpace(thin).Unit
		local towerCenter = Vector3.new(0, basePivot.Position.Y, -110)
		local radial = basePivot.Position - towerCenter
		if radial.Magnitude > 2 then
			normal = if worldThin:Dot(radial) >= 0 then worldThin else -worldThin
		else
			normal = worldThin
		end
	end

	-- Hub position: honor explicit PivotOffset / HubPos attr / Model pivot; otherwise bottom of tall hand
	local hubAttr = getAttrVec3(part, inst, { "HubPos", "CenterPos" })
	local hubPos: Vector3
	if hubAttr then
		hubPos = hubAttr
	elseif isModel then
		hubPos = basePivot.Position
	elseif part.PivotOffset ~= CFrame.identity then
		hubPos = (part.CFrame * part.PivotOffset).Position
	else
		hubPos = basePivot.Position - Vector3.new(0, math.max(0, sz.Y * 0.42), 0)
	end

	table.insert(clockHands, {
		Inst = inst,
		Part = part,
		IsModel = isModel,
		BasePivot = basePivot,
		HubPos = hubPos,
		FaceNormal = normal,
		IsHour = isHour,
	})
end

local function registerPendulum(inst: Instance)
	for _, p in pendulums do
		if p.Inst == inst then
			return
		end
	end
	local basePivot = getPivot(inst)
	local part = getPrimaryPart(inst)
	if not part then
		return
	end
	table.insert(pendulums, {
		Inst = inst,
		BasePivot = basePivot,
		IsModel = inst:IsA("Model"),
		Axis = getAttrVec3(part, inst, { "SwingAxis" }) or Vector3.new(0, 0, 1),
		AmplitudeRad = math.rad(getAttrNum(part, inst, { "SwingAngleDeg" }, 22)),
		Period = getAttrNum(part, inst, { "Period" }, 2.0),
		Phase = 0,
	})
end

-- Cross-link Locks, Gates, Valves, Wheels, Lifts, Platforms, Doors
local function rebuildLinks()
	-- Link Gates -> Locks
	for _, lk in locks do
		lk.Gates = {}
	end
	for _, g in gates do
		local matched: LockState? = nil
		if g.LockId then
			for _, lk in locks do
				if lk.Id == g.LockId then
					matched = lk
					break
				end
			end
		end
		if not matched then
			local bestDist = 80
			for _, lk in locks do
				if isSameDistrict(g.Part.Position, lk.WaterPart.Position) then
					local d = (g.Part.Position - lk.WaterPart.Position).Magnitude
					if d < bestDist then
						bestDist = d
						matched = lk
					end
				end
			end
		end
		if matched then
			table.insert(matched.Gates, g)
		end
	end

	-- Link Valves -> Locks
	for _, v in valves do
		v.LinkedLock = nil
		if v.LinkId then
			for _, lk in locks do
				if lk.Id == v.LinkId then
					v.LinkedLock = lk
					break
				end
			end
		end
		if not v.LinkedLock and v.Action ~= "SLUICE" then
			local bestDist = 90
			for _, lk in locks do
				if isSameDistrict(v.Part.Position, lk.WaterPart.Position) then
					local d = (v.Part.Position - lk.WaterPart.Position).Magnitude
					if d < bestDist then
						bestDist = d
						v.LinkedLock = lk
					end
				end
			end
		end
	end

	-- Link Lifts / Platforms / Doors -> WaterWheels
	local function pickWheel(linkId: string?, pos: Vector3): WheelState?
		if linkId then
			for _, w in wheels do
				if w.LinkId and w.LinkId == linkId then
					return w
				end
			end
		end
		local best: WheelState? = nil
		local bestDist = 95
		for _, w in wheels do
			if isSameDistrict(w.Part.Position, pos) then
				local d = (w.Part.Position - pos).Magnitude
				if d < bestDist then
					bestDist = d
					best = w
				end
			end
		end
		return best
	end

	for _, l in millLifts do
		l.Wheel = pickWheel(l.LinkId, l.Part.Position)
	end
	for _, mp in millPlatforms do
		mp.Wheel = pickWheel(mp.LinkId, mp.Part.Position)
	end
	for _, md in millDoors do
		md.Wheel = pickWheel(md.LinkId, md.Part.Position)
	end
end

-- Interaction Handler (`E` via InteractEvent or ProximityPrompt)
function WaterAndMachinery.Interact(player: Player, target: Instance?)
	if not target then
		return
	end
	-- Search target and ancestors for registered valve or boat
	local cur: Instance? = target
	local foundValve: ValveState? = nil
	local foundBoat: BoatState? = nil
	while cur and cur ~= Workspace do
		if valveByInst[cur] then
			foundValve = valveByInst[cur]
			break
		end
		if boatByInst[cur] then
			foundBoat = boatByInst[cur]
			break
		end
		cur = cur.Parent
	end

	if foundBoat and not foundBoat.Seat then
		if foundBoat.Pilot == player then
			foundBoat.Pilot = nil
		else
			foundBoat.Pilot = player
		end
		return
	end

	if not foundValve then
		return
	end
	local now = os.clock()
	if now - foundValve.LastUse < 0.35 then
		return
	end
	foundValve.LastUse = now
	foundValve.Open = not foundValve.Open
	foundValve.TargetSpin += math.pi

	local lk = foundValve.LinkedLock
	if foundValve.Action == "SLUICE" then
		-- Toggle linked WaterWheels
		for _, w in wheels do
			if
				(foundValve.LinkId and w.LinkId and foundValve.LinkId == w.LinkId)
				or (not foundValve.LinkId and isSameDistrict(w.Part.Position, foundValve.Part.Position) and (w.Part.Position - foundValve.Part.Position).Magnitude < 65)
			then
				w.SluiceOpen = foundValve.Open
				w.Part:SetAttribute("UpstreamOpen", w.SluiceOpen)
			end
		end
	elseif lk then
		if foundValve.Action == "FILL" then
			lk.TargetLevel = 1.0
		elseif foundValve.Action == "DRAIN" then
			lk.TargetLevel = 0.0
		elseif foundValve.Action == "EQUALIZE" then
			lk.TargetLevel = if lk.Level < 0.5 then 1.0 else 0.0
		else
			lk.TargetLevel = if lk.TargetLevel < 0.5 then 1.0 else 0.0
		end
		lk.State = if lk.TargetLevel > lk.Level then "Filling" elseif lk.TargetLevel < lk.Level then "Draining" else lk.State
		lk.WaterPart:SetAttribute("LockState", lk.State)
	end

	if chemAPI then
		local r = chemAPI.EnsureRemotes()
		r.ChemistryEvent:FireAllClients("SluiceToggled", {
			Valve = foundValve.Inst,
			Open = foundValve.Open,
			Action = foundValve.Action,
			Position = foundValve.Part.Position,
		})
	end
end

-- Step Locks & Gates
local function stepLocksAndValves(worldDt: number)
	for _, v in valves do
		if math.abs(v.TargetSpin - v.SpinAngle) > 0.005 then
			local delta = v.TargetSpin - v.SpinAngle
			v.SpinAngle += delta * math.min(1, worldDt * 7.5)
			local rotCF = v.BasePivot * CFrame.Angles(0, 0, v.SpinAngle)
			setPivot(v.Inst, rotCF)
		end
	end

	for _, lk in locks do
		local wp = lk.WaterPart
		if not wp.Parent then
			continue
		end
		local diff = lk.TargetLevel - lk.Level
		if math.abs(diff) > 0.001 then
			local rate = worldDt / math.max(1.0, lk.FillDuration)
			-- Interlock: close opposing gate cleanly before moving water
			local readyToFlow = true
			for _, g in lk.Gates do
				if diff > 0 and g.Role == "Lower" and g.Alpha > 0.08 then
					g.TargetAlpha = 0
					readyToFlow = false
				elseif diff < 0 and g.Role == "Upper" and g.Alpha > 0.08 then
					g.TargetAlpha = 0
					readyToFlow = false
				end
			end
			if readyToFlow then
				if diff > 0 then
					lk.Level = math.min(lk.TargetLevel, lk.Level + rate)
					lk.State = if lk.Level >= 0.999 then "Raised" else "Filling"
				else
					lk.Level = math.max(lk.TargetLevel, lk.Level - rate)
					lk.State = if lk.Level <= 0.001 then "Lowered" else "Draining"
				end
			end
		else
			lk.State = if lk.Level >= 0.5 then "Raised" else "Lowered"
		end

		-- Set gate target states according to equalization
		for _, g in lk.Gates do
			if lk.State == "Raised" then
				if g.Role == "Upper" or g.Role == "Any" then
					g.TargetAlpha = 1
				else
					g.TargetAlpha = 0
				end
			elseif lk.State == "Lowered" then
				if g.Role == "Lower" or g.Role == "Any" then
					g.TargetAlpha = 1
				else
					g.TargetAlpha = 0
				end
			else
				g.TargetAlpha = 0
			end
		end

		-- Apply deterministic water height
		local waterY = lk.LowY + (lk.HighY - lk.LowY) * lk.Level
		if lk.MoveOnly then
			local p = lk.InitialCF.Position
			wp.CFrame = CFrame.new(p.X, waterY - wp.Size.Y * 0.5, p.Z) * lk.InitialCF.Rotation
		else
			local h = math.max(0.5, waterY - lk.BedY)
			wp.Size = Vector3.new(lk.InitialSize.X, h, lk.InitialSize.Z)
			local p = lk.InitialCF.Position
			wp.CFrame = CFrame.new(p.X, lk.BedY + h * 0.5, p.Z) * lk.InitialCF.Rotation
		end
		wp:SetAttribute("WaterLevel", lk.Level)
		wp:SetAttribute("WaterSurfaceY", waterY)
		wp:SetAttribute("LockState", lk.State)

		-- Extinguish burning wood submerged by rising lock water
		if chemAPI and (lk.State == "Filling" or lk.State == "Raised") then
			local half = wp.Size * 0.5
			chemAPI.ApplyWetVolume(wp.Position - half, wp.Position + half, waterY)
		end
	end

	for _, g in gates do
		if g.Part.Parent and math.abs(g.TargetAlpha - g.Alpha) > 0.002 then
			local step = g.Speed * worldDt
			if g.Alpha < g.TargetAlpha then
				g.Alpha = math.min(g.TargetAlpha, g.Alpha + step)
			else
				g.Alpha = math.max(g.TargetAlpha, g.Alpha - step)
			end
			local smooth = g.Alpha * g.Alpha * (3 - 2 * g.Alpha)
			setPivot(g.Inst, g.ClosedPivot:Lerp(g.OpenPivot, smooth))
		end
	end
end

-- Step Cascading Water Mills & Mechanical Outputs
local function stepWaterMills(worldDt: number)
	for _, w in wheels do
		if not w.Part.Parent then
			continue
		end
		local targetOmega = if w.SluiceOpen then w.MaxOmega else 0
		local accel = 1.65 * worldDt
		if w.Omega < targetOmega then
			w.Omega = math.min(targetOmega, w.Omega + accel)
		elseif w.Omega > targetOmega then
			w.Omega = math.max(targetOmega, w.Omega - accel)
		end
		w.Phase += w.Omega * worldDt
		local rotCF = w.BasePivot * CFrame.fromAxisAngle(w.SpinAxis, w.Phase)
		setPivot(w.Inst, rotCF)
		w.Part:SetAttribute("AngularVelocity", w.Omega)

		if w.DynamoPart and w.DynamoPart.Parent then
			w.DynamoPart:SetAttribute("Active", math.abs(w.Omega) >= 0.35)
		end
	end

	for _, l in millLifts do
		if not l.Part.Parent then
			continue
		end
		local driveRatio = if l.Wheel then math.clamp(math.abs(l.Wheel.Omega) / math.max(0.1, l.Wheel.MaxOmega), 0, 1.5) else 1.0
		if driveRatio > 0.02 then
			l.Alpha += l.Dir * l.Speed * driveRatio * worldDt
			if l.Alpha >= 1.0 then
				l.Alpha = 1.0
				l.Dir = -1
			elseif l.Alpha <= 0.0 then
				l.Alpha = 0.0
				l.Dir = 1
			end
		end
		local smooth = l.Alpha * l.Alpha * (3 - 2 * l.Alpha)
		local newPivot = l.BasePivot:Lerp(l.TopPivot, smooth)
		carryPlayersOnPlatform(l.LastPivot, newPivot, l.CarrySize, l.Inst)
		setPivot(l.Inst, newPivot)
		l.LastPivot = newPivot
	end

	for _, mp in millPlatforms do
		if not mp.Part.Parent then
			continue
		end
		local driveRatio = if mp.Wheel then math.clamp(math.abs(mp.Wheel.Omega) / math.max(0.1, mp.Wheel.MaxOmega), 0, 1.5) else 1.0
		if driveRatio > 0.02 then
			mp.Alpha += mp.Dir * mp.Speed * driveRatio * worldDt
			if mp.Alpha >= 1.0 then
				mp.Alpha = 1.0
				mp.Dir = -1
			elseif mp.Alpha <= 0.0 then
				mp.Alpha = 0.0
				mp.Dir = 1
			end
		end
		local smooth = mp.Alpha * mp.Alpha * (3 - 2 * mp.Alpha)
		local newPivot = mp.StartPivot:Lerp(mp.EndPivot, smooth)
		carryPlayersOnPlatform(mp.LastPivot, newPivot, mp.CarrySize, mp.Inst)
		setPivot(mp.Inst, newPivot)
		mp.LastPivot = newPivot
	end

	for _, md in millDoors do
		if not md.Part.Parent then
			continue
		end
		local spinning = if md.Wheel then math.abs(md.Wheel.Omega) >= 0.35 else true
		local target = if spinning then 1.0 else 0.0
		if math.abs(target - md.Alpha) > 0.002 then
			local step = md.Speed * worldDt
			if md.Alpha < target then
				md.Alpha = math.min(target, md.Alpha + step)
			else
				md.Alpha = math.max(target, md.Alpha - step)
			end
			local smooth = md.Alpha * md.Alpha * (3 - 2 * md.Alpha)
			setPivot(md.Inst, md.ClosedPivot:Lerp(md.OpenPivot, smooth))
		end
	end
end

-- Step Drivable Canal Boats
local function stepBoats(worldDt: number)
	for _, b in boats do
		if not b.Primary.Parent then
			continue
		end
		b.BobPhase += worldDt

		local throttle = 0.0
		local steer = 0.0
		if b.Seat and b.Seat.Occupant then
			throttle = b.Seat.ThrottleFloat
			steer = b.Seat.SteerFloat
		elseif b.Pilot and b.Pilot.Character then
			local hum = b.Pilot.Character:FindFirstChildOfClass("Humanoid")
			local hrp = b.Pilot.Character:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hrp:IsA("BasePart") and (hrp.Position - b.CurrentPivot.Position).Magnitude <= 14 then
				local move = hum.MoveDirection
				if move.Magnitude > 0.1 then
					local fwd = b.CurrentPivot.LookVector
					local right = b.CurrentPivot.RightVector
					throttle = math.clamp(move:Dot(fwd), -1, 1)
					steer = math.clamp(move:Dot(right), -1, 1)
				end
			else
				b.Pilot = nil
			end
		end

		-- Rudder & speed dynamics
		local turnRate = math.rad(if math.abs(b.SpeedFwd) > 1.5 then 52 else 24)
		b.Yaw -= steer * turnRate * worldDt

		local targetSpeed = if throttle >= 0 then throttle * 22.0 else throttle * 10.0
		local accel = if math.abs(throttle) > 0.05 then 20.0 else 10.0
		if b.SpeedFwd < targetSpeed then
			b.SpeedFwd = math.min(targetSpeed, b.SpeedFwd + accel * worldDt)
		elseif b.SpeedFwd > targetSpeed then
			b.SpeedFwd = math.max(targetSpeed, b.SpeedFwd - accel * worldDt)
		end

		local curPos = b.CurrentPivot.Position
		local fwdVec = Vector3.new(-math.sin(b.Yaw), 0, -math.cos(b.Yaw))
		local nextPos = curPos + fwdVec * (b.SpeedFwd * worldDt)

		-- Horizontal bump check against masonry walls (exclude boat + water parts)
		if math.abs(b.SpeedFwd) > 0.1 then
			local excl: { Instance } = { b.Inst }
			for _, lk in locks do table.insert(excl, lk.WaterPart) end
			for _, wp in staticWaters do table.insert(excl, wp) end
			for _, plr in Players:GetPlayers() do
				if plr.Character then table.insert(excl, plr.Character) end
			end
			rayParams.FilterDescendantsInstances = excl
			local castDir = fwdVec * (if b.SpeedFwd >= 0 then 1 else -1) * (b.HalfSize.Z + 1.4)
			local hit = Workspace:Raycast(Vector3.new(curPos.X, curPos.Y + 0.8, curPos.Z), castDir, rayParams)
			if hit and hit.Instance.CanCollide then
				-- Slide gently along wall tangent instead of clipping
				local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
				if n.Magnitude > 0.01 then
					n = n.Unit
					local moveVec = nextPos - curPos
					local into = moveVec:Dot(n)
					if into < 0 then
						nextPos = curPos + (moveVec - n * into)
						b.SpeedFwd *= 0.45
					end
				else
					nextPos = curPos
					b.SpeedFwd = 0
				end
			end
		end

		-- Vertical spring-damped buoyancy matching live lock surface height
		local waterY = WaterAndMachinery.GetWaterSurfaceY(nextPos)
		local targetY = if waterY then (waterY + b.FloatOffset) else b.HeightY
		targetY += math.sin(b.BobPhase * 1.4) * 0.12
		local yErr = targetY - b.HeightY
		b.VelY += (yErr * 18.0 - b.VelY * 6.5) * worldDt
		b.HeightY += b.VelY * worldDt

		local roll = math.sin(b.BobPhase * 1.1) * math.rad(1.4) - steer * math.rad(4.0) * math.clamp(math.abs(b.SpeedFwd) / 14, 0, 1)
		local pitch = math.cos(b.BobPhase * 0.9) * math.rad(1.0) + math.clamp(b.SpeedFwd / 22, -1, 1) * math.rad(1.8)
		local newPivot = CFrame.new(nextPos.X, b.HeightY, nextPos.Z) * CFrame.Angles(0, b.Yaw, 0) * CFrame.Angles(pitch, 0, roll)

		carryPlayersOnPlatform(b.CurrentPivot, newPivot, b.CarrySize, b.Inst)
		setPivot(b.Inst, newPivot)
		b.LastPivot = b.CurrentPivot
		b.CurrentPivot = newPivot
	end
end

-- Step Double-Decker Tram No. 1908
local function stepTrams(worldDt: number)
	for _, t in trams do
		if not t.Primary.Parent then
			continue
		end
		if t.DwellTimer > 0 then
			t.DwellTimer = math.max(0, t.DwellTimer - worldDt)
			t.Speed = 0
			continue
		end

		local distToEnd = if t.Dir > 0 then (t.MaxX - t.PosX) else (t.PosX - t.MinX)
		local distFromStart = if t.Dir > 0 then (t.PosX - t.MinX) else (t.MaxX - t.PosX)
		local edgeDist = math.min(distToEnd, distFromStart)
		local ease = math.clamp(edgeDist / t.AccelDist, 0.14, 1.0)
		local smoothEase = ease * ease * (3 - 2 * ease)
		t.Speed = t.CruiseSpeed * smoothEase

		local prevX = t.PosX
		t.PosX += t.Dir * t.Speed * worldDt

		local arrived = false
		if t.Dir > 0 and t.PosX >= t.MaxX then
			t.PosX = t.MaxX
			t.Dir = -1
			t.DwellTimer = t.DwellDuration
			arrived = true
		elseif t.Dir < 0 and t.PosX <= t.MinX then
			t.PosX = t.MinX
			t.Dir = 1
			t.DwellTimer = t.DwellDuration
			arrived = true
		end

		local deltaX = t.PosX - prevX
		local newPivot = t.BasePivot + Vector3.new(t.PosX - t.BaseX, 0, 0)
		carryPlayersOnPlatform(t.LastPivot, newPivot, t.CarrySize, t.Inst)
		setPivot(t.Inst, newPivot)
		t.LastPivot = newPivot

		-- Spin wheels accurately to traveled distance
		for _, w in t.Wheels do
			if w.Part.Parent then
				w.Angle += deltaX / w.Radius
				w.Part.CFrame = newPivot * w.LocalOffset * CFrame.fromAxisAngle(w.BaseLocalAxis, w.Angle)
			end
		end

		if arrived and chemAPI then
			chemAPI.EnsureRemotes().ChemistryEvent:FireAllClients("TramBell", {
				Position = newPivot.Position,
				Station = if t.Dir < 0 then "East" else "West",
			})
		end
	end
end

-- Step Clocktower Hands (11:55 -> 12:00 synced to 5-min loop) & Pendulum
local function stepClocktower(worldDt: number, loopDt: number)
	local durationAttr = Workspace:GetAttribute("LoopDuration")
	local duration = if typeof(durationAttr) == "number" and durationAttr > 0 then durationAttr else DEFAULT_LOOP_DURATION

	local remainingAttr = Workspace:GetAttribute("LoopTimeRemaining")
	if typeof(remainingAttr) ~= "number" then
		remainingAttr = Workspace:GetAttribute("LoopTimeLeft")
	end

	local remaining: number
	if typeof(remainingAttr) == "number" then
		remaining = math.clamp(remainingAttr, 0, duration)
		internalLoopRemaining = remaining
	else
		internalLoopRemaining -= loopDt
		if internalLoopRemaining <= 0 then
			internalLoopRemaining = duration
		end
		remaining = internalLoopRemaining
	end

	local progress = math.clamp(1.0 - (remaining / duration), 0, 1)
	-- 11:55 -> 12:00 clockwise around outward dial normal
	local minuteAngle = math.rad(-30.0 * (1.0 - progress))
	local hourAngle = math.rad(-2.5 * (1.0 - progress))

	for _, ch in clockHands do
		if ch.Part.Parent then
			local ang = if ch.IsHour then hourAngle else minuteAngle
			local rot = CFrame.fromAxisAngle(ch.FaceNormal, -ang)
			local rel = ch.BasePivot.Position - ch.HubPos
			local newCF = CFrame.new(ch.HubPos + rot:VectorToWorldSpace(rel)) * rot * ch.BasePivot.Rotation
			setPivot(ch.Inst, newCF)
		end
	end

	for _, p in pendulums do
		if p.Inst.Parent then
			p.Phase += (math.pi * 2 / math.max(0.5, p.Period)) * worldDt
			local angle = math.sin(p.Phase) * p.AmplitudeRad
			setPivot(p.Inst, p.BasePivot * CFrame.fromAxisAngle(p.Axis, angle))
		end
	end
end

-- Auto-discovery helpers (fallback by name if builder forgot tag on hero Tram/ClockHands)
local function scanFallbackHeroObjects()
	if #trams == 0 then
		for _, desc in Workspace:GetDescendants() do
			if desc:IsA("Model") and not desc:IsDescendantOf(Workspace:FindFirstChild("_Enemies") or ReplicatedStorage) then
				local n = string.lower(desc.Name)
				if (string.find(n, "tram") or string.find(n, "1908") or string.find(n, "streetcar")) and not string.find(n, "viaduct") and not string.find(n, "track") and not string.find(n, "station") and not string.find(n, "diorama") and not string.find(n, "display") then
					local p = desc:GetPivot().Position
					if p.X < 360 and p.Y > 30 and p.Y < 75 then
						registerTram(desc)
					end
				end
			end
		end
	end
	if #clockHands == 0 then
		for _, desc in Workspace:GetDescendants() do
			if desc:IsA("BasePart") or desc:IsA("Model") then
				local n = string.lower(desc.Name)
				if string.find(n, "minutehand") or string.find(n, "clockminute") then
					registerClockHand(desc, false)
				elseif string.find(n, "hourhand") or string.find(n, "clockhour") then
					registerClockHand(desc, true)
				end
			end
		end
	end
end

-- Reset support for Loop Reset
local function resetAll()
	for _, lk in locks do
		lk.Level = 0
		lk.TargetLevel = 0
		lk.State = "Lowered"
	end
	for _, g in gates do
		g.Alpha = 0
		g.TargetAlpha = 0
		setPivot(g.Inst, g.ClosedPivot)
	end
	for _, b in boats do
		b.SpeedFwd = 0
		b.VelY = 0
		b.Pilot = nil
		b.Yaw = extractYaw(b.BasePivot)
		b.HeightY = b.BasePivot.Position.Y
		b.LastPivot = b.BasePivot
		b.CurrentPivot = b.BasePivot
		setPivot(b.Inst, b.BasePivot)
	end
	for _, l in millLifts do
		l.Alpha = 0
		l.Dir = 1
		l.LastPivot = l.BasePivot
		setPivot(l.Inst, l.BasePivot)
	end
	for _, mp in millPlatforms do
		mp.Alpha = 0
		mp.Dir = 1
		mp.LastPivot = mp.StartPivot
		setPivot(mp.Inst, mp.StartPivot)
	end
	internalLoopRemaining = DEFAULT_LOOP_DURATION
end

function WaterAndMachinery.GetStats(): { [string]: number }
	return {
		Locks = #locks,
		Gates = #gates,
		Valves = #valves,
		Boats = #boats,
		WaterWheels = #wheels,
		MillLifts = #millLifts,
		MillPlatforms = #millPlatforms,
		MillDoors = #millDoors,
		Trams = #trams,
		ClockHands = #clockHands,
		Pendulums = #pendulums,
	}
end

function WaterAndMachinery.init(chemistry: ChemistryAPI?)
	if initialized then
		return
	end
	initialized = true
	chemAPI = chemistry

	-- Register Water volumes for lookup
	for _, inst in CollectionService:GetTagged("Water") do
		if inst:IsA("BasePart") then
			table.insert(staticWaters, inst)
		elseif inst:IsA("Model") then
			for _, d in inst:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(staticWaters, d)
				end
			end
		end
	end
	CollectionService:GetInstanceAddedSignal("Water"):Connect(function(inst: Instance)
		if inst:IsA("BasePart") then
			table.insert(staticWaters, inst)
		elseif inst:IsA("Model") then
			for _, d in inst:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(staticWaters, d)
				end
			end
		end
	end)

	-- Register all hydraulic, boat, mill, tram, clock tags
	local tagBinders: { { Tag: string, Fn: (Instance) -> () } } = {
		{ Tag = "CanalLockWater", Fn = registerLock },
		{ Tag = "LockGate", Fn = registerGate },
		{ Tag = "SluiceValve", Fn = registerValve },
		{ Tag = "WaterWheel", Fn = registerWheel },
		{ Tag = "MillLift", Fn = registerMillLift },
		{ Tag = "MillPlatform", Fn = registerMillPlatform },
		{ Tag = "MillDoor", Fn = registerMillDoor },
		{ Tag = "CanalBoat", Fn = registerBoat },
		{ Tag = "Tram", Fn = registerTram },
		{ Tag = "DoubleDeckerTram", Fn = registerTram },
		{ Tag = "ClockMinuteHand", Fn = function(i) registerClockHand(i, false) end },
		{ Tag = "ClockHourHand", Fn = function(i) registerClockHand(i, true) end },
		{ Tag = "ClockPendulum", Fn = registerPendulum },
	}

	for _, entry in tagBinders do
		for _, inst in CollectionService:GetTagged(entry.Tag) do
			entry.Fn(inst)
		end
		CollectionService:GetInstanceAddedSignal(entry.Tag):Connect(function(inst: Instance)
			entry.Fn(inst)
			rebuildLinks()
		end)
	end

	scanFallbackHeroObjects()
	rebuildLinks()

	if chemAPI then
		chemAPI.RegisterWaterQuery(WaterAndMachinery.GetWaterSurfaceY)
		chemAPI.OnReset(resetAll)

		local r = chemAPI.EnsureRemotes()
		r.InteractEvent.OnServerEvent:Connect(function(player: Player, targetOrPayload: any)
			if typeof(targetOrPayload) == "Instance" then
				WaterAndMachinery.Interact(player, targetOrPayload)
			elseif typeof(targetOrPayload) == "table" then
				local tgt = targetOrPayload.Target or targetOrPayload.Instance or targetOrPayload.Part
				if typeof(tgt) == "Instance" then
					WaterAndMachinery.Interact(player, tgt)
				end
			end
		end)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.1)
		local worldDt = clampedDt * getWorldTimeScale()
		local loopDt = clampedDt * getLoopTimeScale()
		simTime += worldDt

		table.clear(carriedPlayersThisFrame)

		if worldDt > 0 then
			stepLocksAndValves(worldDt)
			stepWaterMills(worldDt)
			stepBoats(worldDt)
			stepTrams(worldDt)
		end
		stepClocktower(worldDt, loopDt)
	end)
end

return WaterAndMachinery
