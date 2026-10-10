--!strict
-- Gives every player the Rift Pick (visible to everyone). Mining logic lives in CrystalService;
-- the tool itself is only the visible pick and the input source on the client.

local StarterPack = game:GetService("StarterPack")

local PickaxeAssets = require(game:GetService("ReplicatedStorage").Shared.Config.PickaxeAssets)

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

-- Pickaxe tool from ServerStorage.PickaxeKit[id] (falls back to the Rift kit pick).
local function meshPick(id: string?): Tool?
	local kit = game:GetService("ServerStorage"):FindFirstChild("PickaxeKit")
	local src = kit and kit:FindFirstChild(id or "Rift")
	local scale = 0.72
	if not src then
		local rk = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
		src = rk and rk:FindFirstChild("RiftPick")
	end
	if not src then
		return nil
	end
	local model = src:Clone() :: Model
	model:ScaleTo(scale)
	local handle: MeshPart? = nil
	local head: MeshPart? = nil
	for _, p in model:GetDescendants() do
		if p:IsA("MeshPart") then
			local t = p:GetAttribute("Tag")
			if t == "Handle" or t == "Wood" then
				handle = p
			elseif (t == "Head" or t == "Crystal") and (not head or p.Size.Magnitude > head.Size.Magnitude) then
				head = p
			end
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
	tool:SetAttribute("PickId", id or "Rift")
	for _, p in model:GetDescendants() do
		if p:IsA("MeshPart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.Massless = true
			if p ~= handle then
				local w = Instance.new("WeldConstraint")
				w.Part0 = handle
				w.Part1 = p
				w.Parent = handle
			end
			p.Parent = tool
			if id == "Rainbow" and (p:GetAttribute("Tag") == "Head" or p:GetAttribute("Tag") == "Gem") then
				p:AddTag("RainbowPart")
			end
		end
	end
	-- signature particle on the head
	local fx = PickaxeAssets.Fx[id or ""]
	if fx and head then
		local att = Instance.new("Attachment")
		att.Parent = head
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = fx[4]
		pe.Color = ColorSequence.new(fx[1], fx[2])
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, id == "Magma" and 0.7 or 0.35), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.4, 0.9)
		pe.Rate = fx[3]
		pe.Speed = NumberRange.new(0.5, 2)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Acceleration = id == "Magma" and Vector3.new(0, 4, 0) or Vector3.zero
		pe.LockedToPart = false
		pe.Parent = att
		local l = Instance.new("PointLight")
		l.Color = fx[1]
		l.Range = 8
		l.Brightness = 0.8
		l.Parent = att
	end
	handle.Name = "Handle"
	tool.Grip = CFrame.new(0, -handle.Size.Y * 0.32, 0) * CFrame.Angles(0, math.rad(90), 0)
	model:Destroy()
	return tool
end

-- Swaps the player's pick for the given pickaxe (keeps it equipped if it was in hand).
function ToolService.give(player: Player, id: string)
	local char = player.Character
	local bp = player:FindFirstChild("Backpack")
	local wasEquipped = char ~= nil and char:FindFirstChild("Rift Pick") ~= nil
	for _, container in { char, bp, player:FindFirstChild("StarterGear") } do
		local old = container and container:FindFirstChild("Rift Pick")
		if old then
			old:Destroy()
		end
	end
	local tool = meshPick(id) or ToolService.makePick()
	local gear = tool:Clone()
	gear.Parent = player:FindFirstChild("StarterGear")
	if wasEquipped and char then
		tool.Parent = char
	else
		tool.Parent = bp
	end
end

function ToolService.makePick(): Tool
	local mesh = meshPick("Rift")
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
