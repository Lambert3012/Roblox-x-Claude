--!strict
-- Building blocks for the world builder: parts, terrain islands, decoration props, signs, portals.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Kit = {}

-- Painted nature kit (tools/world/LoadKits). When it is loaded, props use its meshes; otherwise
-- they fall back to the part-built versions below.
function Kit.natureKit(): Instance?
	return ServerStorage:FindFirstChild("NatureKit")
end

-- Clones a kit model onto `pos` (bottom center) with a random yaw and a uniform scale.
function Kit.place(name: string, parent: Instance, pos: Vector3, scale: number, rng: Random): Model?
	local kit = Kit.natureKit()
	local src = kit and kit:FindFirstChild(name)
	if not src then
		return nil
	end
	local m = src:Clone() :: Model
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	if math.abs(scale - 1) > 0.01 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

local terrain = workspace.Terrain

function Kit.part(props: { [string]: any }): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "ClassName" and k ~= "Parent" and k ~= "Tags" then
			p[k] = v
		end
	end
	if props.Tags then
		for _, t in props.Tags do
			CollectionService:AddTag(p, t)
		end
	end
	p.Parent = props.Parent
	return p
end

function Kit.model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function Kit.folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function Kit.marker(name: string, cf: CFrame, parent: Instance, tags: { string }, attrs: { [string]: any }?): BasePart
	local m = Kit.part({
		Name = name,
		Size = Vector3.new(1, 1, 1),
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
		Tags = tags,
	})
	for k, v in attrs or {} do
		m:SetAttribute(k, v)
	end
	return m
end

-- Floating terrain island: flat walkable top at center.Y + 3, craggy rock underside.
export type IslandOpts = {
	top: Enum.Material,
	under: Enum.Material,
	under2: Enum.Material?,
	depth: number?,
	seed: number,
	hills: number?,
	hillMat: Enum.Material?,
}
function Kit.island(center: Vector3, radius: number, o: IslandOpts)
	local rng = Random.new(o.seed)
	-- walkable slab
	terrain:FillCylinder(CFrame.new(center), 6, radius, o.top)
	terrain:FillCylinder(CFrame.new(center - Vector3.new(0, 4, 0)), 4, radius * 0.98, o.under)
	-- ragged rim so the outline is not a perfect circle
	for i = 1, math.floor(radius / 3) do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = radius * rng:NextNumber(0.82, 0.98)
		local p = center + Vector3.new(math.cos(a) * r, -5, math.sin(a) * r)
		terrain:FillBall(p, rng:NextNumber(4, 7), o.under)
	end
	-- underside: shrinking layers of rock balls, slightly offset each layer
	local depth = o.depth or radius * 1.1
	local layers = math.max(4, math.floor(depth / 7))
	local step = depth / layers
	for k = 1, layers do
		local t = k / layers
		local lr = radius * 0.96 * (1 - t) ^ 0.85
		local y = center.Y - 6 - (k - 0.5) * step
		local off = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * radius * 0.1 * t
		local mat = (o.under2 and k % 3 == 0) and o.under2 or o.under
		local mid = Vector3.new(center.X, y, center.Z) + off
		terrain:FillCylinder(CFrame.new(mid), step + 1, math.max(3, lr), mat)
		-- lumps on the rim break up the terraces; they never reach above the walking slab
		local maxR = math.max(2.5, (center.Y - 4) - y)
		local n = math.max(3, math.floor(lr / 5))
		for j = 1, n do
			local a = (j / n) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local br = math.min(maxR, math.max(2.5, lr * rng:NextNumber(0.18, 0.32)))
			local p = mid + Vector3.new(math.cos(a), 0, math.sin(a)) * (lr - br * 0.4)
			terrain:FillBall(p, br, mat)
		end
	end
	-- dangling tip
	terrain:FillBall(Vector3.new(center.X, center.Y - 5 - depth * 1.05, center.Z), math.max(3, radius * 0.08), o.under)
	-- optional grassy hills around the rim (keep the middle flat)
	for i = 1, o.hills or 0 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = radius * rng:NextNumber(0.7, 0.88)
		local p = center + Vector3.new(math.cos(a) * r, rng:NextNumber(-3, 0), math.sin(a) * r)
		terrain:FillBall(p, rng:NextNumber(5, 9), o.hillMat or o.top)
	end
end

-- Small floating rock chunks around an island for depth.
function Kit.floaters(center: Vector3, radius: number, count: number, mat: Enum.Material, seed: number)
	local rng = Random.new(seed)
	local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
	for i = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = radius + rng:NextNumber(12, 45)
		local p = center + Vector3.new(math.cos(a) * r, rng:NextNumber(-40, 10), math.sin(a) * r)
		-- never inside a bridge corridor (players walk there)
		if Layout.nearBridge(p, 22) then
			continue
		end
		local s = rng:NextNumber(2.5, 7)
		terrain:FillBall(p, s, mat)
		terrain:FillBall(p - Vector3.new(0, s * 0.8, 0), s * 0.6, mat)
	end
end

-- Props ---------------------------------------------------------------------------------------

-- Leaf palettes for the smooth Blender trees: { main, highlight }
local TREE_COLORS = {
	{ Color3.fromRGB(88, 178, 70), Color3.fromRGB(150, 220, 96) },
	{ Color3.fromRGB(76, 160, 66), Color3.fromRGB(128, 206, 88) },
	{ Color3.fromRGB(255, 160, 200), Color3.fromRGB(255, 214, 230) },
	{ Color3.fromRGB(240, 150, 60), Color3.fromRGB(255, 205, 100) },
}

function Kit.tree(parent: Instance, pos: Vector3, scale: number, leaf: { Color3 }, rng: Random, trunkColor: Color3?)
	local rift = ServerStorage:FindFirstChild("RiftKit")
	if rift and rift:FindFirstChild("TreeA") then
		local names = { "TreeA", "TreeB", "TreeC" }
		local tm = (rift :: any)[names[rng:NextInteger(1, 3)]]:Clone() :: Model
		tm:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
		tm:ScaleTo(scale * rng:NextNumber(1.05, 1.35))
		local roll = rng:NextNumber()
		local pal = (leaf[1] and leaf[1].R > 0.9) and TREE_COLORS[3] or (roll < 0.15 and TREE_COLORS[4] or TREE_COLORS[roll < 0.55 and 1 or 2])
		for _, d in tm:GetDescendants() do
			if d:IsA("MeshPart") then
				local t = d:GetAttribute("Tag")
				if t == "Leaf" then
					d.Color = pal[1]
					d.CanCollide = false
				elseif t == "Leaf2" then
					d.Color = pal[2]
					d.CanCollide = false
				end
			end
		end
		tm.Parent = parent
		CollectionService:AddTag(tm, "Sway")
		return tm
	end
	if Kit.natureKit() then
		local names = { "TreeA", "TreeB", "TreeA", "TreeB", "TreeC" }
		local km = Kit.place(names[rng:NextInteger(1, #names)], parent, pos, scale * rng:NextNumber(0.8, 1.05), rng)
		if km then
			CollectionService:AddTag(km, "Sway")
			return km
		end
	end
	local m = Kit.model("Tree", parent)
	local h = 9 * scale
	local tilt = CFrame.Angles(rng:NextNumber(-0.08, 0.08), rng:NextNumber(0, 6.28), rng:NextNumber(-0.08, 0.08))
	local base = CFrame.new(pos) * tilt
	Kit.part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, 1.5 * scale, 1.5 * scale),
		CFrame = base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = trunkColor or Color3.fromRGB(120, 82, 56),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	-- root flare
	Kit.part({
		Name = "Root",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 2.6 * scale, 2.6 * scale),
		CFrame = base * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = trunkColor or Color3.fromRGB(110, 75, 50),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	local top = base * CFrame.new(0, h, 0)
	local blobs = rng:NextInteger(4, 6)
	for i = 1, blobs do
		local a = (i / blobs) * math.pi * 2
		local r = (i == 1) and 0 or 2.6 * scale
		local s = (i == 1) and 7.5 * scale or rng:NextNumber(4.2, 5.6) * scale
		local y = (i == 1) and 1.5 * scale or rng:NextNumber(-1, 1.2) * scale
		Kit.part({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s, s, s),
			CFrame = top * CFrame.new(math.cos(a) * r, y, math.sin(a) * r),
			Color = leaf[rng:NextInteger(1, #leaf)],
			Material = Enum.Material.SmoothPlastic,
			CastShadow = true,
			CanCollide = false,
			Parent = m,
		})
	end
	CollectionService:AddTag(m, "Sway")
	return m
end

function Kit.pine(parent: Instance, pos: Vector3, scale: number, color: Color3, rng: Random)
	local m = Kit.model("Pine", parent)
	Kit.part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4 * scale, 1.2 * scale, 1.2 * scale),
		CFrame = CFrame.new(pos + Vector3.new(0, 2 * scale, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(100, 70, 50),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	for i = 0, 3 do
		local w = (6.5 - i * 1.4) * scale
		local cf = CFrame.new(pos + Vector3.new(0, (3.2 + i * 2.6) * scale, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		local cone = Instance.new("Part")
		cone.Anchored = true
		cone.Size = Vector3.new(w, 3.2 * scale, w)
		cone.CFrame = cf
		cone.Color = color:Lerp(Color3.new(1, 1, 1), i * 0.04)
		cone.Material = Enum.Material.SmoothPlastic
		cone.CanCollide = i == 0
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = "rbxassetid://1033714" -- Roblox built-in cone mesh
		mesh.Scale = Vector3.new(w * 0.5, 3.2 * scale * 0.9, w * 0.5)
		mesh.Parent = cone
		cone.Parent = m
	end
	return m
end

function Kit.rock(parent: Instance, pos: Vector3, size: number, color: Color3, rng: Random)
	local rift = ServerStorage:FindFirstChild("RiftKit")
	if rift and rift:FindFirstChild("RockA") then
		local rm = (rift :: any)[rng:NextNumber() < 0.5 and "RockA" or "RockB"]:Clone() :: Model
		rm:PivotTo(CFrame.new(pos - Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
		rm:ScaleTo(size * rng:NextNumber(0.55, 0.85))
		rm.Parent = parent
		return
	end
	if Kit.place(rng:NextNumber() < 0.5 and "RockA" or "RockB", parent, pos, size * 1.4, rng) then
		return
	end
	for i = 1, rng:NextInteger(1, 3) do
		local s = size * rng:NextNumber(0.6, 1)
		Kit.part({
			Name = "Rock",
			Size = Vector3.new(s * rng:NextNumber(1, 1.5), s * rng:NextNumber(0.6, 1), s * rng:NextNumber(1, 1.4)),
			CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-1, 1) * size, s * 0.25, rng:NextNumber(-1, 1) * size))
				* CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6.28), rng:NextNumber(-0.4, 0.4)),
			Color = color,
			Material = Enum.Material.Slate,
			Parent = parent,
		})
	end
end

function Kit.flowers(parent: Instance, pos: Vector3, radius: number, colors: { Color3 }, rng: Random, count: number?)
	for i = 1, count or 8 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, radius)
		local p = pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local h = rng:NextNumber(0.8, 1.6)
		Kit.part({
			Name = "Stem",
			Size = Vector3.new(0.15, h, 0.15),
			CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)),
			Color = Color3.fromRGB(80, 150, 60),
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = parent,
		})
		Kit.part({
			Name = "Bloom",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.7, 0.5, 0.7),
			CFrame = CFrame.new(p + Vector3.new(0, h, 0)),
			Color = colors[rng:NextInteger(1, #colors)],
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = parent,
		})
	end
end

function Kit.grassTufts(parent: Instance, pos: Vector3, radius: number, color: Color3, rng: Random, count: number)
	for i = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, radius)
		local p = pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local h = rng:NextNumber(0.9, 1.8)
		Kit.part({
			ClassName = "WedgePart",
			Name = "Tuft",
			Size = Vector3.new(0.2, h, rng:NextNumber(0.6, 1)),
			CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
			Color = color:Lerp(Color3.new(1, 1, 0.6), rng:NextNumber(0, 0.2)),
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = parent,
		})
	end
end

function Kit.lamp(parent: Instance, pos: Vector3, color: Color3)
	local kit = ServerStorage:FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild("Lamp")
	if src then
		local lm = src:Clone() :: Model
		lm:PivotTo(CFrame.new(pos) * CFrame.Angles(0, (pos.X * 7 + pos.Z * 3) % 6.28, 0))
		lm.Parent = parent
		local glass: BasePart? = nil
		for _, d in lm:GetDescendants() do
			if d:IsA("MeshPart") and d:GetAttribute("Tag") == "Glass" then
				glass = d
				d.Color = Color3.fromRGB(255, 226, 170)
				d.Transparency = 0.25
			end
		end
		if glass then
			local flame = Kit.part({ Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.55, 0.4), CFrame = glass.CFrame, Color = color, Material = Enum.Material.Neon, Transparency = 0.3, CanCollide = false, CastShadow = false, Parent = lm })
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = 13
			light.Brightness = 0.9
			light.Parent = flame
		end
		return lm
	end
	local m = Kit.model("Lamp", parent)
	local wood = Color3.fromRGB(112, 78, 52)
	local iron = Color3.fromRGB(58, 52, 60)
	Kit.part({ Name = "Foot", Size = Vector3.new(1.4, 0.6, 1.4), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)), Color = Color3.fromRGB(150, 140, 130), Material = Enum.Material.Slate, Parent = m })
	Kit.part({ Name = "Post", Size = Vector3.new(0.6, 7.6, 0.6), CFrame = CFrame.new(pos + Vector3.new(0, 4.1, 0)), Color = wood, Material = Enum.Material.Wood, Parent = m })
	Kit.part({ Name = "Arm", Size = Vector3.new(2.6, 0.25, 0.25), CFrame = CFrame.new(pos + Vector3.new(1.1, 7.7, 0)), Color = iron, Material = Enum.Material.Metal, Parent = m })
	Kit.part({ Name = "Curl", Size = Vector3.new(0.25, 1.1, 0.25), CFrame = CFrame.new(pos + Vector3.new(0.5, 7.2, 0)) * CFrame.Angles(0, 0, 0.7), Color = iron, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	local hang = pos + Vector3.new(2.2, 6.6, 0)
	Kit.part({ Name = "Chain", Size = Vector3.new(0.12, 0.9, 0.12), CFrame = CFrame.new(hang + Vector3.new(0, 0.7, 0)), Color = iron, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	Kit.part({ Name = "Cap", Size = Vector3.new(1.3, 0.35, 1.3), CFrame = CFrame.new(hang + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, math.rad(45), 0), Color = iron, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	local glass = Kit.part({ Name = "Glass", Size = Vector3.new(0.95, 1.2, 0.95), CFrame = CFrame.new(hang - Vector3.new(0, 0.6, 0)), Color = Color3.fromRGB(255, 236, 190), Material = Enum.Material.Glass, Transparency = 0.35, CanCollide = false, Parent = m })
	Kit.part({ Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.6, 0.45), CFrame = CFrame.new(hang - Vector3.new(0, 0.6, 0)), Color = color, Material = Enum.Material.Neon, Transparency = 0.25, CanCollide = false, CastShadow = false, Parent = m })
	Kit.part({ Name = "Base", Size = Vector3.new(1.1, 0.2, 1.1), CFrame = CFrame.new(hang - Vector3.new(0, 1.25, 0)), Color = iron, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 13
	light.Brightness = 0.9
	light.Parent = glass
	return m
end

-- size is in studs (width, height) so labels shrink naturally with distance
function Kit.label(parent: BasePart, text: string, size: Vector2, offset: Vector3, color: Color3, maxDist: number?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Label"
	-- constant on-screen size (pixels) so labels never fill the screen up close
	bb.Size = UDim2.fromOffset(math.clamp(size.X * 14, 90, 300), math.clamp(size.Y * 14, 22, 70))
	bb.StudsOffsetWorldSpace = offset
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.MaxDistance = maxDist or 160
	bb.Parent = parent
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color
	t.Parent = bb
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(30, 24, 50)
	stroke.Parent = t
	return bb
end

-- Wooden plank bridge with rope rails and lanterns. Walkable top at the from/to height.
function Kit.bridge(parent: Instance, from: Vector3, to: Vector3, width: number, rng: Random)
	local m = Kit.model("Bridge", parent)
	local dir = (to - from)
	local len = dir.Magnitude
	local cf = CFrame.lookAt(from, to)
	-- a hidden solid deck guarantees smooth walking; planks sit on top for the look
	Kit.part({
		Name = "Deck",
		Size = Vector3.new(width, 1, len),
		CFrame = cf * CFrame.new(0, -0.7, -len / 2),
		Color = Color3.fromRGB(110, 76, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = m,
	})
	local n = math.floor(len / 2.2)
	for i = 0, n do
		local z = -i * (len / n)
		Kit.part({
			Name = "Plank",
			Size = Vector3.new(width + 0.6, 0.35, 1.9),
			CFrame = cf * CFrame.new(rng:NextNumber(-0.15, 0.15), -0.05, z) * CFrame.Angles(0, rng:NextNumber(-0.03, 0.03), 0),
			Color = Color3.fromRGB(150, 104, 68):Lerp(Color3.fromRGB(110, 74, 48), rng:NextNumber()),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = m,
		})
	end
	local posts = math.max(2, math.floor(len / 14))
	for side = -1, 1, 2 do
		local prev: Vector3? = nil
		for i = 0, posts do
			local z = -i * (len / posts)
			local base = cf * CFrame.new(side * (width / 2 + 0.3), 0, z)
			Kit.part({
				Name = "Post",
				Size = Vector3.new(0.8, 4.2, 0.8),
				CFrame = base * CFrame.new(0, 1.9, 0),
				Color = Color3.fromRGB(96, 66, 44),
				Material = Enum.Material.Wood,
				Parent = m,
			})
			local top = (base * CFrame.new(0, 3.6, 0)).Position
			if prev then
				local mid = (prev + top) / 2
				local d = (top - prev).Magnitude
				Kit.part({
					Name = "Rope",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(d, 0.3, 0.3),
					CFrame = CFrame.lookAt(mid - Vector3.new(0, 0.4, 0), top) * CFrame.Angles(0, math.pi / 2, 0),
					Color = Color3.fromRGB(205, 175, 120),
					Material = Enum.Material.Fabric,
					CanCollide = false,
					Parent = m,
				})
			end
			if i % 2 == 1 and side == 1 then
				Kit.lamp(m, (base * CFrame.new(0.4, 0, 0)).Position, Color3.fromRGB(255, 210, 140))
			end
			prev = top
		end
	end
	-- invisible side walls stop accidental falls but let players see over them
	for side = -1, 1, 2 do
		Kit.part({
			Name = "Guard",
			Size = Vector3.new(0.5, 6, len),
			CFrame = cf * CFrame.new(side * (width / 2 + 0.6), 2.5, -len / 2),
			Transparency = 1,
			CanQuery = false,
			Parent = m,
		})
	end
	return m
end

-- Stone arch ring with a swirling neon disk. Returns the model and the disk part.
function Kit.portal(parent: Instance, cf: CFrame, radius: number, ringColor: Color3, swirl: Color3, title: string)
	local m = Kit.model("Portal", parent)
	local segs = 18
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		local p = cf * CFrame.new(math.cos(a) * radius, radius + math.sin(a) * radius + 0.5, 0)
		Kit.part({
			Name = "Stone",
			Size = Vector3.new(2.2, radius * 0.42, 2.6),
			CFrame = p * CFrame.Angles(0, 0, a),
			Color = ringColor:Lerp(Color3.new(0, 0, 0), (i % 3) * 0.08),
			Material = Enum.Material.Slate,
			Parent = m,
		})
	end
	local disk = Kit.part({
		Name = "Disk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, radius * 1.8, radius * 1.8),
		CFrame = cf * CFrame.new(0, radius + 0.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Color = swirl,
		Material = Enum.Material.Neon,
		Transparency = 0.25,
		CanCollide = false,
		Parent = m,
	})
	CollectionService:AddTag(disk, "Spin")
	disk:SetAttribute("SpinAxis", "X")
	disk:SetAttribute("SpinSpeed", 0.8)
	local att = Instance.new("Attachment")
	att.Parent = disk
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(swirl, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(1, 1.8)
	pe.Rate = 14
	pe.Speed = NumberRange.new(2, 5)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = att
	local light = Instance.new("PointLight")
	light.Color = swirl
	light.Range = radius * 3
	light.Brightness = 2
	light.Parent = disk
	-- base steps
	Kit.part({
		Name = "Step",
		Size = Vector3.new(radius * 2.6, 0.8, 6),
		CFrame = cf * CFrame.new(0, 0, 0),
		Color = ringColor:Lerp(Color3.new(1, 1, 1), 0.15),
		Material = Enum.Material.Slate,
		Parent = m,
	})
	local labelPart = Kit.part({
		Name = "LabelAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = cf * CFrame.new(0, radius * 2 + 3.5, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = m,
	})
	Kit.label(labelPart, title, Vector2.new(radius * 2.4, radius * 0.55), Vector3.zero, Color3.new(1, 1, 1))
	return m, disk
end

return Kit
