-- Run via MCP execute_luau (Edit): require(game.ServerStorage.DevTools.DevSync:Clone())()
-- Pulls all scripts from tools/dev/devsync.js and
-- writes them into the DataModel; removes scripts under the synced roots that no longer exist.
local HttpService = game:GetService("HttpService")

return function(): string
	HttpService.HttpEnabled = true
	local data = HttpService:JSONDecode(HttpService:GetAsync("http://localhost:34901/files"))

	local function resolve(pathStr: string, create: boolean): Instance?
		local parts = string.split(pathStr, "/")
		local node: Instance = game:GetService(parts[1])
		for i = 2, #parts do
			local child = node:FindFirstChild(parts[i])
			if not child then
				if not create then
					return nil
				end
				child = Instance.new("Folder")
				child.Name = parts[i]
				child.Parent = node
			end
			node = child
		end
		return node
	end

	local wanted = {}
	local changed = 0
	for _, f in data.files do
		wanted[f.path] = true
		local parentPath, name = string.match(f.path, "^(.*)/([^/]+)$")
		local parent = resolve(parentPath, true) :: Instance
		local inst = parent:FindFirstChild(name)
		if inst and inst.ClassName ~= f.class then
			inst:Destroy()
			inst = nil
		end
		if not inst then
			inst = Instance.new(f.class)
			inst.Name = name
			inst.Parent = parent
			changed += 1
		end
		if (inst :: any).Source ~= f.source then
			(inst :: any).Source = f.source
			changed += 1
		end
	end

	local removed = 0
	for _, root in data.roots do
		local node = resolve(root, false)
		if node then
			for _, d in node:GetDescendants() do
				if d:IsA("LuaSourceContainer") then
					local names, a = {}, d
					while a and a ~= game do
						table.insert(names, 1, a.Name)
						a = a.Parent
					end
					if not wanted[table.concat(names, "/")] then
						d:Destroy()
						removed += 1
					end
				end
			end
		end
	end
	return `synced {#data.files} files, {changed} changes, {removed} removed`
end
