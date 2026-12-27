--[[
	Power up families and the creatures that carry them.

	Each creature has:
	- `name`: shown to players.
	- `family`: which family it belongs to (key of `families`).
	- `kind`: "melee" or "range" (attack slot, hits a target), "special"
	  (attack slot, acts on yourself), "defence" (defence slot, automatic) or
	  "boost" (no slot of its own: it boosts the next attack of its family
	  that is loaded, and is lost if there is none).
	- `territory`: "Grassland", "Hills", "River" or "Forest".
	- `size`: "Small", "Medium" or "Large" (rings are in `Config/Rings.luau`).
	- `showAt`: the attachment on the plant where the loaded power up shows
	  (Head, Jaw, Back, Tail, Hands or Feet).
	- `effect` (optional): replaces the family effect for this creature. For a
	  boost, it is what the boost adds to the attack.
	- `moveName` (special moves): shown on the slot button instead of a family.

	Durations that say "PerLevel" are multiplied by the user's level; the
	others are the same at every level.
	Colours are { red, green, blue } from 0 to 255.
]]

local PowerUps = {}

PowerUps.families = table.freeze({
	Venom = table.freeze({
		name = "Venom",
		colour = table.freeze({ 150, 70, 200 }),
		-- Target can't use power ups for this long (the same at every
		-- level; 4 s since build 39).
		effect = table.freeze({ lockoutSeconds = 4 }),
	}),
	-- The key stays "BiteAndSlash" so saved codex progress keeps working;
	-- players see "Slash" (Bite is the normal attack).
	BiteAndSlash = table.freeze({
		name = "Slash",
		colour = table.freeze({ 210, 50, 50 }),
		-- Multiplies the plant's normal bite, melee and ranged alike (build
		-- 39). Damage still stops at a level drop.
		effect = table.freeze({ damageMultiplier = 2 }),
	}),
	Strangle = table.freeze({
		name = "Strangle",
		colour = table.freeze({ 240, 140, 30 }),
		-- Target can't move for this long (the same at every
		-- level; 4 s since build 39).
		effect = table.freeze({ holdSeconds = 4 }),
	}),
	SpecialMove = table.freeze({
		name = "Special move",
		colour = table.freeze({ 240, 210, 40 }),
		effect = table.freeze({}),
	}),
})

-- Rings a Venom or Strangle attack takes from a plant, by kind, at any level
-- (build 22). Slash takes its `damageMultiplier` times the normal bite
-- instead, which is in Config/Combat.
PowerUps.damageByKind = table.freeze({ melee = 2, range = 1 })

-- A defence that blocks an attack puts a shield ball round the plant for this
-- long. It stops every attack of its family: no damage, no effect (build 39).
PowerUps.shieldSeconds = 2

PowerUps.creatures = table.freeze({
	-- Venom
	spider = table.freeze({
		name = "Spider",
		showAt = "Jaw",
		family = "Venom",
		kind = "melee",
		territory = "Grassland",
		size = "Small",
	}),
	wasp = table.freeze({
		name = "Wasp",
		showAt = "Tail",
		family = "Venom",
		kind = "range",
		territory = "Forest",
		size = "Small",
	}),
	toad = table.freeze({
		name = "Toad",
		showAt = "Back",
		family = "Venom",
		kind = "defence",
		territory = "River",
		size = "Medium",
	}),
	-- Bee (boost): the next Venom attack's venom lasts twice as long and
	-- its sting sticks in the target for all of it.
	bee = table.freeze({
		name = "Bee",
		showAt = "Head",
		family = "Venom",
		kind = "boost",
		territory = "Hills",
		size = "Medium",
		effect = table.freeze({ lockoutMultiplier = 2, sticky = true, stingSeconds = 8 }),
	}),

	-- Slash
	bullAnt = table.freeze({
		name = "Bull ant",
		showAt = "Jaw",
		family = "BiteAndSlash",
		kind = "melee",
		territory = "Hills",
		size = "Small",
	}),
	snake = table.freeze({
		name = "Snake",
		showAt = "Head",
		family = "BiteAndSlash",
		kind = "range",
		territory = "River",
		size = "Medium",
	}),
	snail = table.freeze({
		name = "Snail",
		showAt = "Back",
		family = "BiteAndSlash",
		kind = "defence",
		territory = "Forest",
		size = "Medium",
	}),
	-- Praying mantis (boost): the next Slash attack isn't used up,
	-- and can be used again after `reuseSeconds`.
	mantis = table.freeze({
		name = "Praying mantis",
		showAt = "Hands",
		family = "BiteAndSlash",
		kind = "boost",
		territory = "Grassland",
		size = "Medium",
		effect = table.freeze({ keepPowerUp = true, reuseSeconds = 0.8 }),
	}),

	-- Strangle
	eel = table.freeze({
		name = "Eel",
		showAt = "Back",
		family = "Strangle",
		kind = "melee",
		territory = "River",
		size = "Large",
	}),
	chameleon = table.freeze({
		name = "Chameleon",
		showAt = "Jaw",
		family = "Strangle",
		kind = "range",
		territory = "Hills",
		size = "Medium",
	}),
	skunk = table.freeze({
		name = "Skunk",
		showAt = "Back",
		family = "Strangle",
		kind = "defence",
		territory = "Grassland",
		size = "Large",
	}),
	-- Bombardier beetle (boost): the next Strangle attack also knocks out all
	-- of the target's power ups except the newest, which drop as fruit.
	bombardierBeetle = table.freeze({
		name = "Bombardier beetle",
		showAt = "Head",
		family = "Strangle",
		kind = "boost",
		territory = "Forest",
		size = "Medium",
		effect = table.freeze({ keepOnlyNewestPowerUp = true }),
	}),

	-- Special moves
	bat = table.freeze({
		moveName = "Fly",
		name = "Bat",
		showAt = "Back",
		family = "SpecialMove",
		kind = "special",
		territory = "Hills",
		size = "Large",
		effect = table.freeze({ flySeconds = 8 }),
	}),
	-- Blowfish: puff into a ball that no attack can hurt for `ballSeconds`;
	-- an attack that hits the ball bounces it away from the attacker.
	blowfish = table.freeze({
		moveName = "Puff",
		name = "Blowfish",
		showAt = "Head",
		family = "SpecialMove",
		kind = "special",
		territory = "River",
		size = "Large",
		effect = table.freeze({ ballSeconds = 8 }),
	}),
	centipede = table.freeze({
		moveName = "Dash",
		name = "Centipede",
		showAt = "Feet",
		family = "SpecialMove",
		kind = "special",
		territory = "Forest",
		size = "Small",
		-- The same at every level.
		effect = table.freeze({ speedBurst = 6, speedBurstSeconds = 4 }),
	}),
	stickInsect = table.freeze({
		moveName = "Hide",
		name = "Stick insect",
		showAt = "Back",
		family = "SpecialMove",
		kind = "special",
		territory = "Grassland",
		size = "Small",
		-- The same at every level. No attack can hit it, not even a shot
		-- that is already flying. It ends early if the plant attacks.
		effect = table.freeze({ invisibleSeconds = 8 }),
	}),
})

return table.freeze(PowerUps)
