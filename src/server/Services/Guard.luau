--!strict
-- Shared request validation: per-player rate limits and distance checks.

local Players = game:GetService("Players")

local Guard = {}

local last: { [Player]: { [string]: number } } = {}

-- True if `action` was not used by this player within `interval` seconds (and records the use).
function Guard.rate(player: Player, action: string, interval: number): boolean
	local t = last[player]
	if not t then
		t = {}
		last[player] = t
	end
	local now = os.clock()
	if t[action] and now - t[action] < interval then
		return false
	end
	t[action] = now
	return true
end

function Guard.root(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- True if the player's character is within `range` studs of `pos`.
function Guard.near(player: Player, pos: Vector3, range: number): boolean
	local root = Guard.root(player)
	return root ~= nil and (root.Position - pos).Magnitude <= range
end

function Guard.isInt(v: any, min: number, max: number): boolean
	return typeof(v) == "number" and v == math.floor(v) and v >= min and v <= max
end

Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)

return Guard
