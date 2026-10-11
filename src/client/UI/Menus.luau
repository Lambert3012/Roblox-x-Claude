--!strict
-- All modal menus. Only one menu is open at a time; each menu rebuilds its content from State.data
-- whenever the data changes while it is open. Buttons only send requests - the server decides.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Creatures = require(Shared.Config.Creatures)
local Stats = require(Shared.Logic.Stats)
local Theme = require(script.Parent.Theme)
local State = require(script.Parent.Parent.Controllers.State)
local Sound = require(script.Parent.Parent.Controllers.Sound)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Menus = {}

local gui: any
local modal: Frame
local titleLabel: TextLabel
local body: Frame
local current: string? = nil
local currentArgs: any = nil
local builders: { [string]: (Frame, any, any) -> () } = {}
local TITLES = {
	Pets = "Creatures",
	Eggs = "Eggs",
	Upgrades = "Upgrades",
	Inventory = "Bag & Stats",
	Island = "Island & Zones",
	Rebirth = "Rebirth",
	Settings = "Settings",
	Zone = "Unlock Zone",
	Expedition = "Expeditions",
	Daily = "Daily Rewards",
	Forge = "Rift Forge",
}
local COLORS = {
	Pets = C.orange,
	Eggs = C.green,
	Upgrades = C.blue,
	Inventory = Color3.fromRGB(200, 140, 90),
	Island = C.pink,
	Rebirth = C.purple,
	Settings = C.grey,
	Zone = C.blue,
	Expedition = Color3.fromRGB(70, 170, 150),
	Daily = Color3.fromRGB(240, 160, 40),
	Forge = Color3.fromRGB(160, 90, 230),
}

-- shared UI state per menu (selected creature, tab...)
local ui = { petTab = "Inventory", selected = nil :: string?, eggTab = "Shop", upgradeTab = "Upgrades", forgeTab = "Upgrades" }

local function clear(f: Instance)
	for _, c in f:GetChildren() do
		c:Destroy()
	end
end

local function scroll(parent: Instance, size: UDim2, pos: UDim2?, layout: Instance): ScrollingFrame
	local s = new("ScrollingFrame", {
		Size = size,
		Position = pos or UDim2.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.stroke,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	})
	layout.Parent = s
	Theme.pad(6).Parent = s
	return s
end

local function rarityTag(parent: Instance, rarity: string, pos: UDim2, size: UDim2?)
	local f = new("Frame", { Size = size or UDim2.fromOffset(96, 22), Position = pos, BackgroundColor3 = Creatures.RARITY_COLOR[rarity], Parent = parent })
	Theme.corner(8).Parent = f
	Theme.stroke(2).Parent = f
	Theme.text({ Size = UDim2.new(1, -6, 1, -2), Position = UDim2.fromOffset(3, 1), Text = string.upper(rarity), Stroke = 1.5, MaxSize = 15, Parent = f })
	return f
end

local function bonusText(bonuses: { [string]: number }): string
	local parts = {}
	for _, k in Creatures.BONUS_TYPES do
		local v = bonuses[k]
		if v then
			table.insert(parts, `+{v}% {Creatures.BONUS_LABEL[k]}`)
		end
	end
	return table.concat(parts, "\n")
end

local function tabs(parent: Instance, names: { string }, active: string, onPick: (string) -> ())
	local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 42), BackgroundTransparency = 1, Parent = parent })
	Theme.list(Enum.FillDirection.Horizontal, 8).Parent = bar
	for i, n in names do
		Theme.button({ Size = UDim2.fromOffset(150, 38), Color = n == active and C.purple or C.grey, Text = n, TextSize = 20, LayoutOrder = i, Parent = bar }, function()
			onPick(n)
		end)
	end
	return bar
end

-- PETS ------------------------------------------------------------------------------------------

builders.Pets = function(root, data, args)
	local displaySlot = args and args.displaySlot
	if args and args.tab then
		ui.petTab = args.tab
		args.tab = nil
	end
	tabs(root, { "Inventory", "Index" }, ui.petTab, function(n)
		ui.petTab = n
		Menus.refresh()
	end)
	if ui.petTab == "Index" then
		-- one row per index set: progress, bonus, and the member cards
		local s = scroll(root, UDim2.new(1, 0, 1, -82), UDim2.fromOffset(0, 48), Theme.list(Enum.FillDirection.Vertical, 10))
		for order, set in Creatures.SETS do
			local lvl = Stats.setLevel(data, set)
			local have, shinies = 0, 0
			for _, id in set.members do
				have += data.discovered[id] and 1 or 0
				shinies += data.shinyDex[id] and 1 or 0
			end
			local row = Theme.panel({ Size = UDim2.new(1, -14, 0, 196), Color = if lvl > 0 then Color3.fromRGB(240, 252, 236) else C.panel, Radius = 14, StrokeWidth = 3, LayoutOrder = order, Parent = s })
			local band = new("Frame", { Size = UDim2.new(0, 8, 1, -20), Position = UDim2.fromOffset(10, 10), BackgroundColor3 = set.color, Parent = row })
			Theme.corner(4).Parent = band
			Theme.text({ Size = UDim2.fromOffset(260, 30), Position = UDim2.fromOffset(28, 8), Text = set.name, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 26, Parent = row })
			Theme.text({ Size = UDim2.fromOffset(260, 22), Position = UDim2.fromOffset(28, 38), Text = `{have} / {#set.members} found   ·   shiny {shinies} / {#set.members}`, TextColor3 = C.grey, Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 17, Parent = row })
			-- bonus box: what the set gives (x2 once every member was owned as a shiny)
			local parts = {}
			for _, k in Creatures.BONUS_TYPES do
				local v = set.bonuses[k]
				if v then
					table.insert(parts, `+{v * math.max(lvl, 1)}% {Creatures.BONUS_LABEL[k]}`)
				end
			end
			local box = new("Frame", { Size = UDim2.fromOffset(250, 120), Position = UDim2.fromOffset(28, 66), BackgroundColor3 = if lvl == 2 then Color3.fromRGB(205, 245, 255) elseif lvl == 1 then Color3.fromRGB(200, 240, 190) else Color3.fromRGB(232, 226, 240), Parent = row })
			Theme.corner(12).Parent = box
			Theme.stroke(2, if lvl > 0 then Color3.fromRGB(70, 150, 80) else C.stroke).Parent = box
			Theme.text({
				Size = UDim2.new(1, -16, 0, 24),
				Position = UDim2.fromOffset(8, 6),
				Text = if lvl == 2 then "SHINY SET - BONUS x2" elseif lvl == 1 then "SET COMPLETE" else "SET BONUS",
				TextColor3 = if lvl == 2 then Color3.fromRGB(20, 140, 190) elseif lvl == 1 then Color3.fromRGB(50, 140, 60) else C.grey,
				MaxSize = 18,
				Parent = box,
			})
			Theme.text({ Size = UDim2.new(1, -16, 0, 50), Position = UDim2.fromOffset(8, 32), Text = table.concat(parts, "\n"), TextColor3 = if lvl > 0 then Color3.fromRGB(40, 130, 60) else C.ink, Font = Theme.FONT_BODY, MaxSize = 18, Parent = box })
			Theme.text({
				Size = UDim2.new(1, -16, 0, 26),
				Position = UDim2.fromOffset(8, 88),
				Text = if lvl == 2 then "Maxed!" elseif lvl == 1 then "All shiny = x2" else "Find all to unlock",
				TextColor3 = C.grey,
				Font = Theme.FONT_BODY,
				MaxSize = 15,
				Parent = box,
			})
			-- member cards
			local cards = new("Frame", { Size = UDim2.new(1, -300, 0, 150), Position = UDim2.fromOffset(292, 38), BackgroundTransparency = 1, Parent = row })
			Theme.list(Enum.FillDirection.Horizontal, 8).Parent = cards
			for i, id in set.members do
				local def = Creatures.ById[id]
				local known = data.discovered[id]
				local card = Theme.panel({ Size = UDim2.fromOffset(104, 146), Color = known and C.panel2 or Color3.fromRGB(210, 205, 225), Radius = 12, StrokeWidth = 3, LayoutOrder = i, Parent = cards })
				local icon = Theme.creatureIcon(id, UDim2.new(1, -8, 0, 76), card, not known)
				icon.Position = UDim2.fromOffset(4, 4)
				if data.shinyDex[id] then
					Theme.shiny(icon)
				end
				Theme.text({ Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, 82), Text = known and def.name or "???", TextColor3 = C.ink, MaxSize = 17, Parent = card })
				rarityTag(card, def.rarity, UDim2.new(0.5, -46, 0, 108), UDim2.fromOffset(92, 22))
				if def.exclusive and not known then
					Theme.text({ Size = UDim2.new(1, -8, 0, 30), Position = UDim2.fromOffset(4, 40), Text = def.exclusive, TextColor3 = C.white, Font = Theme.FONT_BODY, Stroke = 1.5, TextWrapped = true, MaxSize = 13, ZIndex = 3, Parent = card })
				end
			end
		end
		Theme.text({
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.new(0, 0, 1, -28),
			Text = `Discovered {Stats.countDiscovered(data)} / {#Creatures.List} creatures   ·   Shinies {Stats.countShinies(data)}`,
			TextColor3 = C.ink,
			MaxSize = 22,
			Parent = root,
		})
		return
	end

	-- inventory grid (left) + detail panel (right)
	local away = {}
	for _, ex in data.expeditions do
		for _, u in ex.pets do
			away[u] = true
		end
	end
	local list = {}
	for uid, pet in data.pets do
		table.insert(list, { uid = uid, id = pet.id, golden = pet.golden, shiny = pet.shiny, level = (Stats.petLevel(pet)), power = Stats.petPower(pet), eq = table.find(data.equipped, uid) ~= nil })
	end
	table.sort(list, function(a, b)
		if a.eq ~= b.eq then
			return a.eq
		end
		if a.power ~= b.power then
			return a.power > b.power
		end
		return a.uid < b.uid
	end)
	if ui.selected and not data.pets[ui.selected] then
		ui.selected = nil
	end
	if not ui.selected and list[1] then
		ui.selected = list[1].uid
	end

	local grid = new("UIGridLayout", { CellSize = UDim2.fromOffset(96, 104), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	local s = scroll(root, UDim2.new(0.62, 0, 1, -100), UDim2.fromOffset(0, 48), grid)
	for i, e in list do
		local def = Creatures.ById[e.id]
		local sel = e.uid == ui.selected
		local card = new("TextButton", { Size = UDim2.fromOffset(96, 104), BackgroundColor3 = sel and Color3.fromRGB(255, 240, 200) or C.panel, Text = "", AutoButtonColor = false, LayoutOrder = i, Parent = s })
		Theme.corner(12).Parent = card
		Theme.stroke(sel and 4 or 3, sel and C.orange or Creatures.RARITY_COLOR[def.rarity]).Parent = card
		Theme.petIcon(e.id, e.shiny, UDim2.new(1, -6, 0, 72), card).Position = UDim2.fromOffset(3, 3)
		if e.shiny then
			card.BackgroundColor3 = Color3.fromRGB(215, 245, 255)
		end
		if e.golden then
			card.BackgroundColor3 = Color3.fromRGB(255, 226, 130)
			Theme.icon("star", UDim2.fromOffset(28, 28), card, { Position = UDim2.new(1, -2, 0, -6), AnchorPoint = Vector2.new(1, 0), ZIndex = 4 })
		end
		Theme.text({ Size = UDim2.new(1, -6, 0, 20), Position = UDim2.fromOffset(3, 78), Text = def.name, TextColor3 = C.ink, MaxSize = 16, Parent = card })
		if e.level > 1 then
			local maxed = e.level >= Economy.PetLevel.MAX
			local pill = new("Frame", { Size = UDim2.fromOffset(maxed and 46 or 38, 20), Position = UDim2.new(1, 4, 0, 26), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = maxed and Color3.fromRGB(240, 90, 160) or C.blue, ZIndex = 4, Parent = card })
			new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pill })
			Theme.stroke(2).Parent = pill
			Theme.text({ Size = UDim2.new(1, -4, 1, -2), Position = UDim2.fromOffset(2, 1), Text = maxed and "MAX" or `Lv{e.level}`, Stroke = 1.5, MaxSize = 14, ZIndex = 5, Parent = pill })
		end
		if e.eq then
			local tag = new("Frame", { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(-6, -6), BackgroundColor3 = C.green, Parent = card })
			new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tag })
			Theme.stroke(2).Parent = tag
			Theme.text({ Size = UDim2.fromScale(1, 1), Text = "E", Stroke = 1.5, MaxSize = 18, Parent = tag })
		end
		if away[e.uid] then
			local tag = new("Frame", { Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 48), BackgroundColor3 = Color3.fromRGB(70, 170, 150), Parent = card })
			Theme.corner(8).Parent = tag
			Theme.stroke(2).Parent = tag
			Theme.text({ Size = UDim2.new(1, -6, 1, -2), Position = UDim2.fromOffset(3, 1), Text = "DIGGING", Stroke = 1.5, MaxSize = 14, Parent = tag })
		end
		card.Activated:Connect(function()
			ui.selected = e.uid
			Sound.play("Click")
			Menus.refresh()
		end)
	end
	if #list == 0 then
		Theme.text({ Size = UDim2.new(0.62, 0, 0, 60), Position = UDim2.fromOffset(0, 120), Text = "No creatures yet - hatch an egg!", TextColor3 = C.ink, MaxSize = 24, Parent = root })
	end

	-- bottom bar: slots, equip best
	local slots = Stats.petSlots(data)
	Theme.text({
		Size = UDim2.new(0.4, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, -40),
		Text = `Equipped {#data.equipped} / {slots}   ·   {Stats.countPets(data)} / {Economy.PET_INVENTORY_CAP} creatures`,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxSize = 20,
		Parent = root,
	})
	Theme.button({ Size = UDim2.fromOffset(150, 40), Position = UDim2.new(0.62, -158, 1, -44), Color = C.green, Text = "Equip Best", TextSize = 20, Parent = root }, function()
		State.call("PetAction", "equipBest")
	end)

	-- detail panel
	local detail = Theme.panel({ Size = UDim2.new(0.38, -12, 1, -54), Position = UDim2.new(0.62, 12, 0, 48), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	local sel = ui.selected and data.pets[ui.selected]
	if not sel then
		return
	end
	local def = Creatures.ById[sel.id]
	local uid = ui.selected :: string
	Theme.petIcon(def.id, sel.shiny, UDim2.new(1, -20, 0, 130), detail).Position = UDim2.fromOffset(10, 6)
	Theme.text({
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 136),
		Text = (sel.shiny and "Shiny " or "") .. (sel.golden and "Golden " or "") .. def.name,
		TextColor3 = if sel.shiny then Color3.fromRGB(20, 150, 200) elseif sel.golden then Color3.fromRGB(214, 140, 0) else C.ink,
		MaxSize = 28,
		Parent = detail,
	})
	rarityTag(detail, def.rarity, UDim2.new(0.5, -55, 0, 168), UDim2.fromOffset(110, 24))
	Theme.text({ Size = UDim2.new(1, -20, 0, 50), Position = UDim2.fromOffset(10, 196), Text = bonusText(Stats.petBonusesOf(sel)), TextColor3 = Color3.fromRGB(50, 140, 70), Font = Theme.FONT_BODY, MaxSize = 18, Parent = detail })
	-- level + xp bar: creatures level up while they follow you (mining) or dig on expeditions
	local level, into, need = Stats.petLevel(sel)
	local maxed = need == 0
	Theme.text({ Size = UDim2.new(0.5, -10, 0, 22), Position = UDim2.fromOffset(10, 250), Text = maxed and "MAX LEVEL" or `Level {level}`, TextColor3 = maxed and Color3.fromRGB(220, 60, 150) or C.blue, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 20, Parent = detail })
	Theme.text({ Size = UDim2.new(0.5, -10, 0, 22), Position = UDim2.new(0.5, 0, 0, 250), Text = maxed and `+{math.floor((level - 1) * Economy.PetLevel.PER_LEVEL * 100 + 0.5)}% all` or `{into} / {need} XP`, TextColor3 = C.grey, Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Right, MaxSize = 16, Parent = detail })
	local xpBar = new("Frame", { Size = UDim2.new(1, -20, 0, 14), Position = UDim2.fromOffset(10, 274), BackgroundColor3 = Color3.fromRGB(60, 50, 80), Parent = detail })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = xpBar })
	Theme.stroke(2).Parent = xpBar
	local fill = new("Frame", { Size = UDim2.fromScale(maxed and 1 or math.clamp(into / math.max(need, 1), 0.04, 1), 1), BackgroundColor3 = maxed and Color3.fromRGB(240, 90, 160) or Color3.fromRGB(90, 190, 255), Parent = xpBar })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local eq = table.find(data.equipped, uid) ~= nil
	if not sel.golden and not sel.shiny then
		local same = 0
		for _, pet in data.pets do
			if pet.id == sel.id and not pet.golden and not pet.shiny then
				same += 1
			end
		end
		local fuse = Theme.button({ Size = UDim2.new(1, -20, 0, 42), Position = UDim2.new(0, 10, 1, displaySlot and -146 or -98), Color = Color3.fromRGB(240, 170, 40), Text = `Make Golden ({math.min(same, Economy.FUSE_COUNT)}/{Economy.FUSE_COUNT})`, TextSize = 18, Parent = detail }, function()
			if State.call("PetAction", "fuse", uid) then
				Sound.play("Reveal")
			end
		end)
		Theme.setButton(fuse, nil, nil, same < Economy.FUSE_COUNT)
	end
	if displaySlot then
		Theme.button({ Size = UDim2.new(1, -20, 0, 42), Position = UDim2.new(0, 10, 1, -98), Color = C.pink, Text = `Place on Stand {displaySlot}`, TextSize = 20, Parent = detail }, function()
			if State.call("SetDisplay", displaySlot, uid) then
				Menus.close()
			end
		end)
	end
	Theme.button({ Size = UDim2.new(0.5, -14, 0, 42), Position = UDim2.new(0, 10, 1, -50), Color = eq and C.orange or C.green, Text = eq and "Unequip" or "Equip", TextSize = 20, Parent = detail }, function()
		State.call("PetAction", eq and "unequip" or "equip", uid)
	end)
	local releaseValue = Creatures.RELEASE_VALUE[def.rarity] * (if sel.shiny then Economy.Shiny.RELEASE_MULT else 1)
	local releaseBtn: TextButton
	releaseBtn = Theme.button({ Size = UDim2.new(0.5, -14, 0, 42), Position = UDim2.new(0.5, 4, 1, -50), Color = C.red, Text = `Release +{releaseValue}`, TextSize = 16, Parent = detail }, function()
		if releaseBtn:GetAttribute("Armed") then
			State.call("PetAction", "release", uid)
		else
			releaseBtn:SetAttribute("Armed", true)
			Theme.setButton(releaseBtn, "Tap again!", C.red)
			task.delay(2, function()
				if releaseBtn.Parent then
					releaseBtn:SetAttribute("Armed", nil)
					Theme.setButton(releaseBtn, `Release +{releaseValue}`)
				end
			end)
		end
	end)
end

-- EGGS ------------------------------------------------------------------------------------------

local function eggCard(parent: Instance, eggId: string, data: any, order: number, stored: number?)
	local egg = Creatures.Eggs[eggId]
	local card = Theme.panel({ Size = UDim2.new(1, -12, 0, 150), Color = C.panel, Radius = 14, StrokeWidth = 3, LayoutOrder = order, Parent = parent })
	Theme.viewport(Theme.eggModel(eggId), UDim2.fromOffset(110, 130), card, 200, 2).Position = UDim2.fromOffset(8, 10)
	Theme.text({ Size = UDim2.fromOffset(220, 30), Position = UDim2.fromOffset(120, 8), Text = egg.name, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 26, Parent = card })
	-- shiny odds pill (rift eggs from dives roll shinies far more often)
	local rift = eggId == "Rift" or eggId == "RareRift"
	local pill = new("Frame", { Size = UDim2.fromOffset(118, 26), Position = UDim2.new(1, -300, 0, 10), BackgroundColor3 = rift and Color3.fromRGB(60, 190, 230) or Color3.fromRGB(150, 205, 225), Parent = card })
	Theme.corner(13).Parent = pill
	Theme.stroke(2).Parent = pill
	Theme.icon("star", UDim2.fromOffset(22, 22), pill, { Position = UDim2.fromOffset(3, 2) })
	Theme.text({ Size = UDim2.new(1, -30, 1, -4), Position = UDim2.fromOffset(26, 2), Text = `Shiny {rift and Economy.Shiny.RIFT_CHANCE or Economy.Shiny.CHANCE}%`, Stroke = 1.5, MaxSize = 16, Parent = pill })
	-- odds row
	local odds = new("Frame", { Size = UDim2.new(1, -300, 0, 92), Position = UDim2.fromOffset(120, 42), BackgroundTransparency = 1, Parent = card })
	Theme.list(Enum.FillDirection.Horizontal, 4).Parent = odds
	for i, entry in egg.chances do
		local def = Creatures.ById[entry.id]
		local known = data.discovered[entry.id]
		local cell = new("Frame", { Size = UDim2.fromOffset(62, 92), BackgroundColor3 = Creatures.RARITY_COLOR[def.rarity], BackgroundTransparency = 0.55, LayoutOrder = i, Parent = odds })
		Theme.corner(10).Parent = cell
		Theme.creatureIcon(def.id, UDim2.fromOffset(58, 54), cell, not known).Position = UDim2.fromOffset(2, 2)
		Theme.text({ Size = UDim2.new(1, -4, 0, 18), Position = UDim2.fromOffset(2, 54), Text = (entry.chance >= 1 and tostring(entry.chance) or tostring(entry.chance)) .. "%", Stroke = 1.5, MaxSize = 16, Parent = cell })
		Theme.text({ Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 74), Text = known and def.name or "???", TextColor3 = C.ink, Font = Theme.FONT_BODY, MaxSize = 11, Parent = cell })
	end
	local triple = (data.buildings.Incubator or 1) >= 3
	if stored then
		Theme.text({ Size = UDim2.fromOffset(160, 28), Position = UDim2.new(1, -170, 0, 12), Text = `x{stored} stored`, TextColor3 = C.purple, MaxSize = 24, Parent = card })
		Theme.button({ Size = UDim2.fromOffset(160, 46), Position = UDim2.new(1, -170, 0, 46), Color = C.pink, Text = "Hatch", Parent = card }, function()
			if State.call("HatchStored", eggId, 1) then
				Menus.close()
			end
		end)
		if triple and stored >= 3 then
			Theme.button({ Size = UDim2.fromOffset(160, 40), Position = UDim2.new(1, -170, 0, 98), Color = C.purple, Text = "Hatch x3", TextSize = 20, Parent = card }, function()
				if State.call("HatchStored", eggId, 3) then
					Menus.close()
				end
			end)
		end
	else
		local price = egg.price :: number
		local locked = egg.zone and not data.zones[egg.zone]
		Theme.coinIcon(26, card).Position = UDim2.new(1, -170, 0, 14)
		Theme.text({ Size = UDim2.fromOffset(130, 28), Position = UDim2.new(1, -140, 0, 12), Text = Theme.fmt(price), TextColor3 = Color3.fromRGB(220, 150, 0), TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 26, Parent = card })
		local b1 = Theme.button({ Size = UDim2.fromOffset(160, 46), Position = UDim2.new(1, -170, 0, 46), Color = C.green, Text = locked and "Zone locked" or "Buy x1", Parent = card }, function()
			if State.call("BuyEgg", eggId, 1) then
				Menus.close()
			end
		end)
		Theme.setButton(b1, nil, nil, locked or data.coins < price)
		if triple then
			local b3 = Theme.button({ Size = UDim2.fromOffset(160, 40), Position = UDim2.new(1, -170, 0, 98), Color = C.purple, Text = `Buy x3 ({Theme.fmt(price * 3)})`, TextSize = 16, Parent = card }, function()
				if State.call("BuyEgg", eggId, 3) then
					Menus.close()
				end
			end)
			Theme.setButton(b3, nil, nil, locked or data.coins < price * 3)
		else
			Theme.text({ Size = UDim2.fromOffset(160, 36), Position = UDim2.new(1, -170, 0, 100), Text = "Buy at the egg's station", TextColor3 = C.grey, Font = Theme.FONT_BODY, TextWrapped = true, MaxSize = 14, Parent = card })
		end
	end
end

builders.Eggs = function(root, data, args)
	if args and args.tab == "stored" then
		ui.eggTab = "Stored"
	elseif args and args.egg then
		ui.eggTab = "Shop"
	end
	local storedCount = 0
	for _, n in data.eggs do
		storedCount += n
	end
	tabs(root, { "Shop", `Stored ({storedCount})` }, ui.eggTab == "Shop" and "Shop" or `Stored ({storedCount})`, function(n)
		ui.eggTab = n == "Shop" and "Shop" or "Stored"
		currentArgs = nil
		Menus.refresh()
	end)
	local s = scroll(root, UDim2.new(1, 0, 1, -48), UDim2.fromOffset(0, 48), Theme.list(Enum.FillDirection.Vertical, 10))
	if ui.eggTab == "Shop" then
		local order = 0
		for _, id in Creatures.SHOP_EGGS do
			order += 1
			if args and args.egg == id then
				order = -1
			end
			eggCard(s, id, data, order)
		end
	else
		local any = false
		for id, n in data.eggs do
			if n > 0 then
				any = true
				eggCard(s, id, data, 1, n)
			end
		end
		if not any then
			Theme.text({ Size = UDim2.new(1, 0, 0, 80), Text = "No stored eggs. Deliver Rift Cargo to your island to earn Rift Eggs!", TextColor3 = C.ink, TextWrapped = true, MaxSize = 22, Parent = s })
		end
		Theme.text({ Size = UDim2.new(1, 0, 0, 30), Text = "Stored eggs hatch at the Incubator on your island.", TextColor3 = C.grey, Font = Theme.FONT_BODY, MaxSize = 16, LayoutOrder = 99, Parent = s })
	end
end

-- UPGRADES --------------------------------------------------------------------------------------

builders.Upgrades = function(root, data)
	tabs(root, { "Upgrades", "Pickaxes" }, ui.upgradeTab or "Upgrades", function(n)
		ui.upgradeTab = n
		Menus.refresh()
	end)
	if ui.upgradeTab == "Pickaxes" then
		local grid = new("UIGridLayout", { CellSize = UDim2.fromOffset(190, 250), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder })
		local ps = scroll(root, UDim2.new(1, 0, 1, -48), UDim2.fromOffset(0, 48), grid)
		for i, pk in Economy.Pickaxes do
			local owned = data.pickaxes[pk.id]
			local eq = (data.pickaxe or "Rift") == pk.id
			local card = Theme.panel({ Size = UDim2.fromOffset(190, 250), Color = eq and Color3.fromRGB(226, 255, 220) or C.panel, Radius = 18, StrokeWidth = 3, LayoutOrder = i, Parent = ps })
			-- painted pickaxe icon, gently bobbing; locked ones are darkened
			local PickaxeAssets = require(game:GetService("ReplicatedStorage").Shared.Config.PickaxeAssets) :: any
			local glowBg = new("Frame", { Size = UDim2.fromOffset(104, 104), Position = UDim2.new(0.5, 0, 0, 62), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = pk.glow, BackgroundTransparency = 0.7, Parent = card })
			new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = glowBg })
			local art = new("ImageLabel", { Size = UDim2.fromOffset(118, 118), Position = UDim2.new(0.5, 0, 0, 62), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = PickaxeAssets.Icons[pk.id] or "", ImageColor3 = owned and Color3.new(1, 1, 1) or Color3.fromRGB(150, 150, 170), Parent = card })
			task.spawn(function()
				local t0 = os.clock() + i
				while art.Parent do
					art.Rotation = math.sin((os.clock() - t0) * 2) * 6
					task.wait()
				end
			end)
			Theme.text({ Size = UDim2.new(1, -16, 0, 26), Position = UDim2.fromOffset(8, 118), Text = pk.name, TextColor3 = C.ink, MaxSize = 22, Parent = card })
			Theme.text({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 146), Text = string.format("x%.1f damage  -  +%d%% crit", pk.dmg, math.floor(pk.crit * 100 + 0.5)), TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, MaxSize = 16, Parent = card })
			local label = eq and "EQUIPPED" or (owned and "Equip" or Theme.fmt(pk.cost))
			local b = Theme.button({ Size = UDim2.new(1, -20, 0, 46), Position = UDim2.new(0, 10, 1, -54), Color = eq and C.purple or (owned and C.blue or C.green), Text = label, TextSize = 20, Parent = card }, function()
				if State.call("Pickaxe", owned and "equip" or "buy", pk.id) then
					Sound.play("Upgrade")
				end
			end)
			Theme.setButton(b, nil, nil, eq or (not owned and data.coins < pk.cost))
		end
		return
	end
	local s = scroll(root, UDim2.new(1, 0, 1, -48), UDim2.fromOffset(0, 48), Theme.list(Enum.FillDirection.Vertical, 8))
	local catColor = { Mining = C.blue, Backpack = Color3.fromRGB(200, 140, 90), Movement = C.green, Creatures = C.orange, Island = C.pink }
	for i, u in Economy.Upgrades do
		local level = data.upgrades[u.id] or 0
		local cost = Economy.upgradeCost(u.id, level)
		local row = Theme.panel({ Size = UDim2.new(1, -12, 0, 76), Color = C.panel, Radius = 14, StrokeWidth = 3, LayoutOrder = i, Parent = s })
		local cat = new("Frame", { Size = UDim2.fromOffset(10, 60), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = catColor[u.category] or C.grey, Parent = row })
		Theme.corner(5).Parent = cat
		Theme.text({ Size = UDim2.fromOffset(300, 28), Position = UDim2.fromOffset(28, 6), Text = `{u.name}  Lv {level}/{u.max}`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, Parent = row })
		local nowV = u.format(u.effect(level))
		local nextV = cost and u.format(u.effect(level + 1)) or "MAX"
		Theme.text({ Size = UDim2.fromOffset(360, 24), Position = UDim2.fromOffset(28, 40), Text = `{u.category}:  {nowV}  →  {nextV}`, TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 18, Parent = row })
		local b = Theme.button({ Size = UDim2.fromOffset(180, 50), Position = UDim2.new(1, -190, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = C.green, Text = cost and Theme.fmt(cost) or "MAXED", Parent = row }, function()
			if State.call("BuyUpgrade", u.id) then
				Sound.play("Upgrade")
			end
		end)
		if cost then
			Theme.coinIcon(24, b).Position = UDim2.fromOffset(10, 13)
		end
		Theme.setButton(b, nil, cost and (data.coins >= cost and C.green or C.grey) or C.purple, not cost or data.coins < cost)
	end
end

-- INVENTORY -------------------------------------------------------------------------------------

builders.Inventory = function(root, data)
	local left = Theme.panel({ Size = UDim2.new(0.5, -6, 1, 0), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	local right = Theme.panel({ Size = UDim2.new(0.5, -6, 1, 0), Position = UDim2.new(0.5, 6, 0, 0), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	local function lines(parent: Instance, title: string, rows: { string })
		Theme.text({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 8), Text = title, TextColor3 = C.purple, MaxSize = 26, Parent = parent })
		local holder = new("Frame", { Size = UDim2.new(1, -20, 1, -50), Position = UDim2.fromOffset(10, 44), BackgroundTransparency = 1, Parent = parent })
		Theme.list(Enum.FillDirection.Vertical, 4).Parent = holder
		for i, r in rows do
			Theme.text({ Size = UDim2.new(1, 0, 0, 24), Text = r, TextColor3 = C.ink, Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 18, LayoutOrder = i, Parent = holder })
		end
	end
	local b = Stats.petBonuses(data)
	local sb = Stats.sellBreakdown(data)
	lines(left, "Your Bag", {
		`Crystals: {Theme.fmt(data.backpack.count)} / {Theme.fmt(Stats.capacity(data))}`,
		`Bag value: {Theme.fmt(sb.base)} coins (+{Theme.fmt(sb.petBonus + sb.rebirthBonus)} bonus)`,
		`Coins: {Theme.fmt(data.coins)}`,
		`Stored eggs: {(function()
			local n = 0
			for _, c in data.eggs do
				n += c
			end
			return n
		end)()}`,
		`Creatures: {Stats.countPets(data)} / {Economy.PET_INVENTORY_CAP}`,
		`Rebirths: {data.rebirths}  ·  Rebirth points: {data.rebirthPoints}`,
		"",
		`RIFT DIVE  ·  deepest floor: {data.stats.diveBest or 0}`,
		`Dives extracted: {data.stats.dives or 0}  ·  Bosses beaten: {data.stats.bosses or 0}`,
		`Rift Shards: {data.shards or 0}  ·  start up to floor {data.diveCheckpoint or 1}`,
		`Daily Rift best today: floor {(data.dailyRift and data.dailyRift.day == os.time() // 86400) and data.dailyRift.best or 0}  ·  daily runs: {data.stats.dailyRifts or 0}`,
	})
	lines(right, "Total Bonuses", {
		`Mining damage: {math.floor(Stats.damage(data) * 10 + 0.5) / 10} per hit (+{b.Mining}% creatures)`,
		`Swing speed: {math.floor(1 / Stats.cooldown(data) * 10 + 0.5) / 10} hits/s`,
		`Sell value: +{b.Sell + (data.perks.Haul or 0) * 10}%`,
		`Backpack: +{b.Capacity + (data.perks.Satchel or 0) * 15}%`,
		`Walk speed: {math.floor(Stats.walkSpeed(data) * 10 + 0.5) / 10} (+{b.Speed}%)`,
		`Delivery coins: {Theme.fmt(Stats.deliveryCoins(data))} per delivery`,
		`Crystals mined: {Theme.fmt(data.stats.mined or 0)}  ·  Eggs hatched: {data.stats.eggsOpened or 0}`,
	})
end

-- ISLAND (buildings + zones) --------------------------------------------------------------------

builders.Island = function(root, data)
	local s = scroll(root, UDim2.fromScale(1, 1), nil, Theme.list(Enum.FillDirection.Vertical, 8))
	Theme.text({ Size = UDim2.new(1, -12, 0, 28), Text = "Buildings", TextColor3 = C.purple, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, LayoutOrder = 0, Parent = s })
	local order = 0
	for _, id in { "Extractor", "Beacon", "Incubator" } do
		order += 1
		local def = Economy.Buildings[id]
		local level = data.buildings[id] or 0
		local nextL = def.levels[level + 1]
		local row = Theme.panel({ Size = UDim2.new(1, -12, 0, 84), Color = C.panel, Radius = 14, StrokeWidth = 3, LayoutOrder = order, Parent = s })
		Theme.text({ Size = UDim2.fromOffset(380, 28), Position = UDim2.fromOffset(14, 6), Text = `{def.name}  ·  {level == 0 and "not built" or "Lv " .. level}`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, Parent = row })
		local nowText = level > 0 and def.levels[level].text or "Not built yet"
		Theme.text({ Size = UDim2.new(1, -230, 0, 40), Position = UDim2.fromOffset(14, 36), Text = `Now: {nowText}\nNext: {nextL and nextL.text or "MAX"}`, TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, MaxSize = 15, Parent = row })
		local b = Theme.button({ Size = UDim2.fromOffset(190, 50), Position = UDim2.new(1, -200, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = C.green, Text = nextL and (level == 0 and "Build " or "Upgrade ") .. Theme.fmt(nextL.cost) or "MAXED", TextSize = 20, Parent = row }, function()
			State.call("Building", "upgrade", id)
		end)
		Theme.setButton(b, nil, nextL and (data.coins >= nextL.cost and C.green or C.grey) or C.purple, not nextL or data.coins < nextL.cost)
	end
	if (data.buildings.Extractor or 0) > 0 then
		order += 1
		local row = Theme.panel({ Size = UDim2.new(1, -12, 0, 60), Color = Color3.fromRGB(255, 246, 220), Radius = 14, StrokeWidth = 3, LayoutOrder = order, Parent = s })
		Theme.text({ Size = UDim2.fromOffset(380, 40), Position = UDim2.fromOffset(14, 10), Text = `Extractor storage: {Theme.fmt(data.extractorStored)} coins`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 22, Parent = row })
		Theme.button({ Size = UDim2.fromOffset(190, 44), Position = UDim2.new(1, -200, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = C.coin, Text = "Collect", Parent = row }, function()
			State.call("Building", "collect")
		end)
	end
	order += 1
	Theme.text({ Size = UDim2.new(1, -12, 0, 28), Text = "Zones", TextColor3 = C.purple, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, LayoutOrder = order, Parent = s })
	for i, z in Economy.Zones do
		order += 1
		local open = data.zones[z.id]
		local row = Theme.panel({ Size = UDim2.new(1, -12, 0, 64), Color = open and Color3.fromRGB(220, 255, 220) or C.panel, Radius = 14, StrokeWidth = 3, LayoutOrder = order, Parent = s })
		Theme.text({ Size = UDim2.fromOffset(380, 28), Position = UDim2.fromOffset(14, 6), Text = z.name, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, Parent = row })
		Theme.text({ Size = UDim2.fromOffset(380, 22), Position = UDim2.fromOffset(14, 34), Text = open and "Unlocked - use the portal in the hub" or `Requires level {z.level} and {Theme.fmt(z.cost)} coins`, TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 16, Parent = row })
		if not open then
			local prevOpen = i == 1 or data.zones[Economy.Zones[i - 1].id]
			local can = prevOpen and data.level >= z.level and data.coins >= z.cost
			local b = Theme.button({ Size = UDim2.fromOffset(190, 46), Position = UDim2.new(1, -200, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = C.blue, Text = "Unlock", Parent = row }, function()
				if State.call("UnlockZone", z.id) then
					Sound.play("Unlock")
				end
			end)
			Theme.setButton(b, nil, can and C.blue or C.grey, not can)
		end
	end
end

-- ZONE (unlock dialog from a locked portal) -------------------------------------------------------

builders.Zone = function(root, data, args)
	local zoneId = args and args.zone
	local z
	local idx = 0
	for i, def in Economy.Zones do
		if def.id == zoneId then
			z = def
			idx = i
		end
	end
	if not z then
		return
	end
	local prevOpen = idx == 1 or data.zones[Economy.Zones[idx - 1].id]
	-- left: painted zone art in a framed card with a lock badge
	local art = new("ImageLabel", { Size = UDim2.new(0.42, 0, 1, -8), Position = UDim2.fromOffset(0, 4), BackgroundColor3 = Color3.fromRGB(30, 24, 60), Image = Theme.Icons["zone_" .. z.id] or "", ScaleType = Enum.ScaleType.Crop, Parent = root })
	Theme.corner(18).Parent = art
	Theme.stroke(4).Parent = art
	local grad = new("Frame", { Size = UDim2.fromScale(1, 0.32), Position = UDim2.fromScale(0, 0.68), BackgroundColor3 = Color3.fromRGB(16, 10, 36), BorderSizePixel = 0, Parent = art })
	Theme.corner(18).Parent = grad
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) }), Parent = grad })
	Theme.text({ Size = UDim2.new(1, -24, 0.12, 0), Position = UDim2.new(0, 12, 0.84, 0), Text = string.upper(z.name), Stroke = 3, MaxSize = 34, ZIndex = 3, Parent = art })
	local lock = Theme.icon("lock", UDim2.fromOffset(96, 96), art, { Position = UDim2.fromScale(0.5, 0.42), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 3 })
	lock.Visible = not data.zones[z.id]
	task.spawn(function()
		local t0 = os.clock()
		while lock.Parent do
			lock.Rotation = math.sin((os.clock() - t0) * 3) * 6
			task.wait()
		end
	end)
	-- right: requirement cards with icon, label and progress
	local list = new("Frame", { Size = UDim2.new(0.56, 0, 1, -110), Position = UDim2.new(0.44, 0, 0, 4), BackgroundTransparency = 1, Parent = root })
	Theme.list(Enum.FillDirection.Vertical, 10).Parent = list
	Theme.text({ Size = UDim2.new(1, 0, 0, 34), Text = "Requirements", TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 30, LayoutOrder = 0, Parent = list })
	local function req(order: number, icon: string, label: string, have: number, need: number)
		local ok = have >= need
		local card = Theme.panel({ Size = UDim2.new(1, 0, 0, 78), Color = ok and Color3.fromRGB(226, 255, 220) or C.panel, Radius = 16, StrokeWidth = 3, LayoutOrder = order, Parent = list })
		Theme.icon(icon, UDim2.fromOffset(58, 58), card, { Position = UDim2.new(0, 10, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5) })
		Theme.text({ Size = UDim2.new(1, -150, 0, 28), Position = UDim2.fromOffset(78, 8), Text = label, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 24, Parent = card })
		local fill = Theme.bar(card, UDim2.new(1, -150, 0, 18), UDim2.new(0, 78, 0, 46), ok and C.green or Color3.fromRGB(255, 200, 70), ok and Color3.fromRGB(60, 170, 90) or Color3.fromRGB(255, 140, 50))
		fill.Size = UDim2.fromScale(0, 1)
		Theme.tween(fill, 0.7, { Size = UDim2.fromScale(math.clamp(have / need, 0, 1), 1) })
		Theme.text({ Size = UDim2.new(1, -150, 0, 18), Position = UDim2.fromOffset(78, 46), Text = `{Theme.fmt(math.min(have, need))} / {Theme.fmt(need)}`, Stroke = 1.8, MaxSize = 14, ZIndex = 4, Parent = card })
		local check = new("Frame", { Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -14, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = ok and C.green or Color3.fromRGB(200, 196, 214), Parent = card })
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = check })
		Theme.stroke(3).Parent = check
		Theme.text({ Size = UDim2.fromScale(1, 1), Text = ok and "OK" or "...", Stroke = 2, MaxSize = 18, Parent = check })
	end
	req(1, "star", `Reach level {z.level}`, data.level, z.level)
	req(2, "coin", `Pay {Theme.fmt(z.cost)} coins`, data.coins, z.cost)
	if idx > 1 then
		req(3, "island", `Unlock {Economy.Zones[idx - 1].name}`, prevOpen and 1 or 0, 1)
	end
	local can = prevOpen and data.level >= z.level and data.coins >= z.cost and not data.zones[z.id]
	local b = Theme.button({ Size = UDim2.new(0.56, 0, 0, 74), Position = UDim2.new(0.44, 0, 1, -6), AnchorPoint = Vector2.new(0, 1), Color = C.blue, Text = data.zones[z.id] and "UNLOCKED!" or (can and "UNLOCK ZONE" or "LOCKED"), TextSize = 34, Radius = 20, Lip = 7, Parent = root }, function()
		if State.call("UnlockZone", z.id) then
			Sound.play("Unlock")
			Menus.close()
		end
	end)
	Theme.setButton(b, nil, can and C.green or Color3.fromRGB(150, 144, 176), not can)
	if can then
		local sc = b:FindFirstChildOfClass("UIScale") :: UIScale
		task.spawn(function()
			while b.Parent do
				Theme.tween(sc, 0.5, { Scale = 1.05 }, Enum.EasingStyle.Sine)
				task.wait(0.5)
				Theme.tween(sc, 0.5, { Scale = 1 }, Enum.EasingStyle.Sine)
				task.wait(0.5)
			end
		end)
	end
end

-- REBIRTH ---------------------------------------------------------------------------------------

local rebirthConfirm = false
builders.Rebirth = function(root, data)
	local pts = Economy.rebirthPoints(data.runCoins)
	local canRebirth = data.level >= Economy.REBIRTH_LEVEL and pts > 0
	local left = Theme.panel({ Size = UDim2.new(0.5, -6, 1, 0), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	Theme.text({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 8), Text = "Rebirth", TextColor3 = C.purple, MaxSize = 28, Parent = left })
	local info = {
		`Rebirths: {data.rebirths}`,
		`Coins earned this run: {Theme.fmt(data.runCoins)}`,
		`Rebirth now for: {pts} point{pts == 1 and "" or "s"}`,
		`Needs level {Economy.REBIRTH_LEVEL} (you: {data.level})`,
		"",
		"RESETS: coins, crystals, mining/bag/",
		"boot upgrades, zones, buildings, level",
		"KEEPS: creatures, eggs, index, quests,",
		"perks, creature slots, display stands",
	}
	Theme.text({ Size = UDim2.new(1, -20, 1, -110), Position = UDim2.fromOffset(10, 44), Text = table.concat(info, "\n"), TextColor3 = C.ink, Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, MaxSize = 17, Parent = left })
	local btn: TextButton
	btn = Theme.button({ Size = UDim2.new(1, -20, 0, 50), Position = UDim2.new(0, 10, 1, -60), Color = C.purple, Text = rebirthConfirm and "CONFIRM REBIRTH" or "Rebirth", Parent = left }, function()
		if not rebirthConfirm then
			rebirthConfirm = true
			Menus.refresh()
			task.delay(4, function()
				if rebirthConfirm then
					rebirthConfirm = false
					Menus.refresh()
				end
			end)
		else
			rebirthConfirm = false
			if State.call("Rebirth", "rebirth") then
				Sound.play("Rebirth")
				Menus.close()
			end
		end
	end)
	Theme.setButton(btn, nil, rebirthConfirm and C.red or (canRebirth and C.purple or C.grey), not canRebirth)
	local right = Theme.panel({ Size = UDim2.new(0.5, -6, 1, 0), Position = UDim2.new(0.5, 6, 0, 0), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	Theme.text({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 8), Text = `Perks  ·  {data.rebirthPoints} points`, TextColor3 = C.purple, MaxSize = 26, Parent = right })
	local holder = new("Frame", { Size = UDim2.new(1, -20, 1, -50), Position = UDim2.fromOffset(10, 44), BackgroundTransparency = 1, Parent = right })
	Theme.list(Enum.FillDirection.Vertical, 6).Parent = holder
	for i, p in Economy.RebirthPerks do
		local rank = data.perks[p.id] or 0
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = C.panel, LayoutOrder = i, Parent = holder })
		Theme.corner(10).Parent = row
		Theme.stroke(2).Parent = row
		Theme.text({ Size = UDim2.new(1, -120, 0, 24), Position = UDim2.fromOffset(8, 4), Text = `{p.name} {rank}/{p.max}`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 20, Parent = row })
		Theme.text({ Size = UDim2.new(1, -120, 0, 28), Position = UDim2.fromOffset(8, 30), Text = p.text, TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, MaxSize = 14, Parent = row })
		local b = Theme.button({ Size = UDim2.fromOffset(104, 44), Position = UDim2.new(1, -110, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = C.purple, Text = rank >= p.max and "MAX" or `{p.cost} pt`, TextSize = 18, Parent = row }, function()
			State.call("Rebirth", "perk", p.id)
		end)
		Theme.setButton(b, nil, nil, rank >= p.max or data.rebirthPoints < p.cost)
	end
end

-- RIFT FORGE --------------------------------------------------------------------------------------

builders.Forge = function(root, data, args)
	if args and args.tab then
		ui.forgeTab = args.tab
		args.tab = nil
	end
	local Dive = require(game:GetService("ReplicatedStorage").Shared.Config.Dive) :: any
	local left = Theme.panel({ Size = UDim2.new(0.36, -6, 1, 0), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	Theme.text({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 8), Text = "Rift Shards", TextColor3 = Color3.fromRGB(150, 80, 220), MaxSize = 28, Parent = left })
	Theme.icon("gem", UDim2.fromOffset(84, 84), left, { Position = UDim2.new(0.5, -42, 0, 44) })
	Theme.text({ Size = UDim2.new(1, -20, 0, 50), Position = UDim2.fromOffset(10, 130), Text = Theme.fmt(data.shards or 0), TextColor3 = Color3.fromRGB(170, 90, 240), Stroke = 2, MaxSize = 46, Parent = left })
	local info = {
		"Shards drop only in Rift Dives:",
		`• Bosses (every 5th floor)`,
		`• Treasure Vault chests`,
		`• Extracting from deep floors`,
		"",
		"Shards are part of your haul -",
		"extract or lose them!",
	}
	Theme.text({ Size = UDim2.new(1, -20, 1, -200), Position = UDim2.fromOffset(10, 190), Text = table.concat(info, "\n"), TextColor3 = C.ink, Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, MaxSize = 16, Parent = left })
	local right = Theme.panel({ Size = UDim2.new(0.64, -6, 1, -48), Position = UDim2.new(0.36, 6, 0, 48), Color = C.panel2, Radius = 14, StrokeWidth = 3, Parent = root })
	local tabBar = tabs(root, { "Upgrades", "Depth" }, ui.forgeTab, function(n)
		ui.forgeTab = n
		Menus.refresh()
	end)
	tabBar.Position = UDim2.new(0.36, 6, 0, 0)
	tabBar.Size = UDim2.new(0.64, -6, 0, 42)
	if ui.forgeTab == "Depth" then
		-- one-time rewards for extracting from new depths
		local list = scroll(right, UDim2.new(1, -12, 1, -12), UDim2.fromOffset(6, 6), Theme.list(Enum.FillDirection.Vertical, 6))
		for i, t in Dive.DEPTH_REWARDS do
			local paid = i <= (data.depthPaid or 0)
			local row = new("Frame", { Size = UDim2.new(1, -12, 0, 44), BackgroundColor3 = if paid then Color3.fromRGB(214, 244, 210) else C.panel, LayoutOrder = i, Parent = list })
			Theme.corner(10).Parent = row
			Theme.stroke(2, if t.creature then Color3.fromRGB(80, 200, 240) else C.stroke).Parent = row
			Theme.text({ Size = UDim2.fromOffset(110, 30), Position = UDim2.fromOffset(10, 7), Text = `Floor {t.floor}`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 22, Parent = row })
			Theme.text({ Size = UDim2.new(1, -230, 0, 30), Position = UDim2.fromOffset(120, 7), Text = Dive.depthRewardText(t), TextColor3 = if t.creature then Color3.fromRGB(20, 140, 190) else Color3.fromRGB(120, 70, 190), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 18, Parent = row })
			Theme.text({ Size = UDim2.fromOffset(96, 30), Position = UDim2.new(1, -104, 0, 7), Text = if paid then "CLAIMED" else "LOCKED", TextColor3 = if paid then Color3.fromRGB(50, 140, 60) else C.grey, MaxSize = 18, Parent = row })
		end
		return
	end
	local holder = new("Frame", { Size = UDim2.new(1, -20, 1, -20), Position = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, Parent = right })
	Theme.list(Enum.FillDirection.Vertical, 6).Parent = holder
	for i, u in Dive.UPGRADES do
		local lvl = Dive.level(data, u.id)
		local maxed = lvl >= #u.costs
		local cost = u.costs[lvl + 1]
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 70), BackgroundColor3 = C.panel, LayoutOrder = i, Parent = holder })
		Theme.corner(10).Parent = row
		Theme.stroke(2).Parent = row
		Theme.text({ Size = UDim2.new(1, -150, 0, 26), Position = UDim2.fromOffset(10, 5), Text = `{u.name}  {lvl}/{#u.costs}`, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 21, Parent = row })
		Theme.text({ Size = UDim2.new(1, -150, 0, 30), Position = UDim2.fromOffset(10, 34), Text = u.text, TextColor3 = Color3.fromRGB(120, 70, 190), Font = Theme.FONT_BODY, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, MaxSize = 15, Parent = row })
		-- level pips
		for k = 1, #u.costs do
			local pip = new("Frame", { Size = UDim2.fromOffset(10, 10), Position = UDim2.new(1, -150 - (#u.costs - k + 1) * 13, 0, 12), BackgroundColor3 = k <= lvl and Color3.fromRGB(190, 110, 255) or Color3.fromRGB(210, 200, 225), Parent = row })
			new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pip })
		end
		local b = Theme.button({ Size = UDim2.fromOffset(130, 50), Position = UDim2.new(1, -138, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = Color3.fromRGB(160, 90, 230), Text = maxed and "MAX" or `{cost} shards`, TextSize = 18, Parent = row }, function()
			State.call("DiveForge", "buy", u.id)
		end)
		Theme.setButton(b, nil, nil, maxed or (data.shards or 0) < (cost or math.huge))
	end
end

-- EXPEDITIONS -----------------------------------------------------------------------------------

local function clock(s: number): string
	s = math.max(0, math.ceil(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

builders.Expedition = function(root, data, args)
	local XP = Economy.Expedition
	local here = args and args.shaft
	-- the team a new expedition would take: strongest idle (not equipped, not away) creatures
	local away = {}
	for _, ex in data.expeditions do
		for _, u in ex.pets do
			away[u] = true
		end
	end
	local idle = {}
	for uid, pet in data.pets do
		if not table.find(data.equipped, uid) and not away[uid] then
			table.insert(idle, { uid = uid, id = pet.id, golden = pet.golden, power = Stats.petPower(pet) })
		end
	end
	table.sort(idle, function(a, b)
		return a.power > b.power
	end)
	local team, teamPower = {}, 0
	for i = 1, math.min(XP.MAX_PETS, #idle) do
		table.insert(team, idle[i])
		teamPower += idle[i].power
	end
	local zone = Stats.bestZone(data)
	local live: { () -> () } = {}

	Theme.text({ Size = UDim2.new(1, 0, 0, 24), Text = "Idle creatures dig for coins and eggs - even while you're offline!", TextColor3 = C.ink, Font = Theme.FONT_BODY, MaxSize = 18, Parent = root })
	local row = new("Frame", { Size = UDim2.new(1, 0, 1, -32), Position = UDim2.fromOffset(0, 32), BackgroundTransparency = 1, Parent = root })
	Theme.list(Enum.FillDirection.Horizontal, 12).Parent = row
	for i, shaft in XP.SHAFTS do
		local e = data.expeditions[tostring(i)]
		local locked = data.level < shaft.level
		local isHere = here == i
		local card = Theme.panel({ Size = UDim2.new(1 / 3, -8, 1, 0), Color = isHere and Color3.fromRGB(226, 250, 240) or C.panel, Radius = 16, StrokeWidth = isHere and 4 or 3, LayoutOrder = i, Parent = row })
		Theme.text({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 8), Text = shaft.name, TextColor3 = C.ink, MaxSize = 24, Parent = card })
		Theme.text({ Size = UDim2.new(1, -16, 0, 20), Position = UDim2.fromOffset(8, 38), Text = isHere and "YOU ARE HERE" or `Level {shaft.level}+`, TextColor3 = isHere and Color3.fromRGB(40, 150, 110) or C.grey, MaxSize = 16, Parent = card })
		local icons = new("Frame", { Size = UDim2.new(1, -16, 0, 74), Position = UDim2.fromOffset(8, 64), BackgroundTransparency = 1, Parent = card })
		Theme.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center).Parent = icons
		local function petIcons(list: { any })
			for k, p in list do
				local slot = new("Frame", { Size = UDim2.fromOffset(70, 70), BackgroundColor3 = p.golden and Color3.fromRGB(255, 226, 130) or C.panel2, LayoutOrder = k, Parent = icons })
				Theme.corner(12).Parent = slot
				Theme.stroke(2, Creatures.RARITY_COLOR[Creatures.ById[p.id].rarity]).Parent = slot
				Theme.creatureIcon(p.id, UDim2.new(1, -6, 1, -6), slot).Position = UDim2.fromOffset(3, 3)
			end
		end
		local bodyY = 146
		if locked then
			Theme.icon("lock", UDim2.fromOffset(64, 64), icons)
			Theme.text({ Size = UDim2.new(1, -16, 0, 60), Position = UDim2.fromOffset(8, bodyY), Text = `Reach level {shaft.level} to open this shaft`, TextColor3 = C.grey, Font = Theme.FONT_BODY, TextWrapped = true, MaxSize = 18, Parent = card })
		elseif e then
			local list = {}
			for _, uid in e.pets do
				local pet = data.pets[uid]
				if pet then
					table.insert(list, { id = pet.id, golden = pet.golden })
				end
			end
			petIcons(list)
			local power = 0
			for _, uid in e.pets do
				local pet = data.pets[uid]
				if pet then
					power += Stats.petPower(pet)
				end
			end
			local lootText = `Loot: ~{Theme.fmt(Economy.expeditionCoins(power, e.dur, zone))} coins\n{math.floor(XP.EGG_CHANCE[e.dur] * 100 + 0.5)}% egg chance`
			Theme.text({ Size = UDim2.new(1, -16, 0, 52), Position = UDim2.fromOffset(8, bodyY + 70), Text = lootText, TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, MaxSize = 18, Parent = card })
			local total = XP.DURATIONS[e.dur]
			local status = Theme.text({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, bodyY), Text = "", TextColor3 = C.ink, MaxSize = 26, Parent = card })
			local bar = new("Frame", { Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, bodyY + 38), BackgroundColor3 = Color3.fromRGB(60, 50, 80), Parent = card })
			Theme.corner(9).Parent = bar
			Theme.stroke(2).Parent = bar
			local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(80, 220, 170), Parent = bar })
			Theme.corner(9).Parent = fill
			local claim = Theme.button({ Size = UDim2.new(1, -20, 0, 50), Position = UDim2.new(0, 10, 1, -60), Color = C.green, Text = "Claim Loot!", Parent = card }, function()
				if State.call("Expedition", "claim", i) then
					Sound.play("Deliver")
				end
			end)
			local wasReady: boolean? = nil
			table.insert(live, function()
				local left = e.endsAt - workspace:GetServerTimeNow()
				local ready = left <= 0
				fill.Size = UDim2.fromScale(math.clamp(1 - left / total, 0, 1), 1)
				status.Text = ready and "Back with loot!" or `Digging... {clock(left)}`
				if ready ~= wasReady then
					wasReady = ready
					local label = not ready and "Digging..." or (isHere and "Claim Loot!" or "Ready - go claim!")
					Theme.setButton(claim, label, ready and isHere and C.green or C.grey, not ready or not isHere)
				end
			end)
			if not isHere then
				Theme.text({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.new(0, 8, 1, -104), Text = "Walk to this shaft to claim", TextColor3 = C.grey, Font = Theme.FONT_BODY, TextWrapped = true, MaxSize = 15, Parent = card })
			end
		else
			petIcons(team)
			if #team == 0 then
				Theme.text({ Size = UDim2.fromScale(1, 1), Text = "No idle creatures", TextColor3 = C.grey, MaxSize = 18, Parent = icons })
			end
			Theme.text({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, bodyY - 6), Text = #team > 0 and `Team power {Theme.fmt(teamPower)}` or "Unequip or hatch creatures", TextColor3 = Color3.fromRGB(70, 120, 200), Font = Theme.FONT_BODY, MaxSize = 16, Parent = card })
			for d, secs in XP.DURATIONS do
				local coins = Economy.expeditionCoins(teamPower, d, zone)
				local egg = math.floor(XP.EGG_CHANCE[d] * 100 + 0.5)
				local b = Theme.button({ Size = UDim2.new(1, -20, 0, 62), Position = UDim2.new(0, 10, 0, bodyY + 22 + (d - 1) * 70), Color = ({ C.blue, C.purple, C.orange })[d], Text = `{secs // 60} min  ·  ~{Theme.fmt(coins)}\n{egg}% egg chance`, TextSize = 17, Parent = card }, function()
					if State.call("Expedition", "start", i, d) then
						Sound.play("Unlock")
					end
				end)
				Theme.setButton(b, nil, nil, not isHere or #team == 0)
			end
			if not isHere then
				Theme.text({ Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 8, 1, -24), Text = "Walk to this shaft to send", TextColor3 = C.grey, Font = Theme.FONT_BODY, MaxSize = 14, Parent = card })
			end
		end
	end
	-- live timers and progress bars
	if #live > 0 then
		task.spawn(function()
			while row.Parent do
				for _, f in live do
					f()
				end
				task.wait(0.25)
			end
		end)
	end
end

-- DAILY REWARDS ---------------------------------------------------------------------------------

builders.Daily = function(root, data)
	local now = workspace:GetServerTimeNow()
	local can, today, untilNext = Stats.daily(data, now)
	local zone = Stats.bestZone(data)
	Theme.text({ Size = UDim2.new(1, 0, 0, 26), Text = "Come back every day - miss one and the streak starts over!", TextColor3 = C.ink, Font = Theme.FONT_BODY, MaxSize = 19, Parent = root })
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 300), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, Parent = root })
	Theme.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center).Parent = row
	for day, r in Economy.Daily do
		local claimed = can and day < today or (not can and day <= today)
		local isToday = can and day == today
		local special = r.pet ~= nil
		local w = special and 150 or 100
		local bg = claimed and Color3.fromRGB(214, 226, 214) or (special and Color3.fromRGB(255, 226, 246) or C.panel)
		local card = Theme.panel({ Size = UDim2.fromOffset(w, 290), Color = bg, Radius = 16, StrokeWidth = isToday and 5 or 3, LayoutOrder = day, Parent = row })
		if isToday then
			-- today glows gold (recolor the panel's own stroke; a second UIStroke would be ignored)
			local st = card:FindFirstChildOfClass("UIStroke")
			if st then
				st.Color = C.coin
			end
			-- same height as the others (a taller card broke the row); it breathes instead
			local scale = new("UIScale", { Parent = card })
			task.spawn(function()
				while card.Parent do
					scale.Scale = 1.03 + math.sin(os.clock() * 4) * 0.025
					task.wait()
				end
			end)
		end
		Theme.text({ Size = UDim2.new(1, -10, 0, 26), Position = UDim2.fromOffset(5, 6), Text = `DAY {day}`, TextColor3 = special and Color3.fromRGB(220, 60, 150) or C.ink, MaxSize = 22, Parent = card })
		local art = new("Frame", { Size = UDim2.new(1, -10, 0, special and 140 or 90), Position = UDim2.fromOffset(5, 36), BackgroundTransparency = 1, Parent = card })
		local label: string
		if r.pet then
			local def = Creatures.ById[r.pet]
			local glow = new("Frame", { Size = UDim2.fromOffset(120, 120), Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Creatures.RARITY_COLOR[def.rarity], BackgroundTransparency = 0.55, Parent = art })
			new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = glow })
			local icon = Theme.creatureIcon(r.pet, UDim2.fromScale(1, 1), art)
			task.spawn(function()
				while icon.Parent do
					icon.Rotation = math.sin(os.clock() * 2) * 5
					glow.Rotation += 1
					task.wait()
				end
			end)
			rarityTag(card, def.rarity, UDim2.new(0.5, -48, 0, 178))
			label = `{def.name}\n+{def.bonuses.Mining}% Mining`
		elseif r.egg then
			Theme.icon("egg", UDim2.fromScale(1, 1), art)
			local egg = r.egg == "zone" and Economy.DAILY_ZONE_EGG[zone] or r.egg
			label = `{r.eggs or 1}x {egg} Egg` .. (r.coins and `\n+{Theme.fmt(Economy.dailyCoins(day, zone))}` or "")
		else
			Theme.icon("coin", UDim2.fromScale(1, 1), art)
			label = `{Theme.fmt(Economy.dailyCoins(day, zone))}\ncoins`
		end
		Theme.text({ Size = UDim2.new(1, -10, 0, 48), Position = UDim2.new(0, 5, 0, special and 204 or 132), Text = label, TextColor3 = C.ink, Font = Theme.FONT_BODY, TextWrapped = true, MaxSize = 17, Parent = card })
		if claimed then
			Theme.text({ Size = UDim2.new(1, -10, 0, 30), Position = UDim2.new(0, 5, 1, -40), Text = "CLAIMED", TextColor3 = Color3.fromRGB(60, 150, 80), Stroke = 0, MaxSize = 20, Parent = card })
		elseif isToday then
			Theme.text({ Size = UDim2.new(1, -10, 0, 30), Position = UDim2.new(0, 5, 1, -40), Text = "TODAY!", TextColor3 = Color3.fromRGB(235, 150, 20), MaxSize = 22, Parent = card })
		else
			-- normal cards have room at the bottom; the wide pet card keeps it in the corner
			local pos = special and UDim2.new(1, -4, 0, 4) or UDim2.new(0.5, 0, 1, -12)
			local anchor = special and Vector2.new(1, 0) or Vector2.new(0.5, 1)
			Theme.icon("lock", UDim2.fromOffset(30, 30), card, { Position = pos, AnchorPoint = anchor, ZIndex = 3 })
		end
	end
	local btn = Theme.button({ Size = UDim2.fromOffset(320, 60), Position = UDim2.new(0.5, 0, 1, -8), AnchorPoint = Vector2.new(0.5, 1), Color = C.green, Text = can and `Claim Day {today}!` or `Next reward in {math.floor(untilNext / 3600)}h {math.floor(untilNext % 3600 / 60)}m`, TextSize = 26, Parent = root }, function()
		if State.call("Daily", "claim") then
			Menus.close()
		end
	end)
	Theme.setButton(btn, nil, can and C.green or C.grey, not can)
end

-- SETTINGS --------------------------------------------------------------------------------------

builders.Settings = function(root, data)
	local holder = new("Frame", { Size = UDim2.new(1, -40, 1, -20), Position = UDim2.fromOffset(20, 10), BackgroundTransparency = 1, Parent = root })
	Theme.list(Enum.FillDirection.Vertical, 12).Parent = holder
	local function toggle(order: number, label: string, key: string)
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = C.panel2, LayoutOrder = order, Parent = holder })
		Theme.corner(12).Parent = row
		Theme.stroke(3).Parent = row
		Theme.text({ Size = UDim2.new(1, -200, 1, -10), Position = UDim2.fromOffset(16, 5), Text = label, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 26, Parent = row })
		local on = data.settings[key] ~= false
		Theme.button({ Size = UDim2.fromOffset(150, 44), Position = UDim2.new(1, -160, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = on and C.green or C.red, Text = on and "ON" or "OFF", Parent = row }, function()
			local s = table.clone(data.settings)
			s[key] = not on
			require(ReplicatedStorage.Shared.Remotes).get("Settings"):FireServer(s)
		end)
	end
	toggle(1, "Sound effects", "sfx")
	toggle(2, "Music", "music")
	Theme.text({ Size = UDim2.new(1, 0, 0, 80), Text = "Tip: Click or tap crystals to mine. Hold to keep swinging, or turn on AUTO MINE.\nWalk into Sell Portals to sell. Grab Rift Cargo from the hub ring and run it home!", TextColor3 = C.ink, Font = Theme.FONT_BODY, TextWrapped = true, MaxSize = 17, LayoutOrder = 3, Parent = holder })
end

-- Framework ---------------------------------------------------------------------------------------

function Menus.refresh()
	if not current or not State.data then
		return
	end
	clear(body)
	builders[current](body, State.data, currentArgs)
end

local backdrop: Frame
local blur: BlurEffect
local ribbon: Frame

local function setRibbonColor(c: Color3)
	ribbon.BackgroundColor3 = c
	local g = ribbon:FindFirstChildOfClass("UIGradient") :: UIGradient
	g.Color = ColorSequence.new(Theme.lighter(c, 0.2), Theme.darker(c, 0.1))
	for _, tail in ribbon.Parent:GetChildren() do
		if tail.Name == "Tail" then
			(tail :: Frame).BackgroundColor3 = Theme.darker(c, 0.35)
		end
	end
end

function Menus.open(name: string, args: any?)
	if current == name and not args then
		Menus.close()
		return
	end
	local wasOpen = current ~= nil
	current = name
	currentArgs = args
	rebirthConfirm = false
	titleLabel.Text = string.upper(TITLES[name] or name)
	setRibbonColor(COLORS[name] or C.purple)
	modal.Visible = true
	backdrop.Visible = true
	Theme.tween(backdrop, 0.25, { BackgroundTransparency = 0.45 })
	Theme.tween(blur, 0.3, { Size = 14 })
	local scale = modal:FindFirstChildOfClass("UIScale") :: UIScale
	if not wasOpen then
		scale.Scale = 0.6
		modal.Position = UDim2.new(0.5, 0, 0.5, 60)
		modal.Rotation = -3
	end
	Theme.tween(scale, 0.38, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.tween(modal, 0.38, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 0 }, Enum.EasingStyle.Back)
	ribbon.Parent.Rotation = -4
	Theme.tween(ribbon.Parent, 0.6, { Rotation = 0 }, Enum.EasingStyle.Elastic)
	Sound.play("Click")
	Menus.refresh()
end

function Menus.close()
	if not current then
		return
	end
	current = nil
	currentArgs = nil
	local scale = modal:FindFirstChildOfClass("UIScale") :: UIScale
	Theme.tween(scale, 0.18, { Scale = 0.75 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	Theme.tween(modal, 0.18, { Position = UDim2.new(0.5, 0, 0.5, 40) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Theme.tween(backdrop, 0.2, { BackgroundTransparency = 1 })
	Theme.tween(blur, 0.25, { Size = 0 })
	task.delay(0.19, function()
		if not current then
			modal.Visible = false
			backdrop.Visible = false
			clear(body)
		end
	end)
end

function Menus.isOpen(): string?
	return current
end

function Menus.build(parentGui: any)
	gui = parentGui
	blur = Instance.new("BlurEffect")
	blur.Name = "MenuBlur"
	blur.Size = 0
	blur.Parent = workspace.CurrentCamera
	backdrop = new("TextButton", { Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 10, 36), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 9, Parent = gui })
	backdrop.Activated:Connect(Menus.close)
	-- parchment window
	modal = Theme.panel({ Name = "Modal", Size = UDim2.fromOffset(880, 560), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Color = Color3.fromRGB(252, 240, 212), Radius = 26, StrokeWidth = 5, Parent = gui })
	modal.Visible = false
	modal.ZIndex = 10
	new("UIScale", { Parent = modal })
	local rim = new("Frame", { Name = "Rim", Size = UDim2.new(1, -18, 1, -18), Position = UDim2.fromOffset(9, 9), BackgroundTransparency = 1, Parent = modal })
	Theme.corner(20).Parent = rim
	Theme.stroke(3, Color3.fromRGB(214, 176, 122), 0).Parent = rim
	-- ribbon header with folded tails
	local header = new("Frame", { Name = "Header", Size = UDim2.fromOffset(420, 70), Position = UDim2.new(0.5, 0, 0, -26), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, ZIndex = 12, Parent = modal })
	for side = -1, 1, 2 do
		local tail = new("Frame", { Name = "Tail", Size = UDim2.fromOffset(60, 52), Position = UDim2.new(0.5, side * 214, 0, 22), AnchorPoint = Vector2.new(0.5, 0), Rotation = side * 8, BackgroundColor3 = C.red, ZIndex = 11, Parent = header })
		Theme.corner(10).Parent = tail
		Theme.stroke(4).Parent = tail
	end
	ribbon = new("Frame", { Name = "Ribbon", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.red, ZIndex = 12, Parent = header })
	Theme.corner(16).Parent = ribbon
	Theme.stroke(4).Parent = ribbon
	Theme.gradient(C.red, C.red, 90).Parent = ribbon
	Theme.shine(ribbon, 16).ZIndex = 13
	titleLabel = Theme.text({ Size = UDim2.new(1, -40, 1, -14), Position = UDim2.fromOffset(20, 7), Text = "", Stroke = 3.5, MaxSize = 40, ZIndex = 14, Parent = ribbon })
	-- round close button (painted art)
	local close = new("ImageButton", { Name = "Close", Size = UDim2.fromOffset(70, 70), Position = UDim2.new(1, 18, 0, -22), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Image = Theme.Icons.close, ZIndex = 15, Parent = modal })
	local cs = new("UIScale", { Parent = close })
	close.MouseEnter:Connect(function()
		Theme.tween(cs, 0.2, { Scale = 1.12 }, Enum.EasingStyle.Back)
		Theme.tween(close, 0.3, { Rotation = 90 }, Enum.EasingStyle.Back)
	end)
	close.MouseLeave:Connect(function()
		Theme.tween(cs, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		Theme.tween(close, 0.3, { Rotation = 0 }, Enum.EasingStyle.Back)
	end)
	close.Activated:Connect(Menus.close)
	body = new("Frame", { Name = "Body", Size = UDim2.new(1, -40, 1, -86), Position = UDim2.fromOffset(20, 64), BackgroundTransparency = 1, Parent = modal })
	-- debounced: mining can change data many times per second while a menu is open
	local pending = false
	State.onChanged(function()
		if current and not pending then
			pending = true
			task.delay(0.3, function()
				pending = false
				Menus.refresh()
			end)
		end
	end)
	-- close menus on respawn so nothing stays open in a stale state
	player.CharacterAdded:Connect(function()
		Menus.close()
	end)
end

return Menus
