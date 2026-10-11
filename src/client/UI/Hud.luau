--!strict
-- Permanent HUD: currencies, backpack, level, zone, bottom navigation, quest tracker, toasts, banners
-- and reward popups. Built on a virtual 1280x760 canvas that scales uniformly on every screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Dive = require(Shared.Config.Dive)
local Missions = require(Shared.Config.Missions)
local Stats = require(Shared.Logic.Stats)
local Theme = require(script.Parent.Theme)
local State = require(script.Parent.Parent.Controllers.State)
local Sound = require(script.Parent.Parent.Controllers.Sound)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Hud = {}

local gui: any
Hud.menuOpener = nil :: ((string) -> ())?
Hud.autoMine = false
local autoChanged: { (boolean) -> () } = {}
local refs: { [string]: any } = {}

-- compact = phone-sized screen; layout callbacks re-place widgets when it flips
Hud.compact = false
local layoutFns: { (boolean) -> () } = {}
function Hud.onLayout(fn: (boolean) -> ())
	table.insert(layoutFns, fn)
	task.spawn(fn, Hud.compact)
end

function Hud.onAutoMine(fn: (boolean) -> ())
	table.insert(autoChanged, fn)
end

local function pop(obj: GuiObject, amount: number?)
	local s = obj:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = obj })
	s.Scale = amount or 1.14
	Theme.tween(s, 0.45, { Scale = 1 }, Enum.EasingStyle.Elastic)
end

-- Toasts ----------------------------------------------------------------------------------------

local toastHolder: Frame
local TONES = { info = C.blue, good = C.green, bad = C.red, gold = C.coin, pink = C.pink }

function Hud.toast(text: string, tone: string?)
	local col = TONES[tone or "info"] or C.blue
	local holder = new("Frame", { Size = UDim2.fromOffset(440, 50), BackgroundTransparency = 1, Parent = toastHolder })
	local f = Theme.glass({ Size = UDim2.fromScale(1, 1), Radius = 16, Parent = holder })
	f.Position = UDim2.fromOffset(0, -30)
	f.BackgroundTransparency = 1
	local accent = new("Frame", { Size = UDim2.new(0, 8, 1, -14), Position = UDim2.fromOffset(9, 7), BackgroundColor3 = col, Parent = f })
	Theme.corner(4).Parent = accent
	local t = Theme.text({ Size = UDim2.new(1, -36, 1, -12), Position = UDim2.fromOffset(26, 6), Text = text, Stroke = 2, MaxSize = 22, TextXAlignment = Enum.TextXAlignment.Left, TextTransparency = 1, Parent = f })
	Theme.tween(f, 0.35, { Position = UDim2.new(), BackgroundTransparency = 0.12 }, Enum.EasingStyle.Back)
	Theme.tween(t, 0.3, { TextTransparency = 0 })
	task.delay(2.8, function()
		Theme.tween(f, 0.3, { Position = UDim2.fromOffset(0, -20), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		Theme.tween(t, 0.25, { TextTransparency = 1 })
		Theme.tween(accent, 0.25, { BackgroundTransparency = 1 })
		task.wait(0.32)
		holder:Destroy()
	end)
end

-- Moves the toast stack down while something else owns the top center (dive HUD).
function Hud.setToastTop(y: number)
	if toastHolder then
		toastHolder.Position = UDim2.new(0.5, 0, 0, y)
	end
end

function Hud.setBannerY(y: number)
	if refs.banner then
		refs.banner.Position = UDim2.fromScale(0.5, y)
	end
end

-- Banner -------------------------------------------------------------------------------------------

local bannerQueue: { { title: string, sub: string, color: Color3, icon: string? } } = {}
local bannerBusy = false
Hud.bannersPaused = false

local function showNextBanner()
	if bannerBusy or Hud.bannersPaused or #bannerQueue == 0 then
		return
	end
	bannerBusy = true
	local b = table.remove(bannerQueue, 1) :: any
	local frame = refs.banner :: Frame
	refs.bannerTitle.Text = b.title
	refs.bannerSub.Text = b.sub
	refs.bannerIcon.Image = Theme.Icons[b.icon or "star"]
	frame.BackgroundColor3 = b.color
	local g = frame:FindFirstChildOfClass("UIGradient") :: UIGradient
	g.Color = ColorSequence.new(Theme.lighter(b.color, 0.25), Theme.darker(b.color, 0.15))
	frame.Visible = true
	if b.sound then
		Sound.play(b.sound)
	end
	local scale = frame:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.2
	frame.Rotation = -6
	Theme.tween(scale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.tween(frame, 0.5, { Rotation = 0 }, Enum.EasingStyle.Back)
	refs.bannerIcon.Rotation = -20
	Theme.tween(refs.bannerIcon, 0.8, { Rotation = 0 }, Enum.EasingStyle.Elastic)
	task.delay(2.3, function()
		Theme.tween(scale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.wait(0.24)
		frame.Visible = false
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

function Hud.banner(title: string, sub: string, color: Color3?, icon: string?, sound: string?)
	table.insert(bannerQueue, { title = title, sub = sub, color = color or C.purple, icon = icon, sound = sound })
	showNextBanner()
end

-- Floating "+N" text (screen space).
function Hud.floatText(text: string, color: Color3, at: UDim2?)
	local start = at or UDim2.fromScale(0.5, 0.42)
	local t = Theme.text({ Size = UDim2.fromOffset(280, 44), Position = start, AnchorPoint = Vector2.new(0.5, 0.5), Text = text, TextColor3 = color, Stroke = 3, MaxSize = 38, Parent = gui })
	pop(t, 1.5)
	Theme.tween(t, 1.2, { Position = start - UDim2.fromOffset(0, 80) }, Enum.EasingStyle.Quint)
	task.delay(0.6, function()
		Theme.tween(t, 0.55, { TextTransparency = 1 })
	end)
	task.delay(1.25, function()
		t:Destroy()
	end)
end

-- Coin icons that burst out and fly into the coin counter.
function Hud.flyCoins(n: number, from: UDim2?)
	local target = refs.coinIcon :: ImageLabel
	if not target then
		return
	end
	local origin = from or UDim2.fromScale(0.5, 0.55)
	for i = 1, math.clamp(n, 3, 12) do
		local c = Theme.icon("coin", UDim2.fromOffset(40, 40), gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = origin, ZIndex = 40 })
		local burst = origin + UDim2.fromOffset(math.random(-90, 90), math.random(-70, 30))
		task.delay(i * 0.03, function()
			Theme.tween(c, 0.28, { Position = burst, Rotation = math.random(-60, 60) }, Enum.EasingStyle.Quad)
			task.wait(0.3)
			local abs = target.AbsolutePosition + target.AbsoluteSize / 2
			local rootFrame = gui :: Frame
			local rel = (abs - rootFrame.AbsolutePosition) / rootFrame.AbsoluteSize
			Theme.tween(c, 0.42, { Position = UDim2.fromScale(rel.X, rel.Y), Size = UDim2.fromOffset(26, 26) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.wait(0.42)
			c:Destroy()
			pop(refs.coinPill, 1.08)
		end)
	end
end

-- Build ---------------------------------------------------------------------------------------

local NAV_ART = { Pets = "nav_pets", Eggs = "nav_eggs", Upgrades = "nav_upgrade", Inventory = "nav_bag", Island = "nav_island", Rebirth = "nav_rebirth" }

-- Navigation tile: painted button art with a soft drop shadow, hover lift and squash-press.
local function navButton(parent: Instance, name: string, _label: string, _color: Color3, _icon: string, order: number)
	local b = new("ImageButton", {
		Name = name,
		Size = UDim2.fromOffset(98, 100),
		BackgroundTransparency = 1,
		Image = "",
		AutoButtonColor = false,
		LayoutOrder = order,
		Parent = parent,
	})
	local shadow = new("ImageLabel", { Name = "Shadow", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, 5), BackgroundTransparency = 1, Image = Theme.Icons[NAV_ART[name]], ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.6, Parent = b })
	local art = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = Theme.Icons[NAV_ART[name]], ZIndex = 2, Parent = b })
	local scale = new("UIScale", { Parent = art })
	local hovering = false
	b.MouseEnter:Connect(function()
		hovering = true
		Theme.tween(art, 0.22, { Position = UDim2.new(0.5, 0, 0.5, -6), Rotation = -3 }, Enum.EasingStyle.Back)
		Theme.tween(scale, 0.22, { Scale = 1.06 }, Enum.EasingStyle.Back)
	end)
	b.MouseLeave:Connect(function()
		hovering = false
		Theme.tween(art, 0.22, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 0 }, Enum.EasingStyle.Back)
		Theme.tween(scale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	b.MouseButton1Down:Connect(function()
		Theme.tween(scale, 0.07, { Scale = 0.92 }, Enum.EasingStyle.Quad)
		Theme.tween(art, 0.07, { Position = UDim2.new(0.5, 0, 0.5, 3) }, Enum.EasingStyle.Quad)
	end)
	b.MouseButton1Up:Connect(function()
		Theme.tween(scale, 0.25, { Scale = hovering and 1.06 or 1 }, Enum.EasingStyle.Back)
		Theme.tween(art, 0.25, { Position = hovering and UDim2.new(0.5, 0, 0.5, -6) or UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Back)
	end)
	b.Activated:Connect(function()
		if Hud.menuOpener then
			Hud.menuOpener(name)
		end
	end)
	local _ = shadow
	local badge = new("Frame", { Name = "Badge", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -6, 0, -6), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = C.red, Visible = false, ZIndex = 6, Parent = b })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	Theme.stroke(3).Parent = badge
	Theme.gradient(Color3.fromRGB(255, 120, 130), Color3.fromRGB(210, 50, 70), 90).Parent = badge
	Theme.text({ Name = "N", Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), Text = "!", Stroke = 1.8, MaxSize = 18, ZIndex = 7, Parent = badge })
	refs["nav_" .. name] = b
	return b
end

local function pill(parent: Instance, name: string, pos: UDim2, width: number, icon: string): (Frame, ImageLabel)
	local holder = new("Frame", { Name = name, Size = UDim2.fromOffset(width, 54), Position = pos, BackgroundTransparency = 1, Parent = parent })
	Theme.glass({ Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(24, 0), Radius = 27, Parent = holder })
	local img = Theme.icon(icon, UDim2.fromOffset(66, 66), holder, { Position = UDim2.fromOffset(-6, -6), ZIndex = 3 })
	return holder, img
end

function Hud.build()
	local screenGui = new("ScreenGui", {
		Name = "RiftRushHUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = screenGui })
	local uiScale = new("UIScale", { Parent = root })
	gui = root
	Hud.gui = root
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
	-- QA: player attribute DevViewport = "844x390" lays the HUD out as on that screen (top left corner)
	-- and marks where the touch thumbstick and jump button sit
	local simFrame: Frame? = nil
	local function rescale()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
		local area = screenGui.AbsoluteSize
		local sim = player:GetAttribute("DevViewport")
		local sx, sy
		if typeof(sim) == "string" then
			sx, sy = sim:match("^(%d+)x(%d+)$")
		end
		if simFrame then
			simFrame:Destroy()
			simFrame = nil
		end
		if sx and sy then
			v = Vector2.new(tonumber(sx) :: number, tonumber(sy) :: number)
			-- the HUD gui sits below the 58px Roblox top bar, like on a phone
			area = Vector2.new(v.X, v.Y - 58)
		end
		-- phones in landscape: a short canvas (~620 tall) so text and buttons stay big enough to read and tap
		local compact = area.Y < 560
		local sc = if compact
			then math.clamp(math.min(area.X / 1300, area.Y / 620), 0.45, 1)
			else math.clamp(math.min(v.X / 1650, v.Y / 980), 0.45, 1)
		uiScale.Scale = sc
		overlayScale.Scale = sc
		if sx and sy then
			root.Size = UDim2.fromOffset(area.X / sc, area.Y / sc)
			overlayRoot.Size = UDim2.fromOffset(area.X / sc, area.Y / sc)
			root.ClipsDescendants = true
			local f = new("Frame", { Name = "DevViewport", Size = UDim2.fromOffset(area.X, area.Y), BackgroundTransparency = 1, ZIndex = 100, Parent = screenGui })
			new("UIStroke", { Thickness = 3, Color = Color3.fromRGB(255, 0, 200), Parent = f })
			local small = math.min(v.X, v.Y) <= 500
			local stick = small and 70 or 120
			local jump = small and 70 or 120
			for _, spec in { { UDim2.new(0, stick / 2 - 10, 1, -stick - 20), stick }, { UDim2.new(1, -(jump * 1.5 - 10), 1, -jump - 20), jump } } do
				local c = new("Frame", { Size = UDim2.fromOffset(spec[2], spec[2]), Position = spec[1], BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, ZIndex = 101, Parent = f })
				new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = c })
			end
			simFrame = f
		else
			root.Size = UDim2.fromScale(1 / sc, 1 / sc)
			overlayRoot.Size = UDim2.fromScale(1 / sc, 1 / sc)
			root.ClipsDescendants = false
		end
		if compact ~= Hud.compact then
			Hud.compact = compact
			for _, fn in layoutFns do
				task.spawn(fn, compact)
			end
		end
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	player:GetAttributeChangedSignal("DevViewport"):Connect(rescale)
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	-- painted HUD art (Figma UI kit); values are drawn on top
	local function art(name: string, size: UDim2, pos: UDim2, anchor: Vector2?, parent: Instance?): ImageLabel
		return new("ImageLabel", { Name = name, Size = size, Position = pos, AnchorPoint = anchor or Vector2.zero, BackgroundTransparency = 1, Image = Theme.Icons[name], ScaleType = Enum.ScaleType.Fit, Parent = parent or gui })
	end
	local function valueText(parent: Instance, x0: number, x1: number, y0: number, y1: number, color: Color3?, size: number?): TextLabel
		return Theme.text({ Size = UDim2.fromScale(x1 - x0, y1 - y0), Position = UDim2.fromScale(x0, y0), Text = "", TextColor3 = color or C.white, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 3, MaxSize = size or 34, ZIndex = 4, Parent = parent })
	end
	-- fill bar clipped inside an art slot (scale coords of the art image)
	local function slotFill(parent: Instance, x0: number, x1: number, y0: number, y1: number, a: Color3, b: Color3): Frame
		local slot = new("Frame", { Name = "Slot", Size = UDim2.fromScale(x1 - x0, y1 - y0), Position = UDim2.fromScale(x0, y0), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2, Parent = parent })
		Theme.corner(100).Parent = slot
		local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = a, ZIndex = 2, Parent = slot })
		Theme.corner(100).Parent = fill
		Theme.gradient(Theme.lighter(a, 0.2), b, 0).Parent = fill
		local sh = new("Frame", { Size = UDim2.new(1, -6, 0.4, 0), Position = UDim2.fromOffset(3, 2), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, ZIndex = 3, Parent = fill })
		Theme.corner(100).Parent = sh
		return fill
	end

	-- top left: coins + backpack
	local coinPill = art("hud_coins", UDim2.fromOffset(300, 79), UDim2.fromOffset(14, 10))
	refs.coinPill = coinPill
	refs.coinIcon = new("Frame", { Size = UDim2.fromScale(0.26, 1), BackgroundTransparency = 1, Parent = coinPill })
	refs.coins = valueText(coinPill, 0.26, 0.76, 0.2, 0.8, Color3.fromRGB(255, 226, 110))
	local plus = new("TextButton", { Size = UDim2.fromScale(0.18, 0.7), Position = UDim2.fromScale(0.8, 0.15), BackgroundTransparency = 1, Text = "", Parent = coinPill })
	plus.Activated:Connect(function()
		if Hud.menuOpener then
			Hud.menuOpener("Upgrades")
		end
	end)
	local bag = art("hud_gems", UDim2.fromOffset(300, 90), UDim2.fromOffset(14, 86))
	refs.bag = bag
	refs.bagFill = slotFill(bag, 0.16, 0.97, 0.2, 0.74, Color3.fromRGB(90, 220, 255), Color3.fromRGB(70, 130, 255))
	refs.bagFill.BackgroundTransparency = 0.25
	refs.bagText = valueText(bag, 0.25, 0.95, 0.2, 0.74, nil, 30)

	-- top right: level + zone + settings
	local lvl = art("hud_level", UDim2.fromOffset(320, 86), UDim2.new(1, -14, 0, 10), Vector2.new(1, 0))
	refs.level = Theme.text({ Size = UDim2.fromScale(0.13, 0.5), Position = UDim2.fromScale(0.02, 0.3), Text = "1", Stroke = 3, MaxSize = 30, ZIndex = 5, Parent = lvl })
	refs.xpFill = slotFill(lvl, 0.18, 0.955, 0.32, 0.7, Color3.fromRGB(255, 120, 210), Color3.fromRGB(150, 90, 255))
	refs.xpText = Theme.text({ Size = UDim2.fromScale(0.74, 0.36), Position = UDim2.fromScale(0.2, 0.33), Text = "Level 1", Stroke = 2.4, MaxSize = 22, ZIndex = 5, Parent = lvl })
	refs.star = lvl
	local zoneChip = Theme.glass({ Size = UDim2.fromOffset(210, 36), Position = UDim2.new(1, -84, 0, 98), AnchorPoint = Vector2.new(1, 0), Radius = 18, Parent = gui })
	refs.zone = Theme.text({ Size = UDim2.new(1, -20, 1, -8), Position = UDim2.fromOffset(10, 4), Text = "Meadow Isles", Stroke = 2, MaxSize = 20, Parent = zoneChip })
	local settings = new("ImageButton", { Name = "Settings", Size = UDim2.fromOffset(62, 62), Position = UDim2.new(1, -16, 0, 90), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Image = Theme.Icons.hud_gear, Parent = gui })
	local gs = new("UIScale", { Parent = settings })
	settings.MouseEnter:Connect(function()
		Theme.tween(gs, 0.2, { Scale = 1.1 }, Enum.EasingStyle.Back)
		Theme.tween(settings, 0.5, { Rotation = 60 }, Enum.EasingStyle.Back)
	end)
	settings.MouseLeave:Connect(function()
		Theme.tween(gs, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		Theme.tween(settings, 0.5, { Rotation = 0 }, Enum.EasingStyle.Back)
	end)
	settings.Activated:Connect(function()
		if Hud.menuOpener then
			Hud.menuOpener("Settings")
		end
	end)

	-- bottom navigation
	local nav = new("Frame", { Name = "Nav", Size = UDim2.fromOffset(6 * 106, 104), Position = UDim2.new(0.5, 0, 1, -12), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom).Parent = nav
	navButton(nav, "Pets", "Pets", C.orange, "pet", 1)
	navButton(nav, "Eggs", "Eggs", C.green, "egg", 2)
	navButton(nav, "Upgrades", "Upgrade", C.blue, "upgrade", 3)
	navButton(nav, "Inventory", "Bag", Color3.fromRGB(214, 146, 86), "bag", 4)
	navButton(nav, "Island", "Island", C.pink, "island", 5)
	navButton(nav, "Rebirth", "Rebirth", C.purple, "rebirth", 6)

	-- right side: auto mine + home
	local side = new("Frame", { Name = "Side", Size = UDim2.fromOffset(170, 218), Position = UDim2.new(1, -18, 0.5, -4), AnchorPoint = Vector2.new(1, 0.5), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Right).Parent = side
	local function sideButton(name: string, text: string, base: string, icon: string, order: number, onClick: () -> ()): ImageButton
		local b = new("ImageButton", { Name = name, Size = UDim2.fromOffset(170, 62), BackgroundTransparency = 1, Image = Theme.Icons[base], LayoutOrder = order, Parent = side })
		local sc = new("UIScale", { Parent = b })
		Theme.icon(icon, UDim2.fromOffset(54, 54), b, { Position = UDim2.new(0, 6, 0.5, -2), AnchorPoint = Vector2.new(0, 0.5), ZIndex = 3 })
		local label = Theme.text({ Name = "Label", Size = UDim2.new(1, -74, 0.62, 0), Position = UDim2.new(0, 62, 0.5, -3), AnchorPoint = Vector2.new(0, 0.5), Text = text, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 3, MaxSize = 28, ZIndex = 3, Parent = b })
		b.MouseEnter:Connect(function()
			Theme.tween(sc, 0.2, { Scale = 1.06 }, Enum.EasingStyle.Back)
		end)
		b.MouseLeave:Connect(function()
			Theme.tween(sc, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		b.MouseButton1Down:Connect(function()
			Theme.tween(sc, 0.07, { Scale = 0.93 }, Enum.EasingStyle.Quad)
		end)
		b.MouseButton1Up:Connect(function()
			Theme.tween(sc, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		b.Activated:Connect(onClick)
		local _ = label
		return b
	end
	local auto: ImageButton
	auto = sideButton("Auto", "AUTO", "hud_btn_grey", "auto", 1, function()
		Hud.autoMine = not Hud.autoMine
		;(auto:FindFirstChild("Label") :: TextLabel).Text = Hud.autoMine and "AUTO ON" or "AUTO"
		auto.ImageColor3 = Hud.autoMine and Color3.fromRGB(150, 255, 150) or Color3.new(1, 1, 1)
		pop(auto, 1.1)
		for _, fn in autoChanged do
			fn(Hud.autoMine)
		end
	end)
	sideButton("Home", "HOME", "hud_btn_orange", "home", 2, function()
		State.call("Travel", "Home")
	end)
	-- straight to the Rift Dive gate in the Crystal Mines
	local dive = sideButton("Dive", "DIVE", "hud_btn_grey", "rebirth", 0, function()
		State.call("Travel", "Dive")
	end)
	dive.ImageColor3 = Color3.fromRGB(200, 140, 255)
	-- gold "!" while today's Daily Rift is still waiting (only once you know what a dive is)
	local diveBadge = new("Frame", { Name = "Badge", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -8, 0, -8), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = Color3.fromRGB(255, 190, 50), Visible = false, ZIndex = 6, Parent = dive })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = diveBadge })
	Theme.stroke(3).Parent = diveBadge
	Theme.gradient(Color3.fromRGB(255, 225, 110), Color3.fromRGB(235, 150, 30), 90).Parent = diveBadge
	Theme.text({ Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), Text = "!", Stroke = 1.8, MaxSize = 18, ZIndex = 7, Parent = diveBadge })
	refs.diveBadge = diveBadge
	Hud.side = side
	Hud.onLayout(function(compact)
		-- phones: hang the column under the zone chip so the touch jump button below stays free
		side.AnchorPoint = if compact then Vector2.new(1, 0) else Vector2.new(1, 0.5)
		side.Position = if compact then UDim2.new(1, -18, 0, 160) else UDim2.new(1, -18, 0.5, -4)
		side.Size = UDim2.fromOffset(170, if compact then 290 else 218)
	end)

	-- left side: quest scroll
	local quest = art("hud_quest", UDim2.fromOffset(190, 225), UDim2.new(0, 14, 0, 190))
	quest.Name = "Quest"
	local paper = new("Frame", { Name = "Paper", Size = UDim2.fromScale(0.72, 0.7), Position = UDim2.fromScale(0.13, 0.12), BackgroundTransparency = 1, Parent = quest })
	Theme.text({ Size = UDim2.fromScale(1, 0.16), Position = UDim2.fromScale(0, 0.02), Text = "QUEST", TextColor3 = Color3.fromRGB(190, 60, 50), Stroke = 2, MaxSize = 26, Parent = paper })
	local ink = Color3.fromRGB(78, 52, 36)
	refs.questText = Theme.text({ Size = UDim2.fromScale(1, 0.36), Position = UDim2.fromScale(0, 0.2), Text = "", TextColor3 = ink, TextWrapped = true, Font = Theme.FONT, MaxSize = 21, Parent = paper })
	local qbar = new("Frame", { Size = UDim2.fromScale(1, 0.12), Position = UDim2.fromScale(0, 0.6), BackgroundColor3 = Color3.fromRGB(120, 86, 60), Parent = paper })
	Theme.corner(100).Parent = qbar
	Theme.stroke(2, Color3.fromRGB(78, 52, 36)).Parent = qbar
	refs.questFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 196, 60), Parent = qbar })
	Theme.corner(100).Parent = refs.questFill
	Theme.gradient(Color3.fromRGB(255, 226, 110), Color3.fromRGB(255, 150, 40), 0).Parent = refs.questFill
	refs.questProg = Theme.text({ Size = UDim2.fromScale(1, 1), Text = "", Stroke = 1.8, MaxSize = 14, ZIndex = 3, Parent = qbar })
	local reward = new("Frame", { Size = UDim2.fromScale(1, 0.16), Position = UDim2.fromScale(0, 0.78), BackgroundTransparency = 1, Parent = paper })
	Theme.icon("coin", UDim2.fromScale(0.2, 1), reward, { Position = UDim2.fromScale(0.18, 0) })
	refs.questReward = Theme.text({ Size = UDim2.fromScale(0.6, 1), Position = UDim2.fromScale(0.38, 0), Text = "", TextColor3 = Color3.fromRGB(214, 140, 20), TextXAlignment = Enum.TextXAlignment.Left, Stroke = 1.5, MaxSize = 20, Parent = reward })
	refs.quest = quest

	-- rift event panel (filled by the heist controller)
	local rift = Theme.glass({ Name = "Rift", Size = UDim2.fromOffset(270, 70), Position = UDim2.new(0, 18, 0, 430), Color = Color3.fromRGB(110, 40, 130), Radius = 20, Parent = gui })
	rift.Visible = false
	Theme.icon("rebirth", UDim2.fromOffset(44, 44), rift, { Position = UDim2.fromOffset(-8, -10), ZIndex = 3 })
	refs.riftTitle = Theme.text({ Size = UDim2.new(1, -54, 0, 26), Position = UDim2.fromOffset(42, 8), Text = "RIFT DELIVERY", TextColor3 = Color3.fromRGB(255, 160, 230), TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 22, Parent = rift })
	refs.riftSub = Theme.text({ Size = UDim2.new(1, -28, 0, 26), Position = UDim2.fromOffset(14, 42), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 18, Parent = rift })
	Hud.riftPanel = rift
	Hud.onLayout(function(compact)
		-- phones: the thumbstick owns the lower left corner, so the panel sits next to the backpack
		rift.Position = if compact then UDim2.fromOffset(326, 96) else UDim2.new(0, 18, 0, 430)
	end)
	Hud.riftTitle = refs.riftTitle
	Hud.riftSub = refs.riftSub

	-- toasts
	toastHolder = new("Frame", { Size = UDim2.fromOffset(440, 220), Position = UDim2.new(0.5, 0, 0, 16), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center).Parent = toastHolder

	-- banner
	local banner = Theme.panel({ Name = "Banner", Size = UDim2.fromOffset(440, 110), Position = UDim2.fromScale(0.5, 0.17), AnchorPoint = Vector2.new(0.5, 0.5), Color = C.purple, Radius = 26, StrokeWidth = 4, Parent = gui })
	banner.Visible = false
	banner.ZIndex = 20
	new("UIScale", { Parent = banner })
	refs.bannerIcon = Theme.icon("star", UDim2.fromOffset(100, 100), banner, { Position = UDim2.fromOffset(-26, -12), ZIndex = 23 })
	refs.bannerTitle = Theme.text({ Name = "Title", Size = UDim2.new(1, -100, 0, 50), Position = UDim2.fromOffset(84, 10), Text = "", Stroke = 3.5, MaxSize = 42, ZIndex = 21, Parent = banner })
	refs.bannerSub = Theme.text({ Name = "Sub", Size = UDim2.new(1, -100, 0, 30), Position = UDim2.fromOffset(84, 64), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 24, ZIndex = 21, Parent = banner })
	Theme.shine(banner, 26).ZIndex = 21
	refs.banner = banner

	-- sell receipt card
	local sell = Theme.panel({ Name = "SellCard", Size = UDim2.fromOffset(330, 168), Position = UDim2.new(0.5, 0, 0.64, 0), AnchorPoint = Vector2.new(0.5, 0.5), Color = Color3.fromRGB(255, 248, 228), Radius = 22, Parent = gui })
	sell.Visible = false
	new("UIScale", { Parent = sell })
	Theme.icon("coin", UDim2.fromOffset(78, 78), sell, { Position = UDim2.new(1, -40, 0, -30), ZIndex = 3 })
	local lines = new("Frame", { Size = UDim2.new(1, -28, 1, -20), Position = UDim2.fromOffset(16, 10), BackgroundTransparency = 1, Parent = sell })
	Theme.list(Enum.FillDirection.Vertical, 4).Parent = lines
	for i, key in { "title", "base", "pet", "rebirth", "total" } do
		refs["sell_" .. key] = Theme.text({
			Size = UDim2.new(1, -40, 0, i == 1 and 32 or (i == 5 and 34 or 22)),
			Text = "",
			TextColor3 = i == 5 and Color3.fromRGB(226, 146, 0) or C.ink,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = (i == 1 or i == 5) and Theme.FONT or Theme.FONT_BODY,
			MaxSize = i == 1 and 28 or (i == 5 and 32 or 19),
			LayoutOrder = i,
			Parent = lines,
		})
	end
	refs.sellCard = sell

	-- loading screen (overlay)
	local loading = new("Frame", { Name = "Loading", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(60, 40, 110), ZIndex = 50, Parent = Hud.overlay })
	Theme.gradient(Color3.fromRGB(255, 140, 210), Color3.fromRGB(80, 60, 170), 90).Parent = loading
	local spin = Theme.icon("logo", UDim2.fromOffset(560, 420), loading, { Position = UDim2.fromScale(0.5, 0.42), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 51 })
	refs.loadingText = Theme.text({ Size = UDim2.fromOffset(600, 40), Position = UDim2.fromScale(0.5, 0.63), AnchorPoint = Vector2.new(0.5, 0.5), Text = "Loading your island...", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 26, ZIndex = 51, Parent = loading })
	refs.loading = loading
	task.spawn(function()
		local dots = 0
		while loading.Parent and loading.Visible do
			dots = (dots + 1) % 4
			refs.loadingText.Text = "Loading your island" .. string.rep(".", dots)
			Theme.tween(spin, 0.4, { Rotation = (dots % 2 == 0) and 2 or -2 }, Enum.EasingStyle.Sine)
			task.wait(0.4)
		end
	end)
end

local function currentMission(data: any)
	for _, m in Missions do
		if not data.missions[m.id] then
			return m
		end
	end
	return nil
end
Hud.currentMission = currentMission

local lastCoins: number? = nil
local lastLevel: number? = nil

function Hud.update(data: any)
	if refs.loading.Visible and not refs.loading:GetAttribute("Hiding") then
		refs.loading:SetAttribute("Hiding", true)
		Theme.tween(refs.loading, 0.6, { BackgroundTransparency = 1 })
		for _, d in refs.loading:GetDescendants() do
			if d:IsA("TextLabel") then
				Theme.tween(d, 0.5, { TextTransparency = 1 })
			elseif d:IsA("ImageLabel") then
				Theme.tween(d, 0.5, { ImageTransparency = 1 })
			elseif d:IsA("UIStroke") then
				Theme.tween(d, 0.5, { Transparency = 1 })
			end
		end
		task.delay(0.65, function()
			refs.loading.Visible = false
		end)
	end
	Theme.countTo(refs.coins, data.coins)
	if lastCoins and data.coins > lastCoins then
		pop(refs.coinIcon, 1.25)
	end
	lastCoins = data.coins
	local cap = Stats.capacity(data)
	local count = data.backpack.count
	Theme.tween(refs.bagFill, 0.35, { Size = UDim2.fromScale(math.clamp(count / cap, 0, 1), 1) })
	local full = count >= cap
	refs.bagText.Text = full and `FULL!  {Theme.fmt(count)} / {Theme.fmt(cap)}` or `{Theme.fmt(count)} / {Theme.fmt(cap)}`
	refs.bagText.TextColor3 = full and Color3.fromRGB(255, 150, 150) or C.white
	refs.level.Text = tostring(data.level)
	if lastLevel and data.level > lastLevel then
		pop(refs.star, 1.4)
	end
	lastLevel = data.level
	local need = Economy.xpForLevel(data.level)
	Theme.tween(refs.xpFill, 0.4, { Size = UDim2.fromScale(math.clamp(data.xp / need, 0, 1), 1) })
	refs.xpText.Text = `Level {data.level}   {Theme.fmt(data.xp)} / {Theme.fmt(need)} XP`
	local m = currentMission(data)
	if m then
		local v = math.min(Stats.missionValue(data, m.stat), m.target)
		if refs.questText.Text ~= m.text then
			refs.questText.Text = m.text
			pop(refs.quest, 1.06)
		end
		Theme.tween(refs.questFill, 0.4, { Size = UDim2.fromScale(v / m.target, 1) })
		refs.questProg.Text = `{Theme.fmt(v)} / {Theme.fmt(m.target)}`
		refs.questReward.Text = "+" .. Theme.fmt(m.coins)
	else
		refs.questText.Text = "All quests done - you are a Rift legend!"
		refs.questFill.Size = UDim2.fromScale(1, 1)
		refs.questProg.Text = ""
		refs.questReward.Text = "-"
	end
	local stored = 0
	for _, n in data.eggs do
		stored += n
	end
	local eggBadge = refs.nav_Eggs.Badge
	if stored > 0 and not eggBadge.Visible then
		pop(eggBadge, 1.5)
	end
	eggBadge.Visible = stored > 0
	eggBadge.N.Text = tostring(stored)
	refs.nav_Rebirth.Badge.Visible = data.level >= Economy.REBIRTH_LEVEL and Economy.rebirthPoints(data.runCoins) > 0
	local dailyWaiting = (data.stats.dives or 0) >= 1 and Dive.dailyBest(data, Dive.today()) == 0
	if dailyWaiting and not refs.diveBadge.Visible then
		pop(refs.diveBadge, 1.5)
	end
	refs.diveBadge.Visible = dailyWaiting
end

function Hud.setZone(name: string)
	refs.zone.Text = name
	pop(refs.zone.Parent, 1.12)
end

function Hud.showSell(b: any)
	refs.sell_title.Text = `{Theme.fmt(b.count)} crystals sold!`
	refs.sell_base.Text = `Base value:  {Theme.fmt(b.base)}`
	refs.sell_pet.Text = `Creature bonus:  +{Theme.fmt(b.petBonus)}`
	refs.sell_rebirth.Text = `Rebirth bonus:  +{Theme.fmt(b.rebirthBonus)}`
	refs.sell_rebirth.Visible = b.rebirthBonus > 0
	refs.sell_total.Text = `Total:  {Theme.fmt(b.total)} coins`
	local card = refs.sellCard :: Frame
	card.Size = UDim2.fromOffset(330, b.rebirthBonus > 0 and 176 or 152)
	card.Visible = true
	local scale = card:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.3
	Theme.tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	local token = os.clock()
	card:SetAttribute("Token", token)
	task.delay(2.8, function()
		if card:GetAttribute("Token") == token then
			Theme.tween(scale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.wait(0.22)
			if card:GetAttribute("Token") == token then
				card.Visible = false
			end
		end
	end)
end

function Hud.pulseBag()
	pop(refs.bag, 1.12)
end

function Hud.bagScreenPos(): Vector2
	local bag = refs.bag :: Frame
	return bag.AbsolutePosition + bag.AbsoluteSize * Vector2.new(0.15, 0.5)
end

-- Bouncing arrow above a bottom-nav button (quest guide for menu-only quests); nil hides it.
local navArrow: TextLabel? = nil
local navArrowTarget: string? = nil
function Hud.pointAtNav(name: string?)
	if name == navArrowTarget then
		return
	end
	navArrowTarget = name
	local b = name and refs["nav_" .. name]
	if not b then
		if navArrow then
			navArrow.Visible = false
		end
		return
	end
	if not navArrow then
		local arrow = Theme.text({ Name = "QuestArrow", Size = UDim2.fromOffset(60, 54), AnchorPoint = Vector2.new(0.5, 1), Text = "▼", TextColor3 = C.coin, Stroke = 3, MaxSize = 54, ZIndex = 8 })
		navArrow = arrow
		task.spawn(function()
			while true do
				local host = arrow.Parent :: GuiObject?
				if host and arrow.Visible then
					arrow.Position = UDim2.new(0.5, 0, 0, -4 - math.abs(math.sin(os.clock() * 4)) * 14)
				end
				task.wait()
			end
		end)
	end
	local arrow = navArrow :: TextLabel
	arrow.Parent = b
	arrow.Visible = true
end

function Hud.isMobile(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function hideCoreBackpack()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end

function Hud.start()
	task.spawn(hideCoreBackpack)
	Hud.build()
	State.onChanged(Hud.update)
	State.onFx("Toast", function(p)
		Hud.toast(p.text, p.tone)
	end)
	State.onFx("Sold", function(b)
		Sound.play("Sell")
		Hud.showSell(b)
		Hud.flyCoins(math.floor(b.total / 25) + 4)
	end)
	State.onFx("LevelUp", function(p)
		Sound.play("LevelUp")
		Hud.banner(`LEVEL {p.level}!`, `+{Theme.fmt(p.coins)} coins`, C.purple, "star")
	end)
	State.onFx("Mission", function(p)
		Sound.play("Upgrade")
		Hud.banner("QUEST COMPLETE", `{p.text}  ·  +{Theme.fmt(p.coins)}`, Color3.fromRGB(240, 160, 40), "quest")
	end)
	State.onFx("ZoneUnlocked", function(p)
		Hud.banner("NEW ZONE!", p.name .. " is open", C.blue, "island")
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
		Hud.flyCoins(8)
		Hud.floatText(`+{Theme.fmt(p.coins)}`, C.coin)
	end)
	State.onFx("PickaxeBought", function(p)
		Hud.banner("NEW PICKAXE!", p.name .. " equipped", Color3.fromRGB(70, 160, 255), "auto")
	end)
	State.onFx("Fused", function(p)
		Hud.banner("GOLDEN " .. string.upper(p.id) .. "!", "x2.5 bonuses", Color3.fromRGB(240, 170, 40), "star")
	end)
	State.onFx("Rebirthed", function(p)
		Hud.banner("REBIRTH!", `+{p.points} rebirth points`, C.purple, "rebirth")
	end)
	local function zoneLabel()
		if player:GetAttribute("Area") == "Mines" then
			Hud.setZone("Crystal Mines")
			return
		end
		local z = player:GetAttribute("Zone")
		for _, def in Economy.Zones do
			if def.id == z then
				Hud.setZone(def.name)
			end
		end
	end
	player:GetAttributeChangedSignal("Zone"):Connect(zoneLabel)
	player:GetAttributeChangedSignal("Area"):Connect(zoneLabel)
end

return Hud
