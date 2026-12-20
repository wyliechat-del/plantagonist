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
