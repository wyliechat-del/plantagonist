-- Client entry point. Keep this thin: start the HUD, controls, effects and
-- map features.

local Controllers = script:WaitForChild("Controllers")

for _, name in
	{
		"Hud",
		"Controls",
		"Seedlings",
		"Effects",
		"Evolutions",
		"Trees",
		"World",
		"Fruit",
		"Cloud",
		"Flies",
		"Nuts",
		"ForestGate",
		"CaveEyes",
		"FarmGate",
		"CreatureSounds",
		"PlantSounds",
		"Strands",
		"AttackLooks",
		"Spiders",
		"Bees",
		"Snails",
		"Wasps",
		"Snakes",
		"Toads",
		"Mantises",
		"StickInsects",
		"Chameleons",
		"BullAnts",
		"Skunks",
		"Cows",
		"PenGates",
		"BombardierBeetles",
		"Centipedes",
		"Eels",
		"Blowfish",
		"CowPoo",
		"RiverFish",
		"VinePull",
		"DeckHop",
		"Bats",
		"SleepingBats",
	}
do
	local controller = require(Controllers:WaitForChild(name)) :: any
	local ok, err = pcall(controller.start)
	if not ok then
		warn(`[Plantagonist] {name} failed to start: {err}`)
	end
end

print("[Plantagonist] client started")
