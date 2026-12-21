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
