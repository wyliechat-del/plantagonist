local Sounds = require("../src/shared/Config/Sounds")
local Config = require("../src/shared/Config/Snaposaurus")
local Model = require("../src/shared/Config/SnaposaurusModel")
local Motion = require("../src/shared/Rules/SeedlingMotion")
local Snaposaurus = require("../src/shared/Rules/SnaposaurusMotion")

local DT = 1 / 120
local WALK = 5.4

-- Steps a plant for `seconds`, giving `each` its bones and the time. `how`
-- can hold a speed, inAir or a bite's target, which it bites at 1 s.
local function run(seconds, how, each)
	local sim, state = Snaposaurus.new(Motion, Config, Model), Motion.newState()
	local bones
	for i = 1, math.round(seconds / DT) do
		local over = if how.inAir then 8 else nil
		local c = Snaposaurus.game(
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
		local bite
		if how.target and i * DT > 1 then
			bite = Snaposaurus.bite(Motion, Config.bite, how.target, 0.5, i * DT - 1)
		end
		bones = Snaposaurus.step(sim, c, DT, true, bite)
		if each then
			each(bones, i * DT)
		end
	end
	return bones
end

return function(t)
	t.test("Snaposaurus: every bone in the model gets a place, and no others", function()
		local bones = run(0.1, {})
		for name in Model.rest do
			t.expect(bones[name] ~= nil, `{name} is not moved`)
		end
		for name in bones do
			t.expect(Model.rest[name] ~= nil, `{name} is not in the model`)
		end
	end)

	t.test("Snaposaurus: nothing breaks standing, walking, flying or biting", function()
		local target = vector.create(-1.4, 1.5, -17)
		for _, how in { {}, { speed = WALK }, { speed = WALK, inAir = true }, { target = target } } do
			run(3, how, function(bones)
				for name, f in bones do
					t.expect(vector.magnitude(f.p) < 40, `{name} is lost`)
					t.expect(math.abs(vector.magnitude(f.x) - 1) < 1e-3, `{name} is out of shape`)
				end
			end)
		end
	end)

	t.test("Snaposaurus: asleep it lies on the ground, and it wakes up again", function()
		local sim, state = Snaposaurus.new(Motion, Config, Model), Motion.newState()
		local lying
		for i = 1, 6 * 120 do
			local c = Snaposaurus.game(Motion, Config, state, DT, 0, 1, false, 0)
			c = Snaposaurus.sleep(Motion, Config, state, c, DT, i * DT)
			lying = Snaposaurus.step(sim, c, DT, true)
		end
		t.expect(lying.Head.p.y < 1.4, `its head is {lying.Head.p.y} up`)
		t.expect(lying.Pot.p.y < 4.2, `its hips are {lying.Pot.p.y} up`)
		-- Curled round: the head is beside the body, facing the tail.
		t.expect(lying.Head.p.x > 2.5, `its head is {lying.Head.p.x} to the side`)
		t.expect(lying.Head.p.z > lying.Spine22.p.z, "its head faces back")
		for name, f in lying do
			t.expect(f.p.y > -0.01, `{name} is in the ground`)
		end
		local c = Snaposaurus.game(Motion, Config, state, DT, 0, 1, false, 0)
		t.expect(Snaposaurus.sleep(Motion, Config, state, c, DT, 7, Config.sleep.wake) == nil)
	end)

	t.test("Snaposaurus: snores once its eyes are out, with a sound that exists", function()
		t.expect(Sounds.ids[Config.bored.sound] ~= nil, "no such sound")
		t.expect(Config.bored.soundAt >= Config.sleep.eyes[2], "it snores with its eyes lit")
		t.expect(Config.bored.soundFade < Config.sleep.wake, "it snores after it is up")
	end)

	t.test("Snaposaurus: grows from its petals round its neck to its own shape", function()
		local sim, state = Snaposaurus.new(Motion, Config, Model), Motion.newState()
		local first, last
		for i = 0, math.ceil(Config.grow.stop / DT) do
			local c = Snaposaurus.game(Motion, Config, state, DT, 0, 1, false, 0)
			c = Snaposaurus.grow(Motion, Config.grow, c, i * DT) or c
			last = Snaposaurus.step(sim, c, DT, true)
			first = first or last
			for name, f in last do
				t.expect(vector.magnitude(f.p) < 40, `{name} is lost`)
				t.expect(math.abs(vector.magnitude(f.x) - 1) < 1e-3, `{name} is out of shape`)
			end
		end
		t.expect(vector.magnitude(first.Bloom.p - first.Head.p) < 2, "the petals start at the head")
		t.expect(vector.magnitude(last.Bloom.p - last.Head.p) > 6, "they end up on its back")
	end)

	t.test("Snaposaurus: its legs bend behind it, like a bird's", function()
		run(3, { speed = WALK }, function(bones, at)
			for _, side in { "R", "L" } do
				local hip, foot = bones[`Leg{side}1`].p, bones[`Foot{side}`].p
				local back = 0
				for i = 2, Model.count[`Leg{side}`] do
					local p = bones[`Leg{side}{i}`].p
					local f = math.clamp((hip.y - p.y) / (hip.y - foot.y), 0, 1)
					back = math.max(back, p.z - (hip.z + (foot.z - hip.z) * f))
				end
				t.expect(back > 0.3, `leg {side} is straight at {at}`)
			end
		end)
	end)

	t.test("Snaposaurus: a bite reaches with the mouth vines, and the head stays down", function()
		local target = vector.create(-1.4, 1.5, -17)
		local still, highest, nearest = run(1, {}).Head.p.y, 0, {}
		run(3, { target = target }, function(bones, at)
			if at > 1 then
				highest = math.max(highest, bones.Head.p.y)
				for k = 1, 4 do
					local tip = bones[`Tongue{k}_{Model.count[`Tongue{k}_`]}`].p
					nearest[k] = math.min(nearest[k] or 99, vector.magnitude(tip - target))
				end
			end
		end)
		t.expect(highest < still + 0.6, `the head goes up to {highest} from {still}`)
		for k, gap in nearest do
			t.expect(gap < 1, `vine {k} stops {gap} short`)
		end
	end)
end
