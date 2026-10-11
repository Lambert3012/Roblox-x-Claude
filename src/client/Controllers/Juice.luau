--!strict
-- Moment-to-moment excitement: sprint (button + Shift), the combo meter, lucky-crystal alerts,
-- drop popups and rainbow crystal color cycling.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PetFollow = require(script.Parent.PetFollow)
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

-- creature level-up ------------------------------------------------------------------------------

local MILESTONE = { [5] = true, [10] = true, [15] = true, [20] = true, [25] = true }

-- A "LEVEL UP!" card rises over the creature that levelled, with a ring of sparkles around it.
-- Milestone levels also get a full banner; small levels only the in-world burst (they come often).
local function onPetLevel(p: any)
	local Creatures = require(ReplicatedStorage.Shared.Config.Creatures) :: any
	local def = Creatures.ById[p.id]
	local name = def and def.name or p.id
	Sound.play("LevelUp")
	local model = p.slot and PetFollow.modelFor(player, p.slot)
	local anchor = model and model.PrimaryPart or (model and model:FindFirstChildWhichIsA("BasePart", true))
	if anchor then
		local maxed = p.level >= 25
		local col = maxed and Color3.fromRGB(255, 110, 190) or Color3.fromRGB(110, 210, 255)
		local bb = new("BillboardGui", { Size = UDim2.fromOffset(190, 70), StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 200, Adornee = anchor, Parent = anchor })
		local t1 = Theme.text({ Size = UDim2.new(1, 0, 0, 38), Text = maxed and "MAX LEVEL!" or "LEVEL UP!", TextColor3 = col, Stroke = 3, MaxSize = 34, Parent = bb })
		local t2 = Theme.text({ Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 38), Text = `Lv {p.level}`, TextColor3 = Color3.new(1, 1, 1), Stroke = 2.5, MaxSize = 26, Parent = bb })
		local scale = new("UIScale", { Scale = 0.2, Parent = bb })
		Theme.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		Theme.tween(bb, 1.6, { StudsOffsetWorldSpace = Vector3.new(0, 6, 0) }, Enum.EasingStyle.Quad)
		task.delay(1.1, function()
			Theme.tween(t1, 0.5, { TextTransparency = 1 })
			Theme.tween(t2, 0.5, { TextTransparency = 1 })
			for _, st in bb:GetDescendants() do
				if st:IsA("UIStroke") then
					Theme.tween(st, 0.5, { Transparency = 1 })
				end
			end
		end)
		game:GetService("Debris"):AddItem(bb, 1.8)
		-- sparkle ring + upward streaks
		local att = new("Attachment", { Parent = anchor })
		local burst = new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(col, Color3.new(1, 1, 1)),
			LightEmission = 0.6,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.6, 1.1),
			Speed = NumberRange.new(5, 9),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 6, 0),
			Drag = 3,
			Rate = 0,
			Parent = att,
		})
		burst:Emit(maxed and 60 or 30)
		game:GetService("Debris"):AddItem(att, 1.5)
	end
	if MILESTONE[p.level] then
		Hud.banner(`{string.upper(name)} LV {p.level}!`, `+{(p.level - 1) * 4}% to all its bonuses`, Color3.fromRGB(70, 160, 255), "star")
	else
		Hud.toast(`{name} reached level {p.level}!`, "good")
	end
end

function Juice.start()
	buildCombo()
	State.onFx("PetLevel", onPetLevel)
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
	-- Crystal Titan: boss bar at the top of the screen while it is alive
	local boss = Theme.glass({ Name = "TitanBar", Size = UDim2.fromOffset(560, 74), Position = UDim2.new(0.5, 0, 0, 12), AnchorPoint = Vector2.new(0.5, 0), Color = Color3.fromRGB(70, 30, 110), Radius = 22, Parent = Hud.gui })
	boss.Visible = false
	Theme.icon("gem", UDim2.fromOffset(64, 64), boss, { Position = UDim2.fromOffset(-14, 4), ZIndex = 3 })
	local bossTitle = Theme.text({ Size = UDim2.new(1, -150, 0, 28), Position = UDim2.fromOffset(56, 6), Text = "CRYSTAL TITAN", TextColor3 = Color3.fromRGB(255, 190, 250), TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.5, MaxSize = 26, Parent = boss })
	local bossTime = Theme.text({ Size = UDim2.fromOffset(110, 28), Position = UDim2.new(1, -14, 0, 6), AnchorPoint = Vector2.new(1, 0), Text = "", TextXAlignment = Enum.TextXAlignment.Right, Stroke = 2, MaxSize = 22, Parent = boss })
	local bossFill = Theme.bar(boss, UDim2.new(1, -76, 0, 22), UDim2.new(0, 56, 0, 40), Color3.fromRGB(255, 110, 220), Color3.fromRGB(120, 220, 255))
	local _ = bossTitle
	task.spawn(function()
		while true do
			local hp = workspace:GetAttribute("TitanHP")
			local ends = workspace:GetAttribute("TitanEnds")
			if hp and ends and not game:GetService("Players").LocalPlayer:GetAttribute("DiveRun") then
				boss.Visible = true
				Theme.tween(bossFill, 0.2, { Size = UDim2.fromScale(math.clamp(hp, 0, 1), 1) })
				bossTime.Text = string.format("%ds", math.max(0, math.ceil(ends - workspace:GetServerTimeNow())))
			else
				boss.Visible = false
			end
			task.wait(0.15)
		end
	end)
	State.onFx("TitanSpawn", function()
		if game:GetService("Players").LocalPlayer:GetAttribute("DiveRun") then
			Hud.toast("A Crystal Titan rose in the Crystal Mines!", "pink")
			return
		end
		Hud.banner("CRYSTAL TITAN!", "A titan rose in the Crystal Mines - mine it together!", Color3.fromRGB(200, 80, 220), "gem")
		Sound.play("RiftStart")
	end)
	State.onFx("TitanReward", function(p)
		local rankText = p.rank == 1 and "TOP MINER!" or ("#" .. p.rank .. " of " .. p.players)
		Hud.banner("TITAN SHATTERED!", `{rankText}  +{Theme.fmt(p.coins)} coins` .. (p.egg and "  +1 egg" or ""), Color3.fromRGB(240, 170, 40), p.rank == 1 and "star" or "coin")
		Hud.flyCoins(12)
		Sound.play("Deliver")
	end)
	State.onFx("ExpeditionReturn", function(p)
		local Economy = require(ReplicatedStorage.Shared.Config.Economy) :: any
		local name = Economy.Expedition.SHAFTS[p.shaft].name
		Hud.banner("EXPEDITION BACK!", `{name}: +{Theme.fmt(p.coins)} coins` .. (p.egg and `  +1 {p.egg} Egg` or ""), Color3.fromRGB(70, 170, 150), p.egg and "egg" or "coin")
		Hud.flyCoins(10)
		Sound.play("Deliver")
	end)
	State.onFx("TitanDown", function(p)
		local cam = workspace.CurrentCamera
		task.spawn(function()
			for i = 1, 14 do
				cam.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * 2.5), math.rad((math.random() - 0.5) * 2.5), 0)
				task.wait()
			end
		end)
	end)
	State.onFx("TitanEscape", function()
		Hud.toast("The Crystal Titan escaped... be faster next time!", "bad")
	end)
	State.onFx("RushStart", function(p)
		if game:GetService("Players").LocalPlayer:GetAttribute("DiveRun") then
			return -- surface event, irrelevant down in a dive
		end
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
			-- rush is a surface event; the dive HUD owns the top of the screen
			local inDive = game:GetService("Players").LocalPlayer:GetAttribute("DiveRun") ~= nil
			if ends and ends > now and not inDive then
				rushChip.Visible = true
				rushText.Text = string.format("CRYSTAL RUSH  %ds", math.ceil(ends - now))
				rushText.TextColor3 = Color3.fromRGB(150, 240, 255)
			elseif nxt and nxt > now and nxt - now < 60 and not inDive then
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
