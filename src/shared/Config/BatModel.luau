--[[
	The flying bat (build 27A, Wylie). The model was imported by Wylie into
	ServerStorage as `model`, from models/creatures/Bat.glb. Model space is
	studs before scaling, +y up, front (the snout) -z, the body's middle
	near the origin. The moves are in Config/BatMoves (generated from
	Bat.json by scripts/models/bat_config.py); the flight paths are in
	Config/BatPaths.

	Wylie's bat: yellow body, olive wings, ears, snout and legs, black eyes
	with glints. Each loop is two round wing strokes (fold under the body,
	lift forward past the head, stretch out wide at 1 o'clock) and a short
	glide with the ears tilted back (one stroke and a 1 s glide until build
	27F). Fright: a screech, three quick strokes up to `fleeHeight`, then a
	2 s glide back down. The sleeping bats are a different model
	(Config/SleepingBatModel).
]]

local BatModel = {}

BatModel.model = "Bat"
BatModel.body = "Body"
-- Preview size (about 8.6 studs across the wings).
BatModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
BatModel.frontPart = table.freeze({ name = "Snout", centre = table.freeze({ 0, -0.02, -1.55 }) })
BatModel.rightPart =
	table.freeze({ name = "WingOutR", centre = table.freeze({ 3.325, 0.065, 0.54 }) })
-- Studio's import turns models round (degrees about up); as for the cow.
BatModel.importTurn = 180
-- Studs above the model's top for the name label.
BatModel.labelGap = 1
-- Tag on each flying bat's root part, so the client animates it.
BatModel.tag = "BatModel"

-- The flight (Wylie: the fastest creature, about a level 2 plant's
-- height): studs a second along its path, and the height of its middle
-- above the ground. Low things on the way (hay, fences, rocks, grass
-- clumps up to `obstacleReach` tall) are flown over with `obstacleGap`
-- to spare; the height eases over `smoothStuds` either side, so it climbs
-- before it gets there. Speed 12 in build 27A; Wylie, build 27D:
-- slightly slower.
BatModel.speed = 10
BatModel.height = 6
BatModel.obstacleReach = 8
BatModel.obstacleGap = 2.5
BatModel.smoothStuds = 8
-- Hollow logs are flown over (build 27G, Wylie): rays look down from
-- `logRayHeight` above the ground under the bat's middle and under each
-- wing, `wingReach` out (its wings are about 8.6 across).
BatModel.logRayHeight = 20
BatModel.wingReach = 4.3
-- Studs between the height samples taken along each path at the start.
BatModel.sampleStuds = 2

-- Fright (Wylie: twice its height if it can, back down over 2 s): up to
-- `fleeHeight` above the ground over the flee's strokes
-- (BatMoves.fleeClimbSeconds), then down over its glide. It keeps flying
-- its path at the same speed. Flying or frightened, its middle stays
-- `ceilingGap` under a roof, a tunnel's rock, the moon bridge or a deck
-- (2.5 from build 27F, for the wings at the top of a stroke; 1.5 before,
-- and then only in a fright).
BatModel.fleeHeight = 12
BatModel.ceilingGap = 2.5

-- Seconds before an eaten bat is back at its spawn point (my pick).
BatModel.respawnSeconds = 10

-- The banking into turns: degrees of roll per degree a stud of turn,
-- up to `bankMax`; the turn is measured over `bankStuds` ahead and behind.
BatModel.bankPerTurn = 6
BatModel.bankMax = 35
BatModel.bankStuds = 4
-- How fast the lean follows the turn (share a second, as heightFollow).
BatModel.bankFollow = 6

-- Through the potting shed (Wylie: line up the doors with the narrow point
-- of the stroke, even if the stroke pauses): within `tuckMargin` studs of
-- either door the wings hold the stroke's pose at `tuckStroke` (share of
-- the stroke, about 3.2 studs across), easing into it over the `tuckEase`
-- studs before that, and out of it the same way after. Between the doors
-- it glides, wings out (build 27G, Wylie; until then they stayed folded
-- the whole way through).
BatModel.tuckStroke = 0.4
BatModel.tuckMargin = 6
BatModel.tuckEase = 4

-- Round a player's tree (build 38): the bat's middle keeps `treeClear` studs
-- from the trunk's, leaving its path and coming back to it over one of
-- `treeBlends` studs (the first that fits). When a tree grows or goes, the bats
-- change over in `treeSeconds`.
BatModel.treeClear = 14
BatModel.treeBlends = table.freeze({ 30, 45, 18 })
-- Studs aside for each stud along, at most: steeper looks like a dart.
BatModel.treeSteepest = 1.4
BatModel.treeSeconds = 4

-- Seconds a fright's pose takes to blend in from the loop and back out.
BatModel.fleeBlendSeconds = 0.2
-- How fast the client's height follows the server's (share a second
-- left to catch up: about 0.1 s to close most of a gap).
BatModel.heightFollow = 12

-- Attributes on the root: `BatPath` (index in Config/BatPaths.paths),
-- `BatStart` (server time it was at `BatFrom` studs along the path),
-- `BatFrom`, and `BatPhase` (its own stroke clock offset). The client
-- sets `Gliding` on it locally while the wings aren't flapping, so the
-- flap sound (Controllers/CreatureSounds) only plays while it flaps.

return table.freeze(BatModel)
