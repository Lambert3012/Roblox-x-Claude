--!strict
-- Daily login streak: one reward per UTC day, 7-day cycle; missing a day starts over at day 1.
-- Eggs go to storage (coins instead if storage is full).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local PetService = require(script.Parent.PetService)

local DailyService = {}

function DailyService.claim(player: Player): (boolean, any)
	if not Guard.rate(player, "daily", 1) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		local now = os.time()
		local canClaim, day = Stats.daily(data, now)
		if not canClaim then
			return false, "Already claimed today - come back tomorrow!"
		end
		local reward = Economy.Daily[day]
		local zone = Stats.bestZone(data)
		local coins = Economy.dailyCoins(day, zone)
		local egg: string? = nil
		local eggs = 0
		if reward.egg then
			egg = reward.egg == "zone" and Economy.DAILY_ZONE_EGG[zone] or reward.egg
			local stored = 0
			for _, n in data.eggs do
				stored += n
			end
			for _ = 1, reward.eggs or 1 do
				if stored < Economy.MAX_STORED_EGGS then
					data.eggs[egg :: string] = (data.eggs[egg :: string] or 0) + 1
					stored += 1
					eggs += 1
				else
					-- storage full: pay the egg's price instead
					local def = Creatures.Eggs[egg :: string]
					coins += def and def.price or 0
				end
			end
		end
		local pet: string? = nil
		if reward.pet then
			if PetService.giveCreature(player, data, reward.pet) then
				pet = reward.pet
			else
				coins += Economy.DAILY_PET_FALLBACK * ({ 1, 5, 25 })[zone]
			end
		end
		if coins > 0 then
			Progress.addCoins(data, coins)
		end
		data.daily = { streak = day, last = now // 86400 }
		Progress.bump(data, "dailyClaims", 1)
		PlayerData.fx(player, "DailyClaimed", { day = day, coins = coins, egg = eggs > 0 and egg or nil, eggs = eggs, pet = pet })
		return true, { day = day, coins = coins, egg = egg, eggs = eggs, pet = pet }
	end)
end

function DailyService.start()
	Remotes.get("Daily").OnServerInvoke = function(player: Player, action: any)
		if action == "claim" then
			return DailyService.claim(player)
		end
		return false, "Invalid"
	end
end

return DailyService
