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
	choir = "rbxasset://sounds/electronicpingshort.wav",
	button = "rbxasset://sounds/button.wav",
	miss = "rbxasset://sounds/swordlunge.wav",
	roar = "rbxasset://sounds/uuhhh.mp3",
	toss = "rbxasset://sounds/uuhhh.mp3",
	gateBang = "rbxasset://sounds/collide.wav",
	-- Running over cow poo. Studio has no squelch, so a low water splash
	-- (see `pitchBy`) until a real one is uploaded.
	squelch = "rbxasset://sounds/impact_water.mp3",
	-- Creature sounds (build 26, Wylie's picks): see `creatureLoops` and
	-- `creatureFright` below for which creature plays which.
	fly = "rbxassetid://71055034879291",
	crawler = "rbxassetid://80916808311435",
	buzz = "rbxassetid://9114876115",
	toad = "rbxassetid://559490021",
	snakeHiss = "rbxassetid://128142333374736",
	-- Looped while the snake is coiled (Controllers/Snakes).
	snakeRattle = "rbxassetid://9119303864",
	snail = "rbxassetid://137866583821455",
	snailHide = "rbxassetid://8493073620",
	mantis = "rbxassetid://121538758381608",
	swimmer = "rbxassetid://9125702803",
	chameleonTongue = "rbxassetid://9120086635",
	skunkSpray = "rbxassetid://127854821731187",
	bat = "rbxassetid://9125386730",
	batSqueal = "rbxassetid://185857550",
	stickInsectFlee = "rbxassetid://9113619309",
	-- Places (build 26; Config/Sounds `places`).
	fountain = "rbxassetid://167674390",
	river = "rbxassetid://95093076508975",
	woodenBridge = "rbxassetid://9120805879",
	-- Nuts or fruit coming out of a plant (build 26).
	plantDrop = "rbxassetid://106879573498735",
	-- The farm gate's chain when a plant bumps the gate (Map.Grassland
	-- .gate): the Creator Store's "chains_rattle" by lucasc0 (4 s; only
	-- the first `chainSoundSeconds` play), Wylie's pick in build 25R. Our
	-- own models/map/sounds/gate-chain.wav was rbxassetid://73938788608501.
	gateChain = "rbxassetid://119946234357295",
})

-- Sounds played lower (under 1) or higher than usual, by name.
Sounds.pitchBy = table.freeze({
	squelch = 0.6,
})

Sounds.volume = 0.6

-- How far away a sound from the server (Effects.sound) is heard, by name;
-- the rest are heard up to 120 studs.
Sounds.hearingBy = table.freeze({
	plantDrop = 40,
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

-- The sound each creature loops while moving (sleeping bats don't).
Sounds.creatureLoops = table.freeze({
	fly = "fly",
	spider = "crawler",
	bullAnt = "crawler",
	bombardierBeetle = "crawler",
	centipede = "crawler",
	wasp = "buzz",
	bee = "buzz",
	toad = "toad",
	snake = "snakeHiss",
	snail = "snail",
	mantis = "mantis",
	eel = "swimmer",
	blowfish = "swimmer",
	bat = "bat",
})

-- Played once when a creature gets a fright. `replaces` stops its loop
-- until the fright ends. The snake's rattle is played by Controllers/Snakes
-- while it is coiled, so it only silences the hiss here.
Sounds.creatureFright = table.freeze({
	snail = table.freeze({ sound = "snailHide", replaces = true }),
	bat = table.freeze({ sound = "batSqueal", replaces = true }),
	snake = table.freeze({ replaces = true }),
	chameleon = table.freeze({ sound = "chameleonTongue" }),
	skunk = table.freeze({ sound = "skunkSpray" }),
	stickInsect = table.freeze({ sound = "stickInsectFlee" }),
})

-- Volume share for quieter creatures (Wylie: the mantis not too loud).
Sounds.creatureVolume = table.freeze({
	mantis = 0.5,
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

-- Small changes in pitch so repeated sounds don't get boring.
Sounds.pitchMin = 0.9
Sounds.pitchMax = 1.15

return table.freeze(Sounds)
