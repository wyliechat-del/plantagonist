local FruitModels = require("../src/shared/Config/FruitModels")
local Motion = require("../src/shared/Rules/Motion")

return function(t)
	t.test("bounce: hops, lands, squishes and comes back", function()
		local b = FruitModels.bounce
		local function at(share)
			return Motion.bounce(share * b.seconds, b.seconds, b.height, b.squash, b.squashShare)
		end
		local hop, scale = at(0)
		t.expectEqual(hop, 0)
		t.expectEqual(scale, 1)
		hop, scale = at((1 - b.squashShare) / 2)
		t.expect(math.abs(hop - b.height) < 1e-9, "top of the hop")
		t.expectEqual(scale, 1)
		hop, scale = at(1 - b.squashShare / 2)
		t.expectEqual(hop, 0)
		t.expect(math.abs(scale - b.squash) < 1e-9, "full squish")
		hop, scale = at(1.0001)
		t.expect(hop < 0.01 and scale == 1, "starts again")
	end)

	t.test("flap: from one end to the other and back", function()
		t.expectEqual(Motion.flap(0, 1.2, -15, 15), -15)
		t.expect(math.abs(Motion.flap(0.6, 1.2, -15, 15) - 15) < 1e-9, "other end")
		t.expect(math.abs(Motion.flap(1.2, 1.2, -15, 15) + 15) < 1e-9, "back")
	end)

	t.test("fruit models: one for each forest tree's fruit, with a body colour", function()
		local Map = require("../src/shared/Config/Map")
		for _, powerUp in Map.Forest.treeFruit do
			local info = FruitModels.byPowerUp[powerUp]
			t.expect(info ~= nil, powerUp)
			t.expect(info.colours[info.body] ~= nil, "body has a colour")
		end
	end)
end
