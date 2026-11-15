--!strict
-- Published assets used to draw and hear skills. THE ONLY FILE TO EDIT when a
-- texture, an animation or a sound is published or replaced.
--
-- "" means "not published yet": the game still runs. A missing texture falls
-- back to a built-in Roblox particle (or the layer is skipped), a missing
-- animation is not played, a missing sound is silent. Never put an id here that
-- was not published by the owner of the game.
--
-- Sources and import steps: docs/ART_PIPELINE.md.
return {
	-- Particle textures (assets/Fireball/textures/*.png). White on transparent:
	-- the color comes from each effect.
	Textures = {
		FlameSheet = "", -- flame_sheet.png: 4x4 flipbook of a burning tongue of fire
		Ember = "", -- ember.png: one spark
		Smoke = "", -- smoke_sheet.png: 2x2 sheet of smoke puffs
		Glow = "", -- glow.png: soft round glow (hot core, flashes)
		ShockRing = "", -- shock_ring.png: broken ring of an impact wave
		FlameTrail = "", -- flame_trail.png: streaks for Trails (tiles along its length)
		FireBurst = "", -- fire_burst.png: radial burst of an explosion
	},

	-- Animations (sources in assets/Fireball/animation, built in Studio by tools/animations/*.lua).
	Animations = {
		FireballCast = "", -- R15. Marker "Release" at Abilities.Fireball.castTime
	},

	-- Sounds, by skill (or status) and moment. Each cue: id, volume (0..1+),
	-- speed (pitch), looped (optional). Where each one plays:
	--   Charge   on the caster's hand when the cast starts (lasts castTime)
	--   Launch   at the hand when the sphere leaves it
	--   Impact   where the sphere bursts ("Hit" and "Surface", not when it burns out)
	--   Loop     on the burning enemy while the status lasts
	Sounds = {
		Fireball = {
			Charge = { id = "", volume = 0.6, speed = 1 },
			Launch = { id = "", volume = 0.8, speed = 1 },
			Impact = { id = "", volume = 1, speed = 1 },
		},
		Burn = {
			Loop = { id = "", volume = 0.35, speed = 1, looped = true },
		},
	},
}
