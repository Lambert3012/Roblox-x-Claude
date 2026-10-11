--!strict
-- Builds stylized creature models from parts. Origin = bottom center, creatures face -Z.
-- Used for pet followers (client), display stands (server), hatch reveals and index icons (viewports).

local CreatureVisual = {}

type Ctx = { m: Model, s: number }

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.fromRGB(25, 22, 35)

local function add(c: Ctx, shape: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, extra: { [string]: any }?): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		if shape == "Ball" then
			(p :: Part).Shape = Enum.PartType.Ball
		elseif shape == "Cyl" then
			(p :: Part).Shape = Enum.PartType.Cylinder
		end
	end
	p.Size = size * c.s
	p.CFrame = CFrame.new(cf.Position * c.s) * cf.Rotation
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in extra or {} do
		(p :: any)[k] = v
	end
	p.Parent = c.m
	return p
end

local function ball(c: Ctx, d: Vector3, pos: Vector3, color: Color3, mat: Enum.Material?, extra: { [string]: any }?)
	return add(c, "Ball", d, CFrame.new(pos), color, mat, extra)
end

local function block(c: Ctx, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, extra: { [string]: any }?)
	return add(c, "Block", size, cf, color, mat, extra)
end

-- Pair of cartoon eyes (white, pupil, highlight) on the front (-Z) at height y, spread x.
local function eyes(c: Ctx, y: number, x: number, z: number, size: number, iris: Color3?, glow: boolean?)
	for side = -1, 1, 2 do
		local base = Vector3.new(side * x, y, z)
		if glow then
			ball(c, Vector3.new(size, size * 1.1, size * 0.5), base, iris or WHITE, Enum.Material.Neon)
		else
			ball(c, Vector3.new(size, size * 1.15, size * 0.6), base, WHITE)
			ball(c, Vector3.new(size * 0.62, size * 0.72, size * 0.4), base + Vector3.new(0, -size * 0.05, -size * 0.18), iris or BLACK)
			ball(c, Vector3.new(size * 0.22, size * 0.22, size * 0.15), base + Vector3.new(side * size * 0.12, size * 0.18, -size * 0.32), WHITE, Enum.Material.Neon)
		end
	end
end

local function legs(c: Ctx, color: Color3, w: number, h: number, xs: { number }, zs: { number })
	for _, x in xs do
		for _, z in zs do
			add(c, "Block", Vector3.new(w, h, w), CFrame.new(x, h / 2, z), color)
		end
	end
end

local function glow(c: Ctx, part: BasePart, color: Color3, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range * c.s
	l.Brightness = 1.2
	l.Shadows = false
	l.Parent = part
end

local builders: { [string]: (Ctx) -> () } = {}

builders.Pebblit = function(c)
	local stone = Color3.fromRGB(150, 150, 160)
	ball(c, Vector3.new(2.6, 2.3, 2.5), Vector3.new(0, 1.25, 0), stone, Enum.Material.Slate)
	ball(c, Vector3.new(1.6, 0.9, 1.4), Vector3.new(0.5, 0.6, 0.6), stone:Lerp(WHITE, 0.15), Enum.Material.Slate)
	eyes(c, 1.45, 0.48, -1.05, 0.62)
	local sprout = Color3.fromRGB(130, 255, 200)
	add(c, "Block", Vector3.new(0.45, 1.3, 0.45), CFrame.new(0, 2.8, 0) * CFrame.Angles(0, 0.78, 0.15), sprout, Enum.Material.Glass, { Transparency = 0.1 })
	add(c, "Block", Vector3.new(0.35, 0.9, 0.35), CFrame.new(0.35, 2.55, 0.1) * CFrame.Angles(0, 0.78, -0.5), sprout, Enum.Material.Glass, { Transparency = 0.1 })
	glow(c, ball(c, Vector3.new(0.25, 0.25, 0.25), Vector3.new(0, 3.3, 0), sprout, Enum.Material.Neon), sprout, 5)
	legs(c, stone:Lerp(BLACK, 0.2), 0.5, 0.35, { -0.6, 0.6 }, { -0.3 })
end

builders.Mossling = function(c)
	local moss = Color3.fromRGB(96, 158, 72)
	local rock = Color3.fromRGB(120, 110, 100)
	block(c, Vector3.new(2.3, 2.0, 1.9), CFrame.new(0, 1.5, 0), rock, Enum.Material.Slate)
	block(c, Vector3.new(2.45, 0.8, 2.05), CFrame.new(0, 2.4, 0), moss, Enum.Material.Grass)
	ball(c, Vector3.new(1.2, 0.6, 1.0), Vector3.new(-0.6, 2.85, 0.2), moss:Lerp(WHITE, 0.1), Enum.Material.Grass)
	eyes(c, 1.75, 0.5, -0.98, 0.5, Color3.fromRGB(60, 40, 20))
	add(c, "Wedge", Vector3.new(0.15, 0.9, 0.7), CFrame.new(0.2, 3.25, 0) * CFrame.Angles(0, 0, -0.4), Color3.fromRGB(140, 220, 90))
	add(c, "Wedge", Vector3.new(0.15, 0.7, 0.6), CFrame.new(-0.15, 3.15, 0.1) * CFrame.Angles(0, math.pi, 0.4), Color3.fromRGB(120, 200, 80))
	-- mushroom on the shoulder
	add(c, "Cyl", Vector3.new(0.5, 0.25, 0.25), CFrame.new(0.95, 3.0, 0.3) * CFrame.Angles(0, 0, math.pi / 2), WHITE)
	ball(c, Vector3.new(0.75, 0.45, 0.75), Vector3.new(0.95, 3.3, 0.3), Color3.fromRGB(230, 70, 70))
	for side = -1, 1, 2 do
		block(c, Vector3.new(0.55, 1.2, 0.6), CFrame.new(side * 1.4, 1.4, 0) * CFrame.Angles(0, 0, side * 0.15), rock:Lerp(BLACK, 0.1), Enum.Material.Slate)
	end
	legs(c, rock:Lerp(BLACK, 0.2), 0.7, 0.5, { -0.55, 0.55 }, { 0 })
end

builders.Lumipup = function(c)
	local fur = Color3.fromRGB(255, 236, 170)
	local glowC = Color3.fromRGB(255, 220, 110)
	ball(c, Vector3.new(1.9, 1.6, 2.6), Vector3.new(0, 1.5, 0.3), fur)
	local head = ball(c, Vector3.new(1.9, 1.8, 1.8), Vector3.new(0, 2.55, -0.95), fur)
	glow(c, head, glowC, 8)
	ball(c, Vector3.new(0.9, 0.7, 0.8), Vector3.new(0, 2.25, -1.75), fur:Lerp(WHITE, 0.4))
	ball(c, Vector3.new(0.35, 0.28, 0.25), Vector3.new(0, 2.45, -2.12), BLACK)
	eyes(c, 2.75, 0.45, -1.72, 0.48)
	for side = -1, 1, 2 do
		block(c, Vector3.new(0.35, 1.1, 0.7), CFrame.new(side * 0.95, 2.5, -0.8) * CFrame.Angles(0, 0, side * 0.25), Color3.fromRGB(240, 190, 110))
	end
	ball(c, Vector3.new(0.75, 0.75, 0.75), Vector3.new(0, 2.2, 1.75), glowC, Enum.Material.Neon)
	legs(c, fur:Lerp(BLACK, 0.08), 0.45, 0.9, { -0.55, 0.55 }, { -0.5, 1.0 })
end

builders.Voltkit = function(c)
	local fur = Color3.fromRGB(46, 58, 110)
	local volt = Color3.fromRGB(255, 230, 70)
	ball(c, Vector3.new(1.7, 1.5, 2.6), Vector3.new(0, 1.45, 0.3), fur)
	ball(c, Vector3.new(1.8, 1.6, 1.6), Vector3.new(0, 2.5, -0.95), fur)
	for side = -1, 1, 2 do
		add(c, "Wedge", Vector3.new(0.3, 0.9, 0.7), CFrame.new(side * 0.55, 3.45, -0.9), fur)
		add(c, "Wedge", Vector3.new(0.32, 0.55, 0.4), CFrame.new(side * 0.55, 3.35, -0.95), volt, Enum.Material.Neon)
	end
	eyes(c, 2.6, 0.42, -1.65, 0.46, Color3.fromRGB(80, 255, 230), true)
	-- energy stripes
	for i = 0, 2 do
		block(c, Vector3.new(1.75, 0.14, 0.18), CFrame.new(0, 1.9, -0.2 + i * 0.55) * CFrame.Angles(0, 0, 0.2), volt, Enum.Material.Neon)
	end
	-- zig-zag lightning tail
	local pts = { Vector3.new(0, 1.8, 1.6), Vector3.new(0.3, 2.4, 1.9), Vector3.new(-0.2, 2.9, 2.1), Vector3.new(0.25, 3.5, 2.3) }
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		block(c, Vector3.new(0.22, 0.22, (b - a).Magnitude + 0.1), CFrame.lookAt((a + b) / 2, b), volt, Enum.Material.Neon)
	end
	legs(c, fur:Lerp(BLACK, 0.2), 0.4, 0.8, { -0.5, 0.5 }, { -0.5, 1.0 })
end

builders.Prismantis = function(c)
	local glass = Color3.fromRGB(120, 255, 190)
	local dark = Color3.fromRGB(40, 140, 110)
	block(c, Vector3.new(0.9, 0.9, 2.4), CFrame.new(0, 1.4, 0.7) * CFrame.Angles(0.25, 0, 0), glass, Enum.Material.Glass, { Transparency = 0.1 })
	block(c, Vector3.new(0.8, 1.6, 0.8), CFrame.new(0, 2.2, -0.4) * CFrame.Angles(-0.35, 0, 0), dark)
	add(c, "Wedge", Vector3.new(1.3, 0.9, 1.1), CFrame.new(0, 3.2, -0.8) * CFrame.Angles(math.pi, 0, 0), glass, Enum.Material.Glass, { Transparency = 0.05 })
	eyes(c, 3.25, 0.45, -1.2, 0.45, Color3.fromRGB(255, 120, 230), true)
	for side = -1, 1, 2 do
		block(c, Vector3.new(0.2, 1.2, 0.25), CFrame.new(side * 0.55, 2.3, -1.0) * CFrame.Angles(0.9, 0, 0), dark)
		add(c, "Wedge", Vector3.new(0.18, 1.1, 0.6), CFrame.new(side * 0.55, 2.0, -1.65) * CFrame.Angles(-0.4, 0, 0), glass, Enum.Material.Neon)
		block(c, Vector3.new(0.08, 1.6, 2.2), CFrame.new(side * 0.55, 2.2, 0.6) * CFrame.Angles(0.5, side * 0.35, 0), Color3.fromRGB(200, 255, 240), Enum.Material.Glass, { Transparency = 0.45 })
		for z = 0, 1 do
			block(c, Vector3.new(0.14, 1.2, 0.14), CFrame.new(side * 0.6, 0.55, 0.4 + z * 0.8) * CFrame.Angles(0, 0, side * 0.5), dark)
		end
	end
	add(c, "Cyl", Vector3.new(1.2, 0.08, 0.08), CFrame.new(0.3, 3.9, -1.1) * CFrame.Angles(0, 0, 1.2), dark)
	add(c, "Cyl", Vector3.new(1.2, 0.08, 0.08), CFrame.new(-0.3, 3.9, -1.1) * CFrame.Angles(0, 0, 1.94), dark)
end

builders.Magmoth = function(c)
	local rock = Color3.fromRGB(50, 34, 32)
	local lava = Color3.fromRGB(255, 120, 30)
	local body = ball(c, Vector3.new(1.3, 1.3, 2.4), Vector3.new(0, 2.4, 0.2), rock, Enum.Material.Basalt)
	glow(c, body, lava, 12)
	ball(c, Vector3.new(1.3, 1.2, 1.2), Vector3.new(0, 2.7, -1.1), rock, Enum.Material.Basalt)
	eyes(c, 2.8, 0.38, -1.62, 0.45, Color3.fromRGB(255, 200, 60), true)
	for i = 0, 2 do
		block(c, Vector3.new(1.32, 0.12, 0.14), CFrame.new(0, 2.4, -0.3 + i * 0.5), lava, Enum.Material.Neon)
	end
	for side = -1, 1, 2 do
		local wing = block(c, Vector3.new(2.4, 0.12, 2.0), CFrame.new(side * 1.45, 3.3, 0.1) * CFrame.Angles(0, side * 0.2, side * 0.85), Color3.fromRGB(220, 70, 30))
		wing.Name = side < 0 and "WingL" or "WingR"
		block(c, Vector3.new(2.42, 0.14, 0.25), CFrame.new(side * 1.45, 3.32, -0.75) * CFrame.Angles(0, side * 0.2, side * 0.85), lava, Enum.Material.Neon)
		ball(c, Vector3.new(0.6, 0.6, 0.15), Vector3.new(side * 1.75, 3.75, -0.02), Color3.fromRGB(255, 220, 120), Enum.Material.Neon)
		add(c, "Cyl", Vector3.new(0.9, 0.08, 0.08), CFrame.new(side * 0.3, 3.5, -1.3) * CFrame.Angles(0, 0, math.pi / 2 - side * 0.5), rock)
		ball(c, Vector3.new(0.22, 0.22, 0.22), Vector3.new(side * 0.55, 3.9, -1.3), lava, Enum.Material.Neon)
	end
end

builders.Riftwhale = function(c)
	local navy = Color3.fromRGB(40, 50, 120)
	local pink = Color3.fromRGB(255, 120, 210)
	local body = ball(c, Vector3.new(2.4, 2.0, 3.6), Vector3.new(0, 2.4, 0), navy)
	glow(c, body, pink, 12)
	ball(c, Vector3.new(2.0, 1.2, 3.0), Vector3.new(0, 1.85, -0.1), Color3.fromRGB(180, 200, 255))
	eyes(c, 2.6, 0.75, -1.45, 0.45)
	local rng = Random.new(7)
	for i = 1, 9 do
		local a = rng:NextNumber(0, math.pi * 2)
		local y = rng:NextNumber(2.4, 3.3)
		ball(c, Vector3.new(0.18, 0.18, 0.18), Vector3.new(math.cos(a) * 1.05, y, math.sin(a) * 1.5 + 0.2), Color3.fromRGB(255, 255, 220), Enum.Material.Neon)
	end
	for side = -1, 1, 2 do
		block(c, Vector3.new(1.2, 0.15, 0.7), CFrame.new(side * 1.3, 2.0, -0.3) * CFrame.Angles(0, 0, side * -0.4), navy)
		add(c, "Wedge", Vector3.new(0.18, 0.8, 1.2), CFrame.new(side * 0.5, 2.7, 2.1) * CFrame.Angles(0, 0, side * 1.3), pink, Enum.Material.Neon)
	end
	block(c, Vector3.new(0.6, 0.6, 1.1), CFrame.new(0, 2.5, 1.9), navy)
	ball(c, Vector3.new(0.4, 0.4, 0.4), Vector3.new(0, 3.5, -0.3), pink, Enum.Material.Neon)
end

builders.Shardling = function(c)
	local rock = Color3.fromRGB(110, 100, 130)
	local crys = Color3.fromRGB(180, 120, 255)
	ball(c, Vector3.new(2.6, 2.0, 2.4), Vector3.new(0, 1.3, 0), rock, Enum.Material.Slate)
	eyes(c, 1.35, 0.5, -1.05, 0.5, Color3.fromRGB(40, 20, 60))
	local spikes = { { 0, 2.5, 0.2, 0 }, { 0.7, 2.25, 0.3, -0.5 }, { -0.7, 2.2, 0.4, 0.5 }, { 0.2, 2.1, 0.9, -0.2 }, { -0.4, 2.3, -0.4, 0.3 } }
	for i, s in spikes do
		local h = (i == 1) and 1.7 or 1.1
		add(c, "Block", Vector3.new(0.45, h, 0.45), CFrame.new(s[1], s[2] + h * 0.3, s[3]) * CFrame.Angles(0, 0.78, s[4]), crys, Enum.Material.Glass, { Transparency = 0.05 })
	end
	glow(c, ball(c, Vector3.new(0.3, 0.3, 0.3), Vector3.new(0, 3.2, 0.2), crys, Enum.Material.Neon), crys, 6)
	legs(c, rock:Lerp(BLACK, 0.25), 0.55, 0.5, { -0.7, 0.7 }, { -0.2, 0.6 })
end

builders.Geodillo = function(c)
	local shell = Color3.fromRGB(150, 120, 90)
	local gem = Color3.fromRGB(90, 220, 255)
	for i = 0, 3 do
		add(c, "Cyl", Vector3.new(0.6, 2.4 - math.abs(i - 1.5) * 0.3, 2.4 - math.abs(i - 1.5) * 0.3), CFrame.new(0, 1.5, -0.6 + i * 0.55) * CFrame.Angles(0, math.pi / 2, 0), shell:Lerp(BLACK, (i % 2) * 0.12), Enum.Material.Slate)
		add(c, "Block", Vector3.new(0.35, 0.5, 0.35), CFrame.new(0, 2.75, -0.6 + i * 0.55) * CFrame.Angles(0, 0.78, 0), gem, Enum.Material.Glass)
	end
	block(c, Vector3.new(2.3, 0.6, 2.2), CFrame.new(0, 0.75, 0.2), shell:Lerp(WHITE, 0.2))
	ball(c, Vector3.new(1.0, 0.9, 1.3), Vector3.new(0, 1.4, -1.4), Color3.fromRGB(210, 170, 130))
	ball(c, Vector3.new(0.4, 0.35, 0.5), Vector3.new(0, 1.3, -2.05), Color3.fromRGB(240, 150, 150))
	eyes(c, 1.65, 0.3, -1.85, 0.32)
	add(c, "Cyl", Vector3.new(1.0, 0.3, 0.3), CFrame.new(0, 1.0, 1.6) * CFrame.Angles(0, math.pi / 2, 0.4), shell)
	legs(c, Color3.fromRGB(190, 150, 110), 0.4, 0.5, { -0.75, 0.75 }, { -0.6, 0.8 })
end

builders.Frostkit = function(c)
	local fur = Color3.fromRGB(230, 245, 255)
	local ice = Color3.fromRGB(130, 210, 255)
	ball(c, Vector3.new(1.6, 1.5, 2.4), Vector3.new(0, 1.45, 0.2), fur)
	ball(c, Vector3.new(1.6, 1.5, 1.6), Vector3.new(0, 2.45, -0.9), fur)
	add(c, "Wedge", Vector3.new(0.8, 0.5, 0.9), CFrame.new(0, 2.25, -1.75) * CFrame.Angles(0, math.pi, 0), fur)
	ball(c, Vector3.new(0.25, 0.22, 0.2), Vector3.new(0, 2.5, -2.15), BLACK)
	eyes(c, 2.6, 0.38, -1.55, 0.42, Color3.fromRGB(40, 110, 200))
	for side = -1, 1, 2 do
		add(c, "Wedge", Vector3.new(0.25, 1.0, 0.6), CFrame.new(side * 0.5, 3.5, -0.8), ice, Enum.Material.Glass)
	end
	add(c, "Block", Vector3.new(0.35, 0.6, 0.35), CFrame.new(0, 3.2, -1.45) * CFrame.Angles(0, 0.78, 0), ice, Enum.Material.Neon)
	for i = 0, 3 do
		local s = 1.2 - i * 0.12
		ball(c, Vector3.new(s, s, s), Vector3.new(0, 1.8 + i * 0.45, 1.5 + i * 0.25), (i == 3) and ice or fur, (i == 3) and Enum.Material.Neon or nil)
	end
	legs(c, ice:Lerp(WHITE, 0.4), 0.38, 0.8, { -0.45, 0.45 }, { -0.4, 0.9 })
end

builders.Aurorix = function(c)
	local n = 9
	for i = 0, n - 1 do
		local t = i / (n - 1)
		local col = Color3.fromRGB(90, 255, 170):Lerp(Color3.fromRGB(255, 110, 230), t)
		local s = 1.3 - t * 0.6
		local p = ball(c, Vector3.new(s, s, s), Vector3.new(math.sin(t * 6) * 0.6, 2.6 + math.sin(t * 4) * 0.5, -1.2 + t * 3.6), col, Enum.Material.Neon, { Transparency = 0.05 })
		if i == 0 then
			glow(c, p, col, 12)
		end
	end
	ball(c, Vector3.new(1.5, 1.3, 1.6), Vector3.new(0, 2.8, -1.6), Color3.fromRGB(70, 210, 160))
	eyes(c, 3.0, 0.4, -2.35, 0.42)
	for side = -1, 1, 2 do
		add(c, "Wedge", Vector3.new(0.2, 1.1, 0.6), CFrame.new(side * 0.45, 3.8, -1.4) * CFrame.Angles(-0.4, 0, side * 0.3), Color3.fromRGB(255, 230, 140), Enum.Material.Neon)
		block(c, Vector3.new(1.2, 0.1, 0.5), CFrame.new(side * 0.9, 2.7, -1.3) * CFrame.Angles(0, side * 0.3, side * 0.5), Color3.fromRGB(200, 255, 240), Enum.Material.Glass, { Transparency = 0.4 })
	end
end

builders.Wispling = function(c)
	local core = Color3.fromRGB(200, 120, 255)
	local body = ball(c, Vector3.new(2.0, 2.2, 2.0), Vector3.new(0, 2.4, 0), Color3.fromRGB(150, 70, 230), Enum.Material.Neon, { Transparency = 0.2 })
	glow(c, body, core, 12)
	ball(c, Vector3.new(1.3, 1.4, 1.3), Vector3.new(0, 2.4, 0), Color3.fromRGB(255, 220, 255), Enum.Material.Neon)
	for i = 1, 4 do
		local s = 1.2 - i * 0.22
		ball(c, Vector3.new(s, s, s), Vector3.new(math.sin(i) * 0.3, 2.3 - i * 0.15 + i * 0.3, 0.9 + i * 0.45), core, Enum.Material.Neon, { Transparency = 0.15 + i * 0.1 })
	end
	add(c, "Wedge", Vector3.new(0.5, 1.0, 0.8), CFrame.new(0, 3.75, 0.1), Color3.fromRGB(150, 70, 230), Enum.Material.Neon, { Transparency = 0.2 })
	eyes(c, 2.55, 0.4, -0.98, 0.42, BLACK, true)
end

builders.Nullhound = function(c)
	local fur = Color3.fromRGB(28, 24, 40)
	local eye = Color3.fromRGB(255, 70, 160)
	ball(c, Vector3.new(1.9, 1.7, 3.0), Vector3.new(0, 1.7, 0.3), fur)
	ball(c, Vector3.new(1.7, 1.5, 1.8), Vector3.new(0, 2.6, -1.25), fur)
	block(c, Vector3.new(0.9, 0.6, 1.0), CFrame.new(0, 2.25, -2.1), fur:Lerp(WHITE, 0.05))
	eyes(c, 2.85, 0.45, -2.0, 0.38, eye, true)
	glow(c, ball(c, Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 2.85, -2.12), eye, Enum.Material.Neon), eye, 7)
	for side = -1, 1, 2 do
		add(c, "Wedge", Vector3.new(0.3, 1.0, 0.8), CFrame.new(side * 0.55, 3.55, -1.0) * CFrame.Angles(0.3, 0, side * 0.25), fur)
		add(c, "Wedge", Vector3.new(0.12, 0.35, 0.25), CFrame.new(side * 0.25, 2.0, -2.55) * CFrame.Angles(math.pi, 0, 0), WHITE)
	end
	for i = 0, 3 do
		add(c, "Wedge", Vector3.new(0.2, 0.7 - i * 0.08, 0.6), CFrame.new(0, 2.75, -0.4 + i * 0.6), Color3.fromRGB(150, 60, 220), Enum.Material.Neon)
	end
	add(c, "Cyl", Vector3.new(1.4, 0.3, 0.3), CFrame.new(0, 2.3, 2.1) * CFrame.Angles(0, math.pi / 2, -0.6), fur)
	legs(c, fur, 0.45, 1.0, { -0.6, 0.6 }, { -0.6, 1.2 })
end

builders.Eclipsar = function(c)
	local gold = Color3.fromRGB(255, 200, 80)
	local eyeBall = ball(c, Vector3.new(2.4, 2.4, 2.4), Vector3.new(0, 2.8, 0), Color3.fromRGB(245, 240, 250))
	glow(c, eyeBall, Color3.fromRGB(200, 90, 255), 12)
	ball(c, Vector3.new(1.3, 1.3, 0.5), Vector3.new(0, 2.8, -1.05), Color3.fromRGB(150, 60, 230), Enum.Material.Neon)
	ball(c, Vector3.new(0.6, 0.6, 0.3), Vector3.new(0, 2.8, -1.25), BLACK)
	ball(c, Vector3.new(0.25, 0.25, 0.15), Vector3.new(0.25, 3.05, -1.35), WHITE, Enum.Material.Neon)
	local segs = 14
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		block(c, Vector3.new(0.6, 0.25, 0.3), CFrame.new(math.cos(a) * 1.75, 2.8 + math.sin(a) * 1.75, 0.2) * CFrame.Angles(0, 0, a + math.pi / 2), gold, Enum.Material.Neon)
	end
	for i = 1, 3 do
		local x = (i - 2) * 0.55
		for k = 0, 2 do
			ball(c, Vector3.new(0.4 - k * 0.08, 0.4 - k * 0.08, 0.4 - k * 0.08), Vector3.new(x * (1 + k * 0.3), 1.5 - k * 0.4, 0.3 + k * 0.2), Color3.fromRGB(120, 60, 180), Enum.Material.SmoothPlastic)
		end
	end
end

builders.Voidfang = function(c)
	local fur = Color3.fromRGB(34, 22, 54)
	local neon = Color3.fromRGB(200, 90, 255)
	local body = ball(c, Vector3.new(2.2, 2.0, 3.4), Vector3.new(0, 2.0, 0.3), fur)
	glow(c, body, neon, 14)
	ball(c, Vector3.new(2.0, 1.8, 2.0), Vector3.new(0, 3.0, -1.4), fur)
	block(c, Vector3.new(1.1, 0.7, 1.2), CFrame.new(0, 2.55, -2.4), fur)
	eyes(c, 3.3, 0.5, -2.3, 0.42, neon, true)
	for side = -1, 1, 2 do
		add(c, "Wedge", Vector3.new(0.18, 0.7, 0.3), CFrame.new(side * 0.35, 2.0, -2.9) * CFrame.Angles(math.pi, 0, 0), neon, Enum.Material.Neon)
		add(c, "Wedge", Vector3.new(0.3, 1.4, 0.8), CFrame.new(side * 0.65, 4.2, -1.2) * CFrame.Angles(0.5, 0, side * 0.35), Color3.fromRGB(70, 40, 110))
		block(c, Vector3.new(2.0, 0.12, 1.4), CFrame.new(side * 1.6, 3.2, 0.2) * CFrame.Angles(0, side * 0.3, side * 0.6), Color3.fromRGB(60, 30, 100))
		block(c, Vector3.new(2.0, 0.14, 0.18), CFrame.new(side * 1.6, 3.22, -0.4) * CFrame.Angles(0, side * 0.3, side * 0.6), neon, Enum.Material.Neon)
	end
	for i = 0, 4 do
		add(c, "Wedge", Vector3.new(0.25, 0.9 - i * 0.1, 0.7), CFrame.new(0, 3.2, -0.6 + i * 0.6), neon, Enum.Material.Neon)
	end
	add(c, "Cyl", Vector3.new(1.8, 0.35, 0.35), CFrame.new(0, 2.5, 2.4) * CFrame.Angles(0, math.pi / 2, -0.5), fur)
	ball(c, Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 3.2, 3.1), neon, Enum.Material.Neon)
	legs(c, fur, 0.55, 1.1, { -0.7, 0.7 }, { -0.6, 1.3 })
end

builders.Starweaver = function(c)
	local gold = Color3.fromRGB(255, 215, 110)
	local star = Color3.fromRGB(255, 250, 200)
	local body = ball(c, Vector3.new(1.8, 1.6, 2.2), Vector3.new(0, 2.8, 0.2), gold, Enum.Material.Metal)
	glow(c, body, star, 16)
	ball(c, Vector3.new(1.4, 1.3, 1.3), Vector3.new(0, 3.1, -1.0), gold:Lerp(WHITE, 0.2), Enum.Material.Metal)
	eyes(c, 3.2, 0.35, -1.6, 0.36, Color3.fromRGB(120, 200, 255), true)
	for side = -1, 1, 2 do
		for k = 0, 2 do
			local z = -0.4 + k * 0.6
			local knee = Vector3.new(side * 1.5, 3.3, z)
			local foot = Vector3.new(side * 2.2, 1.0, z * 1.4)
			local hip = Vector3.new(side * 0.6, 2.8, z)
			block(c, Vector3.new(0.14, 0.14, (knee - hip).Magnitude), CFrame.lookAt((hip + knee) / 2, knee), gold, Enum.Material.Metal)
			block(c, Vector3.new(0.12, 0.12, (foot - knee).Magnitude), CFrame.lookAt((knee + foot) / 2, foot), gold, Enum.Material.Metal)
			ball(c, Vector3.new(0.35, 0.35, 0.35), foot, star, Enum.Material.Neon)
		end
	end
	local halo = 12
	for i = 0, halo - 1 do
		local a = (i / halo) * math.pi * 2
		block(c, Vector3.new(0.3, 0.12, 0.3), CFrame.new(math.cos(a) * 0.9, 4.2, -1.0 + math.sin(a) * 0.9) * CFrame.Angles(0, -a, 0), star, Enum.Material.Neon)
	end
end

CreatureVisual.FLOATING = {
	Magmoth = true,
	Riftwhale = true,
	Aurorix = true,
	Wispling = true,
	Eclipsar = true,
	Starweaver = true,
}

-- Smooth Blender model from ReplicatedStorage.CreatureKit (loaded on the server by LoadKits).
local function kitModel(id: string, scale: number): Model?
	local kit = game:GetService("ReplicatedStorage"):FindFirstChild("CreatureKit")
	local src = kit and kit:FindFirstChild(id)
	if not src then
		return nil
	end
	local m = src:Clone() :: Model
	m.Name = id
	-- the models are ~3.2 studs tall; part creatures were about 3 studs at scale 1
	local _, size = m:GetBoundingBox()
	m:ScaleTo(scale * 3 / math.max(size.Y, 0.5))
	local pivot = m:GetPivot()
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = pivot
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Massless = true
	root.Parent = m
	m.PrimaryPart = root
	m:SetAttribute("Floating", CreatureVisual.FLOATING[id] == true)
	return m
end

-- Exclusive creatures carry a signature aura everywhere they appear (followers, stands, reveals).
CreatureVisual.AURA = {
	Solcub = { a = Color3.fromRGB(255, 230, 120), b = Color3.fromRGB(255, 110, 30), texture = "rbxasset://textures/particles/fire_main.dds", rise = 2.5 },
	Riftdrake = { a = Color3.fromRGB(255, 140, 235), b = Color3.fromRGB(90, 230, 220), texture = "rbxasset://textures/particles/sparkles_main.dds", rise = 0.8 },
} :: { [string]: { a: Color3, b: Color3, texture: string, rise: number } }

local function addAura(m: Model, id: string)
	local cfg = CreatureVisual.AURA[id]
	local root = m.PrimaryPart
	if not cfg or not root then
		return
	end
	local _, size = m:GetBoundingBox()
	local att = Instance.new("Attachment")
	att.Name = "Aura"
	att.Position = Vector3.new(0, size.Y * 0.45, 0)
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = cfg.texture
	pe.Color = ColorSequence.new(cfg.a, cfg.b)
	pe.LightEmission = 0.8
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.35), NumberSequenceKeypoint.new(1, 1) })
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size.Y * 0.12), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.7, 1.3)
	pe.Rate = 14
	pe.Speed = NumberRange.new(0.3, 1)
	pe.Acceleration = Vector3.new(0, cfg.rise, 0)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Shape = Enum.ParticleEmitterShape.Sphere
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pe.Parent = att
	local light = Instance.new("PointLight")
	light.Color = cfg.b
	light.Range = size.Y * 2.5
	light.Brightness = 0.8
	light.Parent = att
end

-- Returns a Model (unparented) with PrimaryPart "Root" at the bottom center.
local function goldify(m: Model)
	local h = Instance.new("Highlight")
	h.FillColor = Color3.fromRGB(255, 200, 60)
	h.FillTransparency = 0.55
	h.OutlineColor = Color3.fromRGB(255, 230, 120)
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = m
	local root = m.PrimaryPart
	if root then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Rate = 8
		pe.Speed = NumberRange.new(0.5, 2)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Parent = root
	end
	m:SetAttribute("Golden", true)
end

-- Shiny: every color except the eyes is rotated around the color wheel and saturated a bit, plus a
-- cool star sparkle - same creature, clearly a rare variant.
CreatureVisual.SHINY_HUE = 0.42
local KEEP_COLOR = { EyeW = true, Pupil = true, Shine = true }
local function shinify(m: Model)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and not KEEP_COLOR[d:GetAttribute("Tag") or ""] then
			local h, s, v = d.Color:ToHSV()
			if s < 0.22 then
				-- grey / white parts have no hue to rotate: they turn icy blue instead
				d.Color = Color3.fromHSV(0.55, 0.32 + s, math.max(v, 0.35))
			else
				-- dark yellows read as olive mud: those slide on to teal; dark bodies get lifted
				local nh = (h + CreatureVisual.SHINY_HUE) % 1
				if nh > 0.07 and nh < 0.22 and v < 0.7 then
					nh = (nh + 0.28) % 1
				end
				d.Color = Color3.fromHSV(nh, math.min(1, s * 1.15 + 0.08), math.clamp(v * 1.1 + 0.12, 0.45, 1))
			end
		end
	end
	local root = m.PrimaryPart
	if root then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ShinySparkle"
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(150, 245, 255), Color3.fromRGB(255, 170, 245))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0) })
		pe.Lifetime = NumberRange.new(0.5, 1)
		pe.Rate = 10
		pe.Speed = NumberRange.new(0.2, 0.8)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Shape = Enum.ParticleEmitterShape.Sphere
		pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		local att = Instance.new("Attachment")
		local _, size = m:GetBoundingBox()
		att.Position = Vector3.new(0, size.Y * 0.5, 0)
		pe.Parent = att
		att.Parent = root
	end
	m:SetAttribute("Shiny", true)
end

-- `id` may end with "*" (golden) and/or "~" (shiny).
function CreatureVisual.build(id: string, scale: number?): Model
	if string.sub(id, -1) == "~" then
		local m = CreatureVisual.build(string.sub(id, 1, -2), scale)
		shinify(m)
		return m
	end
	if string.sub(id, -1) == "*" then
		local m = CreatureVisual.build(string.sub(id, 1, -2), scale)
		goldify(m)
		return m
	end
	local mesh = kitModel(id, scale or 1)
	if mesh then
		addAura(mesh, id)
		return mesh
	end
	local m = Instance.new("Model")
	m.Name = id
	local c: Ctx = { m = m, s = scale or 1 }
	local root = add(c, "Block", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0, 0), WHITE, nil, { Transparency = 1, CastShadow = false })
	root.Name = "Root"
	m.PrimaryPart = root
	local b = builders[id]
	if b then
		b(c)
	else
		ball(c, Vector3.new(2, 2, 2), Vector3.new(0, 1, 0), Color3.fromRGB(255, 0, 255))
	end
	m:SetAttribute("Floating", CreatureVisual.FLOATING[id] == true)
	return m
end

function CreatureVisual.has(id: string): boolean
	-- newer creatures exist only as Blender kit meshes (no part-built fallback)
	local CreatureAssets = require(game:GetService("ReplicatedStorage").Shared.Config.CreatureAssets) :: any
	return builders[id] ~= nil or CreatureAssets.Ids[id] ~= nil
end

return CreatureVisual
