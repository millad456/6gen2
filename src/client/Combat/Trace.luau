--!strict
--[[
	Turns outlines traced from side-on photographs into parts.

	Coordinates are the photograph's own: x grows toward the muzzle, y grows downward. `frame(x0, y0, scale)` says which
	point is the gun's origin and how many studs a unit is. Every shape is cut into upright slices of boxes and wedges that
	all share the gun's axes, so wood grain and steel run the same way across a whole stock.

	Widths and sideways offsets (`side`, right is positive) are in studs.
]]
export type Point = { number }
export type Style = { color: string, material: string, group: string?, side: number? }
export type Piece = { shape: string, size: Vector3, cf: CFrame, color: string, material: string, group: string? }

local Trace = {}
Trace.__index = Trace

function Trace.frame(x0: number, y0: number, scale: number)
	return setmetatable({ x0 = x0, y0 = y0, scale = scale, pieces = {} :: { Piece } }, Trace)
end
export type Trace = typeof(Trace.frame(0, 0, 1))

function Trace.at(self: Trace, x: number, y: number, side: number?): Vector3
	return Vector3.new(side or 0, (self.y0 - y) * self.scale, -(x - self.x0) * self.scale)
end

local function add(self: Trace, shape: string, size: Vector3, cf: CFrame, style: Style)
	if size.X > 1e-4 and size.Y > 1e-4 and size.Z > 1e-4 then
		table.insert(self.pieces, {
			shape = shape,
			size = size,
			cf = cf,
			color = style.color,
			material = style.material,
			group = style.group,
		})
	end
end

function Trace.box(self: Trace, x0: number, x1: number, y0: number, y1: number, width: number, style: Style)
	local k = self.scale
	local size = Vector3.new(width, (y1 - y0) * k, (x1 - x0) * k)
	add(self, "b", size, CFrame.new(self:at((x0 + x1) / 2, (y0 + y1) / 2, style.side)), style)
end

-- A round bar along the barrel.
function Trace.tube(self: Trace, x0: number, x1: number, y: number, diameter: number, style: Style)
	local d = diameter * self.scale
	local cf = CFrame.new(self:at((x0 + x1) / 2, y, style.side)) * CFrame.Angles(0, math.pi / 2, 0)
	add(self, "c", Vector3.new((x1 - x0) * self.scale, d, d), cf, style)
end

-- A disc seen face-on from the side.
function Trace.disc(self: Trace, x: number, y: number, diameter: number, width: number, style: Style)
	local d = diameter * self.scale
	add(self, "c", Vector3.new(width, d, d), CFrame.new(self:at(x, y, style.side)), style)
end

-- A bent strip: trigger guards, triggers, levers.
function Trace.bar(self: Trace, points: { Point }, thick: number, width: number, style: Style)
	for i = 1, #points - 1 do
		local a = self:at(points[i][1], points[i][2], style.side)
		local b = self:at(points[i + 1][1], points[i + 1][2], style.side)
		local t = thick * self.scale
		local size = Vector3.new(width, t, (b - a).Magnitude + t * 0.6)
		add(self, "b", size, CFrame.lookAt((a + b) / 2, b, Vector3.xAxis:Cross(b - a)), style)
	end
end

local function height(points: { Point }, x: number): number
	if x <= points[1][1] then
		return points[1][2]
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if x <= b[1] then
			return a[2] + (b[2] - a[2]) * (if b[1] > a[1] then (x - a[1]) / (b[1] - a[1]) else 1)
		end
	end
	return points[#points][2]
end

local function slices(
	self: Trace,
	upper: { Point },
	lower: { Point },
	width: number,
	inset: number,
	turned: boolean,
	style: Style
)
	local xs: { number } = {}
	local first, last = upper[1][1] + inset, upper[#upper][1] - inset
	for _, list in { upper, lower } do
		for _, p in list do
			if p[1] > first and p[1] < last then
				table.insert(xs, p[1])
			end
		end
	end
	table.insert(xs, first)
	table.insert(xs, last)
	table.sort(xs)
	local k = self.scale
	-- Slices are laid out along the gun, or down it when `turned`.
	local function place(along0: number, along1: number, a0: number, a1: number): (Vector3, number, number)
		local along, across = (along0 + along1) / 2, (a0 + a1) / 2
		local centre = if turned then self:at(across, along, style.side) else self:at(along, across, style.side)
		return centre, math.abs(a1 - a0) * k, (along1 - along0) * k
	end
	-- Local axes: "up" is toward the upper outline, "forward" is along the slices.
	local base = if turned
		then CFrame.fromMatrix(Vector3.zero, -Vector3.xAxis, Vector3.zAxis, Vector3.yAxis)
		else CFrame.new()
	for i = 1, #xs - 1 do
		local x0, x1 = xs[i], xs[i + 1]
		if x1 - x0 < 1e-3 then
			continue
		end
		local u0, u1 = height(upper, x0 + 1e-4) + inset, height(upper, x1 - 1e-4) + inset
		local l0, l1 = height(lower, x0 + 1e-4) - inset, height(lower, x1 - 1e-4) - inset
		u0, u1 = math.min(u0, l0), math.min(u1, l1)
		local top, bottom = math.max(u0, u1), math.min(l0, l1)
		if top > bottom then
			-- Too steep for a box between: split the difference.
			local middle = (top + bottom) / 2
			top, bottom = middle, middle
		end
		local centre, h, d = place(x0, x1, top, bottom)
		add(self, "b", Vector3.new(width, h, d), base + centre, style)
		-- A wedge is tallest at its back (+Z): behind for a slope that falls forward.
		if math.abs(u1 - u0) > 1e-3 then
			local c, rise, depth = place(x0, x1, math.min(u0, u1), top)
			local turn = CFrame.Angles(0, if u1 > u0 then 0 else math.pi, 0)
			add(self, "w", Vector3.new(width, rise, depth), (base + c) * turn, style)
		end
		if math.abs(l1 - l0) > 1e-3 then
			local c, rise, depth = place(x0, x1, bottom, math.max(l0, l1))
			local turn = CFrame.Angles(0, 0, math.pi) * CFrame.Angles(0, if l1 > l0 then math.pi else 0, 0)
			add(self, "w", Vector3.new(width, rise, depth), (base + c) * turn, style)
		end
	end
end

local function layered(self: Trace, a: { Point }, b: { Point }, width: number, turned: boolean, style: Style, bevel: number?)
	if bevel then
		slices(self, a, b, width * 0.62, 0, turned, style)
		slices(self, a, b, width * 0.86, bevel * 0.45, turned, style)
		slices(self, a, b, width, bevel, turned, style)
	else
		slices(self, a, b, width, 0, turned, style)
	end
end

-- A solid between an upper and a lower outline. `bevel` (photo units) rounds its long edges.
function Trace.profile(self: Trace, upper: { Point }, lower: { Point }, width: number, style: Style, bevel: number?)
	layered(self, upper, lower, width, false, style, bevel)
end

-- The same for something that hangs down, such as a grip: rows of { y, back x, front x }.
function Trace.grip(self: Trace, rows: { Point }, width: number, style: Style, bevel: number?)
	local back: { Point }, front: { Point } = {}, {}
	for _, row in rows do
		table.insert(back, { row[1], row[2] })
		table.insert(front, { row[1], row[3] })
	end
	layered(self, back, front, width, true, style, bevel)
end

-- Round holes over a tube, in rows at the given angles from the top.
function Trace.holes(
	self: Trace,
	x0: number,
	x1: number,
	count: number,
	y: number,
	tube: number,
	hole: number,
	angles: { number },
	style: Style
)
	local k = self.scale
	for row, angle in angles do
		local a = math.rad(angle)
		local out = Vector3.new(math.sin(a), math.cos(a), 0)
		for i = 0, count - 1 do
			local x = x0 + (x1 - x0) * (i + (if row % 2 == 0 then 0.5 else 0)) / count
			local at = self:at(x, y) + out * (tube / 2 * k)
			local cf = CFrame.fromMatrix(at, out, Vector3.zAxis:Cross(out), Vector3.zAxis)
			add(self, "c", Vector3.new(0.012, hole * k, hole * k), cf, style)
		end
	end
end

-- Cartridges standing in a clip, each pointing down the barrel.
function Trace.rounds(self: Trace, count: number, x0: number, x1: number, y: number, pitch: number, width: number)
	local case: Style = { color = "brass", material = "metal", group = "rounds" }
	local bullet: Style = { color = "copper", material = "metal", group = "rounds" }
	local neck = x0 + (x1 - x0) * 0.68
	for i = 0, count - 1 do
		local at = y - i * pitch
		self:tube(x0, neck, at, width, case)
		self:tube(neck, x1, at, width * 0.62, bullet)
	end
end

return Trace
