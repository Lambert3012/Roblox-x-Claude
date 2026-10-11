--!strict
-- Rift Dive monsters: corrupted creatures from the creature kit (dark bodies, burning red eyes).
-- Every monster is a physics body (server-owned, smooth replication) registered in CrystalService,
-- so the pickaxe, combos, crits and pets fight it exactly like they mine a crystal.
--
--   melee   (Mite, Hound)  chase the nearest diver, wind up, bite
--   ranged  (Spitter)      hovers in place, lobs a telegraphed rift orb at a diver
--   bomber  (Bomber)       floats at the nearest diver, arms a ring and blows up (no loot if it does)
--   boss    (every 5th floor) slam / barrage / charge / summon, guards the DEEPER gate

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dive = require(ReplicatedStorage.Shared.Config.Dive)
local CrystalService = require(script.Parent.CrystalService)

local DiveMobs = {}

-- What a run gives the monster AI (DiveService owns all of it).
export type Ctx = {
	run: number,
	floor: number,
	zone: string,
	origin: Vector3,
	folder: Instance,
	divers: () -> { Player }, -- alive divers who can be attacked (not waiting at DEEPER)
	hurt: (Player, number, string) -> (),
	fx: (string, any) -> (), -- to every diver of the run
	onKill: (any, string) -> (), -- crystal record, mob type ("Boss" for the boss)
	alive: () -> boolean, -- false once the floor/run is over
	mobMul: number?, -- floor modifier: more monsters
}

type Mob = {
	kind: string,
	def: any,
	c: any, -- CrystalService record
	model: Model,
	root: BasePart,
	vel: LinearVelocity,
	align: AlignOrientation,
	home: Vector3,
	nextAttack: number,
	busyUntil: number,
	wander: Vector3?,
	boss: boolean,
	summoned: { [number]: boolean },
	charging: { stopAt: number, dir: Vector3, hit: { [Player]: boolean } }?,
	fuseAt: number?,
	stunUntil: number?,
}

local CORRUPT_BODY = Color3.fromRGB(34, 22, 46)
local CORRUPT_EYE = Color3.fromRGB(255, 40, 70)
local EYE_TAGS = { Iris = true, EyeW = false, Pupil = true, Shine = true, Glow = true, Core = true, Halo = true, Star = true, Gem = true }

local rng = Random.new()
local mobsByRun: { [number]: { Mob } } = {}

local function root(p: Player): BasePart?
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Clones a creature kit model, corrupts its colors and rigs it on an invisible physics hitbox.
local function buildBody(body: string, height: number, glow: Color3, floating: boolean, parent: Instance, at: Vector3): (Model, BasePart, LinearVelocity, AlignOrientation)
	local kit = ReplicatedStorage:FindFirstChild("CreatureKit")
	local src = kit and kit:FindFirstChild(body)
	local m: Model
	if src then
		m = src:Clone() :: Model
	else
		m = Instance.new("Model")
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(3, 3, 3)
		p.Parent = m
	end
	m.Name = "Rift" .. body
	local _, size = m:GetBoundingBox()
	m:ScaleTo(height / math.max(size.Y, 0.5))
	local cf, bbox = m:GetBoundingBox()
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local tag = d:GetAttribute("Tag")
			if typeof(tag) == "string" and EYE_TAGS[tag] then
				d.Color = CORRUPT_EYE
				d.Material = Enum.Material.Neon
				d.Transparency = 0
			elseif tag == "EyeW" then
				d.Color = Color3.fromRGB(255, 200, 200)
			else
				d.Color = d.Color:Lerp(CORRUPT_BODY, 0.62)
				if d.Material == Enum.Material.Neon then
					d.Material = Enum.Material.SmoothPlastic
				end
			end
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	-- the hitbox carries the physics; ground monsters stand on it, floaters hover
	local hit = Instance.new("Part")
	hit.Name = "Hitbox"
	hit.Size = Vector3.new(math.max(bbox.X, bbox.Z) * 0.75, bbox.Y * (floating and 0.6 or 0.9), math.max(bbox.X, bbox.Z) * 0.75)
	hit.CFrame = CFrame.new(cf.Position)
	hit.Transparency = 1
	hit.CanCollide = true
	hit.CanQuery = true
	hit.CanTouch = false
	hit.CustomPhysicalProperties = PhysicalProperties.new(1, 0.1, 0, 1, 1)
	hit.CollisionGroup = CrystalService.MOB_GROUP
	hit.Parent = m
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d ~= hit then
			local w = Instance.new("WeldConstraint")
			w.Part0 = hit
			w.Part1 = d
			w.Parent = hit
		end
	end
	m.PrimaryPart = hit
	local att = Instance.new("Attachment")
	att.Name = "Mover"
	att.Parent = hit
	local vel = Instance.new("LinearVelocity")
	vel.Attachment0 = att
	vel.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	vel.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	vel.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	vel.RelativeTo = Enum.ActuatorRelativeTo.World
	vel.MaxForce = 1e6
	vel.PlaneVelocity = Vector2.zero
	vel.Parent = hit
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.Responsiveness = 18
	align.MaxTorque = 1e7
	align.CFrame = CFrame.new()
	align.Parent = hit
	if floating then
		-- hover: cancel gravity with a constant lift
		local lift = Instance.new("VectorForce")
		lift.Attachment0 = att
		lift.RelativeTo = Enum.ActuatorRelativeTo.World
		lift.Force = Vector3.new(0, hit:GetMass() * workspace.Gravity, 0)
		lift.Parent = hit
	end
	-- menace: dark smoke + a red glow so they read in the dark cave
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(60, 20, 70), Color3.fromRGB(20, 10, 30))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, height * 0.25), NumberSequenceKeypoint.new(1, height * 0.5) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.8, 1.4)
	smoke.Rate = 6
	smoke.Speed = NumberRange.new(0.5, 1.5)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Parent = att
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = height * 2.2
	light.Brightness = 0.9
	light.Parent = hit
	m:PivotTo(CFrame.new(at + Vector3.new(0, hit.Size.Y / 2 + (floating and 3 or 0.3), 0)))
	m.Parent = parent
	hit:SetNetworkOwner(nil)
	return m, hit, vel, align
end

local function nearest(ctx: Ctx, from: Vector3, range: number): (Player?, BasePart?, number)
	local best, bestRoot, bestD = nil, nil, range
	for _, p in ctx.divers() do
		local r = root(p)
		if r then
			local d = (flat(r.Position) - flat(from)).Magnitude
			if d < bestD and math.abs(r.Position.Y - from.Y) < 20 then
				best, bestRoot, bestD = p, r, d
			end
		end
	end
	return best, bestRoot, bestD
end

local function face(mob: Mob, dir: Vector3)
	dir = flat(dir)
	if dir.Magnitude > 0.05 then
		-- creatures face -Z
		mob.align.CFrame = CFrame.lookAt(Vector3.zero, dir.Unit)
	end
end

local function move(mob: Mob, dir: Vector3, speed: number)
	dir = flat(dir)
	if dir.Magnitude < 0.05 then
		mob.vel.PlaneVelocity = Vector2.zero
		return
	end
	dir = dir.Unit
	mob.vel.PlaneVelocity = Vector2.new(dir.X * speed, dir.Z * speed)
	face(mob, dir)
end

local function register(ctx: Ctx, kind: string, def: any, at: Vector3, hp: number, boss: boolean): Mob
	local floating = kind == "Spitter" or kind == "Bomber"
	local model, hit, vel, align = buildBody(def.body, def.height, boss and Color3.fromRGB(255, 60, 90) or CORRUPT_EYE, floating, ctx.folder, at)
	model:SetAttribute("MobKind", kind)
	if boss then
		local h = Instance.new("Highlight")
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(255, 60, 90)
		h.OutlineTransparency = 0.3
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
	end
	local mob: Mob
	local range = boss and def.height * 0.75 + 6 or math.max(10, def.height + 6)
	local c = CrystalService.addDiveMob(ctx.run, model, ctx.zone, hp, range, function(rec)
		ctx.onKill(rec, kind)
	end)
	mob = {
		kind = kind,
		def = def,
		c = c,
		model = model,
		root = hit,
		vel = vel,
		align = align,
		home = at,
		nextAttack = os.clock() + rng:NextNumber(1, 2.5),
		busyUntil = 0,
		wander = nil,
		boss = boss,
		summoned = {},
		charging = nil,
	}
	mobsByRun[ctx.run] = mobsByRun[ctx.run] or {}
	table.insert(mobsByRun[ctx.run], mob)
	return mob
end

-- Telegraphed area hit: fx now, damage after `warn` seconds to divers inside `r` of `pos`.
local function areaHit(ctx: Ctx, kind: string, pos: Vector3, r: number, warn: number, dmg: number, extra: any?)
	local at = workspace:GetServerTimeNow() + warn
	local payload = { pos = pos, r = r, at = at }
	for k, v in extra or {} do
		payload[k] = v
	end
	ctx.fx(kind, payload)
	task.delay(warn, function()
		if not ctx.alive() then
			return
		end
		for _, p in ctx.divers() do
			local rt = root(p)
			if rt and (flat(rt.Position) - flat(pos)).Magnitude <= r and math.abs(rt.Position.Y - pos.Y) < 12 then
				ctx.hurt(p, dmg, kind)
			end
		end
	end)
end

-- One AI step for a regular monster.
local function stepMob(ctx: Ctx, mob: Mob, now: number)
	local pos = mob.root.Position
	mob.c.pos = pos - Vector3.new(0, mob.root.Size.Y / 2, 0)
	if pos.Y < ctx.origin.Y - 6 then
		-- fell into a chasm: climb back home
		mob.model:PivotTo(CFrame.new(mob.home + Vector3.new(0, 4, 0)))
		return
	end
	local target, tr, d = nearest(ctx, pos, Dive.MOB_AGGRO)
	if mob.kind == "Spitter" then
		mob.vel.PlaneVelocity = Vector2.zero
		if target and tr then
			face(mob, tr.Position - pos)
			if now >= mob.nextAttack then
				mob.nextAttack = now + Dive.SPIT_INTERVAL * rng:NextNumber(0.85, 1.2)
				local lead = flat(tr.AssemblyLinearVelocity) * 0.45
				local spot = Vector3.new(tr.Position.X, ctx.origin.Y, tr.Position.Z) + lead
				areaHit(ctx, "DiveSpit", spot, Dive.SPIT_RADIUS, Dive.SPIT_WARN, Dive.mobDamage(ctx.floor), { from = pos })
			end
		end
		return
	end
	if mob.kind == "Bomber" then
		if mob.fuseAt then
			mob.vel.PlaneVelocity = Vector2.zero
			if now >= mob.fuseAt then
				mob.fuseAt = nil
				local at = Vector3.new(pos.X, ctx.origin.Y, pos.Z)
				for _, p in ctx.divers() do
					local rt = root(p)
					if rt and (flat(rt.Position) - flat(at)).Magnitude <= Dive.BOMB_RADIUS and math.abs(rt.Position.Y - at.Y) < 12 then
						ctx.hurt(p, math.floor(Dive.mobDamage(ctx.floor) * 1.6), "bomb")
					end
				end
				ctx.fx("DiveBoom", { pos = at, r = Dive.BOMB_RADIUS })
				CrystalService.removeDive(mob.c.id)
			end
			return
		end
		if target and tr then
			if d <= Dive.BOMB_RANGE then
				-- arm: it stops, swells and flashes; the ring shows where it will hit
				mob.fuseAt = now + Dive.BOMB_FUSE
				ctx.fx("DiveBomb", { id = mob.c.id, pos = Vector3.new(pos.X, ctx.origin.Y, pos.Z), r = Dive.BOMB_RADIUS, at = workspace:GetServerTimeNow() + Dive.BOMB_FUSE })
			else
				move(mob, tr.Position - pos, mob.def.speed)
			end
			return
		end
	end
	if now < mob.busyUntil then
		mob.vel.PlaneVelocity = Vector2.zero
		return
	end
	if target and tr then
		local reach = mob.def.reach or 4.5
		local toT = tr.Position - pos
		if d > reach then
			move(mob, toT, mob.def.speed)
		else
			mob.vel.PlaneVelocity = Vector2.zero
			face(mob, toT)
			if now >= mob.nextAttack then
				mob.nextAttack = now + 1.4
				mob.busyUntil = now + 0.55
				ctx.fx("MobWindup", { id = mob.c.id })
				local victim = target
				task.delay(0.45, function()
					local vr = root(victim)
					if ctx.alive() and mob.c.alive and vr and (flat(vr.Position) - flat(mob.root.Position)).Magnitude <= reach + 2 then
						ctx.hurt(victim, Dive.mobDamage(ctx.floor), "bite")
					end
				end)
			end
		end
	else
		-- idle: amble around home
		if not mob.wander or (flat(mob.wander) - flat(pos)).Magnitude < 3 or rng:NextNumber() < 0.02 then
			mob.wander = mob.home + Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
		end
		move(mob, (mob.wander :: Vector3) - pos, mob.def.speed * 0.25)
	end
end

local function spawnMob(ctx: Ctx, kind: string, at: Vector3, dps: number): Mob
	local def = Dive.MOBS[kind]
	return register(ctx, kind, def, at, dps * def.hp, false)
end

-- Boss: walks at divers between attacks; attacks rotate so every fight feels different.
local function stepBoss(ctx: Ctx, mob: Mob, now: number, dps: number)
	local pos = mob.root.Position
	local feet = pos - Vector3.new(0, mob.root.Size.Y / 2, 0)
	mob.c.pos = feet
	if pos.Y < ctx.origin.Y - 20 then
		mob.model:PivotTo(CFrame.new(mob.home + Vector3.new(0, 8, 0)))
		return
	end
	local frac = mob.c.hp / math.max(mob.c.maxHp, 1)
	-- summons at 66% and 33%
	for i, mark in { 0.66, 0.33 } do
		if frac <= mark and not mob.summoned[i] then
			mob.summoned[i] = true
			ctx.fx("DiveBossRoar", { id = mob.c.id })
			for k = 1, 2 + (ctx.floor // 10) do
				local a = rng:NextNumber(0, math.pi * 2)
				spawnMob(ctx, ctx.floor >= 10 and k == 1 and "Hound" or "Mite", feet + Vector3.new(math.cos(a), 0, math.sin(a)) * 9, dps)
			end
		end
	end
	local ch = mob.charging
	if ch then
		if now < ch.stopAt then
			mob.vel.PlaneVelocity = Vector2.new(ch.dir.X, ch.dir.Z) * 62
			for _, p in ctx.divers() do
				local rt = root(p)
				if rt and not ch.hit[p] and (flat(rt.Position) - flat(pos)).Magnitude < mob.root.Size.X * 0.6 + 4 then
					ch.hit[p] = true
					ctx.hurt(p, Dive.bossDamage(ctx.floor), "charge")
				end
			end
			return
		end
		mob.charging = nil
		mob.busyUntil = now + 0.6
	end
	if now < mob.busyUntil then
		mob.vel.PlaneVelocity = Vector2.zero
		return
	end
	local target, tr, d = nearest(ctx, pos, 200)
	if not target or not tr then
		mob.vel.PlaneVelocity = Vector2.zero
		return
	end
	face(mob, tr.Position - pos)
	if now >= mob.nextAttack then
		local hasteMul = 0.75 + 0.25 * frac -- angrier when hurt
		mob.nextAttack = now + rng:NextNumber(2.4, 3.4) * hasteMul
		local roll = rng:NextNumber()
		if d < Dive.BOSS_SLAM_RADIUS * 0.9 and roll < 0.5 then
			-- SLAM: ring around the boss
			mob.busyUntil = now + 1.6
			mob.vel.PlaneVelocity = Vector2.zero
			areaHit(ctx, "DiveSlam", Vector3.new(feet.X, ctx.origin.Y, feet.Z), Dive.BOSS_SLAM_RADIUS, 1.3, Dive.bossDamage(ctx.floor), { id = mob.c.id })
		elseif roll < 0.75 then
			-- CHARGE: telegraphed line, then a dash through it
			local dir = flat(tr.Position - pos)
			dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(1, 0, 0)
			local len = math.clamp(d + 12, 20, 60)
			ctx.fx("DiveCharge", { from = Vector3.new(pos.X, ctx.origin.Y, pos.Z), dir = dir, len = len, width = mob.root.Size.X * 1.2 + 4, at = workspace:GetServerTimeNow() + 0.9, id = mob.c.id })
			mob.busyUntil = now + 0.9
			mob.vel.PlaneVelocity = Vector2.zero
			task.delay(0.9, function()
				if mob.c.alive and ctx.alive() then
					mob.charging = { stopAt = os.clock() + len / 62, dir = dir, hit = {} }
				end
			end)
		else
			-- BARRAGE: rocks rain on and around every diver
			ctx.fx("DiveBossRoar", { id = mob.c.id })
			mob.busyUntil = now + 0.8
			local rocks = {}
			for _, p in ctx.divers() do
				local rt = root(p)
				if rt then
					table.insert(rocks, Vector3.new(rt.Position.X, ctx.origin.Y, rt.Position.Z) + flat(rt.AssemblyLinearVelocity) * 0.5)
					for _ = 1, 2 + ctx.floor // 5 do
						table.insert(rocks, Vector3.new(rt.Position.X, ctx.origin.Y, rt.Position.Z) + Vector3.new(rng:NextNumber(-14, 14), 0, rng:NextNumber(-14, 14)))
					end
				end
			end
			local at = workspace:GetServerTimeNow() + 1.3
			local list = {}
			for _, r in rocks do
				table.insert(list, { x = r.X, y = r.Y, z = r.Z })
			end
			ctx.fx("DiveRocks", { at = at, r = Dive.ROCK_RADIUS, rocks = list, floor = ctx.floor })
			task.delay(1.3, function()
				if not ctx.alive() then
					return
				end
				for _, p in ctx.divers() do
					local rt = root(p)
					if rt then
						for _, r in rocks do
							if (flat(rt.Position) - flat(r)).Magnitude <= Dive.ROCK_RADIUS then
								ctx.hurt(p, Dive.rockDamage(ctx.floor), "rock")
								break
							end
						end
					end
				end
			end)
		end
		return
	end
	-- stalk the nearest diver
	if d > 10 then
		move(mob, tr.Position - pos, 11)
	else
		mob.vel.PlaneVelocity = Vector2.zero
	end
end

-- Spawns the floor's monsters on `spots` (away from the arrival). Returns the boss record on boss floors.
function DiveMobs.spawnFloor(ctx: Ctx, spots: { Vector3 }, bossSpot: Vector3?, dps: number): any
	DiveMobs.clear(ctx.run)
	local i = 0
	for kind, n in Dive.mobCounts(ctx.floor, ctx.mobMul) do
		for _ = 1, n do
			i += 1
			local at = spots[(i - 1) % math.max(#spots, 1) + 1]
			if at then
				spawnMob(ctx, kind, at + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)), dps)
			end
		end
	end
	local bossRec = nil
	if bossSpot and Dive.isBossFloor(ctx.floor) then
		local def = Dive.boss(ctx.floor)
		local mob = register(ctx, "Boss", def, bossSpot, dps * Dive.BOSS_HP, true)
		mob.nextAttack = os.clock() + 4
		bossRec = mob.c
	end
	local list = mobsByRun[ctx.run]
	task.spawn(function()
		while mobsByRun[ctx.run] == list and ctx.alive() do
			local now = os.clock()
			for k = #list, 1, -1 do
				local mob = list[k]
				if not mob.c.alive or not mob.model.Parent then
					table.remove(list, k)
					continue
				end
				if mob.stunUntil and now < mob.stunUntil and not mob.fuseAt then
					-- stunned by a creature power: frozen in place (a lit bomber still goes off)
					mob.vel.PlaneVelocity = Vector2.zero
					mob.charging = nil
					continue
				end
				local ok, err
				if mob.boss then
					ok, err = pcall(stepBoss, ctx, mob, now, dps)
				else
					ok, err = pcall(stepMob, ctx, mob, now)
				end
				if not ok then
					warn("[DiveMobs] " .. tostring(err))
				end
			end
			task.wait(0.1)
		end
	end)
	return bossRec
end

function DiveMobs.clear(run: number)
	local list = mobsByRun[run]
	mobsByRun[run] = nil
	for _, mob in list or {} do
		if mob.model.Parent then
			mob.model:Destroy()
		end
	end
end

-- Stuns every monster of a run within r of pos (bosses only briefly). Returns the stunned record ids.
function DiveMobs.stun(run: number, pos: Vector3, r: number, dur: number, bossMul: number): { number }
	local ids = {}
	local now = os.clock()
	for _, mob in mobsByRun[run] or {} do
		if mob.c.alive and (flat(mob.root.Position) - flat(pos)).Magnitude <= r + mob.root.Size.X / 2 then
			local d = if mob.boss then dur * bossMul else dur
			mob.stunUntil = math.max(mob.stunUntil or 0, now + d)
			mob.nextAttack = math.max(mob.nextAttack, now + d + 0.4)
			mob.model:SetAttribute("StunnedUntil", workspace:GetServerTimeNow() + d)
			table.insert(ids, mob.c.id)
		end
	end
	return ids
end

function DiveMobs.count(run: number): number
	return #(mobsByRun[run] or {})
end

return DiveMobs
