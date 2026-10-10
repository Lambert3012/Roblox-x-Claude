--!strict
-- Weighted pick for egg results. `r` is a number in [0, 100). Server passes Random:NextNumber(0, 100).

local Roll = {}

function Roll.pick(chances: { { id: string, chance: number } }, r: number): string
	local acc = 0
	for _, entry in chances do
		acc += entry.chance
		if r < acc then
			return entry.id
		end
	end
	return chances[#chances].id -- float rounding safety: last entry
end

function Roll.total(chances: { { id: string, chance: number } }): number
	local sum = 0
	for _, entry in chances do
		sum += entry.chance
	end
	return sum
end

return Roll
