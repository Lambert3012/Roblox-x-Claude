--!strict
-- Rift Dive: push-your-luck runs into collapsing crystal caves under the Crystal Mines.
-- Everything you mine in a dive is only yours once you EXTRACT. Run out of time or get crushed and
-- the whole haul is gone. Every floor deeper pays more and hurts more.

local Dive = {}

Dive.MAX_PARTY = 4
Dive.LOBBY_RADIUS = 9 -- studs around the gate pad that count as "in the lobby"
Dive.LOBBY_COUNTDOWN = 6 -- seconds the pad counts down once someone stands on it
Dive.SLOTS = 6 -- dives that can run at the same time (each gets its own cave far away)

-- time per floor; deeper floors give a little more because the caves get bigger
function Dive.floorTime(floor: number): number
	return 60 + math.min(floor, 10) * 3 + (Dive.isBossFloor(floor) and Dive.BOSS_EXTRA_TIME or 0)
end

-- crystals per floor
function Dive.crystalCount(floor: number, party: number): number
	return math.min(9 + floor + party * 2, 22)
end

-- seconds a crystal takes for the party's combined base dps (before combos/crits)
function Dive.breakSeconds(floor: number, big: boolean): number
	return (1.6 + (floor - 1) * 0.22) * (big and 3 or 1)
end

-- coins a crystal is worth (before the player's zone scale and sell bonus)
function Dive.crystalValue(floor: number, big: boolean): number
	return math.floor(28 * 1.45 ^ (floor - 1) * (big and 3.5 or 1))
end

-- bonus on the whole haul when you extract, per floor you cleared
Dive.DEPTH_BONUS = 0.12

-- egg finds (added to the haul, lost like everything else)
function Dive.eggDrop(floor: number): (string?, number)
	if floor >= 6 then
		return "RareRift", 0.035
	elseif floor >= 3 then
		return "Rift", 0.04
	end
	return nil, 0
end

-- Falling rocks: a red ring warns, then the rock lands. Deeper = more often + more rings at once.
Dive.ROCK_WARN = 1.25 -- seconds between the warning ring and the impact
Dive.ROCK_RADIUS = 7
function Dive.rockDamage(floor: number): number
	return math.min(18 + floor * 5, 60)
end
-- share of rock waves that aim at a diver (leading their movement) instead of a random spot
function Dive.aimChance(floor: number): number
	return math.min(0.3 + floor * 0.05, 0.7)
end
function Dive.rockInterval(floor: number): number
	return math.max(0.9, 3.2 - floor * 0.22)
end
function Dive.rocksPerWave(floor: number): number
	return 1 + floor // 3
end
-- the last seconds of a floor: the cave really comes down
Dive.COLLAPSE_WARNING = 15

-- Rift monsters: corrupted creatures built from the creature kit. hp = seconds of the party's base dps.
export type MobDef = { body: string, height: number, speed: number, hp: number, kind: string, from: number, reach: number? }
Dive.MOBS = {
	Mite = { body = "Shardling", height = 4.2, speed = 17, hp = 1.4, kind = "melee", from = 1, reach = 4.5 },
	Hound = { body = "Nullhound", height = 4.4, speed = 23, hp = 2.6, kind = "melee", from = 4, reach = 5.5 },
	Spitter = { body = "Eclipsar", height = 4.2, speed = 0, hp = 2, kind = "ranged", from = 3 },
	-- floats at you and blows up: kill it before the fuse runs out, or get out of the ring
	Bomber = { body = "Wispling", height = 3.6, speed = 19, hp = 0.9, kind = "bomber", from = 8 },
} :: { [string]: MobDef }
Dive.BOMB_RANGE = 7 -- arms when a diver is this close
Dive.BOMB_FUSE = 1.1
Dive.BOMB_RADIUS = 7.5
Dive.MOB_AGGRO = 42 -- studs; monsters notice divers closer than this
function Dive.mobCounts(floor: number, mul: number?): { [string]: number }
	if Dive.isBossFloor(floor) then
		return {}
	end
	local m = mul or 1
	return {
		Mite = math.floor(math.min(2 + floor // 2, 6) * m + 0.5),
		Hound = floor >= 4 and math.floor(math.min((floor - 2) // 2, 3) * m + 0.5) or 0,
		Spitter = floor >= 3 and math.floor(math.min(1 + (floor - 3) // 3, 3) * m + 0.5) or 0,
		Bomber = floor >= 8 and math.floor(math.min(1 + (floor - 8) // 3, 3) * m + 0.5) or 0,
	}
end
function Dive.mobDamage(floor: number): number
	return math.min(8 + floor * 2, 40)
end
Dive.SPIT_WARN = 1.1
Dive.SPIT_RADIUS = 4.5
Dive.SPIT_INTERVAL = 3.2

-- Bosses guard every 5th floor: DEEPER stays sealed until the boss falls (EXTRACT is always open).
function Dive.isBossFloor(floor: number): boolean
	return floor % 5 == 0
end
export type BossDef = { name: string, body: string, height: number }
Dive.BOSSES = {
	{ name = "Corrupted Voidfang", body = "Voidfang", height = 13 },
	{ name = "Corrupted Aurorix", body = "Aurorix", height = 15 },
	{ name = "Corrupted Starweaver", body = "Starweaver", height = 14 },
} :: { BossDef }
function Dive.boss(floor: number): BossDef
	return Dive.BOSSES[((floor // 5) - 1) % #Dive.BOSSES + 1]
end
Dive.BOSS_HP = 30 -- seconds of the party's base dps
Dive.BOSS_EXTRA_TIME = 45
Dive.BOSS_SLAM_RADIUS = 15
function Dive.bossDamage(floor: number): number
	return math.min(26 + floor * 2, 70)
end

-- Life Blooms: glowing healing flowers. Only taken when you are hurt; regrow in boss arenas.
Dive.HEAL_FRACTION = 0.4 -- of max health
Dive.HEAL_RANGE = 4.5
Dive.HEAL_REGROW = 22 -- seconds (boss floors only)
function Dive.healCount(floor: number): number
	return if Dive.isBossFloor(floor) then 4 else math.min(2 + floor // 4, 4)
end

-- Floor modifiers: from floor 2, non-boss floors may roll one. Every modifier trades risk for reward.
export type Mod = { id: string, name: string, desc: string, luck: number?, mobs: number?, mobValue: number?, rocks: number?, value: number?, time: number?, dark: boolean?, color: Color3 }
Dive.MOD_CHANCE = 0.45
Dive.MODS = {
	{ id = "GoldenVein", name = "Golden Vein", desc = "Lucky crystals everywhere!", luck = 4, color = Color3.fromRGB(255, 200, 60) },
	{ id = "Swarm", name = "Monster Swarm", desc = "More monsters - and they drop more loot", mobs = 1.7, mobValue = 1.6, color = Color3.fromRGB(255, 80, 100) },
	{ id = "Quake", name = "Quake", desc = "Rocks fall nonstop - crystals pay +40%", rocks = 0.5, value = 1.4, color = Color3.fromRGB(230, 150, 90) },
	{ id = "RichSeam", name = "Rich Seam", desc = "Crystals pay +60% - but less time!", value = 1.6, time = 0.75, color = Color3.fromRGB(120, 230, 255) },
	{ id = "Blackout", name = "Blackout", desc = "Pitch dark - crystals pay +35%", value = 1.35, dark = true, color = Color3.fromRGB(170, 140, 255) },
} :: { Mod }
Dive.ModById = {} :: { [string]: Mod }
for _, m in Dive.MODS do
	Dive.ModById[m.id] = m
end

-- Rift Shards: the dive-only currency (bosses, vault chests, deep extractions). Shards found in a
-- dive are part of the haul - extract or lose them. Spent at the Rift Forge on permanent upgrades.
function Dive.bossShards(floor: number): number
	return 3 + (floor // 5) * 2
end
Dive.CHEST_SHARDS = 2
function Dive.extractShards(floor: number): number
	return floor // 2
end

export type Upgrade = { id: string, name: string, text: string, costs: { number }, per: number }
Dive.UPGRADES = {
	{ id = "Armor", name = "Rift Armor", text = "+25 max health in dives", costs = { 2, 5, 9, 15, 24, 38 }, per = 25 },
	{ id = "Stabilizer", name = "Rift Stabilizer", text = "+6 seconds on every floor", costs = { 4, 8, 14, 22, 34 }, per = 6 },
	{ id = "Prospector", name = "Prospector", text = "+10% value from dive crystals and monsters", costs = { 5, 10, 16, 25, 38 }, per = 0.1 },
	{ id = "Bloom", name = "Bloom Affinity", text = "Life Blooms heal +15% more", costs = { 3, 7, 12, 20 }, per = 0.15 },
	{ id = "Insurance", name = "Haul Insurance", text = "Keep 10% of the coins when a dive goes wrong", costs = { 6, 12, 20, 32 }, per = 0.1 },
} :: { Upgrade }
Dive.UpgradeById = {} :: { [string]: Upgrade }
for _, u in Dive.UPGRADES do
	Dive.UpgradeById[u.id] = u
end
-- level of a forge upgrade in a save (0 when never bought)
function Dive.level(data: any, id: string): number
	local u = data and data.diveUpg
	return (u and u[id]) or 0
end
-- total bonus of an upgrade (level x per)
function Dive.bonus(data: any, id: string): number
	return Dive.level(data, id) * Dive.UpgradeById[id].per
end

-- Rift Relics: roguelite picks for ONE run. Vault chests and boss kills offer 3, you keep 1.
export type Relic = { id: string, name: string, desc: string, icon: string, color: Color3 }
Dive.RELICS = {
	{ id = "SharpEdge", name = "Sharp Edge", desc = "+40% pickaxe damage", icon = "gem", color = Color3.fromRGB(120, 200, 255) },
	{ id = "SwiftBoots", name = "Swift Boots", desc = "+25% walk speed", icon = "star", color = Color3.fromRGB(130, 255, 170) },
	{ id = "Vampiric", name = "Vampiric Pick", desc = "Heal 6 HP for every crystal or monster you break", icon = "rebirth", color = Color3.fromRGB(255, 90, 120) },
	{ id = "Greedy", name = "Greedy Gloves", desc = "+25% coins from everything in this dive", icon = "coin", color = Color3.fromRGB(255, 205, 70) },
	{ id = "ThickSkin", name = "Thick Skin", desc = "Take 25% less damage", icon = "rebirth", color = Color3.fromRGB(190, 150, 110) },
	{ id = "EggMagnet", name = "Egg Magnet", desc = "Double egg chance", icon = "egg", color = Color3.fromRGB(255, 150, 220) },
	{ id = "SecondWind", name = "Second Wind", desc = "Survive one deadly hit with 30% health", icon = "star", color = Color3.fromRGB(255, 250, 200) },
} :: { Relic }
Dive.RelicById = {} :: { [string]: Relic }
for _, r in Dive.RELICS do
	Dive.RelicById[r.id] = r
end
Dive.RELIC_PICK_TIME = 15 -- seconds before a random relic is taken for you

-- Co-op: in a party a deadly hit knocks you DOWN instead. Crawl, wait for a teammate to stand next
-- to you for REVIVE_TIME seconds, or bleed out after DOWN_TIME.
Dive.DOWN_TIME = 15
Dive.REVIVE_TIME = 2.5
Dive.REVIVE_RANGE = 7
Dive.REVIVE_HEALTH = 0.4

-- Checkpoints: beating the boss on floor 5k unlocks starting a dive on floor 5k+1.
function Dive.isCheckpoint(floor: number): boolean
	return floor == 1 or (floor > 1 and (floor - 1) % 5 == 0)
end
-- the floor a party starts on: everyone's chosen start, capped by what they unlocked; lowest wins
function Dive.partyStart(datas: { any }): number
	local start = math.huge
	for _, d in datas do
		start = math.min(start, math.min(d.diveStart or 1, d.diveCheckpoint or 1))
	end
	return if start == math.huge then 1 else start
end

-- Daily Rift: one shared run per UTC day. Same caves and floor modifiers for everyone, a blessing relic
-- from the start, always from floor 1. Score = deepest floor you EXTRACT from today; reward tiers pay
-- once per day.
export type DailyTier = { floor: number, shards: number, egg: string? }
Dive.DAILY_TIERS = {
	{ floor = 3, shards = 4 },
	{ floor = 6, shards = 8, egg = "Rift" },
	{ floor = 10, shards = 15, egg = "RareRift" },
} :: { DailyTier }
function Dive.today(): number
	return os.time() // 86400
end
function Dive.dailySeed(day: number): number
	return (day * 7919 + 104729) % 2147483647
end
-- every non-boss floor of the Daily Rift has a modifier, picked by the day's seed
function Dive.dailyMod(day: number, floor: number): Mod?
	if Dive.isBossFloor(floor) then
		return nil
	end
	return Dive.MODS[Random.new(Dive.dailySeed(day) + floor * 31):NextInteger(1, #Dive.MODS)]
end
function Dive.dailyRelic(day: number): string
	return Dive.RELICS[Random.new(Dive.dailySeed(day)):NextInteger(1, #Dive.RELICS)].id
end
-- today's best Daily Rift extraction floor (0 = none yet)
function Dive.dailyBest(data: any, day: number): number
	local r = data and data.dailyRift
	return if r and r.day == day then r.best else 0
end

-- Depth rewards: paid once, the first time you EXTRACT from that floor or deeper. Creatures are
-- always shiny - the deepest divers walk around with the rarest recolors.
export type DepthReward = { floor: number, shards: number, egg: string?, creature: string? }
Dive.DEPTH_REWARDS = {
	{ floor = 3, shards = 3 },
	{ floor = 5, shards = 5, egg = "Rift" },
	{ floor = 8, shards = 8 },
	{ floor = 10, shards = 12, egg = "RareRift" },
	{ floor = 13, shards = 15 },
	{ floor = 15, shards = 20, creature = "Voidfang" },
	{ floor = 20, shards = 30, creature = "Starweaver" },
	{ floor = 25, shards = 50, creature = "Riftwhale" },
} :: { DepthReward }
function Dive.depthRewardText(r: DepthReward): string
	local parts = { `{r.shards} Shards` }
	if r.egg then
		table.insert(parts, if r.egg == "RareRift" then "Rare Rift Egg" else "Rift Egg")
	end
	if r.creature then
		table.insert(parts, `SHINY {r.creature}`)
	end
	return table.concat(parts, " + ")
end

-- Room features
Dive.CHASM_CHANCE = 0.4 -- a trench with narrow bridges across one tunnel (floor 2+)
Dive.FALL_DAMAGE = 0.25 -- of max health when you drop into a chasm
Dive.VAULT_CHANCE = 0.45 -- a side cave sealed by a crystal wall, with a treasure chest (floor 2+)
Dive.VAULT_WALL_HP = 7 -- seconds of the party's base dps
function Dive.chestCoins(floor: number): number
	return Dive.crystalValue(floor, true) * 4
end
Dive.CHEST_EGG_CHANCE = 0.4

-- depth bands change the cave's look
export type Band = { name: string, zone: string, rock: Enum.Material, floor: Enum.Material, pit: Enum.Material, pitGlow: Color3, light: Color3, fog: Color3 }
Dive.BANDS = {
	{ name = "Glimmer Caves", zone = "Caverns", rock = Enum.Material.Slate, floor = Enum.Material.Rock, pit = Enum.Material.Water, pitGlow = Color3.fromRGB(60, 160, 255), light = Color3.fromRGB(120, 200, 255), fog = Color3.fromRGB(30, 50, 90) },
	{ name = "Amethyst Depths", zone = "Void", rock = Enum.Material.Basalt, floor = Enum.Material.Slate, pit = Enum.Material.Glacier, pitGlow = Color3.fromRGB(190, 110, 255), light = Color3.fromRGB(200, 140, 255), fog = Color3.fromRGB(40, 30, 64) },
	{ name = "Ember Core", zone = "Ember", rock = Enum.Material.Basalt, floor = Enum.Material.CrackedLava, pit = Enum.Material.CrackedLava, pitGlow = Color3.fromRGB(255, 90, 30), light = Color3.fromRGB(255, 140, 70), fog = Color3.fromRGB(80, 30, 20) },
	-- past the floor 10 boss: the heart of the rift, prismatic crystal on ice
	{ name = "Rift Heart", zone = "Heart", rock = Enum.Material.Basalt, floor = Enum.Material.Ice, pit = Enum.Material.Glacier, pitGlow = Color3.fromRGB(255, 110, 220), light = Color3.fromRGB(255, 140, 230), fog = Color3.fromRGB(56, 18, 66) },
} :: { Band }
-- floors 1-3, 4-6, 7-10 (ends with the second boss), 11+
Dive.BAND_START = { 1, 4, 7, 11 }
function Dive.band(floor: number): Band
	local i = 1
	for k, start in Dive.BAND_START do
		if floor >= start then
			i = k
		end
	end
	return Dive.BANDS[i]
end

return Dive
