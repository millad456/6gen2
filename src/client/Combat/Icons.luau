--!strict
--[[
	One icon for every right-hand weapon (docs/design/08-interface.md, section 3): the gun model itself, seen from the
	side, muzzle to the left, painted pale. Icon and gun cannot disagree, and nothing has to be uploaded.
]]
local Models = require(script.Parent.Models)

local Icons = {}

Icons.ids = { "knife", "mauser", "akimbo", "mp18", "annihilator", "trenchgun", "ross", "lewis", "heliograph" }

-- Long guns fill the width. Small ones are not blown up past this many studs across, so they still look small.
local LEAST = 2.1
local PALE, DIM = Color3.fromRGB(238, 230, 208), Color3.fromRGB(168, 152, 122)

local HELIOGRAPH: any = { pieces = {
	{ "c", Vector3.new(0.34, 0.34, 1.3), Vector3.new(0, 0, -0.3), nil, "brass", "metal" },
	{ "c", Vector3.new(0.52, 0.52, 0.16), Vector3.new(0, 0, -1.02), nil, "brass", "metal" },
	{ "c", Vector3.new(0.44, 0.44, 0.12), Vector3.new(0, 0, 0.4), nil, "brass", "metal" },
	{ "b", Vector3.new(0.14, 0.52, 0.2), Vector3.new(0, -0.38, 0.12), Vector3.new(18, 0, 0), "walnut", "wood" },
	{ "b", Vector3.new(0.08, 0.22, 0.08), Vector3.new(0, 0.26, -0.3), nil, "steel", "metal" },
}, grip = CFrame.new(), muzzle = Vector3.new(0, 0, -1.1), sight = 0, hip = CFrame.new() }

local function assemble(id: string, at: CFrame, parent: Instance)
	local spec: any = if id == "heliograph" then HELIOGRAPH else Models.guns[id]
	if not spec then
		return
	end
	local built = Models.build(id, spec, parent)
	built.root.CFrame = at
	-- Welds do not move anything in a viewport, so place every piece by hand: group roots first.
	local welds: { Weld } = {}
	for _, d in built.model:GetDescendants() do
		if d:IsA("Weld") then
			table.insert(welds, d)
		end
	end
	for _, first in { true, false } do
		for _, weld in welds do
			local part0, part1 = weld.Part0 :: BasePart, weld.Part1 :: BasePart
			if (part0 == built.root) == first then
				part1.CFrame = part0.CFrame * weld.C0
			end
		end
	end
	for _, d in built.model:GetDescendants() do
		if d:IsA("BasePart") then
			-- Two pale tones keep the outline plain and leave the cuts between metal and wood.
			local dark = d.Material == Enum.Material.Wood or d.Material == Enum.Material.Leather
			d.Color = if dark then DIM else PALE
			d.Material = Enum.Material.SmoothPlastic
			d.Anchored = true
		end
	end
end

function Icons.new(id: string, size: UDim2): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "Icon_" .. id
	view.Size = size
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(205, 205, 205)
	view.LightColor = Color3.fromRGB(120, 120, 120)
	view.LightDirection = Vector3.new(1, -1, -0.4)
	local world = Instance.new("WorldModel")
	world.Parent = view
	if id == "akimbo" then
		assemble("mauser", CFrame.Angles(math.rad(24), 0, 0), world)
		assemble("mauser", CFrame.new(0.3, 0, 0) * CFrame.Angles(math.rad(-24), math.pi, 0), world)
	else
		assemble(id, CFrame.new(), world)
	end
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local half = d.Size / 2
			for x = -1, 1, 2 do
				for y = -1, 1, 2 do
					for z = -1, 1, 2 do
						local corner = d.CFrame * (half * Vector3.new(x, y, z))
						low, high = low:Min(corner), high:Max(corner)
					end
				end
			end
		end
	end
	if low.X > high.X then
		return view
	end
	local middle = (low + high) / 2
	local aspect = if size.Y.Offset > 0 then size.X.Offset / size.Y.Offset else 3
	-- A narrow lens far away is as good as no perspective.
	local far = 80
	local camera = Instance.new("Camera")
	local wide = math.max((high.Z - low.Z) * 1.04, (high.Y - low.Y) * aspect * 1.04, if id == "knife" then 0 else LEAST)
	camera.FieldOfView = math.deg(2 * math.atan(wide / aspect / 2 / far))
	camera.CFrame = CFrame.lookAt(middle - Vector3.xAxis * far, middle)
	camera.Parent = view
	view.CurrentCamera = camera
	return view
end

return Icons
