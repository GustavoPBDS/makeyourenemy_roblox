-- Versions of the VFX looks (Config/VfxLooks + client/Vfx/LookVersions + the
-- SkillEffects path): the catalogue is consistent with the files, the game shows
-- the active version, experimental versions only reach the game in DevMode or
-- when asked for explicitly (VFX Lab), and an active version that is missing or
-- unapproved falls back to the newest approved one.
return function(T)
	local FIXTURE = "tests/fixtures/LookVersionProbe.luau"
	T.preload(FIXTURE)
	local V3 = T.Vector3.new
	local fs = require("@lune/fs")
	local LOOKS = "src/client/Vfx/Looks"

	-- Read at load time (Lune's fs is asynchronous and must not run inside a test).
	local folders: { [string]: { [string]: string } } = {}
	for _, name in fs.readDir(LOOKS) do
		if fs.isDir(LOOKS .. "/" .. name) then
			local files = {}
			for _, file in fs.readDir(LOOKS .. "/" .. name) do
				files[file] = fs.readFile(LOOKS .. "/" .. name .. "/" .. file)
			end
			folders[name] = files
		else
			folders[name] = false :: any
		end
	end

	local function client(options: { v2: boolean?, active: string?, approved: { string }?, devMode: boolean? }?)
		local env = T.env()
		env.boot({ ai = false })
		local looks = env.shared("Config.VfxLooks")
		-- Mechanism tests run on a known catalog (V1 active); the shipped one is checked by the "catalog" test.
		looks.Fireball = { active = "v1", approved = { "v1" } }
		looks.Burn = { active = "v1", approved = { "v1" } }
		if options and options.active then
			looks.Fireball.active = options.active
		end
		if options and options.approved then
			looks.Fireball.approved = options.approved
		end
		if options and options.devMode ~= nil then
			env.shared("Config.GameConfig").DevMode = options.devMode
		end
		local player = env.makeLocalPlayer(1)
		if options and options.v2 then
			local module = env.world.Instance.new("ModuleScript", player.PlayerScripts.Client.Vfx.Looks.Fireball)
			module.Name = "v9"
			module.SourcePath = FIXTURE
		end
		return env, player
	end

	T.test("catalogue: every look is a version folder; Config/VfxLooks names real ids and real version files", function()
		local env = T.env()
		env.boot({ ai = false })
		local VfxLooks = env.shared("Config.VfxLooks")
		local Abilities = env.shared("Config.Abilities")
		local GameConfig = env.shared("Config.GameConfig")
		local statusIds = {}
		for _, def in Abilities do
			if def.status then
				statusIds[def.status.id] = true
			end
		end
		for name, files in folders do
			T.ok(files, `Looks/{name} must be a folder with versions (Looks/{name}/v1.luau), not a single module`)
			T.ok(files["init.luau"] and string.find(files["init.luau"], "LookVersions).resolve(script)", 1, true), `Looks/{name}/init.luau is the one-line resolver`)
			T.ok(files["v1.luau"], `Looks/{name} has v1`)
			T.ok(Abilities[name] or statusIds[name], `Looks/{name} is an ability id or a status id`)
			for file in files do
				T.ok(file == "init.luau" or string.match(file, "^v[1-9]%d*%.luau$"), `Looks/{name}/{file}: only init and v<n> modules`)
			end
		end
		for id, entry in VfxLooks do
			T.ok(folders[id], `Config/VfxLooks.{id} has a folder in Looks`)
			T.ok(string.match(entry.active, "^v[1-9]%d*$"), `{id}.active is v<n>`)
			T.ok(folders[id] and folders[id][entry.active .. ".luau"], `{id}.active ({entry.active}) exists`)
			T.ok(#entry.approved > 0, `{id} has an approved version`)
			for _, version in entry.approved do
				T.ok(folders[id] and folders[id][version .. ".luau"], `{id}: approved {version} exists`)
			end
			if not GameConfig.DevMode then
				T.ok(table.find(entry.approved, entry.active), `{id}: with DevMode off the active version must be approved`)
			end
		end
		T.eq(VfxLooks.Fireball, { active = "v2", approved = { "v1", "v2" } }, "Fireball V2 is the version in the game; V1 kept")
		T.eq(VfxLooks.Burn, { active = "v2", approved = { "v1", "v2" } }, "the burn switches with the Fireball")
	end)

	T.test("each version declares the Config/VfxAssets texture keys it draws with", function()
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		local player = env.makeLocalPlayer(1)
		for name, files in folders do
			for file, source in files do
				local version = string.match(file, "^(v%d+)%.luau$")
				if version then
					local look = env.require(player.PlayerScripts.Client.Vfx.Looks[name][version])
					T.ok(type(look.textures) == "table", `{name}/{version} declares textures`)
					local declared = {}
					for _, key in look.textures do
						T.ok(textures[key] ~= nil, `{name}/{version}: texture key {key} exists in Config/VfxAssets`)
						declared[key] = true
					end
					for _, key in look.optionalTextures or {} do
						T.ok(textures[key] ~= nil, `{name}/{version}: optional texture key {key} exists in Config/VfxAssets`)
						T.no(table.find(look.textures, key), `{name}/{version}: {key} is required or optional, not both`)
						declared[key] = true
					end
					-- tools/vfx/check_assets.py reads both lists from the source: they must be literal.
					for field, list in { textures = look.textures, optionalTextures = look.optionalTextures or {} } do
						local body = string.match(source, "%w+%." .. field .. "%s*=%s*(%b{})")
						local literal = {}
						for key in string.gmatch(body or "", '"(%w+)"') do
							table.insert(literal, key)
						end
						T.eq(literal, list, `{name}/{version}: {field} is a literal list in the file`)
					end
					for key in string.gmatch(source, 'texture%s*=%s*"(%w+)"') do
						T.ok(declared[key], `{name}/{version} uses texture "{key}" without declaring it`)
					end
					T.ok(type(look.settle) == "number" and look.settle > 0, `{name}/{version} declares settle`)
				end
			end
		end
	end)

	T.test("resolver: the active version is what the game gets; labels; explicit versions", function()
		local env, player = client({ v2 = true })
		local set = env.require(player.PlayerScripts.Client.Vfx.Looks.Fireball)
		T.eq(set.versions, { "v1", "v2", "v9" }, "v1, the real experimental v2 and the test probe v9")
		local look, version = set.get()
		T.eq(version, "v1")
		T.ok(look.charge and look.projectile and look.impact, "v1 is the full Fireball look")
		T.eq(set.label("v1"), "v1 [active, approved]")
		T.eq(set.label("v9"), "v9 [experimental]")
		local probe, probeVersion = set.get("v9")
		T.eq(probeVersion, "v9", "an experimental version is served when asked for by name")
		T.eq(probe.charge, look.charge, "v9 derives from v1: what it does not redefine is v1's")
		T.no(probe.impact == look.impact, "v9 replaces its impact")
		T.eq({ set.get("v7") }, {}, "an unknown version is nothing")
		T.eq(#env.logs("VFX_LOOK_UNAPPROVED"), 0)
	end)

	T.test("an experimental active version reaches the game only with DevMode; otherwise the newest approved, with a warning", function()
		local env, player = client({ v2 = true, active = "v9", devMode = true })
		local set = env.require(player.PlayerScripts.Client.Vfx.Looks.Fireball)
		T.eq(select(2, set.get()), "v9", "DevMode: the experimental active version is shown")
		env.shared("Config.GameConfig").DevMode = false
		T.eq(select(2, set.get()), "v1", "production: it falls back to the approved v1")
		set.get()
		T.eq(#env.logs("VFX_LOOK_UNAPPROVED"), 1, "said once")
		T.eq(select(2, set.get("v9")), "v9", "the lab still plays it by name")

		local env2, player2 = client({ v2 = true, active = "v9", approved = { "v1", "v9" }, devMode = false })
		T.eq(select(2, env2.require(player2.PlayerScripts.Client.Vfx.Looks.Fireball).get()), "v9", "approved + active: shown in production")
		T.eq(#env2.logs("VFX_LOOK_UNAPPROVED"), 0)
	end)

	T.test("an active version without a module falls back to the newest approved one", function()
		local env, player = client({ active = "v9" })
		local set = env.require(player.PlayerScripts.Client.Vfx.Looks.Fireball)
		T.eq(select(2, set.get()), "v1")
		T.eq(#env.logs("VFX_LOOK_MISSING"), 1)
		T.eq(set.label("v9"), "v9 [active, experimental, missing]")
	end)

	T.test("SkillEffects: server announcements draw the active version; lookVersion (lab only) draws the one asked for", function()
		local env, player = client({ v2 = true, active = "v9", devMode = false })
		local SkillEffects = env.client("Vfx.SkillEffects")
		local folder = env.find("Workspace"):FindFirstChild("Runtime")
		SkillEffects.SkillImpact(7, "Fireball", V3(0, 0, 0), V3(0, 1, 0), "Surface")
		local effects = env.find("Workspace.Runtime.Effects")
		T.ok(effects:FindFirstChild("FireballImpact"), "server path: approved v1 drawn (v2 is experimental and DevMode is off)")
		T.no(effects:FindFirstChild("ProbeV2Impact"))
		SkillEffects.SkillImpact(8, "Fireball", V3(0, 0, 0), V3(0, 1, 0), "Surface", "v9")
		T.ok(effects:FindFirstChild("ProbeV2Impact"), "explicit version drawn")
		T.ok(folder == nil or folder == env.find("Workspace.Runtime"))
		env.advance(5)
		T.eq(#effects:GetChildren(), 0, "both bursts clean up")
	end)

	T.test("Combat.client wires only the five announcements: the lab's clear() is not a CombatFx kind", function()
		local env = client()
		local SkillEffects = env.client("Vfx.SkillEffects")
		local kinds = {}
		for kind in SkillEffects do
			table.insert(kinds, kind)
		end
		table.sort(kinds)
		T.eq(kinds, { "BossStatus", "SkillCancel", "SkillCast", "SkillImpact", "SkillProjectile" })
		T.eq(type(SkillEffects.clear), "function")
	end)
end
