--[[
	The blowfish model (imported by Wylie into ServerStorage as `model`,
	from models/creatures/Blowfish.glb, build 26I). Model space is studs
	before scaling, +y up, front (the snout) -z. The flee's moves and the
	model's size are in Config/BlowfishMoves (generated from Blowfish.json
	by scripts/models/blowfish_config.py).

	Normal movement (Wylie): `underSeconds` just under the water, then
	`topSeconds` at the surface with half its body out (like the eel), and
	again; at each dive it turns to a new heading. The tail sweeps and the
	side fins paddle. Flee: straight away from the plant; it puffs into the
	spiky ball, rising to float just clear of the water, bounces along the
	top and shrinks back (the smile becomes the pout, the pupils look
	ahead). A bounce may land it on the bank; there it lies on top of the
	grass and wriggles back to the river.
]]

local BlowfishModel = {}

BlowfishModel.model = "Blowfish"
BlowfishModel.body = "Body"
-- The game scale: 1, the size Wylie approved in the previews (about 4
-- studs snout to tail, 4.5 across puffed up).
BlowfishModel.scale = 1
-- A part at the front (-z), used to find which way Studio's import faced
-- the model. The fish is the same on both sides, so it needs no part on
-- the right.
BlowfishModel.frontPart =
	table.freeze({ name = "Mouth", centre = table.freeze({ -0.011, 1.528, -1.681 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
BlowfishModel.importTurn = 180
-- Studs above the model's top for the name label.
BlowfishModel.labelGap = 1

-- The swim (Wylie, build 26H preview): `underSeconds` under, with the
-- body's middle `underDepth` studs below the surface (its back just
-- under), then `topSeconds` with the body's middle at the surface. It
-- eases between the two over `depthEaseSeconds`.
BlowfishModel.underSeconds = 1.5
BlowfishModel.topSeconds = 1.5
BlowfishModel.underDepth = 0.97
BlowfishModel.depthEaseSeconds = 0.4
-- At each dive it turns `turnMin` to `turnMax` degrees either way and
-- heads `headingDistance` studs that way (Wylie: change direction every
-- time it goes under). After `turnTries` spots outside the river it
-- picks a wander spot as usual.
BlowfishModel.turnMin = 25
BlowfishModel.turnMax = 45
BlowfishModel.headingDistance = 12
BlowfishModel.turnTries = 8

-- The flee (BlowfishMoves.fleeSeconds, puffing up over the first
-- BlowfishMoves.puffSeconds and shrinking over the last): it moves
-- straight away from the plant at `puffSpeed` while it puffs up and
-- shrinks and at `bounceSpeed` while it bounces; the ball floats
-- `floatGap` studs clear of the water (or ground) and makes `bounces`
-- bounces `bounceHeight` high. The hit block goes up and down with it.
BlowfishModel.puffSpeed = 1
BlowfishModel.bounceSpeed = 3
BlowfishModel.floatGap = 0.05
BlowfishModel.bounces = 3
BlowfishModel.bounceHeight = 1.2

-- On land (after a flee): it lies on the ground, on top of terrain grass
-- blades (as the eel, EelModel.grassMaterial / grassLift), and wriggles
-- back to the nearest river water at `wriggleSpeed` studs a second (the
-- search for water is EelModel's), turning `wriggleTurn` degrees either
-- way `wriggleRate` times a second, its tail and fins going
-- `wriggleFlapRate` times as fast. It eases between heights at
-- `settleSpeed` studs a second.
BlowfishModel.wriggleSpeed = 2
BlowfishModel.wriggleTurn = 25
BlowfishModel.wriggleRate = 4
BlowfishModel.wriggleFlapRate = 2.5
BlowfishModel.settleSpeed = 3

-- Tag on each blowfish's root part, so the client animates it.
BlowfishModel.tag = "BlowfishModel"

return table.freeze(BlowfishModel)
