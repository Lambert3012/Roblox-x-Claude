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
} :: { [string]: MobDef }
Dive.MOB_AGGRO = 42 -- studs; monsters notice divers closer than this
function Dive.mobCounts(floor: number): { [string]: number }
	if Dive.isBossFloor(floor) then
		return {}
	end
	return {
		Mite = math.min(2 + floor // 2, 6),
		Hound = floor >= 4 and math.min((floor - 2) // 2, 3) or 0,
		Spitter = floor >= 3 and math.min(1 + (floor - 3) // 3, 3) or 0,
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

-- depth bands change the cave's look
export type Band = { name: string, zone: string, rock: Enum.Material, floor: Enum.Material, light: Color3, fog: Color3 }
Dive.BANDS = {
	{ name = "Glimmer Caves", zone = "Caverns", rock = Enum.Material.Slate, floor = Enum.Material.Rock, light = Color3.fromRGB(120, 200, 255), fog = Color3.fromRGB(30, 50, 90) },
	{ name = "Amethyst Depths", zone = "Void", rock = Enum.Material.Basalt, floor = Enum.Material.Slate, light = Color3.fromRGB(200, 140, 255), fog = Color3.fromRGB(40, 30, 64) },
	{ name = "Ember Core", zone = "Ember", rock = Enum.Material.Basalt, floor = Enum.Material.CrackedLava, light = Color3.fromRGB(255, 140, 70), fog = Color3.fromRGB(80, 30, 20) },
} :: { Band }
function Dive.band(floor: number): Band
	return Dive.BANDS[math.clamp((floor - 1) // 3 + 1, 1, #Dive.BANDS)]
end

return Dive
