--!strict
-- Gives every player the Rift Pick (visible to everyone). Mining logic lives in CrystalService;
-- the tool itself is only the visible pick and the input source on the client.

local StarterPack = game:GetService("StarterPack")

local ToolService = {}

local function part(props: { [string]: any }, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.CanCollide = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

-- Smooth Blender pick (ServerStorage.RiftKit.RiftPick): all MeshParts welded to the wooden handle.
local function meshPick(): Tool?
	local kit = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild("RiftPick")
	if not src then
		return nil
	end
	local model = src:Clone() :: Model
	model:ScaleTo(0.72)
	local handle: MeshPart? = nil
	for _, p in model:GetDescendants() do
		if p:IsA("MeshPart") and p:GetAttribute("Tag") == "Wood" then
			handle = p
		end
	end
	if not handle then
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = "Rift Pick"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Click or tap crystals to mine"
	for _, p in model:GetDescendants() do
		if p:IsA("MeshPart") then
			p.Anchored = false
			p.CanCollide = false
			p.Massless = true
			if p ~= handle then
				local w = Instance.new("WeldConstraint")
				w.Part0 = handle
				w.Part1 = p
				w.Parent = handle
			end
			p.Parent = tool
		end
	end
	handle.Name = "Handle"
	-- hold near the bottom of the handle; the head points up
	tool.Grip = CFrame.new(0, -handle.Size.Y * 0.32, 0)
	model:Destroy()
	return tool
end


function ToolService.makePick(): Tool
	local mesh = meshPick()
	if mesh then
		return mesh
	end
	local tool = Instance.new("Tool")
	tool.Name = "Rift Pick"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Click or tap crystals to mine"
	tool.Grip = CFrame.new(0, -1.1, 0)
	local handle = part({ Name = "Handle", Size = Vector3.new(0.35, 3.4, 0.35), Color = Color3.fromRGB(140, 95, 60), Material = Enum.Material.Wood }, tool)
	local top = handle.CFrame * CFrame.new(0, 1.55, 0)
	local head = part({ Name = "Head", Size = Vector3.new(0.5, 0.5, 2.8), CFrame = top, Color = Color3.fromRGB(110, 110, 130), Material = Enum.Material.Metal }, tool)
	weld(handle, head)
	for side = -1, 1, 2 do
		local tip = part({ Name = "Tip", Size = Vector3.new(0.42, 0.42, 0.9), CFrame = top * CFrame.new(0, -0.15 * 0, side * 1.6) * CFrame.Angles(side * 0.35, 0, 0), Color = Color3.fromRGB(120, 235, 255), Material = Enum.Material.Neon }, tool)
		weld(handle, tip)
	end
	local gem = part({ Name = "Gem", Size = Vector3.new(0.55, 0.55, 0.55), CFrame = top * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color = Color3.fromRGB(255, 120, 220), Material = Enum.Material.Neon }, tool)
	weld(handle, gem)
	local grip = part({ Name = "Wrap", Size = Vector3.new(0.42, 0.9, 0.42), CFrame = handle.CFrame * CFrame.new(0, -1.0, 0), Color = Color3.fromRGB(70, 50, 110), Material = Enum.Material.Fabric }, tool)
	weld(handle, grip)
	return tool
end

function ToolService.start()
	if not StarterPack:FindFirstChild("Rift Pick") then
		ToolService.makePick().Parent = StarterPack
	end
end

return ToolService
