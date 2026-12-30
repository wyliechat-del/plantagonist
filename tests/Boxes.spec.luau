local Config = require("../src/shared/Config/Boxes")
local Panel = require("../src/shared/Config/AttackPanel")
local Rules = require("../src/shared/Rules/Boxes")

return function(t)
	t.test("boxes: raised, lighter at the top edge and darker at the bottom", function()
		t.expectEqual(#Config.raise.light, #Config.raise.dark)
		local colour = Config.message.colour
		local rings = Rules.rings(Config.raise, colour)
		for index, ring in rings do
			t.expect(ring.top[1] > colour[1] and ring.bottom[1] < colour[1], `ring {index}`)
			t.expectEqual(ring.middle[1], colour[1])
			local outer = rings[index - 1]
			t.expect(outer == nil or outer.top[1] > ring.top[1], "strongest at the edge")
		end
	end)

	t.test("boxes: the messages match the panel's green and grey", function()
		t.expectEqual(Config.message.colour[2], Panel.jumpColour[2])
		t.expectEqual(Config.borderTransparency, Panel.backTransparency)
	end)
end
