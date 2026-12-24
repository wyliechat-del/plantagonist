--[[
	Films the Snaposauras Rex's own motion (Rules/SnaposaurasMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/snaposauras-frames.luau walk|bite|fly|rest FPS
	walk: a steady walk, its head scanning the ground.
	bite: stands, then strikes twice with the vines in its mouth.
	fly: walks, takes off, glides down and lands running.
	rest: standing.
	scripts/models/petal_clearance.py measures its vines against its petals.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Snaposauras")
local Model = require("../../../src/shared/Config/SnaposaurasModel")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")
local Snaposauras = require("../../../src/shared/Rules/SnaposaurasMotion")

local clip = process.args[1] or "walk"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Snaposauras.new(Motion, Config, Model)
local state = Motion.newState()

-- Level 6 is character scale 2.6. 12 studs a second is its speed in the game.
local WALK = 12 / (Config.studsPerUnit * 2.6)
-- A stride is this long, so a walk of whole strides loops.
local PLANTED = Config.legs.planted
local LENGTH = { walk = 7.6, bite = 5.2, fly = 8.8, rest = 1 }
local BITES = if clip == "bite"
	then {
		{ at = 0.9, target = vector.create(-1.4, 1.5, -17.0), radius = 1.0 },
		{ at = 2.9, target = vector.create(3.4, 3.6, -16.0), radius = 1.0 },
	}
	else {}
local SPEED = {
	walk = { { 0, WALK } },
	bite = { { 0, 0 } },
	rest = { { 0, 0 } },
	fly = { { 0, WALK }, { 8.8, WALK } },
}
local FLY = { from = 1.2, sink = 4.4, top = 8, down = 5.2 }

local z, y = 0, 0
local function step(t: number, dt: number, draw: boolean)
	local speed, inAir, rise, height = track(t, SPEED[clip]), false, 0, nil
	if clip == "fly" and t > FLY.from then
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
	Snaposauras.drag(sim, vector.create(0, 0, -felt * dt), 0)
	local c = Snaposauras.game(Motion, Config, state, dt, speed, 1, inAir, rise, height)
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			bite = Snaposauras.bite(Motion, Config.bite, b.target, b.radius, t - b.at)
		end
	end
	return Snaposauras.step(sim, c, dt, draw, bite)
end

for _ = 1, 800 do
	step(0, DT, false)
end
z = 0
local function flatten(bones: any): { [string]: { number } }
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
	return flat
end
local frames, every, spent = {}, math.round(200 / fps), 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local draw = i % every == 0
	local t = i * DT
	local start = os.clock()
	local bones = step(t, DT, draw)
	spent += os.clock() - start
	if draw then
		table.insert(frames, {
			t = t,
			clock = t,
			show = {},
			at = { 0, y, z },
			bones = flatten(bones),
			phase = state.phase,
		})
	end
end
stdio.ewrite(
	`{string.format("%.3f", spent / #frames * 1000)} ms a frame, planted {PLANTED}, phase from {frames[1].phase} to {frames[#frames].phase}\n`
)
local balls = {}
for i, b in BITES do
	balls[i] = { b.target.x, b.target.y, b.target.z, b.radius }
end
stdio.write(serde.encode("json", { frames = frames, bites = if #balls > 0 then balls else nil }))
