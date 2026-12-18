local FlyModel = require("../src/shared/Config/FlyModel")
local FruitModels = require("../src/shared/Config/FruitModels")
local Map = require("../src/shared/Config/Map")
local Motion = require("../src/shared/Rules/Motion")
local NutModel = require("../src/shared/Config/NutModel")
local SnakeModel = require("../src/shared/Config/SnakeModel")
local SnakeMoves = require("../src/shared/Config/SnakeMoves")
local ToadModel = require("../src/shared/Config/ToadModel")
local ToadMoves = require("../src/shared/Config/ToadMoves")
local CreaturesConfig = require("../src/shared/Config/Creatures")
local MantisModel = require("../src/shared/Config/MantisModel")
local MantisMoves = require("../src/shared/Config/MantisMoves")
local EelMoves = require("../src/shared/Config/EelMoves")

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

	t.test("keyframes: rain cloud puffs fly in, join, then shrink and fade", function()
		local Cloud = require("../src/shared/Config/RainCloudModel")
		for _, move in Cloud.moves do
			local keys = move.keys
			local offset, scale, turn, opacity = Motion.keys(keys, 1)
			if move.event == "rainWarning" then
				local startOffset, startScale = Motion.keys(keys, 0)
				t.expect(math.abs(startOffset[1]) + math.abs(startOffset[3]) > 10, "starts far out")
				t.expectEqual(startScale[1], 0)
				t.expectEqual(offset[1], 0)
				t.expectEqual(offset[3], 0)
				t.expectEqual(scale[1], 1)
				t.expectEqual(turn, 0)
				t.expectEqual(opacity, 1)
			else
				t.expectEqual(opacity, 0)
				t.expect(scale[1] < 1, "shrinks")
				local _, _, _, first = Motion.keys(keys, 0)
				t.expectEqual(first, 1)
			end
			t.expect(Cloud.colours[move.parts[1]] ~= nil, "moved part has a colour")
		end
		-- Halfway between two keys it is eased between them.
		local offset = Motion.keys(
			{ { 0, { 0, 0, 0 }, { 1, 1, 1 }, 0 }, { 1, { 10, 0, 0 }, { 1, 1, 1 }, 0 } },
			0.5
		)
		t.expect(math.abs(offset[1] - 5) < 1e-9, "eased middle")
	end)

	t.test("fruit models: one for each forest tree's fruit, with a body colour", function()
		for _, powerUp in Map.Forest.treeFruit do
			local info = FruitModels.byPowerUp[powerUp]
			t.expect(info ~= nil, powerUp)
			t.expect(info.colours[info.body] ~= nil, "body has a colour")
		end
	end)

	t.test("entry spin: one full turn, slowing to a stop", function()
		local spin = Map.Conservatory.spawn
		local seconds, turns = spin.spinSeconds, spin.spinTurns
		t.expectEqual(Motion.spin(0, seconds, turns), 0)
		t.expect(math.abs(Motion.spin(seconds, seconds, turns) - turns * 2 * math.pi) < 1e-9)
		t.expectEqual(
			Motion.spin(seconds * 2, seconds, turns),
			Motion.spin(seconds, seconds, turns)
		)
		local first = Motion.spin(seconds / 4, seconds, turns)
		local last = Motion.spin(seconds, seconds, turns)
			- Motion.spin(seconds * 3 / 4, seconds, turns)
		t.expect(first > last, "faster at the start")
	end)

	t.test("fly model: every moving part has a colour, moves loop in step with the clip", function()
		for _, move in FlyModel.moves do
			for _, name in move.parts do
				t.expect(FlyModel.colours[name] ~= nil, `{name} has a colour`)
			end
			local seconds = FlyModel.loopSeconds / move.cycles
			t.expect(math.abs(Motion.flap(0, seconds, move.from, move.to) - move.from) < 1e-9)
			t.expect(
				math.abs(Motion.flap(seconds / 2, seconds, move.from, move.to) - move.to) < 1e-9
			)
		end
		t.expect(FlyModel.colours[FlyModel.body] ~= nil, "body has a colour")
		t.expect(FlyModel.height > 0 and FlyModel.height < FlyModel.modelHeight * 2)
	end)

	t.test("nut rock: upright and full size at the start, smaller at the ends", function()
		local angle, size = Motion.rock(0, NutModel.rockSeconds, NutModel.swing, NutModel.shrink)
		t.expectEqual(angle, 0)
		t.expectEqual(size, 1)
		angle, size = Motion.rock(
			NutModel.rockSeconds / 4,
			NutModel.rockSeconds,
			NutModel.swing,
			NutModel.shrink
		)
		t.expect(math.abs(angle - NutModel.swing) < 1e-9, "full swing")
		t.expect(math.abs(size - (1 - NutModel.shrink)) < 1e-9, "shrunk")
		t.expect(NutModel.colours[NutModel.body] ~= nil, "body has a colour")
	end)

	t.test("drop: a liquid fire drop falls, grows and fades out", function()
		local drop = { gravity = 6, size = 0.2, sizeEnd = 0.6, life = 1, fade = 0.5 }
		local fall, size, opacity = Motion.drop(0, drop)
		t.expectEqual(fall, 0)
		t.expectEqual(size, 0.2)
		t.expectEqual(opacity, 1)
		fall, size, opacity = Motion.drop(0.75, drop)
		t.expect(math.abs((fall :: number) - 1.6875) < 1e-9, "fallen")
		t.expect(math.abs(size - 0.5) < 1e-9, "grown")
		t.expect(math.abs(opacity - 0.5) < 1e-9, "fading")
		t.expectEqual((Motion.drop(1.1, drop)), nil)
	end)

	t.test("flatTilt: finds a tipped ring's up and gives straight up for a flat one", function()
		-- A ring tipped 45 degrees: y rises with z.
		local tipped = {}
		local flat = {}
		for i = 0, 5 do
			local angle = i * math.pi / 3
			local x, z = math.cos(angle) * 8, math.sin(angle) * 5
			table.insert(tipped, { x + 3, z + 2, z })
			table.insert(flat, { x, 4, z })
		end
		local up, middle = Motion.flatTilt(tipped)
		t.expect(math.abs(up[1]) < 1e-9, "no tilt sideways")
		t.expect(math.abs(up[2] - math.sqrt(0.5)) < 1e-9, "45 degrees")
		t.expect(math.abs(up[3] + math.sqrt(0.5)) < 1e-9, "leans back")
		t.expect(math.abs(middle[1] - 3) < 1e-9 and math.abs(middle[2] - 2) < 1e-9, "middle")
		up = Motion.flatTilt(flat)
		t.expect(math.abs(up[2] - 1) < 1e-9, "flat ring is straight up")
		up = Motion.flatTilt({ { 0, 0, 0 }, { 1, 1, 1 } })
		t.expectEqual(up[2], 1)
	end)

	t.test("flatTilt: the rain cloud model's puffs are tipped up", function()
		-- Blob middles from models/creatures/RainCloud.json.
		local up = Motion.flatTilt({
			{ -2.401, -0.463, -4.5 },
			{ 6.802, 1.252, -1.487 },
			{ 6.503, 5.071, 1.444 },
			{ 1.5, 7.989, 4.5 },
			{ -6.102, 5.471, 1.458 },
			{ -7.803, 1.402, -0.97 },
		})
		local degrees = math.deg(math.acos(up[2]))
		t.expect(degrees > 30 and degrees < 60, `tipped about 45 degrees, got {degrees}`)
	end)

	t.test("jolt: the forest gate jumps open, is stopped and swings shut", function()
		local gate = Map.Forest.gate
		local function at(seconds)
			return Motion.jolt(
				seconds,
				gate.joltDegrees,
				gate.joltOpenSeconds,
				gate.joltCloseSeconds
			)
		end
		t.expectEqual(at(-1), 0)
		t.expectEqual(at(0), 0)
		t.expect(
			math.abs(at(gate.joltOpenSeconds) - gate.joltDegrees) < 1e-6,
			"stopped at the most"
		)
		t.expectEqual(at(gate.joltOpenSeconds + gate.joltCloseSeconds), 0)
		local most = 0
		for i = 1, 100 do
			local value = at(i / 100 * (gate.joltOpenSeconds + gate.joltCloseSeconds))
			t.expect(value >= 0, "never swings the other way")
			most = math.max(most, value)
		end
		t.expect(most <= gate.joltDegrees + 1e-9, "never past the chain")
		t.expect(
			gate.bangSeconds > gate.joltOpenSeconds + gate.joltCloseSeconds,
			"settles between bangs"
		)
	end)

	t.test("spread: the pineapple crown fans out only while landing", function()
		local b = FruitModels.bounce
		t.expectEqual(Motion.spread(0, b.seconds, b.squashShare), 0)
		t.expectEqual(Motion.spread(b.seconds * 0.5, b.seconds, b.squashShare), 0)
		local most = Motion.spread(b.seconds * (1 - b.squashShare / 2), b.seconds, b.squashShare)
		t.expect(math.abs(most - 1) < 1e-9, "fully out mid landing")
		t.expect(FruitModels.pineapple.model == "PineappleSpecial", "pineapple model name")
		t.expectEqual(FruitModels.byFamily.SpecialMove, "pineapple")
	end)

	t.test("slerp: ends on its quaternions and stays unit length", function()
		local a, b = { 0, 0, 0, 1 }, { math.sin(math.pi / 4), 0, 0, math.cos(math.pi / 4) }
		local function near(q, r)
			for i = 1, 4 do
				if math.abs(q[i] - r[i]) > 1e-6 then
					return false
				end
			end
			return true
		end
		t.expect(near(Motion.slerp(a, b, 0), a), "starts at a")
		t.expect(near(Motion.slerp(a, b, 1), b), "ends at b")
		local half = Motion.slerp(a, b, 0.5)
		t.expect(
			near(half, { math.sin(math.pi / 8), 0, 0, math.cos(math.pi / 8) }),
			"half the turn"
		)
		-- The same turn written with the other sign goes the short way.
		local flipped = Motion.slerp(a, { -b[1], 0, 0, -b[4] }, 0.5)
		t.expect(math.abs(math.abs(flipped[4]) - math.cos(math.pi / 8)) < 1e-6, "short way")
	end)

	t.test("pose: snake keys start and end at rest and blend to rest", function()
		local flee = 0
		for _, move in SnakeMoves do
			t.expect(#move.keys >= 2, "each move has keys")
			for i = 2, #move.keys do
				t.expect(move.keys[i][1] >= move.keys[i - 1][1], "keys in order")
			end
			if move.event == "flee" then
				flee += 1
				for _, share in { 0, 1 } do
					local offset, scale, turn = Motion.pose(move.keys, share, move.linear)
					t.expect(
						math.abs(offset[1]) + math.abs(offset[2]) + math.abs(offset[3]) < 1e-3,
						"no offset"
					)
					t.expect(math.abs(scale[3] - 1) < 1e-3, "full size")
					t.expect(math.abs(turn[4]) > 0.9999, "no turn")
				end
			end
			if move.still then
				local offset, scale, turn = Motion.pose(move.keys, 0.37, move.linear, 0)
				t.expectEqual(offset[1], 0)
				t.expectEqual(scale[3], 1)
				t.expect(math.abs(turn[4]) > 0.9999, "blended to rest")
			end
		end
		t.expect(flee > 30, "flee moves")
		-- A key time hits that key exactly.
		local move = SnakeMoves[2]
		local key = move.keys[3]
		local offset = Motion.pose(move.keys, key[1], move.linear)
		t.expect(math.abs(offset[2] - key[3]) < 1e-9, "on the key")
	end)

	t.test("stillBlend: the slither eases out and back in around the flee", function()
		local seconds, blend = SnakeModel.fleeSeconds, SnakeModel.blendSeconds
		t.expectEqual(Motion.stillBlend(0, seconds, blend), 1)
		t.expectEqual(Motion.stillBlend(blend / 2, seconds, blend), 0.5)
		t.expectEqual(Motion.stillBlend(seconds / 2, seconds, blend), 0)
		t.expectEqual(Motion.stillBlend(seconds, seconds, blend), 1)
	end)

	t.test("toad moves: known parts, keys in order, each loop ends where it starts", function()
		for _, move in ToadMoves.moves do
			for _, name in move.parts do
				t.expect(ToadModel.colours[name] ~= nil, `{name} has a colour`)
			end
			t.expect(#move.keys >= 2, "each move has keys")
			t.expectEqual(move.keys[1][1], 0)
			t.expectEqual(move.keys[#move.keys][1], 1)
			for i = 2, #move.keys do
				t.expect(move.keys[i][1] > move.keys[i - 1][1], "keys in order, no two at one time")
			end
			local a, sa, ta, oa = Motion.keys(move.keys, 0)
			local b, sb, tb, ob = Motion.keys(move.keys, 1)
			t.expect(
				math.abs(a[2] - b[2]) + math.abs(sa[3] - sb[3]) + math.abs(ta - tb) < 1e-6,
				"same pose"
			)
			t.expectEqual(oa, ob)
		end
		t.expect(
			ToadMoves.loopSeconds > ToadMoves.hops * ToadMoves.hopSeconds,
			"time to sit after the hops"
		)
		t.expect(
			math.abs(ToadMoves.fleeSeconds - ToadMoves.leaps * ToadMoves.leapSeconds) < 1e-6,
			"the flee is its leaps"
		)
	end)

	t.test("keys: linear keys blend straight, others ease", function()
		local keys = { { 0, { 0, 0, 0 }, { 1, 1, 1 }, 0 }, { 1, { 0, 0, 0 }, { 1, 1, 1 }, 10 } }
		local _, _, eased = Motion.keys(keys, 0.25)
		local _, _, straight = Motion.keys(keys, 0.25, true)
		t.expect(math.abs(straight - 2.5) < 1e-9, "a quarter of the way")
		t.expect(eased < straight, "eased starts slower")
		-- Between dense keys it lands on the right pair.
		local dense = {}
		for i = 0, 10 do
			table.insert(dense, { i / 10, { 0, 0, 0 }, { 1, 1, 1 }, i })
		end
		local _, _, turn = Motion.keys(dense, 0.55, true)
		t.expect(math.abs(turn - 5.5) < 1e-9, "between keys 6 and 7")
		local _, _, last = Motion.keys(dense, 1, true)
		t.expectEqual(last, 10)
	end)

	t.test(
		"mantis moves: known parts, unit axes, loops end where they start, prays at rest",
		function()
			local flee = 0
			for _, move in MantisMoves.moves do
				for _, name in move.parts do
					t.expect(MantisModel.colours[name] ~= nil, `{name} has a colour`)
				end
				local a = move.axis
				t.expect(math.abs(a[1] * a[1] + a[2] * a[2] + a[3] * a[3] - 1) < 1e-3, "unit axis")
				t.expectEqual(move.keys[1][1], 0)
				t.expectEqual(move.keys[#move.keys][1], 1)
				for i = 2, #move.keys do
					t.expect(
						move.keys[i][1] > move.keys[i - 1][1],
						"keys in order, no two at one time"
					)
				end
				local _, _, ta = Motion.keys(move.keys, 0, move.linear)
				local _, _, tb = Motion.keys(move.keys, 1, move.linear)
				t.expect(math.abs(ta - tb) < 1e-6, "same turn at both ends")
				if move.event == "flee" then
					flee += 1
					t.expect(math.abs(ta) < 1e-6, "the flee starts and ends at rest")
				end
			end
			t.expect(flee >= 5, "rear and both front legs fold")
			t.expectEqual(CreaturesConfig.frightCoil.mantis.seconds, MantisMoves.fleeSeconds)
		end
	)

	t.test("eel moves: coloured parts, flee starts and ends at rest, swim loops", function()
		local flee = 0
		for _, move in EelMoves.moves do
			for _, name in move.parts do
				t.expect(EelMoves.colours[name] ~= nil, `{name} has a colour`)
			end
			t.expect(#move.keys >= 2, "each move has keys")
			for i = 2, #move.keys do
				t.expect(move.keys[i][1] >= move.keys[i - 1][1], "keys in order")
			end
			local a, _, qa = Motion.pose(move.keys, 0, move.linear)
			local b, _, qb = Motion.pose(move.keys, 1, move.linear)
			if move.event == "flee" then
				flee += 1
				for _, pose in { { a, qa }, { b, qb } } do
					local o, q = pose[1], pose[2]
					t.expect(math.abs(o[1]) + math.abs(o[2]) + math.abs(o[3]) < 1e-3, "no offset")
					t.expect(math.abs(q[4]) > 0.9999, "no turn")
				end
			else
				-- A loop ends where it starts.
				for i = 1, 3 do
					t.expect(math.abs(a[i] - b[i]) < 1e-3, "offset loops")
				end
				local dot = qa[1] * qb[1] + qa[2] * qb[2] + qa[3] * qb[3] + qa[4] * qb[4]
				t.expect(math.abs(dot) > 0.9999, "turn loops")
			end
		end
		t.expect(flee > 0, "has flee moves")
		t.expect(EelMoves.leapSeconds < EelMoves.fleeSeconds, "the leap is part of the flee")
	end)

	t.test("blowfish moves: coloured parts, flee starts and ends at rest, fins loop", function()
		local BlowfishMoves = require("../src/shared/Config/BlowfishMoves")
		local flee = 0
		for _, move in BlowfishMoves.moves do
			for _, name in move.parts do
				t.expect(BlowfishMoves.colours[name] ~= nil, `{name} has a colour`)
			end
			t.expect(#move.keys >= 2, "each move has keys")
			local a, _, ta, oa = Motion.keys(move.keys, 0, move.linear)
			local b, _, tb, ob = Motion.keys(move.keys, 1, move.linear)
			if move.event == "flee" then
				flee += 1
				-- At rest (or hidden, like the pout waiting at the snout).
				for _, pose in { { a, ta, oa }, { b, tb, ob } } do
					local o = pose[1]
					if pose[3] > 0 then
						t.expect(
							math.abs(o[1]) + math.abs(o[2]) + math.abs(o[3]) < 1e-3,
							"no offset"
						)
						t.expect(math.abs(pose[2]) < 1e-3, "no turn")
					end
				end
			else
				t.expect(math.abs(ta - tb) < 1e-3, "turn loops")
			end
		end
		t.expect(flee > 0, "has flee moves")
		t.expect(
			2 * BlowfishMoves.puffSeconds < BlowfishMoves.fleeSeconds,
			"puff and shrink fit in the flee"
		)
	end)

	t.test("a skunk puff flies, stops, grows and fades out", function()
		local puff = { stopAt = 0.5, size = 0.4, sizeEnd = 1.2, grow = 0.5, life = 2, fade = 0.5 }
		local flown, size, opacity = Motion.puff(0, puff, 0.6)
		t.expectEqual(flown, 0)
		t.expectEqual(size, 0.4)
		t.expectEqual(opacity, 0.6)
		flown, size, opacity = Motion.puff(1, puff, 0.6)
		t.expectEqual(flown, 0.5)
		t.expectEqual(size, 1.2)
		t.expectEqual(opacity, 0.6)
		local _, _, late = Motion.puff(1.5, puff, 0.6)
		t.expect(math.abs(late - 0.3) < 1e-9, "half faded")
		t.expectEqual((Motion.puff(2.1, puff, 0.6)), nil)
	end)

	t.test("turnToward turns the short way, by at most the step", function()
		t.expect(math.abs(Motion.turnToward(0, 1, 0.25) - 0.25) < 1e-9)
		t.expect(math.abs(Motion.turnToward(0, 1, 2) - 1) < 1e-9)
		-- From just under +pi to just over -pi is a short step forward.
		t.expect(math.abs(Motion.turnToward(3, -3, 1) - (3 + (2 * math.pi - 6))) < 1e-9)
	end)
end
