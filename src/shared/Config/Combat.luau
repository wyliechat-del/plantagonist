--[[
	Bites between plants, ranged attacks and the safety timers around fights.
]]

local Combat = {}

-- A bite takes this many rings per attacker level.
Combat.ringsPerAttackerLevel = 1

-- Seconds between bites by the same plant.
Combat.biteCooldown = 0.8

-- Share of each bite's rings that goes to the biter. The rest spills on the
-- ground as nuts. The biter's share is rounded up, so a 1 ring peck still pays.
Combat.biterShare = 0.5

-- Rings each nut is worth when eaten.
Combat.ringsPerNut = 1

-- Eating a plant (bringing it to 0 rings) pays this many rings per victim level.
Combat.eatBonusPerVictimLevel = 2

-- After dropping a level, a plant can't be bitten for this long.
Combat.escapeSeconds = 1.5

-- After leaving the conservatory, a plant can't be bitten for this long.
Combat.spawnProtectionSeconds = 3

-- Ranged power ups fly at this speed, so they can be dodged.
Combat.projectileStudsPerSecond = 37.5

-- Where bites and melee power ups reach at each level (build 36H, from the
-- ovals Wylie drew): an oval on the ground that turns with the plant. It
-- reaches `front`, `behind` and at its widest `side` studs from a point
-- `ahead` of the plant's middle to its target's edge. `ahead` is at scale 1:
-- levels 1 to 4 reach from their body, 5 and 6 from their main head.
Combat.biteAreas = table.freeze({
	table.freeze({ ahead = 0, front = 10, side = 6, behind = 3 }),
	table.freeze({ ahead = 0, front = 11, side = 7, behind = 3.5 }),
	table.freeze({ ahead = 0, front = 12, side = 8, behind = 4 }),
	table.freeze({ ahead = 0, front = 15, side = 12, behind = 6 }),
	table.freeze({ ahead = 6, front = 18, side = 14, behind = 9 }),
	table.freeze({ ahead = 6.7, front = 20, side = 15, behind = 10 }),
})
-- Melee power ups reach this many times as far as bites, all round (build
-- 46, Wylie). Shots don't: their teardrop comes from the bite's `front`.
Combat.meleePowerUpReach = 1.25
-- How far over and under the plant's edge they reach.
Combat.biteHeightStuds = 9

-- Where ranged power ups reach (build 39, Wylie's teardrop): a teardrop on
-- the ground that turns with the plant. Its point is where the bite area
-- starts from (`ahead`), and its round end is ahead: `lengthInFronts` times
-- the level's bite `front` long, and `halfWidthShare` of its length to each
-- side at its widest (from Wylie's picture). A plant up to `heightStuds`
-- over or under counts.
Combat.teardrop = table.freeze({
	lengthInFronts = 3,
	halfWidthShare = 0.3,
	heightStuds = 20,
})

-- Big plants (from `roarFromLevel`) roar for `roarSeconds` before a bite or
-- melee hit on a plant lands, so small plants can dart in and out. Bites on
-- creatures don't roar. A target that gets out of reach during the roar is
-- missed.
Combat.roarFromLevel = 4
Combat.roarSeconds = 0.25

-- Big plants (from `liftFromLevel`) that bite or melee hit a smaller plant
-- hold it in their mouth for `liftSeconds`, then toss it (like a cow).
-- `liftHeight` is studs above the biter's root per unit of the biter's scale.
Combat.liftFromLevel = 4
Combat.liftSeconds = 0.5
Combat.liftHeight = 3.5

-- Big plants (from `staggerFromLevel`) that get hit stagger: they can't move
-- for `staggerSeconds` and are nudged back at `staggerStepSpeed` studs per
-- second (about one step).
Combat.staggerFromLevel = 4
Combat.staggerSeconds = 0.25
Combat.staggerStepSpeed = 12

return table.freeze(Combat)
