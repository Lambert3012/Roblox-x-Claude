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
	zone_Caverns = 95514630664689,
	zone_Void = 127714784003524,
}

-- creature portraits (Figma AI concept sheets docs/referenzen/creatures_*.png, cut in assets/creatures)
local portraits = {
	Aurorix = 119378703142656,
	Eclipsar = 104581961339587,
	Frostkit = 112069545646010,
	Geodillo = 100162312645023,
	Lumipup = 129453548308084,
	Magmoth = 75162946228598,
	Mossling = 99326337357070,
	Nullhound = 119196002003519,
	Pebblit = 126775460349868,
	Prismantis = 113958597274550,
	Riftwhale = 114025092053664,
	Shardling = 104356232582936,
	Starweaver = 83905200525865,
	Voidfang = 134572675666295,
	Voltkit = 102569025495516,
	Wispling = 73509866059283,
	Solcub = 84393514463543,
	Riftdrake = 88264726615583,
}

local Icons = {}
Icons.Portrait = {} :: { [string]: string }
for name, id in portraits do
	Icons.Portrait[name] = "rbxassetid://" .. id
end
for name, id in ids do
	Icons[name] = "rbxassetid://" .. id
end
for name, id in ui do
	Icons[name] = "rbxassetid://" .. id
end

return Icons
