--!strict
-- World layout. The world builder, the server services and the client all read positions from here.

local Layout = {}

Layout.SURFACE = 3 -- terrain island top = center.Y + SURFACE

Layout.HUB = Vector3.new(0, 100, 0)
Layout.HUB_R = 112
Layout.ROUTE_R = 36 -- rift cargo track around the hub center

Layout.PLOT_COUNT = 6
Layout.PLOT_DIST = 262
Layout.PLOT_R = 48

Layout.CAVERNS = Vector3.new(0, 70, -1150)
Layout.CAVERNS_R = 95
Layout.VOID = Vector3.new(0, 240, 1150)
Layout.MINES = Vector3.new(1150, 96, 0)
Layout.MINES_R = 92
Layout.VOID_R = 72

Layout.KILL_Y = { Meadow = 20, Caverns = -10, Void = 150, Dive = 640 }

-- Rift Dive caves: one per running dive, far away from the islands (closed rock shells in the sky).
-- Origin = floor center of the cave.
Layout.DIVE_ORIGIN = Vector3.new(3600, 700, -1800)
Layout.DIVE_GAP = 720
function Layout.diveSlot(i: number): Vector3
	return Layout.DIVE_ORIGIN + Vector3.new(0, 0, (i - 1) * Layout.DIVE_GAP)
end
-- the dive gate + lobby pad in the middle of the Crystal Mines quarry
Layout.DIVE_GATE = Layout.MINES + Vector3.new(6, Layout.SURFACE, 0)
-- the Crystal Titan event rises here (clear of the dive pad, the shafts and the stations)
Layout.TITAN_SPOT = Layout.MINES + Vector3.new(-26, Layout.SURFACE, -42)

-- Angle of plot i (1-based) around the hub; bridges run along this angle.
function Layout.plotAngle(i: number): number
	return math.rad((i - 1) * 60)
end

function Layout.dir(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

function Layout.plotCenter(i: number): Vector3
	return Layout.HUB + Layout.dir(Layout.plotAngle(i)) * Layout.PLOT_DIST
end

-- CFrame of a plot: position = island center on the surface, LookVector = towards the hub.
function Layout.plotFrame(i: number): CFrame
	local c = Layout.plotCenter(i) + Vector3.new(0, Layout.SURFACE, 0)
	local hub = Layout.HUB + Vector3.new(0, Layout.SURFACE, 0)
	return CFrame.lookAt(c, Vector3.new(hub.X, c.Y, hub.Z))
end

-- Local offsets on a plot (X = right, Z = back; forward/towards hub is -Z).
Layout.PLOT_SPOTS = {
	Spawn = Vector3.new(0, 0, 8),
	Delivery = Vector3.new(0, 0, -30),
	Sell = Vector3.new(-25, 0, -8),
	Incubator = Vector3.new(25, 0, -8),
	Upgrades = Vector3.new(-23, 0, 20),
	Extractor = Vector3.new(23, 0, 20),
	Sign = Vector3.new(-9, 0, -40),
}
function Layout.displaySpot(i: number): Vector3
	return Vector3.new(-25 + (i - 1) * 10, 0, 37)
end

-- Hub features, by angle (degrees) and distance from the hub center.
Layout.HUB_FEATURES = {
	MeadowEggs = { angle = 30, dist = 78 },
	Sell = { angle = 90, dist = 74 },
	CavernsPortal = { angle = 150, dist = 86 },
	VoidPortal = { angle = 210, dist = 86 },
	Board = { angle = 270, dist = 70 },
	MinesPortal = { angle = 330, dist = 86 },
}
function Layout.hubFeature(name: string): Vector3
	local f = Layout.HUB_FEATURES[name]
	return Layout.HUB + Layout.dir(math.rad(f.angle)) * f.dist + Vector3.new(0, Layout.SURFACE, 0)
end

Layout.ZONE_SPAWN = {
	Mines = Layout.MINES + Vector3.new(-62, Layout.SURFACE + 9, 0),
	Caverns = Layout.CAVERNS + Vector3.new(0, Layout.SURFACE + 9, 62),
	Void = Layout.VOID + Vector3.new(0, Layout.SURFACE + 9, 48),
}
Layout.ZONE_FEATURES = {
	Mines = {
		Sell = Layout.MINES + Vector3.new(-48, Layout.SURFACE, 34),
		Portal = Layout.MINES + Vector3.new(-80, Layout.SURFACE, 0),
	},
	Caverns = {
		Sell = Layout.CAVERNS + Vector3.new(-40, Layout.SURFACE, 45),
		Eggs = Layout.CAVERNS + Vector3.new(40, Layout.SURFACE, 45),
		Portal = Layout.CAVERNS + Vector3.new(0, Layout.SURFACE, 82),
	},
	Void = {
		Sell = Layout.VOID + Vector3.new(-32, Layout.SURFACE, 36),
		Eggs = Layout.VOID + Vector3.new(32, Layout.SURFACE, 36),
		Portal = Layout.VOID + Vector3.new(0, Layout.SURFACE, 64),
	},
}

-- True if p (ignoring height) lies within `margin` studs of any hub-to-plot bridge corridor.
function Layout.nearBridge(p: Vector3, margin: number): boolean
	local hub = Vector2.new(Layout.HUB.X, Layout.HUB.Z)
	local q = Vector2.new(p.X, p.Z)
	for i = 1, Layout.PLOT_COUNT do
		local c = Layout.plotCenter(i)
		local b = Vector2.new(c.X, c.Z)
		local ab = b - hub
		local t = math.clamp((q - hub):Dot(ab) / ab:Dot(ab), 0, 1)
		if (hub + ab * t - q).Magnitude < margin then
			return true
		end
	end
	return false
end

function Layout.routePoint(t: number): Vector3
	-- t in [0,1): position on the circular cargo track
	local a = t * math.pi * 2
	return Layout.HUB + Layout.dir(a) * Layout.ROUTE_R + Vector3.new(0, Layout.SURFACE, 0)
end

return Layout
