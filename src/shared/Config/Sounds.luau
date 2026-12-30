--[[
	Placeholder sounds. These use sounds that ship with Roblox Studio
	(rbxasset://), so they work without uploading anything. Replace them with
	uploaded sound ids (rbxassetid://123...) for real chomps, burps and farts.
]]

local Sounds = {}

Sounds.ids = table.freeze({
	chomp = "rbxasset://sounds/swordslash.wav",
	burp = "rbxasset://sounds/uuhhh.mp3",
	fart = "rbxasset://sounds/uuhhh.mp3",
	rain = "rbxasset://sounds/impact_water.mp3",
	thunder = "rbxasset://sounds/snap.mp3",
	levelUp = "rbxasset://sounds/electronicpingshort.wav",
	levelDown = "rbxasset://sounds/snap.mp3",
	powerUp = "rbxasset://sounds/electronicpingshort.wav",
	-- The five below stand in for messages (Wylie, build 58): hitting a
	-- Blowfish ball; a shield stopping an attack; too heavy to lift, or held
	-- by a Strangle; hit by Venom; and pressing an attack while Venom blocks it.
	boing = "rbxassetid://119490144266950",
	shield = "rbxassetid://9119072660",
	ugh = "rbxassetid://73932088274400",
	venomSplash = "rbxassetid://9125703168",
	fail = "rbxassetid://128827503277042",
	-- A boosted Slash is ready again: the start of the mantis's angels.
	attackBack = "rbxassetid://121538758381608",
	choir = "rbxasset://sounds/electronicpingshort.wav",
	button = "rbxasset://sounds/button.wav",
	-- A bite that lands, and one that misses (build 29, Wylie's picks).
	-- Both play as the biter's jaws shut.
	munch = "rbxassetid://5630037419",
	miss = "rbxassetid://147722227",
	-- Hitting the ground after a flight or being tossed (build 29).
	land = "rbxassetid://94310729742353",
	-- A fruit landing on the ground or a deck: the same sound, lower
	-- (Wylie, build 50).
	fruitLand = "rbxassetid://94310729742353",
	-- The Seedling smacking its lips when it's bored (build 29).
	lipSmack = "rbxassetid://9116313418",
	-- Saplodocus yawning when it's bored (build 32, Wylie's pick), and each
	-- of Shrubosaurus's small mouths (Wylie, build 33A).
	yawn = "rbxassetid://128496412651560",
	-- Bushiraptor's main head growling at its small mouths (Wylie,
	-- build 34). Part of it plays: Config/Bushiraptor.bored.
	growl = "rbxassetid://1330032861",
	-- Each bite of its small mouths in the idle (Wylie, build 35).
	mouthSnap = "rbxassetid://9119055413",
	-- Snaposaurus Rex asleep (Wylie, build 36A), looped until it wakes.
	snore = "rbxassetid://135148954440171",
	roar = "rbxasset://sounds/uuhhh.mp3",
	toss = "rbxasset://sounds/uuhhh.mp3",
	gateBang = "rbxasset://sounds/collide.wav",
	-- Running over cow poo (build 26C, Wylie's pick).
	squelch = "rbxassetid://127991013927235",
	-- Creature sounds (build 26, Wylie's picks): see `creatureLoops` and
	-- `creatureFright` below for which creature plays which.
	fly = "rbxassetid://71055034879291",
	crawler = "rbxassetid://80916808311435",
	buzz = "rbxassetid://9114876115",
	bee = "rbxassetid://93161411388250",
	toad = "rbxassetid://559490021",
	snakeHiss = "rbxassetid://128142333374736",
	-- Looped while the snake is coiled (Controllers/Snakes).
	snakeRattle = "rbxassetid://9119303864",
	snail = "rbxassetid://137866583821455",
	snailHide = "rbxassetid://8493073620",
	mantis = "rbxassetid://121538758381608",
	-- Each mandible snap of a frightened bull ant (build 26J, Wylie;
	-- Controllers/BullAnts plays it).
	bullAntSnap = "rbxassetid://131727399246401",
	swimmer = "rbxassetid://9125702803",
	-- A river blowfish puffing up (Wylie, build 27I).
	blowfishPuff = "rbxassetid://115933973933783",
	chameleonTongue = "rbxassetid://9120086635",
	skunkSpray = "rbxassetid://127854821731187",
	-- The skunk's fart as it sprays (Wylie, build 26P; Controllers/Skunks).
	skunkFart = "rbxassetid://9119512290",
	-- The bombardier beetle's squirt (Wylie, build 26P; Controllers/BombardierBeetles).
	flameThrower = "rbxassetid://7578785751",
	bat = "rbxassetid://9125386730",
	batSqueal = "rbxassetid://133423182233493",
	stickInsectFlee = "rbxassetid://9113619309",
	-- Places (build 26; Config/Sounds `places`).
	fountain = "rbxassetid://167674390",
	river = "rbxassetid://95093076508975",
	woodenBridge = "rbxassetid://9120805879",
	-- Nuts or fruit coming out of a plant (build 26).
	plantDrop = "rbxassetid://106879573498735",
	-- Cows near your plant (build 26C).
	cow = "rbxassetid://138037895676585",
	-- A plant walking (build 26C): looped while it moves.
	step = "rbxassetid://127420585104486",
	-- Walking on grass, and in the marsh, the farm gate's mud, the potting
	-- shed, the cow pens and on lily pads (build 27H, Wylie's picks).
	stepGrass = "rbxassetid://138157417086550",
	stepMarsh = "rbxassetid://102901329227844",
	-- Once as a plant steps into the river (build 27H); no steps in it.
	riverEnter = "rbxassetid://126105529228330",
	-- The pottery smash as the pot breaks in the starting animation.
	start = "rbxassetid://9114498456",
	-- The Seedling's roar in its full starting animation (build 28A,
	-- Wylie's pick). `roar` above is the one bigger plants bite with.
	seedlingRoar = "rbxassetid://820661880",
	-- The plant laugh, for the laugh animation to come (build 26C). Nothing
	-- plays it yet.
	laugh = "rbxassetid://89425134113608",
	-- The Deciduodocus (level 7, Wylie, 2026-12-26; when each plays is in
	-- Config/Deciduodocus.sounds): the three sounds of its change, then at its
	-- end the mantis's angels, the twinkle of the white leaves and the
	-- thunder as the dark cloud goes.
	treeGrow1 = "rbxassetid://9126263691",
	treeGrow2 = "rbxassetid://9120838740",
	treeGrow3 = "rbxassetid://9120823426",
	treeAngel = "rbxassetid://121538758381608",
	treeTwinkle = "rbxassetid://1844100675",
	treeThunder = "rbxassetid://133858804746399",
	-- The farm gate's chain when a plant bumps the gate (Map.Grassland
	-- .gate): the Creator Store's "chains_rattle" by lucasc0 (4 s; only
	-- the first `chainSoundSeconds` play), Wylie's pick in build 25R. Our
	-- own models/map/sounds/gate-chain.wav was rbxassetid://73938788608501.
	gateChain = "rbxassetid://119946234357295",
	-- A cow pushing a pen gate open, and the gate shutting behind it
	-- (build 26Q, Wylie): parts of the Creator Store's "Wood Drop 13
	-- (SFX)" (see Map.Grassland.penFence gateOpenSound / gateShutSound).
	penGate = "rbxassetid://9120850335",
})

-- Sounds played lower (under 1) or higher than usual, by name.
Sounds.pitchBy = table.freeze({})

-- Volume share by sound name (1 is `volume`), wherever it plays
-- (build 26C, Wylie).
Sounds.volumeBy = table.freeze({
	-- Steps (Wylie, build 50): the path as in build 48, and grass and marsh at
	-- 70% of build 48's 0.2625 and 0.375.
	step = 0.65,
	stepGrass = 0.18375,
	stepMarsh = 0.2625,
	-- 40% of `land` (Wylie, build 50).
	fruitLand = 0.4,
	-- 75% (Wylie, build 27H).
	miss = 0.75,
	-- Three times as loud (build 29B, Wylie: too soft).
	lipSmack = 3,
	-- 0.8 until build 26R, then 75% of that (Wylie).
	squelch = 0.6,
	-- The moo, 75% (Wylie, build 26R).
	cow = 0.75,
	river = 0.5,
	gateChain = 1.3,
	buzz = 1.2,
	snailHide = 0.5,
	mantis = 0.5,
	attackBack = 0.5,
	-- The bing of a new power up, to be heard over the munch (my pick).
	powerUp = 1.5,
	-- Wylie: "not this loud" (build 26P; 0.4 is my guess).
	flameThrower = 0.4,
})

Sounds.volume = 0.6

-- Sounds that play only their first `seconds`, then fade out over `fade`.
Sounds.clip = table.freeze({
	-- Wylie: 0.75 seconds, then fade out.
	attackBack = table.freeze({ seconds = 0.75, fade = 0.5 }),
})

-- How far away a sound from the server (Effects.sound) is heard, by name;
-- the rest are heard up to 120 studs.
Sounds.hearingBy = table.freeze({
	plantDrop = 40,
	fruitLand = 40,
	-- A cow's moo as it stops (build 26R; distance my pick).
	cow = 40,
})

-- Creature sounds (build 26, played by Controllers/CreatureSounds on each
-- player's own game). Distances are from the player's plant (the sound
-- listener): full volume within `creatureFull` studs (melee reach is 9),
-- fading to silent at `creatureSilent`. A creature's loop runs while it is
-- within `creatureStartWithin` and stops past `creatureStopBeyond`.
Sounds.creatureFull = 10
Sounds.creatureSilent = 22
Sounds.creatureStartWithin = 26
Sounds.creatureStopBeyond = 30
Sounds.creatureCheckSeconds = 0.25

-- The sound each creature loops while moving (sleeping bats don't; flying
-- bats only while they flap, build 27A).
Sounds.creatureLoops = table.freeze({
	fly = "fly",
	spider = "crawler",
	bullAnt = "crawler",
	bombardierBeetle = "crawler",
	centipede = "crawler",
	wasp = "buzz",
	bee = "bee",
	toad = "toad",
	snake = "snakeHiss",
	snail = "snail",
	eel = "swimmer",
	blowfish = "swimmer",
	bat = "bat",
})

-- Played once when a creature gets a fright. `replaces` stops its loop
-- until the fright ends. The snake's rattle is played by Controllers/Snakes
-- while it is coiled, so it only silences the hiss here.
Sounds.creatureFright = table.freeze({
	-- `stopAtEnd`: the fright sound stops when the fright does (build 26C:
	-- the snail's hide sound ran on after it came out).
	snail = table.freeze({ sound = "snailHide", replaces = true, stopAtEnd = true }),
	bat = table.freeze({ sound = "batSqueal", replaces = true }),
	snake = table.freeze({ replaces = true }),
	-- The mantis walks in silence and plays its angelic sound only while
	-- it prays (Wylie, build 26E).
	mantis = table.freeze({ sound = "mantis", stopAtEnd = true }),
	-- The bull ant stands still to snap at the plant, so its crawler loop
	-- stops; Controllers/BullAnts plays a snap sound on each snap (build 26J).
	bullAnt = table.freeze({ replaces = true }),
	-- The skunk's spray sound plays from Controllers/Skunks when the spray
	-- starts, part way into the flee (build 26O).
	chameleon = table.freeze({ sound = "chameleonTongue" }),
	-- It puffs up as the fright starts.
	blowfish = table.freeze({ sound = "blowfishPuff" }),
	stickInsect = table.freeze({ sound = "stickInsectFlee" }),
	-- The beetle stops walking to squirt and fly, so its crawler loop
	-- stops; Controllers/BombardierBeetles plays the squirt (build 26P).
	bombardierBeetle = table.freeze({ replaces = true }),
})

-- Cows (parts named `cowPartName` in the Creatures folder) looped `cow`
-- like a creature (build 26C). Since build 26R (Wylie) a cow moos once as
-- each stop starts instead (Controllers/Cows).
Sounds.cowPartName = "Cow"

-- Plants walking (build 26C, Controllers/PlantSounds): any plant within
-- `creatureStartWithin` of yours that moved faster than `stepMinSpeed`
-- studs a second since the last check loops a step sound, at the creature
-- distances. Which one depends on the ground (build 27H, MapRules
-- .stepGround), found with a ray `stepRayDepth` studs down.
Sounds.stepMinSpeed = 2
-- Roblox adds its own sounds to every player's character. These two, by
-- name, are muted so only ours play (build 27I: its footsteps played
-- under our steps, and in the river).
Sounds.mutedRoblox = table.freeze({ "Running", "Swimming" })
Sounds.stepRayDepth = 100
-- Step sounds played once for each foot that lands (build 35, Wylie: the
-- loop was too fast and out of time with the feet), for plants with a
-- walking model; on every ground since build 47. Each recording is a loop of
-- many steps, so only one step of it plays, for `seconds`, the last `fade` of
-- it fading out. Where the steps are is found by listening to it
-- (Config/Footsteps.find); if that finds none, the slice starts `from` seconds
-- in.
Sounds.footfalls = table.freeze({
	step = table.freeze({ from = 0, seconds = 0.25, fade = 0.08 }),
	stepGrass = table.freeze({ from = 0, seconds = 0.3, fade = 0.12 }),
	stepMarsh = table.freeze({ from = 0, seconds = 0.35, fade = 0.12 }),
})
-- A plant going in and out along the river's edge splashes (`riverEnter`)
-- at most once in this many seconds.
Sounds.riverEnterCooldown = 1
-- The splash starts this many seconds before the plant reaches the water,
-- going by its speed, and is checked every frame (build 27K, Wylie: 0.5 s
-- sooner; the check used to run every 0.25 s, so this is the rest).
Sounds.riverEnterLead = 0.4

-- Plants off the ground (build 29, Rules/AirSounds). Steps go quiet after
-- `quietAfter` seconds with no ground within `gap` studs under the feet. A
-- plant that flies (the bat power up) loops the bat's flaps until it sinks
-- faster than `glideSink` studs a second for `flapHold` seconds. Landing
-- from a flight or a toss plays `land`, if it was off the ground for
-- `landAfter` and took off less than `landWithin` seconds ago.
Sounds.air = table.freeze({
	quietAfter = 0.08,
	gap = 0.8,
	glideSink = 4,
	flapHold = 0.3,
	landAfter = 0.2,
	landWithin = 25,
})

-- Looped place sounds built with the map (MapBuilder): full volume within
-- `full` studs, silent at `silent`. The river has one every `spacing`
-- studs along its middle (it is 40 wide, so `full` reaches its edges);
-- each wooden (rope) bridge one every `spacing` along its deck. The stone
-- moon bridge has none.
Sounds.places = table.freeze({
	fountain = table.freeze({ sound = "fountain", full = 8, silent = 30 }),
	river = table.freeze({ sound = "river", full = 22, silent = 45, spacing = 25 }),
	bridge = table.freeze({ sound = "woodenBridge", full = 6, silent = 20, spacing = 20 }),
})

-- Sounds that start part way in, by name: this many seconds are skipped, but
-- never more than `skipShare` of the sound. The bite sounds play at the click
-- and skip 0.3 s, so they are heard about 0.5 s sooner than in build 29,
-- which waited for the jaws to shut (build 29A, Wylie). The skip is a guess:
-- lower it if the start of a sound is cut off.
Sounds.skip = table.freeze({ munch = 0.3, miss = 0.3 })
Sounds.skipShare = 0.4

-- Small changes in pitch so repeated sounds don't get boring.
Sounds.pitchMin = 0.9
Sounds.pitchMax = 1.15

return table.freeze(Sounds)
