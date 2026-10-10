--!strict
-- Sound effects. IDs come from the Roblox Creator Store (verified in Studio); a missing ID simply
-- stays silent, so the game is fully playable without audio. Respects the SFX setting.

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundIds = require(ReplicatedStorage.Shared.Config.SoundIds)

local Sound = {}

local enabled = true
local musicEnabled = true
local cache: { [string]: Sound } = {}
local music: Sound? = nil

local function get(name: string): Sound?
	local def = SoundIds.sfx[name]
	if not def or def.id == "" then
		return nil
	end
	local s = cache[name]
	if not s then
		local snd = Instance.new("Sound")
		snd.Name = name
		snd.SoundId = def.id
		snd.Volume = def.volume or 0.5
		snd.Parent = SoundService
		cache[name] = snd
		s = snd
	end
	return s
end

-- Plays a one-shot. Position is accepted for future 3D use; UI-style 2D playback keeps it readable.
function Sound.play(name: string, _pos: Vector3?)
	if not enabled then
		return
	end
	local s = get(name)
	if s then
		local def = SoundIds.sfx[name]
		s.PlaybackSpeed = (def.pitch or 1) * (0.94 + math.random() * 0.12)
		SoundService:PlayLocalSound(s)
	end
end

function Sound.setEnabled(sfx: boolean, mus: boolean)
	enabled = sfx
	musicEnabled = mus
	if music then
		music.Playing = musicEnabled
	end
end

function Sound.start()
	local m = SoundIds.music
	if m and m.id ~= "" then
		local snd = Instance.new("Sound")
		snd.Name = "Music"
		snd.SoundId = m.id
		snd.Volume = m.volume or 0.25
		snd.Looped = true
		snd.Parent = SoundService
		music = snd
		snd.Playing = musicEnabled
	end
end

return Sound
