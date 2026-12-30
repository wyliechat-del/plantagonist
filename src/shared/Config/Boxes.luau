--[[
	The raised boxes on the screen, in the attack panel's style: the pop-up
	messages (Controllers/Hud) and the PUT DOWN ROOTS sign
	(Controllers/AttackPanel). Sizes are in pixels on a phone; bigger screens
	scale them. Ui.box draws them.
]]

local Boxes = {}

-- The see-through grey round a box: multiplying by grey 132, as behind the
-- attack panel (Config/AttackPanel.backTransparency).
Boxes.borderColour = table.freeze({ 0, 0, 0 })
Boxes.borderTransparency = 132 / 255

-- The emboss: rings a pixel wide from the edge in, each this much on its way to
-- white at the top and to black at the bottom. The last is the box's middle.
Boxes.raise = table.freeze({
	light = table.freeze({ 0.5, 0.36, 0.22, 0.12, 0.05 }),
	dark = table.freeze({ 0.4, 0.29, 0.18, 0.1, 0.05 }),
})

-- The pop-up messages: green, or the colour for their kind (bad news is
-- orange, Wylie, build 58). The font is Roblox's nearest to the panel's letters.
Boxes.message = table.freeze({
	colour = table.freeze({ 92, 164, 70 }),
	colourBy = table.freeze({ bad = table.freeze({ 213, 108, 42 }) }),
	textColour = table.freeze({ 255, 255, 255 }),
	font = "rbxasset://fonts/families/Oswald.json",
	textSize = 18,
	height = 27,
	-- From the text to the sides of the box, and the widest a text gets (a
	-- longer one is made smaller).
	pad = 12,
	maxText = 380,
	border = 4,
	corner = 8,
	gap = 2,
	most = 4,
	fadeSeconds = 0.5,
})

return table.freeze(Boxes)
