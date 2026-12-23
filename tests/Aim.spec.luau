local Plants = require("../src/shared/Config/Plants")
local Combat = require("../src/shared/Config/Combat")
local Bite = require("../src/shared/Rules/Bite")
local Aim = require("../src/shared/Rules/Aim")

local origin = { x = 0, y = 0, z = 0 }
local forward = { x = 0, y = 0, z = -1 }

return function(t)
	t.test("picks the target under the click", function()
		local candidates = {
			{ key = "left", x = -5, y = 0, z = -10, radius = 1 },
			{ key = "ahead", x = 0.5, y = 0, z = -12, radius = 1 },
		}
		local best = Aim.pickOnRay(candidates, origin, forward, origin, 20, 2)
		t.expectEqual(best and best.key, "ahead")
	end)

	t.test("skips targets out of reach, behind, or off the click", function()
		local far = { { key = "far", x = 0, y = 0, z = -50, radius = 1 } }
		t.expectEqual(Aim.pickOnRay(far, origin, forward, origin, 20, 2), nil)
		local behind = { { key = "behind", x = 0, y = 0, z = 10, radius = 1 } }
		t.expectEqual(Aim.pickOnRay(behind, origin, forward, origin, 20, 2), nil)
		local aside = { { key = "aside", x = 6, y = 0, z = -10, radius = 1 } }
		t.expectEqual(Aim.pickOnRay(aside, origin, forward, origin, 20, 2), nil)
	end)

	t.test("big targets count from their edge", function()
		local big = { { key = "big", x = 0, y = 0, z = -24, radius = 5 } }
		t.expect(Aim.pickOnRay(big, origin, forward, origin, 20, 2) ~= nil)
		local wide = { { key = "wide", x = 5, y = 0, z = -10, radius = 4 } }
		t.expect(Aim.pickOnRay(wide, origin, forward, origin, 20, 2) ~= nil)
	end)

	t.test("on a tie the nearer target wins", function()
		local candidates = {
			{ key = "far", x = 0, y = 0, z = -15, radius = 1 },
			{ key = "near", x = 0, y = 0, z = -5, radius = 1 },
		}
		local best = Aim.pickOnRay(candidates, origin, forward, origin, 20, 2)
		t.expectEqual(best and best.key, "near")
	end)

	t.test("nearest picks the closest target in reach", function()
		local candidates = {
			{ key = "a", x = 8, y = 0, z = 0, radius = 1 },
			{ key = "b", x = 0, y = 0, z = 4, radius = 1 },
			{ key = "c", x = 30, y = 0, z = 0, radius = 1 },
		}
		local best = Aim.nearest(candidates, origin, 10)
		t.expectEqual(best and best.key, "b")
		t.expectEqual(Aim.nearest({ candidates[3] }, origin, 10), nil)
	end)

	t.test("a miss lands within reach", function()
		local near = Aim.missPoint(origin, { x = 3, y = 1, z = 0 }, 5)
		t.expectEqual(near.x, 3)
		local far = Aim.missPoint(origin, { x = 0, y = 2, z = -20 }, 5)
		t.expectEqual(far.z, -5)
		t.expectEqual(far.y, 2)
	end)

	t.test("a plant is clicked anywhere on its body, at every level", function()
		for level, balls in Plants.bodies do
			local scale = Plants.scaleByLevel[level]
			-- 10 studs away along -z, facing +x.
			local y = Plants.rootHeight * scale
			local body = Aim.bodyAt(balls, scale, Plants.rootHeight, 0, y, -10, 1, 0)
			local plant = {
				key = level,
				x = 0,
				y = y,
				z = -10,
				radius = Plants.radiusAtScale1 * scale,
				body = body,
			}
			for i, ball in balls do
				local at = { x = ball.ahead * scale, y = ball.up * scale, z = 0 }
				local best = Aim.pickOnRay({ plant }, at, forward, { x = 0, y = y, z = 0 }, 12, 0)
				t.expectEqual(best and best.key, level, `level {level} ball {i}`)
			end
			-- Too far from its middle, with no body to reach from.
			local from = { x = 0, y = y, z = 20 }
			t.expectEqual(Aim.pickOnRay({ plant }, from, forward, from, 12, 0), nil)
			t.expect(balls[1].up + balls[1].radius < Plants.heightAtScale1)
		end
		t.expectEqual(#Plants.bodies, #Plants.scaleByLevel)
	end)

	t.test("the nearest part of a body", function()
		local body = { { x = 0, y = 0, z = 0, radius = 1 }, { x = 5, y = 0, z = 0, radius = 2 } }
		local ball, gap = Aim.nearestBall(body, { x = 9, y = 0, z = 0 })
		t.expectEqual(ball, body[2])
		t.expectEqual(gap, 2)
	end)

	-- Two plants on flat ground, `apart` studs from middle to middle, the
	-- first facing the second, which is turned `turn` degrees from it.
	local function duel(mineLevel: number, level: number, apart: number, turn: number): boolean
		local function body(at: number, a: number, z: number)
			local scale = Plants.scaleByLevel[at]
			local y = Plants.rootHeight * scale
			return Aim.bodyAt(
				Plants.bodies[at],
				scale,
				Plants.rootHeight,
				0,
				y,
				z,
				math.sin(a),
				-math.cos(a)
			),
				Plants.radiusAtScale1 * scale,
				y
		end
		local mine, myRadius, myY = body(mineLevel, 0, 0)
		local theirs, radius, y = body(level, math.rad(turn), -apart)
		local plant = { key = level, x = 0, y = y, z = -apart, radius = radius, body = theirs }
		local reach = Bite.reachStuds(Combat, mineLevel) + myRadius
		local from = { x = 0, y = myY, z = 0 }
		return Aim.reaches(plant, from, reach, { radius = myRadius, body = mine })
	end

	t.test("every level can bite every other with their noses touching", function()
		for mine in Plants.bodies do
			for level in Plants.bodies do
				for turn = 0, 180, 90 do
					-- Slide together until they touch, then back a few studs.
					local function nose(at: number): number
						local most = 0
						for _, ball in Plants.bodies[at] do
							most = math.max(most, ball.ahead + ball.radius)
						end
						return most * Plants.scaleByLevel[at]
					end
					local apart = nose(mine) + nose(level) * math.max(0, -math.cos(math.rad(turn)))
					t.expect(duel(mine, level, apart + 4, turn), `{mine} bites {level} at {turn}`)
				end
			end
		end
	end)

	t.test("reach still ends", function()
		t.expect(duel(5, 5, 35, 180), "two Bushiraptors facing")
		t.expect(not duel(5, 5, 45, 180), "too far")
		t.expect(duel(1, 1, 10, 180) and not duel(1, 1, 14, 180), "two Seedlings")
	end)
end
