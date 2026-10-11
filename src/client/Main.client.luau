--!strict
-- Client entry point. Controllers are started in dependency order.

local Controllers = script.Parent.Controllers
local UI = script.Parent.UI

local State = require(Controllers.State)
local Sound = require(Controllers.Sound)
local Hud = require(UI.Hud)
local Menus = require(UI.Menus)

workspace:WaitForChild("World", 600) -- explicit timeout: the world build can take a while, no "infinite yield" warning
-- the server parents World before it is fully built; controllers scan tagged stations once at start
if not workspace:GetAttribute("WorldReady") then
	workspace:GetAttributeChangedSignal("WorldReady"):Wait()
end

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

for _, name in { "Mining", "PetFollow", "WorldFx", "Interact", "Prompts", "Hatch", "Guide", "Heist", "Juice", "Shafts", "Rewards", "LightCull", "Dive", "Powers" } do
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

-- Studio only: MCP tests open menus without keyboard focus by setting LocalPlayer attribute
-- DevOpenMenu = JSON { name = "Expedition", args = { shaft = 1 } }
if game:GetService("RunService"):IsStudio() then
	local player = game:GetService("Players").LocalPlayer
	player:GetAttributeChangedSignal("DevOpenMenu"):Connect(function()
		local raw = player:GetAttribute("DevOpenMenu")
		if typeof(raw) == "string" then
			player:SetAttribute("DevOpenMenu", nil)
			local req = game:GetService("HttpService"):JSONDecode(raw)
			if req.name == "close" then
				Menus.close()
			else
				Menus.open(req.name, req.args)
			end
		end
	end)
	-- DevAutoMine = true/false toggles AUTO mining (the real client mining path, no input focus needed)
	player:GetAttributeChangedSignal("DevAutoMine"):Connect(function()
		Hud.autoMine = player:GetAttribute("DevAutoMine") == true
	end)
end
