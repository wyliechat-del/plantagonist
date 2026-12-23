--[[
	Films Shrubosaurus's own motion (Rules/ShrubosaurusMotion) for
	seedling-clip.mjs: prints the frames as JSON.

	Usage: lune run scripts/models/preview/shrubosaurus-frames.luau walk|show|idle|evolve FPS
	walk: a steady walk.
	show: stands, bites twice, runs and jumps, then flies and lands.
	idle: bored: one tentacle mouth yawns, then the other.
	evolve: a Saplodocus grows into it, with the leaves.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Shrubosaurus")
local Model = require("../../../src/shared/Config/ShrubosaurusModel")
local Shrubosaurus = require("../../../src/shared/Rules/ShrubosaurusMotion")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")
local Evolution = require("../../../src/shared/Config/Evolution")
local EvolutionRules = require("../../../src/shared/Rules/Evolution")
local OldConfig = require("../../../src/shared/Config/Saplodocus")
local OldModel = require("../../../src/shared/Config/SaplodocusModel")
local Saplodocus = require("../../../src/shared/Rules/SaplodocusMotion")

-- How a level 4 plant's change goes, as in the game.
local CHANGE = EvolutionRules.forLevel(Evolution, 4)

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
local LENGTH = { walk = 7.2, show = 11.4, idle = 6.6, evolve = 7 }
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
	evolve = { { 0, 0 } },
}

-- "evolve": when the change starts, and the Saplodocus it grows out of.
local EVOLVE = 0.5
local young = 0
local old = Saplodocus.new(Motion, OldConfig, OldModel)
local oldState = Motion.newState()
local function stepOld(t: number, dt: number, draw: boolean)
	local c = Saplodocus.game(Motion, OldConfig, oldState, dt, 0, 1, false, 0)
	if t > EVOLVE then
		c = Saplodocus.leave(Motion, OldConfig.leave, c, t - EVOLVE, CHANGE.swapAt)
	end
	return Saplodocus.step(old, c, dt, draw, nil)
end
-- The plant's scale in the game goes from level 3's to level 4's.
local function scaleAt(t: number): number
	return EvolutionRules.scaleAt(CHANGE, 1.1, 1.6, t - EVOLVE)
end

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
	if clip == "evolve" and t > EVOLVE + CHANGE.swapAt then
		c = Shrubosaurus.grow(Motion, Config.grow, c, t - EVOLVE - CHANGE.swapAt) or c
		young = c.young or 0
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
if clip == "evolve" then
	for _ = 1, 400 do
		stepOld(0, DT, false)
	end
	-- The new look's loose parts start where it takes over, not standing.
	sim = Shrubosaurus.new(Motion, Config, Model)
	for _ = 1, 400 do
		local c = Shrubosaurus.game(Motion, Config, state, DT, 0, 1, false, 0)
		c = Shrubosaurus.grow(Motion, Config.grow, c, 0)
		Shrubosaurus.step(sim, c, DT, false, nil)
	end
end
local function flat(bones: any, z: number, y: number)
	local out = {}
	for name, f in bones do
		local p = f.p + vector.create(0, y, z)
		out[name] =
			{ f.x.x, f.x.y, f.x.z, 0, f.y.x, f.y.y, f.y.z, 0, f.z.x, f.z.y, f.z.z, 0, p.x, p.y, p.z, 1 }
	end
	return out
end
local function leavesAt(t: number, scale: number)
	local list = {}
	local L = CHANGE.leaves
	local tall = 7.5 * scale
	local burst = CHANGE.flash
	local config = { leaves = L, burst = burst }
	for k = 1, L.count + burst.count do
		local at, turn, size
		if k <= L.count then
			at, turn, size = EvolutionRules.leaf(config, k, t)
		else
			at, turn, size =
				EvolutionRules.burstLeaf(config, k - L.count, t - CHANGE.flashAt)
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
local spent, drawn = 0, 0
for i = 0, math.round(LENGTH[clip] * 200) - 1 do
	local start = os.clock()
	local draw = i % every == 0
	local t = i * DT
	local before = clip == "evolve" and t <= EVOLVE + CHANGE.swapAt
	local bones, other, show
	if before then
		other, show = stepOld(t, DT, draw)
	else
		bones = step(now, DT, draw)
	end
	now += DT
	spent += os.clock() - start
	if not draw then
		continue
	end
	drawn += 1
	local frame: any = { t = t, clock = t, show = {}, at = { 0, y, z } }
	frame.bones = if bones then flat(bones, z, y) else {}
	if clip == "evolve" then
		-- In a level 4 plant's units.
		local scale = scaleAt(t)
		frame.scale = scale / 1.6
		frame.hidden = before
		frame.young = young
		frame.leaves = leavesAt(t - EVOLVE, scale / 1.6)
		if other then
			frame.other = {
				bones = flat(other, 0, 0),
				show = show,
				scale = scale * OldConfig.studsPerUnit / UNITS,
			}
		end
	end
	table.insert(frames, frame)
end
stdio.ewrite(`{string.format("%.3f", spent / drawn * 1000)} ms a frame\n`)
stdio.write(serde.encode("json", { frames = frames }))
