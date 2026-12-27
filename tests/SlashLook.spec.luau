local Looks = require("../src/shared/Config/PowerUpLooks")
local Slash = require("../src/shared/Rules/SlashLook")

return function(t)
	local S = Looks.slash
	local along = vector.create(0, 0, -1)

	t.test("slash: three blades fly along, well apart, and spin", function()
		local pieces = Slash.blades(S, 1, vector.zero, along, 20)
		t.expectEqual(#pieces, S.blades.count * S.blades.parts * 2)
		local furthest = 0
		for _, piece in pieces do
			furthest = math.max(furthest, vector.dot(piece.p, along))
			t.expect(math.abs(vector.dot(piece.along, piece.up)) < 1e-6, "flat side square to it")
			t.expect(math.abs(vector.magnitude(piece.along) - 1) < 1e-5)
		end
		t.expect(math.abs(furthest - 20) < S.blades.radius, `the front is at {furthest}`)
		-- The same blade part points another way a little later.
		local later = Slash.blades(S, 1, vector.zero, along, 20 + S.blades.turnStuds / 4)
		t.expect(math.abs(vector.dot(pieces[1].along, later[1].along)) < 0.01, "a quarter turn")
	end)

	t.test("slash: blades grow out of the arm, and shrink back into it", function()
		t.expectEqual(#Slash.blades(S, 1, vector.zero, along, 0), 0)
		t.expectEqual(#Slash.blades(S, 1, vector.zero, along, 40, 20, true), 0)
		t.expect(#Slash.blades(S, 1, vector.zero, along, 10, 20, true) > 0)
		-- They hit one after the other.
		local one = #Slash.blades(S, 1, vector.zero, along, 20.1, 20)
		t.expectEqual(one, (S.blades.count - 1) * S.blades.parts * 2)
	end)

	t.test("slash: the arm winds up behind, throws forward and comes to rest", function()
		t.expect((Slash.throw(S, S.throw.wound) :: vector).z < 0)
		t.expect((Slash.throw(S, S.throw.through) :: vector).z > 0)
		t.expect(vector.magnitude(Slash.throw(S, S.throw.stop - 0.001) :: vector) < 1)
		t.expectEqual(Slash.throw(S, S.throw.stop), nil)
	end)
end
