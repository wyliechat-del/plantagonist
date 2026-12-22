--[[
	Films the game's own Seedling motion (Rules/SeedlingMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/seedling-frames.luau wake|short|move|bite|bored|fly FPS
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Seedling")
local Model = require("../../../src/shared/Config/SeedlingModel")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")

local clip = process.args[1] or "wake"
local fps = tonumber(process.args[2]) or 25
local W = Config.wake
local DT = 1 / 200
local track = Motion.track
local sim = Motion.new(Model)
local state = Motion.newState()

-- What the plant does at time t in the game clips: speed, height, bites.
local GRAVITY = 196.2 / Config.studsPerUnit / 0.6
local JUMP = { at = 3.2, speed = math.sqrt(2 * GRAVITY * 7.2 / Config.studsPerUnit / 0.6) }
JUMP.stop = JUMP.at + 2 * JUMP.speed / GRAVITY
local BITES = {
	{ at = 0.6, target = vector.create(0, 1.2, -3.2), radius = 0.8 },
	{ at = 1.8, target = vector.create(-6, 1.5, -8), radius = 1 },
	{ at = 3.0, target = vector.create(7, 5, -4), radius = 0.8 },
}
local LENGTH = { wake = W.stop, short = 2.4, move = 5.2, bite = 4, bored = 4, fly = 7 }

local z, y = 0, 0
local shown
local function step(t: number, draw: boolean)
	if clip == "wake" or clip == "short" then
		local at = t + (if clip == "short" then W.shortFrom else 0)
		local c, show = Motion.wake(W, Config.stand, at)
		if clip == "short" and at > W.shortStop then
			local game = Motion.game(Config, state, DT, 0, 1, false, 0)
			c = Motion.blend(c, game, math.min((at - W.shortStop) / W.easeSeconds, 1))
		end
		shown = show
		local bones = Motion.step(sim, c, DT, draw, nil)
		if bones then
			Motion.shards(Model, at - W.shatter, bones)
		end
		return bones, at
	end
	local speed, inAir, rise = 0, false, 0
	local height
	if clip == "fly" then
		-- Up to 18 studs, along, then down at the glide's 8 studs a second.
		local units = Config.studsPerUnit * 0.6
		speed = track(t, { { 0.3, 0 }, { 0.6, 14 }, { 6.2, 14 }, { 6.5, 0 } })
		local top, down = 16.2 / units, 8 / units
		local sinkAt = 3.4
		if t > 0.5 and t < sinkAt then
			rise = math.clamp((top - y) * 3, 0, 20 / units)
		elseif t >= sinkAt and y > 0 then
			rise = -down
		end
		y = math.max(0, y + rise * DT)
		inAir = y > Config.gait.airGap
		height = if inAir then y else nil
		z -= speed * DT
		local felt = math.min(speed, Config.gait.dragMax) * Config.gait.drag
		local up = math.clamp(rise, -Config.gait.dragMax, Config.gait.dragMax) * Config.gait.drag
		Motion.drag(sim, vector.create(0, up * DT, -felt * DT), 0)
	end
	if clip == "move" then
		speed = track(t, { { 0.5, 0 }, { 0.6, 2.6 }, { 1.8, 2.6 }, { 2.0, 19.8 }, { 4.4, 19.8 }, { 4.5, 0 } })
		if t > JUMP.at and t < JUMP.stop then
			inAir = true
			rise = JUMP.speed - GRAVITY * (t - JUMP.at)
			y += rise * DT
		else
			y = 0
		end
		z -= speed * DT
		local felt = math.min(speed, Config.gait.dragMax) * Config.gait.drag
		Motion.drag(sim, vector.create(0, rise * Config.gait.drag * DT, -felt * DT), 0)
	end
	local c = Motion.game(Config, state, DT, speed, 1, inAir, rise, height)
	if clip == "bored" and t >= 0.4 and t < 0.4 + Config.bored.stop then
		c = Motion.bored(Config.bored, c, t - 0.4)
	end
	local bite
	if clip == "bite" then
		for _, b in BITES do
			if t >= b.at and bite == nil then
				bite = Motion.bite(Config.bite, vector.create(0, Config.stand + Model.size.soilY, 0), b.target, b.radius, t - b.at)
			end
		end
	end
	shown = { PotWhole = false, PotBroken = true, Cracks = true, Shards = false }
	return Motion.step(sim, c, DT, draw, bite), 99
end

for _ = 1, 400 do
	if clip == "wake" or clip == "short" then
		step(0, false)
	else
		Motion.step(sim, Motion.game(Config, state, DT, 0, 1, false, 0), DT, false, nil)
	end
end
sim.t = 0

local frames = {}
local every = math.round(200 / fps)
local spent, drawn = 0, 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local t = i * DT
	local start = os.clock()
	local bones, at = step(t, i % every == 0)
	if bones == nil then
		continue
	end
	spent += os.clock() - start
	drawn += 1
	local out = {}
	for name, f in bones do
		local p = f.p + vector.create(0, y, z)
		out[name] = {
			f.x.x, f.x.y, f.x.z, 0, f.y.x, f.y.y, f.y.z, 0,
			f.z.x, f.z.y, f.z.z, 0, p.x, p.y, p.z, 1,
		}
	end
	table.insert(frames, {
		t = at,
		clock = t,
		bones = out,
		show = shown,
		shardFade = math.clamp((W.shardSeconds - (at - W.shatter)) / W.shardFade, 0, 1),
		at = { 0, y, z },
	})
end
stdio.ewrite(`{string.format("%.3f", spent / drawn * 1000)} ms a frame\n`)
stdio.write(serde.encode("json", { frames = frames, bites = if clip == "bite" then BITES and {
	{ 0, 1.2, -3.2, 0.8 }, { -6, 1.5, -8, 1 }, { 7, 5, -4, 0.8 } } else nil }))
