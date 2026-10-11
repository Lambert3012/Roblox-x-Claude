--!strict
-- Player islands: plot assignment, spawning, the visible buildings (Incubator, Extractor, Rift Beacon,
-- Upgrade Bench), display stands and the owner sign. Also owns travel and character upkeep
-- (walk speed from stats, falling off the world).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)
local Layout = require(Shared.Layout)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local CreatureVisual = require(Shared.CreatureVisual)
local PlayerData = require(script.Parent.PlayerData)
local Guard = require(script.Parent.Guard)

local IslandService = {}

local plotOwner: { [number]: Player } = {}
local playerPlot: { [Player]: number } = {}
local spots: { [number]: { [string]: CFrame } } = {}
local spawns: { [number]: SpawnLocation } = {}
local built: { [Player]: { [string]: any } } = {}
local carryingCheck: (Player) -> boolean = function(_: Player)
	return false
end

local function plotFolder(i: number): Instance
	return workspace.World.Plots["Plot" .. i]
end

function IslandService.plotOf(player: Player): number?
	return playerPlot[player]
end

function IslandService.ownerOf(plot: number): Player?
	return plotOwner[plot]
end

function IslandService.spot(plot: number, name: string): CFrame?
	return spots[plot] and spots[plot][name]
end

function IslandService.setCarryingCheck(fn: (Player) -> boolean)
	carryingCheck = fn
end

-- Part factory -------------------------------------------------------------------------------

local function part(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new(props.ClassName or "Part") :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "ClassName" then
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function prompt(parent: BasePart, action: string, text: string, object: string, plot: number?)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "Prompt"
	pp.ActionText = text
	pp.ObjectText = object
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 14
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp:SetAttribute("Action", action)
	if plot then
		pp:SetAttribute("Plot", plot)
	end
	pp.Parent = parent
	return pp
end

local function label(parent: BasePart, text: string, w: number, h: number, y: number, color: Color3?): TextLabel
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(math.clamp(w * 16, 80, 260), math.clamp(h * 16, 20, 50))
	bb.StudsOffsetWorldSpace = Vector3.new(0, y, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Parent = parent
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 2.5
	s.Color = Color3.fromRGB(30, 24, 50)
	s.Parent = t
	return t
end

-- Building visuals ---------------------------------------------------------------------------

-- Smooth Blender structures (ServerStorage.RiftKit); each builder falls back to parts when missing.
local function kitModel(name: string): Model?
	local kit = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild(name)
	return src and (src:Clone() :: Model) or nil
end

local function placeKit(name: string, parent: Instance, cf: CFrame): Model?
	local m = kitModel(name)
	if m then
		m:PivotTo(cf)
		m.Parent = parent
	end
	return m
end

local function anchorPart(parent: Instance, cf: CFrame, name: string?): BasePart
	return part(parent, { Name = name or "Anchor", Size = Vector3.new(4, 1, 4), CFrame = cf, Transparency = 1, CanCollide = false })
end

local function incubatorMesh(parent: Instance, cf: CFrame, level: number, plot: number): boolean
	local m = Instance.new("Model")
	m.Name = "Incubator"
	if not placeKit("Incubator", m, cf) then
		return false
	end
	local eggs = level >= 3 and 3 or 1
	for i = 1, eggs do
		local x = eggs == 1 and 0 or (i - 2) * 1.9
		local em = kitModel("EggMesh")
		if em then
			em:ScaleTo(0.75)
			em:PivotTo(cf * CFrame.new(x, 2.1, 0))
			for _, d in em:GetDescendants() do
				if d:IsA("MeshPart") then
					d.CanCollide = false
					if d:GetAttribute("Tag") == "Accent" then
						d.Color = Color3.fromRGB(255, 240, 220)
					end
					d:SetAttribute("Bob", true)
				end
			end
			em.Parent = m
		else
			local e = part(m, { Name = "Egg", Shape = Enum.PartType.Ball, Size = Vector3.new(1.7, 2.2, 1.7), CFrame = cf * CFrame.new(x, 3.2, 0), Color = Color3.fromRGB(255, 236, 214), Material = Enum.Material.SmoothPlastic, CanCollide = false })
			e:SetAttribute("Bob", true)
		end
	end
	local base = anchorPart(m, cf * CFrame.new(0, 1, 0), "Base")
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 170, 225)
	l.Range = 14
	l.Brightness = 0.9
	l.Parent = base
	if level >= 2 then
		local glow = part(m, { Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 8.2, 8.2), CFrame = cf * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(120, 240, 255), Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false })
		glow:AddTag("Spin")
		glow:SetAttribute("SpinAxis", "X")
		glow:SetAttribute("SpinSpeed", 0.5)
	end
	label(base, "INCUBATOR", 7, 1.6, 6.5)
	prompt(base, "Incubator", "Hatch Eggs", "Incubator", plot)
	m.Parent = parent
	return true
end

local function extractorMesh(parent: Instance, cf: CFrame, level: number, plot: number, stored: number): boolean
	local m = Instance.new("Model")
	m.Name = "Extractor"
	if level == 0 then
		if not placeKit("ConstructionSite", m, cf) then
			return false
		end
		local base = anchorPart(m, cf * CFrame.new(0, 1, 0), "Base")
		-- hologram blueprint of the finished extractor
		local holo = kitModel("Extractor")
		if holo then
			holo:PivotTo(cf * CFrame.new(0, 0.7, 0))
			for _, p in holo:GetDescendants() do
				if p:IsA("MeshPart") then
					p.Material = Enum.Material.ForceField
					p.Color = Color3.fromRGB(110, 210, 255)
					p.Transparency = 0.2
					p.CastShadow = false
					p.CanCollide = false
				end
			end
			holo.Parent = m
		end
		label(base, "BUILD EXTRACTOR", 9, 1.6, 9)
		prompt(base, "Extractor", "Build", "Crystal Extractor", plot)
	else
		if not placeKit("Extractor", m, cf) then
			return false
		end
		local gemColor = ({ Color3.fromRGB(150, 255, 210), Color3.fromRGB(110, 190, 255), Color3.fromRGB(210, 110, 255) })[level]
		local drill = kitModel("ExtractorDrill")
		if drill then
			local d = drill:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
			d.Parent = m
			drill:Destroy()
			d.CFrame = cf * CFrame.new(0, 1.6 + d.Size.Y / 2, 0)
			d.Color = gemColor
			d.Material = Enum.Material.Glass
			d.Transparency = 0.1
			d.CanCollide = false
			d:AddTag("Spin")
			d:SetAttribute("SpinAxis", "Y")
			d:SetAttribute("SpinSpeed", 1.5 + level)
		end
		-- crystals collecting in the side tank
		for i = 1, 2 + level * 2 do
			part(m, { Name = "TankGem", Size = Vector3.new(0.5, 0.8, 0.5), CFrame = cf * CFrame.new(2.6 + math.sin(i * 2.1) * 0.5, 1.8 + i * 0.32, -2.2 + math.cos(i * 2.1) * 0.5) * CFrame.Angles(i, i * 2, 0), Color = gemColor, Material = Enum.Material.Glass, CanCollide = false })
		end
		local base = anchorPart(m, cf * CFrame.new(0, 1, 0), "Base")
		local l = Instance.new("PointLight")
		l.Color = gemColor
		l.Range = 14
		l.Brightness = 1
		l.Parent = base
		local t = label(base, "", 9, 1.8, 10.5, Color3.fromRGB(255, 225, 90))
		t.Name = "StoredLabel"
		t.Text = `{stored} coins ready`
		prompt(base, "Extractor", "Collect", `Extractor Lv{level}`, plot)
	end
	m.Parent = parent
	return true
end

local function beaconMesh(parent: Instance, cf: CFrame, level: number, plot: number): boolean
	local m = Instance.new("Model")
	m.Name = "Beacon"
	local at = cf * CFrame.new(8, 0, 0)
	if not placeKit("Beacon", m, at) then
		return false
	end
	local gemModel = kitModel("Gem")
	local top: BasePart = anchorPart(m, at * CFrame.new(0, 11, 0), "Top")
	if gemModel then
		local g = gemModel:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
		g.Parent = m
		gemModel:Destroy()
		g.Size *= 0.9
		g.CFrame = at * CFrame.new(0, 11.2, 0)
		g.Color = level > 0 and Color3.fromRGB(255, 120, 210) or Color3.fromRGB(150, 140, 170)
		g.Material = level > 0 and Enum.Material.Glass or Enum.Material.SmoothPlastic
		g.CanCollide = false
		g:SetAttribute("Bob", true)
		top = g
	end
	if level > 0 then
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 120, 210)
		l.Range = 18
		l.Brightness = 1.4
		l.Parent = top
	end
	local base = anchorPart(m, at * CFrame.new(0, 1, 0), "Base")
	label(base, level == 0 and "RIFT BEACON (unbuilt)" or `RIFT BEACON Lv{level}`, 9, 1.6, 13)
	prompt(base, "Beacon", level == 0 and "Build" or "Upgrade", "Rift Beacon", plot)
	m.Parent = parent
	return true
end

local function benchMesh(parent: Instance, cf: CFrame, plot: number): boolean
	local m = Instance.new("Model")
	m.Name = "UpgradeBench"
	if not placeKit("UpgradeStation", m, cf) then
		return false
	end
	local base = anchorPart(m, cf * CFrame.new(0, 3, 0), "Top")
	-- floating upgrade arrow hologram
	local arrow = part(m, { Name = "Arrow", Size = Vector3.new(0.9, 1.4, 0.3), CFrame = cf * CFrame.new(0, 6.6, 1.4), Color = Color3.fromRGB(110, 255, 150), Material = Enum.Material.Glass, Transparency = 0.15, CanCollide = false })
	arrow:SetAttribute("Bob", true)
	label(base, "UPGRADES", 7, 1.6, 6.8, Color3.fromRGB(255, 225, 90))
	prompt(base, "Upgrades", "Upgrades", "Upgrade Station", plot)
	m.Parent = parent
	return true
end


local function buildIncubator(parent: Instance, cf: CFrame, level: number, plot: number)
	if incubatorMesh(parent, cf, level, plot) then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Incubator"
	local base = part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 10, 10), CFrame = cf * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(235, 225, 205), Material = Enum.Material.Limestone })
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 8, 8), CFrame = cf * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(255, 150, 210), Material = Enum.Material.Neon })
	local eggs = level >= 3 and 3 or 1
	for i = 1, eggs do
		local x = eggs == 1 and 0 or (i - 2) * 2.6
		local e = part(m, { Shape = Enum.PartType.Ball, Size = Vector3.new(2.2, 2.8, 2.2), CFrame = cf * CFrame.new(x, 3.4, 0), Color = Color3.fromRGB(255, 240, 200), CanCollide = false })
		e:SetAttribute("Bob", true)
	end
	part(m, { Shape = Enum.PartType.Ball, Size = Vector3.new(8.5, 8.5, 8.5), CFrame = cf * CFrame.new(0, 3, 0), Color = Color3.fromRGB(200, 240, 255), Material = Enum.Material.Glass, Transparency = 0.6, CanCollide = false })
	if level >= 2 then
		for k = 0, 1 do
			local ring = part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 9.6 - k * 1.5, 9.6 - k * 1.5), CFrame = cf * CFrame.new(0, 2.5 + k * 2, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(120, 240, 255), Material = Enum.Material.Neon, Transparency = 0.3, CanCollide = false })
			ring.Name = "Ring"
		end
	end
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 170, 220)
	l.Range = 16
	l.Parent = base
	label(base, "INCUBATOR", 9, 2, 8.5)
	prompt(base, "Incubator", "Hatch Eggs", "Incubator", plot)
	m.Parent = parent
end

local function buildExtractor(parent: Instance, cf: CFrame, level: number, plot: number, stored: number)
	if extractorMesh(parent, cf, level, plot, stored) then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Extractor"
	local base = part(m, { Size = Vector3.new(8, 1, 8), CFrame = cf * CFrame.new(0, 0.5, 0), Color = Color3.fromRGB(120, 110, 100), Material = Enum.Material.Cobblestone })
	if level == 0 then
		-- construction site with a sign
		part(m, { Size = Vector3.new(0.5, 4, 0.5), CFrame = cf * CFrame.new(0, 2.5, 2), Color = Color3.fromRGB(120, 85, 55), Material = Enum.Material.Wood })
		part(m, { Size = Vector3.new(5, 2.4, 0.3), CFrame = cf * CFrame.new(0, 4.2, 2), Color = Color3.fromRGB(255, 205, 80) })
		for i = -1, 1, 2 do
			part(m, { Size = Vector3.new(1.4, 1.4, 1.4), CFrame = cf * CFrame.new(i * 2.2, 1.7, -1.5) * CFrame.Angles(0, i * 0.4, 0), Color = Color3.fromRGB(170, 120, 70), Material = Enum.Material.WoodPlanks })
		end
		label(base, "CRYSTAL EXTRACTOR", 11, 2, 7)
		prompt(base, "Extractor", "Build", "Crystal Extractor", plot)
	else
		local h = 5 + level * 1.5
		for i = -1, 1, 2 do
			for j = -1, 1, 2 do
				part(m, { Size = Vector3.new(0.6, h, 0.6), CFrame = cf * CFrame.new(i * 2.8, h / 2 + 1, j * 2.8) * CFrame.Angles(-j * 0.12, 0, i * 0.12), Color = Color3.fromRGB(90, 85, 95), Material = Enum.Material.Metal })
			end
		end
		part(m, { Size = Vector3.new(5, 0.8, 5), CFrame = cf * CFrame.new(0, h + 1, 0), Color = Color3.fromRGB(110, 100, 120), Material = Enum.Material.Metal })
		local drill = part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(h - 1, 1.2, 1.2), CFrame = cf * CFrame.new(0, h / 2 + 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(200, 200, 210), Material = Enum.Material.Metal })
		drill:AddTag("Spin")
		drill:SetAttribute("SpinAxis", "X")
		drill:SetAttribute("SpinSpeed", 2 + level)
		local gemColor = ({ Color3.fromRGB(150, 255, 210), Color3.fromRGB(110, 190, 255), Color3.fromRGB(210, 110, 255) })[level]
		local gem = part(m, { Size = Vector3.new(1.6, 2.4, 1.6), CFrame = cf * CFrame.new(0, h + 2.8, 0) * CFrame.Angles(0, math.rad(45), 0), Color = gemColor, Material = Enum.Material.Neon, CanCollide = false })
		gem:SetAttribute("Bob", true)
		local l = Instance.new("PointLight")
		l.Color = gemColor
		l.Range = 14
		l.Parent = gem
		local t = label(base, "", 10, 2.2, h + 5.5, Color3.fromRGB(255, 225, 90))
		t.Name = "StoredLabel"
		t.Text = `{stored} coins ready`
		prompt(base, "Extractor", "Collect", `Extractor Lv{level}`, plot)
	end
	m.Parent = parent
end

local function buildBeacon(parent: Instance, cf: CFrame, level: number, plot: number)
	if beaconMesh(parent, cf, level, plot) then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Beacon"
	local h = level == 0 and 4 or (level == 1 and 9 or 13)
	local col = level == 0 and Color3.fromRGB(150, 140, 160) or Color3.fromRGB(255, 120, 210)
	local base = part(m, { Size = Vector3.new(2.2, h, 2.2), CFrame = cf * CFrame.new(8, h / 2, 0), Color = Color3.fromRGB(80, 64, 120), Material = Enum.Material.Slate })
	local top = part(m, { Size = Vector3.new(1.6, 1.6, 1.6), CFrame = cf * CFrame.new(8, h + 1.2, 0) * CFrame.Angles(math.pi / 4, 0, math.pi / 4), Color = col, Material = level > 0 and Enum.Material.Neon or Enum.Material.SmoothPlastic, CanCollide = false })
	top:SetAttribute("Bob", true)
	if level > 0 then
		local l = Instance.new("PointLight")
		l.Color = col
		l.Range = 18
		l.Brightness = 2
		l.Parent = top
	end
	label(base, level == 0 and "RIFT BEACON (unbuilt)" or `RIFT BEACON Lv{level}`, 10, 2, h / 2 + 3)
	prompt(base, "Beacon", level == 0 and "Build" or "Upgrade", "Rift Beacon", plot)
	m.Parent = parent
end

local function buildBench(parent: Instance, cf: CFrame, plot: number)
	if benchMesh(parent, cf, plot) then
		return
	end
	local m = Instance.new("Model")
	m.Name = "UpgradeBench"
	local top = part(m, { Size = Vector3.new(7, 0.8, 3.6), CFrame = cf * CFrame.new(0, 3, 0), Color = Color3.fromRGB(150, 104, 68), Material = Enum.Material.WoodPlanks })
	for i = -1, 1, 2 do
		for j = -1, 1, 2 do
			part(m, { Size = Vector3.new(0.6, 2.6, 0.6), CFrame = cf * CFrame.new(i * 3, 1.3, j * 1.4), Color = Color3.fromRGB(110, 76, 50), Material = Enum.Material.Wood })
		end
	end
	-- anvil + pickaxe on the bench
	part(m, { Size = Vector3.new(2, 1, 1.2), CFrame = cf * CFrame.new(-1.5, 3.9, 0), Color = Color3.fromRGB(70, 70, 80), Material = Enum.Material.Metal })
	part(m, { Size = Vector3.new(0.3, 2.6, 0.3), CFrame = cf * CFrame.new(1.6, 4.1, 0) * CFrame.Angles(0, 0, 0.6), Color = Color3.fromRGB(130, 90, 60), Material = Enum.Material.Wood })
	part(m, { Size = Vector3.new(2.2, 0.4, 0.4), CFrame = cf * CFrame.new(2.3, 5.1, 0) * CFrame.Angles(0, 0, 0.6), Color = Color3.fromRGB(120, 230, 255), Material = Enum.Material.Neon })
	local sign = part(m, { Size = Vector3.new(6, 1.6, 0.3), CFrame = cf * CFrame.new(0, 6.6, 1.6), Color = Color3.fromRGB(70, 48, 110) })
	label(sign, "UPGRADES", 8, 2, 0.2, Color3.fromRGB(255, 225, 90))
	prompt(top, "Upgrades", "Upgrades", "Upgrade Bench", plot)
	m.Parent = parent
end

local function buildSign(parent: Instance, cf: CFrame, player: Player, level: number)
	local m = Instance.new("Model")
	m.Name = "OwnerSign"
	for i = -1, 1, 2 do
		part(m, { Size = Vector3.new(0.6, 6, 0.6), CFrame = cf * CFrame.new(i * 4, 3, 0), Color = Color3.fromRGB(110, 76, 50), Material = Enum.Material.Wood })
	end
	local board = part(m, { Size = Vector3.new(9.6, 3.2, 0.5), CFrame = cf * CFrame.new(0, 5.4, 0), Color = Color3.fromRGB(150, 104, 68), Material = Enum.Material.WoodPlanks })
	label(board, `{player.DisplayName}'s Island`, 12, 1.8, 0.6)
	label(board, `Level {level}`, 6, 1.2, -0.9, Color3.fromRGB(255, 225, 90))
	m.Parent = parent
end

local function buildDisplays(parent: Instance, plot: number, data: any)
	local slots = Stats.displaySlots(data)
	for i = 1, 6 do
		local cf = spots[plot]["Display" .. i]
		if cf and i <= slots then
			local m = Instance.new("Model")
			m.Name = "Display" .. i
			local ped = placeKit("Pedestal", m, cf)
			local base = if ped
				then anchorPart(m, cf * CFrame.new(0, 1, 0), "Base")
				else part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 6, 6), CFrame = cf * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(235, 225, 205), Material = Enum.Material.Marble })
			local uid = data.displays[i]
			local pet = uid and data.pets[uid]
			if pet then
				local def = Creatures.ById[pet.id]
				if ped then
					for _, d in ped:GetDescendants() do
						if d:IsA("MeshPart") and d:GetAttribute("Tag") == "Accent" then
							d.Color = Creatures.RARITY_COLOR[def.rarity]
						end
					end
				else
					part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 5, 5), CFrame = cf * CFrame.new(0, 1.7, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = Creatures.RARITY_COLOR[def.rarity], Material = Enum.Material.Neon, CanCollide = false })
				end
				local model = CreatureVisual.build(Stats.visualId(pet), 1.25)
				-- creatures face -Z, like the plot frame, so they look towards the island center
				model:PivotTo(cf * CFrame.new(0, (ped and 2.25 or 1.9) + (model:GetAttribute("Floating") and 0.6 or 0), 0))
				model.Parent = m
				label(base, def.name, 5, 1, 7, Creatures.RARITY_COLOR[def.rarity])
			end
			prompt(base, "Display", pet and "Change" or "Place Creature", `Display Stand {i}`, plot):SetAttribute("Slot", i)
			m.Parent = parent
		end
	end
end

-- Rebuilds only the pieces whose inputs changed.
local function refresh(player: Player, data: any)
	local plot = playerPlot[player]
	if not plot then
		return
	end
	local cache = built[player]
	if not cache then
		cache = {}
		built[player] = cache
	end
	local root = plotFolder(plot)
	local dyn = root:FindFirstChild("Dynamic")
	if not dyn then
		dyn = Instance.new("Folder")
		dyn.Name = "Dynamic"
		dyn.Parent = root
	end
	local function rebuild(name: string, signature: string, fn: (Instance) -> ())
		if cache[name] == signature then
			return
		end
		cache[name] = signature
		local old = dyn:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		local f = Instance.new("Folder")
		f.Name = name
		fn(f)
		f.Parent = dyn
	end
	local b = data.buildings
	rebuild("Incubator", tostring(b.Incubator), function(f)
		buildIncubator(f, spots[plot].Incubator * CFrame.Angles(0, math.rad(-90), 0), b.Incubator, plot)
	end)
	rebuild("Extractor", tostring(b.Extractor), function(f)
		buildExtractor(f, spots[plot].Extractor, b.Extractor, plot, data.extractorStored)
	end)
	-- the stored-coins label updates in place (no rebuild every minute)
	local ex = dyn:FindFirstChild("Extractor")
	local lbl = ex and ex:FindFirstChild("StoredLabel", true) :: TextLabel?
	if lbl then
		lbl.Text = `{data.extractorStored} coins ready`
	end
	rebuild("Beacon", tostring(b.Beacon), function(f)
		buildBeacon(f, spots[plot].Delivery, b.Beacon, plot)
	end)
	rebuild("Bench", "1", function(f)
		buildBench(f, spots[plot].Upgrades * CFrame.Angles(0, math.rad(90), 0), plot)
	end)
	rebuild("Sign", tostring(data.level), function(f)
		buildSign(f, spots[plot].Sign, player, data.level)
	end)
	local dsig = { tostring(Stats.displaySlots(data)) }
	for i = 1, 6 do
		local uid = data.displays[i]
		table.insert(dsig, uid and data.pets[uid] and data.pets[uid].id or "-")
	end
	rebuild("Displays", table.concat(dsig, ","), function(f)
		buildDisplays(f, plot, data)
	end)
end

local function clearPlot(plot: number)
	local root = plotFolder(plot)
	local dyn = root:FindFirstChild("Dynamic")
	if dyn then
		dyn:Destroy()
	end
	root:SetAttribute("Owner", nil)
end

-- Characters ---------------------------------------------------------------------------------

local function applySpeed(player: Player, data: any)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local speed = Stats.walkSpeed(data) * (player:GetAttribute("SpeedMul") or 1) -- run relics
		if carryingCheck(player) then
			speed *= Economy.Heist.CARRY_SPEED_FACTOR
		end
		hum.WalkSpeed = speed
	end
end
IslandService.applySpeed = function(player: Player)
	local data = PlayerData.get(player)
	if data then
		applySpeed(player, data)
	end
end

function IslandService.homeCFrame(player: Player): CFrame
	local plot = playerPlot[player]
	if plot and spawns[plot] then
		-- spawn plates are rotated cylinders: use only their position, face the hub upright
		local pos = spawns[plot].Position + Vector3.new(0, 4, 0)
		local hub = Layout.HUB
		return CFrame.lookAt(pos, Vector3.new(hub.X, pos.Y, hub.Z))
	end
	return CFrame.new(Layout.HUB + Vector3.new(0, 12, 0))
end

function IslandService.teleport(player: Player, cf: CFrame, zone: string)
	local char = player.Character
	if char then
		-- keep characters upright no matter what rotation the target carries
		local look = cf.LookVector * Vector3.new(1, 0, 1)
		local upright = look.Magnitude > 0.01 and CFrame.lookAt(cf.Position, cf.Position + look) or CFrame.new(cf.Position)
		char:PivotTo(upright)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	player:SetAttribute("Zone", zone)
end

local portals: { { pos: Vector3, target: string, from: string? } } = {}

local function zoneArrival(target: string): CFrame
	local p = Layout.ZONE_SPAWN[target]
	return CFrame.new(p)
end

function IslandService.travel(player: Player, target: any): (boolean, string)
	if typeof(target) ~= "string" then
		return false, "Invalid"
	end
	if not Guard.rate(player, "travel", 1.5) then
		return false, "Too fast"
	end
	if carryingCheck(player) then
		return false, "You can't teleport while carrying Rift Cargo!"
	end
	local data = PlayerData.get(player)
	if not data then
		return false, "Loading"
	end
	if target == "Home" then
		if player:GetAttribute("DiveRun") then
			-- leaving a dive this way loses the haul: ask for a second press
			local armed = player:GetAttribute("HomeArmed")
			if typeof(armed) ~= "number" or os.clock() - armed > 4 then
				player:SetAttribute("HomeArmed", os.clock())
				return false, "Press HOME again to abandon the dive - your haul will be lost!"
			end
			player:SetAttribute("HomeArmed", nil)
		end
		player:SetAttribute("Area", nil)
		IslandService.teleport(player, IslandService.homeCFrame(player), "Meadow")
		return true, "ok"
	end
	if target == "Dive" then
		if player:GetAttribute("DiveRun") then
			return false, "You are already diving!"
		end
		-- in front of the dive pad (west side), facing the gate
		local p = Layout.DIVE_GATE + Vector3.new(-16, 5, 0)
		IslandService.teleport(player, CFrame.lookAt(p, Vector3.new(Layout.DIVE_GATE.X, p.Y, Layout.DIVE_GATE.Z)), "Meadow")
		player:SetAttribute("Area", "Mines")
		return true, "ok"
	end
	local near: { pos: Vector3, target: string, from: string? }? = nil
	for _, p in portals do
		if p.target == target and Guard.near(player, p.pos, 18) then
			near = p
		end
	end
	if not near then
		return false, "Walk to the portal first"
	end
	if target == "Mines" then
		IslandService.teleport(player, CFrame.lookAt(Layout.ZONE_SPAWN.Mines, Layout.MINES + Vector3.new(0, Layout.ZONE_SPAWN.Mines.Y - Layout.MINES.Y, 0)), "Meadow")
		player:SetAttribute("Area", "Mines")
		return true, "ok"
	end
	if target == "Meadow" then
		player:SetAttribute("Area", nil)
		local from = (near.from or "Caverns") .. "Portal"
		local p = Layout.hubFeature(from)
		local hub = Layout.HUB
		-- arrive a few studs in front of the portal, towards the hub center
		local dest = p + (Vector3.new(hub.X, p.Y, hub.Z) - p).Unit * 10 + Vector3.new(0, 6, 0)
		IslandService.teleport(player, CFrame.new(dest), "Meadow")
		return true, "ok"
	end
	if not data.zones[target] then
		return false, "Locked"
	end
	IslandService.teleport(player, zoneArrival(target), target)
	return true, "ok"
end

local function onCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	player:SetAttribute("Zone", "Meadow")
	local data = PlayerData.get(player)
	if data then
		applySpeed(player, data)
	end
end

local function assign(player: Player)
	if playerPlot[player] then
		return playerPlot[player]
	end
	for i = 1, Layout.PLOT_COUNT do
		if not plotOwner[i] then
			plotOwner[i] = player
			playerPlot[player] = i
			plotFolder(i):SetAttribute("Owner", player.UserId)
			player:SetAttribute("Plot", i)
			player.RespawnLocation = spawns[i]
			return i
		end
	end
	return nil
end

function IslandService.start()
	for _, m in CollectionService:GetTagged("PlotSpot") do
		local plot = m:GetAttribute("Plot")
		local spot = m:GetAttribute("Spot")
		if typeof(plot) == "number" and typeof(spot) == "string" then
			spots[plot] = spots[plot] or {}
			spots[plot][spot] = (m :: BasePart).CFrame
		end
	end
	for i = 1, Layout.PLOT_COUNT do
		spawns[i] = plotFolder(i):FindFirstChild("Spawn") :: SpawnLocation
	end
	for _, m in CollectionService:GetTagged("ZonePortal") do
		table.insert(portals, { pos = (m :: BasePart).Position, target = m:GetAttribute("Target"), from = m:GetAttribute("From") })
	end
	Remotes.get("Travel").OnServerInvoke = IslandService.travel
	Remotes.get("Sprint").OnServerEvent:Connect(function(player, on)
		if typeof(on) ~= "boolean" or not Guard.rate(player, "sprint", 0.1) then
			return
		end
		player:SetAttribute("Sprinting", on or nil)
		IslandService.applySpeed(player)
	end)

	local function onAdded(player: Player)
		assign(player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local plot = playerPlot[player]
		if plot then
			plotOwner[plot] = nil
			clearPlot(plot)
		end
		playerPlot[player] = nil
		built[player] = nil
	end)
	PlayerData.onLoaded(function(player, data)
		-- PlayerAdded handler order is not guaranteed: the save can finish loading before assign ran
		if not playerPlot[player] then
			assign(player)
		end
		refresh(player, data)
		applySpeed(player, data)
		if player.Character then
			IslandService.teleport(player, IslandService.homeCFrame(player), "Meadow")
		end
	end)
	PlayerData.onCommit(function(player, data)
		refresh(player, data)
		applySpeed(player, data)
	end)
	-- fall catcher: anyone far below their zone goes back to safety
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local root = Guard.root(player)
				local zone = player:GetAttribute("Zone") or "Meadow"
				if zone == "Dive" then
					continue -- the dive service catches its own fallers
				end
				if root and root.Position.Y < (Layout.KILL_Y[zone] or 0) then
					local cf = zone == "Meadow" and IslandService.homeCFrame(player) or zoneArrival(zone)
					IslandService.teleport(player, cf, zone)
					PlayerData.toast(player, "Whoa! The rift winds carried you back.", "info")
				end
			end
		end
	end)
end

IslandService.refresh = refresh

return IslandService
