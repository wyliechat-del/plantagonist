local Config = require("../src/shared/Config/Shrubosaurus")
local Model = require("../src/shared/Config/ShrubosaurusModel")
local Motion = require("../src/shared/Rules/SeedlingMotion")
local Shrubosaurus = require("../src/shared/Rules/ShrubosaurusMotion")

local DT = 1 / 120
local WALK = 7
local FEET = { "LegR", "LegL", "HindR", "HindL" }

-- Steps a plant for `seconds`, giving `each` its bones, simulation, state and
-- controls every step. `how` can hold a speed, inAir, a bite's target or
-- bored.
local function run(seconds, how, each)
	local sim, state = Shrubosaurus.new(Motion, Config, Model), Motion.newState()
	local bones
	for i = 1, math.round(seconds / DT) do
		local over = if how.inAir then 8 else nil
		local c = Shrubosaurus.game(
			Motion,
			Config,
			state,
			DT,
			how.speed or 0,
			1,
			how.inAir or false,
			0,
			over,
			over or 0
		)
		if how.bored then
			c = Shrubosaurus.bored(Motion, Config.bored, c, i * DT)
		end
		local bite
		if how.target then
			local soil = vector.create(0, Config.stand + Model.size.soilY, 0)
			bite = Shrubosaurus.bite(Motion, Config.bite, soil, how.target, 0, i * DT)
		end
		bones = Shrubosaurus.step(sim, c, DT, true, bite)
		if each then
			each(bones, sim, state, c, i * DT)
		end
	end
	return bones
end

return function(t)
	t.test("Shrubosaurus: every bone in the model gets a place, and no others", function()
		local bones = run(0.5, {})
		for name in Model.rest do
			local f = bones[name]
			t.expect(f ~= nil, `{name} has no place`)
			t.expect(vector.magnitude(f.p) < 100, `{name} is far away or not a number`)
		end
		for name in bones do
			t.expect(Model.rest[name] ~= nil, `{name} isn't in the model`)
		end
	end)

	t.test("Shrubosaurus: the tentacles stay joined to the backs of their mouths", function()
		local last = Model.count.arm
		for _, how in { {}, { speed = WALK }, { inAir = true }, { bored = true } } do
			run(5, how, function(bones)
				for _, n in { "R", "L" } do
					local arm, hand = bones[`Arm{n}{last}`], bones[`Hand{n}`]
					local gap = vector.magnitude(arm.p - hand.p)
					t.expect(gap < 0.001, `hand {n} is {gap} off its tentacle`)
					-- The mouth looks along the tentacle, so it joins the middle.
					local straight = -vector.dot(arm.y, hand.z)
					t.expect(straight > 0.999, `hand {n} is turned off its tentacle`)
				end
			end)
		end
	end)

	t.test("Shrubosaurus: walking, at least two feet are always on the ground", function()
		local heel = math.ceil(Model.count.leg * 0.75)
		run(4, { speed = WALK }, function(bones, _, _, _, now)
			if now < 1.5 then
				return
			end
			local down = 0
			for _, name in FEET do
				if bones[`{name}{heel}`].p.y < 0.35 then
					down += 1
				end
			end
			t.expect(down >= 2, `only {down} feet are down at {now}`)
		end)
	end)

	t.test("Shrubosaurus: each foot lands on its own in a walk", function()
		local seen = {}
		for _, at in Shrubosaurus.STRIDE do
			t.expect(not seen[at[1]], "two feet land together")
			seen[at[1]] = true
		end
	end)

	t.test("Shrubosaurus: walking, the feet on a side stay clear of each other", function()
		local last = Model.count.leg
		run(4, { speed = WALK }, function(bones, _, _, _, now)
			if now < 1.5 then
				return
			end
			for _, n in { "R", "L" } do
				for i = last - 4, last do
					for j = last - 4, last do
						local front, hind = bones[`Leg{n}{i}`].p, bones[`Hind{n}{j}`].p
						local gap = vector.magnitude(front - hind)
						t.expect(gap > 0.9, `feet on side {n} are {gap} apart at {now}`)
					end
				end
			end
		end)
	end)

	t.test("Shrubosaurus: it takes long, slow strides", function()
		local last
		local speed = 12 / (Config.studsPerUnit * 1.6)
		local strides = 0
		run(6, { speed = speed }, function(_, _, state, _, now)
			if now > 1 then
				if last and state.phase < last then
					strides += 1
				end
				last = state.phase
			end
		end)
		t.expect(strides >= 5 and strides <= 6, `{strides} strides in 5 seconds`)
	end)

	t.test("Shrubosaurus: walking, the head weaves to both sides", function()
		local least, most = 99, -99
		run(4, { speed = WALK }, function(bones, _, _, _, now)
			if now > 1.5 then
				local x = bones.Head.p.x - bones.Pot.p.x
				least, most = math.min(least, x), math.max(most, x)
			end
		end)
		t.expect(least < -0.35 and most > 0.35, `it weaves from {least} to {most}`)
	end)

	t.test("Shrubosaurus: in flight only the side petals beat far", function()
		local least, most = {}, {}
		run(4, { inAir = true }, function(bones, _, _, _, now)
			if now > 2 then
				for k in Model.skirt do
					local y = bones[`Skirt{k}_{Model.count.row}`].p.y - bones.Pot.p.y
					least[k], most[k] = math.min(least[k] or 99, y), math.max(most[k] or -99, y)
				end
			end
		end)
		local wings = 0
		for k, petal in Model.skirt do
			local far = most[k] - least[k]
			if petal.wing then
				wings += 1
				t.expect(far > 1.5, `wing {k} only beats {far}`)
			else
				t.expect(far > 0.1 and far < 1.3, `petal {k} moves {far}`)
			end
		end
		t.expectEqual(wings, 2)
	end)

	t.test("Shrubosaurus: bored, the mouths yawn in turn and the head looks at each", function()
		local B = Config.bored
		local open = {}
		run(B.stop, { bored = true }, function(bones, _, _, c, now)
			for i, from in B.yawns do
				if math.abs(now - (from + B.wide + 0.3)) < DT / 2 then
					local n = if i == 1 then "R" else "L"
					local other = if i == 1 then "L" else "R"
					open[i] = c[`gape{n}`]
					t.expect(c[`gape{n}`] > 40, `mouth {n} doesn't yawn`)
					t.expect(c[`gape{other}`] < 36, `mouth {other} yawns too`)
					local way = bones[`Hand{n}`].p - bones.Head.p
					local looks = -vector.dot(bones.Head.z, way / vector.magnitude(way))
					t.expect(looks > 0.75, `the head looks {looks} at mouth {n}`)
				end
			end
		end)
		t.expect(open[1] ~= nil and open[2] ~= nil, "a yawn was missed")
	end)

	t.test("Shrubosaurus: a bite gets its jaws to the target", function()
		local target = vector.create(1, 3, -6)
		local bones = run(Config.bite.shut + 0.02, { target = target })
		local far = vector.magnitude(bones.Head.p - target)
		t.expect(far < Config.bite.jaws + 0.5, `the head is {far} from the target`)
	end)

	t.test(
		"Shrubosaurus: growing up, the flower peels back and slides down to be the skirt",
		function()
			local G = Config.grow
			local sim, state = Shrubosaurus.new(Motion, Config, Model), Motion.newState()
			local last = Model.count.row
			local checked = 0
			for i = 0, math.round((G.stop + 1) / DT) do
				local now = i * DT
				local c = Shrubosaurus.game(Motion, Config, state, DT, 0, 1, false, 0)
				c = Shrubosaurus.grow(Motion, G, c, now) or c
				local bones = Shrubosaurus.step(sim, c, DT, true, nil)
				for name, f in bones do
					t.expect(vector.magnitude(f.p) < 100, `{name} is lost at {now}`)
				end
				local foot, tip = bones.Skirt1_1.p.y, bones[`Skirt1_{last}`].p.y
				if i == 0 then
					t.expect(tip > foot + 1.5, "the flower starts shut, its tips up")
					checked += 1
				elseif math.abs(now - G.slideFrom - 0.4) < DT / 2 then
					t.expect(tip < foot, "it has peeled back before it is down")
					t.expect(foot > bones.Neck5.p.y, "it peels while still up the neck")
					checked += 1
				elseif now > G.stop + 0.9 then
					t.expect(foot < bones.Neck2.p.y and tip < foot, "it ends as the skirt")
					t.expect(c.young == nil, "it keeps the old colours")
					checked += 1
				end
			end
			t.expect(checked > 2, "a moment was missed")
		end
	)
end
