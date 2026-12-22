local Map = require("../src/shared/Config/Map")
local Plants = require("../src/shared/Config/Plants")
local Flight = require("../src/shared/Rules/Flight")

return function(t)
	local tall = Map.Forest.tallTree

	t.test("normal flight climbs to flyHeight and stops on time", function()
		local up = Flight.vertical(Plants, false, 2)
		t.expect(up > 0, "climbs")
		t.expect(up <= Plants.flyLiftSpeed, "no faster than the lift speed")
		t.expectEqual(Flight.vertical(Plants, false, Plants.flyHeight), 0)
		t.expectEqual(Flight.vertical(Plants, true, 10), -Plants.flyGlideSpeed)
		t.expect(Flight.timeUp(Plants, 6 + Plants.flyGlideMaxSeconds, 6), "glide limit ends it")
	end)

	t.test("big plants fly round the safe field, not over it", function()
		local edge, turn, speed, dt = Map.Field.radius + 10, Plants.flyFieldTurn, 40, 1 / 60
		for _, start in { { 150, 0 }, { 150, 30 }, { -120, -110 }, { 0, 100 } } do
			-- Keys held straight at the middle, or past it to one side.
			for _, aim in { { 0, 0 }, { 40, 20 }, { -40, 10 } } do
				local x, z = start[1], start[2]
				local fromX, fromZ = x, z
				for _ = 1, 60 * 12 do
					local dx, dz = aim[1] - x, aim[2] - z
					local d = math.sqrt(dx * dx + dz * dz)
					local vx, vz =
						Flight.roundField(x, z, dx / d * speed, dz / d * speed, edge, turn)
					t.expect(math.abs(math.sqrt(vx * vx + vz * vz) - speed) < 1e-6, "same speed")
					x, z = x + vx * dt, z + vz * dt
					t.expect(math.sqrt(x * x + z * z) > edge - 1, "stays outside")
				end
				t.expect(math.abs(x - fromX) + math.abs(z - fromZ) > 1, "keeps moving")
			end
		end
		-- Flying past or away isn't touched; inside, it heads out.
		local vx, vz, steered = Flight.roundField(120, 0, 0, 40, edge, turn)
		t.expect(vx == 0 and vz == 40 and not steered, "past it")
		vx = Flight.roundField(edge - turn, 0, -40, 0, edge, turn)
		t.expect(vx > 39, "out again")
	end)

	t.test("from the top platform: level, then a steady drop to the ground", function()
		local startY, groundY = 80, 0
		t.expectEqual(Flight.topTargetY(tall, 0.5, startY, groundY), startY)
		t.expectEqual(Flight.topTargetY(tall, tall.flyLevelSeconds, startY, groundY), startY)
		local half = tall.flyLevelSeconds + tall.flyDropSeconds / 2
		t.expect(
			math.abs(Flight.topTargetY(tall, half, startY, groundY) - 40) < 1e-6,
			"halfway down halfway through"
		)
		local done = tall.flyLevelSeconds + tall.flyDropSeconds
		t.expectEqual(Flight.topTargetY(tall, done, startY, groundY), groundY)
		-- Level at first, on the path.
		t.expectEqual(Flight.topVertical(Plants, tall, 0.5, startY, groundY, startY), 0)
		-- Then down at the steady rate when on the path.
		local y = Flight.topTargetY(tall, half, startY, groundY)
		local down = Flight.topVertical(Plants, tall, half, startY, groundY, y)
		t.expect(math.abs(down - (groundY - startY) / tall.flyDropSeconds) < 1e-6, "steady drop")
		-- Not over while level over the platform, over on landing below it.
		t.expect(not Flight.topOver(Plants, tall, 0.5, startY, startY, true), "level part")
		t.expect(
			not Flight.topOver(Plants, tall, 2, startY, startY, true),
			"still over the platform"
		)
		t.expect(Flight.topOver(Plants, tall, 8, startY, 20, true), "landed")
		t.expect(not Flight.topOver(Plants, tall, 8, startY, 20, false), "still in the air")
	end)
end
