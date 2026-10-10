--!strict
-- Client-side distance culling for point lights. The world has ~350 decorative lights (crystal cores,
-- lamps, under-crystal glows); Future lighting pays for every enabled one, even across the map.
-- Lights farther than CULL studs from the camera are switched off locally and come back when you
-- approach. Only lights this module switched off are switched back on, so scripted states survive.

local RunService = game:GetService("RunService")

local LightCull = {}

local CULL = 190 -- beyond this a 10-20 stud light is a few pixels in the fog anyway
local HYST = 20 -- extra margin before turning a light back off, avoids flicker at the edge
local INTERVAL = 0.3

local lights: { Light } = {}
local index: { [Light]: number } = {}
local culled: { [Light]: boolean } = {}

local function add(d: Instance)
	if d:IsA("Light") and not index[d] then
		table.insert(lights, d)
		index[d] = #lights
	end
end

local function remove(d: Instance)
	local i = index[d :: any]
	if not i then
		return
	end
	-- swap-remove keeps the array dense
	local last = lights[#lights]
	lights[i] = last
	index[last] = i
	lights[#lights] = nil
	index[d :: any] = nil
	culled[d :: any] = nil
end

local function lightPos(l: Light): Vector3?
	local p = l.Parent
	if p == nil then
		return nil
	elseif p:IsA("BasePart") then
		return p.Position
	elseif p:IsA("Attachment") then
		return p.WorldPosition
	end
	return nil
end

function LightCull.stats(): (number, number)
	local n = 0
	for _ in culled do
		n += 1
	end
	return #lights, n
end

function LightCull.start()
	for _, d in workspace:GetDescendants() do
		add(d)
	end
	workspace.DescendantAdded:Connect(add)
	workspace.DescendantRemoving:Connect(remove)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < INTERVAL then
			return
		end
		acc = 0
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local eye = cam.CFrame.Position
		for _, l in lights do
			local pos = lightPos(l)
			if pos then
				local dist = (pos - eye).Magnitude
				if culled[l] then
					if dist < CULL then
						culled[l] = nil
						l.Enabled = true
					end
				elseif l.Enabled and dist > CULL + HYST then
					culled[l] = true
					l.Enabled = false
				end
			end
		end
	end)
end

return LightCull
