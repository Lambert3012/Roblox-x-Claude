--!strict
-- Central economy numbers. Every price, value and curve in the game is read from here.

local Economy = {}

Economy.START_COINS = 250
Economy.MAX_COINS = 1e15 -- hard cap, keeps math far away from float precision issues
Economy.PET_INVENTORY_CAP = 60
Economy.MAX_STORED_EGGS = 20

-- Crystal node kinds. hp = hits at damage 1, units = backpack units per node, value = coins per unit.
Economy.Crystals = {
	Meadow = { zone = "Meadow", hp = 4, units = 3, value = 4, respawn = 7, xp = 2 },
	MeadowBig = { zone = "Meadow", hp = 10, units = 8, value = 4, respawn = 12, xp = 4 },
	Cavern = { zone = "Caverns", hp = 22, units = 5, value = 22, respawn = 9, xp = 6 },
	CavernBig = { zone = "Caverns", hp = 55, units = 12, value = 22, respawn = 14, xp = 12 },
	Void = { zone = "Void", hp = 90, units = 8, value = 120, respawn = 10, xp = 14 },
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
			return 16 + l * 1.25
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

return Economy
