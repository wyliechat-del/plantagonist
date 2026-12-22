local Sounds = require("../src/shared/Config/Sounds")
local AirSounds = require("../src/shared/Rules/AirSounds")

local DT = 1 / 60

-- Plays { seconds, grounded, rise } parts from time 100 and counts what is
-- heard.
local function play(parts, flewAt: number?, tossedAt: number?)
	local state = AirSounds.new()
	local time = 100
	local heard = { quiet = 0, flaps = 0, thuds = 0 }
	for _, part in parts do
		for _ = 1, math.round(part[1] / DT) do
			time += DT
			local quiet, flaps, landed = AirSounds.step(Sounds.air, state, {
				time = time,
				grounded = part[2],
				rise = part[3],
				flewAt = if flewAt and time >= flewAt then flewAt else nil,
				tossedAt = if tossedAt and time >= tossedAt then tossedAt else nil,
			})
			heard.quiet += if quiet then DT else 0
			heard.flaps += if flaps then DT else 0
			heard.thuds += if landed then 1 else 0
		end
	end
	return heard
end

return function(t)
	t.test("a jump stops the steps and lands without a thud", function()
		local heard = play({ { 1, true, 0 }, { 0.6, false, 5 }, { 1, true, 0 } })
		t.expect(heard.quiet > 0.45 and heard.quiet < 0.6)
		t.expectEqual(heard.thuds, 0)
		t.expectEqual(heard.flaps, 0)
	end)

	t.test("a small bump in the ground doesn't stop the steps", function()
		local heard = play({ { 1, true, 0 }, { 0.05, false, 0 }, { 1, true, 0 } })
		t.expectEqual(heard.quiet, 0)
	end)

	t.test("a flight flaps, glides down in silence and lands with one thud", function()
		local parts = { { 1, true, 0 }, { 6, false, 0 }, { 2, false, -8 }, { 2, true, 0 } }
		local heard = play(parts, 100.9)
		t.expect(heard.flaps > 5.9 and heard.flaps < 6.5, `flapped {heard.flaps}`)
		t.expectEqual(heard.thuds, 1)
	end)

	t.test("a toss lands with one thud and never flaps", function()
		local parts =
			{ { 1, true, 0 }, { 1, false, 10 }, { 1, true, 0 }, { 0.5, false, 5 }, { 1, true, 0 } }
		local heard = play(parts, nil, 100.9)
		t.expectEqual(heard.thuds, 1)
		t.expectEqual(heard.flaps, 0)
	end)

	t.test("a flight from before you joined makes no sound", function()
		local heard = play({ { 1, true, 0 }, { 0.6, false, 5 }, { 1, true, 0 } }, 20)
		t.expectEqual(heard.thuds, 0)
	end)
end
