local Awards = require("../src/shared/Config/Awards")
local Combat = require("../src/shared/Config/Combat")
local Levels = require("../src/shared/Config/Levels")
local PowerUps = require("../src/shared/Config/PowerUps")
local AwardRules = require("../src/shared/Rules/Awards")
local Bite = require("../src/shared/Rules/Bite")
local Growth = require("../src/shared/Rules/Growth")

-- Bites a victim until it is eaten, moving rings as Combat.bitePlant does.
-- Returns the gap and the attacker's level at the end.
local function fight(attackerRings: number, victimRings: number): (number, number)
	local gap = nil
	while victimRings > 0 do
		local attackerLevel = Growth.levelFor(Levels.list, attackerRings)
		local victimLevel = Growth.levelFor(Levels.list, victimRings)
		gap = AwardRules.biggestGap(gap, attackerLevel, victimLevel)
		local floor = Growth.dropFloor(Levels.list, victimLevel)
		local result = Bite.resolve(Combat, attackerLevel, victimRings, floor)
		victimRings = result.victimRings
		attackerRings += result.toBiter
	end
	return gap :: number, Growth.levelFor(Levels.list, attackerRings)
end

return function(t)
	t.test("first bite comes from eating a creature, once", function()
		local progress = AwardRules.newProgress()
		AwardRules.recordEaten(progress, "spider")
		local new = AwardRules.collectNew(Awards, PowerUps, progress)
		t.expectEqual(#new, 1)
		t.expectEqual(new[1].id, "FirstBite")
		t.expectEqual(#AwardRules.collectNew(Awards, PowerUps, progress), 0, "not earned twice")
	end)

	t.test("family awards need every creature in the family", function()
		local progress = AwardRules.newProgress()
		for _, id in { "spider", "wasp", "toad" } do
			AwardRules.recordEaten(progress, id)
		end
		AwardRules.collectNew(Awards, PowerUps, progress)
		t.expect(not progress.earned.VenomCollector)
		AwardRules.recordEaten(progress, "bee")
		AwardRules.collectNew(Awards, PowerUps, progress)
		t.expect(progress.earned.VenomCollector)
	end)

	t.test("show off needs all four special moves used", function()
		local progress = AwardRules.newProgress()
		for _, id in { "bat", "blowfish", "centipede", "stickInsect" } do
			AwardRules.recordUsed(progress, id)
		end
		AwardRules.collectNew(Awards, PowerUps, progress)
		t.expect(progress.earned.ShowOff)
	end)

	t.test("counters", function()
		local progress = AwardRules.newProgress()
		AwardRules.addCount(progress, "rainCaught", 9)
		AwardRules.collectNew(Awards, PowerUps, progress)
		t.expect(not progress.earned.RainDancer)
		AwardRules.addCount(progress, "rainCaught")
		AwardRules.collectNew(Awards, PowerUps, progress)
		t.expect(progress.earned.RainDancer)
	end)

	t.test("giant slayer counts though the attacker grows during the fight", function()
		local list = Levels.list
		for level = 1, #list - 2 do
			local gap, endLevel = fight(list[level].minRings, list[level + 2].minRings)
			t.expect(endLevel > level, `level {level} grows in the fight`)
			t.expect(AwardRules.isGiant(Awards, gap), `level {level} eats level {level + 2}`)
		end
	end)

	t.test("giant slayer needs two levels, not one", function()
		local list = Levels.list
		for level = 1, #list - 1 do
			local gap = fight(list[level].minRings, list[level + 1].minRings)
			t.expect(not AwardRules.isGiant(Awards, gap), `level {level} eats level {level + 1}`)
		end
		t.expect(not AwardRules.isGiant(Awards, nil))
	end)

	t.test("repair fills in old or broken saves", function()
		local repaired = AwardRules.repair({ counters = { rooted = 2 } })
		t.expectEqual(repaired.counters.rooted, 2)
		t.expectEqual(type(repaired.eaten), "table")
		t.expectEqual(type(AwardRules.repair(nil).earned), "table")
	end)

	t.test("every award has a valid kind and target", function()
		for _, award in Awards.list do
			local ok = pcall(AwardRules.isMet, PowerUps, award, AwardRules.newProgress())
			t.expect(ok, `{award.id} checks without error`)
		end
	end)
end
