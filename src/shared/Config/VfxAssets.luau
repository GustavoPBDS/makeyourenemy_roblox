--!strict
-- Published assets used to draw and hear skills. THE ONLY FILE TO EDIT when a
-- texture, an animation or a sound is published or replaced.
--
-- "" means "not published yet": the game still runs. A missing texture falls
-- back to a built-in Roblox particle (or the layer is skipped), a missing
-- animation is not played, a missing sound is silent. Never put an id here that
-- was not published by the owner of the game.
--
-- Sources and import steps: docs/ART_PIPELINE.md (sections 6 and 12).
-- What is published and what is not: python -I -X utf8 tools/vfx/check_assets.py
-- Whether it really loads: tools/vfx/ReportVfxAssets.lua in the Studio Command Bar.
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

		-- VFX library (assets/VfxLibrary/textures/*.png; list and status in its MANIFEST.json).
		-- Drawn sheets with their colors in the file: tint them white. Not used by any
		-- effect yet: they are the proposed art of Fireball V2 (docs/art-production/fireball/).
		FireComet = "", -- fire_comet.png: 4x4 loop, body of a flying fireball
		FireKindle = "", -- fire_kindle.png: 4x4 one-shot, fire born in the palm
		FireBlast = "", -- fire_burst.png (library): 4x4 one-shot, small explosion in uneven lobes
		FlameLick = "", -- flame_lick.png: 4x4 loop, one loose tongue of flame
		SparkStreak = "", -- spark_streak.png: 2x2 variants, white: embers, sparks, grit
		-- One signature asset per visual style (docs/art-production/knowledge/<Style>.md). Not used yet.
		BoltStrike = "", -- bolt_strike.png: 2x2 one-shot, a short discharge (Lightning)
		SplashCrown = "", -- splash_crown.png: 4x4 one-shot, a splash from the side (Water)
		IceSpikes = "", -- ice_spikes.png: 4x4 one-shot, needles growing and shattering (Ice)
		DustPuff = "", -- dust_puff.png: 4x4 one-shot, white: dust, smoke or cold mist in lumps
		ShockBurst = "", -- shock_burst.png: 4x4 one-shot, white: a shock wave that breaks into arcs
		LavaSplat = "", -- lava_splat.png: 4x4 one-shot, magma sticking to a surface (Lava)
		WindCrescent = "", -- wind_crescent.png: 4x4 one-shot, white: a cut of wind, any energy slash
		LightFlash = "", -- light_flash.png: 4x4 one-shot, cross and ring of light (Light)
		DarkBlot = "", -- dark_blot.png: 4x4 loop, a living black mass (Darkness)

		-- Fireball V2 (experimental, iteration C2): assets/Fireball/v2/publish/<key>.png, layout in
		-- its manifest.json and docs/art-production/fireball/V2_ASSET_CONTRACT.md. Colors in the file.
		-- Drawn by Looks/Fireball/v2 and Looks/Burn/v2 only, which never use a stand-in: while one of
		-- the keys a stage needs is "", that stage is not drawn and VFX_LOOK_NOT_READY is logged.
		FireballV2FlightA0 = "rbxassetid://91932482599995", -- 4x4 of 256: flight seen from behind (0 deg); launch 0-2, loop 3-14
		FireballV2FlightA15 = "rbxassetid://87917588732851", -- 4x4 of 256: flight at 15 deg (7-row set only)
		FireballV2FlightA32 = "rbxassetid://128856967488064", -- 4x4 of 256: flight at 32 deg (7-row set only)
		FireballV2FlightA45 = "rbxassetid://114772693704776", -- 4x4 of 256: flight at 45 deg (5-row set only)
		FireballV2FlightA55 = "rbxassetid://114649376440990", -- 4x4 of 256: flight at 55 deg (7-row set only)
		FireballV2FlightA90 = "rbxassetid://133733449198283", -- 4x4 of 256: flight from the side (90 deg)
		FireballV2FlightA135 = "rbxassetid://81608160982740", -- 4x4 of 256: flight at 135 deg
		FireballV2FlightA165 = "rbxassetid://99555382867859", -- 4x4 of 256: flight at 165 deg (7-row set only)
		FireballV2FlightA180 = "rbxassetid://131877790728027", -- 4x4 of 256: flight from the front (180 deg; 5-row set only)
		FireballV2FlightAtlas5 = "rbxassetid://79812708457777", -- 8x8 of 128: compact 5-row flight (Low quality)
		FireballV2Hand = "rbxassetid://99163936328357", -- 4x4 of 256: charge in the palm (0-7) and residue (8-13)
		FireballV2ImpactA0 = "rbxassetid://130316153220142", -- 4x4 of 256: impact seen from the front of the surface (0-11, one shot)
		FireballV2ImpactA45 = "rbxassetid://112593607532766", -- 4x4 of 256: impact at 45 deg to the surface
		FireballV2ImpactA90 = "rbxassetid://137854804678599", -- 4x4 of 256: impact from the side of the surface
		FireballV2BurnLoop = "rbxassetid://78055451696214", -- 4x4 of 256: fire clinging to the target, loop 0-11 and end 12-15
		FireballV2BurnLick = "rbxassetid://119406175081952", -- 4x4 of 256: loose tongue near the clinging fire (OneShot particle)
		FireballV2Trail = "rbxassetid://78042040786192", -- 512x128: ribbon of the two helix Trails (TextureMode Stretch)
		FireballV2Fragment = "rbxassetid://129423824376446", -- 2x2 of 128: torn fragment (particle)

		-- Lightning study (experimental, VFX Lab only; not a skill): assets/Lightning/publish/<key>.png,
		-- layout in its manifest.json and docs/art-production/lightning/LAB_TEST.md. Drawn only by
		-- Effects/LightningStudy, which never uses a stand-in (VFX_LOOK_NOT_READY while one is "").
		LightningStudyBand = "rbxassetid://137227589117599", -- 512x128, white body + dark sawtooth contour; Beam Wrap, tinted by the palette
		LightningStudyCore = "rbxassetid://117756274333713", -- 512x64, white core; Beam Wrap, never tinted
		LightningStudyCrackle = "rbxassetid://93221227516410", -- 4x4 of 256: the charge's fragments, rim layer (tinted)
		LightningStudyCrackleCore = "rbxassetid://89966693881705", -- 4x4 of 256: the same cells, white core layer
		LightningStudyShards = "rbxassetid://140418333950998", -- 4x4 of 256: the impact's wedges and shards (cells 0-5), rim layer (tinted)
		LightningStudyShardsCore = "rbxassetid://103810054099665", -- 4x4 of 256: the same cells, white core layer
		LightningStudySpark = "rbxassetid://137937747782739", -- 32x128: straight spark (particle, VelocityParallel)
		LightningStudyGlow = "rbxassetid://119118805772846", -- 256x256: soft white radial glow (tinted, low opacity)

		-- Water library V1 (experimental, iteration 2b; content branch): assets/Water/v1/publish/<key>.png,
		-- layout in assets/Water/v1/publish/manifest.json, contract docs/art-production/water/V1_ASSET_CONTRACT.md.
		-- ONE library for every Water look (kit src/client/Vfx/Water): A/B/C and H1/H2 share these images.
		-- Empty = not published yet: the kit draws nothing for that layer (no stand-in). Never invent ids.
		WaterFlow1 = "rbxassetid://76692673825667", -- 1024x192 strip: body of a current, drawing 1 of 4 (Trail Stretch, head at U 0)
		WaterFlow2 = "rbxassetid://84356646776912", -- drawing 2 of 4
		WaterFlow3 = "rbxassetid://94148845646344", -- drawing 3 of 4
		WaterFlow4 = "rbxassetid://127864825816370", -- drawing 4 of 4
		WaterFilm = "rbxassetid://113841773454962", -- 1024x128 strip: thin film wound around the body
		WaterCurl = "rbxassetid://100717420371116", -- 512x128 tiling strip: crest over the head, water winding up in the hand
		WaterCrest = "rbxassetid://103899703537930", -- 1024x224 strip: wave crest standing on a wide current (C)
		WaterSheet1 = "rbxassetid://134260305914991", -- 512x160: impact sheet, intact (Beam, root at U 0)
		WaterSheet2 = "rbxassetid://117155956888238", -- impact sheet with slits opening
		WaterSheet3 = "rbxassetid://98974745113566", -- impact sheet torn
		WaterJets = "rbxassetid://121167529003039", -- 4x4 of 256: jets thrown out of a contact and up from the floor
		WaterPuddle = "rbxassetid://113177408030374", -- 4x4 of 256: puddle from above, spreads, retracts, splits
		WaterDropMoving = "rbxassetid://85429288763908", -- 128: fast drop, head at +x
		WaterDropRound = "rbxassetid://92033329823317", -- 128: slow or falling drop (healing tints it turquoise)
		WaterPiece = "rbxassetid://94061456775222", -- 128: torn piece of film
		WaterFoam = "rbxassetid://109723258485401", -- 256: irregular foam mass
		HealFlow1 = "rbxassetid://128520197681917", -- 1024x128 strip: healing current, drawing 1 of 4
		HealFlow2 = "rbxassetid://86998721838359", -- drawing 2 of 4
		HealFlow3 = "rbxassetid://94000201032073", -- drawing 3 of 4
		HealFlow4 = "rbxassetid://126279091005052", -- drawing 4 of 4
		HealPuddle = "rbxassetid://86859757911606", -- 4x4 of 256: water gathering at the feet
		HealGlint = "rbxassetid://96500469152178", -- 256x64 strip: H2 closing reflection

		-- Earth kit, study V1 (experimental, VFX Lab only; not a skill): assets/Earth/publish/<key>.png, layout
		-- in its manifest.json. The rock meshes are not ids: EarthRocks.glb imported into
		-- ReplicatedStorage.Assets.Vfx.Earth. Empty = not published: the kit draws plain silhouettes and says so.
		EarthRock = "rbxassetid://127304317287524", -- 1024 atlas: TextureID of every Earth rock mesh, straight alpha over the part Color
		EarthDust = "rbxassetid://79164555904751", -- 4x4 of 256 OneShot: dust lumps in two tones (white mask, tinted)
		EarthChips = "rbxassetid://136709501445542", -- 2x2 of 128 Random: small angular chips (grey mask, tinted)
		EarthCrack = "rbxassetid://79999276070936", -- 512: radial crack, colours baked (Decal)
		-- Ice library V1 (experimental; content branch): assets/Ice/v1/publish/<key>.png, manifest.json there;
		-- ids file tools/vfx/ids/IceV1.txt. Empty = not published: the Ice kit draws that layer as nothing.
		IceShard = "rbxassetid://108205431716541", -- 256x256, 2x2 cells: four angular fragments (particle, random cell held)
		IceMist = "rbxassetid://101406190864136", -- 256x256: cold mist in round lobes, two tones
		IceFrost = "rbxassetid://114779396663960", -- 1024x1024: frost patch seen from above (flat particle, grows in steps)
		IceCrack1 = "rbxassetid://94579088808873", -- 512x512: first crack drawing (Decal on crystal faces)
		IceCrack2 = "rbxassetid://133414529456670", -- 512x512: second, denser crack drawing (crystal faces and the cracked ground)
		IceGlint = "rbxassetid://86341488808269", -- 128x128: four-point star on a facet tip
		IceStreak = "rbxassetid://105849851354542", -- 512x64 strip: the lance's cold streak (Trail, Stretch; U 0 = head)
		-- Lava kit, study V1 (experimental, VFX Lab only; a visual branch of Earth, not a skill):
		-- assets/Lava/publish/<key>.png, manifest.json there; ids file tools/vfx/ids/LavaStudy.txt. No new mesh:
		-- the Earth rocks. Empty = not published: that layer is not drawn and the kit says VFX_LAVA_NOT_READY.
		LavaRock = "rbxassetid://108021920188404", -- 1024 atlas, Earth UV layout: TextureID of the Lava rocks, opaque crust, fissures see-through to the part Color
		LavaPool = "rbxassetid://78856698885087", -- 4x4 of 256 OneShot: a lobe of lava from above cooling to crust (flat particle), colours baked
		LavaSplash = "rbxassetid://96824270948495", -- 4x4 of 256 OneShot: thick magma clumps (crown of tongues and drops), colours baked
		LavaCrack = "rbxassetid://86913388492069", -- 512: glowing radial crack (flat particle), colours baked
		-- Wind library V1 (experimental; content branch): assets/Wind/v1/publish/<key>.png, manifest.json there;
		-- ids file tools/vfx/ids/WindV1.txt. Empty = not published: the Wind kit draws that layer as nothing.
		-- The kit also reuses LightningStudySpark (streaks), EarthDust and EarthChips (dust, debris).
		WindStrands = "rbxassetid://74457332790769", -- 512x64 tiling strip: broken white strands with sharp ends (Beam Wrap; Trail Stretch)
		WindBand = "rbxassetid://123235370830947", -- 512x128 tiling strip: pale band, bright outer edge, torn serrated inner edge
		-- Light study V1 (experimental; gameplay branch): assets/Light/publish/<key>.png, manifest.json there; ids
		-- file tools/vfx/ids/LightStudy.txt. Empty = not published: the Light kit draws that layer as nothing.
		-- The kit also reuses IceGlint (sparkles, tinted pale yellow). Tones are baked (white / pale / gold / amber).
		LightStar = "rbxassetid://76535793922698", -- 4x4 of 256 OneShot: four-point star opening in 1 drawing, holding, closing by thinning (facing)
		LightRay = "rbxassetid://117110080747170", -- 512x64 tiling strip: thin ray, white core, gold and amber edges (Beam Wrap)
		LightBeam = "rbxassetid://112160097530271", -- 512x128 tiling strip: beam body, white core with lens nodes, pale filaments, wrapped highlights
		LightRing = "rbxassetid://71087471756547", -- 4x4 of 256 OneShot: thin ring with a refraction line breaking into arcs (flat or facing)
		-- Blue Fire study V1 (experimental, a visual variation of Fire; gameplay branch): assets/BlueFire/publish/
		-- <key>.png, manifest.json there; ids file tools/vfx/ids/BlueFireStudy.txt. Empty = not published: the Blue
		-- Fire kit draws that layer as nothing. Reuses EarthChips (fragments) and EarthDust (soot), tinted.
		BlueFireFlight = "rbxassetid://106535712940698", -- 8x8 of 128: flight body impostor, rows 0/45/90/135/180 x 12 drawings on 1s (Packed)
		BlueFireTongue = "rbxassetid://89775987172727", -- 4x4 of 256 OneShot: a tongue born white-hot, licking, cooling (VelocityParallel)
		BlueFireBurst = "rbxassetid://78374960455567", -- 4x4 of 256 OneShot: squeeze, three masses expanding, tearing, cooling to a cyan rim
		BlueFireTrail = "rbxassetid://77912956752485", -- 512x128: combustion ribbon for the helix Trails (TextureMode Stretch)
		-- Darkness library V1 (experimental; content branch): assets/Darkness/v1/publish/<key>.png, manifest.json
		-- there; ids file tools/vfx/ids/DarknessV1.txt. Empty = not published: the Darkness kit draws that layer as
		-- nothing. The kit also reuses LightningStudySpark (dark suction lines).
		DarknessMass = "rbxassetid://71244805817701", -- 1024, 4x4 of 256: 5 torn lobes x (dilated rim, body band, eroded core), white masks (ImageLabel cells)
		DarknessTendril = "rbxassetid://138419461395603", -- 64x128: profile across a tendril (core, band, rim), the same along it; colours baked (Beam)
		DarknessFleck = "rbxassetid://120348368082455", -- 256, 2x2 of 128: dark fragments with a thin rim, colours baked (particle, one shape held)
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
