--!strict
-- Permanent HUD: currencies, backpack, level, zone, bottom navigation, quest tracker, toasts and
-- reward popups. Scales with the screen so it works from phones to monitors.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Missions = require(Shared.Config.Missions)
local Stats = require(Shared.Logic.Stats)
local CreatureVisual = require(Shared.CreatureVisual)
local Theme = require(script.Parent.Theme)
local State = require(script.Parent.Parent.Controllers.State)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Hud = {}

local gui: any
Hud.menuOpener = nil :: ((string) -> ())?
Hud.autoMine = false
local autoChanged: { (boolean) -> () } = {}

function Hud.onAutoMine(fn: (boolean) -> ())
	table.insert(autoChanged, fn)
end

local function pill(parent: Instance, order: number, width: number): Frame
	local f = new("Frame", {
		Size = UDim2.fromOffset(width, 46),
		BackgroundColor3 = Color3.fromRGB(40, 30, 70),
		BackgroundTransparency = 0.15,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.corner(23).Parent = f
	Theme.stroke(3, Color3.fromRGB(20, 14, 40)).Parent = f
	return f
end

-- Toasts ----------------------------------------------------------------------------------------

local toastHolder: Frame
local TONES = { info = C.blue, good = C.green, bad = C.red, gold = C.coin, pink = C.pink }

function Hud.toast(text: string, tone: string?)
	local f = new("Frame", {
		Size = UDim2.fromOffset(420, 44),
		BackgroundColor3 = TONES[tone or "info"] or C.blue,
		Parent = toastHolder,
	})
	Theme.corner(14).Parent = f
	Theme.stroke(3).Parent = f
	Theme.text({ Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = text, Stroke = 2, MaxSize = 24, Parent = f })
	local scale = new("UIScale", { Scale = 0.6, Parent = f })
	Theme.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(2.6, function()
		Theme.tween(f, 0.3, { BackgroundTransparency = 1 })
		Theme.tween(scale, 0.3, { Scale = 0.8 })
		task.wait(0.3)
		f:Destroy()
	end)
end

-- Center banner for big moments (level up, mission complete, zone unlocked).
local bannerQueue: { { title: string, sub: string, color: Color3 } } = {}
local bannerBusy = false
local bannerFrame: Frame

Hud.bannersPaused = false
local function showNextBanner()
	if bannerBusy or Hud.bannersPaused or #bannerQueue == 0 then
		return
	end
	bannerBusy = true
	local b = table.remove(bannerQueue, 1) :: any
	local title = bannerFrame:FindFirstChild("Title") :: TextLabel
	local sub = bannerFrame:FindFirstChild("Sub") :: TextLabel
	title.Text = b.title
	sub.Text = b.sub
	bannerFrame.BackgroundColor3 = b.color
	bannerFrame.Visible = true
	local scale = bannerFrame:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.3
	Theme.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(2.2, function()
		Theme.tween(scale, 0.2, { Scale = 0 })
		task.wait(0.22)
		bannerFrame.Visible = false
		bannerBusy = false
		showNextBanner()
	end)
end

function Hud.pauseBanners(paused: boolean)
	Hud.bannersPaused = paused
	if not paused then
		showNextBanner()
	end
end

function Hud.banner(title: string, sub: string, color: Color3?)
	table.insert(bannerQueue, { title = title, sub = sub, color = color or C.purple })
	showNextBanner()
end

-- Floating "+N" text from a screen point (used for coins and crystals).
function Hud.floatText(text: string, color: Color3, at: UDim2?)
	local t = Theme.text({
		Size = UDim2.fromOffset(240, 40),
		Position = at or UDim2.fromScale(0.5, 0.42),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = text,
		TextColor3 = color,
		Stroke = 3,
		MaxSize = 34,
		Parent = gui,
	})
	Theme.tween(t, 1.1, { Position = (at or UDim2.fromScale(0.5, 0.42)) - UDim2.fromOffset(0, 70), TextTransparency = 1 })
	task.delay(1.15, function()
		t:Destroy()
	end)
end

-- Build ----------------------------------------------------------------------------------------

local refs: { [string]: any } = {}

local function navButton(parent: Instance, name: string, label: string, color: Color3, model: Model?, order: number)
	local b = Theme.button({ Name = name, Size = UDim2.fromOffset(78, 78), Color = color, Radius = 18, LayoutOrder = order, Parent = parent }, function()
		if Hud.menuOpener then
			Hud.menuOpener(name)
		end
	end)
	;(b:FindFirstChild("Label") :: TextLabel).Visible = false
	if model then
		local vp = Theme.viewport(model, UDim2.new(1, -10, 1, -22), b, 200, 1.7)
		vp.Position = UDim2.fromOffset(5, 2)
	end
	Theme.text({
		Size = UDim2.new(1, 4, 0, 22),
		Position = UDim2.new(0.5, 0, 1, -4),
		AnchorPoint = Vector2.new(0.5, 1),
		Text = label,
		Stroke = 2,
		MaxSize = 18,
		Parent = b,
	})
	local badge = new("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(24, 24),
		Position = UDim2.new(1, -4, 0, -6),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.red,
		Visible = false,
		Parent = b,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	Theme.stroke(2).Parent = badge
	Theme.text({ Name = "N", Size = UDim2.fromScale(1, 1), Text = "!", Stroke = 1.5, MaxSize = 16, Parent = badge })
	refs["nav_" .. name] = b
	return b
end

local function eggModel(color: Color3, accent: Color3): Model
	local m = Instance.new("Model")
	local e = Instance.new("Part")
	e.Shape = Enum.PartType.Ball
	e.Size = Vector3.new(2, 2.5, 2)
	e.Color = color
	e.Anchored = true
	e.Parent = m
	for i = -1, 1 do
		local band = Instance.new("Part")
		band.Shape = Enum.PartType.Cylinder
		band.Size = Vector3.new(0.18, 2.03 - math.abs(i) * 0.45, 2.03 - math.abs(i) * 0.45)
		band.CFrame = CFrame.new(0, i * 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2)
		band.Color = accent
		band.Material = Enum.Material.Neon
		band.Anchored = true
		band.Parent = m
	end
	return m
end

local function pickModel(): Model
	local m = Instance.new("Model")
	local handle = Instance.new("Part")
	handle.Size = Vector3.new(0.3, 3, 0.3)
	handle.Color = Color3.fromRGB(140, 95, 60)
	handle.CFrame = CFrame.Angles(0, 0, 0.6)
	handle.Anchored = true
	handle.Parent = m
	local head = Instance.new("Part")
	head.Size = Vector3.new(2.4, 0.45, 0.45)
	head.Color = Color3.fromRGB(120, 230, 255)
	head.Material = Enum.Material.Neon
	head.CFrame = CFrame.new(-0.8, 1.15, 0) * CFrame.Angles(0, 0, 0.6)
	head.Anchored = true
	head.Parent = m
	return m
end

local function arrowModel(): Model
	local m = Instance.new("Model")
	local shaft = Instance.new("Part")
	shaft.Size = Vector3.new(0.9, 1.6, 0.9)
	shaft.Color = Color3.fromRGB(110, 255, 140)
	shaft.Anchored = true
	shaft.Parent = m
	local head = Instance.new("WedgePart")
	head.Size = Vector3.new(0.9, 1.1, 1)
	head.CFrame = CFrame.new(0, 1.3, -0.5) * CFrame.Angles(0, 0, 0)
	head.Color = Color3.fromRGB(110, 255, 140)
	head.Anchored = true
	head.Parent = m
	local head2 = head:Clone()
	head2.CFrame = CFrame.new(0, 1.3, 0.5) * CFrame.Angles(0, math.pi, 0)
	head2.Parent = m
	return m
end

local function swirlModel(): Model
	local m = Instance.new("Model")
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.5, 0.5, 0.9)
		p.CFrame = CFrame.new(math.cos(a) * 1.2, math.sin(a) * 1.2, 0) * CFrame.Angles(0, 0, a)
		p.Color = Color3.fromRGB(255, 120, 220):Lerp(Color3.fromRGB(120, 240, 255), i / 11)
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.Parent = m
	end
	return m
end

local function bagModel(): Model
	local m = Instance.new("Model")
	local bag = Instance.new("Part")
	bag.Shape = Enum.PartType.Ball
	bag.Size = Vector3.new(2.2, 2, 1.8)
	bag.Color = Color3.fromRGB(190, 130, 80)
	bag.Material = Enum.Material.Fabric
	bag.Anchored = true
	bag.Parent = m
	local gem = Instance.new("Part")
	gem.Size = Vector3.new(0.6, 0.9, 0.6)
	gem.CFrame = CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0.78, 0)
	gem.Color = Color3.fromRGB(120, 240, 255)
	gem.Material = Enum.Material.Neon
	gem.Anchored = true
	gem.Parent = m
	return m
end

function Hud.build()
	gui = new("ScreenGui", {
		Name = "RiftRushHUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- Virtual canvas: a root frame of size 1/s scaled by s fills the screen exactly, so offsets below
	-- are designed for ~1280x760 and shrink/grow uniformly on every device.
	local screenGui = gui
	local root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = screenGui })
	local uiScale = new("UIScale", { Parent = root })
	gui = root :: any
	Hud.gui = root
	-- overlays (hatch reveal, loading) cover the whole screen including the top bar
	local overlayGui = new("ScreenGui", {
		Name = "RiftRushOverlay",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
		ScreenInsets = Enum.ScreenInsets.None,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local overlayRoot = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = overlayGui })
	local overlayScale = new("UIScale", { Parent = overlayRoot })
	Hud.overlay = overlayRoot
	local function rescale()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
		local sc = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.5, 1.25)
		uiScale.Scale = sc
		root.Size = UDim2.fromScale(1 / sc, 1 / sc)
		overlayScale.Scale = sc
		overlayRoot.Size = UDim2.fromScale(1 / sc, 1 / sc)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	Hud.uiScale = uiScale

	-- top left: currencies
	local tl = new("Frame", { Size = UDim2.fromOffset(300, 110), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 8).Parent = tl
	local coins = pill(tl, 1, 230)
	Theme.coinIcon(38, coins).Position = UDim2.fromOffset(4, 4)
	refs.coins = Theme.text({ Size = UDim2.new(1, -56, 1, -10), Position = UDim2.fromOffset(48, 5), Text = "0", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.coin, Stroke = 2, MaxSize = 30, Parent = coins })
	local bag = pill(tl, 2, 270)
	Theme.crystalIcon(40, bag).Position = UDim2.fromOffset(3, 3)
	local barBg = new("Frame", { Size = UDim2.new(1, -60, 0, 14), Position = UDim2.new(0, 48, 1, -18), BackgroundColor3 = Color3.fromRGB(20, 14, 40), Parent = bag })
	Theme.corner(7).Parent = barBg
	refs.bagFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.crystal, Parent = barBg })
	Theme.corner(7).Parent = refs.bagFill
	refs.bagText = Theme.text({ Size = UDim2.new(1, -60, 0, 24), Position = UDim2.fromOffset(48, 3), Text = "0 / 50", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 22, Parent = bag })
	refs.bag = bag

	-- top right: level + zone
	local tr = new("Frame", { Size = UDim2.fromOffset(250, 100), Position = UDim2.new(1, -12, 0, 8), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Parent = gui })
	local lvl = pill(tr, 1, 250)
	local star = new("Frame", { Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(-6, -3), BackgroundColor3 = C.purple, Rotation = 45, Parent = lvl })
	Theme.corner(10).Parent = star
	Theme.stroke(3).Parent = star
	refs.level = Theme.text({ Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(-6, -3), Text = "1", Stroke = 2, MaxSize = 26, Parent = lvl })
	local xpBg = new("Frame", { Size = UDim2.new(1, -66, 0, 14), Position = UDim2.new(0, 56, 1, -18), BackgroundColor3 = Color3.fromRGB(20, 14, 40), Parent = lvl })
	Theme.corner(7).Parent = xpBg
	refs.xpFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.pink, Parent = xpBg })
	Theme.corner(7).Parent = refs.xpFill
	refs.xpText = Theme.text({ Size = UDim2.new(1, -66, 0, 22), Position = UDim2.fromOffset(56, 3), Text = "Level 1", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 20, Parent = lvl })
	refs.zone = Theme.text({ Size = UDim2.fromOffset(250, 26), Position = UDim2.fromOffset(0, 54), Text = "Meadow Isles", TextXAlignment = Enum.TextXAlignment.Right, Stroke = 2, MaxSize = 22, Parent = tr })
	local settings = Theme.button({ Name = "Settings", Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, 0, 0, 86), AnchorPoint = Vector2.new(1, 0), Color = C.grey, Text = "", Parent = tr }, function()
		if Hud.menuOpener then
			Hud.menuOpener("Settings")
		end
	end)
	-- gear drawn with frames
	local gear = new("Frame", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.white, Parent = settings })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = gear })
	Theme.stroke(2).Parent = gear
	for k = 0, 3 do
		local tooth = new("Frame", { Size = UDim2.fromOffset(30, 7), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = k * 45, BackgroundColor3 = C.white, ZIndex = 0, Parent = settings })
		Theme.corner(2).Parent = tooth
	end
	local hole = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.grey, ZIndex = 3, Parent = settings })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = hole })

	-- bottom navigation
	local nav = new("Frame", { Name = "Nav", Size = UDim2.fromOffset(6 * 86, 84), Position = UDim2.new(0.5, 0, 1, -10), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom).Parent = nav
	navButton(nav, "Pets", "Pets", C.orange, CreatureVisual.build("Pebblit"), 1)
	navButton(nav, "Eggs", "Eggs", C.green, eggModel(Color3.fromRGB(150, 225, 110), Color3.fromRGB(255, 240, 140)), 2)
	navButton(nav, "Upgrades", "Upgrades", C.blue, arrowModel(), 3)
	navButton(nav, "Inventory", "Bag", Color3.fromRGB(200, 140, 90), bagModel(), 4)
	navButton(nav, "Island", "Island", C.pink, pickModel(), 5)
	navButton(nav, "Rebirth", "Rebirth", C.purple, swirlModel(), 6)
	refs.nav = nav

	-- right side action buttons: auto mine + home
	local side = new("Frame", { Name = "Side", Size = UDim2.fromOffset(120, 140), Position = UDim2.new(1, -12, 0.5, 40), AnchorPoint = Vector2.new(1, 0.5), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Right).Parent = side
	local auto: TextButton
	auto = Theme.button({ Name = "Auto", Size = UDim2.fromOffset(120, 54), Color = C.grey, Text = "AUTO MINE", TextSize = 20, LayoutOrder = 1, Parent = side }, function()
		Hud.autoMine = not Hud.autoMine
		Theme.setButton(auto, Hud.autoMine and "AUTO: ON" or "AUTO MINE", Hud.autoMine and C.green or C.grey)
		for _, fn in autoChanged do
			fn(Hud.autoMine)
		end
	end)
	Theme.button({ Name = "Home", Size = UDim2.fromOffset(120, 54), Color = C.orange, Text = "HOME", TextSize = 22, LayoutOrder = 2, Parent = side }, function()
		State.call("Travel", "Home")
	end)

	-- left side: quest tracker
	local quest = Theme.panel({ Name = "Quest", Size = UDim2.fromOffset(270, 104), Position = UDim2.new(0, 12, 0.5, -20), AnchorPoint = Vector2.new(0, 0.5), Color = Color3.fromRGB(40, 30, 70), Parent = gui })
	quest.BackgroundTransparency = 0.12
	Theme.text({ Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 6), Text = "QUEST", TextColor3 = C.coin, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 20, Parent = quest })
	refs.questText = Theme.text({ Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 28), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Font = Theme.FONT_BODY, Stroke = 1.5, MaxSize = 18, Parent = quest })
	local qBg = new("Frame", { Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 1, -24), BackgroundColor3 = Color3.fromRGB(20, 14, 40), Parent = quest })
	Theme.corner(8).Parent = qBg
	refs.questFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.coin, Parent = qBg })
	Theme.corner(8).Parent = refs.questFill
	refs.questProg = Theme.text({ Size = UDim2.fromScale(1, 1), Text = "", Stroke = 1.5, MaxSize = 14, ZIndex = 2, Parent = qBg })
	refs.quest = quest

	-- rift event panel (filled by the heist controller)
	local rift = Theme.panel({ Name = "Rift", Size = UDim2.fromOffset(270, 70), Position = UDim2.new(0, 12, 0.5, 74), AnchorPoint = Vector2.new(0, 0), Color = Color3.fromRGB(90, 40, 120), Parent = gui })
	rift.BackgroundTransparency = 0.1
	rift.Visible = false
	refs.riftTitle = Theme.text({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 6), Text = "RIFT DELIVERY", TextColor3 = C.pink, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 22, Parent = rift })
	refs.riftSub = Theme.text({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 36), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Font = Theme.FONT_BODY, Stroke = 1.5, MaxSize = 18, Parent = rift })
	Hud.riftPanel = rift
	Hud.riftTitle = refs.riftTitle
	Hud.riftSub = refs.riftSub

	-- toasts + banner
	toastHolder = new("Frame", { Size = UDim2.fromOffset(420, 200), Position = UDim2.new(0.5, 0, 0, 70), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center).Parent = toastHolder
	bannerFrame = Theme.panel({ Name = "Banner", Size = UDim2.fromOffset(460, 120), Position = UDim2.fromScale(0.5, 0.3), AnchorPoint = Vector2.new(0.5, 0.5), Color = C.purple, Parent = gui })
	bannerFrame.Visible = false
	bannerFrame.ZIndex = 20
	new("UIScale", { Parent = bannerFrame })
	Theme.text({ Name = "Title", Size = UDim2.new(1, -20, 0, 56), Position = UDim2.fromOffset(10, 8), Text = "", Stroke = 3, MaxSize = 46, ZIndex = 21, Parent = bannerFrame })
	Theme.text({ Name = "Sub", Size = UDim2.new(1, -20, 0, 36), Position = UDim2.fromOffset(10, 70), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 24, ZIndex = 21, Parent = bannerFrame })

	-- sell breakdown card
	local sell = Theme.panel({ Name = "SellCard", Size = UDim2.fromOffset(300, 160), Position = UDim2.new(0.5, 0, 0.62, 0), AnchorPoint = Vector2.new(0.5, 0.5), Color = Color3.fromRGB(255, 246, 220), Parent = gui })
	sell.Visible = false
	new("UIScale", { Parent = sell })
	local lines = new("Frame", { Size = UDim2.new(1, -24, 1, -20), Position = UDim2.fromOffset(12, 10), BackgroundTransparency = 1, Parent = sell })
	Theme.list(Enum.FillDirection.Vertical, 4).Parent = lines
	for i, key in { "title", "base", "pet", "rebirth", "total" } do
		refs["sell_" .. key] = Theme.text({
			Size = UDim2.new(1, 0, 0, i == 1 and 32 or (i == 5 and 34 or 22)),
			Text = "",
			TextColor3 = i == 5 and Color3.fromRGB(230, 150, 0) or C.ink,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = (i == 1 or i == 5) and Theme.FONT or Theme.FONT_BODY,
			MaxSize = i == 1 and 28 or (i == 5 and 30 or 20),
			LayoutOrder = i,
			Parent = lines,
		})
	end
	refs.sellCard = sell

	-- loading screen
	local loading = new("Frame", { Name = "Loading", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(60, 40, 110), ZIndex = 50, Parent = Hud.overlay })
	Theme.gradient(Color3.fromRGB(255, 140, 210), Color3.fromRGB(80, 60, 170), 90).Parent = loading
	Theme.text({ Size = UDim2.fromOffset(600, 90), Position = UDim2.fromScale(0.5, 0.42), AnchorPoint = Vector2.new(0.5, 0.5), Text = "RIFT RUSH", TextColor3 = C.coin, Stroke = 4, MaxSize = 80, ZIndex = 51, Parent = loading })
	refs.loadingText = Theme.text({ Size = UDim2.fromOffset(600, 40), Position = UDim2.fromScale(0.5, 0.55), AnchorPoint = Vector2.new(0.5, 0.5), Text = "Loading your island...", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 28, ZIndex = 51, Parent = loading })
	refs.loading = loading
	local dots = 0
	task.spawn(function()
		while loading.Parent and loading.Visible do
			dots = (dots + 1) % 4
			refs.loadingText.Text = "Loading your island" .. string.rep(".", dots)
			task.wait(0.4)
		end
	end)
end

local lastCoins: number? = nil

local function currentMission(data: any)
	for _, m in Missions do
		if not data.missions[m.id] then
			return m
		end
	end
	return nil
end
Hud.currentMission = currentMission

function Hud.update(data: any)
	if refs.loading.Visible then
		Theme.tween(refs.loading, 0.5, { BackgroundTransparency = 1 })
		for _, d in refs.loading:GetDescendants() do
			if d:IsA("TextLabel") then
				Theme.tween(d, 0.4, { TextTransparency = 1 })
			end
		end
		task.delay(0.55, function()
			refs.loading.Visible = false
		end)
	end
	refs.coins.Text = Theme.fmt(data.coins)
	if lastCoins and data.coins > lastCoins then
		local scale = refs.coins.Parent:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = refs.coins.Parent })
		scale.Scale = 1.12
		Theme.tween(scale, 0.25, { Scale = 1 })
	end
	lastCoins = data.coins
	local cap = Stats.capacity(data)
	local count = data.backpack.count
	refs.bagFill.Size = UDim2.fromScale(math.clamp(count / cap, 0, 1), 1)
	local full = count >= cap
	refs.bagText.Text = full and `FULL! {count} / {cap} - SELL!` or `{Theme.fmt(count)} / {Theme.fmt(cap)} crystals`
	refs.bagFill.BackgroundColor3 = full and C.red or C.crystal
	refs.bagText.TextColor3 = full and Color3.fromRGB(255, 200, 200) or C.white
	refs.level.Text = tostring(data.level)
	local need = Economy.xpForLevel(data.level)
	refs.xpFill.Size = UDim2.fromScale(math.clamp(data.xp / need, 0, 1), 1)
	refs.xpText.Text = `Level {data.level}  ·  {Theme.fmt(data.xp)}/{Theme.fmt(need)} XP`
	local m = currentMission(data)
	if m then
		local v = math.min(Stats.missionValue(data, m.stat), m.target)
		refs.questText.Text = m.text
		refs.questFill.Size = UDim2.fromScale(v / m.target, 1)
		refs.questProg.Text = `{Theme.fmt(v)} / {Theme.fmt(m.target)}   ·   +{Theme.fmt(m.coins)} coins`
	else
		refs.questText.Text = "All quests done - you are a Rift legend!"
		refs.questFill.Size = UDim2.fromScale(1, 1)
		refs.questProg.Text = ""
	end
	-- badges: stored eggs ready to hatch, rebirth available
	local stored = 0
	for _, n in data.eggs do
		stored += n
	end
	refs.nav_Eggs.Badge.Visible = stored > 0
	refs.nav_Eggs.Badge.N.Text = tostring(stored)
	refs.nav_Rebirth.Badge.Visible = data.level >= Economy.REBIRTH_LEVEL and Economy.rebirthPoints(data.runCoins) > 0
end

function Hud.setZone(name: string)
	refs.zone.Text = name
end

function Hud.showSell(b: any)
	refs.sell_title.Text = `{Theme.fmt(b.count)} crystals sold!`
	refs.sell_base.Text = `Base value: {Theme.fmt(b.base)} coins`
	refs.sell_pet.Text = `Creature bonus: +{Theme.fmt(b.petBonus)} coins`
	refs.sell_rebirth.Text = `Rebirth bonus: +{Theme.fmt(b.rebirthBonus)} coins`
	refs.sell_rebirth.Visible = b.rebirthBonus > 0
	refs.sell_total.Text = `Total: {Theme.fmt(b.total)} coins`
	local card = refs.sellCard :: Frame
	card.Size = UDim2.fromOffset(300, b.rebirthBonus > 0 and 170 or 146)
	card.Visible = true
	local scale = card:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.4
	Theme.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	local token = os.clock()
	card:SetAttribute("Token", token)
	task.delay(2.8, function()
		if card:GetAttribute("Token") == token then
			Theme.tween(scale, 0.2, { Scale = 0 })
			task.wait(0.2)
			if card:GetAttribute("Token") == token then
				card.Visible = false
			end
		end
	end)
end

function Hud.pulseBag()
	local bag = refs.bag :: Frame
	local scale = bag:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = bag })
	scale.Scale = 1.15
	Theme.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Elastic)
end

-- Screen position of the backpack pill (for crystals flying into it).
function Hud.bagScreenPos(): Vector2
	local bag = refs.bag :: Frame
	return bag.AbsolutePosition + bag.AbsoluteSize * Vector2.new(0.15, 0.5)
end

function Hud.isMobile(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Hud.start()
	Hud.build()
	State.onChanged(Hud.update)
	State.onFx("Toast", function(p)
		Hud.toast(p.text, p.tone)
	end)
	State.onFx("Sold", function(b)
		Hud.showSell(b)
		Hud.floatText(`+{Theme.fmt(b.total)}`, C.coin, UDim2.fromScale(0.5, 0.5))
	end)
	State.onFx("LevelUp", function(p)
		Hud.banner(`LEVEL {p.level}!`, `+{Theme.fmt(p.coins)} coins`, C.purple)
	end)
	State.onFx("Mission", function(p)
		Hud.banner("QUEST COMPLETE", `{p.text}  ·  +{Theme.fmt(p.coins)} coins`, Color3.fromRGB(240, 160, 40))
	end)
	State.onFx("ZoneUnlocked", function(p)
		Hud.banner("NEW ZONE!", p.name .. " is open", C.blue)
	end)
	State.onFx("BackpackFull", function()
		Hud.toast("Backpack full! Sell at a Sell Portal", "bad")
		Hud.pulseBag()
	end)
	State.onFx("Upgraded", function(p)
		local def = Economy.UpgradeById[p.id]
		Hud.toast(`{def.name} upgraded to level {p.level}!`, "good")
	end)
	State.onFx("Built", function(p)
		Hud.toast(`{Economy.Buildings[p.id].name} is now level {p.level}!`, "good")
	end)
	State.onFx("Collected", function(p)
		Hud.floatText(`+{Theme.fmt(p.coins)}`, C.coin)
	end)
	player:GetAttributeChangedSignal("Zone"):Connect(function()
		local z = player:GetAttribute("Zone")
		for _, def in Economy.Zones do
			if def.id == z then
				Hud.setZone(def.name)
			end
		end
	end)
	RunService.Heartbeat:Wait()
end

return Hud
