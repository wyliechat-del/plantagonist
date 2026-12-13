local Steering = require("../src/shared/Rules/Steering")

return function(t)
	t.test("moves towards a target and arrives", function()
		local x, z, arrived = Steering.moveTowards(0, 0, 10, 0, 4)
		t.expectEqual(x, 4)
		t.expectEqual(z, 0)
		t.expect(not arrived)
		x, z, arrived = Steering.moveTowards(8, 0, 10, 0, 4)
		t.expectEqual(x, 10)
		t.expect(arrived)
	end)

	t.test("flees from the nearest threat only when close", function()
		local dx, dz = Steering.fleeDirection(0, 0, { { x = 5, z = 0 }, { x = 0, z = 9 } }, 10)
		t.expectEqual(dx, -1)
		t.expectEqual(dz, 0)
		local none = Steering.fleeDirection(0, 0, { { x = 50, z = 0 } }, 10)
		t.expectEqual(none, nil)
	end)

	t.test("wander targets stay within the radius", function()
		local values = { 0.25, 1 - 1e-9 }
		local index = 0
		local function random()
			index += 1
			return values[(index - 1) % 2 + 1]
		end
		local x, z = Steering.wanderTarget(0, 0, 10, random)
		t.expect(math.sqrt(x * x + z * z) <= 10.0001)
	end)

	t.test("dodges mostly sideways, a little away", function()
		local dx, dz = Steering.dodgeDirection(0, 0, 5, 0, 1)
		t.expect(math.abs(math.sqrt(dx * dx + dz * dz) - 1) < 1e-6, "unit length")
		t.expect(dx < 0, "a little away from the threat")
		t.expect(math.abs(dz) > math.abs(dx), "mostly sideways")
	end)
	t.test("a frightened wasp rises, holds and comes back down", function()
		t.expectEqual(Steering.rise(0, 2.4, 4, 0.15, 0.85), 0)
		t.expect(math.abs(Steering.rise(0.18, 2.4, 4, 0.15, 0.85) - 2) < 0.0001, "half way up")
		t.expectEqual(Steering.rise(1.2, 2.4, 4, 0.15, 0.85), 4)
		t.expect(math.abs(Steering.rise(2.22, 2.4, 4, 0.15, 0.85) - 2) < 0.0001, "half way down")
		t.expectEqual(Steering.rise(2.4, 2.4, 4, 0.15, 0.85), 0)
	end)

	t.test("a fright hop goes up and comes back down", function()
		t.expectEqual(Steering.hop(0, 0.4, 2), 0)
		t.expect(math.abs(Steering.hop(0.2, 0.4, 2) - 2) < 0.0001, "top of the hop")
		t.expectEqual(Steering.hop(0.5, 0.4, 2), 0)
	end)

	t.test(
		"circleDirection: a quarter turn halfway through a quarter, full circle at the end",
		function()
			local x, z = Steering.circleDirection(1, 0, 0.375, 1.5, 1)
			t.expect(math.abs(x) < 1e-9 and math.abs(z - 1) < 1e-9, "quarter turn")
			x, z = Steering.circleDirection(1, 0, 0.375, 1.5, -1)
			t.expect(math.abs(z + 1) < 1e-9, "other way round")
			x, z = Steering.circleDirection(0.6, 0.8, 5, 1.5, 1)
			t.expect(math.abs(x - 0.6) < 1e-9 and math.abs(z - 0.8) < 1e-9, "back where it started")
		end
	)

	t.test(
		"hopSpeed: moves only in the air, a hop's distance per hop, still after the last",
		function()
			local seconds, forward = 0.5, 3
			local speed = Steering.hopSpeed(0.25, seconds, 3, forward, 0.2, 0.8)
			t.expect(
				math.abs(speed * 0.6 * seconds - forward) < 1e-9,
				"one hop's distance in the air"
			)
			t.expectEqual(Steering.hopSpeed(0.05, seconds, 3, forward, 0.2, 0.8), 0)
			t.expectEqual(Steering.hopSpeed(0.45, seconds, 3, forward, 0.2, 0.8), 0)
			t.expect(
				Steering.hopSpeed(1.25, seconds, 3, forward, 0.2, 0.8) > 0,
				"third hop in the air"
			)
			t.expectEqual(Steering.hopSpeed(1.6, seconds, 3, forward, 0.2, 0.8), 0)
			t.expectEqual(Steering.hopSpeed(-0.1, seconds, 3, forward, 0.2, 0.8), 0)
		end
	)
end
