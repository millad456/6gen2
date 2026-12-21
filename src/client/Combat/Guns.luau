--!strict
--[[
	The seven guns and the bayonet, traced from side-on photographs of real ones (Wikimedia Commons: Mauser C96 M1916,
	Bergmann MP 18.1, Thompson 1921, Winchester M97 trench gun, Lewis gun, M1917 bayonet). The Ross is laid out in
	millimetres from its published length and photographs of a Model 1910.

	Groups are the parts Viewmodel moves: bolt, mag, clip, rounds, shell, pump, hammer.
]]
local Trace = require(script.Parent.Trace)

local v = Vector3.new
local BLUED: any = { color = "blued", material = "metal" }
local STEEL: any = { color = "steel", material = "metal" }
local BRIGHT: any = { color = "bright", material = "metal" }
local BLACK: any = { color = "black", material = "plastic" }
local WALNUT: any = { color = "walnut", material = "wood" }
local DARK: any = { color = "darkwood", material = "wood" }
local BRASS: any = { color = "brass", material = "metal" }

local function of(style: any, group: string?, side: number?): any
	return { color = style.color, material = style.material, group = group, side = side }
end

local Guns: { [string]: any } = {}

-- Mauser C96
do
	local t = Trace.frame(804.4, 132.9, 0.00217)
	t:profile({ { 730, 120 }, { 746, 104 }, { 900, 104 } }, {
		{ 730, 148 }, { 740, 176 }, { 786, 176 }, { 802, 172 }, { 822, 162 }, { 838, 153 }, { 872, 152 }, { 886, 158 }, { 900, 172 },
	}, 0.105, BLUED)
	t:box(899, 974, 104, 211, 0.105, BLUED)
	t:box(897, 976, 206, 212, 0.112, BLUED)
	for _, p in { { 750, 811, 111, 121 }, { 750, 811, 143, 160 }, { 822, 902, 108, 149 } } do
		t:box(p[1], p[2], p[3], p[4], 0.107, BLACK)
		t:box(p[1] + 2, p[2] - 2, p[3] + 2, p[4] - 2, 0.1075, BLUED)
	end
	t:bar({ { 818, 170 }, { 826, 192 }, { 842, 207 }, { 862, 210 }, { 899, 210 } }, 5, 0.05, BLUED)
	t:bar({ { 894, 168 }, { 896, 190 }, { 888, 206 } }, 7, 0.06, STEEL)
	t:bar({ { 853, 154 }, { 846, 170 }, { 849, 186 }, { 860, 199 } }, 5, 0.03, STEEL)
	t:box(770, 992, 88, 104, 0.094, BLUED)
	t:box(806, 986, 94, 97, 0.1, STEEL)
	-- Barrel extension, open in front of the bolt where the strip goes in.
	t:profile(
		{ { 823, 52 }, { 895, 54 }, { 920, 54 }, { 930, 64 }, { 946, 72 }, { 966, 70 }, { 986, 60 }, { 1018, 60 } },
		{ { 823, 87 }, { 1010, 87 }, { 1018, 72 } },
		0.084,
		BLUED
	)
	t:profile({ { 985, 56 }, { 1022, 56 }, { 1036, 61 } }, { { 985, 90 }, { 1010, 91 }, { 1022, 87 }, { 1036, 85 } }, 0.076, BLUED)
	t:tube(1030, 1140, 73, 26, BLUED)
	t:tube(1140, 1254, 73, 24, BLUED)
	t:tube(1253, 1257, 73, 16, BLACK)
	t:box(1231, 1251, 56, 63, 0.05, BLUED)
	t:profile({ { 1232, 45 }, { 1246, 45 }, { 1251, 50 } }, { { 1232, 58 }, { 1251, 58 } }, 0.016, BLUED)
	-- Tangent sight.
	t:box(800, 892, 47, 53, 0.05, BLUED)
	t:disc(880, 48, 14, 0.056, BLUED)
	t:disc(880, 47, 8, 0.066, STEEL)
	t:profile({ { 798, 44 }, { 803, 39 }, { 815, 39 }, { 819, 44 } }, { { 798, 53 }, { 819, 53 } }, 0.074, STEEL)
	t:box(779, 787, 40, 50, 0.04, BLUED)
	-- Bolt: the square tail with its two ears.
	t:box(773, 826, 57, 85, 0.068, of(STEEL, "bolt"))
	t:box(786, 822, 63, 77, 0.13, of(BLUED, "bolt"))
	t:box(788, 800, 66, 74, 0.145, of(BRIGHT, "bolt"))
	for i = 0, 2 do
		t:box(757 + i * 5, 760 + i * 5, 58, 86, 0.062, of(BRIGHT, "bolt"))
	end
	t:box(757, 773, 60, 84, 0.054, of(STEEL, "bolt"))
	-- Ring hammer, safety and lanyard ring.
	t:bar({ { 752, 104 }, { 742, 82 }, { 736, 62 } }, 15, 0.046, of(STEEL, "hammer"))
	t:disc(733, 59, 21, 0.056, of(STEEL, "hammer"))
	t:disc(733, 59, 9, 0.06, of(BLACK, "hammer"))
	t:bar({ { 742, 114 }, { 712, 115 } }, 12, 0.03, STEEL)
	t:disc(711, 115, 14, 0.03, STEEL)
	t:box(730, 744, 128, 140, 0.11, STEEL)
	t:bar({ { 716, 326 }, { 706, 336 }, { 722, 342 }, { 730, 332 } }, 4, 0.014, STEEL)
	-- The broomhandle.
	t:grip({
		{ 175, 738, 790 }, { 200, 727, 786 }, { 222, 716, 781 }, { 245, 704, 777 }, { 270, 694, 774 }, { 290, 689, 770 },
		{ 306, 692, 763 }, { 320, 704, 751 }, { 328, 717, 742 },
	}, 0.135, WALNUT, 7)
	for i = 0, 10 do
		local y = 200 + i * 9
		local a = (y - 200) / 100
		t:box(736 - 36 * a, 777 - 15 * a, y, y + 1.8, 0.1365, DARK)
	end
	t:disc(743, 243, 15, 0.14, STEEL)
	-- Ten rounds on a strip, standing in the guide.
	t:box(909, 914, -114, 66, 0.045, of(STEEL, "clip"))
	t:rounds(10, 914, 966, 57, 17.2, 15)
	Guns.mauser = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.2, 0.13),
		fore = CFrame.new(-0.05, -0.3, 0.12) * CFrame.Angles(0, math.rad(-30), 0),
		muzzle = v(0, 0.13, -0.98),
		sight = 0.2,
		hip = CFrame.new(0.62, -0.58, -1.45),
		aim = CFrame.new(0, -0.2, -1.25),
		eject = v(0, 0.17, -0.3),
	}
	Guns.akimbo = {
		pieces = t.pieces,
		grip = Guns.mauser.grip,
		muzzle = Guns.mauser.muzzle,
		sight = 0.2,
		hip = CFrame.new(0.72, -0.6, -1.45),
		eject = Guns.mauser.eject,
	}
end

-- MP 18
do
	local t = Trace.frame(516.3, 283.5, 0.00261)
	t:profile({
		{ 58, 304 }, { 66, 288 }, { 80, 282 }, { 190, 271 }, { 300, 262 }, { 330, 260 }, { 362, 263 }, { 390, 270 }, { 410, 268 },
		{ 440, 256 }, { 470, 238 }, { 495, 229 }, { 535, 236 }, { 865, 238 },
	}, {
		{ 58, 312 }, { 92, 438 }, { 100, 442 }, { 340, 360 }, { 370, 354 }, { 400, 359 }, { 415, 356 }, { 435, 336 }, { 460, 315 },
		{ 490, 303 }, { 520, 300 }, { 840, 300 }, { 856, 296 }, { 865, 280 },
	}, 0.15, WALNUT, 9)
	t:bar({ { 60, 308 }, { 96, 440 } }, 6, 0.11, BLACK)
	t:box(617, 790, 262, 282, 0.152, DARK)
	t:disc(617, 272, 20, 0.152, DARK)
	t:disc(790, 272, 20, 0.152, DARK)
	t:tube(548, 866, 219, 43, BLUED)
	t:tube(534, 556, 219, 48, BLUED)
	t:tube(516, 534, 221, 30, STEEL)
	t:box(490, 518, 218, 232, 0.05, BLUED)
	t:box(632, 668, 211, 224, 0.02, of(BLACK, nil, 0.05))
	t:box(632, 806, 231, 239, 0.02, of(BLACK, nil, 0.053))
	t:box(862, 938, 197, 256, 0.15, BLUED)
	t:tube(862, 938, 224, 62, BLUED)
	t:box(868, 934, 224, 242, 0.02, of(STEEL, nil, 0.078))
	t:box(863, 884, 254, 284, 0.05, BLUED)
	t:disc(870, 273, 15, 0.06, STEEL)
	t:disc(902, 192, 14, 0.05, STEEL)
	t:tube(938, 1208, 226, 54, BLUED)
	t:tube(1200, 1210, 226, 57, BLUED)
	t:tube(1209, 1214, 226, 22, BLACK)
	t:holes(990, 1196, 8, 226, 54, 15, { -157, -112, -67, -22, 22, 67, 112, 157 }, BLACK)
	t:profile({ { 1184, 198 }, { 1190, 190 }, { 1200, 190 } }, { { 1184, 204 }, { 1200, 204 } }, 0.02, BLUED)
	t:profile({ { 663, 196 }, { 670, 190 }, { 750, 194 } }, { { 663, 201 }, { 750, 201 } }, 0.06, BLUED)
	t:box(679, 688, 180, 194, 0.06, BLUED)
	t:bar({ { 520, 298 }, { 522, 322 }, { 536, 338 }, { 560, 343 }, { 582, 337 }, { 593, 319 }, { 600, 300 } }, 5, 0.05, BLUED)
	t:bar({ { 538, 300 }, { 540, 318 }, { 552, 335 } }, 6, 0.03, STEEL)
	t:bar({ { 320, 362 }, { 323, 376 }, { 336, 372 }, { 340, 360 } }, 4, 0.03, STEEL)
	t:bar({ { 994, 254 }, { 990, 270 }, { 1003, 290 }, { 1007, 278 }, { 998, 254 } }, 4, 0.02, STEEL)
	-- The cocking handle rides its slot back nine centimetres.
	t:bar({ { 810, 234 }, { 820, 242 }, { 835, 262 } }, 9, 0.035, of(BRIGHT, "bolt", 0.085))
	t:box(800, 818, 230, 239, 0.06, of(BRIGHT, "bolt", 0.055))
	-- Snail drum: its neck rakes up and back from the left side, and the drum's axle lies along the barrel.
	local function left(shape: string, size: Vector3, cf: CFrame, color: string)
		table.insert(t.pieces, { shape = shape, size = size, cf = cf, color = color, material = "metal", group = "mag" })
	end
	local from, to = v(-0.06, 0.15, -1.0), v(-0.36, 0.3, -0.72)
	left("b", v(0.1, 0.09, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), "blued")
	local turn = CFrame.Angles(0, math.pi / 2, 0)
	local drum = CFrame.new(-0.48, 0.38, -0.76)
	left("c", v(0.2, 0.37, 0.37), drum * turn, "blued")
	left("c", v(0.02, 0.385, 0.385), drum * CFrame.new(0, 0, 0.09) * turn, "steel")
	left("c", v(0.02, 0.385, 0.385), drum * CFrame.new(0, 0, -0.09) * turn, "steel")
	for i = 0, 9 do
		local a = i * math.pi / 5
		local spoke = CFrame.new(math.cos(a) * 0.14, math.sin(a) * 0.14, 0.1) * CFrame.Angles(0, 0, a)
		left("b", v(0.02, 0.05, 0.012), drum * spoke, "black")
	end
	left("c", v(0.03, 0.06, 0.06), drum * CFrame.new(0, 0, 0.105) * turn, "bright")
	left("b", v(0.05, 0.02, 0.02), drum * CFrame.new(0.03, 0, 0.125), "bright")
	Guns.mp18 = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.07, 0.12),
		fore = CFrame.new(0, -0.06, -0.55),
		muzzle = v(0, 0.15, -1.82),
		sight = 0.25,
		hip = CFrame.new(0.55, -0.62, -1.15),
		aim = CFrame.new(0, -0.26, -0.85),
		eject = v(0.07, 0.17, -0.35),
	}
end

-- Thompson 1921
do
	local t = Trace.frame(355, 90.3, 0.0034)
	t:profile(
		{ { 230, 48 }, { 239, 48 }, { 240, 43 }, { 470, 43 }, { 480, 47 }, { 541, 47 } },
		{ { 230, 83 }, { 457, 83 }, { 458, 64 }, { 494, 64 }, { 500, 78 }, { 541, 78 } },
		0.13,
		BLUED
	)
	t:box(470, 513, 48, 57, 0.02, of(BLACK, nil, 0.06))
	t:box(472, 500, 50, 55, 0.02, of(BRIGHT, nil, 0.062))
	t:box(242, 422, 76, 78, 0.133, BLACK)
	t:box(310, 440, 41.5, 44, 0.03, BLACK)
	t:profile({ { 240, 41 }, { 247, 28 }, { 296, 27 }, { 304, 43 } }, { { 240, 44 }, { 304, 44 } }, 0.1, BLUED, 2)
	t:box(250, 291, 33, 41, 0.102, BLACK)
	t:box(252, 289, 36, 41, 0.103, BLUED)
	t:box(310, 458, 82, 87, 0.11, BLUED)
	t:profile({ { 350, 85 }, { 458, 85 } }, { { 350, 98 }, { 405, 102 }, { 440, 100 }, { 448, 128 }, { 458, 128 } }, 0.1, BLUED)
	for _, p in { { 358, 88, 9 }, { 383, 88, 7 }, { 430, 88, 7 }, { 447, 97, 7 } } do
		t:disc(p[1], p[2], p[3], 0.115, STEEL)
	end
	t:box(397, 420, 90, 95, 0.115, STEEL)
	t:bar({ { 404, 100 }, { 408, 118 }, { 418, 127 }, { 456, 128 } }, 3.5, 0.05, BLUED)
	t:bar({ { 419, 101 }, { 420, 112 }, { 427, 123 } }, 3.5, 0.03, STEEL)
	t:box(460, 491, 62, 202, 0.08, of(STEEL, "mag"))
	t:box(459, 492, 198, 203, 0.088, of(BLUED, "mag"))
	t:box(451, 460, 70, 201, 0.034, of(BLUED, "mag"))
	for i = 0, 3 do
		t:disc(478, 96 + i * 26, 5, 0.082, of(BLACK, "mag"))
	end
	t:grip({
		{ 96, 356, 403 }, { 112, 355, 404 }, { 126, 351, 401 }, { 138, 340, 391 }, { 150, 330, 384 }, { 160, 326, 378 },
		{ 167, 326, 374 }, { 170, 328, 366 }, { 178, 334, 363 }, { 184, 342, 362 }, { 189, 352, 362 },
	}, 0.12, WALNUT, 4)
	t:profile({
		{ 30, 128 }, { 34, 121 }, { 44, 117 }, { 180, 84 }, { 187, 84 }, { 197, 95 }, { 212, 91 }, { 240, 85 }, { 312, 84 },
	}, {
		{ 30, 136 }, { 34, 205 }, { 37, 216 }, { 46, 222 }, { 72, 214 }, { 100, 200 }, { 150, 166 }, { 180, 146 }, { 220, 130 },
		{ 280, 117 }, { 296, 111 }, { 306, 101 }, { 312, 86 },
	}, 0.145, WALNUT, 6)
	t:bar({ { 31, 130 }, { 35, 208 } }, 4, 0.11, BLUED)
	t:box(528, 541, 46, 79, 0.135, BLUED)
	t:tube(541, 676, 55.5, 15, BLUED)
	for i = 0, 25 do
		t:tube(543 + i * 5.1, 545.7 + i * 5.1, 55.5, 23 - i * 0.14, if i % 2 == 0 then BLUED else STEEL)
	end
	t:tube(676, 764, 55.5, 14, BLUED)
	t:tube(762, 776, 55.5, 17, BLUED)
	t:tube(775.5, 777, 55.5, 8, BLACK)
	t:profile({ { 764, 38 }, { 768, 33 }, { 772, 33 }, { 775, 38 } }, { { 764, 50 }, { 775, 50 } }, 0.02, BLUED)
	t:profile({ { 541, 70 }, { 677, 70 } }, { { 541, 100 }, { 560, 91 }, { 590, 84 }, { 677, 76 } }, 0.1, WALNUT, 3)
	t:grip({
		{ 76, 594, 677 }, { 84, 603, 670 }, { 94, 607, 660 }, { 104, 605, 657 }, { 113, 597, 659 }, { 117, 592, 655 },
		{ 121, 587, 641 }, { 133, 578, 638 }, { 137, 576, 634 }, { 141, 575, 625 }, { 152, 573, 623 }, { 157, 574, 618 },
		{ 161, 576, 610 }, { 170, 581, 606 }, { 177, 589, 607 }, { 181, 599, 611 },
	}, 0.105, WALNUT, 4)
	t:disc(452, 34, 13, 0.06, of(STEEL, "bolt"))
	t:box(447, 457, 38, 46, 0.05, of(STEEL, "bolt"))
	Guns.annihilator = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.16, 0.02),
		fore = CFrame.new(0, -0.15, -0.84),
		muzzle = v(0, 0.12, -1.43),
		sight = 0.2,
		hip = CFrame.new(0.56, -0.6, -1.15),
		aim = CFrame.new(0, -0.215, -0.95),
		eject = v(0.08, 0.14, -0.46),
	}
end

-- Winchester 1897 trench gun
do
	local t = Trace.frame(433.3, 83.7, 0.00327)
	t:profile({
		{ 42, 102 }, { 50, 98 }, { 170, 90 }, { 284, 82 }, { 292, 83 }, { 305, 96 }, { 318, 100 }, { 336, 93 }, { 360, 81 }, { 412, 62 },
	}, {
		{ 42, 112 }, { 52, 222 }, { 60, 231 }, { 150, 197 }, { 232, 165 }, { 264, 156 }, { 282, 157 }, { 300, 163 }, { 320, 163 },
		{ 340, 141 }, { 370, 121 }, { 395, 112 }, { 412, 109 },
	}, 0.15, WALNUT, 8)
	t:bar({ { 44, 104 }, { 56, 228 } }, 7, 0.115, BLACK)
	t:profile(
		{ { 410, 61 }, { 440, 48 }, { 456, 39 }, { 478, 33 }, { 560, 33 } },
		{ { 410, 109 }, { 450, 102 }, { 470, 95 }, { 560, 94 } },
		0.12,
		BLUED,
		2
	)
	t:box(558, 582, 31, 97, 0.135, BLUED)
	t:box(478, 557, 34, 58, 0.02, of(BLACK, nil, 0.056))
	t:box(482, 550, 42, 51, 0.02, of(BRIGHT, nil, 0.058))
	t:disc(508, 75, 9, 0.125, STEEL)
	t:disc(444, 72, 8, 0.125, STEEL)
	t:disc(429, 88, 8, 0.125, STEEL)
	t:bar({ { 460, 48 }, { 454, 36 }, { 446, 27 } }, 7, 0.034, of(STEEL, "hammer"))
	t:bar({ { 412, 108 }, { 417, 124 }, { 430, 132 }, { 446, 129 }, { 456, 116 }, { 456, 100 } }, 4.5, 0.045, BLUED)
	t:bar({ { 426, 106 }, { 422, 117 } }, 4.5, 0.028, STEEL)
	t:tube(582, 1100, 48, 23, BLUED)
	t:tube(1099, 1101.5, 48, 18, BLACK)
	t:tube(582, 990, 79, 22, BLUED)
	-- The shield and its rows of holes, the bayonet adapter and its lug.
	t:tube(692, 1020, 46, 36, BLUED)
	t:holes(702, 992, 17, 46, 36, 9, { -78, -52, -26, 0, 26, 52, 78 }, { color = "pit", material = "plastic" })
	t:box(692, 700, 62, 66, 0.1, BLUED)
	t:profile({ { 986, 40 }, { 1080, 40 } }, {
		{ 986, 102 }, { 999, 102 }, { 1001, 84 }, { 1010, 72 }, { 1028, 64 }, { 1060, 61 }, { 1070, 66 }, { 1080, 78 },
	}, 0.085, BLUED)
	t:tube(1074, 1092, 48, 30, STEEL)
	t:tube(1076, 1098, 72, 15, STEEL)
	t:disc(1038, 62, 7, 0.11, STEEL)
	t:disc(1074, 32, 5, 0.018, BRASS)
	t:tube(692, 875, 79, 39, of(WALNUT, "pump"))
	for i = 0, 16 do
		t:tube(700 + i * 10.2, 702.2 + i * 10.2, 79, 40, of(BLACK, "pump"))
	end
	t:tube(872, 877, 79, 33, of(BLUED, "pump"))
	t:tube(482, 528, 112, 23, { color = "red", material = "plastic", group = "shell" })
	t:tube(462, 482, 112, 24, of(BRASS, "shell"))
	Guns.trenchgun = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.06, 0.15),
		fore = CFrame.new(0, -0.02, -1.14),
		foreGroup = "pump",
		muzzle = v(0, 0.12, -2.18),
		sight = 0.175,
		hip = CFrame.new(0.55, -0.62, -1.05),
		aim = CFrame.new(0, -0.185, -0.9),
		eject = v(0.1, 0.12, -0.3),
	}
end

-- Ross Mk III, in millimetres: x from the butt, y from the bore
do
	local t = Trace.frame(379, 40.6, 0.0032)
	t:profile({
		{ 0, 40 }, { 8, 32 }, { 240, 22 }, { 262, 25 }, { 285, 32 }, { 310, 31 }, { 345, 17 }, { 375, 6 }, { 420, 4 }, { 596, 4 },
		{ 604, -14 }, { 860, -15 }, { 1120, -13 },
	}, {
		{ 0, 58 }, { 12, 148 }, { 24, 156 }, { 130, 124 }, { 240, 92 }, { 275, 83 }, { 300, 80 }, { 328, 70 }, { 360, 53 },
		{ 400, 46 }, { 640, 44 }, { 700, 36 }, { 1120, 24 },
	}, 0.14, WALNUT, 7)
	t:bar({ { 2, 44 }, { 16, 150 } }, 7, 0.115, STEEL)
	t:tube(600, 1200, 0, 22, BLUED)
	t:tube(1190, 1284, 0, 18, BLUED)
	t:tube(1283, 1286, 0, 9, BLACK)
	-- Receiver: a heavy front ring, two rails and the bridge that carries the sight.
	t:tube(556, 612, 0, 40, BLUED)
	t:box(556, 612, 0, 20, 0.12, BLUED)
	t:box(398, 560, -8, 18, 0.02, of(BLUED, nil, 0.052))
	t:box(398, 560, -8, 18, 0.02, of(BLUED, nil, -0.052))
	t:box(398, 560, 8, 18, 0.1, BLACK)
	t:box(398, 432, -17, 10, 0.108, BLUED)
	t:box(392, 436, -26, -16, 0.07, BLUED)
	t:box(424, 429, -52, -24, 0.062, BLUED)
	t:box(422, 431, -42, -34, 0.072, STEEL)
	t:disc(410, -22, 10, 0.1, STEEL)
	-- Magazine, guard, bands and nose.
	t:profile({ { 424, 40 }, { 524, 40 } }, { { 424, 64 }, { 436, 82 }, { 512, 74 }, { 524, 46 } }, 0.085, BLUED)
	t:bar({ { 344, 56 }, { 349, 76 }, { 364, 86 }, { 394, 85 }, { 412, 72 }, { 424, 62 } }, 5, 0.05, BLUED)
	t:bar({ { 384, 50 }, { 378, 64 }, { 382, 78 } }, 5, 0.03, STEEL)
	t:box(846, 868, -17, 32, 0.148, STEEL)
	t:bar({ { 852, 32 }, { 850, 46 }, { 864, 46 }, { 862, 32 } }, 4, 0.05, STEEL)
	t:profile({ { 1096, -16 }, { 1150, -14 }, { 1160, -10 } }, { { 1096, 27 }, { 1150, 25 }, { 1160, 12 } }, 0.135, STEEL, 4)
	t:box(1140, 1186, 14, 26, 0.04, STEEL)
	t:bar({ { 250, 90 }, { 246, 106 }, { 262, 102 }, { 264, 88 } }, 4, 0.05, STEEL)
	-- Hooded foresight.
	t:box(1256, 1276, -20, -8, 0.05, BLUED)
	t:tube(1254, 1278, -26, 24, BLUED)
	t:tube(1253, 1279, -26, 18, BLACK)
	t:box(1264, 1268, -32, -16, 0.012, BRIGHT)
	-- Straight-pull bolt: sleeve, body and the handle turned down on the right.
	t:tube(386, 440, -2, 27, of(STEEL, "bolt"))
	t:tube(440, 556, -2, 21, of(BRIGHT, "bolt"))
	t:box(392, 406, -4, 8, 0.1, of(STEEL, "bolt", 0.07))
	t:bar({ { 399, 2 }, { 396, 24 } }, 10, 0.034, of(STEEL, "bolt", 0.118))
	table.insert(t.pieces, {
		shape = "s",
		size = v(0.075, 0.075, 0.075),
		cf = CFrame.new(t:at(395, 30, 0.13)),
		color = "steel",
		material = "metal",
		group = "bolt",
	})
	-- Warner & Swasey glass, hung on the left so the charger still goes in.
	t:box(420, 540, -44, -10, 0.075, of(BLUED, nil, -0.105))
	t:profile({ { 436, -56 }, { 452, -62 }, { 506, -62 }, { 522, -52 } }, { { 436, -42 }, { 522, -42 } }, 0.07, of(BLUED, nil, -0.105))
	t:tube(384, 422, -30, 28, of(BLACK, nil, -0.105))
	t:tube(538, 556, -28, 26, of(BLUED, nil, -0.105))
	t:disc(470, -66, 20, 0.05, of(BRASS, nil, -0.105))
	t:box(446, 451, -110, -4, 0.05, of(STEEL, "clip"))
	t:rounds(5, 450, 528, -14, 16, 12.5)
	Guns.ross = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.06, 0.15),
		fore = CFrame.new(0, 0, -1.1),
		muzzle = v(0, 0.13, -2.9),
		sight = 0.24,
		hip = CFrame.new(0.55, -0.62, -1.0),
		aim = CFrame.new(0.105, -0.226, -0.75),
		eject = v(0.05, 0.18, -0.3),
	}
end

-- Lewis gun
do
	local t = Trace.frame(373, 195.6, 0.0027)
	t:profile({
		{ 37, 190 }, { 43, 178 }, { 150, 177 }, { 168, 182 }, { 182, 180 }, { 205, 169 }, { 240, 160 }, { 285, 156 },
	}, {
		{ 37, 204 }, { 52, 262 }, { 60, 269 }, { 130, 246 }, { 180, 229 }, { 232, 215 }, { 285, 209 },
	}, 0.14, DARK, 5)
	t:bar({ { 39, 190 }, { 55, 264 } }, 5, 0.11, STEEL)
	t:profile({ { 268, 156 }, { 420, 154 }, { 606, 150 } }, { { 268, 208 }, { 330, 213 }, { 606, 211 } }, 0.135, BLUED, 2)
	t:profile({ { 290, 178 }, { 320, 172 }, { 410, 170 } }, { { 290, 184 }, { 410, 177 } }, 0.142, STEEL)
	t:box(268, 366, 130, 156, 0.075, BLUED)
	t:box(276, 360, 127, 131, 0.05, STEEL)
	t:box(280, 286, 86, 132, 0.055, BLUED)
	t:box(278, 288, 96, 103, 0.07, STEEL)
	t:box(340, 420, 142, 156, 0.1, BLUED)
	t:disc(484, 218, 58, 0.11, BLUED)
	t:disc(484, 226, 20, 0.118, STEEL)
	t:box(606, 1000, 210, 222, 0.05, BLUED)
	-- Radiator casing: the wide tube, its clamps, then the narrower mouth.
	t:tube(602, 1036, 170, 78, BLUED)
	t:tube(1030, 1046, 168, 72, BLUED)
	t:tube(1040, 1206, 167, 64, BLUED)
	t:tube(1190, 1211, 167, 69, STEEL)
	t:tube(1210, 1212.5, 167, 52, BLACK)
	t:tube(602, 626, 170, 83, STEEL)
	t:tube(654, 677, 170, 83, STEEL)
	t:tube(866, 900, 170, 83, STEEL)
	t:profile({ { 1030, 132 }, { 1034, 108 }, { 1042, 108 }, { 1046, 132 } }, { { 1030, 136 }, { 1046, 136 } }, 0.03, BLUED)
	for _, side in { -0.04, 0.04 } do
		t:bar({ { 884, 212 }, { 1010, 222 }, { 1130, 222 } }, 9, 0.026, of(BLUED, nil, side))
		t:box(1124, 1140, 210, 236, 0.05, of(STEEL, nil, side * 1.2))
	end
	t:box(872, 896, 204, 222, 0.1, BLUED)
	t:grip({
		{ 210, 335, 396 }, { 222, 342, 388 }, { 240, 343, 384 }, { 258, 336, 381 }, { 274, 329, 376 }, { 284, 331, 372 },
	}, 0.115, DARK, 4)
	t:bar({ { 380, 212 }, { 382, 230 }, { 395, 238 }, { 415, 238 }, { 430, 228 }, { 440, 211 } }, 4, 0.045, BLUED)
	t:bar({ { 404, 212 }, { 401, 222 }, { 407, 234 } }, 4, 0.028, STEEL)
	-- The pan: a dished disc with its edge cut into ribs, over a brass hub.
	local function pan(shape: string, size: Vector3, cf: CFrame, color: string)
		table.insert(t.pieces, { shape = shape, size = size, cf = cf, color = color, material = "metal", group = "mag" })
	end
	local centre = CFrame.new(t:at(500, 130))
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	pan("c", v(0.085, 0.5, 0.5), centre * flat, "blued")
	pan("c", v(0.112, 0.36, 0.36), centre * flat, "blued")
	pan("c", v(0.118, 0.3, 0.3), centre * flat, "black")
	pan("c", v(0.122, 0.27, 0.27), centre * flat, "blued")
	pan("c", v(0.135, 0.09, 0.09), centre * flat, "brass")
	pan("c", v(0.142, 0.045, 0.045), centre * flat, "black")
	for i = 0, 23 do
		local spoke = centre * CFrame.Angles(0, i * math.pi / 12, 0)
		pan("b", v(0.016, 0.094, 0.08), spoke * CFrame.new(0, 0, 0.213), "blued")
	end
	t:box(462, 480, 186, 196, 0.07, of(BRIGHT, "bolt", 0.095))
	t:box(330, 476, 189, 193, 0.02, of(BLACK, nil, 0.062))
	-- Bipod, down. Drawn only while the gun is resting on something.
	for _, side in { -1, 1 } do
		local leg = CFrame.new(side * 0.13, -0.2, -1.62) * CFrame.Angles(math.rad(6), 0, math.rad(side * 26))
		table.insert(t.pieces, { shape = "b", size = v(0.035, 0.46, 0.035), cf = leg, color = "steel", material = "metal", group = "bipod" })
		table.insert(t.pieces, { shape = "b", size = v(0.09, 0.03, 0.11), cf = leg * CFrame.new(0, -0.23, 0), color = "blued", material = "metal", group = "bipod" })
	end
	Guns.lewis = {
		pieces = t.pieces,
		grip = CFrame.new(0, -0.13, 0.04),
		fore = CFrame.new(-0.06, -0.06, -0.92),
		muzzle = v(0, 0.08, -2.27),
		sight = 0.26,
		hip = CFrame.new(0.5, -0.72, -1.2),
		aim = CFrame.new(0, -0.268, -1.0),
		eject = v(0.1, 0.03, -0.3),
	}
end

-- M1917 bayonet
do
	local t = Trace.frame(640, 177, 0.0019)
	t:profile(
		{ { 690, 156 }, { 1040, 157 }, { 1072, 159 }, { 1100, 164 } },
		{ { 690, 177 }, { 1044, 177 }, { 1074, 172 }, { 1100, 165 } },
		0.014,
		BRIGHT
	)
	t:profile({ { 690, 161 }, { 1060, 161 } }, { { 690, 173 }, { 1050, 173 }, { 1060, 170 } }, 0.028, BRIGHT)
	t:box(700, 1010, 164, 169, 0.029, STEEL)
	t:box(668, 692, 155, 178, 0.034, BLUED)
	t:box(664, 671, 140, 197, 0.06, BLUED)
	t:tube(664, 671, 130, 32, BLUED)
	t:tube(663.4, 671.6, 130, 21, BLACK)
	t:profile({ { 584, 158 }, { 666, 157 } }, { { 584, 180 }, { 608, 184 }, { 640, 179 }, { 666, 181 } }, 0.085, WALNUT, 3)
	t:box(616, 619, 156, 182, 0.088, BLACK)
	t:box(627, 630, 156, 181, 0.088, BLACK)
	t:disc(600, 169, 8, 0.09, STEEL)
	t:disc(650, 169, 8, 0.09, STEEL)
	t:profile({ { 548, 166 }, { 555, 157 }, { 586, 157 } }, { { 548, 172 }, { 557, 183 }, { 568, 181 }, { 586, 179 } }, 0.07, BLUED, 3)
	Guns.knife = {
		pieces = t.pieces,
		grip = CFrame.new(0, 0, 0.05),
		muzzle = v(0, 0, -0.85),
		sight = 0,
		hip = CFrame.new(0.65, -0.62, -1.3) * CFrame.Angles(math.rad(10), math.rad(15), math.rad(-25)),
	}
end

return Guns
