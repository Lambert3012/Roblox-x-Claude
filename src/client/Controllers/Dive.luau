--!strict
-- Client side of the Rift Dive: lobby countdown on the pad, the dive HUD (floor, collapse timer, haul
-- at risk), falling-rock warnings + impacts, floor transitions, and the extract / lost results.
-- The server owns every decision; this only reads player attributes and plays Fx.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dive = require(ReplicatedStorage.Shared.Config.Dive)
local Layout = require(ReplicatedStorage.Shared.Layout)
local State = require(script.Parent.State)
local Sound = require(script.Parent.Sound)
local Hud = require(script.Parent.Parent.UI.Hud)
local Theme = require(script.Parent.Parent.UI.Theme)

local player = Players.LocalPlayer
local new = Theme.new
local C = Theme.C

local DiveCtl = {}

local GOLD = Color3.fromRGB(255, 208, 70)
local DANGER = Color3.fromRGB(255, 70, 80)
local DAILY = Color3.fromRGB(255, 210, 90)

local refs: { [string]: any } = {}
local fxFolder: Folder
local shakeUntil = 0
local shakePower = 0

local function fmtTime(s: number): string
	s = math.max(0, math.ceil(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function shake(power: number, dur: number)
	shakePower = math.max(shakePower, power)
	shakeUntil = math.max(shakeUntil, os.clock() + dur)
end

-- HUD -------------------------------------------------------------------------------------------

local function buildHud()
	local gui = Hud.gui
	local panel = Theme.glass({ Name = "DivePanel", Size = UDim2.fromOffset(470, 140), Position = UDim2.new(0.5, 0, 0, 10), AnchorPoint = Vector2.new(0.5, 0), Color = Color3.fromRGB(40, 24, 70), Radius = 22, Parent = gui })
	panel.Visible = false
	refs.panel = panel
	refs.floor = Theme.text({ Size = UDim2.new(0.6, -20, 0, 30), Position = UDim2.fromOffset(18, 8), Text = "FLOOR 1", TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.5, MaxSize = 28, Parent = panel })
	refs.band = Theme.text({ Size = UDim2.new(0.6, -20, 0, 18), Position = UDim2.fromOffset(18, 38), Text = "", TextColor3 = Color3.fromRGB(190, 170, 255), TextXAlignment = Enum.TextXAlignment.Left, Font = Theme.FONT_BODY, Stroke = 1.5, MaxSize = 16, Parent = panel })
	refs.time = Theme.text({ Size = UDim2.fromOffset(150, 48), Position = UDim2.new(1, -16, 0, 6), AnchorPoint = Vector2.new(1, 0), Text = "1:00", TextXAlignment = Enum.TextXAlignment.Right, Stroke = 3, MaxSize = 46, Parent = panel })
	refs.timeScale = new("UIScale", { Parent = refs.time })
	refs.fill, refs.bar = Theme.bar(panel, UDim2.new(1, -36, 0, 14), UDim2.fromOffset(18, 62), Color3.fromRGB(150, 110, 255), Color3.fromRGB(230, 120, 255))
	-- haul at risk
	local loot = new("Frame", { Size = UDim2.new(0.62, 0, 0, 28), Position = UDim2.fromOffset(16, 80), BackgroundTransparency = 1, Parent = panel })
	Theme.coinIcon(26, loot).Position = UDim2.fromOffset(0, 1)
	refs.loot = Theme.text({ Size = UDim2.new(1, -34, 1, 0), Position = UDim2.fromOffset(32, 0), Text = "0", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2, MaxSize = 24, Parent = loot })
	refs.status = Theme.text({ Size = UDim2.new(0.42, -20, 0, 24), Position = UDim2.new(1, -16, 0, 82), AnchorPoint = Vector2.new(1, 0), Text = "AT RISK", TextColor3 = Color3.fromRGB(255, 150, 160), TextXAlignment = Enum.TextXAlignment.Right, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 17, Parent = panel })
	-- your health (rocks, bites and orbs hurt; Life Blooms heal)
	Theme.text({ Size = UDim2.fromOffset(40, 20), Position = UDim2.fromOffset(16, 112), Text = "HP", TextColor3 = Color3.fromRGB(150, 255, 180), Stroke = 1.8, MaxSize = 18, Parent = panel })
	refs.hpFill = Theme.bar(panel, UDim2.new(1, -150, 0, 16), UDim2.fromOffset(58, 114), Color3.fromRGB(90, 230, 130), Color3.fromRGB(40, 170, 90))
	refs.hpText = Theme.text({ Size = UDim2.fromOffset(80, 20), Position = UDim2.new(1, -16, 0, 112), AnchorPoint = Vector2.new(1, 0), Text = "", TextXAlignment = Enum.TextXAlignment.Right, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 16, Parent = panel })
	-- hint below the panel
	refs.hint = Theme.text({ Size = UDim2.fromOffset(620, 26), Position = UDim2.new(0.5, 0, 0, 156), AnchorPoint = Vector2.new(0.5, 0), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 20, Parent = gui })
	refs.hint.Visible = false

	-- boss bar under the dive panel
	local boss = Theme.glass({ Name = "DiveBoss", Size = UDim2.fromOffset(520, 62), Position = UDim2.new(0.5, 0, 0, 188), AnchorPoint = Vector2.new(0.5, 0), Color = Color3.fromRGB(110, 24, 40), Radius = 20, Parent = gui })
	boss.Visible = false
	Theme.icon("rebirth", UDim2.fromOffset(56, 56), boss, { Position = UDim2.fromOffset(-14, 2), ZIndex = 3 })
	refs.bossName = Theme.text({ Size = UDim2.new(1, -70, 0, 24), Position = UDim2.fromOffset(52, 5), Text = "", TextColor3 = Color3.fromRGB(255, 170, 180), TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.5, MaxSize = 22, Parent = boss })
	refs.bossFill = Theme.bar(boss, UDim2.new(1, -70, 0, 20), UDim2.fromOffset(52, 33), Color3.fromRGB(255, 70, 100), Color3.fromRGB(190, 30, 80))
	refs.boss = boss

	-- active relics: small chips to the right of the dive panel
	local chips = new("Frame", { Name = "Relics", Size = UDim2.fromOffset(200, 260), Position = UDim2.new(0.5, 248, 0, 12), BackgroundTransparency = 1, Parent = gui })
	Theme.list(Enum.FillDirection.Vertical, 6).Parent = chips
	refs.relicChips = chips
	refs.relicKey = ""

	-- knocked down (co-op): big notice + revive progress
	local downed = new("Frame", { Name = "Downed", Size = UDim2.fromOffset(620, 120), Position = UDim2.fromScale(0.5, 0.42), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, Parent = gui })
	Theme.text({ Size = UDim2.new(1, 0, 0, 60), Text = "DOWNED!", TextColor3 = DANGER, Stroke = 4, MaxSize = 58, Parent = downed })
	refs.downedSub = Theme.text({ Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 60), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 22, Parent = downed })
	refs.reviveFill = Theme.bar(downed, UDim2.new(0.7, 0, 0, 16), UDim2.new(0.15, 0, 0, 96), Color3.fromRGB(110, 255, 160), Color3.fromRGB(60, 200, 120))
	refs.downed = downed

	-- relic offer: three cards to pick from
	local offer = new("Frame", { Name = "RelicOffer", Size = UDim2.fromOffset(780, 380), Position = UDim2.fromScale(0.5, 0.56), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, ZIndex = 20, Parent = gui })
	-- dims the dive HUD behind the cards (on phones they overlap the hint and boss bar)
	local dim = new("Frame", { Name = "Dim", Size = UDim2.fromScale(4, 4), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(16, 8, 34), BackgroundTransparency = 0.4, ZIndex = 1, Parent = offer })
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) }), Rotation = 90, Parent = dim })
	refs.offerTitle = Theme.text({ Size = UDim2.new(1, 0, 0, 50), Text = "CHOOSE A RIFT RELIC", TextColor3 = Color3.fromRGB(240, 200, 255), Stroke = 3.5, MaxSize = 44, ZIndex = 21, Parent = offer })
	refs.offerSub = Theme.text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 50), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 20, ZIndex = 21, Parent = offer })
	local cards = new("Frame", { Name = "Cards", Size = UDim2.new(1, 0, 0, 290), Position = UDim2.fromOffset(0, 88), BackgroundTransparency = 1, ZIndex = 21, Parent = offer })
	Theme.list(Enum.FillDirection.Horizontal, 20, Enum.HorizontalAlignment.Center).Parent = cards
	refs.offer = offer
	refs.offerCards = cards
	new("UIScale", { Parent = offer })

	-- lobby countdown (big, center)
	refs.lobby = Theme.text({ Size = UDim2.fromOffset(700, 70), Position = UDim2.fromScale(0.5, 0.28), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", TextColor3 = Color3.fromRGB(240, 190, 255), Stroke = 4, MaxSize = 60, Parent = gui })
	refs.lobbySub = Theme.text({ Size = UDim2.fromOffset(700, 30), Position = UDim2.fromScale(0.5, 0.28) + UDim2.fromOffset(0, 50), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 22, Parent = gui })
	refs.lobbyScale = new("UIScale", { Parent = refs.lobby })
	refs.lobby.Visible = false
	refs.lobbySub.Visible = false
	-- checkpoint picker (only once you unlocked a deeper start)
	local picker = new("Frame", { Name = "StartPicker", Size = UDim2.fromOffset(600, 52), Position = UDim2.fromScale(0.5, 0.28) + UDim2.fromOffset(0, 96), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, Parent = gui })
	Theme.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center).Parent = picker
	refs.picker = picker
	refs.pickerKey = ""
	local dailyBox = Theme.glass({ Name = "DailyInfo", Size = UDim2.fromOffset(820, 40), Position = UDim2.fromScale(0.5, 0.28) + UDim2.fromOffset(0, 142), AnchorPoint = Vector2.new(0.5, 0.5), Color = Color3.fromRGB(60, 36, 20), Radius = 14, Parent = gui })
	dailyBox.Visible = false
	refs.dailyBox = dailyBox
	refs.dailyInfo = Theme.text({ Size = UDim2.new(1, -24, 1, -10), Position = UDim2.fromOffset(12, 5), Text = "", TextColor3 = DAILY, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 19, Parent = dailyBox })

	-- full-screen layers: black fade for floor changes, red vignette for danger
	local fade = new("Frame", { Name = "DiveFade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 4, 16), BackgroundTransparency = 1, Visible = false, ZIndex = 40, Parent = Hud.overlay })
	refs.fade = fade
	refs.fadeTitle = Theme.text({ Size = UDim2.fromOffset(700, 90), Position = UDim2.fromScale(0.5, 0.45), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", Stroke = 4, MaxSize = 80, TextTransparency = 1, ZIndex = 41, Parent = fade })
	refs.fadeSub = Theme.text({ Size = UDim2.fromOffset(700, 36), Position = UDim2.fromScale(0.5, 0.45) + UDim2.fromOffset(0, 66), AnchorPoint = Vector2.new(0.5, 0.5), Text = "", TextColor3 = Color3.fromRGB(200, 170, 255), Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 28, TextTransparency = 1, ZIndex = 41, Parent = fade })
	-- danger vignette from four soft edge gradients (no custom image needed)
	local vig = new("Frame", { Name = "DiveVignette", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 35, Parent = Hud.overlay })
	for _, side in { { UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 0.75), -90 }, { UDim2.fromScale(0.2, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(0.2, 1), UDim2.fromScale(0.8, 0), 180 } } do
		local f = new("Frame", { Size = side[1], Position = side[2], BackgroundColor3 = DANGER, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 35, Parent = vig })
		new("UIGradient", { Rotation = side[3], Transparency = NumberSequence.new(0, 1), Parent = f })
	end
	refs.vig = vig
end

local function setVignette(alpha: number)
	-- alpha 0 = invisible, 1 = strong
	for _, f in refs.vig:GetChildren() do
		if f:IsA("Frame") then
			f.BackgroundTransparency = 1 - alpha * 0.4
		end
	end
end

local function flashVignette(strength: number)
	refs.vigFlash = math.max(refs.vigFlash or 0, strength)
end

-- Cave lighting: kill the sky light, dark band-colored ambient + fog. Saved and restored on exit.
local Lighting = game:GetService("Lighting")
local saved: { [Instance]: { [string]: any } }? = nil
local LIGHT_PROPS = {
	[Lighting] = { "Ambient", "OutdoorAmbient", "Brightness", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ExposureCompensation" },
}
local function caveLighting(floor: number?, dark: boolean?)
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if floor and not saved then
		local snap: { [Instance]: { [string]: any } } = {}
		local function keep(inst: Instance?, props: { string })
			if inst then
				snap[inst] = {}
				for _, k in props do
					snap[inst][k] = (inst :: any)[k]
				end
			end
		end
		keep(Lighting, LIGHT_PROPS[Lighting])
		keep(atm, { "Density", "Offset", "Color", "Decay", "Glare", "Haze" })
		keep(cc, { "TintColor", "Contrast", "Brightness", "Saturation" })
		keep(rays, { "Intensity" })
		saved = snap
	end
	if floor then
		local band = Dive.band(floor)
		local t = 1.2
		-- Blackout floors: nearly no ambient light, only crystals, blooms and monsters glow
		local dim = dark and 0.85 or 0.1
		Theme.tween(Lighting, t, {
			Ambient = band.fog:Lerp(Color3.new(0, 0, 0), dim),
			OutdoorAmbient = band.fog:Lerp(Color3.new(0, 0, 0), dark and 0.8 or 0),
			Brightness = dark and 0.2 or 0.6,
			EnvironmentDiffuseScale = 0.12,
			EnvironmentSpecularScale = 0.5,
			ExposureCompensation = -0.1,
		})
		if atm then
			Theme.tween(atm, t, { Density = 0.42, Offset = 0, Color = band.fog:Lerp(band.light, 0.25), Decay = band.fog, Glare = 0, Haze = 0.4 })
		end
		if cc then
			Theme.tween(cc, t, { TintColor = Color3.new(1, 1, 1):Lerp(band.light, 0.08), Contrast = 0.16, Brightness = 0, Saturation = 0.12 })
		end
		if rays then
			rays.Intensity = 0
		end
	elseif saved then
		for inst, props in saved do
			if inst.Parent then
				Theme.tween(inst, 0.8, props)
			end
		end
		saved = nil
	end
end

local lastFloor = 0
local lastMod: string? = nil
local function updateHud(dt: number)
	local run = player:GetAttribute("DiveRun")
	local now = workspace:GetServerTimeNow()
	refs.panel.Visible = run ~= nil
	refs.hint.Visible = run ~= nil
	local bossName = player:GetAttribute("DiveBoss")
	refs.boss.Visible = run ~= nil and bossName ~= nil
	if refs.boss.Visible then
		refs.bossName.Text = string.upper(bossName)
		refs.bossFill.Size = UDim2.fromScale(math.clamp(player:GetAttribute("DiveBossHP") or 0, 0, 1), 1)
	end
	Hud.setToastTop(run and (refs.boss.Visible and 260 or 188) or 16)
	Hud.setBannerY(run and 0.3 or 0.17)
	local danger = 0
	if not run and lastFloor ~= 0 then
		lastFloor = 0
		caveLighting(nil)
		Sound.setMusic("main")
		Sound.setAmbience(false)
		Sound.setTempo(1)
	end
	if run then
		local floor = player:GetAttribute("DiveFloor") or 1
		local modId = player:GetAttribute("DiveMod")
		if floor ~= lastFloor or modId ~= lastMod then
			lastFloor = floor
			lastMod = modId
			local m = Dive.ModById[modId or ""]
			local dark = m ~= nil and m.dark == true
			caveLighting(floor, dark)
			Sound.setMusic(if Dive.isBossFloor(floor) then "boss" else "dive")
			Sound.setAmbience(true)
			if dark then
				-- Blackout: the chamber lights die; crystals, blooms and monster eyes still glow
				task.delay(0.5, function()
					local dives = workspace:FindFirstChild("Dives")
					for _, l in dives and dives:GetDescendants() or {} do
						if l:IsA("PointLight") and l.Parent and l.Parent.Name == "Glow" then
							l.Brightness = 0.12
							l.Range *= 0.6
						end
					end
				end)
			end
		end
		local band = Dive.band(floor)
		local mod = Dive.ModById[player:GetAttribute("DiveMod") or ""]
		refs.floor.Text = `FLOOR {floor}`
		refs.band.Text = (player:GetAttribute("DiveDaily") and "DAILY RIFT  ·  " or "") .. string.upper(band.name) .. (mod and `  ·  {string.upper(mod.name)}` or "")
		refs.band.TextColor3 = mod and mod.color or Color3.fromRGB(190, 170, 255)
		local total = Dive.floorTime(floor) * (mod and mod.time or 1)
		local left = math.max(0, (player:GetAttribute("DiveEnds") or now) - now)
		refs.time.Text = fmtTime(left)
		refs.fill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
		local ready = player:GetAttribute("DiveReady")
		local collapsing = left <= Dive.COLLAPSE_WARNING and not ready
		refs.time.TextColor3 = collapsing and DANGER or C.white
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
			refs.hpFill.Size = UDim2.fromScale(frac, 1)
			refs.hpFill.BackgroundColor3 = frac < 0.35 and DANGER or Color3.fromRGB(90, 230, 130)
			refs.hpText.Text = `{math.ceil(hum.Health)} / {math.floor(hum.MaxHealth)}`
		end
		refs.fill.BackgroundColor3 = collapsing and DANGER or band.light
		local g = refs.fill:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = collapsing and ColorSequence.new(Color3.fromRGB(255, 120, 120), DANGER) or ColorSequence.new(band.light:Lerp(Color3.new(1, 1, 1), 0.3), band.light)
		end
		refs.timeScale.Scale = collapsing and (1 + math.abs(math.sin(os.clock() * 6)) * 0.12) or 1
		local loot = player:GetAttribute("DiveLoot") or 0
		local eggs = player:GetAttribute("DiveEggs") or 0
		local shards = player:GetAttribute("DiveShards") or 0
		refs.loot.Text = Theme.fmt(loot) .. (eggs > 0 and `  +{eggs} egg{eggs > 1 and "s" or ""}` or "") .. (shards > 0 and `  +{shards} shard{shards > 1 and "s" or ""}` or "")
		local bonus = math.floor(Dive.DEPTH_BONUS * (floor - (player:GetAttribute("DiveStart") or 1)) * 100 + 0.5)
		refs.status.Text = bonus > 0 and `AT RISK · +{bonus}% if banked` or "AT RISK"
		local party = player:GetAttribute("DiveParty") or 1
		if ready then
			refs.hint.Text = party > 1 and "You're at DEEPER - waiting for your team..." or "Going deeper..."
			refs.hint.TextColor3 = Color3.fromRGB(200, 170, 255)
		elseif collapsing then
			refs.hint.Text = "THE CAVE IS COLLAPSING! Pick a gate NOW!"
			refs.hint.TextColor3 = DANGER
		elseif bossName then
			refs.hint.Text = "Defeat the boss to unseal DEEPER  ·  or EXTRACT with your haul"
			refs.hint.TextColor3 = Color3.fromRGB(255, 190, 200)
		else
			refs.hint.Text = "Mine crystals!  EXTRACT = keep your haul  ·  DEEPER = richer floor"
			refs.hint.TextColor3 = C.white
		end
		if collapsing then
			danger = 0.35 + 0.25 * math.abs(math.sin(os.clock() * 4))
			if math.random() < dt * 2 then
				shake(0.18, 0.3)
			end
			if os.clock() - (refs.lastRumble or 0) > 3.5 then
				refs.lastRumble = os.clock()
				Sound.play("Rumble")
			end
		end
		-- the music races while the cave comes down
		Sound.setTempo(if collapsing then 1.12 else 1)
	end
	-- downed overlay + revive markers over downed teammates
	local downEnds = player:GetAttribute("DiveDowned")
	refs.downed.Visible = run ~= nil and downEnds ~= nil
	if refs.downed.Visible then
		local rev = player:GetAttribute("DiveRevive") or 0
		refs.downedSub.Text = rev > 0 and "A teammate is reviving you - hang on!" or `Crawl to a teammate - they can revive you  ·  {math.ceil(math.max(0, downEnds - now))}s`
		refs.reviveFill.Size = UDim2.fromScale(math.clamp(rev, 0, 1), 1)
		danger = math.max(danger, 0.5)
	end
	for _, other in Players:GetPlayers() do
		local char = other.Character
		local head = char and char:FindFirstChild("Head")
		local marker = head and head:FindFirstChild("ReviveMarker") :: BillboardGui?
		local show = other ~= player and run ~= nil and other:GetAttribute("DiveRun") == run and other:GetAttribute("DiveDowned") ~= nil
		if show and head and not marker then
			local bb = new("BillboardGui", { Name = "ReviveMarker", Size = UDim2.fromOffset(150, 56), StudsOffset = Vector3.new(0, 3.5, 0), AlwaysOnTop = true, LightInfluence = 0, Parent = head })
			Theme.text({ Size = UDim2.new(1, 0, 0, 30), Text = "REVIVE ME!", TextColor3 = Color3.fromRGB(130, 255, 170), Stroke = 2.5, MaxSize = 26, Parent = bb })
			local fill = Theme.bar(bb, UDim2.new(0.9, 0, 0, 12), UDim2.new(0.05, 0, 0, 36), Color3.fromRGB(110, 255, 160), Color3.fromRGB(60, 200, 120))
			fill.Name = "ReviveFill"
			marker = bb
		end
		if marker then
			if show then
				local fill = marker:FindFirstChild("ReviveFill", true) :: Frame?
				if fill then
					fill.Size = UDim2.fromScale(math.clamp(other:GetAttribute("DiveRevive") or 0, 0, 1), 1)
				end
			else
				marker:Destroy()
			end
		end
	end
	-- relic chips
	local relicIds = player:GetAttribute("DiveRelics") or ""
	if run and relicIds ~= refs.relicKey then
		refs.relicKey = relicIds
		for _, c in refs.relicChips:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i, id in string.split(relicIds, ",") do
			local r = (Dive :: any).RelicById[id]
			if r then
				local chip = Theme.glass({ Size = UDim2.fromOffset(200, 34), Color = Color3.fromRGB(40, 24, 70), Radius = 12, LayoutOrder = i, Parent = refs.relicChips })
				Theme.icon(r.icon, UDim2.fromOffset(30, 30), chip, { Position = UDim2.fromOffset(4, 2) })
				Theme.text({ Size = UDim2.new(1, -46, 1, -8), Position = UDim2.fromOffset(40, 4), Text = r.name, TextColor3 = r.color, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 1.6, MaxSize = 18, Parent = chip })
			end
		end
	end
	refs.relicChips.Visible = run ~= nil
	if not run and refs.offer.Visible then
		refs.offer.Visible = false
	end
	-- lobby countdown when standing near the pad
	local lobbyEnds = workspace:GetAttribute("DiveLobbyEnds")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local padDist = root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(Layout.DIVE_GATE.X, 0, Layout.DIVE_GATE.Z)).Magnitude or math.huge
	local nearPad = padDist <= Dive.LOBBY_RADIUS + 0.5
	if not run and lobbyEnds and nearPad then
		local left = math.max(0, lobbyEnds - now)
		local n = workspace:GetAttribute("DiveLobbyCount") or 1
		local daily = workspace:GetAttribute("DiveLobbyDaily") == true
		local txt = left > 0.4 and `{daily and "DAILY RIFT" or "DIVING"} IN {math.ceil(left)}...` or "DIVE!"
		if refs.lobby.Text ~= txt then
			refs.lobbyScale.Scale = 1.35
			Theme.tween(refs.lobbyScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			Sound.play("Click")
		end
		refs.lobby.Text = txt
		refs.lobbySub.Text = n > 1 and `{n} divers on the pad  ·  step off to cancel` or "Step off the pad to cancel  ·  friends can join now"
		local start = workspace:GetAttribute("DiveLobbyStart") or 1
		if daily then
			refs.lobbySub.Text = "Today's Daily Rift  ·  " .. refs.lobbySub.Text
		elseif start > 1 then
			refs.lobbySub.Text = `Starting on FLOOR {start}  ·  ` .. refs.lobbySub.Text
		elseif (State.data and State.data.diveDaily) and n > 1 then
			refs.lobbySub.Text = "Not everyone picked DAILY - normal dive  ·  " .. refs.lobbySub.Text
		end
		refs.lobby.Visible = true
		refs.lobbySub.Visible = true
	else
		refs.lobby.Visible = false
		refs.lobbySub.Visible = false
	end
	-- start floor / Daily Rift buttons while standing on or around the pad (pick before stepping on)
	local data = State.data
	local cp = data and data.diveCheckpoint or 1
	local showPicker = not run and padDist <= Dive.LOBBY_RADIUS + 7 and data ~= nil
	refs.picker.Visible = showPicker == true
	refs.dailyBox.Visible = showPicker == true and data.diveDaily == true
	if refs.dailyBox.Visible then
		local day = Dive.today()
		local relic = (Dive :: any).RelicById[Dive.dailyRelic(day)]
		local best = Dive.dailyBest(data, day)
		local resetIn = (day + 1) * 86400 - os.time()
		local nextTier = nil
		for i, t in Dive.DAILY_TIERS do
			if i > ((data.dailyRift and data.dailyRift.day == day) and data.dailyRift.paid or 0) then
				nextTier = t
				break
			end
		end
		refs.dailyInfo.Text = `Blessing: {relic and relic.name or "?"}  ·  ` .. (if best > 0 then `your best today: floor {best}` else "no run yet today") .. (if nextTier then `  ·  extract on floor {nextTier.floor}+ for +{nextTier.shards} shards` .. (nextTier.egg and " + egg" or "") else "  ·  all rewards claimed!") .. `  ·  new rift in {string.format("%d:%02d", resetIn // 3600, (resetIn % 3600) // 60)}`
	end
	if showPicker then
		local key = `{cp}:{data.diveStart}:{data.diveDaily}`
		if refs.pickerKey ~= key then
			refs.pickerKey = key
			for _, c in refs.picker:GetChildren() do
				if c:IsA("GuiButton") then
					c:Destroy()
				end
			end
			local f = 1
			local order = 0
			while f <= cp do
				order += 1
				local floor = f
				local chosen = not data.diveDaily and (data.diveStart or 1) == floor
				Theme.button({ Size = UDim2.fromOffset(130, 46), Color = chosen and Color3.fromRGB(190, 110, 255) or C.grey, Text = if cp > 1 then `Floor {floor}` else "Normal Dive", TextSize = 18, LayoutOrder = order, Parent = refs.picker }, function()
					State.call("DiveForge", "start", floor)
				end)
				f += 5
			end
			-- Daily Rift: same caves for everyone today, own leaderboard + daily rewards
			Theme.button({ Size = UDim2.fromOffset(150, 46), Color = data.diveDaily and Color3.fromRGB(230, 170, 40) or C.grey, Text = "DAILY RIFT", TextSize = 18, LayoutOrder = order + 1, Parent = refs.picker }, function()
				State.call("DiveForge", "daily", true)
			end)
		end
	end
	-- vignette: collapse pulse + hit flashes
	local flash = refs.vigFlash or 0
	refs.vigFlash = math.max(0, flash - dt * 1.6)
	setVignette(math.max(danger, flash))
end

-- Rocks -----------------------------------------------------------------------------------------

local function warnRing(pos: Vector3, r: number, dur: number, color: Color3?)
	local ring = new("Part", { Name = "RockWarn", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, r * 2, r * 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = color or DANGER, Material = Enum.Material.Neon, Transparency = 0.75, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
	local inner = new("Part", { Name = "RockWarnFill", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.14, 0.4, 0.4), CFrame = ring.CFrame, Color = Color3.fromRGB(255, 140, 90), Material = Enum.Material.Neon, Transparency = 0.45, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
	Theme.tween(inner, dur, { Size = Vector3.new(0.14, r * 2, r * 2) }, Enum.EasingStyle.Linear)
	Theme.tween(ring, dur, { Transparency = 0.35 }, Enum.EasingStyle.Linear)
	task.delay(dur + 0.05, function()
		ring:Destroy()
		inner:Destroy()
	end)
end

local function debris(pos: Vector3, color: Color3)
	for i = 1, 7 do
		local s = math.random() * 0.9 + 0.5
		local p = new("Part", { Size = Vector3.new(s, s * 0.8, s), CFrame = CFrame.new(pos + Vector3.new(0, 1.2, 0)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6), Color = color, Material = Enum.Material.Slate, Anchored = false, CanCollide = true, CanQuery = false, CanTouch = false, Parent = fxFolder })
		local a = i / 7 * math.pi * 2
		p.AssemblyLinearVelocity = Vector3.new(math.cos(a) * 16, 22 + math.random() * 10, math.sin(a) * 16)
		task.delay(1.4, function()
			Theme.tween(p, 0.4, { Transparency = 1 })
			task.wait(0.45)
			p:Destroy()
		end)
	end
	local dust = new("Part", { Size = Vector3.one, CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)), Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Parent = fxFolder })
	local pe = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(150, 140, 160)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 8) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(180, 30),
		Rate = 0,
		Parent = dust,
	})
	pe:Emit(16)
	task.delay(2, function()
		dust:Destroy()
	end)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

local function dropRock(pos: Vector3, impactAt: number, r: number, floor: number)
	-- sit the ring on the real (bumpy) cave floor
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -24, 0), groundParams)
	if hit then
		pos = hit.Position
	end
	local now = workspace:GetServerTimeNow()
	local dur = math.max(0.3, impactAt - now)
	warnRing(pos, r, dur)
	local band = Dive.band(floor)
	local rockColor = if band.zone == "Ember" then Color3.fromRGB(70, 46, 40) elseif band.zone == "Heart" then Color3.fromRGB(70, 44, 80) elseif band.zone == "Void" then Color3.fromRGB(60, 50, 80) else Color3.fromRGB(96, 100, 120)
	local size = r * 0.9
	local rock = new("Part", { Name = "FallingRock", Shape = Enum.PartType.Ball, Size = Vector3.new(size, size * 0.85, size), Color = rockColor, Material = Enum.Material.Slate, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Parent = fxFolder })
	local fall = math.min(dur, 0.55)
	local startY = pos.Y + 34
	-- hang at the ceiling (crumbling) until it is time to fall
	rock.CFrame = CFrame.new(pos.X, startY, pos.Z)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur - fall do
			rock.CFrame = CFrame.new(pos.X + (math.random() - 0.5) * 0.3, startY, pos.Z + (math.random() - 0.5) * 0.3) * CFrame.Angles(0, os.clock(), 0)
			RunService.RenderStepped:Wait()
		end
		Theme.tween(rock, fall, { CFrame = CFrame.new(pos + Vector3.new(0, size * 0.4, 0)) * CFrame.Angles(1.2, 2, 0.4) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(fall)
		debris(pos, rockColor)
		if (workspace.CurrentCamera.CFrame.Position - pos).Magnitude < 60 then
			Sound.play("RockImpact")
		end
		local cam = workspace.CurrentCamera
		local dist = (cam.CFrame.Position - pos).Magnitude
		if dist < 40 then
			shake(0.6 * (1 - dist / 40), 0.25)
		end
		Theme.tween(rock, 0.5, { Transparency = 1, Size = rock.Size * 0.6 })
		task.wait(0.55)
		rock:Destroy()
	end)
end

-- Monsters + boss --------------------------------------------------------------------------------

local function modelById(id: number): Model?
	for _, m in game:GetService("CollectionService"):GetTagged("Crystal") do
		if m:GetAttribute("CrystalId") == id then
			return m :: Model
		end
	end
	return nil
end

-- the monster flashes red right before it bites
local function windup(id: number)
	local m = modelById(id)
	if not m then
		return
	end
	local cam = workspace.CurrentCamera
	if (cam.CFrame.Position - m:GetPivot().Position).Magnitude < 45 and not m:GetAttribute("Growled") then
		-- one growl per wind-up burst, not on every single bite
		m:SetAttribute("Growled", true)
		Sound.play("MobGrowl")
		task.delay(2.5, function()
			if m.Parent then
				m:SetAttribute("Growled", nil)
			end
		end)
	end
	local hl = m:FindFirstChild("Windup") :: Highlight?
	if not hl then
		hl = new("Highlight", { Name = "Windup", FillColor = DANGER, OutlineColor = Color3.fromRGB(255, 220, 220), DepthMode = Enum.HighlightDepthMode.Occluded, Parent = m })
	end
	assert(hl, "windup highlight")
	hl.FillTransparency = 0.2
	hl.OutlineTransparency = 0
	Theme.tween(hl, 0.5, { FillTransparency = 1, OutlineTransparency = 1 })
end

local function groundAt(pos: Vector3): Vector3
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -24, 0), groundParams)
	return hit and hit.Position or pos
end

-- spitter orb: glowing ball arcs from the monster onto a warning ring
local function spit(from: Vector3, to: Vector3, at: number, r: number)
	to = groundAt(to)
	local dur = math.max(0.25, at - workspace:GetServerTimeNow())
	warnRing(to, r, dur, Color3.fromRGB(220, 80, 255))
	local orb = new("Part", { Name = "SpitOrb", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), Color = Color3.fromRGB(230, 90, 255), Material = Enum.Material.Neon, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
	new("PointLight", { Color = Color3.fromRGB(230, 90, 255), Range = 10, Brightness = 2, Parent = orb })
	new("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(240, 140, 255)), LightEmission = 1, Size = NumberSequence.new(0.6, 0), Lifetime = NumberRange.new(0.3, 0.5), Rate = 40, Speed = NumberRange.new(0, 1), Parent = orb })
	task.spawn(function()
		local t0 = os.clock()
		local peak = math.max(from.Y, to.Y) + 8
		while os.clock() - t0 < dur do
			local t = (os.clock() - t0) / dur
			local p = from:Lerp(to, t)
			local y = (1 - t) * (1 - t) * from.Y + 2 * (1 - t) * t * peak + t * t * to.Y
			orb.CFrame = CFrame.new(p.X, y, p.Z)
			RunService.RenderStepped:Wait()
		end
		orb.CFrame = CFrame.new(to + Vector3.new(0, 0.8, 0))
		Theme.tween(orb, 0.25, { Size = Vector3.new(r * 2, r * 2, r * 2), Transparency = 1 })
		Sound.play("Hit")
		task.wait(0.3)
		orb:Destroy()
	end)
end

-- boss slam: big ring, then a shockwave + dust + shake on impact
local function slam(pos: Vector3, r: number, at: number)
	pos = groundAt(pos)
	local dur = math.max(0.3, at - workspace:GetServerTimeNow())
	warnRing(pos, r, dur)
	task.delay(dur, function()
		local wave = new("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(255, 120, 140), Material = Enum.Material.Neon, Transparency = 0.2, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
		Theme.tween(wave, 0.45, { Size = Vector3.new(0.4, r * 2.3, r * 2.3), Transparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(0.5, function()
			wave:Destroy()
		end)
		for k = 1, 6 do
			local a = k / 6 * math.pi * 2
			debris(pos + Vector3.new(math.cos(a), 0, math.sin(a)) * r * 0.5, Color3.fromRGB(80, 70, 90))
		end
		Sound.play("RockImpact")
		local cam = workspace.CurrentCamera
		local dist = (cam.CFrame.Position - pos).Magnitude
		shake(1.4 * math.clamp(1 - dist / 70, 0.2, 1), 0.45)
	end)
end

-- boss charge: a glowing lane on the floor shows where it will run
local function chargeLane(from: Vector3, dir: Vector3, len: number, width: number, at: number)
	from = groundAt(from)
	local dur = math.max(0.3, at - workspace:GetServerTimeNow())
	local cf = CFrame.lookAt(from, from + dir) * CFrame.new(0, 0.3, -len / 2)
	local lane = new("Part", { Name = "ChargeLane", Size = Vector3.new(width, 0.12, len), CFrame = cf, Color = DANGER, Material = Enum.Material.Neon, Transparency = 0.75, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
	local fill = new("Part", { Name = "ChargeFill", Size = Vector3.new(width, 0.14, 0.4), CFrame = CFrame.lookAt(from, from + dir) * CFrame.new(0, 0.32, -0.2), Color = Color3.fromRGB(255, 160, 120), Material = Enum.Material.Neon, Transparency = 0.4, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
	Theme.tween(fill, dur, { Size = Vector3.new(width, 0.14, len), CFrame = cf * CFrame.new(0, 0.02, 0) }, Enum.EasingStyle.Linear)
	Theme.tween(lane, dur, { Transparency = 0.4 }, Enum.EasingStyle.Linear)
	task.delay(dur + 0.6, function()
		lane:Destroy()
		fill:Destroy()
	end)
end

-- Life Blooms: the healing orb bobs and spins (server builds them, the client animates)
local bloomBase: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local function animateBlooms()
	local t = os.clock()
	for _, m in game:GetService("CollectionService"):GetTagged("DiveHeal") do
		local orb = m:FindFirstChild("Orb") :: BasePart?
		if orb then
			local base = bloomBase[orb]
			if not base then
				base = orb.CFrame
				bloomBase[orb] = base
			end
			orb.CFrame = (base :: CFrame) * CFrame.new(0, math.sin(t * 2.2 + base.X) * 0.45, 0) * CFrame.Angles(0, t * 1.5, 0)
		end
	end
end

-- Transitions + results -------------------------------------------------------------------------

local function fadeIn(title: string, sub: string)
	refs.fade.Visible = true
	refs.fadeTitle.Text = title
	refs.fadeSub.Text = sub
	Theme.tween(refs.fade, 0.45, { BackgroundTransparency = 0 })
	Theme.tween(refs.fadeTitle, 0.45, { TextTransparency = 0 })
	Theme.tween(refs.fadeSub, 0.45, { TextTransparency = 0 })
end

local function fadeOut()
	Theme.tween(refs.fade, 0.6, { BackgroundTransparency = 1 })
	Theme.tween(refs.fadeTitle, 0.4, { TextTransparency = 1 })
	Theme.tween(refs.fadeSub, 0.4, { TextTransparency = 1 })
	task.delay(0.62, function()
		if refs.fade.BackgroundTransparency > 0.95 then
			refs.fade.Visible = false
		end
	end)
end

local REASON = {
	collapse = { "THE CAVE COLLAPSED!", "You were too slow" },
	crushed = { "CRUSHED!", "A rock knocked you out" },
	slain = { "KNOCKED OUT!", "The rift monsters got you" },
	fell = { "LOST IN THE CHASM!", "Watch your step on the bridges" },
	error = { "THE RIFT FLICKERED", "The cave could not form - try again" },
	left = { "YOU LEFT THE DIVE", "The haul stayed behind" },
}

-- End-of-dive summary: the haul counts up (or shows what was lost) and one big button sends you
-- straight back to the dive pad - the "one more run" moment.
local summaryToken = 0
local function showSummary(p: any, won: boolean)
	summaryToken += 1
	local token = summaryToken
	local old = Hud.overlay:FindFirstChild("DiveSummary")
	if old then
		old:Destroy()
	end
	local accent = if won then Color3.fromRGB(70, 200, 110) else Color3.fromRGB(220, 60, 80)
	local holder = new("Frame", { Name = "DiveSummary", Size = UDim2.fromOffset(600, 400), Position = UDim2.fromScale(0.5, 0.52), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 25, Parent = Hud.overlay })
	local sc = new("UIScale", { Scale = 0.3, Parent = holder })
	-- a hatch reveal (depth reward creature) plays first; the summary pops in after it
	local hatchOverlay = Hud.overlay:FindFirstChild("HatchOverlay") :: GuiObject?
	if hatchOverlay and hatchOverlay.Visible then
		holder.Visible = false
		while hatchOverlay.Visible and holder.Parent do
			task.wait(0.1)
		end
		holder.Visible = true
	end
	Theme.tween(sc, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	local card = Theme.glass({ Size = UDim2.fromScale(1, 1), Color = Color3.fromRGB(34, 20, 60), Radius = 26, Parent = holder })
	card.BackgroundTransparency = 0.03
	Theme.stroke(4, accent).Parent = card
	local reason = REASON[p.reason or ""] or REASON.collapse
	Theme.text({ Size = UDim2.new(1, -40, 0, 56), Position = UDim2.fromOffset(20, 14), Text = if won then "EXTRACTED!" else reason[1], TextColor3 = accent, Stroke = 4, MaxSize = 50, Parent = card })
	local floors = if (p.start or 1) < p.floor then `Floors {p.start or 1} - {p.floor}` else `Floor {p.floor}`
	Theme.text({ Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 70), Text = if won then floors else `{floors}  ·  {reason[2]}`, Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 22, Parent = card })
	if won and p.best and p.floor > p.best and p.best > 0 then
		local rec = Theme.text({ Size = UDim2.fromOffset(200, 40), Position = UDim2.new(1, -20, 0, -6), AnchorPoint = Vector2.new(1, 0), Text = "NEW RECORD!", TextColor3 = GOLD, Rotation = 8, Stroke = 3.5, MaxSize = 34, ZIndex = 4, Parent = card })
		local rs = new("UIScale", { Scale = 0, Parent = rec })
		task.delay(0.9, function()
			Theme.tween(rs, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			Sound.play("LevelUp")
		end)
	end
	-- coins: count the haul up, then the depth bonus on top (or strike out what was lost)
	local row = new("Frame", { Size = UDim2.new(1, -40, 0, 80), Position = UDim2.fromOffset(20, 108), BackgroundTransparency = 1, Parent = card })
	Theme.icon("coin", UDim2.fromOffset(70, 70), row, { Position = UDim2.new(0.5, -170, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5) })
	local amount = Theme.text({ Size = UDim2.fromOffset(260, 70), Position = UDim2.new(0.5, -90, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Text = "0", TextColor3 = if won then GOLD else Color3.fromRGB(200, 180, 190), TextXAlignment = Enum.TextXAlignment.Left, Stroke = 4, MaxSize = 64, Parent = row })
	local detail = Theme.text({ Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 190), Text = "", Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 21, Parent = card })
	task.spawn(function()
		local target = if won then (p.base or p.coins) else p.coins + (p.kept or 0)
		local t0 = os.clock()
		local dur = math.clamp(0.4 + target / 4000, 0.6, 1.4)
		while os.clock() - t0 < dur and amount.Parent do
			local t = (os.clock() - t0) / dur
			amount.Text = Theme.fmt(target * (1 - (1 - t) ^ 3))
			RunService.RenderStepped:Wait()
		end
		amount.Text = Theme.fmt(target)
		if not amount.Parent then
			return
		end
		if won then
			local bonus = math.floor(((p.bonus or 1) - 1) * 100 + 0.5)
			if bonus > 0 and target > 0 then
				task.wait(0.25)
				detail.Text = `+{bonus}% depth bonus`
				detail.TextColor3 = Color3.fromRGB(150, 255, 170)
				local t1 = os.clock()
				while os.clock() - t1 < 0.5 and amount.Parent do
					local t = (os.clock() - t1) / 0.5
					amount.Text = Theme.fmt(target + (p.coins - target) * t)
					RunService.RenderStepped:Wait()
				end
				amount.Text = Theme.fmt(p.coins)
				local ps = amount:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = amount })
				;(ps :: UIScale).Scale = 1.25
				Theme.tween(ps, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			end
			Sound.play("Collect")
		else
			-- a red line strikes the lost coins out
			local strike = new("Frame", { Size = UDim2.fromOffset(0, 6), Position = UDim2.new(0, -6, 0.5, -3), BackgroundColor3 = Color3.fromRGB(230, 50, 70), ZIndex = 5, Parent = amount })
			Theme.corner(3).Parent = strike
			Theme.tween(strike, 0.3, { Size = UDim2.fromOffset(amount.TextBounds.X + 12, 6) })
			detail.Text = if (p.kept or 0) > 0 then `Haul Insurance saved {Theme.fmt(p.kept)} coins` else "Extract before it's too late!"
			detail.TextColor3 = if (p.kept or 0) > 0 then GOLD else Color3.fromRGB(255, 170, 180)
		end
	end)
	-- eggs + shards
	local loot = new("Frame", { Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(20, 226), BackgroundTransparency = 1, Parent = card })
	Theme.list(Enum.FillDirection.Horizontal, 18, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = loot
	local function chip(icon: string, text: string, order: number)
		local f = new("Frame", { Size = UDim2.fromOffset(170, 46), BackgroundTransparency = 1, LayoutOrder = order, Parent = loot })
		Theme.icon(icon, UDim2.fromOffset(42, 42), f, { Position = UDim2.fromOffset(0, 2) })
		Theme.text({ Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(48, 0), Text = text, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = if won then C.white else Color3.fromRGB(200, 180, 190), Stroke = 2.5, MaxSize = 24, Parent = f })
	end
	local eggs = 0
	for _, n in p.eggs or {} do
		eggs += n
	end
	if eggs > 0 then
		chip("egg", `{eggs} Rift Egg{if eggs > 1 then "s" else ""}`, 1)
	end
	local shardTotal = p.shards or 0
	for _, d in p.depth or {} do
		shardTotal += d.shards or 0
	end
	if shardTotal > 0 then
		chip("gem", `{shardTotal} Shard{if shardTotal > 1 then "s" else ""}`, 2)
	end
	-- depth rewards just earned, or what the next record pays
	if won and p.depth and #p.depth > 0 then
		-- every depth tier reached at once: shards are in the chip above, list eggs + creatures here
		local extras = {}
		for _, d in p.depth do
			if d.egg then
				table.insert(extras, if d.egg == "RareRift" then "Rare Rift Egg" else "Rift Egg")
			end
			if d.creature then
				table.insert(extras, `SHINY {d.creature}`)
			end
		end
		local top = p.depth[#p.depth].floor
		local label = if #p.depth > 1 then `{#p.depth} DEPTH REWARDS (to floor {top})` else `DEPTH REWARD (floor {top})`
		Theme.text({ Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 280), Text = if #extras > 0 then `{label}: {table.concat(extras, " + ")}` else label, TextColor3 = GOLD, Stroke = 2, MaxSize = 20, Parent = card })
	elseif won and p.nextDepth then
		Theme.text({ Size = UDim2.new(1, -40, 0, 24), Position = UDim2.fromOffset(20, 282), Text = `Next depth reward - extract from floor {p.nextDepth.floor}: {p.nextDepth.text}`, TextColor3 = Color3.fromRGB(200, 185, 230), Font = Theme.FONT_BODY, Stroke = 1.5, MaxSize = 17, Parent = card })
	end
	-- buttons
	local function close()
		if holder.Parent then
			Theme.tween(sc, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.delay(0.22, function()
				holder:Destroy()
			end)
		end
	end
	Theme.button({ Size = UDim2.fromOffset(300, 64), Position = UDim2.new(0.5, -110, 1, -84), AnchorPoint = Vector2.new(0.5, 0), Color = C.purple, Text = if won then "DIVE AGAIN" else "TRY AGAIN", TextSize = 30, Parent = card }, function()
		close()
		State.call("Travel", "Dive")
	end)
	Theme.button({ Size = UDim2.fromOffset(150, 64), Position = UDim2.new(0.5, 170, 1, -84), AnchorPoint = Vector2.new(0.5, 0), Color = C.grey, Text = "OK", TextSize = 28, Parent = card }, close)
	task.delay(14, function()
		if summaryToken == token then
			close()
		end
	end)
end

function DiveCtl.start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "DiveFx"
	fxFolder.Parent = workspace
	buildHud()
	local cam = workspace.CurrentCamera
	RunService:BindToRenderStep("DiveShake", Enum.RenderPriority.Camera.Value + 1, function()
		if os.clock() < shakeUntil then
			local p = shakePower
			cam.CFrame *= CFrame.new((math.random() - 0.5) * p, (math.random() - 0.5) * p, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * p * 0.03)
		else
			shakePower = 0
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		updateHud(dt)
	end)
	RunService.RenderStepped:Connect(animateBlooms)

	State.onFx("DiveDescend", function(p)
		fadeIn(p.start and (p.daily and "DAILY RIFT" or "RIFT DIVE") or `FLOOR {p.floor}`, p.start and (p.daily and "Same cave for everyone today. How deep can you go?" or "Mine fast. Get out rich.") or p.band)
		Sound.play("RiftStart")
	end)
	State.onFx("DiveFloor", function(p)
		task.wait(0.25)
		fadeOut()
		local data = State.data
		if p.start and data and (data.stats.dives or 0) == 0 and not refs.tutorialShown then
			refs.tutorialShown = true
			task.spawn(function()
				task.wait(2.6)
				local steps = {
					{ "MINE CRYSTALS", "Everything you collect is AT RISK until you get out." },
					{ "EXTRACT = KEEP IT", "Walk into the green EXTRACT gate (behind you) to bank your haul." },
					{ "DEEPER = RICHER", "The far gate leads deeper: better crystals - but red rings mean falling rocks!" },
				}
				local card = Theme.glass({ Name = "DiveTutorial", Size = UDim2.fromOffset(560, 96), Position = UDim2.new(0.5, 0, 1, -184), AnchorPoint = Vector2.new(0.5, 1), Color = Color3.fromRGB(40, 24, 70), Radius = 20, Parent = Hud.gui })
				local title = Theme.text({ Size = UDim2.new(1, -40, 0, 34), Position = UDim2.fromOffset(20, 10), Text = "", TextColor3 = Color3.fromRGB(240, 200, 255), Stroke = 2.5, MaxSize = 30, Parent = card })
				local body = Theme.text({ Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(20, 48), Text = "", TextWrapped = true, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 19, Parent = card })
				local sc = new("UIScale", { Parent = card })
				for i, st in steps do
					if not player:GetAttribute("DiveRun") then
						break
					end
					title.Text = `{i}/3  ·  {st[1]}`
					body.Text = st[2]
					sc.Scale = 0.6
					Theme.tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
					Sound.play("Click")
					task.wait(5.5)
				end
				Theme.tween(sc, 0.25, { Scale = 0 })
				task.wait(0.3)
				card:Destroy()
			end)
		end
		local sub = p.start and `{p.band}  ·  {p.time}s until it collapses` or `{p.band}  ·  crystals worth more!`
		if p.layout == "hub" then
			sub = "DEEPER hides in one of the side caves - find it!"
		elseif p.layout == "loop" then
			sub = "A ring of caves - two ways to DEEPER"
		end
		Hud.banner(`FLOOR {p.floor}`, sub, Dive.band(p.floor).light:Lerp(Color3.fromRGB(60, 30, 100), 0.45), "gem")
		local mod = Dive.ModById[p.mod or ""]
		if mod then
			Hud.banner(string.upper(mod.name) .. "!", mod.desc, mod.color:Lerp(Color3.fromRGB(40, 20, 60), 0.35), "star")
		end
		if p.daily and p.start then
			local r = (Dive :: any).RelicById[Dive.dailyRelic(Dive.today())]
			if r then
				Hud.banner("DAILY BLESSING: " .. string.upper(r.name), r.desc, r.color:Lerp(Color3.fromRGB(40, 20, 70), 0.4), r.icon)
			end
		end
		if p.vault then
			task.delay(2.8, function()
				Hud.toast("A Treasure Vault is hidden on this floor!", "gold")
			end)
		end
		if p.chasm then
			task.delay(p.vault and 3.6 or 2.8, function()
				Hud.toast("Careful - a chasm splits the cave. Use the bridges!", "info")
			end)
		end
	end)
	State.onFx("DiveGain", function(p)
		Hud.floatText(`+{Theme.fmt(p.coins)}`, GOLD, UDim2.fromScale(0.5, 0.4))
		Sound.play("Collect")
		if p.egg then
			Hud.toast(`{p.egg == "RareRift" and "Rare Rift Egg" or "Rift Egg"} found! Extract to keep it`, "pink")
			Sound.play("Unlock")
		end
	end)
	State.onFx("DiveRocks", function(p)
		for _, r in p.rocks do
			dropRock(Vector3.new(r.x, r.y, r.z), p.at, p.r, p.floor)
		end
	end)
	State.onFx("DiveHurt", function()
		flashVignette(0.8)
		shake(1.1, 0.3)
		Sound.play("Crit")
	end)
	State.onFx("ForgeBought", function(p)
		local Dv = Dive :: any
		local u = Dv.UpgradeById[p.id]
		Hud.toast(`{u and u.name or p.id} upgraded to level {p.level}!`, "pink")
		Sound.play("Upgrade")
	end)
	State.onFx("RelicOffer", function(p)
		local cards = refs.offerCards
		for _, c in cards:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local token = os.clock()
		refs.offerToken = token
		for i, id in p.ids do
			local r = (Dive :: any).RelicById[id]
			if not r then
				continue
			end
			local card = new("TextButton", { Size = UDim2.fromOffset(230, 280), BackgroundColor3 = Color3.fromRGB(44, 26, 78), Text = "", AutoButtonColor = false, LayoutOrder = i, ZIndex = 22, Parent = cards })
			Theme.corner(20).Parent = card
			Theme.stroke(4, r.color).Parent = card
			Theme.gradient(Color3.fromRGB(70, 40, 120), Color3.fromRGB(30, 16, 56), 90).Parent = card
			local icon = Theme.icon(r.icon, UDim2.fromOffset(100, 100), card, { Position = UDim2.new(0.5, -50, 0, 22), ZIndex = 23 })
			icon.ImageColor3 = r.color:Lerp(Color3.new(1, 1, 1), 0.4)
			Theme.text({ Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 132), Text = r.name, TextColor3 = r.color, Stroke = 2.5, MaxSize = 30, ZIndex = 23, Parent = card })
			Theme.text({ Size = UDim2.new(1, -24, 0, 70), Position = UDim2.fromOffset(12, 178), Text = r.desc, TextWrapped = true, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 19, ZIndex = 23, Parent = card })
			local sc = new("UIScale", { Scale = 0.2, Parent = card })
			task.delay(0.08 * i, function()
				Theme.tween(sc, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
			card.MouseEnter:Connect(function()
				Theme.tween(sc, 0.12, { Scale = 1.05 })
			end)
			card.MouseLeave:Connect(function()
				Theme.tween(sc, 0.12, { Scale = 1 })
			end)
			card.Activated:Connect(function()
				if refs.offerToken ~= token then
					return
				end
				refs.offerToken = nil
				Sound.play("Click")
				State.call("DiveForge", "relic", id)
			end)
		end
		refs.offer.Visible = true
		Sound.play("Reveal")
		task.spawn(function()
			local ends = os.clock() + (p.time or 15)
			while refs.offerToken == token and os.clock() < ends do
				refs.offerSub.Text = `Pick one - it lasts for this dive  ·  {math.ceil(ends - os.clock())}s`
				task.wait(0.2)
			end
		end)
	end)
	State.onFx("RelicPicked", function(p)
		refs.offerToken = nil
		refs.offer.Visible = false
		local r = (Dive :: any).RelicById[p.id]
		if r then
			Hud.banner(string.upper(r.name), r.desc, r.color:Lerp(Color3.fromRGB(40, 20, 70), 0.4), r.icon)
		end
		Sound.play("Upgrade")
	end)
	State.onFx("DiveDowned", function(p)
		if p.me then
			shake(1.2, 0.5)
			Sound.play("Crit")
		else
			Hud.toast(`{p.name} is DOWN - stand next to them to revive!`, "bad")
		end
	end)
	State.onFx("DiveRevived", function(p)
		if p.me then
			Hud.banner("REVIVED!", "Back on your feet - thank your team!", Color3.fromRGB(70, 190, 110), "star")
		else
			Hud.toast(`{p.name} is back up!`, "good")
		end
		Sound.play("LevelUp")
	end)
	State.onFx("DiveSecondWind", function()
		Hud.banner("SECOND WIND!", "You shrugged off a deadly hit", Color3.fromRGB(230, 200, 90), "star")
		flashVignette(0.6)
		Sound.play("LevelUp")
	end)
	State.onFx("DiveFall", function()
		Hud.toast("You fell into the chasm!", "bad")
		shake(0.9, 0.3)
	end)
	State.onFx("DiveVaultOpen", function()
		Hud.banner("VAULT OPEN!", "Grab the treasure chest inside!", Color3.fromRGB(230, 160, 40), "star")
		Sound.play("Unlock")
	end)
	State.onFx("DiveChest", function(p)
		Hud.floatText(`+{Theme.fmt(p.coins)}`, GOLD, UDim2.fromScale(0.5, 0.4))
		Hud.toast((p.by == player.DisplayName and "Treasure!" or `{p.by} opened the chest!`) .. (p.egg and `  +1 {p.egg == "RareRift" and "Rare Rift Egg" or "Rift Egg"}` or ""), "gold")
		Hud.flyCoins(10)
		Sound.play("Deliver")
		local burst = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(p.pos + Vector3.new(0, 3, 0)), Color = GOLD, Material = Enum.Material.Neon, Transparency = 0.2, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
		Theme.tween(burst, 0.5, { Size = Vector3.new(14, 14, 14), Transparency = 1 })
		task.delay(0.55, function()
			burst:Destroy()
		end)
	end)
	State.onFx("DiveHeal", function(p)
		Hud.floatText(`+{p.amount} HP`, Color3.fromRGB(130, 255, 170), UDim2.fromScale(0.5, 0.46))
		Sound.play("Upgrade")
		local burst = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = CFrame.new(p.pos + Vector3.new(0, 3.4, 0)), Color = Color3.fromRGB(150, 255, 190), Material = Enum.Material.Neon, Transparency = 0.2, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
		Theme.tween(burst, 0.4, { Size = Vector3.new(9, 9, 9), Transparency = 1 })
		task.delay(0.45, function()
			burst:Destroy()
		end)
	end)
	State.onFx("MobWindup", function(p)
		windup(p.id)
	end)
	State.onFx("DiveSpit", function(p)
		spit(p.from, p.pos, p.at, p.r)
	end)
	State.onFx("DiveBomb", function(p)
		-- bomber armed: pink ring + the monster pulses brighter until it pops
		local dur = math.max(0.3, p.at - workspace:GetServerTimeNow())
		warnRing(groundAt(p.pos), p.r, dur, Color3.fromRGB(255, 90, 200))
		local m = modelById(p.id)
		if m then
			local hl = new("Highlight", { Name = "Fuse", FillColor = Color3.fromRGB(255, 120, 220), OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.7, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Parent = m })
			task.spawn(function()
				local t0 = os.clock()
				while hl.Parent and os.clock() - t0 < dur do
					local t = (os.clock() - t0) / dur
					hl.FillTransparency = 0.7 - 0.6 * t * (0.5 + 0.5 * math.sin(os.clock() * (10 + t * 30)))
					RunService.RenderStepped:Wait()
				end
			end)
		end
		Sound.play("MobGrowl")
	end)
	State.onFx("DiveBoom", function(p)
		local pos = groundAt(p.pos)
		local ball = new("Part", { Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 2, 0)), Color = Color3.fromRGB(255, 120, 220), Material = Enum.Material.Neon, Transparency = 0.1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = fxFolder })
		Theme.tween(ball, 0.35, { Size = Vector3.new(p.r * 2.2, p.r * 2.2, p.r * 2.2), Transparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(0.4, function()
			ball:Destroy()
		end)
		for k = 1, 5 do
			local a = k / 5 * math.pi * 2
			debris(pos + Vector3.new(math.cos(a), 0, math.sin(a)) * p.r * 0.4, Color3.fromRGB(90, 50, 100))
		end
		Sound.play("RockImpact")
		local dist = (workspace.CurrentCamera.CFrame.Position - pos).Magnitude
		shake(1.1 * math.clamp(1 - dist / 60, 0.15, 1), 0.35)
	end)
	State.onFx("DiveSlam", function(p)
		windup(p.id)
		slam(p.pos, p.r, p.at)
	end)
	State.onFx("DiveCharge", function(p)
		windup(p.id)
		chargeLane(p.from, p.dir, p.len, p.width, p.at)
	end)
	State.onFx("DiveBossRoar", function(p)
		windup(p.id)
		shake(0.8, 0.6)
		Sound.play("BossRoar")
	end)
	State.onFx("DiveBossSpawn", function(p)
		task.wait(1.2) -- after the floor banner
		Hud.banner("BOSS FLOOR!", `{p.name} guards the way down`, Color3.fromRGB(200, 40, 70), "rebirth")
		shake(0.6, 0.8)
		Sound.play("BossRoar")
	end)
	State.onFx("DiveBossDown", function(p)
		if p.checkpoint then
			task.delay(3, function()
				Hud.toast(`Checkpoint unlocked: you can now start dives on Floor {p.checkpoint}!`, "gold")
			end)
		end
		Hud.banner("BOSS DEFEATED!", `+{Theme.fmt(p.coins)} coins  ·  +1 {p.egg == "RareRift" and "Rare Rift Egg" or "Rift Egg"}  ·  DEEPER is open!`, Color3.fromRGB(240, 170, 40), "star")
		Hud.flyCoins(14)
		Sound.play("LevelUp")
		shake(1, 0.5)
	end)
	State.onFx("DiveReady", function(p)
		if not p.me then
			Hud.toast(`{p.name} wants to go DEEPER!`, "pink")
		end
	end)
	State.onFx("DiveMate", function(p)
		local what = p.reason == "extract" and "extracted with their haul" or (p.reason == "quit" and "left" or "lost their haul")
		Hud.toast(`{p.name} {what}`, p.reason == "extract" and "good" or "info")
	end)
	State.onFx("DiveExtract", function(p)
		local eggs = 0
		for _, n in p.eggs do
			eggs += n
		end
		local _ = eggs
		task.spawn(showSummary, p, true)
		Hud.flyCoins(math.clamp(math.floor(p.coins / 200), 6, 16))
		Sound.play("Deliver")
		local d = p.daily
		if d then
			local newBest = d.floor > d.prev
			Hud.banner(`DAILY RIFT: FLOOR {d.floor}`, newBest and (d.prev > 0 and `New best today! (was floor {d.prev})` or "Your score is on today's board!") or `Today's best stays floor {d.prev}`, Color3.fromRGB(200, 140, 30), "star")
			for i, r in d.rewards do
				task.delay(2.4 + i * 1.6, function()
					Hud.toast(`Daily reward (floor {r.floor}): +{r.shards} Rift Shards` .. (r.egg and `  +1 {r.egg == "RareRift" and "Rare Rift Egg" or "Rift Egg"}` or ""), "gold")
					Sound.play("Unlock")
				end)
			end
		end
	end)
	State.onFx("DiveLost", function(p)
		task.spawn(showSummary, p, false)
		flashVignette(1)
		shake(1.4, 0.6)
		refs.fade.Visible = false
	end)
end

return DiveCtl
