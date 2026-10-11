--!strict
-- Central economy numbers. Every price, value and curve in the game is read from here.

local Economy = {}

Economy.START_COINS = 250
Economy.MAX_COINS = 1e15 -- hard cap, keeps math far away from float precision issues
Economy.PET_INVENTORY_CAP = 60
Economy.MAX_STORED_EGGS = 20

-- Crystal node kinds. hp = hits at damage 1, units = backpack units per node, value = coins per unit.
Economy.Crystals = {
	Meadow = { zone = "Meadow", hp = 3, units = 4, value = 4, respawn = 5, xp = 3 },
	MeadowBig = { zone = "Meadow", hp = 8, units = 10, value = 4, respawn = 9, xp = 6 },
	Cavern = { zone = "Caverns", hp = 22, units = 5, value = 22, respawn = 9, xp = 6 },
	CavernBig = { zone = "Caverns", hp = 55, units = 12, value = 22, respawn = 14, xp = 12 },
	Void = { zone = "Void", hp = 90, units = 8, value = 120, respawn = 10, xp = 14 },
	Titan = { zone = "Meadow", hp = 260, units = 0, value = 0, respawn = 1e9, xp = 80 },
	VoidBig = { zone = "Void", hp = 220, units = 20, value = 120, respawn = 16, xp = 30 },
}

Economy.Zones = {
	{ id = "Meadow", name = "Meadow Isles", cost = 0, level = 1 },
	{ id = "Caverns", name = "Crystal Caverns", cost = 6000, level = 5 },
	{ id = "Void", name = "Void Summit", cost = 90000, level = 12 },
}

-- Upgrades: cost(level) = base * growth^level for level < max. effect(level) is the value at that level.
export type UpgradeDef = {
	id: string,
	name: string,
	category: string,
	base: number,
	growth: number,
	max: number,
	effect: (level: number) -> number,
	format: (value: number) -> string,
}

local function pct(v: number): string
	return `{math.floor(v * 100 + 0.5)}%`
end

Economy.Upgrades = {
	{
		id = "Power",
		name = "Pick Power",
		category = "Mining",
		base = 60,
		growth = 1.62,
		max = 30,
		effect = function(l: number): number
			return 1 + l * 0.6 + (l * l) * 0.05
		end,
		format = function(v: number): string
			return `{math.floor(v * 10 + 0.5) / 10} dmg`
		end,
	},
	{
		id = "Speed",
		name = "Swing Speed",
		category = "Mining",
		base = 120,
		growth = 1.9,
		max = 10,
		effect = function(l: number): number
			return 0.42 * 0.92 ^ l
		end,
		format = function(v: number): string
			return `{math.floor(1 / v * 10 + 0.5) / 10} hits/s`
		end,
	},
	{
		id = "Yield",
		name = "Crystal Yield",
		category = "Mining",
		base = 400,
		growth = 2.1,
		max = 10,
		effect = function(l: number): number
			return 1 + l * 0.1
		end,
		format = function(v: number): string
			return `x{v} units`
		end,
	},
	{
		id = "Backpack",
		name = "Backpack",
		category = "Backpack",
		base = 150,
		growth = 2.15,
		max = 14,
		effect = function(l: number): number
			local caps = { 50, 100, 200, 350, 550, 800, 1150, 1600, 2200, 3000, 4100, 5600, 7600, 10000, 14000 }
			return caps[l + 1]
		end,
		format = function(v: number): string
			return `{v} crystals`
		end,
	},
	{
		id = "Boots",
		name = "Rift Boots",
		category = "Movement",
		base = 300,
		growth = 2.3,
		max = 8,
		effect = function(l: number): number
			return 30 + l * 2
		end,
		format = function(v: number): string
			return `{v} speed`
		end,
	},
	{
		id = "PetSlots",
		name = "Creature Slots",
		category = "Creatures",
		base = 3000,
		growth = 6.5,
		max = 3,
		effect = function(l: number): number
			return 3 + l
		end,
		format = function(v: number): string
			return `{v} equipped`
		end,
	},
	{
		id = "Displays",
		name = "Display Stands",
		category = "Island",
		base = 1500,
		growth = 3,
		max = 3,
		effect = function(l: number): number
			return 3 + l
		end,
		format = function(v: number): string
			return `{v} stands`
		end,
	},
} :: { UpgradeDef }

Economy.UpgradeById = {} :: { [string]: UpgradeDef }
for _, u in Economy.Upgrades do
	Economy.UpgradeById[u.id] = u
end

function Economy.upgradeCost(id: string, level: number): number?
	local def = Economy.UpgradeById[id]
	if not def or level >= def.max then
		return nil
	end
	return math.floor(def.base * def.growth ^ level)
end

-- Pickaxes: bought once, equipped one at a time. dmg multiplies mining damage, crit adds crit chance.
export type Pickaxe = { id: string, name: string, cost: number, dmg: number, crit: number, head: Color3, glow: Color3 }
Economy.Pickaxes = {
	{ id = "Rift", name = "Rift Pick", cost = 0, dmg = 1, crit = 0, head = Color3.fromRGB(120, 235, 255), glow = Color3.fromRGB(255, 120, 220) },
	{ id = "Copper", name = "Copper Pick", cost = 1500, dmg = 1.6, crit = 0.02, head = Color3.fromRGB(230, 140, 80), glow = Color3.fromRGB(255, 200, 120) },
	{ id = "Crystal", name = "Crystal Pick", cost = 15000, dmg = 2.6, crit = 0.05, head = Color3.fromRGB(150, 120, 255), glow = Color3.fromRGB(120, 240, 255) },
	{ id = "Magma", name = "Magma Pick", cost = 120000, dmg = 4.5, crit = 0.07, head = Color3.fromRGB(255, 110, 40), glow = Color3.fromRGB(255, 220, 80) },
	{ id = "Void", name = "Void Pick", cost = 900000, dmg = 8, crit = 0.1, head = Color3.fromRGB(120, 40, 200), glow = Color3.fromRGB(230, 110, 255) },
	{ id = "Rainbow", name = "Rainbow Pick", cost = 6000000, dmg = 15, crit = 0.15, head = Color3.fromRGB(255, 255, 255), glow = Color3.fromRGB(255, 160, 230) },
} :: { Pickaxe }
Economy.PickaxeById = {} :: { [string]: Pickaxe }
for _, p in Economy.Pickaxes do
	Economy.PickaxeById[p.id] = p
end
Economy.FUSE_COUNT = 5
Economy.GOLDEN_MULT = 2.5
-- Shiny: a rare recolor rolled on every hatch (percent). Rift eggs (dives, rift cargo) roll it far more
-- often - one more reason to dive. Shinies are stronger, sell for more and can't be fused.
Economy.Shiny = {
	CHANCE = 2,
	RIFT_CHANCE = 7,
	MULT = 1.5,
	RELEASE_MULT = 3,
}

-- Creature levels: equipped creatures earn XP from every crystal you break (more in later zones) and
-- from expeditions. Each level adds PER_LEVEL to all of the creature's bonuses (Lv 25 = +96%).
Economy.PetLevel = {
	MAX = 25,
	PER_LEVEL = 0.04,
	BREAK_XP = { Meadow = 1, Caverns = 3, Void = 8 }, -- per crystal break, x3 on lucky crystals
	EXPEDITION_XP = { 25, 110, 300 }, -- per creature, by expedition duration
}

-- XP needed to go from `level` to `level + 1`.
function Economy.petXpNeed(level: number): number
	return math.floor(10 * level ^ 1.5)
end

-- Island buildings. Each level has a cost and a concrete effect described in text.
Economy.Buildings = {
	Incubator = {
		name = "Incubator",
		levels = {
			{ cost = 0, text = "Hatch stored eggs on your island" },
			{ cost = 4000, text = "Quick Hatch: 2x faster hatch animation" },
			{ cost = 30000, text = "Triple Hatch: open 3 eggs at once" },
		},
	},
	Extractor = {
		name = "Crystal Extractor",
		levels = {
			{ cost = 1200, text = "Produces 6 coins/min while you play (stores 30 min)" },
			{ cost = 9000, text = "Produces 45 coins/min (stores 30 min)" },
			{ cost = 60000, text = "Produces 300 coins/min (stores 30 min)" },
		},
		rates = { 6, 45, 300 },
	},
	Beacon = {
		name = "Rift Beacon",
		levels = {
			{ cost = 800, text = "Shows the next Rift Delivery timer and a guide beam" },
			{ cost = 15000, text = "+50% coins from every delivery you complete" },
		},
	},
}
Economy.EXTRACTOR_STORE_MINUTES = 30

-- Player level: xp needed to go from level L to L+1.
function Economy.xpForLevel(level: number): number
	return math.floor(40 * level ^ 1.55)
end

function Economy.levelReward(level: number): number
	return math.floor(50 * level ^ 1.7)
end

-- Rebirth: unlocked from level 15. Points = floor(sqrt(lifetime coins this run / 50k)).
Economy.REBIRTH_LEVEL = 15
function Economy.rebirthPoints(runCoins: number): number
	return math.max(0, math.floor(math.sqrt(runCoins / 50000)))
end

Economy.RebirthPerks = {
	{ id = "Haul", name = "Rift Haul", text = "+10% sell value per rank", max = 20, cost = 1 },
	{ id = "Satchel", name = "Deep Satchel", text = "+15% backpack capacity per rank", max = 10, cost = 1 },
	{ id = "Fortune", name = "Fortune", text = "+5% mining damage per rank", max = 20, cost = 1 },
	{ id = "Aura", name = "Rift Aura", text = "Cosmetic glow around you (rank 1)", max = 1, cost = 3 },
}

-- Heist
Economy.Heist = {
	FIRST_DELAY = 45,
	INTERVAL = 150,
	EVENT_DURATION = 120,
	CARRY_SPEED_FACTOR = 0.72,
	PROTECT_SECONDS = 3,
	TACKLE_RANGE = 9,
	TACKLE_COOLDOWN = 4,
	PICKUP_RANGE = 10,
	DROPPED_TIMEOUT = 30,
	REGRAB_LOCK = 3,
	COIN_REWARD = 400, -- scaled by the carrier's best zone
	RARE_CHANCE = 0.25,
}

-- Mine expeditions: idle creatures dig in one of three shafts at the Crystal Mines
Economy.Expedition = {
	SHAFTS = {
		{ name = "Shallow Shaft", level = 1 },
		{ name = "Deep Shaft", level = 5 },
		{ name = "Abyss Shaft", level = 10 },
	},
	DURATIONS = { 60, 300, 900 },
	MULT = { 1, 5, 15 }, -- same coins per minute for every duration; longer runs win on egg chance + offline time
	EGG_CHANCE = { 0.05, 0.25, 0.7 },
	MAX_PETS = 3,
	RANGE = 22,
}

-- coins for an expedition (before the +-15% random roll); zone = best unlocked zone index.
-- Tuned to roughly 25-40% of active mining income per minute; zone factor follows crystal values (4 / 22 / 120).
function Economy.expeditionCoins(power: number, dur: number, zone: number): number
	return math.floor((25 + power) * Economy.Expedition.MULT[dur] * ({ 1, 5, 25 })[zone])
end

-- Daily login streak: 7 days, missing a UTC day starts over at day 1. Coins scale with the best zone;
-- egg = "zone" gives the egg of your best zone, otherwise the named egg.
Economy.Daily = {
	{ coins = 250 },
	{ pet = "Riftdrake" }, -- the big reason to come back tomorrow
	{ egg = "zone", eggs = 1 },
	{ coins = 1200 },
	{ egg = "zone", eggs = 2 },
	{ coins = 3000 },
	{ coins = 5000, egg = "Rift", eggs = 1 },
}
Economy.DAILY_ZONE_EGG = { "Meadow", "Crystal", "Void" }
Economy.DAILY_PET_FALLBACK = 1500 -- coins (x zone factor) if the creature inventory is full

-- Playtime gift: an exclusive creature after this many seconds of total playtime
Economy.PLAYTIME_GIFT = { id = "Solcub", seconds = 30 * 60 }

function Economy.dailyCoins(day: number, zone: number): number
	return (Economy.Daily[day].coins or 0) * ({ 1, 5, 25 })[zone]
end

return Economy
