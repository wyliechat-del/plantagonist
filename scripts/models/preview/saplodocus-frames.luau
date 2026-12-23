--[[
	Films Saplodocus's own motion (Rules/SaplodocusMotion) for seedling-clip.mjs:
	prints the frames as JSON.

	Usage: lune run scripts/models/preview/saplodocus-frames.luau show|slow|idle|evolve FPS
	show: stands, walks, bites, runs and jumps, then flies and lands.
	idle: bored, with a big yawn.
	evolve: growing out of a Budteryx (without the leaves).
	slow: one bite at its real speed, then at a sixth of it.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Saplodocus")
local Model = require("../../../src/shared/Config/SaplodocusModel")
local Saplodocus = require("../../../src/shared/Rules/SaplodocusMotion")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")

local clip = process.args[1] or "show"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Saplodocus.new(Motion, Config, Model)
local state = Motion.newState()

-- Saplodocus is character scale 1.1, so this makes it about 8.1 studs tall.
local UNITS = Config.studsPerUnit * 1.1
local GRAVITY = 196.2 / UNITS
local JUMP = { at = 6.0, speed = math.sqrt(2 * GRAVITY * 7.2 / UNITS) * 0.86 }
JUMP.stop = JUMP.at + 2 * JUMP.speed / GRAVITY
local FLY = { from = 7.6, sink = 9.8, top = 10, down = 7 }
local LENGTH = { show = 13, slow = 7.4, idle = 5, evolve = 2.6 }
-- Bites: when, and where from the plant.
local BITES = if clip == "show"
	then {
		{ at = 3.3, target = vector.create(0, 2.6, -5.6), radius = 0.6 },
		{ at = 4.3, target = vector.create(-1.4, 3.6, -5.4), radius = 0.6 },
	}
	elseif clip ~= "slow" then {}
	else {
		{ at = 0.8, target = vector.create(0, 2.4, -5.4), radius = 0.6 },
		{ at = 2.2, target = vector.create(0, 2.4, -5.4), radius = 0.6 },
	}

local z, y = 0, 0
local now = 0
local function step(t: number, dt: number, draw: boolean)
	local speed, inAir, rise = 0, false, 0
	local height
	if clip == "show" then
		speed = track(t, {
			{ 0.9, 0 },
			{ 1.1, 4.4 },
			{ 2.7, 4.4 },
			{ 2.95, 0 },
			{ 5.3, 0 },
			{ 5.6, 15 },
			{ 6.9, 15 },
			{ 7.1, 10 },
			{ 12.2, 10 },
			{ 12.5, 0 },
		})
		if t > JUMP.at and t < JUMP.stop then
			inAir = true
			rise = JUMP.speed - GRAVITY * (t - JUMP.at)
		elseif t > FLY.from then
			if t < FLY.sink then
				rise = math.clamp((FLY.top - y) * 3, 0, 14)
			elseif y > 0 then
				rise = -FLY.down
			end
		end
		y = math.max(0, y + rise * dt)
		if t > FLY.from then
			inAir = y > Config.gait.airGap
			height = if inAir then y else nil
		end
		z -= speed * dt
		local felt = math.min(speed, Config.gait.dragMax) * Config.gait.drag
		local up = math.clamp(rise, -Config.gait.dragMax, Config.gait.dragMax) * Config.gait.drag
		Saplodocus.drag(sim, vector.create(0, up * dt, -felt * dt), 0)
	end
	local c = Saplodocus.game(Motion, Config, state, dt, speed, 1, inAir, rise, height, y)
	if clip == "idle" and t > 0.4 and t < 0.4 + Config.bored.stop then
		c = Saplodocus.bored(Motion, Config.bored, c, t - 0.4)
	end
	if clip == "evolve" then
		c = Saplodocus.grow(Motion, Config, Model, c, t) or c
	end
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			bite = Saplodocus.bite(
				Motion,
				Config.bite,
				vector.create(0, Config.stand + Model.size.soilY, 0),
				b.target,
				b.radius,
				t - b.at
			)
		end
	end
	return Saplodocus.step(sim, c, dt, draw, bite)
end

for _ = 1, 400 do
	Saplodocus.step(sim, Saplodocus.game(Motion, Config, state, DT, 0, 1, false, 0), DT, false, nil)
end
local frames = {}
local every = math.round(200 / fps)
local spent, drawn = 0, 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	-- The second bite of "slow" runs at a sixth of its speed.
	local dt = if clip == "slow" and i * DT > 2.1 then DT / 6 else DT
	local start = os.clock()
	local bones, show = step(now, dt, i % every == 0)
	now += dt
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
	table.insert(frames, { t = i * DT, clock = i * DT, bones = out, show = show, at = { 0, y, z } })
end
stdio.ewrite(`{string.format("%.3f", spent / drawn * 1000)} ms a frame\n`)
stdio.write(serde.encode("json", { frames = frames }))
