--!strict
-- World interactions: proximity prompts on stations, walk-in selling and portal travel.
-- Prompts on other players' islands are hidden locally. The server validates every request again.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Menus = require(script.Parent.Parent.UI.Menus)

local player = Players.LocalPlayer

local Interact = {}

local sellSpots: { Vector3 } = {}
local portalSpots: { { pos: Vector3, target: string } } = {}
local lastSell = 0
local lastTravel = 0

local function makePrompt(parent: BasePart, action: string, text: string, object: string): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = text
	pp.ObjectText = object
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 14
	pp.RequiresLineOfSight = false
	pp:SetAttribute("Action", action)
	pp.Parent = parent
	return pp
end

local function zoneName(id: string): string
	if id == "Mines" then
		return "Crystal Mines"
	end
	for _, z in Economy.Zones do
		if z.id == id then
			return z.name
		end
	end
	return id
end

local function refreshOwnership()
	local mine = player:GetAttribute("Plot")
	for _, pp in workspace.World:GetDescendants() do
		if pp:IsA("ProximityPrompt") and pp:GetAttribute("Plot") then
			pp.Enabled = pp:GetAttribute("Plot") == mine
		end
	end
end

local function travel(target: string)
	if os.clock() - lastTravel < 2 then
		return
	end
	lastTravel = os.clock()
	local ok = State.call("Travel", target)
	if ok then
		Sound.play("Unlock")
	end
end

local function onPrompt(pp: ProximityPrompt)
	local action = pp:GetAttribute("Action")
	local data = State.data
	if not data then
		return
	end
	if action == "Sell" then
		State.call("Sell")
	elseif action == "Eggs" then
		Menus.open("Eggs", { egg = pp:GetAttribute("Egg") })
	elseif action == "Portal" then
		local target = pp:GetAttribute("Target")
		if target == "Meadow" or target == "Mines" or data.zones[target] then
			travel(target)
		else
			Menus.open("Zone", { zone = target })
		end
	elseif action == "Incubator" then
		Menus.open("Eggs", { tab = "stored" })
	elseif action == "Upgrades" then
		Menus.open("Upgrades")
	elseif action == "Extractor" then
		if (data.buildings.Extractor or 0) == 0 then
			Menus.open("Island")
		else
			State.call("Building", "collect")
		end
	elseif action == "Beacon" then
		Menus.open("Island")
	elseif action == "Display" then
		Menus.open("Pets", { displaySlot = pp:GetAttribute("Slot") })
	elseif action == "Forge" then
		Menus.open("Forge")
	elseif action == "Heist" then
		State.call("Heist", "interact")
	elseif action == "Shaft" then
		local i = pp:GetAttribute("Shaft") :: number
		local e = data.expeditions[tostring(i)]
		if e and workspace:GetServerTimeNow() >= e.endsAt then
			State.call("Expedition", "claim", i)
		else
			Menus.open("Expedition", { shaft = i })
		end
	end
end

-- shaft prompts follow the expedition state (ready is time based, so this runs on the 4 Hz tick)
local function updateShaftPrompts(data: any)
	local now = workspace:GetServerTimeNow()
	for _, m in CollectionService:GetTagged("MineShaft") do
		local pp = m:FindFirstChildOfClass("ProximityPrompt")
		if pp then
			local e = data.expeditions[tostring(m:GetAttribute("Index"))]
			pp.ActionText = not e and "Send Creatures" or (now >= e.endsAt and "Claim Loot!" or "Check")
		end
	end
end

local function setupStations()
	for _, m in CollectionService:GetTagged("SellPortal") do
		local part = m :: BasePart
		table.insert(sellSpots, part.Position)
		makePrompt(part, "Sell", "Sell Crystals", "Sell Portal")
	end
	for _, m in CollectionService:GetTagged("EggStation") do
		local id = m:GetAttribute("Egg")
		local egg = Creatures.Eggs[id]
		local pp = makePrompt(m :: BasePart, "Eggs", "Open", `{egg.name} · {egg.price} coins`)
		pp:SetAttribute("Egg", id)
	end
	for _, m in CollectionService:GetTagged("ZonePortal") do
		local target = m:GetAttribute("Target")
		table.insert(portalSpots, { pos = (m :: BasePart).Position, target = target })
		local pp = makePrompt(m :: BasePart, "Portal", "Travel", zoneName(target))
		pp:SetAttribute("Target", target)
		pp.MaxActivationDistance = 18
	end
	for _, m in CollectionService:GetTagged("DiveForge") do
		local pp = makePrompt(m :: BasePart, "Forge", "Upgrade", "Rift Forge")
		pp.MaxActivationDistance = 14
	end
	for _, m in CollectionService:GetTagged("MineShaft") do
		local i = m:GetAttribute("Index") :: number
		local pp = makePrompt(m :: BasePart, "Shaft", "Send Creatures", Economy.Expedition.SHAFTS[i].name)
		pp:SetAttribute("Shaft", i)
		pp.MaxActivationDistance = 16
	end
end

local function updatePortalPrompts(data: any)
	for _, m in CollectionService:GetTagged("ZonePortal") do
		local pp = m:FindFirstChildOfClass("ProximityPrompt")
		local target = m:GetAttribute("Target")
		if pp then
			local open = target == "Meadow" or target == "Mines" or data.zones[target]
			pp.ActionText = open and "Travel" or "Unlock"
		end
	end
end

function Interact.start()
	setupStations()
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	player:GetAttributeChangedSignal("Plot"):Connect(refreshOwnership)
	workspace.World.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			task.defer(refreshOwnership)
		end
	end)
	refreshOwnership()
	State.onChanged(updatePortalPrompts)

	-- walk-in selling and walk-in portals (checked 4x per second)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		-- the carrier never sees the "Tackle!" prompt on their own cargo
		for _, cargo in CollectionService:GetTagged("RiftCargo") do
			local pp = cargo:FindFirstChildOfClass("ProximityPrompt")
			if pp then
				pp.Enabled = workspace:GetAttribute("HeistCarrier") ~= player.UserId
			end
		end
		local data = State.data
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not data or not root then
			return
		end
		updateShaftPrompts(data)
		if data.backpack.count > 0 and os.clock() - lastSell > 1.2 then
			for _, p in sellSpots do
				if (root.Position - p).Magnitude < 7 then
					lastSell = os.clock()
					task.spawn(State.call, "Sell")
					break
				end
			end
		end
		for _, p in portalSpots do
			if (root.Position - p.pos).Magnitude < 5 and (p.target == "Meadow" or p.target == "Mines" or data.zones[p.target]) then
				travel(p.target)
				break
			end
		end
	end)
end

return Interact
