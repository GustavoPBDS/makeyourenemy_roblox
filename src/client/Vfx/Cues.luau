-- Sound and animation cues: the two things that must start at the same moment
-- as an effect. Both are no-ops while the asset is not published
-- (Config/VfxAssets), so a look calls them unconditionally.
--
--   Cues.sound(group, name, where)       where: a BasePart / Attachment to follow, or a position
--   Cues.animate(character, name)        -> AnimationTrack or nil (plays on the Animator)
--
-- Timing contract: every moment of a skill is announced by the server
-- (SkillCast, SkillProjectile, SkillImpact, BossStatus). Effects, sounds and the
-- animation all start from those announcements, never from each other, so they
-- cannot drift apart. Animation markers are for details inside one animation.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig")).Vfx
local Library = require(script.Parent.Library)
local Particles = require(script.Parent.Particles)

local FALLBACK_SOUND_TIME = 4 -- seconds a one-shot sound is kept when its length is not known yet

local Cues = {}
local tracks: { [Animator]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

-- Plays the cue and returns the Sound (nil while it has no id). A looped sound
-- lives until its parent is destroyed; a one-shot removes itself.
function Cues.sound(group: string, name: string, where: Instance | Vector3): Sound?
	local cue = Library.sound(group, name)
	if not cue then
		return nil
	end
	local parent: Instance
	local owned = typeof(where) == "Vector3"
	if owned then
		parent = Particles.holder(where :: Vector3, "Sound")
	else
		parent = where :: Instance
	end
	local sound = Instance.new("Sound")
	sound.SoundId = cue.id
	sound.Volume = cue.volume or 1
	sound.PlaybackSpeed = cue.speed or 1
	sound.Looped = cue.looped == true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = Rules.SoundMinDistance
	sound.RollOffMaxDistance = Rules.SoundMaxDistance
	sound.Parent = parent
	sound:Play()
	if not sound.Looped then
		local target = if owned then parent else sound
		sound.Ended:Once(function()
			target:Destroy()
		end)
		Debris:AddItem(target, FALLBACK_SOUND_TIME) -- in case it never loads
	end
	return sound
end

-- Plays a published animation (or its Studio preview) on the character.
-- Tracks are loaded once per character. Returns nil if there is nothing to play.
function Cues.animate(character: Model, name: string, fadeTime: number?): AnimationTrack?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local loaded = tracks[animator]
	if not loaded then
		loaded = {}
		tracks[animator] = loaded
	end
	local track = loaded[name]
	if not track then
		local id = Library.animation(name)
		if not id then
			return nil
		end
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		track = animator:LoadAnimation(animation)
		track.Priority = Enum.AnimationPriority.Action
		track.Looped = false
		loaded[name] = track
	end
	track:Play(fadeTime or 0.08)
	return track
end

return Cues
