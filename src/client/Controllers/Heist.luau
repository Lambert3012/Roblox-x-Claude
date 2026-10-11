--!strict
-- Client side of the Rift Heist: HUD panel with timer/status, announcement banners, a guide beam to
-- your Delivery Pad while carrying, and feedback for grabs, tackles and deliveries.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer

local Heist = {}

local guideBeam: Beam? = nil
local guideAtt0: Attachment? = nil
local guideAtt1: Attachment? = nil

local function fmtTime(s: number): string
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function myPad(): Vector3?
	local plot = player:GetAttribute("Plot")
	for _, m in CollectionService:GetTagged("PlotSpot") do
		if m:GetAttribute("Plot") == plot and m:GetAttribute("Spot") == "Delivery" then
			return (m :: BasePart).Position
		end
	end
	return nil
end

local function setGuide(on: boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if on and root then
		local pad = myPad()
		if not pad then
			return
		end
		if not guideBeam then
			local a0 = Instance.new("Attachment")
			a0.Name = "HeistGuide"
			local target = Instance.new("Part")
			target.Name = "HeistGuideTarget"
			target.Anchored = true
			target.CanCollide = false
			target.CanQuery = false
			target.Transparency = 1
			target.Size = Vector3.one
			target.Parent = workspace
			local a1 = Instance.new("Attachment")
			a1.Parent = target
			local b = Instance.new("Beam")
			b.Attachment0 = a0
			b.Attachment1 = a1
			b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = 4
			b.TextureSpeed = 2
			b.Width0 = 1.6
			b.Width1 = 1.6
			b.FaceCamera = true
			b.LightEmission = 0.8
			b.Color = ColorSequence.new(Color3.fromRGB(255, 130, 210), Color3.fromRGB(130, 230, 255))
			b.Transparency = NumberSequence.new(0.25)
			b.CurveSize0 = 12
			b.CurveSize1 = -6
			b.Parent = a0
			guideBeam, guideAtt0, guideAtt1 = b, a0, a1
		end
		(guideAtt0 :: Attachment).Parent = root
		local tgt = (guideAtt1 :: Attachment).Parent :: BasePart
		tgt.CFrame = CFrame.new(pad + Vector3.new(0, 2, 0))
		;(guideBeam :: Beam).Enabled = true
	elseif guideBeam then
		guideBeam.Enabled = false
	end
end

local function hasBeacon(): boolean
	local d = State.data
	return d ~= nil and (d.buildings.Beacon or 0) >= 1
end

local function updatePanel()
	local panel = Hud.riftPanel
	if not panel then
		return
	end
	local state = workspace:GetAttribute("HeistState")
	local now = workspace:GetServerTimeNow()
	local inDive = player:GetAttribute("DiveRun") ~= nil -- the dive HUD owns the screen down there
	if state == "Active" and not inDive then
		panel.Visible = true
		local carrier = workspace:GetAttribute("HeistCarrier")
		local rare = workspace:GetAttribute("HeistRare")
		Hud.riftTitle.Text = rare and "RARE RIFT CARGO!" or "RIFT DELIVERY"
		if carrier == player.UserId then
			local pad = myPad()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local dist = pad and root and math.floor((pad - root.Position).Magnitude) or 0
			Hud.riftSub.Text = `You have it! Run home - {dist} studs`
		elseif carrier then
			local p = Players:GetPlayerByUserId(carrier)
			Hud.riftSub.Text = `{p and p.DisplayName or "Someone"} has it - tackle them!`
		else
			local ends = workspace:GetAttribute("HeistEndsAt") or now
			Hud.riftSub.Text = `Grab it on the hub ring!  {fmtTime(ends - now)}`
		end
	elseif state == "Idle" and hasBeacon() and not inDive then
		panel.Visible = true
		Hud.riftTitle.Text = "NEXT RIFT DELIVERY"
		Hud.riftSub.Text = `Opens in {fmtTime((workspace:GetAttribute("HeistNext") or now) - now)}`
	else
		panel.Visible = false
	end
	setGuide(state == "Active" and workspace:GetAttribute("HeistCarrier") == player.UserId)
end

function Heist.start()
	State.onFx("HeistStart", function(p)
		if player:GetAttribute("DiveRun") then
			return -- the cargo is on the hub; nothing to do while diving
		end
		Hud.banner(p.rare and "RARE RIFT CARGO!" or "RIFT DELIVERY INCOMING", "Grab the cargo on the hub ring!", p.rare and Color3.fromRGB(240, 170, 40) or Color3.fromRGB(220, 80, 190), "rebirth")
		Sound.play("RiftStart")
	end)
	State.onFx("HeistGrabbed", function(p)
		if p.userId == player.UserId then
			Hud.toast("You grabbed the Rift Cargo! Follow the beam home!", "pink")
		else
			Hud.toast(`{p.by} grabbed the Rift Cargo!`, "info")
		end
	end)
	State.onFx("Tackled", function(p)
		Hud.toast(`{p.by} tackled you - the cargo dropped!`, "bad")
		local cam = workspace.CurrentCamera
		task.spawn(function()
			for i = 1, 8 do
				cam.CFrame *= CFrame.new((math.random() - 0.5) * 0.6, (math.random() - 0.5) * 0.6, 0)
				task.wait(0.02)
			end
		end)
	end)
	State.onFx("TackleHit", function()
		Hud.toast("Tackle! Grab the cargo!", "good")
	end)
	State.onFx("Delivered", function(p)
		Hud.banner("DELIVERED!", (p.stored and "+1 " .. (p.egg == "RareRift" and "Rare Rift Egg" or "Rift Egg") .. "  ·  " or "") .. `+{Theme.fmt(p.coins)} coins`, Color3.fromRGB(80, 200, 120), "egg")
		Hud.flyCoins(10)
		Sound.play("Deliver")
		if not p.stored then
			Hud.toast("Egg storage full - hatch some eggs at your Incubator!", "bad")
		end
	end)
	State.onFx("HeistEnd", function(p)
		if p.reason == "delivered" and p.by and p.by ~= player.DisplayName then
			Hud.toast(`{p.by} delivered the Rift Cargo!`, "info")
		elseif p.reason == "timeout" then
			Hud.toast("The Rift closed - the cargo vanished.", "info")
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.2 then
			acc = 0
			updatePanel()
		end
	end)
end

return Heist
