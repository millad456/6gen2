# 01 — World & Quarter Design: `6gen2` ("St. Laurent Lock Quarter")

> **Setting:** 1920s Victorian–Edwardian Industrial Canada (Ontario limestone & brick fused with Quebec greystone & ironwork), golden-dusk October atmosphere.
> **Genre:** First-person parkour shooter, systemic optics/chemistry/hydro puzzle sandbox, Metroidvania, and 5-minute time-loop mystery.
> **Visual Target:** *Northern Paint* 6th-gen (PS2/PS3) painterly art style — rich matte brushwork, grounded contact shadows, warm amber tungsten pools cutting through cool slate-blue autumn mist, high silhouette legibility over noisy micro-detail.
> **Design Inspirations:** *Central Yharnam* (non-grid coiled density & "WHOA, I'm back here" shortcuts), *Dishonored* (layered street/interior/rooftop freedom), *Babbdi* (architectural vertical mystery & quiet civic scale), *Outer Wilds* (5-minute diegetic clockwork loop).

---

## 1. Macro Design Philosophy & Core Invariants

### 1.1 Coordinate System & Datum Rules (Roblox Studs)
- **Axes:** `+Y` Up, `-Z` **North** (uphill toward Waterfall Gorge & Clocktower Acropolis), `+Z` **South** (downhill toward Lower Basin & Spawn Overlook), `-X` **West** (Cascading Falls, Bay-and-Gable Row, West Station), `+X` **East** (Montreal Plexes, Warehouse, Edinburgh Vaults, East Station).
- **World Origin `(0, 0, 0)`:** Lower Street Datum at the southern shoulder of the canal lock.
  - Lower Canal water surface: `Y = -5.0` (stone bed `Y = -12.0`).
  - Upper Canal water surface (north of lock): `Y = +8.0` (stone bed `Y = +1.0`).
  - Edinburgh Vaults lowest flooded cistern floor: `Y = -28.0`.
  - Dominion Exchange Clocktower spire tip: `Y = +145.0`.
- **Two Separate Non-Overlapping Zones:**
  1. **Main Playable World — St. Laurent Lock Quarter:** `X ∈ [-182, +182]`, `Z ∈ [-148, +176]`, `Y ∈ [-28, +145]`.
  2. **Connected Exhibition & Testing Pavilion (Labs 1–5):** Centered far east at `(X = +520, Y = +100, Z = +50)`, occupying `X ∈ [+396, +664]`, `Z ∈ [-74, +286]`, `Y ∈ [+96, +196]` — `214+` studs of clear separation from the Quarter's eastern viaduct turnback (`+182`), linked by instantaneous walk-through **Golden Exhibition Archways** (no frame-rate bleed, no sightline pollution).

### 1.2 Player Envelope & Movement Calibration
| Metric | Value (Studs) | Design Note |
|---|---|---|
| Avatar Standing Height / Eye Height | `5.5` / `4.5` | Standard R15 first-person capsule (`~2.2` dia.) |
| Minimum Clear Doorway (W × H) | `5.0 × 8.5` | Standard double front door: `8.0 × 10.0`; loading bay: `14.0 × 12.0` |
| Minimum Walkable Sidewalk / Alley | `8.0` | Main curved promenades: `10.0–18.0`; tight secret alleys: `6.5` min |
| Minimum Interior Corridor / High Ceiling | `7.0` W / `10.0` H | Warehouse & Mill ground floors: `16.0–22.0` H for dramatic indoor climb-out |
| Standard Jump (Vertical / Horizontal Gap) | `7.2` / `14.0–18.0` | Sprint-jump parkour gaps capped at `16.0` unless grapple/wall-run assisted |
| Mantle Grab Envelope | `+2.0` to `+10.5` above takeoff | Marked by chipped limestone, copper brackets, or subtle white chalk edge |
| Wall-Run Panel Spec | Min `20.0` L × `10.0` H | `≤3°` tilt, unobstructed `6.0`-stud outer corridor, clear horizontal brick/wood grain |
| Grapple Anchor Crane / Ring Hook | `2.5` dia. brass/verdigris pulley | `24–42` studs horizontal span, zero overhanging eaves inside swing arc |
| Street Lamp Climb Spec | `14.0` H cast-iron gooseneck | Crossbar rungs at `+7.0` & `+12.0`, lantern bracket perch at `+13.5` |
| Stair Walk Slope | `rise:run ≤ 1:1.6` (`≤32°`) | Grand terraces `≤26°`; smooth collision wedges (`CanCollide=true`) |

### 1.3 Strict Architectural & Geometry Rules (Zero-Defect Standard)
Every single asset built in `6gen2` must pass these 9 invariants before merging:
1. **Zero Clipping:** No street prop, maple trunk, fence post, lamp base, balcony rail, tram bogie wheel, or building cornice intersects another solid mesh unintentionally. Maintain explicit clearance zones on stairs, doorways, tracks, and swing arcs.
2. **Zero Z-Fighting:** Coplanar overlapping faces are strictly forbidden. Layered architectural relief (plinths, belt courses, window frames, mullions, sills, pilasters, poster boards, crosswalk slabs, iron rails, tie plates, leaf drifts) must offset by **`≥ 0.15` studs** (hard floor `0.05` studs).
3. **Zero Void Gaps on Walkways:** Every cobblestone segment, curved ramp turn, bridge approach, balcony seam, and viaduct arch deck overlaps its neighbor underneath or terminates against a solid curb/retaining wall with **zero sky-sliver cracks**.
4. **Solid Watertight Walls & Floors:** Exterior masonry walls minimum **`2.5–4.0` studs thick** (interior walls `1.5–2.0`, viaduct piers `10.0`, lock chamber retaining walls `4.0–6.0`, vault ceiling under canal bed **`5.0` studs minimum solid brick**). Corners wrap with `+0.5`-stud overlapping pilasters; floor slabs extend `+1.0` stud into surrounding walls.
5. **Symmetrical, Proportional Facades:** Windows align on clean vertical bays and floor datums, recessed `0.6–0.9` studs behind solid mullions, lintels, and projecting sills (`+0.35` studs). Ground floors are solid habitable masonry with recessed stoops, real framed doorways, and non-hollow entry vestibules — never floating stilts or blank stretched cubes.
6. **Smooth Ramps / Sloped Stairs:** All stairs use one continuous `WedgePart` / angled collision ramp beneath non-colliding decorative stepped treads (`CanCollide = false`, recessed flush inside the visual envelope) so first-person movement glides smoothly at full speed without catching toes or camera jitter.
7. **Defined Parkour Affordances:** Every climbable pipe, chalked ledge, gooseneck lamp, exterior Montreal iron stair, wall-run brick frieze, and brass grapple ring follows one consistent diegetic visual grammar (warm rubbed brass, chipped whitewash, iron hand-brackets) — readable instantaneously against cool matte brick/stone.
8. **Dual Circulation (Citizen-Walkable + Parkour):** Every major district is reachable via realistic, continuous **normal citizen-walkable streets, sidewalks, stoops, footbridges, and stairs** — *never* requiring parkour to traverse the city — while rooftop leaps, lamp-climbs, wall-runs, and grapple cranes offer exhilarating high-speed shortcuts above them.
9. **Non-Grid Organic Composition:** No right-angle Manhattan blocks. Streets bend gently along the curved canal shoreline and terraced cliff contours (rotations of `±8°`, `±15°`, `±22°`), with varied roofline elevations, staggered Bay-and-Gable setbacks, arched bridge transitions, and framed sightline pockets.

---

## 2. The 30-Second Mind-Blowing Intro

**Spawn Point:** `(-6, 32.0, +154)` — **South Customs Belvedere Overlook**, facing North (`0°`, toward `(0, 42, -20)`). Eye height `Y = +36.5`.

### Verified First-Frame Composition & Sightline Math
From eye `(-6, 36.5, +154)` looking North across the autumn basin, **all four iconic hero landmarks align unobstructed in one golden-dusk frame**:

| Time / Beat | Landmark & Ray Check | What the Player Sees & Hears |
|---|---|---|
| **0–3 s (Wake & Frame)** | **Crack in Time** at `(+4, 35.5, +144)` | Player stands on a cantilevered iron-and-limestone viewing platform flanked by crimson sugar maple branches. Eleven studs ahead-right on a bronze astrolabe plinth hovers a **glowing amber-cyan Crack in Time**, softly humming and bending falling maple leaves upward. Directly ahead lies a low riveted iron balustrade overlooking the entire vertical valley. |
| **3–8 s (The Reveal)** | **Roaring Waterfall + Cascading Mills** (`X = -98..-64`, crest `Y = +74` at `Z = -84`) | Ray passes over viaduct deck at `Y = +53.6` (clearing parapet `Y = +52.5`!) while middle falls (`-72, +24, -12`) frame cleanly *through* **Arch C (`X = -53..-31`)**! Foam mists catch low WSW golden sunlight (`elevation 19°`, `azimuth 235°`). Three stepped timber waterwheels visibly churn beside the falls. |
| **8–16 s (Motion Across the Center)** | **Double-Decker Tram No. 1908 on Brick Viaduct** (`Z = +46`, Deck `Y = +48.0`) | Emerging from the West Brick Station Tower at `t = 2 s` moving `+X` at `16` studs/s, the crimson-and-cream double-decker tram glides across the horizontal center of the viewport right across the **`42`-stud Central Canal Arch (`X = -21..+21`)**! Overhead catenary sparks crackle gently, its brass bell tolls twice, and you can literally see passengers' empty glowing cabin benches and its spiral rear stair. |
| **16–22 s (The North Weenie)** | **Dominion Exchange Clocktower** (`(0, +38..+145, -110)`) | Sightline ray crosses `Z = +46` at `X = -3.5` (centered cleanly inside Arch D!) and `Y = +59.2` (for the clock chamber at `Y = +92`). Above the tram roof, the symmetrical buff-sandstone spire, four glowing amber clock faces showing **`11:55`**, filigree iron belfry, and verdigris copper apex pierce golden mist. |
| **22–30 s (Immediate First Route)** | **Curved Belvedere Descent Ramp** `(-12, 32, +144) → (-32, 20, +116) → (-28, 0, +78)` | A broad curved stone-and-iron promenade lined with warm glowing gooseneck lamps, fallen crimson leaf drifts, and a fluttering strike banner sweeps unmistakably left-and-down into the West Cobblestone Quay right beside the wet oak Lock Gates and bobbing lantern boat. **Alt Route (Replay):** A gleaming brass grapple pulley hangs at `(+22, +38, +126)` swinging directly toward East Row rooftops. **Sandbox Hub:** Beside the Crack in Time at `(+14, 32, +148)` stands the ornate **Royal Exhibition Pavilion Archway** leading instantaneously to **Labs 1–5**. |

---

## 3. Expanded Quarter: "St. Laurent Lock Quarter" — 5 Vertical Layers

```mermaid
flowchart TB
    L4["Layer 4 (Y=68 to 145): Dominion Exchange Clocktower Spire & Belfry"]
    L3["Layer 3 (Y=40 to 68): Tram Viaduct, Twin Station Towers, Rooftops & Grapple Cranes"]
    L2["Layer 2 (Y=18 to 40): Waterfall, 3 Cascading Mills, Dominion Terrace & Warehouse Interior"]
    L1["Layer 1 (Y=0 to 18): Cobblestone Quays, Bay-and-Gable Houses, Montreal Plexes & Lock"]
    L0["Layer 0 (Y=-28 to 0): Lower Canal Waterway, Edinburgh Vaults & Miners' Cellar"]

    L4 --- L3
    L3 --- L2
    L2 --- L1
    L1 --- L0
```

### 3.1 Layer 0 (`Y = -28` to `0`): Canal Waterway & Edinburgh Vaults
- **Lower Canal South Basin (`X = -18..+18` curving to `-8..+28` at `Z = +172`):** Navigable water at `Y = -5.0`, sloped masonry banks, stone bed at `Y = -12.0`, wooden mooring bollards, coiled hemp ropes, subtle golden reflections of streetlamps & maple leaves.
- **Lock Chamber (`X = -16..+16, Z = +20..+68`, `48 × 32` studs):** Centered straight underneath **Central Viaduct Arch D (`Z = +46`)**. South Mitre Lock Gate at `Z = +68`, North Mitre Lock Gate at `Z = +20` (double-leaf timber-and-riveted-iron gates swinging open when water equalizes). Interactive side sluice paddles raise/lower water between **`Y = -5.0` and `Y = +8.0`** — lifting a playable brass-lantern canal skiff cleanly up to the **Upper Canal Basin (`Z = +20..-54`, water `Y = +8.0`, bed `Y = +1.0`)**.
- **Edinburgh Vaults Underground Stone Cistern (`X = +32..+118, Z = -40..+102`, Floor `Y = -28.0`, Vault Crown `Y = -12.0`):** Strictly east of the canal cut (`X ≥ +32`, leaving `10+` studs of solid limestone separation from the canal wall!). Groined brick barrel arches, damp mineral stalactites, echoing drips, and rusted coal-tram tracks.
  - **Hydro-Voltaic Puzzle Chamber (`X = +36..+72, Z = +4..+52`):** Ankle-deep conductive water (`Y = -27.2`) surrounding raised dry flagstone islands (`Y = -25.5`). Player operates two brass wall sluices to stop a leaking culvert spray, uses the *Levitator* to slide two heavy iron coal-grates across floor channels to bridge exposed copper busbars, and routes current from an overhead substation cable without shocking themselves — energizing the **East Station Freight Lift** and unlocking the heavy vault door to the secret cellar.
  - **Union Miners' Secret Meeting Cellar (`X = +72..+114, Z = +54..+92`, Dry Floor `Y = -24.0`, Ceiling `Y = -12.0`):** Warm hidden lantern sanctuary with long plank table, mimeograph press printing strike leaflets, chalked map of the Clocktower's basement tunnels, brass lockbox holding the **Union Charter Key**, and a tight **secret wooden spiral stair climbing behind a brick hearth directly into Montreal Plex #3 (`Y = 0`)**.
  - **Under-Canal Inverted Brick Siphon (`X = -48..+32, Z = +74..+86`, Floor `Y = -26.0`, Arch Ceiling `Y = -17.0`):** Clear **`5.0` studs of solid brick masonry beneath the canal bed (`Y = -12.0`)**! Connects the East Vaults to the **West Quay Cistern Wellhouse (`-48, 0, +72`)** for a stunning cross-river shortcut.

### 3.2 Layer 1 (`Y = 0` to `18`): Lower Cobblestone Streets & Canal Towpath
- **West Quay Promenade ("Rue des Meuniers"):** Organic curved cobble street (`12–16` studs wide) curving down from Spawn Belvedere (`-32, +20, +116` → `-28, 0, +78` → passes under **Arch C** `X = -53..-31` at `Z = +46` → climbs softly northward `-26, +6, +12` → `-32, +16, -24`).
- **East Quay Promenade ("King Edward Wharf"):** Curving east cobble wharf (`14–18` studs wide): `(+30, 0, +138)` → `(+34, 0, +88)` → passes under **Arch E** `X = +31..+55` at `Z = +46` → `(+36, +4, +14)` → bends up **Parliament Crescent** to `(+62, +18, -22)`.
- **South Cast-Iron Hogback Footbridge (`Z = +102, X = -24..+26`):** Landings at `Y = 0`, arched truss crown `Y = +9.5` (clean `14.5`-stud clearance for boats on `Y = -5.0` water!).
- **Toronto Bay-and-Gable Townhouses (West Bank):**
  - South-West Row (`X = -60..-36, Z = +60..+120`, 4 stepped houses angled `±6°` to follow the curve, bases `Y = 0`, eaves `Y = +24`, peaks `Y = +34`).
  - North-West Row (`X = -58..-38, Z = -8..+32`, 2 townhouses bridging into the Lower Dynamo Mill).
  - Architectural DNA: Rusticated limestone plinth (`Y = -1..+3`), warm salmon/ochre Ontario brick, **solid ground floor with real recessed stoop steps, double oak doors & playable foyer vestibules**, symmetrical 2-story polygonal **bay window**, steep slate gable with carved gingerbread bargeboards, brick chimneys, copper eavestroughs.
- **Montreal Plexes (East Bank):**
  - South-East Row (`X = +42..+74, Z = +60..+116`, 3 curved greystone & terracotta-brick triplexes, bases `Y = 0`, cornice parapets `Y = +34`).
  - North-East Row (`X = +38..+58, Z = +4..+32`, 2 narrow storefront triplexes — *Boulangerie St-Denis* & *Quincaillerie Dominion* — **Plex #3** houses the false-hearth trapdoor down to the Miners' Cellar!).
  - Architectural DNA: Iconic **external black wrought-iron curved & switchback staircases** climbing cleanly from cobblestone sidewalk (`Y = 0`) to recessed 2nd-floor loggia (`Y = +12`) and cantilevered 3rd-floor balcony (`Y = +23`), pressed-tin roof cornices, flat tar roofs doubling as rooftop parkour runways.
- **Grounded Street Life & Atmosphere:** Cast-iron benches oriented toward the lock, wrought-iron spear-tip fences on limestone curbs, riveted cylindrical trash bins, glowing amber gooseneck lamps (`14.0` studs H, climbable!), `18+` painterly **Autumn Sugar Maple trees** (layered crimson/orange/amber crowns) with **ankle-high combustible fallen leaf piles**, timber poster kiosks carrying *1920 General Strike & Clocktower Jubilee* bills, apple crates, milk cans, cast-iron hydrants, newsstand awning.

### 3.3 Layer 2 (`Y = 18` to `40`): Waterfall, Cascading Water Mills, Upper Terraces & Warehouse Interior
- **Four-Stage Roaring Waterfall (`X = -114..-58, Z = -108..+58`):**
  - *Tier 1 Headwaters Gorge* (`Y = +74`, `X = -104..-66, Z = -108..-84`): Dramatic granite cliff lip framed by dark pines & crimson maples.
  - *Tier 2 Upper Cascade Shelf* (`Y = +42`, `X = -106..-62, Z = -82..-54`): Frothing plunge pool feeding **Upper Grist Mill** flume.
  - *Tier 3 Middle Mist Basin* (`Y = +18`, `X = -98..-52, Z = -46..-16`): Spray lagoon with stepping boulders feeding **Middle Sawmill** wooden raceway.
  - *Tier 4 Lower Tailrace Channel* (`X = -82..-70`, centerline `X = -76`, dropping `Y = +6 → -5` along `Z = -12..+58`): Runs cleanly straight through **Viaduct Arch B (`X = -89..-63`)** into the Lower Canal Basin!
- **Three Cascading Water Mills (Diagonally Stepped Down Beside the Falls):**
  1. **Upper Grist Mill** (`X = -70..-42, Z = -84..-58`, Floor `Y = +38`, Peak `Y = +66`): `16`-stud diameter timber overshot wheel on West wall (`X = -73..-70`). Drives the **Cliffside Quarry Cable Lift** up to Dominion Terrace / Upper Crane.
  2. **Middle Sawmill** (`X = -62..-34, Z = -48..-22`, Floor `Y = +18`, Peak `Y = +46`): `18`-stud diameter breastshot wheel on West wall (`X = -65..-62`). Spinning shaft visible through open timber arches; powers a reciprocating counterweight stone door shortcut!
  3. **Lower Dynamo Mill** (`X = -69..-46, Z = -10..+20`, Floor `Y = +4`, Peak `Y = +31`): `14`-stud undershot iron-rimmed paddle wheel hung on its West facade (`X = -72..-69`) dipping cleanly into the `X = -76` tailrace channel. Glowing teal-amber copper dynamos visible inside.
- **Lockmaster's House (`X = -38..-20, Z = -12..+14`, Floor `Y = +8`, Peak `Y = +26`):** Stone riverside cottage overlooking the Upper Canal Basin (`Y = +8`) with clear interior hydraulic lever bank operating the North/South Lock Gates & Sluice Valves.
- **Dominion Terrace Upper Promenade (`X = -38..+44, Z = -84..-48`, `Y = +34..+38`):** Semicircular limestone belvedere plaza connecting the Upper Grist Mill east to the Warehouse courtyard, crowned by wrought-iron lamps and flanking grand curving staircases stepping down to the Upper Canal towpath (`Y = +10`).
- **Explorable Interior — St. Laurent Freight & Grain Warehouse (`X = +66..+118, Z = -46..+16`):**
  - Massive brick-and-heavy-timber freight hall separated from North-East Montreal Plexes by a clean `8`-stud loading lane (`X = +58..+66`).
  - **Dramatic High Ceilings:** Ground Cargo Floor `Y = +16..+34` (`18`-stud clear height!), open timber Mezzanine & Packing Floor `Y = +34..+50` (`16`-stud clear height!), pitched timber-truss loft peaking `Y = +62`.
  - Arched `14 × 12`-stud cargo door opens onto East Terrace (`X = +66, Z = -18`).
  - **Full Indoor Climb-Out Route:** Smooth sloped wooden freight ramp up to Mezzanine → suspended burlap hoist lift / crate stack → wall-kick brick chimney shaft rising vertically out the **Roof Dormer Skylight (`X = +94, Y = +50, Z = -8`)** directly onto the **Layer 3 Rooftop & Viaduct Approach**! Cutting a counterweight rope inside drops a plank **Drawbridge Shortcut** straight to East Row rooftop (`+58, +34`).

### 3.4 Layer 3 (`Y = 40` to `68`): Pitched Rooftops, Wall-Run Facade, Grapple Cranes & Double-Decker Tram Viaduct
- **Elevated Brick-and-Iron Double-Decker Tram Viaduct (`Z = +35..+57`, `22` studs wide, Rail Deck `Y = +48.0`, Soffit `Y = +44.0`, Parapet Top `Y = +52.5`):**
  - Spans `X = -148..+148` (`296` studs incl. towers; `240` studs open viaduct run; hidden curved brick turnback pockets extend to `X = ±182` behind each tower so the tram enters/exits believably!).
  - Double tracks (Westbound center `Z = +41.5`, Eastbound center `Z = +50.5`, `4.7`-stud gauge steel rails protruding `+0.4` studs cleanly above timber sleepers; **zero z-fighting**). Overhead copper catenary wire at `Y = +67.5` on curved wrought-iron masts every `24` studs.
  - **Exact Pier & Clear Arch Table (`Z = +35..+57`):**
    | Element | X Range (Studs) | Width / Clear Span | Ground / What Passes Below |
    |---|---|---|---|
    | West Junction Station Tower | `-148` to `-120` | `28` W (Z `+32..+60`) | Base `Y=+24`, Platform `Y=+48..+64`, Cupola Apex `Y=+82` |
    | *Arch A (Brick Barrel)* | `-120` to `-99` | `21` clear | West Upper Mill Footpath (`Y=+22`) |
    | Pier 1 | `-99` to `-89` | `10` thick | Rock terrace foundation (`Y=+16`) |
    | *Arch B (Millrace Arch)* | `-89` to `-63` | `26` clear | **Lower Tailrace Channel** centered `X=-76` |
    | Pier 2 | `-63` to `-53` | `10` thick | West bank cutwater (`Y=+2`) |
    | *Arch C (West Promenade)* | `-53` to `-31` | `22` clear | **West Quay Cobblestone Street** (`Y=0`) & Waterfall view |
    | Pier 3 (Canal West Cutwater) | `-31` to `-21` | `10` thick | Canal stone west rim (`Y=-12` footing) |
    | ***Arch D (Grand Central Span)*** | **`-21` to `+21`** | **`42` clear** | **Canal Lock Chamber** (`Z=+20..+68`) + maintenance quays |
    | Pier 4 (Canal East Cutwater) | `+21` to `+31` | `10` thick | Canal stone east rim (`Y=-12` footing) |
    | *Arch E (East Promenade)* | `+31` to `+55` | `24` clear | **East Quay Cobblestone Street** (`Y=0`) |
    | Pier 5 | `+55` to `+65` | `10` thick | East service lane corner (`Y=+2`) |
    | *Arch F (Alley & Crane Arch)* | `+65` to `+89` | `24` clear | East Alley & Warehouse Yard (`Y=+8`) |
    | Pier 6 | `+89` to `+99` | `10` thick | East terrace retaining footing (`Y=+12`) |
    | *Arch G (East Terrace Arch)* | `+99` to `+120` | `21` clear | East Terrace stepped lane (`Y=+18`) |
    | East Exchange Station Tower | `+120` to `+148` | `28` W (Z `+32..+60`) | Base `Y=+20`, Platform `Y=+48..+64`, **Vault Freight Lift**, Apex `Y=+82` |
- **No. 1908 Crimson-and-Cream Double-Decker Tram:**
  - Footprint: **`36.0` L × `9.4` W × `15.8` H** (`+48.4` flanged iron wheels touching rail head → `+50.0` lower saloon floor → `+57.2` lower ceiling → `+57.8` upper deck floor → `+63.8` open-sided roof canopy → **`+64.6` climbable outer roof** with brass bow collector touching catenary at `Y = +67.5`).
  - Four bogie wheel pairs visibly seated on the rail crowns; **real open rear spiral iron staircase** linking Lower Saloon to Upper Deck; warm interior tungsten lamps, wood-slat benches, transparent window glass, interactive brass pull-bell, and smooth stop/dwell cycle (`4 s` station dwell, `16` studs/s cruise!).
- **Rooftop Parkour Network, Wall-Run Facade & Grapple Cranes:**
  - **Warehouse Exterior Wall-Run Facade:** West brick wall of St. Laurent Warehouse (`X = +66, Z = -42..+14, Y = +38..+48`) — continuous `56`-stud two-stage whitewash-and-iron-bracket wall-run strip leading southward onto a cantilevered **Timber Hoist Balcony (`X = +58, Y = +46, Z = +18`)**.
  - **3 Rotating Brass/Iron Jib Grapple Cranes** (pulley hook rings clearly hanging in open air):
    - *Crane #1 (South-East Overlook Shortcut)*: Hook at `(+22, +38, +126)` — swings from Spawn Belvedere straight to Montreal Plex Roofs (`+46, +34, +96`).
    - *Crane #2 (Canal Crossing)*: Hook at `(-38, +60, +16)` — swings from Tram Roof / West Viaduct edge straight over the tailrace to Middle Sawmill roof (`-48, +46, -24`).
    - *Crane #3 (Upper Gorge / Clocktower Approach)*: Hook at `(+18, +62, -24)` — swings from Warehouse Hoist / Tram East Roof directly onto **Dominion Terrace Upper Balcony (`+20, +42, -56`)**.
  - **West Roofline Traverse:** Steep Bay-and-Gable pitched slate roofs (`Y = +34`) feature weathered wooden snow-guard catwalk planks → Lower Dynamo Mill roof (`+31`) → Middle Sawmill (`+46`) → Upper Grist Mill (`+58`) → **Iron Suspension Footbridge** (`X = -42..-18, Z = -68, Y = +56`) linking straight to Clocktower West Portico Terrace!

### 3.5 Layer 4 (`Y = 68` to `145`): Grand Symmetrical Clocktower Weenie — "Dominion Exchange Spire"
Centered cleanly at **`(X = 0, Z = -110)`** on the **Acropolis Stone Bastion (`X = -32..+32, Z = -138..-82, Y = +38..+44`)**.

| Tier | Y Range (Studs) | Footprint (W × D) | Architectural & Gameplay Features |
|---|---|---|---|
| **Portico Base & Grand Hall** | `+38` to `+68` | `36 × 36` (`X∈[-18,+18], Z∈[-128,-92]`) | 4 symmetrical Gothic-Victorian limestone arch portals (`12 × 16`), corner buttress turrets. Playable interior **Pendulum & Gear Winding Stair** — giant swinging brass pendulum (`2.0 s` period!) acts as a diegetic loop heartbeat & moving vertical platform. |
| **Main Banded Clock Shaft** | `+68` to `+92` | `26 × 26` | Buff Credit-Valley sandstone & red-brick banded quoins, narrow vertical lancet windows, projecting `+0.5`-stud limestone stringcourses. |
| **Illuminated Clock Chamber** | `+92` to `+112` | `28 × 28` + `36 × 36` outer balcony | Four `16`-stud-dia. glowing amber-opal glass clock faces (N/S/E/W) whose brass hands sweep **in exact sync with the 5-Minute Time Loop (`11:55 → 12:00`)**! Outer iron observation balcony (`Y = +92`) features a winchable escape ladder down toward Dominion Terrace. |
| **Victorian Ironwork Belfry** | `+112` to `+124` | `20 × 20` | Open filigree cast-iron arches housing the **Grand Dominion Carillon Bell** (tolls every 60 s and triggers the temporal reset harmonic), 360° panoramic brass telescope overlooking waterfall, mills, tram viaduct, lock, and autumn rooftops. |
| **Verdigris Copper Spire & Finial** | `+124` to `+145` | Octagonal taper → `0.5` | Steep oxidized turquoise-green copper standing-seam spire (`+124..+140`), gilded wrought-iron scrollwork lantern & maple-leaf wind-vane crowning **`Y = +145.0`**. |

---

## 4. Exact Coordinate Blueprint — Summary Table (Studs)

| Zone / Asset | X Min .. X Max | Y Min .. Y Max | Z Min .. Z Max | Notes / Orientation |
|---|---|---|---|---|
| **Spawn Customs Belvedere** | `-18` .. `+18` | `+24` .. `+38` | `+140` .. `+164` | Floor `Y=+32.0`, Crack in Time `(+4, +35.5, +144)`, Hub Arch `(+14, +32, +148)` |
| **South Belvedere Descent Ramp** | `-40` .. `-10` | `0` .. `+32` | `+78` .. `+148` | Curved smooth stone ramp (`≤24°`) down to West Quay |
| **Lower Canal South Basin** | `-18` .. `+28` | `-12` .. `-5` (W) | `+68` .. `+176` | Gentle curve east south of `Z=+100` |
| **Canal Lock Chamber** | `-16` .. `+16` | `-12` .. `+10` | `+20` .. `+68` | Water rises `-5.0 ↔ +8.0`; South Gate `Z=+68`, North Gate `Z=+20` |
| **Upper Canal Basin** | `-18` .. `+18` | `+1` .. `+8` (W) | `-54` .. `+20` | Navigable upper reach north of Lock |
| **South Hogback Footbridge** | `-24` .. `+26` | `0` .. `+9.5` | `+98` .. `+106` | `14.5`-stud boat clearance over `Y=-5` |
| **Edinburgh Vaults (Main Cistern)** | `+32` .. `+118` | `-28` .. `-12` | `-40` .. `+54` | Hydro-Voltaic Puzzle `+36..+72, Z=+4..+52` |
| **Union Miners' Meeting Cellar** | `+72` .. `+114` | `-24` .. `-12` | `+54` .. `+92` | Secret trapdoor stair up to Plex #3 hearth (`+78, 0, +66`) |
| **Under-Canal Brick Siphon** | `-48` .. `+32` | `-26` .. `-17` | `+74` .. `+86` | Solid `5`-stud brick roof under `-12` canal bed |
| **West Quay Street ("Rue des Meuniers")** | `-53` .. `-22` | `0` .. `+16` | `-24` .. `+118` | Passes cleanly under Arch C (`-53..-31`) |
| **East Quay Street ("King Edward Wharf")** | `+22` .. `+62` | `0` .. `+18` | `-22` .. `+142` | Passes cleanly under Arch E (`+31..+55`) |
| **SW Toronto Bay-and-Gable Row (×4)** | `-60` .. `-36` | `0` .. `+34` | `+60` .. `+120` | Angled `±6°` non-grid curve; solid foyers & bays |
| **NW Toronto Bay-and-Gable Row (×2)** | `-58` .. `-38` | `0` .. `+34` | `-8` .. `+32` | Clear `3+`-stud gap from viaduct edge `Z=+35` |
| **SE Montreal Plex Row (×3)** | `+42` .. `+74` | `0` .. `+34` | `+60` .. `+116` | External curving black wrought-iron stairs |
| **NE Montreal Plex Row (×2)** | `+38` .. `+58` | `0` .. `+34` | `+4` .. `+32` | Bakery #3 hosts secret cellar hearth |
| **Waterfall (4 Tiers + Tailrace)** | `-114` .. `-58` | `-5` .. `+74` | `-108` .. `+58` | Tailrace centered `X=-76` passing through Arch B |
| **Upper Grist Mill** | `-70` .. `-42` | `+38` .. `+66` | `-84` .. `-58` | Overshot wheel West face (`X=-73..-70`) |
| **Middle Sawmill** | `-62` .. `-34` | `+18` .. `+46` | `-48` .. `-22` | Breastshot wheel West face (`X=-65..-62`) |
| **Lower Dynamo Mill** | `-69` .. `-46` | `+4` .. `+31` | `-10` .. `+20` | Undershot wheel `X=-72..-69` in tailrace |
| **Lockmaster's House** | `-38` .. `-20` | `+8` .. `+26` | `-12` .. `+14` | Sluice/Gate master levers |
| **Dominion Terrace Plaza** | `-38` .. `+44` | `+34` .. `+38` | `-84` .. `-48` | Curving overlook below Clocktower |
| **St. Laurent Warehouse (Interior)** | `+66` .. `+118` | `+16` .. `+62` | `-46` .. `+16` | Wall-run facade `X=+66`; skylight climb-out `(+94,+50,-8)` |
| **Tram Viaduct Deck & Arches** | `-148` .. `+148` | `-12` .. `+52.5` | `+35` .. `+57` | Deck `Y=+48.0`, rails `Z=+41.5` & `+50.5`, turnbacks `±182` |
| **West & East Station Towers** | `±120` .. `±148` | `+20` .. `+82` | `+32` .. `+60` | Symmetrical towers; East houses Vault Freight Lift |
| **No. 1908 Double-Decker Tram** | Dynamic (`X`) | `+48.4` .. `+64.6` | `+45.8` .. `+55.2` (EB) | `36 × 9.4 × 15.8`, wheels on rail heads, rear spiral stair |
| **Dominion Exchange Clocktower** | `-32` .. `+32` | `+38` .. `+145` | `-138` .. `-82` | Core shaft centered `(0, -110)` |

---

## 5. Five Connected Sandbox Labs ("Royal Exhibition Pavilion")

To let players and judges test **every MVP mechanic immediately** with zero clutter or draw-call overlap, the **Royal Exhibition Pavilion** sits far east in a sunlit glass-and-iron Crystal Palace conservatory wing (`Ground Datum Y = +100.0`). Enter from **`(+14, +32, +148)`** right beside Spawn Belvedere (instant walk-through Golden Archway Portal) — every Lab links seamlessly back to the **Central Rotunda Hub** AND directly to Spawn.

### 5.1 Pavilion Master Coordinates (Zero Overlap Verified)
| Facility | X Min .. X Max | Z Min .. Z Max | Ceiling Y | Connection to Rotunda |
|---|---|---|---|---|
| **Central Rotunda Hub** | `+484` .. `+556` | `+14` .. `+86` | `+144` | Center `(+520, +100, +50)`, 5 clock-spoke portals + Spawn return |
| **Lab 1: Optics & Heliograph** | `+396` .. `+480` | `-74` .. `+10` | `+130` | Diagonal glass gallery NW corner (`+494,+24 → +474,+6`) |
| **Lab 2: Chemistry & Destruction** | `+560` .. `+664` | `-74` .. `+18` | `+130` | Diagonal glass gallery NE corner (`+546,+24 → +566,+12`) |
| **Lab 3: Parkour & Verticality** | `+396` .. `+490` | `+94` .. `+194` | `+196` | Diagonal glass gallery SW corner (`+494,+76 → +482,+100`) |
| **Lab 4: Water, Locks & Mills** | `+550` .. `+654` | `+94` .. `+194` | `+146` | Diagonal glass gallery SE corner (`+546,+76 → +558,+100`) |
| **Lab 5: Armory & City Museum** | `+476` .. `+564` | `+204` .. `+286` | `+128` | Straight South Glass Promenade (`X∈[+508,+532], Z∈[+86,+204]`) |

*(Clear exterior air gaps: `80` studs Lab 1–Lab 2; `84` studs Lab 1–Lab 3; `76` studs Lab 2–Lab 4; `18` studs between South Promenade and Labs 3/4; `10` studs north of Lab 5.)*

### 5.2 Lab 1: Optics & Heliograph Lab (`84 × 84 × 30`)
- **Primary Light Shaft:** Roof oculus heliostat turret at `(+438, +128, -60)` projects a crisp collimated sunlight beam southward along the marble test floor.
- **Station A — Flat & Curved Mirrors (`X = +404..+434, Z = -52..-18`):** 3 flat rotatable brass pedestal mirrors, 1 concave focusing mirror (converges beam to burn point), and 1 convex spreading mirror (illuminates wide sensor strip) on indexed turntables (`E` or shot-nudge to rotate; diegetic degree ticks on base).
- **Station B — Focusing & Spreading Lenses (`X = +440..+474, Z = -52..-18`):** Sliding brass rail tracks holding a biconvex focusing lens (ignites a suspended dry pine target) and a biconcave spreading lens (simultaneously lights 3 spaced photocell crystals).
- **Station C — Stained Glass Colour Filters (`X = +404..+440, Z = -12..+6`):** Sliding lead-came **Crimson, Cobalt, and Amber** church-glass panes; overlapping two panes mixes secondary colours (`Purple`, `Green`, `White`) required by colour-keyed crystal locks.
- **Station D — Diamond Shotgun-Prism Filter (`X = +444..+474, Z = -12..+6`):** Large rotating faceted crystal prism on a brass pedestal. Firing a sunlight beam *or* the player's shot into the facet **splits it into a 7-ray prismatic fan** striking a semicircular arc of `5` crystal resonance receivers and `2` burnable pine stakes simultaneously!
- **Station E — Targets & Burnables:** Replaceable dry pine barricades, oiled hanging crate rope, hay bale, and `6` harmonic crystal chimes unlocking an overhead brass "LAB 1 PASS" indicator lamp (plus wall reset button!).

### 5.3 Lab 2: Chemistry & Destruction Lab (`104 × 92 × 30`)
Divided into **4 curb-separated firing bays** (`3`-stud brick safety curbs) with wall-mounted *RESET BAY* brass levers:
- **Bay A — BotW Fire, Wood & Barrels (`X = +566..+612, Z = -68..-24`):** Stacked dry pine pallets, crimson autumn leaf beds, cloth drapes, rope bridge holding a boulder, **red-hooped black-powder barrels** spaced `8–12` studs for satisfying chain detonations, kerosene lamps, and shelves holding `24` shatterable glass apothecary bottles.
- **Bay B — Metal-and-Water Electricity Circuits (`X = +616..+658, Z = -68..-24`):** Shallow stone test basin (`Y = +97.5` floor, `Y = +99.0` water) crossed by a dry timber observation bridge (`Y = +101.0`). Live copper arc-coil pylon energizes wet floor zones (lethal sparks!) and players slide/levitate **iron conduction blocks** onto sunken brass contact pads to complete circuits lighting a semaphore bank and unsealing an iron test vault.
- **Bay C — Destructible Cover & *F.E.A.R.* Impact Range (`X = +566..+612, Z = -20..+12`):** Plaster-over-lath partitions, brick half-pillars, glass storefront panes, slatted shipping crates, chalk-bag targets, and hanging sheet-steel gongs — tuned for chunky plaster/brick debris, wood splinters, lingering volumetric muzzle smoke, dust blooms, and crisp impact decals.
- **Bay D — Lewis Gun Sandbag Mount & Levitator Rack (`X = +616..+658, Z = -20..+12`):** Curved waist-high (`3.8`-stud) burlap **sandbag firing emplacement** holding a bipod-mountable **Lewis Drum-Mag LMG** aimed downrange at pop-up corrugated tin targets; beside it sits the **Levitator Ordnance Rack** holding `3` riveted iron riot shields, `4` spinning sawmill **steel sawblades** (grab & launch straight into pine dummies!), and `2` heavy steel ballast blocks.

### 5.4 Lab 3: Parkour & Verticality Lab (`94 × 100 × 96` Vertical Glass Tower)
A single **continuous spiral kinetic gauntlet** climbing from **`Y = +100` to `+188`** (`+88` studs vertical climb!), wrapped inside a sunlit glass atrium with forgiving padded mats underneath and glowing brass split-plates `01`–`08`:
1. **`01` Street Curb & Crouch-Slide Gate (`Y = +100`):** Sprinting slide under a `4.0`-stud brick loading bar.
2. **`02` Bay-Window Balcony Step-Up (`Y = +100 → +108`):** Standard jump + mantle ledge introduction.
3. **`03` Twin Gooseneck Lamp Climb (`Y = +108 → +132`):** Two staggered cast-iron streetlamps (`+12` vertical gain each) jumping onto an upper bay sill.
4. **`04` Parallel Wall-Run & Wall-Kick Chute (`Y = +132 → +144`):** `28`-stud-long brick panels spaced `12` studs apart, teaching linked wall-run → kick-transfer → opposite wall-run combo.
5. **`05` Overhead Ledge Mantle Ladder (`Y = +144 → +156`):** Horizontal chalked iron beams at `+4`, `+9`, `+15` offsets.
6. **`06` Double Grapple Anchor Swing (`Y = +156 → +164`):** Two suspended `2.5`-stud brass hoist hooks spanning `36` studs over the atrium floor.
7. **`07` Pitched `40°` Slate Roof Run & Ridge Vault (`Y = +164 → +174`):** Angled gable planks teaching ridge steering & momentum jumps.
8. **`08` Mini-Warehouse Indoor Climb-Out (`Y = +174 → +188`):** Enclosed timber-frame room with high ceiling, interior rafter kick-up, and skylight pop-out onto the **Weenie Bell Summit (`Y = +188`)** — rewarding players with a celebratory brass handbell & fast drop-chute slide back to `01`!

### 5.5 Lab 4: Flowing Water, Locks & Cascading Mills Lab (`104 × 100 × 46`)
Built as a **transparent cutaway glass-and-brick hydraulic apparatus** so players inspect water flow and gear linkages directly:
- **Section A — Sluice Valve Canal Lock & Drivable Boat (`X = +556..+604, Z = +100..+188`):** Lower Basin (`Y = +96.0` water) → playable **`42`-stud glass-walled Lock Chamber** (`Y = +96.0 ↔ +108.0`) → Upper Basin (`Y = +108.0` water). Three clearly labeled brass pedestal wheels (*FILL*, *DRAIN*, *EQUALIZE & OPEN*) operate sliding sluices and double mitre gates. A **drivable brass-lantern timber skiff** docked in the Lower Basin physically rises with the churning water level and steers smoothly through the Upper Gate around a curved scenic loop!
- **Section B — Cascading Waterwheels & Driven Mechanisms (`X = +608..+648, Z = +100..+188`):** Overhead aqueduct trough splits via **2 rotatable wooden diverter paddles** into Left and Right raceways feeding **3 stepped overshot waterwheels (`14`, `16`, and `18` stud dia.)**, visibly coupled via turning iron shafts and leather drive belts to:
  - *Wheel 1* → raises a **Vertical Timber Cargo Lift** (`Y = +100 ↔ +124`).
  - *Wheel 2* → cranks open a **Counterweight Iron Portcullis Gate** revealing a gold museum plaque.
  - *Wheel 3* → drives a **Reciprocating Horizontal Ferry Platform** bridging the upper glass channel.

### 5.6 Lab 5: Armory & City Museum (`88 × 82 × 28`)
- **North Gallery — 8 Weapons & 4 Left-Hand Devices (Velvet-lined brass inspection pedestals, firing-test dummy lane immediately west; exact display labels mapped via `Config`):**
  1. *Enfield No. 2 Break-Action Revolver* (fast-fan precision sidearm)
  2. *Ross Mk. III Bolt-Action Service Rifle* (high-velocity long gun)
  3. *Coach Double-Barrel Trench Shotgun* (breacher / diamond-prism scatter synergy)
  4. *Lewis Drum-Mag LMG* (bipod-mountable suppression weapon)
  5. *St. Laurent Harpoon / Grapple Carbine* (anchor tether / heavy impale)
  6. *Brass Heliograph Lance* (solar-beam projector / optics starter)
  7. *Apothecary Phosphor Mortar* (lobbed chemical fire/oil flasks)
  8. *Clockwork Rivet-Saw Repeater* (ricochet industrial steel discs)
  - *Left-Hand Offhand Device Pedestals:* **Electro-Magnetic Levitator Gauntlet**, **Brass Pocket Lantern / Igniter**, **Pocket Astrolabe (Time-Loop Crack Tuner)**, and **Grapple Wrist-Winch**.
- **East Gallery — Inert Enemy Prototype Alcoves (`6 ft` calibration rulers behind each):**
  1. *Royal Constabulary Automaton* (shield/baton melee)
  2. *Syndicate Pinkerton Rifleman* (cover-seeking marksman)
  3. *Gas-Mask Boiler Sapper* (flammable backpack weakpoint)
  4. *Gilded Clockwork Sentinel* (heavy armoured mini-boss, exposed brass core)
- **Central Hall — Scale Architectural Dioramas (`1:10`–`1:12` under glass cloches, `Y = +103.5` walnut plinths, 360° walkable):**
  1. **Toronto Bay-and-Gable Townhouse** (cutaway brick facade: stoop, foyer, bay window, bargeboard gable)
  2. **Montreal Triplex ("Plex")** (cutaway greystone facade: curved external wrought-iron stairs, flat tar parapet)
  3. **Dominion Exchange Clocktower** (`1:12` vertical cutaway revealing internal gear-stair & swinging pendulum shaft)
  4. **No. 1908 Double-Decker Tram & Viaduct Arch** (`1:10` cutaway: bogie wheels on rails, rear spiral stair, pier cutwater)

---

## 6. Metroidvania Progression & Dark Souls 1 Interconnected Shortcut Graph

The **5-Minute Time Loop** resets the physical world at `12:00` via the Dominion Exchange Carillon Bell. Players retain **knowledge, Crack-in-Time resonance notes, and unlocked loop shortcuts/glyphs**, allowing **three completely independent routes** to the Clocktower Belfry — plus **four signature "WHOA, I'm back here!" loop-back shortcuts**:

```mermaid
flowchart LR
    Spawn["Spawn Belvedere (Y=32)"]
    LabHub["Exhibition Pavilion (Labs 1-5)"]
    Crack["Crack in Time (Loop Anchor)"]

    WQuay["West Quay Street (Y=0)"]
    EQuay["East Quay Street (Y=0)"]
    Footbridge["South Footbridge (Y=0)"]
    LockHouse["Lockmaster's House (Y=8)"]
    Lock["Canal Lock & Boat (Y=-5 to +8)"]
    UpperCanal["Upper Canal Basin (Y=8)"]

    Vaults["Edinburgh Vaults Cistern (Y=-28)"]
    HydroPuz["Hydro-Voltaic Puzzle (Levitator)"]
    Miners["Miners' Secret Cellar (Union Key)"]
    Siphon["Under-Canal Brick Siphon"]
    Wellhouse["West Quay Wellhouse"]

    MidMill["Middle Sawmill (Y=18)"]
    UpperMill["Upper Grist Mill (Y=38)"]
    Warehouse["St. Laurent Warehouse Interior (Y=16 to 50)"]
    WallRun["Warehouse Wall-Run & Hoist (Y=46)"]

    PlexRoof["Montreal Plex Roofs (Y=34)"]
    EastTower["East Station Tower & Freight Lift"]
    WestTower["West Station Tower (Y=48)"]
    Tram["No. 1908 Tram Roof (Y=64)"]

    Terrace["Dominion Terrace (Y=36)"]
    CTBase["Clocktower Portico & Pendulum (Y=38)"]
    CTBalcony["Clock Chamber Balcony (Y=92)"]
    CTBelfry["Carillon Belfry Finale (Y=112)"]

    Spawn --> Crack
    Spawn -->|"Exhibition Arch"| LabHub
    Spawn -->|"Civic Ramp (Default)"| WQuay
    Spawn -.->|"Grapple Crane #1 (Skill Skip)"| PlexRoof

    WQuay <--> Footbridge
    Footbridge <--> EQuay
    WQuay --> LockHouse
    LockHouse -->|"Sluice Levers"| Lock
    Lock -->|"Boat Buoyancy"| UpperCanal
    UpperCanal --> Terrace

    EQuay -->|"Alley Grate / Crowbar"| Vaults
    Vaults --> HydroPuz
    HydroPuz -->|"Power Restored"| Miners
    HydroPuz ==>|"WHOA: Unlock Freight Lift"| EastTower
    Miners ==>|"WHOA: Hearth Trapdoor into Plex #3"| EQuay
    Miners -->|"Union Charter Key"| CTBase
    Vaults --> Siphon
    Siphon ==>|"WHOA: Unlock Wellhouse Gate"| Wellhouse
    Wellhouse --> WQuay

    EQuay -->|"Iron Stairs"| PlexRoof
    EQuay --> Warehouse
    Warehouse -->|"Skylight Climb-Out"| WallRun
    WallRun ==>|"WHOA: Drop Hoist Drawbridge"| PlexRoof
    WallRun --> EastTower

    WQuay -->|"Bay Roofs / Lower Mill"| MidMill
    MidMill -->|"Sawmill Gear Door"| UpperMill
    UpperMill -->|"Suspension Bridge"| Terrace

    EastTower <-->|"Viaduct / Ride Tram"| Tram
    Tram <--> WestTower
    WestTower -->|"Upper Flume Catwalk"| UpperMill
    Tram -.->|"Crane #2 / #3 Grapple Chain"| CTBalcony

    Terrace --> CTBase
    CTBase -->|"Pendulum Stair (Key or Gear)"| CTBalcony
    CTBalcony ==>|"WHOA: Lower Escape Ladder"| Terrace
    CTBalcony -->|"Open Clock Bezel"| CTBelfry
    CTBelfry -.->|"12:00 Bell Reset"| Crack
```

### Summary of the 4 Signature Loop-Back Shortcuts & Skippable Paths
- **Shortcut 1 — Bakery Hearth Trapdoor (`Miners' Cellar Y=-24 → Montreal Plex #3 Y=0`):** Climb a tight brick-lined spiral stair and push open an iron oven false-back inside *Boulangerie St-Denis* — stepping straight back onto East Quay 40 studs from the Lock & Footbridge.
- **Shortcut 2 — West Quay Cistern Wellhouse (`Under-Canal Siphon → West Quay Y=0`):** Emerge safely beneath the canal bed inside a wrought-iron wellhouse right across the street from the Bay-and-Gable townhouses and unlatch its gate from inside.
- **Shortcut 3 — Warehouse Hoist Drawbridge (`Warehouse Skylight Y=+50 → Plex Rooftop Y=+34`):** Kick the counterweighted brass cleat after conquering the interior high-ceiling climb-out to slam a permanent plank bridge down beside the East Station Tower.
- **Shortcut 4 — Clocktower Escape Ladder (`Clock Balcony Y=+92 → Dominion Terrace Y=+36`):** Drop the brass winch ladder from the observation gallery so any future return sprint climbs straight past the swinging pendulum room.
- **Zero Soft-Locks:** Every key-gated door (*Union Charter Key*, *East Freight Lift*, *Sawmill Gear Door*) has an alternate physical traversal path (*Civic Lock Boat*, *Rooftop Grapple Parkour*, or *Warehouse Wall-Run*), ensuring players can beat the 5-minute loop purely through curiosity, mastery, or systemic cleverness.
