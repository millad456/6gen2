--!strict
-- 5:00 / 4:30 / 7:50 Time Loop controller, Safe Crack zone detector, Lighting monochrome shift,
-- loop persistence registry, and 12 Hz Loop Replay Ghost recorder/player.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TimeScale = require(Shared:WaitForChild("TimeScale"))

export type Difficulty = "Easy" | "Normal" | "Hard"

export type GhostSample = {
	t: number,
	cf: CFrame,
}

export type LoopState = {
	remaining: number,
	duration: number,
	difficulty: Difficulty,
	loopNumber: number,
	inSafeCrack: boolean,
	slowTimeActive: boolean,
	isReplaying: boolean,
	recordedLoopCount: number,
}

type GhostRig = {
	model: Model,
	root: BasePart,
	samples: { GhostSample },
}

local TimeLoop = {}

local localPlayer = Players.LocalPlayer
local loopCfg = Config.Loop

-- Loop state
local started = false
local difficulty: Difficulty = loopCfg.Default
local duration: number = loopCfg.Normal
local remaining: number = duration
local loopNumber = 1
local elapsedInLoop = 0.0
local inSafeCrackVolume = false
local resetting = false

-- Persistent unlocked weapons / gear across loops
local unlockedItems: { [string]: boolean } = {}

-- Ghost recording archive (12 Hz)
local sampleInterval = 1 / loopCfg.ReplaySampleHz
local sampleAccum = 0.0
local currentRecording: { GhostSample } = {}
local archivedLoops: { { GhostSample } } = {}

-- Ghost replay runtime
local isReplaying = false
local replayTime = 0.0
local replayMaxTime = 0.0
local replayFolder: Folder? = nil
local activeGhosts: { GhostRig } = {}

-- SafeCrack tagged volumes cache
local safeCrackParts: { BasePart } = {}

-- Lighting post-process instance
local colorCorrection: ColorCorrectionEffect? = nil
local activeCCTween: Tween? = nil

-- Rewind flash GUI
local rewindFrame: Frame? = nil

-- Optional teleport hook (supplied by Main.client -> ParkourController.teleport)
local teleportHandler: ((Vector3, Vector3?) -> ())? = nil

-- Signal fired whenever a loop resets
local loopResetEvent = Instance.new("BindableEvent")
loopResetEvent.Name = "LoopReset"
TimeLoop.onLoopReset = loopResetEvent

local connections: { RBXScriptConnection } = {}

local function getDurationFor(diff: Difficulty): number
	if diff == "Easy" then
		return loopCfg.Easy
	elseif diff == "Hard" then
		return loopCfg.Hard
	end
	return loopCfg.Normal
end

local function refreshSafeCrackTag(tag: string)
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:IsA("BasePart") and not table.find(safeCrackParts, inst) then
			table.insert(safeCrackParts, inst)
		end
	end
end

local function hookSafeCrackTag(tag: string)
	refreshSafeCrackTag(tag)
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			if inst:IsA("BasePart") and not table.find(safeCrackParts, inst) then
				table.insert(safeCrackParts, inst)
			end
		end)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			local idx = table.find(safeCrackParts, inst :: any)
			if idx then
				table.remove(safeCrackParts, idx)
			end
		end)
	)
end

local function ensureColorCorrection(): ColorCorrectionEffect
	if colorCorrection and colorCorrection.Parent then
		return colorCorrection
	end
	local existing = Lighting:FindFirstChild("TimeScaleColorCorrection")
	if existing and existing:IsA("ColorCorrectionEffect") then
		colorCorrection = existing
		return existing
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "TimeScaleColorCorrection"
	cc.Saturation = 0.06
	cc.Contrast = 0.08
	cc.Brightness = 0.0
	cc.TintColor = Color3.fromRGB(255, 246, 232)
	cc.Enabled = true
	cc.Parent = Lighting
	colorCorrection = cc
	return cc
end

local function applyVisualShift(ts: TimeScale.TimeState)
	local cc = ensureColorCorrection()
	if activeCCTween then
		activeCCTween:Cancel()
		activeCCTween = nil
	end

	local goal: { [string]: any }
	local tweenTime = 0.22
	if ts.inSafeCrack then
		-- Sepia-engraving sanctuary shift
		goal = {
			Saturation = -0.82,
			Contrast = 0.26,
			Brightness = 0.02,
			TintColor = Color3.fromRGB(246, 226, 186),
		}
		tweenTime = 0.20
	elseif ts.slowTimeActive then
		-- Stark monochrome high-contrast engraving shift
		goal = {
			Saturation = -0.96,
			Contrast = 0.30,
			Brightness = -0.04,
			TintColor = Color3.fromRGB(220, 226, 236),
		}
		tweenTime = 0.16
	else
		-- Warm Northern Paint October dusk
		goal = {
			Saturation = 0.06,
			Contrast = 0.08,
			Brightness = 0.0,
			TintColor = Color3.fromRGB(255, 246, 232),
		}
		tweenTime = 0.24
	end

	local tween = TweenService:Create(cc, TweenInfo.new(tweenTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	activeCCTween = tween
	tween:Play()
end

local function ensureRewindGui()
	if rewindFrame and rewindFrame.Parent then
		return
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local gui = playerGui:FindFirstChild("SixGen2RewindGui") :: ScreenGui?
	if not gui then
		gui = Instance.new("ScreenGui")
		gui.Name = "SixGen2RewindGui"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 110
		gui.Parent = playerGui
	end
	local frame = gui:FindFirstChild("Flash") :: Frame?
	if not frame then
		frame = Instance.new("Frame")
		frame.Name = "Flash"
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Config.Palette.Gold
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.Parent = gui
	end
	rewindFrame = frame
end

local function playRewindFlash()
	ensureRewindGui()
	local frame = rewindFrame
	if not frame then
		return
	end
	frame.BackgroundColor3 = Config.Palette.Gold
	frame.BackgroundTransparency = 0.05
	TweenService:Create(
		frame,
		TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

local function getCharacterRoot(): BasePart?
	local char = localPlayer.Character
	if not char then
		return nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isPointInsideSafeCrack(pos: Vector3): boolean
	for _, part in safeCrackParts do
		if not part.Parent then
			continue
		end
		local localPos = part.CFrame:PointToObjectSpace(pos)
		local half = part.Size * 0.5 + Vector3.new(1.0, 2.0, 1.0)
		if math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z then
			return true
		end
	end
	return false
end

local function archiveCurrentLoop()
	if #currentRecording >= 2 then
		table.insert(archivedLoops, currentRecording)
		while #archivedLoops > loopCfg.MaxArchivedLoops do
			table.remove(archivedLoops, 1)
		end
	end
	currentRecording = {}
	sampleAccum = 0.0
	elapsedInLoop = 0.0
end

local function buildGhostRig(loopIndex: number, totalLoops: number, samples: { GhostSample }, parent: Instance): GhostRig
	local alpha = if totalLoops <= 1 then 1 else (loopIndex - 1) / (totalLoops - 1)
	local ghostColor = Config.Palette.Sepia:Lerp(Config.Palette.Gold, alpha)

	local model = Instance.new("Model")
	model.Name = "GhostLoop_" .. tostring(loopIndex)
	model.Parent = parent

	local function makeGhostPart(name: string, size: Vector3, offset: CFrame, shape: Enum.PartType?, transparency: number): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Shape = shape or Enum.PartType.Block
		p.Color = ghostColor
		p.Material = Enum.Material.Neon
		p.Transparency = transparency
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = samples[1].cf * offset
		p.Parent = model
		return p
	end

	local root = makeGhostPart("Torso", Vector3.new(1.8, 2.5, 1.0), CFrame.new(0, -0.2, 0), Enum.PartType.Block, 0.52)
	makeGhostPart("Head", Vector3.new(1.15, 1.15, 1.15), CFrame.new(0, 1.75, 0), Enum.PartType.Ball, 0.42)
	makeGhostPart("CoatSkirt", Vector3.new(2.05, 1.8, 1.25), CFrame.new(0, -2.0, 0), Enum.PartType.Block, 0.62)
	makeGhostPart("Brim", Vector3.new(1.65, 0.16, 1.65), CFrame.new(0, 2.15, 0), Enum.PartType.Cylinder, 0.50)

	local attTop = Instance.new("Attachment")
	attTop.Position = Vector3.new(0, 1.6, 0)
	attTop.Parent = root

	local attBot = Instance.new("Attachment")
	attBot.Position = Vector3.new(0, -2.2, 0)
	attBot.Parent = root

	local trail = Instance.new("Trail")
	trail.Attachment0 = attTop
	trail.Attachment1 = attBot
	trail.Color = ColorSequence.new(ghostColor, Config.Palette.Gold)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.68),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.Lifetime = 2.6
	trail.LightEmission = 0.75
	trail.MinLength = 0.25
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Parent = root

	return {
		model = model,
		root = root,
		samples = samples,
	}
end

local function updateGhostAtTime(rig: GhostRig, t: number)
	local samples = rig.samples
	local count = #samples
	if count == 0 then
		return
	end
	local cf: CFrame
	if t <= samples[1].t then
		cf = samples[1].cf
	elseif t >= samples[count].t then
		cf = samples[count].cf
	else
		-- Binary search bracket for fast O(log N) interpolation
		local lo = 1
		local hi = count
		while lo < hi - 1 do
			local mid = math.floor((lo + hi) * 0.5)
			if samples[mid].t <= t then
				lo = mid
			else
				hi = mid
			end
		end
		local s0 = samples[lo]
		local s1 = samples[hi]
		local span = s1.t - s0.t
		local frac = if span > 0.0001 then (t - s0.t) / span else 0
		cf = s0.cf:Lerp(s1.cf, frac)
	end

	local children = rig.model:GetChildren()
	for _, child in children do
		if child:IsA("BasePart") then
			if child.Name == "Torso" then
				child.CFrame = cf * CFrame.new(0, -0.2, 0)
			elseif child.Name == "Head" then
				child.CFrame = cf * CFrame.new(0, 1.75, 0)
			elseif child.Name == "CoatSkirt" then
				child.CFrame = cf * CFrame.new(0, -2.0, 0)
			elseif child.Name == "Brim" then
				child.CFrame = cf * CFrame.new(0, 2.15, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
			end
		end
	end
end

function TimeLoop.stopReplays()
	isReplaying = false
	table.clear(activeGhosts)
	if replayFolder and replayFolder.Parent then
		replayFolder:Destroy()
	end
	replayFolder = nil
end

function TimeLoop.playAllReplays()
	TimeLoop.stopReplays()

	-- Combine archived loops with the current in-progress recording so players can test replay anytime
	local toPlay: { { GhostSample } } = {}
	for _, loopSamples in archivedLoops do
		if #loopSamples >= 2 then
			table.insert(toPlay, loopSamples)
		end
	end
	if #currentRecording >= 2 then
		local copy: { GhostSample } = table.clone(currentRecording)
		table.insert(toPlay, copy)
	end

	if #toPlay == 0 then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "LoopReplayGhosts"
	folder.Parent = workspace
	replayFolder = folder

	local maxT = 0.0
	local total = #toPlay
	for i, samples in toPlay do
		local lastT = samples[#samples].t
		if lastT > maxT then
			maxT = lastT
		end
		table.insert(activeGhosts, buildGhostRig(i, total, samples, folder))
	end

	replayTime = 0.0
	replayMaxTime = math.max(maxT, 0.5)
	isReplaying = true
end

function TimeLoop.triggerReset()
	if resetting then
		return
	end
	resetting = true

	archiveCurrentLoop()
	playRewindFlash()

	-- Reset transient loop state while preserving unlockedItems
	loopNumber += 1
	remaining = duration
	TimeScale.setSlowTime(false)

	if teleportHandler then
		teleportHandler(Config.Spawns.Quarter, Config.SpawnFacing.Quarter)
	else
		local root = getCharacterRoot()
		if root then
			root.CFrame = CFrame.lookAt(Config.Spawns.Quarter, Vector3.new(Config.SpawnFacing.Quarter.X, Config.Spawns.Quarter.Y, Config.SpawnFacing.Quarter.Z))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end

	loopResetEvent:Fire(loopNumber)

	task.delay(0.35, function()
		resetting = false
	end)
end

function TimeLoop.setDifficulty(diff: Difficulty)
	difficulty = diff
	duration = getDurationFor(diff)
	remaining = math.min(remaining, duration)
end

function TimeLoop.unlockItem(itemId: string)
	unlockedItems[itemId] = true
end

function TimeLoop.hasUnlockedItem(itemId: string): boolean
	return unlockedItems[itemId] == true
end

function TimeLoop.getUnlockedItems(): { string }
	local list: { string } = {}
	for id, has in unlockedItems do
		if has then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

function TimeLoop.getRecordedLoopCount(): number
	return #archivedLoops + (if #currentRecording >= 2 then 1 else 0)
end

function TimeLoop.isReplaying(): boolean
	return isReplaying
end

function TimeLoop.formatTime(seconds: number): string
	local clamped = math.max(0, math.ceil(seconds))
	local mins = math.floor(clamped / 60)
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

function TimeLoop.getState(): LoopState
	local ts = TimeScale.get()
	return {
		remaining = remaining,
		duration = duration,
		difficulty = difficulty,
		loopNumber = loopNumber,
		inSafeCrack = ts.inSafeCrack,
		slowTimeActive = ts.slowTimeActive,
		isReplaying = isReplaying,
		recordedLoopCount = TimeLoop.getRecordedLoopCount(),
	}
end

function TimeLoop.start(onTeleport: ((Vector3, Vector3?) -> ())?)
	if onTeleport then
		teleportHandler = onTeleport
	end
	if started then
		return
	end
	started = true

	duration = getDurationFor(difficulty)
	remaining = duration

	-- Ensure initial lighting shift matches TimeScale
	applyVisualShift(TimeScale.get())
	table.insert(
		connections,
		TimeScale.onChanged.Event:Connect(function(snapshot: TimeScale.TimeState)
			applyVisualShift(snapshot)
		end)
	)

	-- Support both "SafeCrack" (requested tag) and "SafeCrackZone" (spec tag)
	hookSafeCrackTag("SafeCrack")
	hookSafeCrackTag("SafeCrackZone")

	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(realDt: number)
			local dt = math.min(realDt, 0.1)
			local root = getCharacterRoot()

			-- Safe Crack detection (volume containment)
			if root then
				local inside = isPointInsideSafeCrack(root.Position)
				if inside ~= inSafeCrackVolume then
					inSafeCrackVolume = inside
					TimeScale.setSafeCrack(inside)
				end
			elseif inSafeCrackVolume then
				inSafeCrackVolume = false
				TimeScale.setSafeCrack(false)
			end

			local ts = TimeScale.get()
			-- Loop timer uses loopScale: ticks at 1.0x during Slow-Time, freezes at 0.0x in Safe Cracks
			local loopDt = dt * ts.loopScale
			if loopDt > 0 and not resetting then
				remaining = math.max(0, remaining - loopDt)
				elapsedInLoop += loopDt

				-- Record player CFrame at 12 Hz
				if root then
					sampleAccum += dt
					if sampleAccum >= sampleInterval then
						sampleAccum %= sampleInterval
						table.insert(currentRecording, {
							t = elapsedInLoop,
							cf = root.CFrame,
						})
					end
				end

				if remaining <= 0 then
					TimeLoop.triggerReset()
				end
			end

			-- Step simultaneous ghost replays
			if isReplaying then
				replayTime += dt
				for _, rig in activeGhosts do
					updateGhostAtTime(rig, replayTime)
				end
				if replayTime >= replayMaxTime + 1.5 then
					replayTime = 0.0
				end
			end
		end)
	)
end

return TimeLoop
