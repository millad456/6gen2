--!strict
-- Authoritative tunable configuration for 6gen2.
-- World spawn and Pavilion Lab coordinates match docs/01-world-and-quarter-design.md.

export type Difficulty = "Easy" | "Normal" | "Hard"

local Config = {
	ProjectName = "6gen2",
	Version = "0.2.0",

	-- Prototype feature flags
	EnemiesEnabled = false,
	ShowDebugHUD = true,

	-- Dying Light first-person parkour kinematics (studs / seconds)
	Movement = {
		walk = 14.0,
		sprint = 23.0,
		crouch = 9.0,
		jumpVel = 52.0,
		gravity = 196.2,
		groundAccel = 110.0,
		groundDecel = 95.0,
		airAccel = 28.0,
		maxWalkSlopeDeg = 50.0,
		stepUpHeight = 1.6,
		stepDownSnap = 1.9,
		footOffset = 3.0,
		eyeHeight = 1.6, -- above HumanoidRootPart center (4.6 studs above feet)
		capsuleRadius = 1.35,
		mouseSensitivity = 0.0024,
		coyote = 0.14,
		buffer = 0.14,

		-- Mantling / vaulting
		mantleMinY = 2.2,
		mantleVaultMaxY = 5.2,
		mantleReachH = 4.2,
		mantleMaxY = 9.6,

		-- Wall-running & wall-kick
		wallRunSpeed = 24.0,
		wallRunGravity = 28.0,
		wallRunMaxTime = 1.8,
		wallRunMinSpeed = 16.0,
		wallRunRollDeg = 12.0,
		wallKickAway = 30.0,
		wallKickTangent = 20.0,
		wallKickUp = 46.0,
		wallKickLockout = 0.25,

		-- Climbable Victorian gooseneck lamps
		lampClimbSpeed = 12.0,
		lampSlideSpeed = 15.0,
		lampGrabRadius = 3.4,
		lampOrbitDegPerSec = 185.0,
		lampLeapUp = 42.0,
		lampLeapFwd = 26.0,

		-- Zero fall-damage death; only respawn below world OOB plane
		oobY = -45.0,
	},

	-- Dual-clock multipliers
	TimeScale = {
		slowWorldScale = 0.30,
		slowPlayerScale = 0.62,
		safeCrackWorldScale = 0.0,
		safeCrackLoopScale = 0.0,
		safeCrackPlayerScale = 1.0,
	},

	-- 5-Minute Time Loop durations (seconds)
	Loop = {
		Easy = 470, -- 7:50
		Normal = 300, -- 5:00
		Hard = 270, -- 4:30
		Default = "Normal" :: Difficulty,
		AmberWarning = {
			Easy = 90,
			Normal = 60,
			Hard = 45,
		},
		CrimsonPulse = {
			Easy = 20,
			Normal = 15,
			Hard = 15,
		},
		ReplaySampleHz = 12,
		MaxArchivedLoops = 40,
		DeathResetsLoop = true,
	},

	-- Exact spawn & Royal Exhibition Pavilion warp positions (standing clearance above floor datums)
	-- Quarter: South Customs Belvedere Overlook floor Y=32.0 -> spawn Y=35.0 facing -Z
	-- Pavilion (Hub + Labs 1-5): Crystal Palace floor Y=100.0 -> spawn Y=104.0
	Spawns = {
		Quarter = Vector3.new(-6, 35, 154),
		Hub = Vector3.new(520, 104, 50),
		Lab1_Optics = Vector3.new(438, 104, 2),
		Lab2_Chemistry = Vector3.new(614, 104, 12),
		Lab3_Parkour = Vector3.new(443, 104, 104),
		Lab4_Water = Vector3.new(606, 104, 102),
		Lab5_Museum = Vector3.new(520, 104, 212),
	},

	-- Look-at targets paired with Spawns so warps orient cleanly toward landmarks/stations
	SpawnFacing = {
		Quarter = Vector3.new(0, 42, -20),
		Hub = Vector3.new(520, 104, 20),
		Lab1_Optics = Vector3.new(438, 104, -50),
		Lab2_Chemistry = Vector3.new(614, 104, -40),
		Lab3_Parkour = Vector3.new(443, 108, 150),
		Lab4_Water = Vector3.new(606, 104, 160),
		Lab5_Museum = Vector3.new(520, 104, 260),
	},

	-- 1920s Northern Paint brass & parchment HUD tokens
	Palette = {
		Ink = Color3.fromRGB(26, 20, 38),
		PanelDark = Color3.fromRGB(28, 23, 34),
		PanelMid = Color3.fromRGB(44, 36, 48),
		Brass = Color3.fromRGB(198, 158, 86),
		BrassBright = Color3.fromRGB(238, 204, 126),
		BrassDim = Color3.fromRGB(124, 98, 56),
		Parchment = Color3.fromRGB(238, 226, 198),
		ParchmentDim = Color3.fromRGB(178, 164, 136),
		Crimson = Color3.fromRGB(178, 58, 56),
		Amber = Color3.fromRGB(224, 158, 62),
		Teal = Color3.fromRGB(86, 156, 148),
		SilverBlue = Color3.fromRGB(196, 212, 230),
		Sepia = Color3.fromRGB(176, 144, 104),
		Gold = Color3.fromRGB(255, 214, 92),
	},
}

return Config
