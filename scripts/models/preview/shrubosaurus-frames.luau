--[[
	Films Shrubosaurus's own motion (Rules/ShrubosaurusMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/shrubosaurus-frames.luau walk|show|idle FPS
	walk: a steady walk.
	show: stands, bites twice, runs and jumps, then flies and lands.
	idle: bored: one tentacle mouth yawns, then the other.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Shrubosaurus")
local Model = require("../../../src/shared/Config/ShrubosaurusModel")
local Shrubosaurus = require("../../../src/shared/Rules/ShrubosaurusMotion")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")

local clip = process.args[1] or "walk"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Shrubosaurus.new(Motion, Config, Model)
local state = Motion.newState()

-- Level 4 is character scale 1.6.
local UNITS = Config.studsPerUnit * 1.6
local GRAVITY = 196.2 / UNITS
local JUMP = { at = 4.3, speed = math.sqrt(2 * GRAVITY * 7.2 / UNITS) }
JUMP.stop = JUMP.at + 2 * JUMP.speed / GRAVITY
local FLY = { from = 5.9, sink = 8.7, top = 8, down = 5.5 }
local LENGTH = { walk = 7.2, show = 11.4, idle = 6.6 }
-- Bites: when, and where from the plant.
local BITES = if clip == "show"
	then {
		{ at = 0.7, target = vector.create(0, 2.4, -6), radius = 0.6 },
		{ at = 2.0, target = vector.create(-1.6, 3.4, -5.8), radius = 0.6 },
	}
	else {}
local SPEED = {
	-- 12 studs a second, a level 4 plant's speed in the game.
	walk = { { 0, 12 / UNITS } },
	show = {
		{ 3.2, 0 },
		{ 3.6, 12 / UNITS },
		{ 5.4, 12 / UNITS },
		{ 5.8, 8 },
		{ 10.4, 8 },
		{ 10.9, 0 },
	},
	idle = { { 0, 0 } },
}

local z, y = 0, 0
local now = 0
local function step(t: number, dt: number, draw: boolean)
	local speed, inAir, rise = track(t, SPEED[clip]), false, 0
	local height
	if clip == "show" then
		if t > JUMP.at and t < JUMP.stop then
			inAir = true
			rise = JUMP.speed - GRAVITY * (t - JUMP.at)
		elseif t > FLY.from then
			if t < FLY.sink then
				rise = math.clamp((FLY.top - y) * 3, 0, 12)
			elseif y > 0 then
				rise = -FLY.down
			end
		end
		y = math.max(0, y + rise * dt)
		if t > FLY.from then
			inAir = y > Config.gait.airGap
			height = if inAir then y else nil
		end
	end
	z -= speed * dt
	local felt = math.min(speed, Config.gait.dragMax) * Config.gait.drag
	local up = math.clamp(rise, -Config.gait.dragMax, Config.gait.dragMax) * Config.gait.drag
	Shrubosaurus.drag(sim, vector.create(0, up * dt, -felt * dt), 0)
	local c = Shrubosaurus.game(Motion, Config, state, dt, speed, 1, inAir, rise, height, y)
	if clip == "idle" and t > 0.4 and t < 0.4 + Config.bored.stop then
		c = Shrubosaurus.bored(Motion, Config.bored, c, t - 0.4)
	end
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			bite = Shrubosaurus.bite(
				Motion,
				Config.bite,
				vector.create(0, Config.stand + Model.size.soilY, 0),
				b.target,
				b.radius,
				t - b.at
			)
		end
	end
	return Shrubosaurus.step(sim, c, dt, draw, bite)
end

-- Settled before the film starts: walking already, or standing.
for _ = 1, 800 do
	local speed = track(0, SPEED[clip])
	Shrubosaurus.drag(sim, vector.create(0, 0, -speed * Config.gait.drag * DT), 0)
	Shrubosaurus.step(
		sim,
		Shrubosaurus.game(Motion, Config, state, DT, speed, 1, false, 0),
		DT,
		false,
		nil
	)
end
local frames = {}
local every = math.round(200 / fps)
local spent, drawn = 0, 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local start = os.clock()
	local bones = step(now, DT, i % every == 0)
	now += DT
	spent += os.clock() - start
	if bones == nil then
		continue
	end
	drawn += 1
	local out = {}
	for name, f in bones do
		local p = f.p + vector.create(0, y, z)
		out[name] = {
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
			p.x,
			p.y,
			p.z,
			1,
		}
	end
	table.insert(frames, { t = i * DT, clock = i * DT, bones = out, show = {}, at = { 0, y, z } })
end
stdio.ewrite(`{string.format("%.3f", spent / drawn * 1000)} ms a frame\n`)
stdio.write(serde.encode("json", { frames = frames }))
