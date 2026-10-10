--!strict
-- Hero props and atmosphere for the world: cloud sea, waterfalls, hanging roots, fences, bushes,
-- mushrooms, market stalls, the coin-fountain sell portal, spawn plazas, gate arches, banners.

local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Icons = require(game:GetService("ReplicatedStorage").Shared.Config.Icons)

local Decor = {}

-- Smooth Blender hero props (ServerStorage.RiftKit, loaded by LoadKits). nil when not loaded.
local function riftModel(name: string): Model?
	local kit = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild(name)
	return src and (src:Clone() :: Model) or nil
end
Decor.riftModel = riftModel

local terrain = workspace.Terrain
local part = Kit.part

local WOOD = Color3.fromRGB(150, 104, 68)
local WOOD_DARK = Color3.fromRGB(104, 70, 46)
local GOLD = Color3.fromRGB(255, 196, 64)
local GOLD_DARK = Color3.fromRGB(214, 146, 30)

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.LightEmission = 1
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- Terrain path: swap the surface material along a line (no height change, slightly ragged edges).
function Decor.paintPath(from: Vector3, to: Vector3, width: number, mat: Enum.Material, rng: Random, replace: { Enum.Material }?)
	local dir = (to - from)
	local len = dir.Magnitude
	local steps = math.max(1, math.floor(len / 3))
	for i = 0, steps do
		local p = from:Lerp(to, i / steps)
		local w = width * rng:NextNumber(0.8, 1.15)
		local r = Region3.new(p - Vector3.new(w / 2, 8, w / 2), p + Vector3.new(w / 2, 3, w / 2)):ExpandToGrid(4)
		for _, src in replace or { Enum.Material.Grass, Enum.Material.LeafyGrass } do
			terrain:ReplaceMaterial(r, 4, src, mat)
		end
	end
end

-- Removes terrain grass (3D blades) under a structure by swapping the surface material.
function Decor.clearGrass(center: Vector3, radius: number, mat: Enum.Material?)
	local step = 8
	for x = -radius, radius, step do
		for z = -radius, radius, step do
			if Vector2.new(x, z).Magnitude <= radius + step * 0.5 then
				local p = center + Vector3.new(x, 0, z)
				local r = Region3.new(p - Vector3.new(step / 2, 8, step / 2), p + Vector3.new(step / 2, 4, step / 2)):ExpandToGrid(4)
				terrain:ReplaceMaterial(r, 4, Enum.Material.Grass, mat or Enum.Material.LeafyGrass)
			end
		end
	end
end

-- Flat stones scattered along a path for detail.
function Decor.steppingStones(parent: Instance, from: Vector3, to: Vector3, spacing: number, rng: Random, color: Color3?)
	local len = (to - from).Magnitude
	local n = math.floor(len / spacing)
	for i = 1, n do
		local p = from:Lerp(to, i / (n + 1))
		local side = Vector3.new(-(to - from).Unit.Z, 0, (to - from).Unit.X)
		p += side * rng:NextNumber(-2.2, 2.2)
		local s = rng:NextNumber(1.6, 2.6)
		part({
			Name = "Stone",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, s, s * rng:NextNumber(0.8, 1)),
			CFrame = CFrame.new(p + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2),
			Color = (color or Color3.fromRGB(196, 186, 170)):Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.12)),
			Material = Enum.Material.Slate,
			Parent = parent,
		})
	end
end

-- A huge soft cloud layer under the islands so the world never looks like it floats in a void.
function Decor.cloudSea(parent: Instance, center: Vector3, radius: number, y: number, count: number, seed: number)
	local rng = Random.new(seed)
	local f = Kit.folder("CloudSea", parent)
	-- smooth cumulus meshes when the kit is loaded
	local names = { "CloudA", "CloudB", "CloudC" }
	if riftModel("CloudA") then
		for i = 1, math.floor(count * 0.7) do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber()) * radius
			local cm = riftModel(names[rng:NextInteger(1, 3)]) :: Model
			local s = rng:NextNumber(5, 11)
			cm:ScaleTo(s)
			cm:PivotTo(CFrame.new(center + Vector3.new(math.cos(a) * r, y + rng:NextNumber(-25, 15), math.sin(a) * r)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			for _, d in cm:GetDescendants() do
				if d:IsA("MeshPart") then
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.CastShadow = false
					d.Color = Color3.fromRGB(255, 255, 255):Lerp(Color3.fromRGB(232, 236, 255), rng:NextNumber())
				end
			end
			cm.Parent = f
			if i % 15 == 0 then
				task.wait()
			end
		end
		-- a few drifting clouds at island height between the islands
		for i = 1, 18 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(180, 900)
			local p = center + Vector3.new(math.cos(a) * r, rng:NextNumber(60, 170), math.sin(a) * r)
			local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
			if not Layout.nearBridge(p, 40) then
				local cm = riftModel(names[rng:NextInteger(1, 3)]) :: Model
				cm:ScaleTo(rng:NextNumber(2.5, 5))
				cm:PivotTo(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
				for _, d in cm:GetDescendants() do
					if d:IsA("MeshPart") then
						d.CanCollide = false
						d.CanQuery = false
						d.CastShadow = false
						d.Transparency = 0.08
					end
				end
				cm:AddTag("DriftCloud")
				cm.Parent = f
			end
		end
		return f
	end
	for i = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * radius
		local base = center + Vector3.new(math.cos(a) * r, y + rng:NextNumber(-12, 12), math.sin(a) * r)
		local puffs = rng:NextInteger(3, 5)
		for k = 1, puffs do
			local s = rng:NextNumber(50, 110)
			part({
				Name = "Cloud",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(s * 1.6, s * 0.55, s * 1.3),
				CFrame = CFrame.new(base + Vector3.new(rng:NextNumber(-60, 60), rng:NextNumber(-6, 14), rng:NextNumber(-60, 60))),
				Color = Color3.fromRGB(255, 255, 255):Lerp(Color3.fromRGB(240, 236, 255), rng:NextNumber()),
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.02,
				CastShadow = false,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = f,
			})
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
	return f
end

-- Waterfall off an island rim: a scrolling beam, a spring rock at the top and mist at the bottom.
function Decor.waterfall(parent: Instance, top: Vector3, outward: Vector3, drop: number, width: number)
	local m = Kit.model("Waterfall", parent)
	local edge = top + outward * 2
	local a0 = part({ Name = "Top", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(edge + Vector3.new(0, 0.2, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	local a1 = part({ Name = "Bottom", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(edge + outward * 6 - Vector3.new(0, drop, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	local att0 = Instance.new("Attachment")
	att0.Parent = a0
	local att1 = Instance.new("Attachment")
	att1.Parent = a1
	for layer = 1, 2 do
		local b = Instance.new("Beam")
		b.Attachment0 = att0
		b.Attachment1 = att1
		b.Texture = "rbxasset://textures/particles/smoke_main.dds"
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = 10
		b.TextureSpeed = layer == 1 and 1.6 or 2.3
		b.Width0 = width * (layer == 1 and 1 or 0.7)
		b.Width1 = width * (layer == 1 and 1.5 or 1.1)
		b.Color = ColorSequence.new(Color3.fromRGB(230, 250, 255), Color3.fromRGB(170, 225, 255))
		b.LightEmission = 0.8
		b.LightInfluence = 0.2
		b.Brightness = 2
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0.1), NumberSequenceKeypoint.new(1, 1) })
		b.FaceCamera = true
		b.CurveSize0 = 4
		b.Segments = 12
		b.Parent = a0
	end
	-- the spring: a glassy channel across the grass to the rim
	part({
		Name = "Stream",
		Size = Vector3.new(width * 0.8, 0.3, 10),
		CFrame = CFrame.lookAt(top - outward * 3, top + outward * 3) * CFrame.new(0, 0.05, 0),
		Color = Color3.fromRGB(120, 210, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		CanCollide = false,
		Parent = m,
	})
	for i = -1, 1, 2 do
		local side = Vector3.new(-outward.Z, 0, outward.X) * i * (width * 0.5 + 0.6)
		for k = 0, 2 do
			part({
				Name = "Bank",
				Size = Vector3.new(1.4, 1, 1.6),
				CFrame = CFrame.new(top - outward * (3 - k * 3) + side + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0.2, k, 0.1),
				Color = Color3.fromRGB(150, 150, 160),
				Material = Enum.Material.Slate,
				Parent = m,
			})
		end
	end
	emitter(a1, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(235, 250, 255)),
		LightEmission = 0.3,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 14) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(2, 3),
		Rate = 6,
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(40, 40),
	})
	return m
end

-- Roots, vines and glowing crystals hanging under an island.
function Decor.underside(parent: Instance, center: Vector3, radius: number, rng: Random, crystal: Color3)
	local f = Kit.folder("Underside", parent)
	for i = 1, math.floor(radius / 3) do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = radius * rng:NextNumber(0.55, 0.92)
		local top = center + Vector3.new(math.cos(a) * r, -6 - (1 - r / radius) * 10, math.sin(a) * r)
		local len = rng:NextNumber(8, 22)
		local prev = top
		local segs = 4
		for k = 1, segs do
			local nxt = top + Vector3.new(math.sin(k + i) * 1.2, -len * k / segs, math.cos(k * 1.3 + i) * 1.2)
			local mid = (prev + nxt) / 2
			part({
				Name = "Root",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new((nxt - prev).Magnitude + 0.3, 0.7 - k * 0.12, 0.7 - k * 0.12),
				CFrame = CFrame.lookAt(mid, nxt) * CFrame.Angles(0, math.pi / 2, 0),
				Color = (i % 3 == 0) and Color3.fromRGB(80, 150, 70) or Color3.fromRGB(110, 80, 56),
				Material = (i % 3 == 0) and Enum.Material.Grass or Enum.Material.Wood,
				CanCollide = false,
				CastShadow = false,
				Parent = f,
			})
			prev = nxt
		end
		if i % 4 == 0 then
			local c = part({
				Name = "UnderCrystal",
				Size = Vector3.new(1.4, 4.5, 1.4),
				CFrame = CFrame.new(top + Vector3.new(rng:NextNumber(-3, 3), -2, rng:NextNumber(-3, 3))) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6), math.pi + rng:NextNumber(-0.4, 0.4)),
				Color = crystal,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = f,
			})
			local l = Instance.new("PointLight")
			l.Color = crystal
			l.Range = 12
			l.Brightness = 1
			l.Parent = c
		end
	end
	return f
end

function Decor.bush(parent: Instance, pos: Vector3, scale: number, rng: Random, berries: Color3?)
	local km = Kit.place("Bush", parent, pos, 0.42 * scale, rng)
	if km then
		return km
	end
	local m = Kit.model("Bush", parent)
	local greens = { Color3.fromRGB(78, 160, 70), Color3.fromRGB(96, 178, 76), Color3.fromRGB(68, 140, 66) }
	for i = 1, 4 do
		local s = rng:NextNumber(2.2, 3.4) * scale
		part({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s, s * 0.85, s),
			CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-1.2, 1.2) * scale, s * 0.32, rng:NextNumber(-1.2, 1.2) * scale)),
			Color = greens[rng:NextInteger(1, 3)],
			CanCollide = false,
			Parent = m,
		})
	end
	if berries then
		for i = 1, 6 do
			part({
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.45, 0.45, 0.45) * scale,
				CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-1.6, 1.6), rng:NextNumber(0.9, 2.2), rng:NextNumber(-1.6, 1.6)) * scale),
				Color = berries,
				CanCollide = false,
				CastShadow = false,
				Parent = m,
			})
		end
	end
	return m
end

function Decor.mushroom(parent: Instance, pos: Vector3, scale: number, rng: Random, glow: boolean?)
	local m = Kit.model("Mushroom", parent)
	local caps = { Color3.fromRGB(235, 80, 80), Color3.fromRGB(255, 150, 60), Color3.fromRGB(170, 110, 255) }
	local cap = glow and Color3.fromRGB(120, 240, 255) or caps[rng:NextInteger(1, 3)]
	local h = rng:NextNumber(1.2, 2.2) * scale
	part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, 0.7 * scale, 0.7 * scale),
		CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2 + rng:NextNumber(-0.15, 0.15)),
		Color = Color3.fromRGB(245, 235, 215),
		CanCollide = false,
		Parent = m,
	})
	local c = part({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.1, 1.2, 2.1) * scale,
		CFrame = CFrame.new(pos + Vector3.new(0, h + 0.1 * scale, 0)),
		Color = cap,
		Material = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = m,
	})
	if not glow then
		for i = 1, 4 do
			local a = i * 1.6
			part({
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.35, 0.2, 0.35) * scale,
				CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 0.55 * scale, h + 0.55 * scale, math.sin(a) * 0.55 * scale)),
				Color = Color3.new(1, 1, 1),
				CanCollide = false,
				CastShadow = false,
				Parent = m,
			})
		end
	else
		local l = Instance.new("PointLight")
		l.Color = cap
		l.Range = 8
		l.Brightness = 0.8
		l.Parent = c
	end
	return m
end

local function inGapCheck(a: number, gaps: { number }, gapWidth: number): boolean
	for _, g in gaps do
		local d = math.abs(((a - g + math.pi) % (math.pi * 2)) - math.pi)
		if d < gapWidth then
			return true
		end
	end
	return false
end

-- Wooden fence along an arc, skipping angular gaps (bridge openings).
function Decor.fenceArc(parent: Instance, center: Vector3, radius: number, gaps: { number }, gapWidth: number, groundY: (Vector3) -> Vector3)
	local m = Kit.model("Fence", parent)
	local n = math.floor(radius * math.pi * 2 / 6)
	local seg = riftModel("Fence")
	if seg then
		seg:Destroy()
		local step = (math.pi * 2) / n
		for i = 0, n - 1 do
			local a = (i + 0.5) * step
			if not inGapCheck(a, gaps, gapWidth) then
				local p = groundY(center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius))
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				local f = riftModel("Fence") :: Model
				local _, size = f:GetBoundingBox()
				f:PivotTo(CFrame.lookAt(p, p + tangent) * CFrame.Angles(0, math.pi / 2, 0))
				if math.abs(size.X - 6.6) > 0.5 then
					local _ = size
				end
				f.Parent = m
			end
		end
		return m
	end
	local function inGap(a: number): boolean
		for _, g in gaps do
			local d = math.abs(((a - g + math.pi) % (math.pi * 2)) - math.pi)
			if d < gapWidth then
				return true
			end
		end
		return false
	end
	local prev: Vector3? = nil
	for i = 0, n do
		local a = i / n * math.pi * 2
		if inGap(a) then
			prev = nil
			continue
		end
		local p = groundY(center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius))
		part({ Name = "Post", Size = Vector3.new(0.7, 3.2, 0.7), CFrame = CFrame.new(p + Vector3.new(0, 1.4, 0)), Color = WOOD_DARK, Material = Enum.Material.Wood, Parent = m })
		part({ Name = "Cap", Size = Vector3.new(0.9, 0.3, 0.9), CFrame = CFrame.new(p + Vector3.new(0, 3.1, 0)), Color = WOOD, Material = Enum.Material.Wood, Parent = m })
		if prev then
			for _, h in { 1.2, 2.4 } do
				local p1 = prev + Vector3.new(0, h, 0)
				local p2 = p + Vector3.new(0, h, 0)
				part({ Name = "Rail", Size = Vector3.new(0.3, 0.35, (p2 - p1).Magnitude), CFrame = CFrame.lookAt((p1 + p2) / 2, p2), Color = WOOD, Material = Enum.Material.Wood, CanCollide = h > 2, Parent = m })
			end
		end
		prev = p
	end
	return m
end

-- Striped-awning market stall around an egg pedestal.
function Decor.stall(parent: Instance, cf: CFrame, stripeA: Color3, stripeB: Color3)
	Decor.clearGrass(cf.Position, 8)
	local stallMesh = riftModel("Stall")
	if stallMesh then
		local sm = Kit.model("Stall", parent)
		stallMesh:PivotTo(cf)
		stallMesh.Parent = sm
		for _, d in stallMesh:GetDescendants() do
			if d:IsA("MeshPart") then
				local t = d:GetAttribute("Tag")
				if t == "Accent" then
					d.Color = stripeA
					d.Material = Enum.Material.Fabric
				elseif t == "Accent2" then
					d.Color = Color3.fromRGB(255, 250, 240)
					d.Material = Enum.Material.Fabric
				end
			end
		end
		for k = -2, 2 do
			if k ~= 0 then
				local e = part({ Name = "MiniEgg", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.5, 1.2), CFrame = cf * CFrame.new(k * 2.8, 4.1, 4.6), Color = (k % 2 == 0) and stripeA or stripeB, CanCollide = false, Parent = sm })
				e:SetAttribute("Bob", true)
			end
		end
		return sm
	end
	local m = Kit.model("Stall", parent)
	local w, d = 16, 12
	for i = -1, 1, 2 do
		for j = -1, 1, 2 do
			part({ Name = "Pole", Size = Vector3.new(0.8, 9, 0.8), CFrame = cf * CFrame.new(i * w / 2, 4.5, j * d / 2), Color = WOOD, Material = Enum.Material.Wood, Parent = m })
		end
	end
	-- awning: alternating stripes sloping down to the front
	local stripes = 8
	for k = 0, stripes - 1 do
		local x = -w / 2 + (k + 0.5) * (w / stripes)
		part({
			Name = "Awning",
			Size = Vector3.new(w / stripes + 0.05, 0.3, d + 3),
			CFrame = cf * CFrame.new(x, 9.6, 0) * CFrame.Angles(math.rad(-12), 0, 0),
			Color = (k % 2 == 0) and stripeA or stripeB,
			Material = Enum.Material.Fabric,
			Parent = m,
		})
		-- scalloped front edge
		part({
			Name = "Scallop",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(w / stripes, 1.2, 0.4),
			CFrame = cf * CFrame.new(x, 9.0 - math.tan(math.rad(12)) * (d / 2 + 1.5), -(d / 2 + 1.4)),
			Color = (k % 2 == 0) and stripeA or stripeB,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = m,
		})
	end
	-- counter on the back half
	part({ Name = "Counter", Size = Vector3.new(w - 1, 3, 2.4), CFrame = cf * CFrame.new(0, 1.5, d / 2 - 1.4), Color = WOOD, Material = Enum.Material.WoodPlanks, Parent = m })
	part({ Name = "CounterTop", Size = Vector3.new(w - 0.6, 0.35, 2.8), CFrame = cf * CFrame.new(0, 3.1, d / 2 - 1.4), Color = WOOD_DARK, Material = Enum.Material.Wood, Parent = m })
	-- crates and small eggs on the counter
	for k = -2, 2 do
		if k ~= 0 then
			local e = part({
				Name = "MiniEgg",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.2, 1.5, 1.2),
				CFrame = cf * CFrame.new(k * 2.8, 4, d / 2 - 1.4),
				Color = (k % 2 == 0) and stripeA or stripeB,
				CanCollide = false,
				Parent = m,
			})
			e:SetAttribute("Bob", true)
		end
	end
	for i = -1, 1, 2 do
		part({ Name = "Crate", Size = Vector3.new(2.4, 2.4, 2.4), CFrame = cf * CFrame.new(i * (w / 2 + 1.8), 1.2, 2) * CFrame.Angles(0, i * 0.3, 0), Color = Color3.fromRGB(196, 140, 84), Material = Enum.Material.WoodPlanks, Parent = m })
	end
	-- string lights along the awning edge
	for k = 0, 6 do
		local bulb = part({
			Name = "Bulb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.5, 0.5, 0.5),
			CFrame = cf * CFrame.new(-w / 2 + k * (w / 6), 7.8 + math.sin(k / 6 * math.pi) * -0.4, -(d / 2 + 1)),
			Color = ({ Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 140, 200), Color3.fromRGB(140, 220, 255) })[k % 3 + 1],
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = m,
		})
		local _ = bulb
	end
	return m
end

-- Coin fountain sell portal: gold ring, two counter-rotating outer rings, layered swirl, coin sparkles.
function Decor.sellPortal(parent: Instance, cf: CFrame, radius: number): (Model, BasePart)
	Decor.clearGrass(cf.Position, radius * 1.6)
	local mesh = riftModel("SellPortal")
	if mesh then
		return Decor.sellPortalMesh(parent, cf, mesh)
	end
	local m = Kit.model("SellPortal", parent)
	-- octagonal stone base with gold trim
	part({ Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, radius * 3.2, radius * 3.2), CFrame = cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(235, 225, 205), Material = Enum.Material.Limestone, Parent = m })
	part({ Name = "Trim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, radius * 3.3, radius * 3.3), CFrame = cf * CFrame.new(0, 1.15, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = GOLD, Material = Enum.Material.Metal, Parent = m })
	local center = cf * CFrame.new(0, radius + 2.2, 0)
	-- main ring
	local segs = 24
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		part({
			Name = "Ring",
			Size = Vector3.new(radius * 2 * math.pi / segs + 0.25, 1.4, 1.6),
			CFrame = center * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, 0) * CFrame.Angles(0, 0, a + math.pi / 2),
			Color = (i % 2 == 0) and GOLD or GOLD_DARK,
			Material = Enum.Material.Metal,
			Parent = m,
		})
		if i % 3 == 0 then
			part({
				Name = "Gem",
				Size = Vector3.new(0.7, 0.7, 0.7),
				CFrame = center * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, -0.9) * CFrame.Angles(0, 0, math.pi / 4),
				Color = Color3.fromRGB(120, 240, 255),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = m,
			})
		end
	end
	-- side pillars holding the ring
	for side = -1, 1, 2 do
		part({ Name = "Pillar", Size = Vector3.new(1.6, radius + 2.2, 1.6), CFrame = cf * CFrame.new(side * (radius + 0.4), (radius + 2.2) / 2, 0), Color = Color3.fromRGB(235, 225, 205), Material = Enum.Material.Limestone, Parent = m })
		local orb = part({ Name = "Orb", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), CFrame = cf * CFrame.new(side * (radius + 0.4), radius + 3.4, 0), Color = GOLD, Material = Enum.Material.Neon, CanCollide = false, Parent = m })
		orb:SetAttribute("Bob", true)
	end
	-- outer orbit rings (spun on clients)
	for k = 1, 2 do
		local ring = Kit.model("Orbit" .. k, m)
		local r = radius + 1.6 + k * 0.9
		local pivot = part({ Name = "Pivot", Size = Vector3.one, CFrame = center, Transparency = 1, CanCollide = false, CanQuery = false, Parent = ring })
		ring.PrimaryPart = pivot
		local n = 30
		for i = 0, n - 1 do
			if i % 3 ~= 2 then
				local a = (i / n) * math.pi * 2
				part({
					Name = "Dash",
					Size = Vector3.new(r * 2 * math.pi / n * 0.9, 0.35, 0.35),
					CFrame = center * CFrame.Angles(k == 1 and 0.35 or -0.35, 0, 0) * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0) * CFrame.Angles(0, 0, a + math.pi / 2),
					Color = k == 1 and Color3.fromRGB(255, 214, 90) or Color3.fromRGB(240, 170, 60),
					Material = Enum.Material.Metal,
					CanCollide = false,
					CastShadow = false,
					Parent = ring,
				})
			end
		end
		CollectionService:AddTag(ring, "SpinModel")
		ring:SetAttribute("SpinSpeed", k == 1 and 0.6 or -0.45)
	end
	-- layered swirl disks
	local disk: BasePart? = nil
	for k, d in { { 1.85, Color3.fromRGB(255, 196, 70), 0.3, 0.7 }, { 1.3, Color3.fromRGB(255, 226, 140), 0.45, -1.1 }, { 0.6, Color3.fromRGB(255, 244, 200), 0.35, 1.6 } } do
		local p = part({
			Name = k == 1 and "Disk" or "Swirl",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3 + k * 0.05, radius * d[1], radius * d[1]),
			CFrame = center * CFrame.Angles(0, math.pi / 2, 0),
			Color = d[2],
			Material = Enum.Material.Glass,
			Transparency = d[3],
			CanCollide = false,
			Parent = m,
		})
		CollectionService:AddTag(p, "Spin")
		p:SetAttribute("SpinAxis", "X")
		p:SetAttribute("SpinSpeed", d[4])
		if k == 1 then
			disk = p
		end
	end
	local att = Instance.new("Attachment")
	att.Parent = disk
	emitter(att, {
		Texture = Icons.coin,
		LightEmission = 0,
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = NumberRange.new(-30, 30),
		RotSpeed = NumberRange.new(-120, 120),
		Lifetime = NumberRange.new(1.2, 2),
		Rate = 9,
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(30, 30),
		Acceleration = Vector3.new(0, 6, 0),
		EmissionDirection = Enum.NormalId.Top,
	})
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = radius * 3
	light.Brightness = 1.1
	light.Parent = disk
	-- sign board
	local board = part({ Name = "SignBoard", Size = Vector3.new(radius * 1.6, 2.4, 0.5), CFrame = center * CFrame.new(0, radius + 2.6, 0), Color = Color3.fromRGB(90, 50, 140), Parent = m })
	part({ Name = "SignTrim", Size = Vector3.new(radius * 1.6 + 0.5, 2.9, 0.4), CFrame = center * CFrame.new(0, radius + 2.6, 0.1), Color = GOLD, Material = Enum.Material.Metal, Parent = m })
	for face = 0, 1 do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face == 0 and Enum.NormalId.Front or Enum.NormalId.Back
		sg.CanvasSize = Vector2.new(400, 120)
		sg.LightInfluence = 0
		sg.Parent = board
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = "SELL"
		t.TextColor3 = GOLD
		t.Parent = sg
		local s = Instance.new("UIStroke")
		s.Thickness = 4
		s.Color = Color3.fromRGB(40, 20, 60)
		s.Parent = t
	end
	return m, disk :: BasePart
end

-- Mesh coin-fountain: Blender ring + Studio glass vortex disks, orbiting coins, coin particles.
function Decor.sellPortalMesh(parent: Instance, cf: CFrame, mesh: Model): (Model, BasePart)
	local m = Kit.model("SellPortal", parent)
	mesh:PivotTo(cf)
	mesh.Parent = m
	local center = cf * CFrame.new(0, 8.3, 0)
	local disk: BasePart? = nil
	for k, d in { { 8.4, Color3.fromRGB(255, 190, 60), 0.62, 0.7 }, { 5.6, Color3.fromRGB(255, 222, 120), 0.68, -1.1 }, { 2.2, Color3.fromRGB(255, 244, 200), 0.55, 1.6 } } do
		local p = part({
			Name = k == 1 and "Disk" or "Swirl",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.12 + k * 0.04, d[1], d[1]),
			CFrame = center * CFrame.new(0, 0, -0.05 * k) * CFrame.Angles(0, math.pi / 2, 0),
			Color = d[2],
			Material = Enum.Material.Glass,
			Transparency = d[3],
			CanCollide = false,
			Parent = m,
		})
		CollectionService:AddTag(p, "Spin")
		p:SetAttribute("SpinAxis", "X")
		p:SetAttribute("SpinSpeed", d[4])
		if k == 1 then
			disk = p
		end
	end
	for k = 1, 2 do
		local orbit = riftModel("CoinOrbit")
		if orbit then
			local ocf = orbit:GetBoundingBox()
			orbit.WorldPivot = ocf
			orbit:PivotTo(center * CFrame.Angles(k == 1 and 0.3 or -0.3, 0, 0))
			orbit.Name = "Orbit" .. k
			CollectionService:AddTag(orbit, "SpinModel")
			orbit:SetAttribute("SpinSpeed", k == 1 and 0.5 or -0.4)
			orbit.Parent = m
		end
	end
	local att = Instance.new("Attachment")
	att.Parent = disk
	emitter(att, {
		Texture = Icons.coin,
		LightEmission = 0,
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = NumberRange.new(-30, 30),
		RotSpeed = NumberRange.new(-120, 120),
		Lifetime = NumberRange.new(1.2, 2),
		Rate = 8,
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(30, 30),
		Acceleration = Vector3.new(0, 6, 0),
		EmissionDirection = Enum.NormalId.Top,
	})
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 18
	light.Brightness = 1
	light.Parent = disk
	local anchor = part({ Name = "LabelAnchor", Size = Vector3.one, CFrame = center * CFrame.new(0, 9.5, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	Kit.label(anchor, "SELL", Vector2.new(8, 2.6), Vector3.zero, Color3.fromRGB(255, 222, 90))
	return m, disk :: BasePart
end

-- Painted grass clumps (and a few flower clumps) scattered over a ring.
local FLOWER_COLORS = {
	Color3.fromRGB(255, 240, 120),
	Color3.fromRGB(255, 160, 200),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(180, 150, 255),
	Color3.fromRGB(255, 180, 100),
}

function Decor.grassField(parent: Instance, center: Vector3, rMin: number, rMax: number, count: number, rng: Random, reject: (Vector3) -> boolean, ground: (Vector3) -> Vector3)
	local f = Kit.folder("Flowers", parent)
	local placed = 0
	local tries = 0
	while placed < count and tries < count * 4 do
		tries += 1
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber(rMin * rMin, rMax * rMax))
		local p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if not reject(p) then
			placed += 1
			-- the grass itself is the terrain's native 3D grass (Terrain.Decoration); here we only
			-- sprinkle tiny single flowers between the blades
			Kit.flowers(f, ground(p), 0.6, FLOWER_COLORS, rng, 1)
			if placed % 60 == 0 then
				task.wait()
			end
		end
	end
	return f
end

-- Rift gate: stone dais, two curved horns meeting under a floating crystal keystone, a layered
-- glassy surface with a spinning beam vortex, orbiting rock chunks and an optional lock barrier.
function Decor.riftGate(parent: Instance, cf: CFrame, radius: number, main: Color3, accent: Color3, stone: Color3, title: string, subtitle: string?, target: string?): Model
	Decor.clearGrass(cf.Position, radius * 1.5)
	local mesh = riftModel("RiftGate")
	if mesh then
		return Decor.riftGateMesh(parent, cf, radius, main, accent, stone, title, subtitle, target, mesh)
	end
	local m = Kit.model("RiftGate", parent)
	local R = radius
	-- dais with rune ring
	for k, d in { { 1.7, 0.8 }, { 1.45, 0.8 }, { 1.2, 0.7 } } do
		part({ Name = "Dais", Shape = Enum.PartType.Cylinder, Size = Vector3.new(d[2], R * d[1] * 2, R * d[1] * 2), CFrame = cf * CFrame.new(0, (k - 0.5) * 0.75, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = stone:Lerp(Color3.new(1, 1, 1), 0.12 * k), Material = Enum.Material.Slate, Parent = m })
	end
	part({ Name = "RuneRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, R * 2.75, R * 2.75), CFrame = cf * CFrame.new(0, 1.55, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = main, Material = Enum.Material.Neon, Transparency = 0.45, CanCollide = false, Parent = m })
	part({ Name = "RuneInner", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, R * 2.45, R * 2.45), CFrame = cf * CFrame.new(0, 1.56, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = stone:Lerp(Color3.new(1, 1, 1), 0.36), Material = Enum.Material.Slate, Parent = m })
	local center = cf * CFrame.new(0, R + 2.4, 0)
	-- horns: crescent tusks rising from beside the dais, bulging outward and crossing above the top
	local function bez(a: Vector3, c: Vector3, b: Vector3, t: number): Vector3
		return a:Lerp(c, t):Lerp(c:Lerp(b, t), t)
	end
	local segs = 14
	for side = -1, 1, 2 do
		local a = Vector3.new(side * (R + 3.6), 1.2, 0)
		local c = Vector3.new(side * (R + 9), R + 3.4, 0)
		local b = Vector3.new(-side * 1.4, 2 * R + 7, 0)
		local prev = (cf * CFrame.new(a)).Position
		for k = 1, segs do
			local t = k / segs
			local p = (cf * CFrame.new(bez(a, c, b, t))).Position
			local w = 3.4 * (1 - t) + 0.35
			local mid = (prev + p) / 2
			local seg = CFrame.lookAt(mid, p) * CFrame.Angles(math.rad(-90), 0, 0)
			part({ Name = "Horn", Size = Vector3.new(w, (p - prev).Magnitude + w * 0.35, w), CFrame = seg * CFrame.Angles(0, math.rad(45), 0), Color = stone:Lerp(Color3.fromRGB(28, 24, 38), t * 0.35), Material = Enum.Material.Slate, Parent = m })
			if k % 4 == 2 then
				part({ Name = "Band", Size = Vector3.new(w + 0.35, 0.4, w + 0.35), CFrame = seg * CFrame.Angles(0, math.rad(45), 0), Color = accent, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
			end
			if k % 3 == 0 and k < segs - 1 then
				local outward = (cf:VectorToWorldSpace(Vector3.new(side, 0.4, 0))).Unit
				part({ Name = "Spike", Size = Vector3.new(0.8, 2.8 - t * 1.4, 0.8), CFrame = CFrame.lookAt(p + outward * (w * 0.5 + 0.9), p + outward * 4) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, math.rad(45), 0), Color = main, Material = Enum.Material.Glass, Transparency = 0.05, CanCollide = false, Parent = m })
			end
			prev = p
		end
		-- flame braziers on short pillars in front of each horn
		local bp = cf * CFrame.new(side * (R + 6.5), 0, -R * 0.6)
		part({ Name = "BrazierPillar", Size = Vector3.new(1.6, 4.2, 1.6), CFrame = bp * CFrame.new(0, 2.1, 0), Color = stone, Material = Enum.Material.Slate, Parent = m })
		local bowl = part({ Name = "Bowl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 2.6, 2.6), CFrame = bp * CFrame.new(0, 4.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = accent, Material = Enum.Material.Metal, Parent = m })
		local fa = Instance.new("Attachment")
		fa.Position = Vector3.new(0.6, 0, 0)
		fa.Parent = bowl
		emitter(fa, {
			Texture = "rbxasset://textures/particles/fire_main.dds",
			Color = ColorSequence.new(main:Lerp(Color3.new(1, 1, 1), 0.5), main),
			LightEmission = 0.8,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6), NumberSequenceKeypoint.new(1, 0.4) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.7, 1.1),
			Rate = 28,
			Speed = NumberRange.new(3, 5),
			SpreadAngle = Vector2.new(12, 12),
			EmissionDirection = Enum.NormalId.Right,
			RotSpeed = NumberRange.new(-60, 60),
		})
		local fl = Instance.new("PointLight")
		fl.Color = main
		fl.Range = 14
		fl.Brightness = 1.2
		fl.Parent = bowl
	end
	-- floating keystone crystal
	local key = part({ Name = "Keystone", Size = Vector3.new(2.2, 2.2, 2.2), CFrame = center * CFrame.new(0, R + 1.6, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color = accent, Material = Enum.Material.Neon, Transparency = 0.1, CanCollide = false, Parent = m })
	key:SetAttribute("Bob", true)
	local kl = Instance.new("PointLight")
	kl.Color = accent
	kl.Range = 18
	kl.Brightness = 1
	kl.Parent = key
	-- surface: a tunnel of rings receding into the portal, glassy swirls in front
	part({ Name = "Back", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, R * 1.0, R * 1.0), CFrame = center * CFrame.new(0, 0, 6) * CFrame.Angles(0, math.pi / 2, 0), Color = main:Lerp(Color3.new(1, 1, 1), 0.6), Material = Enum.Material.Neon, Transparency = 0.15, CanCollide = false, Parent = m })
	for k = 0, 6 do
		local rr = R * (1.02 - k * 0.075)
		local depth = k * 0.85
		local col = main:Lerp(Color3.fromRGB(20, 14, 40), 0.15 + (k % 2) * 0.25):Lerp(main:Lerp(Color3.new(1, 1, 1), 0.5), k / 8)
		local n = 22
		for i = 0, n - 1 do
			local a = (i + (k % 2) * 0.5) / n * math.pi * 2
			part({ Name = "Tunnel", Size = Vector3.new(rr * 2 * math.pi / n + 0.15, 0.7, 0.9), CFrame = center * CFrame.new(math.cos(a) * rr, math.sin(a) * rr, depth) * CFrame.Angles(0, 0, a + math.pi / 2), Color = col, Material = k >= 5 and Enum.Material.Neon or Enum.Material.SmoothPlastic, Transparency = k >= 5 and 0.2 or 0, CanCollide = false, CastShadow = false, Parent = m })
		end
	end
	for k, d in { { 2.05, main, 0.62, 0.5 }, { 1.4, main:Lerp(Color3.new(1, 1, 1), 0.35), 0.7, -0.9 } } do
		local disk = part({ Name = k == 1 and "Disk" or "Swirl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12 + k * 0.04, R * d[1], R * d[1]), CFrame = center * CFrame.new(0, 0, -0.05 * k) * CFrame.Angles(0, math.pi / 2, 0), Color = d[2], Material = k == 3 and Enum.Material.Neon or Enum.Material.Glass, Transparency = d[3], CanCollide = false, Parent = m })
		CollectionService:AddTag(disk, "Spin")
		disk:SetAttribute("SpinAxis", "X")
		disk:SetAttribute("SpinSpeed", d[4])
	end
	-- beam vortex: spiral arms from the rim to the center on a spinning pivot
	local pivot = part({ Name = "Vortex", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = center * CFrame.new(0, 0, -0.3), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	CollectionService:AddTag(pivot, "Spin")
	pivot:SetAttribute("SpinAxis", "Z")
	pivot:SetAttribute("SpinSpeed", -1.1)
	local core = Instance.new("Attachment")
	core.Parent = pivot
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local rim = Instance.new("Attachment")
		rim.Position = Vector3.new(math.cos(a) * R * 0.95, math.sin(a) * R * 0.95, 0)
		rim.Parent = pivot
		local b = Instance.new("Beam")
		b.Attachment0 = rim
		b.Attachment1 = core
		b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = 3
		b.TextureSpeed = 1.4
		b.Width0 = R * 0.35
		b.Width1 = 0.2
		b.CurveSize0 = R * 0.6
		b.CurveSize1 = -R * 0.2
		b.Segments = 16
		b.Color = ColorSequence.new(main:Lerp(Color3.new(1, 1, 1), 0.2), Color3.new(1, 1, 1))
		b.LightEmission = 0.6
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0.1) })
		b.FaceCamera = false
		b.Parent = pivot
	end
	local att = Instance.new("Attachment")
	att.Parent = pivot
	emitter(att, {
		Color = ColorSequence.new(main, accent),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(1.5, 2.5),
		Rate = 10,
		Speed = NumberRange.new(3, 6),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Front,
	})
	local light = Instance.new("PointLight")
	light.Color = main
	light.Range = R * 3
	light.Brightness = 1.2
	light.Parent = pivot
	-- orbiting rock chunks with tiny crystals
	local orbit = Kit.model("Orbit", m)
	local op = part({ Name = "Pivot", Size = Vector3.one, CFrame = center, Transparency = 1, CanCollide = false, CanQuery = false, Parent = orbit })
	orbit.PrimaryPart = op
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local p = center * CFrame.new(math.cos(a) * (R + 4.6), math.sin(a) * (R + 4.6), 0)
		local s = 1.2 + (i % 3) * 0.5
		part({ Name = "Chunk", Size = Vector3.new(s * 1.3, s, s), CFrame = p * CFrame.Angles(a, a * 2, a * 3), Color = stone, Material = Enum.Material.Slate, CanCollide = false, Parent = orbit })
		part({ Name = "ChunkGem", Size = Vector3.new(0.45, 1.2, 0.45), CFrame = p * CFrame.new(0, s * 0.6, 0) * CFrame.Angles(0, math.rad(45), 0.3), Color = main, Material = Enum.Material.Glass, CanCollide = false, Parent = orbit })
	end
	CollectionService:AddTag(orbit, "SpinModel")
	orbit:SetAttribute("SpinSpeed", 0.18)
	-- lock barrier (shown on clients that have not unlocked the target zone)
	if target then
		local barrier = part({ Name = "Barrier", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, R * 2.2, R * 2.2), CFrame = center * CFrame.new(0, 0, -0.8) * CFrame.Angles(0, math.pi / 2, 0), Color = accent, Material = Enum.Material.ForceField, Transparency = 0.7, CanCollide = false, CanQuery = false, Parent = m })
		barrier:SetAttribute("Target", target)
		CollectionService:AddTag(barrier, "ZoneBarrier")
	end
	-- title
	local labelPart = part({ Name = "LabelAnchor", Size = Vector3.one, CFrame = center * CFrame.new(0, R + 11, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	Kit.label(labelPart, title, Vector2.new(R * 2.6, R * 0.55), Vector3.zero, Color3.new(1, 1, 1))
	if subtitle then
		local sub = Kit.label(labelPart, subtitle, Vector2.new(R * 2.2, R * 0.32), Vector3.new(0, -R * 0.5, 0), Color3.fromRGB(255, 225, 120))
		sub.Name = "Subtitle"
	end
	return m
end

-- Mesh rift gate: smooth Blender dais/horns/tunnel recolored per zone + Studio vortex, flames, keystone.
function Decor.riftGateMesh(parent: Instance, cf: CFrame, R: number, main: Color3, accent: Color3, stone: Color3, title: string, subtitle: string?, target: string?, mesh: Model): Model
	local m = Kit.model("RiftGate", parent)
	mesh:PivotTo(cf)
	mesh.Parent = m
	for _, p in mesh:GetDescendants() do
		if p:IsA("MeshPart") then
			local tagName = p:GetAttribute("Tag") or ""
			local n = tonumber(string.match(tagName, "^Tunnel(%d+)$"))
			if n then
				p.Color = main:Lerp(Color3.fromRGB(20, 14, 40), 0.25 + (n % 2) * 0.2):Lerp(main:Lerp(Color3.new(1, 1, 1), 0.55), n / 8)
				if n >= 6 then
					p.Material = Enum.Material.Neon
					p.Transparency = 0.25
				end
			elseif tagName == "Glow" then
				p.Color = main
			elseif tagName == "Crystal" then
				p.Color = main:Lerp(Color3.new(1, 1, 1), 0.25)
			elseif tagName == "Horn" then
				p.Color = stone
			elseif tagName == "Stone2" then
				p.Color = stone:Lerp(Color3.new(1, 1, 1), 0.45)
			elseif tagName == "Stone" then
				p.Color = stone:Lerp(Color3.new(1, 1, 1), 0.6)
			end
		end
	end
	local center = cf * CFrame.new(0, R + 2.6, 0)
	part({ Name = "Back", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, R * 1.0, R * 1.0), CFrame = center * CFrame.new(0, 0, 6) * CFrame.Angles(0, math.pi / 2, 0), Color = main:Lerp(Color3.new(1, 1, 1), 0.6), Material = Enum.Material.Neon, Transparency = 0.2, CanCollide = false, Parent = m })
	for k, d in { { 2.05, main, 0.62, 0.5 }, { 1.4, main:Lerp(Color3.new(1, 1, 1), 0.35), 0.7, -0.9 } } do
		local disk = part({ Name = "Swirl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12 + k * 0.04, R * d[1], R * d[1]), CFrame = center * CFrame.new(0, 0, -0.1 * k) * CFrame.Angles(0, math.pi / 2, 0), Color = d[2], Material = Enum.Material.Glass, Transparency = d[3], CanCollide = false, Parent = m })
		CollectionService:AddTag(disk, "Spin")
		disk:SetAttribute("SpinAxis", "X")
		disk:SetAttribute("SpinSpeed", d[4])
	end
	local pivot = part({ Name = "Vortex", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = center * CFrame.new(0, 0, -0.3), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	CollectionService:AddTag(pivot, "Spin")
	pivot:SetAttribute("SpinAxis", "Z")
	pivot:SetAttribute("SpinSpeed", -1.1)
	local core = Instance.new("Attachment")
	core.Parent = pivot
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local rim = Instance.new("Attachment")
		rim.Position = Vector3.new(math.cos(a) * R * 0.95, math.sin(a) * R * 0.95, 0)
		rim.Parent = pivot
		local b = Instance.new("Beam")
		b.Attachment0 = rim
		b.Attachment1 = core
		b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = 3
		b.TextureSpeed = 1.4
		b.Width0 = R * 0.35
		b.Width1 = 0.2
		b.CurveSize0 = R * 0.6
		b.CurveSize1 = -R * 0.2
		b.Segments = 16
		b.Color = ColorSequence.new(main:Lerp(Color3.new(1, 1, 1), 0.2), Color3.new(1, 1, 1))
		b.LightEmission = 0.5
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0.15) })
		b.FaceCamera = false
		b.Parent = pivot
	end
	local att = Instance.new("Attachment")
	att.Parent = pivot
	emitter(att, {
		Color = ColorSequence.new(main, accent),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(1.5, 2.5),
		Rate = 10,
		Speed = NumberRange.new(3, 6),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Front,
	})
	local light = Instance.new("PointLight")
	light.Color = main
	light.Range = R * 3
	light.Brightness = 1
	light.Parent = pivot
	for side = -1, 1, 2 do
		local bowl = part({ Name = "Flame", Size = Vector3.one, CFrame = cf * CFrame.new(side * (R + 6.6), 4.9, -R * 0.6), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
		emitter(bowl, {
			Texture = "rbxasset://textures/particles/fire_main.dds",
			Color = ColorSequence.new(main:Lerp(Color3.new(1, 1, 1), 0.5), main),
			LightEmission = 0.8,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(1, 0.4) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.7, 1.1),
			Rate = 26,
			Speed = NumberRange.new(3, 5),
			SpreadAngle = Vector2.new(12, 12),
			EmissionDirection = Enum.NormalId.Top,
			RotSpeed = NumberRange.new(-60, 60),
		})
		local fl = Instance.new("PointLight")
		fl.Color = main
		fl.Range = 14
		fl.Brightness = 1
		fl.Parent = bowl
	end
	local gemModel = riftModel("Gem")
	if gemModel then
		local g = gemModel:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
		g.Parent = m
		gemModel:Destroy()
		g.Size *= 2.2
		g.CFrame = center * CFrame.new(0, R + 1.8, 0)
		g.Color = accent
		g.Material = Enum.Material.Glass
		g.Transparency = 0.05
		g.CanCollide = false
		g:SetAttribute("Bob", true)
		local kl = Instance.new("PointLight")
		kl.Color = accent
		kl.Range = 16
		kl.Brightness = 0.9
		kl.Parent = g
	end
	if target then
		local barrier = part({ Name = "Barrier", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, R * 2.2, R * 2.2), CFrame = center * CFrame.new(0, 0, -0.8) * CFrame.Angles(0, math.pi / 2, 0), Color = accent, Material = Enum.Material.ForceField, Transparency = 0.7, CanCollide = false, CanQuery = false, Parent = m })
		barrier:SetAttribute("Target", target)
		CollectionService:AddTag(barrier, "ZoneBarrier")
	end
	local labelPart = part({ Name = "LabelAnchor", Size = Vector3.one, CFrame = center * CFrame.new(0, R + 11, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	Kit.label(labelPart, title, Vector2.new(R * 2.6, R * 0.55), Vector3.zero, Color3.new(1, 1, 1))
	if subtitle then
		local sub = Kit.label(labelPart, subtitle, Vector2.new(R * 2.2, R * 0.32), Vector3.new(0, -R * 0.5, 0), Color3.fromRGB(255, 225, 120))
		sub.Name = "Subtitle"
	end
	return m
end

-- Circular spawn plaza with a rift emblem (returns the SpawnLocation).
function Decor.spawnPlaza(parent: Instance, cf: CFrame, plot: number): SpawnLocation
	Decor.clearGrass(cf.Position, 8)
	local mesh = riftModel("SpawnPlaza")
	if mesh then
		local mm = Kit.model("SpawnPlaza", parent)
		mesh:PivotTo(cf)
		mesh.Parent = mm
		for k = 0, 3 do
			local a = math.pi / 4 + k * math.pi / 2
			local orb = part({ Name = "Orb", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = cf * CFrame.new(math.cos(a) * 8, 3.4, math.sin(a) * 8), Color = Color3.fromRGB(255, 214, 240), Material = Enum.Material.Glass, Transparency = 0.15, CanCollide = false, Parent = mm })
			orb:SetAttribute("Bob", true)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 170, 230)
			l.Range = 10
			l.Brightness = 0.6
			l.Parent = orb
		end
		local sp = Instance.new("SpawnLocation")
		sp.Name = "Spawn"
		sp.Shape = Enum.PartType.Cylinder
		sp.Anchored = true
		sp.Neutral = true
		sp.Duration = 0
		sp.Size = Vector3.new(0.2, 10, 10)
		sp.CFrame = cf * CFrame.new(0, 0.62, 0) * CFrame.Angles(0, 0, math.pi / 2)
		sp.Transparency = 1
		local dcl = sp:FindFirstChildOfClass("Decal")
		if dcl then
			dcl:Destroy()
		end
		sp:SetAttribute("Plot", plot)
		sp.Parent = parent
		return sp
	end
	local m = Kit.model("SpawnPlaza", parent)
	part({ Name = "Outer", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 18, 18), CFrame = cf * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(205, 192, 170), Material = Enum.Material.Cobblestone, Parent = m })
	part({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 14, 14), CFrame = cf * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(110, 80, 170), Material = Enum.Material.Slate, Parent = m })
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Shape = Enum.PartType.Cylinder
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(0.7, 11, 11)
	spawn.CFrame = cf * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2)
	spawn.Color = Color3.fromRGB(245, 238, 222)
	spawn.Material = Enum.Material.Marble
	spawn.TopSurface = Enum.SurfaceType.Smooth
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	spawn:SetAttribute("Plot", plot)
	spawn.Parent = parent
	-- emblem: four-point rift star in neon
	for k = 0, 3 do
		part({ Name = "StarArm", Size = Vector3.new(1.1, 0.12, 7), CFrame = cf * CFrame.new(0, 0.62, 0) * CFrame.Angles(0, k * math.pi / 4, 0), Color = (k % 2 == 0) and Color3.fromRGB(255, 130, 200) or Color3.fromRGB(110, 200, 255), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = m })
	end
	part({ Name = "Core", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.14, 2.2, 2.2), CFrame = cf * CFrame.new(0, 0.64, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(255, 230, 140), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = m })
	-- four short lantern posts on the rim
	for k = 0, 3 do
		local a = math.pi / 4 + k * math.pi / 2
		local p = (cf * CFrame.new(math.cos(a) * 8, 0, math.sin(a) * 8)).Position
		part({ Size = Vector3.new(0.8, 2.6, 0.8), CFrame = CFrame.new(p + Vector3.new(0, 1.3, 0)), Color = Color3.fromRGB(205, 192, 170), Material = Enum.Material.Limestone, Parent = m })
		local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1), CFrame = CFrame.new(p + Vector3.new(0, 3, 0)), Color = Color3.fromRGB(255, 210, 240), Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false, Parent = m })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 170, 230)
		l.Range = 10
		l.Brightness = 0.6
		l.Parent = orb
	end
	return spawn
end

-- Stone gate arch with banners where a bridge meets an island.
function Decor.gate(parent: Instance, cf: CFrame, width: number, banner: Color3)
	local arch = riftModel("GateArch")
	if arch then
		local gm = Kit.model("Gate", parent)
		arch:PivotTo(cf)
		arch.Parent = gm
		for side = -1, 1, 2 do
			part({ Name = "Banner", Size = Vector3.new(1.8, 4.2, 0.15), CFrame = cf * CFrame.new(side * 4.6, 8.4, -1.1) * CFrame.Angles(0, 0, side * 0.05), Color = banner, Material = Enum.Material.Fabric, CanCollide = false, Parent = gm })
			part({ Name = "BannerTip", ClassName = "WedgePart", Size = Vector3.new(0.15, 0.9, 1.8), CFrame = cf * CFrame.new(side * 4.6, 5.85, -1.1) * CFrame.Angles(0, math.pi / 2, math.pi), Color = banner, Material = Enum.Material.Fabric, CanCollide = false, Parent = gm })
			local lantern = part({ Name = "Lantern", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = cf * CFrame.new(side * 7, 9.7, 0), Color = Color3.fromRGB(255, 214, 150), Material = Enum.Material.Glass, Transparency = 0.1, CanCollide = false, Parent = gm })
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 200, 130)
			l.Range = 12
			l.Brightness = 0.8
			l.Parent = lantern
		end
		return gm
	end
	local m = Kit.model("Gate", parent)
	local h = 11
	for side = -1, 1, 2 do
		for k = 0, 3 do
			part({
				Name = "Block",
				Size = Vector3.new(2.2 - k * 0.1, h / 4, 2.2 - k * 0.1),
				CFrame = cf * CFrame.new(side * (width / 2 + 1.4), h / 8 + k * h / 4, 0) * CFrame.Angles(0, k * 0.15, 0),
				Color = Color3.fromRGB(215, 205, 190):Lerp(Color3.fromRGB(180, 170, 160), (k % 2) * 0.5),
				Material = Enum.Material.Limestone,
				Parent = m,
			})
		end
		-- banner hanging from the arch
		part({ Name = "Banner", Size = Vector3.new(1.8, 4.6, 0.15), CFrame = cf * CFrame.new(side * (width / 2 - 1), h - 3.2, -1.25), Color = banner, Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
		part({ Name = "BannerTip", ClassName = "WedgePart", Size = Vector3.new(0.15, 1, 1.8), CFrame = cf * CFrame.new(side * (width / 2 - 1), h - 6, -1.25) * CFrame.Angles(0, math.pi / 2, math.pi), Color = banner, Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
		local lantern = part({ Name = "Lantern", Size = Vector3.new(0.9, 1.2, 0.9), CFrame = cf * CFrame.new(side * (width / 2 + 1.4), h + 1.2, 0), Color = Color3.fromRGB(255, 210, 140), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 200, 130)
		l.Range = 14
		l.Brightness = 1.2
		l.Parent = lantern
	end
	part({ Name = "Lintel", Size = Vector3.new(width + 5.6, 1.6, 2.6), CFrame = cf * CFrame.new(0, h + 0.2, 0), Color = Color3.fromRGB(200, 190, 175), Material = Enum.Material.Limestone, Parent = m })
	part({ Name = "LintelTrim", Size = Vector3.new(width + 6, 0.4, 2.8), CFrame = cf * CFrame.new(0, h + 1.1, 0), Color = GOLD, Material = Enum.Material.Metal, Parent = m })
	return m
end

-- Glowing motes drifting over an area (fireflies by day, magic dust).
function Decor.motes(parent: Instance, center: Vector3, size: Vector3, color: Color3, rate: number)
	local p = part({ Name = "Motes", Size = size, CFrame = CFrame.new(center), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = parent })
	emitter(p, {
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(4, 7),
		Rate = rate,
		Speed = NumberRange.new(0.3, 1),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 0.4, 0),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	return p
end

return Decor
