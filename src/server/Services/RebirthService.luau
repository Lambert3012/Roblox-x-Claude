--!strict
-- Rebirth (reset a run for permanent points), perk purchases, the cosmetic Rift Aura and settings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Remotes = require(Shared.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local IslandService = require(script.Parent.IslandService)

local RebirthService = {}

-- Upgrades that reset on rebirth. Creature Slots and Display Stands are kept.
RebirthService.RESET_UPGRADES = { "Power", "Speed", "Yield", "Backpack", "Boots" }

-- Applies a rebirth to `data` (pure on the data table; no yields). Returns points gained or nil + reason.
function RebirthService.apply(data: any): (number?, string?)
	if data.level < Economy.REBIRTH_LEVEL then
		return nil, `Reach level {Economy.REBIRTH_LEVEL} to rebirth`
	end
	local pts = Economy.rebirthPoints(data.runCoins)
	if pts <= 0 then
		return nil, "Earn more coins this run first"
	end
	data.rebirthPoints += pts
	data.rebirths += 1
	data.coins = Economy.START_COINS
	data.backpack = { count = 0, value = 0 }
	for _, id in RebirthService.RESET_UPGRADES do
		data.upgrades[id] = nil
	end
	data.zones = { Meadow = true }
	data.buildings = { Incubator = 1, Extractor = 0, Beacon = 0 }
	data.extractorStored = 0
	data.level = 1
	data.xp = 0
	data.runCoins = 0
	return pts, nil
end

local function aura(player: Player, char: Model)
	local data = PlayerData.get(player)
	if not data or (data.perks.Aura or 0) < 1 then
		return
	end
	local root = char:WaitForChild("HumanoidRootPart", 5)
	if not root or root:FindFirstChild("RiftAura") then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "RiftAura"
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 120, 220), Color3.fromRGB(120, 240, 255))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = 12
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = att
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 140, 230)
	l.Range = 10
	l.Brightness = 1
	l.Parent = att
end

function RebirthService.start()
	Remotes.get("Rebirth").OnServerInvoke = function(player: Player, action: any, id: any)
		if not Guard.rate(player, "rebirth", 0.5) then
			return false, "Too fast"
		end
		if action == "rebirth" then
			local ok, result = PlayerData.mutate(player, function(data)
				local pts, err = RebirthService.apply(data)
				if not pts then
					return false, err
				end
				PlayerData.fx(player, "Rebirthed", { points = pts, total = data.rebirths })
				return true, pts
			end)
			if ok then
				IslandService.teleport(player, IslandService.homeCFrame(player), "Meadow")
			end
			return ok, result
		elseif action == "perk" then
			return PlayerData.mutate(player, function(data)
				for _, p in Economy.RebirthPerks do
					if p.id == id then
						local rank = data.perks[p.id] or 0
						if rank >= p.max then
							return false, "Already maxed"
						end
						if data.rebirthPoints < p.cost then
							return false, "Not enough rebirth points"
						end
						data.rebirthPoints -= p.cost
						data.perks[p.id] = rank + 1
						if p.id == "Aura" and player.Character then
							task.defer(aura, player, player.Character)
						end
						return true, "ok"
					end
				end
				return false, "Unknown perk"
			end)
		end
		return false, "Invalid"
	end

	Remotes.get("Settings").OnServerEvent:Connect(function(player, settings)
		if typeof(settings) ~= "table" or not Guard.rate(player, "settings", 0.3) then
			return
		end
		PlayerData.mutate(player, function(data)
			data.settings.sfx = settings.sfx ~= false
			data.settings.music = settings.music ~= false
		end)
	end)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(char)
			aura(player, char)
		end)
	end)
	PlayerData.onLoaded(function(player)
		if player.Character then
			aura(player, player.Character)
		end
	end)
	local _ = Progress
end

return RebirthService
