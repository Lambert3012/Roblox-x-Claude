--!strict
-- Hatch reveal. The server already decided the result; this only stages it:
-- egg appears -> wobbles faster -> flash -> creature spins in with name, rarity and NEW tag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local CreatureVisual = require(ReplicatedStorage.Shared.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Hud = require(script.Parent.Parent.UI.Hud)
local Sound = require(script.Parent.Sound)

local new = Theme.new
local C = Theme.C

local Hatch = {}

local queue: { any } = {}
local busy = false
local overlay: Frame

local function eggModel(eggId: string): Model
	local egg = Creatures.Eggs[eggId]
	-- smooth Blender egg (copied to ReplicatedStorage by LoadKits), painted in this egg's colors
	local mesh = ReplicatedStorage:FindFirstChild("EggMesh")
	if mesh then
		local em = mesh:Clone() :: Model
		for _, d in em:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				if d:GetAttribute("Tag") == "Accent" then
					d.Color = egg.color
					d.Material = Enum.Material.SmoothPlastic
				elseif d:GetAttribute("Tag") == "Crystal" then
					d.Color = egg.accent
				end
			end
		end
		return em
	end
	local m = Instance.new("Model")
	local e = new("Part", { Name = "Shell", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2.5, 2), Color = egg.color, Anchored = true, Parent = m })
	m.PrimaryPart = e
	for i = -1, 1 do
		new("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 2.03 - math.abs(i) * 0.45, 2.03 - math.abs(i) * 0.45), CFrame = CFrame.new(0, i * 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = egg.accent, Material = Enum.Material.Neon, Anchored = true, Parent = m })
	end
	return m
end

local function waitTap(timeout: number)
	local done = false
	local conn = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Space then
			done = true
		end
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < timeout do
		task.wait()
	end
	conn:Disconnect()
end

local function play(p: any)
	local quick = p.quick == true
	local speed = quick and 2 or 1
	local results = p.results
	local n = #results
	overlay.Visible = true
	overlay.BackgroundTransparency = 1
	Theme.tween(overlay, 0.25, { BackgroundTransparency = 0.35 })
	local slots = {}
	local width = n == 1 and 340 or 260
	for i, r in results do
		local x = (i - (n + 1) / 2) * (width + 20)
		local holder = new("Frame", { Size = UDim2.fromOffset(width, width + 110), Position = UDim2.new(0.5, x, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = overlay })
		local glow = new("Frame", { Size = UDim2.fromScale(0.9, 0.9 * width / (width + 110)), Position = UDim2.fromScale(0.5, 0.36), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Parent = holder })
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = glow })
		local vf = Theme.viewport(eggModel(p.egg), UDim2.fromOffset(width, width), holder, 180, 1.5)
		vf.Position = UDim2.fromOffset(0, 0)
		table.insert(slots, { holder = holder, vf = vf, glow = glow, r = r })
	end
	Sound.play("EggOpen")
	-- wobble, faster and faster
	local t0 = os.clock()
	local dur = 1.6 / speed
	while os.clock() - t0 < dur do
		local t = (os.clock() - t0) / dur
		for _, s in slots do
			s.vf.Rotation = math.sin(os.clock() * (10 + t * 30)) * (6 + t * 14)
			s.vf.Size = UDim2.fromOffset(width * (1 + t * 0.12), width * (1 + t * 0.12))
			s.vf.Position = UDim2.fromOffset(-width * t * 0.06, -width * t * 0.06)
		end
		RunService.RenderStepped:Wait()
	end
	-- flash + reveal
	for _, s in slots do
		local def = Creatures.ById[s.r.id]
		local col = Creatures.RARITY_COLOR[def.rarity]
		s.glow.BackgroundColor3 = col
		s.glow.BackgroundTransparency = 0
		Theme.tween(s.glow, 0.6 / speed, { BackgroundTransparency = 0.55 })
		s.vf:Destroy()
		-- painted portrait pops in with a spin, rays rotate behind it
		local rays = new("ImageLabel", { Size = UDim2.fromOffset(width * 1.4, width * 1.4), Position = UDim2.fromOffset(width * 0.5, width * 0.45), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = "rbxasset://textures/particles/sparkles_main.dds", ImageColor3 = col, ImageTransparency = 0.25, Parent = s.holder })
		task.spawn(function()
			while rays.Parent do
				rays.Rotation += 0.6
				RunService.RenderStepped:Wait()
			end
		end)
		local portrait = Theme.creatureIcon(s.r.id, UDim2.fromOffset(width, width), s.holder)
		portrait.ZIndex = 3
		local scale = new("UIScale", { Scale = 0.1, Parent = portrait })
		portrait.Rotation = -25
		Theme.tween(scale, 0.5 / speed, { Scale = 1 }, Enum.EasingStyle.Back)
		Theme.tween(portrait, 0.6 / speed, { Rotation = 0 }, Enum.EasingStyle.Back)
		task.spawn(function()
			local t0 = os.clock()
			while portrait.Parent do
				portrait.Position = UDim2.fromOffset(0, math.sin((os.clock() - t0) * 2.4) * 6)
				RunService.RenderStepped:Wait()
			end
		end)
		Theme.text({ Size = UDim2.new(1, 0, 0, 44), Position = UDim2.new(0, 0, 0, width - 6), Text = def.name, Stroke = 3, MaxSize = 40, Parent = s.holder })
		local tag = new("Frame", { Size = UDim2.fromOffset(150, 30), Position = UDim2.new(0.5, -75, 0, width + 40), BackgroundColor3 = col, Parent = s.holder })
		Theme.corner(10).Parent = tag
		Theme.stroke(3).Parent = tag
		Theme.text({ Size = UDim2.new(1, -8, 1, -4), Position = UDim2.fromOffset(4, 2), Text = string.upper(def.rarity), Stroke = 2, MaxSize = 22, Parent = tag })
		local bonus = {}
		for _, k in Creatures.BONUS_TYPES do
			if def.bonuses[k] then
				table.insert(bonus, `+{def.bonuses[k]}% {Creatures.BONUS_LABEL[k]}`)
			end
		end
		Theme.text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0, width + 76), Text = table.concat(bonus, "  "), TextColor3 = Color3.fromRGB(180, 255, 180), Font = Theme.FONT_BODY, Stroke = 2, MaxSize = 20, Parent = s.holder })
		if s.r.new then
			local nt = Theme.text({ Size = UDim2.fromOffset(120, 44), Position = UDim2.new(1, -40, 0, 10), AnchorPoint = Vector2.new(0.5, 0), Text = "NEW!", TextColor3 = C.coin, Rotation = 14, Stroke = 3, MaxSize = 40, Parent = s.holder })
			local ns = new("UIScale", { Scale = 0, Parent = nt })
			task.delay(0.3 / speed, function()
				Theme.tween(ns, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
		end
	end
	Sound.play("Reveal")
	local best = 1
	for _, s in slots do
		best = math.max(best, Creatures.RARITY_RANK[Creatures.ById[s.r.id].rarity])
	end
	if best >= 4 then
		Hud.toast("WOW! A rare creature!", "gold")
	end
	local hint = Theme.text({ Size = UDim2.fromOffset(400, 30), Position = UDim2.new(0.5, 0, 1, -40), AnchorPoint = Vector2.new(0.5, 1), Text = "Tap to continue", Stroke = 2, MaxSize = 24, Parent = overlay })
	task.wait(0.6 / speed)
	waitTap(quick and 2.5 or 5)
	hint:Destroy()
	Theme.tween(overlay, 0.2, { BackgroundTransparency = 1 })
	for _, s in slots do
		s.holder:Destroy()
	end
	overlay.Visible = false
end

local function pump()
	if busy then
		return
	end
	busy = true
	Hud.pauseBanners(true)
	while #queue > 0 do
		local ok, err = pcall(play, table.remove(queue, 1))
		if not ok then
			warn("[Hatch] " .. tostring(err))
			overlay.Visible = false
		end
	end
	busy = false
	Hud.pauseBanners(false)
end

function Hatch.start()
	overlay = new("Frame", { Name = "HatchOverlay", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(20, 10, 40), BackgroundTransparency = 1, Visible = false, ZIndex = 30, Parent = Hud.overlay })
	local State = require(script.Parent.State)
	State.onFx("Hatch", function(p)
		table.insert(queue, p)
		task.spawn(pump)
	end)
	local _ = Players
end

return Hatch
