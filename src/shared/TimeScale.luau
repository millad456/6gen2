--!strict
-- Dual-clock TimeScale controller shared between client and server.
-- Safe Cracks freeze both world and loop timer; Slow-Time slows world (0.30x) and player (0.62x)
-- while NEVER slowing the loop timer (1.00x).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent:WaitForChild("Config"))

export type TimeState = {
	slowTimeActive: boolean,
	inSafeCrack: boolean,
	worldScale: number,
	loopScale: number,
	playerScale: number,
}

local TimeScale = {}

local slowTimeActive = false
local inSafeCrack = false

local worldScale = 1.0
local loopScale = 1.0
local playerScale = 1.0

local changedEvent = Instance.new("BindableEvent")
changedEvent.Name = "TimeScaleChanged"
TimeScale.onChanged = changedEvent

local function syncAttributes()
	pcall(function()
		ReplicatedStorage:SetAttribute("WorldTimeScale", worldScale)
		ReplicatedStorage:SetAttribute("LoopTimeScale", loopScale)
		ReplicatedStorage:SetAttribute("PlayerTimeScale", playerScale)
		ReplicatedStorage:SetAttribute("SlowTimeActive", slowTimeActive)
		ReplicatedStorage:SetAttribute("InSafeCrack", inSafeCrack)
	end)
end

local function makeSnapshot(): TimeState
	return {
		slowTimeActive = slowTimeActive,
		inSafeCrack = inSafeCrack,
		worldScale = worldScale,
		loopScale = loopScale,
		playerScale = playerScale,
	}
end

local function recompute()
	local prevWorld = worldScale
	local prevLoop = loopScale
	local prevPlayer = playerScale

	if inSafeCrack then
		-- Safe Crack always overrides Chrono-Crystal Slow-Time
		worldScale = Config.TimeScale.safeCrackWorldScale
		loopScale = Config.TimeScale.safeCrackLoopScale
		playerScale = Config.TimeScale.safeCrackPlayerScale
	elseif slowTimeActive then
		worldScale = Config.TimeScale.slowWorldScale
		loopScale = 1.0
		playerScale = Config.TimeScale.slowPlayerScale
	else
		worldScale = 1.0
		loopScale = 1.0
		playerScale = 1.0
	end

	syncAttributes()

	if prevWorld ~= worldScale or prevLoop ~= loopScale or prevPlayer ~= playerScale then
		changedEvent:Fire(makeSnapshot())
	end
end

function TimeScale.get(): TimeState
	return makeSnapshot()
end

function TimeScale.setSlowTime(active: boolean)
	local nextVal = active == true
	if slowTimeActive == nextVal then
		return
	end
	slowTimeActive = nextVal
	recompute()
end

function TimeScale.setSafeCrack(active: boolean)
	local nextVal = active == true
	if inSafeCrack == nextVal then
		return
	end
	inSafeCrack = nextVal
	recompute()
end

function TimeScale.stepDeltas(realDt: number): (number, number, number)
	return realDt * worldScale, realDt * loopScale, realDt * playerScale
end

-- Initialize attribute state immediately on require
syncAttributes()

return TimeScale
