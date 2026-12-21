local Plants = require("../src/shared/Config/Plants")
local Flight = require("../src/shared/Rules/Flight")

return function(t)
	t.test("normal flight climbs to flyHeight and stops on time", function()
		t.expect(not Flight.startsHigh(Plants, 2), "a take-off from the ground is normal")
		local up = Flight.vertical(Plants, false, false, 2, 2, 2)
		t.expect(up > 0, "climbs")
		t.expect(up <= Plants.flyLiftSpeed, "no faster than the lift speed")
		t.expectEqual(Flight.vertical(Plants, false, false, Plants.flyHeight, 30, 2), 0)
		t.expect(
			Flight.timeUp(Plants, false, 6 + Plants.flyGlideMaxSeconds, 6),
			"glide limit ends it"
		)
	end)

	t.test("a high take-off keeps its height, then glides down until it lands", function()
		t.expect(Flight.startsHigh(Plants, 70), "a take-off at 70 is high")
		-- Held at the take-off height even far above the normal flight height.
		t.expectEqual(Flight.vertical(Plants, false, true, 75, 80, 80), 0)
		t.expect(Flight.vertical(Plants, false, true, 70, 78, 80) > 0, "climbs back to it")
		t.expectEqual(Flight.vertical(Plants, true, true, 40, 40, 80), -Plants.flyGlideSpeed)
		t.expect(not Flight.timeUp(Plants, true, 60, 6), "no glide time limit")
	end)
end
