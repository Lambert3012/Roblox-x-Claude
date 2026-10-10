--!strict
-- Smooth Blender creature models (tools/blender/creature_kit.py) and their colors per mesh tag.
-- Colors follow the Figma concept sheets (docs/referenzen/creatures_*.png).

export type Paint = { Color3 | Enum.Material | number }

local M = Enum.Material
local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local EYES: { [string]: Paint } = {
	EyeW = { c(255, 255, 255), M.SmoothPlastic, 0 },
	Pupil = { c(20, 16, 30), M.SmoothPlastic, 0 },
	Shine = { c(255, 255, 255), M.Neon, 0 },
	Mouth = { c(90, 30, 40), M.SmoothPlastic, 0 },
	Blush = { c(255, 150, 170), M.SmoothPlastic, 0.2 },
}

local CreatureAssets = {}

CreatureAssets.Ids = {
	Aurorix = 118241174024221,
	Eclipsar = 103925649183864,
	Frostkit = 83282109032820,
	Geodillo = 80482750536719,
	Lumipup = 95831815196580,
	Magmoth = 127969282754767,
	Mossling = 94819238030228,
	Nullhound = 85727560003347,
	Pebblit = 131685619839114,
	Prismantis = 127146802187729,
	Riftwhale = 132957527297326,
	Shardling = 112033509352460,
	Starweaver = 90808096361134,
	Voidfang = 71590296214201,
	Voltkit = 80335106198991,
	Wispling = 95222138148079,
	Solcub = 81908996718449,
	Riftdrake = 96983005050336,
} :: { [string]: number }

CreatureAssets.Palette = {
	Pebblit = { Body = { c(150, 150, 160), M.SmoothPlastic, 0 }, Body2 = { c(115, 115, 128), M.SmoothPlastic, 0 }, Crystal = { c(120, 255, 200), M.Glass, 0.05 }, Iris = { c(40, 160, 120), M.SmoothPlastic, 0 } },
	Mossling = { Body = { c(150, 130, 112), M.SmoothPlastic, 0 }, Moss = { c(96, 170, 70), M.SmoothPlastic, 0 }, Stem = { c(245, 235, 215), M.SmoothPlastic, 0 }, Cap = { c(230, 80, 70), M.SmoothPlastic, 0 }, Spots = { c(255, 255, 255), M.SmoothPlastic, 0 }, Iris = { c(120, 70, 40), M.SmoothPlastic, 0 } },
	Lumipup = { Body = { c(255, 226, 150), M.SmoothPlastic, 0 }, Ear = { c(240, 186, 100), M.SmoothPlastic, 0 }, Nose = { c(70, 45, 40), M.SmoothPlastic, 0 }, Glow = { c(255, 190, 60), M.Neon, 0.1 }, Iris = { c(120, 70, 40), M.SmoothPlastic, 0 } },
	Voltkit = { Body = { c(40, 50, 104), M.SmoothPlastic, 0 }, Glow = { c(255, 220, 60), M.Neon, 0 }, Iris = { c(60, 210, 255), M.Neon, 0 } },
	Prismantis = { Body = { c(110, 230, 170), M.Glass, 0.05 }, Wing = { c(200, 230, 255), M.Glass, 0.45 }, Crystal = { c(150, 255, 210), M.Glass, 0 }, Iris = { c(255, 110, 210), M.Neon, 0 } },
	Magmoth = { Body = { c(56, 40, 40), M.Basalt, 0 }, Fluff = { c(90, 70, 70), M.SmoothPlastic, 0 }, Wing = { c(255, 130, 40), M.SmoothPlastic, 0 }, Wing2 = { c(230, 90, 30), M.SmoothPlastic, 0 }, Glow = { c(255, 150, 40), M.Neon, 0 }, Iris = { c(255, 200, 60), M.Neon, 0 } },
	Riftwhale = { Body = { c(46, 50, 130), M.SmoothPlastic, 0 }, Belly = { c(210, 200, 255), M.SmoothPlastic, 0 }, Glow = { c(255, 140, 220), M.Glass, 0.2 }, Star = { c(255, 250, 210), M.Neon, 0 }, Iris = { c(80, 140, 255), M.SmoothPlastic, 0 } },
	Shardling = { Body = { c(130, 118, 150), M.SmoothPlastic, 0 }, Crystal = { c(180, 120, 255), M.Glass, 0.05 }, Iris = { c(120, 60, 200), M.SmoothPlastic, 0 } },
	Geodillo = { Shell = { c(140, 104, 76), M.Slate, 0 }, Body = { c(214, 170, 130), M.SmoothPlastic, 0 }, Ear = { c(230, 150, 150), M.SmoothPlastic, 0 }, Crystal = { c(90, 220, 255), M.Glass, 0.05 }, Iris = { c(60, 130, 200), M.SmoothPlastic, 0 } },
	Frostkit = { Body = { c(240, 248, 255), M.SmoothPlastic, 0 }, Tail = { c(220, 236, 255), M.SmoothPlastic, 0 }, Crystal = { c(130, 210, 255), M.Glass, 0.05 }, Nose = { c(60, 70, 100), M.SmoothPlastic, 0 }, Iris = { c(60, 140, 230), M.SmoothPlastic, 0 } },
	Aurorix = { Body = { c(110, 230, 190), M.SmoothPlastic, 0 }, Head = { c(90, 210, 200), M.SmoothPlastic, 0 }, Horn = { c(255, 210, 110), M.SmoothPlastic, 0 }, Fin = { c(255, 150, 220), M.Glass, 0.3 }, Glow = { c(255, 180, 240), M.Neon, 0 }, Iris = { c(60, 160, 200), M.SmoothPlastic, 0 } },
	Wispling = { Body = { c(160, 90, 240), M.Glass, 0.15 }, Core = { c(255, 230, 255), M.Neon, 0.1 }, Iris = { c(80, 30, 140), M.SmoothPlastic, 0 } },
	Nullhound = { Body = { c(34, 26, 48), M.SmoothPlastic, 0 }, Glow = { c(200, 90, 255), M.Neon, 0 }, Tongue = { c(255, 110, 160), M.SmoothPlastic, 0 }, Iris = { c(255, 80, 180), M.Neon, 0 } },
	Eclipsar = { EyeBall = { c(240, 232, 250), M.SmoothPlastic, 0 }, Iris = { c(150, 70, 230), M.Neon, 0.1 }, Ring = { c(255, 200, 80), M.Metal, 0 }, Tentacle = { c(90, 50, 150), M.SmoothPlastic, 0 } },
	Voidfang = { Body = { c(48, 30, 80), M.SmoothPlastic, 0 }, Mane = { c(70, 44, 120), M.SmoothPlastic, 0 }, Wing = { c(80, 40, 130), M.SmoothPlastic, 0.05 }, Glow = { c(210, 110, 255), M.Neon, 0 }, Iris = { c(220, 120, 255), M.Neon, 0 } },
	Starweaver = { Body = { c(255, 200, 90), M.Metal, 0 }, Leg = { c(240, 180, 70), M.Metal, 0 }, Halo = { c(255, 240, 170), M.Neon, 0 }, Star = { c(255, 250, 200), M.Neon, 0 }, Iris = { c(90, 170, 255), M.Neon, 0 } },
	Solcub = { Body = { c(255, 200, 90), M.SmoothPlastic, 0 }, Muzzle = { c(255, 236, 190), M.SmoothPlastic, 0 }, Mane = { c(240, 96, 30), M.SmoothPlastic, 0 }, Flame = { c(255, 210, 70), M.Neon, 0.05 }, Nose = { c(110, 50, 40), M.SmoothPlastic, 0 }, Gem = { c(255, 250, 200), M.Neon, 0 }, Iris = { c(255, 140, 30), M.SmoothPlastic, 0 } },
	Riftdrake = { Body = { c(40, 170, 175), M.SmoothPlastic, 0 }, Belly = { c(255, 120, 220), M.Neon, 0.25 }, Horn = { c(170, 120, 255), M.Glass, 0.05 }, Spike = { c(170, 120, 255), M.Glass, 0.05 }, Wing = { c(230, 90, 200), M.SmoothPlastic, 0.08 }, Bone = { c(26, 110, 120), M.SmoothPlastic, 0 }, Gem = { c(255, 140, 235), M.Neon, 0 }, Nostril = { c(20, 60, 70), M.SmoothPlastic, 0 }, Iris = { c(255, 90, 200), M.Neon, 0 } },
} :: { [string]: { [string]: Paint } }

function CreatureAssets.paint(id: string, tag: string): Paint?
	local p = CreatureAssets.Palette[id]
	return (p and p[tag]) or EYES[tag]
end

return CreatureAssets
