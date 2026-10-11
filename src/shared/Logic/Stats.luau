--!strict
-- Pure stat math. Server uses it for every payout; client uses the same code to display numbers,
-- so the UI can never disagree with what the server pays.

local Shared = script.Parent.Parent
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)

local Stats = {}

function Stats.upgradeValue(data: any, id: string): number
	local def = Economy.UpgradeById[id]
	return def.effect(math.clamp(data.upgrades[id] or 0, 0, def.max))
end

-- Level of a creature from its total XP. Returns level, xp into this level, xp needed for the next
-- (need = 0 at max level).
function Stats.petLevel(pet: any): (number, number, number)
	local xp = pet.xp or 0
	local level = 1
	while level < Economy.PetLevel.MAX do
		local need = Economy.petXpNeed(level)
		if xp < need then
			return level, xp, need
		end
		xp -= need
		level += 1
	end
	return level, 0, 0
end

-- Multiplier on all bonuses of one creature (golden x shiny x level).
function Stats.petMult(pet: any): number
	local level = Stats.petLevel(pet)
	return (pet.golden and Economy.GOLDEN_MULT or 1) * (pet.shiny and Economy.Shiny.MULT or 1) * (1 + (level - 1) * Economy.PetLevel.PER_LEVEL)
end

function Stats.countShinies(data: any): number
	local n = 0
	for _ in data.shinyDex or {} do
		n += 1
	end
	return n
end

-- Id string for CreatureVisual.build: "*" = golden, "~" = shiny.
function Stats.visualId(pet: any): string
	return pet.id .. (if pet.golden then "*" else "") .. (if pet.shiny then "~" else "")
end

-- "Equip best" power including golden and level.
function Stats.petPower(pet: any): number
	return Creatures.power(pet.id, false) * Stats.petMult(pet)
end

-- Bonuses of one creature (percent), golden and level applied.
function Stats.petBonusesOf(pet: any): { [string]: number }
	local def = Creatures.ById[pet.id]
	local out = {}
	if def then
		local mult = Stats.petMult(pet)
		for k, v in def.bonuses do
			out[k] = math.floor(v * mult + 0.5)
		end
	end
	return out
end

-- Sum of equipped creature bonuses per category, in percent.
function Stats.petBonuses(data: any): { [string]: number }
	local sums = { Mining = 0, Sell = 0, Capacity = 0, Speed = 0, Rift = 0 }
	for _, uid in data.equipped do
		local pet = data.pets[uid]
		local def = pet and Creatures.ById[pet.id]
		if def then
			local mult = Stats.petMult(pet)
			for k, v in def.bonuses do
				sums[k] += v * mult
			end
		end
	end
	for k, v in Stats.setBonuses(data) do
		sums[k] += v
	end
	sums.Speed = math.min(sums.Speed, Creatures.SPEED_BONUS_CAP)
	return sums
end

-- Index sets: 0 = incomplete, 1 = every member discovered, 2 = a shiny of every member too.
function Stats.setLevel(data: any, set: any): number
	local all, shiny = true, true
	for _, id in set.members do
		if not data.discovered[id] then
			all = false
		end
		if not (data.shinyDex and data.shinyDex[id]) then
			shiny = false
		end
	end
	return if not all then 0 elseif shiny then 2 else 1
end

function Stats.setBonuses(data: any): { [string]: number }
	local out = {}
	for _, set in Creatures.SETS do
		local lvl = Stats.setLevel(data, set)
		if lvl > 0 then
			for k, v in set.bonuses do
				out[k] = (out[k] or 0) + v * lvl
			end
		end
	end
	return out
end

-- "Meadow" -> level, for spotting newly completed sets
function Stats.setLevels(data: any): { [string]: number }
	local out = {}
	for _, set in Creatures.SETS do
		out[set.id] = Stats.setLevel(data, set)
	end
	return out
end

local function perk(data: any, id: string): number
	return data.perks[id] or 0
end

function Stats.pickaxe(data: any): any
	return Economy.PickaxeById[data.pickaxe or "Rift"] or Economy.Pickaxes[1]
end

function Stats.damage(data: any): number
	local pets = Stats.petBonuses(data)
	return Stats.upgradeValue(data, "Power") * Stats.pickaxe(data).dmg * (1 + pets.Mining / 100) * (1 + perk(data, "Fortune") * 0.05)
end

function Stats.critChance(data: any): number
	return 0.12 + Stats.pickaxe(data).crit
end

function Stats.cooldown(data: any): number
	return Stats.upgradeValue(data, "Speed")
end

function Stats.yield(data: any): number
	return Stats.upgradeValue(data, "Yield")
end

function Stats.capacity(data: any): number
	local pets = Stats.petBonuses(data)
	local base = Stats.upgradeValue(data, "Backpack")
	return math.floor(base * (1 + pets.Capacity / 100 + perk(data, "Satchel") * 0.15) + 1e-6)
end

function Stats.walkSpeed(data: any): number
	local pets = Stats.petBonuses(data)
	return Stats.upgradeValue(data, "Boots") * (1 + pets.Speed / 100)
end

function Stats.petSlots(data: any): number
	return Stats.upgradeValue(data, "PetSlots")
end

function Stats.displaySlots(data: any): number
	return Stats.upgradeValue(data, "Displays")
end

-- Sell breakdown for the current backpack. All parts are integers and add up exactly to total.
function Stats.sellBreakdown(data: any): { count: number, base: number, petBonus: number, rebirthBonus: number, total: number }
	local pets = Stats.petBonuses(data)
	local base = math.floor(data.backpack.value)
	local petBonus = math.floor(base * pets.Sell / 100 + 1e-6)
	local rebirthBonus = math.floor(base * perk(data, "Haul") * 0.10 + 1e-6)
	return {
		count = data.backpack.count,
		base = base,
		petBonus = petBonus,
		rebirthBonus = rebirthBonus,
		total = base + petBonus + rebirthBonus,
	}
end

-- Daily login streak. `now` is a unix time (server time on both sides). Returns whether a reward
-- can be claimed, which streak day (1-7) it would be, and the seconds until the next UTC day.
function Stats.daily(data: any, now: number): (boolean, number, number)
	local today = now // 86400
	local d = data.daily
	local canClaim = today > d.last
	local nextDay = (today - d.last == 1 and d.streak < 7) and d.streak + 1 or 1
	if not canClaim then
		nextDay = d.streak
	end
	return canClaim, nextDay, (today + 1) * 86400 - now
end

function Stats.bestZone(data: any): number
	local best = 1
	for i, z in Economy.Zones do
		if data.zones[z.id] then
			best = i
		end
	end
	return best
end

function Stats.deliveryCoins(data: any): number
	local pets = Stats.petBonuses(data)
	local beacon = (data.buildings.Beacon or 0) >= 2 and 0.5 or 0
	local scale = ({ 1, 8, 60 })[Stats.bestZone(data)]
	return math.floor(Economy.Heist.COIN_REWARD * scale * (1 + pets.Rift / 100 + beacon))
end

function Stats.countPets(data: any): number
	local n = 0
	for _ in data.pets do
		n += 1
	end
	return n
end

function Stats.countDiscovered(data: any): number
	local n = 0
	for _ in data.discovered do
		n += 1
	end
	return n
end

function Stats.missionValue(data: any, stat: string): number
	if stat == "discovered" then
		return Stats.countDiscovered(data)
	elseif stat == "zones" then
		return Stats.bestZone(data)
	elseif stat == "level" then
		return data.level
	elseif stat == "rebirths" then
		return data.rebirths
	elseif stat == "extractor" then
		return data.buildings.Extractor or 0
	elseif stat == "petLevel" then
		local best = data.stats.petLevel or 1
		for _, pet in data.pets do
			best = math.max(best, (Stats.petLevel(pet)))
		end
		return best
	elseif stat == "equipped" then
		return math.max(#data.equipped, data.stats.equipped or 0)
	end
	return data.stats[stat] or 0
end

return Stats
