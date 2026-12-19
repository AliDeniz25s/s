local Lib = {}
local C3 = Color3.fromRGB
local M = Enum.Material
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
Lib.SPACING = 30          -- studs between props along each wall (bigger = fewer props)
Lib.WALL_DEPTH = 22       -- how far from the wall props may stand
Lib.SCATTER = 12          -- extra props scattered in the middle of each stage
Lib.KEEP_CLEAR = 26       -- radius kept free around every egg / monster marker
Lib.TILE = 30             -- checker tile size (use 40 on very big stages)
Lib.SCATTER_AREA = 0      -- if > 0, scatter count = max(SCATTER, stageArea / SCATTER_AREA)
Lib.CHECKER_TILES = true  -- flat checker tiles on the floor
Lib.WALL_TRIMS = true     -- neon strips on the walls
Lib.WALL_SIGNS = true     -- "STAGE N - NAME" signs on the walls
local function put(parent, name, size, cf, color, mat, shape, tr)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	if tr then p.Transparency = tr end
	p.Parent = parent
	return p
end
local function builder(parent, base, s)
	local b = { }
	local V = Vector3.new
	function b.box(sz, off, col, mat, rot)
		local cf = base * CFrame.new(off * s)
		if rot then cf = cf * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z)) end
		return put(parent, "P", sz * s, cf, col, mat)
	end
	function b.ball(d, off, col, mat)
		return put(parent, "P", V(d, d, d) * s, base * CFrame.new(off * s), col, mat, BALL)
	end
	function b.cyl(h, d, off, col, mat)
		return put(parent, "P", V(h, d, d) * s, base * CFrame.new(off * s) * CFrame.Angles(0, 0, math.pi / 2), col, mat, CYL)
	end
	function b.light(part, col, range)
		local l = Instance.new("PointLight")
		l.Color = col
		l.Range = range
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = part
	end
	return b
end
local V = Vector3.new
local N = M.Neon
local KITS = {}
function KITS.tree(b, p, r)
	b.box(V(1.6, 8, 1.6), V(0, 4, 0), p.a, M.Wood)
	b.box(V(8, 4, 8), V(0, 9, 0), p.b)
	b.box(V(5.6, 3, 5.6), V(0, 12, 0), p.b)
	b.box(V(3, 2, 3), V(0, 14, 0), p.b)
end
function KITS.pine(b, p, r)
	b.box(V(1.4, 5, 1.4), V(0, 2.5, 0), p.a, M.Wood)
	for i = 0, 3 do b.box(V(9 - i * 2.2, 3, 9 - i * 2.2), V(0, 6 + i * 2.6, 0), p.b) end
end
function KITS.bush(b, p, r)
	b.box(V(5, 3, 5), V(0, 1.5, 0), p.b)
	b.box(V(3.4, 2.4, 3.4), V(1, 3.6, 0.5), p.b)
end
function KITS.flower(b, p, r)
	for i = 1, 3 do
		local x, z = (i - 2) * 2, (r:NextNumber() - 0.5) * 3
		b.box(V(0.3, 2.4, 0.3), V(x, 1.2, z), p.b)
		b.box(V(1.4, 0.5, 1.4), V(x, 2.6, z), p.c, N)
	end
end
function KITS.mushroom(b, p, r)
	b.box(V(1.4, 3, 1.4), V(0, 1.5, 0), C3(240, 235, 220))
	b.box(V(5, 1.6, 5), V(0, 3.6, 0), p.c)
	b.box(V(3.4, 0.6, 3.4), V(0, 4.6, 0), p.c)
	b.box(V(0.8, 0.3, 0.8), V(1, 4.5, 1), C3(255, 255, 255))
end
function KITS.cactus(b, p, r)
	b.box(V(2.2, 9, 2.2), V(0, 4.5, 0), p.b)
	b.box(V(4, 1.6, 1.6), V(-2.2, 5, 0), p.b)
	b.box(V(1.6, 3, 1.6), V(-3.8, 6.4, 0), p.b)
	b.box(V(4, 1.6, 1.6), V(2.2, 3.4, 0), p.b)
	b.box(V(1.6, 2.6, 1.6), V(3.8, 4.5, 0), p.b)
end
function KITS.rock(b, p, r)
	b.box(V(5, 3.4, 4.4), V(0, 1.7, 0), p.d, M.Slate, V(0, 20, 0))
	b.box(V(3, 2.4, 3), V(1.5, 3.6, 0.5), p.d, M.Slate, V(10, 45, 8))
end
function KITS.boulder(b, p, r)
	b.box(V(9, 6, 8), V(0, 3, 0), p.d, M.Slate, V(0, 30, 0))
	b.box(V(5, 4, 5), V(-1, 7, 0), p.d, M.Slate, V(12, 10, 10))
end
function KITS.crystal(b, p, r)
	b.box(V(2.4, 8, 2.4), V(0, 4, 0), p.c, N, V(0, 30, 8))
	b.box(V(1.8, 5.5, 1.8), V(2.6, 2.8, 0.6), p.c, M.Glass, V(0, 10, -18))
	b.box(V(1.6, 4.4, 1.6), V(-2.4, 2.2, -0.4), p.c, N, V(0, 50, 20))
	b.box(V(5, 0.8, 5), V(0, 0.4, 0), p.d, M.Slate)
end
function KITS.icespike(b, p, r)
	b.box(V(2.6, 10, 2.6), V(0, 5, 0), p.c, M.Ice, V(0, 20, 5))
	b.box(V(1.8, 6, 1.8), V(2.4, 3, 1), p.b, M.Ice, V(0, 0, -15))
	b.box(V(1.6, 4, 1.6), V(-2.2, 2, -1), p.b, M.Ice, V(0, 40, 18))
end
function KITS.snowman(b, p, r)
	local w = C3(245, 248, 255)
	b.ball(5, V(0, 2.5, 0), w, M.Snow)
	b.ball(3.6, V(0, 6.3, 0), w, M.Snow)
	b.ball(2.4, V(0, 9, 0), w, M.Snow)
	b.box(V(0.4, 0.4, 1.4), V(0, 9, -1.4), C3(255, 140, 40))
	b.box(V(0.4, 0.4, 0.3), V(-0.5, 9.5, -1), C3(0, 0, 0))
	b.box(V(0.4, 0.4, 0.3), V(0.5, 9.5, -1), C3(0, 0, 0))
end
function KITS.lavapool(b, p, r)
	b.cyl(0.4, 9, V(0, 0.2, 0), p.c, N)
	b.box(V(2.4, 2, 2.4), V(4.4, 1, 1), p.d, M.Slate, V(0, 30, 0))
	b.box(V(2, 1.6, 2), V(-4, 0.8, -1.5), p.d, M.Slate, V(0, 10, 0))
end
function KITS.pool(b, p, r)
	b.cyl(0.4, 10, V(0, 0.2, 0), p.c, M.Glass)
	b.box(V(2.2, 1.6, 2.2), V(4.6, 0.8, 0), p.d, M.Slate)
end
function KITS.spire(b, p, r)
	for i = 0, 4 do b.box(V(4.4 - i * 0.8, 3.2, 4.4 - i * 0.8), V(0, 1.6 + i * 3.2, 0), p.d, M.Slate, V(0, i * 12, 0)) end
	b.box(V(1.4, 2.4, 1.4), V(0, 17.4, 0), p.c, N)
end
function KITS.candycane(b, p, r)
	for i = 0, 5 do b.box(V(1.4, 1.6, 1.4), V(0, 0.8 + i * 1.6, 0), (i % 2 == 0) and C3(255, 255, 255) or C3(255, 60, 90)) end
	for i = 0, 2 do b.box(V(1.6, 1.4, 1.4), V(0.8 + i * 1.4, 10, 0), (i % 2 == 0) and C3(255, 255, 255) or C3(255, 60, 90)) end
end
function KITS.lollipop(b, p, r)
	b.box(V(0.7, 7, 0.7), V(0, 3.5, 0), C3(250, 250, 250))
	b.cyl(0.8, 5, V(0, 8.2, 0) , p.c)
	b.cyl(0.9, 3, V(0, 8.2, 0), C3(255, 255, 255))
end
function KITS.gumdrop(b, p, r)
	b.ball(5.5, V(0, 1.6, 0), p.c, M.SmoothPlastic)
	b.box(V(7, 0.6, 7), V(0, 0.3, 0), C3(255, 255, 255))
end
function KITS.cupcake(b, p, r)
	b.box(V(4.6, 2.6, 4.6), V(0, 1.3, 0), p.a)
	b.box(V(5, 1.6, 5), V(0, 3.4, 0), p.c)
	b.box(V(3.4, 1.4, 3.4), V(0, 4.8, 0), p.b)
	b.ball(1.2, V(0, 6, 0), C3(255, 60, 70))
end
function KITS.planet(b, p, r)
	b.ball(8, V(0, 14, 0), p.b, M.Glass)
	b.cyl(0.4, 14, V(0, 14, 0), p.c, N).CFrame *= CFrame.Angles(0.5, 0, 0)
	b.box(V(1, 9, 1), V(0, 4.5, 0), p.d, M.Metal)
end
function KITS.obelisk(b, p, r)
	b.box(V(3, 12, 3), V(0, 6, 0), p.d, M.Slate)
	b.box(V(2, 2, 2), V(0, 13, 0), p.c, N)
	b.box(V(4.4, 1, 4.4), V(0, 0.5, 0), p.a, M.Slate)
end
function KITS.arch(b, p, r)
	b.box(V(2.4, 11, 2.4), V(-5, 5.5, 0), p.d, M.Slate)
	b.box(V(2.4, 11, 2.4), V(5, 5.5, 0), p.d, M.Slate)
	b.box(V(13, 2.4, 2.8), V(0, 12, 0), p.d, M.Slate)
	b.box(V(8, 0.5, 0.5), V(0, 10.5, -1.2), p.c, N)
end
function KITS.brazier(b, p, r)
	b.box(V(1, 4, 1), V(0, 2, 0), p.d, M.Metal)
	b.box(V(3.4, 1.2, 3.4), V(0, 4.4, 0), p.d, M.Metal)
	local f = b.box(V(2.2, 2.4, 2.2), V(0, 6, 0), p.c, N)
	b.light(f, p.c, 16)
end
function KITS.bones(b, p, r)
	local w = C3(235, 230, 210)
	b.box(V(1, 0.8, 6), V(0, 0.4, 0), w, nil, V(0, 25, 0))
	b.box(V(0.8, 0.8, 4.6), V(1.6, 0.4, 1), w, nil, V(0, -30, 0))
	b.box(V(0.8, 0.8, 4), V(-1.8, 0.4, 0.5), w, nil, V(0, 70, 0))
end
function KITS.skull(b, p, r)
	local w = C3(235, 230, 210)
	b.box(V(4, 3.4, 3.8), V(0, 3.2, 0), w)
	b.box(V(3, 1.2, 3), V(0, 1.2, 0), w)
	b.box(V(0.9, 0.9, 0.5), V(-0.9, 3.4, -1.9), p.c, N)
	b.box(V(0.9, 0.9, 0.5), V(0.9, 3.4, -1.9), p.c, N)
	b.box(V(5, 1.6, 2), V(0, 0.8, 0.4), p.a, M.Slate)
end
function KITS.coral(b, p, r)
	b.box(V(1.4, 5, 1.4), V(0, 2.5, 0), p.c)
	b.box(V(1.2, 3, 1.2), V(1.6, 4.8, 0), p.c, nil, V(0, 0, -25))
	b.box(V(1.2, 3.4, 1.2), V(-1.6, 4.6, 0), p.b, nil, V(0, 0, 25))
	b.box(V(5, 0.8, 5), V(0, 0.4, 0), p.d)
end
function KITS.kelp(b, p, r)
	for i = 1, 3 do
		b.box(V(0.8, 8 + i * 2, 0.8), V((i - 2) * 1.6, 4 + i, 0), p.b, nil, V(0, 0, (i - 2) * 6))
	end
end
function KITS.bubbles(b, p, r)
	for i = 1, 4 do b.ball(1.6 + i * 0.5, V((i - 2.5) * 2, 3 + i * 3.2, (i % 2) * 2), p.c, M.Glass) end
end
function KITS.barrel(b, p, r)
	b.cyl(3.4, 2.8, V(0, 1.7, 0), p.a, M.Wood)
	b.cyl(0.4, 3, V(0, 0.9, 0), p.d, M.Metal)
	b.cyl(0.4, 3, V(0, 2.6, 0), p.d, M.Metal)
	b.box(V(3, 3, 3), V(4, 1.5, 1), p.a, M.Wood, V(0, 20, 0))
end
function KITS.cloud(b, p, r)
	local w = C3(250, 252, 255)
	b.ball(6, V(0, 18, 0), w, M.SmoothPlastic)
	b.ball(7.5, V(4.5, 17, 1), w)
	b.ball(5.4, V(-4.4, 17.4, -1), w)
end
function KITS.banner(b, p, r)
	b.box(V(0.6, 14, 0.6), V(0, 7, 0), p.d, M.Metal)
	b.box(V(0.3, 6, 4), V(0, 10.5, 2.2), p.c, M.Fabric)
	b.box(V(0.4, 2, 2), V(0, 10.5, 2.2), p.b, M.Fabric)
end
function KITS.pillar(b, p, r)
	b.box(V(4, 1, 4), V(0, 0.5, 0), p.d, M.Slate)
	b.box(V(3, 9, 3), V(0, 5.5, 0), p.d, M.Slate)
	b.box(V(4, 1, 4), V(0, 10.5, 0), p.d, M.Slate)
	b.box(V(2.2, 2, 2.2), V(2.6, 0.8, 2.6), p.d, M.Slate, V(0, 25, 0))
end
function KITS.totem(b, p, r)
	for i = 0, 3 do
		b.box(V(3.4, 3, 3.4), V(0, 1.5 + i * 3, 0), (i % 2 == 0) and p.a or p.b, M.Wood)
		b.box(V(0.8, 0.6, 0.4), V(-0.8, 1.9 + i * 3, -1.8), p.c, N)
		b.box(V(0.8, 0.6, 0.4), V(0.8, 1.9 + i * 3, -1.8), p.c, N)
	end
	b.box(V(7, 0.8, 1.4), V(0, 9, 0), p.c, M.Wood)
end
function KITS.dune(b, p, r)
	b.box(V(14, 2, 10), V(0, 1, 0), p.a, M.Sand, V(0, 20, 0))
	b.box(V(8, 2, 6), V(1, 2.6, 0), p.a, M.Sand, V(0, 20, 0))
end
function KITS.deadtree(b, p, r)
	b.box(V(1.6, 9, 1.6), V(0, 4.5, 0), p.d, M.Wood)
	b.box(V(0.9, 5, 0.9), V(2, 8, 0), p.d, M.Wood, V(0, 0, -40))
	b.box(V(0.9, 4, 0.9), V(-1.8, 7, 0), p.d, M.Wood, V(0, 0, 45))
	b.box(V(0.7, 3, 0.7), V(2.9, 10.4, 0), p.d, M.Wood, V(0, 0, 10))
end
function KITS.thorns(b, p, r)
	for i = 1, 5 do
		b.box(V(0.8, 6 - i * 0.5, 0.8), V((i - 3) * 1.4, 3, (i % 2) * 1.2 - 0.6), p.d, nil, V(r:NextNumber(-20, 20), 0, r:NextNumber(-20, 20)))
	end
	b.box(V(0.9, 0.9, 0.9), V(0, 6.2, 0), p.c, N)
end
function KITS.portal(b, p, r)
	b.box(V(1.4, 12, 1.4), V(-4.4, 6, 0), p.d, M.Metal)
	b.box(V(1.4, 12, 1.4), V(4.4, 6, 0), p.d, M.Metal)
	b.box(V(10.2, 1.4, 1.4), V(0, 12.4, 0), p.d, M.Metal)
	b.box(V(8, 11, 0.3), V(0, 6, 0), p.c, N, nil).Transparency = 0.55
end
function KITS.neonpillar(b, p, r)
	b.box(V(2.6, 12, 2.6), V(0, 6, 0), p.d, M.Metal)
	for i = 1, 3 do b.box(V(2.9, 0.5, 2.9), V(0, i * 3, 0), p.c, N) end
end
function KITS.lantern(b, p, r)
	b.box(V(0.6, 8, 0.6), V(0, 4, 0), p.d, M.Metal)
	local f = b.box(V(1.8, 2, 1.8), V(0, 9, 0), p.c, N)
	b.light(f, p.c, 18)
end
function KITS.pumpkin(b, p, r)
	b.box(V(4.4, 3.6, 4.4), V(0, 1.8, 0), C3(240, 120, 20))
	b.box(V(0.7, 1.4, 0.7), V(0, 4.2, 0), C3(60, 110, 40))
	b.box(V(0.9, 0.9, 0.3), V(-1, 2.3, -2.2), C3(255, 230, 100), N)
	b.box(V(0.9, 0.9, 0.3), V(1, 2.3, -2.2), C3(255, 230, 100), N)
end
function KITS.tombstone(b, p, r)
	b.box(V(4, 5.4, 1.2), V(0, 2.7, 0), p.d, M.Slate, V(0, 0, r:NextNumber(-8, 8)))
	b.box(V(3, 0.5, 0.3), V(0, 3.6, -0.7), p.c, N)
	b.box(V(5, 0.8, 3), V(0, 0.4, 0.6), p.d, M.Slate)
end
function KITS.gear(b, p, r)
	b.cyl(1, 8, V(0, 5, 0), p.d, M.Metal).CFrame *= CFrame.Angles(0, 0, 0)
	for i = 0, 3 do b.box(V(2, 9, 1), V(0, 5, 0), p.d, M.Metal, V(0, 0, i * 45)) end
	b.ball(2, V(0, 5, 0), p.c, N)
end
function KITS.pyramid(b, p, r)
	for i = 0, 4 do b.box(V(12 - i * 2.4, 2, 12 - i * 2.4), V(0, 1 + i * 2, 0), p.a, M.Sandstone) end
	b.box(V(1.4, 1.4, 1.4), V(0, 10.6, 0), p.c, N)
end
function KITS.bamboo(b, p, r)
	for i = 1, 4 do
		local x, z = (i - 2.5) * 1.4, (i % 2) * 1.4 - 0.7
		b.box(V(0.7, 12 + i, 0.7), V(x, 6 + i / 2, z), p.b)
		b.box(V(0.9, 0.3, 0.9), V(x, 4, z), p.a)
		b.box(V(0.9, 0.3, 0.9), V(x, 8, z), p.a)
	end
end
function KITS.floaters(b, p, r)
	for i = 1, 3 do
		local y = 8 + i * 4
		b.box(V(4 - i * 0.5, 1.6, 4 - i * 0.5), V((i - 2) * 3, y, (i % 2) * 2), p.d, M.Slate, V(0, i * 30, 0))
		b.box(V(2.4, 0.4, 2.4), V((i - 2) * 3, y - 1, (i % 2) * 2), p.c, N)
	end
end
function KITS.reeds(b, p, r)
	for i = 1, 6 do b.box(V(0.4, 5 + (i % 3), 0.4), V((i - 3.5) * 0.8, 2.6, (i % 2) * 1.2), p.b, nil, V(0, 0, (i - 3.5) * 3)) end
	b.box(V(0.9, 1.6, 0.9), V(0, 5.6, 0), p.a)
end
function KITS.lilypad(b, p, r)
	b.cyl(0.3, 5, V(0, 0.15, 0), p.b)
	b.cyl(0.32, 3.4, V(2.4, 0.15, 2), p.b)
	b.box(V(0.8, 0.8, 0.8), V(0, 0.7, 0), p.c, N)
end
function KITS.stump(b, p, r)
	b.cyl(2.6, 4, V(0, 1.3, 0), p.a, M.Wood)
	b.cyl(0.3, 3.4, V(0, 2.6, 0), p.c, M.Wood)
end
function KITS.rod(b, p, r)
	b.box(V(0.5, 14, 0.5), V(0, 7, 0), p.d, M.Metal)
	b.box(V(1.6, 0.4, 1.6), V(0, 14.2, 0), p.c, N)
	b.box(V(0.4, 3, 0.4), V(1.2, 12, 0), p.d, M.Metal, V(0, 0, -30))
end
function KITS.maple(b, p, r)
	b.box(V(1.8, 7, 1.8), V(0, 3.5, 0), p.a, M.Wood)
	b.box(V(9, 3, 9), V(0, 8, 0), p.c)
	b.box(V(6, 3, 6), V(0, 10.6, 0), p.b)
	b.box(V(5, 0.3, 5), V(6, 0.15, 3), p.c)
end
local function pal(a, b, c, d) return { a = C3(a[1], a[2], a[3]), b = C3(b[1], b[2], b[3]), c = C3(c[1], c[2], c[3]), d = C3(d[1], d[2], d[3]) } end
local SETS = {
	meadow = { kits = { "tree", "bush", "flower", "flower", "rock", "mushroom", "stump" }, pal = pal({ 110, 75, 40 }, { 70, 170, 80 }, { 255, 120, 170 }, { 125, 130, 135 }) },
	jungle = { kits = { "tree", "bamboo", "bush", "totem", "flower", "mushroom", "reeds" }, pal = pal({ 95, 65, 35 }, { 40, 140, 60 }, { 255, 170, 60 }, { 90, 100, 80 }) },
	desert = { kits = { "cactus", "dune", "rock", "pyramid", "bones", "deadtree", "obelisk" }, pal = pal({ 225, 190, 120 }, { 80, 150, 70 }, { 255, 210, 90 }, { 175, 140, 90 }) },
	swamp = { kits = { "deadtree", "reeds", "lilypad", "mushroom", "pool", "stump", "bush" }, pal = pal({ 85, 70, 45 }, { 70, 110, 50 }, { 160, 230, 90 }, { 80, 85, 70 }) },
	ice = { kits = { "icespike", "snowman", "pine", "icespike", "rock", "crystal", "bubbles" }, pal = pal({ 110, 90, 70 }, { 225, 240, 250 }, { 120, 220, 255 }, { 160, 190, 215 }) },
	lava = { kits = { "lavapool", "spire", "brazier", "rock", "thorns", "boulder", "deadtree" }, pal = pal({ 60, 40, 35 }, { 80, 50, 45 }, { 255, 110, 30 }, { 50, 42, 42 }) },
	shadow = { kits = { "deadtree", "tombstone", "thorns", "spire", "neonpillar", "skull", "portal" }, pal = pal({ 50, 40, 60 }, { 60, 50, 85 }, { 170, 90, 255 }, { 38, 34, 50 }) },
	crystal = { kits = { "crystal", "crystal", "crystal", "obelisk", "rock", "arch", "floaters" }, pal = pal({ 100, 90, 130 }, { 150, 110, 220 }, { 220, 150, 255 }, { 90, 85, 120 }) },
	candy = { kits = { "candycane", "lollipop", "gumdrop", "cupcake", "candycane", "lollipop", "gumdrop" }, pal = pal({ 150, 100, 70 }, { 255, 150, 200 }, { 255, 90, 170 }, { 230, 230, 240 }) },
	cosmic = { kits = { "planet", "obelisk", "floaters", "neonpillar", "portal", "crystal", "rod" }, pal = pal({ 60, 50, 110 }, { 90, 80, 200 }, { 120, 220, 255 }, { 38, 34, 80 }) },
	solar = { kits = { "pillar", "brazier", "obelisk", "arch", "banner", "pyramid", "lantern" }, pal = pal({ 225, 185, 80 }, { 255, 215, 90 }, { 255, 150, 40 }, { 205, 170, 80 }) },
	royal = { kits = { "pillar", "banner", "arch", "lantern", "obelisk", "brazier", "pillar" }, pal = pal({ 120, 80, 40 }, { 120, 70, 180 }, { 255, 215, 80 }, { 80, 60, 120 }) },
	dragon = { kits = { "spire", "bones", "skull", "brazier", "boulder", "thorns", "banner" }, pal = pal({ 90, 50, 35 }, { 140, 40, 30 }, { 255, 150, 40 }, { 70, 50, 50 }) },
	void = { kits = { "portal", "floaters", "neonpillar", "obelisk", "thorns", "spire", "crystal" }, pal = pal({ 30, 20, 45 }, { 60, 30, 100 }, { 190, 90, 255 }, { 28, 22, 40 }) },
	toxic = { kits = { "mushroom", "pool", "thorns", "barrel", "deadtree", "bubbles", "reeds" }, pal = pal({ 70, 80, 40 }, { 90, 140, 40 }, { 190, 255, 70 }, { 70, 80, 60 }) },
	ocean = { kits = { "coral", "kelp", "bubbles", "coral", "rock", "barrel", "pool" }, pal = pal({ 150, 120, 80 }, { 50, 160, 140 }, { 255, 130, 150 }, { 80, 110, 140 }) },
	bones = { kits = { "bones", "skull", "tombstone", "deadtree", "pillar", "bones", "thorns" }, pal = pal({ 110, 100, 80 }, { 215, 205, 180 }, { 255, 100, 80 }, { 120, 112, 95 }) },
	storm = { kits = { "rod", "neonpillar", "rock", "boulder", "cloud", "pine", "banner" }, pal = pal({ 80, 70, 60 }, { 80, 100, 130 }, { 120, 230, 255 }, { 70, 80, 100 }) },
	stone = { kits = { "boulder", "pillar", "rock", "obelisk", "arch", "totem", "banner" }, pal = pal({ 110, 100, 90 }, { 120, 125, 135 }, { 255, 210, 80 }, { 110, 115, 125 }) },
	haunted = { kits = { "pumpkin", "tombstone", "deadtree", "lantern", "skull", "thorns", "portal" }, pal = pal({ 70, 50, 40 }, { 90, 70, 110 }, { 255, 160, 40 }, { 60, 55, 75 }) },
	zen = { kits = { "bamboo", "lantern", "rock", "arch", "stump", "banner", "bush" }, pal = pal({ 150, 110, 70 }, { 80, 160, 90 }, { 255, 130, 110 }, { 130, 130, 135 }) },
	tech = { kits = { "gear", "neonpillar", "rod", "portal", "barrel", "lantern", "floaters" }, pal = pal({ 100, 105, 115 }, { 70, 90, 120 }, { 80, 255, 220 }, { 60, 65, 80 }) },
	sky = { kits = { "cloud", "floaters", "banner", "pillar", "arch", "lantern", "cloud" }, pal = pal({ 235, 240, 250 }, { 190, 215, 245 }, { 255, 230, 130 }, { 200, 210, 230 }) },
	autumn = { kits = { "maple", "stump", "pumpkin", "bush", "rock", "deadtree", "mushroom" }, pal = pal({ 100, 65, 35 }, { 190, 80, 30 }, { 240, 170, 50 }, { 120, 100, 85 }) },
}
Lib.SETS = SETS
local KEYWORDS = {
	{ "golden", "solar" }, { "solar", "solar" }, { "sun", "solar" }, { "dawn", "solar" }, { "midas", "solar" }, { "gilded", "solar" },
	{ "meadow", "meadow" }, { "jungle", "jungle" }, { "vine", "jungle" }, { "orchid", "jungle" }, { "moss", "jungle" }, { "thorn", "jungle" },
	{ "desert", "desert" }, { "dune", "desert" }, { "cactus", "desert" }, { "mirage", "desert" }, { "sand", "desert" }, { "pharaoh", "desert" },
	{ "mud", "swamp" }, { "swamp", "swamp" }, { "croc", "swamp" }, { "bog", "swamp" }, { "mangrove", "swamp" }, { "oasis", "swamp" },
	{ "gator", "bones" }, { "bone", "bones" }, { "skeleton", "bones" }, { "grave", "bones" }, { "ribcage", "bones" },
	{ "frost", "ice" }, { "ice", "ice" }, { "yeti", "ice" }, { "glacier", "ice" }, { "blizzard", "ice" }, { "aurora", "ice" }, { "permafrost", "ice" }, { "snow", "ice" },
	{ "magma", "lava" }, { "lava", "lava" }, { "ember", "lava" }, { "cinder", "lava" }, { "volcano", "lava" }, { "ash ", "lava" }, { "obsidian", "lava" }, { "inferno", "lava" },
	{ "shadow", "shadow" }, { "dusk", "shadow" }, { "phantom", "shadow" },
	{ "crystal", "crystal" }, { "amethyst", "crystal" }, { "quartz", "crystal" }, { "emerald", "crystal" }, { "ruby", "crystal" },
	{ "candy", "candy" }, { "gumdrop", "candy" }, { "licorice", "candy" }, { "waffle", "candy" }, { "cotton", "candy" },
	{ "galaxy", "cosmic" }, { "cosmic", "cosmic" }, { "nebula", "cosmic" }, { "comet", "cosmic" }, { "eclipse", "cosmic" }, { "pulsar", "cosmic" },
	{ "royal", "royal" }, { "throne", "royal" }, { "regal", "royal" }, { "duke", "royal" }, { "emperor", "royal" },
	{ "dragon", "dragon" }, { "wyrm", "dragon" }, { "wyvern", "dragon" }, { "rex", "dragon" },
	{ "void", "void" }, { "rift", "void" }, { "null", "void" }, { "abyss", "void" },
	{ "toxic", "toxic" }, { "venom", "toxic" }, { "plague", "toxic" }, { "sludge", "toxic" },
	{ "leviathan", "ocean" }, { "reef", "ocean" }, { "kraken", "ocean" }, { "coral", "ocean" }, { "tidal", "ocean" },
	{ "storm", "storm" }, { "thunder", "storm" }, { "tempest", "storm" }, { "lightning", "storm" },
	{ "pumpkin", "haunted" }, { "reaper", "haunted" }, { "zombie", "haunted" }, { "haunted", "haunted" },
	{ "bamboo", "zen" }, { "samurai", "zen" }, { "cog", "tech" }, { "circuit", "tech" }, { "cyber", "tech" }, { "neon", "tech" },
	{ "cloud", "sky" }, { "sky", "sky" }, { "autumn", "autumn" }, { "maple", "autumn" },
	{ "granite", "stone" }, { "golem", "stone" }, { "stone", "stone" }, { "giant", "stone" },
}
local function spaced(n) return (n:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ")) end
Lib.spaced = spaced
function Lib.pickSet(name, floorColor)
	local l = string.lower(spaced(name)) .. " "
	for _, k in ipairs(KEYWORDS) do
		if string.find(l, k[1], 1, true) then return k[2] end
	end
	if floorColor then
		local h, s, v = floorColor:ToHSV()
		if v < 0.3 then return "shadow" end
		if s < 0.15 then return v > 0.7 and "ice" or "stone" end
		if h < 0.06 or h > 0.94 then return "lava" end
		if h < 0.14 then return "desert" end
		if h < 0.2 then return "solar" end
		if h < 0.45 then return "meadow" end
		if h < 0.7 then return "ice" end
		if h < 0.85 then return "crystal" end
		return "candy"
	end
	return "stone"
end
local function aabb(p)
	local cf, s = p.CFrame, p.Size * 0.5
	local r, u, l = 
-- [SCRIPT TRUNCATED]]]

=== SCRIPT: ServerStorage/StationTierConfig_OLD (ModuleScript) ===
[=[--[[
  ReplicatedStorage.StationTierConfig   (ModuleScript)
  The ONE place where treadmill / trampoline tiers are defined. Nothing else needs editing.

  HOW TO ADD A TIER
   1. Build the machine as a Model. Copy an existing treadmill / trampoline and change it, so that:
        - the anchor part has the same name ("Belt" for treadmills, "BouncePad" for trampolines)
        - every part is a DIRECT child of the Model (the treadmill stripes are Stripe1, Stripe2 ...,
          the trampoline can have a "Disc" part with a ParticleEmitter for the bounce burst)
        - the anchor part faces the same way as in the original (the script lines the anchor part up
          with the spot where the tier 1 machine stands, so your model replaces it exactly there)
      Put the finished Model in  ReplicatedStorage > StationTierModels  and name it e.g. Treadmill_T2.
   2. Add a line below with that model name and the gains. Tiers must be numbered 1, 2, 3 ... with no gaps.
   3. Upgrade a player from your shop script (server side):
          _G.SetStationTier(player, "Treadmill", 2)
      The player's old machine is replaced by the new one right away (only on their own screen, like
      today), a running session is stopped, and the tier is saved with their data.
      Read it with  _G.GetStationTier(player, "Treadmill")  (returns 1 if they never upgraded).

  Fields
    name        shown nowhere yet, handy for your own shop UI
    model       name of the Model inside StationTierModels (leave out for tier 1: it uses the plot's own machine)
    speedGain   speed per second   (treadmill)       before the player's trail multiplier
    jumpGain    jump per bounce    (trampoline)      before the player's trail multiplier
    moneyGain   money per second / per bounce
    padTop      trampoline only: height of the bounce surface above the pad's centre (default 0.25)
