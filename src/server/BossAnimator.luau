-- Plays idle/walk on a boss rig from the server (NPCs do not run the player
-- Animate script). Animations come from the rig's own "Animate" object when it
-- has one, otherwise from the family defaults (Config/BodyFamilies).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Shared.Log)

local MODULE = "BossAnimator"
local FADE_TIME = 0.2
local WALK_SPEED_THRESHOLD = 0.5

local BossAnimator = {}

-- Animation stored in the rig as Animate.<name>.<Animation>, if present.
local function findRigAnimation(model: Model, name: string): Animation?
	local animate = model:FindFirstChild("Animate")
	local group = animate and animate:FindFirstChild(name)
	return group and group:FindFirstChildOfClass("Animation")
end

-- The model must already be in Workspace. Returns the connection to disconnect
-- on cleanup; tracks are destroyed together with the model.
function BossAnimator.start(model: Model, humanoid: Humanoid, defaults: { [string]: string }?): RBXScriptConnection
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local tracks: { [string]: AnimationTrack } = {}
	for _, name in { "idle", "walk" } do
		local animation = findRigAnimation(model, name)
		if not animation and defaults and defaults[name] then
			animation = Instance.new("Animation")
			animation.AnimationId = defaults[name]
		end
		if animation then
			local ok, track = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok then
				tracks[name] = track
			else
				Log.warn("BOSS_ANIMATION_LOAD_FAILED", MODULE, { animation = name, reason = tostring(track) })
			end
		end
	end

	local current: AnimationTrack? = nil
	local function play(name: string)
		local track = tracks[name]
		if track == current then
			return
		end
		if current then
			current:Stop(FADE_TIME)
		end
		current = track
		if track then
			track:Play(FADE_TIME)
		end
	end

	play("idle")
	return humanoid.Running:Connect(function(speed: number)
		play(if speed > WALK_SPEED_THRESHOLD then "walk" else "idle")
	end)
end

return BossAnimator
