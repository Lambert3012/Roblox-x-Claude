--!strict
-- Quest line. Missions unlock one after another; each pays out exactly once.
-- `stat` names a lifetime counter in data.stats, or a derived value (see Stats.missionValue).

export type Mission = { id: string, text: string, stat: string, target: number, coins: number, xp: number }

local Missions: { Mission } = {
	{ id = "m1", text = "Mine 5 crystals", stat = "mined", target = 5, coins = 50, xp = 20 },
	{ id = "m2", text = "Sell your crystals at a Sell Portal", stat = "sells", target = 1, coins = 50, xp = 20 },
	{ id = "m3", text = "Hatch your Starter Egg", stat = "eggsOpened", target = 1, coins = 75, xp = 25 },
	{ id = "m4", text = "Equip a creature", stat = "equipped", target = 1, coins = 75, xp = 25 },
	{ id = "md1", text = "Rift Dive: extract with your haul", stat = "dives", target = 1, coins = 200, xp = 60 },
	{ id = "m5", text = "Buy an upgrade", stat = "upgrades", target = 1, coins = 100, xp = 30 },
	{ id = "m6", text = "Earn 500 coins from selling", stat = "coinsSold", target = 500, coins = 150, xp = 40 },
	{ id = "m7", text = "Hatch 3 eggs", stat = "eggsOpened", target = 3, coins = 250, xp = 60 },
	{ id = "md2", text = "Rift Dive: extract from Floor 3", stat = "diveBest", target = 3, coins = 600, xp = 120 },
	{ id = "mf1", text = "Buy an upgrade at the Rift Forge", stat = "forgeBuys", target = 1, coins = 800, xp = 150 },
	{ id = "mdr1", text = "Extract from a DAILY RIFT dive", stat = "dailyRifts", target = 1, coins = 1000, xp = 200 },
	{ id = "m8", text = "Deliver a Rift Egg to your island", stat = "deliveries", target = 1, coins = 400, xp = 90 },
	{ id = "m9", text = "Build a Crystal Extractor", stat = "extractor", target = 1, coins = 300, xp = 60 },
	{ id = "m10", text = "Discover 5 different creatures", stat = "discovered", target = 5, coins = 800, xp = 150 },
	{ id = "mx1", text = "Send creatures on a mine expedition", stat = "expeditions", target = 1, coins = 600, xp = 120 },
	{ id = "m11", text = "Unlock the Crystal Caverns", stat = "zones", target = 2, coins = 1500, xp = 250 },
	{ id = "md3", text = "Rift Dive: extract from Floor 6", stat = "diveBest", target = 6, coins = 5000, xp = 600 },
	{ id = "mp1", text = "Level a creature up to Lv 5", stat = "petLevel", target = 5, coins = 2000, xp = 300 },
	{ id = "m12", text = "Mine 500 crystals", stat = "mined", target = 500, coins = 3000, xp = 400 },
	{ id = "m13", text = "Hatch a Crystal Egg", stat = "crystalEggs", target = 1, coins = 2500, xp = 400 },
	{ id = "m14", text = "Deliver 5 Rift Eggs", stat = "deliveries", target = 5, coins = 8000, xp = 900 },
	{ id = "ms1", text = "Hatch a SHINY creature", stat = "shinies", target = 1, coins = 10000, xp = 1000 },
	{ id = "m15", text = "Discover 10 different creatures", stat = "discovered", target = 10, coins = 15000, xp = 1500 },
	{ id = "m16", text = "Unlock the Void Summit", stat = "zones", target = 3, coins = 30000, xp = 2500 },
	{ id = "md4", text = "Rift Dive: extract from Floor 10", stat = "diveBest", target = 10, coins = 60000, xp = 4000 },
	{ id = "mp2", text = "Level a creature up to Lv 15", stat = "petLevel", target = 15, coins = 40000, xp = 2500 },
	{ id = "m17", text = "Reach level 15", stat = "level", target = 15, coins = 50000, xp = 0 },
	{ id = "m18", text = "Rebirth once", stat = "rebirths", target = 1, coins = 25000, xp = 3000 },
	{ id = "m19", text = "Discover every creature", stat = "discovered", target = 18, coins = 500000, xp = 20000 },
}

return Missions
