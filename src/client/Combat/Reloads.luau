--!strict
--[[
	How each gun is worked, as data. Checked against the manuals' order of operations:
	  C96      bolt held open; ten-round strip stood in the guide; thumb strokes the rounds down; strip pulled, bolt shuts.
	  MP 18    catch, drum out to the LEFT, new drum in from the left; cocking handle back. Open bolt, so it stays back.
	  Thompson catch, box falls, new box up its rails and slapped home; knob on TOP drawn back. Open bolt.
	  1897     shells thumbed into the port underneath and pushed FORWARD up the tube; the slide cocks the hammer.
	  Ross     straight pull, no lift; five-round charger pressed down; charger flicked out; bolt pushed straight home.
	  Lewis    latch, pan lifted off its post, full pan seated until it clicks; cocking handle back. Open bolt.

	Time runs in phases: a magazine is 0-1 (until it seats) then 1-2 (working the bolt); a clip or shell is 0-1 (getting
	ready), 1-2 (rounds going in; repeats for each shell), 2-3 (closing the action). Keys are { phase, CFrame, ease }.
	Hands name an anchor: a place on the gun that may ride on a moving group.
]]
export type Key = { any } -- { phase, CFrame, ease? } or { phase, anchor }
export type Anchor = { at: Vector3, group: string? }
export type Cue = { any } -- { phase, sound, jolt? }
export type Action = {
	pose: { Key },
	groups: { [string]: { Key } },
	shown: { [string]: { { number } } }?, -- groups drawn only between these phases
	hidden: { [string]: { { number } } }?, -- groups not drawn between these phases
	left: { Key }?,
	right: { Key }?,
	cues: { Cue },
	tossed: { { any } }?, -- { phase, group, velocity in view space }
	eject: number?, -- phase at which the spent case leaves
}

local V = Vector3.new
local REST = CFrame.new()

local function K(x: number, y: number, z: number, rx: number?, ry: number?, rz: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end

local Reloads = {}

-- Where the gun is brought to be reloaded: right, up, back from where it is carried.
Reloads.present = {
	mauser = V(-0.22, 0.2, -0.3), akimbo = V(-0.28, 0.2, -0.3), mp18 = V(-0.12, 0.14, -0.6), annihilator = V(-0.12, 0.12, -0.6),
	trenchgun = V(-0.12, 0.14, -0.6), ross = V(-0.2, 0.16, -0.75), lewis = V(-0.12, 0.16, -0.65),
} :: { [string]: Vector3 }

-- Places the hands go, in gun space. "fore" and "grip" come from the gun's own spec.
Reloads.anchors = {
	mauser = { clip = { at = V(-0.05, 0.42, -0.24), group = "clip" }, thumb = { at = V(-0.02, 0.6, -0.27), group = "rounds" } },
	mp18 = { mag = { at = V(-0.56, 0.18, -0.74), group = "mag" }, bolt = { at = V(0.16, 0.1, -0.8), group = "bolt" } },
	annihilator = { mag = { at = V(-0.05, -0.34, -0.4), group = "mag" }, bolt = { at = V(-0.04, 0.25, -0.31), group = "bolt" } },
	trenchgun = { shell = { at = V(-0.05, -0.18, -0.22), group = "shell" } },
	ross = {
		clip = { at = V(-0.06, 0.42, -0.22), group = "clip" }, thumb = { at = V(-0.02, 0.5, -0.28), group = "rounds" },
		bolt = { at = V(0.17, 0.06, -0.03), group = "bolt" },
	},
	lewis = { mag = { at = V(-0.26, 0.17, -0.28), group = "mag" }, bolt = { at = V(0.16, 0.01, -0.26), group = "bolt" } },
} :: { [string]: { [string]: Anchor } }
Reloads.anchors.akimbo = Reloads.anchors.mauser

local mauser: Action = {
	pose = {
		{ 0, REST }, { 0.3, K(-0.24, 0.1, 0.1, 10, 24, -16), "snap" }, { 0.85, K(-0.25, 0.11, 0.1, 9, 24, -15) },
		{ 1, K(-0.25, 0.08, 0.1, 6, 24, -15), "in" }, { 2, K(-0.25, 0.05, 0.11, 3, 23, -14) },
		{ 2.25, K(-0.24, 0.13, 0.1, 13, 22, -18), "snap" }, { 2.55, K(-0.2, 0.08, 0.06, 4, 16, -8), "in" }, { 3, REST },
	},
	groups = {
		bolt = { { 0, REST }, { 0.12, REST }, { 0.26, K(0, 0, 0.17), "snap" }, { 2.42, K(0, 0, 0.17) }, { 2.55, REST, "in" } },
		clip = {
			{ 0, K(-0.5, -0.5, 0.2, 0, 0, 50) }, { 0.45, K(-0.5, -0.4, 0.2, 0, 0, 50) }, { 0.82, K(0, 0.16, 0) }, { 0.95, REST, "in" }, { 2.1, REST },
			{ 2.3, K(-0.1, 0.4, 0, 0, 0, 10), "snap" }, { 2.4, K(-0.5, 0.5, 0.1, 0, 0, 70) },
		},
		rounds = {
			{ 0, K(-0.5, -0.5, 0.2, 0, 0, 50) }, { 0.45, K(-0.5, -0.4, 0.2, 0, 0, 50) }, { 0.82, K(0, 0.16, 0) }, { 0.95, REST, "in" },
			{ 1.08, REST }, { 1.9, K(0, -0.42, 0), "press" },
		},
	},
	shown = { clip = { { 0.4, 2.34 } }, rounds = { { 0.4, 1.95 } } },
	left = {
		{ 0, "fore" }, { 0.36, "belt" }, { 0.46, "clip" }, { 0.95, "clip" }, { 1.1, "thumb" }, { 1.95, "thumb" }, { 2.1, "clip" }, { 2.36, "clip" }, { 2.85, "fore" },
	},
	cues = { { 0.14, "boltBack", 0.6 }, { 0.9, "clipIn", 0.8 }, { 1.1, "rounds" }, { 2.16, "clipOut" }, { 2.53, "boltHome", 1.4 } },
	tossed = { { 2.32, "clip", V(-9, 12, -4) } },
}

local ross: Action = {
	pose = {
		{ 0, REST }, { 0.22, K(-0.14, 0.12, 0.12, 8, 16, -14), "snap" }, { 0.36, K(-0.14, 0.1, 0.2, 5, 16, -15), "in" },
		{ 1, K(-0.17, 0.1, 0.16, 4, 18, -16) }, { 2, K(-0.17, 0.05, 0.17, 1, 18, -15) }, { 2.2, K(-0.16, 0.13, 0.15, 9, 16, -18), "snap" },
		{ 2.55, K(-0.1, 0.08, 0.02, 2, 10, -8), "in" }, { 3, REST },
	},
	groups = {
		bolt = { { 0, REST }, { 0.18, REST }, { 0.34, K(0, 0, 0.36), "snap" }, { 2.3, K(0, 0, 0.36) }, { 2.52, REST, "in" } },
		clip = {
			{ 0, K(-0.5, -0.6, 0.3, 0, 0, 50) }, { 0.5, K(-0.5, -0.5, 0.3, 0, 0, 50) }, { 0.84, K(0, 0.18, 0) }, { 0.96, REST, "in" }, { 2.06, REST },
			{ 2.22, K(0.1, 0.35, 0, 0, 0, -20), "snap" },
		},
		rounds = {
			{ 0, K(-0.5, -0.6, 0.3, 0, 0, 50) }, { 0.5, K(-0.5, -0.5, 0.3, 0, 0, 50) }, { 0.84, K(0, 0.18, 0) }, { 0.96, REST, "in" },
			{ 1.1, REST }, { 1.9, K(0, -0.3, 0), "press" },
		},
	},
	shown = { clip = { { 0.46, 2.24 } }, rounds = { { 0.46, 1.95 } } },
	left = { { 0, "fore" }, { 0.42, "belt" }, { 0.5, "clip" }, { 0.96, "clip" }, { 1.1, "thumb" }, { 1.95, "thumb" }, { 2.08, "clip" }, { 2.24, "clip" }, { 2.5, "fore" } },
	right = { { 0, "grip" }, { 0.16, "bolt" }, { 0.4, "bolt" }, { 0.6, "grip" }, { 2.05, "grip" }, { 2.28, "bolt" }, { 2.56, "bolt" }, { 2.85, "grip" } },
	cues = { { 0.2, "rossBack", 1 }, { 0.92, "clipIn", 0.8 }, { 1.12, "rounds" }, { 2.1, "clipOut" }, { 2.5, "rossHome", 1.6 } },
	tossed = { { 2.22, "clip", V(7, 13, 2) } },
}

local mp18: Action = {
	pose = {
		{ 0, REST }, { 0.14, K(-0.1, 0.16, 0.12, 7, 20, -14), "snap" }, { 0.3, K(-0.06, 0.15, 0.12, 5, 14, -20), "snap" },
		{ 0.62, K(-0.1, 0.17, 0.12, 8, 22, -14) }, { 0.94, K(-0.1, 0.17, 0.12, 7, 22, -13) }, { 1, K(-0.02, 0.16, 0.13, 5, 12, -8), "snap" },
		{ 1.2, K(-0.08, 0.14, 0.1, 5, 12, 6) }, { 1.5, K(-0.07, 0.11, 0.2, 2, 12, 8), "snap" }, { 2, REST },
	},
	groups = {
		mag = {
			{ 0, REST }, { 0.17, REST }, { 0.32, K(-0.5, -0.04, 0, 0, 0, 4), "snap" }, { 0.44, K(-0.75, -0.8, 0.2, 0, 0, 40), "in" },
			{ 0.56, K(-0.7, -0.7, 0.15, 0, 0, 25) }, { 0.84, K(-0.3, 0, 0) }, { 0.98, REST, "in" },
		},
		bolt = { { 0, REST }, { 1.22, REST }, { 1.48, K(0, 0, 0.42), "snap" }, { 2, K(0, 0, 0.4) } },
	},
	hidden = { mag = { { 0.43, 0.54 } } },
	left = { { 0, "fore" }, { 0.13, "mag" }, { 0.42, "mag" }, { 0.49, "belt" }, { 0.56, "mag" }, { 1.02, "mag" }, { 1.3, "fore" } },
	right = { { 1, "grip" }, { 1.2, "bolt" }, { 1.52, "bolt" }, { 1.8, "grip" } },
	cues = { { 0.12, "magCatch" }, { 0.19, "magOut", 0.8 }, { 0.82, "grab" }, { 0.96, "drumIn", 1.6 }, { 1.26, "boltBack", 1 } },
	tossed = { { 0.42, "mag", V(-5, 1, -2) } },
}

local annihilator: Action = {
	pose = {
		{ 0, REST }, { 0.13, K(-0.16, 0.26, 0.06, 16, 14, -12), "snap" }, { 0.26, K(-0.14, 0.3, 0.06, 22, 12, -8), "snap" },
		{ 0.6, K(-0.17, 0.28, 0.06, 17, 16, -14) }, { 0.92, K(-0.16, 0.26, 0.06, 15, 15, -13) }, { 1, K(-0.14, 0.35, 0.05, 20, 12, -8), "snap" },
		{ 1.25, K(-0.12, 0.12, 0.06, 2, 12, -10) }, { 1.5, K(-0.1, 0.1, 0.14, 0, 10, -9), "snap" }, { 2, REST },
	},
	groups = {
		mag = {
			{ 0, REST }, { 0.15, REST }, { 0.34, K(0, -1.5, 0.1, 10, 0, 4), "in" }, { 0.5, K(-0.2, -0.9, 0.15, 12, 0, 12) },
			{ 0.78, K(0, -0.34, 0) }, { 0.95, REST, "in" },
		},
		bolt = { { 0, REST }, { 1.24, REST }, { 1.46, K(0, 0, 0.26), "snap" }, { 2, K(0, 0, 0.25) } },
	},
	hidden = { mag = { { 0.33, 0.48 } } },
	left = { { 0, "fore" }, { 0.13, "mag" }, { 0.17, "mag" }, { 0.34, "belt" }, { 0.5, "mag" }, { 1, "mag" }, { 1.22, "bolt" }, { 1.5, "bolt" }, { 1.85, "fore" } },
	cues = { { 0.11, "magCatch" }, { 0.16, "magOut" }, { 0.76, "grab" }, { 0.93, "magIn", 1 }, { 0.985, "slap", 1.5 }, { 1.27, "boltBack", 1 } },
	tossed = { { 0.32, "mag", V(1, -14, 0) } },
}

local lewis: Action = {
	pose = {
		{ 0, REST }, { 0.12, K(-0.06, 0.1, 0.16, 5, 8, -8), "snap" }, { 0.3, K(-0.05, 0.05, 0.16, 8, 6, -5) }, { 0.6, K(-0.06, 0.06, 0.16, 5, 9, -10) },
		{ 0.95, K(-0.05, 0.07, 0.15, 6, 8, -8) }, { 1, K(-0.05, 0, 0.16, 1, 8, -7), "snap" }, { 1.25, K(-0.08, 0.08, 0.12, 3, 14, 8) },
		{ 1.5, K(-0.07, 0.06, 0.22, 1, 14, 9), "snap" }, { 2, REST },
	},
	groups = {
		mag = {
			{ 0, REST }, { 0.14, REST }, { 0.26, K(0, 0.2, 0, 8, 0, -4), "snap" }, { 0.44, K(-0.8, 0, 0.4, 0, 0, 40) },
			{ 0.58, K(-0.9, -0.5, 0.4, 0, 0, 30) }, { 0.84, K(-0.04, 0.22, 0.04, 10, 0, 4) }, { 0.97, REST, "in" },
		},
		bolt = { { 0, REST }, { 1.24, REST }, { 1.5, K(0, 0, 0.4), "snap" }, { 2, K(0, 0, 0.38) } },
	},
	hidden = { mag = { { 0.44, 0.56 } } },
	left = { { 0, "fore" }, { 0.11, "mag" }, { 0.43, "mag" }, { 0.5, "belt" }, { 0.58, "mag" }, { 1.04, "mag" }, { 1.35, "fore" } },
	right = { { 1, "grip" }, { 1.2, "bolt" }, { 1.54, "bolt" }, { 1.82, "grip" } },
	cues = { { 0.12, "magCatch" }, { 0.16, "panOff", 0.7 }, { 0.8, "grab" }, { 0.96, "panOn", 1.8 }, { 1.28, "boltBack", 1.1 } },
	tossed = { { 0.43, "mag", V(-7, 3, 2) } },
}

local PORT = K(-0.2, 0.22, 0.1, 20, 20, -50)
local trenchgun: Action = {
	pose = {
		{ 0, REST }, { 0.9, PORT, "snap" }, { 1.5, PORT }, { 1.72, PORT * K(0, 0.015, -0.05, 2, 0, 2), "snap" }, { 2, PORT },
		{ 2.2, K(-0.05, 0.1, 0.02, 10, 6, -4) }, { 2.42, K(-0.04, 0.06, 0.12, 4, 6, -8), "snap" }, { 2.7, K(-0.03, 0.06, 0, 2, 3, -2), "in" }, { 3, REST },
	},
	groups = {
		shell = { { 1, K(-0.3, -0.5, 0.35, 0, 0, 0) }, { 1.38, K(0, -0.06, 0.1) }, { 1.5, K(0, 0, 0.06) }, { 1.74, K(0, 0.06, -0.2), "in" } },
		pump = { { 0, REST }, { 2.2, REST }, { 2.42, K(0, 0, 0.32), "snap" }, { 2.48, K(0, 0, 0.32) }, { 2.66, REST, "in" } },
		hammer = { { 0, REST }, { 2.2, REST }, { 2.42, K(0, 0, 0.03, 30), "snap" } },
	},
	shown = { shell = { { 1.02, 1.74 } } },
	left = { { 0, "fore" }, { 0.8, "belt" }, { 1, "belt" }, { 1.06, "shell" }, { 1.8, "shell" }, { 2, "belt" }, { 2.18, "fore" } },
	cues = { { 1.56, "shell", 0.8 }, { 2.2, "pump", 1.2 } },
}

Reloads.reload = {
	mauser = mauser, akimbo = mauser, mp18 = mp18, annihilator = annihilator, trenchgun = trenchgun, ross = ross, lewis = lewis,
} :: { [string]: Action }

-- Working the action between shots, 0 to 1.
Reloads.cycle = {
	trenchgun = {
		pose = {
			{ 0, REST }, { 0.14, REST }, { 0.36, K(-0.01, -0.02, 0.12, 5, 2, -9), "snap" }, { 0.46, K(-0.01, -0.02, 0.12, 5, 2, -9) },
			{ 0.66, K(0, 0, -0.05, -1, 0, 2), "in" }, { 1, REST },
		},
		groups = {
			pump = { { 0, REST }, { 0.14, REST }, { 0.34, K(0, 0, 0.34), "snap" }, { 0.44, K(0, 0, 0.34) }, { 0.64, REST, "in" } },
			hammer = { { 0, REST }, { 0.16, REST }, { 0.34, K(0, 0, 0.03, 30), "snap" } },
		},
		cues = { { 0.14, "pump", 0.6 }, { 0.62, "none", 1.2 } },
		eject = 0.32,
	},
	ross = {
		pose = {
			{ 0, REST }, { 0.16, K(-0.04, 0.02, 0.02, 4, 6, -8) }, { 0.34, K(-0.04, 0.01, 0.16, 6, 6, -10), "snap" }, { 0.46, K(-0.04, 0.01, 0.14, 5, 6, -10) },
			{ 0.68, K(-0.02, 0, -0.04, 0, 3, -3), "in" }, { 1, REST },
		},
		groups = { bolt = { { 0, REST }, { 0.18, REST }, { 0.34, K(0, 0, 0.36), "snap" }, { 0.46, K(0, 0, 0.36) }, { 0.66, REST, "in" } } },
		right = { { 0, "grip" }, { 0.15, "bolt" }, { 0.68, "bolt" }, { 0.9, "grip" } },
		cues = { { 0.18, "rossBack", 0.8 }, { 0.63, "rossHome", 1.4 } },
		eject = 0.32,
	},
} :: { [string]: Action }

-- How each gun behaves at the instant of firing. `travel` is the bolt's stroke. An open bolt waits at the back while
-- there are rounds to fire and lies forward when it has run dry; the C96 does the opposite.
Reloads.bolt = {
	mauser = { travel = 0.17, open = false, hold = true },
	akimbo = { travel = 0.17, open = false, hold = true },
	mp18 = { travel = 0.4, open = true },
	annihilator = { travel = 0.25, open = true },
	lewis = { travel = 0.38, open = true },
} :: { [string]: { travel: number, open: boolean, hold: boolean? } }

-- What comes out: case length and width, and which way it goes in gun space (right, up, back).
Reloads.case = {
	mauser = { size = V(0.1, 0.036, 0.036), way = V(7, 15, 5) }, akimbo = { size = V(0.1, 0.036, 0.036), way = V(7, 15, 5) },
	mp18 = { size = V(0.07, 0.036, 0.036), way = V(17, 5, 3) }, annihilator = { size = V(0.08, 0.044, 0.044), way = V(16, 7, 3) },
	trenchgun = { size = V(0.22, 0.075, 0.075), way = V(14, 8, 3), hull = true }, ross = { size = V(0.2, 0.044, 0.044), way = V(9, 12, 6) },
	lewis = { size = V(0.2, 0.044, 0.044), way = V(15, -2, 2) },
} :: { [string]: { size: Vector3, way: Vector3, hull: boolean? } }

-- What the shot does to the eye: view punch in degrees, shake, flash size, smoke after it, light.
Reloads.feel = {
	mauser = { punch = 2.2, shake = 0.28, flash = 1.25, smoke = 0.45, light = 7 },
	akimbo = { punch = 1, shake = 0.18, flash = 1, smoke = 0.35, light = 5 },
	mp18 = { punch = 0.8, shake = 0.2, flash = 0.95, smoke = 0.5, light = 5 },
	annihilator = { punch = 0.7, shake = 0.19, flash = 1.05, smoke = 0.5, light = 5 },
	trenchgun = { punch = 5.5, shake = 0.55, flash = 2, smoke = 1.2, light = 11 },
	ross = { punch = 5, shake = 0.5, flash = 1.7, smoke = 1, light = 9 },
	lewis = { punch = 0.9, shake = 0.26, flash = 1.35, smoke = 0.7, light = 7 },
} :: { [string]: { punch: number, shake: number, flash: number, smoke: number, light: number } }

local EASE: { [string]: (number) -> number } = {
	smooth = function(a)
		return a * a * (3 - 2 * a)
	end,
	-- Springs away at once and stops hard: steel let go.
	snap = function(a)
		return 1 - (1 - a) ^ 4
	end,
	["in"] = function(a)
		return a * a * a
	end,
	-- A thumb stroking rounds down: quick, resisted, quick.
	press = function(a)
		return a + math.sin(a * math.pi * 4) * 0.035
	end,
}

local function around(keys: { Key }, t: number): (Key, Key, number)
	local last = keys[1]
	for _, key in keys do
		if key[1] > t then
			return last, key, math.clamp((t - last[1]) / math.max(key[1] - last[1], 1e-4), 0, 1)
		end
		last = key
	end
	return last, last, 1
end

function Reloads.sample(keys: { Key }?, t: number): CFrame
	if not keys then
		return REST
	end
	local a, b, alpha = around(keys, t)
	if a == b then
		return a[2]
	end
	return (a[2] :: CFrame):Lerp(b[2], (EASE[b[3] or "smooth"] or EASE.smooth)(alpha))
end

-- Two anchors and how far between them.
function Reloads.reach(keys: { Key }?, t: number, rest: string): (string, string, number)
	if not keys then
		return rest, rest, 1
	end
	local a, b, alpha = around(keys, t)
	return a[2], b[2], EASE.smooth(alpha)
end

function Reloads.inside(spans: { { number } }?, t: number): boolean
	for _, span in spans or {} do
		if t >= span[1] and t < span[2] then
			return true
		end
	end
	return false
end

return Reloads
