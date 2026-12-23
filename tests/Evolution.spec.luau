local Config = require("../src/shared/Config/Evolution")
local Evolution = require("../src/shared/Rules/Evolution")

return function(t)
	t.test("Evolution: the camera leaves from the player's view and comes back to it", function()
		for _, yaw in { -3, 0, 2.5 } do
			local from = { yaw = yaw, pitch = 0.4, distance = 20, height = 1.5 }
			for _, at in { 0, Config.camera.back } do
				local view = Evolution.camera(Config, from, 1, 6, 2, at)
				for key, value in from do
					t.expect(math.abs(view[key] - value) < 1e-6, `{key} is {view[key]} at {at}`)
				end
			end
		end
	end)

	t.test("Evolution: between, it looks at the plant from three quarters on", function()
		for _, yaw in { -3, -1, 0, 1, 3 } do
			local from = { yaw = yaw, pitch = 0.4, distance = 20, height = 1.5 }
			local view = Evolution.camera(Config, from, 0.5, 6, 2, 2)
			local round = (view.yaw - 0.5 + math.pi) % (2 * math.pi) - math.pi
			t.expect(math.abs(math.abs(math.deg(round)) - Config.camera.turn) < 1e-6)
			t.expect(math.abs(view.yaw - yaw) <= math.pi, "it goes the long way round")
		end
	end)

	t.test("Evolution: the leaves are thick at the change and all gone in the end", function()
		local L = Config.leaves
		local function flying(at)
			local n = 0
			for i = 1, L.count do
				local place = Evolution.leaf(Config, i, at)
				if place then
					n += 1
					t.expect(vector.magnitude(place) < 3, "a leaf is far away")
				end
			end
			return n
		end
		t.expectEqual(flying(0), 0)
		t.expect(flying(Config.swapAt) > L.count / 2, "few leaves at the change")
		t.expectEqual(flying(L.last + L.seconds), 0)
	end)

	t.test("Evolution: dropping a level bursts leaves outwards, for under a second", function()
		local B = Config.burst
		t.expect(B.seconds < 1)
		for i = 1, B.count do
			local from = Evolution.burstLeaf(Config, i, 0)
			local to = Evolution.burstLeaf(Config, i, B.seconds * 0.9)
			assert(from and to, "a leaf is missing")
			local function out(p)
				return math.sqrt(p.x * p.x + p.z * p.z)
			end
			t.expect(out(to) > out(from), "a leaf goes in, not out")
			t.expect(out(to) < 1, "a leaf goes far")
			t.expect(Evolution.burstLeaf(Config, i, B.seconds) == nil)
		end
	end)

	t.test("Evolution: nobody can be attacked before they can move again", function()
		t.expect(Config.swapAt < Config.free and Config.free <= Config.safe)
		t.expect(Config.camera.back <= Config.safe)
	end)
end
