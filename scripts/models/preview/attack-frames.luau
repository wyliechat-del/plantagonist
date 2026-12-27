--[[
	Films the looks of power up attacks (Rules/VenomLook, SlashLook) on the game's own
	plants, for attack-clip.mjs: prints the frames as JSON. A Seedling
	attacks a Saplodocus. Places are in studs.

	Usage: lune run scripts/models/preview/attack-frames.luau FPS [Venom|Slash|Strangle|Special] [LEVEL]
	With a LEVEL from 2 to 6, that plant throws the Slash blades or Strangle
	vines instead, and then has vines round its own head to show how they fit.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local SeedlingConfig = require("../../../src/shared/Config/Seedling")
local SeedlingModel = require("../../../src/shared/Config/SeedlingModel")
local SapConfig = require("../../../src/shared/Config/Saplodocus")
local SapModel = require("../../../src/shared/Config/SaplodocusModel")
local Combat = require("../../../src/shared/Config/Combat")
local Levels = require("../../../src/shared/Config/Levels")
local Looks = require("../../../src/shared/Config/PowerUpLooks")
local Plants = require("../../../src/shared/Config/Plants")
local PowerUps = require("../../../src/shared/Config/PowerUps")
local Saplodocus = require("../../../src/shared/Rules/SaplodocusMotion")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")
local Dash = require("../../../src/shared/Rules/DashLook")
local Slash = require("../../../src/shared/Rules/SlashLook")
local Strangle = require("../../../src/shared/Rules/StrangleLook")
local Venom = require("../../../src/shared/Rules/VenomLook")

local fps = tonumber(process.args[1]) or 25
local FAMILY = process.args[2] or "Venom"
local LEVEL = tonumber(process.args[3]) or 1
local DT = 1 / 200
local ATTACKER, VICTIM = Plants.scaleByLevel[LEVEL], Plants.scaleByLevel[3]
local NAMES = { "Seedling", "Budteryx", "Saplodocus", "Shrubosaurus", "Bushiraptor", "Snaposaurus" }
local AttackerConfig = require(`../../../src/shared/Config/{NAMES[LEVEL]}`) :: any
local AttackerModel = require(`../../../src/shared/Config/{NAMES[LEVEL]}Model`) :: any
local Attacker = if LEVEL == 1
	then nil
	else require(`../../../src/shared/Rules/{NAMES[LEVEL]}Motion`) :: any
local MINE = AttackerConfig.studsPerUnit * ATTACKER
local THEIRS = SapConfig.studsPerUnit * VICTIM

local mine = if Attacker
	then Attacker.new(Motion, AttackerConfig, AttackerModel)
	else Motion.new(SeedlingModel)
local theirs = Saplodocus.new(Motion, SapConfig, SapModel)
local mineState, theirState = Motion.newState(), Motion.newState()
local soil = vector.create(0, SeedlingConfig.stand + SeedlingModel.size.soilY, 0)

-- When it attacks in each scene, how far apart they stand, and how long the
-- scene is.
local AT = 0.5
-- When the shot at the Blowfish's ball starts, Roblox's gravity, and how often
-- the preview's floor repeats.
local SHOT, GRAVITY, SLIDE = 1.9, 196.2, 4
local SCENES = if FAMILY == "Slash"
	then {
		{ name = "Slash Ranged", kind = "range", gap = 22, length = 2.2 },
		{ name = "Slash Melee", kind = "melee", gap = 9, length = 3 },
		{ name = "Slash Ranged + Boost", kind = "boost", gap = 22, length = 2.6 },
		{ name = "Slash Defense", kind = "defence", gap = 22, length = 3.6 },
	}
	elseif FAMILY == "Strangle" then {
		{ name = "Strangle Ranged", kind = "range", gap = 22, length = 5.8 },
		{ name = "Strangle Melee", kind = "melee", gap = 9, length = 5.4 },
		{ name = "Strangle Ranged + Boost", kind = "boost", gap = 22, length = 5.8 },
		{ name = "Strangle Defense", kind = "defence", gap = 22, length = 3.6 },
	}
	elseif FAMILY == "Special" then {
		{ name = "Blowfish Ball", kind = "puff", gap = 23, length = 5.2 },
		{ name = "Centipede Dash", kind = "dash", gap = 0, length = 5 },
	}
	else {
		{ name = "Venom Ranged", kind = "range", gap = 22, length = 5.6 },
		{ name = "Venom Melee", kind = "melee", gap = 9, length = 5.6 },
		{ name = "Venom Boost", kind = "boost", gap = 9, length = 4.2 },
		{ name = "Venom Defense", kind = "defence", gap = 22, length = 3.6 },
	}
-- A spit: the bite's mouth, held open while the stream leaves.
local HOLD, SPIT = Looks.venom.spit.hold, Looks.venom.spit.openSeconds
local function biteTime(kind: string, t: number): number
	if kind == "melee" or kind == "boost" then
		return t
	end
	return Venom.spitTime(t, SeedlingConfig.bite.out, HOLD)
end

local function pack(f: any): { number }
	return {
		f.x.x,
		f.x.y,
		f.x.z,
		0,
		f.y.x,
		f.y.y,
		f.y.z,
		0,
		f.z.x,
		f.z.y,
		f.z.z,
		0,
		f.p.x,
		f.p.y,
		f.p.z,
		1,
	}
end
local function matrices(bones: any): { [string]: { number } }
	local out = {}
	for name, f in bones do
		out[name] = pack(f)
	end
	return out
end

if LEVEL > 1 and FAMILY == "Special" then
	SCENES = { { name = `Centipede Dash Level {LEVEL}`, kind = "dash", gap = 0, length = 5 } }
elseif LEVEL > 1 then
	local gap = if LEVEL < 5 then 28 else 40
	SCENES = { { name = `{FAMILY} Level {LEVEL}`, kind = "boost", gap = gap, length = 2.9 } }
end

local frames = {}
local every = math.round(200 / fps)
for index, scene in SCENES do
	local mouth: vector?
	local puff, dash = scene.kind == "puff", scene.kind == "dash"
	-- How far the dash has run.
	local ran = 0
	local spots: { Dash.Spot } = {}
	local face = vector.create(0, 0, -scene.gap)
	local body = face + vector.create(0, Plants.bodies[3][1].up * VICTIM, 0)
	local tall = Plants.heightAtScale1 * VICTIM
	local balls = {}
	for _, ball in Plants.bodies[3] do
		-- It faces the attacker.
		table.insert(balls, {
			x = face.x,
			y = ball.up * VICTIM,
			z = face.z + ball.ahead * VICTIM,
			radius = ball.radius * VICTIM,
		})
	end
	local middle, around = Venom.round(balls, Looks.shield.margin, tall * Looks.shield.least)
	for i = -300, math.round(scene.length * 200) - 1 do
		local t = i * DT
		local draw = i >= 0 and i % every == 0
		local since = t - (if puff then SHOT else AT)
		local speed = 0
		if dash then
			local burst = PowerUps.creatures.centipede.effect
			local on = since >= 0 and since < burst.speedBurstSeconds
			local units = if on then burst.speedBurst else Levels.list[LEVEL].speed
			speed = units * Levels.studsPerSpeedUnit
			ran += speed * DT
			Dash.follow(Looks.dash, ATTACKER, spots, vector.create(0, 0, -ran), t, on)
		end
		local bite
		if since >= 0 and not dash and (FAMILY == "Venom" or puff or scene.kind == "melee") then
			local near = scene.kind == "melee" or scene.kind == "boost"
			local target = if near
				then vector.create(0, 5.6 / MINE, -(scene.gap - 1.6) / MINE)
				else vector.create(0, 3.6, -2.2)
			bite = Motion.bite(SeedlingConfig.bite, soil, target, 0.3, biteTime(scene.kind, since))
		end
		local pose = if Attacker
			then Attacker.game(
				Motion,
				AttackerConfig,
				mineState,
				DT,
				speed / MINE,
				1,
				false,
				0,
				nil,
				0
			)
			else Motion.game(SeedlingConfig, mineState, DT, speed / MINE, 1, false, 0)
		if FAMILY == "Slash" and scene.kind ~= "melee" then
			pose.throwR, pose.throwOpenR = Slash.throw(Looks.slash, LEVEL, since)
		end
		if FAMILY == "Strangle" and scene.kind ~= "melee" then
			pose.throwL, pose.throwOpenL = Slash.throw(Looks.strangle, LEVEL, since)
		end
		local seen = draw or (since > 0 and mouth == nil)
		local bones = if Attacker
			then Attacker.step(mine, pose, DT, seen, nil)
			else Motion.step(mine, pose, DT, seen, bite)
		local other, show = Saplodocus.step(
			theirs,
			Saplodocus.game(Motion, SapConfig, theirState, DT, 0, 1, false, 0, nil, 0),
			DT,
			draw,
			nil
		)
		if FAMILY == "Strangle" then
			if since >= Looks.strangle.throw.release and mouth == nil and bones then
				mouth = bones[Looks.strangle.throw.arms[LEVEL].left].p * MINE
			end
		elseif FAMILY == "Slash" then
			-- The tip of the arm as the blades leave it.
			if since >= Looks.slash.throw.release and mouth == nil and bones then
				mouth = bones[Looks.slash.throw.arms[LEVEL].from].p * MINE
			end
		elseif since >= SPIT and not dash and mouth == nil and bones then
			local h = bones.Head
			mouth = (h.p - h.z * 0.9 + h.y * 0.1) * MINE
		end
		if not draw or bones == nil or other == nil then
			continue
		end
		local h = other.Head
		-- The victim is turned round to face the attacker.
		local function world(p: vector): vector
			return vector.create(-p.x, p.y, -p.z) * THEIRS + face
		end
		local head = world(h.p)
		local pieces: { Venom.Piece } = {}
		local function add(list: { Venom.Piece })
			for _, piece in list do
				table.insert(pieces, piece)
			end
		end
		local V = Looks.venom
		local function way(v: vector): vector
			return vector.create(-v.x, v.y, -v.z)
		end
		local held = { p = head, x = way(h.x), y = way(h.y), z = way(h.z) }
		local function wrap(late: number, boosted: boolean)
			local lasts = PowerUps.families.Strangle.effect.holdSeconds
			local G = Looks.strangle
			add(Strangle.wrap(G, held, G.heads[3], THEIRS, late, lasts, boosted) :: any)
		end
		local away = vector.zero
		if dash then
			local feet = {}
			for _, name in Looks.dash.feet[LEVEL] do
				table.insert(feet, bones[name].p * MINE)
			end
			-- The ground runs by under the plant, and the trail with it.
			local slid = vector.create(0, 0, ran)
			for _, piece in Dash.trail(Looks.dash, ATTACKER, spots, t) do
				piece.p += slid
				table.insert(pieces, piece :: any)
			end
			local lasts = PowerUps.creatures.centipede.effect.speedBurstSeconds
			add(Dash.sparks(Looks.dash, ATTACKER, feet, 0, since, lasts) :: any)
		elseif puff then
			if mouth then
				local way = body - mouth
				local along = vector.normalize(way)
				local reach = Venom.meets(mouth, along, middle, around / 2) :: number
				local flown = (since - SPIT) * Combat.projectileStudsPerSecond
				local late = (flown - reach) / Combat.projectileStudsPerSecond
				for _, piece in Venom.stream(V, ATTACKER, mouth, along, flown) do
					if late < 0 or vector.dot(piece.p - mouth, along) < reach then
						table.insert(pieces, piece)
					end
				end
				if late >= 0 then
					add(Venom.splash(V, ATTACKER, mouth + along * reach, along, late))
					local up = Plants.ballBounceLift
					local flight = math.min(late, 2 * up / GRAVITY)
					away = vector.create(
						0,
						up * flight - GRAVITY * flight * flight / 2,
						-Plants.ballBounceSpeed * flight
					)
				end
			end
			local colour = PowerUps.families.SpecialMove.colour
			local lasts = PowerUps.creatures.blowfish.effect.ballSeconds
			add(Venom.shield(Looks.shield, colour, middle + away, around, t - AT, lasts))
		elseif FAMILY == "Strangle" then
			local G = Looks.strangle
			if scene.kind == "melee" then
				wrap(since - SeedlingConfig.bite.shut, false)
			elseif mouth then
				local boosted = scene.kind == "boost"
				local at = G.heads[3].at
				local snout = head + (held.y * at[2] + held.z * (at[3] - 0.8)) * THEIRS
				local go = snout - mouth
				local along = vector.normalize(go)
				local reach = vector.magnitude(go)
				if scene.kind == "defence" then
					reach = Venom.meets(mouth, along, middle, around / 2) or reach
				end
				local flown = (since - G.throw.release) * Combat.projectileStudsPerSecond
				local late = (flown - reach) / Combat.projectileStudsPerSecond
				add(Strangle.flight(G, ATTACKER, mouth, along, flown, boosted, reach) :: any)
				if scene.kind == "defence" then
					local colour = PowerUps.families.Strangle.colour
					local lasts = PowerUps.shieldSeconds
					add(Venom.shield(Looks.shield, colour, middle, around, late, lasts))
				else
					wrap(late, boosted)
					if LEVEL > 1 then
						local lasts = PowerUps.families.Strangle.effect.holdSeconds
						local shape = G.heads[LEVEL]
						local own = bones.Head
						local mineHead = { p = own.p * MINE, x = own.x, y = own.y, z = own.z }
						add(Strangle.wrap(G, mineHead, shape, MINE, late, lasts, false) :: any)
					end
				end
			end
		elseif FAMILY == "Slash" then
			local S = Looks.slash
			if scene.kind == "melee" then
				local t0 = since - SeedlingConfig.bite.shut
				add(Venom.cloud(S, VICTIM, head, t0, S.cloudSeconds))
			elseif mouth then
				local way = body - mouth
				local along = vector.normalize(way)
				local reach = vector.magnitude(way) - 1.4
				if scene.kind == "defence" then
					reach = Venom.meets(mouth, along, middle, around / 2) or reach
				end
				local speed = Combat.projectileStudsPerSecond
				local late = since - S.throw.release - reach / speed
				add(Slash.blades(S, ATTACKER, mouth, along, reach + late * speed, reach) :: any)
				if late >= 0 then
					add(Venom.splash(S, ATTACKER, mouth + along * reach, along, late))
					if scene.kind == "boost" then
						-- And back to the arm.
						local hit = mouth + along * reach
						local back = late * speed * S.backSpeed
						local home = bones[Looks.slash.throw.arms[LEVEL].from].p * MINE - hit
						local far = vector.magnitude(home)
						add(Slash.blades(S, ATTACKER, hit, home / far, back, far, true) :: any)
					end
				end
				if scene.kind == "defence" then
					local colour = PowerUps.families.BiteAndSlash.colour
					local lasts = PowerUps.shieldSeconds
					add(Venom.shield(Looks.shield, colour, middle, around, late, lasts))
				end
			end
		elseif mouth and (scene.kind == "range" or scene.kind == "defence") then
			local way = body - mouth
			local along = vector.normalize(way)
			local reach = vector.magnitude(way) - 1.4
			if scene.kind == "defence" then
				-- Where the way there meets the shield.
				reach = Venom.meets(mouth, along, middle, around / 2) or reach
			end
			local flown = (since - SPIT) * Combat.projectileStudsPerSecond
			local hitAt = reach / Combat.projectileStudsPerSecond
			local late = since - SPIT - hitAt
			if late < 0 then
				add(Venom.stream(V, ATTACKER, mouth, along, flown))
			else
				-- The tail runs on into the splash.
				for _, piece in Venom.stream(V, ATTACKER, mouth, along, flown) do
					if vector.dot(piece.p - mouth, along) < reach then
						table.insert(pieces, piece)
					end
				end
				add(Venom.splash(V, ATTACKER, mouth + along * reach, along, late))
				if scene.kind == "range" then
					-- What sticks, on the ball of its body that was hit.
					local at = Plants.bodies[3][1]
					add(
						Venom.stuck(
							V,
							VICTIM,
							body,
							at.radius * VICTIM,
							-along,
							late,
							PowerUps.families.Venom.effect.lockoutSeconds
						)
					)
				end
			end
			if scene.kind == "defence" then
				local colour = PowerUps.families.Venom.colour
				add(
					Venom.shield(Looks.shield, colour, middle, around, late, PowerUps.shieldSeconds)
				)
			end
		elseif scene.kind == "melee" then
			local lasts = PowerUps.families.Venom.effect.lockoutSeconds
			add(Venom.cloud(V, VICTIM, head, since - SeedlingConfig.bite.shut, lasts))
		elseif scene.kind == "boost" then
			local lasts = PowerUps.creatures.bee.effect.stingSeconds
			local back = vector.create(0, 0, -1)
			local at = head + (back + vector.create(0, 1, 0)) * (V.sting.fromHead * VICTIM)
			add(Venom.sting(V, VICTIM, at, back, since - SeedlingConfig.bite.shut, lasts))
		end
		local list = {}
		for _, p in pieces do
			local a = p.along or vector.zero
			local u = (p :: any).up or vector.zero
			local c = p.colour
			table.insert(list, {
				p.kind :: any,
				p.p.x,
				p.p.y,
				p.p.z,
				p.size.x,
				p.size.y,
				p.size.z,
				a.x,
				a.y,
				a.z,
				c[1],
				c[2],
				c[3],
				p.see,
				u.x,
				u.y,
				u.z,
			})
		end
		table.insert(frames, {
			t = t,
			scene = index,
			name = scene.name,
			gap = scene.gap,
			bones = matrices(bones),
			show = if LEVEL == 1
				then { PotWhole = false, PotBroken = true, Cracks = true, Shards = false }
				else { Young = false },
			shardFade = 0,
			scale = MINE,
			place = { 0, 0, 0 },
			zoom = if dash then ATTACKER / Plants.scaleByLevel[1] else nil,
			slide = ran % SLIDE,
			other = if dash
				then nil
				else {
					bones = matrices(other),
					show = show,
					scale = THEIRS,
					place = { 0, away.z - scene.gap, 1, away.y },
				},
			pieces = list,
		})
	end
end
stdio.write(serde.encode("json", { frames = frames }))
