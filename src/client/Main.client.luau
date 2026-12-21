--!strict
-- Main client entry point for 6gen2.
-- Boots ParkourController, TimeLoop, CombatController, LeftHandDevices, Hud, and AtmosphereFx
-- inside independent pcall guards so one subsystem can never crash the rest.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TimeScale = require(Shared:WaitForChild("TimeScale"))

local ClientRoot = script.Parent
local PlayerFolder = ClientRoot:WaitForChild("Player")
local CombatFolder = ClientRoot:WaitForChild("Combat")
local WorldFolder = ClientRoot:FindFirstChild("World")

local ParkourController = require(PlayerFolder:WaitForChild("ParkourController"))
local TimeLoop = require(PlayerFolder:WaitForChild("TimeLoop"))
local Hud = require(PlayerFolder:WaitForChild("Hud"))
local CombatController = require(CombatFolder:WaitForChild("CombatController"))
local LeftHandDevices = require(CombatFolder:WaitForChild("LeftHandDevices"))

local localPlayer = Players.LocalPlayer
local medkits = 3

local function safeCall(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(string.format("[6gen2 Client] %s failed: %s", label, tostring(err)))
	end
end

local function getRemote(name: string): RemoteEvent?
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		return nil
	end
	local r = remotes:FindFirstChild(name)
	if r and r:IsA("RemoteEvent") then
		return r
	end
	return nil
end

-- 1. Parkour & FPS Camera
safeCall("ParkourController.start", function()
	ParkourController.start()
end)

-- 2. Time Loop & Safe Cracks
safeCall("TimeLoop.start", function()
	TimeLoop.start(function(pos: Vector3, lookAt: Vector3?)
		ParkourController.teleport(pos, lookAt)
	end)
end)

-- 3. Combat & Weapons (right hand)
safeCall("CombatController.start", function()
	CombatController.start({
		TimeScale = TimeScale,
		ParkourController = ParkourController,
	})
end)

-- 4. Left-Hand Devices (RMB)
safeCall("LeftHandDevices.start", function()
	LeftHandDevices.start({
		TimeScale = TimeScale,
		ParkourController = ParkourController,
		CombatController = CombatController,
		handlesChronoVisuals = true,
	})
end)

-- 5. Atmosphere FX (stylized autumn leaves + optional 6th-gen rain)
if WorldFolder then
	local atmoMod = WorldFolder:FindFirstChild("AtmosphereFx")
	if atmoMod and atmoMod:IsA("ModuleScript") then
		safeCall("AtmosphereFx.start", function()
			local AtmosphereFx = require(atmoMod) :: any
			if typeof(AtmosphereFx.start) == "function" then
				AtmosphereFx.start({ TimeScale = TimeScale })
			end
		end)
	end
end

-- 6. Healing helper (F.E.A.R. medkits on [H])
local function tryHeal()
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.Health >= hum.MaxHealth or medkits <= 0 then
		return
	end
	medkits -= 1
	hum.Health = math.min(hum.MaxHealth, hum.Health + 45)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.KeyCode == Enum.KeyCode.H then
		tryHeal()
	end
end)

-- 7. Victorian Brass HUD & Touch Callbacks
safeCall("Hud.start", function()
	Hud.start({
		onWarp = function(spawnKey: string, pos: Vector3, lookAt: Vector3?)
			ParkourController.teleport(pos, lookAt)
			local warpRemote = getRemote("WarpEvent")
			if warpRemote then
				warpRemote:FireServer(spawnKey)
			end
		end,
		onEnemiesToggle = function(enabled: boolean)
			local toggleRemote = getRemote("EnemyToggleEvent")
			if toggleRemote then
				toggleRemote:FireServer(enabled)
			end
		end,
		onFire = function(pressed: boolean)
			if pressed then
				safeCall("fireOnce", function()
					CombatController.fireOnce()
				end)
			end
		end,
		onDevice = function(pressed: boolean)
			if pressed then
				safeCall("devicePress", function()
					local state = LeftHandDevices.getState()
					if state and state.activeId == "SlowTime" then
						TimeScale.setSlowTime(not TimeScale.get().slowTimeActive)
					end
				end)
			end
		end,
		onReload = function()
			safeCall("reload", function()
				CombatController.reload()
			end)
		end,
		onCycleWeapon = function()
			safeCall("cycleWeapon", function()
				CombatController.cycleWeapon(1)
			end)
		end,
		onCycleDevice = function()
			safeCall("cycleDevice", function()
				LeftHandDevices.cycleDevice(1)
			end)
		end,
		onHeal = tryHeal,
		onJump = function(pressed: boolean)
			if typeof((ParkourController :: any).setTouchJump) == "function" then
				(ParkourController :: any).setTouchJump(pressed)
			end
		end,
	})
end)

-- 8. Sync HUD every frame from Combat, Devices & Humanoid
RunService.RenderStepped:Connect(function()
	local okC, cState = pcall(CombatController.getState)
	if okC and cState then
		local mag = cState.ammo or cState.mag or 0
		if cState.weaponId == "heliograph" then
			mag = (cState.charge or 1) * 100
		end
		Hud.setWeapon(
			cState.weaponId or "mauser",
			cState.weaponName or "Mauser C96",
			mag,
			cState.reserve or 0,
			cState.isReloading,
			cState.reloadProgress
		)
		Hud.setBipod(cState.bipodMounted == true, cState.canMountBipod == true)
		Hud.setSpread(cState.spreadDeg or 0)
	end

	local okD, dState = pcall(LeftHandDevices.getState)
	if okD and dState then
		local busy = false
		pcall(function()
			busy = CombatController.isLeftHandBusy()
		end)
		local status = if busy then "LOCKED" elseif dState.active then "ACTIVE" else (dState.status or "READY")
		Hud.setDevice(dState.activeName or dState.activeId or "Chrono-Crystal", status, dState.charge or 1)
		Hud.setShieldCutout(dState.holdingShield == true)
	end

	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		Hud.setHealth(hum.Health, hum.MaxHealth, medkits)
	end
end)

print(string.format("[%s v%s] Client initialized", Config.ProjectName, Config.Version))
