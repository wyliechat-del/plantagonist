local Dash = require("../src/shared/Rules/DashLook")
local Looks = require("../src/shared/Config/PowerUpLooks")
local PowerUps = require("../src/shared/Config/PowerUps")

return function(t)
	local D = Looks.dash
	local LASTS = PowerUps.creatures.centipede.effect.speedBurstSeconds
	local feet = { vector.create(-1, 5, 0), vector.create(1, 5, 0) }

	t.test("dash: lightning for as long as the dash, and none before or after", function()
		t.expectEqual(#Dash.sparks(D, 1, feet, 5, -0.1, LASTS), 0)
		t.expectEqual(#Dash.sparks(D, 1, feet, 5, LASTS, LASTS), 0)
		t.expectEqual(#Dash.sparks(D, 1, {}, 5, 1, LASTS), 0)
		for i = 0, 35 do
			t.expect(#Dash.sparks(D, 1, feet, 5, i / 10, LASTS) > 0)
		end
	end)

	t.test("dash: the lightning stays near the feet and over the ground", function()
		for _, scale in { 0.6, 2.6 } do
			for i = 0, 40 do
				for _, piece in Dash.sparks(D, scale, feet, 5, i / 10, LASTS) do
					local p = piece.p
					t.expect(p.y > 5 and p.y < 5 + (D.low + D.high) * scale + 0.01)
					local near = math.min(math.abs(p.x + 1), math.abs(p.x - 1))
					t.expect(near < (D.long + D.zigzag) * scale)
				end
			end
		end
	end)
end
