--!strict
-- Creature Powers (see Config/Powers): the first three equipped creatures each give an active ability.
-- The client asks with Remotes.Power(slot); the server checks the cooldown, resolves targets and
-- applies damage / stun / heal / shield / buff, then broadcasts fx "Power" so everyone sees it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Powers = require(ReplicatedStorage.Shared.Config.Powers)
local Stats = require(ReplicatedStorage.Shared.Logic.Stats)
local PlayerData = require(script.Parent.PlayerData)
local Progress = require(script.Parent.Progress)
local Guard = require(script.Parent.Guard)
local CrystalService = require(script.Parent.CrystalService)
local DiveMobs = require(script.Parent.DiveMobs)

local PowerService = {}

local lastUse: { [Player]: { [string]: number } } = {} -- pet uid -> os.clock() of last use
local buffToken: { [Player]: number } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function v3(v: Vector3): { number }
	return { math.floor(v.X * 10) / 10, math.floor(v.Y * 10) / 10, math.floor(v.Z * 10) / 10 }
end

-- The team: first SLOTS equipped creatures that exist.
function PowerService.team(data: any): { any }
	local out = {}
	for _, uid in data.equipped do
		local pet = data.pets[uid]
		if pet and Powers.ById[pet.id] then
			table.insert(out, { uid = uid, pet = pet })
			if #out >= Powers.SLOTS then
				break
			end
		end
	end
	return out
end

local function humanoid(p: Player): Humanoid?
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	return if h and h.Health > 0 then h else nil
end

local function heal(p: Player, frac: number): number
	local hum = humanoid(p)
	if not hum then
		return 0
	end
	local amount = math.min(hum.MaxHealth * frac, hum.MaxHealth - hum.Health)
	hum.Health += amount
	return amount
end

local function buff(p: Player, mul: number, dur: number)
	buffToken[p] = (buffToken[p] or 0) + 1
	local token = buffToken[p]
	p:SetAttribute("PowerDmgMul", math.max(mul, p:GetAttribute("PowerDmgMul") or 1))
	p:SetAttribute("PowerBuffEnds", workspace:GetServerTimeNow() + dur)
	task.delay(dur, function()
		if buffToken[p] == token and p.Parent then
			p:SetAttribute("PowerDmgMul", nil)
			p:SetAttribute("PowerBuffEnds", nil)
		end
	end)
end

-- Divers sharing p's run (or just p on the surface) within r.
local function allies(p: Player, at: Vector3, r: number): { Player }
	local run = p:GetAttribute("DiveRun")
	if not run then
		return { p }
	end
	local out = {}
	for _, q in Players:GetPlayers() do
		local rt = Guard.root(q)
		if q:GetAttribute("DiveRun") == run and rt and (rt.Position - at).Magnitude <= r and not q:GetAttribute("DiveDowned") then
			table.insert(out, q)
		end
	end
	return out
end

function PowerService.use(player: Player, slot: any): (boolean, any)
	if not Guard.isInt(slot, 1, Powers.SLOTS) then
		return false, "Invalid"
	end
	if not Guard.rate(player, "power", 0.15) then
		return false, "Too fast"
	end
	local data = PlayerData.get(player)
	local rt = Guard.root(player)
	if not data or not rt or not humanoid(player) then
		return false, "Not ready"
	end
	if player:GetAttribute("DiveDowned") then
		return false, "You are down"
	end
	local member = PowerService.team(data)[slot]
	if not member then
		return false, "Equip a creature for this slot"
	end
	local def = Powers.ById[member.pet.id]
	local now = os.clock()
	local used = lastUse[player] or {}
	lastUse[player] = used
	local readyAt = (used[member.uid] or -1e9) + def.cd
	if now < readyAt - 0.25 then
		return false, { cooldown = readyAt - now }
	end

	local mult = Stats.petMult(member.pet)
	local base = Stats.damage(data) / math.max(Stats.cooldown(data), 0.1)
	local dmgMul = (player:GetAttribute("DamageMul") or 1) * (player:GetAttribute("PowerDmgMul") or 1)
	local dmg = base * (def.secs or 0) * mult * dmgMul
	local pos = rt.Position
	local feet = pos - Vector3.new(0, 3, 0)
	local look = flat(rt.CFrame.LookVector)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local run = player:GetAttribute("DiveRun")
	local hits: { any } = {} -- { record, at }
	local blasts: { { number } } = {}

	local function addHit(c: any)
		for _, h in hits do
			if h == c then
				return
			end
		end
		table.insert(hits, c)
	end

	local shape = def.shape
	local range = def.range or Powers.RANGE
	if shape == "strike" or shape == "area" or shape == "chain" then
		local list = CrystalService.targets(player, feet, range)
		-- monsters first: powers are for fights, crystals only when nothing is hunting you
		local first = nil
		for _, c in list do
			if c.mob then
				first = c
				break
			end
		end
		first = first or list[1]
		if not first then
			return false, "No target in range"
		end
		if shape == "strike" then
			addHit(first)
		elseif shape == "area" then
			table.insert(blasts, v3(first.pos))
			for _, c in CrystalService.targets(player, first.pos, def.r or 10) do
				addHit(c)
			end
		else
			addHit(first)
			local at = first.pos
			for _ = 1, def.jumps or 3 do
				local nextC = nil
				for _, c in CrystalService.targets(player, at, 26) do
					if not table.find(hits, c) then
						nextC = c
						break
					end
				end
				if not nextC then
					break
				end
				addHit(nextC)
				at = nextC.pos
			end
		end
	elseif shape == "burst" then
		table.insert(blasts, v3(feet))
		for _, c in CrystalService.targets(player, feet, def.r or 12) do
			addHit(c)
		end
	elseif shape == "meteors" then
		local list = CrystalService.targets(player, feet, range)
		if #list == 0 then
			return false, "No target in range"
		end
		local spots = {}
		for i = 1, def.count or 5 do
			local c = list[(i - 1) % #list + 1]
			local jitter = if i > #list then Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)) else Vector3.zero
			table.insert(spots, c.pos + jitter)
		end
		for _, s in spots do
			table.insert(blasts, v3(s))
			for _, c in CrystalService.targets(player, s, def.r or 10) do
				addHit(c)
			end
		end
	elseif shape == "cone" then
		local cosHalf = math.cos(math.rad((def.angle or 60) / 2))
		for _, c in CrystalService.targets(player, feet, range) do
			local to = flat(c.pos - feet)
			if to.Magnitude < 4 or to.Unit:Dot(look) >= cosHalf then
				addHit(c)
			end
		end
	end

	used[member.uid] = now

	-- damage (blasts land after the telegraph delay; meteors stagger)
	local delay = def.delay or (if shape == "meteors" then 0.55 elseif shape == "strike" then 0.25 elseif shape == "chain" then 0.08 else 0.12)
	local targetsOut = {}
	for i, c in hits do
		table.insert(targetsOut, { id = c.id, p = v3(c.pos + Vector3.new(0, if c.mob then 3 else 2.5, 0)) })
		if dmg > 0 then
			local wait = delay + (if shape == "chain" then (i - 1) * 0.09 elseif shape == "meteors" then (i - 1) * 0.06 else 0)
			task.delay(wait, function()
				if not c.alive then
					return
				end
				local d = dmg
				if def.execute and c.hp / math.max(c.maxHp, 1) <= def.execute then
					d = math.max(d, c.hp + 1)
				end
				CrystalService.powerHit(player, c, d, true)
			end)
		end
	end
	local stunned = {}
	if def.stun and run then
		stunned = DiveMobs.stun(run, feet, def.r or 12, def.stun, Powers.BOSS_STUN)
	end
	local healed = 0
	if def.heal then
		for _, q in (if def.team then allies(player, pos, 40) else { player }) do
			local amount = heal(q, def.heal)
			if q == player then
				healed = amount
			end
			if q ~= player and amount > 0 then
				PlayerData.fx(q, "DiveHeal", { amount = math.floor(amount + 0.5), pos = feet })
			end
		end
	end
	if def.buff then
		for _, q in (if def.team then allies(player, pos, 40) else { player }) do
			buff(q, def.buff, def.dur or 8)
		end
	end
	if def.shield then
		local hum = humanoid(player)
		if hum then
			player:SetAttribute("PowerShield", hum.MaxHealth * def.shield)
			player:SetAttribute("PowerShieldEnds", workspace:GetServerTimeNow() + (def.dur or 6))
		end
	end
	if def.dash then
		player:SetAttribute("IFrameUntil", workspace:GetServerTimeNow() + 0.55)
	end

	PlayerData.mutate(player, function(d)
		Progress.bump(d, "powersUsed", 1)
	end)
	PlayerData.fxAll("Power", {
		by = player.UserId,
		slot = slot,
		id = member.pet.id,
		shiny = member.pet.shiny,
		shape = shape,
		from = v3(pos),
		dir = v3(look),
		targets = targetsOut,
		blasts = blasts,
		r = def.r,
		range = range,
		angle = def.angle,
		delay = delay,
		stun = def.stun,
		heal = if def.heal then math.floor(healed + 0.5) else nil,
		shield = def.shield ~= nil,
		dur = def.dur,
		dash = def.dash,
		buff = def.buff,
		stunned = #stunned,
	})
	return true, { cd = def.cd, slot = slot }
end

function PowerService.start()
	Remotes.get("Power").OnServerInvoke = PowerService.use
	Players.PlayerRemoving:Connect(function(p)
		lastUse[p] = nil
		buffToken[p] = nil
	end)
end

return PowerService
