local Creatures = require("../src/shared/Config/Creatures")
local CowMoves = require("../src/shared/Config/CowMoves")
local Map = require("../src/shared/Config/Map")
local Cows = require("../src/shared/Rules/Cows")

return function(t)
	local config = Creatures.cows
	local field = Map.Grassland.cowFields[1]

	local function seeded(): () -> number
		local seed = 7
		return function(): number
			seed = (seed * 9301 + 49297) % 233280
			return seed / 233280
		end
	end

	t.test("pen cows walk 3 s, stop 3 s, and stay in the pen", function()
		local random = seeded()
		local cow =
			{ x = field.x, z = field.z, heading = 0.3, mode = "walk", timer = 0, turnTo = 0 }
		local dt = 1 / 15
		local paused, turns, lastMode = 0, 0, cow.mode
		local half = field.size / 2
		for _ = 1, 15 * 600 do
			Cows.step(cow, dt, field, config, random)
			if cow.mode ~= lastMode then
				if cow.mode == "pause" then
					paused += 1
				elseif cow.mode == "turn" then
					turns += 1
					local turn = math.deg(math.abs(Cows.angleBetween(cow.heading, cow.turnTo)))
					t.expect(turn >= config.turnMin - 1e-6, "turns at least turnMin")
				end
				lastMode = cow.mode
			end
			t.expect(
				math.abs(cow.x - field.x) < half and math.abs(cow.z - field.z) < half,
				"in the pen"
			)
		end
		-- 600 s of 3 s walks and 3 s stops: about 100 stops (turns add walk time).
		t.expect(paused > 60 and paused <= 101, "stops every 3 s")
		t.expect(turns > 0, "turns at the fence")
	end)

	t.test("the cows stop one after another, and stay that way", function()
		local random = seeded()
		local cows, starts = {}, {}
		for i = 1, config.count do
			local pen = Map.Grassland.cowFields[(i - 1) % #Map.Grassland.cowFields + 1]
			cows[i] = {
				x = pen.x,
				z = pen.z,
				heading = i,
				mode = "walk",
				timer = Cows.startTimer(i, config.count, 1234.5, config),
				turnTo = 0,
				pen = pen,
			}
			starts[i] = {}
		end
		local dt = 1 / 15
		for frame = 1, 15 * 1200 do
			for i, cow in cows do
				local before = cow.mode
				Cows.step(cow, dt, cow.pen, config, random)
				if cow.mode == "pause" and before ~= "pause" then
					table.insert(starts[i], frame * dt)
				end
			end
		end
		-- Every stop keeps its cow's place in the 6 s cycle, to within a
		-- couple of turns at the fence.
		local cycle = config.walkSeconds + config.pauseSeconds
		local slack = 2 * config.turnMax / config.turnSpeed
		local slots = {}
		for i, list in starts do
			t.expect(#list > 190, "keeps stopping")
			slots[i] = math.huge
			for _, at in list do
				slots[i] = math.min(slots[i], (at - list[1] + cycle / 2) % cycle - cycle / 2)
			end
			slots[i] = (slots[i] + list[1]) % cycle
			for _, at in list do
				local late = (at - slots[i] + dt) % cycle
				t.expect(late <= slack + dt, `cow {i} stopped {late} s off its place`)
			end
		end
		table.sort(slots)
		for i = 1, #slots do
			local gap = ((slots[i % #slots + 1] or 0) - slots[i]) % cycle
			t.expect(math.abs(gap - cycle / config.count) < 0.2, `stops {gap} s apart`)
		end
	end)

	t.test("a tossed cow sits on its backside, then stands", function()
		local pitch = Cows.sitPitch(config.sitSeconds - 0.01, config) :: number
		t.expect(math.abs(math.deg(pitch) - config.sitDegrees) < 1e-6, "sits for sitSeconds")
		t.expectEqual(Cows.sitPitch(config.sitSeconds + config.standSeconds, config), nil)
		-- Something always rests on the ground, nothing goes under it.
		for step = 0, 20 do
			local at = math.rad(config.sitDegrees) * step / 20
			local _, up = Cows.sitOffset(at, config)
			local lowest = math.huge
			for _, point in config.sitPoints do
				local height = up
					+ point[1] * math.sin(at)
					+ (point[2] - config.standHeight) * math.cos(at)
				lowest = math.min(lowest, height)
			end
			t.expect(math.abs(lowest) < 1e-6, "rests on the ground")
		end
		local forward, up = Cows.sitOffset(0, config)
		t.expect(math.abs(forward) < 1e-9 and math.abs(up - config.standHeight) < 1e-9, "upright")
	end)

	t.test("a stop lasts pauseSeconds", function()
		local cow = { x = field.x, z = field.z, heading = 0, mode = "pause", timer = 0, turnTo = 0 }
		Cows.step(cow, config.pauseSeconds - 0.1, field, config, seeded())
		t.expectEqual(cow.mode, "pause")
		Cows.step(cow, 0.2, field, config, seeded())
		t.expectEqual(cow.mode, "walk")
	end)

	t.test("fence turn points back into the pen", function()
		local random = seeded()
		local edge = field.x + field.size / 2 - 1
		for _, heading in { 0, 0.4, -0.4, 1.2, -1.2 } do
			local cow = { x = edge, z = field.z + 10, heading = heading }
			local h = Cows.fenceTurn(cow, field, config, random)
			t.expect(math.cos(h) < 0 or math.abs(math.cos(h)) < 1e-6, "away from the +x fence")
		end
	end)

	t.test("walkTo reaches the point and faces it", function()
		local cow = { x = 0, z = 0, heading = 0 }
		t.expectEqual(Cows.walkTo(cow, { 0, 10 }, 3), false)
		t.expect(math.abs(cow.z - 3) < 1e-9 and math.abs(cow.heading - math.pi / 2) < 1e-9)
		t.expectEqual(Cows.walkTo(cow, { 0, 10 }, 8), true)
		t.expectEqual(cow.z, 10)
	end)

	t.test("cow moves: walk, pause and held", function()
		local events = {}
		for _, m in CowMoves.moves do
			if m.event then
				events[m.event] = true
			end
		end
		t.expect(events.pause and events.held, "both events")
		t.expect(CowMoves.walkSpeed == config.speed, "walk drawn for the game speed")
		t.expect(CowMoves.pauseSeconds == config.pauseSeconds, "pause matches")
	end)
end
