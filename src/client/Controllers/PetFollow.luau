--!strict
-- Renders every player's equipped creatures locally (from the "Pets" attribute) and moves them with a
-- smooth, collision-free follow. Purely visual: nothing here affects gameplay values.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CreatureVisual = require(ReplicatedStorage.Shared.CreatureVisual)

local PetFollow = {}

local MAX_PER_PLAYER = 6
local VISIBLE_DIST = 220

type Follower = { model: Model, id: string, cf: CFrame, phase: number, floating: boolean, groundY: number?, rayAt: number }
local followers: { [Player]: { Follower } } = {}
local folder: Folder

local function clear(p: Player)
	for _, f in followers[p] or {} do
		f.model:Destroy()
	end
	followers[p] = nil
end

local function rebuild(p: Player)
	local raw = p:GetAttribute("Pets")
	local ids = typeof(raw) == "string" and raw ~= "" and string.split(raw, ",") or {}
	local old = followers[p] or {}
	-- keep models whose id matches the slot to avoid flicker
	local list: { Follower } = {}
	for i = 1, math.min(#ids, MAX_PER_PLAYER) do
		local id = ids[i]
		local reuse = old[i]
		if reuse and reuse.id == id then
			list[i] = reuse
			old[i] = nil :: any
		else
			local m = CreatureVisual.build(id, 0.75)
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local start = root and root.CFrame or CFrame.new()
			m:PivotTo(start)
			m.Parent = folder
			list[i] = { model = m, id = id, cf = start, phase = math.random() * 6, floating = m:GetAttribute("Floating") == true, groundY = nil, rayAt = 0 }
		end
	end
	for _, f in old do
		if f then
			f.model:Destroy()
		end
	end
	followers[p] = list
end

local function slotOffset(i: number, n: number): Vector3
	-- one arc behind the player for up to 3, a second arc for more
	local row = i <= 3 and 0 or 1
	local inRow = row == 0 and math.min(n, 3) or (n - 3)
	local k = row == 0 and i or (i - 3)
	local spread = 3.4
	local x = (k - (inRow + 1) / 2) * spread
	local z = 5 + row * 3.6 + math.abs(x) * 0.25
	return Vector3.new(x, 0, z)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function refreshFilter()
	local list: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local crystals = workspace:FindFirstChild("Crystals")
	if crystals then
		table.insert(list, crystals)
	end
	rayParams.FilterDescendantsInstances = list
end

-- Ground under a point (pets walk on whatever is there: terrain, paths, bridges).
local function groundAt(x: number, z: number, fromY: number, fallback: number): number
	local hit = workspace:Raycast(Vector3.new(x, fromY + 6, z), Vector3.new(0, -30, 0), rayParams)
	return hit and hit.Position.Y or fallback
end

-- crystal positions by id (cached; crystals respawn with the same id)
local crystalCache: { [number]: Vector3 } = {}
local function crystalPos(id: any): Vector3?
	if typeof(id) ~= "number" then
		return nil
	end
	local cached = crystalCache[id]
	if cached then
		return cached
	end
	local folderC = workspace:FindFirstChild("Crystals")
	if folderC then
		for _, m in folderC:GetChildren() do
			if m:GetAttribute("CrystalId") == id then
				local pos = (m :: Model):GetPivot().Position
				crystalCache[id] = pos
				return pos
			end
		end
	end
	return nil
end

local function step(dt: number)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local t = os.clock()
	local alpha = 1 - math.exp(-dt * 7)
	for p, list in followers do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum then
			for _, f in list do
				f.model.Parent = nil
			end
			continue
		end
		local visible = (root.Position - camPos).Magnitude < VISIBLE_DIST
		local groundY = root.Position.Y - (hum.HipHeight + root.Size.Y / 2)
		local moving = root.AssemblyLinearVelocity.Magnitude > 2
		local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local facing = flat.Magnitude > 0.01 and CFrame.lookAt(Vector3.zero, flat.Unit) or CFrame.new()
		for i, f in list do
			if not visible then
				f.model.Parent = nil
				continue
			end
			if f.model.Parent ~= folder then
				f.model.Parent = folder
			end
			local off = facing:VectorToWorldSpace(slotOffset(i, #list))
			local center = root.Position
			-- mining: pets surround the owner's target crystal and pounce on it
			local target = crystalPos(p:GetAttribute("PetTarget"))
			local attacking = target ~= nil and (target - root.Position).Magnitude < 40
			if attacking then
				local a = (i / #list) * math.pi * 2 + t * 0.6
				local r = 4.2 + math.sin(t * 9 + f.phase) * 1.1 -- lunge in and out
				off = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				center = target :: Vector3
			end
			if t - f.rayAt > 0.12 then
				f.rayAt = t
				f.groundY = groundAt(center.X + off.X, center.Z + off.Z, root.Position.Y, groundY)
			end
			local y = f.groundY or groundY
			if f.floating then
				y += 1.6 + math.sin(t * 2 + f.phase) * 0.35
			elseif attacking then
				y += math.abs(math.sin(t * 9 + f.phase)) * 1.4
			elseif moving then
				y += math.abs(math.sin(t * 9 + f.phase)) * 0.45
			end
			local targetPos = Vector3.new(center.X + off.X, y, center.Z + off.Z)
			local pos = f.cf.Position:Lerp(targetPos, alpha)
			-- snap if far behind (teleports, respawns)
			if (pos - targetPos).Magnitude > 40 then
				pos = targetPos
			end
			local lookAt = attacking and Vector3.new(center.X, pos.Y, center.Z) or (moving and (pos + flat) or Vector3.new(root.Position.X, pos.Y, root.Position.Z))
			local dir = (lookAt - pos) * Vector3.new(1, 0, 1)
			local rot = dir.Magnitude > 0.05 and CFrame.lookAt(pos, pos + dir) or (f.cf - f.cf.Position + pos)
			-- creatures face -Z, lookAt faces -Z: matching
			f.cf = f.cf:Lerp(rot, alpha)
			f.cf = CFrame.new(pos) * (f.cf - f.cf.Position)
			f.model:PivotTo(f.cf)
		end
	end
end

local function watch(p: Player)
	p:GetAttributeChangedSignal("Pets"):Connect(function()
		rebuild(p)
	end)
	rebuild(p)
end

-- The model following `p` in equipped slot `slot` (nil if not rendered).
function PetFollow.modelFor(p: Player, slot: number): Model?
	local list = followers[p]
	local f = list and list[slot]
	return f and f.model
end

function PetFollow.start()
	folder = Instance.new("Folder")
	folder.Name = "ClientPets"
	folder.Parent = workspace
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(clear)
	refreshFilter()
	task.spawn(function()
		while true do
			task.wait(2)
			refreshFilter()
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return PetFollow
