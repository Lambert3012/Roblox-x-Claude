--!strict
-- Spawns crystals on every CrystalSpot marker and resolves mining hits. Server-authoritative:
-- range, cooldown, zone access and backpack space are checked here; a crystal breaks and pays out
-- exactly once (single-threaded check-and-set on `alive`), split fairly between everyone who hit it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local CrystalModel = require(script.Parent.CrystalModel)

local CrystalService = {}

local MINE_RANGE = 15 -- studs from the crystal center; generous to absorb latency
local COOLDOWN_SLACK = 0.8 -- accept hits slightly faster than the cooldown (network jitter)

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
}

local crystals: { [number]: Crystal } = {}
local lastHit: { [Player]: number } = {}
local folder: Folder

local function spawnCrystal(c: Crystal)
	local def = Economy.Crystals[c.kind]
	c.hp = def.hp
	c.maxHp = def.hp
	c.alive = true
	c.contrib = {}
	c.seed += 1
	local model = CrystalModel.build(c.kind, c.zone, c.pos, c.seed)
	model:SetAttribute("CrystalId", c.id)
	model:SetAttribute("Kind", c.kind)
	model:SetAttribute("Zone", c.zone)
	model:SetAttribute("HP", c.hp)
	model:SetAttribute("MaxHP", c.maxHp)
	model.Parent = folder
	CollectionService:AddTag(model, "Crystal")
	c.model = model
end

local function payout(c: Crystal, killer: Player)
	local def = Economy.Crystals[c.kind]
	local total = 0
	for _, dmg in c.contrib do
		total += dmg
	end
	for player, dmg in c.contrib do
		if player.Parent then
			local share = math.clamp(dmg / math.max(total, 1), 0, 1)
			PlayerData.mutate(player, function(data)
				local cap = Stats.capacity(data)
				local units = math.max(1, math.floor(def.units * Stats.yield(data) * share + 0.5))
				local add = math.min(units, cap - data.backpack.count)
				if add > 0 then
					data.backpack.count += add
					data.backpack.value += add * def.value
				end
				Progress.bump(data, "mined", 1)
				Progress.addXp(data, math.max(1, math.floor(def.xp * share + 0.5)))
				PlayerData.fx(player, "Gain", {
					id = c.id,
					units = add,
					lost = units - add,
					pos = c.pos,
					zone = c.zone,
				})
			end)
		end
	end
	local _ = killer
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
	if not data or not data.zones[c.zone] then
		return "zone"
	end
	if not Guard.near(player, c.pos + Vector3.new(0, 3, 0), MINE_RANGE) then
		return "range"
	end
	local now = os.clock()
	local cd = Stats.cooldown(data)
	if lastHit[player] and now - lastHit[player] < cd * COOLDOWN_SLACK then
		return "cooldown"
	end
	lastHit[player] = now
	if data.backpack.count >= Stats.capacity(data) then
		if Guard.rate(player, "fullToast", 2.5) then
			PlayerData.fx(player, "BackpackFull")
		end
		return "full"
	end

	local dmg = Stats.damage(data)
	c.hp -= dmg
	c.contrib[player] = (c.contrib[player] or 0) + math.min(dmg, c.hp + dmg)
	local broke = c.hp <= 0
	PlayerData.fxAll("Hit", { id = c.id, hp = math.max(0, c.hp), max = c.maxHp, by = player.UserId, dmg = dmg })
	if not broke then
		if c.model then
			c.model:SetAttribute("HP", math.max(0, c.hp))
		end
		return nil
	end
	-- break exactly once
	c.alive = false
	local oldModel = c.model
	c.model = nil
	PlayerData.fxAll("Break", { id = c.id, pos = c.pos, zone = c.zone, kind = c.kind })
	payout(c, player)
	if oldModel then
		oldModel:Destroy()
	end
	task.delay(Economy.Crystals[c.kind].respawn, function()
		spawnCrystal(c)
	end)
	return nil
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
		for _, c in crystals do
			c.contrib[player] = nil
		end
	end)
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
