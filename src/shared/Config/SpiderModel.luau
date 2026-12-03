--[[
	The spider model (imported by Wylie into ServerStorage as `model`).
	Copied from art/creatures/spider/Spider.json: each part's colour, the
	body part and its middle (`bodyCentre`, in the model's own space), and
	the walk cycle. `bob` lifts the whole spider; each of `legs` lifts by
	`offset` and turns `turn` degrees about up round its `hinge`, as keys
	{ share, offset { x, y, z }, scale { x, y, z }, turn } over `loopSeconds`.
]]

local SpiderModel = {}

SpiderModel.model = "Spider"
SpiderModel.body = "Body"
SpiderModel.bodyCentre = table.freeze({ 0, 1.235, 0.228 })
-- The model's full height in its own space, the height the game scales it
-- to (Wylie, build 24A: bigger than the 1.5 stud creature block, as the
-- new design is a lot of legs), and how far the feet are below the
-- body's middle (model space).
SpiderModel.modelHeight = 2.158
SpiderModel.height = 2.5
SpiderModel.feetBelowCentre = 1.193
-- Parts used to find which way Studio's import faced the model: one on the
-- right (+x) and one at the front (-z).
SpiderModel.rightPart =
	table.freeze({ name = "LegR1", centre = table.freeze({ 0.992, 1.014, -1.377 }) })
SpiderModel.frontPart = table.freeze({ name = "Eyes", centre = table.freeze({ 0, 1.288, -1.499 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
SpiderModel.importTurn = 180
SpiderModel.colours = table.freeze({
	Body = table.freeze({ 188, 57, 127 }),
	Eyes = table.freeze({ 255, 255, 255 }),
	Outline = table.freeze({ 0, 0, 0 }),
	LegR1 = table.freeze({ 0, 0, 0 }),
	LegR2 = table.freeze({ 0, 0, 0 }),
	LegR3 = table.freeze({ 0, 0, 0 }),
	LegR4 = table.freeze({ 0, 0, 0 }),
	LegL1 = table.freeze({ 0, 0, 0 }),
	LegL2 = table.freeze({ 0, 0, 0 }),
	LegL3 = table.freeze({ 0, 0, 0 }),
	LegL4 = table.freeze({ 0, 0, 0 }),
})
-- Studs above the model's top for the name label.
SpiderModel.labelGap = 1

-- Walk cycle: 4 steps, two leg sets taking turns.
SpiderModel.loopSeconds = 0.8
local up = { 0, 0, 0 }
local lift = { 0, 0.22, 0 }
local same = { 1, 1, 1 }
-- A leg's keys: it swings from `swing` to -`swing` degrees and back, and
-- lifts at `liftAt` (0.25 or 0.75). R1, R3, L2, L4 lift first.
local function step(swing: number, liftAt: number): { any }
	return table.freeze({
		{ 0, up, same, swing },
		{ 0.25, if liftAt == 0.25 then lift else up, same, 0 },
		{ 0.5, up, same, -swing },
		{ 0.75, if liftAt == 0.75 then lift else up, same, 0 },
		{ 1, up, same, swing },
	})
end
SpiderModel.bob = table.freeze({
	{ 0, up, same },
	{ 0.25, { 0, 0.05, 0 }, same },
	{ 0.5, up, same },
	{ 0.75, { 0, 0.05, 0 }, same },
	{ 1, up, same },
})
SpiderModel.legs = table.freeze({
	LegR1 = table.freeze({ hinge = table.freeze({ 0.546, 1.066, -0.806 }), keys = step(-14, 0.25) }),
	LegR2 = table.freeze({ hinge = table.freeze({ 0.546, 1.066, -0.611 }), keys = step(14, 0.75) }),
	LegR3 = table.freeze({ hinge = table.freeze({ 0.546, 1.066, -0.416 }), keys = step(-14, 0.25) }),
	LegR4 = table.freeze({ hinge = table.freeze({ 0.546, 1.066, -0.221 }), keys = step(14, 0.75) }),
	LegL1 = table.freeze({
		hinge = table.freeze({ -0.546, 1.066, -0.806 }),
		keys = step(-14, 0.75),
	}),
	LegL2 = table.freeze({ hinge = table.freeze({ -0.546, 1.066, -0.611 }), keys = step(14, 0.25) }),
	LegL3 = table.freeze({
		hinge = table.freeze({ -0.546, 1.066, -0.416 }),
		keys = step(-14, 0.75),
	}),
	LegL4 = table.freeze({ hinge = table.freeze({ -0.546, 1.066, -0.221 }), keys = step(14, 0.25) }),
})
-- The walk plays while the spider moves faster than `moveSpeed` (studs a
-- second), at its own pace at `walkSpeed` and up to `maxPace` times faster
-- when it runs. It eases in and out over `blendSeconds`.
SpiderModel.moveSpeed = 0.3
SpiderModel.walkSpeed = 2
SpiderModel.maxPace = 3
SpiderModel.blendSeconds = 0.15
-- Tag on each spider's root part, so the client animates it.
SpiderModel.tag = "SpiderModel"

return table.freeze(SpiderModel)
