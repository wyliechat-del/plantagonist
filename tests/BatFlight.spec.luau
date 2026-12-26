local BatModel = require("../src/shared/Config/BatModel")
local BatPaths = require("../src/shared/Config/BatPaths")
local Map = require("../src/shared/Config/Map")
local MapRules = require("../src/shared/Rules/Map")
local BatFlight = require("../src/shared/Rules/BatFlight")
local Deciduodocus = require("../src/shared/Config/Deciduodocus")
local HillsShape = require("../src/shared/Config/HillsShape")

return function(t)
	t.test("a square of points makes a closed loop starting at the first point", function()
		local path = BatFlight.sample({ { 0, 0 }, { 40, 0 }, { 40, 40 }, { 0, 40 } }, 1)
		local x, z, dx = BatFlight.at(path, 0)
		t.expect(math.abs(x) < 1e-6 and math.abs(z) < 1e-6, "starts at the first point")
		t.expect(dx > 0.6, "heads for the second point (cutting the corner)")
		t.expect(path.length > 4 * 30 and path.length < 4 * 45, "round about the square")
		t.expect(math.abs(path.step * path.count - path.length) < 1e-6, "even steps")
		-- Round the whole loop comes back to the start.
		local x2, z2 = BatFlight.at(path, path.length)
		t.expect(math.abs(x2) < 1e-6 and math.abs(z2) < 1e-6)
		-- Steps along it are about a stud.
		local ax, az = BatFlight.at(path, 10)
		local bx, bz = BatFlight.at(path, 11)
		t.expect(math.abs(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) - 1) < 0.05)
	end)

	t.test("turns are measured with a sign, straight is none", function()
		local path = BatFlight.sample({ { 0, 0 }, { 40, 0 }, { 40, 40 }, { 0, 40 } }, 1)
		-- +x then +z: towards +z is positive.
		t.expect(BatFlight.turn(path, path.length / 4, 4) > 0)
		local straight = BatFlight.sample({ { 0, 0 }, { 100, 0 }, { 200, 0 }, { 100, 1 } }, 1)
		t.expect(math.abs(BatFlight.turn(straight, 100, 4)) < 0.01)
		t.expectEqual(BatFlight.bank(1, 6, 35), 35)
		t.expectEqual(BatFlight.bank(-1, 6, 35), -35)
	end)

	t.test("heights rise before a high point and fall after it", function()
		local values = {}
		for i = 1, 40 do
			values[i] = if i == 20 then 10 else 0
		end
		local eased = BatFlight.ease(values, 3)
		t.expectEqual(eased[20], 10)
		t.expect(eased[17] > 0 and eased[17] < 10, "climbing before")
		t.expect(eased[23] > 0 and eased[23] < 10, "coming down after")
		t.expectEqual(eased[10], 0)
		-- Wraps round the loop.
		values[20], values[1] = 0, 10
		t.expect(BatFlight.ease(values, 3)[40] > 0)
	end)

	t.test("a fright climbs, then glides back down", function()
		t.expectEqual(BatFlight.lift(0, 1.65, 2), 0)
		t.expectEqual(BatFlight.lift(1.65, 1.65, 2), 1)
		local half = BatFlight.lift(1.65 + 1, 1.65, 2)
		t.expect(half > 0.4 and half < 0.6)
		t.expectEqual(BatFlight.lift(3.65, 1.65, 2), 0)
	end)

	t.test("the wings tuck at the shed doors and open away from them", function()
		local shed = Map.Grassland.shed
		local middle = (shed.z0 + shed.z1) / 2
		t.expectEqual(BatFlight.doorTuck(shed, 6, 4, shed.x0, middle), 1)
		t.expectEqual(BatFlight.doorTuck(shed, 6, 4, shed.x1 + 6, middle), 1)
		t.expectEqual(BatFlight.doorTuck(shed, 6, 4, shed.x0 + 6, middle), 1)
		local easing = BatFlight.doorTuck(shed, 6, 4, shed.x0 - 8, middle)
		t.expect(easing > 0 and easing < 1)
		t.expectEqual(BatFlight.doorTuck(shed, 6, 4, shed.x0 - 10, middle), 0)
		-- Open (gliding) in the middle of the shed.
		t.expectEqual(BatFlight.doorTuck(shed, 6, 4, (shed.x0 + shed.x1) / 2, middle), 0)
		t.expect(BatFlight.inBox(shed, (shed.x0 + shed.x1) / 2, middle))
		t.expect(not BatFlight.inBox(shed, shed.x0 - 1, middle))
	end)

	t.test("the grassland bat flies through both shed doors", function()
		local shed = Map.Grassland.shed
		local middle = (shed.z0 + shed.z1) / 2
		local half = shed.doorWidth / 2
		for _, info in BatPaths.paths do
			if info.name ~= "Grassland" then
				continue
			end
			local path = BatFlight.sample(info.points, BatPaths.step)
			local inside = 0
			for n = 0, path.count - 1 do
				local x, z = BatFlight.at(path, n * path.step)
				if x >= shed.x0 - 1 and x <= shed.x1 + 1 and z >= shed.z0 and z <= shed.z1 then
					inside += 1
					-- Through the doors with room for the tucked wings
					-- (about 3.2 across).
					t.expect(math.abs(z - middle) <= half - 1.7, `({x}, {z}) is off the door line`)
				end
			end
			t.expect(inside > 60, "goes through the shed")
		end
	end)

	t.test("the River bat keeps to the marsh side, over the river only under the bridge", function()
		for _, info in BatPaths.paths do
			if info.name ~= "River" then
				continue
			end
			local path = BatFlight.sample(info.points, BatPaths.step)
			local x, z = BatFlight.at(path, 0)
			local under = false
			for n = 0, path.count - 1 do
				x, z = BatFlight.at(path, n * path.step)
				local bridge = Map.MoonBridge
				local nearBridge = math.sqrt((x - bridge.x) ^ 2 + (z - bridge.z) ^ 2) < 45
				t.expect(
					nearBridge or not MapRules.inRiver(Map, x, z),
					`({x}, {z}) is over the river`
				)
				under = under or math.sqrt((x - bridge.x) ^ 2 + (z - bridge.z) ^ 2) < 2
			end
			t.expect(under, "goes under the moon bridge")
		end
	end)

	t.test("every bat path is a loop in its own quarter's part of the map", function()
		t.expectEqual(#BatPaths.paths, 6)
		local byTerritory = {}
		for _, info in BatPaths.paths do
			byTerritory[info.territory] = (byTerritory[info.territory] or 0) + 1
			local path = BatFlight.sample(info.points, BatPaths.step)
			t.expect(path.length > 400, `{info.name} is long enough`)
			local spawn = info.points[1]
			t.expectEqual(MapRules.territoryAt(Map, spawn[1], spawn[2]), info.territory)
			for n = 0, path.count - 1, 5 do
				local x, z = BatFlight.at(path, n * path.step)
				t.expect(
					math.abs(x) < Map.halfSize and math.abs(z) < Map.halfSize,
					`{info.name} stays on the map`
				)
			end
		end
		t.expectEqual(byTerritory.Hills, 3)
		t.expectEqual(byTerritory.River, 1)
		t.expectEqual(byTerritory.Forest, 1)
		t.expectEqual(byTerritory.Grassland, 1)
		t.expect(BatModel.fleeHeight > BatModel.height)
	end)

	t.test("bats go round players' trees and come back to their path", function()
		local layout = MapRules.forestLayout(Map)
		local function blocked(x, z)
			return MapRules.batBlocked(Map, HillsShape, layout, BatModel.wingReach, x, z)
		end
		local clear, blends = BatModel.treeClear, BatModel.treeBlends
		local tried, fitted = 0, 0
		for index, info in BatPaths.paths do
			local path = BatFlight.sample(info.points, BatPaths.step)
			for n = 1, path.count, 23 do
				for _, aside in { 0, 5, -9 } do
					local x, z, dx, dz = BatFlight.at(path, n * path.step)
					x, z = x - dz * aside, z + dx * aside
					if
						not MapRules.treeRoom(Map, HillsShape, layout, Deciduodocus.game.room, x, z)
					then
						continue
					end
					tried += 1
					local bent, stuck = BatFlight.bend(
						path,
						{ { x, z } },
						clear,
						blends,
						BatModel.treeSteepest,
						blocked
					)
					if stuck > 0 then
						continue
					end
					fitted += 1
					t.expect(bent.count == path.count)
					local moved = 0
					for i = 1, bent.count do
						local gap = math.sqrt((bent.x[i] - x) ^ 2 + (bent.z[i] - z) ^ 2)
						t.expect(gap >= clear - 0.5, `path {index} is {gap} from a tree`)
						local j = i % bent.count + 1
						local far =
							math.sqrt((bent.x[j] - bent.x[i]) ^ 2 + (bent.z[j] - bent.z[i]) ^ 2)
						t.expect(far < 3, `path {index} jumps {far} studs in one step`)
						if bent.x[i] ~= path.x[i] or bent.z[i] ~= path.z[i] then
							moved += 1
						end
					end
					t.expect(moved > 0 and moved < path.count, "only bends near the tree")
				end
			end
		end
		t.expect(tried > 100 and fitted / tried > 0.85, `only {fitted} of {tried} spots fit`)
	end)

	t.test("bats go round two trees standing side by side", function()
		local path = BatFlight.sample({ { 0, 0 }, { 200, 0 }, { 200, 200 }, { 0, 200 } }, 1)
		local function never()
			return false
		end
		local x, z = BatFlight.at(path, 100)
		local spots = { { x, z }, { x + 31, z } }
		local bent, stuck = BatFlight.bend(
			path,
			spots,
			BatModel.treeClear,
			BatModel.treeBlends,
			BatModel.treeSteepest,
			never
		)
		t.expect(stuck == 0, "no way round")
		for i = 1, bent.count do
			for _, spot in spots do
				local gap = math.sqrt((bent.x[i] - spot[1]) ^ 2 + (bent.z[i] - spot[2]) ^ 2)
				t.expect(gap >= BatModel.treeClear - 0.5, `{gap} from a tree`)
			end
		end
		-- Changing over is smooth from the old loop to the new one.
		local ax, az = BatFlight.between(path, bent, 0, 100)
		t.expect(math.abs(ax - x) < 1e-6 and math.abs(az - z) < 1e-6)
		local half = BatFlight.mix(path, bent, 0.5)
		local hx, hz = BatFlight.between(path, bent, 0.5, 100)
		local mx, mz = BatFlight.at(half, 100)
		t.expect(math.abs(hx - mx) < 1e-6 and math.abs(hz - mz) < 1e-6)
	end)
end
