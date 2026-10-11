--!strict
-- Server entry point: builds the world if needed, then starts every service in dependency order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
Remotes.createAll()

-- gentle wind: drives terrain grass, particles with wind drag and the clouds
workspace.GlobalWind = Vector3.new(9, 0, 5)

local builders = ServerStorage:WaitForChild("WorldBuilders")
-- the island buildings and the pick need the mesh kits even when the world was prebuilt
if not ServerStorage:FindFirstChild("RiftKit") or not ServerStorage:FindFirstChild("NatureKit") then
	local ok, res = pcall(require(builders:WaitForChild("LoadKits")))
	print(`[RiftRush] kits: {ok and res or ("failed: " .. tostring(res))}`)
end

if not workspace:FindFirstChild("World") then
	local t = os.clock()
	require(builders:WaitForChild("BuildWorld"))()
	print(`[RiftRush] world built in {math.floor((os.clock() - t) * 10) / 10}s`)
end
workspace:SetAttribute("WorldReady", true)

local Services = script.Parent.Services
local PlayerData = require(Services.PlayerData)
local Progress = require(Services.Progress)
local IslandService = require(Services.IslandService)
local CrystalService = require(Services.CrystalService)
local ShopService = require(Services.ShopService)
local PetService = require(Services.PetService)

PetService.setIncubatorLookup(function(player)
	local plot = IslandService.plotOf(player)
	local cf = plot and IslandService.spot(plot, "Incubator")
	return cf and cf.Position or nil
end)

-- order matters: hooks registered before PlayerData starts loading players
Progress.start()
IslandService.start()
CrystalService.start()
ShopService.start()
PetService.start()
for _, name in { "ToolService", "HeistService", "RebirthService", "ExpeditionService", "DailyService", "PlaytimeService", "LeaderboardService", "DiveService", "PowerService" } do
	local m = Services:FindFirstChild(name)
	if m then
		(require(m) :: any).start()
	end
end
PlayerData.start()
print("[RiftRush] server ready")
