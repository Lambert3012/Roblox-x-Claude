--!strict
-- Ambient world animation (spinning portals, bobbing gems, swaying trees) and per-zone lighting.
-- One RenderStepped loop over cached lists; objects far from the camera are skipped.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Parent.UI.Theme)

local WorldFx = {}

type Spinner = { part: BasePart, base: CFrame, axis: string, speed: number }
type ModelSpinner = { model: Model, base: CFrame, speed: number, axis: string }
type Bobber = { part: BasePart, base: CFrame, phase: number }

local spinners: { Spinner } = {}
local modelSpinners: { ModelSpinner } = {}
local bobbers: { Bobber } = {}
local known: { [Instance]: boolean } = {}

local function addSpin(p: Instance)
	if known[p] or not p:IsA("BasePart") then
		return
	end
	known[p] = true
	table.insert(spinners, { part = p, base = p.CFrame, axis = p:GetAttribute("SpinAxis") or "Y", speed = p:GetAttribute("SpinSpeed") or 1 })
end

local function addModelSpin(m: Instance)
	if known[m] or not m:IsA("Model") then
		return
	end
	known[m] = true
	table.insert(modelSpinners, { model = m, base = m:GetPivot(), speed = m:GetAttribute("SpinSpeed") or 0.3, axis = m:GetAttribute("SpinAxis") or "Z" })
end

local function scanBob(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Bob") and not known[d] then
			known[d] = true
			table.insert(bobbers, { part = d, base = d.CFrame, phase = math.random() * 6 })
		elseif d:IsA("BasePart") and CollectionService:HasTag(d, "Spin") then
			addSpin(d)
		end
	end
end

-- Zone moods: sky color, fog and color grading change when you travel.
local MOODS = {
	Meadow = { clock = 15.2, atm = Color3.fromRGB(200, 225, 255), decay = Color3.fromRGB(150, 175, 230), density = 0.28, haze = 1.2, sat = 0.14, tint = Color3.new(1, 1, 1), ambient = Color3.fromRGB(140, 140, 160) },
	Caverns = { clock = 17.6, atm = Color3.fromRGB(150, 180, 255), decay = Color3.fromRGB(90, 110, 200), density = 0.36, haze = 1.8, sat = 0.2, tint = Color3.fromRGB(225, 235, 255), ambient = Color3.fromRGB(110, 120, 170) },
	Void = { clock = 19.4, atm = Color3.fromRGB(170, 110, 220), decay = Color3.fromRGB(90, 40, 140), density = 0.42, haze = 2.2, sat = 0.25, tint = Color3.fromRGB(235, 215, 255), ambient = Color3.fromRGB(110, 80, 150) },
}

local function applyMood(zone: string)
	local m = MOODS[zone] or MOODS.Meadow
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	Theme.tween(Lighting, 1.2, { ClockTime = m.clock, OutdoorAmbient = m.ambient })
	if atm then
		Theme.tween(atm, 1.2, { Color = m.atm, Decay = m.decay, Density = m.density, Haze = m.haze })
	end
	if cc then
		Theme.tween(cc, 1.2, { Saturation = m.sat, TintColor = m.tint })
	end
end

function WorldFx.start()
	for _, p in CollectionService:GetTagged("Spin") do
		addSpin(p)
	end
	CollectionService:GetInstanceAddedSignal("Spin"):Connect(addSpin)
	for _, m in CollectionService:GetTagged("SpinModel") do
		addModelSpin(m)
	end
	local world = workspace:WaitForChild("World")
	scanBob(world)
	world.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and d:GetAttribute("Bob") and not known[d] then
			task.defer(function()
				if d.Parent and not known[d] then
					known[d] = true
					table.insert(bobbers, { part = d, base = d.CFrame, phase = math.random() * 6 })
				end
			end)
		end
	end)
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("Zone"):Connect(function()
		applyMood(player:GetAttribute("Zone") or "Meadow")
	end)

	-- clouds between the islands drift slowly with the wind and wrap around
	local drifters: { { model: Model, base: CFrame, speed: number, phase: number } } = {}
	for _, m in CollectionService:GetTagged("DriftCloud") do
		table.insert(drifters, { model = m :: Model, base = (m :: Model):GetPivot(), speed = 2 + math.random() * 3, phase = math.random() * 600 })
	end
	-- trees lean gently with the wind (each with its own phase)
	local swayers: { { model: Model, base: CFrame, phase: number, amp: number } } = {}
	for _, m in CollectionService:GetTagged("Sway") do
		if m:IsA("Model") then
			table.insert(swayers, { model = m, base = m:GetPivot(), phase = math.random() * 6, amp = math.rad(1.2 + math.random() * 1.3) })
		end
	end
	local wind = Vector3.new(1, 0, 0.55).Unit
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local tt = os.clock()
		local camPos2 = workspace.CurrentCamera.CFrame.Position
		for _, sw in swayers do
			if (sw.base.Position - camPos2).Magnitude < 180 then
				local a = math.sin(tt * 1.3 + sw.phase) * sw.amp + math.sin(tt * 3.1 + sw.phase) * sw.amp * 0.3
				sw.model:PivotTo(sw.base * CFrame.Angles(a * 0.55, 0, a))
			end
		end
		for _, d in drifters do
			local travel = ((tt + d.phase) * d.speed) % 1200 - 600
			d.model:PivotTo(d.base + wind * travel + Vector3.new(0, math.sin(tt * 0.2 + d.phase) * 2, 0))
		end
		local t = os.clock()
		local cam = workspace.CurrentCamera
		local camPos = cam.CFrame.Position
		acc += dt
		for i = #spinners, 1, -1 do
			local s = spinners[i]
			if not s.part.Parent then
				table.remove(spinners, i)
				known[s.part] = nil
			elseif (s.base.Position - camPos).Magnitude < 260 then
				local a = t * s.speed
				local rot = s.axis == "X" and CFrame.Angles(a, 0, 0) or (s.axis == "Z" and CFrame.Angles(0, 0, a) or CFrame.Angles(0, a, 0))
				s.part.CFrame = s.base * rot
			end
		end
		for _, s in modelSpinners do
			if s.model.Parent then
				local ang = t * s.speed
				local rot = s.axis == "X" and CFrame.Angles(ang, 0, 0) or (s.axis == "Y" and CFrame.Angles(0, ang, 0) or CFrame.Angles(0, 0, ang))
				s.model:PivotTo(s.base * rot)
			end
		end
		for i = #bobbers, 1, -1 do
			local b = bobbers[i]
			if not b.part.Parent then
				table.remove(bobbers, i)
				known[b.part] = nil
			elseif (b.base.Position - camPos).Magnitude < 200 then
				b.part.CFrame = b.base * CFrame.new(0, math.sin(t * 1.8 + b.phase) * 0.45, 0) * CFrame.Angles(0, t * 0.6 + b.phase, 0)
			end
		end
	end)
end

return WorldFx
