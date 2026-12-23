local Config = require("../src/shared/Config/Budteryx")
local Model = require("../src/shared/Config/BudteryxModel")
local Budteryx = require("../src/shared/Rules/BudteryxMotion")
local Motion = require("../src/shared/Rules/SeedlingMotion")

local DT = 1 / 120
local SOIL = vector.create(0, Config.stand + Model.size.soilY, 0)

-- Steps a plant for `seconds`; returns its last bones, meshes and controls.
local function run(seconds, inAir, target)
	local sim, state = Budteryx.new(Motion, Config, Model), Motion.newState()
	local bones, show, c
	for i = 1, math.round(seconds / DT) do
		c = Budteryx.game(
			Motion,
			Config,
			state,
			DT,
			0,
			1,
			inAir,
			0,
			if inAir then 8 else nil,
			if inAir then 8 else 0
		)
		local bite = if target
			then Budteryx.bite(Motion, Config.bite, SOIL, target, 0, i * DT)
			else nil
		bones, show = Budteryx.step(sim, c, DT, true, bite)
	end
	return bones, show, c
end

return function(t)
	t.test("Budteryx: every bone in the model gets a place, and no others", function()
		local bones = run(0.5, false)
		for name in Model.rest do
			local f = bones[name]
			t.expect(f ~= nil, `{name} has no place`)
			t.expect(vector.magnitude(f.p) < 100, `{name} is far away or not a number`)
		end
		for name in bones do
			t.expect(Model.rest[name] ~= nil, `{name} isn't in the model`)
		end
	end)

	t.test(
		"Budteryx: standing, the feet are on the ground and the inner mouth is hidden",
		function()
			local bones, show = run(1, false)
			for name, f in bones do
				t.expect(f.p.y > -0.01, `{name} is under the ground`)
			end
			t.expectEqual(show.Mouth, false)
			t.expectEqual(show.Eyes, true)
		end
	)

	t.test("Budteryx: a bite puts the mouth, not the flower, at the target", function()
		local target = vector.create(1, 3, -6)
		local bones, show = run(Config.bite.shut, false, target)
		local mouth = vector.magnitude(bones.Mouth.p - target)
		t.expect(mouth < Config.bite.jaws + 0.3, `the mouth is {mouth} from the target`)
		t.expect(vector.magnitude(bones.Head.p - bones.Mouth.p) > 1.5, "the stalk didn't stretch")
		t.expectEqual(show.Mouth, true)
		t.expectEqual(show.Eyes, false)
	end)

	t.test("Budteryx: in the air the head goes forward, the tail up and the wings grow", function()
		local ground, _, still = run(1.5, false)
		local air, _, flying = run(1.5, true)
		t.expect(air.Head.p.z < ground.Head.p.z - 1, "the head didn't go forward")
		local tip = `Tail{Model.count.tail}`
		t.expect(
			air[tip].p.y - air.Tail1.p.y > ground[tip].p.y - ground.Tail1.p.y + 0.5,
			"the tail didn't go up"
		)
		t.expectEqual(still.grow, 1)
		t.expectEqual(flying.grow, Config.air.wings)
	end)

	t.test("Budteryx: bored, it opens its lips a little and shows the mouth", function()
		local shown, widest = false, 0
		local sim, state = Budteryx.new(Motion, Config, Model), Motion.newState()
		for i = 1, math.round(Config.bored.stop / DT) do
			local c = Budteryx.game(Motion, Config, state, DT, 0, 1, false, 0, nil, 0)
			c = Budteryx.bored(Motion, Config.bored, c, i * DT)
			widest = math.max(widest, c.lips or 0)
			local _, show = Budteryx.step(sim, c, DT, true, nil)
			shown = shown or show.Mouth
		end
		t.expect(shown, "the mouth never showed")
		t.expect(widest > 0 and widest < 1, `the lips open {widest}`)
	end)

	t.test("Budteryx: grown, it stands as it always does", function()
		local function grown(from)
			local sim, state = Budteryx.new(Motion, Config, Model), Motion.newState()
			local bones, over
			for i = 1, math.round(6 / DT) do
				local c = Budteryx.game(Motion, Config, state, DT, 0, 1, false, 0, nil, 0)
				if from then
					local g = Budteryx.grow(Motion, Config, Model, c, i * DT)
					over = g == nil
					c = g or c
				end
				bones = Budteryx.step(sim, c, DT, true, nil)
				for name, f in bones do
					t.expect(vector.magnitude(f.p) < 100, `{name} is lost at {i * DT}`)
				end
			end
			return bones, over
		end
		local bones, over = grown(true)
		t.expect(over, "it never stops growing")
		for name, f in grown(false) do
			local off = vector.magnitude(f.p - bones[name].p)
			t.expect(off < 0.3, `{name} is {off} off`)
		end
	end)

	t.test("Budteryx: the flaps hide the inside until a bite or the idle", function()
		local target = vector.create(1, 3, -6)
		for _, inAir in { false, true } do
			local _, show = run(1, inAir)
			t.expect(show.Flaps and not show.Mouth, "you can see in")
		end
		local _, biting = run(Config.bite.out, false, target)
		t.expect(biting.Mouth and not biting.Flaps, "the flaps are in the way of a bite")
		local sim, state = Budteryx.new(Motion, Config, Model), Motion.newState()
		local show
		for i = 1, math.round(1 / DT) do
			local c = Budteryx.game(Motion, Config, state, DT, 0, 1, false, 0, nil, 0)
			c = Budteryx.bored(Motion, Config.bored, c, i * DT)
			_, show = Budteryx.step(sim, c, DT, true, nil)
		end
		t.expect(show.Mouth and not show.Flaps, "its teeth don't show in the idle")
	end)
end
