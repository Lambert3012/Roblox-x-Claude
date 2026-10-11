--!strict
-- Creature and egg definitions. Bonuses are percentages that add up per category:
--   Mining (damage), Sell (sell value), Capacity (backpack), Speed (walk speed), Rift (delivery coins).

local Creatures = {}

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"

Creatures.RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" } :: { Rarity }
Creatures.RARITY_COLOR = {
	Common = Color3.fromRGB(196, 204, 214),
	Uncommon = Color3.fromRGB(110, 222, 120),
	Rare = Color3.fromRGB(80, 170, 255),
	Epic = Color3.fromRGB(190, 110, 255),
	Legendary = Color3.fromRGB(255, 190, 60),
	Mythic = Color3.fromRGB(255, 90, 150),
} :: { [string]: Color3 }
Creatures.RARITY_RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 } :: { [string]: number }

Creatures.BONUS_TYPES = { "Mining", "Sell", "Capacity", "Speed", "Rift" }
Creatures.BONUS_LABEL = {
	Mining = "Mining",
	Sell = "Sell value",
	Capacity = "Backpack",
	Speed = "Walk speed",
	Rift = "Delivery coins",
}
-- Speed bonuses are capped so movement never becomes absurd.
Creatures.SPEED_BONUS_CAP = 40

export type CreatureDef = {
	id: string,
	name: string,
	rarity: Rarity,
	bonuses: { [string]: number },
	blurb: string,
	exclusive: string?, -- not in any egg; text says how to get it
}

local list: { CreatureDef } = {
	{ id = "Pebblit", name = "Pebblit", rarity = "Common", bonuses = { Mining = 10 }, blurb = "A round pebble with a crystal sprout." },
	{ id = "Mossling", name = "Mossling", rarity = "Common", bonuses = { Sell = 10 }, blurb = "A tiny moss golem that haggles hard." },
	{ id = "Lumipup", name = "Lumipup", rarity = "Uncommon", bonuses = { Mining = 20 }, blurb = "A glowing pup that sniffs out crystal seams." },
	{ id = "Voltkit", name = "Voltkit", rarity = "Rare", bonuses = { Mining = 30, Speed = 8 }, blurb = "A cat crackling with energy lines." },
	{ id = "Prismantis", name = "Prismantis", rarity = "Epic", bonuses = { Sell = 60 }, blurb = "A crystal mantis that polishes every shard." },
	{ id = "Magmoth", name = "Magmoth", rarity = "Legendary", bonuses = { Mining = 150 }, blurb = "A floating moth of living magma." },
	{ id = "Riftwhale", name = "Riftwhale", rarity = "Mythic", bonuses = { Mining = 200, Sell = 200, Capacity = 50 }, blurb = "A tiny star-whale that swims through rifts." },

	{ id = "Shardling", name = "Shardling", rarity = "Common", bonuses = { Mining = 45 }, blurb = "A walking geode with sharp opinions." },
	{ id = "Geodillo", name = "Geodillo", rarity = "Uncommon", bonuses = { Capacity = 40, Sell = 20 }, blurb = "Rolls up and stores crystals in its shell." },
	{ id = "Frostkit", name = "Frostkit", rarity = "Rare", bonuses = { Sell = 90 }, blurb = "An ice fox whose shards sell for more." },
	{ id = "Aurorix", name = "Aurorix", rarity = "Legendary", bonuses = { Mining = 350, Sell = 100 }, blurb = "A serpent made of northern lights." },

	{ id = "Wispling", name = "Wispling", rarity = "Uncommon", bonuses = { Mining = 150 }, blurb = "A void wisp with a hungry glow." },
	{ id = "Nullhound", name = "Nullhound", rarity = "Rare", bonuses = { Sell = 250, Rift = 25 }, blurb = "A shadow hound that hunts rift cargo." },
	{ id = "Eclipsar", name = "Eclipsar", rarity = "Epic", bonuses = { Mining = 400, Capacity = 60 }, blurb = "A floating eye ringed by an eclipse." },
	{ id = "Voidfang", name = "Voidfang", rarity = "Legendary", bonuses = { Mining = 900, Sell = 500, Speed = 15 }, blurb = "A mythic shadow beast with violet fangs." },
	{ id = "Starweaver", name = "Starweaver", rarity = "Mythic", bonuses = { Mining = 1500, Sell = 1500, Capacity = 120, Rift = 100 }, blurb = "Spins new stars out of rift silk." },
	-- exclusives: never in eggs, earned by playing (Solcub) and coming back (Riftdrake)
	{ id = "Solcub", name = "Solcub", rarity = "Legendary", bonuses = { Mining = 90, Sell = 60, Speed = 10 }, blurb = "A sun cub whose mane never stops burning.", exclusive = "Play 30 minutes" },
	{ id = "Riftdrake", name = "Riftdrake", rarity = "Mythic", bonuses = { Mining = 180, Sell = 140, Capacity = 40, Speed = 12 }, blurb = "A baby dragon born in a rift storm.", exclusive = "Daily reward - day 2" },
}

Creatures.List = list
Creatures.ById = {} :: { [string]: CreatureDef }
for i, def in list do
	Creatures.ById[def.id] = def
end
Creatures.ORDER = {} :: { [string]: number }
for i, def in list do
	Creatures.ORDER[def.id] = i
end

-- Eggs. chances are percent and must add up to exactly 100 (checked by tests).
export type EggDef = {
	id: string,
	name: string,
	price: number?, -- nil = cannot be bought (starter / rift cargo)
	zone: string?,
	chances: { { id: string, chance: number } },
	color: Color3,
	accent: Color3,
}

Creatures.Eggs = {
	Starter = {
		id = "Starter",
		name = "Starter Egg",
		chances = { { id = "Pebblit", chance = 100 } },
		color = Color3.fromRGB(255, 236, 190),
		accent = Color3.fromRGB(120, 210, 120),
	},
	Meadow = {
		id = "Meadow",
		name = "Meadow Egg",
		price = 250,
		zone = "Meadow",
		chances = {
			{ id = "Pebblit", chance = 32 },
			{ id = "Mossling", chance = 23 },
			{ id = "Lumipup", chance = 27 },
			{ id = "Voltkit", chance = 12 },
			{ id = "Prismantis", chance = 4.5 },
			{ id = "Magmoth", chance = 1.4 },
			{ id = "Riftwhale", chance = 0.1 },
		},
		color = Color3.fromRGB(150, 225, 110),
		accent = Color3.fromRGB(255, 240, 140),
	},
	Crystal = {
		id = "Crystal",
		name = "Crystal Egg",
		price = 2500,
		zone = "Caverns",
		chances = {
			{ id = "Shardling", chance = 40 },
			{ id = "Geodillo", chance = 30 },
			{ id = "Frostkit", chance = 20 },
			{ id = "Prismantis", chance = 7 },
			{ id = "Aurorix", chance = 2.7 },
			{ id = "Riftwhale", chance = 0.3 },
		},
		color = Color3.fromRGB(110, 190, 255),
		accent = Color3.fromRGB(210, 150, 255),
	},
	Void = {
		id = "Void",
		name = "Void Egg",
		price = 25000,
		zone = "Void",
		chances = {
			{ id = "Wispling", chance = 45 },
			{ id = "Nullhound", chance = 35 },
			{ id = "Eclipsar", chance = 15 },
			{ id = "Voidfang", chance = 4.5 },
			{ id = "Starweaver", chance = 0.5 },
		},
		color = Color3.fromRGB(70, 40, 120),
		accent = Color3.fromRGB(200, 90, 255),
	},
	Rift = {
		id = "Rift",
		name = "Rift Egg",
		chances = {
			{ id = "Voltkit", chance = 45 },
			{ id = "Frostkit", chance = 30 },
			{ id = "Prismantis", chance = 18 },
			{ id = "Magmoth", chance = 5 },
			{ id = "Aurorix", chance = 1.7 },
			{ id = "Riftwhale", chance = 0.3 },
		},
		color = Color3.fromRGB(255, 120, 200),
		accent = Color3.fromRGB(120, 240, 255),
	},
	RareRift = {
		id = "RareRift",
		name = "Rare Rift Egg",
		chances = {
			{ id = "Prismantis", chance = 50 },
			{ id = "Magmoth", chance = 30 },
			{ id = "Aurorix", chance = 15 },
			{ id = "Voidfang", chance = 4 },
			{ id = "Riftwhale", chance = 1 },
		},
		color = Color3.fromRGB(255, 200, 70),
		accent = Color3.fromRGB(255, 90, 150),
	},
} :: { [string]: EggDef }

Creatures.SHOP_EGGS = { "Meadow", "Crystal", "Void" }

-- Index sets: discover every member for a permanent bonus (added to the creature bonuses, so it also
-- boosts dive hauls). Owning a shiny of every member doubles the set's bonus.
export type SetDef = { id: string, name: string, members: { string }, bonuses: { [string]: number }, color: Color3 }
Creatures.SETS = {
	{ id = "Meadow", name = "Meadow Friends", members = { "Pebblit", "Mossling", "Lumipup", "Voltkit" }, bonuses = { Sell = 25 }, color = Color3.fromRGB(120, 210, 110) },
	{ id = "Crystal", name = "Crystal Kin", members = { "Shardling", "Geodillo", "Frostkit", "Prismantis" }, bonuses = { Mining = 60, Sell = 40 }, color = Color3.fromRGB(90, 170, 255) },
	{ id = "Void", name = "Void Hunters", members = { "Wispling", "Nullhound", "Eclipsar", "Voidfang" }, bonuses = { Mining = 200, Sell = 200 }, color = Color3.fromRGB(170, 90, 255) },
	{ id = "Legends", name = "Rift Legends", members = { "Magmoth", "Aurorix", "Riftwhale", "Starweaver" }, bonuses = { Mining = 400, Sell = 400, Capacity = 50 }, color = Color3.fromRGB(255, 120, 200) },
	{ id = "Exclusive", name = "Exclusives", members = { "Solcub", "Riftdrake" }, bonuses = { Sell = 60, Speed = 8 }, color = Color3.fromRGB(255, 190, 60) },
} :: { SetDef }
Creatures.SetById = {} :: { [string]: SetDef }
for _, set in Creatures.SETS do
	Creatures.SetById[set.id] = set
end

-- Sell value when releasing a creature (coins).
Creatures.RELEASE_VALUE = { Common = 20, Uncommon = 60, Rare = 250, Epic = 1200, Legendary = 8000, Mythic = 60000 }

-- A single power number used for "equip best" sorting.
function Creatures.power(id: string, golden: boolean?): number
	local def = Creatures.ById[id]
	if not def then
		return 0
	end
	local b = def.bonuses
	local p = (b.Mining or 0) + (b.Sell or 0) + (b.Capacity or 0) * 0.8 + (b.Speed or 0) * 2 + (b.Rift or 0) * 0.5
	return golden and p * 2.5 or p
end

return Creatures
