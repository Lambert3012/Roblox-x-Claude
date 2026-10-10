--!strict
-- Coin sinks and sources that are simple request/response actions:
-- selling, upgrades, zone unlocks, island buildings, the crystal extractor.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)

local ShopService = {}

local SELL_RANGE = 16

local sellPortals: { { pos: Vector3, zone: string } } = {}

local function nearSellPortal(player: Player): boolean
	for _, p in sellPortals do
		if Guard.near(player, p.pos, SELL_RANGE) then
			return true
		end
	end
	return false
end

function ShopService.sell(player: Player): (boolean, any)
	if not Guard.rate(player, "sell", 0.4) then
		return false, "Too fast"
	end
	if not nearSellPortal(player) then
		return false, "Walk into a Sell Portal"
	end
	return PlayerData.mutate(player, function(data)
		if data.backpack.count <= 0 then
			return false, "Your backpack is empty"
		end
		local b = Stats.sellBreakdown(data)
		data.backpack.count = 0
		data.backpack.value = 0
		Progress.addCoins(data, b.total)
		Progress.bump(data, "sells", 1)
		Progress.bump(data, "coinsSold", b.total)
		Progress.addXp(data, math.max(1, math.floor(b.count / 8)))
		PlayerData.fx(player, "Sold", b)
		return true, b
	end)
end

function ShopService.buyUpgrade(player: Player, id: any): (boolean, string)
	if typeof(id) ~= "string" or not Economy.UpgradeById[id] then
		return false, "Unknown upgrade"
	end
	if not Guard.rate(player, "upgrade", 0.15) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		local level = data.upgrades[id] or 0
		local cost = Economy.upgradeCost(id, level)
		if not cost then
			return false, "Already maxed"
		end
		if data.coins < cost then
			return false, "Not enough coins"
		end
		data.coins -= cost
		data.upgrades[id] = level + 1
		Progress.bump(data, "upgrades", 1)
		Progress.addXp(data, 5 + level * 2)
		PlayerData.fx(player, "Upgraded", { id = id, level = level + 1 })
		return true, "ok"
	end)
end

function ShopService.unlockZone(player: Player, zoneId: any): (boolean, string)
	if typeof(zoneId) ~= "string" then
		return false, "Unknown zone"
	end
	if not Guard.rate(player, "zone", 0.3) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		for i, z in Economy.Zones do
			if z.id == zoneId then
				if data.zones[z.id] then
					return false, "Already unlocked"
				end
				local prev = Economy.Zones[i - 1]
				if prev and not data.zones[prev.id] then
					return false, `Unlock {prev.name} first`
				end
				if data.level < z.level then
					return false, `Requires level {z.level}`
				end
				if data.coins < z.cost then
					return false, "Not enough coins"
				end
				data.coins -= z.cost
				data.zones[z.id] = true
				Progress.addXp(data, 100 * i)
				PlayerData.fx(player, "ZoneUnlocked", { id = z.id, name = z.name })
				return true, "ok"
			end
		end
		return false, "Unknown zone"
	end)
end

function ShopService.building(player: Player, action: any, id: any): (boolean, string)
	if not Guard.rate(player, "building", 0.3) then
		return false, "Too fast"
	end
	if action == "collect" then
		return PlayerData.mutate(player, function(data)
			local amount = data.extractorStored
			if amount <= 0 then
				return false, "Nothing to collect yet"
			end
			data.extractorStored = 0
			Progress.addCoins(data, amount)
			PlayerData.fx(player, "Collected", { coins = amount })
			return true, "ok"
		end)
	end
	if action ~= "upgrade" or typeof(id) ~= "string" or not Economy.Buildings[id] then
		return false, "Unknown building"
	end
	return PlayerData.mutate(player, function(data)
		local def = Economy.Buildings[id]
		local level = data.buildings[id] or 0
		local nextLevel = def.levels[level + 1]
		if not nextLevel then
			return false, "Already maxed"
		end
		if data.coins < nextLevel.cost then
			return false, "Not enough coins"
		end
		data.coins -= nextLevel.cost
		data.buildings[id] = level + 1
		Progress.addXp(data, 30 * (level + 1))
		PlayerData.fx(player, "Built", { id = id, level = level + 1 })
		return true, "ok"
	end)
end

-- Pickaxes: buy once, equip any owned one.
function ShopService.pickaxe(player: Player, action: any, id: any): (boolean, string)
	if typeof(id) ~= "string" or not Economy.PickaxeById[id] then
		return false, "Unknown pickaxe"
	end
	if not Guard.rate(player, "pickaxe", 0.3) then
		return false, "Too fast"
	end
	return PlayerData.mutate(player, function(data)
		local def = Economy.PickaxeById[id]
		if action == "buy" then
			if data.pickaxes[id] then
				return false, "You already own it"
			end
			if data.coins < def.cost then
				return false, "Not enough coins"
			end
			data.coins -= def.cost
			data.pickaxes[id] = true
			data.pickaxe = id
			Progress.addXp(data, 40)
			PlayerData.fx(player, "PickaxeBought", { id = id, name = def.name })
			return true, "ok"
		elseif action == "equip" then
			if not data.pickaxes[id] then
				return false, "Buy it first"
			end
			data.pickaxe = id
			return true, "ok"
		end
		return false, "Invalid"
	end)
end

-- Recolors the visible pick to match the equipped pickaxe.
local function paintPick(player: Player, data: any)
	if player:GetAttribute("Pickaxe") == data.pickaxe then
		return
	end
	player:SetAttribute("Pickaxe", data.pickaxe)
	local def = Economy.PickaxeById[data.pickaxe] or Economy.Pickaxes[1]
	for _, container in { player.Character, player:FindFirstChild("Backpack") } do
		local tool = container and container:FindFirstChild("Rift Pick")
		if tool then
			for _, p in tool:GetDescendants() do
				if p:IsA("BasePart") then
					local tag = p:GetAttribute("Tag")
					if tag == "Crystal" then
						p.Color = def.head
						if def.id == "Rainbow" then
							p:AddTag("RainbowPart")
						end
					elseif tag == "Gem" then
						p.Color = def.glow
						p.Material = Enum.Material.Neon
					end
				end
			end
		end
	end
end
ShopService.paintPick = paintPick

-- Extractor ticks once a minute for every loaded player (no per-player loops).
local function extractorTick(player: Player)
	PlayerData.mutate(player, function(data)
		local lvl = data.buildings.Extractor or 0
		if lvl <= 0 then
			return
		end
		local rate = Economy.Buildings.Extractor.rates[lvl]
		local cap = rate * Economy.EXTRACTOR_STORE_MINUTES
		data.extractorStored = math.min(cap, data.extractorStored + rate)
	end)
end
ShopService.extractorTick = extractorTick

function ShopService.start()
	for _, m in CollectionService:GetTagged("SellPortal") do
		table.insert(sellPortals, { pos = (m :: BasePart).Position, zone = m:GetAttribute("Zone") or "Meadow" })
	end
	Remotes.get("Sell").OnServerInvoke = function(player)
		return ShopService.sell(player)
	end
	Remotes.get("BuyUpgrade").OnServerInvoke = ShopService.buyUpgrade
	Remotes.get("UnlockZone").OnServerInvoke = ShopService.unlockZone
	Remotes.get("Building").OnServerInvoke = ShopService.building
	Remotes.get("Pickaxe").OnServerInvoke = ShopService.pickaxe
	PlayerData.onCommit(paintPick)
	PlayerData.onLoaded(paintPick)
	game:GetService("Players").PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			task.wait(1.5)
			player:SetAttribute("Pickaxe", nil)
			local data = PlayerData.get(player)
			if data then
				paintPick(player, data)
			end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in game:GetService("Players"):GetPlayers() do
				if PlayerData.isLoaded(player) then
					extractorTick(player)
				end
			end
		end
	end)
end

return ShopService
