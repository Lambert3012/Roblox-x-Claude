--!strict
-- Mine shafts show your own expedition in the world: a floating card above each entrance with the
-- digging team and a timer, dust and pickaxe clinks from the tunnel while they dig, and a golden
-- glow + bouncing "LOOT READY!" card once they are back. Everything here is local to this client.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local SoundIds = require(ReplicatedStorage.Shared.Config.SoundIds)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Parent.UI.Theme)

local new = Theme.new
local player = Players.LocalPlayer

local Shafts = {}

local GOLD = Color3.fromRGB(255, 205, 70)
local TEAL = Color3.fromRGB(90, 220, 180)

type Shaft = {
	index: number,
	part: BasePart,
	bb: BillboardGui,
	card: Frame,
	title: TextLabel,
	sub: TextLabel,
	icons: Frame,
	dust: ParticleEmitter,
	sparkle: ParticleEmitter,
	light: PointLight,
	clink: Sound,
	team: string,
	ready: boolean,
	nextClink: number,
}

local shafts: { Shaft } = {}

local function clock(s: number): string
	s = math.max(0, math.ceil(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function build(part: BasePart, index: number): Shaft
	-- tunnel mouth is behind the marker (+Z); effects come out of it towards the player (-Z)
	local mouth = new("Attachment", { Name = "ShaftFx", Position = Vector3.new(0, 0, 3.4), Parent = part })
	local dust = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(196, 164, 120), Color3.fromRGB(150, 120, 90)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) }),
		Lifetime = NumberRange.new(1.6, 2.6),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(25, 15),
		EmissionDirection = Enum.NormalId.Front,
		Rate = 7,
		RotSpeed = NumberRange.new(-30, 30),
		Rotation = NumberRange.new(0, 360),
		Acceleration = Vector3.new(0, 1.2, 0),
		LightInfluence = 0.8,
		Enabled = false,
		Parent = mouth,
	})
	local sparkle = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 160), GOLD),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.9), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(3, 6),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Front,
		Rate = 16,
		Enabled = false,
		Parent = mouth,
	})
	local light = new("PointLight", { Color = GOLD, Range = 16, Brightness = 0, Shadows = false, Parent = mouth })
	local hit = SoundIds.sfx.Hit
	local clink = new("Sound", { SoundId = hit.id, Volume = (hit.volume or 0.5) * 0.55, RollOffMinDistance = 8, RollOffMaxDistance = 70, Parent = mouth })

	-- floating card above the sign
	local bb = new("BillboardGui", { Name = "ShaftCard", Size = UDim2.fromOffset(230, 104), StudsOffsetWorldSpace = Vector3.new(0, 16.5, 2.5), MaxDistance = 140, LightInfluence = 0, ResetOnSpawn = false, Adornee = part, Parent = part })
	local card = Theme.glass({ Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), Radius = 18, Parent = bb })
	local title = Theme.text({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 6), Text = "", Stroke = 2.5, MaxSize = 26, Parent = card })
	local icons = new("Frame", { Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 36), BackgroundTransparency = 1, Parent = card })
	Theme.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center).Parent = icons
	local sub = Theme.text({ Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 8, 1, -24), Text = "", Font = Theme.FONT_BODY, Stroke = 1.5, MaxSize = 17, Parent = card })
	return {
		index = index,
		part = part,
		bb = bb,
		card = card,
		title = title,
		sub = sub,
		icons = icons,
		dust = dust,
		sparkle = sparkle,
		light = light,
		clink = clink,
		team = "",
		ready = false,
		nextClink = 0,
	}
end

local function setTeam(s: Shaft, data: any, uids: { string })
	local key = table.concat(uids, ",")
	if key == s.team then
		return
	end
	s.team = key
	for _, c in s.icons:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for k, uid in uids do
		local pet = data.pets[uid]
		if pet then
			local icon = Theme.creatureIcon(pet.id, UDim2.fromOffset(40, 40), s.icons)
			icon.LayoutOrder = k
		end
	end
end

local function update(s: Shaft, data: any, now: number)
	local cfg = Economy.Expedition.SHAFTS[s.index]
	local e = data.expeditions[tostring(s.index)]
	local ready = e ~= nil and now >= e.endsAt
	s.dust.Enabled = e ~= nil and not ready
	s.sparkle.Enabled = ready
	s.light.Brightness = ready and 1.6 or 0
	s.icons.Visible = e ~= nil
	if e then
		setTeam(s, data, e.pets)
		s.title.Text = ready and "LOOT READY!" or `Digging  {clock(e.endsAt - now)}`
		s.title.TextColor3 = ready and GOLD or Color3.new(1, 1, 1)
		s.sub.Text = ready and "Claim your loot!" or cfg.name
		s.card.Size = UDim2.new(1, -8, 1, -8)
	else
		setTeam(s, data, {})
		local locked = data.level < cfg.level
		s.title.Text = cfg.name
		s.title.TextColor3 = locked and Color3.fromRGB(200, 200, 215) or TEAL
		s.sub.Text = locked and `Opens at level {cfg.level}` or "Send creatures to dig!"
		-- compact card without the icon row
		s.card.Size = UDim2.new(1, -8, 0, 60)
	end
	if ready and not s.ready then
		-- little pop when the team gets back while you are watching
		local sc = s.card:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = s.card })
		;(sc :: UIScale).Scale = 1.25
		Theme.tween(sc, 0.5, { Scale = 1 }, Enum.EasingStyle.Elastic)
	end
	s.ready = ready
end

function Shafts.start()
	for _, m in CollectionService:GetTagged("MineShaft") do
		local i = m:GetAttribute("Index")
		if typeof(i) == "number" and m:IsA("BasePart") then
			table.insert(shafts, build(m, i))
		end
	end
	if #shafts == 0 then
		return
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		local data = State.data
		if not data then
			return
		end
		local now = workspace:GetServerTimeNow()
		local t = os.clock()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		for _, s in shafts do
			-- ready cards bob; digging shafts clink now and then when you are close
			s.bb.StudsOffsetWorldSpace = Vector3.new(0, 16.5 + (s.ready and math.sin(t * 3) * 0.35 or 0), 2.5)
			-- up close the prompt takes over (the card would sit on top of the HUD)
			local dist = root and (root.Position - s.part.Position).Magnitude or math.huge
			s.bb.Enabled = dist > 16
			if s.dust.Enabled and t >= s.nextClink then
				s.nextClink = t + 0.6 + math.random() * 1.1
				if data.settings.sfx ~= false and dist < 70 then
					s.clink.PlaybackSpeed = 0.8 + math.random() * 0.5
					s.clink:Play()
				end
			end
		end
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		for _, s in shafts do
			update(s, data, now)
		end
	end)
end

return Shafts
