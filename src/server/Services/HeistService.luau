--!strict
-- Rift Heist: on a timer a Rift opens and Rift Cargo circles the hub ring. Players grab it, carry it
-- (slower, visible over their head) to their own island's Delivery Pad and receive a Rift Egg.
-- Others can tackle an unprotected carrier to make them drop it. The server alone owns the cargo:
-- exactly one owner at a time, one payout per cargo, no teleporting with it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Layout = require(Shared.Layout)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local IslandService = require(script.Parent.IslandService)
local PetService = require(script.Parent.PetService)

local HeistService = {}

local H = Economy.Heist
local DELIVER_RANGE = 9

type Cargo = {
	id: number,
	part: BasePart,
	prompt: ProximityPrompt,
	state: string, -- "Route" | "Carried" | "Dropped"
	carrier: Player?,
	protectedUntil: number,
	droppedAt: number,
	regrabLock: { [Player]: number },
	routeT: number,
	rare: boolean,
	paid: boolean,
	lastSafe: Vector3,
}

local cargo: Cargo? = nil
local nextEventAt = 0
local eventEndsAt = 0
local cargoSeq = 0
local tackleCooldown: { [Player]: number } = {}
local deliveryPads: { [number]: Vector3 } = {}

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

local function ground(p: Vector3): Vector3
	local hit = workspace:Raycast(p + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), groundParams)
	return hit and hit.Position or p
end

local function setState(name: string, value: any)
	workspace:SetAttribute(name, value)
end

function HeistService.isCarrying(player: Player): boolean
	return cargo ~= nil and cargo.state == "Carried" and cargo.carrier == player
end

-- Cargo model --------------------------------------------------------------------------------

-- Smooth egg mesh (ServerStorage.RiftKit.EggMesh): body + gold band + crystal crown welded together.
local function meshCargo(rare: boolean): BasePart?
	local kit = game:GetService("ServerStorage"):FindFirstChild("RiftKit")
	local src = kit and kit:FindFirstChild("EggMesh")
	if not src then
		return nil
	end
	local m = src:Clone() :: Model
	m:ScaleTo(1.25)
	local body: MeshPart? = nil
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") and p:GetAttribute("Tag") == "Accent" then
			body = p
		end
	end
	if not body then
		return nil
	end
	body.Name = "RiftCargo"
	body.Color = rare and Color3.fromRGB(255, 196, 60) or Color3.fromRGB(255, 110, 200)
	body.Material = Enum.Material.SmoothPlastic
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			p.CanCollide = false
			p.Massless = true
			if p ~= body then
				p.Anchored = false
				if p:GetAttribute("Tag") == "Crystal" then
					p.Color = rare and Color3.fromRGB(255, 120, 190) or Color3.fromRGB(120, 240, 255)
				end
				local w = Instance.new("WeldConstraint")
				w.Part0 = body
				w.Part1 = p
				w.Parent = p
				p.Parent = body
			end
		end
	end
	body.Anchored = true
	body.CanQuery = true
	body.Parent = nil
	m:Destroy()
	return body
end

local function makeCargoPart(rare: boolean): BasePart
	local mesh = meshCargo(rare)
	if mesh then
		local egg = mesh
		local light = Instance.new("PointLight")
		light.Color = egg.Color
		light.Range = 18
		light.Brightness = 1.4
		light.Parent = egg
		local att = Instance.new("Attachment")
		att.Parent = egg
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(egg.Color, Color3.new(1, 1, 1))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Rate = 16
		pe.Speed = NumberRange.new(1, 3)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Parent = att
		local beamTop = Instance.new("Attachment")
		beamTop.Position = Vector3.new(0, 60, 0)
		beamTop.Parent = egg
		local beam = Instance.new("Beam")
		beam.Attachment0 = att
		beam.Attachment1 = beamTop
		beam.Width0 = 2.2
		beam.Width1 = 0.4
		beam.Color = ColorSequence.new(egg.Color)
		beam.LightEmission = 0.7
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		beam.FaceCamera = true
		beam.Parent = egg
		CollectionService:AddTag(egg, "RiftCargo")
		return egg
	end
	local egg = Instance.new("Part")
	egg.Name = "RiftCargo"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3, 3.8, 3)
	egg.Color = rare and Color3.fromRGB(255, 200, 70) or Color3.fromRGB(255, 120, 205)
	egg.Material = Enum.Material.SmoothPlastic
	egg.Anchored = true
	egg.CanCollide = false
	egg.CanQuery = true
	egg.Massless = true
	for i = -1, 1 do
		local band = Instance.new("Part")
		band.Name = "Band"
		band.Shape = Enum.PartType.Cylinder
		band.Size = Vector3.new(0.3, 3.06 - math.abs(i) * 0.6, 3.06 - math.abs(i) * 0.6)
		band.CFrame = egg.CFrame * CFrame.new(0, i * 0.85, 0) * CFrame.Angles(0, 0, math.pi / 2)
		band.Color = rare and Color3.fromRGB(255, 90, 160) or Color3.fromRGB(120, 240, 255)
		band.Material = Enum.Material.Neon
		band.CanCollide = false
		band.CanQuery = false
		band.Massless = true
		band.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = egg
		w.Part1 = band
		w.Parent = band
		band.Parent = egg
	end
	local light = Instance.new("PointLight")
	light.Color = egg.Color
	light.Range = 18
	light.Brightness = 1.6
	light.Parent = egg
	local att = Instance.new("Attachment")
	att.Parent = egg
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(egg.Color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = 18
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = att
	-- tall light pillar so the cargo can be found from far away
	local beamTop = Instance.new("Attachment")
	beamTop.Position = Vector3.new(0, 60, 0)
	beamTop.Parent = egg
	local beam = Instance.new("Beam")
	beam.Attachment0 = att
	beam.Attachment1 = beamTop
	beam.Width0 = 2.5
	beam.Width1 = 0.5
	beam.Color = ColorSequence.new(egg.Color)
	beam.LightEmission = 0.8
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	beam.FaceCamera = true
	beam.Parent = egg
	CollectionService:AddTag(egg, "RiftCargo")
	return egg
end

local function destroyCargo()
	if cargo then
		local c = cargo
		cargo = nil
		if c.carrier then
			local p = c.carrier
			c.carrier = nil
			IslandService.applySpeed(p)
		end
		c.part:Destroy()
	end
	setState("HeistCarrier", nil)
	setState("HeistCargoState", nil)
end

local function updateAttrs()
	if cargo then
		setState("HeistCarrier", cargo.carrier and cargo.carrier.UserId or nil)
		setState("HeistCargoState", cargo.state)
		setState("HeistRare", cargo.rare)
	end
end

local function attachToCarrier(c: Cargo, player: Player)
	local char = player.Character
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")) :: BasePart?
	if not head then
		return false
	end
	c.part.Anchored = false
	c.part.CFrame = head.CFrame * CFrame.new(0, 2.6, 0)
	local w = Instance.new("WeldConstraint")
	w.Name = "CarryWeld"
	w.Part0 = head
	w.Part1 = c.part
	w.Parent = c.part
	c.part.Parent = char
	return true
end

local function detach(c: Cargo)
	local w = c.part:FindFirstChild("CarryWeld")
	if w then
		w:Destroy()
	end
	c.part.Anchored = true
	c.part.Parent = workspace
end

-- Drops the cargo at a position on the ground (or back on the ring if that is unsafe).
local function drop(c: Cargo, at: Vector3?, lockPlayer: Player?)
	local prev = c.carrier
	detach(c)
	c.carrier = nil
	local pos = at and ground(at) or nil
	-- only drop on the hub island; anything else returns the cargo to the ring
	if not pos or (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(Layout.HUB.X, 0, Layout.HUB.Z)).Magnitude > Layout.HUB_R + 140 or pos.Y < Layout.KILL_Y.Meadow + 10 then
		c.state = "Route"
		c.part.CFrame = CFrame.new(Layout.routePoint(c.routeT) + Vector3.new(0, 6, 0))
	else
		c.state = "Dropped"
		c.droppedAt = os.clock()
		c.part.CFrame = CFrame.new(pos + Vector3.new(0, 2.4, 0))
	end
	if lockPlayer then
		c.regrabLock[lockPlayer] = os.clock() + H.REGRAB_LOCK
	end
	c.prompt.ActionText = "Grab Cargo"
	if prev then
		IslandService.applySpeed(prev)
	end
	updateAttrs()
end

-- Events -------------------------------------------------------------------------------------

local function startEvent()
	destroyCargo()
	cargoSeq += 1
	local rare = math.random() < H.RARE_CHANCE
	local part = makeCargoPart(rare)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Grab Cargo"
	prompt.ObjectText = rare and "RARE Rift Cargo" or "Rift Cargo"
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = H.PICKUP_RANGE
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("Action", "Heist")
	prompt.Parent = part
	local c: Cargo = {
		id = cargoSeq,
		part = part,
		prompt = prompt,
		state = "Route",
		carrier = nil,
		protectedUntil = 0,
		droppedAt = 0,
		regrabLock = {},
		routeT = math.random(),
		rare = rare,
		paid = false,
		lastSafe = Layout.HUB,
	}
	part.CFrame = CFrame.new(Layout.routePoint(c.routeT) + Vector3.new(0, 6, 0))
	part.Parent = workspace
	cargo = c
	eventEndsAt = os.clock() + H.EVENT_DURATION
	setState("HeistState", "Active")
	setState("HeistEndsAt", workspace:GetServerTimeNow() + H.EVENT_DURATION)
	updateAttrs()
	PlayerData.fxAll("HeistStart", { rare = rare })
end

local function endEvent(reason: string, by: Player?)
	destroyCargo()
	nextEventAt = os.clock() + H.INTERVAL
	setState("HeistState", "Idle")
	setState("HeistNext", workspace:GetServerTimeNow() + H.INTERVAL)
	PlayerData.fxAll("HeistEnd", { reason = reason, by = by and by.DisplayName or nil })
end

local function deliver(c: Cargo, player: Player)
	if c.paid then
		return
	end
	c.paid = true
	local eggId = c.rare and "RareRift" or "Rift"
	local stored = PetService.grantEgg(player, eggId)
	PlayerData.mutate(player, function(data)
		local coins = Stats.deliveryCoins(data)
		Progress.addCoins(data, coins)
		Progress.bump(data, "deliveries", 1)
		Progress.addXp(data, c.rare and 120 or 60)
		PlayerData.fx(player, "Delivered", { coins = coins, egg = eggId, stored = stored })
	end)
	endEvent("delivered", player)
end

-- Requests -----------------------------------------------------------------------------------

function HeistService.interact(player: Player): (boolean, string)
	if not Guard.rate(player, "heist", 0.25) then
		return false, "Too fast"
	end
	local c = cargo
	if not c then
		return false, "No Rift Cargo right now"
	end
	if not PlayerData.isLoaded(player) then
		return false, "Loading"
	end
	local root = Guard.root(player)
	if not root then
		return false, "Respawning"
	end
	local now = os.clock()
	if c.state == "Carried" then
		-- tackle
		if c.carrier == player then
			return false, "You already carry it - run home!"
		end
		local carrier = c.carrier :: Player
		local croot = Guard.root(carrier)
		if not croot or (croot.Position - root.Position).Magnitude > H.TACKLE_RANGE then
			return false, "Get closer to tackle"
		end
		if now < c.protectedUntil then
			return false, "They just grabbed it - protected for a moment"
		end
		if tackleCooldown[player] and now < tackleCooldown[player] then
			return false, "Tackle is recharging"
		end
		tackleCooldown[player] = now + H.TACKLE_COOLDOWN
		local at = croot.Position
		drop(c, at, carrier)
		PlayerData.fx(carrier, "Tackled", { by = player.DisplayName })
		PlayerData.fx(player, "TackleHit", {})
		return true, "ok"
	end
	-- grab from the ring or the ground
	if (c.part.Position - root.Position).Magnitude > H.PICKUP_RANGE + 3 then
		return false, "Get closer"
	end
	if c.regrabLock[player] and now < c.regrabLock[player] then
		return false, "You just lost it - wait a moment"
	end
	if player:GetAttribute("Zone") ~= "Meadow" then
		return false, "Not here"
	end
	if not attachToCarrier(c, player) then
		return false, "Respawning"
	end
	c.state = "Carried"
	c.carrier = player
	c.protectedUntil = now + H.PROTECT_SECONDS
	c.prompt.ActionText = "Tackle!"
	IslandService.applySpeed(player)
	updateAttrs()
	PlayerData.fxAll("HeistGrabbed", { by = player.DisplayName, userId = player.UserId })
	return true, "ok"
end

-- Tick ---------------------------------------------------------------------------------------

local function tick(dt: number)
	local now = os.clock()
	local c = cargo
	if not c then
		if now >= nextEventAt and #Players:GetPlayers() > 0 then
			startEvent()
		end
		return
	end
	if now >= eventEndsAt and c.state ~= "Carried" then
		endEvent("timeout")
		return
	end
	if c.state == "Route" then
		c.routeT = (c.routeT + dt / 40) % 1
		local p = Layout.routePoint(c.routeT)
		c.part.CFrame = CFrame.new(ground(p) + Vector3.new(0, 4 + math.sin(now * 2) * 0.6, 0)) * CFrame.Angles(0, now, 0)
	elseif c.state == "Dropped" then
		c.part.CFrame = CFrame.new(c.part.Position) * CFrame.Angles(0, now * 1.5, 0)
		if now - c.droppedAt > H.DROPPED_TIMEOUT then
			c.state = "Route"
			updateAttrs()
		end
	elseif c.state == "Carried" then
		local p = c.carrier :: Player
		local root = Guard.root(p)
		if not p.Parent or not root then
			drop(c, c.lastSafe, nil)
			return
		end
		-- fell off the world or left the Meadow: back to the ring
		if root.Position.Y < Layout.KILL_Y.Meadow + 15 or p:GetAttribute("Zone") ~= "Meadow" then
			drop(c, nil, nil)
			return
		end
		c.lastSafe = root.Position
		local plot = IslandService.plotOf(p)
		local pad = plot and deliveryPads[plot]
		if pad and (root.Position - pad).Magnitude <= DELIVER_RANGE then
			deliver(c, p)
		end
		-- safety: overtime ends when a carrier holds it too long after the timer
		if now >= eventEndsAt + 45 then
			endEvent("timeout")
		end
	end
end

function HeistService.start()
	for _, m in CollectionService:GetTagged("PlotSpot") do
		if m:GetAttribute("Spot") == "Delivery" then
			deliveryPads[m:GetAttribute("Plot")] = (m :: BasePart).Position
		end
	end
	IslandService.setCarryingCheck(HeistService.isCarrying)
	nextEventAt = os.clock() + H.FIRST_DELAY
	setState("HeistState", "Idle")
	setState("HeistNext", workspace:GetServerTimeNow() + H.FIRST_DELAY)
	Remotes.get("Heist").OnServerInvoke = function(player, action)
		if action == "interact" then
			return HeistService.interact(player)
		end
		return false, "Invalid"
	end
	Players.PlayerRemoving:Connect(function(player)
		tackleCooldown[player] = nil
		if cargo and cargo.carrier == player then
			drop(cargo, cargo.lastSafe, nil)
		end
		if cargo then
			cargo.regrabLock[player] = nil
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.05 then
			tick(acc)
			acc = 0
		end
	end)
end

-- Dev helpers
function HeistService.debugStart()
	nextEventAt = 0
	if cargo then
		destroyCargo()
	end
	startEvent()
end
function HeistService.debugState(): any
	return cargo and { state = cargo.state, carrier = cargo.carrier and cargo.carrier.Name, rare = cargo.rare, paid = cargo.paid } or { state = "none" }
end
HeistService.deliveryPads = deliveryPads

return HeistService
