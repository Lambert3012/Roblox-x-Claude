--!strict
-- Builds one Rift Dive floor: a closed terrain cave carved as a winding chain of chambers, lit by
-- glowing crystal clusters, with the arrival point + EXTRACT gate at one end and the DEEPER gate at
-- the far end. Returns the spots the dive service needs (crystals, rocks, gates).

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dive = require(ReplicatedStorage.Shared.Config.Dive)
local builders = ServerStorage:WaitForChild("WorldBuilders")
local Kit = require(builders:WaitForChild("Kit")) :: any
local Decor = require(builders:WaitForChild("Decor")) :: any

local DiveRoom = {}

local terrain = workspace.Terrain
local SHELL = Vector3.new(250, 70, 250) -- solid rock block the cave is carved from
local SHELL_Y = 18 -- shell center above the floor

export type Room = {
	spawn: CFrame,
	extract: Vector3,
	deeper: Vector3,
	crystals: { { pos: Vector3, big: boolean } },
	floorSpots: { Vector3 }, -- open floor where rocks can fall
	nodes: { { pos: Vector3, r: number } },
	folder: Folder,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }

-- floor height under p (the floor is flat at origin.Y, mounds stick out of it)
local function ground(p: Vector3, origin: Vector3): Vector3?
	local hit = workspace:Raycast(Vector3.new(p.X, origin.Y + 20, p.Z), Vector3.new(0, -40, 0), rayParams)
	if hit and hit.Position.Y < origin.Y + 2.5 then
		return hit.Position
	end
	return nil
end

function DiveRoom.clear(origin: Vector3, folder: Instance?)
	if folder then
		folder:Destroy()
	end
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, SHELL_Y, 0)), SHELL + Vector3.new(8, 8, 8), Enum.Material.Air)
end

function DiveRoom.build(origin: Vector3, floor: number, seed: number, parent: Instance): Room
	local rng = Random.new(seed)
	local band = Dive.band(floor)
	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. floor
	folder.Parent = parent

	DiveRoom.clear(origin, nil)
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, SHELL_Y, 0)), SHELL, band.rock)

	-- chamber chain: west -> east, wandering in Z, bigger and longer on deeper floors
	local count = 5 + math.min(floor, 6) // 2
	local nodes = {}
	local x0 = -86
	local step = 172 / (count - 1)
	local z = rng:NextNumber(-20, 20)
	for i = 1, count do
		z = math.clamp(z + rng:NextNumber(-34, 34), -70, 70)
		local r = (i == 1 or i == count) and 19 or rng:NextNumber(18, 26)
		table.insert(nodes, { pos = origin + Vector3.new(x0 + (i - 1) * step, 0, z), r = r })
	end
	-- side pockets hanging off random middle chambers (crystals like to hide there)
	local pockets = {}
	for _ = 1, 2 + floor // 3 do
		local base = nodes[rng:NextInteger(2, count - 1)]
		local dir = rng:NextNumber() < 0.5 and -1 or 1
		local p = base.pos + Vector3.new(rng:NextNumber(-12, 12), 0, dir * rng:NextNumber(30, 40))
		if math.abs(p.Z - origin.Z) < 100 then
			table.insert(pockets, { pos = p, r = rng:NextNumber(13, 17), from = base })
		end
	end

	local function carve(p: Vector3, r: number)
		-- balls centered above the floor give a domed ceiling; the floor slab below flattens them
		terrain:FillBall(p + Vector3.new(0, r * 0.55, 0), r, Enum.Material.Air)
	end
	for i, n in nodes do
		carve(n.pos, n.r)
		if i < #nodes then
			local nx = nodes[i + 1]
			local d = (nx.pos - n.pos).Magnitude
			for k = 1, math.floor(d / 7) do
				local t = k / math.floor(d / 7)
				carve(n.pos:Lerp(nx.pos, t) + Vector3.new(0, 0, math.sin(t * math.pi) * rng:NextNumber(-6, 6)), math.min(n.r, nx.r) * 0.72)
			end
		end
	end
	for _, pk in pockets do
		carve(pk.pos, pk.r)
		for k = 1, 4 do
			carve(pk.from.pos:Lerp(pk.pos, k / 5), 11)
		end
	end
	task.wait()
	-- flat floor
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, -7, 0)), Vector3.new(SHELL.X, 14, SHELL.Z), band.floor)
	-- mounds and rock pillars break up the open space (never at the gates)
	for i = 2, #nodes - 1 do
		local n = nodes[i]
		for _ = 1, 2 do
			local p = n.pos + Vector3.new(rng:NextNumber(-1, 1) * n.r * 0.6, 0, rng:NextNumber(-1, 1) * n.r * 0.6)
			terrain:FillBall(p, rng:NextNumber(3, 5.5), band.rock)
		end
		if rng:NextNumber() < 0.6 then
			local p = n.pos + Vector3.new(rng:NextNumber(-1, 1) * n.r * 0.45, 0, rng:NextNumber(-1, 1) * n.r * 0.45)
			terrain:FillCylinder(CFrame.new(p + Vector3.new(0, 16, 0)), 34, rng:NextNumber(3, 4.5), band.rock)
			terrain:FillBall(p + Vector3.new(0, 1, 0), 6, band.rock)
		end
	end
	task.wait()

	-- gates
	local first, last = nodes[1], nodes[#nodes]
	local spawnPos = first.pos + Vector3.new(4, 4, 0)
	local toward = flat(nodes[2].pos - first.pos).Unit
	local spawnCf = CFrame.lookAt(spawnPos, spawnPos + toward)
	local extractPos = first.pos - toward * 11
	local deeperPos = last.pos + flat(last.pos - nodes[#nodes - 1].pos).Unit * 9
	local bandNext = Dive.band(floor + 1)
	local ex = Decor.riftGate(folder, CFrame.lookAt(extractPos, extractPos + toward), 5, Color3.fromRGB(120, 255, 160), Color3.fromRGB(220, 255, 230), Color3.fromRGB(70, 90, 80), "EXTRACT", "Bank your haul", nil)
	ex.Name = "ExtractGate"
	local back = flat(nodes[#nodes - 1].pos - last.pos).Unit
	local dg = Decor.riftGate(folder, CFrame.lookAt(deeperPos, deeperPos + back), 5, bandNext.light, bandNext.light:Lerp(Color3.new(1, 1, 1), 0.5), Color3.fromRGB(60, 50, 70), "DEEPER", `Floor {floor + 1}  ·  more loot, more danger`, nil)
	dg.Name = "DeeperGate"

	-- crystal spots spread through every chamber and pocket, away from gates and each other
	local crystals = {}
	local taken: { Vector3 } = { spawnPos }
	local function free(p: Vector3, minD: number): boolean
		-- keep crystals well away from the gates so mining never walks you into one by accident
		for _, g in { extractPos, deeperPos } do
			if (flat(g) - flat(p)).Magnitude < 17 then
				return false
			end
		end
		for _, q in taken do
			if (flat(q) - flat(p)).Magnitude < minD then
				return false
			end
		end
		return true
	end
	local areas = {}
	for i, n in nodes do
		if i > 1 then
			table.insert(areas, n)
		end
	end
	for _, pk in pockets do
		table.insert(areas, pk)
	end
	local want = Dive.crystalCount(floor, 1)
	local tries = 0
	while #crystals < want + 6 and tries < 400 do
		tries += 1
		local a = areas[rng:NextInteger(1, #areas)]
		local ang = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(0, a.r * 0.62)
		local p = a.pos + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
		if free(p, 9) then
			local g = ground(p, origin)
			if g then
				table.insert(taken, p)
				table.insert(crystals, { pos = g, big = rng:NextNumber() < 0.22 })
			end
		end
	end

	-- open floor spots for falling rocks (inside the chambers, not on the arrival point)
	local floorSpots = {}
	for i, n in nodes do
		for _ = 1, 6 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local p = n.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * rng:NextNumber(0, n.r * 0.7)
			local g = ground(p, origin)
			if g and (i > 1 or (flat(p) - flat(spawnPos)).Magnitude > 12) then
				table.insert(floorSpots, g)
			end
		end
	end

	-- mood: glowing crystal clusters along the walls, light pools, dust motes
	local deco = Instance.new("Folder")
	deco.Name = "Deco"
	deco.Parent = folder
	for i, n in nodes do
		for k = 1, 3 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local p = n.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (n.r * 0.92)
			local g = ground(p, origin) or p
			local cm = Decor.riftModel(k == 1 and "CrystalBig" or "CrystalSmall")
			if cm then
				cm:PivotTo(CFrame.new(g) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
				cm:ScaleTo(rng:NextNumber(0.9, 1.8))
				local col = band.light:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.3))
				for _, dd in cm:GetDescendants() do
					if dd:IsA("BasePart") then
						dd.CanCollide = false
						dd.CanQuery = false
						local t = dd:GetAttribute("Tag")
						if t == "Crystal" then
							dd.Color = col
							dd.Material = Enum.Material.Glass
							dd.Transparency = 0.08
						elseif t == "Core" then
							dd.Color = col:Lerp(Color3.new(1, 1, 1), 0.5)
							dd.Material = Enum.Material.Neon
						elseif t == "Rock" then
							dd.Color = Color3.fromRGB(70, 66, 84)
						end
					end
				end
				cm.Parent = deco
			end
		end
		local lp = Kit.part({ Name = "Glow", Size = Vector3.one, CFrame = CFrame.new(n.pos + Vector3.new(0, n.r * 0.9, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = deco })
		local l = Instance.new("PointLight")
		l.Color = band.light
		l.Range = n.r * 1.6
		l.Brightness = i == 1 and 1.4 or 0.9
		l.Parent = lp
		if i % 2 == 0 then
			Kit.rock(deco, (ground(n.pos + Vector3.new(n.r * 0.5, 0, -n.r * 0.4), origin) or n.pos), rng:NextNumber(1.6, 2.6), Color3.fromRGB(90, 84, 104), rng)
		end
	end
	Decor.motes(deco, origin + Vector3.new(0, 10, 0), Vector3.new(190, 16, 160), band.light, 18)

	return {
		spawn = spawnCf,
		extract = extractPos,
		deeper = deeperPos,
		crystals = crystals,
		floorSpots = floorSpots,
		nodes = nodes,
		folder = folder,
	}
end

return DiveRoom
