--!strict
-- Nature kit shared from the Starfall Farm project (StarfallFarm/tools/blender/nature_kit.py),
-- uploaded to the same account, so InsertService can load it here too. Open Cloud asset ids.
-- `texture`: separately uploaded PNG (FBX-embedded textures lose alpha). Parts named *_Crown or the
-- card mesh get the texture plus Transparency 0.02, which enables alpha on MeshPart textures.
export type Entry = { model: number, texture: number?, color: Color3? }

local Assets: { [string]: Entry } = {
	TreeA = { model = 107887673121391, texture = 107539994863694 },
	TreeB = { model = 102133177713893, texture = 77221872183615 },
	TreeC = { model = 90243491954734, texture = 104007152681084 },
	Bush = { model = 92446304605416, texture = 107539994863694 },
	FlowersWarm = { model = 138356848088010, texture = 139158855150974 },
	FlowersCool = { model = 115029776436731, texture = 140674430290977 },
	Grass = { model = 82391821761695, texture = 100043208452513 },
	RockA = { model = 81177223345721, color = Color3.fromRGB(176, 158, 150) },
	RockB = { model = 101740572889010, color = Color3.fromRGB(160, 146, 156) },
	-- Landmarks (tools/blender/giants_kit.py): world trees and the glowing Sky Branch. *_Glow parts become Neon.
	GiantTreeA = { model = 90656191643217, texture = 107539994863694 },
	GiantTreeB = { model = 74905552623029, texture = 104007152681084 },
	SkyBranch = { model = 104917990375839 },
	Starstone = { model = 131101047594017 },
	-- Kenney Pirate Kit props (CC0, embedded palette texture survives the FBX import).
	Barrel = { model = 103113821901411 },
	Crate = { model = 138398950422167 },
	CrateBottles = { model = 79629541723071 },
	Chest = { model = 77455204369243 },
	Shovel = { model = 82812832984871 },
	Pennant = { model = 102761744238599 },
	Rowboat = { model = 114083180095353 },
	Planks = { model = 115987478019183 },
}

return Assets
