--!strict
-- 1920s Victorian brass-and-parchment HUD for 6gen2.
-- Integrates Icons.new(weaponId, ...) weapon silhouettes, F.E.A.R. health/medkits, Left-Hand Device status,
-- pocket-watch Loop Timer, reticle crosshair with spread/shield cutout, Warp Bar, empty Quest Log panel,
-- Enemies ON/OFF toggle, Replay Ghosts trigger, Cursor Lock toggle, and Mobile Touch controls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TimeScale = require(Shared:WaitForChild("TimeScale"))

local PlayerFolder = script.Parent
local TimeLoop = require(PlayerFolder:WaitForChild("TimeLoop"))
local ParkourController = require(PlayerFolder:WaitForChild("ParkourController"))

local Icons: any = nil
do
	local combatFolder = PlayerFolder.Parent:FindFirstChild("Combat")
	local iconsModule = combatFolder and combatFolder:FindFirstChild("Icons")
	if iconsModule then
		local ok, mod = pcall(require, iconsModule)
		if ok then
			Icons = mod
		end
	end
end

export type HudCallbacks = {
	onWarp: ((spawnKey: string, pos: Vector3, lookAt: Vector3?) -> ())?,
	onEnemiesToggle: ((enabled: boolean) -> ())?,
	onFire: ((pressed: boolean) -> ())?,
	onDevice: ((pressed: boolean) -> ())?,
	onReload: (() -> ())?,
	onCycleWeapon: (() -> ())?,
	onCycleDevice: (() -> ())?,
	onHeal: (() -> ())?,
	onJump: ((pressed: boolean) -> ())?,
}

local Hud = {}

local Palette = Config.Palette
local localPlayer = Players.LocalPlayer

local started = false
local callbacks: HudCallbacks = {}

-- Dynamic HUD state
local currentWeaponId = ""
local enemiesEnabled = Config.EnemiesEnabled
local questOpen = false
local touchOverride: boolean? = nil
local currentSpreadDeg = 0.0
local shieldCutoutActive = false

-- UI references
local screenGui: ScreenGui? = nil
local timerLabel: TextLabel? = nil
local timerWatchFrame: Frame? = nil
local timerStroke: UIStroke? = nil
local statusPillLabel: TextLabel? = nil
local statusPillFrame: Frame? = nil

local weaponIconHolder: Frame? = nil
local weaponNameLabel: TextLabel? = nil
local ammoLabel: TextLabel? = nil
local reloadBarBg: Frame? = nil
local reloadBarFill: Frame? = nil
local bipodBadge: TextLabel? = nil

local hpValueLabel: TextLabel? = nil
local hpBarFill: Frame? = nil
local medkitLabel: TextLabel? = nil
local deviceNameLabel: TextLabel? = nil
local deviceStateLabel: TextLabel? = nil
local deviceBarFill: Frame? = nil

local enemiesBtn: TextButton? = nil
local replayBtn: TextButton? = nil
local cursorBtn: TextButton? = nil
local touchToggleBtn: TextButton? = nil
local questPanel: Frame? = nil
local touchFrame: Frame? = nil

local reticleTop: Frame? = nil
local reticleBottom: Frame? = nil
local reticleLeft: Frame? = nil
local reticleRight: Frame? = nil
local shieldNotchFrame: Frame? = nil

local connections: { RBXScriptConnection } = {}

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0.15
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makePanel(name: string, parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.AnchorPoint = anchor
	f.BackgroundColor3 = Palette.PanelDark
	f.BackgroundTransparency = 0.22
	f.BorderSizePixel = 0
	f.Parent = parent
	addCorner(f, 4)
	addStroke(f, Palette.Brass, 1.4, 0.18)
	return f
end

local function makeLabel(
	name: string,
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	font: Enum.Font,
	textSize: number,
	color: Color3,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.Font = font
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Parent = parent
	return lbl
end

local function makeButton(name: string, parent: Instance, text: string, size: UDim2, pos: UDim2?): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	if pos then
		btn.Position = pos
	end
	btn.BackgroundColor3 = Palette.PanelMid
	btn.BackgroundTransparency = 0.18
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Text = text
	btn.Font = Enum.Font.Antique
	btn.TextSize = 14
	btn.TextColor3 = Palette.Parchment
	btn.Parent = parent
	addCorner(btn, 4)
	addStroke(btn, Palette.BrassDim, 1.2, 0.15)
	return btn
end

local function isPreferredTouch(): boolean
	local ok, preferred = pcall(function()
		return (UserInputService :: any).PreferredInput
	end)
	if ok and preferred ~= nil then
		return preferred == (Enum :: any).PreferredInput.Touch
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function refreshTouchVisibility()
	if not touchFrame then
		return
	end
	local show = if touchOverride ~= nil then touchOverride else isPreferredTouch()
	touchFrame.Visible = show
	if touchToggleBtn then
		touchToggleBtn.Text = if show then "Touch UI: ON" else "Touch UI: OFF"
		touchToggleBtn.TextColor3 = if show then Palette.BrassBright else Palette.ParchmentDim
	end
end

local function refreshEnemiesButton()
	if not enemiesBtn then
		return
	end
	enemiesBtn.Text = if enemiesEnabled then "Enemies: ON" else "Enemies: OFF"
	enemiesBtn.TextColor3 = if enemiesEnabled then Palette.Crimson else Palette.ParchmentDim
	local stroke = enemiesBtn:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if enemiesEnabled then Palette.Crimson else Palette.BrassDim
	end
end

local function refreshCursorButton()
	if not cursorBtn then
		return
	end
	local unlocked = ParkourController.isCursorUnlocked()
	cursorBtn.Text = if unlocked then "Cursor: FREE [M]" else "Cursor: LOCK [M]"
	cursorBtn.TextColor3 = if unlocked then Palette.BrassBright else Palette.ParchmentDim
end

local function handleWarp(spawnKey: string)
	local pos = (Config.Spawns :: any)[spawnKey] :: Vector3?
	local lookAt = (Config.SpawnFacing :: any)[spawnKey] :: Vector3?
	if not pos then
		return
	end
	if callbacks.onWarp then
		callbacks.onWarp(spawnKey, pos, lookAt)
	else
		ParkourController.teleport(pos, lookAt)
	end
end

local function buildHud(playerGui: PlayerGui)
	local existing = playerGui:FindFirstChild("SixGen2Hud")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SixGen2Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui
	screenGui = gui

	-- =========================================================
	-- TOP-CENTER: Pocket-watch Loop Timer + Status Pill
	-- =========================================================
	local watch = makePanel("PocketWatch", gui, UDim2.fromOffset(172, 54), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0))
	watch.BackgroundTransparency = 0.14
	timerWatchFrame = watch
	timerStroke = watch:FindFirstChildOfClass("UIStroke")

	local crown = Instance.new("Frame")
	crown.Name = "WatchCrown"
	crown.Size = UDim2.fromOffset(22, 6)
	crown.Position = UDim2.new(0.5, 0, 0, -5)
	crown.AnchorPoint = Vector2.new(0.5, 0)
	crown.BackgroundColor3 = Palette.Brass
	crown.BorderSizePixel = 0
	crown.Parent = watch
	addCorner(crown, 2)

	timerLabel = makeLabel(
		"LoopTimer",
		watch,
		"05:00",
		UDim2.new(1, -12, 1, -6),
		UDim2.fromOffset(6, 3),
		Enum.Font.Garamond,
		34,
		Palette.Parchment,
		Enum.TextXAlignment.Center
	)

	local pill = makePanel("TimeStatusPill", gui, UDim2.fromOffset(196, 22), UDim2.new(0.5, 0, 0, 74), Vector2.new(0.5, 0))
	pill.BackgroundTransparency = 0.28
	statusPillFrame = pill
	statusPillLabel = makeLabel(
		"StatusText",
		pill,
		"LOOP #1  ·  DUSK",
		UDim2.fromScale(1, 1),
		UDim2.new(),
		Enum.Font.Antique,
		13,
		Palette.BrassBright,
		Enum.TextXAlignment.Center
	)

	-- =========================================================
	-- CENTER: Dynamic Reticle Crosshair & Shield Cutout Notch
	-- =========================================================
	local reticle = Instance.new("Frame")
	reticle.Name = "Reticle"
	reticle.Size = UDim2.fromOffset(2, 2)
	reticle.Position = UDim2.fromScale(0.5, 0.5)
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.BackgroundColor3 = Palette.BrassBright
	reticle.BackgroundTransparency = 0.2
	reticle.BorderSizePixel = 0
	reticle.Parent = gui

	local function makeTick(name: string, size: UDim2): Frame
		local t = Instance.new("Frame")
		t.Name = name
		t.Size = size
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.BackgroundColor3 = Palette.Parchment
		t.BackgroundTransparency = 0.12
		t.BorderSizePixel = 0
		t.Parent = reticle
		local s = Instance.new("UIStroke")
		s.Color = Palette.Ink
		s.Thickness = 0.8
		s.Transparency = 0.35
		s.Parent = t
		return t
	end

	reticleTop = makeTick("Top", UDim2.fromOffset(2, 8))
	reticleBottom = makeTick("Bottom", UDim2.fromOffset(2, 8))
	reticleLeft = makeTick("Left", UDim2.fromOffset(8, 2))
	reticleRight = makeTick("Right", UDim2.fromOffset(8, 2))

	local notch = Instance.new("Frame")
	notch.Name = "ShieldCutout"
	notch.Size = UDim2.fromOffset(38, 38)
	notch.Position = UDim2.fromScale(0.5, 0.5)
	notch.AnchorPoint = Vector2.new(0.5, 0.5)
	notch.BackgroundTransparency = 1
	notch.Visible = false
	notch.Parent = reticle
	addCorner(notch, 4)
	addStroke(notch, Palette.BrassBright, 1.5, 0.25)
	shieldNotchFrame = notch

	-- =========================================================
	-- TOP-LEFT: Compact Warp Bar & Utility Controls
	-- =========================================================
	local topLeft = Instance.new("Frame")
	topLeft.Name = "TopLeftBar"
	topLeft.Size = UDim2.fromOffset(560, 72)
	topLeft.Position = UDim2.fromOffset(14, 14)
	topLeft.BackgroundTransparency = 1
	topLeft.Parent = gui

	local warpRow = Instance.new("Frame")
	warpRow.Name = "WarpRow"
	warpRow.Size = UDim2.new(1, 0, 0, 28)
	warpRow.BackgroundTransparency = 1
	warpRow.Parent = topLeft

	local warpLayout = Instance.new("UIListLayout")
	warpLayout.FillDirection = Enum.FillDirection.Horizontal
	warpLayout.Padding = UDim.new(0, 5)
	warpLayout.SortOrder = Enum.SortOrder.LayoutOrder
	warpLayout.Parent = warpRow

	local warps = {
		{ key = "Quarter", label = "Quarter" },
		{ key = "Lab1_Optics", label = "Lab 1 Optics" },
		{ key = "Lab2_Chemistry", label = "Lab 2 Chem" },
		{ key = "Lab3_Parkour", label = "Lab 3 Parkour" },
		{ key = "Lab4_Water", label = "Lab 4 Water" },
		{ key = "Lab5_Museum", label = "Lab 5 Museum" },
	}
	for i, w in warps do
		local b = makeButton("Warp_" .. w.key, warpRow, w.label, UDim2.fromOffset(if i == 1 then 66 else 88, 26))
		b.TextSize = 13
		b.LayoutOrder = i
		b.Activated:Connect(function()
			handleWarp(w.key)
		end)
	end

	local utilRow = Instance.new("Frame")
	utilRow.Name = "UtilRow"
	utilRow.Size = UDim2.new(1, 0, 0, 28)
	utilRow.Position = UDim2.fromOffset(0, 32)
	utilRow.BackgroundTransparency = 1
	utilRow.Parent = topLeft

	local utilLayout = Instance.new("UIListLayout")
	utilLayout.FillDirection = Enum.FillDirection.Horizontal
	utilLayout.Padding = UDim.new(0, 6)
	utilLayout.SortOrder = Enum.SortOrder.LayoutOrder
	utilLayout.Parent = utilRow

	local questBtn = makeButton("QuestLogBtn", utilRow, "Quest Log [J]", UDim2.fromOffset(96, 26))
	questBtn.LayoutOrder = 1
	questBtn.Activated:Connect(function()
		Hud.toggleQuestLog()
	end)

	local eBtn = makeButton("EnemiesToggleBtn", utilRow, "Enemies: OFF", UDim2.fromOffset(96, 26))
	eBtn.LayoutOrder = 2
	enemiesBtn = eBtn
	refreshEnemiesButton()
	eBtn.Activated:Connect(function()
		enemiesEnabled = not enemiesEnabled
		pcall(function()
			workspace:SetAttribute("EnemiesEnabled", enemiesEnabled)
		end)
		refreshEnemiesButton()
		if callbacks.onEnemiesToggle then
			callbacks.onEnemiesToggle(enemiesEnabled)
		end
	end)

	local rBtn = makeButton("ReplayGhostsBtn", utilRow, "Replay Ghosts", UDim2.fromOffset(112, 26))
	rBtn.LayoutOrder = 3
	replayBtn = rBtn
	rBtn.Activated:Connect(function()
		if TimeLoop.isReplaying() then
			TimeLoop.stopReplays()
		else
			TimeLoop.playAllReplays()
		end
	end)

	local cBtn = makeButton("CursorBtn", utilRow, "Cursor: LOCK [M]", UDim2.fromOffset(112, 26))
	cBtn.LayoutOrder = 4
	cursorBtn = cBtn
	refreshCursorButton()
	cBtn.Activated:Connect(function()
		ParkourController.toggleCursorLock()
	end)

	local tBtn = makeButton("TouchToggleBtn", utilRow, "Touch UI: OFF", UDim2.fromOffset(96, 26))
	tBtn.LayoutOrder = 5
	touchToggleBtn = tBtn
	tBtn.Activated:Connect(function()
		local current = if touchOverride ~= nil then touchOverride else isPreferredTouch()
		touchOverride = not current
		refreshTouchVisibility()
	end)

	-- =========================================================
	-- EMPTY QUEST LOG PANEL (parchment & brass, toggled via J / button)
	-- =========================================================
	local qp = makePanel("QuestLogPanel", gui, UDim2.fromOffset(380, 290), UDim2.fromOffset(14, 88), Vector2.new(0, 0))
	qp.BackgroundColor3 = Color3.fromRGB(232, 218, 186)
	qp.BackgroundTransparency = 0.06
	qp.Visible = false
	questPanel = qp
	addStroke(qp, Palette.BrassDim, 2.2, 0.05)

	makeLabel(
		"QuestTitle",
		qp,
		"INVESTIGATION LEDGER",
		UDim2.new(1, -56, 0, 34),
		UDim2.fromOffset(16, 10),
		Enum.Font.Garamond,
		22,
		Palette.Ink,
		Enum.TextXAlignment.Left
	)

	local closeBtn = makeButton("CloseQuestBtn", qp, "X", UDim2.fromOffset(26, 26), UDim2.new(1, -38, 0, 12))
	closeBtn.BackgroundColor3 = Palette.Ink
	closeBtn.TextColor3 = Palette.Parchment
	closeBtn.Activated:Connect(function()
		Hud.toggleQuestLog(false)
	end)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, -32, 0, 1)
	divider.Position = UDim2.fromOffset(16, 48)
	divider.BackgroundColor3 = Palette.BrassDim
	divider.BorderSizePixel = 0
	divider.Parent = qp

	makeLabel(
		"EmptyQuestHint",
		qp,
		"Active Entries: None\n\nNo leads or clues recorded yet.\nExplore St. Laurent Lock Quarter or test the Royal Exhibition Pavilion Labs.",
		UDim2.new(1, -36, 1, -74),
		UDim2.fromOffset(18, 60),
		Enum.Font.Antique,
		15,
		Color3.fromRGB(76, 62, 48),
		Enum.TextXAlignment.Left
	).TextWrapped = true

	-- =========================================================
	-- BOTTOM-LEFT: F.E.A.R. Health + Medkits + Left-Hand Device + Hint
	-- =========================================================
	local bl = makePanel("BottomLeftHud", gui, UDim2.fromOffset(330, 102), UDim2.new(0, 14, 1, -14), Vector2.new(0, 1))

	hpValueLabel = makeLabel(
		"HPValue",
		bl,
		"HP 100",
		UDim2.fromOffset(90, 22),
		UDim2.fromOffset(12, 8),
		Enum.Font.Garamond,
		20,
		Palette.Parchment,
		Enum.TextXAlignment.Left
	)

	medkitLabel = makeLabel(
		"Medkits",
		bl,
		"[H] MEDKIT ×3",
		UDim2.fromOffset(150, 22),
		UDim2.new(1, -162, 0, 8),
		Enum.Font.Antique,
		14,
		Palette.BrassBright,
		Enum.TextXAlignment.Right
	)

	local hpTrack = Instance.new("Frame")
	hpTrack.Name = "HealthTrack"
	hpTrack.Size = UDim2.new(1, -24, 0, 12)
	hpTrack.Position = UDim2.fromOffset(12, 32)
	hpTrack.BackgroundColor3 = Color3.fromRGB(20, 16, 22)
	hpTrack.BorderSizePixel = 0
	hpTrack.Parent = bl
	addCorner(hpTrack, 2)
	addStroke(hpTrack, Palette.BrassDim, 1, 0.3)

	local hpFill = Instance.new("Frame")
	hpFill.Name = "HealthFill"
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Palette.Crimson
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpTrack
	addCorner(hpFill, 2)
	hpBarFill = hpFill

	local devRow = Instance.new("Frame")
	devRow.Name = "DeviceRow"
	devRow.Size = UDim2.new(1, -24, 0, 28)
	devRow.Position = UDim2.fromOffset(12, 50)
	devRow.BackgroundColor3 = Palette.PanelMid
	devRow.BackgroundTransparency = 0.25
	devRow.BorderSizePixel = 0
	devRow.Parent = bl
	addCorner(devRow, 3)
	addStroke(devRow, Palette.BrassDim, 1, 0.35)

	deviceNameLabel = makeLabel(
		"DeviceName",
		devRow,
		"RMB · CHRONO-CRYSTAL",
		UDim2.new(0.68, -8, 1, -4),
		UDim2.fromOffset(8, 0),
		Enum.Font.Antique,
		13,
		Palette.Parchment,
		Enum.TextXAlignment.Left
	)

	deviceStateLabel = makeLabel(
		"DeviceState",
		devRow,
		"READY",
		UDim2.new(0.32, -8, 1, -4),
		UDim2.new(0.68, 0, 0, 0),
		Enum.Font.Antique,
		12,
		Palette.Teal,
		Enum.TextXAlignment.Right
	)

	local devChargeBg = Instance.new("Frame")
	devChargeBg.Size = UDim2.new(1, 0, 0, 3)
	devChargeBg.Position = UDim2.new(0, 0, 1, -3)
	devChargeBg.BackgroundColor3 = Palette.Ink
	devChargeBg.BorderSizePixel = 0
	devChargeBg.Parent = devRow

	local devCharge = Instance.new("Frame")
	devCharge.Size = UDim2.fromScale(1, 1)
	devCharge.BackgroundColor3 = Palette.BrassBright
	devCharge.BorderSizePixel = 0
	devCharge.Parent = devChargeBg
	deviceBarFill = devCharge

	local hintLabel = makeLabel(
		"ControlHint",
		bl,
		"WASD Move · Shift Sprint · Space Mantle/Kick · M Cursor · J Quest",
		UDim2.new(1, -20, 0, 16),
		UDim2.fromOffset(10, 82),
		Enum.Font.Antique,
		11,
		Palette.ParchmentDim,
		Enum.TextXAlignment.Left
	)
	hintLabel.TextTruncate = Enum.TextTruncate.AtEnd

	-- =========================================================
	-- BOTTOM-RIGHT: Weapon Silhouette (Icons.new) + Name + Ammo + Reload + Bipod
	-- =========================================================
	local br = makePanel("BottomRightHud", gui, UDim2.fromOffset(296, 114), UDim2.new(1, -14, 1, -14), Vector2.new(1, 1))

	local iconBox = Instance.new("Frame")
	iconBox.Name = "WeaponIconHolder"
	iconBox.Size = UDim2.fromOffset(180, 62)
	iconBox.Position = UDim2.fromOffset(10, 8)
	iconBox.BackgroundTransparency = 1
	iconBox.Parent = br
	weaponIconHolder = iconBox

	ammoLabel = makeLabel(
		"AmmoLabel",
		br,
		"10 / 60",
		UDim2.fromOffset(96, 36),
		UDim2.new(1, -106, 0, 22),
		Enum.Font.Garamond,
		26,
		Palette.Parchment,
		Enum.TextXAlignment.Right
	)

	bipodBadge = makeLabel(
		"BipodBadge",
		br,
		"BIPOD MOUNTED",
		UDim2.fromOffset(118, 18),
		UDim2.new(1, -128, 0, 4),
		Enum.Font.Antique,
		11,
		Palette.BrassBright,
		Enum.TextXAlignment.Right
	)
	bipodBadge.Visible = false

	weaponNameLabel = makeLabel(
		"WeaponName",
		br,
		"MAUSER C96",
		UDim2.new(1, -22, 0, 20),
		UDim2.fromOffset(12, 72),
		Enum.Font.Antique,
		15,
		Palette.BrassBright,
		Enum.TextXAlignment.Left
	)

	local rTrack = Instance.new("Frame")
	rTrack.Name = "ReloadTrack"
	rTrack.Size = UDim2.new(1, -24, 0, 6)
	rTrack.Position = UDim2.fromOffset(12, 97)
	rTrack.BackgroundColor3 = Color3.fromRGB(20, 16, 22)
	rTrack.BorderSizePixel = 0
	rTrack.Visible = false
	rTrack.Parent = br
	addCorner(rTrack, 2)
	reloadBarBg = rTrack

	local rFill = Instance.new("Frame")
	rFill.Name = "ReloadFill"
	rFill.Size = UDim2.fromScale(0, 1)
	rFill.BackgroundColor3 = Palette.BrassBright
	rFill.BorderSizePixel = 0
	rFill.Parent = rTrack
	addCorner(rFill, 2)
	reloadBarFill = rFill

	-- =========================================================
	-- MOBILE TOUCH CONTROLS (shown when PreferredInput == Touch or Touch UI toggled)
	-- =========================================================
	local tf = Instance.new("Frame")
	tf.Name = "TouchControls"
	tf.Size = UDim2.fromScale(1, 1)
	tf.BackgroundTransparency = 1
	tf.Visible = false
	tf.Parent = gui
	touchFrame = tf

	local function makeTouchBtn(name: string, label: string, size: number, pos: UDim2): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.fromOffset(size, size)
		b.Position = pos
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BackgroundColor3 = Palette.PanelDark
		b.BackgroundTransparency = 0.28
		b.Text = label
		b.Font = Enum.Font.Antique
		b.TextSize = 14
		b.TextColor3 = Palette.Parchment
		b.BorderSizePixel = 0
		b.Parent = tf
		addCorner(b, math.floor(size * 0.5))
		addStroke(b, Palette.Brass, 1.8, 0.15)
		return b
	end

	local fireBtn = makeTouchBtn("TouchFire", "FIRE", 78, UDim2.new(1, -68, 1, -206))
	fireBtn.MouseButton1Down:Connect(function()
		if callbacks.onFire then
			callbacks.onFire(true)
		end
	end)
	fireBtn.MouseButton1Up:Connect(function()
		if callbacks.onFire then
			callbacks.onFire(false)
		end
	end)

	local devBtn = makeTouchBtn("TouchDevice", "DEV", 64, UDim2.new(1, -158, 1, -190))
	devBtn.MouseButton1Down:Connect(function()
		if callbacks.onDevice then
			callbacks.onDevice(true)
		end
	end)
	devBtn.MouseButton1Up:Connect(function()
		if callbacks.onDevice then
			callbacks.onDevice(false)
		end
	end)

	local jumpBtn = makeTouchBtn("TouchJump", "JUMP", 68, UDim2.new(1, -68, 1, -298))
	jumpBtn.MouseButton1Down:Connect(function()
		ParkourController.setTouchJumpHeld(true)
		if callbacks.onJump then
			callbacks.onJump(true)
		end
	end)
	jumpBtn.MouseButton1Up:Connect(function()
		ParkourController.setTouchJumpHeld(false)
		if callbacks.onJump then
			callbacks.onJump(false)
		end
	end)

	local reloadBtn = makeTouchBtn("TouchReload", "RELOAD", 56, UDim2.new(1, -152, 1, -274))
	reloadBtn.TextSize = 11
	reloadBtn.Activated:Connect(function()
		if callbacks.onReload then
			callbacks.onReload()
		end
	end)

	local wepCycleBtn = makeTouchBtn("TouchCycleWep", "WEP ↻", 56, UDim2.new(1, -228, 1, -182))
	wepCycleBtn.TextSize = 12
	wepCycleBtn.Activated:Connect(function()
		if callbacks.onCycleWeapon then
			callbacks.onCycleWeapon()
		end
	end)

	local devCycleBtn = makeTouchBtn("TouchCycleDev", "DEV ↻", 56, UDim2.new(1, -228, 1, -250))
	devCycleBtn.TextSize = 12
	devCycleBtn.Activated:Connect(function()
		if callbacks.onCycleDevice then
			callbacks.onCycleDevice()
		end
	end)

	local healBtn = makeTouchBtn("TouchHeal", "HEAL", 52, UDim2.new(0, 56, 1, -152))
	healBtn.TextSize = 12
	healBtn.Activated:Connect(function()
		if callbacks.onHeal then
			callbacks.onHeal()
		end
	end)

	refreshTouchVisibility()
	Hud.setWeapon("mauser", "Mauser C96", 10, 60, false, 0)
end

local function updateReticleSpread()
	local gap = math.clamp(7 + currentSpreadDeg * 3.8, 7, 36)
	if reticleTop then
		reticleTop.Position = UDim2.fromOffset(1, 1 - gap)
	end
	if reticleBottom then
		reticleBottom.Position = UDim2.fromOffset(1, 1 + gap)
	end
	if reticleLeft then
		reticleLeft.Position = UDim2.fromOffset(1 - gap, 1)
	end
	if reticleRight then
		reticleRight.Position = UDim2.fromOffset(1 + gap, 1)
	end
	if shieldNotchFrame then
		shieldNotchFrame.Visible = shieldCutoutActive
	end
end

function Hud.setWeapon(
	weaponId: string,
	weaponName: string,
	mag: number,
	reserve: number,
	isReloading: boolean?,
	reloadProgress: number?
)
	if weaponNameLabel then
		weaponNameLabel.Text = string.upper(weaponName)
	end
	if ammoLabel then
		if weaponId == "knife" then
			ammoLabel.Text = "— / —"
		elseif weaponId == "heliograph" then
			ammoLabel.Text = string.format("%d%%", math.clamp(math.floor(mag), 0, 100))
		else
			ammoLabel.Text = string.format("%d / %d", mag, reserve)
		end
	end
	if reloadBarBg and reloadBarFill then
		local active = isReloading == true
		reloadBarBg.Visible = active
		if active then
			reloadBarFill.Size = UDim2.fromScale(math.clamp(reloadProgress or 0, 0, 1), 1)
		end
	end
	if weaponId ~= currentWeaponId and weaponIconHolder then
		currentWeaponId = weaponId
		weaponIconHolder:ClearAllChildren()
		if Icons and typeof(Icons.new) == "function" then
			local ok, view = pcall(function()
				return Icons.new(weaponId, UDim2.fromOffset(180, 62))
			end)
			if ok and view then
				view.Size = UDim2.fromScale(1, 1)
				view.Parent = weaponIconHolder
			end
		end
	end
end

function Hud.setBipod(mounted: boolean, canMount: boolean?)
	if not bipodBadge then
		return
	end
	if mounted then
		bipodBadge.Visible = true
		bipodBadge.Text = "BIPOD MOUNTED"
		bipodBadge.TextColor3 = Palette.BrassBright
	elseif canMount then
		bipodBadge.Visible = true
		bipodBadge.Text = "[F] MOUNT BIPOD"
		bipodBadge.TextColor3 = Palette.ParchmentDim
	else
		bipodBadge.Visible = false
	end
end

function Hud.setHealth(hp: number, maxHp: number, medkits: number)
	local safeMax = math.max(1, maxHp)
	local frac = math.clamp(hp / safeMax, 0, 1)
	if hpValueLabel then
		hpValueLabel.Text = string.format("HP %d", math.ceil(math.max(0, hp)))
	end
	if hpBarFill then
		hpBarFill.Size = UDim2.fromScale(frac, 1)
		hpBarFill.BackgroundColor3 = if frac < 0.3 then Palette.Crimson else Palette.Crimson:Lerp(Palette.Amber, frac * 0.45)
	end
	if medkitLabel then
		medkitLabel.Text = string.format("[H] MEDKIT ×%d", math.max(0, medkits))
	end
end

function Hud.setDevice(deviceName: string, stateText: string?, chargeFrac: number?)
	if deviceNameLabel then
		deviceNameLabel.Text = "RMB · " .. string.upper(deviceName)
	end
	if deviceStateLabel then
		local txt = string.upper(stateText or "READY")
		deviceStateLabel.Text = txt
		if txt == "LOCKED" or txt == "LOCKED OUT" then
			deviceStateLabel.TextColor3 = Palette.Crimson
		elseif txt == "ACTIVE" then
			deviceStateLabel.TextColor3 = Palette.Gold
		elseif txt == "COOLDOWN" then
			deviceStateLabel.TextColor3 = Palette.Amber
		else
			deviceStateLabel.TextColor3 = Palette.Teal
		end
	end
	if deviceBarFill then
		deviceBarFill.Size = UDim2.fromScale(math.clamp(chargeFrac or 1, 0, 1), 1)
	end
end

function Hud.setSpread(spreadDeg: number)
	currentSpreadDeg = math.max(0, spreadDeg)
	updateReticleSpread()
end

function Hud.setShieldCutout(active: boolean)
	shieldCutoutActive = active == true
	updateReticleSpread()
end

function Hud.setEnemiesEnabled(enabled: boolean)
	enemiesEnabled = enabled == true
	refreshEnemiesButton()
end

function Hud.toggleQuestLog(forceOpen: boolean?)
	if forceOpen ~= nil then
		questOpen = forceOpen
	else
		questOpen = not questOpen
	end
	if questPanel then
		questPanel.Visible = questOpen
	end
end

function Hud.setTouchControlsVisible(visible: boolean)
	touchOverride = visible
	refreshTouchVisibility()
end

function Hud.setCallbacks(cbs: HudCallbacks)
	callbacks = cbs
end

function Hud.start(initialCallbacks: HudCallbacks?)
	if initialCallbacks then
		callbacks = initialCallbacks
	end
	if started then
		return
	end
	started = true

	local playerGui = localPlayer:WaitForChild("PlayerGui", 10) :: PlayerGui?
	if not playerGui then
		return
	end

	-- Mirror initial workspace attribute if already set
	local attr = workspace:GetAttribute("EnemiesEnabled")
	if typeof(attr) == "boolean" then
		enemiesEnabled = attr
	else
		pcall(function()
			workspace:SetAttribute("EnemiesEnabled", enemiesEnabled)
		end)
	end

	buildHud(playerGui)
	updateReticleSpread()

	table.insert(
		connections,
		ParkourController.onCursorChanged.Event:Connect(function()
			refreshCursorButton()
		end)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
				return
			end
			if input.KeyCode == Enum.KeyCode.J then
				Hud.toggleQuestLog()
			end
		end)
	)

	pcall(function()
		table.insert(
			connections,
			UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
				refreshTouchVisibility()
			end)
		)
	end)

	-- Live Pocket-Watch Timer, Status Pill & Replay button updates
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function()
			local loopState = TimeLoop.getState()
			local ts = TimeScale.get()
			local now = os.clock()

			local amberAt = (Config.Loop.AmberWarning :: any)[loopState.difficulty] or 60
			local crimsonAt = (Config.Loop.CrimsonPulse :: any)[loopState.difficulty] or 15

			if timerLabel then
				timerLabel.Text = TimeLoop.formatTime(loopState.remaining)
				if ts.inSafeCrack then
					timerLabel.TextColor3 = Palette.Gold
				elseif loopState.remaining <= crimsonAt then
					local pulse = 0.5 + 0.5 * math.sin(now * 9)
					timerLabel.TextColor3 = Palette.Parchment:Lerp(Palette.Crimson, pulse)
				elseif loopState.remaining <= amberAt then
					timerLabel.TextColor3 = Palette.Amber
				elseif ts.slowTimeActive then
					timerLabel.TextColor3 = Palette.SilverBlue
				else
					timerLabel.TextColor3 = Palette.Parchment
				end
			end

			if timerStroke then
				if ts.inSafeCrack then
					timerStroke.Color = Palette.Gold
				elseif loopState.remaining <= crimsonAt then
					timerStroke.Color = Palette.Crimson
				elseif ts.slowTimeActive then
					timerStroke.Color = Palette.SilverBlue
				else
					timerStroke.Color = Palette.Brass
				end
			end

			if statusPillLabel and statusPillFrame then
				if ts.inSafeCrack then
					statusPillLabel.Text = string.format("SAFE CRACK  ·  FROZEN  ·  #%d", loopState.loopNumber)
					statusPillLabel.TextColor3 = Palette.Gold
				elseif ts.slowTimeActive then
					statusPillLabel.Text = string.format("SLOW-TIME 0.3×  ·  TIMER 1×  ·  #%d", loopState.loopNumber)
					statusPillLabel.TextColor3 = Palette.SilverBlue
				else
					statusPillLabel.Text = string.format("LOOP #%d  ·  %s", loopState.loopNumber, string.upper(loopState.difficulty))
					statusPillLabel.TextColor3 = Palette.BrassBright
				end
			end

			if replayBtn then
				if loopState.isReplaying then
					replayBtn.Text = "Stop Ghosts"
					replayBtn.TextColor3 = Palette.Gold
				else
					replayBtn.Text = if loopState.recordedLoopCount > 0
						then string.format("Replay Ghosts (%d)", loopState.recordedLoopCount)
						else "Replay Ghosts"
					replayBtn.TextColor3 = Palette.Parchment
				end
			end
		end)
	)
end

return Hud
