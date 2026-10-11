--!strict
-- Quest guide: glowing arrows on the ground lead from the player towards wherever the current quest
-- happens, plus a bobbing marker with the distance above the target. If the target is in another zone, it leads to the right portal
-- first. Hidden while a menu is open, while carrying Rift Cargo (the heist beam takes over) and
-- once you are standing at the target.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Layout = require(ReplicatedStorage.Shared.Layout)
local Stats = require(ReplicatedStorage.Shared.Logic.Stats)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Parent.UI.Theme)
local Hud = require(script.Parent.Parent.UI.Hud)
local Menus = require(script.Parent.Parent.UI.Menus)

local new = Theme.new
local player = Players.LocalPlayer

local Guide = {}

local ARRIVED = 12
-- quests done in a menu: point at the bottom-nav button instead of a place in the world
local NAV_QUESTS = { equipped = "Pets" }
local ARROW_COUNT = 6
local ARROW_SPACING = 5
local ARROW_SPEED = 7 -- studs per second the arrows flow forward

local function zoneOf(p: Vector3): string
	local best, bestD = "Meadow", (p - Layout.HUB).Magnitude - 250
	for name, c in { Mines = Layout.MINES, Caverns = Layout.CAVERNS, Void = Layout.VOID } do
		local d = (p - c).Magnitude
		if d < bestD then
			best, bestD = name, d
		end
	end
	return best
end

local function nearest(tag: string, from: Vector3, filter: ((Instance) -> boolean)?): Vector3?
	local best, bestD = nil, math.huge
	for _, m in CollectionService:GetTagged(tag) do
		if m:IsA("BasePart") and (not filter or filter(m)) then
			local d = (m.Position - from).Magnitude
			if d < bestD then
				best, bestD = m.Position, d
			end
		end
	end
	return best
end

local function plotSpot(name: string): Vector3?
	local plot = player:GetAttribute("Plot")
	for _, m in CollectionService:GetTagged("PlotSpot") do
		if m:GetAttribute("Plot") == plot and m:GetAttribute("Spot") == name and m:IsA("BasePart") then
			return m.Position
		end
	end
	return nil
end

local function zonePortal(from: string, target: string): Vector3?
	for _, m in CollectionService:GetTagged("ZonePortal") do
		-- the From attribute is not set consistently on hub portals, so use the portal's position
		if m:IsA("BasePart") and m:GetAttribute("Target") == target and zoneOf(m.Position) == from then
			return m.Position
		end
	end
	return nil
end

-- where the quest for this stat happens (nil = no place to point at)
local function questTarget(stat: string, data: any, here: Vector3, myZone: string): Vector3?
	-- selling quests with an empty bag: go mining first
	if (stat == "sells" or stat == "coinsSold") and data.backpack.count == 0 then
		stat = "mined"
	end
	if stat == "mined" then
		-- crystals only grow in the mining zones
		return myZone == "Meadow" and zonePortal("Meadow", "Mines") or nil
	elseif stat == "sells" or stat == "coinsSold" then
		return nearest("SellPortal", here, function(m)
			return zoneOf((m :: BasePart).Position) == myZone
		end)
	elseif stat == "eggsOpened" or stat == "discovered" or stat == "crystalEggs" or stat == "shinies" then
		local stored = 0
		for _, n in data.eggs do
			stored += n
		end
		if stored > 0 then
			return plotSpot("Incubator")
		end
		local want = stat == "crystalEggs" and "Crystal" or nil
		return nearest("EggStation", here, function(m)
			local id = m:GetAttribute("Egg")
			if want then
				return id == want
			end
			return zoneOf((m :: BasePart).Position) == myZone or id == "Meadow"
		end)
	elseif stat == "upgrades" then
		return plotSpot("Upgrades")
	elseif stat == "extractor" then
		return plotSpot("Extractor")
	elseif stat == "deliveries" then
		-- the cargo while a delivery runs, otherwise the hub ring where the next one appears
		local cargo = workspace:FindFirstChild("RiftCargo")
		if cargo and cargo:IsA("BasePart") then
			return cargo.Position
		end
		return nearest("RiftCenter", here)
	elseif stat == "expeditions" then
		return nearest("MineShaft", here)
	elseif stat == "dives" or stat == "diveBest" or stat == "dailyRifts" then
		return nearest("DivePad", here)
	elseif stat == "forgeBuys" then
		return nearest("DiveForge", here)
	elseif stat == "zones" then
		local nextZone = Economy.Zones[Stats.bestZone(data) + 1]
		return nextZone and zonePortal("Meadow", nextZone.id) or nil
	end
	return nil
end

function Guide.start()
	-- path arrows: glowing chevrons on the ground in front of you that flow towards the target
	-- (a beam pointing straight ahead only reads as a short stub from the third-person camera)
	local arrowFolder = new("Folder", { Name = "QuestArrows", Parent = workspace })
	local arrows: { Model } = {}
	local arrowParts: { BasePart } = {}
	for i = 1, ARROW_COUNT do
		local m = new("Model", { Name = "Arrow" .. i, Parent = arrowFolder })
		for side = -1, 1, 2 do
			local p = new("Part", {
				Name = "Wing",
				Size = Vector3.new(0.6, 0.12, 2.8),
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(255, 214, 90),
				Transparency = 1,
				Parent = m,
			})
			p:SetAttribute("Side", side)
			table.insert(arrowParts, p)
		end
		table.insert(arrows, m)
	end
	local rayParams = RaycastParams.new()
	-- only the ground (terrain + world), so arrows never land on pets or other players
	rayParams.FilterType = Enum.RaycastFilterType.Include
	local function placeArrows(root: BasePart, hum: Humanoid, goal: Vector3?, t: number)
		local flat = goal and (goal - root.Position) * Vector3.new(1, 0, 1) or Vector3.zero
		local d = flat.Magnitude
		if not goal or d < 1 then
			for _, p in arrowParts do
				p.Transparency = 1
			end
			return
		end
		local dir = flat.Unit
		local reach = math.min(d - 3, ARROW_SPACING * ARROW_COUNT + 4)
		local phase = (t * ARROW_SPEED) % ARROW_SPACING
		rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("World") :: Instance }
		for i, m in arrows do
			local along = 4 + (i - 1) * ARROW_SPACING + phase
			local pos = root.Position + dir * along
			local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -20, 0), rayParams)
			-- decor floors (plazas, bridges) are not queryable, so the ray can hit terrain far below:
			-- never place an arrow under your own feet level, only follow the ground upwards
			local feet = root.Position.Y - root.Size.Y / 2 - hum.HipHeight
			local y = math.max(hit and hit.Position.Y or feet, feet) + 0.3
			-- fade in near you, fade out at the end of the trail
			local a = math.clamp((along - 4) / 4, 0, 1) * math.clamp((reach - along) / 6, 0, 1)
			local base = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X, y, pos.Z) + dir)
			for _, w in m:GetChildren() do
				local side = w:GetAttribute("Side") :: number
				local wp = w :: BasePart
				-- two wings form a ">" pointing along dir
				wp.CFrame = base * CFrame.new(side * 0.9, 0, 0.6) * CFrame.Angles(0, side * math.rad(38), 0)
				wp.Transparency = along > reach and 1 or (1 - a * 0.7)
			end
		end
	end
	-- bobbing quest marker + distance above the actual target (visible through the world)
	local marker = new("Part", { Name = "QuestGuideTarget", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one, Parent = workspace })
	local bb = new("BillboardGui", { Name = "QuestMarker", Size = UDim2.fromOffset(84, 96), StudsOffsetWorldSpace = Vector3.new(0, 7, 0), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 10000, Enabled = false, Adornee = marker, Parent = marker })
	local icon = Theme.icon("hud_quest", UDim2.fromOffset(64, 64), bb, { Position = UDim2.new(0.5, 0, 0, 0), AnchorPoint = Vector2.new(0.5, 0) })
	local distText = Theme.text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 1, -26), Text = "", Stroke = 2.5, MaxSize = 22, Parent = bb })

	local acc = 0
	local target: Vector3? = nil
	RunService.Heartbeat:Connect(function(dt)
		local t = os.clock()
		bb.StudsOffsetWorldSpace = Vector3.new(0, 7 + math.sin(t * 3) * 0.6, 0)
		icon.Rotation = math.sin(t * 2) * 8
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum then
			placeArrows(root, hum, target, t)
			if target then
				distText.Text = `{math.floor((target - root.Position).Magnitude)}m`
			end
		end
		acc += dt
		if acc < 0.3 then
			return
		end
		acc = 0
		local data = State.data
		target = nil
		if Menus.isOpen() then
			Hud.pointAtNav(nil)
		end
		-- no quest arrows inside a Rift Dive: the gates are the only way out
		if data and root and not Menus.isOpen() and workspace:GetAttribute("HeistCarrier") ~= player.UserId and not player:GetAttribute("DiveRun") then
			local m = Hud.currentMission(data)
			Hud.pointAtNav(m and NAV_QUESTS[m.stat] or nil)
			if m then
				-- by position: the Zone attribute is the economy zone (the Mines island counts as "Meadow")
				local myZone = zoneOf(root.Position)
				local goal = questTarget(m.stat, data, root.Position, myZone)
				-- a full backpack beats any quest: lead to the nearest sell portal on this island
				if data.backpack.count >= Stats.capacity(data) then
					goal = nearest("SellPortal", root.Position, function(sp)
						return zoneOf((sp :: BasePart).Position) == myZone
					end) or goal
				end
				if goal then
					local goalZone = zoneOf(goal)
					if goalZone ~= myZone then
						-- leave through the hub portal network
						goal = myZone ~= "Meadow" and zonePortal(myZone, "Meadow") or zonePortal("Meadow", goalZone)
					end
				end
				if goal and (goal - root.Position).Magnitude > ARRIVED then
					target = goal
				end
			end
		end
		if target then
			marker.CFrame = CFrame.new(target + Vector3.new(0, 2, 0))
		end
		bb.Enabled = target ~= nil
	end)
end

return Guide
