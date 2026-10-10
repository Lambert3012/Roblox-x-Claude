--!strict
-- UI icons rendered in Blender (tools/blender/render_icons.py -> assets/icons) and uploaded via Open Cloud.

local ids = {
	auto = 103247942624690,
	bag = 103564035173327,
	coin = 84014067030112,
	egg = 131869748922737,
	gem = 70615917474053,
	home = 76588695937121,
	island = 71561481076485,
	lock = 102004676941676,
	pet = 98115079075449,
	quest = 86002989569861,
	rebirth = 75919955231474,
	settings = 72159404487978,
	star = 111534632688002,
	upgrade = 133472853426345,
}

local Icons = {}
for name, id in ids do
	Icons[name] = "rbxassetid://" .. id
end

return Icons
