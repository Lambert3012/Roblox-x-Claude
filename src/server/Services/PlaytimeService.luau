--!strict
-- Counts total playtime (saved, so it carries over between sessions) and hands out the playtime
-- gift creature once it is reached.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local PlayerData = require(script.Parent.PlayerData)
local PetService = require(script.Parent.PetService)

local PlaytimeService = {}

local TICK = 15

function PlaytimeService.tick(player: Player, seconds: number)
	PlayerData.mutate(player, function(data)
		data.playtime += seconds
		local gift = Economy.PLAYTIME_GIFT
		if not data.gifts[gift.id] and data.playtime >= gift.seconds then
			-- if the inventory is full, try again on the next tick
			if PetService.giveCreature(player, data, gift.id) then
				data.gifts[gift.id] = true
				PlayerData.fx(player, "Gift", { id = gift.id })
			end
		end
	end)
end

function PlaytimeService.start()
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				task.spawn(PlaytimeService.tick, player, TICK)
			end
		end
	end)
end

return PlaytimeService
