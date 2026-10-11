--!strict
-- Sound effects. IDs come from the Roblox Creator Store (verified in Studio); a missing ID simply
-- stays silent, so the game is fully playable without audio. Respects the SFX setting.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundIds = require(ReplicatedStorage.Shared.Config.SoundIds)

local Sound = {}

local enabled = true
local musicEnabled = true
local cache: { [string]: Sound } = {}
local music: Sound? = nil
local tracks: { [string]: Sound } = {}
local current = "main"
local ambience: Sound? = nil
local ambienceOn = false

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

local function trackSound(name: string): Sound?
	if name == "main" then
		return music
	end
	local def = SoundIds.tracks[name]
	if not def or def.id == "" then
		return nil
	end
	local s = tracks[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = "Music_" .. name
		s.SoundId = def.id
		s.Looped = true
		s.Volume = 0
		s:SetAttribute("Target", def.volume or 0.3)
		s.Parent = SoundService
		tracks[name] = s
	end
	return s
end

local function fadeTo(s: Sound, volume: number, t: number, stopAfter: boolean)
	local tw = TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Sine), { Volume = volume })
	tw:Play()
	if stopAfter then
		tw.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and s.Volume <= 0.001 then
				s.Playing = false
			end
		end)
	end
end

-- Crossfades the background music: "main" (islands), "dive", "boss".
function Sound.setMusic(name: string)
	if name == current then
		return
	end
	local old = trackSound(current)
	current = name
	if old then
		fadeTo(old, 0, 1.2, true)
	end
	local new = trackSound(name)
	if new and musicEnabled then
		if not new.Playing then
			new.Volume = 0
			new.Playing = true
		end
		local target = if name == "main" then (SoundIds.music.volume or 0.18) else (new:GetAttribute("Target") :: number)
		fadeTo(new, target, 1.5, false)
	end
end

-- Playback speed of the dive/boss tracks (faster + higher while the cave collapses).
local tempo = 1
function Sound.setTempo(speed: number)
	if speed == tempo then
		return
	end
	tempo = speed
	for _, s in tracks do
		TweenService:Create(s, TweenInfo.new(0.8, Enum.EasingStyle.Sine), { PlaybackSpeed = speed }):Play()
	end
end

-- Looping cave ambience under the dive music.
function Sound.setAmbience(on: boolean)
	ambienceOn = on
	local def = SoundIds.ambience.cave
	if not ambience and def and def.id ~= "" then
		local s = Instance.new("Sound")
		s.Name = "Ambience"
		s.SoundId = def.id
		s.Looped = true
		s.Volume = 0
		s.Parent = SoundService
		ambience = s
	end
	local s = ambience
	if s then
		if on and enabled then
			s.Playing = true
			fadeTo(s, def.volume or 0.35, 1.5, false)
		else
			fadeTo(s, 0, 1, true)
		end
	end
end

function Sound.setEnabled(sfx: boolean, mus: boolean)
	enabled = sfx
	musicEnabled = mus
	local active = trackSound(current)
	if active then
		active.Playing = musicEnabled
		if musicEnabled then
			active.Volume = if current == "main" then (SoundIds.music.volume or 0.18) else (active:GetAttribute("Target") :: number)
		end
	end
	if ambience then
		ambience.Playing = enabled and ambienceOn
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
