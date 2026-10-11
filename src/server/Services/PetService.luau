--!strict
-- Eggs (buy + hatch stored), the creature inventory and equipping. Every random result is rolled here
-- before the client sees anything; the client only animates the result it receives.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)
local Stats = require(Shared.Logic.Stats)
local Roll = require(Shared.Logic.Roll)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)

local PetService = {}

local STATION_RANGE = 18
local INCUBATOR_RANGE = 20

local rng = Random.new()
-- Studio dev hook: the next hatch of that player is shiny
local forceShiny: { [Player]: boolean } = {}
PetService.forceShiny = forceShiny
local stations: { [string]: { Vector3 } } = {}
local incubatorPos: (Player) -> Vector3? = function(_: Player)
	return nil
end

local EGG_XP = { Starter = 10, Meadow = 10, Crystal = 40, Void = 150, Rift = 60, RareRift = 120 }
local RIFT_EGGS = { Rift = true, RareRift = true }

local function newPet(data: any, id: string): string
	data.petSeq += 1
	local uid = "p" .. data.petSeq
	data.pets[uid] = { id = id }
	return uid
end

-- Fires a celebration for every index set that just went up a level (complete / shiny complete).
local function announceSets(player: Player, before: { [string]: number }, data: any)
	for id, lvl in Stats.setLevels(data) do
		if lvl > (before[id] or 0) then
			PlayerData.fx(player, "SetComplete", { id = id, level = lvl })
			Progress.addXp(data, lvl == 2 and 2000 or 500)
		end
	end
end

-- Rolls and adds `count` creatures from eggId. Caller has already validated money/space.
local function hatch(player: Player, data: any, eggId: string, count: number): { any }
	local egg = Creatures.Eggs[eggId]
	local results = {}
	local setsBefore = Stats.setLevels(data)
	for _ = 1, count do
		local id = Roll.pick(egg.chances, rng:NextNumber(0, 100))
		local isNew = not data.discovered[id]
		data.discovered[id] = true
		local uid = newPet(data, id)
		local shiny = rng:NextNumber(0, 100) < (if RIFT_EGGS[eggId] then Economy.Shiny.RIFT_CHANCE else Economy.Shiny.CHANCE)
		if forceShiny[player] then
			shiny = true
			forceShiny[player] = nil
		end
		if shiny then
			data.pets[uid].shiny = true
			data.shinyDex[id] = true
			Progress.bump(data, "shinies", 1)
			Progress.addXp(data, 100)
			-- the whole server hears about it
			local def = Creatures.ById[id]
			for _, other in Players:GetPlayers() do
				if other ~= player then
					PlayerData.toast(other, `{player.DisplayName} hatched a SHINY {def.name}!`, "pink")
				end
			end
		end
		Progress.bump(data, "eggsOpened", 1)
		if eggId == "Crystal" then
			Progress.bump(data, "crystalEggs", 1)
		end
		Progress.addXp(data, EGG_XP[eggId] or 10)
		table.insert(results, { uid = uid, id = id, new = isNew, shiny = shiny or nil })
	end
	PlayerData.fx(player, "Hatch", { egg = eggId, results = results, quick = (data.buildings.Incubator or 1) >= 2 })
	announceSets(player, setsBefore, data)
	return results
end

local function maxHatch(data: any): number
	return (data.buildings.Incubator or 1) >= 3 and 3 or 1
end

local function nearStation(player: Player, eggId: string): boolean
	for _, pos in stations[eggId] or {} do
		if Guard.near(player, pos, STATION_RANGE) then
			return true
		end
	end
	return false
end

function PetService.buyEgg(player: Player, eggId: any, count: any): (boolean, any)
	local egg = typeof(eggId) == "string" and Creatures.Eggs[eggId]
	if not egg or not egg.price then
		return false, "Unknown egg"
	end
	if count == nil then
		count = 1
	end
	if not Guard.isInt(count, 1, 3) then
		return false, "Invalid amount"
	end
	if not Guard.rate(player, "egg", 0.6) then
		return false, "Too fast"
	end
	if not nearStation(player, eggId) then
		return false, `Go to the {egg.name} station`
	end
	return PlayerData.mutate(player, function(data)
		if count > maxHatch(data) then
			return false, "Triple Hatch needs Incubator level 3"
		end
		if egg.zone and not data.zones[egg.zone] then
			return false, "Zone locked"
		end
		local cost = (egg.price :: number) * count
		if data.coins < cost then
			return false, "Not enough coins"
		end
		if Stats.countPets(data) + count > Economy.PET_INVENTORY_CAP then
			return false, "Creature inventory full - release some creatures"
		end
		data.coins -= cost
		return true, hatch(player, data, eggId, count)
	end)
end

function PetService.hatchStored(player: Player, eggId: any, count: any): (boolean, any)
	local egg = typeof(eggId) == "string" and Creatures.Eggs[eggId]
	if not egg then
		return false, "Unknown egg"
	end
	if count == nil then
		count = 1
	end
	if not Guard.isInt(count, 1, 3) then
		return false, "Invalid amount"
	end
	if not Guard.rate(player, "egg", 0.6) then
		return false, "Too fast"
	end
	local inc = incubatorPos(player)
	if not inc or not Guard.near(player, inc, INCUBATOR_RANGE) then
		return false, "Hatch stored eggs at your Incubator"
	end
	return PlayerData.mutate(player, function(data)
		if count > maxHatch(data) then
			return false, "Triple Hatch needs Incubator level 3"
		end
		local have = data.eggs[eggId] or 0
		if have < count then
			return false, "You don't have that egg"
		end
		if Stats.countPets(data) + count > Economy.PET_INVENTORY_CAP then
			return false, "Creature inventory full - release some creatures"
		end
		data.eggs[eggId] = if have - count > 0 then have - count else nil
		return true, hatch(player, data, eggId, count)
	end)
end

-- Grants a stored egg (rift deliveries). Returns false if storage is full.
function PetService.grantEgg(player: Player, eggId: string): boolean
	return PlayerData.mutate(player, function(data)
		local have = data.eggs[eggId] or 0
		local total = 0
		for _, n in data.eggs do
			total += n
		end
		if total >= Economy.MAX_STORED_EGGS then
			return false
		end
		data.eggs[eggId] = have + 1
		return true
	end) == true
end

-- Gives a specific creature (rewards). Call inside PlayerData.mutate. Equips it right away when it is
-- stronger than the weakest equipped one, and plays the hatch reveal from a Rift egg.
-- Returns the new uid, or nil when the creature inventory is full.
function PetService.giveCreature(player: Player, data: any, id: string, shiny: boolean?): string?
	if Stats.countPets(data) >= Economy.PET_INVENTORY_CAP then
		return nil
	end
	local setsBefore = Stats.setLevels(data)
	local isNew = not data.discovered[id]
	data.discovered[id] = true
	local uid = newPet(data, id)
	if shiny then
		data.pets[uid].shiny = true
		data.shinyDex[id] = true
		Progress.bump(data, "shinies", 1)
	end
	local power = Stats.petPower(data.pets[uid])
	if #data.equipped < Stats.petSlots(data) then
		table.insert(data.equipped, uid)
	else
		local weakest, weakestPower = nil, math.huge
		for i, u in data.equipped do
			local pet = data.pets[u]
			local p = pet and Stats.petPower(pet) or 0
			if p < weakestPower then
				weakest, weakestPower = i, p
			end
		end
		if weakest and power > weakestPower then
			data.equipped[weakest] = uid
		end
	end
	PlayerData.fx(player, "Hatch", { egg = "Rift", results = { { uid = uid, id = id, new = isNew, shiny = shiny or nil } }, quick = false })
	announceSets(player, setsBefore, data)
	return uid
end

local function syncAttributes(player: Player, data: any)
	local ids = {}
	for _, uid in data.equipped do
		local pet = data.pets[uid]
		if pet then
			table.insert(ids, Stats.visualId(pet))
		end
	end
	player:SetAttribute("Pets", table.concat(ids, ","))
end
PetService.syncAttributes = syncAttributes

function PetService.action(player: Player, action: any, uid: any): (boolean, string)
	if typeof(action) ~= "string" then
		return false, "Invalid"
	end
	if not Guard.rate(player, "pet", 0.12) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		if action == "equipBest" then
			local list = {}
			local away = {}
			for _, e in data.expeditions do
				for _, u in e.pets do
					away[u] = true
				end
			end
			for id, pet in data.pets do
				if not away[id] then
					table.insert(list, { uid = id, power = Stats.petPower(pet) })
				end
			end
			table.sort(list, function(a, b)
				return a.power > b.power
			end)
			data.equipped = {}
			for i = 1, math.min(Stats.petSlots(data), #list) do
				table.insert(data.equipped, list[i].uid)
			end
			data.stats.equipped = math.max(data.stats.equipped or 0, #data.equipped)
			return true, "ok"
		elseif action == "unequipAll" then
			data.equipped = {}
			return true, "ok"
		elseif action == "fuse" then
			-- 5 normal copies of the selected creature become one golden copy
			local sel = typeof(uid) == "string" and data.pets[uid]
			if not sel or sel.golden then
				return false, "Pick a normal creature to fuse"
			end
			if sel.shiny then
				return false, "Shiny creatures can't be fused"
			end
			-- creatures away on an expedition can't be fused
			local away = {}
			for _, e in data.expeditions do
				for _, u in e.pets do
					away[u] = true
				end
			end
			if away[uid] then
				return false, "This creature is away on an expedition"
			end
			local same = {}
			if uid then
				table.insert(same, uid)
			end
			for id, pet in data.pets do
				if
					id ~= uid
					and not away[id]
					and pet.id == sel.id
					and not pet.golden
					and not pet.shiny
					and not table.find(data.displays, id)
					and #same < Economy.FUSE_COUNT
				then
					table.insert(same, id)
				end
			end
			if #same < Economy.FUSE_COUNT then
				return false, `Need {Economy.FUSE_COUNT} {sel.id} (you have {#same})`
			end
			local wasEquipped = false
			local bestXp = 0
			for _, id in same do
				bestXp = math.max(bestXp, data.pets[id].xp or 0)
			end
			for _, id in same do
				local idx = table.find(data.equipped, id)
				if idx then
					table.remove(data.equipped, idx)
					wasEquipped = true
				end
				data.pets[id] = nil
			end
			local newUid = newPet(data, sel.id)
			data.pets[newUid].golden = true
			data.pets[newUid].xp = if bestXp > 0 then bestXp else nil
			if wasEquipped then
				table.insert(data.equipped, newUid)
			end
			Progress.addXp(data, 80)
			PlayerData.fx(player, "Fused", { id = sel.id, uid = newUid })
			return true, "ok"
		end
		if typeof(uid) ~= "string" or not data.pets[uid] then
			return false, "Unknown creature"
		end
		local idx = table.find(data.equipped, uid)
		for _, e in data.expeditions do
			if table.find(e.pets, uid) and (action == "equip" or action == "release") then
				return false, "This creature is away on an expedition"
			end
		end
		if action == "equip" then
			if idx then
				return false, "Already equipped"
			end
			if #data.equipped >= Stats.petSlots(data) then
				return false, "All slots are full - unequip one first"
			end
			table.insert(data.equipped, uid)
			data.stats.equipped = math.max(data.stats.equipped or 0, #data.equipped)
			return true, "ok"
		elseif action == "unequip" then
			if not idx then
				return false, "Not equipped"
			end
			table.remove(data.equipped, idx)
			return true, "ok"
		elseif action == "release" then
			if idx then
				return false, "Unequip it first"
			end
			if table.find(data.displays, uid) then
				return false, "Remove it from your display first"
			end
			local def = Creatures.ById[data.pets[uid].id]
			local value = Creatures.RELEASE_VALUE[def.rarity] * (if data.pets[uid].shiny then Economy.Shiny.RELEASE_MULT else 1)
			data.pets[uid] = nil
			Progress.addCoins(data, value)
			return true, "ok"
		end
		return false, "Invalid"
	end)
end

function PetService.setDisplay(player: Player, slot: any, uid: any): (boolean, string)
	if not Guard.isInt(slot, 1, 6) then
		return false, "Invalid slot"
	end
	if not Guard.rate(player, "display", 0.2) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		if slot > Stats.displaySlots(data) then
			return false, "Buy more Display Stands first"
		end
		if uid == nil or uid == false then
			if data.displays[slot] then
				data.displays[slot] = false
			end
		else
			if typeof(uid) ~= "string" or not data.pets[uid] then
				return false, "Unknown creature"
			end
			for i, other in data.displays do
				if other == uid then
					data.displays[i] = false -- a creature can only stand on one display
				end
			end
			data.displays[slot] = uid
		end
		return true, "ok"
	end)
end

function PetService.setIncubatorLookup(fn: (Player) -> Vector3?)
	incubatorPos = fn
end

function PetService.start()
	for _, m in CollectionService:GetTagged("EggStation") do
		local id = m:GetAttribute("Egg")
		if typeof(id) == "string" then
			stations[id] = stations[id] or {}
			table.insert(stations[id], (m :: BasePart).Position)
		end
	end
	Remotes.get("BuyEgg").OnServerInvoke = PetService.buyEgg
	Remotes.get("HatchStored").OnServerInvoke = PetService.hatchStored
	Remotes.get("PetAction").OnServerInvoke = PetService.action
	Remotes.get("SetDisplay").OnServerInvoke = PetService.setDisplay
	PlayerData.onCommit(syncAttributes)
	PlayerData.onLoaded(syncAttributes)
end

return PetService
