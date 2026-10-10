--!strict
-- Client mirror of the player's save data (read-only; the server owns the truth) plus an Fx event bus.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local State = {}

State.data = nil :: any
local changedHandlers: { (any) -> () } = {}
local fxHandlers: { [string]: { (any) -> () } } = {}

function State.onChanged(fn: (any) -> ())
	table.insert(changedHandlers, fn)
	if State.data then
		task.spawn(fn, State.data)
	end
end

function State.onFx(kind: string, fn: (any) -> ())
	fxHandlers[kind] = fxHandlers[kind] or {}
	table.insert(fxHandlers[kind], fn)
end

function State.emit(kind: string, payload: any)
	for _, fn in fxHandlers[kind] or {} do
		task.spawn(fn, payload)
	end
end

function State.waitForData(): any
	while not State.data do
		task.wait()
	end
	return State.data
end

function State.start()
	Remotes.get("Data").OnClientEvent:Connect(function(data)
		State.data = data
		for _, fn in changedHandlers do
			task.spawn(fn, data)
		end
	end)
	Remotes.get("Fx").OnClientEvent:Connect(function(kind, payload)
		State.emit(kind, payload)
	end)
end

-- Invokes a RemoteFunction and shows a toast if the server refuses.
function State.call(remote: string, ...: any): (boolean, any)
	local ok, a, b = pcall(Remotes.get(remote).InvokeServer, Remotes.get(remote), ...)
	if not ok then
		State.emit("Toast", { text = "Connection hiccup - try again", tone = "bad" })
		return false, nil
	end
	if a ~= true then
		if typeof(b) == "string" then
			State.emit("Toast", { text = b, tone = "bad" })
		end
		return false, b
	end
	return true, b
end

return State
