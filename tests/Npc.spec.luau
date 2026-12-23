local Npc = require("../src/shared/Config/Npc")
local NpcRules = require("../src/shared/Rules/Npc")

local me = { level = 3, x = 0, z = 0 }

return function(t)
	t.test("flees much bigger plants first", function()
		local action = NpcRules.decide(Npc, me, {
			{ key = "big", level = 5, x = 20, z = 0 },
			{ key = "small", level = 1, x = 5, z = 0 },
		}, {})
		t.expectEqual(action.kind, "flee")
		t.expectEqual(action.key, "big")
	end)

	t.test("hunts smaller plants, then eats creatures, then wanders", function()
		local hunt = NpcRules.decide(Npc, me, { { key = "small", level = 2, x = 5, z = 0 } }, {
			{ key = "bug", x = 1, z = 0 },
		})
		t.expectEqual(hunt.kind, "hunt")
		local eat = NpcRules.decide(Npc, me, { { key = "same", level = 3, x = 5, z = 0 } }, {
			{ key = "far", x = 30, z = 0 },
			{ key = "near", x = 3, z = 0 },
		})
		t.expectEqual(eat.kind, "eat")
		t.expectEqual(eat.key, "near")
		t.expectEqual(NpcRules.decide(Npc, me, {}, {}).kind, "wander")
	end)

	t.test("a stuck bot turns 30 degrees after 3 seconds, and more if still stuck", function()
		local state = NpcRules.newStuck(0, 0, 0)
		local turns = {}
		for step = 1, 40 do
			local now = step * Npc.thinkEverySeconds
			-- Pressed against a wall, wanting to go along +x.
			local dx, dz = NpcRules.unstick(Npc, state, now, 0, 0, 50, 0, true)
			if dx and dz then
				local turn = math.round(math.deg(math.atan2(dz, dx)))
				if turns[#turns] ~= turn then
					table.insert(turns, turn)
				end
				t.expect(now >= Npc.stuckSeconds, `turned at {now}`)
			end
		end
		t.expectEqual(table.concat(turns, " ", 1, 3), "30 60 90")
	end)

	t.test("a bot that moves, or has a reason to stand, isn't stuck", function()
		local walking = NpcRules.newStuck(0, 0, 0)
		local standing = NpcRules.newStuck(0, 0, 0)
		for step = 1, 40 do
			local now = step * Npc.thinkEverySeconds
			t.expectEqual(NpcRules.unstick(Npc, walking, now, step * 3, 0, 500, 0, true), nil)
			t.expectEqual(NpcRules.unstick(Npc, standing, now, 0, 0, 50, 0, false), nil)
		end
	end)

	t.test("after its detour a bot goes back to what it wanted", function()
		local state = NpcRules.newStuck(0, 0, 0)
		t.expect(NpcRules.unstick(Npc, state, 3, 0, 0, 50, 0, true) ~= nil)
		t.expect(NpcRules.unstick(Npc, state, 4, 0, 5, 50, 0, true) ~= nil)
		t.expectEqual(NpcRules.unstick(Npc, state, 5, 0, 10, 50, 0, true), nil)
	end)
end
