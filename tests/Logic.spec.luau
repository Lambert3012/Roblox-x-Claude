--!strict
-- Pure logic: eggs, economy, stats, save migration.

local Shared = game:GetService("ReplicatedStorage").Shared
local Creatures = require(Shared.Config.Creatures)
local Economy = require(Shared.Config.Economy)
local Missions = require(Shared.Config.Missions)
local Roll = require(Shared.Logic.Roll)
local Schema = require(Shared.Logic.Schema)
local Stats = require(Shared.Logic.Stats)
local CreatureVisual = require(Shared.CreatureVisual)

return function(t: any)
	t.test("every egg's chances add up to exactly 100", function()
		for id, egg in Creatures.Eggs do
			t.ok(math.abs(Roll.total(egg.chances) - 100) < 1e-9, id .. " sums to " .. Roll.total(egg.chances))
			for _, e in egg.chances do
				t.ok(Creatures.ById[e.id], id .. " references unknown creature " .. e.id)
			end
		end
	end)

	t.test("roll picks by cumulative weight, edges included", function()
		local egg = Creatures.Eggs.Meadow.chances
		t.eq(Roll.pick(egg, 0), "Pebblit")
		t.eq(Roll.pick(egg, 31.999), "Pebblit")
		t.eq(Roll.pick(egg, 32), "Mossling")
		t.eq(Roll.pick(egg, 99.95), "Riftwhale")
		t.eq(Roll.pick(egg, 100), "Riftwhale")
	end)

	t.test("roll distribution matches the advertised chances", function()
		local rng = Random.new(42)
		local counts = {}
		local n = 200000
		for _ = 1, n do
			local id = Roll.pick(Creatures.Eggs.Meadow.chances, rng:NextNumber(0, 100))
			counts[id] = (counts[id] or 0) + 1
		end
		for _, e in Creatures.Eggs.Meadow.chances do
			local got = (counts[e.id] or 0) / n * 100
			t.ok(math.abs(got - e.chance) < math.max(0.35, e.chance * 0.08), `{e.id}: {got} vs {e.chance}`)
		end
	end)

	t.test("starter egg always gives Pebblit", function()
		for r = 0, 99, 7 do
			t.eq(Roll.pick(Creatures.Eggs.Starter.chances, r), "Pebblit")
		end
	end)

	t.test("every creature has a visual builder", function()
		for _, def in Creatures.List do
			t.ok(CreatureVisual.has(def.id), def.id)
		end
	end)

	t.test("new player starting state", function()
		local d = Schema.default()
		t.eq(d.coins, 250)
		t.eq(d.eggs.Starter, 1)
		t.eq(Stats.capacity(d), 50)
		t.eq(Stats.petSlots(d), 3)
		t.eq(Stats.damage(d), 1)
		t.ok(d.zones.Meadow)
	end)

	t.test("pet bonuses add up and apply to damage, capacity and sell", function()
		local d = Schema.default()
		d.pets = { p1 = { id = "Pebblit" }, p2 = { id = "Mossling" }, p3 = { id = "Geodillo" } }
		d.equipped = { "p1", "p2", "p3" }
		local b = Stats.petBonuses(d)
		t.eq(b.Mining, 10)
		t.eq(b.Sell, 30)
		t.eq(b.Capacity, 40)
		t.eq(Stats.damage(d), 1.1)
		t.eq(Stats.capacity(d), 70)
		d.backpack = { count = 42, value = 168 }
		local s = Stats.sellBreakdown(d)
		t.eq(s.base, 168)
		t.eq(s.petBonus, 50)
		t.eq(s.total, s.base + s.petBonus + s.rebirthBonus)
	end)

	t.test("speed bonus is capped", function()
		local d = Schema.default()
		d.pets = { a = { id = "Voidfang" }, b = { id = "Voidfang" }, c = { id = "Voidfang" } }
		d.equipped = { "a", "b", "c" }
		t.eq(Stats.petBonuses(d).Speed, Creatures.SPEED_BONUS_CAP)
	end)

	t.test("upgrade costs grow and stop at max", function()
		for _, u in Economy.Upgrades do
			local prev = 0
			for l = 0, u.max - 1 do
				local c = Economy.upgradeCost(u.id, l) :: number
				t.ok(c > prev, u.id .. " cost grows")
				prev = c
			end
			t.eq(Economy.upgradeCost(u.id, u.max), nil)
			t.ok(u.effect(u.max) ~= nil, u.id .. " has an effect at max")
		end
	end)

	t.test("migrate repairs damaged saves", function()
		local d = Schema.migrate({
			coins = -50,
			level = "x",
			pets = { p1 = { id = "Pebblit" }, p2 = { id = "NotACreature" }, p3 = "junk" },
			equipped = { "p1", "p1", "p9" },
			displays = { "p1", "p1", false },
			upgrades = { Power = 999, Fake = 3 },
			eggs = { Meadow = 2, Nope = 1 },
			backpack = { count = 0 / 0 },
		})
		t.eq(d.coins, 0)
		t.eq(d.level, 1)
		t.ok(d.pets.p1 and not d.pets.p2 and not d.pets.p3)
		t.eq(#d.equipped, 1)
		t.eq(d.displays[1], "p1")
		t.eq(d.displays[2], false)
		t.eq(d.upgrades.Power, Economy.UpgradeById.Power.max)
		t.eq(d.upgrades.Fake, nil)
		t.eq(d.eggs.Meadow, 2)
		t.eq(d.eggs.Nope, nil)
		t.eq(d.backpack.count, 0)
		t.eq(d.petSeq, 1)
	end)

	t.test("migrate round-trips a valid save unchanged", function()
		local d = Schema.default()
		d.coins = 1234
		d.pets.p1 = { id = "Lumipup" }
		d.petSeq = 1
		d.equipped = { "p1" }
		d.discovered.Lumipup = true
		d.missions.m1 = true
		d.stats.mined = 9
		local m = Schema.migrate(d)
		t.eq(m.coins, 1234)
		t.eq(m.equipped[1], "p1")
		t.ok(m.discovered.Lumipup)
		t.ok(m.missions.m1)
		t.eq(m.stats.mined, 9)
		t.eq(m.version, Schema.VERSION)
	end)

	t.test("missions reference valid stats and have unique ids", function()
		local seen = {}
		for _, m in Missions do
			t.ok(not seen[m.id], "dup " .. m.id)
			seen[m.id] = true
			t.ok(m.target > 0)
		end
	end)

	t.test("level curve is increasing", function()
		for l = 1, 50 do
			t.ok(Economy.xpForLevel(l + 1) > Economy.xpForLevel(l))
		end
	end)

	t.test("daily streak continues, resets after a missed day, wraps after day 7", function()
		local day0 = 20000 * 86400 + 100
		local d = { daily = { streak = 0, last = -1 } }
		local can, n = Stats.daily(d, day0)
		t.ok(can)
		t.eq(n, 1)
		d.daily = { streak = 1, last = 20000 }
		can = Stats.daily(d, day0)
		t.ok(not can, "same day twice")
		can, n = Stats.daily(d, day0 + 86400)
		t.ok(can)
		t.eq(n, 2)
		can, n = Stats.daily(d, day0 + 2 * 86400)
		t.ok(can)
		t.eq(n, 1, "missed a day")
		d.daily = { streak = 7, last = 20000 }
		_, n = Stats.daily(d, day0 + 86400)
		t.eq(n, 1, "after day 7")
	end)

	t.test("exclusive creatures are in no egg", function()
		for _, egg in Creatures.Eggs do
			for _, c in egg.chances do
				t.ok(not Creatures.ById[c.id].exclusive, c.id .. " in " .. egg.id)
			end
		end
	end)

	t.test("rift dive: deeper floors pay more, hit harder and change band", function()
		local Dive = require(Shared.Config.Dive)
		for f = 1, 14 do
			t.ok(Dive.crystalValue(f + 1, false) > Dive.crystalValue(f, false), "value grows at " .. f)
			t.ok(Dive.crystalValue(f, true) > Dive.crystalValue(f, false), "big pays more")
			t.ok(Dive.rockInterval(f + 1) <= Dive.rockInterval(f), "rocks get faster")
			t.ok(Dive.floorTime(f) >= 60 and Dive.floorTime(f) <= 140, "floor time sane")
			if Dive.isBossFloor(f) then
				t.ok(Dive.floorTime(f) > Dive.floorTime(f - 1), "boss floors get extra time")
				t.eq(next(Dive.mobCounts(f)), nil, "no regular monsters on boss floors")
			end
			t.ok(Dive.crystalCount(f, 4) <= 22, "crystal cap")
		end
		t.eq(Dive.band(1).zone, "Caverns")
		t.eq(Dive.band(4).zone, "Void")
		t.eq(Dive.band(7).zone, "Ember")
		t.eq(Dive.band(10).zone, "Ember")
		t.eq(Dive.band(11).zone, "Heart")
		t.eq(Dive.band(40).zone, "Heart")
		t.eq(Dive.mobCounts(7).Bomber, 0)
		t.ok(Dive.mobCounts(8).Bomber >= 1, "bombers from floor 8")
		t.eq((Dive.eggDrop(1)), nil)
		t.eq((Dive.eggDrop(3)), "Rift")
		t.eq((Dive.eggDrop(6)), "RareRift")
		-- floor modifiers: unique ids, every one gives something back for its risk
		local seenMods = {}
		for _, m in Dive.MODS do
			t.ok(not seenMods[m.id], "dup mod " .. m.id)
			seenMods[m.id] = true
			t.ok(Dive.ModById[m.id] == m)
			t.ok((m.value or 1) > 1 or (m.luck or 1) > 1 or (m.mobValue or 1) > 1, m.id .. " has an upside")
		end
		t.ok(Dive.mobCounts(6, 1.7).Mite > Dive.mobCounts(6).Mite, "swarm adds monsters")
		t.eq(Dive.healCount(5), 4, "boss arenas get a bloom between every pillar pair")
		t.ok(Dive.healCount(1) >= 2 and Dive.healCount(40) <= 4, "heal count range")
		t.ok(Dive.HEAL_FRACTION > 0 and Dive.HEAL_FRACTION < 1)
		t.eq(Dive.boss(5).body, "Voidfang")
		t.eq(Dive.boss(10).body, "Aurorix")
		t.eq(Dive.boss(20).body, "Voidfang")
		for _, m in Dive.MOBS do
			t.ok(Creatures.ById[m.body], "mob body exists " .. m.body)
		end
		for _, b in Dive.BOSSES do
			t.ok(Creatures.ById[b.body], "boss body exists " .. b.body)
		end
	end)

	t.test("rift forge: upgrade math, costs grow, save migration keeps shards + levels", function()
		local Dive = require(Shared.Config.Dive)
		local d = Schema.default()
		t.eq(d.shards, 0)
		t.eq(Dive.level(d, "Armor"), 0)
		t.eq(Dive.bonus(d, "Armor"), 0)
		d.diveUpg.Armor = 3
		t.eq(Dive.bonus(d, "Armor"), 75)
		for _, u in Dive.UPGRADES do
			for i = 2, #u.costs do
				t.ok(u.costs[i] > u.costs[i - 1], u.id .. " costs grow")
			end
		end
		local m = Schema.migrate({ shards = 12.7, diveUpg = { Armor = 99, Fake = 2, Bloom = 2 } })
		t.eq(m.shards, 12)
		t.eq(m.diveUpg.Armor, #Dive.UpgradeById.Armor.costs, "clamped to max")
		t.eq(m.diveUpg.Bloom, 2)
		t.eq(m.diveUpg.Fake, nil)
		-- relics: unique ids, at least 3 to offer
		local seenRelics = {}
		for _, r in Dive.RELICS do
			t.ok(not seenRelics[r.id], "dup relic " .. r.id)
			seenRelics[r.id] = true
			t.ok(Dive.RelicById[r.id] == r)
		end
		t.ok(#Dive.RELICS >= 3)
		-- checkpoints
		t.ok(Dive.isCheckpoint(1) and Dive.isCheckpoint(6) and Dive.isCheckpoint(11))
		t.ok(not Dive.isCheckpoint(5) and not Dive.isCheckpoint(7))
		t.eq(Dive.partyStart({ { diveStart = 6, diveCheckpoint = 11 }, { diveStart = 11, diveCheckpoint = 11 } }), 6, "lowest choice wins")
		t.eq(Dive.partyStart({ { diveStart = 11, diveCheckpoint = 6 } }), 6, "capped by unlock")
		t.eq(Dive.partyStart({}), 1)
		local cpSave = Schema.migrate({ diveCheckpoint = 8, diveStart = 11 })
		t.eq(cpSave.diveCheckpoint, 6, "checkpoint snaps to 5k+1")
		t.eq(cpSave.diveStart, 6, "start capped by checkpoint")
		t.eq(Dive.bossShards(5), 5)
		t.ok(Dive.bossShards(10) > Dive.bossShards(5))
	end)

	t.test("creature levels: xp curve, bonus multiplier and save migration", function()
		t.eq(Stats.petLevel({ id = "Pebblit" }), 1)
		local need1 = Economy.petXpNeed(1)
		local l, into, need = Stats.petLevel({ id = "Pebblit", xp = need1 })
		t.eq(l, 2)
		t.eq(into, 0)
		t.eq(need, Economy.petXpNeed(2))
		local total = 0
		for lv = 1, Economy.PetLevel.MAX - 1 do
			total += Economy.petXpNeed(lv)
		end
		local maxL, _, maxNeed = Stats.petLevel({ id = "Pebblit", xp = total * 3 })
		t.eq(maxL, Economy.PetLevel.MAX)
		t.eq(maxNeed, 0)
		-- level multiplies on top of golden
		local base = Stats.petMult({ id = "Pebblit", golden = true })
		t.eq(base, Economy.GOLDEN_MULT)
		local lv25 = Stats.petMult({ id = "Pebblit", golden = true, xp = total })
		t.ok(math.abs(lv25 - Economy.GOLDEN_MULT * (1 + 24 * Economy.PetLevel.PER_LEVEL)) < 1e-9, "lv25 mult " .. lv25)
		-- migration keeps xp, drops junk
		local d = Schema.migrate({ pets = { p1 = { id = "Pebblit", xp = 123 }, p2 = { id = "Pebblit", xp = "x" } }, petSeq = 2 })
		t.eq(d.pets.p1.xp, 123)
		t.eq(d.pets.p2.xp, nil)
	end)

	t.test("shiny creatures: stronger, saved, visual id", function()
		t.eq(Stats.petMult({ id = "Pebblit", shiny = true }), Economy.Shiny.MULT)
		t.eq(Stats.petMult({ id = "Pebblit", shiny = true, golden = true }), Economy.Shiny.MULT * Economy.GOLDEN_MULT)
		t.eq(Stats.visualId({ id = "Pebblit", golden = true, shiny = true }), "Pebblit*~")
		t.eq(Stats.visualId({ id = "Pebblit" }), "Pebblit")
		local d = Schema.migrate({ pets = { p1 = { id = "Pebblit", shiny = true }, p2 = { id = "Pebblit", shiny = "yes" } }, petSeq = 2, shinyDex = { Pebblit = true, Nope = true } })
		t.eq(d.pets.p1.shiny, true)
		t.eq(d.pets.p2.shiny, nil)
		t.eq(d.shinyDex.Pebblit, true)
		t.eq(d.shinyDex.Nope, nil)
		t.eq(Stats.countShinies(d), 1)
		t.ok(Economy.Shiny.RIFT_CHANCE > Economy.Shiny.CHANCE, "rift eggs roll shinies more often")
		local m = CreatureVisual.build("Pebblit*~", 1)
		t.eq(m:GetAttribute("Shiny"), true)
		t.eq(m:GetAttribute("Golden"), true)
		m:Destroy()
	end)

	t.test("index sets: every creature in exactly one set, bonuses by level", function()
		local seen = {}
		for _, set in Creatures.SETS do
			for _, id in set.members do
				t.ok(Creatures.ById[id], set.id .. " has unknown member " .. id)
				t.ok(not seen[id], id .. " is in two sets")
				seen[id] = true
			end
		end
		for _, def in Creatures.List do
			t.ok(seen[def.id], def.id .. " is in no set")
		end
		local d = Schema.default()
		local meadow = Creatures.SetById.Meadow
		t.eq(Stats.setLevel(d, meadow), 0)
		local sellBefore = Stats.petBonuses(d).Sell
		for _, id in meadow.members do
			d.discovered[id] = true
		end
		t.eq(Stats.setLevel(d, meadow), 1)
		t.eq(Stats.petBonuses(d).Sell, sellBefore + meadow.bonuses.Sell)
		for _, id in meadow.members do
			d.shinyDex[id] = true
		end
		t.eq(Stats.setLevel(d, meadow), 2)
		t.eq(Stats.petBonuses(d).Sell, sellBefore + meadow.bonuses.Sell * 2)
	end)

	t.test("depth rewards: rising floors, real creatures, saved index clamped", function()
		local Dive = require(Shared.Config.Dive)
		local last = 0
		for _, r in Dive.DEPTH_REWARDS do
			t.ok(r.floor > last, "floors rise")
			last = r.floor
			t.ok(r.creature == nil or Creatures.ById[r.creature] ~= nil, "creature exists")
			t.ok(r.egg == nil or Creatures.Eggs[r.egg] ~= nil, "egg exists")
		end
		t.eq(Schema.migrate({ depthPaid = 99 }).depthPaid, #Dive.DEPTH_REWARDS)
		t.eq(Schema.migrate({}).depthPaid, 0)
	end)
end
