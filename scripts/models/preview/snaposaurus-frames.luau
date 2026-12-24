--[[
	Films the Snaposaurus Rex's own motion (Rules/SnaposaurusMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/snaposaurus-frames.luau walk|bite|fly|sleep|evolve|rest FPS
	walk: a steady walk, its head scanning the ground.
	bite: stands, then strikes twice with the vines in its mouth.
	fly: walks, takes off, glides down and lands running.
	sleep: left alone, it lies down and sleeps, then wakes.
	evolve: a Bushiraptor grows into it, with the leaves.
	rest: standing.
	scripts/models/petal_clearance.py measures its vines against its petals.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Snaposaurus")
local Model = require("../../../src/shared/Config/SnaposaurusModel")
local Evolution = require("../../../src/shared/Config/Evolution")
local EvolutionRules = require("../../../src/shared/Rules/Evolution")
local Old = require("../../../src/shared/Rules/BushiraptorMotion")
local OldConfig = require("../../../src/shared/Config/Bushiraptor")
local OldModel = require("../../../src/shared/Config/BushiraptorModel")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")
local Snaposaurus = require("../../../src/shared/Rules/SnaposaurusMotion")

local clip = process.args[1] or "walk"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Snaposaurus.new(Motion, Config, Model)
local state = Motion.newState()

-- Level 6 is character scale 2.6. 12 studs a second is its speed in the game.
local WALK = 12 / (Config.studsPerUnit * 2.6)
-- A stride is this long, so a walk of whole strides loops.
local PLANTED = Config.legs.planted
local LENGTH = { walk = 8.48, bite = 5.2, fly = 8.8, sleep = 13, evolve = 7, rest = 1 }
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
	sleep = { { 0, 0 } },
	evolve = { { 0, 0 } },
	fly = { { 0, WALK }, { 8.8, WALK } },
}
local FLY = { from = 1.2, sink = 4.4, top = 8, down = 5.2 }

-- "sleep": when it lies down and when it wakes.
local SLEEP, WAKE = 0.4, 11.6
-- "evolve": when the change starts, and the Bushiraptor it grows out of.
local EVOLVE = 0.5
local CHANGE = EvolutionRules.forLevel(Evolution, 6)
local old, oldState = Old.new(Motion, OldConfig, OldModel), Motion.newState()
local function stepOld(t: number, dt: number, draw: boolean)
	local c = Old.game(Motion, OldConfig, oldState, dt, 0, 1, false, 0)
	if t > EVOLVE then
		c = Old.leave(Motion, OldConfig.leave, c, t - EVOLVE, CHANGE.swapAt)
	end
	return Old.step(old, c, dt, draw, nil)
end

local shine = 1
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
	Snaposaurus.drag(sim, vector.create(0, 0, -felt * dt), 0)
	local c = Snaposaurus.game(Motion, Config, state, dt, speed, 1, inAir, rise, height)
	if clip == "sleep" and t > SLEEP then
		local woke = if t > WAKE then t - WAKE else nil
		c = Snaposaurus.sleep(Motion, Config, state, c, dt, t - SLEEP, woke) or c
	elseif clip == "evolve" and t >= EVOLVE + CHANGE.swapAt then
		c = Snaposaurus.grow(Motion, Config.grow, c, t - EVOLVE - CHANGE.swapAt) or c
	end
	shine = 1 - (if c.sleep then c.sleep.eyes elseif c.grow then c.grow.eyes else 0)
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			bite = Snaposaurus.bite(Motion, Config.bite, b.target, b.radius, t - b.at)
		end
	end
	return Snaposaurus.step(sim, c, dt, draw, bite)
end

for _ = 1, 800 do
	step(0, DT, false)
end
z = 0
if clip == "evolve" then
	for _ = 1, 400 do
		stepOld(0, DT, false)
	end
	-- The new look's loose parts start where it takes over, not standing.
	sim = Snaposaurus.new(Motion, Config, Model)
	for _ = 1, 400 do
		step(EVOLVE + CHANGE.swapAt, DT, false)
	end
end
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
-- The leaves, for a plant `tall` units high.
local function leavesAt(t: number, tall: number)
	local list = {}
	local L, burst = CHANGE.leaves, CHANGE.flash
	local config = { leaves = L, burst = burst }
	for k = 1, L.count + burst.count do
		local at, turn, size
		if k <= L.count then
			at, turn, size = EvolutionRules.leaf(config, k, t)
		else
			at, turn, size = EvolutionRules.burstLeaf(config, k - L.count, t - CHANGE.flashAt)
		end
		if at then
			local colour = L.colours[k % #L.colours + 1]
			local big = size * tall
			table.insert(list, {
				at.x * tall, at.y * tall, at.z * tall, turn.x, turn.y, turn.z,
				big * L.width, big * L.length, big * L.thick, colour[1], colour[2], colour[3],
			})
		end
	end
	return if #list > 0 then list else nil
end
local frames, every, spent = {}, math.round(200 / fps), 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local draw = i % every == 0
	local t = i * DT
	local start = os.clock()
	local before = clip == "evolve" and t < EVOLVE + CHANGE.swapAt
	local other = if before then stepOld(t, DT, draw) else nil
	local bones = if before then {} else step(t, DT, draw)
	spent += os.clock() - start
	if draw then
		local frame: any = {
			t = t,
			clock = t,
			show = {},
			at = { 0, y, z },
			bones = flatten(bones),
			phase = state.phase,
			shine = { EyeR = shine, EyeL = shine },
		}
		if clip == "evolve" then
			-- In a level 6 plant's units, growing from level 5's size.
			local units = Config.studsPerUnit * 2.6
			local scale = EvolutionRules.scaleAt(CHANGE, 2.1, 2.6, t - EVOLVE)
			frame.scale = scale / 2.6
			frame.hidden = before
			frame.leaves = leavesAt(t - EVOLVE, 7.5 * scale / units)
			if other then
				frame.other = {
					bones = flatten(other),
					show = { Young = false },
					scale = scale * OldConfig.studsPerUnit / units,
				}
			end
		end
		table.insert(frames, frame)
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
