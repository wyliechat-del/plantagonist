local Plants = require("../src/shared/Config/Plants")
local Combat = require("../src/shared/Config/Combat")
local Aim = require("../src/shared/Rules/Aim")
local Bite = require("../src/shared/Rules/Bite")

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

	-- A level's bite area with its root over the origin, facing -z.
	local function area(level: number, extra: number?)
		local scale = Plants.scaleByLevel[level]
		local height = Combat.biteHeightStuds + Plants.radiusAtScale1 * scale
		local y = Plants.rootHeight * scale
		return Aim.areaAt(Combat.biteAreas[level], scale, height, 0, y, 0, 0, -1, extra)
	end

	t.test("a miss lands within the bite area", function()
		for level, oval in Combat.biteAreas do
			local a = area(level)
			local near = Aim.missPoint(a, { x = 1, y = 1, z = a.z })
			t.expectEqual(near.x, 1)
			local ahead = Aim.missPoint(a, { x = 0, y = 2, z = -90 })
			t.expect(math.abs(a.z - ahead.z - oval.front) < 1e-6 and ahead.y == 2)
			local back = Aim.missPoint(a, { x = 0, y = 2, z = 90 })
			t.expect(math.abs(back.z - a.z - oval.behind) < 1e-6)
			-- To the side it stops on the oval's edge, on the way to the click.
			local spot = Aim.missPoint(a, { x = 50, y = 2, z = a.z - 30 })
			t.expect(math.abs((a.z - spot.z) / spot.x - 0.6) < 1e-6)
			local ball = { key = 1, x = spot.x, y = 2, z = spot.z, radius = 0.01 }
			t.expect(Aim.inArea(a, ball))
			ball.x += 0.1
			t.expect(not Aim.inArea(a, ball))
		end
	end)

	t.test("bites reach an oval: far in front, less to the sides and behind", function()
		t.expectEqual(#Combat.biteAreas, #Plants.scaleByLevel)
		for level, oval in Combat.biteAreas do
			local a = area(level)
			local middle = a.z - (oval.front - oval.behind) / 2
			local function holds(x: number, z: number, y: number?): boolean
				return Aim.inArea(a, { key = 1, x = x, y = y or 1, z = z, radius = 1 })
			end
			-- To the target's edge, so a ball of 1 stud adds 1.
			t.expect(holds(0, a.z - oval.front - 0.9) and not holds(0, a.z - oval.front - 1.1))
			t.expect(holds(0, a.z + oval.behind + 0.9) and not holds(0, a.z + oval.behind + 1.1))
			for _, s in { -1, 1 } do
				t.expect(holds(s * (oval.side + 0.9), middle))
				t.expect(not holds(s * (oval.side + 1.1), middle))
			end
			t.expect(holds(0, middle, a.y + a.height) and not holds(0, middle, a.y + a.height + 2))
			t.expect(oval.front > oval.side and oval.side > oval.behind)
			-- The server allows a bit more.
			local more = area(level, 4)
			t.expect(
				Aim.inArea(more, { key = 1, x = 0, y = 1, z = a.z - oval.front - 4, radius = 1 })
			)
		end
	end)

	t.test("levels 1 to 4 bite from the body, 5 and 6 from the main head", function()
		for level, oval in Combat.biteAreas do
			if level <= 4 then
				t.expectEqual(oval.ahead, 0)
			else
				local balls = Plants.bodies[level]
				t.expectEqual(oval.ahead, balls[#balls].ahead)
			end
		end
	end)

	-- A level's teardrop with its root over the origin, facing -z.
	local function drop(level: number, extra: number?)
		local scale = Plants.scaleByLevel[level]
		return Aim.dropAt(
			Combat.teardrop,
			Bite.rangeStuds(Combat, level),
			Combat.biteAreas[level].ahead,
			scale,
			0,
			Plants.rootHeight * scale,
			0,
			0,
			-1,
			extra
		)
	end

	t.test("shots reach a teardrop: a point at the plant, round at the far end", function()
		for level in Combat.biteAreas do
			local d = drop(level)
			local length = Bite.rangeStuds(Combat, level)
			local function holds(ahead: number, aside: number, up: number?): boolean
				local at = { key = 1, x = aside, y = d.y + (up or 0), z = d.z - ahead, radius = 0 }
				return Aim.inDrop(d, at)
			end
			t.expect(holds(length - 0.1, 0) and not holds(length + 0.1, 0))
			t.expect(holds(0.1, 0) and not holds(-0.1, 0), "nothing behind the point")
			local wide = length * Combat.teardrop.halfWidthShare
			for _, s in { -1, 1 } do
				t.expect(holds(length - wide, s * (wide - 0.1)))
				t.expect(not holds(length - wide, s * (wide + 0.1)))
				-- Its sides are straight: half as far out, half as wide.
				local lean = math.tan(math.asin(d.radius / d.middle))
				local ahead = length * 0.3
				t.expect(holds(ahead, s * (ahead * lean - 0.1)))
				t.expect(not holds(ahead, s * (ahead * lean + 0.1)))
			end
			t.expect(holds(length / 2, 0, d.height - 0.1))
			t.expect(not holds(length / 2, 0, d.height + 0.1))
			-- To the target's edge, and the server allows a bit more.
			local far = { key = 1, x = 0, y = d.y, z = d.z - length - 1.9, radius = 2 }
			t.expect(Aim.inDrop(d, far))
			far.radius = 0
			t.expect(not Aim.inDrop(d, far) and Aim.inDrop(drop(level, 4), far))
		end
	end)

	t.test("a shot at nothing ends on the teardrop's edge", function()
		local d = drop(3)
		local length = Bite.rangeStuds(Combat, 3)
		local ahead = Aim.dropEnd(d, { x = 0, y = 2, z = -500 })
		t.expect(math.abs(ahead.x) < 1e-6 and math.abs(ahead.z + length) < 1e-6)
		t.expectEqual(ahead.y, 2)
		-- Clicks at any side, and right on the plant.
		for turn = 0, 350, 10 do
			local a = math.rad(turn)
			local spot = Aim.dropEnd(d, { x = math.sin(a) * 9, y = 2, z = -math.cos(a) * 9 })
			local ball = { key = 1, x = spot.x, y = 2, z = spot.z, radius = 0.01 }
			t.expect(Aim.inDrop(d, ball), `{turn}`)
			-- Toward the side that was clicked, and past the edge there is nothing.
			t.expect(turn % 180 == 0 or spot.x * math.sin(a) > 0, `{turn}`)
			ball.x, ball.z = spot.x * 1.1, spot.z * 1.1
			t.expect(not Aim.inDrop(d, ball), `{turn}`)
		end
		local on = Aim.dropEnd(d, { x = 0, y = 2, z = 0 })
		t.expect(math.abs(on.z + length) < 1e-6)
	end)

	t.test("a primed shot picks plants in the teardrop only", function()
		local mine = { radius = 1, body = {}, drop = drop(1) }
		local function reached(x: number, z: number): boolean
			local plant = { key = 1, x = x, y = 2, z = z, radius = 1 }
			return Aim.reaches(plant, origin, 999, mine)
		end
		t.expect(reached(0, -28) and reached(7, -20))
		t.expect(not reached(0, 10) and not reached(15, -20) and not reached(8, -4))
	end)

	t.test("the area turns with the plant", function()
		local oval = Combat.biteAreas[6]
		local a = Aim.areaAt(oval, 1, 10, 0, 0, 0, 1, 0)
		local function holds(x: number, z: number): boolean
			return Aim.inArea(a, { key = 1, x = x, y = 0, z = z, radius = 0 })
		end
		t.expect(holds(oval.ahead + oval.front - 0.1, 0) and not holds(-oval.front, 0))
		t.expect(holds(oval.ahead + 5, oval.side - 0.1) and not holds(0, oval.front))
	end)

	t.test("on a phone a big plant aims at what is nearest its head", function()
		local a = area(6)
		local list = {
			{ key = "feet", x = 0, y = 1, z = a.z + 9, radius = 1 },
			{ key = "head", x = 0, y = 1, z = a.z - 3, radius = 1 },
		}
		local best = Aim.nearest(list, origin, 0, { radius = 1, body = {}, area = a })
		t.expectEqual(best and best.key, "head")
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
		local theirs, radius, y = body(level, math.rad(turn), -apart)
		local plant = { key = level, x = 0, y = y, z = -apart, radius = radius, body = theirs }
		return Aim.reaches(plant, origin, 0, { radius = 1, body = {}, area = area(mineLevel) })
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
		t.expect(duel(5, 5, 45, 180), "two Bushiraptors facing")
		t.expect(not duel(5, 5, 50, 180), "too far")
		t.expect(duel(1, 1, 10, 180) and not duel(1, 1, 14, 180), "two Seedlings")
	end)

	t.test("a small plant can sneak up behind a big one", function()
		for mine = 4, 6 do
			for level = 1, 3 do
				-- The small one is behind, and near enough to bite.
				local behind = -10
				t.expect(not duel(mine, level, behind, 0), `{mine} can't bite {level} behind it`)
			end
		end
	end)

	t.test("shots in flight still go from any part of the body", function()
		local mine = { { x = 0, y = 0, z = -10, radius = 1 } }
		local body = { { x = 0, y = 0, z = -19, radius = 1 } }
		local plant = { key = 1, x = 0, y = 0, z = -30, radius = 1, body = body }
		t.expect(Aim.reaches(plant, origin, 8, { radius = 1, body = mine }))
		t.expect(not Aim.reaches(plant, origin, 7, { radius = 1, body = mine }))
	end)
end
