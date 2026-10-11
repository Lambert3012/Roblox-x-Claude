--!strict
-- Builds one Rift Dive floor: a closed terrain cave carved from a graph of chambers (nodes) and
-- tunnels (links), lit by glowing crystal clusters. Layouts:
--   chain  - a winding row of chambers (always floor 1, the tutorial shape)
--   hub    - one big central cavern with side chambers; DEEPER hides in one of them
--   loop   - a ring of chambers around a solid rock core: two ways to the far side
--   arena  - boss floors: arrival -> tunnel -> huge round arena -> sealed DEEPER chamber
-- Features rolled on top: a chasm (pit with narrow rock bridges) and a crystal-sealed treasure
-- vault. Returns everything the dive service needs (gates, crystal / monster / heal spots, pits).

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
local LIMIT = 104 -- chambers stay this far inside the shell (x/z from the origin)

type Node = { pos: Vector3, r: number }
type Link = { a: number, b: number, w: number? } -- w: tunnel width factor

export type Pit = { center: Vector3, along: Vector3, halfLen: number, halfWidth: number }
export type Vault = { wall: CFrame, chest: Vector3, seal: Model }

export type Room = {
	layout: string,
	spawn: CFrame,
	extract: Vector3,
	deeper: Vector3,
	crystals: { { pos: Vector3, big: boolean } },
	floorSpots: { Vector3 }, -- open floor where rocks can fall
	nodes: { Node },
	folder: Folder,
	mobSpots: { Vector3 }, -- where regular monsters start (never in the arrival chamber)
	bossSpot: Vector3?,
	healSpots: { Vector3 },
	pits: { Pit },
	vault: Vault?,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unit(v: Vector3): Vector3
	v = flat(v)
	return if v.Magnitude > 1e-3 then v.Unit else Vector3.new(1, 0, 0)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }

-- floor height under p (the floor is flat at origin.Y, mounds stick out of it, pits drop below)
local function ground(p: Vector3, origin: Vector3): Vector3?
	local hit = workspace:Raycast(Vector3.new(p.X, origin.Y + 20, p.Z), Vector3.new(0, -40, 0), rayParams)
	if hit and hit.Position.Y < origin.Y + 2.5 and hit.Position.Y > origin.Y - 2 then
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

-- Layouts ----------------------------------------------------------------------------------------
-- Each returns nodes, links, the start node index and the goal (DEEPER) node index.

local function layoutChain(rng: Random, origin: Vector3, floor: number): ({ Node }, { Link }, number, number)
	local nodes: { Node } = {}
	local links: { Link } = {}
	local count = 5 + math.min(floor, 6) // 2
	local x0 = -86
	local step = 172 / (count - 1)
	local z = rng:NextNumber(-20, 20)
	for i = 1, count do
		z = math.clamp(z + rng:NextNumber(-34, 34), -70, 70)
		local r = (i == 1 or i == count) and 19 or rng:NextNumber(18, 26)
		table.insert(nodes, { pos = origin + Vector3.new(x0 + (i - 1) * step, 0, z), r = r })
		if i > 1 then
			table.insert(links, { a = i - 1, b = i })
		end
	end
	return nodes, links, 1, count
end

local function layoutHub(rng: Random, origin: Vector3, _floor: number): ({ Node }, { Link }, number, number)
	local z = rng:NextNumber(-25, 25)
	local nodes: { Node } = {
		{ pos = origin + Vector3.new(-92, 0, z), r = 18 }, -- 1 arrival
		{ pos = origin + Vector3.new(-58, 0, z * 0.5), r = 14 }, -- 2 entry tunnel chamber
		{ pos = origin + Vector3.new(8, 0, 0), r = 27 }, -- 3 the hub
	}
	local links: { Link } = { { a = 1, b = 2 }, { a = 2, b = 3, w = 1.1 } }
	-- side chambers around the hub (never towards the arrival)
	local dirs = { -70, -35, 0, 35, 70, 110, -110 }
	local picks = {}
	while #picks < 4 do
		local d = dirs[rng:NextInteger(1, #dirs)]
		if not table.find(picks, d) then
			table.insert(picks, d)
		end
	end
	for _, deg in picks do
		local a = math.rad(deg)
		local dist = rng:NextNumber(62, 76)
		local p = origin + Vector3.new(8 + math.cos(a) * dist, 0, math.sin(a) * dist)
		p = Vector3.new(math.clamp(p.X - origin.X, -LIMIT + 20, LIMIT - 20) + origin.X, origin.Y, math.clamp(p.Z - origin.Z, -LIMIT + 20, LIMIT - 20) + origin.Z)
		table.insert(nodes, { pos = p, r = rng:NextNumber(16, 21) })
		table.insert(links, { a = 3, b = #nodes })
	end
	-- DEEPER hides in a random side chamber
	return nodes, links, 1, rng:NextInteger(4, #nodes)
end

local function layoutLoop(rng: Random, origin: Vector3, _floor: number): ({ Node }, { Link }, number, number)
	local nodes: { Node } = {}
	local links: { Link } = {}
	local n = 8
	local R = 64
	for k = 0, n - 1 do
		-- k = 0 is the west (arrival), k = n/2 the east (DEEPER)
		local a = math.pi + k / n * math.pi * 2
		local rr = R + rng:NextNumber(-8, 8)
		table.insert(nodes, { pos = origin + Vector3.new(math.cos(a) * rr, 0, math.sin(a) * rr), r = (k == 0 or k == n / 2) and 19 or rng:NextNumber(16, 21) })
		if k > 0 then
			table.insert(links, { a = k, b = k + 1 })
		end
	end
	table.insert(links, { a = n, b = 1 })
	return nodes, links, 1, n // 2 + 1
end

local function layoutArena(rng: Random, origin: Vector3, _floor: number): ({ Node }, { Link }, number, number)
	local z = rng:NextNumber(-10, 10)
	local nodes: { Node } = {
		{ pos = origin + Vector3.new(-92, 0, z), r = 18 },
		{ pos = origin + Vector3.new(-62, 0, z * 0.5), r = 15 },
		{ pos = origin + Vector3.new(4, 0, 0), r = 30 },
		{ pos = origin + Vector3.new(90, 0, -z), r = 18 },
	}
	return nodes, { { a = 1, b = 2 }, { a = 2, b = 3 }, { a = 3, b = 4 } }, 1, 4
end

local LAYOUTS = { chain = layoutChain, hub = layoutHub, loop = layoutLoop, arena = layoutArena }

local function pickLayout(rng: Random, floor: number): string
	if Dive.isBossFloor(floor) then
		return "arena"
	elseif floor == 1 then
		return "chain"
	end
	local r = rng:NextNumber()
	return if r < 0.38 then "chain" elseif r < 0.7 then "hub" else "loop"
end

-- Build --------------------------------------------------------------------------------------------

function DiveRoom.build(origin: Vector3, floor: number, seed: number, parent: Instance, forceLayout: string?): Room
	local rng = Random.new(seed)
	local band = Dive.band(floor)
	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. floor
	folder.Parent = parent

	DiveRoom.clear(origin, nil)
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, SHELL_Y, 0)), SHELL, band.rock)

	local layout = if Dive.isBossFloor(floor) then "arena" else forceLayout or pickLayout(rng, floor)
	local nodes, links, startI, goalI = LAYOUTS[layout](rng, origin, floor)
	local boss = layout == "arena"
	local arena: Vector3? = if boss then nodes[3].pos else nil
	local hubCenter: Vector3? = if layout == "hub" then nodes[3].pos else nil

	local neighbors: { [number]: { number } } = {}
	for _, l in links do
		neighbors[l.a] = neighbors[l.a] or {}
		neighbors[l.b] = neighbors[l.b] or {}
		table.insert(neighbors[l.a], l.b)
		table.insert(neighbors[l.b], l.a)
	end
	local function inward(i: number): Vector3
		local sum = Vector3.zero
		for _, j in neighbors[i] or {} do
			sum += unit(nodes[j].pos - nodes[i].pos)
		end
		return unit(sum)
	end

	-- side pockets (crystals like to hide there) + maybe a sealed treasure vault
	local pockets: { { pos: Vector3, r: number, from: Node } } = {}
	local vaultPlan: { pos: Vector3, from: Node, dir: Vector3 }? = nil
	local function pocketSpot(base: Node, dist: number): (Vector3?, Vector3)
		for _ = 1, 6 do
			local a = rng:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local p = base.pos + dir * dist
			local rel = p - origin
			if math.abs(rel.X) < LIMIT - 12 and math.abs(rel.Z) < LIMIT - 12 then
				-- not on top of another chamber
				local clear = true
				for _, n in nodes do
					if n ~= base and (flat(n.pos) - flat(p)).Magnitude < n.r + 14 then
						clear = false
					end
				end
				if clear then
					return p, dir
				end
			end
		end
		return nil, Vector3.zero
	end
	if not boss then
		local middle = {}
		for i in nodes do
			if i ~= startI and i ~= goalI then
				table.insert(middle, i)
			end
		end
		for _ = 1, 2 + floor // 3 do
			local base = nodes[middle[rng:NextInteger(1, #middle)]]
			local p = pocketSpot(base, base.r + rng:NextNumber(12, 18))
			if p then
				table.insert(pockets, { pos = p, r = rng:NextNumber(12, 16), from = base })
			end
		end
		if floor >= 2 and rng:NextNumber() < Dive.VAULT_CHANCE then
			local base = nodes[middle[rng:NextInteger(1, #middle)]]
			local p, dir = pocketSpot(base, base.r + 17)
			if p then
				vaultPlan = { pos = p, from = base, dir = dir }
			end
		end
	end

	local function carve(p: Vector3, r: number)
		-- balls centered above the floor give a domed ceiling; the floor slab below flattens them
		terrain:FillBall(p + Vector3.new(0, r * 0.55, 0), r, Enum.Material.Air)
	end
	for _, n in nodes do
		carve(n.pos, n.r)
	end
	for _, l in links do
		local a, b = nodes[l.a], nodes[l.b]
		local d = (b.pos - a.pos).Magnitude
		local steps = math.max(1, math.floor(d / 7))
		local wobble = rng:NextNumber(-6, 6)
		for k = 1, steps do
			local t = k / steps
			local side = unit(b.pos - a.pos):Cross(Vector3.yAxis)
			carve(a.pos:Lerp(b.pos, t) + side * math.sin(t * math.pi) * wobble, math.min(a.r, b.r) * 0.72 * (l.w or 1))
		end
	end
	for _, pk in pockets do
		carve(pk.pos, pk.r)
		for k = 1, 4 do
			carve(pk.from.pos:Lerp(pk.pos, k / 5), 10)
		end
	end
	if vaultPlan then
		carve(vaultPlan.pos, 11)
		-- a narrow neck the crystal seal plugs
		for k = 1, 6 do
			carve(vaultPlan.from.pos:Lerp(vaultPlan.pos, 0.35 + k * 0.1), 6.5)
		end
	end
	if arena then
		-- widen the arena with a ring of domes (the ceiling stays inside the shell)
		for k = 1, 8 do
			local a = k / 8 * math.pi * 2
			carve(arena + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22), 21)
		end
	end
	if hubCenter then
		for k = 1, 6 do
			local a = k / 6 * math.pi * 2
			carve(hubCenter + Vector3.new(math.cos(a) * 15, 0, math.sin(a) * 15), 19)
		end
	end
	task.wait()
	-- flat floor
	terrain:FillBlock(CFrame.new(origin + Vector3.new(0, -7, 0)), Vector3.new(SHELL.X, 14, SHELL.Z), band.floor)

	-- chasm: a deep trench across one tunnel with one or two narrow rock bridges
	local pits: { Pit } = {}
	if not boss and floor >= 2 and rng:NextNumber() < Dive.CHASM_CHANCE then
		local candidates = {}
		for _, l in links do
			if l.a ~= startI and l.b ~= startI and l.a ~= goalI and l.b ~= goalI and (nodes[l.a].pos - nodes[l.b].pos).Magnitude > 34 then
				table.insert(candidates, l)
			end
		end
		local l = candidates[rng:NextInteger(1, math.max(#candidates, 1))]
		if l then
			local a, b = nodes[l.a].pos, nodes[l.b].pos
			local along = unit(b - a)
			local mid = a:Lerp(b, 0.5)
			local halfLen, halfWidth = 7, 22
			local cf = CFrame.lookAt(mid, mid + along) -- local Z = -along, local X = across
			terrain:FillBlock(cf * CFrame.new(0, -8, 0), Vector3.new(halfWidth * 2, 16, halfLen * 2), Enum.Material.Air)
			terrain:FillBlock(cf * CFrame.new(0, -15, 0), Vector3.new(halfWidth * 2, 3, halfLen * 2), band.pit)
			local twin = rng:NextNumber() < 0.5
			for _, off in twin and { -6, 6 } or { 0 } do
				terrain:FillBlock(cf * CFrame.new(off, -2.5, 0), Vector3.new(twin and 5 or 7, 5, halfLen * 2 + 4), band.floor)
			end
			table.insert(pits, { center = mid, along = along, halfLen = halfLen + 0.5, halfWidth = halfWidth })
			-- glow from below so the drop reads as dangerous
			for k = -2, 2 do
				local lp = Kit.part({ Name = "PitGlow", Size = Vector3.one, CFrame = cf * CFrame.new(k * 8, -11, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = folder })
				local pl = Instance.new("PointLight")
				pl.Color = band.pitGlow
				pl.Range = 16
				pl.Brightness = 1.6
				pl.Parent = lp
			end
		end
	end
	local function inPit(p: Vector3, margin: number): boolean
		for _, pit in pits do
			local rel = flat(p - pit.center)
			local across = pit.along:Cross(Vector3.yAxis)
			if math.abs(rel:Dot(pit.along)) < pit.halfLen + margin and math.abs(rel:Dot(across)) < pit.halfWidth then
				return true
			end
		end
		return false
	end

	-- arena cover: four pillars on a ring, the middle stays open for the boss
	if arena then
		for k = 1, 4 do
			local a = k / 4 * math.pi * 2 + math.pi / 4
			local p = arena + Vector3.new(math.cos(a) * 27, 0, math.sin(a) * 27)
			terrain:FillCylinder(CFrame.new(p + Vector3.new(0, 18, 0)), 38, 4.2, band.rock)
			terrain:FillBall(p + Vector3.new(0, 1, 0), 7, band.rock)
		end
	end
	-- the hub's centrepiece: a crystal-crowned rock spire
	if hubCenter then
		terrain:FillCylinder(CFrame.new(hubCenter + Vector3.new(0, 20, 0)), 42, 5, band.rock)
		terrain:FillBall(hubCenter + Vector3.new(0, 2, 0), 8, band.rock)
	end
	-- mounds and rock pillars break up the open space (never at the gates)
	if not boss then
		for i, n in nodes do
			if i == startI or i == goalI or (hubCenter and n.pos == hubCenter) then
				continue
			end
			for _ = 1, 2 do
				local p = n.pos + Vector3.new(rng:NextNumber(-1, 1) * n.r * 0.6, 0, rng:NextNumber(-1, 1) * n.r * 0.6)
				if not inPit(p, 6) then
					terrain:FillBall(p, rng:NextNumber(3, 5.5), band.rock)
				end
			end
			if rng:NextNumber() < 0.55 then
				local p = n.pos + Vector3.new(rng:NextNumber(-1, 1) * n.r * 0.45, 0, rng:NextNumber(-1, 1) * n.r * 0.45)
				if not inPit(p, 8) then
					terrain:FillCylinder(CFrame.new(p + Vector3.new(0, 16, 0)), 34, rng:NextNumber(3, 4.5), band.rock)
					terrain:FillBall(p + Vector3.new(0, 1, 0), 6, band.rock)
				end
			end
		end
	end
	task.wait()

	-- gates
	local first, last = nodes[startI], nodes[goalI]
	local toward = inward(startI)
	local spawnPos = first.pos + toward * 4 + Vector3.new(0, 4, 0)
	local spawnCf = CFrame.lookAt(spawnPos, spawnPos + toward)
	local extractPos = first.pos - toward * 11
	local out = -inward(goalI)
	local deeperPos = last.pos + out * 9
	local bandNext = Dive.band(floor + 1)
	local ex = Decor.riftGate(folder, CFrame.lookAt(extractPos, extractPos + toward), 5, Color3.fromRGB(120, 255, 160), Color3.fromRGB(220, 255, 230), Color3.fromRGB(70, 90, 80), "EXTRACT", "Bank your haul", nil)
	ex.Name = "ExtractGate"
	local dg = Decor.riftGate(folder, CFrame.lookAt(deeperPos, deeperPos - out), 5, bandNext.light, bandNext.light:Lerp(Color3.new(1, 1, 1), 0.5), Color3.fromRGB(60, 50, 70), "DEEPER", `Floor {floor + 1}  ·  more loot, more danger`, nil)
	dg.Name = "DeeperGate"
	if boss then
		-- sealed until the boss falls (DiveService removes the seal)
		local gcf = CFrame.lookAt(deeperPos, deeperPos - out)
		local seal = Kit.part({ Name = "Seal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 12, 12), CFrame = gcf * CFrame.new(0, 7.4, 0) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(255, 60, 90), Material = Enum.Material.ForceField, Transparency = 0.1, CanCollide = true, Parent = dg })
		Kit.label(seal, "SEALED - defeat the boss", Vector2.new(18, 3), Vector3.new(0, 8, 0), Color3.fromRGB(255, 120, 140), 120)
	end

	-- crystal spots spread through every chamber and pocket, away from gates, pits and each other
	local crystals = {}
	local taken: { Vector3 } = { spawnPos }
	local function free(p: Vector3, minD: number): boolean
		-- keep crystals well away from the gates so mining never walks you into one by accident
		for _, g in { extractPos, deeperPos } do
			if (flat(g) - flat(p)).Magnitude < 17 then
				return false
			end
		end
		-- the middle of a boss arena belongs to the boss; the hub spire is solid rock
		if arena and (flat(arena) - flat(p)).Magnitude < 20 then
			return false
		end
		if hubCenter and (flat(hubCenter) - flat(p)).Magnitude < 12 then
			return false
		end
		if inPit(p, 4) then
			return false
		end
		if vaultPlan and (flat(vaultPlan.pos) - flat(p)).Magnitude < 16 then
			return false -- the vault holds a chest, not crystals
		end
		for _, q in taken do
			if (flat(q) - flat(p)).Magnitude < minD then
				return false
			end
		end
		return true
	end
	local areas: { { pos: Vector3, r: number } } = {}
	for i, n in nodes do
		if i ~= startI then
			table.insert(areas, n)
		end
	end
	for _, pk in pockets do
		table.insert(areas, pk)
	end
	local want = Dive.crystalCount(floor, 1)
	local tries = 0
	while #crystals < want + 6 and tries < 500 do
		tries += 1
		local a = areas[rng:NextInteger(1, #areas)]
		local ang = rng:NextNumber(0, math.pi * 2)
		-- boss arena / hub: crystals ring the outer edge (the widened part)
		local d = if (arena and a.pos == arena) or (hubCenter and a.pos == hubCenter) then rng:NextNumber(16, 31) else rng:NextNumber(0, a.r * 0.62)
		local p = a.pos + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
		if free(p, 9) then
			local g = ground(p, origin)
			if g then
				table.insert(taken, p)
				table.insert(crystals, { pos = g, big = rng:NextNumber() < 0.22 })
			end
		end
	end

	-- open floor spots for falling rocks (inside the chambers, not on the arrival point or a pit)
	local floorSpots = {}
	for i, n in nodes do
		for _ = 1, 6 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local p = n.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * rng:NextNumber(0, n.r * 0.7)
			local g = ground(p, origin)
			if g and not inPit(p, 2) and (i ~= startI or (flat(p) - flat(spawnPos)).Magnitude > 12) then
				table.insert(floorSpots, g)
			end
		end
	end

	-- mood: glowing crystal clusters along the walls, stalactites, light pools, dust motes
	local deco = Instance.new("Folder")
	deco.Name = "Deco"
	deco.Parent = folder
	local function cluster(at: Vector3, big: boolean, scale: number)
		local cm = Decor.riftModel(big and "CrystalBig" or "CrystalSmall")
		if not cm then
			return
		end
		cm:PivotTo(CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
		cm:ScaleTo(scale)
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
	for i, n in nodes do
		for k = 1, 3 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local p = n.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (n.r * 0.92)
			if not inPit(p, 3) then
				cluster(ground(p, origin) or p, k == 1, rng:NextNumber(0.9, 1.8))
			end
		end
		-- stalactites hang from the dome
		for _ = 1, 3 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local d = rng:NextNumber(0, n.r * 0.6)
			local top = n.pos + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
			local hit = workspace:Raycast(top + Vector3.new(0, 6, 0), Vector3.new(0, 60, 0), rayParams)
			if hit then
				local len = rng:NextNumber(3, 7)
				Kit.part({ Name = "Stalactite", Size = Vector3.new(len * 0.35, len, len * 0.35), CFrame = CFrame.new(hit.Position - Vector3.new(0, len / 2 - 0.5, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = band.light:Lerp(Color3.fromRGB(40, 36, 56), 0.55), Material = Enum.Material.Glass, Transparency = 0.15, CanCollide = false, CanQuery = false, CastShadow = false, Parent = deco })
			end
		end
		local lp = Kit.part({ Name = "Glow", Size = Vector3.one, CFrame = CFrame.new(n.pos + Vector3.new(0, n.r * 0.9, 0)), Transparency = 1, CanCollide = false, CanQuery = false, Parent = deco })
		local l = Instance.new("PointLight")
		l.Color = band.light
		l.Range = n.r * 1.6
		l.Brightness = i == startI and 1.4 or 0.9
		l.Parent = lp
		if i % 2 == 0 and not inPit(n.pos + Vector3.new(n.r * 0.5, 0, -n.r * 0.4), 3) then
			Kit.rock(deco, (ground(n.pos + Vector3.new(n.r * 0.5, 0, -n.r * 0.4), origin) or n.pos), rng:NextNumber(1.6, 2.6), Color3.fromRGB(90, 84, 104), rng)
		end
	end
	if hubCenter then
		-- crown of big crystals around the spire
		for k = 1, 5 do
			local a = k / 5 * math.pi * 2
			cluster(ground(hubCenter + Vector3.new(math.cos(a) * 8, 0, math.sin(a) * 8), origin) or hubCenter, true, rng:NextNumber(1.6, 2.2))
		end
	end
	Decor.motes(deco, origin + Vector3.new(0, 10, 0), Vector3.new(190, 16, 190), band.light, 18)

	-- Life Blooms: boss arenas get one between each pair of pillars, other floors scatter them
	local healSpots = {}
	if arena then
		for k = 1, Dive.healCount(floor) do
			local a = k / 4 * math.pi * 2
			local g = ground(arena + Vector3.new(math.cos(a) * 30, 0, math.sin(a) * 30), origin)
			if g then
				table.insert(healSpots, g)
			end
		end
	else
		local tries2 = 0
		while #healSpots < Dive.healCount(floor) and tries2 < 120 do
			tries2 += 1
			local a = areas[rng:NextInteger(1, #areas)]
			local ang = rng:NextNumber(0, math.pi * 2)
			local p = a.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * rng:NextNumber(0, a.r * 0.6)
			if free(p, 8) then
				local g = ground(p, origin)
				if g then
					table.insert(taken, p)
					table.insert(healSpots, g)
				end
			end
		end
	end
	local mobSpots = {}
	for i, n in nodes do
		-- monsters start away from the arrival chamber and its neighbours
		if i ~= startI and not table.find(neighbors[startI] or {}, i) then
			for _ = 1, 2 do
				local ang = rng:NextNumber(0, math.pi * 2)
				local p = n.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * n.r * 0.4
				if not inPit(p, 3) then
					table.insert(mobSpots, ground(p, origin) or n.pos)
				end
			end
		end
	end
	for _, pk in pockets do
		table.insert(mobSpots, ground(pk.pos, origin) or pk.pos)
	end

	local vault: Vault? = nil
	if vaultPlan then
		local dir = unit(vaultPlan.pos - vaultPlan.from.pos)
		local neck = vaultPlan.from.pos:Lerp(vaultPlan.pos, 0.62)
		local wallCf = CFrame.lookAt(neck, neck + dir)
		-- the seal: an invisible hitbox plugging the neck, grown over with golden crystal clusters
		local seal = Instance.new("Model")
		seal.Name = "VaultSeal"
		local hit = Instance.new("Part")
		hit.Name = "Hitbox"
		hit.Size = Vector3.new(15, 13, 3)
		hit.CFrame = wallCf * CFrame.new(0, 6.5, 0)
		hit.Transparency = 1
		hit.Anchored = true
		hit.CanCollide = true
		hit.CanQuery = true
		hit.Parent = seal
		local gold = Color3.fromRGB(255, 205, 90)
		for k, spec in { { -4.5, 1.5, false }, { 0, 2.3, true }, { 4.5, 1.6, false }, { -2.2, 1.1, false }, { 2.4, 1.2, false } } do
			local cm = Decor.riftModel(spec[3] and "CrystalBig" or "CrystalSmall")
			if cm then
				cm:PivotTo(wallCf * CFrame.new(spec[1], 0, (k % 2) * 0.8 - 0.4) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
				cm:ScaleTo(spec[2])
				for _, dd in cm:GetDescendants() do
					if dd:IsA("BasePart") then
						dd.Anchored = true
						dd.CanCollide = false
						dd.CanQuery = false
						local t = dd:GetAttribute("Tag")
						if t == "Crystal" then
							dd.Color = gold:Lerp(band.light, 0.15)
							dd.Material = Enum.Material.Glass
							dd.Transparency = 0.05
						elseif t == "Core" then
							dd.Color = Color3.fromRGB(255, 240, 190)
							dd.Material = Enum.Material.Neon
						elseif t == "Rock" then
							dd.Color = Color3.fromRGB(90, 70, 60)
						end
					end
				end
				cm.Parent = seal
			end
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 210, 110)
		glow.Range = 18
		glow.Brightness = 1.4
		glow.Parent = hit
		Kit.label(hit, "TREASURE VAULT - mine the seal!", Vector2.new(18, 3), Vector3.new(0, 9, 0), Color3.fromRGB(255, 220, 120), 90)
		seal.PrimaryPart = hit
		seal.Parent = folder
		vault = {
			wall = wallCf,
			chest = ground(vaultPlan.pos, origin) or vaultPlan.pos,
			seal = seal,
		}
	end

	return {
		layout = layout,
		healSpots = healSpots,
		mobSpots = mobSpots,
		bossSpot = arena,
		spawn = spawnCf,
		extract = extractPos,
		deeper = deeperPos,
		crystals = crystals,
		floorSpots = floorSpots,
		nodes = nodes,
		folder = folder,
		pits = pits,
		vault = vault,
	}
end

-- True when p (any height) lies over one of the room's pits.
function DiveRoom.overPit(room: Room, p: Vector3): boolean
	for _, pit in room.pits do
		local rel = flat(p - pit.center)
		local across = pit.along:Cross(Vector3.yAxis)
		if math.abs(rel:Dot(pit.along)) < pit.halfLen and math.abs(rel:Dot(across)) < pit.halfWidth then
			return true
		end
	end
	return false
end

return DiveRoom
