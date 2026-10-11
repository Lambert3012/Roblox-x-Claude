--!strict
-- Return hooks on the HUD: the DAILY button (badge while a reward is waiting, opens once by itself
-- after joining) and the playtime gift chip counting down to a free exclusive creature.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Stats = require(ReplicatedStorage.Shared.Logic.Stats)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Theme = require(script.Parent.Parent.UI.Theme)
local Hud = require(script.Parent.Parent.UI.Hud)
local Menus = require(script.Parent.Parent.UI.Menus)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Rewards = {}

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	if s >= 3600 then
		return string.format("%dh %02dm", s // 3600, (s % 3600) // 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

function Rewards.start()
	local holder = new("Frame", { Name = "Rewards", Size = UDim2.fromOffset(210, 150), Position = UDim2.new(1, -18, 0.5, 112), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Parent = Hud.gui })
	Theme.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Right).Parent = holder

	-- DAILY button (same painted style as AUTO / HOME)
	local daily = new("ImageButton", { Name = "Daily", Size = UDim2.fromOffset(170, 62), BackgroundTransparency = 1, Image = Theme.Icons.hud_btn_grey, ImageColor3 = Color3.fromRGB(255, 214, 110), LayoutOrder = 1, Parent = holder })
	local sc = new("UIScale", { Parent = daily })
	Theme.icon("star", UDim2.fromOffset(54, 54), daily, { Position = UDim2.new(0, 6, 0.5, -2), AnchorPoint = Vector2.new(0, 0.5), ZIndex = 3 })
	local dailyLabel = Theme.text({ Size = UDim2.new(1, -74, 0.62, 0), Position = UDim2.new(0, 62, 0.5, -3), AnchorPoint = Vector2.new(0, 0.5), Text = "DAILY", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 3, MaxSize = 28, ZIndex = 3, Parent = daily })
	local badge = new("Frame", { Name = "Badge", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -8, 0, -8), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = C.red, Visible = false, ZIndex = 6, Parent = daily })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	Theme.stroke(3).Parent = badge
	Theme.text({ Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), Text = "!", Stroke = 1.8, MaxSize = 18, ZIndex = 7, Parent = badge })
	daily.MouseEnter:Connect(function()
		Theme.tween(sc, 0.2, { Scale = 1.06 }, Enum.EasingStyle.Back)
	end)
	daily.MouseLeave:Connect(function()
		Theme.tween(sc, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	daily.Activated:Connect(function()
		Menus.open("Daily")
	end)

	-- playtime gift chip: portrait + countdown to a free exclusive creature
	local gift = Economy.PLAYTIME_GIFT
	local def = Creatures.ById[gift.id]
	local chip = Theme.glass({ Name = "Gift", Size = UDim2.fromOffset(210, 70), Radius = 20, LayoutOrder = 2, Parent = holder })
	local glow = new("Frame", { Size = UDim2.fromOffset(60, 60), Position = UDim2.fromOffset(6, 5), BackgroundColor3 = Creatures.RARITY_COLOR[def.rarity], BackgroundTransparency = 0.5, Parent = chip })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = glow })
	local portrait = Theme.creatureIcon(gift.id, UDim2.fromOffset(64, 64), chip)
	portrait.Position = UDim2.fromOffset(4, 3)
	Theme.text({ Size = UDim2.new(1, -82, 0, 24), Position = UDim2.fromOffset(74, 8), Text = `FREE {string.upper(def.name)}`, TextColor3 = C.coin, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.4, MaxSize = 20, Parent = chip })
	local giftTime = Theme.text({ Size = UDim2.new(1, -82, 0, 26), Position = UDim2.fromOffset(74, 34), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.4, MaxSize = 24, Parent = chip })
	chip.Visible = false
	Hud.onLayout(function(compact)
		-- phones: DAILY joins the right button column, the gift chip moves up next to the level bar
		daily.Parent = if compact then Hud.side else holder
		daily.LayoutOrder = if compact then 3 else 1
		holder.AnchorPoint = Vector2.new(1, 0)
		holder.Position = if compact then UDim2.new(1, -346, 0, 12) else UDim2.new(1, -18, 0.5, 112)
	end)
	-- in a dive on phones that top spot belongs to the relic chips
	local function diveHide()
		holder.Visible = not (Hud.compact and player:GetAttribute("DiveRun") ~= nil)
	end
	player:GetAttributeChangedSignal("DiveRun"):Connect(diveHide)
	Hud.onLayout(diveHide)

	-- playtime ticks on the server every 15 s; interpolate locally between updates
	local baseTime, baseClock = 0, os.clock()
	local autoOpened = false
	State.onChanged(function(data)
		baseTime, baseClock = data.playtime or 0, os.clock()
		chip.Visible = not data.gifts[gift.id]
		local can = Stats.daily(data, workspace:GetServerTimeNow())
		if can and not badge.Visible then
			Theme.tween(sc, 0.4, { Scale = 1.15 }, Enum.EasingStyle.Back)
			task.delay(0.4, function()
				Theme.tween(sc, 0.3, { Scale = 1 })
			end)
		end
		badge.Visible = can
		-- pop the daily rewards open once per session, after the loading screen
		if can and not autoOpened then
			autoOpened = true
			task.delay(4, function()
				if not Menus.isOpen() then
					Menus.open("Daily")
				end
			end)
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		local data = State.data
		if not data then
			return
		end
		local left = gift.seconds - (baseTime + (os.clock() - baseClock))
		giftTime.Text = left > 0 and clock(left) or "Arriving..."
		local can, _, untilNext = Stats.daily(data, workspace:GetServerTimeNow())
		dailyLabel.Text = can and "DAILY" or clock(untilNext)
		badge.Visible = can
	end)

	State.onFx("DailyClaimed", function(p)
		Sound.play("Deliver")
		if not p.pet then
			local parts = {}
			if p.coins > 0 then
				table.insert(parts, `+{Theme.fmt(p.coins)} coins`)
			end
			if p.egg then
				table.insert(parts, `+{p.eggs} {p.egg} Egg`)
			end
			Hud.banner(`DAY {p.day} REWARD!`, table.concat(parts, "  "), Color3.fromRGB(240, 170, 40), p.egg and "egg" or "coin")
			if p.coins > 0 then
				Hud.flyCoins(12)
			end
		end
	end)
	State.onFx("Gift", function(p)
		local d = Creatures.ById[p.id]
		Hud.banner("PLAYTIME GIFT!", `Thanks for playing - {d.name} joined your team!`, Creatures.RARITY_COLOR[d.rarity], "star")
	end)
end

return Rewards
