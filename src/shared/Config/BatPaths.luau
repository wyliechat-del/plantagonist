--[[
	The flying bats' paths (build 27A, Wylie: bats spawn in the tunnels and
	their paths lead back through them; one spawn in each other quarter;
	weave through trees, through the potting shed, between lamp posts).
	Plan picture: art/creatures/bat/bat-flight-paths-v1.png in the project
	files. One bat flies each path, round and round.

	Each path is a closed loop through `points` ({ x, z }, smoothed as a
	Catmull-Rom curve, Rules/BatFlight); the bat spawns at the first point
	and flies towards the second. `territory` is the quarter it is in.
	The Hills paths were checked 6 studs clear of the rises. Build 27G
	(Wylie: a wing went into the cave tunnel's wall, and the forest bat
	flew through a log and the stones by a big tree): every path was
	checked with the whole wingspan (about 8.6 studs) against the tunnel
	walls, logs, rock piles, trunks and lamp posts; the tunnel paths run
	down the middle of each tunnel mouth, and the forest path keeps off
	the rock piles and crosses the bottom right log square on, where no
	branch sticks up, to fly over it.
]]

local BatPaths = {}

-- stylua: ignore start
BatPaths.paths = table.freeze({
	-- Through the ridge tunnel.
	table.freeze({ name = "Ridge", territory = "Hills", points = table.freeze({
		{ 100.4, -100.4 }, { 129.2, -64.5 }, { 165, -32 }, { 222, -30 }, { 250, -22 }, { 226, -8 },
		{ 120, -14 }, { 40, -22 }, { 18, -70 }, { 20, -120 }, { 38, -152 }, { 62, -150 }, { 72.9, -134.7 },
	}) }),
	-- A figure of eight round the cave's pillar.
	table.freeze({ name = "Cave", territory = "Hills", points = table.freeze({
		{ 115, -268 }, { 80, -280.5 }, { 66, -286 }, { 50, -292 }, { 32, -300 }, { 20, -322 },
		{ 8, -292 }, { 14, -258 }, { 32, -272 }, { 52, -287 }, { 66, -286 }, { 80, -280.5 },
		{ 125, -262 }, { 155, -255.5 }, { 168.5, -250.5 }, { 190, -244 }, { 232, -278 },
		{ 270, -282 }, { 302, -266 }, { 312, -240 }, { 296, -207 }, { 245, -203 }, { 205, -222 },
		{ 182, -246 }, { 168.5, -250.5 }, { 155, -255.5 },
	}) }),
	-- A figure of eight through the right tunnel.
	table.freeze({ name = "Right tunnel", territory = "Hills", points = table.freeze({
		{ 284, -120 }, { 294, -155 }, { 312, -178 }, { 338, -205 }, { 336, -262 }, { 318, -252 },
		{ 312, -218 }, { 300, -192 }, { 295, -162 }, { 288, -135 }, { 274, -84 }, { 266, -55 },
		{ 252, -26 }, { 290, -14 }, { 334, -16 }, { 318, -30 }, { 290, -40 }, { 272, -76 },
	}) }),
	-- A slalom between the path lamps, then back over the marsh about 10
	-- studs in from the water's edge (Wylie, build 27D: down the middle of
	-- the river it was too hard to catch), out over the river at the last
	-- moment to go under the moon bridge, and back over the bank (build
	-- 27E). Plan picture: art/creatures/bat/bat-river-path-27E.png.
	table.freeze({ name = "River", territory = "River", points = table.freeze({
		{ -165, -128 }, { -170.6, -155.2 }, { -206.8, -175.5 }, { -204.6, -213.3 },
		{ -232.7, -241.7 }, { -222.2, -279.7 }, { -245.9, -309.4 }, { -225, -334 },
		{ -170, -330 }, { -110, -305 }, { -70, -305 }, { -52, -285 }, { -52, -255 },
		{ -58, -225 }, { -72, -197 }, { -94, -177 }, { -108, -143 }, { -120, -116 },
		{ -138, -93 }, { -160, -100 },
	}) }),
	-- Round the big trees.
	table.freeze({ name = "Forest", territory = "Forest", points = table.freeze({
		{ -90, 130 }, { -140, 92 }, { -163, 70 }, { -188, 64 }, { -206, 80 }, { -214, 106 },
		{ -232, 150 }, { -252, 200 }, { -268, 224 }, { -243, 238 }, { -219, 258 }, { -190, 292 },
		{ -150, 282 }, { -138, 252 }, { -132, 220 }, { -100, 214 }, { -78, 236 }, { -82, 258 },
		{ -72, 265 }, { -50, 265 }, { -60, 215 }, { -95, 175 },
	}) }),
	-- In one door of the potting shed and out of the other, then round the field.
	table.freeze({ name = "Grassland", territory = "Grassland", points = table.freeze({
		{ 160, 276 }, { 212, 276.5 }, { 247, 276.5 }, { 283, 276.5 }, { 318, 290 }, { 334, 240 },
		{ 325, 150 }, { 332, 95 }, { 318, 42 }, { 270, 22 }, { 215, 18 }, { 192, 62 },
		{ 232, 110 }, { 182, 150 }, { 165, 238 }, { 100, 246 }, { 62, 252 }, { 28, 268 },
		{ 55, 305 }, { 115, 304 },
	}) }),
})
-- stylua: ignore end

-- Studs between the points each path is cut into (Rules/BatFlight.sample).
BatPaths.step = 1

return table.freeze(BatPaths)
