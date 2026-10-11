--!strict
-- Creature Powers on the client: the Q / E / R power bar (touch buttons on phones), local cooldowns,
-- the dash movement, and the VFX for every power anyone casts (server fx "Power").

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Powers = require(ReplicatedStorage.Shared.Config.Powers)
local Vfx = require(ReplicatedStorage.Shared.Config.VfxIds)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local PetFollow = require(script.Parent.PetFollow)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local PowersCtl = {}

local player = Players.LocalPlayer
local new = Theme.new
local fxFolder: Folder
local readyAt: { [string]: number } = {} -- pet uid -> os.clock()
local cdOf: { [string]: number } = {}
local slots: { any } = {}
local bar: Frame
local busy = false

-- VFX building blocks ----------------------------------------------------------------------------

local function seq(a: number, b: number, c: number?): NumberSequence
	if c then
		return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(0.4, b), NumberSequenceKeypoint.new(1, c) })
	end
	return NumberSequence.new(a, b)
end

local function anchor(pos: Vector3, life: number): (Part, Attachment)
	local p = new("Part", { Size = Vector3.one * 0.2, CFrame = CFrame.new(pos), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Parent = fxFolder })
	local a = new("Attachment", { Parent = p })
	Debris:AddItem(p, life)
	return p, a
end

type EmitCfg = {
	tex: string,
	color: Color3,
	n: number,
	size: NumberSequence,
	life: NumberRange,
	speed: NumberRange?,
	spread: number?,
	accel: Vector3?,
	drag: number?,
	rot: NumberRange?,
	rotSpeed: NumberRange?,
	transp: NumberSequence?,
	light: number?,
	dir: Enum.NormalId?,
	shape: Enum.ParticleEmitterShape?,
	shapeR: number?,
	zoff: number?,
}

local function emitAt(att: Attachment, cfg: EmitCfg): ParticleEmitter
	local e = new("ParticleEmitter", {
		Texture = cfg.tex,
		Color = ColorSequence.new(cfg.color),
		Size = cfg.size,
		Lifetime = cfg.life,
		Speed = cfg.speed or NumberRange.new(0),
		SpreadAngle = Vector2.new(cfg.spread or 180, cfg.spread or 180),
		Acceleration = cfg.accel or Vector3.zero,
		Drag = cfg.drag or 0,
		Rotation = cfg.rot or NumberRange.new(0, 360),
		RotSpeed = cfg.rotSpeed or NumberRange.new(0),
		Transparency = cfg.transp or seq(0, 1),
		LightEmission = cfg.light or 1,
		LightInfluence = 0,
		EmissionDirection = cfg.dir or Enum.NormalId.Top,
		Rate = 0,
		ZOffset = cfg.zoff or 0,
		Parent = att,
	})
	if cfg.shape and cfg.shapeR and att.Parent and att.Parent.Parent == fxFolder then
		-- emitter shapes need a part parent: use the (invisible) anchor part, sized to the shape
		local part = att.Parent :: BasePart
		part.Size = Vector3.one * cfg.shapeR * 2
		e.Shape = cfg.shape
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Parent = part
	end
	e:Emit(cfg.n)
	return e
end

local function emit(pos: Vector3, cfg: EmitCfg, life: number?)
	local _, a = anchor(pos, life or 3)
	emitAt(a, cfg)
end

local function sparks(pos: Vector3, color: Color3, n: number, speed: number)
	emit(pos, { tex = Vfx.spark, color = color:Lerp(Color3.new(1, 1, 1), 0.35), n = n, size = seq(1.4, 0), life = NumberRange.new(0.35, 0.7), speed = NumberRange.new(speed * 0.5, speed), drag = 4, accel = Vector3.new(0, -20, 0) })
	emit(pos, { tex = Vfx.glow, color = color, n = 1, size = seq(3, 9), life = NumberRange.new(0.3), transp = seq(0, 1) })
end

local function puff(pos: Vector3, color: Color3, n: number, size: number)
	emit(pos, { tex = Vfx.smoke, color = color:Lerp(Color3.fromRGB(60, 50, 80), 0.55), n = n, size = seq(size * 0.5, size * 1.4), life = NumberRange.new(0.6, 1.1), speed = NumberRange.new(4, 10), drag = 3, transp = seq(0.35, 1), light = 0.15, rotSpeed = NumberRange.new(-60, 60) })
end

local function light(pos: Vector3, color: Color3, range: number, life: number)
	local p = anchor(pos, life + 0.1)
	local l = new("PointLight", { Color = color, Range = range, Brightness = 4, Shadows = false, Parent = p })
	TweenService:Create(l, TweenInfo.new(life, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()
end

-- Flat decal on the ground that grows / fades (rings, shockwaves, rune circles).
local function groundFx(pos: Vector3, tex: string, color: Color3, from: number, to: number, life: number, spin: number?, startT: number?)
	local p = new("Part", { Size = Vector3.new(from, 0.05, from), CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Parent = fxFolder })
	local d = new("Decal", { Texture = tex, Color3 = color, Face = Enum.NormalId.Top, Transparency = startT or 0, Parent = p })
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = Vector3.new(to, 0.05, to), CFrame = p.CFrame * CFrame.Angles(0, spin or 0, 0) }):Play()
	TweenService:Create(d, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	Debris:AddItem(p, life + 0.05)
	return p, d
end

-- A telegraph circle that fills in while the blast is on its way.
local function telegraph(pos: Vector3, r: number, color: Color3, t: number)
	local p, d = groundFx(pos, Vfx.rune, color, r * 2.4, r * 2, t, 1.2, 0.2)
	local _ = p
	local _ = d
	groundFx(pos, Vfx.ring, color, r * 0.3, r * 2.1, t, 0, 0.1)
end

local function boom(pos: Vector3, color: Color3, r: number)
	groundFx(pos, Vfx.shockwave, color, r * 0.4, r * 2.3, 0.55)
	groundFx(pos, Vfx.ring, color:Lerp(Color3.new(1, 1, 1), 0.4), r * 0.2, r * 2.6, 0.4)
	sparks(pos + Vector3.new(0, 1.5, 0), color, math.clamp(math.floor(r * 1.4), 10, 34), r * 2.2)
	puff(pos + Vector3.new(0, 1, 0), color, 6, r * 0.55)
	emit(pos + Vector3.new(0, 2, 0), { tex = Vfx.flame, color = color, n = math.clamp(math.floor(r), 6, 18), size = seq(r * 0.35, 0), life = NumberRange.new(0.4, 0.8), speed = NumberRange.new(r * 0.8, r * 1.6), spread = 70, accel = Vector3.new(0, 18, 0), drag = 3 })
	light(pos + Vector3.new(0, 4, 0), color, r * 2.2, 0.5)
end

-- Beam between two points with a texture, fading out over `life`.
local function beam(a: Vector3, b: Vector3, tex: string, color: Color3, width: number, life: number, curve: number?)
	local pa, aa = anchor(a, life + 0.1)
	local _, ab = anchor(b, life + 0.1)
	local _ = pa
	local bm = new("Beam", {
		Attachment0 = aa,
		Attachment1 = ab,
		Texture = tex,
		TextureMode = Enum.TextureMode.Stretch,
		TextureSpeed = 0,
		Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.25), color),
		Width0 = width,
		Width1 = width * 0.8,
		LightEmission = 1,
		LightInfluence = 0,
		FaceCamera = true,
		CurveSize0 = curve or 0,
		CurveSize1 = -(curve or 0),
		Segments = 12,
		Parent = pa,
	})
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - t0) / life
		if k >= 1 or not bm.Parent then
			conn:Disconnect()
			return
		end
		bm.Transparency = NumberSequence.new(k ^ 1.6)
		bm.Width0 = width * (1 - k * 0.6)
	end)
end

-- A glowing orb that flies a (slightly arced) path, then calls back.
local function projectile(from: Vector3, to: Vector3, t: number, color: Color3, size: number, arc: number, onArrive: () -> ())
	local orb = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = color:Lerp(Color3.new(1, 1, 1), 0.5), Material = Enum.Material.Neon, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, CFrame = CFrame.new(from), Parent = fxFolder })
	local a0 = new("Attachment", { Position = Vector3.new(0, size * 0.4, 0), Parent = orb })
	local a1 = new("Attachment", { Position = Vector3.new(0, -size * 0.4, 0), Parent = orb })
	new("Trail", { Attachment0 = a0, Attachment1 = a1, Texture = Vfx.trail, Color = ColorSequence.new(color), LightEmission = 1, Lifetime = 0.25, Transparency = seq(0, 1), WidthScale = seq(1, 0.1), FaceCamera = true, Parent = orb })
	local c = new("Attachment", { Parent = orb })
	local e = emitAt(c, { tex = Vfx.glow, color = color, n = 0, size = seq(size * 1.6, 0), life = NumberRange.new(0.25), transp = seq(0.2, 1) })
	e.Rate = 40
	new("PointLight", { Color = color, Range = 12, Brightness = 2.5, Parent = orb })
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = math.min(1, (os.clock() - t0) / t)
		local p = from:Lerp(to, k) + Vector3.new(0, math.sin(k * math.pi) * arc, 0)
		orb.CFrame = CFrame.new(p)
		if k >= 1 then
			conn:Disconnect()
			orb.Transparency = 1
			e.Enabled = false
			Debris:AddItem(orb, 0.4)
			onArrive()
		end
	end)
end

local function vec(t: { number }?): Vector3
	return if t then Vector3.new(t[1], t[2], t[3]) else Vector3.zero
end

local function charOf(userId: number): (Model?, BasePart?)
	local p = Players:GetPlayerByUserId(userId)
	local c = p and p.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return c, r
end

-- Attaches a lasting effect to a character root for `dur` seconds (aura, shield bubble).
local function onRoot(root: BasePart, dur: number, build: (Attachment) -> ()): Attachment
	local a = new("Attachment", { Name = "PowerFx", Parent = root })
	build(a)
	task.delay(dur, function()
		for _, d in a:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				d.Enabled = false
			end
		end
		task.wait(1)
		a:Destroy()
	end)
	return a
end

local function shake(power: number, dur: number)
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - t0) / dur
		if k >= 1 then
			conn:Disconnect()
			return
		end
		local a = power * (1 - k)
		cam.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * a), math.rad((math.random() - 0.5) * a), 0)
	end)
end

-- VFX per power ----------------------------------------------------------------------------------

local STYLE: { [string]: string } = {
	Prismantis = "lance",
	Nullhound = "slash",
	Pebblit = "rock",
}

local function onPower(p: any)
	local def = Powers.ById[p.id]
	if not def then
		return
	end
	local color = def.color
	local from = vec(p.from)
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - from).Magnitude > 260 then
		return -- far away (another dive / island)
	end
	local mine = p.by == player.UserId
	local caster = Players:GetPlayerByUserId(p.by)
	local petModel = caster and PetFollow.modelFor(caster, p.slot or 1)
	local origin = if petModel then petModel:GetPivot().Position else from + Vector3.new(0, 2, 0)
	local feet = from - Vector3.new(0, 2.9, 0)

	-- every cast: the creature flares up and a rune flashes under the caster
	sparks(origin, color, 10, 12)
	groundFx(feet, Vfx.rune, color, 4, 11, 0.6, 1.5, 0.1)
	if mine then
		Sound.play("PowerCast")
	end

	local targets = p.targets or {}
	local delay = p.delay or 0.2
	if p.shape == "strike" then
		local t = targets[1]
		if t then
			local to = vec(t.p)
			local style = STYLE[p.id]
			if style == "lance" then
				task.delay(0.05, function()
					beam(origin, to, Vfx.trail, color, 2.4, 0.45)
					beam(origin, to, Vfx.bolt, Color3.new(1, 1, 1), 0.9, 0.3)
				end)
				task.delay(delay, function()
					sparks(to, color, 22, 26)
					groundFx(to - Vector3.new(0, 2.5, 0), Vfx.ring, color, 2, 14, 0.4)
					light(to, color, 16, 0.4)
					if mine then
						Sound.play("PowerZap")
					end
				end)
			elseif style == "slash" then
				task.delay(delay * 0.6, function()
					for k = 0, 2 do
						task.delay(k * 0.06, function()
							emit(to, { tex = Vfx.slash, color = color:Lerp(Color3.new(1, 1, 1), 0.2), n = 1, size = seq(7 + k * 2, 9 + k * 2), life = NumberRange.new(0.25), rot = NumberRange.new(-40 + k * 70), transp = seq(0, 1) })
						end)
					end
					sparks(to, color, 18, 20)
					puff(to, color, 5, 4)
					light(to, color, 14, 0.35)
					if mine then
						Sound.play("PowerBoom")
					end
				end)
			else
				projectile(origin, to, delay, color, if style == "rock" then 1.6 else 1.1, 4, function()
					sparks(to, color, 16, 18)
					puff(to, color, 6, 3.5)
					groundFx(to - Vector3.new(0, 2.5, 0), Vfx.shockwave, color, 2, 10, 0.4)
					light(to, color, 14, 0.35)
					if mine then
						Sound.play("PowerBoom")
					end
				end)
			end
		end
	elseif p.shape == "chain" then
		local prev = origin
		for i, t in targets do
			local to = vec(t.p)
			local a = prev
			task.delay(delay + (i - 1) * 0.09, function()
				beam(a, to, Vfx.bolt, color, 2.2, 0.35, (math.random() - 0.5) * 4)
				beam(a, to, Vfx.bolt, Color3.new(1, 1, 1), 0.8, 0.22)
				sparks(to, color, 12, 18)
				light(to, color, 14, 0.3)
				if mine then
					Sound.play("PowerZap")
				end
			end)
			prev = to
		end
	elseif p.shape == "area" then
		for _, b in p.blasts or {} do
			local at = vec(b)
			local r = p.r or 10
			telegraph(at, r, color, delay)
			-- molten drops falling into the circle
			emit(at + Vector3.new(0, 26, 0), { tex = Vfx.flame, color = color, n = 18, size = seq(2.2, 0.6), life = NumberRange.new(delay, delay + 0.1), speed = NumberRange.new(30, 40), spread = 14, dir = Enum.NormalId.Bottom, shape = Enum.ParticleEmitterShape.Box, shapeR = r * 0.6, accel = Vector3.new(0, -40, 0) }, 3)
			task.delay(delay, function()
				boom(at, color, r)
				if mine then
					Sound.play("PowerBoom")
					shake(1.2, 0.3)
				end
			end)
		end
	elseif p.shape == "meteors" then
		for i, b in p.blasts or {} do
			local at = vec(b)
			local r = p.r or 10
			local t = delay + (i - 1) * 0.06
			task.delay((i - 1) * 0.06, function()
				telegraph(at, r, color, t - (i - 1) * 0.06)
				local sky = at + Vector3.new(math.random(-10, 10), 46, math.random(-10, 10))
				projectile(sky, at + Vector3.new(0, 1, 0), delay, color, 2.4, 0, function()
					boom(at, color, r)
					if mine and i % 2 == 1 then
						Sound.play("PowerBoom")
					end
				end)
			end)
		end
		if mine then
			task.delay(delay, function()
				shake(1.6, 0.6)
			end)
		end
	elseif p.shape == "burst" then
		local r = p.r or 12
		task.delay(delay * 0.5, function()
			groundFx(feet, Vfx.shockwave, color, 3, r * 2.2, 0.6)
			groundFx(feet, Vfx.ring, color:Lerp(Color3.new(1, 1, 1), 0.4), 2, r * 2.5, 0.45)
			groundFx(feet, Vfx.rune, color, r * 1.2, r * 1.9, 0.9, 2, 0.15)
			emit(feet + Vector3.new(0, 2, 0), { tex = Vfx.spark, color = color:Lerp(Color3.new(1, 1, 1), 0.3), n = math.clamp(math.floor(r * 2.5), 20, 60), size = seq(1.8, 0), life = NumberRange.new(0.4, 0.7), speed = NumberRange.new(r * 2.6, r * 3.4), spread = 180, drag = 3 })
			emit(feet + Vector3.new(0, 1, 0), { tex = Vfx.smoke, color = color:Lerp(Color3.fromRGB(40, 30, 60), 0.5), n = 14, size = seq(3, 6), life = NumberRange.new(0.6, 1), speed = NumberRange.new(r * 1.4, r * 2), spread = 180, drag = 4, transp = seq(0.4, 1), light = 0.2 })
			light(feet + Vector3.new(0, 4, 0), color, r * 2.4, 0.6)
			for _, t in targets do
				sparks(vec(t.p), color, 8, 10)
			end
			if mine then
				Sound.play("PowerBoom")
				shake(1 + r / 12, 0.4)
			end
		end)
		if p.stun then
			-- frozen / dazed monsters: spinning stars + a frost glint over each target
			task.delay(delay, function()
				for _, t in targets do
					local _, a = anchor(vec(t.p) + Vector3.new(0, 3, 0), p.stun + 0.6)
					local e = emitAt(a, { tex = Vfx.spark, color = color:Lerp(Color3.new(1, 1, 1), 0.5), n = 0, size = seq(1, 0), life = NumberRange.new(0.5), speed = NumberRange.new(2), spread = 180, rotSpeed = NumberRange.new(90, 180) })
					e.Rate = 12
					task.delay(p.stun, function()
						e.Enabled = false
					end)
				end
			end)
		end
	elseif p.shape == "cone" then
		local dir = vec(p.dir)
		local range = p.range or 30
		local _, a = anchor(origin, 2.5)
		a.WorldCFrame = CFrame.lookAt(origin, origin + dir + Vector3.new(0, -0.08, 0))
		local spread = (p.angle or 60) / 2
		local e = emitAt(a, { tex = Vfx.flame, color = color, n = 0, size = seq(1.5, 7, 4), life = NumberRange.new(0.45, 0.6), speed = NumberRange.new(range * 1.6, range * 2), spread = spread * 0.75, dir = Enum.NormalId.Front, drag = 1.5, transp = seq(0.05, 0.3, 1), rotSpeed = NumberRange.new(-120, 120) })
		e.Rate = 140
		local e2 = emitAt(a, { tex = Vfx.smoke, color = color:Lerp(Color3.fromRGB(40, 20, 50), 0.5), n = 0, size = seq(2, 9), life = NumberRange.new(0.6, 0.8), speed = NumberRange.new(range * 1.2, range * 1.5), spread = spread * 0.8, dir = Enum.NormalId.Front, drag = 2, transp = seq(0.5, 1), light = 0.2 })
		e2.Rate = 40
		light(origin + dir * range * 0.4, color, range, 0.6)
		task.delay(0.4, function()
			e.Enabled = false
			e2.Enabled = false
		end)
		task.delay(delay, function()
			for _, t in targets do
				sparks(vec(t.p), color, 8, 10)
			end
		end)
		if mine then
			Sound.play("PowerBoom")
			shake(1.2, 0.45)
		end
	elseif p.shape == "self" then
		local _, root = charOf(p.by)
		if p.heal then
			groundFx(feet, Vfx.rune, color, 6, 10, 1, 2, 0.1)
			emit(feet + Vector3.new(0, 1, 0), { tex = Vfx.spark, color = color, n = 24, size = seq(1.2, 0), life = NumberRange.new(0.8, 1.3), speed = NumberRange.new(4, 9), spread = 25, accel = Vector3.new(0, 6, 0), shape = Enum.ParticleEmitterShape.Cylinder, shapeR = 2.5 })
			emit(from, { tex = Vfx.glow, color = color, n = 2, size = seq(4, 12), life = NumberRange.new(0.6), transp = seq(0.2, 1) })
			if mine then
				Sound.play("PowerHeal")
				if p.heal > 0 then
					State.emit("Toast", { text = `+{p.heal} HP`, tone = "good" })
				end
			end
		end
		if p.buff and root then
			onRoot(root, p.dur or 8, function(a)
				local e = emitAt(a, { tex = Vfx.flame, color = color, n = 0, size = seq(1.6, 0), life = NumberRange.new(0.5, 0.8), speed = NumberRange.new(2, 5), spread = 30, accel = Vector3.new(0, 10, 0) })
				e.Rate = 26
				local s = emitAt(a, { tex = Vfx.spark, color = color:Lerp(Color3.new(1, 1, 1), 0.4), n = 0, size = seq(0.8, 0), life = NumberRange.new(0.6), speed = NumberRange.new(3, 6), spread = 180 })
				s.Rate = 10
			end)
			if mine and not p.heal then
				Sound.play("PowerHeal")
			end
		end
		if p.shield and root then
			local bubble = new("Part", { Name = "ShellGuard", Shape = Enum.PartType.Ball, Size = Vector3.one * 8.5, Color = color, Material = Enum.Material.ForceField, Transparency = 0, CanCollide = false, CanQuery = false, CanTouch = false, Massless = true, CastShadow = false, CFrame = root.CFrame, Parent = fxFolder })
			new("WeldConstraint", { Part0 = bubble, Part1 = root, Parent = bubble })
			bubble.Anchored = false
			local caster2 = Players:GetPlayerByUserId(p.by)
			local t0 = os.clock()
			task.spawn(function()
				while bubble.Parent and os.clock() - t0 < (p.dur or 6) do
					if caster2 and os.clock() - t0 > 0.3 and caster2:GetAttribute("PowerShield") == nil then
						break -- soaked through
					end
					task.wait(0.1)
				end
				sparks(bubble.Position, color, 18, 16)
				bubble:Destroy()
			end)
			if mine then
				Sound.play("PowerShield")
			end
		end
		if p.dash then
			local dir = vec(p.dir)
			local _, a = anchor(from, 1.5)
			a.WorldCFrame = CFrame.lookAt(from, from - dir)
			emitAt(a, { tex = Vfx.smoke, color = color, n = 10, size = seq(2, 5), life = NumberRange.new(0.4, 0.6), speed = NumberRange.new(4, 10), spread = 40, dir = Enum.NormalId.Front, transp = seq(0.4, 1), light = 0.3 })
			if root then
				onRoot(root, 0.35, function(att)
					local e = emitAt(att, { tex = Vfx.glow, color = color, n = 0, size = seq(4, 0), life = NumberRange.new(0.3), transp = seq(0.3, 1) })
					e.Rate = 70
				end)
			end
			if mine then
				Sound.play("PowerDash")
			end
		end
	end
end

-- Power bar --------------------------------------------------------------------------------------

local KEY_LABEL = { "Q", "E", "R" }

local function team(data: any): { any }
	local out = {}
	for _, uid in data.equipped or {} do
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

local function cast(i: number)
	local s = slots[i]
	if busy or not s or not s.uid then
		if s and not s.uid and Hud.menuOpener then
			Hud.menuOpener("Pets")
		end
		return
	end
	if os.clock() < (readyAt[s.uid] or 0) then
		Theme.tween(s.scale, 0.06, { Scale = 0.9 }).Completed:Connect(function()
			Theme.tween(s.scale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		return
	end
	busy = true
	local ok, res = State.call("Power", i)
	busy = false
	if ok and typeof(res) == "table" then
		readyAt[s.uid] = os.clock() + (res.cd or 10)
		cdOf[s.uid] = res.cd or 10
		Theme.tween(s.scale, 0.07, { Scale = 1.18 }).Completed:Connect(function()
			Theme.tween(s.scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		local def = Powers.ById[s.pet.id]
		if def and def.dash then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
				local att = new("Attachment", { Parent = root })
				local lv = new("LinearVelocity", { Attachment0 = att, MaxForce = 1e6, VelocityConstraintMode = Enum.VelocityConstraintMode.Plane, PrimaryTangentAxis = Vector3.xAxis, SecondaryTangentAxis = Vector3.zAxis, PlaneVelocity = Vector2.new(look.X, look.Z) * (def.dash / 0.22), RelativeTo = Enum.ActuatorRelativeTo.World, Parent = root })
				task.delay(0.22, function()
					lv:Destroy()
					att:Destroy()
				end)
			end
		end
	elseif typeof(res) == "table" and res.cooldown then
		readyAt[s.uid] = os.clock() + res.cooldown
	end
end

local function buildSlot(i: number): any
	local holder = new("Frame", { Name = "Slot" .. i, Size = UDim2.fromOffset(92, 118), BackgroundTransparency = 1, LayoutOrder = i, Parent = bar })
	local btn = new("ImageButton", { Name = "Btn", Size = UDim2.fromOffset(84, 84), Position = UDim2.fromScale(0.5, 0), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Color3.fromRGB(40, 30, 64), BackgroundTransparency = 0.15, AutoButtonColor = false, Image = "", Parent = holder })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = btn })
	local stroke = Theme.stroke(4, Color3.fromRGB(255, 255, 255))
	stroke.Parent = btn
	Theme.gradient(Color3.fromRGB(80, 60, 130), Color3.fromRGB(30, 22, 52), 90).Parent = btn
	local scale = new("UIScale", { Parent = btn })
	local iconHolder = new("Frame", { Name = "Icon", Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 2, Parent = btn })
	-- cooldown: a dark veil sinking from the top + seconds
	local veil = new("Frame", { Name = "Veil", Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.fromRGB(10, 6, 20), BackgroundTransparency = 0.35, ZIndex = 4, Parent = btn })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = veil })
	local secs = Theme.text({ Name = "Secs", Size = UDim2.fromScale(0.8, 0.5), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", Stroke = 3, MaxSize = 34, ZIndex = 5, Parent = btn })
	local key = new("Frame", { Name = "Key", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(0, -4, 0, -4), BackgroundColor3 = Color3.fromRGB(255, 200, 60), ZIndex = 6, Parent = btn })
	new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = key })
	Theme.stroke(2.5).Parent = key
	local keyText = Theme.text({ Size = UDim2.fromScale(1, 1), Text = KEY_LABEL[i], Stroke = 1.6, MaxSize = 20, ZIndex = 7, Parent = key })
	local name = Theme.text({ Name = "PowerName", Size = UDim2.new(1, 24, 0, 24), Position = UDim2.new(0.5, 0, 0, 88), AnchorPoint = Vector2.new(0.5, 0), Text = "", Stroke = 2.2, MaxSize = 17, Parent = holder })
	btn.Activated:Connect(function()
		cast(i)
	end)
	return { holder = holder, btn = btn, stroke = stroke, scale = scale, icon = iconHolder, veil = veil, secs = secs, key = key, keyText = keyText, name = name, uid = nil, pet = nil, wasReady = true }
end

local function refresh(data: any)
	local list = team(data)
	for i = 1, Powers.SLOTS do
		local s = slots[i]
		local m = list[i]
		local sig = m and (m.uid .. (m.pet.shiny and "~" or "")) or "none"
		if s.sig == sig then
			continue
		end
		s.sig = sig
		for _, c in s.icon:GetChildren() do
			c:Destroy()
		end
		if m then
			s.uid = m.uid
			s.pet = m.pet
			local def = Powers.ById[m.pet.id]
			Theme.petIcon(m.pet.id, m.pet.shiny, UDim2.fromScale(1, 1), s.icon, true)
			s.name.Text = def.name
			s.name.TextColor3 = def.color:Lerp(Color3.new(1, 1, 1), 0.35)
			s.stroke.Color = def.color
			s.btn.ImageTransparency = 1
			s.holder.Visible = true
		else
			s.uid = nil
			s.pet = nil
			s.name.Text = ""
			s.stroke.Color = Color3.fromRGB(120, 110, 150)
			-- free slot: a faint "+" that opens the creatures menu
			Theme.text({ Size = UDim2.fromScale(1, 1), Text = "+", TextColor3 = Color3.fromRGB(170, 160, 200), Stroke = 2, MaxSize = 40, ZIndex = 3, Parent = s.icon })
			s.holder.Visible = i <= math.max(1, #list + 1)
		end
	end
end

local function step()
	local now = os.clock()
	for _, s in slots do
		if not s.uid then
			s.veil.Size = UDim2.fromScale(1, 0)
			s.secs.Text = ""
			continue
		end
		local left = (readyAt[s.uid] or 0) - now
		local cd = cdOf[s.uid] or Powers.ById[s.pet.id].cd
		if left > 0 then
			s.veil.Size = UDim2.fromScale(1, math.clamp(left / cd, 0, 1))
			s.veil.Position = UDim2.fromScale(0, 1 - math.clamp(left / cd, 0, 1))
			s.secs.Text = if left < 1 then string.format("%.1f", left) else tostring(math.ceil(left))
			s.wasReady = false
			s.stroke.Transparency = 0.4
		else
			s.veil.Size = UDim2.fromScale(1, 0)
			s.secs.Text = ""
			s.stroke.Transparency = 0.15 + 0.15 * math.sin(now * 5)
			if not s.wasReady then
				s.wasReady = true
				Sound.play("PowerReady")
				Theme.tween(s.scale, 0.08, { Scale = 1.12 }).Completed:Connect(function()
					Theme.tween(s.scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
				end)
			end
		end
	end
end

local function layout(compact: boolean)
	-- desktop: centred above the nav bar; phones: a column above the jump button
	if compact then
		bar.AnchorPoint = Vector2.new(1, 1)
		bar.Position = UDim2.new(1, -20, 1, -200)
		bar.Size = UDim2.fromOffset(92, 3 * 118)
		bar:FindFirstChildOfClass("UIListLayout").FillDirection = Enum.FillDirection.Vertical
	else
		bar.AnchorPoint = Vector2.new(0.5, 1)
		bar.Position = UDim2.new(0.5, 0, 1, -156)
		bar.Size = UDim2.fromOffset(3 * 104, 118)
		bar:FindFirstChildOfClass("UIListLayout").FillDirection = Enum.FillDirection.Horizontal
	end
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	for _, s in slots do
		s.key.Visible = not touch
	end
end

function PowersCtl.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "PowerFx"
	fxFolder.Parent = workspace
	bar = new("Frame", { Name = "Powers", BackgroundTransparency = 1, Parent = Hud.gui })
	Theme.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom).Parent = bar
	for i = 1, Powers.SLOTS do
		slots[i] = buildSlot(i)
	end
	layout(Hud.compact)
	Hud.onLayout(layout)
	State.onChanged(refresh)
	RunService.RenderStepped:Connect(step)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		for i = 1, Powers.SLOTS do
			if input.KeyCode == Powers.KEYS[i] or input.KeyCode == Powers.PAD[i] then
				task.spawn(cast, i)
			end
		end
	end)
	State.onFx("Power", onPower)
	State.onFx("PowerShieldHit", function(p)
		if p.broke then
			State.emit("Toast", { text = "Shell Guard broke!", tone = "bad" })
		end
	end)
	-- Studio QA: LocalPlayer attribute DevCast = slot number casts that power (no input focus needed)
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("DevCast"):Connect(function()
			local slot = player:GetAttribute("DevCast")
			if typeof(slot) == "number" then
				player:SetAttribute("DevCast", nil)
				task.spawn(cast, slot)
			end
		end)
		-- DevPowerLoop = "<creature id>" replays that power's VFX every 0.9s for 10s around you
		-- (fake targets in a ring), so screenshots catch it mid-effect
		player:GetAttributeChangedSignal("DevPowerLoop"):Connect(function()
			local id = player:GetAttribute("DevPowerLoop")
			local def = typeof(id) == "string" and Powers.ById[id]
			if not def then
				return
			end
			player:SetAttribute("DevPowerLoop", nil)
			local t0 = os.clock()
			while os.clock() - t0 < 10 do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					local pos = root.Position
					local look = root.CFrame.LookVector
					local targets, blasts = {}, {}
					for k = 1, 5 do
						local a = k / 5 * math.pi * 2
						local tp = pos + look * 14 + Vector3.new(math.cos(a) * 9, -0.5, math.sin(a) * 9)
						table.insert(targets, { id = k, p = { tp.X, tp.Y, tp.Z } })
						if k <= (def.count or 1) then
							table.insert(blasts, { tp.X, tp.Y - 2.5, tp.Z })
						end
					end
					onPower({ by = player.UserId, slot = 1, id = id, shape = def.shape, from = { pos.X, pos.Y, pos.Z }, dir = { look.X, 0, look.Z }, targets = targets, blasts = blasts, r = def.r, range = def.range or Powers.RANGE, angle = def.angle, delay = def.delay or 0.25, stun = def.stun, heal = def.heal and 10 or nil, shield = def.shield ~= nil, dur = 0.8, dash = def.dash, buff = def.buff })
				end
				task.wait(0.9)
			end
		end)
	end
	local _ = Creatures
end

PowersCtl.onPower = onPower
return PowersCtl
