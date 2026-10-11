--!strict
-- Rift Dive runs. Stand on the dive pad in the Crystal Mines -> short countdown -> everyone on the pad
-- drops into a fresh collapsing cave. Mine crystals for a haul that is NOT yours yet; the floor timer
-- runs down while rocks rain from the ceiling. Walk into EXTRACT to bank it (with a depth bonus) or
-- into DEEPER to risk it for the next, richer floor. Time out or get crushed and the haul is gone.
--
-- The haul lives only in server memory. Player attributes drive the client HUD:
--   DiveRun (run id), DiveFloor, DiveEnds (server time), DiveLoot (coins at risk), DiveEggs, DiveReady

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Dive = require(Shared.Config.Dive)
local Economy = require(Shared.Config.Economy)
local Layout = require(Shared.Layout)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local CrystalService = require(script.Parent.CrystalService)
local IslandService = require(script.Parent.IslandService)
local DiveRoom = require(script.Parent.DiveRoom)
local DiveMobs = require(script.Parent.DiveMobs)
local PetService = require(script.Parent.PetService)

local DiveService = {}

type Haul = { coins: number, eggs: { [string]: number }, shards: number }
type Run = {
	id: number,
	slot: number,
	origin: Vector3,
	floor: number,
	token: number, -- bumps on every floor change; stale loops stop
	players: { [Player]: boolean },
	ready: { [Player]: boolean }, -- stepped into DEEPER, waiting for the others
	haul: { [Player]: Haul },
	room: DiveRoom.Room?,
	endsAt: number, -- os.clock()
	busy: boolean, -- floor transition in progress
	boss: any?, -- boss record (CrystalService) on boss floors
	lastHit: { [Player]: string }, -- what hurt each diver last (death message)
	heals: { { pos: Vector3, model: Model? } },
	folder: Folder, -- everything this run builds lives in here
	chest: { pos: Vector3, model: Model, open: boolean }?, -- treasure vault chest (behind a crystal seal)
	mod: Dive.Mod?, -- this floor's modifier
	startFloor: number, -- checkpoint the run started on (bonus + shards count from here)
	relics: { [Player]: { [string]: boolean } }, -- relics each diver picked this run
	offers: { [Player]: { string } }, -- relic choices waiting for a pick
	secondWindUsed: { [Player]: boolean },
	downed: { [Player]: { endsAt: number, progress: number } }, -- knocked down, waiting for a revive
	forceDown: boolean?, -- dev: allow going down while solo
	daily: number?, -- UTC day of a Daily Rift run (fixed caves + modifiers, blessing relic)
}

local runs: { [number]: Run } = {}
local playerRun: { [Player]: Run } = {}
local slotsUsed: { [number]: boolean } = {}
local nextRunId = 0
local rng = Random.new()
local divesFolder: Folder

local GATE_RANGE = 4.5 -- walk into the gate's ring (its center is ~4 studs above the floor)

local function now(): number
	return os.clock()
end

local function serverTime(): number
	return workspace:GetServerTimeNow()
end

local function members(run: Run): { Player }
	local list = {}
	for p in run.players do
		table.insert(list, p)
	end
	return list
end

local function fxRun(run: Run, kind: string, payload: any?)
	for p in run.players do
		PlayerData.fx(p, kind, payload)
	end
end

local function zoneScale(data: any): number
	return ({ 1, 8, 60 })[Stats.bestZone(data)] or 1
end

local function setAttrs(player: Player, run: Run?)
	if not run then
		for _, a in { "DiveRun", "DiveFloor", "DiveEnds", "DiveLoot", "DiveEggs", "DiveShards", "DiveReady", "DiveParty", "DiveBoss", "DiveBossHP", "DiveMod", "DiveStart", "DiveDaily" } do
			player:SetAttribute(a, nil)
		end
		return
	end
	local h = run.haul[player]
	local eggs = 0
	for _, n in h and h.eggs or {} do
		eggs += n
	end
	player:SetAttribute("DiveRun", run.id)
	player:SetAttribute("DiveFloor", run.floor)
	player:SetAttribute("DiveEnds", serverTime() + math.max(0, run.endsAt - now()))
	player:SetAttribute("DiveLoot", h and h.coins or 0)
	player:SetAttribute("DiveEggs", eggs)
	player:SetAttribute("DiveShards", h and h.shards or 0)
	player:SetAttribute("DiveReady", run.ready[player] or nil)
	local n = 0
	for _ in run.players do
		n += 1
	end
	player:SetAttribute("DiveParty", n)
	player:SetAttribute("DiveMod", run.mod and run.mod.id or nil)
	player:SetAttribute("DiveStart", run.startFloor)
	player:SetAttribute("DiveDaily", run.daily ~= nil or nil)
	local boss = run.boss
	player:SetAttribute("DiveBoss", boss and boss.alive and Dive.boss(run.floor).name or nil)
	player:SetAttribute("DiveBossHP", boss and boss.alive and math.clamp(boss.hp / boss.maxHp, 0, 1) or nil)
end

local function hasRelic(run: Run, p: Player, id: string): boolean
	local r = run.relics[p]
	return r ~= nil and r[id] == true
end

-- Damage from rocks / monsters. Divers waiting at DEEPER are safe.
local applyRelics: (Run?, Player) -> ()

local function hurt(run: Run, p: Player, dmg: number, kind: string)
	if run.ready[p] or not run.players[p] or run.downed[p] then
		return
	end
	local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		-- creature powers: a dash makes you untouchable for a moment, Shell Guard soaks damage
		if (p:GetAttribute("IFrameUntil") or 0) > serverTime() then
			return
		end
		run.lastHit[p] = kind
		if hasRelic(run, p, "ThickSkin") then
			dmg *= 0.75
		end
		local shield = p:GetAttribute("PowerShield")
		if typeof(shield) == "number" and shield > 0 and (p:GetAttribute("PowerShieldEnds") or 0) > serverTime() then
			local absorbed = math.min(shield, dmg)
			shield -= absorbed
			dmg -= absorbed
			p:SetAttribute("PowerShield", if shield > 0.5 then shield else nil)
			PlayerData.fx(p, "PowerShieldHit", { left = shield, broke = shield <= 0.5 })
			if dmg <= 0 then
				return
			end
		end
		if dmg >= hum.Health and hasRelic(run, p, "SecondWind") and not run.secondWindUsed[p] then
			run.secondWindUsed[p] = true
			hum.Health = hum.MaxHealth * 0.3
			PlayerData.fx(p, "DiveSecondWind", {})
			return
		end
		if dmg >= hum.Health then
			-- in a party (with someone still standing) you go down instead of dying
			local standing = 0
			for q in run.players do
				if q ~= p and not run.downed[q] then
					standing += 1
				end
			end
			if standing > 0 or run.forceDown then
				run.downed[p] = { endsAt = now() + Dive.DOWN_TIME, progress = 0 }
				hum.Health = 1
				p:SetAttribute("DiveDowned", serverTime() + Dive.DOWN_TIME)
				p:SetAttribute("DiveRevive", 0)
				applyRelics(run, p)
				for q in run.players do
					PlayerData.fx(q, "DiveDowned", { name = p.DisplayName, me = q == p })
				end
				return
			end
		end
		hum:TakeDamage(dmg)
		PlayerData.fx(p, "DiveHurt", { hp = hum.Health, kind = kind })
	end
end

local function relicList(run: Run, p: Player): string
	local ids = {}
	for id in run.relics[p] or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- applies the stat side of relics (damage / speed) through server-only attributes; downed divers crawl
applyRelics = function(run: Run?, p: Player)
	local function has(id: string): boolean
		return run ~= nil and hasRelic(run, p, id)
	end
	local down = run ~= nil and run.downed[p] ~= nil
	p:SetAttribute("DamageMul", has("SharpEdge") and 1.4 or nil)
	p:SetAttribute("SpeedMul", if down then 0.2 elseif has("SwiftBoots") then 1.25 else nil)
	p:SetAttribute("DiveRelics", run and relicList(run, p) or nil)
	IslandService.applySpeed(p)
end

local function pickRelic(run: Run, p: Player, id: string): boolean
	local offer = run.offers[p]
	if not offer or not table.find(offer, id) then
		return false
	end
	run.offers[p] = nil
	run.relics[p] = run.relics[p] or {}
	run.relics[p][id] = true
	applyRelics(run, p)
	PlayerData.fx(p, "RelicPicked", { id = id })
	return true
end

-- offers 3 relics the diver does not own yet; a random one is taken if they do not choose in time
local function offerRelics(run: Run, p: Player)
	if run.offers[p] then
		return
	end
	local pool = {}
	for _, r in Dive.RELICS do
		if not hasRelic(run, p, r.id) then
			table.insert(pool, r.id)
		end
	end
	if #pool == 0 then
		return
	end
	local picks = {}
	while #picks < 3 and #pool > 0 do
		table.insert(picks, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	run.offers[p] = picks
	PlayerData.fx(p, "RelicOffer", { ids = picks, time = Dive.RELIC_PICK_TIME })
	task.delay(Dive.RELIC_PICK_TIME + 0.5, function()
		if run.offers[p] == picks and run.players[p] then
			pickRelic(run, p, picks[rng:NextInteger(1, #picks)])
		end
	end)
end

-- back out in front of the pad (west, towards the arrival) - never on it, or the next countdown
-- would pull you straight into another dive
local function exitCFrame(): CFrame
	local p = Layout.DIVE_GATE + Vector3.new(-(Dive.LOBBY_RADIUS + rng:NextNumber(5, 9)), 5, rng:NextNumber(-7, 7))
	return CFrame.lookAt(p, Vector3.new(Layout.DIVE_GATE.X, p.Y, Layout.DIVE_GATE.Z))
end

local function sendOut(player: Player)
	if Guard.root(player) then
		IslandService.teleport(player, exitCFrame(), "Meadow")
		player:SetAttribute("Area", "Mines")
	end
end

local endRun: (Run) -> ()
local nextFloor: (Run) -> ()

-- Removes a player from their run. `banked` = extracted (haul paid out), otherwise the haul is lost.
local function leave(player: Player, reason: string)
	local run = playerRun[player]
	if not run then
		return
	end
	local haul = run.haul[player] or { coins = 0, eggs = {}, shards = 0 }
	playerRun[player] = nil
	run.players[player] = nil
	run.ready[player] = nil
	run.lastHit[player] = nil
	run.relics[player] = nil
	run.offers[player] = nil
	run.downed[player] = nil
	player:SetAttribute("DiveDowned", nil)
	player:SetAttribute("DiveRevive", nil)
	if player.Parent then
		applyRelics(nil, player)
	end
	run.haul[player] = nil
	setAttrs(player, nil)
	local root = Guard.root(player)
	if root then
		root.Anchored = false
	end
	-- Rift Armor only lasts while diving
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.MaxHealth > 100 and hum.MaxHealth < 1e5 then
		hum.MaxHealth = 100
	end
	if reason == "extract" then
		local bonus = 1 + Dive.DEPTH_BONUS * (run.floor - run.startFloor)
		local coins = math.floor(haul.coins * bonus)
		local shards = haul.shards + (if run.floor > run.startFloor then Dive.extractShards(run.floor) else 0)
		local stored = {}
		local daily: any = nil
		local prevBest = 0
		local depth = {}
		local nextDepth: any = nil
		PlayerData.mutate(player, function(data)
			prevBest = data.stats.diveBest or 0
			Progress.addCoins(data, coins)
			data.shards += shards
			Progress.bump(data, "shardsEarned", shards)
			local total = 0
			for _, n in data.eggs do
				total += n
			end
			for egg, n in haul.eggs do
				local fit = math.clamp(Economy.MAX_STORED_EGGS - total, 0, n)
				if fit > 0 then
					data.eggs[egg] = (data.eggs[egg] or 0) + fit
					total += fit
					stored[egg] = fit
				end
			end
			data.stats.diveBest = math.max(data.stats.diveBest or 0, run.floor)
			Progress.bump(data, "dives", 1)
			Progress.bump(data, "diveCoins", coins)
			Progress.addXp(data, 20 * run.floor)
			-- Daily Rift: today's best floor + reward tiers (each pays once per day)
			if run.daily then
				local dr = data.dailyRift
				if dr.day ~= run.daily then
					dr.day, dr.best, dr.paid = run.daily, 0, 0
				end
				daily = { floor = run.floor, prev = dr.best, rewards = {} }
				dr.best = math.max(dr.best, run.floor)
				for i, t in Dive.DAILY_TIERS do
					if i > dr.paid and run.floor >= t.floor then
						dr.paid = i
						data.shards += t.shards
						Progress.bump(data, "shardsEarned", t.shards)
						if t.egg and total < Economy.MAX_STORED_EGGS then
							data.eggs[t.egg] = (data.eggs[t.egg] or 0) + 1
							total += 1
						end
						table.insert(daily.rewards, { floor = t.floor, shards = t.shards, egg = t.egg })
					end
				end
				Progress.bump(data, "dailyRifts", 1)
			end
			-- depth rewards: once each, the first time you extract from that deep
			for i, t in Dive.DEPTH_REWARDS do
				if i > data.depthPaid and run.floor >= t.floor then
					data.depthPaid = i
					data.shards += t.shards
					Progress.bump(data, "shardsEarned", t.shards)
					if t.egg and total < Economy.MAX_STORED_EGGS then
						data.eggs[t.egg] = (data.eggs[t.egg] or 0) + 1
						total += 1
					end
					if t.creature then
						PetService.giveCreature(player, data, t.creature, true)
					end
					table.insert(depth, { floor = t.floor, shards = t.shards, egg = t.egg, creature = t.creature })
				end
			end
			local nt = Dive.DEPTH_REWARDS[data.depthPaid + 1]
			nextDepth = nt and { floor = nt.floor, text = Dive.depthRewardText(nt) }
		end)
		PlayerData.fx(player, "DiveExtract", { coins = coins, base = haul.coins, bonus = bonus, eggs = stored, floor = run.floor, start = run.startFloor, best = prevBest, shards = shards, daily = daily, depth = depth, nextDepth = nextDepth })
		sendOut(player)
	elseif reason ~= "quit" then
		-- Haul Insurance pays out a share of the lost coins
		local kept = 0
		local data = PlayerData.get(player)
		if data and haul.coins > 0 then
			kept = math.floor(haul.coins * Dive.bonus(data, "Insurance"))
			if kept > 0 then
				PlayerData.mutate(player, function(d)
					Progress.addCoins(d, kept)
				end)
			end
		end
		PlayerData.fx(player, "DiveLost", { reason = reason, coins = haul.coins - kept, kept = kept, shards = haul.shards, eggs = haul.eggs, floor = run.floor, start = run.startFloor })
		if reason ~= "crushed" then
			sendOut(player)
		end
	end
	for p in run.players do
		PlayerData.fx(p, "DiveMate", { name = player.DisplayName, reason = reason })
		setAttrs(p, run)
	end
	-- the rest may all be waiting at DEEPER already
	if next(run.players) == nil then
		endRun(run)
	elseif not run.busy then
		local allReady = true
		for p in run.players do
			if not run.ready[p] then
				allReady = false
			end
		end
		if allReady then
			task.spawn(nextFloor, run)
		end
	end
end

-- Damage per second the party deals with plain hits; crystals scale with it so every player level
-- gets the same "a few seconds per crystal" feel.
local function partyDps(run: Run): number
	local dps = 0
	for p in run.players do
		local data = PlayerData.get(p)
		if data then
			dps += Stats.damage(data) / math.max(Stats.cooldown(data), 0.1)
		end
	end
	return math.max(dps, 1)
end

local function onCrystalBreak(run: Run, floor: number, big: boolean, c: any, valueMul: number?)
	if run.floor ~= floor then
		return
	end
	local total = 0
	for _, d in c.contrib do
		total += d
	end
	local luckyMul = c.lucky and (CrystalService.LUCKY_VALUE :: any)[c.lucky] or 1
	for player, dmg in c.contrib do
		if not run.players[player] then
			continue
		end
		local share = math.clamp(dmg / math.max(total, 1), 0, 1)
		local data = PlayerData.get(player)
		if not data then
			continue
		end
		local h = run.haul[player]
		local pets = Stats.petBonuses(data)
		local greedy = hasRelic(run, player, "Greedy") and 1.25 or 1
		local coins = math.max(1, math.floor(Dive.crystalValue(floor, big) * greedy * (valueMul or 1) * (run.mod and run.mod.value or 1) * (1 + Dive.bonus(data, "Prospector")) * zoneScale(data) * (1 + pets.Sell / 100) * luckyMul * share + 0.5))
		h.coins += coins
		local egg: string? = nil
		if share >= 0.3 then
			local id, chance = Dive.eggDrop(floor)
			if id and rng:NextNumber() < chance * (c.lucky and 4 or 1) * (hasRelic(run, player, "EggMagnet") and 2 or 1) then
				h.eggs[id] = (h.eggs[id] or 0) + 1
				egg = id
			end
		end
		PlayerData.mutate(player, function(d)
			Progress.bump(d, "mined", 1)
			Progress.petXp(player, d, d.equipped, (Economy.PetLevel.BREAK_XP.Caverns or 1) * (big and 2 or 1) * (c.lucky and 3 or 1))
			Progress.addXp(d, math.floor((big and 10 or 4) * (1 + floor * 0.25)))
		end)
		if hasRelic(run, player, "Vampiric") then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum.Health = math.min(hum.MaxHealth, hum.Health + 6)
			end
		end
		PlayerData.fx(player, "DiveGain", { coins = coins, total = h.coins, pos = c.pos, egg = egg, lucky = c.lucky, zone = c.zone })
		setAttrs(player, run)
	end
end

-- Boss down: every diver still in the run gets the full prize (it is a team fight), DEEPER opens.
local function onBossDown(run: Run, floor: number)
	if run.floor ~= floor then
		return
	end
	run.boss = nil
	local egg = floor >= 10 and "RareRift" or "Rift"
	for p in run.players do
		local data = PlayerData.get(p)
		local h = run.haul[p]
		if data and h then
			local pets = Stats.petBonuses(data)
			local coins = math.floor(Dive.crystalValue(floor, true) * 6 * zoneScale(data) * (1 + pets.Sell / 100) * (hasRelic(run, p, "Greedy") and 1.25 or 1))
			h.coins += coins
			h.eggs[egg] = (h.eggs[egg] or 0) + 1
			h.shards += Dive.bossShards(floor)
			local unlocked = false
			PlayerData.mutate(p, function(d)
				if floor + 1 > d.diveCheckpoint then
					d.diveCheckpoint = floor + 1
					unlocked = true
				end
				Progress.bump(d, "bosses", 1)
				Progress.addXp(d, 60 * floor)
				Progress.petXp(p, d, d.equipped, 40 * floor)
			end)
			PlayerData.fx(p, "DiveBossDown", { name = Dive.boss(floor).name, coins = coins, egg = egg, total = h.coins, shards = Dive.bossShards(floor), checkpoint = unlocked and floor + 1 or nil })
			task.delay(3.5, function()
				if run.players[p] and run.floor == floor then
					offerRelics(run, p)
				end
			end)
		end
		setAttrs(p, run)
	end
	local room = run.room
	local gate = room and room.folder:FindFirstChild("DeeperGate")
	local seal = gate and gate:FindFirstChild("Seal")
	if seal then
		seal:Destroy()
	end
end

local function spawnMobs(run: Run)
	local room = run.room :: DiveRoom.Room
	local floor = run.floor
	local token = run.token
	local ctx: DiveMobs.Ctx = {
		run = run.id,
		floor = floor,
		zone = Dive.band(floor).zone,
		origin = run.origin,
		folder = room.folder,
		divers = function()
			local list = {}
			for p in run.players do
				if not run.ready[p] and not run.downed[p] then
					table.insert(list, p)
				end
			end
			return list
		end,
		hurt = function(p: Player, dmg: number, kind: string)
			hurt(run, p, dmg, kind)
		end,
		fx = function(kind: string, payload: any)
			fxRun(run, kind, payload)
		end,
		onKill = function(rec: any, kind: string)
			if kind == "Boss" then
				onBossDown(run, floor)
			else
				onCrystalBreak(run, floor, false, rec, (kind == "Hound" and 2.2 or 1.3) * (run.mod and run.mod.mobValue or 1))
			end
		end,
		alive = function()
			return run.token == token and runs[run.id] ~= nil
		end,
		mobMul = run.mod and run.mod.mobs,
	}
	run.boss = DiveMobs.spawnFloor(ctx, room.mobSpots, room.bossSpot, partyDps(run))
	if run.boss then
		fxRun(run, "DiveBossSpawn", { name = Dive.boss(floor).name, floor = floor })
	end
end

-- Life Bloom: a mint crystal flower with a floating healing orb (the client bobs the orb).
local function bloomModel(pos: Vector3, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = "LifeBloom"
	local mint = Color3.fromRGB(110, 255, 170)
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Shape = Enum.PartType.Cylinder
	base.Size = Vector3.new(0.6, 3.6, 3.6)
	base.CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	base.Color = Color3.fromRGB(50, 80, 70)
	base.Material = Enum.Material.Slate
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.Parent = m
	for k = 1, 5 do
		local a = k / 5 * math.pi * 2
		local leaf = Instance.new("Part")
		leaf.Name = "Petal"
		leaf.Size = Vector3.new(0.5, 2.2, 0.9)
		leaf.CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 0.9, 1.1, math.sin(a) * 0.9)) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, -0.55)
		leaf.Color = mint
		leaf.Material = Enum.Material.Glass
		leaf.Transparency = 0.1
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CanQuery = false
		leaf.Parent = m
	end
	local orb = Instance.new("Part")
	orb.Name = "Orb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.3, 1.3, 1.3)
	orb.CFrame = CFrame.new(pos + Vector3.new(0, 3.4, 0))
	orb.Color = Color3.fromRGB(70, 240, 140)
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.Parent = m
	local light = Instance.new("PointLight")
	light.Color = mint
	light.Range = 14
	light.Brightness = 1.4
	light.Parent = orb
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(mint)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.35, 0)
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = 10
	pe.Speed = NumberRange.new(0.5, 1.5)
	pe.Acceleration = Vector3.new(0, 2, 0)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = orb
	m.PrimaryPart = base
	m:AddTag("DiveHeal")
	m.Parent = parent
	return m
end

local function spawnHeals(run: Run)
	local room = run.room :: DiveRoom.Room
	run.heals = {}
	for _, pos in room.healSpots do
		table.insert(run.heals, { pos = pos, model = bloomModel(pos, room.folder) })
	end
end

-- Pick up blooms you stand in (only when hurt). Boss arenas regrow them.
local function healTick(run: Run)
	for _, h in run.heals do
		if not h.model then
			continue
		end
		for p in run.players do
			local root = Guard.root(p)
			local hum = root and (p.Character :: Model):FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health < hum.MaxHealth - 1 and (root.Position - (h.pos + Vector3.new(0, 3, 0))).Magnitude < Dive.HEAL_RANGE then
				local amount = math.min(hum.MaxHealth * (Dive.HEAL_FRACTION + Dive.bonus(PlayerData.get(p), "Bloom")), hum.MaxHealth - hum.Health)
				hum.Health += amount
				h.model:Destroy()
				h.model = nil
				PlayerData.fx(p, "DiveHeal", { amount = math.floor(amount + 0.5), pos = h.pos })
				if Dive.isBossFloor(run.floor) then
					local token = run.token
					local room = run.room
					task.delay(Dive.HEAL_REGROW, function()
						if run.token == token and runs[run.id] and room then
							h.model = bloomModel(h.pos, room.folder)
						end
					end)
				end
				break
			end
		end
	end
end

-- Treasure vault: a crystal seal plugs a side cave; mine it open, walk to the chest, everyone wins.
local function chestModel(pos: Vector3, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = "TreasureChest"
	local wood = Color3.fromRGB(120, 76, 44)
	local gold = Color3.fromRGB(255, 200, 70)
	local function p(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = cf
		part.Color = color
		part.Material = mat
		part.Anchored = true
		part.CanCollide = name == "Body"
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = m
		return part
	end
	local base = CFrame.new(pos)
	p("Body", Vector3.new(4.4, 2.6, 3), base * CFrame.new(0, 1.3, 0), wood, Enum.Material.WoodPlanks)
	local lid = p("Lid", Vector3.new(4.5, 1.2, 3.1), base * CFrame.new(0, 3.2, 0), wood:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.WoodPlanks)
	lid:SetAttribute("Lid", true)
	for _, x in { -1.9, 1.9 } do
		p("Band", Vector3.new(0.35, 3.9, 3.2), base * CFrame.new(x, 1.95, 0), gold, Enum.Material.Metal)
	end
	p("Lock", Vector3.new(0.8, 0.9, 0.3), base * CFrame.new(0, 2.6, -1.6), gold, Enum.Material.Metal)
	local glow = p("Glow", Vector3.new(3.6, 0.3, 2.4), base * CFrame.new(0, 2.65, 0), Color3.fromRGB(255, 230, 140), Enum.Material.Neon)
	glow.Transparency = 0.3
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 110)
	light.Range = 14
	light.Brightness = 1.5
	light.Parent = glow
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(gold)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.4, 0)
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Rate = 8
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.Parent = glow
	m.PrimaryPart = m:FindFirstChild("Body") :: BasePart
	m.Parent = parent
	return m
end

local function spawnVault(run: Run)
	run.chest = nil
	local room = run.room :: DiveRoom.Room
	local v = room.vault
	if not v then
		return
	end
	local band = Dive.band(run.floor)
	local floor = run.floor
	-- the seal model is built by DiveRoom; it mines like a crystal (and never moves)
	CrystalService.addDiveMob(run.id, v.seal, band.zone, partyDps(run) * Dive.VAULT_WALL_HP, 12, function()
		if run.floor == floor then
			fxRun(run, "DiveVaultOpen", { pos = v.wall.Position })
		end
	end)
	run.chest = { pos = v.chest, model = chestModel(v.chest, room.folder), open = false }
end

local function openChest(run: Run, opener: Player)
	local chest = run.chest
	if not chest or chest.open then
		return
	end
	chest.open = true
	local lid = chest.model:FindFirstChild("Lid") :: BasePart?
	if lid then
		lid.CFrame = lid.CFrame * CFrame.new(0, 0.6, 1.4) * CFrame.Angles(math.rad(-70), 0, 0)
	end
	local floor = run.floor
	for p in run.players do
		local data = PlayerData.get(p)
		local h = run.haul[p]
		if data and h then
			local pets = Stats.petBonuses(data)
			local coins = math.floor(Dive.chestCoins(floor) * zoneScale(data) * (1 + pets.Sell / 100) * (1 + Dive.bonus(data, "Prospector")) * (hasRelic(run, p, "Greedy") and 1.25 or 1))
			h.coins += coins
			h.shards += Dive.CHEST_SHARDS
			local egg: string? = nil
			if rng:NextNumber() < Dive.CHEST_EGG_CHANCE then
				egg = floor >= 6 and "RareRift" or "Rift"
				h.eggs[egg :: string] = (h.eggs[egg :: string] or 0) + 1
			end
			PlayerData.fx(p, "DiveChest", { coins = coins, egg = egg, shards = Dive.CHEST_SHARDS, by = opener.DisplayName, pos = chest.pos, total = h.coins })
			task.delay(1.5, function()
				if run.players[p] then
					offerRelics(run, p)
				end
			end)
			setAttrs(p, run)
		end
	end
end

local function spawnCrystals(run: Run)
	local room = run.room :: DiveRoom.Room
	local floor = run.floor
	local band = Dive.band(floor)
	local n = 0
	for _ in run.players do
		n += 1
	end
	local want = Dive.isBossFloor(floor) and 6 or Dive.crystalCount(floor, n)
	local dps = partyDps(run)
	local folder = room.folder:FindFirstChild("Crystals") or Instance.new("Folder")
	folder.Name = "Crystals"
	folder.Parent = room.folder
	for i, spot in room.crystals do
		if i > want then
			break
		end
		local hp = dps * Dive.breakSeconds(floor, spot.big)
		CrystalService.addDive(run.id, spot.big and "CavernBig" or "Cavern", band.zone, spot.pos, hp, folder, function(c)
			onCrystalBreak(run, floor, spot.big, c)
		end, run.mod and run.mod.luck)
	end
end

-- Falling rocks: telegraphed rings on the floor (some aimed at players), damage on impact.
local function rockLoop(run: Run, token: number)
	local floor = run.floor
	local started = now()
	task.wait(5) -- a calm moment after landing
	while run.token == token and runs[run.id] do
		local left = run.endsAt - now()
		local collapsing = left <= Dive.COLLAPSE_WARNING
		task.wait(Dive.rockInterval(floor) * (collapsing and 0.55 or 1) * (run.mod and run.mod.rocks or 1) * rng:NextNumber(0.8, 1.2))
		if run.token ~= token or run.busy or (Dive.isBossFloor(floor) and not collapsing) then
			continue -- boss floors: the boss brings its own rocks
		end
		local room = run.room
		if not room then
			continue
		end
		local targets: { Vector3 } = {}
		for p in run.players do
			local root = Guard.root(p)
			-- nobody gets targeted in the first seconds of a floor
			if root and not run.ready[p] and now() - started > 10 and rng:NextNumber() < Dive.aimChance(floor) then
				-- lead the target a little so standing still is the worst idea
				local v = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
				table.insert(targets, Vector3.new(root.Position.X, run.origin.Y, root.Position.Z) + v * 0.35)
			end
		end
		local count = Dive.rocksPerWave(floor) + (collapsing and 2 or 0)
		for _ = 1, count do
			if #room.floorSpots > 0 then
				table.insert(targets, room.floorSpots[rng:NextInteger(1, #room.floorSpots)])
			end
		end
		local impactAt = serverTime() + Dive.ROCK_WARN
		local list = {}
		for _, t in targets do
			table.insert(list, { x = t.X, y = run.origin.Y, z = t.Z })
		end
		fxRun(run, "DiveRocks", { at = impactAt, r = Dive.ROCK_RADIUS, rocks = list, floor = floor })
		task.delay(Dive.ROCK_WARN, function()
			if run.token ~= token then
				return
			end
			for p in run.players do
				local root = Guard.root(p)
				if not root or run.ready[p] then
					continue
				end
				for _, t in targets do
					local d = Vector3.new(root.Position.X - t.X, 0, root.Position.Z - t.Z).Magnitude
					if d <= Dive.ROCK_RADIUS and math.abs(root.Position.Y - run.origin.Y) < 14 then
						hurt(run, p, Dive.rockDamage(floor), "rock")
						break
					end
				end
			end
		end)
	end
end

local function placePlayers(run: Run)
	local room = run.room :: DiveRoom.Room
	local i = 0
	for p in run.players do
		i += 1
		local offset = Vector3.new(0, 0, (i - 1) * 4 - 6)
		IslandService.teleport(p, room.spawn + offset, "Dive")
		p:SetAttribute("Area", "Dive")
	end
end

local function buildFloor(run: Run)
	run.token += 1
	DiveMobs.clear(run.id)
	CrystalService.clearDive(run.id)
	run.boss = nil
	run.chest = nil
	run.mod = nil
	local seed = rng:NextInteger(1, 1e9)
	if run.daily then
		-- the same caves and modifiers for everyone today
		run.mod = Dive.dailyMod(run.daily, run.floor)
		seed = Dive.dailySeed(run.daily) + run.floor * 7919
	elseif run.floor >= 2 and not Dive.isBossFloor(run.floor) and (DiveService.forceMod or rng:NextNumber() < Dive.MOD_CHANCE) then
		run.mod = Dive.ModById[DiveService.forceMod or ""] or Dive.MODS[rng:NextInteger(1, #Dive.MODS)]
	end
	local old = run.room
	run.room = DiveRoom.build(run.origin, run.floor, seed, run.folder, DiveService.forceLayout)
	if old then
		-- build() already cleared the terrain; drop the old floor's parts
		old.folder:Destroy()
	end
	spawnCrystals(run)
	spawnMobs(run)
	spawnHeals(run)
	spawnVault(run)
	run.ready = {}
	local stab = 0
	for p in run.players do
		stab = math.max(stab, Dive.bonus(PlayerData.get(p), "Stabilizer"))
	end
	run.endsAt = now() + Dive.floorTime(run.floor) * (run.mod and run.mod.time or 1) + stab
	task.spawn(rockLoop, run, run.token)
end

nextFloor = function(run: Run)
	if run.busy or not runs[run.id] then
		return
	end
	run.busy = true
	run.floor += 1
	fxRun(run, "DiveDescend", { floor = run.floor, band = Dive.band(run.floor).name })
	-- freeze everyone while the next cave is carved (the screen is black on clients)
	for p in run.players do
		local root = Guard.root(p)
		if root then
			root.Anchored = true
		end
	end
	task.wait(0.7)
	local ok, err = pcall(buildFloor, run)
	if not ok then
		warn("[Dive] floor build failed: " .. tostring(err))
		for _, p in members(run) do
			local root = Guard.root(p)
			if root then
				root.Anchored = false
			end
			leave(p, "error")
		end
		endRun(run)
		return
	end
	placePlayers(run)
	task.wait(0.15)
	for p in run.players do
		local root = Guard.root(p)
		if root then
			root.Anchored = false
		end
		setAttrs(p, run)
	end
	run.busy = false
	fxRun(run, "DiveFloor", { floor = run.floor, band = Dive.band(run.floor).name, time = Dive.floorTime(run.floor), layout = run.room and run.room.layout, vault = run.room and run.room.vault ~= nil, chasm = run.room and #run.room.pits > 0, mod = run.mod and run.mod.id })
end

endRun = function(run: Run)
	if not runs[run.id] then
		return
	end
	runs[run.id] = nil
	run.token += 1
	for _, p in members(run) do
		leave(p, "quit")
	end
	DiveMobs.clear(run.id)
	CrystalService.clearDive(run.id)
	DiveRoom.clear(run.origin, run.folder)
	slotsUsed[run.slot] = nil
end

local function startRun(party: { Player }, daily: boolean?): boolean
	local slot = nil
	for i = 1, Dive.SLOTS do
		if not slotsUsed[i] then
			slot = i
			break
		end
	end
	if not slot then
		for _, p in party do
			PlayerData.toast(p, "All rift caves are busy - try again in a moment!", "bad")
		end
		return false
	end
	slotsUsed[slot] = true
	nextRunId += 1
	local datas = {}
	for _, p in party do
		table.insert(datas, PlayerData.get(p))
	end
	local startFloor = if daily then 1 else Dive.partyStart(datas)
	local run: Run = {
		id = nextRunId,
		slot = slot,
		origin = Layout.diveSlot(slot),
		floor = startFloor,
		startFloor = startFloor,
		token = 0,
		players = {},
		ready = {},
		haul = {},
		room = nil,
		endsAt = 0,
		busy = true,
		boss = nil,
		lastHit = {},
		heals = {},
		folder = Instance.new("Folder"),
		relics = {},
		offers = {},
		secondWindUsed = {},
		downed = {},
		daily = if daily then Dive.today() else nil,
	}
	runs[run.id] = run
	run.folder.Name = "Run" .. run.id
	run.folder.Parent = divesFolder
	for _, p in party do
		run.players[p] = true
		run.haul[p] = { coins = 0, eggs = {}, shards = 0 }
		playerRun[p] = run
		if run.daily then
			-- today's blessing: everyone starts with the same relic
			run.relics[p] = { [Dive.dailyRelic(run.daily)] = true }
			applyRelics(run, p)
		end
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		local armor = Dive.bonus(PlayerData.get(p), "Armor")
		if hum and armor > 0 and hum.MaxHealth <= 100 then
			hum.MaxHealth = 100 + armor
			hum.Health = hum.MaxHealth
		end
		local root = Guard.root(p)
		if root then
			root.Anchored = true
		end
	end
	fxRun(run, "DiveDescend", { floor = startFloor, band = Dive.band(startFloor).name, start = true, daily = run.daily ~= nil })
	task.wait(0.7)
	local ok, err = pcall(buildFloor, run)
	if not ok then
		warn("[Dive] floor build failed: " .. tostring(err))
		for _, p in members(run) do
			local root = Guard.root(p)
			if root then
				root.Anchored = false
			end
			leave(p, "error")
		end
		endRun(run)
		return false
	end
	placePlayers(run)
	task.wait(0.15)
	for p in run.players do
		local root = Guard.root(p)
		if root then
			root.Anchored = false
		end
		setAttrs(p, run)
	end
	run.busy = false
	fxRun(run, "DiveFloor", { floor = startFloor, band = Dive.band(startFloor).name, time = Dive.floorTime(startFloor), start = true, layout = run.room and run.room.layout, mod = run.mod and run.mod.id, daily = run.daily ~= nil })
	return true
end

-- Gates, timer, strays. Runs 5x a second.
local function tick()
	for _, run in runs do
		if run.busy or not run.room then
			continue
		end
		local room = run.room
		for _, p in members(run) do
			local root = Guard.root(p)
			if not root then
				continue
			end
			-- left the cave some other way (home button, fell out): the haul stays behind
			if (root.Position - run.origin).Magnitude > 220 then
				leave(p, "left")
				continue
			end
			if root.Position.Y < run.origin.Y - 25 then
				IslandService.teleport(p, room.spawn, "Dive")
			elseif root.Position.Y < run.origin.Y - 4 and DiveRoom.overPit(room, root.Position) then
				-- dropped into a chasm: it hurts, and you climb out at the nearest chamber
				local hum = (p.Character :: Model):FindFirstChildOfClass("Humanoid")
				local best, bestD = room.spawn.Position, math.huge
				for _, n in room.nodes do
					local d = (n.pos - root.Position).Magnitude
					if d < bestD then
						best, bestD = n.pos + Vector3.new(0, 4, 0), d
					end
				end
				if hum then
					hurt(run, p, hum.MaxHealth * Dive.FALL_DAMAGE, "fall")
				end
				if Guard.root(p) then
					IslandService.teleport(p, CFrame.new(best), "Dive")
					PlayerData.fx(p, "DiveFall", {})
				end
				continue
			end
			if run.chest and not run.chest.open and (root.Position - run.chest.pos).Magnitude < 6 then
				openChest(run, p)
			end
			if (root.Position - (room.extract + Vector3.new(0, 4, 0))).Magnitude < GATE_RANGE then
				leave(p, "extract")
			elseif not run.ready[p] and run.boss and run.boss.alive and (root.Position - (room.deeper + Vector3.new(0, 4, 0))).Magnitude < GATE_RANGE + 2 then
				if Guard.rate(p, "diveSealed", 2) then
					PlayerData.toast(p, "DEEPER is sealed - defeat the boss first!", "bad")
				end
			elseif not run.ready[p] and (root.Position - (room.deeper + Vector3.new(0, 4, 0))).Magnitude < GATE_RANGE then
				run.ready[p] = true
				setAttrs(p, run)
				for q in run.players do
					PlayerData.fx(q, "DiveReady", { name = p.DisplayName, me = q == p })
				end
			end
		end
		if not runs[run.id] or run.busy then
			continue
		end
		healTick(run)
		-- downed divers: teammates nearby revive them, otherwise they bleed out
		for p, d in run.downed do
			local root = Guard.root(p)
			if not root then
				continue
			end
			if now() >= d.endsAt then
				run.downed[p] = nil
				p:SetAttribute("DiveDowned", nil)
				local hum = (p.Character :: Model):FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health = 0
				end
				continue
			end
			local helping = false
			for q in run.players do
				local qr = Guard.root(q)
				if q ~= p and not run.downed[q] and qr and (qr.Position - root.Position).Magnitude <= Dive.REVIVE_RANGE then
					helping = true
				end
			end
			d.progress = if helping then d.progress + 0.2 else math.max(0, d.progress - 0.1)
			p:SetAttribute("DiveRevive", math.clamp(d.progress / Dive.REVIVE_TIME, 0, 1))
			if d.progress >= Dive.REVIVE_TIME or (run.forceDown and DiveService.debugReviveNow) then
				DiveService.debugReviveNow = nil
				run.downed[p] = nil
				p:SetAttribute("DiveDowned", nil)
				p:SetAttribute("DiveRevive", nil)
				local hum = (p.Character :: Model):FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health = hum.MaxHealth * Dive.REVIVE_HEALTH
				end
				applyRelics(run, p)
				for q in run.players do
					PlayerData.fx(q, "DiveRevived", { name = p.DisplayName, me = q == p })
				end
			end
		end
		if run.boss then
			for p in run.players do
				p:SetAttribute("DiveBossHP", run.boss.alive and math.clamp(run.boss.hp / run.boss.maxHp, 0, 1) or nil)
			end
		end
		local waiting, open = 0, 0
		for p in run.players do
			if run.ready[p] then
				waiting += 1
			else
				open += 1
			end
		end
		if waiting > 0 and open == 0 then
			task.spawn(nextFloor, run)
		elseif now() >= run.endsAt then
			-- the cave comes down on everyone who did not pick a gate
			for _, p in members(run) do
				if not run.ready[p] then
					leave(p, "collapse")
				end
			end
			if runs[run.id] and next(run.players) ~= nil and not run.busy then
				task.spawn(nextFloor, run)
			end
		end
	end
end

-- Lobby pad: anyone standing on it starts (or joins) the countdown.
local lobbyEnds: number? = nil
local function lobbyTick()
	local onPad = {}
	for _, p in Players:GetPlayers() do
		if playerRun[p] or not PlayerData.isLoaded(p) then
			continue
		end
		local root = Guard.root(p)
		if root then
			local d = Vector3.new(root.Position.X - Layout.DIVE_GATE.X, 0, root.Position.Z - Layout.DIVE_GATE.Z).Magnitude
			if d <= Dive.LOBBY_RADIUS and math.abs(root.Position.Y - Layout.DIVE_GATE.Y) < 12 then
				table.insert(onPad, p)
			end
		end
	end
	workspace:SetAttribute("DiveLobbyCount", #onPad)
	local datas = {}
	for _, p in onPad do
		table.insert(datas, PlayerData.get(p))
	end
	-- the pad runs the Daily Rift only when everyone on it picked it
	local daily = #datas > 0
	for _, d in datas do
		if not d.diveDaily then
			daily = false
		end
	end
	workspace:SetAttribute("DiveLobbyDaily", daily or nil)
	workspace:SetAttribute("DiveLobbyStart", if daily then 1 else Dive.partyStart(datas))
	if #onPad == 0 then
		lobbyEnds = nil
		workspace:SetAttribute("DiveLobbyEnds", nil)
		return
	end
	if not lobbyEnds then
		lobbyEnds = serverTime() + Dive.LOBBY_COUNTDOWN
		workspace:SetAttribute("DiveLobbyEnds", lobbyEnds)
	end
	if serverTime() >= (lobbyEnds :: number) then
		lobbyEnds = nil
		workspace:SetAttribute("DiveLobbyEnds", nil)
		local party = {}
		for i = 1, math.min(#onPad, Dive.MAX_PARTY) do
			table.insert(party, onPad[i])
		end
		task.spawn(startRun, party, daily)
	end
end

function DiveService.runOf(player: Player): any
	return playerRun[player]
end

local FORGE_RANGE = 16
local forgePos: Vector3? = nil

function DiveService.forge(player: Player, action: any, id: any): (boolean, string)
	if action == "relic" then
		local run = playerRun[player]
		if not run or typeof(id) ~= "string" then
			return false, "Invalid"
		end
		return pickRelic(run, player, id), "ok"
	end
	if action == "daily" then
		return PlayerData.mutate(player, function(data)
			data.diveDaily = id == true
			return true, "ok"
		end)
	end
	if action == "start" then
		if typeof(id) ~= "number" or id ~= math.floor(id) or not Dive.isCheckpoint(id) then
			return false, "Invalid"
		end
		return PlayerData.mutate(player, function(data)
			if id > data.diveCheckpoint then
				return false, `Beat the boss on floor {id - 1} first`
			end
			data.diveStart = id
			data.diveDaily = false
			return true, "ok"
		end)
	end
	if action ~= "buy" or typeof(id) ~= "string" or not Dive.UpgradeById[id] then
		return false, "Invalid"
	end
	if not Guard.rate(player, "forge", 0.3) then
		return false, "Too fast"
	end
	if forgePos and not Guard.near(player, forgePos, FORGE_RANGE) then
		return false, "Walk to the Rift Forge"
	end
	local u = Dive.UpgradeById[id]
	return PlayerData.mutate(player, function(data)
		local lvl = Dive.level(data, id)
		if lvl >= #u.costs then
			return false, "Already maxed"
		end
		local cost = u.costs[lvl + 1]
		if data.shards < cost then
			return false, `Need {cost} Rift Shards`
		end
		data.shards -= cost
		data.diveUpg[id] = lvl + 1
		Progress.bump(data, "forgeBuys", 1)
		PlayerData.fx(player, "ForgeBought", { id = id, level = lvl + 1 })
		return true, "ok"
	end)
end

function DiveService.start()
	for _, m in game:GetService("CollectionService"):GetTagged("DiveForge") do
		forgePos = (m :: BasePart).Position
	end
	Remotes.get("DiveForge").OnServerInvoke = DiveService.forge
	divesFolder = Instance.new("Folder")
	divesFolder.Name = "Dives"
	divesFolder.Parent = workspace
	Players.PlayerRemoving:Connect(function(p)
		leave(p, "quit")
	end)
	local function hookCharacter(p: Player, char: Model)
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				local run = playerRun[p]
				if run then
					local last = run.lastHit[p] or "rock"
					leave(p, if last == "rock" then "crushed" elseif last == "fall" then "fell" else "slain")
				end
			end)
		end
	end
	local function onPlayer(p: Player)
		p.CharacterAdded:Connect(function(c)
			hookCharacter(p, c)
		end)
		if p.Character then
			task.spawn(hookCharacter, p, p.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			local ok, err = pcall(tick)
			if not ok then
				warn("[Dive] " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(lobbyTick)
			if not ok then
				warn("[Dive] lobby " .. tostring(err))
			end
		end
	end)
end

-- Dev helpers
DiveService.debugStart = startRun
DiveService.debugNext = function(p: Player)
	local run = playerRun[p]
	if run then
		task.spawn(nextFloor, run)
	end
end
DiveService.debugLeave = leave
DiveService.debugReviveNow = nil :: boolean?
DiveService.debugOffer = function(p: Player)
	local run = playerRun[p]
	if run then
		offerRelics(run, p)
	end
end
DiveService.debugRuns = function()
	return runs
end

return DiveService
