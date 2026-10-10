--!strict
-- Studio only: exposes DevCommands to MCP execute_luau. The MCP sandbox cannot require game
-- modules, but it can set attributes. Protocol:
--   folder = ServerStorage.DevCommands
--   folder:SetAttribute("Request", HttpService:JSONEncode({ id = "1", name = "state", args = {} }))
--   poll folder:GetAttribute("Response_1")  -> JSON { ok = bool, result = string }

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end

local DevCommands = require(script.Parent.DevCommands)
require(script.Parent.DevTools)(DevCommands)

local folder = Instance.new("Folder")
folder.Name = "DevCommands"
folder.Parent = ServerStorage

folder:GetAttributeChangedSignal("Request"):Connect(function()
	local raw = folder:GetAttribute("Request")
	if typeof(raw) ~= "string" then
		return
	end
	folder:SetAttribute("Request", nil)
	local request = HttpService:JSONDecode(raw)
	local results = table.pack(xpcall(function()
		return DevCommands.run(request.name, table.unpack(request.args or {}))
	end, debug.traceback))
	local ok = results[1]
	local parts = {}
	for i = 2, results.n do
		table.insert(parts, tostring(results[i]))
	end
	if not ok then
		warn(`[DevCommands] {request.name} failed: {parts[1]}`)
	end
	folder:SetAttribute(`Response_{request.id}`, HttpService:JSONEncode({ ok = ok, result = table.concat(parts, "\t") }))
end)
