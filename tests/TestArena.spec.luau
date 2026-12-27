local Arena = require("../src/shared/Rules/TestArena")
local Combat = require("../src/shared/Config/Combat")
local Config = require("../src/shared/Config/TestArena")
local HillsShape = require("../src/shared/Config/HillsShape")
local Levels = require("../src/shared/Config/Levels")
local Map = require("../src/shared/Config/Map")
local MapRules = require("../src/shared/Rules/Map")
local Pickups = require("../src/shared/Config/Pickups")
local PowerUps = require("../src/shared/Config/PowerUps")
local PowerUpRules = require("../src/shared/Rules/PowerUps")
local Slots = require("../src/shared/Rules/Slots")

return function(t)
	t.test("test arena: one plant of each level, spread round the safe field", function()
		local seen = {}
		local angles = {}
		for _, post in Config.posts do
			t.expect(seen[post.level] == nil, `one plant of level {post.level}`)
			seen[post.level] = true
			table.insert(angles, post.angle)
		end
		t.expectEqual(#Config.posts, #Levels.list)
		table.sort(angles)
		for index, angle in angles do
			local next = angles[index % #angles + 1]
			local gap = (next - angle) % 360
			t.expect(gap >= 40 and gap <= 80, `{gap} degrees after {angle}`)
		end
	end)

	t.test("test arena: the spots are on open ground, off the ways in and the apple", function()
		local layout = MapRules.forestLayout(Map)
		local apple = Pickups.goldenApple
		for _, post in Config.posts do
			local x, z = Arena.spot(Map, post)
			local name = `level {post.level} at {math.floor(x)}, {math.floor(z)}`
			for dx = -6, 6, 6 do
				for dz = -6, 6, 6 do
					local px, pz = x + dx, z + dz
					t.expect(not MapRules.inField(Map, px, pz), `{name}: outside the field`)
					t.expect(not MapRules.inHidingGrass(Map, px, pz), `{name}: hiding grass`)
					t.expect(MapRules.cowPenAt(Map, px, pz) == nil, `{name}: cow pen`)
					t.expect(MapRules.forestTreeClear(Map, layout, px, pz, 2), `{name}: forest`)
					t.expect(
						px < 0 or pz > 0 or MapRules.hillsHeight(Map, HillsShape, px, pz) <= 0,
						`{name}: hills`
					)
					local river = MapRules.closestOnLine(Map.River.centreLine, px, pz)
					t.expect(river > Map.River.width / 2, `{name}: river`)
				end
			end
			for _, exit in MapRules.exitAngles(Map) do
				local a = math.rad(exit)
				local ex, ez = math.cos(a) * Map.Field.radius, math.sin(a) * Map.Field.radius
				t.expect(math.sqrt((x - ex) ^ 2 + (z - ez) ^ 2) > 15, `{name}: way in at {exit}`)
			end
			local area = Combat.biteAreas[post.level]
			local toApple = math.sqrt((x - apple.x) ^ 2 + (z - apple.z) ^ 2)
			t.expect(toApple > area.front + 10, `{name}: apple {toApple}`)
		end
	end)

	t.test("test arena: trees keep clear of the spots only while it is on", function()
		local x, z = Arena.spot(Map, Config.posts[1])
		t.expect(not Arena.isClear(Map, Config, x, z, 0))
		t.expect(Arena.isClear(Map, Config, 300, 300, 5))
		t.expect(Arena.isClear(Map, { on = false, posts = Config.posts }, x, z, 0))
	end)

	t.test("test arena: a full kit of different attacks and defences for each level", function()
		for level, info in Levels.list do
			for try = 0, 20 do
				local kit = Arena.kit(PowerUps, info, function()
					return (try * 0.37) % 1
				end)
				t.expectEqual(#kit.attack, info.attackSlots, `level {level} attacks`)
				t.expectEqual(#kit.defence, info.defenceSlots, `level {level} defences`)
				local seen = {}
				for _, list in kit do
					for _, id in list do
						t.expect(not seen[id], `{id} twice`)
						seen[id] = true
					end
				end
				for _, id in kit.attack do
					t.expect(PowerUpRules.isAttack(PowerUps, id), `{id} hits others`)
				end
				local rings = Arena.rings(Levels, level)
				t.expect(rings >= info.minRings and rings < Levels.rootRings)
				local next = Levels.list[level + 1]
				t.expect(next == nil or rings < next.minRings)
			end
		end
	end)

	t.test("test arena: the writing names what it holds", function()
		local kit = { attack = { "spider", "snake" }, defence = { "skunk" } }
		t.expectEqual(
			Arena.note(PowerUps, kit, 2, 1),
			"Attack: Venom melee, Slash ranged\nDefense: Strangle"
		)
		t.expectEqual(Arena.note(PowerUps, kit, 1, 0), "Attack: Venom melee\nDefense: none")
	end)

	t.test("slots: filled again after a use, a lost level and a new start", function()
		local slots = Slots.new(2, 1)
		local attacks, defences = { "spider", "snake", "eel" }, { "skunk", "toad" }
		t.expect(Slots.fill(slots, attacks, defences))
		t.expect(not Slots.fill(slots, attacks, defences), "nothing to do")
		Slots.take(slots, "attack", 2)
		t.expect(Slots.fill(slots, attacks, defences))
		t.expectEqual(slots.attack[2].id, "snake")
		Slots.resize(slots, 3, 2)
		slots.attack[1].id = "eel"
		Slots.fill(slots, attacks, defences)
		t.expectEqual(slots.attack[1].id, "spider")
		t.expectEqual(slots.attack[3].id, "eel")
		t.expectEqual(slots.defence[2].id, "toad")
	end)
end
