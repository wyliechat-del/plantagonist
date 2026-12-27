local Looks = require("../src/shared/Config/PowerUpLooks")
local Slash = require("../src/shared/Rules/SlashLook")

return function(t)
	local S = Looks.slash
	local along = vector.create(0, 0, -1)

	t.test("slash: three blades fly along, the round edge first", function()
		local pieces = Slash.blades(S, 1, vector.zero, along, 20)
		t.expectEqual(#pieces, S.blades.count * S.blades.parts * 2)
		local furthest = 0
		for _, piece in pieces do
			furthest = math.max(furthest, vector.dot(piece.p, along))
			t.expect(math.abs(vector.dot(piece.along, piece.up)) < 1e-6, "flat side square to it")
			t.expect(math.abs(vector.magnitude(piece.along) - 1) < 1e-5)
		end
		t.expect(furthest <= 20 and furthest > 19, `the front is at {furthest}`)
	end)

	t.test("slash: blades grow out of the arm, and shrink back into it", function()
		t.expectEqual(#Slash.blades(S, 1, vector.zero, along, 0), 0)
		t.expectEqual(#Slash.blades(S, 1, vector.zero, along, 40, 20), 0)
		t.expect(#Slash.blades(S, 1, vector.zero, along, 10, 20) > 0)
	end)

	t.test("slash: the arm winds up behind, throws forward and comes to rest", function()
		t.expect((Slash.throw(S, S.throw.wound) :: vector).z < 0)
		t.expect((Slash.throw(S, S.throw.through) :: vector).z > 0)
		t.expect(vector.magnitude(Slash.throw(S, S.throw.stop - 0.001) :: vector) < 1)
		t.expectEqual(Slash.throw(S, S.throw.stop), nil)
	end)
end
