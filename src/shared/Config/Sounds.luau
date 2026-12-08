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
	-- The fleeing snake (Config/SnakeModel): our own hiss and rattle
	-- (models/creatures/sounds/snake-hiss.wav and snake-rattle.wav). Empty
	-- until Wylie uploads them; put each upload's rbxassetid://... here.
	snakeHiss = "",
	snakeRattle = "",
	-- The farm gate's chain when a plant bumps the gate (Map.Grassland
	-- .gate). Our own rattle is models/map/sounds/gate-chain.wav; until
	-- Wylie uploads it, Studio's snap played higher (see `pitchBy`).
	gateChain = "rbxasset://sounds/snap.mp3",
})

-- Sounds played lower (under 1) or higher than usual, by name.
Sounds.pitchBy = table.freeze({
	squelch = 0.6,
	gateChain = 1.6,
})

Sounds.volume = 0.6

-- Small changes in pitch so repeated sounds don't get boring.
Sounds.pitchMin = 0.9
Sounds.pitchMax = 1.15

return table.freeze(Sounds)
