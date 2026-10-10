--!strict
-- Sound asset IDs. Only IDs verified to exist in the Roblox Creator Store go here; empty = silent.

return {
	sfx = {
		Hit = { id = "", volume = 0.4 },
		Break = { id = "", volume = 0.5 },
		Collect = { id = "", volume = 0.35 },
		Sell = { id = "", volume = 0.5 },
		EggOpen = { id = "", volume = 0.6 },
		Reveal = { id = "", volume = 0.6 },
		Upgrade = { id = "", volume = 0.5 },
		Unlock = { id = "", volume = 0.6 },
		Rebirth = { id = "", volume = 0.6 },
		RiftStart = { id = "", volume = 0.6 },
		Deliver = { id = "", volume = 0.6 },
		Click = { id = "", volume = 0.3 },
	},
	music = { id = "", volume = 0.2 },
} :: { sfx: { [string]: { id: string, volume: number?, pitch: number? } }, music: { id: string, volume: number? } }
