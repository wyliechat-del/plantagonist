local Config = require("../src/shared/Config/Saplodocus")
local Model = require("../src/shared/Config/SaplodocusModel")
local Saplodocus = require("../src/shared/Rules/SaplodocusMotion")
local Motion = require("../src/shared/Rules/SeedlingMotion")

local DT = 1 / 120
local SOIL = vector.create(0, Config.stand + Model.size.soilY, 0)
local WALK = 6

-- Steps a plant for `seconds`, giving `each` its bones, meshes and simulation
-- every step. `how` can hold a speed, inAir (or airFor, seconds of it), a
-- bite's target or bored.
local function run(seconds, how, each)
	local sim, state = Saplodocus.new(Motion, Config, Model), Motion.newState()
	local bones, show
	for i = 1, math.round(seconds / DT) do
		local inAir = how.inAir or i * DT < (how.airFor or 0)
		local over = if inAir then 8 else nil
		local c =
			Saplodocus.game(Motion, Config, state, DT, how.speed or 0, 1, inAir, 0, over, over or 0)
		if how.bored then
			c = Saplodocus.bored(Motion, Config.bored, c, i * DT)
		end
		local bite = if how.target
			then Saplodocus.bite(Motion, Config.bite, SOIL, how.target, 0, i * DT)
			else nil
		bones, show = Saplodocus.step(sim, c, DT, true, bite)
		if each then
			each(bones, show, sim, state)
		end
	end
	return bones, show, sim
end

return function(t)
	t.test("Saplodocus: every bone in the model gets a place, and no others", function()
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

	t.test("Saplodocus: never more than one hand is open, and both get a turn", function()
		for i = 0, 100 do
			local right, left = Saplodocus.hands(i / 100)
			t.expect(right == 0 or left == 0, `both are open at {i}`)
		end
		for _, how in { {}, { speed = WALK } } do
			local least, most = 1, 0
			run(4, how, function(_, _, sim)
				least, most = math.min(least, sim.turn), math.max(most, sim.turn)
			end)
			t.expect(least < 0.01 and most > 0.99, `the hands only went from {least} to {most}`)
		end
	end)

	t.test("Saplodocus: walking, the head bobs and the tail goes up and down", function()
		local head, tail = { 99, -99 }, { 99, -99 }
		local steps = 0
		run(4, { speed = WALK }, function(bones)
			steps += 1
			if steps * DT > 2 then
				local z = bones.Head.p.z - bones.Pot.p.z
				local y = bones[`Tail{Model.count.tail}`].p.y
				head = { math.min(head[1], z), math.max(head[2], z) }
				tail = { math.min(tail[1], y), math.max(tail[2], y) }
			end
		end)
		t.expect(head[2] - head[1] > 0.5, `the head moved {head[2] - head[1]}`)
		t.expect(tail[2] - tail[1] > 0.5, `the tail moved {tail[2] - tail[1]}`)
	end)

	t.test("Saplodocus: the head bobs slowly, however fast it runs", function()
		for _, speed in { 4.4, 16 } do
			local bobs, last = 0, 0
			run(6, { speed = speed }, function(_, _, _, state)
				if state.bobAt < last then
					bobs += 1
				end
				last = state.bobAt
			end)
			t.expect(bobs >= 5 and bobs <= 9, `{bobs} bobs in 6 seconds at {speed}`)
		end
	end)

	t.test("Saplodocus: in the air both hands are shut and out like wings", function()
		local bones, _, sim = run(1.5, { inAir = true })
		local right, left = Saplodocus.hands(sim.turn)
		t.expect(right == 0 and left == 0, "a hand is open")
		local wide = bones.HandR.p.x - bones.HandL.p.x
		t.expect(wide > 4, `the hands are {wide} apart`)
		t.expect(math.abs(bones.HandR.p.y - bones.ArmR1.p.y) < 1.2, "the arm isn't level")
	end)

	t.test("Saplodocus: grown, it stands as it always does", function()
		local function stand(growing)
			local sim, state = Saplodocus.new(Motion, Config, Model), Motion.newState()
			local bones, over
			for i = 1, math.round(6 / DT) do
				local c = Saplodocus.game(Motion, Config, state, DT, 0, 1, false, 0, nil, 0)
				if growing then
					local g = Saplodocus.grow(Motion, Config, Model, c, i * DT)
					over = g == nil
					c = g or c
				end
				bones = Saplodocus.step(sim, c, DT, true, nil)
				for name, f in bones do
					t.expect(vector.magnitude(f.p) < 100, `{name} is lost at {i * DT}`)
				end
			end
			return bones, over
		end
		local bones, over = stand(true)
		t.expect(over, "it never stops growing")
		for name, f in stand(false) do
			local off = vector.magnitude(f.p - bones[name].p)
			t.expect(off < 0.3, `{name} is {off} off`)
		end
	end)

	t.test("Saplodocus: the chest leaves lift in the air and hang down again", function()
		local most = {}
		local _, _, sim = run(4, { airFor = 0.6 }, function(_, _, now)
			for k, leaf in now.chest do
				most[k] = math.max(most[k] or 0, leaf.spring.x)
			end
		end)
		for k, leaf in sim.chest do
			t.expect(most[k] > 45, `leaf {k} only lifted {most[k]}`)
			t.expect(leaf.spring.x < 12, `leaf {k} is still up at {leaf.spring.x}`)
		end
	end)

	t.test("Saplodocus: a bite opens the petals and shuts them at the target", function()
		local target = vector.create(1, 3, -6)
		local _, open = run(Config.bite.shutFrom, { target = target })
		t.expectEqual(open.Teeth, true)
		t.expectEqual(open.Eyes, false)
		t.expectEqual(open.Plug, false)
		local bones, shut = run(Config.bite.shut + 0.02, { target = target })
		local far = vector.magnitude(bones.Head.p - target)
		t.expect(far < Config.bite.jaws + 0.5, `the head is {far} from the target`)
		t.expectEqual(shut.Teeth, false)
	end)

	t.test("Saplodocus: bored, it yawns with its eyes showing, then shuts", function()
		local B = Config.bored
		local _, wide = run(B.yawnWide, { bored = true })
		t.expectEqual(wide.Teeth, true)
		t.expectEqual(wide.Eyes, true)
		local _, after = run(B.yawnShut + 0.1, { bored = true })
		t.expectEqual(after.Teeth, false)
		t.expectEqual(after.Plug, true)
	end)
end
