--[[
	The snail model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Snail.glb). Copied from Snail.json: part colours, the
	shell part and its middle (`bodyCentre`, in the model's own space), the
	crawl and the fright. Hinges and offsets are in model space (studs,
	before scaling; +y up, front -z, the shell's middle at z 0).

	Moves are keys { share, offset { x, y, z }, scale { x, y, z }, turn,
	opacity? } (see Rules/Motion.keys). A scale stretches the parts about
	the move's hinge; a turn is about the model's length (+z) round it.
]]

local SnailModel = {}

SnailModel.model = "Snail"
SnailModel.body = "Shell"
SnailModel.bodyCentre = table.freeze({ 0, 1.447, 0 })
-- Length (eyes to tail) in model space, and the length the game scales it
-- to (about the bee's). The ground is at model y 0, `feetBelowCentre`
-- below the shell's middle; the model's top is at `modelTop`.
SnailModel.modelLength = 3.078
SnailModel.length = 3
SnailModel.feetBelowCentre = 1.447
SnailModel.modelTop = 2.457
-- Parts used to find which way Studio's import faced the model: one to
-- the front (-z) and one to the right (+x) of the shell's middle.
SnailModel.frontPart =
	table.freeze({ name = "Pupils", centre = table.freeze({ 0, 2.031, -1.505 }) })
SnailModel.rightPart =
	table.freeze({ name = "Groove", centre = table.freeze({ 0.4, 1.43, -0.054 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
SnailModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
SnailModel.previewOnly = table.freeze({ PreviewGround = true })
local black = table.freeze({ 0, 0, 0 })
local white = table.freeze({ 255, 255, 255 })
local tan = table.freeze({ 169, 138, 100 }) -- a98a64 (Wylie)
SnailModel.colours = table.freeze({
	Shell = table.freeze({ 165, 27, 17 }), -- a51b11 (Wylie)
	Groove = table.freeze({ 239, 119, 0 }), -- ef7700 (Wylie)
	Body = tan,
	BodyRim = black,
	Stalks = tan,
	StalkRim = black,
	Eyes = white,
	EyeRim = black,
	Pupils = black,
	Face = black,
	Outline = black,
	Hole = black,
	HoleEyes = white,
	HolePupils = black,
})
-- Parts hidden until the fright (the hole and the eyes in it).
SnailModel.hiddenAtRest = table.freeze({ Hole = true, HoleEyes = true, HolePupils = true })
-- Studs above the model's top for the name label.
SnailModel.labelGap = 1

local still = { 0, 0, 0 }
local same = { 1, 1, 1 }

-- Crawl, while moving (one loop every `loopSeconds`): the body stretches
-- 30% longer and a little flatter about the shell's middle; the head rides
-- on its front; the stalks shorten to 60% about their base, the eyes riding
-- on their tips (Wylie).
SnailModel.loopSeconds = 1.2
SnailModel.moveSpeed = 0.3
SnailModel.blendSeconds = 0.2
local function there(offset: { number }, scale: { number }): { any }
	return table.freeze({ { 0, still, same }, { 0.5, offset, scale }, { 1, still, same } })
end
SnailModel.crawl = table.freeze({
	table.freeze({
		parts = table.freeze({ "Body", "BodyRim" }),
		hinge = table.freeze({ 0, 0, 0 }),
		keys = there(still, { 1, 0.93, 1.3 }),
	}),
	table.freeze({
		parts = table.freeze({ "Stalks", "StalkRim", "Eyes", "EyeRim", "Pupils", "Face" }),
		hinge = table.freeze({ 0, 0, 0 }),
		keys = there({ 0, -0.076, -0.368 }, same),
	}),
	table.freeze({
		parts = table.freeze({ "Stalks", "StalkRim" }),
		hinge = table.freeze({ 0, 1.389, -1.23 }),
		keys = there(still, { 1, 0.6, 0.6 }),
	}),
	table.freeze({
		parts = table.freeze({ "Eyes", "EyeRim", "Pupils" }),
		hinge = table.freeze({ 0, 0, 0 }),
		keys = there({ 0, -0.257, 0.075 }, same),
	}),
})

-- Fright (Wylie): after the hop the body pulls into the shell, which sits
-- on the ground with the eyes in a black hole, shakes for `shakeSeconds`,
-- then the body comes back out over `outSeconds`. It doesn't move while
-- it hides. Shares are of the whole fright: the hop
-- (Creatures.frightHopSeconds, 0.4 s) + shake + out, 3.4 s.
SnailModel.shakeSeconds = 2.5
SnailModel.outSeconds = 0.5
local inside = table.freeze({ 0, 0.467, 0 })
local hidden = table.freeze({ 0.05, 0.05, 0.05 })
-- The whole snail drops so the shell sits on the ground while it hides.
SnailModel.drop = table.freeze({
	{ 0, still, same },
	{ 0.0588, still, same },
	{ 0.1176, { 0, -0.467, 0 }, same },
	{ 0.8529, { 0, -0.467, 0 }, same },
	{ 0.9412, still, same },
	{ 1, still, same },
})
-- The shell rocks `shake` degrees each way `shakes` times, from its bottom.
SnailModel.shakeHinge = inside
local function shakeKeys(degrees: number, count: number, from: number, to: number): { any }
	local keys = { { 0, still, same, 0 }, { from, still, same, 0 } }
	for i = 1, count do
		local sign = if i % 2 == 0 then 1 else -1
		table.insert(keys, { from + (to - from) * i / (count + 1), still, same, degrees * sign })
	end
	table.insert(keys, { to, still, same, 0 })
	table.insert(keys, { 1, still, same, 0 })
	return table.freeze(keys)
end
SnailModel.shake = shakeKeys(5, 25, 0.1176, 0.8529)
-- Body and head shrink into the shell and come back out.
SnailModel.pullParts = table.freeze({
	Body = true,
	BodyRim = true,
	Stalks = true,
	StalkRim = true,
	Eyes = true,
	EyeRim = true,
	Pupils = true,
	Face = true,
})
SnailModel.pullHinge = inside
SnailModel.pull = table.freeze({
	{ 0, still, same, 0, 1 },
	{ 0.0824, still, hidden, 0, 0 },
	{ 0.8529, still, hidden, 0, 0 },
	{ 1, still, same, 0, 1 },
})
-- The hole and its eyes show while it hides.
SnailModel.hole = table.freeze({
	{ 0, still, same, 0, 0 },
	{ 0.0588, still, same, 0, 0 },
	{ 0.0824, still, same, 0, 1 },
	{ 0.8529, still, same, 0, 1 },
	{ 0.8971, still, same, 0, 0 },
	{ 1, still, same, 0, 0 },
})
-- Tag on each snail's root part, so the client animates it.
SnailModel.tag = "SnailModel"

return table.freeze(SnailModel)
