--!strict
-- Procedural VFX textures (tools/vfx/make_vfx.py -> assets/vfx/*.png), white + alpha, tinted in game.

local ids: { [string]: number } = {
	glow = 138497513215329,
	spark = 101404593016692,
	ring = 108345142944750,
	shockwave = 123906618856063,
	bolt = 105917612196489,
	smoke = 85921491456962,
	slash = 121871013213999,
	trail = 123184440948242,
	flame = 74860989164733,
	rune = 70798933388610,
}

local out: { [string]: string } = {}
for k, v in ids do
	out[k] = `rbxassetid://{v}`
end
return out
