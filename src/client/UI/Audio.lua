-- Plays the sounds in shared/Sounds.lua through one SoundGroup whose volume is the
-- player's Master × SFX setting (data.settings, or the value just set in Settings).
--   Audio.Play("orderDing")                       -- throttled: once per 0.2s per sound
--   Audio.Play("payout", { volume = 1.2, pitch = 0.95 })
--   Audio.SetLocal(master, sfx)                   -- applied right away while the server saves it
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local ClientState = require(script.Parent.ClientState)

local MIN_GAP = 0.2 -- seconds between two plays of the same sound (no spam from batched orders)

local Audio = {}
local group = Instance.new("SoundGroup")
group.Name = "SFX"
group.Parent = SoundService

local templates = {}
for name, def in pairs(Sounds) do
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. tostring(def.id)
	s.Volume = def.volume or 0.5
	s.SoundGroup = group
	s.Parent = group
	templates[name] = s
end
task.spawn(function()
	local list = {}
	for _, s in pairs(templates) do table.insert(list, s) end
	pcall(function() ContentProvider:PreloadAsync(list) end)
end)

local localVolume = nil -- { master, sfx } set from Settings before the server confirms

function Audio.Volumes()
	if localVolume then return localVolume[1], localVolume[2] end
	local settings = ClientState.data and ClientState.data.settings
	return (settings and settings.master) or 1, (settings and settings.sfx) or 1
end

local function applyVolume()
	local master, sfx = Audio.Volumes()
	group.Volume = master * sfx
end

function Audio.SetLocal(master, sfx)
	localVolume = { master, sfx }
	applyVolume()
end

ClientState.Changed.Event:Connect(function(data)
	-- Once the server has what we set, follow the saved value again
	local s = data.settings
	if localVolume and s and math.abs(s.master - localVolume[1]) < 1e-3 and math.abs(s.sfx - localVolume[2]) < 1e-3 then
		localVolume = nil
	end
	applyVolume()
end)
applyVolume()

local lastPlayed = {}

function Audio.Play(name, options)
	local template = templates[name]
	if not template then return end
	local now = os.clock()
	if now - (lastPlayed[name] or 0) < MIN_GAP then return end
	lastPlayed[name] = now
	if group.Volume <= 0 then return end
	local s = template:Clone()
	s.Volume = template.Volume * (options and options.volume or 1)
	s.PlaybackSpeed = (Sounds[name].pitch or 1) * (options and options.pitch or 1)
	s.Parent = group
	s.Ended:Connect(function() s:Destroy() end)
	s:Play()
	task.delay(10, function() if s.Parent then s:Destroy() end end) -- in case Ended never fires
	for _, layer in ipairs(Sounds[name].layers or {}) do
		Audio.Play(layer, options)
	end
end

return Audio
