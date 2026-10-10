--!strict
-- (Re)loads the Blender nature kit into ServerStorage.NatureKit and finishes each model
-- (alpha textures, trunk/rock colours). Run in Edit via MCP:
--   require(game.ServerStorage.WorldBuilders:Clone().LoadKits)()

local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local NatureAssets = require(script.Parent.NatureAssets)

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
	return `kits loaded: {loaded}; failed: {#failed} {table.concat(failed, "; ")}`
end
