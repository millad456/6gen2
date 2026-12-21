--!strict
-- Hands and devices, and the builder for everything held. Units are studs (1 = 0.28 m), so the guns are life size.
-- The guns themselves are traced in Guns.luau.
-- Gun space: origin where the right hand grips, -Z is the muzzle, +Y is up.
-- Each piece: shape b(lock) c(ylinder along Z) y(cylinder along Y) x(cylinder along X) w(edge) s(phere),
-- size, position, rotation in degrees, colour, material, and an optional moving group.

local Guns = require(script.Parent.Guns)

export type Piece = { string | Vector3 | number | nil }
export type Spec = {
	pieces: { any },
	grip: CFrame, -- right hand
	fore: CFrame?, -- left hand
	foreGroup: string?, -- the moving piece the left hand rides on
	muzzle: Vector3,
	sight: number, -- height of the sight line
	hip: CFrame, -- in camera space
	aim: CFrame?,
	eject: Vector3?,
}
export type Built = {
	model: Model,
	root: Part,
	groups: { [string]: { weld: Weld, rest: CFrame } },
	parts: { [string]: { BasePart } },
	spec: Spec,
}

local C = {
	blued = Color3.fromRGB(50, 53, 61),
	steel = Color3.fromRGB(86, 88, 94),
	bright = Color3.fromRGB(150, 150, 152),
	walnut = Color3.fromRGB(96, 56, 32),
	darkwood = Color3.fromRGB(66, 38, 24),
	pit = Color3.fromRGB(6, 6, 7),
	oak = Color3.fromRGB(132, 92, 54),
	brass = Color3.fromRGB(176, 134, 64),
	leather = Color3.fromRGB(64, 42, 28),
	black = Color3.fromRGB(16, 16, 18),
	olive = Color3.fromRGB(70, 74, 52),
	glove = Color3.fromRGB(92, 70, 50),
	sleeve = Color3.fromRGB(54, 52, 50),
	cuff = Color3.fromRGB(40, 38, 38),
	spar = Color3.fromRGB(255, 232, 170),
	copper = Color3.fromRGB(150, 84, 52),
	glass = Color3.fromRGB(230, 240, 236),
	red = Color3.fromRGB(150, 40, 28),
}
local M = {
	metal = Enum.Material.Metal,
	wood = Enum.Material.Wood,
	plastic = Enum.Material.SmoothPlastic,
	fabric = Enum.Material.Fabric,
	leather = Enum.Material.Leather,
	neon = Enum.Material.Neon,
	glass = Enum.Material.Glass,
	rust = Enum.Material.CorrodedMetal,
}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local Models = { colors = C }

Models.guns = Guns

Models.devices = {
	levitator = { pieces = {
		{ "y", v(0.3, 0.18, 0.3), v(0, 0.02, -0.05), nil, "brass", "metal" },
		{ "y", v(0.18, 0.28, 0.18), v(0, 0.24, -0.05), nil, "brass", "metal" },
		{ "s", v(0.2, 0.2, 0.2), v(0, -0.12, -0.05), nil, "spar", "neon", "crystal" },
		{ "x", v(0.03, 0.42, 0.42), v(0, 0.02, -0.05), nil, "copper", "metal", "ring" },
		{ "b", v(0.04, 0.04, 0.3), v(0.0, 0.12, 0.12), nil, "steel", "metal" },
	}, grip = CFrame.new(0, 0.02, 0.18), muzzle = v(0, -0.15, -0.3), sight = 0, hip = CFrame.new(-0.62, -0.55, -1.35) },
	grapple = { pieces = {
		{ "c", v(0.16, 0.16, 0.6), v(0, 0.1, -0.25), nil, "blued", "metal" },
		{ "b", v(0.1, 0.26, 0.12), v(0, -0.08, 0.05), v(-15, 0, 0), "walnut", "wood" },
		{ "y", v(0.26, 0.18, 0.26), v(0, 0.12, 0.0), nil, "brass", "metal" },
		{ "b", v(0.04, 0.04, 0.22), v(0, 0.1, -0.62), nil, "steel", "metal", "hook" },
		{ "b", v(0.18, 0.04, 0.04), v(0, 0.12, -0.7), v(0, 0, 0), "steel", "metal", "hook" },
		{ "b", v(0.04, 0.12, 0.04), v(0.08, 0.16, -0.7), nil, "steel", "metal", "hook" },
		{ "b", v(0.04, 0.12, 0.04), v(-0.08, 0.16, -0.7), nil, "steel", "metal", "hook" },
	}, grip = CFrame.new(0, -0.05, 0.05), muzzle = v(0, 0.1, -0.75), sight = 0, hip = CFrame.new(-0.6, -0.55, -1.3) },
	flare = { pieces = {
		{ "c", v(0.2, 0.2, 0.55), v(0, 0.12, -0.3), nil, "blued", "metal" },
		{ "c", v(0.13, 0.13, 0.02), v(0, 0.12, -0.585), nil, "black", "plastic" },
		{ "b", v(0.14, 0.18, 0.22), v(0, 0.08, 0.02), nil, "blued", "metal" },
		{ "b", v(0.1, 0.3, 0.13), v(0, -0.12, 0.1), v(-18, 0, 0), "walnut", "wood" },
		{ "b", v(0.02, 0.05, 0.14), v(0, -0.06, -0.06), nil, "blued", "metal" },
	}, grip = CFrame.new(0, -0.1, 0.1), muzzle = v(0, 0.12, -0.6), sight = 0, hip = CFrame.new(-0.6, -0.55, -1.35) },
	flashbulb = { pieces = {
		{ "s", v(0.26, 0.26, 0.26), v(0, 0.1, -0.05), nil, "glass", "glass" },
		{ "y", v(0.14, 0.14, 0.14), v(0, -0.06, -0.05), nil, "brass", "metal" },
		{ "s", v(0.08, 0.08, 0.08), v(0, 0.1, -0.05), nil, "spar", "neon" },
	}, grip = CFrame.new(0, -0.12, 0.05), muzzle = v(0, 0.1, -0.05), sight = 0, hip = CFrame.new(-0.6, -0.52, -1.3) },
	bouncer = { pieces = {
		{ "s", v(0.3, 0.3, 0.3), v(0, 0.06, -0.05), nil, "olive", "metal" },
		{ "x", v(0.02, 0.32, 0.32), v(0, 0.06, -0.05), nil, "brass", "metal" },
		{ "y", v(0.08, 0.08, 0.08), v(0, 0.24, -0.05), nil, "brass", "metal", "key" },
		{ "b", v(0.12, 0.02, 0.03), v(0, 0.29, -0.05), nil, "brass", "metal", "key" },
	}, grip = CFrame.new(0, -0.1, 0.05), muzzle = v(0, 0.06, -0.05), sight = 0, hip = CFrame.new(-0.62, -0.55, -1.3) },
	decoy = { pieces = {
		{ "b", v(0.26, 0.2, 0.3), v(0, 0.05, -0.05), nil, "leather", "leather" },
		{ "c", v(0.16, 0.16, 0.12), v(0, 0.07, -0.25), nil, "brass", "metal" },
		{ "c", v(0.11, 0.11, 0.02), v(0, 0.07, -0.31), nil, "spar", "neon", "lens" },
		{ "x", v(0.03, 0.1, 0.1), v(0.14, 0.1, 0.0), nil, "brass", "metal" },
	}, grip = CFrame.new(0, -0.08, 0.05), muzzle = v(0, 0.07, -0.32), sight = 0, hip = CFrame.new(-0.6, -0.55, -1.3) },
}

local function make(shape: string, size: Vector3, color: string, material: string): Part
	local part = Instance.new("Part")
	part.Anchored = false
	part.Massless = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Color = (C :: any)[color] or C.steel
	part.Material = (M :: any)[material] or M.plastic
	if shape == "raw" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = size
	elseif shape == "c" or shape == "x" or shape == "y" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = if shape == "c" then Vector3.new(size.Z, size.X, size.Y)
			elseif shape == "y" then Vector3.new(size.Y, size.X, size.Z)
			else Vector3.new(size.X, size.Y, size.Z)
	elseif shape == "s" then
		part.Shape = Enum.PartType.Ball
		part.Size = size
	elseif shape == "w" then
		part:Destroy()
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = false
		wedge.Massless = true
		wedge.CanCollide, wedge.CanQuery, wedge.CanTouch, wedge.CastShadow = false, false, false, false
		wedge.Size = size
		wedge.Color = (C :: any)[color] or C.steel
		wedge.Material = (M :: any)[material] or M.plastic
		return wedge :: any
	else
		part.Size = size
	end
	return part
end

local function orientation(shape: string, rotation: Vector3?): CFrame
	local r = rotation or Vector3.zero
	local base = CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
	if shape == "c" then
		return base * CFrame.Angles(0, math.pi / 2, 0)
	elseif shape == "y" then
		return base * CFrame.Angles(0, 0, math.pi / 2)
	end
	return base
end

-- Builds a welded model: one anchored root, a sub-root per moving group, every piece welded to its root.
function Models.build(name: string, spec: Spec, parent: Instance): Built
	local model = Instance.new("Model")
	model.Name = name
	local root = make("b", Vector3.new(0.05, 0.05, 0.05), "black", "plastic")
	root.Name = "Root"
	root.Anchored = true
	root.Transparency = 1
	root.Parent = model
	model.PrimaryPart = root
	local groups: { [string]: { weld: Weld, rest: CFrame } } = {}
	local groupRoots: { [string]: Part } = {}
	local groupParts: { [string]: { BasePart } } = {}
	for _, piece in spec.pieces do
		local shape, size, position, rotation, color, material, group = table.unpack(piece)
		local offset: CFrame
		if piece.cf then -- traced: size and frame are already the part's own
			shape, size, offset = if piece.shape == "c" then "raw" else piece.shape, piece.size, piece.cf
			color, material, group = piece.color, piece.material, piece.group
		else
			offset = CFrame.new(position) * orientation(shape, rotation)
		end
		local part = make(shape, size, color, material)
		part.Name = group or "Piece"
		local holder = root
		if group then
			groupParts[group] = groupParts[group] or {}
			table.insert(groupParts[group], part)
			holder = groupRoots[group]
			if not holder then
				holder = make("b", Vector3.new(0.02, 0.02, 0.02), "black", "plastic")
				holder.Name = group .. "Root"
				holder.Transparency = 1
				holder.Parent = model
				local weld = Instance.new("Weld")
				weld.Part0, weld.Part1 = root, holder
				weld.C0 = CFrame.new()
				weld.Parent = holder
				groups[group] = { weld = weld, rest = CFrame.new() }
				groupRoots[group] = holder
			end
		end
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = holder, part
		weld.C0 = offset
		weld.Parent = part
		part.Parent = model
	end
	model.Parent = parent
	return { model = model, root = root, groups = groups, parts = groupParts, spec = spec }
end

function Models.setGroupVisible(built: Built, group: string, visible: boolean)
	for _, part in built.parts[group] or {} do
		part.LocalTransparencyModifier = if visible then 0 else 1
	end
end

function Models.setVisible(built: Built, visible: boolean)
	for _, part in built.model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Root" and not string.find(part.Name, "Root$") then
			part.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

-- A gloved hand and coat sleeve, built about the palm with the fingers curled forward.
function Models.hand(name: string, left: boolean, parent: Instance): Built
	local side = if left then -1 else 1
	local pieces = {
		{ "b", v(0.12, 0.2, 0.2), v(0.06 * side, 0, 0), nil, "glove", "leather" },
		{ "b", v(0.1, 0.17, 0.08), v(-0.02 * side, -0.01, -0.12), nil, "glove", "leather", "fingers" },
		{ "b", v(0.06, 0.06, 0.14), v(-0.03 * side, 0.08, -0.06), v(0, 25 * side, 0), "glove", "leather", "thumb" },
		{ "c", v(0.2, 0.2, 0.14), v(0.06 * side, 0, 0.16), nil, "cuff", "fabric" },
		{ "c", v(0.26, 0.26, 2.6), v(0.06 * side, 0, 1.5), nil, "sleeve", "fabric" },
	}
	if left then
		table.insert(pieces, { "s", v(0.05, 0.05, 0.05), v(-0.13, -0.02, -0.02), nil, "spar", "neon", "splinter" })
	end
	return Models.build(name, { pieces = pieces, grip = CFrame.new(), muzzle = Vector3.zero, sight = 0, hip = CFrame.new() }, parent)
end

return Models
