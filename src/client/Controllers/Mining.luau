--!strict
-- Mining input and feel. Click/tap a crystal (or hold, or enable AUTO MINE) to swing the Rift Pick.
-- The client only asks; the server decides damage and payout and answers with Hit/Break/Gain fx.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Stats = require(Shared.Logic.Stats)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local Mining = {}

local RANGE = 13
local mineRemote: RemoteEvent
local lastSwing = 0
local holding = false
local hpBars: { [Model]: { gui: BillboardGui, fill: Frame, t: number } } = {}

local function crystalById(id: number): Model?
	for _, m in CollectionService:GetTagged("Crystal") do
		if m:GetAttribute("CrystalId") == id then
			return m :: Model
		end
	end
	return nil
end

local function root(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function tool(): Tool?
	local c = player.Character
	return c and c:FindFirstChild("Rift Pick") :: Tool?
end

local function ensureTool(): Tool?
	local t = tool()
	if t then
		return t
	end
	local bp = player:FindFirstChild("Backpack")
	local inBag = bp and bp:FindFirstChild("Rift Pick") :: Tool?
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if inBag and hum then
		hum:EquipTool(inBag)
		return inBag
	end
	return nil
end

-- Hovered crystal under the mouse (PC) if in range, else the nearest crystal in range.
local function findTarget(preferMouse: boolean): Model?
	local r = root()
	if not r then
		return nil
	end
	if preferMouse then
		local hit = mouse.Target
		local m = hit and hit.Name == "Hitbox" and hit.Parent
		if m and m:IsA("Model") and CollectionService:HasTag(m, "Crystal") then
			if ((m :: Model):GetPivot().Position - r.Position).Magnitude <= (m:GetAttribute("Range") or (m:GetAttribute("Kind") == "Titan" and 26 or RANGE)) then
				return m :: Model
			end
		end
	end
	local best, bd = nil, math.huge
	for _, m in CollectionService:GetTagged("Crystal") do
		local range = m:GetAttribute("Range") or (m:GetAttribute("Kind") == "Titan" and 26 or RANGE)
		local d = ((m :: Model):GetPivot().Position - r.Position).Magnitude
		if d < range and d - range < bd then
			best, bd = m :: Model, d - range
		end
	end
	return best
end

-- Juice -----------------------------------------------------------------------------------------

-- Procedural swing on the local character's right arm: wind-up, fast strike, springy recover.
local swingToken = 0
local function playSwing()
	local char = player.Character
	local tool = char and char:FindFirstChild("Rift Pick") :: Tool?
	if not tool then
		return
	end
	-- arm: the default Animate script plays its slash for a "toolanim" value
	local v = Instance.new("StringValue")
	v.Name = "toolanim"
	v.Value = "Slash"
	v.Parent = tool
	Debris:AddItem(v, 0.2)
	-- pick: wind back, chop down hard, springy recover (Grip is local-only cosmetics)
	local base = tool:GetAttribute("BaseGrip")
	if not base then
		tool:SetAttribute("BaseGrip", tool.Grip)
		base = tool.Grip
	end
	swingToken += 1
	local my = swingToken
	local g0 = base :: CFrame
	local wind = g0 * CFrame.Angles(math.rad(-70), 0, 0)
	local strike = g0 * CFrame.Angles(math.rad(55), 0, 0)
	local keys = { { 0.08, g0, wind, "out" }, { 0.07, wind, strike, "in" }, { 0.26, strike, g0, "back" } }
	task.spawn(function()
		for _, k in keys do
			local t0 = os.clock()
			while true do
				if my ~= swingToken or not tool.Parent then
					return
				end
				local t = math.min(1, (os.clock() - t0) / k[1])
				local e = t
				if k[4] == "out" then
					e = 1 - (1 - t) * (1 - t)
				elseif k[4] == "in" then
					e = t * t
				else
					local c1 = 1.70158
					e = 1 + (c1 + 1) * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
				end
				tool.Grip = (k[2] :: CFrame):Lerp(k[3] :: CFrame, e)
				if t >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
		end
	end)
	-- light trail on the pick head while swinging
	local tool = char:FindFirstChild("Rift Pick")
	if tool then
		local trail = tool:FindFirstChild("SwingTrail", true) :: Trail?
		if not trail then
			local head: BasePart? = nil
			for _, p in tool:GetChildren() do
				if p:IsA("BasePart") and p.Name ~= "Handle" and (not head or p.Size.Magnitude > head.Size.Magnitude) and p:GetAttribute("Tag") == "Crystal" then
					head = p
				end
			end
			head = head or tool:FindFirstChild("Handle") :: BasePart?
			if head then
				local a0 = Instance.new("Attachment")
				a0.Position = Vector3.new(-head.Size.X * 0.45, 0, 0)
				a0.Parent = head
				local a1 = Instance.new("Attachment")
				a1.Position = Vector3.new(head.Size.X * 0.45, 0, 0)
				a1.Parent = head
				local t = Instance.new("Trail")
				t.Name = "SwingTrail"
				t.Attachment0 = a0
				t.Attachment1 = a1
				t.Lifetime = 0.16
				t.MinLength = 0.05
				t.FaceCamera = true
				t.LightEmission = 0.8
				t.Color = ColorSequence.new(Color3.fromRGB(150, 245, 255), Color3.fromRGB(255, 140, 230))
				t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
				t.Enabled = false
				t.Parent = head
				trail = t
			end
		end
		if trail then
			trail.Enabled = true
			task.delay(0.28, function()
				if trail then
					trail.Enabled = false
				end
			end)
		end
	end
end

local function cameraKick(strength: number)
	local cam = workspace.CurrentCamera
	task.spawn(function()
		for i = 1, 5 do
			local k = strength * (1 - i / 6)
			cam.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * k), math.rad((math.random() - 0.5) * k), 0)
			RunService.RenderStepped:Wait()
		end
	end)
end

-- Visual scaling of server crystals. Model:ScaleTo is relative to an internal scale factor that the
-- client and server can disagree on (lucky crystals are 1.25, the titan 3.2), which left crystals
-- shrunk or 20x oversized. Instead every part is set from its size/offset cached on first use, so
-- scale 1 always restores exactly what the server built.
type PartRest = { part: BasePart, size: Vector3, offset: CFrame }
type Rest = { pivot: CFrame, parts: { PartRest } }
local rests: { [Model]: Rest } = setmetatable({}, { __mode = "k" }) :: any

local function restOf(model: Model): Rest
	local r = rests[model]
	if not r then
		local pivot = model:GetPivot()
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, { part = d, size = d.Size, offset = pivot:ToObjectSpace(d.CFrame) })
			end
		end
		r = { pivot = pivot, parts = parts }
		rests[model] = r
	end
	return r :: Rest
end

local function scaleModel(model: Model, sc: number)
	local r = restOf(model)
	for _, p in r.parts do
		local o = p.offset
		p.part.Size = p.size * sc
		p.part.CFrame = r.pivot * (o - o.Position + o.Position * sc)
	end
end

-- White flash + quick scale punch on the crystal that was hit.
local function punch(model: Model, big: boolean)
	local hl = model:FindFirstChild("HitFlash") :: Highlight?
	if not hl then
		local h = Instance.new("Highlight")
		h.Name = "HitFlash"
		h.FillColor = Color3.new(1, 1, 1)
		h.OutlineColor = Color3.new(1, 1, 1)
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
		hl = h
	end
	local h = hl :: Highlight
	h.FillTransparency = 0.25
	h.OutlineTransparency = 0.2
	Theme.tween(h, 0.18, { FillTransparency = 1, OutlineTransparency = 1 })
	if model:GetAttribute("Punching") or model:GetAttribute("Mob") then
		return
	end
	model:SetAttribute("Punching", true)
	task.spawn(function()
		local seq = big and { 1.12, 0.94, 1.03, 1 } or { 1.08, 0.96, 1.02, 1 }
		for _, sc in seq do
			if model.Parent then
				scaleModel(model, sc)
			end
			task.wait(0.03)
		end
		model:SetAttribute("Punching", nil)
	end)
end

local function shardSpray(pos: Vector3, color: Color3, n: number, speed: number, life: number)
	for i = 1, n do
		local s = Instance.new("Part")
		local sz = 0.25 + math.random() * 0.45
		s.Size = Vector3.new(sz, sz * 1.6, sz)
		s.Color = color
		s.Material = Enum.Material.Glass
		s.CanCollide = false
		s.CanQuery = false
		s.CanTouch = false
		s.CastShadow = false
		s.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local dir = Vector3.new(math.random() - 0.5, 0.6 + math.random() * 0.8, math.random() - 0.5).Unit
		s.AssemblyLinearVelocity = dir * speed * (0.6 + math.random() * 0.6)
		s.AssemblyAngularVelocity = Vector3.new(math.random() * 20, math.random() * 20, math.random() * 20)
		s.Parent = workspace
		task.delay(life * 0.6, function()
			if s.Parent then
				Theme.tween(s, life * 0.4, { Size = Vector3.zero, Transparency = 1 })
			end
		end)
		Debris:AddItem(s, life + 0.1)
	end
end

local function shockwave(pos: Vector3, color: Color3, radius: number)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.2, 1, 1)
	ring.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Color = color
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.2
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CastShadow = false
	ring.Parent = workspace
	Theme.tween(ring, 0.45, { Size = Vector3.new(0.05, radius * 2, radius * 2), Transparency = 1 }, Enum.EasingStyle.Quart)
	Debris:AddItem(ring, 0.5)
	local flash = Instance.new("Part")
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.one * 2
	flash.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0))
	flash.Color = Color3.new(1, 1, 1)
	flash.Material = Enum.Material.Neon
	flash.Transparency = 0.1
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CastShadow = false
	flash.Parent = workspace
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = 24
	l.Brightness = 4
	l.Parent = flash
	Theme.tween(flash, 0.3, { Size = Vector3.one * 7, Transparency = 1 }, Enum.EasingStyle.Quart)
	Theme.tween(l, 0.3, { Brightness = 0 })
	Debris:AddItem(flash, 0.35)
end

local function swing(preferMouse: boolean): boolean
	local data = State.data
	if not data then
		return false
	end
	local now = os.clock()
	if now - lastSwing < Stats.cooldown(data) then
		return false
	end
	local target = findTarget(preferMouse)
	if not target then
		return false
	end
	if not target:GetAttribute("Dive") and data.backpack.count >= Stats.capacity(data) then
		if now - lastSwing > 1.5 then
			lastSwing = now
			Hud.toast("Backpack full! Sell at a Sell Portal", "bad")
			Hud.pulseBag()
		end
		return false
	end
	local t = ensureTool()
	lastSwing = now
	if t then
		pcall(playSwing)
	end
	-- face the crystal
	local r = root()
	if r then
		local p = target:GetPivot().Position
		local look = Vector3.new(p.X, r.Position.Y, p.Z)
		if (look - r.Position).Magnitude > 0.5 then
			r.CFrame = CFrame.lookAt(r.Position, look)
		end
	end
	mineRemote:FireServer(target)
	return true
end

-- Effects -----------------------------------------------------------------------------------------

local function shake(model: Model)
	local base = model:GetPivot()
	if model:GetAttribute("Shaking") or model:GetAttribute("Mob") then
		return
	end
	model:SetAttribute("Shaking", true)
	task.spawn(function()
		for i = 1, 5 do
			local k = (6 - i) / 5
			model:PivotTo(base * CFrame.new((math.random() - 0.5) * 0.35 * k, 0, (math.random() - 0.5) * 0.35 * k) * CFrame.Angles(0, 0, (math.random() - 0.5) * 0.08 * k))
			task.wait(0.025)
		end
		if model.Parent then
			model:PivotTo(base)
		end
		model:SetAttribute("Shaking", nil)
	end)
end

local function sparks(pos: Vector3, color: Color3, count: number, speed: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.3, 0.6)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	Debris:AddItem(p, 1)
end

local function hpBar(model: Model, hp: number, max: number)
	local entry = hpBars[model]
	if not entry then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(4, 0.55)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Adornee = model.PrimaryPart
		gui.Parent = model
		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(30, 22, 50)
		bg.Parent = gui
		Theme.corner(6).Parent = bg
		Theme.stroke(2).Parent = bg
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(120, 255, 170)
		fill.Parent = bg
		Theme.corner(6).Parent = fill
		entry = { gui = gui, fill = fill, t = 0 }
		hpBars[model] = entry
	end
	local e = entry :: any
	e.t = os.clock()
	Theme.tween(e.fill, 0.12, { Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1) })
	e.fill.BackgroundColor3 = Color3.fromRGB(255, 90, 90):Lerp(Color3.fromRGB(120, 255, 170), hp / max)
end

local function damageNumber(pos: Vector3, dmg: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(pos + Vector3.new((math.random() - 0.5) * 2, 0, (math.random() - 0.5) * 2))
	p.Parent = workspace
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(3, 1.2)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = p
	local t = Theme.text({ Size = UDim2.fromScale(1, 1), Text = "-" .. Theme.fmt(math.max(1, math.floor(dmg + 0.5))), TextColor3 = Color3.fromRGB(255, 240, 150), Stroke = 2, MaxSize = 60, Parent = gui })
	Theme.tween(gui, 0.6, { StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0) })
	Theme.tween(t, 0.6, { TextTransparency = 1 })
	Debris:AddItem(p, 0.7)
end

local ZONE_COLOR = {
	Meadow = Color3.fromRGB(150, 255, 210),
	Caverns = Color3.fromRGB(110, 190, 255),
	Void = Color3.fromRGB(210, 100, 255),
	Ember = Color3.fromRGB(255, 150, 70),
	Heart = Color3.fromRGB(255, 140, 230),
}

-- Shards that fly from the crystal into the player, then the backpack pops.
local function collectShards(from: Vector3, color: Color3, n: number)
	for i = 1, n do
		local s = Instance.new("Part")
		s.Size = Vector3.new(0.5, 0.7, 0.5)
		s.Color = color
		s.Material = Enum.Material.Neon
		s.Anchored = true
		s.CanCollide = false
		s.CanQuery = false
		s.CastShadow = false
		local start = from + Vector3.new((math.random() - 0.5) * 3, 2 + math.random() * 2, (math.random() - 0.5) * 3)
		s.CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		s.Parent = workspace
		task.spawn(function()
			local t0 = os.clock()
			local delay = i * 0.04
			local up = start + Vector3.new(0, 3, 0)
			while true do
				local t = (os.clock() - t0 - delay) / 0.45
				local r = root()
				if not r or t >= 1 then
					break
				end
				if t > 0 then
					local target = r.Position + Vector3.new(0, 1, 0)
					local a = start:Lerp(up, t)
					local b = up:Lerp(target, t)
					s.CFrame = CFrame.new(a:Lerp(b, t)) * CFrame.Angles(t * 8, t * 6, 0)
				end
				RunService.RenderStepped:Wait()
			end
			s:Destroy()
		end)
	end
end

local function onHit(p: any)
	local model = crystalById(p.id)
	if not model then
		return
	end
	local zone = model:GetAttribute("Zone") or "Meadow"
	local pos = model:GetPivot().Position + Vector3.new(0, 2.5, 0)
	local mine = p.by == player.UserId and not p.pet
	local myPet = p.by == player.UserId and p.pet
	local big = string.find(model:GetAttribute("Kind") or "", "Big") ~= nil
	-- the impact lands mid-swing, so delay the feedback to the strike frame
	task.delay(mine and 0.12 or 0, function()
		if not model.Parent then
			return
		end
		punch(model, big)
		shake(model)
		sparks(pos, ZONE_COLOR[zone], mine and 16 or 5, 18)
		hpBar(model, p.hp, p.max)
		if myPet then
			damageNumber(pos + Vector3.new(0, 1, 0), p.dmg)
		end
		-- crack stage: the core burns brighter and the crystal trembles harder as it weakens
		local frac = math.clamp(p.hp / math.max(p.max, 0.01), 0, 1)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Tag") == "Core" then
				d.Transparency = 0.25 * frac
				d.Size = d.Size
			elseif d:IsA("PointLight") then
				d.Brightness = 0.8 + (1 - frac) * 3
			end
		end
		if frac < 0.35 then
			shake(model)
		end
		if mine and p.crit then
			local cam = workspace.CurrentCamera
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Brightness = 0.25
			cc.Parent = cam
			Theme.tween(cc, 0.25, { Brightness = 0 })
			Debris:AddItem(cc, 0.3)
			cameraKick(2.2)
			shardSpray(pos + Vector3.new(0, 1, 0), Color3.fromRGB(255, 230, 120), 8, 30, 0.8)
			Hud.floatText("CRIT! x3", Color3.fromRGB(255, 120, 80), UDim2.fromScale(0.5, 0.36))
			Sound.play("Crit")
		end
		if mine then
			shardSpray(pos + Vector3.new(0, 1, 0), ZONE_COLOR[zone], 3, 22, 0.7)
			damageNumber(pos + Vector3.new(0, 2, 0), p.dmg)
			cameraKick(0.6)
			Sound.play("Hit", pos)
		end
	end)
end

local function onBreak(p: any)
	local pos = p.pos + Vector3.new(0, 2.5, 0)
	local near = root() and ((root() :: BasePart).Position - p.pos).Magnitude < 40
	shockwave(p.pos + Vector3.new(0, 0.6, 0), ZONE_COLOR[p.zone] or Color3.new(1, 1, 1), string.find(p.kind or "", "Big") and 16 or 10)
	shardSpray(pos, ZONE_COLOR[p.zone] or Color3.new(1, 1, 1), 14, 34, 1.1)
	if near then
		cameraKick(1.6)
	end
	sparks(pos, ZONE_COLOR[p.zone] or Color3.new(1, 1, 1), 26, 26)
	-- flying chunks
	for i = 1, 7 do
		local s = Instance.new("Part")
		s.Size = Vector3.new(0.6, 0.9, 0.6) * (0.6 + math.random() * 0.8)
		s.Color = ZONE_COLOR[p.zone] or Color3.new(1, 1, 1)
		s.Material = Enum.Material.Glass
		s.CanCollide = false
		s.CanQuery = false
		s.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		s.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 30, 18 + math.random() * 14, (math.random() - 0.5) * 30)
		s.Parent = workspace
		Debris:AddItem(s, 1.2)
		task.delay(0.7, function()
			if s.Parent then
				Theme.tween(s, 0.4, { Transparency = 1, Size = Vector3.zero })
			end
		end)
	end
	if root() and (root() :: BasePart).Position - p.pos ~= Vector3.zero and ((root() :: BasePart).Position - p.pos).Magnitude < 60 then
		Sound.play("Break", pos)
	end
end

local function onGain(p: any)
	local color = ZONE_COLOR[p.zone] or Color3.new(1, 1, 1)
	if p.units > 0 then
		collectShards(p.pos, color, math.clamp(p.units, 3, 8))
		task.delay(0.5, function()
			Hud.floatText(`+{p.units} crystals`, color, UDim2.fromScale(0.5, 0.44))
			Hud.pulseBag()
			Sound.play("Collect")
		end)
	end
	if p.lost and p.lost > 0 then
		Hud.toast("Backpack full - some crystals were left behind. Sell!", "bad")
	end
end

-- Pop-in animation when a crystal (re)spawns.
local function onCrystalAdded(m: Instance)
	if not m:IsA("Model") then
		return
	end
	local model = m :: Model
	task.defer(function()
		if not model.Parent then
			return
		end
		if model:GetAttribute("Punching") then
			return
		end
		model:SetAttribute("Punching", true) -- no hit punch while it pops in
		restOf(model)
		local t0 = os.clock()
		while model.Parent do
			local t = math.min(1, (os.clock() - t0) / 0.45)
			local s = 1 + 2.70158 * (t - 1) ^ 3 + 1.70158 * (t - 1) ^ 2 -- back-out
			scaleModel(model, if t >= 1 then 1 else math.max(0.05, s))
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		model:SetAttribute("Punching", nil)
	end)
end

function Mining.start()
	mineRemote = Remotes.get("Mine")
	State.onFx("Hit", onHit)
	State.onFx("Break", onBreak)
	State.onFx("Gain", onGain)
	CollectionService:GetInstanceAddedSignal("Crystal"):Connect(onCrystalAdded)

	-- tool activation (mouse click, tap, gamepad trigger)
	local function hookTool(t: Instance)
		if t:IsA("Tool") and t.Name == "Rift Pick" then
			t.Activated:Connect(function()
				holding = true
				swing(true)
			end)
			t.Deactivated:Connect(function()
				holding = false
			end)
			t.Unequipped:Connect(function()
				holding = false
			end)
		end
	end
	local function hookChar(char: Model)
		char.ChildAdded:Connect(hookTool)
		for _, c in char:GetChildren() do
			hookTool(c)
		end
	end
	-- the default hotbar is hidden, so the pick is always in hand
	local function autoEquip(char: Model)
		hookChar(char)
		task.delay(1, ensureTool)
	end
	player.CharacterAdded:Connect(autoEquip)
	if player.Character then
		autoEquip(player.Character)
	end
	local bp = player:WaitForChild("Backpack")
	bp.ChildAdded:Connect(function() end)

	-- clicking/tapping a crystal works even without the tool equipped
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if tool() then
				return -- the tool's Activated handles it
			end
			local hit = mouse.Target
			if hit and hit.Name == "Hitbox" and hit.Parent and CollectionService:HasTag(hit.Parent, "Crystal") then
				swing(true)
			end
		end
	end)

	-- hold-to-mine and auto mine
	RunService.Heartbeat:Connect(function()
		if (holding and tool()) or Hud.autoMine then
			swing(holding)
		end
		-- fade out idle hp bars
		local now = os.clock()
		for model, e in hpBars do
			if not model.Parent or now - e.t > 2.2 then
				e.gui:Destroy()
				hpBars[model] = nil
			end
		end
	end)
	Hud.onAutoMine(function(on)
		if on then
			ensureTool()
		end
	end)
end

return Mining
