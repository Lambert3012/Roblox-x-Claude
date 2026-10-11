--!strict
-- One remote per action. The server creates them under ReplicatedStorage.Remotes; clients wait for them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local KINDS: { [string]: string } = {
	-- client -> server actions (RemoteFunction returns ok:boolean, message/result)
	Sell = "RemoteFunction",
	BuyEgg = "RemoteFunction",
	HatchStored = "RemoteFunction",
	PetAction = "RemoteFunction",
	BuyUpgrade = "RemoteFunction",
	UnlockZone = "RemoteFunction",
	Travel = "RemoteFunction",
	Building = "RemoteFunction",
	SetDisplay = "RemoteFunction",
	Rebirth = "RemoteFunction",
	Heist = "RemoteFunction",
	Pickaxe = "RemoteFunction",
	Expedition = "RemoteFunction",
	Daily = "RemoteFunction",
	DiveForge = "RemoteFunction",
	Power = "RemoteFunction",
	Mine = "RemoteEvent", -- high frequency, fire-and-forget; server answers with Fx
	Settings = "RemoteEvent",
	Sprint = "RemoteEvent",
	-- server -> client
	Data = "RemoteEvent",
	Fx = "RemoteEvent",
}

local Remotes = {}

local function folder(): Instance
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing then
		return existing
	end
	if RunService:IsServer() then
		local created = Instance.new("Folder")
		created.Name = "Remotes"
		created.Parent = ReplicatedStorage
		return created
	end
	return ReplicatedStorage:WaitForChild("Remotes")
end

function Remotes.get(name: string): any
	local kind = KINDS[name]
	assert(kind, `unknown remote {name}`)
	local parent = folder()
	local remote = parent:FindFirstChild(name)
	if remote then
		return remote
	end
	if RunService:IsServer() then
		remote = Instance.new(kind)
		remote.Name = name
		remote.Parent = parent
		return remote
	end
	return parent:WaitForChild(name)
end

function Remotes.createAll()
	for name in KINDS do
		Remotes.get(name)
	end
end

return Remotes
