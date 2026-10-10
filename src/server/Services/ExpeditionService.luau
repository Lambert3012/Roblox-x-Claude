--!strict
-- Mine expeditions: idle creatures (not equipped) are sent into one of the three mine shafts for a
-- chosen time and return with loot. Uses os.time(), so expeditions also finish while offline.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)

local ExpeditionService = {}

local CFG = Economy.Expedition

local rng = Random.new()
local shafts: { [number]: Vector3 } = {}

-- pets currently away on any expedition
function ExpeditionService.busy(data: any): { [string]: boolean }
	local out = {}
	for _, e in data.expeditions do
		for _, uid in e.pets do
			out[uid] = true
		end
	end
	return out
end

local function power(data: any, uids: { string }): number
	local p = 0
	for _, uid in uids do
		local pet = data.pets[uid]
		if pet then
			p += Stats.petPower(pet)
		end
	end
	return p
end

function ExpeditionService.action(player: Player, action: any, shaft: any, dur: any): (boolean, any)
	if not Guard.rate(player, "expedition", 0.4) then
		return false, "Too fast"
	end
	if not Guard.isInt(shaft, 1, #CFG.SHAFTS) then
		return false, "Unknown shaft"
	end
	local pos = shafts[shaft]
	if pos and not Guard.near(player, pos, CFG.RANGE) then
		return false, "Walk to the mine shaft"
	end
	return PlayerData.mutate(player, function(data)
		local key = tostring(shaft)
		if action == "start" then
			if not Guard.isInt(dur, 1, #CFG.DURATIONS) then
				return false, "Invalid duration"
			end
			local need = CFG.SHAFTS[shaft].level
			if data.level < need then
				return false, `This shaft opens at level {need}`
			end
			if data.expeditions[key] then
				return false, "An expedition is already running here"
			end
			local busy = ExpeditionService.busy(data)
			local idle = {}
			for uid, pet in data.pets do
				if not table.find(data.equipped, uid) and not busy[uid] then
					table.insert(idle, { uid = uid, power = Stats.petPower(pet) })
				end
			end
			if #idle == 0 then
				return false, "No idle creatures - hatch more or unequip one"
			end
			table.sort(idle, function(a, b)
				return a.power > b.power
			end)
			local team = {}
			for i = 1, math.min(CFG.MAX_PETS, #idle) do
				table.insert(team, idle[i].uid)
			end
			data.expeditions[key] = { pets = team, dur = dur, endsAt = os.time() + CFG.DURATIONS[dur] }
			Progress.bump(data, "expeditions", 1)
			return true, { team = team, endsAt = data.expeditions[key].endsAt }
		elseif action == "claim" then
			local e = data.expeditions[key]
			if not e then
				return false, "No expedition here"
			end
			if os.time() < e.endsAt then
				return false, "Not back yet"
			end
			local zone = Stats.bestZone(data)
			local coins =
				math.floor(Economy.expeditionCoins(power(data, e.pets), e.dur, zone) * (0.85 + rng:NextNumber() * 0.3))
			Progress.addCoins(data, coins)
			Progress.addXp(data, 15 * CFG.MULT[e.dur])
			Progress.petXp(player, data, e.pets, Economy.PetLevel.EXPEDITION_XP[e.dur] * ({ 1, 3, 8 })[zone])
			local egg = nil
			if rng:NextNumber() < (CFG.EGG_CHANCE[e.dur] or 0) then
				local stored = 0
				for _, n in data.eggs do
					stored += n
				end
				if stored < Economy.MAX_STORED_EGGS then
					egg = e.dur == 3 and rng:NextNumber() < 0.35 and "Rift" or ({ "Meadow", "Crystal", "Void" })[zone]
					data.eggs[egg] = (data.eggs[egg] or 0) + 1
				end
			end
			data.expeditions[key] = nil
			PlayerData.fx(player, "ExpeditionReturn", { shaft = shaft, coins = coins, egg = egg })
			return true, "ok"
		end
		return false, "Invalid"
	end)
end

function ExpeditionService.start()
	for _, m in CollectionService:GetTagged("MineShaft") do
		local i = m:GetAttribute("Index")
		if typeof(i) == "number" then
			shafts[i] = (m :: BasePart).Position
		end
	end
	Remotes.get("Expedition").OnServerInvoke = ExpeditionService.action
end

return ExpeditionService
