local Bodies = require("../src/shared/Config/Plants")
local Looks = require("../src/shared/Config/PowerUpLooks")
local Venom = require("../src/shared/Rules/VenomLook")

return function(t)
	local V = Looks.venom
	local at = vector.create(3, 5, -2)
	local out = vector.create(0, 0, 1)

	t.test("venom: the splash sticks to the body for as long as it lasts, then goes", function()
		local radius = 1.65
		for _, time in { 0.3, 1, 2, 3 } do
			local pieces = Venom.stuck(V, 1.1, at, radius, out, time, 4)
			t.expect(#pieces >= V.stuck.blobs, "all of it is there")
			for _, piece in pieces do
				if piece.along then
					local from = vector.magnitude(piece.p - at)
					t.expect(math.abs(from - radius) < 1e-3, "on the skin")
				end
			end
		end
		local function widest(time: number): number
			local most = 0
			for _, piece in Venom.stuck(V, 1.1, at, radius, out, time, 4) do
				most = math.max(most, piece.size.x)
			end
			return most
		end
		t.expect(widest(3.95) < widest(2) / 3, "shrinks away")
		t.expectEqual(#Venom.stuck(V, 1.1, at, radius, out, 4, 4), 0)
		t.expectEqual(#Venom.stuck(V, 1.1, at, radius, out, -0.1, 4), 0)
	end)

	t.test("venom: a spit is a bite whose mouth stays open for a while", function()
		t.expectEqual(Venom.spitTime(0.05, 0.13, 0.3), 0.05)
		t.expectEqual(Venom.spitTime(0.4, 0.13, 0.3), 0.13)
		t.expect(math.abs(Venom.spitTime(0.63, 0.13, 0.3) - 0.33) < 1e-9)
	end)

	t.test("shield: the ball goes round every level's whole body", function()
		for level, body in Bodies.bodies do
			local scale = Bodies.scaleByLevel[level]
			local balls = {}
			for _, ball in body do
				table.insert(balls, {
					x = 10,
					y = ball.up * scale,
					z = -ball.ahead * scale,
					radius = ball.radius * scale,
				})
			end
			local least = Bodies.heightAtScale1 * scale * Looks.shield.least
			local middle, size = Venom.round(balls, Looks.shield.margin, least)
			t.expect(size >= least)
			for _, ball in balls do
				local far = vector.magnitude(vector.create(ball.x, ball.y, ball.z) - middle)
				t.expect(far + ball.radius <= size / 2, `level {level}`)
			end
		end
	end)

	t.test("shield: a stream stops where it meets the ball", function()
		local reach = Venom.meets(vector.zero, out, vector.create(0, 0, 20), 5)
		t.expectEqual(reach, 15)
		t.expectEqual(Venom.meets(vector.zero, out, vector.create(9, 0, 20), 5), nil)
		t.expectEqual(Venom.meets(vector.zero, out, vector.create(0, 0, -20), 5), nil)
	end)
end
