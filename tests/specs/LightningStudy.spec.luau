-- Lightning study (client/Vfx/Effects/LightningStudy): the experimental discharge of the VFX Lab.
-- Registration, lifecycle (everything under ctx.parent and gone at the end or on stop(),
-- connections back to the baseline), Beams reused instead of recreated, graphics quality caps,
-- many discharges at once, timing of the pulses per exposure, no stand-in while a texture is
-- unpublished, and the generator's invariants (ends, sideways reach, pointed tips, early turn).
-- What it looks like is TESTE MANUAL in Studio (docs/art-production/lightning/LAB_TEST.md).
return function(T)
	local V3 = T.Vector3.new

	local function client()
		local env = T.env()
		env.boot({ ai = false })
		local player = env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		return env, player, Vfx, parent
	end

	local function study(env)
		return env.client("Vfx.Effects.LightningStudy")
	end

	local function ctxFor(parent, extra: { [string]: any }?)
		local ctx = { parent = parent, origin = V3(0, 3.5, 0), direction = V3(0, 0, 1), anchor = V3(0, 3.5, 26) }
		for key, value in extra or {} do
			ctx[key] = value
		end
		return ctx
	end

	local function count(parent, className: string?, enabledOnly: boolean?): number
		local n = 0
		for _, item in parent:GetDescendants() do
			if className == nil or item.ClassName == className then
				if not enabledOnly or item.Enabled then
					n += 1
				end
			end
		end
		return n
	end

	local function require_settings(env)
		return env.client("Vfx.Effects.LightningStudy.Settings")
	end

	-- Fills every study key with a fake id (only to see which layers would be drawn).
	local function publishAll(env)
		local textures = env.shared("Config.VfxAssets").Textures
		for index, key in require_settings(env).TEXTURES do
			textures[key] = "rbxassetid://" .. tostring(1000 + index)
		end
	end

	-- A seeded generator with Random's two methods (the spec runs outside the fake client).
	local function rngOf(seed: number)
		local state = 1000 + seed * 7919
		local function next01(): number
			state = (state * 48271) % 2147483647
			return state / 2147483647
		end
		return {
			NextNumber = function(_, min: number?, max: number?): number
				local value = next01()
				return if min and max then min + value * (max - min) else value
			end,
			NextInteger = function(_, min: number, max: number): number
				return math.min(max, min + math.floor(next01() * (max - min + 1)))
			end,
		}
	end

	T.test("registers as an experimental Fire study with its variants, not as an ability", function()
		local env, _, Vfx = client()
		local def = Vfx.get("LightningStudy")
		T.ok(def, "registered")
		T.eq(def.version, "v1")
		T.eq(def.element, "Fire")
		T.eq(def.ability, nil, "no ability: it is not a skill")
		T.eq(def.supportsTimeScale, true)
		for _, variant in { "A", "B", "C", "B-on1", "B-on3", "C-amber", "C-violet", "B-low", "C-low" } do
			T.ok(def.variants[variant], "variant " .. variant)
		end
		local textures = env.shared("Config.VfxAssets").Textures
		for _, key in require_settings(env).TEXTURES do
			T.eq(type(textures[key]), "string", "Config/VfxAssets has the key " .. key)
		end
		local published = {}
		for _, key in require_settings(env).TEXTURES do
			if textures[key] ~= "" then
				table.insert(published, textures[key])
			end
		end
		T.eq(def.assets, published, "only published ids are declared")
		local abilities = env.shared("Config.Abilities")
		T.eq(abilities.Lightning, nil, "no Lightning ability")
		T.eq(abilities.LightningStudy, nil)
	end)

	T.test("a play draws under ctx.parent and removes everything at the end", function()
		local env, _, Vfx, parent = client()
		local connections, tasks = env.world.connections, env.scheduler:pending()
		local handle = Vfx.play("LightningStudy", ctxFor(parent))
		T.eq(handle.failed, false)
		local def = Vfx.get("LightningStudy")
		T.near(handle.duration, def.duration, 1e-6)
		T.ok(parent:FindFirstChild("LightningStudy"), "one holder part")
		env.tick(10.5 / 24) -- the first pulse
		T.ok(count(parent, "Beam", true) > 0, "the discharge is drawn with Beams")
		env.tick(def.duration)
		T.eq(count(parent), 0, "nothing left")
		T.eq(env.world.connections, connections, "Heartbeat listener disconnected")
		T.eq(env.scheduler:pending(), tasks, "no task left")
		T.eq(handle.isDone(), true)
		handle.stop() -- after the end: harmless
	end)

	T.test("Beams are reused between drawings, never recreated per frame", function()
		local env, _, Vfx, parent = client()
		Vfx.play("LightningStudy/C", ctxFor(parent, { quality = "High" }))
		local seen, peak = {}, 0
		for _ = 1, 40 do
			env.tick(1 / 24)
			local holder = parent:FindFirstChild("LightningStudy")
			if not holder then
				break
			end
			local beams = 0
			for _, item in holder:GetChildren() do
				if item.ClassName == "Beam" then
					beams += 1
					seen[item] = true
				end
			end
			peak = math.max(peak, beams)
		end
		local distinct = 0
		for _ in seen do
			distinct += 1
		end
		T.ok(peak > 0)
		T.eq(distinct, peak, "every Beam ever made is still the same instance: the pool only grows to its peak")
	end)

	T.test("stop() in the middle of a pulse removes everything and may be called twice", function()
		local env, _, Vfx, parent = client()
		local connections = env.world.connections
		local handle = Vfx.play("LightningStudy/C", ctxFor(parent))
		env.tick(13.5 / 24)
		T.ok(count(parent) > 0)
		handle.stop()
		T.eq(count(parent), 0, "interrupted: nothing left")
		T.eq(env.world.connections, connections)
		handle.stop()
		env.tick(2)
		T.eq(count(parent), 0)
	end)

	T.test("Low quality draws less than High with the same drawing", function()
		local env, _, Vfx, parent = client()
		local function peakOf(quality: string): number
			local folder = env.world.Instance.new("Folder", env.find("Workspace"))
			Vfx.play("LightningStudy/C", ctxFor(folder, { quality = quality, seed = 7 }))
			local peak = 0
			for _ = 1, 24 do
				env.tick(1 / 24)
				peak = math.max(peak, count(folder, "Beam", true))
			end
			env.tick(2)
			T.eq(count(folder), 0)
			return peak
		end
		local high, low = peakOf("High"), peakOf("Low")
		T.ok(low > 0, "Low still draws the discharge")
		T.ok(low < high, `Low {low} < High {high}`)
		publishAll(env)
		Vfx.play("LightningStudy/C", ctxFor(parent, { quality = "Low" }))
		T.eq(count(parent, "PointLight"), 0, "Low: no lights")
		T.eq(count(parent, "ParticleEmitter"), 0, "Low: no sparks")
		Vfx.play("LightningStudy/C", ctxFor(parent, { quality = "High" }))
		T.eq(count(parent, "PointLight"), 2, "High: a light at the hand and one at the target")
		env.tick(2)
		T.eq(count(parent), 0)
	end)

	T.test("many discharges at once are all cleaned, with one cost line for the batch", function()
		local env, _, Vfx, parent = client()
		local connections = env.world.connections
		for index = 1, 12 do
			Vfx.play("LightningStudy/B", ctxFor(parent, { origin = V3(index * 4, 3.5, 0), anchor = V3(index * 4, 3.5, 26) }))
		end
		T.eq(#parent:GetChildren(), 12, "one holder per discharge")
		env.tick(2)
		T.eq(count(parent), 0)
		T.eq(env.world.connections, connections)
		local lines = env.logs("LIGHTNING_STUDY_COST")
		T.eq(#lines, 1, "one line when the last of the batch ends")
		T.ok(string.find(lines[1], "plays=12", 1, true), lines[1])
	end)

	T.test("pulses are separated by empty frames and last as the exposure says", function()
		local env, _, Vfx, parent = client()
		local def = Vfx.get("LightningStudy")
		local Settings = require_settings(env)
		local function frames(name: string)
			local pulses, gaps, last = {}, {}, -1
			for frame = 0, Settings.FRAMES.finish - 1 do
				local s = def.schedule(frame, Settings.EXPOSURE[name])
				if s.pulse ~= nil then
					table.insert(pulses, frame)
					last = frame
				elseif s.gap then
					table.insert(gaps, frame)
				end
			end
			return pulses, gaps, last
		end
		local pulses, gaps, last = frames("on2")
		T.eq(pulses, { 10, 11, 13, 14, 16, 17, 18, 19, 20 }, "2 + 2 + 2 frames, then 3 of break-up")
		T.eq(gaps, { 12, 15 }, "one empty frame between pulses")
		T.eq(last, 20)
		local _, _, last1 = frames("on1")
		local _, gaps3, last3 = frames("on3")
		T.eq(last1 - 10 + 1, 7, "on1: 7 frames (0.29 s)")
		T.eq(last - 10 + 1, 11, "on2: 11 frames (0.46 s)")
		T.eq(last3 - 10 + 1, 16, "on3: 16 frames (0.67 s)")
		T.eq(#gaps3, 4, "on3: two empty frames per gap")
		-- in a gap frame nothing joins hand and target
		Vfx.play("LightningStudy", ctxFor(parent, { only = { Channel = true, Secondaries = true } }))
		env.tick(12.5 / 24)
		T.eq(count(parent, "Beam", true), 0, "frame 12: no channel")
		env.tick(1 / 24)
		T.ok(count(parent, "Beam", true) > 0, "frame 13: the second pulse")
		env.tick(2)
	end)

	T.test("no stand-ins: unpublished textures draw flat silhouettes only and say so once", function()
		local env, _, Vfx, parent = client()
		local textures = env.shared("Config.VfxAssets").Textures
		for _, key in require_settings(env).TEXTURES do
			textures[key] = "" -- unpublished, whatever Config/VfxAssets holds today
		end
		Vfx.play("LightningStudy", ctxFor(parent, { quality = "High" }))
		Vfx.play("LightningStudy", ctxFor(parent, { quality = "High" }))
		T.eq(#env.logs("VFX_LOOK_NOT_READY"), 1, "said once")
		env.tick(10.5 / 24)
		T.eq(count(parent, "ImageLabel"), 0, "no flipbook layer without its texture")
		T.eq(count(parent, "ParticleEmitter"), 0, "no default sparkles")
		for _, beam in parent:GetDescendants() do
			if beam.ClassName == "Beam" then
				T.eq(beam.Texture, "", "silhouette, never another effect's texture")
			end
		end
		env.tick(2)

		publishAll(env)
		local folder = env.world.Instance.new("Folder", env.find("Workspace"))
		Vfx.play("LightningStudy", ctxFor(folder, { quality = "High" }))
		T.eq(count(folder, "ImageLabel"), 2 * 2 + 2, "two flipbooks of two layers and two glows")
		local emitter = folder:FindFirstChild("Sparks", true)
		T.ok(emitter, "sparks with their texture")
		env.tick(10.5 / 24)
		T.ok((emitter.Emitted or 0) > 0, "sparks burst on the first pulse")
		env.tick(2)
		T.eq(count(folder), 0)
	end)

	T.test("lands on the target's surface and runs arcs over the floor when there is one", function()
		local env, _, Vfx, parent = client()
		local target = env.world.makeRig("Target")
		target.Parent = env.find("Workspace")
		env.world.config.raycast = function(origin, direction, params)
			if direction.Y < -0.5 then
				return { Position = V3(origin.X, 0, origin.Z), Normal = V3(0, 1, 0) }
			end
			return { Position = V3(0, 3.5, 24), Normal = V3(0, 0, -1) }
		end
		Vfx.play("LightningStudy/C", ctxFor(parent, { model = target, only = { Impact = true }, quality = "High" }))
		local holder = parent:FindFirstChild("LightningStudy")
		local landing = holder.Target
		T.near(landing.WorldPosition.Z, 24 - 0.35, 1e-3, "on the surface, a little off it")
		Vfx.play("LightningStudy/C", ctxFor(parent, { model = target, only = { Floor = true }, quality = "High" }))
		env.tick(14.5 / 24)
		T.ok(count(parent, "Beam", true) > 0, "floor arcs")
		env.tick(2)
		T.eq(count(parent), 0)
	end)

	T.test("configure changes the defaults and refuses unknown values", function()
		local env, _, Vfx, parent = client()
		local def = study(env)
		T.eq(def.configure({ intensity = "D" }), false)
		T.eq(def.configure({ colour = "red" }), false)
		local ok, current = def.configure({ intensity = "C", exposure = "on3", palette = "amber", seed = 5 })
		T.eq(ok, true)
		T.eq(current.intensity, "C")
		T.eq(current.seed, 5)
		Vfx.play("LightningStudy", ctxFor(parent))
		env.tick(2)
		T.ok(string.find(env.logs("LIGHTNING_STUDY_COST")[1], "exposure=on3", 1, true))
		def.reset()
		local _, after = def.configure({})
		T.eq(after.intensity, "B")
		T.eq(after.seed, nil)
	end)

	T.test("timeScale 2 plays twice as fast and still cleans", function()
		local env, _, Vfx, parent = client()
		local handle = Vfx.play("LightningStudy", ctxFor(parent, { timeScale = 2 }))
		local def = Vfx.get("LightningStudy")
		T.near(handle.duration, def.duration / 2, 1e-6)
		env.tick(def.duration / 2)
		T.eq(count(parent), 0)
	end)

	T.test("the generator lands on its ends, keeps its reach, turns early and ends in points", function()
		local env = client()
		local Bolt = env.client("Vfx.Effects.LightningStudy.Bolt")
		local Settings = require_settings(env)
		local caps = Settings.QUALITY.High
		for _, name in { "A", "B", "C" } do
			local settings = Settings.INTENSITY[name]
			for run = 1, 6 do
				local a, b = V3(0, 0, 0), V3(0, 0, 26)
				local pieces = Bolt.discharge(a, b, settings, rngOf(run), caps, Settings.MAX_OFFSET)
				local main = pieces[1]
				T.eq(main.level, 0)
				T.near((main.points[1] - a).Magnitude, 0, 1e-6, "starts at the hand")
				T.near((main.points[#main.points] - b).Magnitude, 0, 1e-6, "lands on the target")
				for _, p in main.points do
					T.ok(math.sqrt(p.X * p.X + p.Y * p.Y) <= Settings.MAX_OFFSET + 1e-6, "sideways reach")
				end
				T.ok(main.points[2].Z <= 26 * 0.11, "the first stretch is short: it turns right after the hand")
				T.ok(main.halves[1] < settings.half, "thin at the hand")
				for index, piece in pieces do
					for _, half in piece.halves do
						T.ok(half >= 0, "no negative width")
					end
					if index > 1 then
						T.eq(piece.halves[#piece.halves], 0, "a branch ends in a point, never a cut")
					end
				end
				for _, piece in Bolt.smallArcs(main.points, settings, rngOf(run), 1) do
					T.eq(piece.halves[#piece.halves], 0, "small arcs end in a point")
				end
			end
		end
	end)

	T.test("knots get shoulders instead of a sharp triangle", function()
		local env = client()
		local Bolt = env.client("Vfx.Effects.LightningStudy.Bolt")
		local points = { V3(0, 0, 0), V3(0, 0, 10), V3(0, 0, 20) }
		local halves = { 0.1, 0.5, 0.1 }
		local p, h = Bolt.localize(points, halves, 1.6)
		T.eq(#p, 7, "two vertices on each side of the knot")
		T.near(h[3], 0.5 * 0.82, 1e-6, "shoulder before the knot")
		T.near(h[5], 0.5 * 0.82, 1e-6, "shoulder after the knot")
		T.near(h[2], 0.1, 1e-6, "then the thread")
		T.near((p[4] - p[3]).Magnitude, 0.5 * 1.6 * 0.35, 1e-6, "the shoulder is close to the knot")
	end)
end
