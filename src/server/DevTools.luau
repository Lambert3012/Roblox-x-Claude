--!strict
-- Studio-only developer commands used for automated playtesting through MCP.
-- They drive the real services with the real player, so they exercise the same validation paths.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Services = script.Parent.Services

return function(DevCommands: any)
	local PlayerData = require(Services.PlayerData) :: any
	local IslandService = require(Services.IslandService) :: any
	local CrystalService = require(Services.CrystalService) :: any
	local ShopService = require(Services.ShopService) :: any
	local PetService = require(Services.PetService) :: any

	local function who(name: string?): Player
		if name and name ~= "" then
			local p = Players:FindFirstChild(name)
			if p then
				return p :: Player
			end
		end
		local p = Players:GetPlayers()[1]
		assert(p, "no player")
		return p
	end

	local function tp(player: Player, pos: Vector3)
		IslandService.teleport(player, CFrame.new(pos + Vector3.new(0, 4, 0)), player:GetAttribute("Zone") or "Meadow")
		task.wait(0.2)
	end

	DevCommands.register("list", function()
		return table.concat(DevCommands.list(), ", ")
	end)

	DevCommands.register("runTests", function(filter: string?)
		local TestRunner = require(ServerStorage:WaitForChild("Tests"):WaitForChild("TestRunner")) :: any
		local passed, failed, report = TestRunner.run(if filter == "" then nil else filter)
		return `{passed} passed, {failed} failed\n{report}`
	end)

	DevCommands.register("state", function(name: string?)
		local p = who(name)
		local d = PlayerData.get(p)
		if not d then
			return "not loaded"
		end
		local pets = {}
		for uid, pet in d.pets do
			table.insert(pets, uid .. "=" .. pet.id .. (pet.xp and ("@" .. pet.xp) or ""))
		end
		return HttpService:JSONEncode({
			coins = d.coins,
			level = d.level,
			xp = d.xp,
			backpack = d.backpack,
			upgrades = d.upgrades,
			eggs = d.eggs,
			pets = pets,
			equipped = d.equipped,
			zones = d.zones,
			buildings = d.buildings,
			missions = d.missions,
			stats = d.stats,
			plot = IslandService.plotOf(p),
			speed = p.Character and p.Character:FindFirstChildOfClass("Humanoid") and (p.Character :: any).Humanoid.WalkSpeed,
			pets_attr = p:GetAttribute("Pets"),
			mock = PlayerData.isMock(),
		})
	end)

	DevCommands.register("give", function(field: string, amount: number, name: string?)
		local p = who(name)
		PlayerData.mutate(p, function(d)
			if field == "coins" then
				d.coins += amount
			elseif field == "xp" then
				d.xp += amount
			elseif field == "level" then
				d.level = amount
			elseif field == "egg" then
				d.eggs[tostring(amount)] = (d.eggs[tostring(amount)] or 0) + 1
			elseif field == "zone" then
				d.zones[tostring(amount)] = true
			elseif field == "shards" then
				d.shards += amount
			elseif field == "checkpoint" then
				d.diveCheckpoint = amount
			end
		end)
		return "ok"
	end)

	-- Creature XP for every equipped creature (plays the real level-up fx).
	DevCommands.register("petxp", function(amount: number, name: string?)
		local Progress = require(Services.Progress) :: any
		local p = who(name)
		PlayerData.mutate(p, function(d)
			Progress.petXp(p, d, d.equipped, amount)
		end)
		return "ok"
	end)

	DevCommands.register("reset", function(name: string?)
		local Schema = require(game.ReplicatedStorage.Shared.Logic.Schema) :: any
		PlayerData.debugSet(who(name), Schema.default())
		return "reset"
	end)

	-- Walk-free mining test: stand next to the nearest crystal of a zone and hit until it breaks.
	DevCommands.register("mine", function(zone: string?, times: number?, name: string?)
		local p = who(name)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart
		local best, bd = nil, math.huge
		for _, c in CrystalService.debugList() do
			if c.alive and c.zone == (zone or "Meadow") then
				local d = (c.pos - root.Position).Magnitude
				if d < bd then
					best, bd = c, d
				end
			end
		end
		assert(best, "no crystal")
		local away = (root.Position - best.pos) * Vector3.new(1, 0, 1)
		tp(p, best.pos + (away.Magnitude > 0.1 and away.Unit or Vector3.xAxis) * 5)
		local hits = 0
		local id = best.id
		local reasons = {}
		for _ = 1, times or 60 do
			if not best.alive then
				break
			end
			local why = CrystalService.onMine(p, best.model)
			if why then
				reasons[why] = (reasons[why] or 0) + 1
			end
			hits += 1
			task.wait(0.5)
		end
		local d = PlayerData.get(p)
		local rootPos = (p.Character :: any).HumanoidRootPart.Position
		return `crystal {id} alive={best.alive} hits={hits} backpack={d.backpack.count}/{d.backpack.value} rejects={HttpService:JSONEncode(reasons)} dist={math.floor((rootPos - best.pos).Magnitude)}`
	end)

	DevCommands.register("sell", function(name: string?)
		local p = who(name)
		local plot = IslandService.plotOf(p)
		tp(p, IslandService.spot(plot, "Sell").Position + Vector3.new(4, 0, 0))
		local ok, res = ShopService.sell(p)
		return tostring(ok) .. " " .. (typeof(res) == "table" and HttpService:JSONEncode(res) or tostring(res))
	end)

	DevCommands.register("buyEgg", function(egg: string, count: number?, name: string?)
		local p = who(name)
		for _, m in CollectionService:GetTagged("EggStation") do
			if m:GetAttribute("Egg") == egg then
				tp(p, (m :: BasePart).Position + Vector3.new(7, 0, 0))
			end
		end
		local ok, res = PetService.buyEgg(p, egg, count or 1)
		return tostring(ok) .. " " .. (typeof(res) == "table" and HttpService:JSONEncode(res) or tostring(res))
	end)

	DevCommands.register("hatchStored", function(egg: string, name: string?)
		local p = who(name)
		local plot = IslandService.plotOf(p)
		tp(p, IslandService.spot(plot, "Incubator").Position + Vector3.new(0, 0, 7))
		local ok, res = PetService.hatchStored(p, egg, 1)
		return tostring(ok) .. " " .. (typeof(res) == "table" and HttpService:JSONEncode(res) or tostring(res))
	end)

	-- gives creatures through the real reward path (reveal + set completion); ids comma separated
	DevCommands.register("givePet", function(ids: string, name: string?)
		local p = who(name)
		local out = {}
		for _, id in string.split(ids, ",") do
			table.insert(out, tostring(PlayerData.mutate(p, function(d)
				return PetService.giveCreature(p, d, id)
			end)))
		end
		return table.concat(out, ",")
	end)

	-- the next hatch of the player is shiny
	DevCommands.register("shiny", function(name: string?)
		PetService.forceShiny[who(name)] = true
		return "next hatch is shiny"
	end)

	DevCommands.register("pet", function(action: string, uid: string?, name: string?)
		local ok, res = PetService.action(who(name), action, uid)
		return tostring(ok) .. " " .. tostring(res)
	end)

	DevCommands.register("upgrade", function(id: string, name: string?)
		local ok, res = ShopService.buyUpgrade(who(name), id)
		return tostring(ok) .. " " .. tostring(res)
	end)

	DevCommands.register("heist", function(action: string?)
		local HeistService = require(Services.HeistService) :: any
		if action == "start" then
			HeistService.debugStart()
		elseif action == "grab" then
			local p = who(nil)
			local c = workspace:FindFirstChild("RiftCargo")
			if c then
				tp(p, (c :: BasePart).Position + Vector3.new(3, -3, 0))
			end
			local ok, res = HeistService.interact(p)
			return tostring(ok) .. " " .. tostring(res) .. " " .. HttpService:JSONEncode(HeistService.debugState())
		elseif action == "home" then
			local p = who(nil)
			local plot = IslandService.plotOf(p)
			local pad = HeistService.deliveryPads[plot]
			tp(p, pad + Vector3.new(0, 1, 0))
			task.wait(0.5)
		end
		return HttpService:JSONEncode(HeistService.debugState())
	end)

	DevCommands.register("titan", function()
		CrystalService.debugTitan()
		return "spawned"
	end)

	-- expedition test: "skip" finishes all running expeditions, otherwise stand at the shaft and run the action
	DevCommands.register("expedition", function(action: string, shaft: number?, dur: number?)
		local p = who(nil)
		if action == "skip" then
			PlayerData.mutate(p, function(d)
				for _, e in d.expeditions do
					e.endsAt = os.time() - 1
				end
				return true, "ok"
			end)
			return "skipped"
		end
		for _, m in CollectionService:GetTagged("MineShaft") do
			if m:GetAttribute("Index") == shaft then
				IslandService.teleport(p, CFrame.new((m :: BasePart).Position + Vector3.new(0, 4, 0)), "Mines")
				task.wait(0.3)
			end
		end
		local ExpeditionService = require(Services.ExpeditionService) :: any
		local ok, res = ExpeditionService.action(p, action, shaft, dur)
		local d = PlayerData.get(p)
		return tostring(ok) .. " " .. (typeof(res) == "table" and HttpService:JSONEncode(res) or tostring(res)) .. " | " .. HttpService:JSONEncode({ coins = d.coins, eggs = d.eggs, expeditions = d.expeditions })
	end)

	-- quest tests: mark every mission before <id> as done, so <id> is the current quest
	DevCommands.register("questTo", function(id: string)
		local Missions = require(game:GetService("ReplicatedStorage").Shared.Config.Missions) :: any
		PlayerData.mutate(who(nil), function(d)
			for _, m in Missions do
				if m.id == id then
					break
				end
				d.missions[m.id] = true
			end
		end)
		return "ok"
	end)
	-- reward tests: set total playtime (seconds), or the daily streak (last claim N days ago)
	DevCommands.register("playtime", function(seconds: number)
		PlayerData.mutate(who(nil), function(d)
			d.playtime = seconds
		end)
		return "ok"
	end)
	DevCommands.register("daily", function(streak: number, daysAgo: number)
		PlayerData.mutate(who(nil), function(d)
			d.daily = { streak = streak, last = os.time() // 86400 - daysAgo }
		end)
		local d = PlayerData.get(who(nil))
		return HttpService:JSONEncode({ daily = d.daily, coins = d.coins, eggs = d.eggs })
	end)

	-- Rift Dive: start (solo, skips the pad), next (force next floor), extract / deeper (walk to a gate),
	-- timeout (floor collapses in 2s), goto <floor>, god [maxHealth], layout <name>, features <1|0>,
	-- mineall (break every crystal of the floor as the player), state
	DevCommands.register("dive", function(action: string, arg: any)
		local p = who(nil)
		local DiveService = require(Services.DiveService) :: any
		local run = DiveService.runOf(p)
		if action == "start" or action == "daily" then
			task.spawn(DiveService.debugStart, { p }, action == "daily")
			task.wait(2.5)
			run = DiveService.runOf(p)
		elseif action == "goto" and run and arg then
			run.floor = arg - 1
			DiveService.debugNext(p)
			task.wait(2.5)
		elseif action == "layout" then
			-- force a layout for the next floors ("chain" / "hub" / "loop"; "" = random again)
			DiveService.forceLayout = if typeof(arg) == "string" and arg ~= "" then arg else nil
		elseif action == "mod" then
			-- force a floor modifier id for the next floors ("" = random again)
			DiveService.forceMod = if typeof(arg) == "string" and arg ~= "" then arg else nil
		elseif action == "features" then
			-- 1 = always chasm + vault (floor 2+), 0 = back to normal chances
			local Dive = require(game:GetService("ReplicatedStorage").Shared.Config.Dive) :: any
			Dive.CHASM_CHANCE = if arg == 1 then 1 else 0.4
			Dive.VAULT_CHANCE = if arg == 1 then 1 else 0.45
		elseif action == "relics" and run then
			-- open a relic offer right now
			DiveService.debugOffer(p)
			task.wait(0.3)
		elseif action == "downtest" and run then
			-- solo test of the co-op knock-down: next deadly hit downs you; "revive" stands you up
			run.forceDown = true
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.MaxHealth = 100
				hum.Health = 5
			end
		elseif action == "revive" and run then
			DiveService.debugReviveNow = true
			task.wait(0.5)
		elseif action == "god" then
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.MaxHealth = arg or 1e6
				hum.Health = hum.MaxHealth
			end
		elseif action == "timeout" and run then
			run.endsAt = os.clock() + 2
			task.wait(3)
		elseif action == "next" and run then
			DiveService.debugNext(p)
			task.wait(2)
		elseif (action == "extract" or action == "deeper") and run and run.room then
			local pos = action == "extract" and run.room.extract or run.room.deeper
			IslandService.teleport(p, CFrame.new(pos + Vector3.new(0, 4, 0)), "Dive")
			task.wait(0.6)
		elseif action == "mineall" and run then
			local n = 0
			local fails = {}
			for _, c in CrystalService.debugList() do
				if c.dive == run.id and c.alive then
					c.contrib[p] = c.maxHp
					c.hp = 0.001
					local hb = c.model and c.model:FindFirstChild("Hitbox") :: BasePart?
					if c.mob and hb then
						-- stand on the floor in front of the hitbox (vault seals sit high in a narrow neck)
						local feet = hb.Position - Vector3.new(0, hb.Size.Y / 2 - 3, 0)
						IslandService.teleport(p, CFrame.new(feet - hb.CFrame.LookVector * (hb.Size.Z / 2 + 2.5)), "Dive")
					else
						IslandService.teleport(p, CFrame.new(c.pos + Vector3.new(4, 4, 0)), "Dive")
					end
					task.wait(0.15)
					local why = CrystalService.onMine(p, c.model)
					if why then
						table.insert(fails, `{c.kind}:{why}`)
					else
						n += 1
					end
					task.wait(0.45)
				end
			end
			return `broke {n}` .. (#fails > 0 and (" | rejected: " .. table.concat(fails, ", ")) or "")
		end
		run = DiveService.runOf(p)
		local d = PlayerData.get(p)
		return HttpService:JSONEncode({
			inRun = run ~= nil,
			floor = run and run.floor,
			left = run and math.floor(run.endsAt - os.clock()),
			loot = p:GetAttribute("DiveLoot"),
			eggs = p:GetAttribute("DiveEggs"),
			crystals = run and run.room and #run.room.crystals,
			boss = p:GetAttribute("DiveBoss"),
			bossHP = p:GetAttribute("DiveBossHP"),
			downed = p:GetAttribute("DiveDowned") ~= nil,
			coins = d and d.coins,
			diveBest = d and d.stats.diveBest,
		})
	end)

	DevCommands.register("tp", function(x: number, y: number, z: number, name: string?)
		tp(who(name), Vector3.new(x, y, z))
		return "ok"
	end)

	DevCommands.register("call", function(service: string, fn: string, ...)
		local s = require(Services:FindFirstChild(service)) :: any
		local results = table.pack(s[fn](who(nil), ...))
		local out = {}
		for i = 1, results.n do
			local v = results[i]
			table.insert(out, typeof(v) == "table" and HttpService:JSONEncode(v) or tostring(v))
		end
		return table.concat(out, " ")
	end)
end
