--!strict
-- Moment-to-moment excitement: sprint (button + Shift), the combo meter, lucky-crystal alerts,
-- drop popups and rainbow crystal color cycling.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Juice = {}

local sprinting = false
local sprintBtn: ImageButton
local function setSprint(on: boolean)
	if on == sprinting then
		return
	end
	sprinting = on
	Remotes.get("Sprint"):FireServer(on)
	if sprintBtn then
		(sprintBtn:FindFirstChild("Label") :: TextLabel).Text = on and "SPRINT ON" or "SPRINT"
		sprintBtn.ImageColor3 = on and Color3.fromRGB(150, 255, 170) or Color3.new(1, 1, 1)
	end
	local cam = workspace.CurrentCamera
	Theme.tween(cam, 0.35, { FieldOfView = on and 80 or 70 })
end

-- combo meter ------------------------------------------------------------------------------------

local comboFrame: Frame
local comboText: TextLabel
local comboFill: Frame
local comboT = 0
local comboN = 0

local function buildCombo()
	comboFrame = new("Frame", { Name = "Combo", Size = UDim2.fromOffset(260, 70), Position = UDim2.new(0.5, 0, 1, -150), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Visible = false, Parent = Hud.gui })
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
	-- sprint button above AUTO/HOME
	local side = Hud.gui:WaitForChild("Side") :: Frame
	side.Size = UDim2.fromOffset(170, 220)
	sprintBtn = new("ImageButton", { Name = "Sprint", Size = UDim2.fromOffset(170, 62), BackgroundTransparency = 1, Image = Theme.Icons.hud_btn_grey, LayoutOrder = 0, Parent = side })
	Theme.icon("upgrade", UDim2.fromOffset(50, 50), sprintBtn, { Position = UDim2.new(0, 8, 0.5, -2), AnchorPoint = Vector2.new(0, 0.5), ZIndex = 3 })
	Theme.text({ Name = "Label", Size = UDim2.new(1, -74, 0.62, 0), Position = UDim2.new(0, 62, 0.5, -3), AnchorPoint = Vector2.new(0, 0.5), Text = "SPRINT", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 3, MaxSize = 26, ZIndex = 3, Parent = sprintBtn })
	sprintBtn.Activated:Connect(function()
		setSprint(not sprinting)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			setSprint(not sprinting)
		end
	end)
	player.CharacterAdded:Connect(function()
		sprinting = not sprinting
		setSprint(not sprinting)
	end)

	State.onFx("Hit", onHit)
	State.onFx("Gain", onGain)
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
