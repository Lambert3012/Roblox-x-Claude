--!strict
-- Client entry point. Controllers are started in dependency order.

local Controllers = script.Parent.Controllers
local UI = script.Parent.UI

local State = require(Controllers.State)
local Sound = require(Controllers.Sound)
local Hud = require(UI.Hud)
local Menus = require(UI.Menus)

workspace:WaitForChild("World")

State.start()
Sound.start()
Hud.start()
Menus.build(Hud.gui)
Hud.menuOpener = function(name)
	Menus.open(name)
end
State.onChanged(function(data)
	Sound.setEnabled(data.settings.sfx ~= false, data.settings.music ~= false)
end)

for _, name in { "Mining", "PetFollow", "WorldFx", "Interact", "Prompts", "Hatch", "Guide", "Heist", "Juice" } do
	local m = Controllers:FindFirstChild(name)
	if m then
		local ok, err = pcall(function()
			(require(m) :: any).start()
		end)
		if not ok then
			warn(`[RiftRush] {name} failed to start: {err}`)
		end
	end
end
