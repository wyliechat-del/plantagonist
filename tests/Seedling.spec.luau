local CombatConfig = require("../src/shared/Config/Combat")
local Config = require("../src/shared/Config/Seedling")
local Model = require("../src/shared/Config/SeedlingModel")
local PlantsConfig = require("../src/shared/Config/Plants")
local Sounds = require("../src/shared/Config/Sounds")
local Rig = require("../src/shared/Rules/Rig")
local SeedlingMotion = require("../src/shared/Rules/SeedlingMotion")
local ShrubosaurusMotion = require("../src/shared/Rules/ShrubosaurusMotion")

local v3 = vector.create
local DT = 1 / 120
local SOIL = v3(0, Config.stand + Model.size.soilY, 0)

local function near(a: vector, b: vector, within: number): boolean
	return vector.magnitude(a - b) <= within
end

-- Every bone has a place, at right angles and not blown up.
local function check(t, bones, what: string)
	for name in Model.rest :: any do
		if string.sub(name, 1, 5) == "Shard" then
			continue
		end
		local f = bones[name]
		t.expect(f ~= nil, `{what}: no {name}`)
		t.expect(vector.magnitude(f.p) < 30, `{what}: {name} flew off`)
		t.expect(math.abs(vector.magnitude(f.x) - 1) < 1e-2, `{what}: {name} x`)
		t.expect(math.abs(vector.magnitude(f.y) - 1) < 1e-2, `{what}: {name} y`)
		t.expect(near(vector.cross(f.x, f.y), f.z, 2e-2), `{what}: {name} is mirrored`)
	end
end

return function(t)
	t.test("the starting animation poses every bone, all the way through", function()
		local sim = SeedlingMotion.new(Model)
		for i = 0, math.ceil(Config.wake.stop / DT) do
			local c = SeedlingMotion.wake(Config.wake, Config.stand, i * DT)
			local bones = SeedlingMotion.step(sim, c, DT, true, nil)
			check(t, bones, `wake {i * DT}`)
		end
	end)

	t.test("the pot stays whole until it braces, and its legs are down when free", function()
		local W = Config.wake
		local _, before = SeedlingMotion.wake(W, Config.stand, W.brace - 0.01)
		t.expect(before.PotWhole and not before.PotBroken and not before.Shards)
		local _, after = SeedlingMotion.wake(W, Config.stand, W.shatter + 0.1)
		t.expect(not after.PotWhole and after.PotBroken and after.Shards)
		local landed = SeedlingMotion.wake(W, Config.stand, W.free)
		t.expectEqual(landed.legOut, 1)
		t.expect(W.shortFrom < W.shatter and W.shortStop >= W.land, "short one breaks the pot")
	end)

	t.test("standing, running, jumping and flying pose every bone", function()
		local sim, state = SeedlingMotion.new(Model), SeedlingMotion.newState()
		for i = 0, 1200 do
			local at = i * DT
			local speed = if at < 2 then 0 elseif at < 4 then 2.6 else 20
			local inAir = at > 6 and at < 8
			local c = SeedlingMotion.game(
				Config,
				state,
				DT,
				speed,
				1,
				inAir,
				if inAir then 20 * (7 - at) else 0
			)
			SeedlingMotion.drag(sim, v3(0, 0, -0.015), 1)
			local bones = SeedlingMotion.step(sim, c, DT, true, nil)
			check(t, bones, `game {at}`)
		end
	end)

	t.test("a bite reaches the target, wide open, then snaps shut", function()
		local B = Config.bite
		for _, target in { v3(0, 1, -3), v3(-6, 1.5, -8), v3(7, 5, 6) } do
			local out = SeedlingMotion.bite(B, SOIL, target, 1, B.shutFrom)
			t.expectEqual(out.reach, 1)
			t.expect(out.jaw > B.wide - 1, "wide open as it arrives")
			t.expect(near(out.at, target, B.jaws + 1), "the mouth is at the target")
			local shut = SeedlingMotion.bite(B, SOIL, target, 1, B.shut)
			t.expectEqual(shut.jaw, 0)
			t.expect(SeedlingMotion.bite(B, SOIL, target, 1, B.stop) == nil, "over")
			local sim, state = SeedlingMotion.new(Model), SeedlingMotion.newState()
			for i = 0, math.floor(B.stop / DT) do
				local c = SeedlingMotion.game(Config, state, DT, 0, 1, false, 0)
				local bite = SeedlingMotion.bite(B, SOIL, target, 1, i * DT)
				local bones = SeedlingMotion.step(sim, c, DT, true, bite)
				check(t, bones, `bite {i * DT}`)
				-- The neck stays joined to the head.
				t.expect(near(bones.Neck17.p, bones.Head.p, 0.05), "neck meets head")
			end
		end
	end)

	t.test("the feet go to the surface under the plant, and let go in a jump", function()
		local legs = 1.8
		for _ = 1, 60 do
			legs = SeedlingMotion.legs(Config, legs, 1.8, 1.3, false, 0.85, 1 / 60)
		end
		t.expect(math.abs(legs - 1.3) < 0.01, "stands on it")
		for _ = 1, 60 do
			legs = SeedlingMotion.legs(Config, legs, 1.8, 2.4, true, 0.85, 1 / 60)
		end
		t.expect(math.abs(legs - 1.8) < 0.01, "jumping")
		t.expect(SeedlingMotion.legs(Config, 1.8, 1.8, 9, false, 0.85, 1) <= 1.8 + 0.85)
	end)

	t.test("a flight flaps, glides with its legs behind, runs, and lands running", function()
		local F = Config.flight
		local sim, state = SeedlingMotion.new(Model), SeedlingMotion.newState()
		local units = Config.studsPerUnit * PlantsConfig.scaleByLevel[1]
		t.expect(math.abs(F.glideSink * units - Sounds.air.glideSink) < 0.1, "like the sound")
		local down = PlantsConfig.flyGlideSpeed / units
		local c
		local function go(seconds: number, inAir: boolean, rise: number, height: number?)
			for _ = 1, math.floor(seconds / DT) do
				c = SeedlingMotion.game(Config, state, DT, 14, 1, inAir, rise, height)
				check(t, SeedlingMotion.step(sim, c, DT, true, nil), "flight")
			end
		end
		go(1, true, 0, 20)
		t.expect(c.beat > F.beat * 0.99 and c.trail < 0.01, "flaps")
		go(1, true, -down, 12)
		t.expect(c.beat < 0.01 and c.trail > 0.99 and c.footR.z > 1, "legs behind")
		go(0.5, true, -down, 2)
		t.expect(c.trail < 0.01 and state.dash == 1, "legs run")
		go(0.02, false, 0, nil)
		t.expect(state.move > 0.8 and state.dash == 0, "still running")
		-- An ordinary jump doesn't flap like a flight.
		state = SeedlingMotion.newState()
		go(1, true, -down, nil)
		t.expect(c.beat == 0 and c.trail == 0 and state.dash == 0)
	end)

	t.test("a flight starts at take-off and ends on the ground", function()
		local F, state = Config.flight, SeedlingMotion.newState()
		local flying = SeedlingMotion.flying
		t.expect(not flying(F, state, nil, 100, true))
		t.expect(flying(F, state, 100, 100.1, true), "still leaving")
		t.expect(flying(F, state, 100, 103, false))
		t.expect(not flying(F, state, 100, 105, true), "landed")
		t.expect(not flying(F, state, 100, 106, false), "a jump after it")
		t.expect(flying(F, state, 110, 110.1, true))
		t.expect(not flying(F, state, 110, 112, true), "never left")
		t.expect(not flying(F, SeedlingMotion.newState(), 10, 100, false), "long ago")
	end)

	t.test("bored, it taps a foot, smacks its lips and ends as it began", function()
		local B = Config.bored
		local sim, state = SeedlingMotion.new(Model), SeedlingMotion.newState()
		local widest, lifted = 0, 0
		for i = 0, math.floor(B.stop / DT) do
			local c = SeedlingMotion.game(Config, state, DT, 0, 1, false, 0)
			local jaw, lift = c.jaw, c.liftR
			c = SeedlingMotion.bored(B, c, i * DT)
			widest, lifted = math.max(widest, c.jaw), math.max(lifted, c.liftR)
			if i == 0 or i == math.floor(B.stop / DT) then
				t.expect(math.abs(c.jaw - jaw) < 0.1 and math.abs(c.liftR - lift) < 0.1)
			end
			check(t, SeedlingMotion.step(sim, c, DT, true, nil), "bored")
		end
		t.expect(widest > B.smackWide * 0.9 and lifted > B.tapLift * 0.9)
	end)

	t.test("a bite is over before the next one, and reaches as far as bites do", function()
		t.expect(Config.bite.stop < CombatConfig.biteCooldown)
		local scale = PlantsConfig.scaleByLevel[1]
		local reach = CombatConfig.biteReachBaseStuds
			+ CombatConfig.biteReachStudsPerLevel
			+ PlantsConfig.radiusAtScale1 * scale
		t.expect(Config.bite.longest >= reach / (Config.studsPerUnit * scale))
	end)

	t.test("the broken pieces land on the ground", function()
		local bones = {}
		SeedlingMotion.shards(Model, 3, bones)
		for i in Model.shards do
			local y = bones[`Shard{i}`].p.y
			t.expect(y > 0 and y < 0.2, `piece {i} is at {y}`)
		end
	end)

	t.test("an imported model's size, place and turn are found from its bones", function()
		local rest = Model.rest
		-- Twice the size, on its side, moved.
		local x, y, z = v3(0, 0, 1), v3(-1, 0, 0), v3(0, -1, 0)
		local function place(name: string): vector
			local r = (rest :: any)[name]
			return v3(5, 6, 7) + (x * r[1] + y * r[2] + z * r[3]) * 2
		end
		local w, low, high = rest.LegR1[1], rest.LegR1[2], rest.Head[2]
		local found = Rig.solve(place("LegR1"), place("LegL1"), place("Head"), w, low, high)
		t.expect(found ~= nil)
		t.expect(math.abs(found.scale - 2) < 1e-4)
		t.expect(near(found.origin, v3(5, 6, 7), 1e-4))
		t.expect(near(found.x, x, 1e-4) and near(found.y, y, 1e-4) and near(found.z, z, 1e-4))
		t.expect(
			Rig.solve(place("LegR1"), place("LegL1"), place("Head"), w * 2, low, high) == nil,
			"the wrong shape is refused"
		)
	end)

	t.test("each foot is heard once a stride", function()
		local lands = SeedlingMotion.LANDS
		local four = ShrubosaurusMotion.lands(0)
		local two, all, back = 0, 0, 0
		local phase = 0.9
		for _ = 1, 400 do
			local after = (phase + 0.0125) % 1
			two += if SeedlingMotion.footLanded(phase, after, lands) then 1 else 0
			all += if SeedlingMotion.footLanded(phase, after, four) then 1 else 0
			back += if SeedlingMotion.footLanded(after, phase, lands) then 1 else 0
			phase = after
		end
		t.expectEqual(two, 10, "five strides on two feet")
		t.expectEqual(all, 20, "five strides on four")
		t.expect(math.abs(back - 10) <= 1, `backwards {back}`)
		t.expect(not SeedlingMotion.footLanded(0.3, 0.3, lands), "standing still")
	end)
end
