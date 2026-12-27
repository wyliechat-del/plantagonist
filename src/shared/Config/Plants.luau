--[[
	How plants look and behave in the world (placeholder art). Each level has a
	scale for the character; a scale of 1 is a standard Roblox character,
	about 5 studs tall.
]]

local Plants = {}

-- Height of a plant (ground to the top of its head) at scale 1, measured
-- from the placeholder look in PlantModel. Times the level's scale gives
-- each level's height: level 3 is about 8.1, level 4 about 11.8.
Plants.heightAtScale1 = 7.4

-- Character scale per level (index = level). Level 3 must fit tunnels
-- (`Config/Map.luau` Hills.tunnelClearance) and level 2 must fit hollow logs.
Plants.scaleByLevel = table.freeze({ 0.6, 0.8, 1.1, 1.6, 2.1, 2.6 })

-- Height of a standing plant's root part (its middle) over the ground at
-- scale 1. Times the level's scale; don't work it out from HipHeight, which
-- keeps its scale 1 value (Known traps, CLAUDE.md).
Plants.rootHeight = 3

-- Placeholder colours, { red, green, blue } from 0 to 255.
Plants.potColour = table.freeze({ 190, 100, 60 })
Plants.stemColour = table.freeze({ 70, 150, 60 })
Plants.headColour = table.freeze({ 90, 190, 70 })
Plants.mouthColour = table.freeze({ 200, 60, 80 })

-- Tossing: when a bigger plant bites a smaller one, the victim is thrown
-- away from the biter at this speed (studs per second), and up. Far enough to
-- get away (build 46, Wylie): about 30 studs from the ground, and 40 out of
-- the mouth of a big plant.
Plants.tossSpeed = 70
Plants.tossUpSpeed = 45

-- Jump height in studs (Roblox default 7.2). Strangled plants can't jump.
Plants.jumpHeight = 7.2
-- Plants move this much faster while in the air (a jump is a burst of
-- speed), and must wait `jumpRefreshSeconds` after landing to jump again.
Plants.airSpeedMultiplier = 1.2
Plants.jumpRefreshSeconds = 1
-- How far below a plant's root (at scale 1) to look for what it stands on.
Plants.floorCheckDepth = 8

-- Blowfish ball: when an attack hits it, it bounces away from the attacker
-- at this speed, and up at `ballBounceLift`.
Plants.ballBounceSpeed = 60
Plants.ballBounceLift = 20

-- Bat flight: rise at `flyLiftSpeed` to `flyHeight` studs above the ground
-- (above a level 6 plant), fly at `flySpeed` studs per second (the same at
-- every level) for the bat's flight time, then glide down at `flyGlideSpeed`, for at most
-- `flyGlideMaxSeconds`.
Plants.flyLiftSpeed = 20
Plants.flyHeight = 18
Plants.flySpeed = 25.2
Plants.flyGlideSpeed = 8
Plants.flyGlideMaxSeconds = 4
-- How hard the plant climbs back toward `flyHeight` (studs per second per
-- stud short), and how close to the ground a glide counts as landed.
Plants.flyHeightGain = 3
Plants.flyLandingStuds = 0.5
-- A flying plant too big for the safe field steers round it (build 27I):
-- `flyFieldGap` studs (plus its own width) outside the field's edge it
-- flies along the edge, easing into that over the last `flyFieldTurn`
-- studs. It turns to face the way it flies at `flyFaceSpeed` degrees a
-- second.
Plants.flyFieldGap = 6
Plants.flyFieldTurn = 20
Plants.flyFaceSpeed = 360
-- A bite or a melee power up in flight is a swoop (builds 46 and 47, Wylie;
-- ranged attacks keep it in the air): the plant dives at
-- `swoopSpeed` at what was clicked, up to `swoopStuds` away, bites it and has
-- landed. It turns to it at `swoopTurnSpeed` degrees a second. It stops with
-- its target up to `swoopFrontShare` of the way into the front of its bite
-- area, and never higher than `swoopHeightShare` of the bite's height under
-- it. The dive is over within `swoopArriveStuds` of that spot, or after
-- `swoopMaxSeconds`. The server waits up to `swoopGraceSeconds` for the plant
-- to show up there before it judges the bite.
Plants.swoopSpeed = 70
Plants.swoopStuds = 45
Plants.swoopTurnSpeed = 1080
Plants.swoopFrontShare = 0.5
Plants.swoopHeightShare = 0.5
Plants.swoopArriveStuds = 1.5
Plants.swoopMaxSeconds = 1.2
Plants.swoopGraceSeconds = 0.5
-- While flying, a ranged shot homes in on the plant nearest the click, within
-- `guideRadius` studs of it, flying `guideSpeedMultiplier` times faster and
-- reaching `guideRangeMultiplier` times further. Clicks count as on a plant
-- within `flyClickSlackStuds` of it.
Plants.guideRadius = 15
Plants.guideSpeedMultiplier = 2
Plants.guideRangeMultiplier = 1.5
Plants.flyClickSlackStuds = 8

-- A plant's body radius in studs at scale 1 (multiplied by the level's scale).
Plants.radiusAtScale1 = 1.5

-- Where each level can be aimed at (build 35, Wylie: the spot was hard to
-- find; it was one ball of `radiusAtScale1` round the root part). Balls over
-- its look's body, neck and main head, the body first: how high over its
-- feet, how far ahead of its middle, and the radius, all at scale 1. Attacks on
-- plants also reach from any of these to any of these (build 35A).
Plants.bodies = table.freeze({
	table.freeze({
		table.freeze({ up = 2.2, ahead = 0, radius = 1.5 }),
		table.freeze({ up = 4.6, ahead = -0.3, radius = 0.9 }),
		table.freeze({ up = 6.7, ahead = 0.6, radius = 1.5 }),
	}),
	table.freeze({
		table.freeze({ up = 2.8, ahead = 0, radius = 1.4 }),
		table.freeze({ up = 5, ahead = -0.3, radius = 0.9 }),
		table.freeze({ up = 6.8, ahead = 0.5, radius = 1.4 }),
	}),
	table.freeze({
		table.freeze({ up = 2.4, ahead = 0, radius = 1.5 }),
		table.freeze({ up = 4.5, ahead = -0.1, radius = 0.9 }),
		table.freeze({ up = 6.4, ahead = 1.4, radius = 1.4 }),
	}),
	table.freeze({
		table.freeze({ up = 2.7, ahead = 0, radius = 1.8 }),
		table.freeze({ up = 4.8, ahead = 0, radius = 1 }),
		table.freeze({ up = 6.6, ahead = 1.7, radius = 1.5 }),
	}),
	-- Bushiraptor is long: hips, chest, the start of its tail and its head.
	table.freeze({
		table.freeze({ up = 4.3, ahead = 0, radius = 1.6 }),
		table.freeze({ up = 4.7, ahead = 2.8, radius = 1.6 }),
		table.freeze({ up = 4.6, ahead = -2.4, radius = 1.2 }),
		table.freeze({ up = 5, ahead = 6, radius = 1.4 }),
	}),
	-- Snaposaurus Rex slopes from its tail down to its head: hips, chest, neck,
	-- the start of its tail and its head.
	table.freeze({
		table.freeze({ up = 4.7, ahead = -0.4, radius = 1.5 }),
		table.freeze({ up = 3.2, ahead = 2.3, radius = 1.6 }),
		table.freeze({ up = 2.2, ahead = 4.2, radius = 0.9 }),
		table.freeze({ up = 6.2, ahead = -2.4, radius = 1 }),
		table.freeze({ up = 1.6, ahead = 6.7, radius = 1.2 }),
	}),
})
-- A power up shot hits a plant within this many studs of its body.
Plants.shotSlack = 1.5

-- Hit checks: extra studs allowed on top of reach for network lag.
Plants.hitTolerance = 4

-- Seconds a plant has to wait after spawning before it can bite.
Plants.spawnBiteDelay = 1

return table.freeze(Plants)
