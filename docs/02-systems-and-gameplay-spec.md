# 6gen2 — Systems & Gameplay Engineering Specification

**Project:** `6gen2` (1920s Victorian Canadian First-Person Parkour Shooter · Puzzle · Metroidvania · 5-Minute Time Loop)  
**Target Platform:** Roblox Studio (PC KBM, Gamepad, Mobile Touch) — Luau `--!strict`, 2026 Platform APIs  
**Status:** Authoritative Design & Implementation Blueprint (v1.0)  
**Workspace Root:** `D:\modding\6gen2` (Rojo `src/shared`, `src/server`, `src/client`)

---

## 0. Architectural Principles & Preserved Asset Boundary

### 0.1 Preserved `6gen` Modules (Read-Only Import Contract)
All gameplay, physics, chemistry, optics, waterworks, loop, AI, audio, input, and HUD systems in this specification are designed **100% fresh**. Only the following **7 legacy modules** from `6gen` are carried over (historical weapon data/models and painting aesthetic):

| Legacy Module | Responsibility | Integration Strategy in `6gen2` |
| :--- | :--- | :--- |
| `Weapons.luau` | Historical weapon stats & metadata | Wrapped by `src/shared/WeaponAdapter.luau`; adds `6gen2`-only fields (move-spread penalty, left-hand lockout flags, optic/bipod hooks, audio recipe keys). |
| `Guns.luau` | Gun runtime firing/handling helpers | Used strictly for model/ballistics lookup; firing authority, spread, recoil, left-hand lockout, and F.E.A.R. juice run inside `WeaponController` / `WeaponService`. |
| `Models.luau` | Procedural 1920s weapon viewmodels | Mounted inside the FPS viewmodel rig & world pickups; verified for muzzle/optic/eject/bipod `Attachment` sockets. |
| `Trace.luau` | Bullet trace geometry/helpers | Reused for visual tracer ribbons alongside `6gen2` hitscan/ballistic validation and Slow-Time scaling. |
| `Reloads.luau` | Reload sequence keyframes/timings | Drives right/left-hand animation curves and emits exact `LeftHandLockStart` / `LeftHandLockEnd` markers. |
| `Icons.luau` | Weapon silhouette icons | Bound directly into the HUD weapon slot, wheel/switcher, and pickup prompts. |
| `Paint.luau` | Victorian Canadian painterly palette/style | Supplies shared material tones, color tokens, HUD parchment/brass palette, and ghost/optics tint harmonisation. |

> **Integration Rule:** Never fork or silently patch legacy tables inside gameplay modules. All exact imported field names must be mapped inside `WeaponAdapter.luau` and `PaintAdapter.luau` once those 7 files are copied into `src/shared/Legacy/`.

### 0.2 Target Module Layout (`default.project.json`)
```text
src/
├── shared/
│   ├── Config.luau                 -- Global feature flags (EnemiesEnabled, DefaultDifficulty, DebugHUD)
│   ├── Types.luau                  -- Shared strict Luau types across all systems
│   ├── TimeScale.luau              -- Dual clock: realDt, loopDt (SafeCrack=0), worldDt (Chrono=0.30, SafeCrack=0)
│   ├── InputSchema.luau            -- InputContext / InputAction / InputBinding definitions
│   ├── ParkourConfig.luau          -- Exact movement, mantle, wall-run, wall-kick, climb constants
│   ├── WeaponAdapter.luau          -- Adapter over Legacy/{Weapons,Guns,Models,Trace,Reloads,Icons}
│   ├── LeftHandConfig.luau         -- Tunables for all 7 RMB devices
│   ├── ChemistryConfig.luau        -- Material tags, fire/water/electricity/gunpowder/glass rules
│   ├── OpticsMath.luau             -- Pure Luau reflection, lens, tint, and diamond-refraction solver
│   ├── LoopConfig.luau             -- Loop timers, persistence manifest, replay compression constants
│   ├── EnemyConfig.luau            -- Role stats, hit zones, bark definitions, AI blackboard constants
│   ├── AudioGraph.luau             -- Procedural Battlefield-1 layered audio graph builders (Audio API)
│   └── Legacy/                     -- Verbatim imports: Weapons, Guns, Models, Trace, Reloads, Icons, Paint
├── server/
│   ├── Main.server.luau
│   ├── TimeLoopService.luau        -- Loop clock, Safe Crack freeze, resets, persistence
│   ├── GhostReplayService.luau     -- Buffer packing, loop archive, simultaneous replay broadcast
│   ├── WeaponService.luau          -- Hit validation, spread sanity, damage, material impacts
│   ├── ChemistryService.luau       -- Fire spread, wet/metal electricity BFS, gunpowder chains, glass shatter
│   ├── OpticsService.luau          -- Authoritative Heliograph ray eval, lens ignition, diamond per-tick damage
│   ├── WaterLockService.luau       -- Deterministic canal lock FSM & sluice gate interlocks
│   ├── MillGraphService.luau       -- Flume → waterwheel → shaft/gear → lift/door DAG solver
│   ├── BoatService.luau            -- Kinematic pontoon buoyancy & passenger carry authority
│   ├── EnemyService.luau           -- Toggleable AI director, squad blackboard, binary stealth, barks
│   ├── PersistenceService.luau     -- Key items, gadgets, braced shortcuts, clues (loop-persistent state)
│   └── LabTeleportService.luau     -- Safe switching between Mechanics Test Lab and Quarter Start
└── client/
    ├── Main.client.luau
    ├── InputController.luau        -- InputActionSystem wiring & PreferredInput observer
    ├── ParkourController.luau      -- Custom FPS kinematics, mantle, wall-run, wall-kick, lamp climb, stairs
    ├── CameraController.luau       -- Mouse/touch/stick look, FOV kicks, wall-run roll, ads telescope zoom
    ├── WeaponController.luau       -- LMB right-hand gunplay, ADS, bipod mount, reloads, lockout state
    ├── LeftHandController.luau     -- RMB dispatcher + all 7 left-hand devices & double-click resolution
    ├── ChronoVisualController.luau -- Monochrome ColorCorrection + ViewportFrame golden-entity mask
    ├── JuiceAudioController.luau   -- Sparks, casings, debris, muzzle light, AudioPlayer/AudioEmitter pools
    ├── OpticsRenderer.luau         -- Beam segments, prism rays, afterglow trails, scorch decal pool
    ├── WaterBoatClient.luau        -- Client-predicted boat response, foam/splash FX, water surface render
    ├── GhostReplayRenderer.luau    -- Pooled translucent ghost rigs & ribbon trails for all-loop replay
    ├── HUDController.luau          -- Victorian brass/parchment HUD, timer, icons, Lab/Quarter pill
    ├── QuestLogStub.luau           -- Empty Quest Log UI wired to future narrative provider interface
    └── MobileControls.luau         -- Dynamic touch layout shown only when PreferredInput == Touch
```

### 0.3 Dual-Clock Time Architecture (`TimeScale.luau`)
Every simulation step derives **three distinct delta times** so Chrono-Crystal Slow-Time and Safe Cracks never desync:

| Clock | Normal Play | Chrono-Crystal Active | Inside Safe Crack | Drives |
| :--- | :---: | :---: | :---: | :--- |
| `realDt` | `1.00 × dt` | `1.00 × dt` | `1.00 × dt` | Camera look, UI transitions, audio listener, input polling, pause menus |
| `loopDt` | `1.00 × dt` | **`1.00 × dt`** *(never slowed!)* | **`0.00 × dt`** *(frozen!)* | Time-loop countdown clock |
| `worldDt` | `1.00 × dt` | **`0.30 × dt`** | **`0.00 × dt`** | Projectiles, enemies, fire spread, gunpowder fuses, rain, water locks, waterwheels, bouncing grenades, optics afterglow, floating dust |
| `playerDt` | `1.00 × dt` | **`0.62 × dt`** *(tunable)* | `1.00 × dt` *(free walk)* | Player locomotion/parkour/weapon cycling during reflex time (`> worldDt` so player feels razor-sharp, never sluggish!) |

> **Design Note:** Multiplying `worldDt` cleanly in Luau avoids mutating engine-wide `workspace.Gravity` or freezing network replication. Physics props affected by Slow-Time (grenades, levitated objects, shells, shards) run on custom sub-stepped kinematic solvers or scaled velocity/damping forces driven by `worldDt`.

---

## 1. Two-Hand Combat & Weapon System

### 1.1 Control Overview & Hand Ownership
- **LMB** — Primary right-hand weapon (fire / slash / emit Heliograph).
- **RMB** — Single-button **Left-hand device** (active device selected via wheel/slot keys `1`–`7` mod or radial device menu; single tap/hold/release/double-click semantics vary per device).
- **Q** — ADS / Telescope Zoom (especially crisp on Ross Mk III Rifle brass scope).
- **E** — Default Pick-Up & Interact (`ProximityPrompt` replacement/wrapper with world reticle dot, priority targeting).
- **R** — Reload active right-hand weapon.
- **F** — Mount / dismount **Lewis Gun bipod** onto nearby `MountCover`-tagged ledge or parapet.

### 1.2 Right-Hand Weapon Roster
Stats below define `6gen2` gameplay envelopes and adapter-layered overrides; exact base damage/fire-rate/magazine numbers derive from `Legacy/Weapons.luau` upon import.

| Weapon | Archetype & Role | Move/Air Spread Penalty | Special Mechanics & Hand Rules |
| :--- | :--- | :---: | :--- |
| **Knife** | Melee / Utility | None | Instant slash + silent backstab bonus on `Undetected` enemies; cuts rope/tether props; shatters `Glass` quietly; never locks left hand. |
| **Mauser C96** | Semi-auto sidearm (10-rd clip) | **None** (accurate run-and-gun) | Ideal companion for **Levitator metal shield** cutout shooting. Crisp reload locks left hand during stripper-clip insertion. |
| **Akimbo Mauser** | Dual semi-auto pistols | **None** (mild rapid-fire bloom) | Alternates R→L fire on LMB for double volley cadence. **Both hands occupied:** left-hand device is **locked out** while Akimbo is drawn (fast swap to single Mauser C96 restores RMB immediately; optional config `AkimboAllowQuickHolster = false`). |
| **MP 18** | Side-mag SMG (32-rd) | **None** (accurate run-and-gun) | Reliable hipfire sweep while sprinting/wall-running. Left hand locks on mag swap. |
| **Thompson Annihilator** | High-ROF .45 Prototype SMG | **None** (climbable vertical kick) | Devastating close-quarters stopping power; heavy brass muzzle jump & shell shower. Left hand locks on mag/drum swap. |
| **Trench Gun** | Pump-action 12-ga shotgun | **None** (fixed tight buckshot pattern) | Supports slam-fire (hold LMB while pumping). **Every pump stroke locks out the left hand** (`~0.42 s`, read from animation marker) in addition to shell reload lockout. |
| **Ross Mk III Rifle** | Canadian straight-pull .303 rifle | **HEAVY** (penalized moving/airborne) | Flagship precision weapon; Q opens **brass telescope** (variable 3.5×/6× zoom, breath-hold steadying via `Shift` while stationary). Standing still + unscoped is **pinpoint**; running or airborne induces wide inaccuracy cone until planted. Reload clip locks left hand. |
| **Lewis Gun** | Pan-mag 47-rd LMG | **HEAVY** (penalized moving/airborne) | High sustained suppression & armor stagger. **F mounts bipod** on `MountCover` surfaces: cuts recoil by `65%`, eliminates spread bloom, and boosts ROF by `+18%`. Left hand locks on pan-mag swap & bipod mount transition. |
| **Heliograph Laser** | Brass directed-energy puzzle/combat beam | **None** (beam tracks center aim) | Integrates directly with Optics Engine (Section 3.2): reflects off mirrors, focuses through convex lenses to ignite wood, tints through stained glass, shatters into multi-ray shotgun fan through Diamond Filter. Uses rechargeable solar-capacitor charge / heat vent. |

### 1.3 Accuracy & Spread Model
Core invariant:
1. **Standing still (`planarSpeed < 1.5 studs/s` and `grounded == true`), unscoped:** **Pinpoint first-shot accuracy** (`baseSpreadDeg = 0.0°` for all non-shotgun ballistic guns; Trench Gun uses its tight fixed pellet cone).
2. **Running, sliding, wall-running, grappling, or airborne:**
   - **All weapons EXCEPT Ross Mk III Rifle and Lewis Gun:** retain full run-and-gun precision (`moveSpreadAddDeg = 0.0°–0.35°` minor feel bloom max, rapid recoil recovery).
   - **Ross Mk III Rifle & Lewis Gun:** suffer deliberate heavy penalty unless standing still (or bipod-mounted for Lewis Gun).

```luau
-- Tunable WeaponAdapter spread overrides
SpreadConfig = {
    StandingThreshold = 1.5,          -- studs/s
    DefaultMoveSpreadAddDeg = 0.0,    -- Pinpoint run-and-gun for C96/Akimbo/MP18/Thompson/Trench/Heliograph
    DefaultAirSpreadAddDeg = 0.25,
    RossMoveSpreadAddDeg = 6.5,       -- Severe moving penalty
    RossAirSpreadAddDeg = 11.0,
    RossScopeBreathSwayScale = 0.15,
    LewisMoveSpreadAddDeg = 7.5,      -- Severe unmounted moving penalty
    LewisAirSpreadAddDeg = 12.0,
    LewisBipodRecoilScale = 0.35,     -- -65% recoil when mounted via F
    LewisBipodSpreadScale = 0.10,     -- Near-laser anchored cone
    LewisBipodRofMultiplier = 1.18,   -- +18% ROF when mounted
    LewisBipodYawLimitDeg = 55,       -- Relative to mount normal
    LewisBipodPitchUpDeg = 35,
    LewisBipodPitchDownDeg = 22,
}
```

### 1.4 Left-Hand Lockout State Machine
Whenever the left hand is physically busy, **RMB input is locked out** (never queued unexpectedly, except an optional `0.10 s` grace buffer only on short pump tails):

- **Lockout Triggers:**
  1. Active weapon reload (`R` through magazine seat/bolt close marker from `Reloads.luau`).
  2. Trench Gun pump cycling (`PumpLockDuration ≈ 0.42 s`).
  3. Akimbo Mauser equipped (`AkimboDualOccupy = true`).
  4. Lewis Gun bipod mounting/dismounting transition (`0.30 s`) and held mounted stance (keeps left hand on tripod grip unless config allows Flare/Flash!).
  5. Active Grapple reel-in? *(Optional rule: allow **one-hand hipfire** while grappling on swing — awesome parkour synergy! — while blocking second RMB device activation until detached.)*
- **Interrupt Rules:** Pressing `R` while **Levitator** is holding a prop immediately **drops/releases gently** the prop first, then starts reload (zero awkward soft-lock). Pressing `RMB` during lockout plays a subtle brass *click-clack* dead-trigger audio cue and pulses the dimmed left-hand HUD icon with a brief padlock glyph.

### 1.5 Single-Button Left-Hand Devices (RMB)

All 7 devices share one unified `LeftHandController` state machine (`Idle`, `Pressed`, `Holding`, `Cooldown`, `LockedOut`).

#### A. Chrono-Crystal (Slow-Time / Reflex)
- **Gameplay:** Toggle reflex time (`RMB` tap toggles ON/OFF). World, projectiles, enemy fire, fire propagation, gunpowder fuses, waterwheels, and rain slow to **`0.30×`**. Player stays crisp at `0.62×` movement / `1.0×` camera look. **NEVER slows the 5-minute Loop Timer** (critical risk-reward rule!).
- **Tunable Constants:**
  - `WorldTimeScale = 0.30`
  - `PlayerTimeScale = 0.62`
  - `MaxEnergy = 100`, `DrainPerSec = 14` (~`7.1 s` continuous), `RegenPerSec = 18` (after `0.75 s` regen delay), `MinActivateEnergy = 12`.
  - `TransitionInSec = 0.14`, `TransitionOutSec = 0.22`.
- **Visual Filter — Stark Monochrome + Golden Key Entities (Accurate Roblox Implementation):**
  - Roblox's `Lighting.ColorCorrectionEffect` applies globally to the entire 3D scene (`Saturation = -1.0`, `Contrast = 0.28`, `Brightness = -0.04`, `TintColor = Color3.fromRGB(220, 228, 238)`). A standard `Highlight` inside `Workspace` is **also desaturated** by `ColorCorrectionEffect`.
  - **True Selective-Color Pipeline (High/Desktop Tier):**
    1. Keep the scene monochrome via `Lighting.ColorCorrectionEffect` (`Saturation = -0.98`, `Contrast = 0.26`).
    2. Maintain a full-screen `ScreenGui` (`IgnoreGuiInset = true`) containing a synchronized **`ViewportFrame`** (`BackgroundTransparency = 1`, `LightColor = warm gold`, `Ambient = rich amber`).
    3. Clone only tagged **`ChronoGoldKey`** entities (Chrono relics, Safe Crack beacons, Heliograph core beams, Explosive Rusher live fuses, incoming sniper tracers, puzzle lenses/prisms, brass keys) into the `ViewportFrame` using low-poly/material-cloned proxies, synced every `RenderStepped` to `workspace.CurrentCamera.CFrame` and `FieldOfView`. Because `ViewportFrame` bypasses `Lighting` post-processing, these entities glow in crisp **molten gold** against the stark black-and-white world!
  - **Mobile / Low-LOD Fallback:** Skip proxy cloning on low-memory devices; keep `Saturation = -0.88` + warm-amber unclipped `BillboardGui` / `SurfaceGui` rim markers (`LightInfluence = 0`) and bright golden additive `ImageLabel` bloom sprites centered on key entities so clarity stays intact at 60 FPS.
- **Audio Filter:** Wire master world bus through `AudioEqualizer` (low-pass feel: `HighGain = -18 dB`, `MidGain = -6 dB`) + `AudioPitchShifter` (`Pitch = 0.52`, tuned for minimal window artifacts) + slowed `AudioPlayer.PlaybackSpeed = 0.38` on looping rain/ambient beds. Deep resonant glass-chime on enter/exit.

#### B. Levitator (Gravity Manipulation)
Single-button RMB disambiguation with **zero misinputs**:
- **Double-Click Detection Window:** `DoubleClickWindow = 0.26 s` (measured from first tap release/press).
- **Action Grammar:**
  1. **Tap (`hold < 0.22 s`, single click):** **Pull** targeted item/prop (`Levitatable` tag: medkit, ammo box, glass lens, prism, metal shield, sawblade, powder keg, wooden crate) magnetically toward player. Small pickups auto-collect on arrival (`< 4.5 studs`); physics props snap cleanly into brief hover or drop if not held.
  2. **Hold (`hold >= 0.22 s`):** **Hold in front** at `HoldDistance = 5.2 studs` (spring-damped position/rotation using critical damping `k = 140, c = 24`; never physics-explodes player capsule!).
     - **Metal Shield Cutout:** When holding a `MetalShield` prop, it aligns slightly **lower-left of crosshair** with a sculpted **crosshair notch/cutout** offset (`localOffset = Vector3.new(-0.95, -0.55, -4.6)`), guaranteeing right-hand pistol/SMG raycasts clear the shield cleanly to hit enemies straight ahead while incoming enemy bullets strike the shield!
     - **Shield Visual Degradation (4 Stages):** Track `Durability / MaxDurability`:
       - `100%–70%`: Pristine brushed steel/brass.
       - `69%–40%`: Dent decals + curled paint edges + sparks on block.
       - `39%–10%`: Buckled cracks, glowing rivet strain, occasional bent holes, metallic groan audio.
       - `0%`: Shatters/buckles into 2–4 debris chunks and drops immediately.
  3. **Release (from Hold):** **Throw forward** at `ThrowSpeed = 62 studs/s`. If throwing a **`Sawblade`** prop, impart axial spin (`45 rad/s`), persistent slicing hitbox along forward velocity, sparks on metal/stone, dismember/heavy-stagger slice damage on enemies, and clean stick-in-wood on glancing `Wood` impacts!
  4. **Double-Click (`2 taps within 0.26 s`):** **High-Impulse Punt / Launch** (`PuntSpeed = 125 studs/s`, radial cone `±12°`, range `20 studs` if firing at world prop without holding). Sends crates, Explosive Rushers' kegs, Juggernauts (stagger), barrels, or grenades rocketing down hallways! Small energy/cooldown (`0.85 s`).
- **Constants:** `PullRange = 36 studs`, `PullConeDeg = 14°`, `MaxHeldMass = 85`, `PuntImpulseRadius = 8 studs`, `PuntCooldown = 0.85 s`, `SawbladeSpinDmg = 75`, `SawbladeLifeBounces = 3`.

#### C. Grapple (Period Brass Winch Hook)
Design target: **slower and shorter than Titanfall 2**, dramatically more physical, fluid, and rewarding than *Thief*'s static rope.
- **Trigger:** `RMB` hold fires brass winch hook toward crosshair-nearest valid `GrapplePoint` (`<= 58 studs`, `snapConeDeg = 11°`). Release (or press `Space`) detaches and converts swing velocity into a satisfying upward/forward launch boost!
- **Physics (Real Pendulum + Winch Reel):**
  - On latch (`ProjectileFlightSpeed = 210 studs/s`, scaled slightly in Slow-Time so player watches the hook soar!), rope anchors to `GrapplePoint` position.
  - Each step computes rope vector `r = playerPos - anchor`, radial velocity `vr = dot(v, rHat)`. Remove outward `vr > 0` component (taut cable tension) and apply centripetal redirection so momentum sweeps smoothly into a **real pendulum arc**.
  - Winch reels rope length in gently (`ReelSpeed = 16 studs/s`, min rope `8 studs`), biased slightly upward (`LiftAssist = 14 studs/s²`) so horizontal swings clear canal railings cleanly.
  - Steering input (`A`/`D`) applies subtle tangential swing pump (`8 studs/s²`).
  - Detach/Jump-cancel gives **momentum oomph**: `ReleaseForwardBoost = 1.12×`, `ReleaseUpBoost = +18 studs/s` (clamped max speed `44 studs/s` — fast & exhilarating, never uncontrollable warp!).
- **Tunable Constants:** `MaxRange = 58 studs`, `MinRange = 10 studs`, `Cooldown = 0.65 s`, `FOVKickDeg = +9°`, `CableSagAmplitude` (rendered taut brass wire `Beam` with spring-oscillating launch sag).
- **Audio:** Pneumatic brass thump → whistling wire pay-out → metallic iron clank on anchor → ratcheting winch click loop during reel → crisp leather snap on release.

#### D. Flare Gun (Signal / Ignition Pistol)
- **Trigger:** `RMB` tap fires a magnesium-phosphor flare (`Speed = 95 studs/s`, mild arc `g = 38 studs/s²`, sticks `1.5 s` or bounces lightly on stone).
- **Chemistry Integration:** Directly ignites `Wood`, oil slicks, `Gunpowder` fuses, and Balloon Drone hot-air envelopes on contact! Weak kinetic impact on `Stone`/`Brick` (`12 dmg`, bright spark splash) and minor direct hit on armored Juggernauts (burns lightly only if exposed).
- **Illumination:** Dynamic flickering crimson-orange `PointLight` (`Range = 42 studs`, soft smoke trail) lasting `10 s` (`worldDt` scaled!).
- **Ammo/Cooldown:** `ReserveMax = 8`, `ReloadCooldown = 1.4 s` (re-arm on pickup or loop reset).

#### E. Flashbulb (Brass Magnesium Camera Flash)
- **Trigger:** `RMB` tap pops a blinding period press-camera bulb (`coneAngle = 70°`, `maxRange = 30 studs`, requires line-of-sight raycast from muzzle to enemy head).
- **Effect:** Immediate bright white screen bloom edge (player-safe: capped opacity `0.38` peak fade in `0.15 s`, never hurts eyes!) + enemy **blind/stun** (`3.5 s` Warden/Rusher, `2.2 s` Juggernaut, `2.0 s` Balloon Drone searchlight disruption) with raised-arm stagger animation and missed wild shots.
- **Tunable Constants:** `Cooldown = 4.5 s`, `ChargesPerRefill = 4` (or cooldown-based rechargeable capacitor), `LOSIgnoreGlass = true` (`Glass` transmits flash!).

#### F. Decoy (Mechanical Lantern-Phonograph)
- **Trigger:** `RMB` tap tosses a brass clockwork lantern-phonograph (`ThrowSpeed = 34 studs/s`, lands upright on floor). Projects a shimmering **sepia holographic silhouette** of the player via rotating shutter lens and plays crackling 1920s ragtime/voice recording through a 3D `AudioEmitter`.
- **AI Interaction:** Emits continuous high-priority noise stimulus; Warden Soldiers and Balloon Drones lock onto Decoy (`ThreatWeight = 2.8×`) while player breaks LOS or flanks. Explosive Rushers sprint toward it if closer than player!
- **Constants:** `Duration = 9.0 s` (`worldDt`), `HP = 60`, `AggroRadius = 55 studs`, `MaxActive = 1`, `Cooldown = 8.0 s`.

#### G. Bouncer Grenade (Slope-Puzzle & Ricochet Ordnance)
- **Trigger:** `RMB` hold shows subtle **dotted brass trajectory arc** (first 2 bounces predicted using `OpticsMath`-style raycast stepping!); release throws high-arc grenade (`LaunchSpeed = 56 studs/s`, `UpBias = +14 studs/s`).
- **Tuned Physics (Deterministic, Zero Roblox Restitution Glitches):**
  - Runs custom **sub-stepped sphere-sweep solver** (`substeps = 3` per tick, `worldDt`-scaled!) rather than unpredictable engine `CustomPhysicalProperties`.
  - Bounce rule: `vReflect = v - (1 + restitution) * dot(v, n) * n`, then tangential friction (`0.82` keep per bounce, `0.94` rolling along slopes).
  - High-arc slope puzzle tuning: `Restitution = 0.64`, `RollingGravityAccel = 196.2`, `StopSpeed = 2.5 studs/s`, `FuseTime = 3.2 s` (detonates early on direct `Gunpowder` or enemy impact? Config toggle `ImpactOnEnemy = false` so trick-bank shots off ramps feel consistent!).
  - **Blast:** `InnerRadius = 9 studs` (`130 dmg`), `OuterRadius = 22 studs` (falloff + knockback), ignites `Wood`/triggers `Gunpowder`/shatters `Glass`/knocks Juggernaut off balance.

---

### 1.6 F.E.A.R. Gunplay Juice & Battlefield 1-Style Layered Procedural Audio

#### Visual & Tactile Juice Budget (`JuiceAudioController.luau`)
- **Material-Specific Impact FX (Object-Pooled):**
  - `Metal`/`Stone`: hot orange-white directional spark ribbons (`12–22` particles), micro-glow ricochet dot, concrete dust puff, faint bullet-hole decal.
  - `Wood`: spinning splinter chips (`6–10` pooled rigid-ish shards with gravity), warm sawdust puff, splinter scar decal.
  - `Glass` / `StainedGlass`: bursting crystalline shard wedges, color-matched tint on stained glass, ringing tinkle.
  - `Paper`/`Fabric`/crates: fluttering rectangular paper sheets / parchment shreds drifting lazily in `worldDt` (classic F.E.A.R. gunfight debris!).
- **Muzzle & Chamber Feedback:** Short-lived warm `PointLight` (`0.045 s`, range `16 studs`), layered gunpowder smoke puffs lingering and curling in Slow-Time (`worldDt`), **spinning brass shell casings** ejected with clink audio (`<= 24` pooled physical/kinematic casings on floor).
- **Enemy Hit Reactions:** Instant directional flinch impulse (`UpperTorso` pitch/yaw spring), armor spark burst on Juggernaut plates (distinct high *ping* vs soft thud on weakspot), brief crosshair confirm tick (`X` flash in brass/gold for weakspot, ivory for body), optional `0.025 s` subtle view-punch micro-jolt on lethal Trench Gun/Ross hits. (Zero gore — stylized Victorian brass sparks, dust clouds, soot, and staggered cloth silhouettes.)

#### Battlefield 1-Style Layered Procedural Audio (Modern Roblox Audio API)
Every gunshot composes **4 synchronized layers** routed through a modular `AudioPlayer → Wire → FX → AudioEmitter / AudioDeviceOutput` graph:

```text
[Layer 1: Mechanical Action] ──┐
[Layer 2: Core Muzzle Blast] ──┼──► [AudioCompressor] ─► [AudioEqualizer (SlowMo)] ─► [AudioPitchShifter (SlowMo)] ─► [AudioEmitter (3D) or LocalBus]
[Layer 3: Supersonic Crack ] ──┤
[Layer 4: Environment Tail ] ──┘ (selected by raycast indoor/outdoor/canal acoustics!)
```

- **Acoustic Tag Switching:** Upward + lateral short raycasts classify player/shot space into `OutdoorFog`, `CanalBridge`, `FactoryInterior`, or `ClocktowerStone`. Swaps `AudioReverb` preset (`DecayTime`, `WetLevel`, `Diffusion`) and Tail `AudioPlayer` layer dynamically.
- **3D Spatialization:** Distant enemy gunshots use `AudioEmitter` with `AcousticSimulationEnabled = true` (engine occlusion/diffraction through brick corners) and `AngleAttenuation` curves; the player's camera carries the single `AudioListener` wired to `AudioDeviceOutput`.
- **Voice Barks & Surface Impacts:** Impact material foley (`MetalPing`, `WoodThump`, `GlassCrash`, `PaperFlutter`, `StoneChip`) layers directly on top of hit position using a pooled emitter bank (`max 16` simultaneous world emitters, oldest low-priority culled cleanly).
- **Dynamic Variation:** Each shot slightly randomizes `PlaybackSpeed` (`0.96–1.05`) and layer gains (`±1.5 dB`) so rapid-fire Thompson/Lewis bursts never sound robotic.

---

## 2. Dying Light Parkour Controller

### 2.1 Why Custom Kinematics Over Default `Humanoid`
Default Roblox `Humanoid` auto-jump, auto-climb trusses, and stair jitter break FPS parkour. `ParkourController.luau` uses:
- `Humanoid` kept strictly for rig health/replication metadata (`AutoRotate = false`, `PlatformStand = false`, custom `State` management disabling `Climbing` and default `FallingDown`/`Ragdoll`).
- Grounded/airborne velocity integration driven by **`PreSimulation`** + capsule-sweep / raycast ground resolver driving a `LinearVelocity` (`VectorForce` off-ground? Even cleaner: direct **`AssemblyLinearVelocity`** write on client-owned `HumanoidRootPart` with `MaxForce` override only during wall-run/mantle/climb/grapple states!).
- Explicit **foot-relative coordinate math** (`FOOT_OFFSET = 3.0 studs` below `HumanoidRootPart.Position`, verified from rig bounds on spawn) so ledge heights are never off by 3 studs.

### 2.2 Exact Tunable Constants (`ParkourConfig.luau`)

| Parameter | Value | Unit / Metric | Notes |
| :--- | :---: | :--- | :--- |
| `CapsuleRadius` | `1.35` | studs | Clearance for doorways `>= 4.5` studs wide |
| `StandingHeight` | `5.6` | studs | Eye height `4.9` studs above feet |
| `CrouchHeight` | `3.3` | studs | Eye height `2.8` studs above feet |
| `Gravity` | `196.2` | studs/s² | Matches `workspace.Gravity` for cohesive world props |
| `WalkSpeed` | `14.0` | studs/s | Crisp aiming pace (`~3.9 m/s`) |
| `SprintSpeed` | `23.0` | studs/s | Base parkour pace (`~6.4 m/s`) |
| `CrouchSpeed` | `9.0` | studs/s | Stealth / under-beam crawl |
| `GroundAccel` / `Decel` | `110` / `95` | studs/s² | Snappy counter-strafe response |
| `AirAccel` | `28` | studs/s² | Tuned steering without turning into ice |
| `JumpVelocity` | `52.0` | studs/s | Peak height `6.89` studs; flat airtime `0.53 s`; sprint clear `12.2` studs |
| `CoyoteTime` | `0.14` | s | Grace jump window after stepping off ledge |
| `JumpBufferTime` | `0.14` | s | Queued jump just before touchdown |
| `SlideInitSpeed` | `29.0` | studs/s | Sprint+Crouch slide burst, `0.65 s` decay, `0.8 s` cooldown (slope-boosts!) |
| `MaxWalkSlopeDeg` | `50` | deg | Stays grounded smoothly below 50° |
| `StepUpHeight` | `1.6` | studs | Seamless stair stepping (snaps up over risers `<= 1.6` studs) |
| `StepDownSnap` | `1.9` | studs | Prevents micro-launch bounces running downhill/downstairs |
| **Vault (Low Mantle)** | `2.2 – 5.2` | studs above feet | `0.24 s` fluid vault, preserves `85%` sprint speed; horizontal probe `4.0` studs |
| **High Mantle (Ledge Grab)** | `5.2 – 9.6` | studs above feet *(airborne grabs reach `~13.5` from floor!)* | Horizontal probe `4.2` studs from HRP center (`2.85` past capsule front); duration `0.40 – 0.56 s` scaled by climb height |
| **Wall-Run Max Duration** | `1.8` | s | Covers `~43.2` studs along wall (`24.0 × 1.8`) |
| **Wall-Run Speed** | `24.0` | studs/s | Slight exhilarating speed bonus over sprint |
| **Wall-Run Gravity** | `28.0` | studs/s² | Shallow cinematic arc along wall face |
| **Wall-Run Min Entry Speed** | `17.0` | studs/s | Prevents accidental stick while walking sideways |
| **Wall-Run Entry Angle** | `10° – 62°` | deg to wall plane | Auto-attaches to `WallRun`-tagged surface |
| **Wall-Run Camera Roll** | `12°` | deg | Comfort slider `0°–16°` |
| **Wall-Kick Away Impulse** | `30.0` | studs/s | Normal push off wall face |
| **Wall-Kick Tangent Boost** | `20.0` | studs/s | Forward along camera/wall tangent (clamped planar max `28.5`) |
| **Wall-Kick Vertical Boost** | `46.0` | studs/s | Replaces downward velocity cleanly (allows rhythmic upward gain!) |
| **Same-Wall Kick Lockout** | `0.25` | s | Blocks re-attaching if `dot(prevNormal, newNormal) > 0.85`; instant opposite-wall chain! |
| **ClimbLamp Grab Radius** | `3.2` | studs | Auto-mounts cylindrical Victorian lamp post when pressing `Space`/forward airborne or `E` |
| **ClimbLamp Vertical Speed** | `10.5 up / 15.0 down` | studs/s | Slide down fast, climb smoothly |
| **ClimbLamp Orbit Speed** | `185°` | deg/s | Rotate `A`/`D` around lamp circumference |
| **ClimbLamp Leap-Off** | `42 up + 26 fwd` | studs/s | Kick off to adjacent balcony/ledge |
| **Landing Recovery (No Death!)** | `Fall > 28 studs` | — | **ZERO fall-damage death!** Plays heavy thud + brief roll dip (`0.22 s`) if crouched/moving; optional micro camera dip only. |
| **Out-of-Bounds Respawn** | `Y < KillPlaneY` or `OutOfBounds` zone | — | Smooth fade-out/in teleport back to Quarter's safe anchor (keeps current loop state & timer running!). |

### 2.3 Level-Design Reachability Cheat Sheet
Derived directly from the constants above so whitebox builders have exact safe tolerances:
- **Standard Jump Gap:** `<= 10.5` studs comfortable (`12.2` max without mantle)
- **Sprint-Jump → Mantle Gap:** `<= 14.5` studs comfortable (`16.0` max!)
- **Standing Vertical Wall-Up (no box):** `<= 9.6` studs ledge lip from floor
- **Jump → High Ledge Grab:** `<= 12.8` studs comfortable (`13.8` max lip)
- **Single Wall-Run Span:** `<= 36` studs comfortable (`43` max; add `Wall-Kick` mid-span to bridge `45–55` studs)
- **Chimney Wall-Kick Vertical Gain:** opposite walls `8 – 13` studs apart climb vertically indefinitely
- **Brass Grapple Point Gap:** `<= 52` studs comfortable (`58` max)

### 2.4 `CollectionService` Parkour Hitbox Tags
All parkour geometry uses lightweight invisible/proxy collision boxes (`CanCollide = false` for marker-only helpers or standard blockout parts) tagged explicitly via `CollectionService`:

| Tag Name | Placement & Geometry Convention | Attributes (Optional Overrides) |
| :--- | :--- | :--- |
| `ParkourLedge` | Thin lip part along top edge of climbable wall/balcony/beam; local `+Z` or `LookVector` points outward toward player approach. | `VaultOnly: boolean`, `ForcedSide: boolean` |
| `WallRun` | Flat planar panel slightly proud (`0.05` studs) of brick/plank facade facing run lane. | `MinSpeed: number`, `AllowWallKick: boolean` (default `true`) |
| `ClimbLamp` | Invisible cylinder/capsule column centered on lamp post axis. | `TopPerchY: number`, `BottomY: number` |
| `GrapplePoint` | Anchor brass ring/hook part at pivot center of swing. | `MaxRange: number` (overrides `58`), `PullThrough: boolean` |
| `MountCover` | Waist-high parapet, sandbag, canal wall, or crate lip suitable for **Lewis Gun bipod (`F`)**. | `MountYawLimit: number`, `MountHeight: number` |
| `OutOfBounds` | Bounding kill/respawn volume below map or deep ravine outside canal basin. | `ReturnAnchorId: string` |

### 2.5 Smooth Slope & Stair Stepping Resolver
Each grounded step executes a 3-stage check so players glide smoothly up/down 1920s cobblestone stairs:
1. **Center + 4-corner foot cast** (`0.55 × CapsuleRadius` ring) picks highest walkable normal (`angle <= 50°`).
2. If blocked forward horizontally at ankle/shin height (`0.1 – 1.6 studs`), cast forward above `StepUpHeight` and downward to confirm landing surface exists; smoothly lerp root `Y` offset by delta (`StepLerpRate = 24 /s` visual camera smoothing prevents snapping jerks!).
3. If moving down and ground dropped `<= 1.9 studs` with no jump active, snap foot contact downward onto stair/slope to eliminate bunny-skipping.

---

## 3. BotW-Style Chemistry & Optics Engine

### 3.1 Material Tagging & Attribute Schema
Every interactive/destructible world part receives one primary `CollectionService` material tag (plus optional secondary tags like `Wet` or `Electrified`):

| Tag | Required/Default Attributes | Physical Behavior |
| :--- | :--- | :--- |
| `Wood` | `Flammability = 1.0`, `Heat = 0`, `IgnitionTemp = 100`, `FuelSec = 14`, `State = "Dry"` | Ignites from Flare Gun, fire neighbors, or focused Convex Lens beam; burns down to charred `Ash`/`Cinder` decal and collapses/opens paths if `BreakOnBurn = true`. |
| `Glass` | `HP = 15`, `Shattered = false` | Transmits light/flashbulb/optics cleanly; shatters on bullet, knife, blast, or heavy prop impact into shard FX; lets bullets/actors through once broken. |
| `StainedGlass` | `HP = 25`, `TintColor: Color3`, `Shattered = false` | Same shatter rules as `Glass`; **tints passing Heliograph beams** multiplicatively with `TintColor` to trigger colour-keyed optical switches! |
| `Metal` | `Conductivity = 1.0`, `ThermalState = "Neutral"` | Conducts `Electricity` across contacts; deflects sparks; shields fire; heated metal emits warning shimmer (optional minor touch damage). |
| `Water` | `VolumeId: string`, `Conductivity = 0.85` | **Extinguishes `Fire`** (emits billowing steam cloud + hiss!), **conducts `Electricity`** across connected wet bodies/volumes (damages/stuns actors inside!). |
| `Gunpowder` | `FuseDelay = 0.16`, `BlastRadius = 18`, `Damage = 150`, `Triggered = false` | Ignites from fire, flare, bullet spark, blast, electricity arc, or Heliograph beam; **chain-explodes** with staggered ripple (`worldDt`-scaled!). |
| `Stone` | `Conductivity = 0.0`, `Flammability = 0.0` | Non-flammable insulator; resists Flare Gun (`12 dmg` bounce/scorch); generates sparks & brick dust on gunplay. |

### 3.2 Chemistry Rules & Performance Caps (`ChemistryService.luau`)
- **Tick Rate:** `10 Hz` fixed chemistry tick scaled by `worldDt` (freezes in Safe Crack; ticks `0.30×` slower in Chrono-Crystal so chain explosions ripple dramatically!).
- **Fire Propagation:**
  - Active burning `Wood` radiates `Heat` within `SpreadRadius = 7.5 studs` (`+32 heat/s` dry, `+8 heat/s` in rain, `0` when `Wet`).
  - Rain (if zone attribute `Raining = true`) slowly cools exposed un-sheltered parts unless overhead roof raycast hits.
  - **Budget Cap:** Max `120` simultaneously burning parts (distant parts beyond `220 studs` suppress particle emitters while keeping simulation state).
- **Water ↔ Fire & Electricity:**
  - Whenever `Water` overlaps or raises over burning `Wood` (`WaterLockService` callback!), extinguish immediately, spawn rising steam burst, play sizzle audio.
  - **Electricity BFS Flood:** Active generator/arc-battery/lightning node seeds a breadth-first search across overlapping/contacting `Metal` and `Water` parts (`maxHops = 64`, `visited` set per pulse every `0.25 s`). Sparks jump along edges; switches tagged `ElectricReceiver` energize once powered! Dry `Wood`/`Stone` cleanly insulate.
- **Gunpowder Chain-Explosions:**
  - Triggered barrel pushes neighbor `Gunpowder` nodes inside `BlastRadius * 1.15` onto a staggered delay queue (`0.10 – 0.22 s * 1/worldScale`), so barrel lines *pop-boom-boom-BOOM* across docks and bridges instead of frame-freezing in one tick.
- **Glass Shattering:** Server sets `Shattered = true`, disables `CanCollide`/`CanQuery` (`Transparency = 1`), replicates shard burst event once to clients (pooled wedge fragments styled to `Paint.luau`). Resets automatically on Time Loop reset.

### 3.3 Real-Time Optics Raytracer (Heliograph Laser & Solar Emitters)

Built inside pure-Luau `OpticsMath.luau` (shared between `OpticsService.luau` authoritative gameplay eval and `OpticsRenderer.luau` smooth 60 FPS visuals):

| Optical Element (`CollectionService` Tag) | Optical Attributes | Ray Math / Gameplay Behavior |
| :--- | :--- | :--- |
| `FlatMirror` | `Reflectivity = 0.92` | Standard reflection `r = d - 2 * (d · n) * n`. |
| `CurvedMirror` | `MirrorCurve = "Concave" \| "Convex"`, `FocalLength: number`, `AxisNormal: Vector3` | Analytic parabolic/spherical normal perturbation from hit offset `(hit - center)` projected onto mirror tangent plane: **concave mirrors converge** parallel rays toward focal point; **convex mirrors diverge** into a wide cone. |
| `ConvexLens` | `FocalLength = 14`, `IntensityGain = 2.4` | Refracts/focuses beam through thin-lens approximation toward focal point `F = center + axis * FocalLength`. **Boosts thermal intensity above `WoodIgnitionThreshold`**, visibly igniting `Wood`, fuses, and `Gunpowder` at focus! |
| `ConcaveLens` | `FocalLength = -12`, `SpreadAngleDeg = 22°` | Diverges incoming beam into broad low-intensity flood cone (lights up wide sensors, staggers blinded drones gently without igniting wood). |
| `StainedGlass` | `TintColor: Color3` | Passes ray straight through with multiplicative RGB tint `beamColor = beamColor * TintColor`; switches tagged `OpticalSensor` check optional `RequiredColor` (`colorDistance <= 0.25`)! |
| `DiamondFilter` | `SplitCount = 7`, `FanSpreadDeg = 28°`, `ChromaticShift = true` | **Multi-beam shotgun refraction!** Splits incoming beam into `N` fanned sub-beams with slight prism hue offsets. |

#### Diamond Filter Damage & Falloff (Per-Tick Per-Beam)
- Server evaluates Heliograph hits at **`10 Hz` (`tickDt = 0.10 s`, scaled by `worldDt`)**.
- Each individual sub-beam raycasts independently and applies its own tick damage with smooth distance diffusion:
  ```luau
  local function computeBeamDamage(baseDmgPerTick: number, intensity: number, totalPathDist: number): number
      -- Diffuses with distance so close-range prism shots act like a lethal laser shotgun,
      -- while far-range rays disperse gently into dazzling light.
      local diffuseFactor = 1 / (1 + (totalPathDist / 38)^1.65)
      return baseDmgPerTick * intensity * diffuseFactor
  end
  ```
- Example tuning (`DiamondFilter`, 7 beams, `baseDmgPerTick = 9`, `intensity = 0.85`):
  - At `8 studs`: `~7.2 dmg/beam × 7 ≈ 50 dmg/tick` (`~500 DPS` point-blank burst!)
  - At `38 studs`: `~3.8 dmg/beam × 7 ≈ 26 dmg/tick` (spread wider than torso — typically 2–3 beams hit ≈ `76–114 DPS`)
  - At `100 studs`: `~1.3 dmg/beam` (chip/harass/wide sensor sweep)
- **Focused Convex Lens Ignition:** Any ray segment with `intensity >= 1.8` raises hit `Wood`/`Gunpowder` heat at **`+140 heat/s`**, igniting dry wood in `~0.7 s`!
- **Scorch & Afterglow Trails:**
  - Every lit beam path leaves a fading additive `Beam` **afterglow trail** (`AfterglowLife = 0.85 s`, `worldDt`-scaled!) when swept across space.
  - High-intensity hits stamp **pooled char/scorch decals** (`max 80` active, FIFO recycled) with rising pinpoint smoke wisps.
- **Safety / Performance Caps:** `MaxBounces = 12`, `MaxSegmentsPerEmitter = 28`, `MaxRayLength = 280 studs`, `RaycastIgnore` excludes player self-capsule and shattered glass.

---

## 4. Water Locks, Cascading Mills & Boats

> **Engineering Mandate:** Zero fragile Roblox physics constraints (`HingeConstraint` chains, Terrain swimming buoyancy, stacked rope lifts). Every hydraulic & mechanical piece is **deterministic, replicated by scalar state, and immune to jamming or FPS drift**.

### 4.1 Canal Locks & Sluice Gates (`WaterLockService.luau`)
Each lock chamber owns a clean **Finite State Machine** and a single source-of-truth `WaterLevel` scalar (`0.0 = LowY`, `1.0 = HighY`):

```text
  [Lowered] ──(Close Lower Gate + Open Upper Sluice)──► [Filling]
      ▲                                                     │
      │                                              (level == 1.0)
      │                                                     ▼
  [Draining] ◄──(Close Upper Gate + Open Lower Sluice)── [Raised]
```

- **State Enum:** `"Lowered" | "Filling" | "Raised" | "Draining" | "Jammed"`.
- **Gate Interlocks:** Opening the downstream gate while `WaterLevel > 0.15` triggers an audible pressure lock warning (or an intentional **Controlled Flush Puzzle** flag `AllowFlushSurge = true` that blasts a temporary foam surge pushing loose crates/boats!).
- **Single-Source Water Lookup:** `WaterLockService:GetWaterSurfaceY(pos: Vector3): (number?, string?)` queries registered `WaterVolume` AABBs (`O(N)` small array, `< 20` volumes per Quarter). Both `BoatService` and `ChemistryService` read this exact scalar!
- **Timing:** Full fill/drain `6.0 – 10.0 s` (`worldDt` scaled — slows cleanly in Chrono-Crystal, freezes in Safe Crack!). Rising water calls `ChemistryService:ApplyWetVolume(volumeAABB, waterY)` so fires extinguish immediately with steam plumes!

### 4.2 Cascading Mills & Mechanical Shaft Graph (`MillGraphService.luau`)
A **Directed Acyclic Graph (DAG)** of pure scalar phase values connects water sources to moving world machines:

```text
[Canal/Flume Head] ──(FlowRate 0..1)──► [Waterwheel] ──(angularVel, gearRatio)──► [Shaft/Gear] ──► [Lift / Gate / Millstone / Dynamo]
```

- **Node Types:**
  - `FlowSource`: driven by upstream gate open state (`0.0` closed → `1.0` open).
  - `Waterwheel`: smooth angular inertia (`targetOmega = flowRate * maxOmega`, accel `1.2 rad/s²`), integrates `phase += omega * worldDt`.
  - `DriveShaft`: multiplies upstream `omega * gearRatio` (supports reversal with negative ratio and clutch disengage!).
  - `LiftPlatform` / `VerticalGate` / `Drawbridge`: maps accumulated phase/crank position (`0..1` clamped with end-stops) directly to CFrame via **authoritative server tweening / replicated `TargetAlpha`**.
  - `Dynamo`: when `|omega| >= MinGenOmega`, outputs `Electricity` into `ChemistryService`!
- **Zero-Jam Guarantee:** Clients render wheel/gear CFrames purely from `(phase, omega)` replicated at low bandwidth (`~5 Hz` + interpolation). No physics joints ever lock up or explode!

### 4.3 Smooth Boats & Passenger Carry (`BoatService.luau`)
- **4-Point Pontoon Buoyancy (Kinematic Hybrid):**
  - Sample `GetWaterSurfaceY()` at 4 corner hull attachments (`FL`, `FR`, `RL`, `RR`).
  - Smooth vertical target height (`SpringK = 18`, `Damping = 6.5`), pitch from fore/aft water diff (`clamp ±8°`), roll from port/starboard diff (`clamp ±10°`) + gentle wave sinusoid.
- **Steering & Feel:**
  - Throttle (`W`/`S` or stick/touch) applies forward/reverse target speed (`MaxFwd = 22 studs/s`, `MaxRev = 10 studs/s`), smooth drag decay.
  - Rudder turn rate (`YawSpeed = 52°/s` moving, `20°/s` pivot-in-place).
  - Horizontal **capsule/box bump sweeps** prevent clipping into stone canal walls — slides cleanly tangentially along masonry with scrape audio & soft wood knock!
- **Passenger Standing Support (Zero Slip/Jitter):**
  - Both boats and `LiftPlatform`s compute `deltaCF = currentCF * prevCF:Inverse()`.
  - Any player grounded on the deck (`groundInstance:HasTag("MovingPlatform")`) applies `deltaCF` to their `HumanoidRootPart` CFrame (and yaw delta to camera look!) **before** local movement input each tick. Players can run, jump, shoot, and parry freely on moving boats and lifts!

---

## 5. Time Loop, Safe Cracks & 3D Loop Replay

### 5.1 Loop Durations & Single Respawn Point
| Difficulty | Total Loop Duration | Final Amber Warning | Final Crimson Pulse |
| :--- | :---: | :---: | :---: |
| **Easy** | **`7:50` (470 s)** | `< 90 s` | `< 20 s` |
| **Normal** *(default)* | **`5:00` (300 s)** | `< 60 s` | `< 15 s` |
| **Hard** | **`4:30` (270 s)** | `< 45 s` | `< 15 s` |

- **Single Respawn Anchor:** Every loop begins at the single fixed `LoopSpawnAnchor` (Quarter Clocktower Landing / Station Platform). Dying to enemies resets the loop (or triggers instant fade rewind depending on mode flag `DeathResetsLoop = true`, while out-of-bounds falls only teleport back to last safe ground!).
- **End-of-Loop Rewind:** At `00:00`, bell tolls across the district, desaturated golden flash sweeps inward (`1.1 s` transition), replay chunk seals, transient state resets cleanly, and player awakens back at `LoopSpawnAnchor` with `LoopCount += 1`.

### 5.2 Safe Cracks (World + Timer Freeze Sanctuaries)
Distinct from Chrono-Crystal (`0.30×` world, timer ticks normally):
- A **Safe Crack** is a brass-rimmed fissure pocket placed near puzzle boards, workshops, and observation hubs (`SafeCrackZone` tagged volume).
- Entering (or activating the pocket tether via `E`) transitions:
  - `worldDt = 0.00 × dt` (enemies, fire, water, rain, projectiles, locks, mills **completely stop**).
  - **`loopDt = 0.00 × dt`** (**the 5-minute Loop Timer freezes!**).
  - Player retains free walking/reading/inventory inspection inside the crack (`playerDt = 1.00`).
- **Presentation:** Suspended golden dust motes & frozen rain droplets hanging mid-air, pocket-watch tick cuts to warm cathedral hush, subtle sepia-gold brass vignette rim, HUD timer displays a **frozen brass-lock glyph** instead of ticking.
- **Anti-Cheese Rule:** Combat/firing weapons inside a Safe Crack is disabled (or stepping across the brass boundary snaps simulation back smoothly in `0.25 s` so you cannot snipe frozen enemies).

### 5.3 Persistence Matrix Across Loop Resets

| Category | Persists Across Loops? | Reset Behavior |
| :--- | :---: | :--- |
| Key items, Metroidvania gadgets, unlocked weapons, left-hand devices | **YES** | Retained permanently in `PersistenceService`. |
| Permanently braced/unlocked **Metroidvania shortcuts** (tagged `PersistentShortcut`) | **YES** | Stays latched/lowered once player unlocks from inside. |
| Knowledge, clues, safe codes, Quest Log entries | **YES** | Retained permanently. |
| Loop count, Best run time, **3D Ghost-Trail Archive** | **YES** | Appended per loop for simultaneous finale replay! |
| Enemies (alive/dead/alert state/patrol pos) | **NO** | Respawn cleanly (respecting `EnemiesEnabled`). |
| Ammo, medkits, flares, flashbulb charges, world pickups | **NO** | Restocked to full / original placements. |
| Chemistry state (fire, charred wood, broken glass, spent gunpowder) | **NO** | Restored from initial snapshot. |
| Canal lock water levels, sluice states, mill phases, boat positions, non-persistent doors | **NO** | Returned to Loop-Start initial states. |
| Temporary player position / decals / shell casings | **NO** | Cleared; player spawns at `LoopSpawnAnchor`. |

### 5.4 3D Ghost-Trail Recorder & Simultaneous All-Loop Replay
Built using Luau `buffer` API for compact, zero-GC recording:

- **Sample Rate:** `12 Hz` fixed slot (`83.3 ms` per sample). Skips recording while player is stationary inside a Safe Crack (stores `{pauseStartSlot, realDuration}` header skip — saves memory!).
- **Binary Frame Format (`12 bytes/sample`):**
  - `offset 0..5` (`3 × int16`): quantized position `(pos - origin) * 20` (`0.05 stud` precision, covers `±1,638 studs`!).
  - `offset 6..7` (`int16`): yaw angle quantized (`-π..π → -32767..32767`).
  - `offset 8` (`int8`): camera pitch quantized.
  - `offset 9` (`uint8`): equipped weapon ID (`0..15`) + stance nibble (stand/crouch/wallrun/grapple/boat).
  - `offset 10..11` (`uint16`): action bitflags (`Fire`, `Reload`, `Chrono`, `Levitate`, `Grapple`, `Flare`, `Flash`, `Decoy`, `Grenade`, `Interact`, `SafeCrack`, `Hit`, `LoopEnd`).
- **Memory Budget:**
  - Full 5-minute Normal loop = `300 × 12 = 3,600` slots × `12 bytes` = **`43.2 KB`** raw (even less with Safe Crack skips / Hard `270 s` = `38.9 KB`; Easy `470 s` = `67.7 KB`).
  - **30 Loops archived = `~1.3 MB`** RAM total (trivially fits desktop & mobile budgets; cap archive at `MaxArchivedLoops = 40` or summarize oldest ribbon-only beyond 40!).
- **Simultaneous All-Loop Replay Presentation:**
  - Triggered upon **Game Completion** (finale vista from Observatory) or Dev Replay viewer in Test Lab.
  - All recorded loops start at `t = 0.00` simultaneously and play forward in lockstep!
  - Each ghost renders as a **translucent golden-sepia painted silhouette** (using `Paint.luau` warmth progression from pale antique ink on Loop 1 → bright molten gold on Final Loop) paired with a fading **3D ribbon trail** (`Beam` segments / pooled curve nodes) and brief light pings on `Fire` / `Grapple` / `Explosion` / `Death` action bitflags!
  - **Controls:** `Pause/Play`, `1× / 2× / 4×` speed toggle, timeline scrubber slider, `Focus Final Loop` highlight.
  - **Mobile LOD:** Render full humanoid silhouettes for the `8` most recent/important loops + pure glowing trajectory ribbons for earlier loops.

---

## 6. Enemies (Placeholder Art, Orthogonal Roles, English Barks)

### 6.1 Global Toggle (Default OFF in Quarter Start)
- Global flag `Config.EnemiesEnabled = false` (mirrored to `Workspace:SetAttribute("EnemiesEnabled", false)`) ensures **Quarter Start boots cleanly with zero enemies** for uninterrupted parkour, optics, chemistry, and canal-lock prototyping.
- Flipping `EnemiesEnabled` (via Studio Attribute, Lab HUD toggle button, or zone trigger) spawns/despawns patrol groups cleanly without resetting puzzle progress.

### 6.2 Placeholder Blockout Art Spec
Readable silhouette & color code at `120+ studs`, zero external asset dependencies yet:
- Built from clean color-blocked primitives matching `Paint.luau` accents + bright weakspot glow + distinct headgear/silhouette shapes.
- Dedicated `HitZone` tags: `Weakspot` (`2.0×–2.5× dmg`), `Body` (`1.0×`), `ArmorPlate` (`0.15×` small arms + loud metal *ping* + spark burst!).

### 6.3 Four Orthogonal Enemy Roles

| Role | Silhouette & HP | Primary Weapon / Threat | Counterplay / Orthogonal Role |
| :--- | :--- | :--- | :--- |
| **Warden Soldier** | Tall trench-coat + brass gas-mask (`110 HP`, cyan-slate visor) | Bolt rifle / burst carbine, frag grenades, **F.E.A.R. squad tactics** | Core tactical flanker. Uses cover graph, suppresses while mate flanks, flushes static players with grenades/rushes. |
| **Juggernaut** | Wide ironclad boiler suit + brass shoulder shield (`420 HP`, crimson furnace vent on back) | Sustained heavy MG suppression anchor (slow turn rate `55°/s`) | Denies front sightlines. **Front plates deflect bullets**! Beat via: parkour wall-run flank → rear vent weakspot, Flashbulb stun, Levitator sawblade/explosive punt, Heliograph lens focus, or Gunpowder chains. |
| **Balloon Drone** | Floating BioShock-Infinite clockwork aerostat balloon + brass gondola (`160 HP`, glowing amber envelope) | Sweeping vertical searchlight + delayed arcing mortar/dart | **Vertical threat** defeating ground cover. Vulnerable to Ross Mk III shots, **Flare Gun ignites envelope** (dramatic burning descent crash!), Grapple-yank disruption, or Heliograph focus. |
| **Explosive Rusher** | Hunched lean sapper + glowing powder keg strapped to back (`75 HP`, bright pulsing sulfur-red fuse) | High-speed sprint (`21 studs/s`) toward player/decoy + proximity detonation (`18 stud` blast) | **Urgency/flush unit**. Shoot keg early → chain-kills nearby squad! Double-click **Levitator punt** sends him flying back! Chrono-Crystal Slow-Time enables clean precision stops. |

### 6.4 F.E.A.R. Squad AI & English Voice Barks
- **Tactical Blackboard (per Squad):** Tracks `LastKnownPlayerPos`, `TimeSinceVisual`, `SuppressingUnitId`, `FlankingUnitId`, `ActiveGrenadeCooldown`, `PlayerSlowMoNoticed`.
- **Utility/Goal Planner (`GOAP`-lite):** Each Warden scores actions (`CoverShoot`, `Suppress`, `FlankLeft`/`FlankRight` via navigation/cover node graph, `AdvancePair`, `ThrowFlush`, `RetreatReload`, `InvestigateLastSeen`) every `0.45 s` (`worldDt`). Max `1` flanker + `1` suppressor coordinate cleanly so squads feel terrifyingly smart rather than running straight down a hallway!
- **English Voice Bark System (Anti-Spam Queue):**
  - Uses 3D `AudioEmitter` (with optional crisp bottom-center subtitle caption toggleable in settings!).
  - Global `MinBarkGap = 1.8 s`, max `1` concurrent speaker per squad, per-category cooldown `6.0 s`.
  - **Core Bark Library (English):**
    - *Contact:* `"Contact—eyes on the catwalk!"`, `"Movement by the sluice gate!"`, `"There he is—light him up!"`
    - *Flank / Suppress:* `"Hold his head down, I'm pushing left!"`, `"Crossing! Cover me!"`, `"He's holed up—flank the corner!"`
    - *Reload / Hurt:* `"Dry—reloading!"`, `"Armor took it—keep moving!"`, `"Flash out—shield eyes!"`
    - *Anomaly (Chrono / Decoy):* `"Wait—did he just blink out?!"`, `"Shoot the lantern—no, it's a fake!"`
    - *Rusher Telegraph:* `"Fuse is lit—clear the lane!"`, `"Coming through—catch!"`
    - *Lost Visual / Patrol Return:* `"Lost sight—sweeping the quay."`, `"Nothing here. Back on posts."`

### 6.5 Binary Stealth Detection & Patrol Routes
- **Strictly Binary Player State:** **`Undetected`** vs **`Detected`** (no ambiguous 0–100% grey meter soup!).
- **Trigger Conditions (Instant Snap to `Detected`):**
  1. Player enters any alive enemy's sight cone (`FOV = 95°` Warden, `65°` Juggernaut, `45°` sweeping Balloon Drone searchlight) within `SightRange` (`95` / `75` / `115` studs) with clear LOS (`0.18 s` peripheral anti-flicker grace only when clipping outer 10° edge).
  2. Loud noise stimulus (`un-silenced gunshot`, `explosion`, `glass shatter` within `Radius`, `Flare`).
  3. Friendly squad radio/whistle alert within `55 studs` propagates `Detected` + `LastKnownPlayerPos`.
- **De-escalation:** Breaking LOS from all squad members for **`14.0 s`** (scaled by `worldDt`) snaps squad cleanly back to **`Undetected`** and resumes patrol routes.
- **Patrol Route Schema:** Ordered folder of `BasePart` nodes (`PatrolRoute_<SquadId>`) with attributes `WaitSec: number`, `LookYawDeg: number`, `WalkStyle: "Walk" | "Inspect"`.

---

## 7. UI & Cross-Platform Controls (Roblox 2026 APIs)

### 7.1 `InputContext` / `InputAction` / `InputBinding` Hierarchy
Uses the modern **Roblox Input Action System (IAS)** — zero legacy `ContextActionService` spaghetti!

| `InputContext` | `Priority` | `Sink` | Enabled When | Key Actions |
| :--- | :---: | :---: | :--- | :--- |
| `GameplayContext` | `10` | `false` | Active on foot | `Move` (`Direction2D`), `Fire` (`LMB`), `LeftDevice` (`RMB`), `ADS` (`Q`), `Interact` (`E`), `Reload` (`R`), `BipodMount` (`F`), `Jump` (`Space`), `Sprint` (`LeftShift`), `CrouchSlide` (`C`/`LeftCtrl`), `HealMedkit` (`H`), `WeaponSelect` (`1`–`9` / wheel), `DeviceCycle` (`Tab`/`X` modifier) |
| `BoatContext` | `20` | `true` (axes only) | Piloting boat | `Throttle`, `Steer`, `DismountBoat` (`E`), keeps shooting/left-device active! |
| `SafeCrackContext` | `25` | `true` (combat actions) | Inside Safe Crack | Disables `Fire`/`LeftDevice`; keeps `Move`, `Interact`, `QuestLog` |
| `MenuQuestContext` | `50` | `true` | Quest Log / Pause / Replay UI open | `CloseMenu` (`Esc`/`Tab`/`J`), `ToggleQuestLog` (`J`) |
| `DebugLabContext` | `15` | `false` | Studio or `DevMode` | `SwitchLabQuarter`, `ToggleEnemies`, `TriggerLoopReset` |

- Every `InputAction` defines child `InputBinding` objects for:
  - **Keyboard & Mouse** (`KeyCode`, optional `PrimaryModifier`/`SecondaryModifier` chords)
  - **Gamepad** (`ButtonR2` Fire, `ButtonL2` Left-hand device, `ButtonL1` ADS, `ButtonX` Interact/Reload smart-tap, `ButtonY` Swap weapon, `ButtonA` Jump, `ButtonB` Crouch/Slide, `DPadUp` Medkit, `DPadRight` Bipod Mount)
  - **Touch** (`InputBinding.UIButton` bound **at runtime** to live `GuiButton` instances inside `PlayerGui`, never static `StarterGui`!)

### 7.2 Dynamic `PreferredInput` Adaptation
Listens to `UserInputService.PreferredInput` and `:GetPropertyChangedSignal("PreferredInput")` — handles touch laptops, phones with Bluetooth controllers, and seamless mid-session device swaps automatically:
- **`Enum.PreferredInput.KeyboardAndMouse`:** Compact key glyphs (`[RMB]`, `[Q]`, `[E]`, `[F]`, `[R]`); hides touch buttons; mouse-locked FPS camera.
- **`Enum.PreferredInput.Gamepad`:** Controller button glyphs via `InputAction.PreferredBinding.DisplayImage`; hides touch buttons; subtle aim-friction slowdown over enemy cores (respects player skill).
- **`Enum.PreferredInput.Touch`:** Reveals `MobileControls.luau` thumb layout, enlarges `Interact` / `Parkour` context tap zones, disables pointer lock, adds **drag-to-look while holding Fire** button!

### 7.3 HUD Layout (Victorian Brass & Parchment, `Paint.luau` Harmonised)
Clean, breathable, high-contrast layout leaving `> 85%` viewport unobstructed:

```text
+-------------------------------------------------------------------------+
| [Qst] [Lab<->Qtr]           [ (clock) 04:42 ]            [Enemies: OFF] |
|                                                                         |
|                                                                         |
|                                 ( + )                                   |
|                            (hit/lockout tick)                           |
|                                                                         |
| [HP 100 | ++++ ] [Med:3]                  [Device Icon | Ready/Lock]    |
| [===HealthBar===]                         [Weapon Silhouette] 32 / 128  |
|                                                                 [BIPOD] |
+-------------------------------------------------------------------------+
```

- **Top Center:** Brass pocket-watch **Loop Timer** (`05:00` → amber pulse `< 60 s` → crimson pulse `< 15 s`). Shows **frost/brass-lock glyph** inside Safe Cracks; **keeps ticking steadily** during Chrono-Crystal Slow-Time!
- **Bottom Left:** **F.E.A.R. Health & Medkits** — numeric HP (`0–100`) + solid crisp bar + pocket medkit pips (`max 4`, manual heal on `H` / touch button; NO passive full-regen hiding!).
- **Bottom Right:**
  - **Weapon Silhouette Icon** (pulled from `Legacy/Icons.luau`) + `Mag / Reserve` + circular reload progress + `[BIPOD]` lamp when Lewis Gun is mounted.
  - **Left-Hand Device Badge** (silhouette + energy/cooldown arc + **dimmed padlock overlay** whenever left hand is occupied reloading, pumping Trench Gun, or wielding Akimbo Mauser).
- **Top Left:**
  - **`Quest Log` Toggle Pill (`[J]`):** Opens an **empty Quest Log panel** (`QuestLogStub.luau`) framed in parchment/brass, wired to a clean `IQuestProvider` interface (`GetActiveQuests() -> {}`, `GetCompletedQuests() -> {}`, `OnUpdated`) ready for the narrative/mystery designer to populate later with zero UI refactor.
  - **`Lab ⇄ Quarter` Teleport Switcher:** One-click pill invoking `LabTeleportService` to safely bounce between Mechanics Test Lab and Quarter Start (displays brief destination toast + optional state-preserve choice).
- **Top Right (Dev/Prototype Flag):** `Enemies: OFF / ON` live toggle chip (visible while `Config.ShowDebugHUD == true`, default `true` during vertical slice!).
- **Center Reticle:** Minimalist hairline brass crosshair expanding *only* for moving Ross/Lewis spread or Trench Gun cone, plus subtle `[E]` contextual interact glyph & **stealth binary indicator** (subtle eye/lantern icon only when `Detected` or inside patrol zone: hidden/dim = `Undetected`, crisp crimson flare = `Detected`).

### 7.4 Mobile Touch Control Layout (`PreferredInput == Touch`)
- **Left Thumb Zone:** Dynamic movement thumbstick + automatic sprint push threshold (`> 0.88` magnitude) + edge `Crouch/Slide` mini-pill.
- **Right Thumb Zone:** Free-look drag surface + primary thumb-arc buttons:
  - Large **Fire (`LMB`)** button supporting **simultaneous drag-to-aim** while firing!
  - Medium **Left-Hand Device (`RMB`)** button (supports Tap, Hold, Release, and Double-Tap punt natively!).
  - Medium **Jump / Mantle / Wall-Kick** button (auto-context icon switches on wall-run/lamp/ledge).
  - Compact arc buttons: **ADS (`Q`)**, **Reload (`R`)**, **Interact (`E`)**, **Bipod (`F` — appears only near `MountCover` with Lewis Gun!)**, **Medkit (`H`)**.

---

## 8. Edge Cases, Security & Performance Budgets

### 8.1 Server Authority & Anti-Exploit Sanity
- Client predicts parkour, camera, local VFX/audio, and boat steering for crisp 0-latency feel.
- Server validates weapon fire cadence, magazine ammo, distance/LOS ray sanity, Optics Raytracer triggers/damage, Chemistry state transitions, Water Lock states, Persistence unlocks, and Loop resets.
- `GhostReplay` upload/record happens server-verified at throttled chunks (`12 Hz` sample buffer batched every `1.0 s`!) so network traffic stays `< 180 bytes/s` per player.

### 8.2 Hard Runtime Budgets
| System | Desktop Target | Mobile Target | Guardrail |
| :--- | :---: | :---: | :--- |
| Active burning chemistry parts | `120` | `60` | Priority-cull emitters beyond `220 studs` |
| Optics beam segments / bounce | `12` bounces, `28` segs | `8` bounces, `16` segs | Hard loop cap inside `OpticsMath` |
| Active scorch / bullet decals | `80` decals | `40` decals | FIFO ring-buffer recycling |
| Shell casings / paper / shard pool | `24` casings, `40` debris | `10` casings, `16` debris | Fixed pre-allocated object pool |
| Spatial `AudioEmitter` FX pool | `16` concurrent | `10` concurrent | Priority cull oldest impact sound |
| Simultaneous ghost silhouettes | All (up to `40`) | `8` rigs + ribbons | Full rig LOD for recent loops only |
| Enemy active AI budget | `24` active | `14` active | `0.45 s` tactical replan cadence |

### 8.3 Key Edge-Case Guarantees
1. **Slow-Time + Safe Crack Stacking:** Safe Crack overrides Chrono-Crystal (`worldDt = 0`, `loopDt = 0`) and pauses Chrono energy drain so exiting a Safe Crack never wastes crystal energy.
2. **Trench Gun Pump vs Reload vs RMB:** Both lock left hand cleanly; pressing `R` mid-hold drops any levitated prop gently before starting reload.
3. **Shield Cutout + Camera Roll:** Shield local offset is anchored to viewmodel camera space *excluding* bullet raycast origin (ray originates from camera center, ignores held shield tag on outgoing friendly shot!).
4. **Loop Reset During Grapple / Boat / Levitation:** Force-detaches grapple, ejects passenger from boat, drops levitated prop, clears active fire/electricity BFS queues, stops enemy bark emitters, resets camera roll/FOV smoothly over fade transition.
5. **Optics + Moving Mirrors/Waterwheel:** Beam raycaster re-evaluates smoothly each frame on client for zero trail lag, while server commits gameplay/heat/damage ticks at `10 Hz` against live part CFrames.

---

## 9. Implementation Phasing & Verification Checklist

1. **Phase 1 — Foundation & Legacy Import:** Copy the 7 preserved `6gen` modules into `src/shared/Legacy/`, implement `Types.luau`, `TimeScale.luau`, `InputSchema.luau`, `InputController.luau` (`PreferredInput` + IAS), `WeaponAdapter.luau`.
2. **Phase 2 — Dying Light Parkour + Quarter/Lab Switcher:** Build `ParkourController.luau` with `ParkourLedge`, `WallRun`, `ClimbLamp`, `MountCover`, stair stepping, wall-kick, zero fall-damage death + OOB respawn, `LabTeleportService.luau`.
3. **Phase 3 — Two-Hand Combat, F.E.A.R. Juice & BF1 Audio:** Wire all 9 weapons, accuracy rule (Ross/Lewis move penalty), bipod mount (`F`), left-hand lockout, Audio API 4-layer gunshots + impact FX pools, HUD icons/ammo/health/medkits.
4. **Phase 4 — All 7 Left-Hand Devices:** Chrono-Crystal (`0.30×` + `ViewportFrame` golden filter), Levitator (tap/hold/shield cutout/degradation/throw sawblade/double-click punt), Grapple pendulum winch, Flare, Flashbulb, Decoy, Bouncer Grenade.
5. **Phase 5 — Chemistry & Optics Engine:** Fire/Water/Metal/Electricity BFS/Gunpowder ripple/Glass shatter + Heliograph raytracer (flat/curved mirrors, convex ignition, concave spread, stained glass tint, Diamond Filter per-tick diffused shotgun damage, scorch/afterglow).
6. **Phase 6 — Water Locks, Cascading Mills & Boats:** Deterministic FSM locks, DAG shaft mills, 4-point pontoon boats with zero-slip passenger carry.
7. **Phase 7 — Time Loop, Safe Cracks & 3D Ghost Replay:** `5:00` / `4:30` / `7:50` timers, Safe Crack full freeze, persistence matrix, `buffer` 12 Hz recorder + simultaneous all-loop replay vista.
8. **Phase 8 — Enemies (Toggleable) & Polish Pass:** Warden Soldier F.E.A.R. squad AI + English barks, Juggernaut, Balloon Drone, Explosive Rusher, binary stealth, default `EnemiesEnabled = false` in Quarter Start, mobile touch QA pass.

### Core Acceptance Test Matrix
- [ ] Chrono-Crystal slows fire, bullets, rain, waterwheels, and gunpowder chains to `0.30×` while Loop Timer ticks at `1.00×` and key entities remain molten gold against monochrome.
- [ ] Safe Crack freezes world **and** Loop Timer (`0.00×`), stops pocket-watch tick, allows reading empty Quest Log cleanly.
- [ ] Standing unscoped shots hit exact crosshair for all weapons; moving/airborne shots stay accurate for C96/MP18/Thompson/Trench/Heliograph and scatter noticeably on Ross Mk III & Lewis Gun.
- [ ] Trench Gun pump and weapon reloads lock out RMB reliably; Akimbo locks out RMB; Lewis Gun `F` bipod cuts recoil/spread and raises ROF.
- [ ] Levitator Metal Shield holds cutout aligned so Mauser shoots cleanly past it; shield degrades visually across 4 tiers; thrown sawblade spins & bounces; double-click punts crates/rushers.
- [ ] Grapple pendulum swings smoothly over canal gaps with momentum release boost and zero snapping bugs.
- [ ] Wall-run chains into Wall-Kick between opposite walls cleanly; stairs never launch/snag; floor falls never kill player; OOB respawns safely.
- [ ] Heliograph through Convex Lens ignites dry `Wood` and `Gunpowder`; through `StainedGlass` tints beam; through `DiamondFilter` deals per-tick per-beam distance-diffused shotgun damage.
- [ ] Raising a canal lock extinguishes burning wood with steam; spinning a waterwheel powers linked lift + electric dynamo seamlessly without physics jams; standing on moving boat never slips.
- [ ] Recording 3+ loops and triggering replay renders all 3 golden/sepia ghosts simultaneously with action pings.
- [ ] Quarter Start spawns with `0` enemies while toggle chip spawns all 4 orthogonal roles with crisp English barks and binary `Undetected`/`Detected` transitions.
- [ ] Switching `PreferredInput` between KBM, Gamepad, and Touch updates glyphs and toggles mobile touch controls cleanly mid-session.
