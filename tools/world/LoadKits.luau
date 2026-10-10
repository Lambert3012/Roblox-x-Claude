--!strict
-- (Re)loads the Blender nature kit into ServerStorage.NatureKit and finishes each model
-- (alpha textures, trunk/rock colours). Run in Edit via MCP:
--   require(game.ServerStorage.WorldBuilders:Clone().LoadKits)()

local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local NatureAssets = require(script.Parent.NatureAssets)
local RiftAssets = require(script.Parent.RiftAssets)

-- Rift kit: MeshParts are named "<Asset>_<Tag>"; the tag decides color and material.
local RIFT_TAGS: { [string]: { Color3 | Enum.Material | number } } = {
	Gold = { Color3.fromRGB(255, 200, 80), Enum.Material.Metal, 0 },
	Gold2 = { Color3.fromRGB(236, 160, 60), Enum.Material.Metal, 0 },
	Stone = { Color3.fromRGB(226, 212, 190), Enum.Material.Limestone, 0 },
	Stone2 = { Color3.fromRGB(196, 180, 160), Enum.Material.Limestone, 0 },
	Horn = { Color3.fromRGB(86, 74, 118), Enum.Material.Slate, 0 },
	Gem = { Color3.fromRGB(110, 235, 255), Enum.Material.Glass, 0.05 },
	Crystal = { Color3.fromRGB(140, 230, 255), Enum.Material.Glass, 0.12 },
	Glow = { Color3.fromRGB(255, 140, 220), Enum.Material.Neon, 0.2 },
	Wood = { Color3.fromRGB(150, 100, 64), Enum.Material.Wood, 0 },
	Grip = { Color3.fromRGB(96, 64, 140), Enum.Material.SmoothPlastic, 0 },
	Dark = { Color3.fromRGB(58, 52, 78), Enum.Material.Metal, 0 },
	Glass = { Color3.fromRGB(200, 236, 255), Enum.Material.Glass, 0.55 },
	Bark = { Color3.fromRGB(122, 84, 58), Enum.Material.Wood, 0 },
	Leaf = { Color3.fromRGB(96, 186, 76), Enum.Material.SmoothPlastic, 0 },
	Leaf2 = { Color3.fromRGB(140, 214, 92), Enum.Material.SmoothPlastic, 0 },
	Rock = { Color3.fromRGB(160, 152, 148), Enum.Material.SmoothPlastic, 0 },
	Moss = { Color3.fromRGB(110, 176, 76), Enum.Material.SmoothPlastic, 0 },
	Cloud = { Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, 0 },
	Accent = { Color3.fromRGB(150, 100, 230), Enum.Material.SmoothPlastic, 0 },
}

local function finishRift(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("PackageLink") then
			d:Destroy()
		elseif d:IsA("MeshPart") then
			d.Anchored = true
			local tagName = string.match(d.Name, "_(%w+)$") or ""
			local def = RIFT_TAGS[tagName] or RIFT_TAGS[string.gsub(tagName, "%d+$", "")]
			if def then
				d.Color = def[1] :: Color3
				d.Material = def[2] :: Enum.Material
				d.Transparency = def[3] :: number
			end
			if string.find(tagName, "^Tunnel") then
				d.Material = Enum.Material.SmoothPlastic
				d.CastShadow = false
			end
			d:SetAttribute("Tag", tagName)
			d.TextureID = ""
		end
	end
end

local TRUNK = Color3.fromRGB(104, 70, 48)

local function finish(model: Model, entry: NatureAssets.Entry)
	for _, d in model:GetDescendants() do
		if d:IsA("PackageLink") then
			d:Destroy()
		elseif d:IsA("MeshPart") then
			d.Anchored = true
			if d.Name:find("_Rock") then
				d.Color = Color3.fromRGB(118, 100, 128)
				d.Material = Enum.Material.SmoothPlastic
			elseif d.Name:find("_Glow") then
				d.Color = Color3.fromRGB(206, 150, 255)
				d.Material = Enum.Material.Neon
				d.CanCollide = false
				d.CastShadow = false
			elseif d.Name:find("_Trunk") then
				d.Color = if d.Name:find("SkyBranch") then Color3.fromRGB(78, 58, 74) else TRUNK
				d.Material = Enum.Material.SmoothPlastic
			elseif entry.texture then
				d.TextureID = `rbxassetid://{entry.texture}`
				d.Transparency = 0.02 -- enables alpha on MeshPart textures
				d.CanCollide = false
				d.CastShadow = not d.Name:find("Flowers") and not d.Name:find("Grass")
			end
			if entry.color then
				d.Color = entry.color
				d.Material = Enum.Material.SmoothPlastic
			end
			d.DoubleSided = entry.texture ~= nil
		end
	end
end

return function(): string
	local kit = ServerStorage:FindFirstChild("NatureKit") or Instance.new("Folder")
	kit.Name = "NatureKit"
	kit.Parent = ServerStorage
	local loaded, failed = 0, {}
	for name, entry in NatureAssets do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, entry.model)
		if ok then
			local model = result:FindFirstChildWhichIsA("Model") or result
			local old = kit:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			model.Name = name
			finish(model :: Model, entry)
			-- Pivot at the bottom centre so placement can put models straight onto the ground.
			local cf, size = (model :: Model):GetBoundingBox();
			(model :: Model).WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
			model.Parent = kit
			if result ~= model then
				result:Destroy()
			end
			loaded += 1
		else
			table.insert(failed, `{name}: {result}`)
		end
	end
	local rift = ServerStorage:FindFirstChild("RiftKit") or Instance.new("Folder")
	rift.Name = "RiftKit"
	rift.Parent = ServerStorage
	for name, id in RiftAssets do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, id)
		if ok then
			local model = (result:FindFirstChildWhichIsA("Model") or result) :: Model
			local old = rift:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			model.Name = name
			finishRift(model)
			local cf, size = model:GetBoundingBox()
			model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
			model.Parent = rift
			if result ~= model then
				result:Destroy()
			end
			loaded += 1
		else
			table.insert(failed, `{name}: {result}`)
		end
	end
	-- pickaxe models (server builds the tools from them)
	local PickaxeAssets = require(game:GetService("ReplicatedStorage").Shared.Config.PickaxeAssets) :: any
	local pk = ServerStorage:FindFirstChild("PickaxeKit") or Instance.new("Folder")
	pk.Name = "PickaxeKit"
	pk.Parent = ServerStorage
	for name, id in PickaxeAssets.Models do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, id)
		if ok then
			local model = (result:FindFirstChildWhichIsA("Model") or result) :: Model
			local old = pk:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			model.Name = name
			for _, d in model:GetDescendants() do
				if d:IsA("PackageLink") then
					d:Destroy()
				elseif d:IsA("MeshPart") then
					local tagName = string.match(d.Name, "_(%w+)$") or ""
					d:SetAttribute("Tag", tagName)
					local paint = PickaxeAssets.Palette[name] and PickaxeAssets.Palette[name][tagName]
					if paint then
						d.Color = paint[1]
						d.Material = paint[2]
						d.Transparency = paint[3]
					end
					d.TextureID = ""
				end
			end
			model.Parent = pk
			if result ~= model then
				result:Destroy()
			end
			loaded += 1
		else
			table.insert(failed, `{name}: {result}`)
		end
	end
	-- the egg mesh is also needed on clients (hatch reveal), the rest of RiftKit stays server-side
	local eggSrc = rift:FindFirstChild("EggMesh")
	if eggSrc then
		local RS = game:GetService("ReplicatedStorage")
		local oldEgg = RS:FindFirstChild("EggMesh")
		if oldEgg then
			oldEgg:Destroy()
		end
		eggSrc:Clone().Parent = RS
	end
	-- creature models go to ReplicatedStorage so clients can render followers
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local CreatureAssets = require(ReplicatedStorage.Shared.Config.CreatureAssets) :: any
	local ck = ReplicatedStorage:FindFirstChild("CreatureKit") or Instance.new("Folder")
	ck.Name = "CreatureKit"
	ck.Parent = ReplicatedStorage
	for name, id in CreatureAssets.Ids do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, id)
		if ok then
			local model = (result:FindFirstChildWhichIsA("Model") or result) :: Model
			local old = ck:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			model.Name = name
			for _, d in model:GetDescendants() do
				if d:IsA("PackageLink") then
					d:Destroy()
				elseif d:IsA("MeshPart") then
					local tagName = string.match(d.Name, "_(%w+)$") or ""
					d:SetAttribute("Tag", tagName)
					local paint = CreatureAssets.paint(name, tagName)
					if paint then
						d.Color = paint[1]
						d.Material = paint[2]
						d.Transparency = paint[3]
					end
					d.TextureID = ""
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
				end
			end
			local cf, size = model:GetBoundingBox()
			model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
			model.Parent = ck
			if result ~= model then
				result:Destroy()
			end
			loaded += 1
		else
			table.insert(failed, `{name}: {result}`)
		end
	end
	return `kits loaded: {loaded}; failed: {#failed} {table.concat(failed, "; ")}`
end
