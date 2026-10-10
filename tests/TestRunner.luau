--!strict
-- Minimal test runner. Every ModuleScript ending in ".spec" returns function(t) with t.test/t.eq/t.ok.

local TestRunner = {}

function TestRunner.run(filter: string?): (number, number, string)
	local passed, failed = 0, 0
	local lines = {}
	for _, mod in script.Parent:GetChildren() do
		if mod:IsA("ModuleScript") and string.sub(mod.Name, -5) == ".spec" then
			local spec = require(mod:Clone()) :: any
			local t = {}
			function t.eq(a: any, b: any, msg: string?)
				if a ~= b then
					error(`{msg or "eq"}: expected {tostring(b)}, got {tostring(a)}`, 2)
				end
			end
			function t.ok(v: any, msg: string?)
				if not v then
					error(msg or "expected truthy", 2)
				end
			end
			function t.test(name: string, fn: () -> ())
				local full = mod.Name .. " > " .. name
				if filter and not string.find(full, filter, 1, true) then
					return
				end
				local ok, err = pcall(fn)
				if ok then
					passed += 1
				else
					failed += 1
					table.insert(lines, "FAIL " .. full .. ": " .. tostring(err))
				end
			end
			spec(t)
		end
	end
	return passed, failed, table.concat(lines, "\n")
end

return TestRunner
