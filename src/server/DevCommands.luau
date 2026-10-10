--!strict
-- Registry for developer commands. Services register commands at startup; the Studio-only
-- StudioDevHook exposes them to MCP execute_luau through an attribute bus.
-- In live servers the registry exists but nothing exposes it.

local DevCommands = {}

local commands: { [string]: (...any) -> ...any } = {}

function DevCommands.register(name: string, handler: (...any) -> ...any)
	assert(commands[name] == nil, `DevCommand already registered: {name}`)
	commands[name] = handler
end

function DevCommands.run(name: string, ...: any): ...any
	local handler = commands[name]
	assert(handler, `Unknown DevCommand: {name}`)
	return handler(...)
end

function DevCommands.list(): { string }
	local names = {}
	for name in commands do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

return DevCommands
