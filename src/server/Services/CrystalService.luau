--!strict
-- Spawns crystals on every CrystalSpot marker and resolves mining. Server-authoritative:
-- range, cooldown, zone access and backpack space are checked here; a crystal breaks and pays out
-- exactly once (single-threaded check-and-set on `alive`), split fairly between everyone who hit it.
--
-- Feel systems (all server-side so they cannot be faked):
--   Combo   - fast consecutive hits build a multiplier (up to x3 damage and x2 yield)
--   Pets    - equipped creatures fly to your target crystal and hit it on their own
--   Lucky   - Golden (x5) and Rainbow (x25) crystals spawn at random
--   Drops   - breaking crystals can drop coin bursts and eggs

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local CrystalModel = require(script.Parent.CrystalModel)

local CrystalService = {}

local MINE_RANGE = 15 -- studs from the crystal center; generous to absorb latency
local PET_RANGE = 34 -- pets only help while you are near your target
local COOLDOWN_SLACK = 0.8 -- accept hits slightly faster than the cooldown (network jitter)
local COMBO_WINDOW = 1.4 -- seconds between hits that keep the combo alive
local COMBO_MAX = 40

local LUCKY = {
	Golden = { chance = 0.06, value = 5, hp = 2 },
	Rainbow = { chance = 0.012, value = 25, hp = 3.5 },
}
-- base pet damage per pet strike, by rarity (scaled by the owner's pick power)
local PET_DAMAGE = { Common = 0.35, Uncommon = 0.7, Rare = 1.6, Epic = 4, Legendary = 10, Mythic = 28 }
local EGG_DROP = { Meadow = "Meadow", Caverns = "Crystal", Void = "Void" }

type Crystal = {
	id: number,
	kind: string,
	zone: string,
	pos: Vector3,
	hp: number,
	maxHp: number,
	alive: boolean,
	model: Model?,
	contrib: { [Player]: number },
	seed: number,
	lucky: string?,
	range: number?,
	dive: number?, -- Rift Dive run id: pays into the run's haul via onBreak, never respawns
	onBreak: ((any) -> ())?,
	mob: boolean?, -- a moving dive monster (pos is kept up to date by its AI)
}

local crystals: { [number]: Crystal } = {}
local RUSH_INTERVAL = 240
local RUSH_DURATION = 40
local rushUntil = 0 -- os.clock() until which Crystal Rush is active

-- Rift Surge: hits charge a personal meter; a full meter unleashes 20s of power with chain breaks
local SURGE_DURATION = 20
local SURGE_CHAIN_RANGE = 22
local meter: { [Player]: number } = {}
local surgeUntil: { [Player]: number } = {}
local function surging(p: Player): boolean
	return (surgeUntil[p] or 0) > os.clock()
end
local function charge(p: Player, amount: number)
	if surging(p) then
		return
	end
	local m = math.min(100, (meter[p] or 0) + amount)
	meter[p] = m
	p:SetAttribute("RiftMeter", math.floor(m))
	if m >= 100 then
		meter[p] = 0
		surgeUntil[p] = os.clock() + SURGE_DURATION
		p:SetAttribute("RiftMeter", 0)
		p:SetAttribute("SurgeEnds", workspace:GetServerTimeNow() + SURGE_DURATION)
		PlayerData.fx(p, "SurgeStart", { duration = SURGE_DURATION })
		task.delay(SURGE_DURATION, function()
			if p.Parent then
				p:SetAttribute("SurgeEnds", nil)
			end
		end)
	end
end
local lastHit: { [Player]: number } = {}
local combo: { [Player]: { n: number, t: number } } = {}
local petTarget: { [Player]: { id: number, t: number } } = {}
local folder: Folder
local rng = Random.new()

local titanPayout: (Crystal) -> () = function(_: Crystal) end

local function spawnCrystal(c: Crystal)
	if c.kind == "Titan" then
		return -- the titan is spawned by its own event loop
	end
	if c.alive then
		return -- a Crystal Rush may already have respawned it
	end
	local def = Economy.Crystals[c.kind]
	c.lucky = nil
	local roll = rng:NextNumber()
	if roll < LUCKY.Rainbow.chance then
		c.lucky = "Rainbow"
	elseif roll < LUCKY.Rainbow.chance + LUCKY.Golden.chance then
		c.lucky = "Golden"
	end
	local hpMul = c.lucky and LUCKY[c.lucky].hp or 1
	c.hp = def.hp * hpMul
	c.maxHp = c.hp
	c.alive = true
	c.contrib = {}
	c.seed += 1
	local model = CrystalModel.build(c.kind, c.zone, c.pos, c.seed, c.lucky)
	model:SetAttribute("CrystalId", c.id)
	model:SetAttribute("Kind", c.kind)
	model:SetAttribute("Zone", c.zone)
	model:SetAttribute("HP", c.hp)
	model:SetAttribute("MaxHP", c.maxHp)
	model:SetAttribute("Lucky", c.lucky)
	model.Parent = folder
	CollectionService:AddTag(model, "Crystal")
	c.model = model
	if c.lucky == "Rainbow" then
		PlayerData.fxAll("LuckySpawn", { id = c.id, pos = c.pos, zone = c.zone })
	end
end

local function payout(c: Crystal)
	if c.onBreak then
		c.onBreak(c)
		return
	end
	local def = Economy.Crystals[c.kind]
	local valueMul = (c.lucky and LUCKY[c.lucky].value or 1) * (os.clock() < rushUntil and 2 or 1)
	local total = 0
	for _, dmg in c.contrib do
		total += dmg
	end
	for player, dmg in c.contrib do
		if player.Parent then
			local share = math.clamp(dmg / math.max(total, 1), 0, 1)
			local cb = combo[player]
			local comboYield = (1 + math.min(cb and cb.n or 0, COMBO_MAX) / COMBO_MAX) * (surging(player) and 2 or 1)
			PlayerData.mutate(player, function(data)
				local cap = Stats.capacity(data)
				local units = math.max(1, math.floor(def.units * Stats.yield(data) * share * comboYield + 0.5))
				local add = math.min(units, cap - data.backpack.count)
				if add > 0 then
					data.backpack.count += add
					data.backpack.value += add * def.value * valueMul
				end
				Progress.bump(data, "mined", 1)
				Progress.petXp(player, data, data.equipped, (Economy.PetLevel.BREAK_XP[c.zone] or 1) * (c.lucky and 3 or 1))
				Progress.addXp(data, math.max(1, math.floor(def.xp * share * (c.lucky and 3 or 1) + 0.5)))
				-- random drops (only for players who did a real share of the work)
				local drop: any = nil
				if share >= 0.3 then
					local r = rng:NextNumber()
					local eggChance = 0.012 * (c.lucky == "Rainbow" and 10 or (c.lucky == "Golden" and 3 or 1))
					if r < eggChance then
						local eggId = EGG_DROP[c.zone] or "Meadow"
						local stored = 0
						for _, n in data.eggs do
							stored += n
						end
						if stored < Economy.MAX_STORED_EGGS then
							data.eggs[eggId] = (data.eggs[eggId] or 0) + 1
							drop = { egg = eggId }
						end
					elseif r < eggChance + 0.08 then
						local coins = math.floor(def.units * def.value * valueMul * 2 * share + 0.5)
						Progress.addCoins(data, coins)
						drop = { coins = coins }
					end
				end
				PlayerData.fx(player, "Gain", {
					id = c.id,
					units = add,
					lost = units - add,
					pos = c.pos,
					zone = c.zone,
					lucky = c.lucky,
					drop = drop,
				})
			end)
		end
	end
end

-- Titan cleanup: destroys the model and skips the normal respawn timer.
local function oldModelTitan(c: Crystal): boolean
	if c.model then
		c.model:Destroy()
		c.model = nil
	end
	workspace:SetAttribute("TitanHP", nil)
	return true
end

-- Applies `dmg` from `player` (hand or pets) to crystal c. Returns true if it broke.
local function damage(c: Crystal, player: Player, dmg: number, byPet: boolean, crit: boolean?): boolean
	c.hp -= dmg
	c.contrib[player] = (c.contrib[player] or 0) + math.min(dmg, c.hp + dmg)
	local broke = c.hp <= 0
	PlayerData.fxAll("Hit", { id = c.id, hp = math.max(0, c.hp), max = c.maxHp, by = player.UserId, dmg = dmg, pet = byPet, crit = crit, combo = combo[player] and combo[player].n or 0 })
	if not broke then
		if c.model then
			c.model:SetAttribute("HP", math.max(0, c.hp))
		end
		if c.kind == "Titan" then
			workspace:SetAttribute("TitanHP", math.max(0, c.hp) / c.maxHp)
		end
		return false
	end
	c.alive = false
	local oldModel = c.model
	c.model = nil
	PlayerData.fxAll("Break", { id = c.id, pos = c.pos, zone = c.zone, kind = c.kind, lucky = c.lucky })
	if c.kind == "Titan" then
		titanPayout(c)
		if oldModel then
			oldModel:Destroy()
		end
		oldModelTitan(c)
		crystals[c.id] = nil
		return true
	else
		payout(c)
	end
	if not byPet then
		charge(player, 6)
	end
	if surging(player) and not byPet then
		-- chain lightning: up to 3 nearby crystals take half their health
		local targets = {}
		for _, o in crystals do
			if o.alive and o ~= c and not o.mob and o.zone == c.zone and o.dive == c.dive and (o.pos - c.pos).Magnitude <= SURGE_CHAIN_RANGE then
				table.insert(targets, o)
			end
		end
		table.sort(targets, function(a, b)
			return (a.pos - c.pos).Magnitude < (b.pos - c.pos).Magnitude
		end)
		for i = 1, math.min(3, #targets) do
			local o = targets[i]
			PlayerData.fxAll("Chain", { from = c.pos, to = o.pos })
			task.delay(0.12 * i, function()
				if o.alive then
					damage(o, player, o.maxHp * 0.55, true)
				end
			end)
		end
	end
	if oldModel then
		oldModel:Destroy()
	end
	for p, t in petTarget do
		if t.id == c.id then
			petTarget[p] = nil
			p:SetAttribute("PetTarget", nil)
		end
	end
	if c.dive then
		crystals[c.id] = nil
		return true
	end
	task.delay(os.clock() < rushUntil and 0.6 or Economy.Crystals[c.kind].respawn, function()
		spawnCrystal(c)
	end)
	return true
end

-- Returns a short reason string when a hit is rejected (used by dev tests; clients ignore it).
local function onMine(player: Player, target: any): string?
	if typeof(target) ~= "Instance" then
		return "bad target"
	end
	local model = target:IsA("Model") and target or target:FindFirstAncestorOfClass("Model")
	local id = model and model:GetAttribute("CrystalId")
	local c = typeof(id) == "number" and crystals[id] or nil
	if not c or not c.alive or c.model ~= model then
		return "no crystal"
	end
	local data = PlayerData.get(player)
	if not data or (not c.dive and not data.zones[c.zone]) then
		return "zone"
	end
	if c.dive and player:GetAttribute("DiveRun") ~= c.dive then
		return "dive"
	end
	if player:GetAttribute("DiveDowned") then
		return "downed"
	end
	if not Guard.near(player, c.pos + Vector3.new(0, 3, 0), c.range or MINE_RANGE) then
		return "range"
	end
	local now = os.clock()
	local cd = Stats.cooldown(data)
	if lastHit[player] and now - lastHit[player] < cd * COOLDOWN_SLACK then
		return "cooldown"
	end
	lastHit[player] = now
	if not c.dive and data.backpack.count >= Stats.capacity(data) then
		if Guard.rate(player, "fullToast", 2.5) then
			PlayerData.fx(player, "BackpackFull")
		end
		return "full"
	end
	-- combo
	local cb = combo[player]
	if cb and now - cb.t <= COMBO_WINDOW then
		cb.n = math.min(cb.n + 1, COMBO_MAX)
		cb.t = now
	else
		cb = { n = 1, t = now }
		combo[player] = cb
	end
	-- pets follow this crystal
	petTarget[player] = { id = c.id, t = now }
	player:SetAttribute("PetTarget", c.id)
	local mul = 1 + math.min(cb.n, COMBO_MAX) / (COMBO_MAX / 2) -- up to x3
	local surge = surging(player)
	local crit = surge or rng:NextNumber() < Stats.critChance(data)
	charge(player, crit and 3 or 1.4)
	-- DamageMul: server-only player attribute (dive relics)
	damage(c, player, Stats.damage(data) * mul * (crit and 3 or 1) * (surge and 3 or 1) * (player:GetAttribute("DamageMul") or 1) * (player:GetAttribute("PowerDmgMul") or 1), false, crit)
	return nil
end

-- Pets strike their owner's current target twice a second.
local function petTick()
	local now = os.clock()
	for player, t in petTarget do
		local c = crystals[t.id]
		local data = PlayerData.get(player)
		if not c or not c.alive or not data or now - t.t > 6 or #data.equipped == 0 then
			petTarget[player] = nil
			player:SetAttribute("PetTarget", nil)
			continue
		end
		if not Guard.near(player, c.pos, PET_RANGE) or (not c.dive and data.backpack.count >= Stats.capacity(data)) then
			continue
		end
		local power = Stats.upgradeValue(data, "Power")
		local pets = Stats.petBonuses(data)
		local dmg = 0
		for _, uid in data.equipped do
			local pet = data.pets[uid]
			local def = pet and Creatures.ById[pet.id]
			if def then
				dmg += (PET_DAMAGE[def.rarity] or 0.3) * (1 + (Stats.petLevel(pet) - 1) * Economy.PetLevel.PER_LEVEL)
			end
		end
		dmg *= power * (1 + pets.Mining / 200)
		if dmg > 0 then
			damage(c, player, dmg, true)
		end
	end
end

local function zoneOf(kind: string): string
	return Economy.Crystals[kind].zone
end

function CrystalService.start()
	folder = Instance.new("Folder")
	folder.Name = "Crystals"
	folder.Parent = workspace
	local nextId = 0
	for _, spot in CollectionService:GetTagged("CrystalSpot") do
		local kind = spot:GetAttribute("Kind")
		if typeof(kind) == "string" and Economy.Crystals[kind] then
			nextId += 1
			local c: Crystal = {
				id = nextId,
				kind = kind,
				zone = zoneOf(kind),
				pos = (spot :: BasePart).Position,
				hp = 0,
				maxHp = 0,
				alive = false,
				model = nil,
				contrib = {},
				seed = nextId * 17,
				lucky = nil,
			}
			crystals[nextId] = c
			spawnCrystal(c)
		end
	end
	Remotes.get("Mine").OnServerEvent:Connect(function(player, target)
		onMine(player, target)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastHit[player] = nil
		combo[player] = nil
		meter[player] = nil
		surgeUntil[player] = nil
		petTarget[player] = nil
		for _, c in crystals do
			c.contrib[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			petTick()
		end
	end)
	CrystalService.startTitans()
	-- Crystal Rush: everything respawns instantly and pays double for a short time
	workspace:SetAttribute("RushNext", workspace:GetServerTimeNow() + 120)
	task.spawn(function()
		task.wait(120)
		while true do
			rushUntil = os.clock() + RUSH_DURATION
			workspace:SetAttribute("RushEnds", workspace:GetServerTimeNow() + RUSH_DURATION)
			PlayerData.fxAll("RushStart", { duration = RUSH_DURATION })
			for _, c in crystals do
				if not c.alive then
					spawnCrystal(c)
				end
			end
			task.wait(RUSH_DURATION)
			workspace:SetAttribute("RushEnds", nil)
			workspace:SetAttribute("RushNext", workspace:GetServerTimeNow() + RUSH_INTERVAL)
			PlayerData.fxAll("RushEnd", {})
			task.wait(RUSH_INTERVAL)
		end
	end)
end

-- Crystal Titan event ------------------------------------------------------------------------------
local TITAN_INTERVAL = 150
local TITAN_TIME = 100
local titan: Crystal? = nil
local titanEnds = 0

titanPayout = function(c: Crystal)
	local ranking = {}
	local total = 0
	for p, dmg in c.contrib do
		if p.Parent then
			table.insert(ranking, { p = p, dmg = dmg })
			total += dmg
		end
	end
	table.sort(ranking, function(a, b)
		return a.dmg > b.dmg
	end)
	local names = {}
	for rank, e in ranking do
		local share = e.dmg / math.max(total, 1)
		table.insert(names, e.p.DisplayName)
		PlayerData.mutate(e.p, function(data)
			local scale = ({ 1, 8, 60 })[Stats.bestZone(data)]
			local coins = math.floor((600 + 2400 * share) * scale)
			Progress.addCoins(data, coins)
			Progress.addXp(data, math.floor(80 + 200 * share))
			Progress.bump(data, "titans", 1)
			local egg = rank == 1 and "RareRift" or (rank <= 3 and "Rift" or nil)
			if egg then
				local stored = 0
				for _, n in data.eggs do
					stored += n
				end
				if stored < Economy.MAX_STORED_EGGS then
					data.eggs[egg] = (data.eggs[egg] or 0) + 1
				else
					egg = nil
				end
			end
			PlayerData.fx(e.p, "TitanReward", { rank = rank, coins = coins, egg = egg, share = share, players = #ranking })
		end)
	end
	PlayerData.fxAll("TitanDown", { pos = c.pos, top = names[1] })
	titan = nil
	workspace:SetAttribute("TitanEnds", nil)
	workspace:SetAttribute("TitanNext", workspace:GetServerTimeNow() + TITAN_INTERVAL)
end

local function spawnTitan()
	local Layout = require(ReplicatedStorage.Shared.Layout)
	-- off to the side of the quarry: the middle belongs to the Rift Dive pad
	local pos = Layout.TITAN_SPOT
	local hit = workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -90, 0), (function()
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { workspace.Terrain }
		return rp
	end)())
	if hit then
		pos = hit.Position
	end
	local players = math.max(1, #Players:GetPlayers())
	local id = 100000
	local c: Crystal = {
		id = id,
		kind = "Titan",
		zone = "Meadow",
		pos = pos,
		hp = 0,
		maxHp = 0,
		alive = true,
		model = nil,
		contrib = {},
		seed = os.time(),
		lucky = nil,
		range = 26,
	}
	c.hp = Economy.Crystals.Titan.hp * (0.6 + 0.4 * players)
	c.maxHp = c.hp
	local model = CrystalModel.build("MeadowBig", "Caverns", pos, c.seed, "Rainbow")
	model:ScaleTo(3.2)
	model.Name = "CrystalTitan"
	model:SetAttribute("CrystalId", id)
	model:SetAttribute("Kind", "Titan")
	model:SetAttribute("Zone", "Meadow")
	model:SetAttribute("HP", c.hp)
	model:SetAttribute("MaxHP", c.maxHp)
	local hb = model:FindFirstChild("Hitbox", true) :: BasePart?
	if hb then
		for _, g in hb:GetChildren() do
			if g:IsA("BillboardGui") then
				g:Destroy()
			end
		end
	end
	model.Parent = folder
	CollectionService:AddTag(model, "Crystal")
	c.model = model
	crystals[id] = c
	titan = c
	titanEnds = os.clock() + TITAN_TIME
	workspace:SetAttribute("TitanHP", 1)
	workspace:SetAttribute("TitanEnds", workspace:GetServerTimeNow() + TITAN_TIME)
	workspace:SetAttribute("TitanNext", nil)
	PlayerData.fxAll("TitanSpawn", { pos = pos })
end

function CrystalService.startTitans()
	workspace:SetAttribute("TitanNext", workspace:GetServerTimeNow() + 60)
	task.spawn(function()
		task.wait(60)
		while true do
			if not titan then
				spawnTitan()
			end
			while titan and titan.alive and os.clock() < titanEnds do
				task.wait(0.5)
			end
			if titan and titan.alive then
				-- escaped: nobody finished it in time
				titan.alive = false
				oldModelTitan(titan)
				crystals[titan.id] = nil
				titan = nil
				workspace:SetAttribute("TitanEnds", nil)
				workspace:SetAttribute("TitanNext", workspace:GetServerTimeNow() + TITAN_INTERVAL)
				PlayerData.fxAll("TitanEscape", {})
			end
			task.wait(TITAN_INTERVAL)
		end
	end)
end
CrystalService.debugTitan = spawnTitan

-- Rift Dive crystals -------------------------------------------------------------------------------
local nextDiveId = 200000

-- monsters walk through dive crystals instead of getting stuck on (or stacked onto) their hitboxes
local PhysicsService = game:GetService("PhysicsService")
pcall(function()
	PhysicsService:RegisterCollisionGroup("DiveCrystal")
	PhysicsService:RegisterCollisionGroup("DiveMob")
	PhysicsService:CollisionGroupSetCollidable("DiveCrystal", "DiveMob", false)
end)
CrystalService.MOB_GROUP = "DiveMob"

-- Spawns a one-shot crystal for a dive run. onBreak(c) receives the crystal with c.contrib filled.
function CrystalService.addDive(run: number, kind: string, zone: string, pos: Vector3, hp: number, parent: Instance, onBreak: (any) -> (), luckMul: number?): number
	nextDiveId += 1
	local c: Crystal = {
		id = nextDiveId,
		kind = kind,
		zone = zone,
		pos = pos,
		hp = hp,
		maxHp = hp,
		alive = true,
		model = nil,
		contrib = {},
		seed = nextDiveId * 7,
		lucky = nil,
		dive = run,
		onBreak = onBreak,
	}
	local roll = rng:NextNumber()
	local luck = 1.5 * (luckMul or 1)
	if roll < LUCKY.Rainbow.chance * luck then
		c.lucky = "Rainbow"
	elseif roll < (LUCKY.Rainbow.chance + LUCKY.Golden.chance) * luck then
		c.lucky = "Golden"
	end
	if c.lucky then
		c.hp *= LUCKY[c.lucky].hp
		c.maxHp = c.hp
	end
	local model = CrystalModel.build(kind, zone, pos, c.seed, c.lucky)
	model:SetAttribute("CrystalId", c.id)
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Zone", zone)
	model:SetAttribute("HP", c.hp)
	model:SetAttribute("MaxHP", c.maxHp)
	model:SetAttribute("Lucky", c.lucky)
	model:SetAttribute("Dive", run)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = "DiveCrystal"
		end
	end
	model.Parent = parent
	CollectionService:AddTag(model, "Crystal")
	c.model = model
	crystals[c.id] = c
	return c.id
end

-- Registers a dive monster model as a mineable target: pickaxe, combo, crits and pets all hit it.
-- The model must contain a "Hitbox" part (direct child). Returns the live record; the monster AI
-- keeps record.pos updated (ground point under the monster).
function CrystalService.addDiveMob(run: number, model: Model, zone: string, hp: number, range: number, onBreak: (any) -> ()): any
	nextDiveId += 1
	local c: Crystal = {
		id = nextDiveId,
		kind = "Mob",
		zone = zone,
		pos = model:GetPivot().Position,
		hp = hp,
		maxHp = hp,
		alive = true,
		model = model,
		contrib = {},
		seed = nextDiveId,
		lucky = nil,
		range = range,
		dive = run,
		onBreak = onBreak,
		mob = true,
	}
	model:SetAttribute("CrystalId", c.id)
	model:SetAttribute("Kind", "Mob")
	model:SetAttribute("Zone", zone)
	model:SetAttribute("HP", hp)
	model:SetAttribute("MaxHP", hp)
	model:SetAttribute("Dive", run)
	model:SetAttribute("Mob", true)
	model:SetAttribute("Range", range)
	CollectionService:AddTag(model, "Crystal")
	crystals[c.id] = c
	return c
end

CrystalService.LUCKY_VALUE = { Golden = LUCKY.Golden.value, Rainbow = LUCKY.Rainbow.value }

-- Live targets a player may hit within r of center (their dive run's crystals + monsters, or unlocked
-- surface crystals), nearest first. Each entry: { id, pos, mob, boss, hp, maxHp }.
function CrystalService.targets(player: Player, center: Vector3, r: number): { any }
	local data = PlayerData.get(player)
	local run = player:GetAttribute("DiveRun")
	local out = {}
	if not data then
		return out
	end
	for _, c in crystals do
		if not c.alive or not c.model then
			continue
		end
		if run then
			if c.dive ~= run then
				continue
			end
		elseif c.dive or not data.zones[c.zone] then
			continue
		end
		local d = (c.pos - center).Magnitude
		if d <= r + (c.mob and 3 or 0) then
			table.insert(out, { c = c, d = d })
		end
	end
	table.sort(out, function(a, b)
		return a.d < b.d
	end)
	for i, e in out do
		out[i] = e.c
	end
	return out
end

-- A creature power hits record c for dmg (counts as the player's damage, no surge charge).
function CrystalService.powerHit(player: Player, c: any, dmg: number, crit: boolean?): boolean
	if not c.alive then
		return false
	end
	if not c.dive then
		local data = PlayerData.get(player)
		if data and data.backpack.count >= Stats.capacity(data) then
			return false -- surface: a full bag can't hold more
		end
	end
	petTarget[player] = { id = c.id, t = os.clock() }
	player:SetAttribute("PetTarget", c.id)
	return damage(c, player, dmg, true, crit)
end

-- Removes one dive crystal/monster without a reward (a bomber that blew itself up).
function CrystalService.removeDive(id: number)
	local c = crystals[id]
	if not c then
		return
	end
	c.alive = false
	if c.model then
		c.model:Destroy()
		c.model = nil
	end
	crystals[id] = nil
end

-- Removes every crystal of a dive run (floor change / run end).
function CrystalService.clearDive(run: number)
	for id, c in crystals do
		if c.dive == run then
			c.alive = false
			if c.model then
				c.model:Destroy()
				c.model = nil
			end
			crystals[id] = nil
		end
	end
	for p, t in petTarget do
		if not crystals[t.id] then
			petTarget[p] = nil
			p:SetAttribute("PetTarget", nil)
		end
	end
end

-- Test helpers
function CrystalService.debugList(): { Crystal }
	local out = {}
	for _, c in crystals do
		table.insert(out, c)
	end
	return out
end
CrystalService.onMine = onMine

return CrystalService
