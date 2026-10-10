--!strict
-- Moment-to-moment excitement: sprint (button + Shift), the combo meter, lucky-crystal alerts,
-- drop popups and rainbow crystal color cycling.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Juice = {}

-- combo meter ------------------------------------------------------------------------------------

local comboFrame: Frame
local comboText: TextLabel
local comboFill: Frame
local comboT = 0
local comboN = 0

local function buildCombo()
	comboFrame = new("Frame", { Name = "Combo", Size = UDim2.fromOffset(260, 70), Position = UDim2.new(0.5, 0, 1, -168), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Visible = false, Parent = Hud.gui })
	comboText = Theme.text({ Size = UDim2.new(1, 0, 0, 44), Text = "COMBO x1", TextColor3 = C.coin, Stroke = 3.5, MaxSize = 40, Parent = comboFrame })
	new("UIScale", { Parent = comboText })
	comboFill = Theme.bar(comboFrame, UDim2.new(0.8, 0, 0, 12), UDim2.new(0.1, 0, 0, 50), Color3.fromRGB(255, 214, 90), Color3.fromRGB(255, 110, 60))
end

local function onHit(p: any)
	if p.by ~= player.UserId or p.pet then
		return
	end
	comboN = p.combo or 0
	comboT = os.clock()
	if comboN >= 3 then
		comboFrame.Visible = true
		local mul = 1 + math.min(comboN, 40) / 20
		comboText.Text = string.format("COMBO x%.1f", mul)
		comboText.TextColor3 = comboN >= 30 and Color3.fromRGB(255, 110, 200) or (comboN >= 15 and Color3.fromRGB(255, 150, 60) or C.coin)
		local sc = comboText:FindFirstChildOfClass("UIScale") :: UIScale
		sc.Scale = 1.25
		Theme.tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		if comboN % 10 == 0 then
			Hud.toast(`{comboN} HIT COMBO!`, "gold")
		end
	end
end

-- drops + lucky ------------------------------------------------------------------------------------

local function onGain(p: any)
	if p.lucky == "Rainbow" then
		Hud.banner("RAINBOW CRYSTAL!", "x25 crystal value!", Color3.fromRGB(220, 90, 255), "gem")
	elseif p.lucky == "Golden" then
		Hud.toast("GOLDEN crystal - x5 value!", "gold")
	end
	local d = p.drop
	if d then
		if d.egg then
			Hud.banner("EGG DROP!", "A " .. d.egg .. " Egg dropped - hatch it at your Incubator!", C.green, "egg")
			Sound.play("Reveal")
		elseif d.coins then
			Hud.flyCoins(10)
			Hud.floatText(`COIN BURST +{Theme.fmt(d.coins)}`, C.coin, UDim2.fromScale(0.5, 0.38))
		end
	end
end

function Juice.start()
	buildCombo()
	-- always-fast movement: a slightly wider field of view sells the speed
	workspace.CurrentCamera.FieldOfView = 76

	State.onFx("Hit", onHit)
	State.onFx("Gain", onGain)
	-- Rift Meter: a glowing bar above the navigation that fills while you mine
	local meterHolder = new("Frame", { Name = "RiftMeter", Size = UDim2.fromOffset(470, 34), Position = UDim2.new(0.5, 0, 1, -122), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Parent = Hud.gui })
	local meterFill, meterBg = Theme.bar(meterHolder, UDim2.new(1, -60, 0, 18), UDim2.new(0, 50, 0.5, -9), Color3.fromRGB(200, 90, 255), Color3.fromRGB(80, 220, 255))
	local meterIcon = Theme.icon("rebirth", UDim2.fromOffset(48, 48), meterHolder, { Position = UDim2.new(0, 0, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), ZIndex = 3 })
	local meterText = Theme.text({ Size = UDim2.new(1, -60, 0, 18), Position = UDim2.new(0, 50, 0.5, -9), Text = "RIFT METER", Stroke = 2, MaxSize = 14, ZIndex = 5, Parent = meterHolder })
	local surgeCC: ColorCorrectionEffect? = nil
	local function updateMeter()
		local m = player:GetAttribute("RiftMeter") or 0
		Theme.tween(meterFill, 0.25, { Size = UDim2.fromScale(math.clamp(m / 100, 0, 1), 1) })
		if not player:GetAttribute("SurgeEnds") then
			meterText.Text = m >= 80 and "RIFT METER - ALMOST!" or "RIFT METER"
		end
	end
	player:GetAttributeChangedSignal("RiftMeter"):Connect(updateMeter)
	local _ = meterBg
	State.onFx("SurgeStart", function(p)
		Hud.banner("RIFT SURGE!", "x3 damage · crits · chain breaks!", Color3.fromRGB(170, 70, 255), "rebirth")
		Sound.play("RiftStart")
		local cam = workspace.CurrentCamera
		local cc = Instance.new("ColorCorrectionEffect")
		cc.TintColor = Color3.fromRGB(235, 200, 255)
		cc.Saturation = 0.2
		cc.Contrast = 0.1
		cc.Parent = cam
		surgeCC = cc
		Theme.tween(cam, 0.4, { FieldOfView = 84 })
		-- glowing aura on the character
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local aura: Instance? = nil
		if root then
			local att = Instance.new("Attachment")
			att.Name = "SurgeAura"
			att.Parent = root
			local pe = Instance.new("ParticleEmitter")
			pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			pe.Color = ColorSequence.new(Color3.fromRGB(220, 120, 255), Color3.fromRGB(120, 230, 255))
			pe.LightEmission = 1
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
			pe.Lifetime = NumberRange.new(0.5, 1)
			pe.Rate = 60
			pe.Speed = NumberRange.new(3, 7)
			pe.SpreadAngle = Vector2.new(180, 180)
			pe.Parent = att
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(200, 110, 255)
			l.Range = 18
			l.Brightness = 2
			l.Parent = att
			aura = att
		end
		task.spawn(function()
			local ends = os.clock() + p.duration
			while os.clock() < ends do
				local left = ends - os.clock()
				meterText.Text = string.format("RIFT SURGE  %ds", math.ceil(left))
				meterFill.Size = UDim2.fromScale(left / p.duration, 1)
				meterIcon.Rotation += 6
				task.wait(0.05)
			end
			meterText.Text = "RIFT METER"
			meterIcon.Rotation = 0
			Theme.tween(cam, 0.6, { FieldOfView = 76 })
			if surgeCC then
				surgeCC:Destroy()
				surgeCC = nil
			end
			if aura then
				aura:Destroy()
			end
			updateMeter()
		end)
	end)
	-- chain lightning between crystals
	State.onFx("Chain", function(p)
		local a = Instance.new("Part")
		a.Anchored = true
		a.CanCollide = false
		a.CanQuery = false
		a.Transparency = 1
		a.Size = Vector3.one
		a.CFrame = CFrame.new(p.from + Vector3.new(0, 3, 0))
		a.Parent = workspace
		local b = a:Clone()
		b.CFrame = CFrame.new(p.to + Vector3.new(0, 3, 0))
		b.Parent = workspace
		local a0 = Instance.new("Attachment")
		a0.Parent = a
		local a1 = Instance.new("Attachment")
		a1.Parent = b
		for k = 1, 2 do
			local beam = Instance.new("Beam")
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = k == 1 and 1.2 or 0.4
			beam.Width1 = k == 1 and 1.2 or 0.4
			beam.CurveSize0 = math.random(-6, 6)
			beam.CurveSize1 = math.random(-6, 6)
			beam.Segments = 20
			beam.LightEmission = 1
			beam.FaceCamera = true
			beam.Color = ColorSequence.new(k == 1 and Color3.fromRGB(200, 110, 255) or Color3.new(1, 1, 1))
			beam.Parent = a
		end
		game:GetService("Debris"):AddItem(a, 0.35)
		game:GetService("Debris"):AddItem(b, 0.35)
	end)
	State.onFx("RushStart", function(p)
		Hud.banner("CRYSTAL RUSH!", `Instant respawns + x2 value for {p.duration}s!`, Color3.fromRGB(60, 200, 255), "gem")
		Sound.play("RiftStart")
	end)
	State.onFx("RushEnd", function()
		Hud.toast("Crystal Rush is over - next one soon!", "info")
	end)
	-- rush timer chip under the zone label
	local rushChip = Theme.glass({ Size = UDim2.fromOffset(230, 40), Position = UDim2.new(1, -84, 0, 142), AnchorPoint = Vector2.new(1, 0), Color = Color3.fromRGB(30, 110, 170), Radius = 20, Parent = Hud.gui })
	local rushText = Theme.text({ Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), Text = "", Stroke = 2, MaxSize = 20, Parent = rushChip })
	rushChip.Visible = false
	task.spawn(function()
		while true do
			local now = workspace:GetServerTimeNow()
			local ends = workspace:GetAttribute("RushEnds")
			local nxt = workspace:GetAttribute("RushNext")
			if ends and ends > now then
				rushChip.Visible = true
				rushText.Text = string.format("CRYSTAL RUSH  %ds", math.ceil(ends - now))
				rushText.TextColor3 = Color3.fromRGB(150, 240, 255)
			elseif nxt and nxt > now and nxt - now < 60 then
				rushChip.Visible = true
				rushText.Text = string.format("Rush in %ds", math.ceil(nxt - now))
				rushText.TextColor3 = Color3.new(1, 1, 1)
			else
				rushChip.Visible = false
			end
			task.wait(0.25)
		end
	end)
	State.onFx("LuckySpawn", function(p)
		Hud.toast("A RAINBOW CRYSTAL appeared" .. (p.zone == "Meadow" and " in the Crystal Mines!" or "!"), "pink")
	end)

	-- rainbow parts cycle colors; combo meter fades out
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		local col = Color3.fromHSV((t * 0.25) % 1, 0.55, 1)
		for _, p in CollectionService:GetTagged("RainbowPart") do
			(p :: BasePart).Color = col
		end
		if comboFrame.Visible then
			local left = 1 - (t - comboT) / 1.4
			comboFill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
			if left <= 0 then
				comboFrame.Visible = false
			end
		end
	end)
end

return Juice
