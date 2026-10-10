--!strict
-- XP, levels and the mission line. Runs as a PlayerData commit hook so every change is checked once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Missions = require(Shared.Config.Missions)
local Stats = require(Shared.Logic.Stats)
local PlayerData = require(script.Parent.PlayerData)

local Progress = {}

local function addCoins(data: any, amount: number)
	amount = math.max(0, math.floor(amount))
	data.coins = math.min(Economy.MAX_COINS, data.coins + amount)
	data.runCoins += amount
	data.stats.coinsEarned = (data.stats.coinsEarned or 0) + amount
end
Progress.addCoins = addCoins

function Progress.bump(data: any, stat: string, amount: number?)
	data.stats[stat] = (data.stats[stat] or 0) + (amount or 1)
end

-- Adds xp inside a mutate; level-ups are resolved by the commit hook below.
function Progress.addXp(data: any, amount: number)
	data.xp += math.max(0, math.floor(amount))
end

local resolving: { [Player]: boolean } = {}

local function resolve(player: Player, data: any)
	if resolving[player] then
		return
	end
	resolving[player] = true
	-- level ups (loop handles several at once)
	local guard = 0
	while data.xp >= Economy.xpForLevel(data.level) and guard < 50 do
		guard += 1
		data.xp -= Economy.xpForLevel(data.level)
		data.level += 1
		local reward = Economy.levelReward(data.level)
		addCoins(data, reward)
		PlayerData.fx(player, "LevelUp", { level = data.level, coins = reward })
	end
	-- missions: complete in order, each exactly once
	guard = 0
	for _, m in Missions do
		if not data.missions[m.id] then
			if Stats.missionValue(data, m.stat) >= m.target and guard < 5 then
				guard += 1
				data.missions[m.id] = true
				addCoins(data, m.coins)
				data.xp += m.xp
				PlayerData.fx(player, "Mission", { text = m.text, coins = m.coins, xp = m.xp })
			else
				break
			end
		end
	end
	if guard > 0 and data.xp >= Economy.xpForLevel(data.level) then
		resolving[player] = false
		resolve(player, data)
		return
	end
	player:SetAttribute("Level", data.level)
	-- player list stats (visible to everyone on the server)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		for _, n in { "Coins", "Mined", "Level" } do
			local v = Instance.new("IntValue")
			v.Name = n
			v.Parent = ls
		end
		ls.Parent = player
	end
	;(ls :: any).Coins.Value = math.min(data.coins, 2 ^ 52)
	;(ls :: any).Mined.Value = data.stats.mined or 0
	;(ls :: any).Level.Value = data.level
	player:SetAttribute("Mined", data.stats.mined or 0)
	resolving[player] = false
end

function Progress.start()
	PlayerData.onCommit(resolve)
	PlayerData.onLoaded(function(player, data)
		PlayerData.mutate(player, function() end) -- runs resolve once on join
		player:SetAttribute("Level", data.level)
	end)
end

return Progress
