-- Wind kit: the three studies, composed from WindRibbon (tapered camera-facing polylines) and WindFx (streaks,
-- concentration lines, dust, debris, trails). Each play runs on one timeline, a job of the shared kit driver.
-- Rhythm (knowledge/Wind.md): no own anticipation, appears already fast, opens in 2 drawings, travels, splits
-- at the contact, thins out by the tips; the vortex grows, turns, then dissipates by stretching.
--   Scenes[kind](play) -> seconds    play: parent, scope, preset, tier, rng, origin, aim, target, raycast
--   Scenes.estimate(preset) -> seconds
--   Scenes.driver                    the shared heartbeat (Vfx/KitDriver)
local KitDriver = require(script.Parent.Parent.KitDriver)
local Particles = require(script.Parent.Parent.Particles)
local Ribbon = require(script.Parent.WindRibbon)
local Fx = require(script.Parent.WindFx)

local Scenes = {}

local driver = KitDriver.new()
Scenes.driver = driver

local FLOOR_PROBE = 40
local ROOT_HEIGHT = 3
local TARGET_DEPTH = 1 -- a projectile stops this far before the target's centre
local PARTICLE_TAIL = 0.6 -- the last particles die out after the last drawing

local function stepped(t: number, steps: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return math.ceil(t * steps) / steps
end

local function tangent(normal: Vector3): (Vector3, Vector3)
	local reference = if math.abs(normal.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local u = normal:Cross(reference).Unit
	return u, normal:Cross(u).Unit
end

local function count(n: number, share: number): number
	return math.max(1, math.floor(n * share + 0.5))
end

local function timeline(play: any)
	local tl = { clock = 0, events = {}, jobs = {}, ribbons = {} }

	function tl.at(time: number, fn: () -> ())
		table.insert(tl.events, { time = time, fn = fn })
	end

	-- fn(clock, dt) -> true when finished
	function tl.every(fn: (number, number) -> boolean)
		table.insert(tl.jobs, fn)
	end

	function tl.ribbon(holder: BasePart, spec: { [string]: any }): any
		Fx.ready(spec.texture) -- an unpublished strip is said once (and draws nothing)
		local ribbon = Ribbon.new(holder, play.preset, spec)
		table.insert(tl.ribbons, ribbon)
		return ribbon
	end

	local stop = driver.drive(function(dt: number): boolean
		tl.clock += dt
		while true do
			local first, at = nil, nil
			for index, event in tl.events do
				if event.time <= tl.clock and (first == nil or event.time < first.time) then
					first, at = event, index
				end
			end
			if not first then
				break
			end
			table.remove(tl.events, at)
			first.fn()
		end
		for index = #tl.jobs, 1, -1 do
			if tl.jobs[index](tl.clock, dt) then
				table.remove(tl.jobs, index)
			end
		end
		return false
	end)
	play.scope:add(stop)
	play.scope:add(function()
		for _, ribbon in tl.ribbons do
			ribbon:destroy()
		end
	end)
	return tl
end

local function floor(play: any, position: Vector3, fallbackY: number): (Vector3, Vector3)
	local hit = workspace:Raycast(position + Vector3.yAxis * 3, Vector3.new(0, -FLOOR_PROBE, 0), play.raycast)
	if hit then
		return hit.Position, hit.Normal
	end
	return Vector3.new(position.X, fallbackY, position.Z), Vector3.yAxis
end

-- Where a projectile stops: the target, else the first surface ahead, else the end of its range (no normal).
local function reach(play: any, origin: Vector3, forward: Vector3, range: number): (number, Vector3?)
	local travel, normal = range, nil :: Vector3?
	if play.target then
		travel, normal = math.max((play.aim - origin).Magnitude - TARGET_DEPTH, 0), -forward
	end
	local hit = workspace:Raycast(origin, forward * travel, play.raycast)
	if hit then
		travel, normal = hit.Distance, hit.Normal
	end
	return travel, normal
end

local function aimOf(play: any): Vector3
	local toAim = play.aim - play.origin
	return if toAim.Magnitude > 0.5 then toAim.Unit else Vector3.zAxis
end

-- The pressure of a contact: partial arcs opening in steps (never a closed ring), concentration lines, dust.
local function pressure(play: any, tl: any, fx: any, at: Vector3, normal: Vector3, scale: number, start: number)
	local P, look, rng = play.preset.pressure, play.preset, play.rng
	local u, v = tangent(normal)
	local n = math.max(5, math.floor(10 * play.tier.segments))
	local arcs = play.tier.secondary and P.arcs or { P.arcs[1] }
	for _, spec in arcs do
		local ribbon = tl.ribbon(fx.holder, { texture = "WindStrands", color = look.colors.edge, speed = 10, zOffset = 1 })
		local tilt = math.rad(spec.tilt)
		local pu = u * math.cos(tilt) + normal * math.sin(tilt)
		local from = rng:NextNumber() * 360
		local envelope = Ribbon.taper(n, 0.3 + rng:NextNumber() * 0.4, 0.6)
		tl.every(function(clock: number): boolean
			local t = (clock - start) / P.open
			if t < 0 then
				return false
			end
			if t >= 1 then
				ribbon:hide()
				return true
			end
			local s = stepped(t, P.steps)
			local radius = (spec.radius[1] + (spec.radius[2] - spec.radius[1]) * s) * scale
			local points = Ribbon.arc(at + normal * 0.3, pu, v, radius, 1, from, from + spec.sweep, n)
			local widths, alphas = {}, {}
			for k, e in envelope do
				widths[k] = spec.width * scale * e * (1 - 0.6 * s)
				alphas[k] = 0.1 + 0.9 * math.max(s, 1 - e)
			end
			ribbon:set(points, widths, alphas)
			return false
		end)
	end
	tl.at(start, function()
		fx:lines(at, normal, P.lines * scale)
		fx:debris(at, P.debris * scale, normal)
		local ground = floor(play, at, at.Y - ROOT_HEIGHT)
		fx:dust(ground, P.dust * scale)
	end)
end

-- A: wind blade --------------------------------------------------------------------------------------------
function Scenes.Blade(play: any): number
	local P, tier, look = play.preset, play.tier, play.preset
	local origin: Vector3 = play.origin
	local forward = aimOf(play)
	local reference = if math.abs(forward.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local right = forward:Cross(reference).Unit
	local up = right:Cross(forward)
	local tilt = math.rad(P.tilt)
	local across = right * math.cos(tilt) + up * math.sin(tilt)
	local travel, normal = reach(play, origin, forward, P.demoRange)
	local flight = travel / P.speed
	local fx = Fx.new(play.scope, play.parent, origin, tier, look)
	local tl = timeline(play)
	local n = math.max(4, math.floor(P.segments * tier.segments))
	local edgeShape = Ribbon.taper(n, 0.42, 0.55)
	local bodyShape = Ribbon.taper(n, 0.38, 0.85)

	local edge = tl.ribbon(fx.holder, { texture = "WindStrands", color = look.colors.edge, speed = -24, zOffset = 1 })
	local body = tl.ribbon(fx.holder, { texture = "WindBand", color = look.colors.body, speed = -16 })
	local echoes = {}
	if tier.secondary then
		for _ = 1, P.echoes.count do
			table.insert(echoes, tl.ribbon(fx.holder, { texture = "WindStrands", color = look.colors.edge, speed = -24 }))
		end
	end
	-- tip streaks: a pair of attachments at each tip (inner / outer) leaves a thin Trail
	local tips = {}
	if tier.trails then
		for _ = 1, 2 do
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Parent, a1.Parent = fx.holder, fx.holder
			fx:trail(a0, a1, P.tipTrail.life)
			table.insert(tips, { a0, a1 })
		end
	end

	local bowAxis = across:Cross(forward).Unit
	local function arc(center: Vector3, scale: number): { Vector3 }
		local half = P.sweep / 2
		local points = Ribbon.arc(center, across, forward, P.radius * scale, P.depth, -half, half, n)
		for k, point in points do
			local s = 2 * (k - 1) / n - 1
			points[k] = point + bowAxis * (P.bow * P.radius * scale * s * s)
		end
		return points
	end

	local function draw(center: Vector3, scale: number, thin: number)
		local widths, alphas = {}, {}
		for k, e in edgeShape do
			-- thinning eats the tips first: the envelope is raised to a growing power
			local cut = e ^ (1 + 3 * thin)
			widths[k] = P.edge * cut * (1 - thin)
			alphas[k] = 0.05 + 0.6 * (1 - e) + 0.35 * thin
		end
		edge:set(arc(center, scale), widths, alphas)
		local bw, ba = {}, {}
		for k, e in bodyShape do
			bw[k] = P.body * scale * e ^ (1 + 3 * thin) * (1 - thin)
			ba[k] = 0.45 + 0.45 * (1 - e) + 0.1 * thin
		end
		body:set(arc(center - forward * P.bodyBehind, scale * 0.96), bw, ba)
	end

	local function drawEchoes(center: Vector3, scale: number)
		for j, echo in echoes do
			local behind = center - forward * (P.echoes.behind * j)
			local points = arc(behind, scale * P.echoes.scale ^ j)
			local widths, alphas = {}, {}
			for k, e in edgeShape do
				widths[k] = P.echoes.width * e
				alphas[k] = 0.35 + 0.15 * j + 0.5 * (1 - e)
			end
			echo:set(points, widths, alphas)
		end
	end

	local function placeTips(center: Vector3, scale: number)
		local points = arc(center, scale)
		for side, pair in tips do
			local tip = points[if side == 1 then 1 else #points]
			local inner = points[if side == 1 then 2 else #points - 1]
			local toward = (inner - tip)
			toward = if toward.Magnitude > 1e-3 then toward.Unit else across
			pair[1].Position = tip - fx.holder.Position
			pair[2].Position = tip + toward * P.tipTrail.width - fx.holder.Position
		end
	end

	tl.every(function(clock: number): boolean
		local age = math.min(clock, flight)
		local center = origin + forward * (age * P.speed)
		local scale = if clock < P.open.time then P.open.from + (1 - P.open.from) * stepped(clock / P.open.time, P.open.steps) else 1
		draw(center, scale, 0)
		drawEchoes(center - forward * (P.echoes.lag * P.speed), scale)
		placeTips(center, scale)
		return clock >= flight
	end)

	local impact = origin + forward * travel
	tl.at(flight, function()
		for _, echo in echoes do
			echo:hide()
		end
		local points = arc(impact, 1)
		for k = 1, P.split do
			fx:streaks(points[math.max(1, math.floor(k / (P.split + 1) * #points + 0.5))], forward, 2)
		end
	end)
	if normal then
		pressure(play, tl, fx, impact, normal, P.pressureScale, flight)
	else
		tl.at(flight, function()
			fx:lines(impact, forward, look.pressure.lines * 0.4)
		end)
	end
	tl.every(function(clock: number): boolean
		local t = (clock - flight) / P.fade.time
		if t < 0 then
			return false
		end
		if t >= 1 then
			edge:hide()
			body:hide()
			return true
		end
		draw(impact, 1, stepped(t, P.fade.steps))
		return false
	end)
	return flight + math.max(P.fade.time, look.pressure.open) + PARTICLE_TAIL
end

-- B: wind current -----------------------------------------------------------------------------------------
function Scenes.Current(play: any): number
	local P, tier, look, rng = play.preset, play.tier, play.preset, play.rng
	local origin: Vector3 = play.origin
	local forward = aimOf(play)
	local travel, normal = reach(play, origin, forward, P.demoRange)
	local flight = travel / P.speed
	local fx = Fx.new(play.scope, play.parent, origin, tier, look)
	local tl = timeline(play)

	local head = Instance.new("Part")
	head.Name = "WindHead"
	head.Size = Vector3.new(0.2, 0.2, 0.2)
	head.Transparency = 1
	head.Anchored, head.CanCollide, head.CanQuery, head.CanTouch, head.CastShadow = true, false, false, false, false
	head.CFrame = CFrame.lookAt(origin, origin + forward)
	head.Parent = play.parent
	play.scope:add(head)

	local function pair(): (Attachment, Attachment)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent, a1.Parent = head, head
		return a0, a1
	end
	local trails = {}
	local band0, band1 = pair()
	table.insert(trails, fx:trail(band0, band1, P.life, look.colors.band, "WindBand", P.band.transparency, true) or false)
	local strands = {}
	local strandCount = count(#P.strands, tier.ribbons)
	for index = 1, strandCount do
		local spec = P.strands[index]
		local a0, a1 = pair()
		table.insert(strands, { spec = spec, a0 = a0, a1 = a1, phase = spec.phase + rng:NextNumber() * 0.5 })
		table.insert(trails, fx:trail(a0, a1, P.life, if index == 1 then look.colors.edge else look.colors.body, "WindStrands", 0.1) or false)
	end
	local flow = Instance.new("Attachment")
	flow.CFrame = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.zAxis) -- emits backward (+Z of the head)
	flow.Parent = head
	local streaks = fx:emitter("streaks", flow, { Rate = P.streaks * tier.particles, Speed = Particles.range(10, 18) })
	local specks = fx:emitter("debris", flow, { Rate = P.specks * tier.particles, Acceleration = Vector3.zero, Speed = Particles.range(4, 9) })

	local spread = 1
	local function place(clock: number, center: Vector3)
		local grow = stepped(clock / P.formation, 3)
		head.CFrame = CFrame.lookAt(center, center + forward)
		band0.Position = Vector3.new(0, P.band.half * grow * spread, 0)
		band1.Position = Vector3.new(0, -P.band.half * grow * spread, 0)
		for _, strand in strands do
			local spec = strand.spec
			local angle = strand.phase + spec.turns * math.pi * 2 * clock
			local direction = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local radius = spec.radius * grow * spread
			strand.a0.Position = direction * (radius - spec.width / 2)
			strand.a1.Position = direction * (radius + spec.width / 2)
		end
	end
	tl.every(function(clock: number): boolean
		local age = math.min(clock, flight)
		place(clock, origin + forward * (age * P.speed))
		return clock >= flight
	end)
	local impact = origin + forward * travel
	tl.at(flight, function()
		for _, emitter in { streaks, specks } do
			if emitter then
				emitter.Enabled = false
			end
		end
	end)
	tl.every(function(clock: number): boolean
		local t = (clock - flight) / P.unwind
		if t < 0 then
			return false
		end
		spread = 1 + 1.2 * math.min(t, 1)
		place(clock, impact)
		if t >= 1 then
			for _, trail in trails do
				if trail then
					trail.Enabled = false
				end
			end
			return true
		end
		return false
	end)
	if normal then
		pressure(play, tl, fx, impact, normal, P.pressureScale, flight)
	else
		tl.at(flight, function()
			fx:lines(impact, forward, look.pressure.lines * 0.5)
		end)
	end
	return flight + math.max(P.unwind + P.life, look.pressure.open) + PARTICLE_TAIL
end

-- C: vortex ------------------------------------------------------------------------------------------------
function Scenes.Vortex(play: any): number
	local P, tier, look, rng = play.preset, play.tier, play.preset, play.rng
	local origin: Vector3 = play.origin
	local fallbackY = origin.Y - ROOT_HEIGHT
	local flat = Vector3.new(play.aim.X - origin.X, 0, play.aim.Z - origin.Z)
	local d = if flat.Magnitude > 0.5 then flat.Unit else Vector3.zAxis
	local center = floor(play, if play.target then play.aim else origin + d * P.demoRange, fallbackY)
	local fx = Fx.new(play.scope, play.parent, center, tier, look)
	local tl = timeline(play)
	local n = math.max(5, math.floor(P.segments * tier.segments))
	local stand = P.formation + P.hold
	local finish = stand + P.dissipate

	local ribbons = {}
	local keep = count(#P.ribbons, tier.ribbons)
	for index = 1, keep do
		local spec = P.ribbons[index]
		local ribbon = tl.ribbon(fx.holder, {
			texture = if spec.texture == "band" then "WindBand" else "WindStrands",
			color = if spec.texture == "band" then look.colors.band else look.colors.edge,
			speed = 8 + index * 2,
		})
		table.insert(ribbons, { spec = spec, ribbon = ribbon, phase = rng:NextNumber() * math.pi * 2, shape = Ribbon.taper(n, 0.3 + rng:NextNumber() * 0.4, 0.7) })
	end

	-- dust spun at the base: emitters on attachments orbiting the centre, aimed along the turn
	local spinners = {}
	for k = 1, 3 do
		local attachment = Instance.new("Attachment")
		attachment.Parent = fx.holder
		local emitter = fx:emitter("dust", attachment, { Rate = P.dust.rate / 3 * tier.particles, SpreadAngle = Vector2.new(20, 20), Speed = Particles.range(5, 9) })
		table.insert(spinners, { attachment = attachment, emitter = emitter, phase = k * math.pi * 2 / 3 })
	end
	local rising = Instance.new("Attachment")
	rising.Parent = fx.holder
	local debris = fx:emitter("debris", rising, { Rate = P.debris.rate * tier.particles, Acceleration = Vector3.new(0, 6, 0), SpreadAngle = Vector2.new(35, 35), Speed = Particles.range(6, 12) })

	tl.every(function(clock: number): boolean
		local grow = 0.15 + 0.85 * stepped(clock / P.formation, 4)
		local fade = math.clamp((clock - stand) / P.dissipate, 0, 1)
		for index, item in ribbons do
			local spec = item.spec
			local points, widths, alphas = {}, {}, {}
			for k = 0, n do
				local t = k / n
				local height = (spec.from + (spec.to - spec.from) * t) * P.height * grow * (1 + (P.stretch.height - 1) * fade)
				local radius = (spec.radius[1] + (spec.radius[2] - spec.radius[1]) * t) * (1 + (P.stretch.radius - 1) * fade) + P.wobble * math.sin(clock * 1.7 + k * 0.6 + index)
				local angle = item.phase + spec.speed * clock + math.rad(spec.sweep) * t
				local e = item.shape[k + 1]
				table.insert(points, center + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius))
				table.insert(widths, spec.width * e * (1 - fade))
				table.insert(alphas, spec.alpha + (1 - spec.alpha) * math.max(0.6 * (1 - e), fade))
			end
			item.ribbon:set(points, widths, alphas)
		end
		for _, spinner in spinners do
			local angle = spinner.phase + 4 * clock
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local along = Vector3.new(-math.sin(angle), 0.35, math.cos(angle)).Unit
			local x = along:Cross(Vector3.yAxis)
			x = if x.Magnitude > 1e-3 then x.Unit else Vector3.xAxis
			spinner.attachment.CFrame = CFrame.fromMatrix(out * P.dust.radius + Vector3.yAxis * 0.3, x, along)
		end
		if clock >= finish then
			for _, item in ribbons do
				item.ribbon:hide()
			end
			return true
		end
		return false
	end)
	tl.at(stand, function()
		for _, spinner in spinners do
			if spinner.emitter then
				spinner.emitter.Enabled = false
			end
		end
		if debris then
			debris.Enabled = false
		end
	end)
	return finish + PARTICLE_TAIL + 0.4
end

function Scenes.estimate(P: any): number
	if P.kind == "Blade" then
		return P.demoRange / P.speed + math.max(P.fade.time, P.pressure.open) + PARTICLE_TAIL
	elseif P.kind == "Current" then
		return P.demoRange / P.speed + math.max(P.unwind + P.life, P.pressure.open) + PARTICLE_TAIL
	end
	return P.formation + P.hold + P.dissipate + PARTICLE_TAIL + 0.4
end

return Scenes
