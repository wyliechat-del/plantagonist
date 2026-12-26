local Config = require("../src/shared/Config/Deciduodocus")
local Model = require("../src/shared/Config/DeciduodocusModel")
local Motion = require("../src/shared/Rules/DeciduodocusMotion")
local Old = require("../src/shared/Config/SnaposaurusModel")
local Rooting = require("../src/shared/Rules/Rooting")
local SeedlingMotion = require("../src/shared/Rules/SeedlingMotion")
local Snaposaurus = require("../src/shared/Config/Snaposaurus")
local Sounds = require("../src/shared/Config/Sounds")
local Plants = require("../src/shared/Config/Plants")

local END = Config.change.seconds
-- Studs a unit of the model.
local UNITS = Config.heightStuds / Model.height

local function new()
	return Motion.new(SeedlingMotion, Config, Model, Old)
end

-- Whether every bone of `bones` is somewhere real, with a true turn.
local function sound(t, bones, what: string)
	for name, f in bones do
		for _, v in { f.p, f.x, f.y, f.z } do
			t.expect(vector.magnitude(v) < 1e4, `{what}: {name} is lost`)
		end
		t.expect(math.abs(vector.magnitude(f.x) - 1) < 0.01, `{what}: {name} is stretched`)
		t.expect(math.abs(vector.dot(f.x, f.y)) < 0.01, `{what}: {name} is skewed`)
	end
end

return function(t)
	t.test("Deciduodocus: every bone has a place all through the change and the end", function()
		local sim = new()
		for time = 0, END, 0.25 do
			local s = Motion.change(sim, time)
			sound(t, s.tree, `change {time}`)
			for name in sim.rest do
				t.expect(s.tree[name], `change {time}: {name} has no place`)
			end
			if s.was then
				sound(t, s.was, `level 6 at {time}`)
			end
			local gone = Motion.vanish(sim, time)
			sound(t, gone.tree, `end {time}`)
			for name in sim.rest do
				t.expect(gone.tree[name] or string.find(name, "^Ant") or string.find(name, "^Old"))
			end
		end
	end)

	t.test("Deciduodocus: the change ends as the tree stands, and the end starts there", function()
		local sim = new()
		local stand = Motion.stand(sim)
		local last, first = Motion.change(sim, END), Motion.vanish(sim, 0)
		t.expect(last.was == nil and math.abs(last.yaw) < 1e-6)
		for name, f in stand do
			if string.find(name, "^Ant") or string.find(name, "^Old") then
				continue
			end
			t.expect(vector.magnitude(last.tree[name].p - f.p) < 0.02, `{name} jumps as it settles`)
			t.expect(vector.magnitude(first.tree[name].p - f.p) < 0.02, `{name} jumps as it goes`)
		end
	end)

	t.test("Deciduodocus: level 6 starts the change at its size in the game", function()
		local units = Config.heightStuds / Model.height
		local level = Snaposaurus.levels[1]
		local was = Snaposaurus.studsPerUnit * Plants.scaleByLevel[level]
		t.expect(math.abs(Config.change.small * units / was - 1) < 0.01)
	end)

	t.test("Deciduodocus: antlers are always seen", function()
		local sim = new()
		for time = 0, END, 0.05 do
			local s = Motion.change(sim, time)
			local old = if s.was then s.showWas.Skull else 0
			t.expect(
				math.max(old, s.show.Antlers, if time >= Config.change.over[2] then 1 else 0) == 1
			)
		end
	end)

	t.test("Deciduodocus: nothing of it is left at the end", function()
		local s = Motion.vanish(new(), Config.vanish.seconds)
		for name, much in s.show do
			t.expect(much < 0.01, `{name} is still there`)
		end
		t.expect(s.dark < 0.01 and s.heart.much < 0.01 and s.gone == nil)
	end)

	t.test("Deciduodocus: the camera sees it from in front, over the ground", function()
		local sim = new()
		local before
		for time = 0, END, 1 / 30 do
			local eye = Motion.camera(sim, time, Motion.change(sim, time).face)
			t.expect(eye.y > 0 and eye.z < 0, `camera behind it or under ground at {time}`)
			if before then
				t.expect(vector.magnitude(eye - before) < 2, `camera jumps at {time}`)
			end
			before = eye
		end
		t.expect(math.abs(Motion.fovFrom(28, 100, 100) - 28) < 1e-6)
		t.expect(Motion.fovFrom(28, 100, 50) > 28)
	end)

	t.test("Deciduodocus: white leaves rise and are gone by the end", function()
		local sim = new()
		local flying = 0
		for i = 1, Config.look.flyingLeaves do
			t.expect(Motion.leaf(sim, i, Config.vanish.fly[1]) == nil)
			t.expect(Motion.leaf(sim, i, Config.vanish.seconds) == nil, `leaf {i} is left`)
			local a, b = Motion.leaf(sim, i, 7.5), Motion.leaf(sim, i, 7.8)
			if a and b then
				flying += 1
				t.expect((b :: any).y > (a :: any).y)
			end
		end
		t.expect(flying > 40)
	end)

	t.test("Deciduodocus: the dark cloud never hides the tree", function()
		local far = vector.create(0, 30, -150)
		t.expectEqual(Motion.puffSeen(vector.create(0, 30, -60), 44, far), 0)
		t.expectEqual(Motion.puffSeen(vector.create(0, 30, 60), 44, far), 1)
		t.expectEqual(Motion.puffSeen(vector.create(60, 30, 0), 44, vector.create(60, 30, 5)), 0)
	end)

	t.test("Deciduodocus: lightning goes from the cloud to the ground", function()
		for n in Config.cloud.bolts do
			local points = Motion.bolt(Config.cloud, n)
			t.expectEqual(points[1].y, Config.cloud.boltTop)
			t.expectEqual(points[#points].y, 0)
		end
	end)

	t.test("Deciduodocus: shaking leaves the leaves where they were", function()
		local sim = new()
		t.expect(Motion.shake(sim, 0.1) ~= nil)
		t.expect(Motion.shake(sim, Config.shake.seconds + 0.01) == nil)
	end)

	t.test("Deciduodocus: its sounds are listed", function()
		for _, list in { Config.sounds.change, Config.sounds.vanish } do
			for _, item in list do
				t.expect(Sounds.ids[item.name], `no sound {item.name}`)
			end
		end
	end)

	t.test("Rooting: a tree stays with its player, then two minutes", function()
		local game = Config.game
		t.expect(Rooting.goesAt(game, 100, nil) == nil)
		t.expectEqual(Rooting.goesAt(game, 100, 150), 270)
		-- Someone who left the game during the change.
		t.expectEqual(Rooting.goesAt(game, 100, 90), 220)
	end)

	t.test("Rooting: Drop Fruit works every five seconds, after the change", function()
		local game = Config.game
		t.expect(not Rooting.canDrop(game, 99, 100, nil, true))
		t.expect(Rooting.canDrop(game, 100, 100, nil, true))
		t.expect(not Rooting.canDrop(game, 104, 100, 100, true))
		t.expect(Rooting.canDrop(game, 105, 100, 100, true))
		t.expect(not Rooting.canDrop(game, 105, 100, 100, false))
		t.expectEqual(Rooting.fruitLeft(game, 3, 0), 3)
		t.expectEqual(Rooting.fruitLeft(game, 3, game.fruitMost - 1), 1)
		t.expectEqual(Rooting.fruitLeft(game, 3, game.fruitMost), 0)
	end)

	t.test("Rooting: fruit lands on every side, clear of the trunk", function()
		local game = Config.game
		local sides = {}
		for _ = 1, 200 do
			local x, z = Rooting.fruitSpot(game, math.random, function()
				return true
			end)
			assert(x and z, "no spot")
			local far = math.sqrt(x * x + z * z)
			t.expect(far >= game.fruitReach[1] - 1e-6 and far <= game.fruitReach[2] + 1e-6)
			sides[`{x > 0}{z > 0}`] = true
		end
		local count = 0
		for _ in sides do
			count += 1
		end
		t.expectEqual(count, 4)
		t.expect(Rooting.fruitSpot(game, math.random, function()
			return false
		end) == nil)
	end)

	t.test("Deciduodocus: trees nearer than it, in the picture, are in the way", function()
		local far, wide = 80, 0.45
		t.expect(Motion.inTheWay(0, 40, 5, far, wide))
		t.expect(Motion.inTheWay(-20, 40, 5, far, wide), "at the edge")
		t.expect(not Motion.inTheWay(30, 40, 5, far, wide), "out of the picture")
		t.expect(not Motion.inTheWay(0, 90, 5, far, wide), "behind the tree")
		t.expect(not Motion.inTheWay(0, -10, 5, far, wide), "behind the camera")
		t.expect(Motion.inTheWay(3, -1, 5, far, wide), "round the camera")
	end)

	t.test(
		"Deciduodocus: a gentle breeze every 4 to 8 seconds, each tree at its own times",
		function()
			local sim = new()
			local stand = Motion.stand(sim)
			local B = Config.breeze
			local firsts = {}
			for seed = 1, 4 do
				local began, blowing = nil, false
				for time = 0, 120, 0.05 do
					local bones = Motion.breeze(sim, time, seed * 77)
					if bones and not blowing then
						if began then
							local wait = time - began
							t.expect(wait >= 3.9 and wait <= 8.1, `{wait} s between gusts`)
						else
							firsts[time] = true
						end
						began = time
					end
					blowing = bones ~= nil
					if bones then
						sound(t, bones, `breeze {time}`)
						local count = 0
						for name, f in bones do
							count += 1
							t.expect(
								vector.magnitude(f.p - stand[name].p) < 2.5 / UNITS,
								`{name} moves too far in a breeze`
							)
						end
						t.expect(count <= B.clumps * 4)
					end
				end
				t.expect(began, "no breeze at all")
			end
			local different = 0
			for _ in firsts do
				different += 1
			end
			t.expect(different >= 3, "the trees rustle together")
		end
	)
end
