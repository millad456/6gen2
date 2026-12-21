--!strict
-- Main.server.luau
-- Safe server bootstrap for 6gen2: initializes ChemistryEngine, WaterAndMachinery,
-- EnemyDirector, and WarpEvent inside independent pcall guards so no subsystem
-- can ever crash another.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:FindFirstChild("Shared")
local Config = if Shared and Shared:FindFirstChild("Config")
	then require(Shared:FindFirstChild("Config") :: ModuleScript)
	else { ProjectName = "6gen2", Version = "0.1.0" }

local ServerFolder = script.Parent :: Instance

-- Known safe warp targets aligned with docs/01-world-and-quarter-design.md
local WARP_PRESETS: { [string]: CFrame } = {
	Quarter = CFrame.new(-6, 36, 154),
	Spawn = CFrame.new(-6, 36, 154),
	Belvedere = CFrame.new(-6, 36, 154),
	Rotunda = CFrame.new(520, 104, 50),
	Labs = CFrame.new(520, 104, 50),
	Lab = CFrame.new(520, 104, 50),
	Lab1 = CFrame.new(438, 104, -32),
	Lab2 = CFrame.new(612, 104, -28),
	Lab3 = CFrame.new(443, 104, 144),
	Lab4 = CFrame.new(602, 104, 144),
	Lab5 = CFrame.new(520, 104, 245),
	Vaults = CFrame.new(56, -24, 28),
	Clocktower = CFrame.new(0, 95, -96),
	Lock = CFrame.new(-26, 4, 56),
}

local function resolveWarpCFrame(dest: any): CFrame?
	if typeof(dest) == "CFrame" then
		return dest
	elseif typeof(dest) == "Vector3" then
		return CFrame.new(dest + Vector3.new(0, 4, 0))
	elseif typeof(dest) == "Instance" then
		if dest:IsA("BasePart") then
			return dest.CFrame + Vector3.new(0, 4, 0)
		elseif dest:IsA("Model") then
			return dest:GetPivot() + Vector3.new(0, 4, 0)
		end
	elseif typeof(dest) == "string" then
		-- Check tagged WarpAnchor instances first
		for _, anchor in CollectionService:GetTagged("WarpAnchor") do
			local id = anchor:GetAttribute("WarpId") or anchor:GetAttribute("Id") or anchor.Name
			if typeof(id) == "string" and string.lower(id) == string.lower(dest) then
				if anchor:IsA("BasePart") then
					return anchor.CFrame + Vector3.new(0, 4, 0)
				elseif anchor:IsA("Model") then
					return anchor:GetPivot() + Vector3.new(0, 4, 0)
				end
			end
		end
		-- Preset lookup (case-insensitive)
		local lower = string.lower(dest)
		for name, cf in WARP_PRESETS do
			if string.lower(name) == lower then
				return cf
			end
		end
	end
	return nil
end

local function bootSubsystem(label: string, fn: () -> any): (boolean, any)
	local ok, result = pcall(fn)
	if not ok then
		warn(string.format("[%s] %s failed: %s", Config.ProjectName, label, tostring(result)))
		return false, nil
	end
	return true, result
end

print(string.format("[%s v%s] Booting server subsystems...", Config.ProjectName, Config.Version))

-- 1. ChemistryEngine (also creates ReplicatedStorage.Remotes)
local chemOk, chemModule = bootSubsystem("ChemistryEngine.require", function()
	return require(ServerFolder:WaitForChild("ChemistryEngine") :: ModuleScript)
end)
if chemOk and chemModule then
	bootSubsystem("ChemistryEngine.init", function()
		chemModule.init()
		local st = chemModule.GetStats()
		print(
			string.format(
				"[%s] ChemistryEngine ready (Wood=%d Glass=%d Gunpowder=%d Metal=%d Water=%d Src=%d Rcv=%d Destr=%d)",
				Config.ProjectName,
				st.Wood,
				st.Glass,
				st.Gunpowder,
				st.Metal,
				st.Water,
				st.ElectricSource,
				st.ElectricReceiver,
				st.Destructible
			)
		)
	end)
end

-- 2. WaterAndMachinery (Locks, Sluices, Boats, Cascading Mills, Tram, Clocktower)
local waterOk, waterModule = bootSubsystem("WaterAndMachinery.require", function()
	return require(ServerFolder:WaitForChild("WaterAndMachinery") :: ModuleScript)
end)
if waterOk and waterModule then
	bootSubsystem("WaterAndMachinery.init", function()
		waterModule.init(if chemOk then chemModule else nil)
		local st = waterModule.GetStats()
		print(
			string.format(
				"[%s] WaterAndMachinery ready (Locks=%d Gates=%d Valves=%d Boats=%d Wheels=%d Lifts=%d Platforms=%d Doors=%d Trams=%d Hands=%d)",
				Config.ProjectName,
				st.Locks,
				st.Gates,
				st.Valves,
				st.Boats,
				st.WaterWheels,
				st.MillLifts,
				st.MillPlatforms,
				st.MillDoors,
				st.Trams,
				st.ClockHands
			)
		)
	end)
end

-- 3. EnemyDirector (Disabled by default; toggleable via EnemyToggleEvent)
local enemyOk, enemyModule = bootSubsystem("EnemyDirector.require", function()
	return require(ServerFolder:WaitForChild("EnemyDirector") :: ModuleScript)
end)
if enemyOk and enemyModule then
	bootSubsystem("EnemyDirector.init", function()
		enemyModule.init(if chemOk then chemModule else nil)
		print(string.format("[%s] EnemyDirector ready (EnemiesEnabled=%s)", Config.ProjectName, tostring(Workspace:GetAttribute("EnemiesEnabled"))))
	end)
end

-- 4. Wire WarpEvent safely
if chemOk and chemModule then
	bootSubsystem("WarpEvent", function()
		local remotes = chemModule.EnsureRemotes()
		remotes.WarpEvent.OnServerEvent:Connect(function(player: Player, destination: any)
			local targetCF = resolveWarpCFrame(destination)
			if not targetCF then
				return
			end
			local char = player.Character
			if not char then
				return
			end
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				char:PivotTo(targetCF)
			end
		end)
	end)
end
