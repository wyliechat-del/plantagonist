--[[
	The snake model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Snake.glb). Copied from Snake.json: part colours, the
	head (`body`) and its middle (`bodyCentre`, in the model's own space).
	Model space is studs before scaling, +y up, front (the head) -z, the
	body's bottom at y 0. The moves are in Config/SnakeMoves (generated).

	The body is 30 pieces (Body1..30, each with a keyline BodyLine1..30) and
	6 rattle bands. The Body pieces wear the pattern texture
	(Snake-body.png, in the .glb), so the game doesn't colour them.
]]

local SnakeModel = {}

SnakeModel.model = "Snake"
SnakeModel.body = "Head"
SnakeModel.bodyCentre = table.freeze({ 0, 0.534, -0.722 })
-- Length (tongue tip to rattle, lying straight) in model space, and the
-- length the game scales it to (Wylie, build 25G: 1 stud bigger than the
-- 13.8 previewed, all of it evenly). Slithering, the S makes it shorter.
SnakeModel.modelLength = 13.827
SnakeModel.length = 14.827
-- The model point (studs) that sits over the middle of the snake's hit
-- block (a Medium block): on the ground, in the tight S's middle, so the
-- head and the front of the body are what you aim at.
SnakeModel.blockCentre = table.freeze({ 0, 0, 2.5 })
-- The model's top above the ground at rest (the head).
SnakeModel.height = 1.105
-- A part at the front (-z) of the head's middle, used to find which way
-- Studio's import faced the model. The model is the same on both sides,
-- so it needs no part on the right.
SnakeModel.frontPart =
	table.freeze({ name = "Tongue", centre = table.freeze({ 0, 0.373, -2.025 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
SnakeModel.importTurn = 180
local red = table.freeze({ 206, 51, 84 }) -- ce3354, from Wylie's drawing
local black = table.freeze({ 0, 0, 0 })
local white = table.freeze({ 255, 255, 255 })
local purple = table.freeze({ 66, 32, 166 }) -- 4220a6, the tongue
SnakeModel.colours = table.freeze({
	Head = red,
	Lids = red,
	Rattle2 = red,
	Rattle4 = red,
	Rattle6 = red,
	Whites = white,
	Tongue = purple,
	HeadLine = black,
	Pupils = black,
	LidLines = black,
	CrossPupils = black,
	TongueLine = black,
	Rattle1 = black,
	Rattle3 = black,
	Rattle5 = black,
	RattleLine2 = black,
	RattleLine4 = black,
	RattleLine6 = black,
})
-- Parts whose name starts with one of these take its colour (the body's
-- keylines BodyLine1..30).
SnakeModel.colourPrefixes = table.freeze({ BodyLine = black })
-- Studs above the model's top for the name label.
SnakeModel.labelGap = 1

-- The slither (S tight to loose and back) loops every `loopSeconds`; the
-- tongue runs on its own clock (its move's `seconds`). The flee lasts
-- `fleeSeconds` (Config/Creatures.frightCoil): the snake jumps into its
-- coils, squints, rattles its tail and uncoils. The slither eases out
-- over `blendSeconds` as the flee starts and back in as it ends.
SnakeModel.loopSeconds = 1.6
SnakeModel.fleeSeconds = 3
SnakeModel.blendSeconds = 0.2

-- Sound (name in Config/Sounds) on the fleeing snake: the rattle, looped,
-- from `rattleFrom` seconds (as it lands in its coils) until `rattleUntil`
-- of the flee (when it uncoils). Build 26: the hiss is now its normal
-- movement loop (Config/Sounds creatureLoops), heard at the creature
-- distances (Sounds.creatureFull / creatureSilent) like the rattle.
SnakeModel.rattleSound = "snakeRattle"
SnakeModel.rattleFrom = 0.3
SnakeModel.rattleUntil = 0.88

-- Tag on each snake's root part, so the client animates it.
SnakeModel.tag = "SnakeModel"

return table.freeze(SnakeModel)
