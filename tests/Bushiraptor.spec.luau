local Bushiraptor = require("../src/shared/Rules/BushiraptorMotion")
local Config = require("../src/shared/Config/Bushiraptor")
local Model = require("../src/shared/Config/BushiraptorModel")
local Motion = require("../src/shared/Rules/SeedlingMotion")
local Shrubosaurus = require("../src/shared/Config/Shrubosaurus")
local Sounds = require("../src/shared/Config/Sounds")

local DT = 1 / 120
local WALK = 5.4

-- Steps a plant for `seconds`, giving `each` its bones, state and the time.
-- `how` can hold a speed, inAir, a bite's target or bored.
local function run(seconds, how, each)
	local sim, state = Bushiraptor.new(Motion, Config, Model), Motion.newState()
	local mouth, bones
	for i = 1, math.round(seconds / DT) do
		local over = if how.inAir then 8 else nil
		local c = Bushiraptor.game(
			Motion,
			Config,
			state,
			DT,
			how.speed or 0,
			1,
			how.inAir or false,
			0,
			over
		)
		if how.bored then
			c = Bushiraptor.bored(Motion, Config.bored, c, i * DT)
		end
		local bite
		-- It has settled after a second.
		if how.target and i * DT > 1 then
			mouth = mouth or Bushiraptor.closest(sim, how.target)
			bite = Bushiraptor.bite(Motion, Config.bite, how.target, 0.5, i * DT - 1)
			if bite then
				bite.mouth = mouth
			end
		end
		bones = Bushiraptor.step(sim, c, DT, true, bite)
		if each then
			each(bones, state, i * DT, mouth)
		end
	end
	return bones
end

return function(t)
	t.test("Bushiraptor: every bone in the model gets a place, and no others", function()
		for _, how in { {}, { speed = WALK }, { inAir = true, speed = WALK }, { bored = true } } do
			local bones = run(1.5, how)
			for name in Model.rest do
				local f = bones[name]
				t.expect(f ~= nil, `{name} has no place`)
				t.expect(vector.magnitude(f.p) < 100, `{name} is far away or not a number`)
			end
			for name in bones do
				t.expect(Model.rest[name] ~= nil, `{name} isn't in the model`)
			end
		end
	end)

	t.test("Bushiraptor: the tentacles stay joined to the backs of their mouths", function()
		local last = Model.count.vine
		run(5, { speed = WALK }, function(bones)
			for k = 1, 4 do
				local vine, hand = bones[`Vine{k}_{last}`], bones[`Hand{k}`]
				t.expect(vector.magnitude(vine.p - hand.p) < 0.001, `mouth {k} is loose`)
				t.expect(-vector.dot(vine.y, hand.z) > 0.999, `mouth {k} is turned off`)
			end
		end)
	end)

	t.test("Bushiraptor: walking, a planted foot stays put and one is always down", function()
		local before = {}
		run(4, { speed = WALK }, function(bones, state, now)
			if now < 1.5 then
				return
			end
			local down = 0
			for n, late in { R = 0, L = 0.5 } do
				local p = (state.phase + late) % 1
				local at = bones[`Toes{n}`].p
				local planted = p < Config.legs.planted
				down += if planted then 1 else 0
				if planted and before[n] then
					local slid = at.z - before[n].z - WALK * DT
					t.expect(math.abs(slid) < 0.02, `foot {n} slides by {slid} at {now}`)
				end
				before[n] = if planted then at else nil
			end
			t.expect(down >= 1, `no foot is down at {now}`)
		end)
	end)

	t.test("Bushiraptor: walking, the tail swings to both sides", function()
		local left, right = 0, 0
		run(4, { speed = WALK }, function(bones, _, now)
			if now > 1.5 then
				left, right = math.min(left, bones.Spine1.p.x), math.max(right, bones.Spine1.p.x)
			end
		end)
		t.expect(left < -1 and right > 1, `the tail swings from {left} to {right}`)
	end)

	t.test("Bushiraptor: the closest small mouth bites, and the main head looks", function()
		local want = {
			vector.create(3, 7.5, -10),
			vector.create(-3, 7.5, -10),
			vector.create(3, 1.5, -9),
			vector.create(-3, 1.5, -9),
		}
		for k, target in want do
			local least = math.huge
			run(1 + Config.bite.shut, { target = target }, function(bones, _, _, mouth)
				if mouth then
					t.expectEqual(mouth, k)
					least = math.min(least, vector.magnitude(bones[`Hand{k}`].p - target))
					if least < 1 then
						local see = target - bones.Head.p
						local yaw = vector.normalize(vector.create(see.x, 0, see.z))
						local look = -bones.Head.z
						look = vector.normalize(vector.create(look.x, 0, look.z))
						t.expect(vector.dot(yaw, look) > 0.9, `the head looks past target {k}`)
					end
				end
			end)
			t.expect(least < 1, `mouth {k} stops {least} short`)
		end
	end)

	t.test("Bushiraptor: the arms are small, and grow into wings in a flight", function()
		local tip = `WingR{Model.count.wingRow}_2`
		local function long(how)
			local bones = run(2, how)
			return vector.magnitude(bones[tip].p - bones.WingR1_2.p)
		end
		local small, wing = long({ speed = WALK }), long({ speed = WALK, inAir = true })
		t.expect(small < 2, `an arm is {small} long`)
		t.expect(wing > 2 * small, `a wing is only {wing} long`)
	end)

	t.test("Bushiraptor: the small mouths freeze when the main head growls", function()
		local B = Config.bored
		local before = {}
		run(B.shutFrom, { bored = true }, function(bones, _, now)
			for k = 1, 4 do
				local at = bones[`Hand{k}`].p
				if now > B.growl + 0.9 then
					local moved = vector.magnitude(at - before[k]) / DT
					t.expect(moved < 0.6, `mouth {k} moves at {moved} at {now}`)
				end
				before[k] = at
			end
		end)
	end)

	t.test("Bushiraptor: grown out of the old plant, it ends up as it stands", function()
		local G = Config.grow
		local sim, state = Bushiraptor.new(Motion, Config, Model), Motion.newState()
		local before
		for i = 0, math.round(G.stop / DT) + 60 do
			local now = i * DT
			local c = Bushiraptor.game(Motion, Config, state, DT, 0, 1, false, 0)
			c = Bushiraptor.grow(Motion, G, c, now) or c
			local bones = Bushiraptor.step(sim, c, DT, true, nil)
			for name in Model.rest do
				local p = bones[name].p
				t.expect(vector.magnitude(p) < 30, `{name} is far away or not a number at {now}`)
			end
			if i == 0 then
				t.expect(c.young == 1 and bones.Head.p.y > 5, "it doesn't start as the old plant")
				t.expect(bones.Spine17.y.y > 0.9, "its body isn't upright")
			end
			-- Nothing jumps as the animation hands over.
			if before and now > G.stop - 0.05 and now < G.stop + 0.05 then
				for name in Model.rest do
					local moved = vector.magnitude(bones[name].p - before[name].p)
					t.expect(moved < 0.12, `{name} jumps by {moved} at {now}`)
				end
			end
			before = bones
		end
		t.expect(before.Spine17.y.y < 0.5, "its body isn't level")
	end)

	t.test("Bushiraptor: only part of the growl plays, within the squabble", function()
		local B = Config.bored
		t.expect(B.soundFade < B.soundSeconds)
		t.expect(B.soundAt + B.soundSeconds < B.stop)
	end)

	t.test("Bored sounds are in the list, one for each Shrubosaurus yawn", function()
		t.expect(Sounds.ids[Config.bored.sound] ~= nil, "no growl")
		local B = Shrubosaurus.bored
		t.expect(Sounds.ids[B.sound] ~= nil, "no yawn")
		t.expectEqual(#B.soundsAt, #B.yawns)
		for i, at in B.soundsAt do
			t.expect(at >= B.yawns[i] and at < B.yawns[i] + B.wide, `sound {i} isn't in its yawn`)
		end
	end)
end
