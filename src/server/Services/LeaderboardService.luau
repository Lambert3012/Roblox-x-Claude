--!strict
-- Global leaderboards on the hub boards (tagged "Leaderboard", attribute Stat). Scores go to an
-- OrderedDataStore; when that is unavailable (unpublished place in Studio) the boards rank the
-- players on this server instead, so they are never empty.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local PlayerData = require(script.Parent.PlayerData)
local Dive = require(game:GetService("ReplicatedStorage").Shared.Config.Dive)

local LeaderboardService = {}

local REFRESH = 90 -- seconds between board refreshes (and score writes)
local ROWS = 6

type Entry = { userId: number, score: number }

local stores: { [string]: OrderedDataStore? } = {}
local names: { [number]: string } = {}

-- "dailyRift" is a fresh board every UTC day (today's best Daily Rift extraction)
local function storeName(stat: string): string
	return if stat == "dailyRift" then "Daily_" .. Dive.today() else "Top_" .. stat
end

local function store(stat: string): OrderedDataStore?
	local name = storeName(stat)
	if stores[name] == nil then
		local ok, s = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, name)
		stores[name] = ok and s or nil
	end
	return stores[name]
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	local name = p and p.DisplayName or nil
	if not name then
		local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		name = ok and n or "Player"
	end
	names[userId] = name :: string
	return name :: string
end

local function score(player: Player, stat: string): number
	local d = PlayerData.get(player)
	if stat == "dailyRift" then
		return Dive.dailyBest(d, Dive.today())
	end
	return d and math.floor(d.stats[stat] or 0) or 0
end

local function writeScores(stat: string)
	local s = store(stat)
	if not s then
		return
	end
	for _, p in Players:GetPlayers() do
		local v = score(p, stat)
		if v > 0 and p.UserId > 0 then
			pcall(s.SetAsync, s, tostring(p.UserId), v)
		end
	end
end

local function top(stat: string): { Entry }
	local s = store(stat)
	if s then
		local ok, pages = pcall(s.GetSortedAsync, s, false, ROWS)
		if ok and pages then
			local out = {}
			for _, e in pages:GetCurrentPage() do
				table.insert(out, { userId = tonumber(e.key) or 0, score = e.value })
			end
			if #out > 0 then
				return out
			end
		end
	end
	-- fallback: rank the players on this server
	local out = {}
	for _, p in Players:GetPlayers() do
		table.insert(out, { userId = p.UserId, score = score(p, stat) })
	end
	table.sort(out, function(a, b)
		return a.score > b.score
	end)
	while #out > ROWS do
		table.remove(out)
	end
	return out
end

local function fmt(n: number): string
	if n >= 1e9 then
		return string.format("%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(math.floor(n))
end

local RANK_COLOR = { Color3.fromRGB(255, 210, 70), Color3.fromRGB(220, 226, 240), Color3.fromRGB(230, 150, 90) }

local function render(board: Instance, entries: { Entry })
	local prefix = board:GetAttribute("Prefix")
	local list = board:FindFirstChild("Rows", true)
	if not list then
		return
	end
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, e in entries do
		local row = Instance.new("Frame")
		row.Name = "Row" .. i
		row.Size = UDim2.new(1, 0, 1 / ROWS, -6)
		row.BackgroundColor3 = i % 2 == 0 and Color3.fromRGB(58, 40, 100) or Color3.fromRGB(70, 50, 118)
		row.LayoutOrder = i
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = row
		local rank = Instance.new("TextLabel")
		rank.BackgroundTransparency = 1
		rank.Size = UDim2.fromScale(0.12, 1)
		rank.Font = Enum.Font.FredokaOne
		rank.TextScaled = true
		rank.Text = "#" .. i
		rank.TextColor3 = RANK_COLOR[i] or Color3.fromRGB(200, 190, 230)
		rank.Parent = row
		local head = Instance.new("ImageLabel")
		head.BackgroundTransparency = 1
		head.Size = UDim2.fromScale(0.1, 0.9)
		head.Position = UDim2.fromScale(0.13, 0.05)
		head.ScaleType = Enum.ScaleType.Fit
		head.Image = e.userId > 0 and `rbxthumb://type=AvatarHeadShot&id={e.userId}&w=48&h=48` or ""
		head.Parent = row
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Size = UDim2.fromScale(0.5, 0.8)
		name.Position = UDim2.fromScale(0.25, 0.1)
		name.Font = Enum.Font.FredokaOne
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = nameOf(e.userId)
		name.TextColor3 = Color3.new(1, 1, 1)
		name.Parent = row
		local val = Instance.new("TextLabel")
		val.BackgroundTransparency = 1
		val.Size = UDim2.fromScale(0.23, 0.8)
		val.Position = UDim2.fromScale(0.75, 0.1)
		val.Font = Enum.Font.FredokaOne
		val.TextScaled = true
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.Text = (if typeof(prefix) == "string" then prefix else "") .. fmt(e.score)
		val.TextColor3 = Color3.fromRGB(255, 220, 120)
		val.Parent = row
		row.Parent = list
	end
	-- empty places stay visible so the board never looks broken
	for i = #entries + 1, ROWS do
		local row = Instance.new("Frame")
		row.Name = "Empty" .. i
		row.Size = UDim2.new(1, 0, 1 / ROWS, -6)
		row.BackgroundColor3 = Color3.fromRGB(50, 36, 84)
		row.BackgroundTransparency = 0.4
		row.LayoutOrder = i
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = row
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 0.8)
		t.Position = UDim2.fromScale(0, 0.1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = `#{i}   - your name here? -`
		t.TextColor3 = Color3.fromRGB(150, 130, 190)
		t.Parent = row
		row.Parent = list
	end
end

function LeaderboardService.refresh()
	for _, board in CollectionService:GetTagged("Leaderboard") do
		local stat = board:GetAttribute("Stat")
		if typeof(stat) == "string" then
			writeScores(stat)
			render(board, top(stat))
		end
	end
end

function LeaderboardService.start()
	task.spawn(function()
		task.wait(10)
		while true do
			LeaderboardService.refresh()
			task.wait(REFRESH)
		end
	end)
	-- save the final score when someone leaves
	Players.PlayerRemoving:Connect(function(p)
		for _, board in CollectionService:GetTagged("Leaderboard") do
			local stat = board:GetAttribute("Stat")
			local s = typeof(stat) == "string" and store(stat) or nil
			local v = typeof(stat) == "string" and score(p, stat) or 0
			if s and v > 0 and p.UserId > 0 then
				pcall(s.SetAsync, s, tostring(p.UserId), v)
			end
		end
	end)
end

return LeaderboardService
