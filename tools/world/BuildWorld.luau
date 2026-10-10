--!strict
-- Builds the whole static world into Workspace.World (terrain islands, hub, plots, zones, markers).
-- Runtime services find gameplay spots through CollectionService tags on marker parts:
--   CrystalSpot (Kind), SellPortal (Zone), EggStation (Egg), ZonePortal (Target), PlotSpot (Plot, Spot)

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Decor = require(script.Parent.Decor)
local Layout = require(ReplicatedStorage.Shared.Layout)

local terrain = workspace.Terrain
local UP = Vector3.new(0, Layout.SURFACE, 0)

-- Terrain surface height varies with voxel alignment, so everything is snapped to the measured ground.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { terrain }
local function G(p: Vector3): Vector3
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 40, p.Z), Vector3.new(0, -90, 0), groundParams)
	return if hit then Vector3.new(p.X, hit.Position.Y, p.Z) else p
end
local function GF(cf: CFrame): CFrame
	local g = G(cf.Position)
	return cf - cf.Position + g
end

local LEAF_MEADOW =
	{ Color3.fromRGB(96, 186, 82), Color3.fromRGB(120, 205, 90), Color3.fromRGB(80, 165, 74), Color3.fromRGB(140, 214, 96) }
local LEAF_BLOSSOM = { Color3.fromRGB(255, 170, 205), Color3.fromRGB(255, 196, 220), Color3.fromRGB(245, 150, 190) }
local FLOWERS = {
	Color3.fromRGB(255, 240, 120),
	Color3.fromRGB(255, 150, 190),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(170, 140, 255),
	Color3.fromRGB(255, 170, 90),
}

local function setupLighting()
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(102, 196, 76))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(98, 186, 72))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(150, 126, 112))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(176, 128, 86))
	terrain:SetMaterialColor(Enum.Material.Sandstone, Color3.fromRGB(214, 150, 98))
	terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(120, 84, 60))
	terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(92, 110, 150))
	terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(56, 40, 82))
	terrain:SetMaterialColor(Enum.Material.Glacier, Color3.fromRGB(150, 210, 255))
	terrain:SetMaterialColor(Enum.Material.Salt, Color3.fromRGB(170, 150, 220))
	terrain:SetMaterialColor(Enum.Material.Limestone, Color3.fromRGB(80, 92, 130))
	terrain:SetMaterialColor(Enum.Material.Asphalt, Color3.fromRGB(40, 30, 60))
	terrain.WaterWaveSize = 0

	Lighting.ClockTime = 16.3
	Lighting.GeographicLatitude = 25
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(96, 90, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 140, 160)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 236, 205)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	for _, c in Lighting:GetChildren() do
		if c:IsA("PostEffect") or c:IsA("Atmosphere") or c:IsA("Sky") then
			c:Destroy()
		end
	end
	local atm = Instance.new("Atmosphere")
	atm.Density = 0.3
	atm.Offset = 0.2
	atm.Color = Color3.fromRGB(205, 225, 255)
	atm.Decay = Color3.fromRGB(170, 160, 230)
	atm.Glare = 0.6
	atm.Haze = 1.6
	atm.Parent = Lighting
	local sky = Instance.new("Sky")
	sky.SunAngularSize = 14
	sky.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.45
	bloom.Size = 24
	bloom.Threshold = 1.9
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Saturation = 0.22
	cc.Contrast = 0.1
	cc.Brightness = 0.02
	cc.TintColor = Color3.fromRGB(255, 248, 238)
	cc.Parent = Lighting
	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.08
	rays.Spread = 0.7
	rays.Parent = Lighting
	local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.55
	clouds.Density = 0.5
	clouds.Color = Color3.fromRGB(255, 255, 255)
	clouds.Parent = terrain
end

local function tile(parent: Instance, cf: CFrame, size: Vector3, color: Color3, mat: Enum.Material?)
	return Kit.part({
		Name = "Path",
		Size = size,
		CFrame = cf,
		Color = color,
		Material = mat or Enum.Material.Cobblestone,
		Parent = parent,
	})
end

local function eggPedestal(parent: Instance, pos: Vector3, eggColor: Color3, accent: Color3, title: string, eggId: string, faceTo: Vector3?)
	pos = G(pos)
	local m = Kit.model(eggId .. "EggStation", parent)
	if faceTo then
		local face = CFrame.lookAt(pos, Vector3.new(faceTo.X, pos.Y, faceTo.Z))
		Decor.stall(m, face * CFrame.new(0, 0, 1.5), eggColor, accent)
	end
	Kit.part({
		Name = "Base",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.4, 9, 9),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(235, 225, 205),
		Material = Enum.Material.Limestone,
		Parent = m,
	})
	Kit.part({
		Name = "Top",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 6.5, 6.5),
		CFrame = CFrame.new(pos + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = accent,
		Material = Enum.Material.Neon,
		Parent = m,
	})
	local egg = Kit.part({
		Name = "Egg",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4.6, 5.8, 4.6),
		CFrame = CFrame.new(pos + Vector3.new(0, 5.6, 0)),
		Color = eggColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = m,
	})
	egg:SetAttribute("Bob", true)
	for i = -1, 1 do
		Kit.part({
			Name = "Band",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 4.7 - math.abs(i) * 1.0, 4.7 - math.abs(i) * 1.0),
			CFrame = CFrame.new(pos + Vector3.new(0, 5.6 + i * 1.25, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = accent,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = m,
		})
	end
	local light = Instance.new("PointLight")
	light.Color = accent
	light.Range = 16
	light.Brightness = 1.5
	light.Parent = egg
	Kit.label(egg, title, Vector2.new(14, 3.4), Vector3.new(0, 9, 0), Color3.new(1, 1, 1))
	Kit.marker("EggStation", CFrame.new(pos + Vector3.new(0, 4, 0)), m, { "EggStation" }, { Egg = eggId })
	return m
end

local function sellPortal(parent: Instance, cf: CFrame, zone: string)
	cf = GF(cf)
	local m = Decor.sellPortal(parent, cf, 5)
	Kit.marker("SellPortal", cf * CFrame.new(0, 3, 0), m, { "SellPortal" }, { Zone = zone })
	return m
end

local function zonePortal(parent: Instance, cf: CFrame, target: string, ring: Color3, swirl: Color3, title: string)
	cf = GF(cf)
	local sub = nil
	for _, z in require(game:GetService("ReplicatedStorage").Shared.Config.Economy).Zones do
		if z.id == target and z.cost > 0 then
			sub = `Level {z.level}  ·  {z.cost} coins`
		end
	end
	local m = Decor.riftGate(parent, cf, 7, swirl, ring:Lerp(Color3.new(1, 1, 1), 0.4), ring:Lerp(Color3.fromRGB(70, 60, 80), 0.5), title, sub, target ~= "Meadow" and target or nil)
	m.Name = target .. "Portal"
	Kit.marker("ZonePortal", cf * CFrame.new(0, 4, 0), m, { "ZonePortal" }, { Target = target })
	return m
end

local function ringPositions(center: Vector3, rMin: number, rMax: number, count: number, spacing: number, rng: Random, reject: (Vector3) -> boolean): { Vector3 }
	local out = {}
	local tries = 0
	while #out < count and tries < count * 60 do
		tries += 1
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber(rMin * rMin, rMax * rMax))
		local p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if not reject(p) then
			local ok = true
			for _, q in out do
				if (q - p).Magnitude < spacing then
					ok = false
					break
				end
			end
			if ok then
				table.insert(out, p)
			end
		end
	end
	return out
end

local function crystalSpot(parent: Instance, pos: Vector3, kind: string)
	Decor.clearGrass(G(pos), 3)
	Kit.marker("CrystalSpot", CFrame.new(G(pos)), parent, { "CrystalSpot" }, { Kind = kind })
end

-- Hub ---------------------------------------------------------------------------------------

local function buildHub(world: Instance)
	local hub = Kit.folder("Hub", world)
	local c = Layout.HUB
	local top = c + UP
	local rng = Random.new(11)
	Kit.island(c, Layout.HUB_R, { top = Enum.Material.Grass, under = Enum.Material.Rock, under2 = Enum.Material.Sandstone, seed = 1, depth = 120, hills = 10 })
	Kit.floaters(c, Layout.HUB_R, 14, Enum.Material.Rock, 2)
	task.wait()
	top = G(top)

	-- central rift plaza (paved terrain so no grass grows through the track)
	terrain:SetMaterialColor(Enum.Material.Cobblestone, Color3.fromRGB(200, 186, 168))
	Decor.clearGrass(top, Layout.ROUTE_R + 7, Enum.Material.Cobblestone)
	local plaza = Kit.model("RiftPlaza", hub)
	tile(plaza, CFrame.new(top + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.4, 30, 30), Color3.fromRGB(200, 190, 175)).Shape =
		Enum.PartType.Cylinder
	local segs = 40
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		local p = G(Layout.routePoint(i / segs)) + Vector3.new(0, 0.12, 0)
		tile(plaza, CFrame.new(p) * CFrame.Angles(0, -a, 0), Vector3.new(9, 0.35, Layout.ROUTE_R * math.pi * 2 / segs + 0.6), Color3.fromRGB(170, 150, 130))
	end
	-- rift altar
	local altarMesh = Decor.riftModel("Altar")
	if altarMesh then
		altarMesh:PivotTo(CFrame.new(top))
		altarMesh.Parent = plaza
	end
	for i, d in { { 18, 1.6, Color3.fromRGB(225, 215, 200) }, { 13, 1.4, Color3.fromRGB(205, 195, 180) }, { 8, 1.2, Color3.fromRGB(120, 90, 170) } } do
		Kit.part({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(d[2], d[1], d[1]),
			CFrame = CFrame.new(top + Vector3.new(0, (i - 1) * 1.4 + 0.8, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = d[3],
			Material = i == 3 and Enum.Material.Marble or Enum.Material.Limestone,
			Transparency = altarMesh and 1 or 0,
			CanCollide = altarMesh == nil,
			Parent = plaza,
		})
	end
	-- the rift ring (spun on clients)
	local ringModel = Kit.model("RiftRing", plaza)
	local ringCenter = top + Vector3.new(0, 26, 0)
	local pivot = Kit.part({
		Name = "Pivot",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(ringCenter),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = ringModel,
	})
	ringModel.PrimaryPart = pivot
	local n = 28
	for i = 0, n - 1 do
		local a = (i / n) * math.pi * 2
		Kit.part({
			Name = "Seg",
			Size = Vector3.new(3.2, 2.2, 3.6),
			CFrame = CFrame.new(ringCenter) * CFrame.new(math.cos(a) * 15, math.sin(a) * 15, 0) * CFrame.Angles(0, 0, a),
			Color = (i % 2 == 0) and Color3.fromRGB(70, 50, 110) or Color3.fromRGB(100, 76, 150),
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = ringModel,
		})
		if i % 4 == 0 then
			Kit.part({
				Name = "Rune",
				Size = Vector3.new(1.2, 1.2, 3.8),
				CFrame = CFrame.new(ringCenter) * CFrame.new(math.cos(a) * 15, math.sin(a) * 15, 0) * CFrame.Angles(0, 0, a + math.pi / 4),
				Color = Color3.fromRGB(255, 120, 220),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = ringModel,
			})
		end
	end
	local ringMesh = Decor.riftModel("RiftRing")
	if ringMesh then
		for _, c in ringModel:GetChildren() do
			if c.Name ~= "Pivot" then
				c:Destroy()
			end
		end
		local rcf = ringMesh:GetBoundingBox()
		ringMesh.WorldPivot = rcf
		ringMesh:PivotTo(CFrame.new(ringCenter))
		for _, d in ringMesh:GetDescendants() do
			if d:IsA("MeshPart") then
				d.CanCollide = false
				if d:GetAttribute("Tag") == "Horn" then
					d.Color = Color3.fromRGB(96, 74, 150)
				end
			end
		end
		ringMesh.Parent = ringModel
	end
	ringModel:AddTag("SpinModel")
	ringModel:SetAttribute("SpinSpeed", 0.25)
	local swirl = Kit.part({
		Name = "RiftSwirl",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 27, 27),
		CFrame = CFrame.new(ringCenter) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(255, 110, 210),
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = plaza,
	})
	swirl:AddTag("Spin")
	swirl:SetAttribute("SpinAxis", "X")
	swirl:SetAttribute("SpinSpeed", -0.6)
	swirl:AddTag("RiftSwirl")
	local inner = Kit.part({
		Name = "RiftCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.8, 14, 14),
		CFrame = CFrame.new(ringCenter) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(120, 240, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		CanCollide = false,
		Parent = plaza,
	})
	inner:AddTag("Spin")
	inner:SetAttribute("SpinAxis", "X")
	inner:SetAttribute("SpinSpeed", 1.2)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 130, 220)
	light.Range = 60
	light.Brightness = 2.5
	light.Parent = swirl
	local att = Instance.new("Attachment")
	att.Parent = swirl
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "RiftMotes"
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 120, 220), Color3.fromRGB(120, 240, 255))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(2, 3.5)
	pe.Rate = 18
	pe.Speed = NumberRange.new(4, 9)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = att
	Kit.marker("RiftCenter", CFrame.new(ringCenter), plaza, { "RiftCenter" })
	-- four guardian obelisks
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		local p = G(top + Layout.dir(a) * 22)
		local ob = Decor.riftModel("Obelisk")
		if ob then
			ob:PivotTo(CFrame.new(p) * CFrame.Angles(0, a, 0))
			for _, d in ob:GetDescendants() do
				if d:IsA("MeshPart") and d:GetAttribute("Tag") == "Horn" then
					d.Color = Color3.fromRGB(96, 74, 150)
				end
			end
			ob.Parent = plaza
		end
		Kit.part({
			Transparency = ob and 1 or 0,
			CanCollide = ob == nil,
			Size = Vector3.new(3, 10, 3),
			CFrame = CFrame.new(p + Vector3.new(0, 5, 0)) * CFrame.Angles(0, a, 0),
			Color = Color3.fromRGB(80, 64, 120),
			Material = Enum.Material.Slate,
			Parent = plaza,
		})
		local gem = Kit.part({
			Size = Vector3.new(2, 2, 2),
			CFrame = CFrame.new(p + Vector3.new(0, ob and 12.6 or 12, 0)) * CFrame.Angles(math.pi / 4, a, math.pi / 4),
			Color = Color3.fromRGB(120, 240, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plaza,
		})
		gem:SetAttribute("Bob", true)
	end
	task.wait()

	-- paths from the plaza to every bridge
	local paths = Kit.model("Paths", hub)
	for i = 1, Layout.PLOT_COUNT do
		local a = Layout.plotAngle(i)
		local from = G(top + Layout.dir(a) * (Layout.ROUTE_R + 4))
		local to = G(top + Layout.dir(a) * (Layout.HUB_R - 8))
		local len = (to - from).Magnitude
		Decor.paintPath(from, to, 5, Enum.Material.Ground, rng)
		Decor.steppingStones(paths, from, to, 5, rng)
		local rimCf = CFrame.lookAt(G(top + Layout.dir(a) * (Layout.HUB_R - 9)), G(top + Layout.dir(a) * Layout.HUB_R))
		Decor.gate(paths, rimCf, 10, ({ Color3.fromRGB(255, 110, 190), Color3.fromRGB(110, 200, 255), Color3.fromRGB(255, 200, 70) })[(i - 1) % 3 + 1])
		for k = 1, math.floor(len / 18) do
			local side = (k % 2 == 0) and 1 or -1
			Kit.lamp(paths, G((CFrame.lookAt(from, to) * CFrame.new(side * 6, 0, -k * 18)).Position), Color3.fromRGB(255, 214, 150))
		end
	end

	-- features
	local f = Kit.folder("Features", hub)
	local function faceCenter(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	eggPedestal(f, Layout.hubFeature("MeadowEggs"), Color3.fromRGB(150, 225, 110), Color3.fromRGB(255, 240, 140), "MEADOW EGG", "Meadow", top)
	sellPortal(f, faceCenter(Layout.hubFeature("Sell")), "Meadow")
	zonePortal(f, faceCenter(Layout.hubFeature("CavernsPortal")), "Caverns", Color3.fromRGB(120, 200, 255), Color3.fromRGB(90, 190, 255), "CRYSTAL CAVERNS")
	zonePortal(f, faceCenter(Layout.hubFeature("VoidPortal")), "Void", Color3.fromRGB(220, 140, 255), Color3.fromRGB(170, 80, 255), "VOID SUMMIT")
	-- title board
	local boardPos = G(Layout.hubFeature("Board"))
	Decor.clearGrass(boardPos, 6)
	local board = Kit.model("TitleBoard", f)
	local bcf = faceCenter(boardPos)
	for side = -1, 1, 2 do
		Kit.part({
			Size = Vector3.new(1.4, 14, 1.4),
			CFrame = bcf * CFrame.new(side * 9, 7, 0),
			Color = Color3.fromRGB(110, 76, 52),
			Material = Enum.Material.Wood,
			Parent = board,
		})
	end
	local panel = Kit.part({
		Name = "Panel",
		Size = Vector3.new(19, 9, 0.8),
		CFrame = bcf * CFrame.new(0, 9.5, 0),
		Color = Color3.fromRGB(70, 48, 110),
		Material = Enum.Material.SmoothPlastic,
		Parent = board,
	})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(760, 360)
	sg.LightInfluence = 0
	sg.Parent = panel
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0.42, 0)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Text = "RIFT RUSH"
	title.TextColor3 = Color3.fromRGB(255, 220, 90)
	title.Parent = sg
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromScale(0.05, 0.45)
	sub.Size = UDim2.fromScale(0.9, 0.5)
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextWrapped = true
	sub.Text = "Mine crystals · Sell at portals · Hatch creatures\nGrab Rift Cargo from the ring and run it home!"
	sub.TextColor3 = Color3.new(1, 1, 1)
	sub.Parent = sg

	-- crystal spots: everywhere in the ring except paths, features and the plaza
	local spots = Kit.folder("CrystalSpots", hub)
	local featurePos = {}
	for name in Layout.HUB_FEATURES do
		table.insert(featurePos, Layout.hubFeature(name))
	end
	local function blocked(p: Vector3, pad: number): boolean
		for _, q in featurePos do
			if (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 17 + pad then
				return true
			end
		end
		local rel = p - c
		local ang = math.atan2(rel.Z, rel.X)
		local dist = Vector3.new(rel.X, 0, rel.Z).Magnitude
		for i = 1, Layout.PLOT_COUNT do
			local d = math.abs(((ang - Layout.plotAngle(i) + math.pi) % (math.pi * 2)) - math.pi)
			if math.sin(math.min(d, math.pi / 2)) * dist < 9 + pad and d < math.pi / 2 then
				return true
			end
		end
		return false
	end
	local cryst = ringPositions(top, 52, 98, 38, 10, rng, function(p)
		return blocked(p, 0)
	end)
	for i, p in cryst do
		crystalSpot(spots, p, (i % 5 == 0) and "MeadowBig" or "Meadow")
	end

	-- decoration: trees and blossoms along the rim, flowers and tufts everywhere free
	local deco = Kit.folder("Deco", hub)
	local trees = ringPositions(top, 92, 108, 34, 9, rng, function(p)
		return blocked(p, 2)
	end)
	for i, p in trees do
		Kit.tree(deco, G(p) - Vector3.new(0, 0.5, 0), rng:NextNumber(0.9, 1.35), (i % 4 == 0) and LEAF_BLOSSOM or LEAF_MEADOW, rng)
		if i % 6 == 0 then
			task.wait()
		end
	end
	local patches = ringPositions(top, 40, 104, 46, 7, rng, function(p)
		return blocked(p, -4)
	end)
	for i, p in patches do
		p = G(p)
		if i % 3 == 0 then
			Kit.rock(deco, p, rng:NextNumber(1.2, 2.4), Color3.fromRGB(150, 140, 130), rng)
		else
			Kit.flowers(deco, p, 3, FLOWERS, rng, 7)
		end
	end
	task.wait()
	-- bushes and mushrooms fill the gaps between trees and features
	local berries = { Color3.fromRGB(240, 70, 90), Color3.fromRGB(255, 200, 60), nil :: any }
	for k, p in ringPositions(top, 60, 106, 40, 6, rng, function(q)
		return blocked(q, 0)
	end) do
		p = G(p)
		if k % 4 == 0 then
			Decor.mushroom(deco, p, rng:NextNumber(0.9, 1.6), rng, k % 8 == 0)
			Decor.mushroom(deco, p + Vector3.new(1.4, 0, 0.8), rng:NextNumber(0.6, 0.9), rng)
		else
			Decor.bush(deco, p, rng:NextNumber(0.8, 1.3), rng, berries[k % 3 + 1])
		end
		if k % 10 == 0 then
			task.wait()
		end
	end
	-- fence along the rim with openings for the bridges
	local gaps = {}
	for i = 1, Layout.PLOT_COUNT do
		table.insert(gaps, Layout.plotAngle(i))
	end
	Decor.fenceArc(deco, c + Vector3.new(0, top.Y - c.Y, 0), Layout.HUB_R - 3, gaps, 0.09, G)
	-- waterfalls over the rim, roots and glowing crystals below, drifting motes above
	for _, deg in { 330, 120 } do
		local a = math.rad(deg)
		local edge = G(top + Layout.dir(a) * (Layout.HUB_R - 6))
		Decor.waterfall(deco, edge, Layout.dir(a), 140, 7)
	end
	Decor.underside(deco, c, Layout.HUB_R, rng, Color3.fromRGB(120, 240, 255))
	-- dense painted grass everywhere that is not a path, feature or plaza
	Decor.grassField(deco, top, Layout.ROUTE_R + 8, Layout.HUB_R - 5, 260, rng, function(q)
		return blocked(q, -6)
	end, G)
	Decor.motes(deco, top + Vector3.new(0, 10, 0), Vector3.new(180, 14, 180), Color3.fromRGB(255, 240, 150), 18)
	task.wait()
end

-- Plots -------------------------------------------------------------------------------------

local function buildPlot(world: Instance, i: number)
	local plots = world:FindFirstChild("Plots") or Kit.folder("Plots", world)
	local plot = Kit.folder("Plot" .. i, plots)
	local rng = Random.new(100 + i)
	local center = Layout.plotCenter(i)
	Kit.island(center, Layout.PLOT_R, { top = Enum.Material.Grass, under = Enum.Material.Rock, under2 = Enum.Material.Sandstone, seed = 20 + i, depth = 70, hills = 5 })
	Kit.floaters(center, Layout.PLOT_R, 6, Enum.Material.Rock, 40 + i)
	task.wait()
	local frame = GF(Layout.plotFrame(i))
	-- bridge from the hub rim to the plot rim
	local a = Layout.plotAngle(i)
	local from = G(Layout.HUB + UP + Layout.dir(a) * (Layout.HUB_R - 9))
	local to = G(center + UP - Layout.dir(a) * (Layout.PLOT_R - 5))
	Kit.bridge(plot, from, to, 10, rng)
	-- markers for every functional spot (no grass under stations and display stands)
	for _, off in Layout.PLOT_SPOTS do
		Decor.clearGrass(G((frame * CFrame.new(off)).Position), 5)
	end
	for d = 1, 6 do
		Decor.clearGrass(G((frame * CFrame.new(Layout.displaySpot(d))).Position), 2)
	end
	for spot, off in Layout.PLOT_SPOTS do
		Kit.marker("Spot_" .. spot, GF(frame * CFrame.new(off)), plot, { "PlotSpot" }, { Plot = i, Spot = spot })
	end
	for d = 1, 6 do
		Kit.marker("Spot_Display" .. d, GF(frame * CFrame.new(Layout.displaySpot(d))), plot, { "PlotSpot" }, { Plot = i, Spot = "Display" .. d })
	end
	-- spawn plaza
	Decor.spawnPlaza(plot, GF(frame * CFrame.new(Layout.PLOT_SPOTS.Spawn)), i)
	-- dirt paths connecting the stations
	local paths = Kit.model("Paths", plot)
	local function path(p1: Vector3, p2: Vector3, w: number)
		local w1 = G((frame * CFrame.new(p1)).Position)
		local w2 = G((frame * CFrame.new(p2)).Position)
		Decor.paintPath(w1, w2, w, Enum.Material.Ground, rng)
		Decor.steppingStones(paths, w1, w2, 6, rng)
	end
	path(Vector3.new(0, 0, -46), Vector3.new(0, 0, 2), 4)
	path(Vector3.new(-20, 0, -8), Vector3.new(20, 0, -8), 3)
	path(Vector3.new(0, 0, 14), Vector3.new(0, 0, 30), 3)
	-- delivery pad (drop zone for rift cargo)
	local pad = Kit.part({
		Name = "DeliveryPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, 12, 12),
		CFrame = GF(frame * CFrame.new(Layout.PLOT_SPOTS.Delivery)) * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(255, 130, 210),
		Material = Enum.Material.Neon,
		Transparency = 0.15,
		Parent = plot,
	})
	pad:SetAttribute("Plot", i)
	Kit.part({
		Name = "PadRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 14, 14),
		CFrame = GF(frame * CFrame.new(Layout.PLOT_SPOTS.Delivery)) * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(235, 225, 205),
		Material = Enum.Material.Limestone,
		Parent = plot,
	})
	-- sell portal on every plot
	sellPortal(plot, frame * CFrame.new(Layout.PLOT_SPOTS.Sell) * CFrame.Angles(0, math.rad(90), 0), "Meadow")
	-- decoration: fence of trees and flowers around the rim
	local deco = Kit.folder("Deco", plot)
	local trees = ringPositions(center + UP, 38, 45, 12, 9, rng, function(p)
		local loc = frame:PointToObjectSpace(p)
		return loc.Z < -28 and math.abs(loc.X) < 12 -- keep the bridge entrance free
	end)
	for k, p in trees do
		Kit.tree(deco, G(p) - Vector3.new(0, 0.5, 0), rng:NextNumber(0.85, 1.2), (k % 3 == 0) and LEAF_BLOSSOM or LEAF_MEADOW, rng)
	end
	for k = 1, 10 do
		local p = (frame * CFrame.new(rng:NextNumber(-40, 40), 0, rng:NextNumber(-40, 40))).Position
		local loc = frame:PointToObjectSpace(p)
		if Vector3.new(loc.X, 0, loc.Z).Magnitude < 40 and math.abs(loc.X) > 5 then
			p = G(p)
			Kit.flowers(deco, p, 2.5, FLOWERS, rng, 6)
		end
	end
	-- fence, gate, waterfall, underside
	local plotTop = frame.Position
	local towardHub = math.atan2(-frame.LookVector.Z, -frame.LookVector.X) + math.pi
	Decor.fenceArc(deco, plotTop, Layout.PLOT_R - 3, { towardHub }, 0.2, G)
	Decor.gate(deco, GF(frame * CFrame.new(0, 0, -(Layout.PLOT_R - 6))), 10, Color3.fromRGB(255, 120, 200))
	local back = -frame.LookVector
	local side = frame.RightVector
	Decor.waterfall(deco, G(plotTop + back * (Layout.PLOT_R - 7) + side * 14), (back + side * 0.3).Unit, 90, 5)
	Decor.underside(deco, center, Layout.PLOT_R, rng, Color3.fromRGB(255, 140, 220))
	Decor.grassField(deco, plotTop, 6, Layout.PLOT_R - 4, 60, rng, function(q)
		local loc = frame:PointToObjectSpace(q)
		if math.abs(loc.X) < 5 then
			return true -- main path
		end
		for _, off in Layout.PLOT_SPOTS do
			if (Vector3.new(loc.X, 0, loc.Z) - off).Magnitude < 10 then
				return true
			end
		end
		return math.abs(loc.Z - 37) < 6 and math.abs(loc.X) < 30 -- display stands
	end, G)
	for k = 1, 8 do
		local p = (frame * CFrame.new(rng:NextNumber(-36, 36), 0, rng:NextNumber(-36, 36))).Position
		local loc = frame:PointToObjectSpace(p)
		if Vector3.new(loc.X, 0, loc.Z).Magnitude < 40 and math.abs(loc.X) > 8 and Vector3.new(loc.X, 0, loc.Z).Magnitude > 30 then
			Decor.bush(deco, G(p), rng:NextNumber(0.8, 1.2), rng, k % 2 == 0 and Color3.fromRGB(240, 70, 90) or nil)
		end
	end
	-- three small crystal spots per plot (shared like all crystals)
	local spots = Kit.folder("CrystalSpots", plot)
	for _, off in { Vector3.new(-36, 0, -6), Vector3.new(36, 0, -6), Vector3.new(0, 0, 44) } do
		crystalSpot(spots, (frame * CFrame.new(off)).Position, "Meadow")
	end
	task.wait()
end

-- Crystal Caverns ---------------------------------------------------------------------------

local function buildCaverns(world: Instance)
	local z = Kit.folder("Caverns", world)
	local c = Layout.CAVERNS
	local top = c + UP
	local rng = Random.new(300)
	Kit.island(c, Layout.CAVERNS_R, { top = Enum.Material.Slate, under = Enum.Material.Limestone, under2 = Enum.Material.Basalt, seed = 301, depth = 130, hills = 14, hillMat = Enum.Material.Rock })
	Kit.floaters(c, Layout.CAVERNS_R, 18, Enum.Material.Limestone, 302)
	task.wait()
	top = G(top)
	-- rock arches that make the island read as a cave system
	for i = 1, 5 do
		local a = math.rad(i * 72 + 20)
		local p1 = top + Layout.dir(a) * 50
		local p2 = top + Layout.dir(a + 0.42) * 50
		for _, p in { p1, p2 } do
			for k = 0, 5 do
				terrain:FillBall(p + Vector3.new(rng:NextNumber(-1, 1), k * 5, rng:NextNumber(-1, 1)), 5 - k * 0.3, Enum.Material.Rock)
			end
		end
		local mid = (p1 + p2) / 2 + Vector3.new(0, 30, 0)
		for k = 0, 6 do
			local t = k / 6
			local p = p1:Lerp(p2, t) + Vector3.new(0, 26 + math.sin(t * math.pi) * 6, 0)
			terrain:FillBall(p, 5.5, Enum.Material.Rock)
		end
		-- stalactites under the arch
		for k = 1, 4 do
			local t = k / 5
			local p = p1:Lerp(p2, t) + Vector3.new(0, 20, 0)
			Kit.part({
				Size = Vector3.new(1.6, 6, 1.6),
				CFrame = CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi),
				Color = Color3.fromRGB(120, 200, 255),
				Material = Enum.Material.Glass,
				Transparency = 0.2,
				CanCollide = false,
				Parent = z,
			})
		end
		local _ = mid
	end
	task.wait()
	-- glowing crystal clusters as decoration (not mineable) for the cave mood
	local deco = Kit.folder("Deco", z)
	local decoPos = ringPositions(top, 60, 90, 26, 8, rng, function()
		return false
	end)
	local hues = { Color3.fromRGB(110, 200, 255), Color3.fromRGB(190, 130, 255), Color3.fromRGB(140, 255, 230) }
	task.wait()
	for k, p in decoPos do
		p = G(p)
		local col = hues[(k % #hues) + 1]
		for s = 1, rng:NextInteger(2, 4) do
			local h = rng:NextNumber(3, 8)
			Kit.part({
				Name = "DecoCrystal",
				Size = Vector3.new(h * 0.3, h, h * 0.3),
				CFrame = CFrame.new(p + Vector3.new(rng:NextNumber(-2, 2), h * 0.4, rng:NextNumber(-2, 2)))
					* CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), rng:NextNumber(-0.5, 0.5)),
				Color = col,
				Material = Enum.Material.Glass,
				Transparency = 0.15,
				Parent = deco,
			})
		end
		if k % 3 == 0 then
			local lp = Kit.part({ Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(p + Vector3.new(0, 3, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = deco })
			local l = Instance.new("PointLight")
			l.Color = col
			l.Range = 18
			l.Brightness = 1.4
			l.Parent = lp
		end
	end
	for k = 1, 16 do
		local p = top + Layout.dir(rng:NextNumber(0, 6.28)) * rng:NextNumber(70, 90)
		Kit.pine(deco, G(p) - Vector3.new(0, 0.5, 0), rng:NextNumber(1, 1.6), Color3.fromRGB(70, 120, 140), rng)
	end
	task.wait()
	local feats = Layout.ZONE_FEATURES.Caverns
	local function faceIn(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	sellPortal(z, faceIn(feats.Sell), "Caverns")
	eggPedestal(z, feats.Eggs, Color3.fromRGB(110, 190, 255), Color3.fromRGB(210, 150, 255), "CRYSTAL EGG", "Crystal")
	zonePortal(z, faceIn(feats.Portal), "Meadow", Color3.fromRGB(110, 160, 90), Color3.fromRGB(140, 255, 140), "BACK TO HUB")
	local spots = Kit.folder("CrystalSpots", z)
	local blockers = { feats.Sell, feats.Eggs, feats.Portal, Layout.ZONE_SPAWN.Caverns }
	local cryst = ringPositions(top, 8, 62, 32, 10, rng, function(p)
		for _, q in blockers do
			if (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 16 then
				return true
			end
		end
		return false
	end)
	for i, p in cryst do
		crystalSpot(spots, p, (i % 4 == 0) and "CavernBig" or "Cavern")
	end
end

-- Void Summit -------------------------------------------------------------------------------

local function buildVoid(world: Instance)
	local z = Kit.folder("Void", world)
	local c = Layout.VOID
	local top = c + UP
	local rng = Random.new(500)
	Kit.island(c, Layout.VOID_R, { top = Enum.Material.Basalt, under = Enum.Material.Asphalt, under2 = Enum.Material.Salt, seed = 501, depth = 110, hills = 8, hillMat = Enum.Material.Basalt })
	Kit.floaters(c, Layout.VOID_R + 40, 22, Enum.Material.Asphalt, 502)
	task.wait()
	top = G(top)
	local spots = Kit.folder("CrystalSpots", z)
	local deco = Kit.folder("Deco", z)
	-- three satellite platforms linked by glowing bridges
	for k = 0, 2 do
		local a = math.rad(-90 + k * 120 + 180)
		local sc = c + Layout.dir(a) * 118 + Vector3.new(0, 6 * k, 0)
		Kit.island(sc, 30, { top = Enum.Material.Basalt, under = Enum.Material.Asphalt, seed = 510 + k, depth = 50 })
		task.wait()
		local from = G(top + Layout.dir(a) * (Layout.VOID_R - 8))
		local to = G(sc + UP - Layout.dir(a) * 24)
		local len = (to - from).Magnitude
		local cf = CFrame.lookAt(from, to)
		Kit.part({ Name = "VoidBridge", Size = Vector3.new(9, 1, len), CFrame = cf * CFrame.new(0, -0.5, -len / 2), Color = Color3.fromRGB(40, 30, 60), Material = Enum.Material.Slate, Parent = z })
		for side = -1, 1, 2 do
			Kit.part({ Size = Vector3.new(0.4, 0.4, len), CFrame = cf * CFrame.new(side * 4.4, 0.2, -len / 2), Color = Color3.fromRGB(200, 90, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = z })
			Kit.part({ Name = "Guard", Size = Vector3.new(0.5, 6, len), CFrame = cf * CFrame.new(side * 4.9, 2.5, -len / 2), Transparency = 1, CanQuery = false, Parent = z })
		end
		local sTop = G(sc + UP)
		for j, p in ringPositions(sTop, 4, 20, 6, 9, rng, function()
			return false
		end) do
			crystalSpot(spots, p, (j % 3 == 0) and "VoidBig" or "Void")
		end
		task.wait()
	end
	-- obelisks with neon runes
	for k = 1, 10 do
		local a = math.rad(k * 36 + 10)
		local p = G(top + Layout.dir(a) * rng:NextNumber(55, 66))
		local h = rng:NextNumber(10, 18)
		Kit.part({ Size = Vector3.new(3, h, 3), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, a, rng:NextNumber(-0.06, 0.06)), Color = Color3.fromRGB(30, 22, 46), Material = Enum.Material.Slate, Parent = deco })
		Kit.part({ Size = Vector3.new(3.1, 0.5, 3.1), CFrame = CFrame.new(p + Vector3.new(0, h * 0.7, 0)) * CFrame.Angles(0, a, 0), Color = Color3.fromRGB(200, 90, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = deco })
		local orb = Kit.part({ Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = CFrame.new(p + Vector3.new(0, h + 2.5, 0)), Color = Color3.fromRGB(230, 150, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = deco })
		orb:SetAttribute("Bob", true)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(200, 90, 255)
		l.Range = 20
		l.Brightness = 1.6
		l.Parent = orb
	end
	local feats = Layout.ZONE_FEATURES.Void
	local function faceIn(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	sellPortal(z, faceIn(feats.Sell), "Void")
	eggPedestal(z, feats.Eggs, Color3.fromRGB(70, 40, 120), Color3.fromRGB(200, 90, 255), "VOID EGG", "Void")
	zonePortal(z, faceIn(feats.Portal), "Meadow", Color3.fromRGB(110, 160, 90), Color3.fromRGB(140, 255, 140), "BACK TO HUB")
	local blockers = { feats.Sell, feats.Eggs, feats.Portal, Layout.ZONE_SPAWN.Void }
	for i, p in ringPositions(top, 6, 50, 18, 10, rng, function(p)
		for _, q in blockers do
			if (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 15 then
				return true
			end
		end
		return false
	end) do
		crystalSpot(spots, p, (i % 4 == 0) and "VoidBig" or "Void")
	end
end

return function(): Instance
	local old = workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end
	terrain:Clear()
	setupLighting()
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace
	Decor.cloudSea(world, Vector3.new(0, 0, 0), 1500, -10, 150, 9)
	buildHub(world)
	for i = 1, Layout.PLOT_COUNT do
		buildPlot(world, i)
	end
	buildCaverns(world)
	buildVoid(world)
	return world
end
