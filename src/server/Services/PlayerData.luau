--!strict
-- Owns every player's save data: loading, saving (DataStore, versioned via Schema), session locking,
-- change commits and replication to the owning client. All other services mutate data through
-- PlayerData.mutate so changes are replicated, saved and checked by progress hooks.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Schema = require(Shared.Logic.Schema)
local Remotes = require(Shared.Remotes)

local PlayerData = {}

local STORE_NAME = "RiftRush_v1"
local AUTOSAVE_INTERVAL = 75
local LOCK_TIMEOUT = 150 -- seconds; a lock older than this is considered abandoned
local MAX_RETRIES = 4

type Profile = {
	data: any,
	loaded: boolean,
	dirty: boolean,
	lastSave: number,
	saving: boolean,
	replicatePending: boolean,
	released: boolean,
}

local profiles: { [Player]: Profile } = {}
local commitHooks: { (Player, any) -> () } = {}
local loadedHooks: { (Player, any) -> () } = {}

-- Studio without API access (or a broken DataStore service) falls back to a session-only store.
local store: any = nil
local mockMode = false
local mockStore: { [string]: any } = {}

local function key(player: Player): string
	return "p_" .. player.UserId
end

local function initStore()
	local ok, result = pcall(function()
		local s = DataStoreService:GetDataStore(STORE_NAME)
		s:GetAsync("__probe")
		return s
	end)
	if ok then
		store = result
	else
		mockMode = true
		warn(`[PlayerData] DataStore unavailable ({result}); using session-only saves`)
	end
end

local function retry<T>(label: string, fn: () -> T): (boolean, T | string)
	local lastErr = ""
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = tostring(result)
		warn(`[PlayerData] {label} failed (attempt {attempt}): {lastErr}`)
		if attempt < MAX_RETRIES then
			task.wait(1.5 * attempt)
		end
	end
	return false, lastErr
end

-- Loads (and session-locks) a save. Returns migrated data or nil + error.
local function loadRecord(player: Player): (any, string?)
	if mockMode then
		return Schema.migrate(mockStore[key(player)] and HttpService:JSONDecode(mockStore[key(player)])), nil
	end
	local loadedData = nil
	local blocked = false
	local ok, err = retry("load", function()
		blocked = false
		store:UpdateAsync(key(player), function(old)
			old = old or {}
			local lock = old.lock
			if lock and lock.job ~= game.JobId and os.time() - (lock.time or 0) < LOCK_TIMEOUT then
				blocked = true
				return nil -- another server still owns this save; do not write
			end
			loadedData = old.data
			old.lock = { job = game.JobId, time = os.time() }
			return old
		end)
		if blocked then
			error("session locked by another server")
		end
		return true
	end)
	if not ok then
		return nil, tostring(err)
	end
	return Schema.migrate(loadedData), nil
end

local function writeRecord(player: Player, data: any, release: boolean): boolean
	if mockMode then
		mockStore[key(player)] = HttpService:JSONEncode(data)
		return true
	end
	local ok = retry("save", function()
		store:UpdateAsync(key(player), function(old)
			old = old or {}
			local lock = old.lock
			if lock and lock.job ~= game.JobId and os.time() - (lock.time or 0) < LOCK_TIMEOUT then
				return nil -- someone else took over; never overwrite their newer data
			end
			old.data = data
			old.lock = if release then nil else { job = game.JobId, time = os.time() }
			return old
		end)
		return true
	end)
	return ok
end

function PlayerData.save(player: Player, release: boolean?): boolean
	local profile = profiles[player]
	if not profile or not profile.loaded or profile.saving then
		return false
	end
	profile.saving = true
	profile.data.savedAt = os.time()
	-- deep snapshot: the save never sees a half-applied change and stays JSON-safe
	local snapshot = HttpService:JSONDecode(HttpService:JSONEncode(profile.data))
	local ok = writeRecord(player, snapshot, release == true)
	profile.saving = false
	if ok then
		profile.dirty = false
		profile.lastSave = os.clock()
	end
	return ok
end

function PlayerData.isLoaded(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and p.loaded and not p.released
end

function PlayerData.get(player: Player): any?
	local p = profiles[player]
	if p and p.loaded and not p.released then
		return p.data
	end
	return nil
end

local dataRemote: RemoteEvent
local fxRemote: RemoteEvent

local function replicate(player: Player)
	local p = profiles[player]
	if not p or p.replicatePending then
		return
	end
	p.replicatePending = true
	task.defer(function()
		p.replicatePending = false
		if p.loaded and not p.released and player.Parent then
			dataRemote:FireClient(player, p.data)
		end
	end)
end

-- Runs fn(data) for a loaded player, then marks dirty, runs progress hooks and replicates.
-- fn must not yield. Returns whatever fn returns (or nil if the player is not loaded).
function PlayerData.mutate<T...>(player: Player, fn: (data: any) -> T...): T...
	local p = profiles[player]
	if not p or not p.loaded or p.released then
		return nil :: any
	end
	local results = table.pack(fn(p.data))
	p.dirty = true
	for _, hook in commitHooks do
		hook(player, p.data)
	end
	replicate(player)
	return table.unpack(results, 1, results.n)
end

function PlayerData.onCommit(hook: (Player, any) -> ())
	table.insert(commitHooks, hook)
end

function PlayerData.onLoaded(hook: (Player, any) -> ())
	table.insert(loadedHooks, hook)
end

-- other services can fire effects before PlayerData.start(); fetch the remote lazily
local function fxR(): RemoteEvent
	if not fxRemote then
		fxRemote = Remotes.get("Fx")
	end
	return fxRemote
end

function PlayerData.fx(player: Player, kind: string, payload: any?)
	fxR():FireClient(player, kind, payload)
end

function PlayerData.fxAll(kind: string, payload: any?)
	fxR():FireAllClients(kind, payload)
end

function PlayerData.toast(player: Player, text: string, tone: string?)
	fxR():FireClient(player, "Toast", { text = text, tone = tone or "info" })
end

function PlayerData.isMock(): boolean
	return mockMode
end

-- Test helper: replace a player's data with a fresh/migrated table (Studio dev commands only).
function PlayerData.debugSet(player: Player, data: any)
	local p = profiles[player]
	if p then
		p.data = Schema.migrate(data)
		p.dirty = true
		replicate(player)
	end
end

local function onPlayerAdded(player: Player)
	local profile: Profile = {
		data = nil,
		loaded = false,
		dirty = false,
		lastSave = os.clock(),
		saving = false,
		replicatePending = false,
		released = false,
	}
	profiles[player] = profile
	player:SetAttribute("Loaded", false)
	local data, err = loadRecord(player)
	if not player.Parent then
		-- left while loading: release the lock we may have taken, without overwriting anything
		if data and not mockMode then
			profile.data = data
			profile.loaded = true
			PlayerData.save(player, true)
		end
		profiles[player] = nil
		return
	end
	if not data then
		player:Kick(`Your save could not be loaded ({err}). Please rejoin in a moment - nothing was lost.`)
		profiles[player] = nil
		return
	end
	profile.data = data
	profile.loaded = true
	player:SetAttribute("Loaded", true)
	for _, hook in loadedHooks do
		task.spawn(hook, player, data)
	end
	dataRemote:FireClient(player, data)
end

local function onPlayerRemoving(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	if p.loaded then
		PlayerData.save(player, true)
	end
	p.released = true
	profiles[player] = nil
end

function PlayerData.start()
	dataRemote = Remotes.get("Data")
	fxRemote = Remotes.get("Fx")
	initStore()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	-- staggered autosave: one dirty player per tick, each at most every AUTOSAVE_INTERVAL seconds
	task.spawn(function()
		while true do
			task.wait(5)
			for player, p in profiles do
				if p.loaded and p.dirty and os.clock() - p.lastSave > AUTOSAVE_INTERVAL then
					task.spawn(PlayerData.save, player, false)
					break
				end
			end
		end
	end)
	game:BindToClose(function()
		if RunService:IsStudio() and mockMode then
			return
		end
		local pending = 0
		for player, p in profiles do
			if p.loaded then
				pending += 1
				task.spawn(function()
					PlayerData.save(player, true)
					pending -= 1
				end)
			end
		end
		local t = os.clock()
		while pending > 0 and os.clock() - t < 25 do
			task.wait(0.2)
		end
	end)
end

return PlayerData
