--!strict
--!native
-- Northern paint: every surface is brush strokes, drawn here at run time, so there is nothing to upload. A paint is a
-- tile of some thousands of loaded strokes: broad ones under, fine ones over, close in hue. The colours here are what a
-- surface is in full warm light; World/Sculpt paints the light and the indigo shadow over them.
-- Note for release: the published game needs "Allow Mesh / Image APIs" switched on. Without it, Paint falls back to
-- plain colour.
local AssetService = game:GetService("AssetService")

local Paint = {}
local SIZE = 512 -- half the size and a quarter of the cost; strokes are scaled to match, so the look is the same
local SCALE = SIZE / 1024
local TAU = math.pi * 2

-- colours: what is on the palette, commonest first. angle: the way the strokes run (0 is across, 90 is down).
type Mix = {
	colors: { { number } }, angle: number, spread: number, long: number, wide: number, swirl: number?, studs: number,
	accent: { number }?, share: number?,
}
local MIXES: { [string]: Mix } = {
	-- The working streets: Don Valley yellow brick, Montreal greystone, and their painted wood.
	buff = {
		colors = { { 196, 164, 112 }, { 208, 176, 122 }, { 180, 148, 104 }, { 214, 188, 140 }, { 172, 136, 100 } },
		angle = 0, spread = 4, long = 52, wide = 5, studs = 14, accent = { 164, 96, 76 }, share = 0.06,
	},
	greystone = {
		colors = { { 148, 144, 146 }, { 160, 156, 154 }, { 134, 130, 140 }, { 170, 164, 158 } },
		angle = 0, spread = 4, long = 56, wide = 8, studs = 15, accent = { 122, 118, 134 }, share = 0.08,
	},
	plum = {
		colors = { { 102, 92, 118 }, { 114, 104, 130 }, { 90, 82, 108 }, { 126, 112, 132 } },
		angle = 90, spread = 5, long = 54, wide = 7, studs = 13, accent = { 160, 146, 150 }, share = 0.05,
	},
	cream = {
		colors = { { 228, 218, 188 }, { 238, 228, 198 }, { 214, 204, 176 } },
		angle = 0, spread = 3, long = 90, wide = 5, studs = 12, accent = { 182, 170, 152 }, share = 0.05,
	},
	green = {
		colors = { { 58, 96, 78 }, { 68, 108, 86 }, { 48, 82, 70 } },
		angle = 90, spread = 3, long = 100, wide = 5, studs = 12, accent = { 122, 146, 108 }, share = 0.04,
	},
	oxblood = {
		colors = { { 118, 52, 52 }, { 132, 60, 56 }, { 102, 44, 50 } },
		angle = 90, spread = 3, long = 100, wide = 5, studs = 12, accent = { 170, 100, 80 }, share = 0.04,
	},
	stone = {
		colors = { { 172, 176, 184 }, { 184, 186, 190 }, { 158, 164, 178 }, { 194, 190, 186 }, { 168, 162, 174 }, { 148, 156, 172 } },
		angle = 0, spread = 5, long = 78, wide = 5, studs = 17, accent = { 200, 188, 172 }, share = 0.03,
	},
	dark = {
		colors = { { 136, 144, 166 }, { 150, 156, 174 }, { 122, 130, 156 }, { 164, 164, 176 }, { 130, 146, 158 } },
		angle = 0, spread = 5, long = 84, wide = 5, studs = 18, accent = { 190, 166, 140 }, share = 0.03,
	},
	brick = {
		colors = { { 176, 112, 104 }, { 190, 124, 108 }, { 160, 100, 100 }, { 202, 140, 118 }, { 150, 104, 112 } },
		angle = 0, spread = 4, long = 60, wide = 5, studs = 16, accent = { 170, 160, 170 }, share = 0.07,
	},
	cobble = {
		colors = { { 150, 152, 166 }, { 164, 164, 174 }, { 136, 138, 158 }, { 178, 174, 176 }, { 158, 150, 160 } },
		angle = 0, spread = 14, long = 46, wide = 7, swirl = 0.5, studs = 17, accent = { 196, 176, 144 }, share = 0.04,
	},
	copper = {
		colors = { { 122, 164, 142 }, { 136, 178, 152 }, { 106, 148, 134 }, { 154, 190, 158 }, { 98, 138, 130 } },
		angle = 90, spread = 4, long = 90, wide = 5, studs = 16, accent = { 190, 206, 158 }, share = 0.05,
	},
	slate = {
		colors = { { 142, 150, 182 }, { 156, 162, 190 }, { 128, 136, 170 }, { 168, 170, 190 }, { 136, 150, 170 } },
		angle = 90, spread = 5, long = 70, wide = 6, studs = 16, accent = { 190, 180, 170 }, share = 0.04,
	},
	iron = {
		colors = { { 94, 90, 106 }, { 106, 100, 114 }, { 82, 78, 96 }, { 120, 112, 120 } },
		angle = 0, spread = 6, long = 80, wide = 5, studs = 12, accent = { 160, 116, 88 }, share = 0.06,
	},
	red = {
		colors = { { 190, 66, 60 }, { 206, 78, 64 }, { 168, 54, 60 }, { 216, 98, 74 } },
		angle = 0, spread = 5, long = 90, wide = 6, studs = 14, accent = { 232, 164, 104 }, share = 0.04,
	},
	wood = {
		colors = { { 152, 110, 84 }, { 168, 124, 92 }, { 134, 94, 78 }, { 186, 142, 100 } },
		angle = 0, spread = 3, long = 130, wide = 5, studs = 13, accent = { 116, 98, 110 }, share = 0.08,
	},
	leather = {
		colors = { { 172, 136, 112 }, { 188, 152, 124 }, { 152, 116, 102 }, { 202, 172, 142 } },
		angle = 78, spread = 14, long = 70, wide = 7, studs = 14, accent = { 146, 92, 88 }, share = 0.07,
	},
	gold = {
		colors = { { 236, 194, 100 }, { 248, 216, 120 }, { 222, 174, 80 }, { 252, 232, 150 } },
		angle = 90, spread = 7, long = 64, wide = 6, studs = 12, accent = { 206, 136, 66 }, share = 0.06,
	},
	pane = {
		colors = { { 44, 48, 70 }, { 54, 60, 82 }, { 34, 36, 58 }, { 68, 76, 96 } },
		angle = 80, spread = 8, long = 80, wide = 6, studs = 14, accent = { 116, 124, 132 }, share = 0.05,
	},
	falls = {
		colors = { { 150, 168, 172 }, { 172, 186, 184 }, { 126, 150, 162 }, { 192, 202, 194 }, { 104, 130, 148 } },
		angle = 90, spread = 2.5, long = 170, wide = 6, studs = 110,
	},
	front = {
		colors = { { 34, 42, 58 }, { 29, 36, 51 }, { 40, 55, 70 }, { 26, 32, 46 }, { 34, 48, 60 } },
		angle = 90, spread = 3, long = 150, wide = 7, studs = 110, accent = { 62, 84, 92 }, share = 0.06,
	},
	sky = {
		colors = { { 226, 212, 152 }, { 234, 222, 164 }, { 212, 198, 144 }, { 244, 234, 172 }, { 196, 190, 150 } },
		angle = 0, spread = 3, long = 150, wide = 6, studs = 210, accent = { 172, 174, 152 }, share = 0.05,
	},
	dusk = {
		colors = { { 222, 168, 150 }, { 232, 180, 156 }, { 206, 150, 146 }, { 238, 194, 164 }, { 196, 146, 150 } },
		angle = 0, spread = 6, long = 140, wide = 6, studs = 200, swirl = 0.35, accent = { 244, 214, 160 }, share = 0.06,
	},
	zenith = {
		colors = { { 92, 98, 148 }, { 104, 110, 158 }, { 82, 88, 136 }, { 118, 120, 164 }, { 98, 92, 140 } },
		angle = 0, spread = 6, long = 150, wide = 6, studs = 220, swirl = 0.5, accent = { 160, 150, 190 }, share = 0.05,
	},
	cloud = {
		colors = { { 86, 98, 126 }, { 98, 110, 136 }, { 74, 86, 112 }, { 112, 122, 146 }, { 82, 90, 120 } },
		angle = 0, spread = 4, long = 160, wide = 8, studs = 230, accent = { 136, 138, 150 }, share = 0.05,
	},
	cliff = {
		colors = { { 164, 150, 160 }, { 148, 138, 156 }, { 180, 162, 152 }, { 196, 174, 142 }, { 152, 156, 130 }, { 136, 130, 152 } },
		angle = 70, spread = 12, long = 74, wide = 7, swirl = 0.8, studs = 66, accent = { 208, 182, 120 }, share = 0.06,
	},
	grass = {
		colors = { { 136, 146, 96 }, { 154, 162, 110 }, { 118, 130, 88 }, { 172, 172, 116 } },
		angle = 60, spread = 18, long = 60, wide = 7, swirl = 0.6, studs = 34, accent = { 200, 176, 110 }, share = 0.06,
	},
	water = {
		colors = { { 34, 62, 68 }, { 42, 74, 78 }, { 28, 52, 60 }, { 56, 92, 92 }, { 30, 48, 62 } },
		angle = 0, spread = 2.5, long = 110, wide = 5, studs = 60, accent = { 214, 176, 100 }, share = 0.07,
	},
}

-- One paint, as pixels. Strokes wrap round the edges, so the tile repeats without a seam.
local function draw(mix: Mix, seed: number): buffer
	local random = Random.new(seed)
	local out = buffer.create(SIZE * SIZE * 4)
	local ground = mix.colors[1]
	local base = bit32.bor(ground[1], bit32.lshift(ground[2], 8), bit32.lshift(ground[3], 16), 0xFF000000)
	for i = 0, SIZE * SIZE - 1 do
		buffer.writeu32(out, i * 4, base)
	end
	local colors = mix.colors
	-- Broad strokes first, so a wall still has shape from across the street, then fine ones over most of them.
	local broad = math.floor(SIZE * SIZE * 1.6 / ((mix.long * SCALE) * (mix.wide * SCALE) * 2 * 4.5))
	local fine = math.floor(SIZE * SIZE * 1.7 / ((mix.long * SCALE) * (mix.wide * SCALE) * 2))
	local bristle: { number } = {}
	for s = 1, broad + fine do
		local under = s <= broad
		local pick = colors[math.min(math.floor(random:NextNumber() ^ 1.4 * #colors) + 1, #colors)]
		if mix.accent and not under and random:NextNumber() < (mix.share :: number) then
			pick = mix.accent
		end
		local value = if under then random:NextNumber(0.8, 1.12) else random:NextNumber(0.88, 1.1)
		local x, y = random:NextNumber(0, SIZE), random:NextNumber(0, SIZE)
		local angle = math.rad(mix.angle + random:NextNumber(-mix.spread, mix.spread))
		if mix.swirl then
			angle += mix.swirl * (math.sin(x / SIZE * TAU) + math.cos(y / SIZE * TAU))
		end
		local dx, dy = math.cos(angle), math.sin(angle)
		local length = (mix.long * SCALE) * random:NextNumber(0.6, 1.25) * (if under then 2 else 1)
		local half = (mix.wide * SCALE) * random:NextNumber(0.65, 1.2) * (if under then 2.2 else 1)
		local bend = random:NextNumber(-0.12, 0.12) / length
		local rows = math.ceil(half * 2 / 0.8)
		for j = 0, rows do
			bristle[j + 1] = random:NextNumber(-0.07, 0.07) + (j / rows - 0.5) * 0.13 -- ridged, and lit from one side
		end
		for j = 0, rows do
			local across = j / rows * 2 - 1
			local side = across * half
			local shade = value * (1 + bristle[j + 1])
			local r, g, b = math.clamp(pick[1] * shade, 0, 255), math.clamp(pick[2] * shade, 0, 255), math.clamp(pick[3] * shade, 0, 255)
			local pixel = bit32.bor(math.floor(r), bit32.lshift(math.floor(g), 8), bit32.lshift(math.floor(b), 16), 0xFF000000)
			-- The brush lands round and lifts ragged.
			local first = (1 - math.sqrt(math.max(1 - across * across, 0))) * half
			local last = length - first * 0.5 - random:NextNumber(0, length * 0.16)
			local i = first
			while i < last do
				local lean = side + bend * i * i
				local px = math.floor(x + dx * i - dy * lean) % SIZE
				local py = math.floor(y + dy * i + dx * lean) % SIZE
				buffer.writeu32(out, (py * SIZE + px) * 4, pixel)
				i += 0.8
			end
		end
	end
	return out
end

local made: { [string]: any } = {} -- Content, or false when images are not allowed here
function Paint.content(name: string): any
	while made[name] == "busy" do -- another thread is drawing it
		task.wait()
	end
	local found = made[name]
	if found ~= nil then
		return found
	end
	made[name] = "busy"
	local mix = MIXES[name]
	local ok, result = pcall(function(): any
		local image = (AssetService :: any):CreateEditableImage({ Size = Vector2.new(SIZE, SIZE) })
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(SIZE, SIZE), draw(mix, #name * 977 + string.byte(name)))
		-- A finished picture costs far less memory than one that can still be drawn on.
		local settled, status, frozen = pcall(function()
			return (AssetService :: any):CreateDataModelContentAsync((Content :: any).fromObject(image))
		end)
		if settled and status == (Enum :: any).CreateContentResult.Success then
			image:Destroy()
			return frozen
		end
		return (Content :: any).fromObject(image)
	end)
	if not ok then
		warn(`Paint: no images here, using plain colour ({result})`)
	end
	made[name] = if ok then result else false
	return made[name]
end

function Paint.studs(name: string): number
	return MIXES[name].studs
end

function Paint.color(name: string): Color3
	local c = MIXES[name].colors[1]
	return Color3.fromRGB(c[1], c[2], c[3])
end

local ALL = { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Front, Enum.NormalId.Back }
export type Coat = { faces: { Enum.NormalId }?, studs: number?, tint: Color3? }

-- Paints a part. Each part starts its tile somewhere else, so neighbours do not match.
function Paint.coat(part: BasePart, name: string, coat: Coat?): { Texture }
	local mix = MIXES[name]
	local paint = Paint.content(name)
	local o: Coat = coat or {}
	if not o.faces or not paint then
		part.Color = Paint.color(name)
	end
	if part.Material ~= Enum.Material.Neon then
		part.Material = Enum.Material.SmoothPlastic
	end
	if not paint then
		return {}
	end
	local out = {}
	local at = part.Position
	for _, face in o.faces or ALL do
		local t = Instance.new("Texture") :: any
		t.ColorMapContent = paint
		t.Face = face
		t.StudsPerTileU, t.StudsPerTileV = o.studs or mix.studs, o.studs or mix.studs
		t.OffsetStudsU, t.OffsetStudsV = (at.X * 7.3 + at.Z * 3.1) % mix.studs, (at.Y * 5.7 + at.Z) % mix.studs
		if o.tint then
			t.Color3 = o.tint
		end
		t.Parent = part
		table.insert(out, t)
	end
	return out
end

-- Draw the lot while the screen is black, a paint at a time.
function Paint.prepare()
	for name in MIXES do
		Paint.content(name)
	end
end

Paint.ink = Color3.fromRGB(26, 20, 38)

return Paint
