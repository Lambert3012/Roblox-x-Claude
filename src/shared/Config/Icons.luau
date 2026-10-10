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

-- UI art cut from the Figma-generated UI kit reference (docs/referenzen) and the generated logo.
local ui = {
	close = 87846169194074,
	logo = 114235845928956,
	nav_bag = 134177924911516,
	nav_eggs = 74147157589015,
	nav_island = 100871899019897,
	nav_pets = 122881227043988,
	nav_rebirth = 90489071626116,
	nav_upgrade = 115615726240748,
	hud_coins = 110331818323782,
	hud_gems = 101877735056400,
	hud_level = 122792744948292,
	hud_quest = 73606506427003,
	hud_gear = 93165350596534,
	hud_btn_orange = 127435893461550,
	hud_btn_grey = 139844345386518,
}

local Icons = {}
for name, id in ids do
	Icons[name] = "rbxassetid://" .. id
end
for name, id in ui do
	Icons[name] = "rbxassetid://" .. id
end

return Icons
