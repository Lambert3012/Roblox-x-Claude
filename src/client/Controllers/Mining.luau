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
			if ((m :: Model):GetPivot().Position - r.Position).Magnitude <= RANGE then
				return m :: Model
			end
		end
	end
	local best, bd = nil, RANGE
	for _, m in CollectionService:GetTagged("Crystal") do
		local d = ((m :: Model):GetPivot().Position - r.Position).Magnitude
		if d < bd then
			best, bd = m :: Model, d
		end
	end
	return best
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
	if data.backpack.count >= Stats.capacity(data) then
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
		-- the default Animate script plays a slash for a "toolanim" value
		local v = Instance.new("StringValue")
		v.Name = "toolanim"
		v.Value = "Slash"
		v.Parent = t
		Debris:AddItem(v, 0.2)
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
	if model:GetAttribute("Shaking") then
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
	shake(model)
	local zone = model:GetAttribute("Zone") or "Meadow"
	local pos = model:GetPivot().Position + Vector3.new(0, 2.5, 0)
	sparks(pos, ZONE_COLOR[zone], p.by == player.UserId and 10 or 4, 14)
	hpBar(model, p.hp, p.max)
	if p.by == player.UserId then
		damageNumber(pos + Vector3.new(0, 2, 0), p.dmg)
		Sound.play("Hit", pos)
	end
end

local function onBreak(p: any)
	local pos = p.pos + Vector3.new(0, 2.5, 0)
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
		local ok = pcall(function()
			model:ScaleTo(0.05)
		end)
		if not ok then
			return
		end
		local t0 = os.clock()
		while model.Parent do
			local t = math.min(1, (os.clock() - t0) / 0.45)
			local s = 1 + 2.70158 * (t - 1) ^ 3 + 1.70158 * (t - 1) ^ 2 -- back-out
			pcall(function()
				model:ScaleTo(math.max(0.05, s))
			end)
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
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
