--[[
	Films Bushiraptor's own motion (Rules/BushiraptorMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/bushiraptor-frames.luau walk|show|idle|evolve FPS
	walk: a steady walk.
	show: stands hunting, bites four times, walks, then flies and lands.
	idle: bored: the small mouths squabble until the main head growls.
	evolve: a Shrubosaurus grows into it, with the leaves.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Bushiraptor = require("../../../src/shared/Rules/BushiraptorMotion")
local Config = require("../../../src/shared/Config/Bushiraptor")
local Model = require("../../../src/shared/Config/BushiraptorModel")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")
local Evolution = require("../../../src/shared/Config/Evolution")
local EvolutionRules = require("../../../src/shared/Rules/Evolution")
local OldConfig = require("../../../src/shared/Config/Shrubosaurus")
local OldModel = require("../../../src/shared/Config/ShrubosaurusModel")
local Shrubosaurus = require("../../../src/shared/Rules/ShrubosaurusMotion")

-- How a level 5 plant's change goes, as in the game.
local CHANGE = EvolutionRules.forLevel(Evolution, 5)

local clip = process.args[1] or "walk"
local fps = tonumber(process.args[2]) or 25
local DT = 1 / 200
local track = Motion.track
local sim = Bushiraptor.new(Motion, Config, Model)
local state = Motion.newState()

-- Level 5 is character scale 2.1. 12 studs a second is its speed in the game.
local UNITS = Config.studsPerUnit * 2.1
local WALK = 12 / UNITS
local LENGTH = { walk = 5.6, show = 14.4, idle = 7.8, evolve = 6.4 }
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
	evolve = { { 0, 0 } },
	show = { { 5.4, 0 }, { 5.9, WALK }, { 13.2, WALK }, { 13.8, 0 } },
}
local FLY = { from = 9.0, sink = 11.6, top = 5, down = 5.2 }

-- "evolve": when the change starts, and the Shrubosaurus it grows out of.
local EVOLVE = 0.5
local old, oldState = Shrubosaurus.new(Motion, OldConfig, OldModel), Motion.newState()
local function stepOld(t: number, dt: number, draw: boolean)
	local c = Shrubosaurus.game(Motion, OldConfig, oldState, dt, 0, 1, false, 0)
	if t > EVOLVE then
		c = Shrubosaurus.leave(Motion, OldConfig.leave, c, t - EVOLVE, CHANGE.swapAt)
	end
	return Shrubosaurus.step(old, c, dt, draw, nil)
end

local young = 0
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
	Bushiraptor.drag(sim, vector.create(0, 0, -felt * dt), 0)
	local c = Bushiraptor.game(Motion, Config, state, dt, speed, 1, inAir, rise, height)
	if clip == "idle" and t > 0.4 and t < 0.4 + Config.bored.stop then
		c = Bushiraptor.bored(Motion, Config.bored, c, t - 0.4)
	end
	if clip == "evolve" and t >= EVOLVE + CHANGE.swapAt then
		c = Bushiraptor.grow(Motion, Config.grow, c, t - EVOLVE - CHANGE.swapAt) or c
		young = c.young or 0
	end
	local bite
	for _, b in BITES do
		if t >= b.at and bite == nil then
			b.mouth = b.mouth or Bushiraptor.closest(sim, b.target)
			bite = Bushiraptor.bite(Motion, Config.bite, b.target, b.radius, t - b.at)
			if bite then
				bite.mouth = b.mouth
			end
		end
	end
	return Bushiraptor.step(sim, c, dt, draw, bite)
end

-- Settled before the film starts.
for _ = 1, 800 do
	step(0, DT, false)
end
z = 0
if clip == "evolve" then
	for _ = 1, 400 do
		stepOld(0, DT, false)
	end
	-- The new look's loose parts start where it takes over, not standing.
	sim = Bushiraptor.new(Motion, Config, Model)
	for _ = 1, 400 do
		step(EVOLVE + CHANGE.swapAt, DT, false)
	end
end
local function flatten(bones: any): { [string]: { number } }
	local flat = {}
	for name, f in bones do
		local p = f.p + vector.create(0, y, z)
		flat[name] =
			{ f.x.x, f.x.y, f.x.z, 0, f.y.x, f.y.y, f.y.z, 0, f.z.x, f.z.y, f.z.z, 0, p.x, p.y, p.z, 1 }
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
local frames = {}
local every = math.round(200 / fps)
local spent = 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local draw = i % every == 0
	local t = i * DT
	local start = os.clock()
	local before = clip == "evolve" and t < EVOLVE + CHANGE.swapAt
	local other = if before then stepOld(t, DT, draw) else nil
	-- Which mouth is closest goes by the last drawn place.
	local bones = if before then nil else step(t, DT, draw)
	spent += os.clock() - start
	if draw then
		local frame: any = {
			t = t,
			clock = t,
			show = {},
			at = { 0, y, z },
			bones = if bones then flatten(bones) else {},
			noBalls = t > 5.3,
		}
		if clip == "evolve" then
			-- In a level 5 plant's units, growing from level 4's size.
			local scale = EvolutionRules.scaleAt(CHANGE, 1.6, 2.1, t - EVOLVE)
			frame.scale = scale / 2.1
			frame.hidden = before
			frame.young = young
			frame.leaves = leavesAt(t - EVOLVE, 7.5 * scale / UNITS)
			if other then
				frame.other = {
					bones = flatten(other),
					show = { Young = false },
					scale = scale * OldConfig.studsPerUnit / UNITS,
				}
			end
		end
		table.insert(frames, frame)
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
