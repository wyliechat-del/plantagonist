--[[
	The bee model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Bee.glb). Copied from Bee.json: each part's colour and
	transparency, the body part and its middle (`bodyCentre`, in the
	model's own space), the wing flap, the side to side rock and the jump
	reaction (legs tuck in, face turns angry). Hinges are in model space.
]]

local BeeModel = {}

BeeModel.model = "Bee"
BeeModel.body = "Body"
BeeModel.bodyCentre = table.freeze({ 0, 0.716, 0.404 })
-- The model's length (head to stinger) in its own space, the length the
-- game scales it to (Wylie, build 25C: half a stud longer than the 2.5
-- stud Medium creature block, which stays the size that is bitten), and how
-- far the feet are below the body's middle (model space).
BeeModel.modelLength = 2.56
BeeModel.length = 3
BeeModel.modelHeight = 1.582
BeeModel.feetBelowCentre = 0.709
-- Parts used to find which way Studio's import faced the model: one on the
-- right (+x) and one at the front (-z).
BeeModel.rightPart = table.freeze({ name = "WingR", centre = table.freeze({ 0.59, 1.388, 0.319 }) })
BeeModel.frontPart =
	table.freeze({ name = "FaceHappy", centre = table.freeze({ 0.001, 0.676, -0.507 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
BeeModel.importTurn = 180
local black = table.freeze({ 0, 0, 0 })
BeeModel.colours = table.freeze({
	Body = table.freeze({ 248, 229, 78 }),
	Stripes = black,
	Limbs = black,
	Outline = black,
	FaceHappy = black,
	FaceAngry = black,
	WingR = table.freeze({ 255, 255, 255 }),
	WingL = table.freeze({ 255, 255, 255 }),
	WingRimR = black,
	WingRimL = black,
	LegsR = black,
	LegsL = black,
})
-- Wylie: white wings, 50% see-through.
BeeModel.transparency = table.freeze({ WingR = 0.5, WingL = 0.5 })
-- The face shown normally, and the one shown while the bee flees.
BeeModel.happyFace = "FaceHappy"
BeeModel.angryFace = "FaceAngry"
-- Studs above the model's top for the name label.
BeeModel.labelGap = 1

-- Wings flap all the time between `from` and `to` degrees about the
-- model's length (+z), `flaps` times every `loopSeconds` (Wylie: a little
-- slower than the first try). A positive angle lifts a right wing.
BeeModel.loopSeconds = 1.2
BeeModel.flaps = 5
BeeModel.wings = table.freeze({
	WingR = table.freeze({ hinge = table.freeze({ 0.329, 1.179, 0.319 }), from = -25, to = 25 }),
	WingRimR = table.freeze({ hinge = table.freeze({ 0.329, 1.179, 0.319 }), from = -25, to = 25 }),
	WingL = table.freeze({ hinge = table.freeze({ -0.329, 1.179, 0.319 }), from = 25, to = -25 }),
	WingRimL = table.freeze({ hinge = table.freeze({ -0.329, 1.179, 0.319 }), from = 25, to = -25 }),
})
-- While it moves, the bee rocks side to side `rock` degrees about its
-- middle once every `loopSeconds` (Wylie), easing in and out over
-- `blendSeconds` when it starts and stops. Moving means faster than
-- `moveSpeed` studs a second.
BeeModel.rock = 6
BeeModel.rockHinge = table.freeze({ 0, 0.716, 0 })
BeeModel.moveSpeed = 0.3
BeeModel.blendSeconds = 0.2
-- Jump reaction: the legs turn in under the body (degrees about +z, as
-- keys { share, offset, scale, turn } over the fright hop). A negative
-- turn swings a right leg in.
local still = { 0, 0, 0 }
local same = { 1, 1, 1 }
local function tuck(sign: number): { any }
	return table.freeze({
		{ 0, still, same, 0 },
		{ 0.25, still, same, sign * 55 },
		{ 0.75, still, same, sign * 55 },
		{ 1, still, same, 0 },
	})
end
BeeModel.legs = table.freeze({
	LegsR = table.freeze({ hinge = table.freeze({ 0.165, 0.232, 0.198 }), keys = tuck(-1) }),
	LegsL = table.freeze({ hinge = table.freeze({ -0.165, 0.232, 0.198 }), keys = tuck(1) }),
})
-- Tag on each bee's root part, so the client animates it.
BeeModel.tag = "BeeModel"

return table.freeze(BeeModel)
