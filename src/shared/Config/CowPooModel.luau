--[[
	The cow poo model (imported by Wylie into ServerStorage as `model`).
	Copied from models/creatures/CowPoo.json: each part's colour, the body
	part and its middle (`bodyCentre`, in the model's own space, whose base
	is at y = 0), and the `runOver` event played when a plant runs over it:
	each move's `parts` are scaled about `hinge` and moved by the offset in
	its keys { share, offset { x, y, z }, scale { x, y, z } } over
	`eventSeconds`. Parts `hiddenAtRest` only show during the event.
]]

local CowPooModel = {}

CowPooModel.model = "CowPoo"
CowPooModel.body = "Core"
CowPooModel.bodyCentre = table.freeze({ 0, 0.455, 0 })
-- The model's width in its own space, and the width the game scales it
-- to: 150% of the old 2.2 stud disc (build 25).
CowPooModel.modelWidth = 2.811
CowPooModel.width = 3.3
-- Parts used to find which way Studio's import left the model's x and z:
-- one off to +x and one off to +z (model space).
CowPooModel.xPart = table.freeze({ name = "Blob3", centre = 0.448 })
CowPooModel.zPart = table.freeze({ name = "Blob5", centre = 0.443 })
CowPooModel.colours = table.freeze({
	Coil = table.freeze({ 161, 99, 59 }),
	Core = table.freeze({ 101, 58, 42 }),
	Splat = table.freeze({ 101, 58, 42 }),
	Outline = table.freeze({ 0, 0, 0 }),
	Blob1 = table.freeze({ 101, 58, 42 }),
	BlobRim1 = table.freeze({ 0, 0, 0 }),
	Blob2 = table.freeze({ 101, 58, 42 }),
	BlobRim2 = table.freeze({ 0, 0, 0 }),
	Blob3 = table.freeze({ 161, 99, 59 }),
	BlobRim3 = table.freeze({ 0, 0, 0 }),
	Blob4 = table.freeze({ 101, 58, 42 }),
	BlobRim4 = table.freeze({ 0, 0, 0 }),
	Blob5 = table.freeze({ 101, 58, 42 }),
	BlobRim5 = table.freeze({ 0, 0, 0 }),
	Blob6 = table.freeze({ 161, 99, 59 }),
	BlobRim6 = table.freeze({ 0, 0, 0 }),
	Blob7 = table.freeze({ 101, 58, 42 }),
	BlobRim7 = table.freeze({ 0, 0, 0 }),
	Blob8 = table.freeze({ 101, 58, 42 }),
	BlobRim8 = table.freeze({ 0, 0, 0 }),
})
CowPooModel.eventSeconds = 1.2
-- The squelch (Sounds.ids.squelch, 3 s long) plays this many seconds into
-- the splat, as the coil squashes and the blobs fly out (build 26R, Wylie:
-- in time with the splat). Build 26S: Wylie heard it almost 1 s late, so
-- it starts `squelchStart` seconds into the sound (skipping the quiet
-- start; my guess, I couldn't listen to it) from a Sound made and loaded
-- when the poo is first seen. It is heard up to `squelchHearing` studs.
-- Not if this player first sees the splat later than `lateSoundSeconds`
-- into it.
CowPooModel.squelchAt = 0
-- Build 26T (Wylie): 0.3 s further in (was 0.85).
CowPooModel.squelchStart = 1.15
CowPooModel.squelchHearing = 120
-- Its sound is cleared up this long after it starts, if it hasn't ended.
CowPooModel.squelchCleanupSeconds = 5
CowPooModel.lateSoundSeconds = 0.3
CowPooModel.moves = table.freeze({
	table.freeze({
		parts = table.freeze({ "Coil", "Core", "Splat", "Outline" }),
		hinge = table.freeze({ 0, 0, 0 }),
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 1, 1, 1 } },
			{ 0.12, { 0, 0, 0 }, { 1.3, 0.25, 1.3 } },
			{ 0.6, { 0, 0, 0 }, { 1.3, 0.25, 1.3 } },
			{ 0.9, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 1.0, { 0, 0, 0 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob1", "BlobRim1" }),
		hinge = table.freeze({ 0.022, 0.45, -0.449 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { 0.013, 0.194, -0.254 }, { 1, 1, 1 } },
			{ 0.3, { 0.042, 0.534, -0.848 }, { 1, 1.1, 1 } },
			{ 0.5, { 0.083, -0.371, -1.696 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { 0.083, -0.371, -1.696 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { 0.083, -0.371, -1.696 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob2", "BlobRim2" }),
		hinge = table.freeze({ 0.251, 0.45, -0.374 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { 0.164, 0.194, -0.245 }, { 1, 1, 1 } },
			{ 0.3, { 0.547, 0.533, -0.816 }, { 1, 1.1, 1 } },
			{ 0.5, { 1.095, -0.376, -1.631 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { 1.095, -0.376, -1.631 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { 1.095, -0.376, -1.631 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob3", "BlobRim3" }),
		hinge = table.freeze({ 0.448, 0.45, -0.043 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { 0.307, 0.19, -0.03 }, { 1, 1, 1 } },
			{ 0.3, { 1.025, 0.799, -0.099 }, { 1, 1.1, 1 } },
			{ 0.5, { 2.049, -0.398, -0.198 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { 2.049, -0.398, -0.198 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { 2.049, -0.398, -0.198 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob4", "BlobRim4" }),
		hinge = table.freeze({ 0.303, 0.45, 0.333 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { 0.164, 0.195, 0.181 }, { 1, 1, 1 } },
			{ 0.3, { 0.547, 0.662, 0.602 }, { 1, 1.1, 1 } },
			{ 0.5, { 1.093, -0.366, 1.204 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { 1.093, -0.366, 1.204 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { 1.093, -0.366, 1.204 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob5", "BlobRim5" }),
		hinge = table.freeze({ 0.082, 0.45, 0.443 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { 0.067, 0.191, 0.363 }, { 1, 1, 1 } },
			{ 0.3, { 0.223, 0.655, 1.209 }, { 1, 1.1, 1 } },
			{ 0.5, { 0.446, -0.394, 2.418 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { 0.446, -0.394, 2.418 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { 0.446, -0.394, 2.418 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob6", "BlobRim6" }),
		hinge = table.freeze({ -0.318, 0.45, 0.319 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { -0.176, 0.188, 0.176 }, { 1, 1, 1 } },
			{ 0.3, { -0.587, 0.672, 0.588 }, { 1, 1.1, 1 } },
			{ 0.5, { -1.174, -0.41, 1.176 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { -1.174, -0.41, 1.176 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { -1.174, -0.41, 1.176 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob7", "BlobRim7" }),
		hinge = table.freeze({ -0.449, 0.45, 0.023 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { -0.243, 0.186, 0.012 }, { 1, 1, 1 } },
			{ 0.3, { -0.809, 0.495, 0.041 }, { 1, 1.1, 1 } },
			{ 0.5, { -1.618, -0.425, 0.083 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { -1.618, -0.425, 0.083 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { -1.618, -0.425, 0.083 }, { 0, 0, 0 } },
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob8", "BlobRim8" }),
		hinge = table.freeze({ -0.317, 0.45, -0.319 }),
		hiddenAtRest = true,
		keys = table.freeze({
			{ 0.0, { 0, 0, 0 }, { 0, 0, 0 } },
			{ 0.08, { -0.239, 0.194, -0.241 }, { 1, 1, 1 } },
			{ 0.3, { -0.798, 0.45, -0.804 }, { 1, 1.1, 1 } },
			{ 0.5, { -1.596, -0.374, -1.608 }, { 1.6, 0.3, 1.6 } },
			{ 0.75, { -1.596, -0.374, -1.608 }, { 1.6, 0.3, 1.6 } },
			{ 1.0, { -1.596, -0.374, -1.608 }, { 0, 0, 0 } },
		}),
	}),
})
-- Tag on each poo's root part, so the client plays the event.
CowPooModel.tag = "CowPooModel"

return table.freeze(CowPooModel)
