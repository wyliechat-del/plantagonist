local Dash = require("../src/shared/Rules/DashLook")
local Looks = require("../src/shared/Config/PowerUpLooks")
local PowerUps = require("../src/shared/Config/PowerUps")

return function(t)
	local D = Looks.dash
	local LASTS = PowerUps.creatures.centipede.effect.speedBurstSeconds
	local feet = { vector.create(-1, 5, 0), vector.create(1, 5, 0) }

	t.test("dash: lightning for as long as the dash, and none before or after", function()
		t.expectEqual(#Dash.sparks(D, 1, feet, 5, -0.1, LASTS), 0)
		t.expectEqual(#Dash.sparks(D, 1, feet, 5, LASTS, LASTS), 0)
		t.expectEqual(#Dash.sparks(D, 1, {}, 5, 1, LASTS), 0)
		for i = 0, 35 do
			t.expect(#Dash.sparks(D, 1, feet, 5, i / 10, LASTS) > 0)
		end
	end)

	t.test("dash: the lightning stays near the feet and over the ground", function()
		for _, scale in { 0.6, 2.6 } do
			for i = 0, 40 do
				for _, piece in Dash.sparks(D, scale, feet, 5, i / 10, LASTS) do
					local p = piece.p
					t.expect(p.y > 5 and p.y < 5 + (D.low + D.high) * scale + 0.01)
					local near = math.min(math.abs(p.x + 1), math.abs(p.x - 1))
					t.expect(near < (D.long + D.zigzag) * scale)
				end
			end
		end
	end)

	t.test("dash: a trail stays a bit behind the plant, then goes", function()
		for _, scale in { 0.6, 2.6 } do
			local spots = {}
			local speed, lasts = 24, Dash.trailSeconds(D, scale)
			for i = 0, 120 do
				local now = i / 60
				Dash.follow(D, scale, spots, vector.create(0, 5, -speed * now), now, true)
				for _, piece in Dash.trail(D, scale, spots, now) do
					local behind = piece.p.z + speed * now
					t.expect(behind > -0.01 and behind < speed * lasts)
					t.expect(
						math.abs(piece.p.x) < (D.trail.wide / 2 + D.trail.swing) * scale + 0.01
					)
				end
			end
			t.expect(#Dash.trail(D, scale, spots, 2) > 0)
			-- Standing still adds nothing, and the end of the dash clears it.
			local count = #spots
			Dash.follow(D, scale, spots, spots[#spots].p, 2, true)
			t.expectEqual(#spots, count)
			Dash.follow(D, scale, spots, vector.zero, 2.01 + lasts, false)
			t.expectEqual(#spots, 0)
		end
	end)

	t.test("dash: the feet are bones of each level's look", function()
		local names =
			{ "Seedling", "Budteryx", "Saplodocus", "Shrubosaurus", "Bushiraptor", "Snaposaurus" }
		for level, name in names do
			local motion = require("../src/shared/Rules/SeedlingMotion") :: any
			local config = require(`../src/shared/Config/{name}`) :: any
			local model = require(`../src/shared/Config/{name}Model`) :: any
			local own = if level == 1
				then nil
				else require(`../src/shared/Rules/{name}Motion`) :: any
			local sim = if own then own.new(motion, config, model) else motion.new(model)
			local state = motion.newState()
			local bones
			if own then
				local pose = own.game(motion, config, state, 1 / 60, 0, 1, false, 0, nil, 0)
				bones = own.step(sim, pose, 1 / 60, true, nil)
			else
				local pose = motion.game(config, state, 1 / 60, 0, 1, false, 0)
				bones = motion.step(sim, pose, 1 / 60, true, nil)
			end
			for _, foot in D.feet[level] do
				t.expect(bones[foot] ~= nil, `{name} has no bone {foot}`)
			end
		end
	end)
end
