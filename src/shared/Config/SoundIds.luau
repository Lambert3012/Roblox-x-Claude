--!strict
-- Sound asset IDs from the Roblox Creator Store, each verified to load in Studio (2026-10-10/11).
-- Empty id = silent; the game is fully playable without audio.

return {
	sfx = {
		Hit = { id = "rbxassetid://130679953063646", volume = 0.45 },
		Break = { id = "rbxassetid://118987440163311", volume = 0.45 },
		Collect = { id = "rbxassetid://135483737426662", volume = 0.3, pitch = 1.25 },
		Sell = { id = "rbxassetid://133570405319995", volume = 0.55 },
		EggOpen = { id = "rbxassetid://119620526223720", volume = 0.5 },
		Reveal = { id = "rbxassetid://128460880879263", volume = 0.6 },
		Upgrade = { id = "rbxassetid://134821092416328", volume = 0.5 },
		LevelUp = { id = "rbxassetid://112485797063762", volume = 0.6 },
		Unlock = { id = "rbxassetid://134821092416328", volume = 0.55, pitch = 0.85 },
		Rebirth = { id = "rbxassetid://128460880879263", volume = 0.6, pitch = 0.8 },
		RiftStart = { id = "rbxassetid://9045751375", volume = 0.5 },
		Deliver = { id = "rbxassetid://9067124098", volume = 0.55 },
		Crit = { id = "rbxassetid://130679953063646", volume = 0.6, pitch = 0.7 },
		Click = { id = "rbxassetid://17779566040", volume = 0.35 },
		-- Rift Dive (Pro Sound Effects, verified 2026-10-11)
		MobGrowl = { id = "rbxassetid://9113973119", volume = 0.4, pitch = 1.6 },
		BossRoar = { id = "rbxassetid://9113980319", volume = 0.65, pitch = 0.9 },
		RockImpact = { id = "rbxassetid://9118588165", volume = 0.5 },
		Rumble = { id = "rbxassetid://9118692384", volume = 0.45, pitch = 0.7 },
		-- creature powers
		PowerCast = { id = "rbxassetid://9045751375", volume = 0.4, pitch = 1.5 },
		PowerBoom = { id = "rbxassetid://9118588165", volume = 0.55, pitch = 0.8 },
		PowerZap = { id = "rbxassetid://130679953063646", volume = 0.5, pitch = 1.8 },
		PowerHeal = { id = "rbxassetid://112485797063762", volume = 0.45, pitch = 1.3 },
		PowerShield = { id = "rbxassetid://134821092416328", volume = 0.5, pitch = 0.7 },
		PowerDash = { id = "rbxassetid://17779566040", volume = 0.5, pitch = 0.6 },
		PowerReady = { id = "rbxassetid://17779566040", volume = 0.2, pitch = 1.6 },
	},
	music = { id = "rbxassetid://140160840016693", volume = 0.18 },
	-- Rift Dive tracks (APM Music, verified 2026-10-11): a driving drone in the caves, drums for bosses
	tracks = {
		dive = { id = "rbxassetid://1843818551", volume = 0.3 },
		boss = { id = "rbxassetid://9048244794", volume = 0.32 },
	},
	-- looping cave drips under the dive music (Pro Sound Effects)
	ambience = { cave = { id = "rbxassetid://9120505297", volume = 0.35 } },
} :: {
	sfx: { [string]: { id: string, volume: number?, pitch: number? } },
	music: { id: string, volume: number? },
	tracks: { [string]: { id: string, volume: number? } },
	ambience: { [string]: { id: string, volume: number? } },
}
