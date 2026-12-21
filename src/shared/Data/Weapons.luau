--!strict
-- Numbers from docs/design/01-gameplay.md section 3. `reserve`, `muzzle`, `recoil` and `spread` are our own starting values.

export type HandClass = "Light" | "Long" | "Heavy" | "Akimbo" | "Left"
export type Mode = "melee" | "semi" | "auto" | "pump" | "bolt" | "beam" | "thrown"
export type Falloff = { from: number, to: number, least: number }
export type Reload = {
	kind: "magazine" | "clip" | "shell" | "cell", -- magazine: all at the end; clip and shell: round by round
	seconds: number, -- magazine: until it seats; clip: the press of a full strip; shell: one shell
	lead: number?, -- getting to the first round: bolt back, strip in its guide, gun rolled over
	cock: number?, -- working the bolt afterwards; a clip always needs it, the others only when they ran dry
}
export type Blast = { full: number, inner: number, least: number, outer: number, fuse: number }
export type Weapon = {
	id: string,
	name: string,
	class: HandClass,
	mode: Mode,
	damage: number,
	pellets: number,
	interval: number, -- seconds between shots
	slamInterval: number?, -- trigger held through the pump
	magazine: number,
	reserve: number,
	reload: Reload?,
	falloff: Falloff?,
	headshot: number,
	muzzle: number, -- studs per World second
	reach: number,
	spread: { hip: number, aim: number, bloom: number }, -- degrees
	runSpread: number?, -- degrees above a walk, for the guns that cannot be fired on the run
	recoil: { up: number, side: number, kick: number, settle: number }, -- degrees, degrees, studs, per second
	aimFov: number?,
	scope: boolean?, -- aiming looks through a telescope
	runSpeed: number?,
	noParkour: boolean?, -- no wall-run, scramble or zip
	pierceBodies: number?,
	pierceWood: number?,
	breaksCover: boolean?,
	unawareKill: boolean?,
	blast: Blast?,
	bounce: number?,
	perSecond: number?,
	mount: { recoil: number, spread: number, rate: number }?, -- rested on cover: shares of the usual recoil, spread and interval
	force: number?, -- how hard a hit throws a person, 1 if absent
	noise: number, -- studs at which Wardens hear it
	model: string,
	upgrades: { string },
}

local PISTOL_FALLOFF: Falloff = { from = 60, to = 150, least = 0.6 }

local Weapons: { [string]: Weapon } = {
	knife = {
		id = "knife", name = "Knife", class = "Light", mode = "melee",
		damage = 50, pellets = 1, interval = 0.5, magazine = 0, reserve = 0,
		headshot = 1, muzzle = 0, reach = 7, unawareKill = true,
		spread = { hip = 0, aim = 0, bloom = 0 },
		recoil = { up = 0.6, side = 1.4, kick = 0, settle = 9 },
		noise = 0, model = "Knife", upgrades = {},
	},
	mauser = {
		id = "mauser", name = "Mauser C96", class = "Light", mode = "semi",
		damage = 28, pellets = 1, interval = 1 / 6, magazine = 10, reserve = 60,
		reload = { kind = "clip", lead = 0.5, seconds = 0.35, cock = 0.35 }, falloff = PISTOL_FALLOFF,
		headshot = 2, muzzle = 1100, reach = 400,
		spread = { hip = 1.1, aim = 0.2, bloom = 0.35 },
		recoil = { up = 1.9, side = 0.5, kick = 0.32, settle = 9 },
		aimFov = 70, noise = 150, model = "Mauser", upgrades = { "akimbo", "shoulder_stock" },
	},
	akimbo = {
		id = "akimbo", name = "Mauser C96 pair", class = "Akimbo", mode = "semi",
		damage = 28, pellets = 1, interval = 1 / 12, magazine = 20, reserve = 80,
		reload = { kind = "clip", lead = 0.6, seconds = 1.2, cock = 0.4 }, falloff = PISTOL_FALLOFF,
		headshot = 2, muzzle = 1100, reach = 400,
		spread = { hip = 2.2, aim = 2.2, bloom = 0.35 },
		recoil = { up = 1.2, side = 0.8, kick = 0.22, settle = 9 },
		noise = 150, model = "Akimbo", upgrades = {},
	},
	mp18 = {
		id = "mp18", name = "MP 18", class = "Long", mode = "auto",
		damage = 18, pellets = 1, interval = 60 / 500, magazine = 32, reserve = 128,
		reload = { kind = "magazine", seconds = 1.25, cock = 0.45 }, falloff = PISTOL_FALLOFF,
		headshot = 2, muzzle = 1000, reach = 400,
		spread = { hip = 1.8, aim = 0.5, bloom = 0.22 },
		recoil = { up = 0.75, side = 0.3, kick = 0.14, settle = 8 },
		aimFov = 68, noise = 150, model = "MP18", upgrades = { "wet_wool_jacket", "ricochet_rounds" },
	},
	annihilator = {
		id = "annihilator", name = "Thompson Annihilator", class = "Long", mode = "auto",
		damage = 15, pellets = 1, interval = 60 / 900, magazine = 20, reserve = 120,
		reload = { kind = "magazine", seconds = 1.0, cock = 0.4 }, falloff = PISTOL_FALLOFF,
		headshot = 2, muzzle = 900, reach = 400,
		spread = { hip = 2.4, aim = 0.9, bloom = 0.3 },
		recoil = { up = 1.15, side = 0.5, kick = 0.12, settle = 6 },
		aimFov = 68, noise = 150, model = "Annihilator", upgrades = { "drum_50", "muzzle_brake" },
	},
	trenchgun = {
		id = "trenchgun", name = "Trench gun", class = "Long", mode = "pump",
		damage = 18, pellets = 10, interval = 0.8, slamInterval = 0.5, magazine = 6, reserve = 24,
		reload = { kind = "shell", lead = 0.22, seconds = 0.36, cock = 0.45 }, falloff = { from = 30, to = 75, least = 0.5 },
		headshot = 2, muzzle = 900, reach = 200, force = 1.8,
		spread = { hip = 3.2, aim = 2.6, bloom = 0 },
		recoil = { up = 4.2, side = 0.8, kick = 0.55, settle = 6 },
		aimFov = 74, noise = 180, model = "TrenchGun", upgrades = { "dragon_shells", "bayonet" },
	},
	ross = {
		id = "ross", name = "Ross rifle", class = "Long", mode = "bolt",
		damage = 110, pellets = 1, interval = 0.9, magazine = 5, reserve = 25,
		reload = { kind = "clip", lead = 0.6, seconds = 0.4, cock = 0.4 },
		headshot = 2, muzzle = 1800, reach = 900, pierceBodies = 1, pierceWood = 2,
		spread = { hip = 2.4, aim = 0.04, bloom = 0 }, runSpread = 4,
		recoil = { up = 3.4, side = 0.5, kick = 0.5, settle = 6 },
		aimFov = 18, scope = true, noise = 300, model = "Ross", upgrades = { "telescopic_sight", "relieved_bolt" },
	},
	lewis = {
		id = "lewis", name = "Lewis gun", class = "Heavy", mode = "auto",
		damage = 38, pellets = 1, interval = 60 / 550, magazine = 47, reserve = 94,
		reload = { kind = "magazine", seconds = 2.1, cock = 0.55 }, falloff = { from = 120, to = 300, least = 0.75 },
		headshot = 2, muzzle = 1300, reach = 500, force = 1.3, pierceBodies = 1,
		mount = { recoil = 0.12, spread = 0.2, rate = 0.78 }, runSpeed = 14, noParkour = true, breaksCover = true,
		spread = { hip = 1.1, aim = 0.35, bloom = 0.18 }, runSpread = 4,
		recoil = { up = 0.6, side = 0.3, kick = 0.2, settle = 7 },
		aimFov = 70, noise = 220, model = "Lewis", upgrades = { "sling", "heat_shroud" },
	},
	bouncer = {
		id = "bouncer", name = "Bouncer", class = "Left", mode = "thrown",
		damage = 120, pellets = 1, interval = 1.0, magazine = 4, reserve = 0,
		headshot = 1, muzzle = 85, reach = 0, bounce = 0.6,
		blast = { full = 120, inner = 4, least = 20, outer = 16, fuse = 3 },
		spread = { hip = 0, aim = 0, bloom = 0 },
		recoil = { up = 0.8, side = 0, kick = 0, settle = 8 },
		noise = 250, model = "Bouncer", upgrades = { "contact_cap", "spiked_shell" },
	},
	heliograph = {
		id = "heliograph", name = "Heliograph", class = "Light", mode = "beam",
		damage = 9, pellets = 1, interval = 0.1, perSecond = 90, magazine = 6, reserve = 0,
		reload = { kind = "cell", seconds = 0 },
		headshot = 1, muzzle = 0, reach = 300,
		spread = { hip = 0, aim = 0, bloom = 0 },
		recoil = { up = 0, side = 0, kick = 0, settle = 8 },
		aimFov = 74, noise = 60, model = "Heliograph", upgrades = { "second_cell", "silvered_barrel" },
	},
}

return Weapons
