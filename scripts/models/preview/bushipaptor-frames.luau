--[[
	Films Bushipaptor's own motion (Rules/BushipaptorMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/bushipaptor-frames.luau walk|show|idle FPS
	walk: a steady walk.
	show: stands hunting, bites four times, walks, then flies and lands.
	idle: bored: the small mouths squabble until the main head growls.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Bushipaptor = require("../../../src/shared/Rules/BushipaptorMotion")
local Config = require("../../../src/shared/Config/Bushipaptor")
local Model = require("../../../src/shared/Config/BushipaptorModel")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")

local clip = process.args[1] or "walk"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Bushipaptor.new(Motion, Config, Model)
local state = Motion.newState()

-- Level 5 is character scale 2.1. 12 studs a second is its speed in the game.
local UNITS = Config.studsPerUnit * 2.1
local WALK = 12 / UNITS
local LENGTH = { walk = 5.6, show = 14.4, idle = 7.8 }
-- Bites: when, and where from the plant.
local BITES = if clip == "show"
	then {
		{ at = 1.3, target = vector.create(3.6, 2.2, -10.2), radius = 0.55 },
		{ at = 2.7, target = vector.create(-3.4, 6.6, -10.6), radius = 0.55 },
		{ at = 4.1, target = vector.create(-2.6, 1.4, -9.4), radius = 0.55 },
	}
	else {}
local SPEED = {
	walk = { { 0, WALK } },
	idle = { { 0, 0 } },
	show = { { 5.4, 0 }, { 5.9, WALK }, { 13.2, WALK }, { 13.8, 0 } },
}
local FLY = { from = 9.0, sink = 11.6, top = 5, down = 5.2 }

local z, y = 0, 0
local function step(t: number, dt: number, draw: boolean)
	local speed, inAir, rise, height = track(t, SPEED[clip]), false, 0, nil
	if clip == "show" and t > FLY.from then
		if t < FLY.sink then
			rise = math.clamp((FLY.top - y) * 3, 0, 7)
		elseif y > 0 then
			rise = -FLY.down
		end
		y = math.max(0, y + rise * dt)
		inAir = y > 0.3
		height = if inAir then y + 6 else nil
	end
	z -= speed * dt
	local felt = math.min(speed, Config.gait.dragMax) * Config.gait.drag
	Bushipaptor.drag(sim, vector.create(0, 0, -felt * dt), 0)
	local c = Bushipaptor.game(Motion, Config, state, dt, speed, 1, inAir, rise, height)
	if clip == "idle" and t > 0.4 and t < 0.4 + Config.bored.stop then
		c = Bushipaptor.bored(Motion, Config.bored, c, t - 0.4)
	end
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			b.mouth = b.mouth or Bushipaptor.closest(sim, b.target)
			bite = Bushipaptor.bite(Motion, Config.bite, b.mouth, b.target, b.radius, t - b.at)
		end
	end
	return Bushipaptor.step(sim, c, dt, draw, bite)
end

-- Settled before the film starts.
for _ = 1, 800 do
	step(0, DT, false)
end
z = 0
local frames = {}
local every = math.round(200 / fps)
local spent = 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local draw = i % every == 0
	local t = i * DT
	local start = os.clock()
	-- Which mouth is closest goes by the last drawn place.
	local bones = step(t, DT, draw)
	spent += os.clock() - start
	if draw then
		local flat = {}
		for name, f in bones do
			local p = f.p + vector.create(0, y, z)
			flat[name] = {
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
		table.insert(
			frames,
			{ t = t, clock = t, show = {}, at = { 0, y, z }, bones = flat, noBalls = t > 5.3 }
		)
	end
end
for _, b in BITES do
	stdio.ewrite(`bite at {b.at}: mouth {b.mouth}\n`)
end
stdio.ewrite(`{string.format("%.3f", spent / #frames * 1000)} ms a frame\n`)
local balls = {}
for i, b in BITES do
	balls[i] = { b.target.x, b.target.y, b.target.z, b.radius }
end
stdio.write(serde.encode("json", { frames = frames, bites = if #balls > 0 then balls else nil }))
