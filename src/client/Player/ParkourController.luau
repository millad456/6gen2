--!strict
-- First-person camera & Dying Light-inspired parkour controller for 6gen2.
-- Supports cursor lock toggle (M / Tab / UI), sprint, coyote + buffered jump, smooth stair/slope traversal,
-- ledge mantling, tagged WallRun + Wall-Kick chaining, ClimbLamp shimmy/leap, velocity impulses (Grapple),
-- zero fall-damage death, and OOB respawn to Spawn Belvedere.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TimeScale = require(Shared:WaitForChild("TimeScale"))

export type ParkourState = "Ground" | "Air" | "Mantle" | "WallRun" | "ClimbLamp"

local ParkourController = {}

local localPlayer = Players.LocalPlayer
local movementCfg = Config.Movement

-- State
local started = false
local speedMultiplier = 1.0
local parkourBlocked = false
local cursorUnlocked = false

local character: Model? = nil
local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil
local gravityAttachment: Attachment? = nil
local gravityForce: VectorForce? = nil

-- Camera orientation & juice
local yaw = 0.0
local pitch = 0.0
local currentRoll = 0.0
local targetRoll = 0.0
local stepVisualOffsetY = 0.0
local cameraDipY = 0.0
local cameraDipPitch = 0.0
local currentCameraCF = CFrame.new()

-- Movement kinematics
local currentVel = Vector3.zero
local currentMoveSpeed = 0.0
local grounded = false
local coyoteTimer = 0.0
local jumpBufferTimer = 0.0
local jumpHeld = false
local sprintHeld = false
local touchMoveDir = Vector2.zero
local touchJumpHeld = false
local pendingImpulse = Vector3.zero

-- Parkour state machine
local state: ParkourState = "Ground"

-- Mantle state
local mantleStartPos = Vector3.zero
local mantleEndPos = Vector3.zero
local mantleElapsed = 0.0
local mantleDuration = 0.34
local mantleCooldown = 0.0

-- Wall-run state
local wallRunNormal = Vector3.zero
local wallRunTangent = Vector3.zero
local wallRunSide = 0 -- -1 left, +1 right
local wallRunTimer = 0.0
local wallKickLockoutTimer = 0.0
local lastKickedWallNormal = Vector3.zero

-- ClimbLamp state
local activeLamp: BasePart? = nil
local lampAngle = 0.0
local lampY = 0.0
local lampBottomY = 0.0
local lampTopY = 0.0
local lampRadius = 1.0
local lampCooldown = 0.0

-- Tagged instance caches for zero-allocation queries
local wallRunParts: { BasePart } = {}
local ledgeParts: { BasePart } = {}
local lampParts: { BasePart } = {}

-- Fade overlay for OOB respawn
local fadeFrame: Frame? = nil
local oobResetting = false

-- Signal for HUD cursor state sync
local cursorChangedEvent = Instance.new("BindableEvent")
cursorChangedEvent.Name = "CursorLockChanged"
ParkourController.onCursorChanged = cursorChangedEvent

-- Connections
local connections: { RBXScriptConnection } = {}
local charConnections: { RBXScriptConnection } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isTouchPreferred(): boolean
	local ok, preferred = pcall(function()
		return (UserInputService :: any).PreferredInput
	end)
	if ok and preferred ~= nil then
		return preferred == (Enum :: any).PreferredInput.Touch
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function refreshTagCache(tag: string, target: { BasePart })
	table.clear(target)
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:IsA("BasePart") then
			table.insert(target, inst)
		end
	end
end

local function hookTagCache(tag: string, target: { BasePart })
	refreshTagCache(tag, target)
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			if inst:IsA("BasePart") and not table.find(target, inst) then
				table.insert(target, inst)
			end
		end)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			local idx = table.find(target, inst :: any)
			if idx then
				table.remove(target, idx)
			end
		end)
	)
end

local function ensureFadeGui()
	if fadeFrame and fadeFrame.Parent then
		return
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local screenGui = playerGui:FindFirstChild("SixGen2FadeGui") :: ScreenGui?
	if not screenGui then
		screenGui = Instance.new("ScreenGui")
		screenGui.Name = "SixGen2FadeGui"
		screenGui.ResetOnSpawn = false
		screenGui.IgnoreGuiInset = true
		screenGui.DisplayOrder = 100
		screenGui.Parent = playerGui
	end
	local frame = screenGui:FindFirstChild("FadeFrame") :: Frame?
	if not frame then
		frame = Instance.new("Frame")
		frame.Name = "FadeFrame"
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Config.Palette.Ink
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.Parent = screenGui
	end
	fadeFrame = frame
end

local function flashFade(color: Color3, holdSec: number)
	ensureFadeGui()
	local frame = fadeFrame
	if not frame then
		return
	end
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0.08
	task.delay(holdSec, function()
		if frame and frame.Parent then
			TweenService:Create(
				frame,
				TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			):Play()
		end
	end)
end

local function applyCursorState()
	if isTouchPreferred() or cursorUnlocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

local function updateRaycastFilter()
	local filter: { Instance } = {}
	if character then
		table.insert(filter, character)
	end
	local replayFolder = workspace:FindFirstChild("LoopReplayGhosts")
	if replayFolder then
		table.insert(filter, replayFolder)
	end
	rayParams.FilterDescendantsInstances = filter
end

local function hideCharacterLocally(char: Model)
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = 1
		elseif desc:IsA("Decal") then
			desc.LocalTransparencyModifier = 1
		end
	end
end

local function updateGravityOverride(desiredGravity: number)
	local force = gravityForce
	local root = rootPart
	if not force or not root then
		return
	end
	local worldGrav = workspace.Gravity
	local deltaGrav = worldGrav - desiredGravity
	if math.abs(deltaGrav) < 0.05 then
		force.Enabled = false
		force.Force = Vector3.zero
	else
		force.Enabled = true
		force.Force = Vector3.new(0, root.AssemblyMass * deltaGrav, 0)
	end
end

local function clearGravityOverride()
	if gravityForce then
		gravityForce.Enabled = false
		gravityForce.Force = Vector3.zero
	end
end

local function getLookCFrame(): CFrame
	return CFrame.fromEulerAnglesYXZ(pitch + math.rad(cameraDipPitch), yaw, math.rad(currentRoll))
end

local function getFlatBasis(): (Vector3, Vector3)
	local yawCF = CFrame.fromAxisAngle(Vector3.yAxis, yaw)
	return yawCF.LookVector, yawCF.RightVector
end

local function readMoveInput(): Vector2
	local x = 0
	local y = 0
	if UserInputService:GetFocusedTextBox() == nil then
		if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
			y += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
			y -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			x += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			x -= 1
		end
	end
	if touchMoveDir.Magnitude > 0.05 then
		x += touchMoveDir.X
		y += touchMoveDir.Y
	end
	local vec = Vector2.new(x, y)
	if vec.Magnitude > 1 then
		vec = vec.Unit
	end
	return vec
end

local function isSolidHit(result: RaycastResult?): boolean
	if not result then
		return false
	end
	local inst = result.Instance
	return inst:IsA("BasePart") and inst.CanCollide
end

local function probeGround(rootPos: Vector3): (boolean, number?, Vector3?)
	local footY = rootPos.Y - movementCfg.footOffset
	local minNormalY = math.cos(math.rad(movementCfg.maxWalkSlopeDeg))
	local ring = movementCfg.capsuleRadius * 0.55
	local offsets = {
		Vector3.zero,
		Vector3.new(ring, 0, 0),
		Vector3.new(-ring, 0, 0),
		Vector3.new(0, 0, ring),
		Vector3.new(0, 0, -ring),
	}

	local castOriginOffset = 1.0
	local castLen = movementCfg.footOffset + castOriginOffset + movementCfg.stepDownSnap + 0.35

	local bestY: number? = nil
	local bestNormal: Vector3? = nil
	local groundedHit = false

	for _, off in offsets do
		local origin = Vector3.new(rootPos.X + off.X, rootPos.Y + castOriginOffset, rootPos.Z + off.Z)
		local res = workspace:Raycast(origin, Vector3.new(0, -castLen, 0), rayParams)
		if res and res.Instance:IsA("BasePart") and res.Instance.CanCollide and res.Normal.Y >= minNormalY then
			local distBelowFeet = footY - res.Position.Y
			if distBelowFeet <= 0.35 and distBelowFeet >= -movementCfg.stepUpHeight then
				groundedHit = true
				if bestY == nil or res.Position.Y > bestY then
					bestY = res.Position.Y
					bestNormal = res.Normal
				end
			elseif bestY == nil and distBelowFeet > 0.35 and distBelowFeet <= movementCfg.stepDownSnap then
				bestY = res.Position.Y
				bestNormal = res.Normal
			end
		end
	end

	return groundedHit, bestY, bestNormal
end

local function hasHeadroom(pos: Vector3): boolean
	local res = workspace:Raycast(pos, Vector3.new(0, 3.6, 0), rayParams)
	return not isSolidHit(res)
end

local function tryFindMantle(root: BasePart, flatLook: Vector3): (boolean, Vector3?)
	if parkourBlocked or mantleCooldown > 0 then
		return false, nil
	end
	local feetY = root.Position.Y - movementCfg.footOffset
	local minTopY = feetY + movementCfg.mantleMinY
	local maxTopY = feetY + movementCfg.mantleMaxY

	-- First check explicitly tagged ParkourLedge parts
	local bestDist = movementCfg.mantleReachH + 1.5
	local bestLanding: Vector3? = nil

	for _, ledge in ledgeParts do
		if not ledge.Parent then
			continue
		end
		local localPos = ledge.CFrame:PointToObjectSpace(root.Position)
		local half = ledge.Size * 0.5
		local clampedX = math.clamp(localPos.X, -half.X, half.X)
		local clampedZ = math.clamp(localPos.Z, -half.Z, half.Z)
		local closestWorld = ledge.CFrame:PointToWorldSpace(Vector3.new(clampedX, half.Y, clampedZ))
		local horiz = Vector3.new(closestWorld.X - root.Position.X, 0, closestWorld.Z - root.Position.Z)
		local hDist = horiz.Magnitude
		if hDist <= bestDist and closestWorld.Y >= minTopY and closestWorld.Y <= maxTopY then
			if hDist < 0.2 or horiz.Unit:Dot(flatLook) > 0.25 then
				local landPos = Vector3.new(closestWorld.X, closestWorld.Y + movementCfg.footOffset + 0.12, closestWorld.Z)
					+ flatLook * 0.85
				if hasHeadroom(Vector3.new(landPos.X, closestWorld.Y + 0.4, landPos.Z)) then
					bestDist = hDist
					bestLanding = landPos
				end
			end
		end
	end

	if bestLanding then
		return true, bestLanding
	end

	-- Fallback: cast forward for solid ledges within mantle height envelope
	local chestOrigins = {
		root.Position + Vector3.new(0, 0.2, 0),
		root.Position + Vector3.new(0, -1.0, 0),
		root.Position + Vector3.new(0, 2.2, 0),
	}
	for _, origin in chestOrigins do
		local hit = workspace:Raycast(origin, flatLook * movementCfg.mantleReachH, rayParams)
		if hit and isSolidHit(hit) and math.abs(hit.Normal.Y) < 0.45 then
			local probeXZ = hit.Position + flatLook * 0.9 - hit.Normal * 0.25
			local topCastOrigin = Vector3.new(probeXZ.X, maxTopY + 1.0, probeXZ.Z)
			local downHit = workspace:Raycast(topCastOrigin, Vector3.new(0, -(maxTopY - minTopY + 1.4), 0), rayParams)
			if
				downHit
				and isSolidHit(downHit)
				and downHit.Normal.Y >= 0.72
				and downHit.Position.Y >= minTopY
				and downHit.Position.Y <= maxTopY
			then
				local landPos = Vector3.new(downHit.Position.X, downHit.Position.Y + movementCfg.footOffset + 0.12, downHit.Position.Z)
				if hasHeadroom(downHit.Position + Vector3.new(0, 0.35, 0)) then
					return true, landPos
				end
			end
		end
	end

	return false, nil
end

local function tryStartClimbLamp(root: BasePart, moveInput: Vector2, flatLook: Vector3): boolean
	if parkourBlocked or lampCooldown > 0 then
		return false
	end
	if not (jumpHeld or touchJumpHeld or moveInput.Y > 0.35) then
		return false
	end

	local bestLamp: BasePart? = nil
	local bestDist = movementCfg.lampGrabRadius

	for _, lamp in lampParts do
		if not lamp.Parent then
			continue
		end
		local halfY = lamp.Size.Y * 0.5
		local bottomY = (lamp:GetAttribute("BottomY") :: number?) or (lamp.Position.Y - halfY)
		local topY = (lamp:GetAttribute("TopPerchY") :: number?) or (lamp.Position.Y + halfY)
		if root.Position.Y < bottomY - 1.0 or root.Position.Y > topY + 0.5 then
			continue
		end
		local dx = root.Position.X - lamp.Position.X
		local dz = root.Position.Z - lamp.Position.Z
		local hDist = math.sqrt(dx * dx + dz * dz)
		local radius = math.max(lamp.Size.X, lamp.Size.Z) * 0.5 + 0.9
		if hDist <= math.max(bestDist, radius + 1.6) then
			local toLamp = Vector3.new(-dx, 0, -dz)
			if toLamp.Magnitude < 0.1 or toLamp.Unit:Dot(flatLook) > 0.15 or jumpHeld or touchJumpHeld then
				bestDist = hDist
				bestLamp = lamp
				lampRadius = radius
				lampBottomY = bottomY + movementCfg.footOffset * 0.4
				lampTopY = topY
			end
		end
	end

	if not bestLamp then
		return false
	end

	activeLamp = bestLamp
	local relX = root.Position.X - bestLamp.Position.X
	local relZ = root.Position.Z - bestLamp.Position.Z
	lampAngle = math.atan2(relZ, relX)
	lampY = math.clamp(root.Position.Y, lampBottomY, lampTopY)
	state = "ClimbLamp"
	currentVel = Vector3.zero
	grounded = false
	targetRoll = 0
	return true
end

local function isTaggedWallRun(inst: Instance): boolean
	if CollectionService:HasTag(inst, "WallRun") then
		return true
	end
	local p: Instance? = inst.Parent
	while p and p ~= workspace do
		if CollectionService:HasTag(p, "WallRun") then
			return true
		end
		p = p.Parent
	end
	return false
end

local function probeWallRun(root: BasePart, flatLook: Vector3, flatRight: Vector3): (boolean, Vector3, Vector3, number)
	local sideChecks = {
		{ dir = flatRight, side = 1 },
		{ dir = -flatRight, side = -1 },
		{ dir = (flatRight * 0.78 + flatLook * 0.62).Unit, side = 1 },
		{ dir = (-flatRight * 0.78 + flatLook * 0.62).Unit, side = -1 },
	}
	local reach = movementCfg.capsuleRadius + 2.0

	for _, check in sideChecks do
		local res = workspace:Raycast(root.Position, check.dir * reach, rayParams)
		if res and res.Instance:IsA("BasePart") and math.abs(res.Normal.Y) < 0.35 and isTaggedWallRun(res.Instance) then
			if wallKickLockoutTimer > 0 and res.Normal:Dot(lastKickedWallNormal) > 0.85 then
				continue
			end
			local wallNormal = Vector3.new(res.Normal.X, 0, res.Normal.Z)
			if wallNormal.Magnitude < 0.01 then
				continue
			end
			wallNormal = wallNormal.Unit
			local tangent = flatLook - wallNormal * flatLook:Dot(wallNormal)
			if tangent.Magnitude < 0.15 then
				continue
			end
			tangent = tangent.Unit
			return true, wallNormal, tangent, check.side
		end
	end

	return false, Vector3.zero, Vector3.zero, 0
end

local function beginMantle(root: BasePart, landingPos: Vector3)
	state = "Mantle"
	mantleStartPos = root.Position
	mantleEndPos = landingPos
	mantleElapsed = 0
	local climbDelta = math.max(0.5, landingPos.Y - root.Position.Y)
	mantleDuration = math.clamp(0.22 + climbDelta * 0.032, 0.24, 0.46)
	currentVel = Vector3.zero
	grounded = false
	cameraDipY = -0.75
	cameraDipPitch = -7.0
	targetRoll = 0
	updateGravityOverride(0)
end

local function triggerWallKick(root: BasePart, flatLook: Vector3)
	local kickHoriz = wallRunNormal * movementCfg.wallKickAway + wallRunTangent * (movementCfg.wallKickTangent * 0.65)
	if kickHoriz.Magnitude > 36 then
		kickHoriz = kickHoriz.Unit * 36
	end
	-- Bias slightly toward player look if looking away from wall
	if flatLook:Dot(wallRunNormal) > 0.25 then
		kickHoriz = kickHoriz:Lerp(flatLook * movementCfg.wallKickAway + Vector3.new(0, 0, 0), 0.35)
	end
	currentVel = Vector3.new(kickHoriz.X, movementCfg.wallKickUp, kickHoriz.Z)
	root.AssemblyLinearVelocity = currentVel

	lastKickedWallNormal = wallRunNormal
	wallKickLockoutTimer = movementCfg.wallKickLockout
	state = "Air"
	wallRunTimer = 0
	wallRunSide = 0
	targetRoll = 0
	cameraDipY = -0.25
	cameraDipPitch = 2.5
	clearGravityOverride()
end

local function performGroundJump(root: BasePart)
	coyoteTimer = 0
	jumpBufferTimer = 0
	grounded = false
	state = "Air"
	currentVel = Vector3.new(currentVel.X, movementCfg.jumpVel, currentVel.Z)
	root.AssemblyLinearVelocity = currentVel
	cameraDipY = -0.18
end

local function tryStepUp(root: BasePart, moveDir: Vector3, dt: number): boolean
	if moveDir.Magnitude < 0.1 then
		return false
	end
	local flatDir = moveDir.Unit
	local feetY = root.Position.Y - movementCfg.footOffset
	local ankleOrigin = Vector3.new(root.Position.X, feetY + 0.55, root.Position.Z)
	local forwardDist = movementCfg.capsuleRadius + math.max(0.6, currentMoveSpeed * dt * 1.4)
	local lowHit = workspace:Raycast(ankleOrigin, flatDir * forwardDist, rayParams)
	if not (lowHit and isSolidHit(lowHit) and math.abs(lowHit.Normal.Y) < 0.5) then
		return false
	end
	local highOrigin = Vector3.new(root.Position.X, feetY + movementCfg.stepUpHeight + 0.35, root.Position.Z)
	local highHit = workspace:Raycast(highOrigin, flatDir * (forwardDist + 0.3), rayParams)
	if isSolidHit(highHit) then
		return false
	end
	local probeDown = highOrigin + flatDir * (forwardDist + 0.15)
	local stepDown = workspace:Raycast(probeDown, Vector3.new(0, -(movementCfg.stepUpHeight + 0.45), 0), rayParams)
	if stepDown and isSolidHit(stepDown) and stepDown.Normal.Y >= math.cos(math.rad(movementCfg.maxWalkSlopeDeg)) then
		local deltaY = stepDown.Position.Y - feetY
		if deltaY > 0.08 and deltaY <= movementCfg.stepUpHeight + 0.05 then
			root.CFrame = root.CFrame + Vector3.new(0, deltaY + 0.03, 0)
			stepVisualOffsetY -= deltaY
			return true
		end
	end
	return false
end

local function teleportInternal(pos: Vector3, lookAt: Vector3?)
	local root = rootPart
	if not root then
		return
	end
	state = "Air"
	activeLamp = nil
	wallRunSide = 0
	targetRoll = 0
	currentRoll = 0
	currentVel = Vector3.zero
	pendingImpulse = Vector3.zero
	grounded = false
	clearGravityOverride()

	local targetCF = CFrame.new(pos)
	if lookAt then
		local flatTarget = Vector3.new(lookAt.X, pos.Y, lookAt.Z)
		if (flatTarget - pos).Magnitude > 0.05 then
			targetCF = CFrame.lookAt(pos, flatTarget)
			local lookVec = (lookAt - (pos + Vector3.new(0, movementCfg.eyeHeight, 0))).Unit
			yaw = math.atan2(-lookVec.X, -lookVec.Z)
			pitch = math.clamp(math.asin(math.clamp(lookVec.Y, -0.98, 0.98)), math.rad(-82), math.rad(82))
		end
	else
		targetCF = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	end

	root.CFrame = targetCF
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	stepVisualOffsetY = 0
end

local function setupCharacter(char: Model)
	for _, conn in charConnections do
		conn:Disconnect()
	end
	table.clear(charConnections)

	character = char
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	local root = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not hum or not root then
		return
	end

	humanoid = hum
	rootPart = root

	-- Prevent Roblox default Humanoid behaviors from fighting FPS parkour
	hum.AutoRotate = false
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum.BreakJointsOnDeath = false
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	end)

	-- Gravity override force for wall-run, mantle, lamp climb, and Slow-Time feel
	local att = Instance.new("Attachment")
	att.Name = "ParkourGravityAttachment"
	att.Parent = root
	local vf = Instance.new("VectorForce")
	vf.Name = "ParkourGravityForce"
	vf.Attachment0 = att
	vf.ApplyAtCenterOfMass = true
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.Enabled = false
	vf.Force = Vector3.zero
	vf.Parent = root
	gravityAttachment = att
	gravityForce = vf

	hideCharacterLocally(char)
	table.insert(
		charConnections,
		char.DescendantAdded:Connect(function(desc)
			if desc:IsA("BasePart") or desc:IsA("Decal") then
				desc.LocalTransparencyModifier = 1
			end
		end)
	)

	updateRaycastFilter()

	-- Spawn cleanly facing -Z toward the Clocktower / Viaduct / Waterfall
	teleportInternal(Config.Spawns.Quarter, Config.SpawnFacing.Quarter)
end

local function stepPhysics(realDt: number)
	local root = rootPart
	local hum = humanoid
	if not root or not hum or not root.Parent then
		return
	end

	local dt = math.min(realDt, 0.05)
	local ts = TimeScale.get()
	local moveDt = dt * ts.playerScale

	-- Cooldowns & timers
	if coyoteTimer > 0 then
		coyoteTimer = math.max(0, coyoteTimer - dt)
	end
	if jumpBufferTimer > 0 then
		jumpBufferTimer = math.max(0, jumpBufferTimer - dt)
	end
	if mantleCooldown > 0 then
		mantleCooldown = math.max(0, mantleCooldown - dt)
	end
	if lampCooldown > 0 then
		lampCooldown = math.max(0, lampCooldown - dt)
	end
	if wallKickLockoutTimer > 0 then
		wallKickLockoutTimer = math.max(0, wallKickLockoutTimer - dt)
	end

	-- OOB safety respawn (zero fall-damage death)
	if root.Position.Y < movementCfg.oobY and not oobResetting then
		oobResetting = true
		flashFade(Config.Palette.Ink, 0.25)
		teleportInternal(Config.Spawns.Quarter, Config.SpawnFacing.Quarter)
		task.delay(0.45, function()
			oobResetting = false
		end)
		return
	end

	-- Keep HRP upright (no tumbling)
	local yawOnlyCF = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
	if (root.CFrame.UpVector - Vector3.yAxis).Magnitude > 0.01 then
		root.CFrame = yawOnlyCF
	end
	root.AssemblyAngularVelocity = Vector3.zero

	-- Apply external impulses (e.g., Grapple swing release / launch)
	if pendingImpulse.Magnitude > 0.001 then
		currentVel = root.AssemblyLinearVelocity + pendingImpulse
		root.AssemblyLinearVelocity = currentVel
		pendingImpulse = Vector3.zero
		if currentVel.Y > 8 then
			grounded = false
			if state == "Ground" then
				state = "Air"
			end
		end
	end

	local flatLook, flatRight = getFlatBasis()
	local moveInput = readMoveInput()
	local wishDir = flatLook * moveInput.Y + flatRight * moveInput.X
	if wishDir.Magnitude > 1 then
		wishDir = wishDir.Unit
	end

	local isSprinting = (sprintHeld or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or touchMoveDir.Magnitude > 0.88)
		and moveInput.Y > 0.1
	local baseSpeed = if isSprinting then movementCfg.sprint else movementCfg.walk
	local maxSpeed = baseSpeed * speedMultiplier

	-- Active parkour state branches
	if state == "Mantle" then
		mantleElapsed += moveDt
		local alpha = math.clamp(mantleElapsed / mantleDuration, 0, 1)
		local eased = 1 - (1 - alpha) ^ 3
		-- Slight upward arc so knees clear the lip smoothly
		local arcY = math.sin(alpha * math.pi) * 0.65
		local pos = mantleStartPos:Lerp(mantleEndPos, eased) + Vector3.new(0, arcY, 0)
		root.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		updateGravityOverride(0)
		currentMoveSpeed = baseSpeed * 0.6
		if alpha >= 1 then
			state = "Ground"
			grounded = true
			mantleCooldown = 0.22
			currentVel = flatLook * (if isSprinting then movementCfg.sprint * 0.65 else movementCfg.walk * 0.4)
			root.AssemblyLinearVelocity = currentVel
			clearGravityOverride()
		end
		return
	end

	if state == "ClimbLamp" then
		local lamp = activeLamp
		if not lamp or not lamp.Parent or parkourBlocked then
			state = "Air"
			activeLamp = nil
			clearGravityOverride()
		else
			updateGravityOverride(0)
			if jumpBufferTimer > 0 then
				jumpBufferTimer = 0
				lampCooldown = 0.35
				activeLamp = nil
				state = "Air"
				local leapDir = (flatLook * 0.8 + Vector3.new(math.cos(lampAngle), 0, math.sin(lampAngle)) * 0.2).Unit
				currentVel = Vector3.new(leapDir.X * movementCfg.lampLeapFwd, movementCfg.lampLeapUp, leapDir.Z * movementCfg.lampLeapFwd)
				root.AssemblyLinearVelocity = currentVel
				clearGravityOverride()
				return
			end
			-- Shimmy up/down and orbit around lamp pole
			local vSpeed = 0
			if moveInput.Y > 0.1 then
				vSpeed = movementCfg.lampClimbSpeed * ts.playerScale
			elseif moveInput.Y < -0.1 then
				vSpeed = -movementCfg.lampSlideSpeed * ts.playerScale
			end
			lampY = math.clamp(lampY + vSpeed * dt, lampBottomY, lampTopY)
			lampAngle -= moveInput.X * math.rad(movementCfg.lampOrbitDegPerSec) * moveDt
			local targetPos = Vector3.new(
				lamp.Position.X + math.cos(lampAngle) * lampRadius,
				lampY,
				lamp.Position.Z + math.sin(lampAngle) * lampRadius
			)
			root.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, yaw, 0)
			root.AssemblyLinearVelocity = Vector3.zero
			currentMoveSpeed = math.abs(vSpeed)
			-- Dismount softly onto top perch if climbed all the way up
			if lampY >= lampTopY - 0.1 and moveInput.Y > 0.1 then
				activeLamp = nil
				lampCooldown = 0.35
				state = "Air"
				currentVel = flatLook * 14 + Vector3.new(0, 26, 0)
				root.AssemblyLinearVelocity = currentVel
				clearGravityOverride()
			end
			return
		end
	end

	if state == "WallRun" then
		wallRunTimer += moveDt
		if jumpBufferTimer > 0 then
			jumpBufferTimer = 0
			triggerWallKick(root, flatLook)
			return
		end
		local stillWall, newNormal, newTangent, newSide = probeWallRun(root, flatLook, flatRight)
		if
			not stillWall
			or parkourBlocked
			or wallRunTimer >= movementCfg.wallRunMaxTime
			or moveInput.Y < 0.05
			or (wallRunNormal.Magnitude > 0 and newNormal:Dot(wallRunNormal) < 0.6)
		then
			state = "Air"
			wallRunSide = 0
			targetRoll = 0
			clearGravityOverride()
		else
			wallRunNormal = newNormal
			wallRunTangent = newTangent
			wallRunSide = newSide
			targetRoll = if wallRunSide > 0 then movementCfg.wallRunRollDeg else -movementCfg.wallRunRollDeg
			-- Low-gravity glide along wall face
			updateGravityOverride(movementCfg.wallRunGravity * ts.playerScale)
			local vy = root.AssemblyLinearVelocity.Y
			if vy < -12 then
				vy = -12
			end
			local wallRunVel = wallRunTangent * (movementCfg.wallRunSpeed * speedMultiplier * ts.playerScale)
			currentVel = Vector3.new(wallRunVel.X, vy, wallRunVel.Z)
			root.AssemblyLinearVelocity = currentVel
			currentMoveSpeed = Vector3.new(currentVel.X, 0, currentVel.Z).Magnitude
			return
		end
	end

	-- Standard Ground / Air movement
	local hitGround, groundY, groundNormal = probeGround(root.Position)
	local wasGrounded = grounded
	local liveVel = root.AssemblyLinearVelocity

	if hitGround and liveVel.Y <= 12 then
		grounded = true
		state = "Ground"
		coyoteTimer = movementCfg.coyote
		targetRoll = 0
		if wasGrounded == false and liveVel.Y < -28 then
			-- Zero fall-damage death: tactile landing dip only
			cameraDipY = math.clamp(liveVel.Y * 0.012, -0.95, -0.25)
			cameraDipPitch = -3.2
		end
	else
		grounded = false
		if state == "Ground" then
			state = "Air"
		end
	end

	-- Keep player grounded smoothly across slopes/stairs without launch bounce
	if hitGround and groundY and liveVel.Y <= 8 and jumpBufferTimer <= 0 then
		local desiredRootY = groundY + movementCfg.footOffset
		local diffY = desiredRootY - root.Position.Y
		if math.abs(diffY) > 0.04 and diffY >= -movementCfg.stepDownSnap and diffY <= movementCfg.stepUpHeight then
			root.CFrame = CFrame.new(root.Position.X, desiredRootY, root.Position.Z) * CFrame.Angles(0, yaw, 0)
			if wasGrounded then
				stepVisualOffsetY -= diffY
			end
			liveVel = Vector3.new(liveVel.X, 0, liveVel.Z)
		end
	end

	-- Horizontal acceleration / deceleration
	local curHoriz = Vector3.new(liveVel.X, 0, liveVel.Z)
	local targetHoriz = wishDir * (maxSpeed * ts.playerScale)
	local nextHoriz: Vector3
	if grounded then
		local rate = if wishDir.Magnitude > 0.05 then movementCfg.groundAccel else movementCfg.groundDecel
		local diff = targetHoriz - curHoriz
		local step = rate * dt
		if diff.Magnitude <= step then
			nextHoriz = targetHoriz
		else
			nextHoriz = curHoriz + diff.Unit * step
		end
		-- Smooth stair riser climb
		if wishDir.Magnitude > 0.1 then
			tryStepUp(root, wishDir, moveDt)
		end
		-- Project velocity cleanly along slope plane to avoid downhill bounce
		if groundNormal and groundNormal.Y < 0.995 and nextHoriz.Magnitude > 0.1 then
			local slopeRight = nextHoriz:Cross(Vector3.yAxis)
			if slopeRight.Magnitude > 0.001 then
				local slopeDir = groundNormal:Cross(slopeRight).Unit
				nextHoriz = slopeDir * (if slopeDir:Dot(nextHoriz) >= 0 then nextHoriz.Magnitude else -nextHoriz.Magnitude)
			end
		end
	else
		local diff = targetHoriz - curHoriz
		local maxStep = movementCfg.airAccel * dt * (if ts.playerScale < 1 then 1.35 else 1.0)
		if wishDir.Magnitude > 0.05 then
			if diff.Magnitude <= maxStep then
				nextHoriz = targetHoriz
			else
				nextHoriz = curHoriz + diff.Unit * maxStep
			end
		else
			nextHoriz = curHoriz
		end
	end

	local nextY = liveVel.Y
	-- Consume buffered jump (coyote-friendly)
	if jumpBufferTimer > 0 and coyoteTimer > 0 then
		performGroundJump(root)
		return
	end

	-- Check ClimbLamp / Mantle / WallRun transitions
	if not parkourBlocked then
		if tryStartClimbLamp(root, moveInput, flatLook) then
			return
		end

		if (jumpHeld or touchJumpHeld or jumpBufferTimer > 0 or not grounded) and moveInput.Y > 0.1 then
			local canMantle, landingPos = tryFindMantle(root, flatLook)
			if canMantle and landingPos and (jumpHeld or touchJumpHeld or jumpBufferTimer > 0 or (not grounded and liveVel.Y > -22)) then
				jumpBufferTimer = 0
				beginMantle(root, landingPos)
				return
			end
		end

		if not grounded and curHoriz.Magnitude >= movementCfg.wallRunMinSpeed * 0.75 and moveInput.Y > 0.1 then
			local foundWall, wNorm, wTan, wSide = probeWallRun(root, flatLook, flatRight)
			if foundWall then
				state = "WallRun"
				wallRunNormal = wNorm
				wallRunTangent = wTan
				wallRunSide = wSide
				wallRunTimer = 0
				targetRoll = if wallRunSide > 0 then movementCfg.wallRunRollDeg else -movementCfg.wallRunRollDeg
				updateGravityOverride(movementCfg.wallRunGravity * ts.playerScale)
				return
			end
		end
	end

	-- Keep gravity scale crisp during Chrono-Crystal slow-time
	if ts.playerScale < 0.99 then
		updateGravityOverride(movementCfg.gravity * ts.playerScale * ts.playerScale)
	else
		clearGravityOverride()
	end

	currentVel = Vector3.new(nextHoriz.X, nextY, nextHoriz.Z)
	root.AssemblyLinearVelocity = currentVel
	currentMoveSpeed = nextHoriz.Magnitude
end

local function stepCamera(dt: number)
	local camera = workspace.CurrentCamera
	local root = rootPart
	if not camera or not root then
		return
	end

	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	-- Smoothly decay camera offsets (stairs, landing dip, wall-run roll)
	local smooth = math.min(1, dt * 14)
	stepVisualOffsetY += (0 - stepVisualOffsetY) * math.min(1, dt * 20)
	cameraDipY += (0 - cameraDipY) * math.min(1, dt * 11)
	cameraDipPitch += (0 - cameraDipPitch) * math.min(1, dt * 11)
	currentRoll += (targetRoll - currentRoll) * smooth

	local eyePos = root.Position + Vector3.new(0, movementCfg.eyeHeight + stepVisualOffsetY + cameraDipY, 0)
	local cf = CFrame.new(eyePos) * getLookCFrame()
	camera.CFrame = cf
	currentCameraCF = cf
end

function ParkourController.start()
	if started then
		return
	end
	started = true

	-- Use Classic mode so our Scriptable FPS camera can freely release MouseBehavior for HUD clicks
	localPlayer.CameraMode = Enum.CameraMode.Classic
	applyCursorState()

	hookTagCache("WallRun", wallRunParts)
	hookTagCache("ParkourLedge", ledgeParts)
	hookTagCache("ClimbLamp", lampParts)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.Tab then
				if UserInputService:GetFocusedTextBox() == nil then
					ParkourController.toggleCursorLock()
				end
				return
			end
			if gameProcessed then
				return
			end
			if input.KeyCode == Enum.KeyCode.Space then
				jumpHeld = true
				jumpBufferTimer = movementCfg.buffer
			elseif input.KeyCode == Enum.KeyCode.LeftShift then
				sprintHeld = true
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Space then
				jumpHeld = false
			elseif input.KeyCode == Enum.KeyCode.LeftShift then
				sprintHeld = false
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input, gameProcessed)
			if cursorUnlocked or isTouchPreferred() then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement and not gameProcessed then
				local sens = movementCfg.mouseSensitivity
				yaw -= input.Delta.X * sens
				pitch = math.clamp(pitch - input.Delta.Y * sens, math.rad(-82), math.rad(82))
			elseif input.UserInputType == Enum.UserInputType.MouseMovement then
				-- Even if hovering UI center while locked, allow smooth camera look
				if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
					local sens = movementCfg.mouseSensitivity
					yaw -= input.Delta.X * sens
					pitch = math.clamp(pitch - input.Delta.Y * sens, math.rad(-82), math.rad(82))
				end
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.WindowFocused:Connect(function()
			applyCursorState()
		end)
	)

	pcall(function()
		table.insert(
			connections,
			UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
				applyCursorState()
			end)
		)
	end)

	table.insert(connections, localPlayer.CharacterAdded:Connect(setupCharacter))
	if localPlayer.Character then
		task.spawn(setupCharacter, localPlayer.Character)
	end

	table.insert(connections, RunService.PreSimulation:Connect(stepPhysics))
	table.insert(connections, RunService.RenderStepped:Connect(stepCamera))
	RunService:BindToRenderStep("SixGen2HideAvatar", Enum.RenderPriority.Last.Value, function()
		if character then
			hideCharacterLocally(character)
		end
	end)
end

function ParkourController.setSpeedMultiplier(mult: number)
	speedMultiplier = math.clamp(mult, 0.1, 3.0)
end

function ParkourController.setParkourBlocked(blocked: boolean)
	parkourBlocked = blocked == true
	if parkourBlocked and (state == "WallRun" or state == "ClimbLamp" or state == "Mantle") then
		state = "Air"
		activeLamp = nil
		wallRunSide = 0
		targetRoll = 0
		clearGravityOverride()
	end
end

function ParkourController.addVelocityImpulse(vec: Vector3)
	pendingImpulse += vec
end

function ParkourController.getMoveSpeed(): number
	return currentMoveSpeed
end

function ParkourController.getCameraCFrame(): CFrame
	if currentCameraCF == CFrame.new() and workspace.CurrentCamera then
		return workspace.CurrentCamera.CFrame
	end
	return currentCameraCF
end

function ParkourController.teleport(pos: Vector3, lookAt: Vector3?)
	teleportInternal(pos, lookAt)
end

function ParkourController.setCursorUnlocked(unlocked: boolean)
	cursorUnlocked = unlocked == true
	applyCursorState()
	cursorChangedEvent:Fire(cursorUnlocked)
end

function ParkourController.isCursorUnlocked(): boolean
	return cursorUnlocked
end

function ParkourController.toggleCursorLock(): boolean
	ParkourController.setCursorUnlocked(not cursorUnlocked)
	return cursorUnlocked
end

function ParkourController.triggerJump()
	jumpBufferTimer = movementCfg.buffer
end

function ParkourController.setTouchJumpHeld(held: boolean)
	touchJumpHeld = held == true
	if touchJumpHeld then
		jumpBufferTimer = movementCfg.buffer
	end
end

function ParkourController.setTouchMove(dir: Vector2)
	touchMoveDir = dir
end

function ParkourController.addLookDelta(dx: number, dy: number)
	local sens = movementCfg.mouseSensitivity * 1.15
	yaw -= dx * sens
	pitch = math.clamp(pitch - dy * sens, math.rad(-82), math.rad(82))
end

function ParkourController.isGrounded(): boolean
	return grounded
end

function ParkourController.getState(): ParkourState
	return state
end

return ParkourController
