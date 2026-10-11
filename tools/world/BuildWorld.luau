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
	local eggMesh = Decor.riftModel("EggMesh")
	if eggMesh then
		eggMesh:ScaleTo(2.1)
		eggMesh:PivotTo(CFrame.new(pos + Vector3.new(0, 2.7, 0)))
		for _, d in eggMesh:GetDescendants() do
			if d:IsA("MeshPart") then
				d.CanCollide = false
				if d:GetAttribute("Tag") == "Accent" then
					d.Color = eggColor
					d.Material = Enum.Material.SmoothPlastic
				elseif d:GetAttribute("Tag") == "Crystal" then
					d.Color = accent
				end
				d:SetAttribute("Bob", true)
			end
		end
		eggMesh.Parent = m
		egg.Transparency = 1
	end
	for i = -1, 1 do
		Kit.part({
			Name = "Band",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 4.7 - math.abs(i) * 1.0, 4.7 - math.abs(i) * 1.0),
			CFrame = CFrame.new(pos + Vector3.new(0, 5.6 + i * 1.25, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = accent,
			Material = Enum.Material.Neon,
			Transparency = eggMesh and 1 or 0,
			CanCollide = false,
			Parent = m,
		})
	end
	local light = Instance.new("PointLight")
	light.Color = accent
	light.Range = 16
	light.Brightness = 1.5
	light.Parent = egg
	-- shrine: four crystal spires around the pedestal and a slowly spinning rune halo
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local cm = Decor.riftModel("CrystalSmall")
		if cm then
			cm:PivotTo(CFrame.new(pos + Vector3.new(math.cos(a) * 6.5, 0, math.sin(a) * 6.5)) * CFrame.Angles(0, -a, 0))
			cm:ScaleTo(1.1)
			for _, d in cm:GetDescendants() do
				if d:IsA("MeshPart") then
					local t = d:GetAttribute("Tag")
					if t == "Crystal" then
						d.Color = accent
						d.Material = Enum.Material.Glass
					elseif t == "Core" then
						d.Color = eggColor
						d.Material = Enum.Material.Neon
					end
				end
			end
			cm.Parent = m
		end
	end
	local halo = Kit.part({ Name = "Halo", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 8.6, 8.6), CFrame = CFrame.new(pos + Vector3.new(0, 9.6, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = accent, Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false, CanQuery = false, Parent = m })
	halo:AddTag("Spin")
	halo:SetAttribute("SpinAxis", "X")
	halo:SetAttribute("SpinSpeed", 0.6)
	local att = Instance.new("Attachment")
	att.Parent = egg
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(accent, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Rate = 10
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = att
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

local function zonePortal(parent: Instance, cf: CFrame, target: string, ring: Color3, swirl: Color3, title: string, from: string?)
	cf = GF(cf)
	local sub = nil
	for _, z in require(game:GetService("ReplicatedStorage").Shared.Config.Economy).Zones do
		if z.id == target and z.cost > 0 then
			sub = `Level {z.level}  ·  {z.cost} coins`
		end
	end
	local m = Decor.riftGate(parent, cf, 7, swirl, ring:Lerp(Color3.new(1, 1, 1), 0.4), ring:Lerp(Color3.fromRGB(70, 60, 80), 0.5), title, sub, (target ~= "Meadow" and target ~= "Mines") and target or nil)
	m.Name = target .. "Portal"
	Kit.marker("ZonePortal", cf * CFrame.new(0, 4, 0), m, { "ZonePortal" }, { Target = target, From = from })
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

-- Global leaderboard sign (rows filled by LeaderboardService). The panel faces cf.LookVector.
-- `prefix` goes in front of every score ("Floor 12").
local function leaderboard(parent: Instance, cf: CFrame, title: string, stat: string, color: Color3, prefix: string?): Model
	Decor.clearGrass(cf.Position, 6)
	local m = Kit.model("Leaderboard_" .. stat, parent)
	m:SetAttribute("Stat", stat)
	m:SetAttribute("Prefix", prefix)
	m:AddTag("Leaderboard")
	local mesh = Decor.riftModel("Signboard")
	if mesh then
		mesh:ScaleTo(0.82)
		mesh:PivotTo(cf * CFrame.Angles(0, math.pi, 0))
		for _, d in mesh:GetDescendants() do
			if d:IsA("MeshPart") and d:GetAttribute("Tag") == "Accent" then
				d.Color = Color3.fromRGB(56, 38, 100)
			end
		end
		mesh.Parent = m
	end
	local panel = Kit.part({ Name = "Panel", Size = Vector3.new(13, 6.3, 0.2), CFrame = cf * CFrame.new(0, 7.75, -0.65), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	local sgl = Instance.new("SurfaceGui")
	sgl.Face = Enum.NormalId.Front
	sgl.CanvasSize = Vector2.new(470, 228)
	sgl.LightInfluence = 0
	sgl.MaxDistance = 160
	sgl.Parent = panel
	local head = Instance.new("TextLabel")
	head.BackgroundTransparency = 1
	head.Size = UDim2.new(1, 0, 0, 38)
	head.Font = Enum.Font.FredokaOne
	head.TextScaled = true
	head.Text = title
	head.TextColor3 = color
	head.Parent = sgl
	local hs = Instance.new("UIStroke")
	hs.Thickness = 3
	hs.Color = Color3.fromRGB(30, 20, 60)
	hs.Parent = head
	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.new(1, -20, 1, -50)
	rows.Position = UDim2.fromOffset(10, 44)
	rows.Parent = sgl
	local ll = Instance.new("UIListLayout")
	ll.Padding = UDim.new(0, 4)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Parent = rows
	return m
end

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
		-- gyroscope: two smaller rings nested inside, spinning on other axes
		for k, spec in { { 0.74, "X", 0.35, Color3.fromRGB(70, 140, 220) }, { 0.52, "Y", -0.5, Color3.fromRGB(230, 110, 210) } } do
			local inner = Decor.riftModel("RiftRing")
			if inner then
				local gm = Kit.model("Gyro" .. k, plaza)
				local icf = inner:GetBoundingBox()
				inner.WorldPivot = icf
				inner:ScaleTo(spec[1])
				inner:PivotTo(CFrame.new(ringCenter) * CFrame.Angles(0, k * 0.9, 0))
				for _, d in inner:GetDescendants() do
					if d:IsA("MeshPart") then
						d.CanCollide = false
						if d:GetAttribute("Tag") == "Horn" then
							d.Color = spec[4]
						end
					end
				end
				inner.Parent = gm
				local pv = Kit.part({ Name = "Pivot", Size = Vector3.one, CFrame = CFrame.new(ringCenter) * CFrame.Angles(0, k * 0.9, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = gm })
				gm.PrimaryPart = pv
				gm:AddTag("SpinModel")
				gm:SetAttribute("SpinSpeed", spec[3])
				gm:SetAttribute("SpinAxis", spec[2])
			end
		end
		-- orbiting crystal shards around the portal
		local orbit = Kit.model("ShardOrbit", plaza)
		local op = Kit.part({ Name = "Pivot", Size = Vector3.one, CFrame = CFrame.new(ringCenter), Transparency = 1, CanCollide = false, CanQuery = false, Parent = orbit })
		orbit.PrimaryPart = op
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			local shard = Decor.riftModel("Gem")
			if shard then
				local gp = shard:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
				gp.Parent = orbit
				shard:Destroy()
				gp.Size *= 1.4 + (k % 3) * 0.4
				gp.CFrame = CFrame.new(ringCenter + Vector3.new(math.cos(a) * 24, math.sin(k * 1.7) * 6, math.sin(a) * 24)) * CFrame.Angles(k, k * 2, 0)
				gp.Color = (k % 2 == 0) and Color3.fromRGB(120, 240, 255) or Color3.fromRGB(255, 140, 230)
				gp.Material = Enum.Material.Glass
				gp.CanCollide = false
			end
		end
		orbit:AddTag("SpinModel")
		orbit:SetAttribute("SpinSpeed", 0.15)
		orbit:SetAttribute("SpinAxis", "Y")
		-- spiral beam vortex inside the ring (same language as the zone gates)
		local vortex = Kit.part({ Name = "Vortex", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(ringCenter), Transparency = 1, CanCollide = false, CanQuery = false, Parent = plaza })
		vortex:AddTag("Spin")
		vortex:SetAttribute("SpinAxis", "Z")
		vortex:SetAttribute("SpinSpeed", -0.9)
		local core = Instance.new("Attachment")
		core.Parent = vortex
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local rim = Instance.new("Attachment")
			rim.Position = Vector3.new(math.cos(a) * 13, math.sin(a) * 13, 0)
			rim.Parent = vortex
			local b = Instance.new("Beam")
			b.Attachment0 = rim
			b.Attachment1 = core
			b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = 4
			b.TextureSpeed = 1.6
			b.Width0 = 5
			b.Width1 = 0.3
			b.CurveSize0 = 8
			b.CurveSize1 = -3
			b.Segments = 18
			b.Color = ColorSequence.new(Color3.fromRGB(255, 150, 230), Color3.fromRGB(150, 240, 255))
			b.LightEmission = 0.6
			b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0.1) })
			b.FaceCamera = false
			b.Parent = vortex
		end
		-- energy beams from the four obelisk gems into the portal
		for i = 0, 3 do
			local a = math.rad(45 + i * 90)
			local gpos = G(top + Layout.dir(a) * 22) + Vector3.new(0, 13.4, 0)
			local ga = Kit.part({ Name = "BeamFrom", Size = Vector3.one, CFrame = CFrame.new(gpos), Transparency = 1, CanCollide = false, CanQuery = false, Parent = plaza })
			local a0 = Instance.new("Attachment")
			a0.Parent = ga
			local a1 = Instance.new("Attachment")
			a1.WorldPosition = ringCenter
			a1.Parent = ga
			local b = Instance.new("Beam")
			b.Attachment0 = a0
			b.Attachment1 = a1
			b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = 3
			b.TextureSpeed = 2.5
			b.Width0 = 0.8
			b.Width1 = 2.2
			b.CurveSize0 = 6
			b.Segments = 16
			b.Color = ColorSequence.new(Color3.fromRGB(120, 240, 255), Color3.fromRGB(255, 140, 230))
			b.LightEmission = 0.8
			b.Transparency = NumberSequence.new(0.3)
			b.FaceCamera = true
			b.Parent = ga
		end
		-- glowing rune circles on the plaza floor
		for k, r in { 10.5, 16, 27 } do
			local n = 36
			for i = 0, n - 1 do
				if i % 6 ~= 5 then
					local a = i / n * math.pi * 2
					local pr = G(top + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
					Kit.part({ Name = "Rune", Size = Vector3.new(0.5, 0.12, r * 2 * math.pi / n * 0.8), CFrame = CFrame.new(pr + Vector3.new(0, 0.32, 0)) * CFrame.Angles(0, -a, 0), Color = (k % 2 == 1) and Color3.fromRGB(255, 140, 230) or Color3.fromRGB(120, 230, 255), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false, CanQuery = false, CastShadow = false, Parent = plaza })
				end
			end
		end
	end
	ringModel:AddTag("SpinModel")
	ringModel:SetAttribute("SpinSpeed", 0.25)
	local swirl = Kit.part({
		Name = "RiftSwirl",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 27, 27),
		CFrame = CFrame.new(ringCenter) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(255, 130, 220),
		Material = Enum.Material.Glass,
		Transparency = 0.6,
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
		Color = Color3.fromRGB(200, 250, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		Parent = plaza,
	})
	inner:AddTag("Spin")
	inner:SetAttribute("SpinAxis", "X")
	inner:SetAttribute("SpinSpeed", 1.2)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 230)
	light.Range = 40
	light.Brightness = 1.4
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
		local gemMesh = Decor.riftModel("Gem")
		if gemMesh then
			local gm = gemMesh:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
			gm.Parent = plaza
			gemMesh:Destroy()
			gm.Size *= 1.1
			gm.CFrame = CFrame.new(p + Vector3.new(0, 13.4, 0))
			gm.Color = Color3.fromRGB(120, 240, 255)
			gm.Material = Enum.Material.Glass
			gm.CanCollide = false
			gm:SetAttribute("Bob", true)
		end
		local gem = Kit.part({
			Transparency = gemMesh and 1 or 0,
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
	zonePortal(f, faceCenter(Layout.hubFeature("MinesPortal")), "Mines", Color3.fromRGB(255, 210, 120), Color3.fromRGB(120, 255, 190), "CRYSTAL MINES", "Hub")
	zonePortal(f, faceCenter(Layout.hubFeature("VoidPortal")), "Void", Color3.fromRGB(220, 140, 255), Color3.fromRGB(170, 80, 255), "VOID SUMMIT")
	-- leaderboards left and right of the title board (rows filled by LeaderboardService)
	for _, lb in { { deg = 256, title = "TOP MINERS", stat = "mined", color = Color3.fromRGB(90, 200, 255) }, { deg = 284, title = "TOP SELLERS", stat = "coinsSold", color = Color3.fromRGB(255, 200, 70) } } do
		local p = G(Layout.HUB + Layout.dir(math.rad(lb.deg)) * 74 + Vector3.new(0, Layout.SURFACE, 0))
		leaderboard(f, faceCenter(p), lb.title, lb.stat, lb.color, nil)
	end
	-- title board
	local boardPos = G(Layout.hubFeature("Board"))
	Decor.clearGrass(boardPos, 6)
	local board = Kit.model("TitleBoard", f)
	local bcf = faceCenter(boardPos)
	local boardMesh = Decor.riftModel("Signboard")
	if boardMesh then
		boardMesh:PivotTo(bcf * CFrame.Angles(0, math.pi, 0))
		boardMesh.Parent = board
		local panelPart: BasePart? = nil
		for _, d in boardMesh:GetDescendants() do
			if d:IsA("MeshPart") and d:GetAttribute("Tag") == "Accent" then
				panelPart = d
				d.Color = Color3.fromRGB(70, 48, 120)
			end
		end
		local anchor = Kit.part({ Name = "Panel", Size = Vector3.new(16, 7.6, 0.2), CFrame = bcf * CFrame.new(0, 9.4, -0.75), Transparency = 1, CanCollide = false, CanQuery = false, Parent = board })
		local sg2 = Instance.new("SurfaceGui")
		sg2.Face = Enum.NormalId.Front
		sg2.CanvasSize = Vector2.new(760, 360)
		sg2.LightInfluence = 0
		sg2.Parent = anchor
		local logo = Instance.new("ImageLabel")
		logo.BackgroundTransparency = 1
		logo.Size = UDim2.fromScale(0.5, 0.62)
		logo.Position = UDim2.fromScale(0.25, 0.02)
		logo.ScaleType = Enum.ScaleType.Fit
		logo.Image = require(ReplicatedStorage.Shared.Config.Icons).logo
		logo.Parent = sg2
		local tip = Instance.new("TextLabel")
		tip.BackgroundTransparency = 1
		tip.Position = UDim2.fromScale(0.05, 0.64)
		tip.Size = UDim2.fromScale(0.9, 0.32)
		tip.Font = Enum.Font.FredokaOne
		tip.TextScaled = true
		tip.TextWrapped = true
		tip.Text = "Mine crystals  ·  Sell at portals  ·  Hatch creatures\nGrab Rift Cargo from the ring and run it home!"
		tip.TextColor3 = Color3.new(1, 1, 1)
		tip.Parent = sg2
		local _ = panelPart
	end
	for side = -1, 1, 2 do
		Kit.part({
			Transparency = boardMesh and 1 or 0,
			CanCollide = boardMesh == nil,
			Size = Vector3.new(1.4, 14, 1.4),
			CFrame = bcf * CFrame.new(side * 9, 7, 0),
			Color = Color3.fromRGB(110, 76, 52),
			Material = Enum.Material.Wood,
			Parent = board,
		})
	end
	local panel = Kit.part({
		Name = "PanelOld",
		Transparency = boardMesh and 1 or 0,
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
	sg.Enabled = boardMesh == nil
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
	-- the hub stays a plaza: all Meadow crystals live in the Crystal Mines now
	local _ = cryst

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
	for _, deg in { 105, 255 } do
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
	local _ = spots
	task.wait()
end

-- Crystal Mines (Meadow mining area) ------------------------------------------------------------

local function mineEntrance(parent: Instance, cf: CFrame, title: string)
	local m = Kit.model("MineEntrance", parent)
	local wood = Color3.fromRGB(122, 84, 56)
	-- dark tunnel mouth
	Kit.part({ Name = "Dark", Size = Vector3.new(9, 9, 1), CFrame = cf * CFrame.new(0, 4.5, 1.2), Color = Color3.fromRGB(18, 14, 22), Material = Enum.Material.SmoothPlastic, Parent = m })
	for side = -1, 1, 2 do
		Kit.part({ Name = "Beam", Size = Vector3.new(1.2, 10, 1.2), CFrame = cf * CFrame.new(side * 5, 5, 0) * CFrame.Angles(0, 0, side * 0.04), Color = wood, Material = Enum.Material.Wood, Parent = m })
	end
	Kit.part({ Name = "Lintel", Size = Vector3.new(12, 1.4, 1.6), CFrame = cf * CFrame.new(0, 10.2, 0), Color = wood:Lerp(Color3.new(0, 0, 0), 0.15), Material = Enum.Material.Wood, Parent = m })
	local sign = Kit.part({ Name = "Sign", Size = Vector3.new(8, 1.8, 0.3), CFrame = cf * CFrame.new(0, 11.8, -0.5) * CFrame.Angles(0, 0, 0.04), Color = Color3.fromRGB(170, 120, 72), Material = Enum.Material.WoodPlanks, Parent = m })
	-- painted on the front face (a billboard would clip into the plank)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.6
	sg.MaxDistance = 140
	sg.Parent = sign
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -16, 1, -8)
	t.Position = UDim2.fromOffset(8, 4)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = string.upper(title)
	t.TextColor3 = Color3.fromRGB(255, 226, 150)
	t.Parent = sg
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = Color3.fromRGB(60, 34, 20)
	st.Parent = t
	for side = -1, 1, 2 do
		local lantern = Kit.part({ Name = "Lantern", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = cf * CFrame.new(side * 5, 8, -1), Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, Transparency = 0.2, CanCollide = false, Parent = m })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 190, 120)
		l.Range = 14
		l.Brightness = 1
		l.Parent = lantern
	end
	return m
end

local function rails(parent: Instance, from: Vector3, to: Vector3, rng: Random)
	local m = Kit.model("Rails", parent)
	local len = (to - from).Magnitude
	local cf = CFrame.lookAt(from, to)
	for side = -1, 1, 2 do
		Kit.part({ Name = "Rail", Size = Vector3.new(0.35, 0.35, len), CFrame = cf * CFrame.new(side * 1.4, 0.4, -len / 2), Color = Color3.fromRGB(110, 104, 112), Material = Enum.Material.Metal, Parent = m })
	end
	for i = 0, math.floor(len / 2.2) do
		Kit.part({ Name = "Sleeper", Size = Vector3.new(4, 0.3, 0.8), CFrame = cf * CFrame.new(0, 0.15, -i * 2.2) * CFrame.Angles(0, rng:NextNumber(-0.05, 0.05), 0), Color = Color3.fromRGB(110, 76, 50), Material = Enum.Material.Wood, Parent = m })
	end
	return m
end

local function mineCart(parent: Instance, cf: CFrame, gem: Color3)
	local m = Kit.model("MineCart", parent)
	local body = Color3.fromRGB(96, 84, 92)
	Kit.part({ Name = "Body", Size = Vector3.new(3.4, 1.8, 4.6), CFrame = cf * CFrame.new(0, 1.6, 0), Color = body, Material = Enum.Material.Metal, Parent = m })
	Kit.part({ Name = "Rim", Size = Vector3.new(3.7, 0.3, 4.9), CFrame = cf * CFrame.new(0, 2.55, 0), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood, Parent = m })
	for x = -1, 1, 2 do
		for z = -1, 1, 2 do
			Kit.part({ Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 1.2, 1.2), CFrame = cf * CFrame.new(x * 1.8, 0.6, z * 1.5), Color = Color3.fromRGB(50, 46, 54), Material = Enum.Material.Metal, Parent = m })
		end
	end
	for i = 1, 6 do
		Kit.part({ Name = "Load", Size = Vector3.new(0.7, 1.1, 0.7), CFrame = cf * CFrame.new((i % 3 - 1) * 0.9, 2.7, (i // 3 - 0.5) * 1.6) * CFrame.Angles(i, i * 2, 0.4), Color = gem, Material = Enum.Material.Glass, CanCollide = false, Parent = m })
	end
	return m
end

-- Rift Dive: a big violet gate in the quarry with a rune pad in front of it. Players standing on the
-- pad start the dive countdown (DiveService); the pad glows brighter while counting down (client).
local function diveGate(parent: Instance)
	local m = Kit.model("DiveGate", parent)
	local pad = G(Layout.DIVE_GATE)
	local Dive = require(game:GetService("ReplicatedStorage").Shared.Config.Dive)
	local R = Dive.LOBBY_RADIUS
	Decor.clearGrass(pad, R + 8, Enum.Material.Ground)
	local face = CFrame.lookAt(pad, pad - Vector3.new(1, 0, 0)) -- the pad faces the arrival (west)
	-- gate behind the pad
	local gate = Decor.riftGate(m, GF(face * CFrame.new(0, 0, R + 5)), 8, Color3.fromRGB(190, 90, 255), Color3.fromRGB(255, 170, 240), Color3.fromRGB(70, 56, 92), "RIFT DIVE", "Stand on the pad · loot it or lose it", nil)
	gate.Name = "Gate"
	-- rune pad: stone disc, glowing rim, inner rune ring
	Kit.part({ Name = "Pad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, R * 2, R * 2), CFrame = CFrame.new(pad + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(78, 66, 102), Material = Enum.Material.Slate, Parent = m })
	Kit.part({ Name = "PadRim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, R * 2 + 1.2, R * 2 + 1.2), CFrame = CFrame.new(pad + Vector3.new(0, 0.62, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(200, 110, 255), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false, Parent = m })
	Kit.part({ Name = "PadInner", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.22, R * 2 - 1.2, R * 2 - 1.2), CFrame = CFrame.new(pad + Vector3.new(0, 0.64, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(96, 82, 126), Material = Enum.Material.Slate, CanCollide = false, Parent = m })
	Kit.part({ Name = "PadRune", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.24, R * 1.1, R * 1.1), CFrame = CFrame.new(pad + Vector3.new(0, 0.66, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(255, 150, 230), Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false, Parent = m })
	Kit.part({ Name = "PadCore", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.26, R * 0.9, R * 0.9), CFrame = CFrame.new(pad + Vector3.new(0, 0.68, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(60, 40, 90), Material = Enum.Material.Slate, CanCollide = false, Parent = m })
	-- standing stones around the pad (gaps at the front and the gate)
	for k = 1, 8 do
		local a = math.rad(k * 45 + 22.5)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		if dir.X < -0.6 or dir.X > 0.6 then
			continue
		end
		local p = G(pad + dir * (R + 2.5))
		Kit.part({ Name = "Stone", Size = Vector3.new(1.6, 4.5, 1.2), CFrame = CFrame.lookAt(p + Vector3.new(0, 2, 0), pad + Vector3.new(0, 2, 0)) * CFrame.Angles(0.06, 0, 0), Color = Color3.fromRGB(96, 86, 120), Material = Enum.Material.Slate, Parent = m })
		Kit.part({ Name = "StoneGem", Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = CFrame.new(p + Vector3.new(0, 4.9, 0)), Color = Color3.fromRGB(230, 140, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	end
	local glow = Kit.part({ Name = "PadLight", Size = Vector3.one, CFrame = CFrame.new(pad + Vector3.new(0, 4, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = m })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(210, 120, 255)
	l.Range = 18
	l.Brightness = 0.8
	l.Parent = glow
	Kit.marker("DivePad", CFrame.new(pad + Vector3.new(0, 1, 0)), m, { "DivePad" }, {})
	-- Rift Forge: dark stone altar with a floating violet crystal (dive upgrades for Rift Shards)
	local fp = G(pad + Vector3.new(-6, 0, 18))
	local fm = Kit.model("RiftForge", m)
	local stone = Color3.fromRGB(70, 60, 92)
	for k, d in { { 7, 1.2 }, { 5.6, 1.1 }, { 4.2, 1.6 } } do
		Kit.part({ Name = "Altar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(d[2], d[1], d[1]), CFrame = CFrame.new(fp + Vector3.new(0, (k - 1) * 1.15 + d[2] / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = stone:Lerp(Color3.new(1, 1, 1), 0.08 * k), Material = Enum.Material.Slate, Parent = fm })
	end
	Kit.part({ Name = "Rune", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 7.6, 7.6), CFrame = CFrame.new(fp + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(210, 120, 255), Material = Enum.Material.Neon, Transparency = 0.45, CanCollide = false, Parent = fm })
	local core = Decor.riftModel("CrystalBig")
	if core then
		core:ScaleTo(1.25)
		core:PivotTo(CFrame.new(fp + Vector3.new(0, 4.2, 0)) * CFrame.Angles(0, 0.6, 0))
		for _, d in core:GetDescendants() do
			if d:IsA("MeshPart") then
				local t = d:GetAttribute("Tag")
				if t == "Crystal" then
					d.Color = Color3.fromRGB(190, 110, 255)
					d.Material = Enum.Material.Glass
					d.Transparency = 0.05
				elseif t == "Core" then
					d.Color = Color3.fromRGB(255, 200, 255)
					d.Material = Enum.Material.Neon
				elseif t == "Rock" then
					d.Color = stone
				end
			end
		end
		core.Parent = fm
	end
	local glowPart = Kit.part({ Name = "ForgeGlow", Size = Vector3.one, CFrame = CFrame.new(fp + Vector3.new(0, 6, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = fm })
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(200, 120, 255)
	fl.Range = 16
	fl.Brightness = 1.2
	fl.Parent = glowPart
	Kit.label(glowPart, "RIFT FORGE", Vector2.new(14, 2.6), Vector3.new(0, 4.5, 0), Color3.fromRGB(230, 170, 255), 120)
	Kit.marker("DiveForge", CFrame.new(fp + Vector3.new(0, 3, 0)), fm, { "DiveForge" }, {})
	-- deepest divers board next to the pad, facing the arrival path
	local bp = G(pad + Vector3.new(-6, 0, -18))
	local arrival = Layout.ZONE_SPAWN.Mines
	leaderboard(m, CFrame.lookAt(bp, Vector3.new(arrival.X, bp.Y, arrival.Z)), "DEEPEST DIVERS", "diveBest", Color3.fromRGB(220, 140, 255), "Floor ")
	-- today's Daily Rift board right next to it (a new board every UTC day)
	local dp = G(pad + Vector3.new(-6, 0, -32))
	leaderboard(m, CFrame.lookAt(dp, Vector3.new(arrival.X, dp.Y, arrival.Z)), "TODAY'S DAILY RIFT", "dailyRift", Color3.fromRGB(255, 210, 90), "Floor ")
	return m
end

local function buildMines(world: Instance)
	local z = Kit.folder("Mines", world)
	local c = Layout.MINES
	local R = Layout.MINES_R
	local rng = Random.new(700)
	Kit.island(c, R, { top = Enum.Material.Grass, under = Enum.Material.Rock, under2 = Enum.Material.Sandstone, seed = 701, depth = 120, hills = 0 })
	Kit.floaters(c, R, 16, Enum.Material.Rock, 702)
	task.wait()
	local top = G(c + UP)
	-- dusty quarry floor in the middle, meadow around it
	Decor.clearGrass(top, R * 0.42, Enum.Material.Ground)
	-- cliff walls around the back half (the side facing away from the arrival)
	for i = 0, 26 do
		local a = math.rad(-110 + i * (220 / 26))
		local r = R * 0.93
		local base = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local h = 34 + math.sin(i * 0.9) * 9 + rng:NextNumber(-4, 4)
		local steps = math.floor(h / 4)
		for k = 0, steps do
			local mat = (k % 4 == 2) and Enum.Material.Sandstone or Enum.Material.Rock
			terrain:FillBall(base + Vector3.new(rng:NextNumber(-2, 2), k * 4, rng:NextNumber(-2, 2)), 9 - k * 0.22, mat)
		end
		-- grassy cap with a tree now and then
		local capPos = base + Vector3.new(0, steps * 4 + 3, 0)
		terrain:FillBall(capPos, 7, Enum.Material.Grass)
		if i % 3 == 1 then
			task.wait()
			Kit.tree(z, G(capPos + Vector3.new(0, 10, 0)) - Vector3.new(0, 0.5, 0), rng:NextNumber(0.9, 1.3), LEAF_MEADOW, rng)
		end
		if i % 3 == 0 then
			task.wait()
		end
	end
	task.wait()
	local deco = Kit.folder("Deco", z)
	-- mine entrances carved into the cliff, rails leading out of them
	for si, deg in { -60, 0, 60 } do
		local a = math.rad(deg)
		local p = G(c + Vector3.new(math.cos(a) * (R * 0.78), 0, math.sin(a) * (R * 0.78)))
		local cf = CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z))
		local ent = mineEntrance(deco, cf, ({ "Shallow Shaft", "Deep Shaft", "Abyss Shaft" })[si])
		Kit.marker("MineShaft", cf * CFrame.new(0, 3, -3), ent, { "MineShaft" }, { Index = si })
		local inner = G(c + Vector3.new(math.cos(a) * (R * 0.35), 0, math.sin(a) * (R * 0.35)))
		rails(deco, p + (inner - p).Unit * 2, inner, rng)
		mineCart(deco, CFrame.lookAt(inner, p) * CFrame.new(0, 0, -6), Color3.fromRGB(150, 255, 210))
	end
	-- earth paths from the arrival to the centre and to every shaft
	local arrival = G(Layout.ZONE_SPAWN.Mines)
	Decor.paintPath(arrival, top, 6, Enum.Material.Ground, rng)
	for _, deg in { -60, 0, 60 } do
		local a = math.rad(deg)
		Decor.paintPath(top, G(c + Vector3.new(math.cos(a) * (R * 0.75), 0, math.sin(a) * (R * 0.75))), 5, Enum.Material.Ground, rng)
	end
	-- trees and bushes on the open (front) rim
	for i = 1, 16 do
		local a = math.rad(rng:NextNumber(115, 245))
		local p = G(c + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(R * 0.7, R * 0.9))
		if (Vector3.new(p.X, 0, p.Z) - Vector3.new(arrival.X, 0, arrival.Z)).Magnitude > 16 and (Vector3.new(p.X, 0, p.Z) - Vector3.new(Layout.ZONE_FEATURES.Mines.Portal.X, 0, Layout.ZONE_FEATURES.Mines.Portal.Z)).Magnitude > 16 then
			if i % 3 == 0 then
				Decor.bush(deco, p, rng:NextNumber(0.9, 1.3), rng, nil)
			else
				Kit.tree(deco, p - Vector3.new(0, 0.5, 0), rng:NextNumber(0.9, 1.25), LEAF_MEADOW, rng)
			end
		end
	end
	Decor.grassField(deco, top, R * 0.45, R * 0.9, 90, rng, function()
		return false
	end, G)
	-- lanterns and crates along the floor (never on stations)
	local mf = Layout.ZONE_FEATURES.Mines
	local function nearMineStation(q: Vector3): boolean
		for _, f in { mf.Sell, mf.Portal, Layout.ZONE_SPAWN.Mines } do
			if (Vector3.new(f.X, 0, f.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < 20 then
				return true
			end
		end
		return false
	end
	for i = 1, 14 do
		local a = rng:NextNumber(0, math.pi * 2)
		local p = G(c + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(20, R * 0.7))
		if nearMineStation(p) then
			continue
		end
		if i % 2 == 0 then
			Kit.lamp(deco, p, Color3.fromRGB(255, 205, 140))
		else
			Kit.place(rng:NextNumber() < 0.5 and "Crate" or "Barrel", deco, p, 3, rng)
		end
	end
	for i = 1, 30 do
		local a = rng:NextNumber(0, math.pi * 2)
		local p = G(c + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(10, R * 0.75))
		if nearMineStation(p) then
			continue
		end
		Kit.rock(deco, p, rng:NextNumber(1, 2.2), Color3.fromRGB(160, 140, 126), rng)
	end
	Decor.underside(deco, c, R, rng, Color3.fromRGB(150, 255, 210))
	Decor.waterfall(deco, G(c + Vector3.new(0, 0, R - 6)), Vector3.new(0, 0, 1), 120, 6)
	Decor.motes(deco, top + Vector3.new(0, 8, 0), Vector3.new(150, 14, 150), Color3.fromRGB(180, 255, 220), 14)
	-- stations
	local feats = Layout.ZONE_FEATURES.Mines
	local function faceIn(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	sellPortal(z, faceIn(feats.Sell), "Meadow")
	zonePortal(z, faceIn(feats.Portal), "Meadow", Color3.fromRGB(110, 160, 90), Color3.fromRGB(140, 255, 140), "BACK TO HUB", "Mines")
	diveGate(z)
	-- the crystal fields
	local spots = Kit.folder("CrystalSpots", z)
	local blockers = { feats.Sell, feats.Portal, Layout.ZONE_SPAWN.Mines }
	for i, p in ringPositions(top, 8, R * 0.72, 46, 8.5, rng, function(p)
		local gate = Layout.DIVE_GATE + Vector3.new(6, 0, 0)
		if (Vector3.new(gate.X, 0, gate.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 22 then
			return true
		end
		-- the dive leaderboards next to the pad
		local boards = Layout.DIVE_GATE + Vector3.new(-6, 0, -25)
		if (Vector3.new(boards.X, 0, boards.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 16 then
			return true
		end
		for _, q in blockers do
			if (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 15 then
				return true
			end
		end
		return false
	end) do
		crystalSpot(spots, p, (i % 5 == 0) and "MeadowBig" or "Meadow")
	end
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
		local cfA = Layout.ZONE_FEATURES.Caverns
		local blockedArch = false
		for _, f in { cfA.Sell, cfA.Eggs, cfA.Portal, Layout.ZONE_SPAWN.Caverns } do
			for _, q in { p1, p2, (p1 + p2) / 2 } do
				if (Vector3.new(f.X, 0, f.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < 20 then
					blockedArch = true
				end
			end
		end
		if blockedArch then
			continue
		end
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
	local cf0 = Layout.ZONE_FEATURES.Caverns
	local keepClear = { cf0.Sell, cf0.Eggs, cf0.Portal, Layout.ZONE_SPAWN.Caverns }
	local function nearStation(q: Vector3): boolean
		for _, f in keepClear do
			if (Vector3.new(f.X, 0, f.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < 22 then
				return true
			end
		end
		return false
	end
	local decoPos = ringPositions(top, 60, 90, 26, 8, rng, nearStation)
	local hues = { Color3.fromRGB(110, 200, 255), Color3.fromRGB(190, 130, 255), Color3.fromRGB(140, 255, 230) }
	-- mossy blue-green meadow patches between the crystals (terrain grass blades grow on them)
	for i = 1, 26 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(25, 88)
		local p = G(top + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		local reg = Region3.new(p - Vector3.new(9, 6, 9), p + Vector3.new(9, 3, 9)):ExpandToGrid(4)
		terrain:ReplaceMaterial(reg, 4, Enum.Material.Slate, Enum.Material.Grass)
	end
	task.wait()
	for k, p in decoPos do
		p = G(p)
		local col = hues[(k % #hues) + 1]
		-- smooth crystal cluster meshes in three hues, some huge
		local cm = Decor.riftModel(k % 3 == 0 and "CrystalBig" or "CrystalSmall")
		if cm then
			cm:PivotTo(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			cm:ScaleTo(rng:NextNumber(1.1, 2.2))
			for _, d in cm:GetDescendants() do
				if d:IsA("MeshPart") then
					local t = d:GetAttribute("Tag")
					if t == "Crystal" then
						d.Color = col
						d.Material = Enum.Material.Glass
						d.Transparency = 0.08
					elseif t == "Core" then
						d.Color = col:Lerp(Color3.new(1, 1, 1), 0.5)
						d.Material = Enum.Material.Neon
					elseif t == "Rock" then
						d.Color = Color3.fromRGB(96, 104, 140)
					end
				end
			end
			cm.Parent = deco
		end
		if k % 3 == 0 then
			local lp = Kit.part({ Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(p + Vector3.new(0, 3, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = deco })
			local l = Instance.new("PointLight")
			l.Color = col
			l.Range = 20
			l.Brightness = 1.2
			l.Parent = lp
		end
		if k % 4 == 0 then
			task.wait()
		end
	end
	-- glowing blue/teal/violet trees (same smooth tree meshes as the meadow)
	local caveLeaves = {
		{ Color3.fromRGB(70, 150, 200), Color3.fromRGB(130, 210, 255) },
		{ Color3.fromRGB(120, 90, 210), Color3.fromRGB(190, 150, 255) },
		{ Color3.fromRGB(60, 170, 160), Color3.fromRGB(130, 240, 220) },
	}
	for k = 1, 18 do
		local p = top + Layout.dir(rng:NextNumber(0, 6.28)) * rng:NextNumber(66, 90)
		if nearStation(p) then
			continue
		end
		local tm = Kit.tree(deco, G(p) - Vector3.new(0, 0.5, 0), rng:NextNumber(1.0, 1.4), LEAF_MEADOW, rng)
		local pal = caveLeaves[k % 3 + 1]
		for _, d in tm:GetDescendants() do
			if d:IsA("BasePart") then
				local t = d:GetAttribute("Tag")
				if t == "Leaf" then
					d.Color = pal[1]
				elseif t == "Leaf2" then
					d.Color = pal[2]
					d.Material = Enum.Material.Neon
					d.Transparency = 0.35
				end
			end
		end
	end
	for k = 1, 22 do
		local p = G(top + Layout.dir(rng:NextNumber(0, 6.28)) * rng:NextNumber(30, 86))
		if nearStation(p) then
			continue
		end
		if k % 2 == 0 then
			Kit.rock(deco, p, rng:NextNumber(2, 3.4), Color3.fromRGB(120, 130, 160), rng)
		else
			Decor.mushroom(deco, p, rng:NextNumber(1, 1.8), rng, true)
		end
	end
	Decor.motes(deco, top + Vector3.new(0, 10, 0), Vector3.new(170, 16, 170), Color3.fromRGB(150, 220, 255), 22)
	Decor.underside(deco, c, Layout.CAVERNS_R, rng, Color3.fromRGB(120, 220, 255))
	task.wait()
	local feats = Layout.ZONE_FEATURES.Caverns
	local function faceIn(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	sellPortal(z, faceIn(feats.Sell), "Caverns")
	eggPedestal(z, feats.Eggs, Color3.fromRGB(110, 190, 255), Color3.fromRGB(210, 150, 255), "CRYSTAL EGG", "Crystal")
	zonePortal(z, faceIn(feats.Portal), "Meadow", Color3.fromRGB(110, 160, 90), Color3.fromRGB(140, 255, 140), "BACK TO HUB", "Caverns")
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
		local vfo = Layout.ZONE_FEATURES.Void
		local skip = false
		for _, f in { vfo.Sell, vfo.Eggs, vfo.Portal, Layout.ZONE_SPAWN.Void } do
			if (Vector3.new(f.X, 0, f.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < 16 then
				skip = true
			end
		end
		if skip then
			continue
		end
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
	-- Void overhaul: keep stations clear, then purple crystal fields, shadow trees, a central spire,
	-- glowing mushrooms and a starry nebula overhead
	local vf = Layout.ZONE_FEATURES.Void
	local function nearVoidStation(q: Vector3): boolean
		for _, f in { vf.Sell, vf.Eggs, vf.Portal, Layout.ZONE_SPAWN.Void } do
			if (Vector3.new(f.X, 0, f.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < 20 then
				return true
			end
		end
		return false
	end
	local voidHues = { Color3.fromRGB(170, 80, 255), Color3.fromRGB(255, 90, 210), Color3.fromRGB(110, 90, 255) }
	for k, p in ringPositions(top, 40, 68, 16, 9, rng, nearVoidStation) do
		p = G(p)
		local cm = Decor.riftModel(k % 3 == 0 and "CrystalBig" or "CrystalSmall")
		if cm then
			local col = voidHues[k % 3 + 1]
			cm:PivotTo(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			cm:ScaleTo(rng:NextNumber(1.2, 2.4))
			for _, d in cm:GetDescendants() do
				if d:IsA("MeshPart") then
					local t = d:GetAttribute("Tag")
					if t == "Crystal" then
						d.Color = col
						d.Material = Enum.Material.Glass
					elseif t == "Core" then
						d.Color = col:Lerp(Color3.new(1, 1, 1), 0.4)
						d.Material = Enum.Material.Neon
					elseif t == "Rock" then
						d.Color = Color3.fromRGB(40, 30, 60)
					end
				end
			end
			cm.Parent = deco
		end
		if k % 4 == 0 then
			task.wait()
		end
	end
	for k = 1, 14 do
		local p = top + Layout.dir(rng:NextNumber(0, 6.28)) * rng:NextNumber(50, 68)
		if not nearVoidStation(p) then
			local tm = Kit.tree(deco, G(p) - Vector3.new(0, 0.5, 0), rng:NextNumber(1, 1.4), LEAF_MEADOW, rng)
			for _, d in tm:GetDescendants() do
				if d:IsA("BasePart") then
					local t = d:GetAttribute("Tag")
					if t == "Leaf" then
						d.Color = Color3.fromRGB(70, 30, 110)
					elseif t == "Leaf2" then
						d.Color = Color3.fromRGB(200, 90, 255)
						d.Material = Enum.Material.Neon
						d.Transparency = 0.4
					elseif t == "Bark" then
						d.Color = Color3.fromRGB(30, 22, 40)
					end
				end
			end
		end
	end
	for k = 1, 20 do
		local p = G(top + Layout.dir(rng:NextNumber(0, 6.28)) * rng:NextNumber(20, 66))
		if not nearVoidStation(p) then
			Decor.mushroom(deco, p, rng:NextNumber(1, 2), rng, true)
		end
	end
	-- central void spire: stacked obelisks with floating rings
	local spireBase = G(top)
	for k = 0, 2 do
		local ob = Decor.riftModel("Obelisk")
		if ob then
			ob:ScaleTo(1.6 - k * 0.35)
			ob:PivotTo(CFrame.new(spireBase + Vector3.new(0, k * 14, 0)) * CFrame.Angles(0, k * 0.6, 0))
			for _, d in ob:GetDescendants() do
				if d:IsA("MeshPart") then
					local t = d:GetAttribute("Tag")
					if t == "Horn" then
						d.Color = Color3.fromRGB(34, 24, 54)
					elseif t == "Gold" then
						d.Color = Color3.fromRGB(200, 100, 255)
						d.Material = Enum.Material.Neon
					end
				end
			end
			ob.Parent = deco
		end
		local ring = Kit.part({ Name = "SpireRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 18 - k * 4, 18 - k * 4), CFrame = CFrame.new(spireBase + Vector3.new(0, 8 + k * 14, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(210, 110, 255), Material = Enum.Material.Neon, Transparency = 0.5, CanCollide = false, CanQuery = false, Parent = deco })
		ring:AddTag("Spin")
		ring:SetAttribute("SpinAxis", "X")
		ring:SetAttribute("SpinSpeed", 0.4 + k * 0.3)
	end
	Decor.clearGrass(spireBase, 10)
	-- starry nebula: sparkles drifting high above the summit
	local nebula = Kit.part({ Name = "Nebula", Size = Vector3.new(260, 40, 260), CFrame = CFrame.new(top + Vector3.new(0, 70, 0)), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = deco })
	local ne = Instance.new("ParticleEmitter")
	ne.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ne.Color = ColorSequence.new(Color3.fromRGB(255, 220, 255), Color3.fromRGB(160, 120, 255))
	ne.LightEmission = 1
	ne.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 1.2), NumberSequenceKeypoint.new(1, 0) })
	ne.Lifetime = NumberRange.new(5, 9)
	ne.Rate = 30
	ne.Speed = NumberRange.new(0.2, 0.8)
	ne.SpreadAngle = Vector2.new(180, 180)
	ne.Shape = Enum.ParticleEmitterShape.Box
	ne.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	ne.Parent = nebula
	Decor.motes(deco, top + Vector3.new(0, 8, 0), Vector3.new(140, 14, 140), Color3.fromRGB(220, 130, 255), 20)
	Decor.underside(deco, c, Layout.VOID_R, rng, Color3.fromRGB(200, 90, 255))
	task.wait()
	local feats = Layout.ZONE_FEATURES.Void
	local function faceIn(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(top.X, p.Y, top.Z))
	end
	sellPortal(z, faceIn(feats.Sell), "Void")
	eggPedestal(z, feats.Eggs, Color3.fromRGB(70, 40, 120), Color3.fromRGB(200, 90, 255), "VOID EGG", "Void")
	zonePortal(z, faceIn(feats.Portal), "Meadow", Color3.fromRGB(110, 160, 90), Color3.fromRGB(140, 255, 140), "BACK TO HUB", "Void")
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
	buildMines(world)
	buildCaverns(world)
	buildVoid(world)
	return world
end
