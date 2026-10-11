--!strict
-- Versioned save format. `default()` is a fresh player; `migrate()` upgrades and repairs any older or
-- damaged save into the current version. Never trust a loaded table without running it through migrate().

local Shared = script.Parent.Parent
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)

local Schema = {}

Schema.VERSION = 1

function Schema.default(): any
	return {
		version = Schema.VERSION,
		coins = Economy.START_COINS,
		xp = 0,
		level = 1,
		backpack = { count = 0, value = 0 },
		upgrades = {},
		zones = { Meadow = true },
		pets = {},
		petSeq = 0,
		equipped = {},
		eggs = { Starter = 1 },
		discovered = {},
		shinyDex = {},
		buildings = { Incubator = 1, Extractor = 0, Beacon = 0 },
		extractorStored = 0,
		displays = { false, false, false, false, false, false },
		rebirths = 0,
		rebirthPoints = 0,
		perks = {},
		runCoins = 0,
		missions = {},
		stats = {},
		settings = { sfx = true, music = true },
		pickaxe = "Rift",
		expeditions = {},
		pickaxes = { Rift = true },
		daily = { streak = 0, last = -1 }, -- last = UTC day number of the last claim
		playtime = 0, -- seconds played in total
		gifts = {}, -- one-time reward ids already given
		shards = 0, -- Rift Shards (dive currency)
		diveCheckpoint = 1, -- deepest start floor unlocked (1, 6, 11, ...)
		diveStart = 1, -- chosen start floor
		diveUpg = {}, -- Rift Forge upgrade levels by id
		diveDaily = false, -- the pad starts the Daily Rift instead of a normal dive
		dailyRift = { day = -1, best = 0, paid = 0 }, -- today's best extraction floor + reward tiers paid
		depthPaid = 0, -- Dive.DEPTH_REWARDS paid so far
	}
end

local function num(v: any, fallback: number, min: number?, max: number?): number
	if typeof(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	if min and v < min then
		return min
	end
	if max and v > max then
		return max
	end
	return v
end

local function map(v: any): { [any]: any }
	return if typeof(v) == "table" then v else {}
end

-- Returns a clean, current-version copy. Unknown or broken fields fall back to defaults.
function Schema.migrate(raw: any): any
	local d = Schema.default()
	if typeof(raw) ~= "table" then
		return d
	end
	-- (future: if raw.version == 1 then ... upgrade to 2 ... end)

	d.coins = math.floor(num(raw.coins, d.coins, 0, Economy.MAX_COINS))
	d.level = math.floor(num(raw.level, 1, 1, 999))
	d.xp = math.floor(num(raw.xp, 0, 0))
	local bp = map(raw.backpack)
	d.backpack = { count = math.floor(num(bp.count, 0, 0)), value = math.floor(num(bp.value, 0, 0)) }

	for id, def in Economy.UpgradeById do
		local lvl = num(map(raw.upgrades)[id], 0, 0, def.max)
		if lvl > 0 then
			d.upgrades[id] = math.floor(lvl)
		end
	end
	for _, z in Economy.Zones do
		if map(raw.zones)[z.id] == true then
			d.zones[z.id] = true
		end
	end

	local seq = math.floor(num(raw.petSeq, 0, 0))
	local count = 0
	for uid, pet in map(raw.pets) do
		if typeof(uid) == "string" and typeof(pet) == "table" and Creatures.ById[pet.id] and count < Economy.PET_INVENTORY_CAP then
			local xp = math.floor(num(pet.xp, 0, 0, 1e7))
			d.pets[uid] = { id = pet.id, golden = pet.golden == true or nil, shiny = pet.shiny == true or nil, xp = if xp > 0 then xp else nil }
			count += 1
			local n = tonumber(string.match(uid, "%d+"))
			if n and n > seq then
				seq = n
			end
		end
	end
	d.petSeq = seq

	local seen = {}
	for _, uid in map(raw.equipped) do
		if d.pets[uid] and not seen[uid] and #d.equipped < 6 then
			seen[uid] = true
			table.insert(d.equipped, uid)
		end
	end
	-- displays keep their slot positions (false = empty stand)
	local seenDisplay = {}
	local rawDisplays = map(raw.displays)
	for i = 1, 6 do
		local uid = rawDisplays[i]
		if typeof(uid) == "string" and d.pets[uid] and not seenDisplay[uid] then
			seenDisplay[uid] = true
			d.displays[i] = uid
		else
			d.displays[i] = false
		end
	end

	d.eggs = {}
	for id, n in map(raw.eggs) do
		if Creatures.Eggs[id] then
			local c = math.floor(num(n, 0, 0, Economy.MAX_STORED_EGGS))
			if c > 0 then
				d.eggs[id] = c
			end
		end
	end
	if raw.eggs == nil then
		d.eggs.Starter = 1
	end

	for id, v in map(raw.discovered) do
		if Creatures.ById[id] and v == true then
			d.discovered[id] = true
		end
	end
	for id, v in map(raw.shinyDex) do
		if Creatures.ById[id] and v == true then
			d.shinyDex[id] = true
		end
	end

	local b = map(raw.buildings)
	d.buildings.Incubator = math.floor(num(b.Incubator, 1, 1, #Economy.Buildings.Incubator.levels))
	d.buildings.Extractor = math.floor(num(b.Extractor, 0, 0, #Economy.Buildings.Extractor.levels))
	d.buildings.Beacon = math.floor(num(b.Beacon, 0, 0, #Economy.Buildings.Beacon.levels))
	d.extractorStored = math.floor(num(raw.extractorStored, 0, 0))

	d.rebirths = math.floor(num(raw.rebirths, 0, 0))
	d.rebirthPoints = math.floor(num(raw.rebirthPoints, 0, 0))
	for _, p in Economy.RebirthPerks do
		local r = math.floor(num(map(raw.perks)[p.id], 0, 0, p.max))
		if r > 0 then
			d.perks[p.id] = r
		end
	end
	d.runCoins = math.floor(num(raw.runCoins, 0, 0))

	for id, v in map(raw.missions) do
		if typeof(id) == "string" and v == true then
			d.missions[id] = true
		end
	end
	for k, v in map(raw.stats) do
		if typeof(k) == "string" then
			d.stats[k] = math.floor(num(v, 0, 0))
		end
	end
	for id, v in map(raw.pickaxes) do
		if Economy.PickaxeById[id] and v == true then
			d.pickaxes[id] = true
		end
	end
	if typeof(raw.pickaxe) == "string" and d.pickaxes[raw.pickaxe] then
		d.pickaxe = raw.pickaxe
	end
	for key, e in map(raw.expeditions) do
		if (key == "1" or key == "2" or key == "3") and typeof(e) == "table" and typeof(e.endsAt) == "number" then
			local pets = {}
			for _, uid in map(e.pets) do
				if d.pets[uid] and #pets < 3 then
					table.insert(pets, uid)
				end
			end
			if #pets > 0 then
				d.expeditions[key] = { pets = pets, dur = math.clamp(math.floor(num(e.dur, 1, 1, 3)), 1, 3), endsAt = e.endsAt }
			end
		end
	end
	d.playtime = math.floor(num(raw.playtime, 0, 0))
	for id, v in map(raw.gifts) do
		if typeof(id) == "string" and v == true then
			d.gifts[id] = true
		end
	end
	local dl = map(raw.daily)
	d.daily = { streak = math.floor(num(dl.streak, 0, 0, 7)), last = math.floor(num(dl.last, -1, -1)) }
	local s = map(raw.settings)
	d.settings.sfx = s.sfx ~= false
	d.settings.music = s.music ~= false
	d.shards = math.floor(num(raw.shards, 0, 0, 1e9))
	local cp = math.floor(num(raw.diveCheckpoint, 1, 1, 1000))
	d.diveCheckpoint = if (cp - 1) % 5 == 0 then cp else cp - (cp - 1) % 5
	local st = math.floor(num(raw.diveStart, 1, 1, d.diveCheckpoint))
	d.diveStart = if (st - 1) % 5 == 0 then st else 1
	d.diveDaily = raw.diveDaily == true
	local dr = map(raw.dailyRift)
	d.dailyRift = { day = math.floor(num(dr.day, -1, -1)), best = math.floor(num(dr.best, 0, 0, 1000)), paid = math.floor(num(dr.paid, 0, 0, 10)) }
	local Dive = require(Shared.Config.Dive)
	d.depthPaid = math.floor(num(raw.depthPaid, 0, 0, #Dive.DEPTH_REWARDS))
	for _, u in Dive.UPGRADES do
		local lvl = math.floor(num(map(raw.diveUpg)[u.id], 0, 0, #u.costs))
		if lvl > 0 then
			d.diveUpg[u.id] = lvl
		end
	end
	return d
end

return Schema
