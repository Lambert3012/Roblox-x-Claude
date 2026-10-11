--!strict
-- Creature Powers: every species has one active ability. The first three equipped creatures are your
-- team; their powers sit on Q / E / R (buttons on touch). Damage is measured in seconds of your base
-- pickaxe dps (damage / swing cooldown), scaled by the creature's level, golden and shiny multiplier,
-- so a strong, levelled team really changes how a dive plays.
--
-- shape   who gets hit
--   strike   the nearest target (range)
--   chain    nearest target, then jumps to `jumps` more targets near it
--   burst    everything around you (r)
--   area     a blast at the nearest target (r), lands after `delay`
--   meteors  `count` blasts (r) on different targets around you, staggered
--   cone     everything in front of you within `range`, `angle` degrees wide
--   self     nobody - pure support (heal / shield / buff / dash)
-- effects  secs (damage), stun (s), execute (finish targets below this hp fraction), heal (fraction of
--   max hp), team (heal also nearby divers), shield (fraction of max hp, lasts `dur`), buff (damage
--   multiplier for `dur`), dash (studs, short invulnerability)

local Powers = {}

export type Power = {
	name: string,
	shape: string,
	cd: number,
	desc: string,
	color: Color3,
	range: number?,
	r: number?,
	secs: number?,
	jumps: number?,
	count: number?,
	angle: number?,
	delay: number?,
	stun: number?,
	execute: number?,
	heal: number?,
	team: boolean?,
	shield: number?,
	buff: number?,
	dur: number?,
	dash: number?,
}

Powers.KEYS = { Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R }
Powers.PAD = { Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonB }
Powers.SLOTS = 3
Powers.RANGE = 46 -- default targeting range
Powers.BOSS_STUN = 0.4 -- bosses shrug off most of a stun

Powers.ById = {
	Pebblit = { name = "Rock Toss", shape = "strike", cd = 7, secs = 3, desc = "Hurls a boulder at the nearest target.", color = Color3.fromRGB(214, 190, 150) },
	Mossling = { name = "Moss Mend", shape = "self", cd = 18, heal = 0.3, desc = "Wraps you in moss: heals 30% HP.", color = Color3.fromRGB(120, 220, 100) },
	Lumipup = { name = "Glow Howl", shape = "self", cd = 20, buff = 1.6, dur = 8, desc = "Your hits deal +60% damage for 8s.", color = Color3.fromRGB(150, 240, 255) },
	Voltkit = { name = "Chain Spark", shape = "chain", cd = 10, secs = 2.6, jumps = 4, desc = "Lightning jumps between 5 targets.", color = Color3.fromRGB(255, 236, 90) },
	Prismantis = { name = "Prism Lance", shape = "strike", cd = 11, secs = 7, execute = 0.2, desc = "A piercing beam - finishes targets below 20%.", color = Color3.fromRGB(190, 140, 255) },
	Magmoth = { name = "Magma Rain", shape = "area", cd = 13, secs = 6, r = 13, delay = 0.7, desc = "Molten rain blasts everything around a target.", color = Color3.fromRGB(255, 120, 40) },
	Riftwhale = { name = "Rift Tide", shape = "burst", cd = 16, secs = 8, r = 22, stun = 2.5, desc = "A rift wave crushes and stuns everything near you.", color = Color3.fromRGB(110, 150, 255) },
	Shardling = { name = "Shard Nova", shape = "burst", cd = 9, secs = 2.2, r = 12, desc = "Crystal shards burst out around you.", color = Color3.fromRGB(120, 230, 255) },
	Geodillo = { name = "Shell Guard", shape = "self", cd = 18, shield = 0.5, dur = 7, desc = "A rock shell soaks up 50% HP of damage for 7s.", color = Color3.fromRGB(230, 170, 90) },
	Frostkit = { name = "Frost Nova", shape = "burst", cd = 15, secs = 2.5, r = 16, stun = 3, desc = "Freezes everything around you for 3s.", color = Color3.fromRGB(170, 230, 255) },
	Aurorix = { name = "Aurora Veil", shape = "self", cd = 22, heal = 0.35, team = true, buff = 1.4, dur = 8, desc = "Heals your whole party 35% and boosts damage.", color = Color3.fromRGB(120, 255, 200) },
	Wispling = { name = "Wisp Dash", shape = "self", cd = 5, dash = 34, desc = "Dash forward, untouchable for a moment.", color = Color3.fromRGB(200, 140, 255) },
	Nullhound = { name = "Shadow Hunt", shape = "strike", cd = 12, secs = 9, execute = 0.3, desc = "A brutal bite - finishes targets below 30%.", color = Color3.fromRGB(150, 80, 230) },
	Eclipsar = { name = "Eclipse", shape = "burst", cd = 20, secs = 3, r = 28, stun = 4, desc = "Darkness stuns every monster in a huge radius.", color = Color3.fromRGB(255, 120, 200) },
	Voidfang = { name = "Void Rend", shape = "burst", cd = 14, secs = 14, r = 18, desc = "Tears the void open around you.", color = Color3.fromRGB(170, 70, 255) },
	Starweaver = { name = "Starfall", shape = "meteors", cd = 18, secs = 9, r = 11, count = 6, desc = "Six stars crash down on your enemies.", color = Color3.fromRGB(255, 220, 140) },
	Solcub = { name = "Sunburst", shape = "burst", cd = 14, secs = 5, r = 15, heal = 0.15, desc = "A burst of sunfire that also heals you 15%.", color = Color3.fromRGB(255, 190, 70) },
	Riftdrake = { name = "Drake Breath", shape = "cone", cd = 11, secs = 9, range = 34, angle = 70, desc = "Breathes rift fire over everything in front of you.", color = Color3.fromRGB(255, 90, 140) },
} :: { [string]: Power }

-- Short one-liner for cards: "Q  Rock Toss - 7s"
function Powers.label(id: string): string
	local p = Powers.ById[id]
	return p and `{p.name}  ·  {p.cd}s` or ""
end

return Powers
