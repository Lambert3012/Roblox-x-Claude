--!strict
-- Builds the mineable crystal clusters. One invisible Hitbox per crystal is the only queryable part,
-- so clicks/taps and server distance checks are simple and consistent.

local CrystalModel = {}

local STYLES = {
	Meadow = {
		shards = { Color3.fromRGB(150, 255, 210), Color3.fromRGB(255, 235, 140), Color3.fromRGB(255, 170, 220) },
		core = Color3.fromRGB(200, 255, 235),
		rock = Color3.fromRGB(176, 164, 150),
	},
	Caverns = {
		shards = { Color3.fromRGB(100, 190, 255), Color3.fromRGB(170, 130, 255), Color3.fromRGB(120, 240, 255) },
		core = Color3.fromRGB(180, 230, 255),
		rock = Color3.fromRGB(110, 120, 150),
	},
	Void = {
		shards = { Color3.fromRGB(150, 70, 255), Color3.fromRGB(230, 90, 255), Color3.fromRGB(90, 60, 200) },
		core = Color3.fromRGB(255, 140, 255),
		rock = Color3.fromRGB(40, 30, 60),
	},
}

local function part(props: { [string]: any }, parent: Instance): BasePart
	local p = Instance.new(props.ClassName or "Part") :: any
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function shard(parent: Instance, base: CFrame, w: number, h: number, color: Color3, core: Color3)
	local body = part({
		Name = "Shard",
		Size = Vector3.new(w, h, w),
		CFrame = base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, math.rad(45), 0),
		Color = color,
		Material = Enum.Material.Glass,
		Transparency = 0.08,
		Reflectance = 0.05,
	}, parent)
	part({
		Name = "Tip",
		Size = Vector3.new(w * 0.72, w * 0.72, w * 0.72),
		CFrame = base * CFrame.new(0, h, 0) * CFrame.Angles(math.rad(45), math.rad(45), math.rad(35.26)),
		Color = color,
		Material = Enum.Material.Glass,
		Transparency = 0.08,
	}, parent)
	part({
		Name = "Core",
		Size = Vector3.new(w * 0.35, h * 0.8, w * 0.35),
		CFrame = base * CFrame.new(0, h * 0.45, 0),
		Color = core,
		Material = Enum.Material.Neon,
		Transparency = 0.1,
	}, parent)
	return body
end

-- Smooth Blender cluster (ServerStorage.RiftKit.CrystalSmall/Big) tinted with the zone palette.
local function meshCrystal(big: boolean, style: any, pos: Vector3, rng: Random): Model?
	local kit = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild(big and "CrystalBig" or "CrystalSmall")
	if not src then
		return nil
	end
	local m = src:Clone() :: Model
	m.Name = "Crystal"
	local color = style.shards[rng:NextInteger(1, #style.shards)]
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			local tagName = p:GetAttribute("Tag")
			if tagName == "Crystal" then
				p.Color = color
				p.Material = Enum.Material.Glass
				p.Transparency = 0.12
			elseif tagName == "Core" then
				p.Color = style.core
				p.Material = Enum.Material.Neon
				p.Transparency = 0.25
			elseif tagName == "Rock" then
				p.Color = style.rock
				p.Material = Enum.Material.Slate
			end
		end
	end
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	local scale = big and 1.7 or 1
	local hitbox = part({
		Name = "Hitbox",
		Size = Vector3.new(4.5, 6, 4.5) * scale,
		CFrame = CFrame.new(pos + Vector3.new(0, 3 * scale, 0)),
		Transparency = 1,
		CanQuery = true,
		CanCollide = true,
	}, m)
	m.PrimaryPart = hitbox
	local light = Instance.new("PointLight")
	light.Color = style.core
	light.Range = big and 14 or 9
	light.Brightness = 0.8
	light.Shadows = false
	light.Parent = hitbox
	return m
end

-- kind: Economy crystal kind; zone selects the palette; big kinds get a larger cluster.
function CrystalModel.build(kind: string, zone: string, pos: Vector3, seed: number): Model
	local style = STYLES[zone] or STYLES.Meadow
	local big = string.find(kind, "Big") ~= nil
	local rng = Random.new(seed)
	local mesh = meshCrystal(big, style, pos, rng)
	if mesh then
		return mesh
	end
	local m = Instance.new("Model")
	m.Name = "Crystal"
	local scale = big and 1.7 or 1
	local base = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	-- rock base
	for i = 1, big and 4 or 3 do
		local s = rng:NextNumber(1.6, 2.6) * scale
		part({
			Name = "Rock",
			Size = Vector3.new(s * 1.3, s * 0.7, s),
			CFrame = base * CFrame.new(rng:NextNumber(-1, 1) * scale, s * 0.2, rng:NextNumber(-1, 1) * scale)
				* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3)),
			Color = style.rock,
			Material = Enum.Material.Slate,
		}, m)
	end
	-- shards: one tall center shard plus leaning side shards
	local color = style.shards[rng:NextInteger(1, #style.shards)]
	shard(m, base * CFrame.new(0, 0.6, 0) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), 0, rng:NextNumber(-0.1, 0.1)), 1.5 * scale, 5.2 * scale, color, style.core)
	local count = big and 6 or 4
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local lean = rng:NextNumber(0.35, 0.65)
		local cf = base * CFrame.new(math.cos(a) * 1.1 * scale, 0.4, math.sin(a) * 1.1 * scale)
			* CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, -lean)
		local c = (i % 3 == 0) and style.shards[rng:NextInteger(1, #style.shards)] or color
		shard(m, cf, rng:NextNumber(0.8, 1.1) * scale, rng:NextNumber(2.4, 3.8) * scale, c, style.core)
	end
	local hitbox = part({
		Name = "Hitbox",
		Size = Vector3.new(4.5, 6, 4.5) * scale,
		CFrame = CFrame.new(pos + Vector3.new(0, 3 * scale, 0)),
		Transparency = 1,
		CanQuery = true,
		CanCollide = true,
	}, m)
	m.PrimaryPart = hitbox
	local light = Instance.new("PointLight")
	light.Color = style.core
	light.Range = big and 14 or 9
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = hitbox
	return m
end

return CrystalModel
