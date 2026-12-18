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

	t.test(
		"stepWalked/stepSpeed: forward only during steps, a step's distance each, loops round",
		function()
			local steps = { { 0, 0.25 }, { 0.5, 0.75 } }
			t.expectEqual(Steering.stepWalked(0, steps, 0.2), 0)
			t.expect(
				math.abs(Steering.stepWalked(0.125, steps, 0.2) - 0.1) < 1e-9,
				"halfway through a step"
			)
			t.expect(math.abs(Steering.stepWalked(0.4, steps, 0.2) - 0.2) < 1e-9, "one step done")
			t.expect(math.abs(Steering.stepWalked(1, steps, 0.2) - 0.4) < 1e-9, "two steps done")
			-- Still in the pause after a step (loop of 8 s: 0.25..0.5 is 2..4 s).
			t.expectEqual(Steering.stepSpeed(3, 0.1, 8, steps, 0.2), 0)
			t.expect(Steering.stepSpeed(1, 0.1, 8, steps, 0.2) > 0, "moving mid step")
			-- Summed over a whole loop in small ticks it goes two steps.
			local gone, dt = 0, 1 / 60
			for i = 1, 8 * 60 do
				gone += Steering.stepSpeed(i * dt + 7, dt, 8, steps, 0.2) * dt
			end
			t.expect(math.abs(gone - 0.4) < 1e-6, "a loop is two steps")
		end
	)

	t.test("stepWalked linear: a steady speed over the step", function()
		local steps = { { 0, 0.5 } }
		t.expect(
			math.abs(Steering.stepWalked(0.125, steps, 1.8, true) - 0.45) < 1e-9,
			"a quarter of the step"
		)
		t.expect(math.abs(Steering.stepWalked(0.7, steps, 1.8, true) - 1.8) < 1e-9, "step done")
		local early = Steering.stepSpeed(0.36, 0.1, 3.6, steps, 1.8, true)
		local late = Steering.stepSpeed(1.4, 0.1, 3.6, steps, 1.8, true)
		t.expect(
			math.abs(early - 1) < 1e-9 and math.abs(late - 1) < 1e-9,
			"1 stud a second all through"
		)
		t.expectEqual(Steering.stepSpeed(2.5, 0.1, 3.6, steps, 1.8, true), 0)
	end)

	t.test("flight: the beetle stays put, flies up and away, lands", function()
		local along, height = Steering.flight(0.3, 0.5, 0.6, 0.75, 0.9)
		t.expectEqual(along, 0)
		t.expectEqual(height, 0)
		along, height = Steering.flight(0.7, 0.5, 0.6, 0.75, 0.9)
		t.expect(along > 0 and along < 1, "part way along")
		t.expectEqual(height, 1)
		along, height = Steering.flight(0.95, 0.5, 0.6, 0.75, 0.9)
		t.expectEqual(along, 1)
		t.expectEqual(height, 0)
		local _, half = Steering.flight(0.55, 0.5, 0.6, 0.75, 0.9)
		t.expect(math.abs(half - 0.5) < 1e-9, "half way up")
	end)

	t.test("alongTrack: straight between points, held at the ends", function()
		local track = { { 0, 0 }, { 0.1, 0 }, { 0.5, 1 }, { 1, 2 } }
		t.expectEqual(Steering.alongTrack(track, -1), 0)
		t.expectEqual(Steering.alongTrack(track, 0.05), 0)
		t.expect(math.abs(Steering.alongTrack(track, 0.3) - 0.5) < 1e-9, "halfway up")
		t.expect(math.abs(Steering.alongTrack(track, 0.75) - 1.5) < 1e-9, "on the last piece")
		t.expectEqual(Steering.alongTrack(track, 2), 2)
	end)

	t.test("leapSwimSpeed: the leap's speed, then the faster swim", function()
		t.expectEqual(Steering.leapSwimSpeed(0, 1, 6, 9), 6)
		t.expectEqual(Steering.leapSwimSpeed(0.99, 1, 6, 9), 6)
		t.expectEqual(Steering.leapSwimSpeed(1, 1, 6, 9), 9)
		t.expectEqual(Steering.leapSwimSpeed(2.5, 1, 6, 9), 9)
	end)

	t.test("blowfish flee: slow puff, fast bounces, lift and bounce", function()
		t.expectEqual(Steering.puffSpeed(0.2, 3, 0.5, 1, 3), 1)
		t.expectEqual(Steering.puffSpeed(1.5, 3, 0.5, 1, 3), 3)
		t.expectEqual(Steering.puffSpeed(2.8, 3, 0.5, 1, 3), 1)
		local share, bounce = Steering.puffLift(0, 3, 0.5, 3, 1.2)
		t.expectEqual(share, 0)
		t.expectEqual(bounce, 0)
		share, bounce = Steering.puffLift(0.5 + 1 / 3, 3, 0.5, 3, 1.2)
		t.expectEqual(share, 1)
		t.expect(math.abs(bounce - 1.2) < 1e-9, "top of the first bounce")
		share = Steering.puffLift(2.99, 3, 0.5, 3, 1.2)
		t.expect(share < 0.01, "back down at the end")
	end)

	t.test("blowfish swim: under, then up, a new dive each cycle", function()
		local up, dive = Steering.diveCycle(0.75, 1.5, 1.5, 0.4)
		t.expectEqual(up, 0)
		t.expectEqual(dive, 0)
		up, dive = Steering.diveCycle(2.5, 1.5, 1.5, 0.4)
		t.expectEqual(up, 1)
		t.expectEqual(dive, 0)
		up, dive = Steering.diveCycle(3.1, 1.5, 1.5, 0.4)
		t.expectEqual(dive, 1)
		t.expect(up > 0 and up < 1, "easing down")
		local x, z = Steering.turnedTarget(0, 0, 0, -1, 90, 10)
		t.expect(math.abs(math.abs(x) - 10) < 1e-9 and math.abs(z) < 1e-9, "a quarter turn")
		x, z = Steering.turnedTarget(0, 0, 0, -1, 0, 10)
		t.expect(math.abs(z + 10) < 1e-9, "straight on")
	end)
end
