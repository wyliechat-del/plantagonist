local Looks = require("../src/shared/Config/PowerUpLooks")
local PowerUps = require("../src/shared/Config/PowerUps")
local Strangle = require("../src/shared/Rules/StrangleLook")

return function(t)
	local G = Looks.strangle
	local along = vector.create(0, 0, -1)
	local HOLD = PowerUps.families.Strangle.effect.holdSeconds
	local head = {
		p = vector.zero,
		x = vector.create(1, 0, 0),
		y = vector.create(0, 1, 0),
		z = vector.create(0, 0, 1),
	}
	local function has(pieces: { any }, colour: any): boolean
		for _, piece in pieces do
			if piece.colour == colour then
				return true
			end
		end
		return false
	end

	t.test("strangle: the vines leave the arm, fly, and end where they hit", function()
		t.expectEqual(#Strangle.flight(G, 1, vector.zero, along, 0, false), 0)
		local pieces = Strangle.flight(G, 1, vector.zero, along, 20, false, 15)
		t.expect(#pieces > 0)
		for _, piece in pieces do
			local far = vector.dot(piece.p, along)
			t.expect(far < 15 + G.flight.leaf and far > 20 - G.flight.long - G.flight.leaf)
		end
		t.expectEqual(#Strangle.flight(G, 1, vector.zero, along, 40, false, 15), 0)
	end)

	t.test("strangle: a boost turns the dark vine orange", function()
		for _, boosted in { false, true } do
			local flight = Strangle.flight(G, 1, vector.zero, along, 20, boosted)
			local wrap = Strangle.wrap(G, head, G.heads[3], 1, 2, HOLD, boosted)
			for _, pieces in { flight, wrap } do
				t.expect(has(pieces, G.colour))
				t.expectEqual(has(pieces, G.boost), boosted)
				t.expectEqual(has(pieces, G.dark), not boosted)
			end
		end
	end)

	t.test("strangle: the vines hold the head for as long as it can't move", function()
		local shape = G.heads[3]
		t.expectEqual(#Strangle.wrap(G, head, shape, 1, -0.1, HOLD, false), 0)
		t.expectEqual(#Strangle.wrap(G, head, shape, 1, HOLD, HOLD, false), 0)
		for level = 1, 6 do
			t.expect(#Strangle.wrap(G, head, G.heads[level], 1, 2, HOLD, false) > 0)
		end
		local early = #Strangle.wrap(G, head, shape, 1, 0.1, HOLD, false)
		local held = #Strangle.wrap(G, head, shape, 1, HOLD / 2, HOLD, false)
		t.expect(early > 0 and early < held)
		t.expect(#Strangle.wrap(G, head, shape, 1, HOLD - 0.1, HOLD, false) < held)
	end)
end
