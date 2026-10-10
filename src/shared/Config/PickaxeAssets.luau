--!strict
-- Pickaxe models (tools/blender/pickaxe_kit.py), shop icons (Figma concept sheet docs/referenzen/pickaxes.png)
-- and per-pickaxe colors per mesh tag + a particle effect on the head.

local M = Enum.Material
local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type Paint = { Color3 | Enum.Material | number }

return {
	Models = {
		Rift = 134079241602574,
		Copper = 105729205721229,
		Crystal = 125797664708550,
		Magma = 95871363917384,
		Void = 79082704604361,
		Rainbow = 127693105196892,
	} :: { [string]: number },
	Icons = {
		Rift = "rbxassetid://118286533021594",
		Copper = "rbxassetid://113316587334970",
		Crystal = "rbxassetid://105420811852404",
		Magma = "rbxassetid://111253082526584",
		Void = "rbxassetid://134680353723652",
		Rainbow = "rbxassetid://78564776649667",
	} :: { [string]: string },
	Palette = {
		Rift = { Handle = { c(140, 95, 60), M.Wood, 0 }, Grip = { c(110, 76, 50), M.Fabric, 0 }, Metal = { c(150, 140, 120), M.Metal, 0 }, Head = { c(90, 230, 170), M.Glass, 0.05 }, Gem = { c(255, 120, 200), M.Neon, 0 } },
		Copper = { Handle = { c(130, 84, 52), M.Wood, 0 }, Grip = { c(170, 50, 50), M.Fabric, 0 }, Metal = { c(200, 120, 70), M.Metal, 0 }, Head = { c(220, 120, 70), M.Metal, 0 }, Gem = { c(230, 40, 60), M.Glass, 0 } },
		Crystal = { Handle = { c(70, 50, 110), M.SmoothPlastic, 0 }, Grip = { c(110, 80, 170), M.Fabric, 0 }, Metal = { c(210, 215, 230), M.Metal, 0 }, Head = { c(160, 120, 255), M.Glass, 0.05 }, Head2 = { c(210, 180, 255), M.Glass, 0.1 }, Glow = { c(110, 230, 255), M.Neon, 0 }, Gem = { c(110, 230, 255), M.Glass, 0 } },
		Magma = { Handle = { c(230, 170, 60), M.Metal, 0 }, Grip = { c(150, 40, 40), M.Fabric, 0 }, Metal = { c(255, 190, 70), M.Metal, 0 }, Head = { c(40, 30, 34), M.Basalt, 0 }, Glow = { c(255, 120, 30), M.Neon, 0 }, Gem = { c(255, 70, 40), M.Neon, 0 } },
		Void = { Handle = { c(40, 28, 64), M.SmoothPlastic, 0 }, Grip = { c(90, 50, 150), M.Fabric, 0 }, Metal = { c(60, 40, 90), M.Metal, 0 }, Head = { c(60, 30, 110), M.SmoothPlastic, 0 }, Glow = { c(210, 110, 255), M.Neon, 0 }, Gem = { c(230, 120, 255), M.Neon, 0 }, Wing = { c(170, 90, 255), M.Glass, 0.1 } },
		Rainbow = { Handle = { c(255, 220, 140), M.Metal, 0 }, Grip = { c(255, 255, 255), M.Fabric, 0 }, Metal = { c(255, 210, 90), M.Metal, 0 }, Head = { c(255, 100, 120), M.Glass, 0 }, Head2 = { c(255, 220, 90), M.Glass, 0 }, Glow = { c(110, 220, 255), M.Glass, 0 }, Wing = { c(255, 255, 255), M.SmoothPlastic, 0 }, Gem = { c(255, 255, 255), M.Neon, 0 } },
	} :: { [string]: { [string]: Paint } },
	-- head particle: { colors, rate, texture }
	Fx = {
		Crystal = { c(150, 120, 255), c(120, 240, 255), 8, "rbxasset://textures/particles/sparkles_main.dds" },
		Magma = { c(255, 200, 80), c(255, 80, 20), 22, "rbxasset://textures/particles/fire_main.dds" },
		Void = { c(220, 120, 255), c(60, 20, 110), 16, "rbxasset://textures/particles/sparkles_main.dds" },
		Rainbow = { c(255, 255, 255), c(255, 160, 230), 24, "rbxasset://textures/particles/sparkles_main.dds" },
	} :: { [string]: { any } },
}
