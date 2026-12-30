--[[
	The colours that make a box on the screen look raised (Config/Boxes).
]]

local Boxes = {}

export type Colour = { number }
-- From the top of a ring of the box to its bottom.
export type Ring = { top: Colour, middle: Colour, bottom: Colour }

local function toward(colour: Colour, to: number, share: number): Colour
	return {
		colour[1] + (to - colour[1]) * share,
		colour[2] + (to - colour[2]) * share,
		colour[3] + (to - colour[3]) * share,
	}
end

-- The rings of a box of this colour, from its edge in.
function Boxes.rings(raise: any, colour: Colour): { Ring }
	local rings = {}
	for index, light in raise.light do
		rings[index] = {
			top = toward(colour, 255, light),
			middle = colour,
			bottom = toward(colour, 0, raise.dark[index]),
		}
	end
	return rings
end

return table.freeze(Boxes)
