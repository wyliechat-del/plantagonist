local Config = require("../src/shared/Config/Footsteps")
local Levels = require("../src/shared/Config/Levels")
local Plants = require("../src/shared/Config/Plants")
local Footsteps = require("../src/shared/Rules/Footsteps")
local Motion = require("../src/shared/Rules/SeedlingMotion") :: any

local NAMES = { "Seedling", "Budteryx", "Saplodocus", "Shrubosaurus", "Bushiraptor", "Snaposaurus" }

return function(t)
	-- Walks a level's own model at `studs` a second for `seconds` at 60 frames a
	-- second. Returns how many steps are heard, how many strides it took, and
	-- how high the foot that was heard was.
	local function walk(level: number, studs: number, seconds: number): (number, number, number)
		local name = NAMES[level]
		local config = require(`../src/shared/Config/{name}`) :: any
		local model = require(`../src/shared/Config/{name}Model`) :: any
		local own = if level == 1 then nil else require(`../src/shared/Rules/{name}Motion`) :: any
		local sim = if own then own.new(Motion, config, model) else Motion.new(model)
		local state, feet = Motion.newState(), {}
		local speed = studs / (config.studsPerUnit * Plants.scaleByLevel[level])
		local steps, strides, highest = 0, 0, 0
		local dt = 1 / 60
		for i = 1, math.round((seconds + 1) * 60) do
			local before = state.phase
			local pose = if own
				then own.game(Motion, config, state, dt, speed, 1, false, 0, nil, 0)
				else Motion.game(config, state, dt, speed, 1, false, 0)
			local bones = if own
				then own.step(sim, pose, dt, true, nil)
				else Motion.step(sim, pose, dt, true, nil)
			local heights = Footsteps.heights(Config.legs[level], bones)
			t.expect(#heights == #Config.legs[level] and heights[1] < 5, `{name}'s legs`)
			local was = {}
			for k, foot in feet do
				was[k] = foot.up
			end
			local landed = Footsteps.landed(Config, feet, heights, dt)
			if i > 60 then
				strides += (state.phase - before) % 1
				if landed > 0 then
					steps += landed
					for k, foot in feet do
						if was[k] and not foot.up then
							highest = math.max(highest, heights[k])
						end
					end
				end
			end
		end
		return steps, strides, highest
	end

	t.test("every foot is heard once a stride, as it comes down, at each level", function()
		for level, name in NAMES do
			local own = Levels.list[level].speed * Levels.studsPerSpeedUnit
			for _, studs in { own / 2, own, 24 } do
				local steps, strides, highest = walk(level, studs, 3)
				local wanted = strides * #Config.legs[level]
				t.expect(strides > 0.9, `{name} strides`)
				t.expect(math.abs(steps - wanted) <= 2, `{name} at {studs}: {steps} of {wanted}`)
				t.expect(highest < 0.6, `{name} is heard with its foot {highest} up`)
			end
		end
	end)

	t.test("a plant that stands still makes no steps", function()
		for level in NAMES do
			t.expectEqual((walk(level, 0, 2)), 0)
		end
	end)

	t.test("the steps in a recording are found", function()
		local samples = {}
		for i = 0, 180 do
			local at = i / 60
			-- A step every half second from 0.2 s, dying away over noise.
			local since = (at - 0.2) % 0.5
			local loud = if at < 0.2 then 5 else 20 + 300 * math.exp(-since * 14)
			table.insert(samples, { at = at, loud = loud })
		end
		local starts = Footsteps.find(Config.find, samples)
		t.expectEqual(#starts, 6)
		for i, at in starts do
			t.expect(math.abs(at - (0.2 + (i - 1) * 0.5)) < 0.04, `step {i} at {at}`)
		end
		-- One step at a time.
		t.expectEqual(Footsteps.length({ 0.1, 0.3 }, 1, 0.5), 0.3 - 0.1)
		t.expectEqual(Footsteps.length({ 0.1, 0.3 }, 2, 0.5), 0.5)
		t.expectEqual(#Footsteps.find(Config.find, {}), 0)
		t.expectEqual(#Footsteps.find(Config.find, { { at = 0, loud = 0 } }), 0)
	end)
end
