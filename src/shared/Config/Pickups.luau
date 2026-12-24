--[[
	Things on the ground that a plant eats by touching: nuts, fruit and cow poo.
]]

local Pickups = {}

-- Seconds before an uneaten pickup disappears.
Pickups.nutLifetime = 30
Pickups.fruitLifetime = 45
Pickups.pooLifetime = 90

-- Seconds after landing before a pickup can be eaten, so a bitten plant
-- doesn't swallow its own nuts and fruit straight back.
Pickups.readyDelay = 1

-- Pickups land within this many studs of where they drop.
Pickups.scatterRadius = 6
-- They land inside the arena, where plants can get to them (build 35, Wylie:
-- some fell over the edge fence): a spot with no wall or pen fence in the
-- way and no more than `scatterRise` studs over the ground it came from. The
-- best of `scatterTries` random spots, or right where it dropped.
Pickups.scatterTries = 12
Pickups.scatterRise = 3

-- Rings for eating a fruit (on top of the power up it carries).
Pickups.ringsPerFruit = 1

-- How close (in studs, on top of the plant's size) counts as touching.
Pickups.touchDistance = 3

-- Fruit sitting up on a deck (the forest trees' fruit) is only touched by a
-- plant whose middle is within `raisedTouchShare` of its height from the
-- fruit, so a plant under the deck can't eat it through the planks.
Pickups.raisedTouchShare = 0.75

-- Cow poo only counts when a plant treads in it (build 36B, Wylie): its feet
-- must be no more than this many studs over the poo's middle, so flying,
-- jumping or being tossed over one does nothing. It leaves room for a slope.
Pickups.pooFeetHeight = 1.5

-- Size across of a fruit.
Pickups.fruitSize = 1.6

-- Seconds between touch checks on the server.
Pickups.checkEverySeconds = 0.2

return table.freeze(Pickups)
