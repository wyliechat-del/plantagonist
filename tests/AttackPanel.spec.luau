local Art = require("../src/shared/Config/AttackPanelArt")
local Config = require("../src/shared/Config/AttackPanel")
local Levels = require("../src/shared/Config/Levels")
local PowerUps = require("../src/shared/Config/PowerUps")
local Rules = require("../src/shared/Rules/AttackPanel")

local function state(more: { [string]: any }): any
	local base: { [string]: any } = {
		attacks = {},
		shields = {},
		pulse = 0,
		jump = 0,
		jumpReady = true,
		jumpRefused = 0,
		splash = 0,
		flash = {},
		keys = false,
	}
	for key, value in more do
		base[key] = value
	end
	return base
end

return function(t)
	t.test("attack panel: every sheet has its uploaded picture", function()
		t.expectEqual(#Config.sheets, Art.sheets)
		for index, id in Config.sheets do
			t.expect(string.match(id, "^rbxassetid://%d+$") ~= nil, `sheet {index}: "{id}"`)
		end
	end)

	t.test("attack panel: every power up has its pieces in every slot", function()
		for id, creature in PowerUps.creatures do
			for slot = 1, 3 do
				local attacks = { {}, {}, {} }
				local shields = {}
				if creature.kind == "defence" then
					shields = { creature.family, creature.family }
				elseif creature.kind ~= "boost" then
					attacks[slot] = Rules.attack(PowerUps, id, "bee", false)
				end
				local looks = Rules.looks(
					Config,
					PowerUps,
					state({
						attacks = attacks,
						shields = shields,
						chosen = slot,
						jump = 1,
						keys = true,
					})
				)
				for piece in looks do
					t.expect(Art.pieces[piece] ~= nil, `{id} in slot {slot}: no piece "{piece}"`)
				end
			end
		end
		for _, level in Levels.list do
			t.expect(level.attackSlots <= 3 and level.defenceSlots <= 2, `{level.name} fits`)
		end
	end)

	t.test("attack panel: free slots are grey, slots you don't have show nothing", function()
		local looks = Rules.looks(
			Config,
			PowerUps,
			state({ attacks = { {}, Rules.attack(PowerUps, "bat", "", false) }, shields = { "" } })
		)
		t.expectEqual(looks.Slot1Fill.colour[1], Config.freeColour[1])
		t.expect(looks.Slot1Line ~= nil, "a free slot has its line")
		t.expectEqual(looks.Shield1Fill.colour[1], Config.freeColour[1])
		t.expect(looks.Slot2Fly ~= nil and looks.Slot2FlyIcon ~= nil, "Fly shows")
		t.expect(looks.Slot2BoostFill == nil, "no boost strip without a boost")
		for piece in looks do
			t.expect(
				string.find(piece, "Slot3") == nil and string.find(piece, "Shield2") == nil,
				`{piece} shows for a slot the plant doesn't have`
			)
		end
	end)

	t.test("attack panel: the chosen attack glows and the others go dark", function()
		local wasp = Rules.attack(PowerUps, "wasp", nil, false)
		local ant = Rules.attack(PowerUps, "bullAnt", nil, false)
		local looks = Rules.looks(
			Config,
			PowerUps,
			state({ attacks = { wasp, ant }, shields = { "Venom" }, chosen = 1, pulse = 1 })
		)
		t.expect(looks.Slot1Glow ~= nil and looks.Slot2Glow == nil, "only the chosen one glows")
		t.expect(looks.Slot1Fill.colour[1] > Config.familyColours.Venom[1], "it is brighter")
		t.expect(looks.Slot2Fill.colour[1] < Config.familyColours.BiteAndSlash[1], "others dim")
		t.expectEqual(looks.Shield1Fill.colour[1], Config.familyColours.Venom[1])
		t.expect(looks.JumpGlow == nil, "jump only glows when pressed")
	end)

	t.test("attack panel: Venom's splash lies over darkened attacks", function()
		local wasp = Rules.attack(PowerUps, "wasp", nil, false)
		local looks = Rules.looks(
			Config,
			PowerUps,
			state({ attacks = { wasp, {} }, shields = { "Venom" }, chosen = 1, splash = 1 })
		)
		t.expect(looks.Splash ~= nil, "the splash shows")
		t.expect(looks.Slot1Glow == nil, "a blocked attack doesn't glow")
		t.expect(looks.Slot1Fill.colour[1] < Config.familyColours.Venom[1], "it is dark")
		t.expectEqual(looks.Shield1Fill.colour[1], Config.familyColours.Venom[1])
		looks = Rules.looks(Config, PowerUps, state({ attacks = { wasp }, splash = 0.5 }))
		t.expectEqual(looks.Splash.transparency, 0.5)
		for piece in Art.pieces do
			if piece ~= "Splash" then
				t.expect(Rules.layer("Splash") > Rules.layer(piece), `the splash is over {piece}`)
			end
		end
	end)

	t.test("attack panel: Venom's splash fades away at the end", function()
		t.expectEqual(Rules.splash(0.6, 4), 1)
		t.expectEqual(Rules.splash(0.6, 0.6), 1)
		t.expect(math.abs(Rules.splash(0.6, 0.3) - 0.5) < 1e-6, "half gone half way")
		t.expectEqual(Rules.splash(0.6, 0), 0)
		t.expectEqual(Rules.splash(0.6, -100), 0)
	end)

	t.test("attack panel: jump and Drop Fruit are green, grey, and red when refused", function()
		local function jump(more: any): any
			return Rules.looks(Config, PowerUps, state(more))
		end
		local function drop(ready: boolean, refused: number): any
			return Rules.treeLooks(
				Config,
				{ drop = 0, dropReady = ready, dropRefused = refused, keys = false }
			)
		end
		t.expectEqual(jump({}).JumpFill.colour[2], Config.jumpColour[2])
		t.expectEqual(jump({ jumpReady = false }).JumpFill.colour[1], Config.freeColour[1])
		local red = jump({ jumpReady = false, jumpRefused = 1 }).JumpFill.colour
		t.expectEqual(red[1], Config.refusedColour[1])
		t.expect(jump({ jumpReady = false }).JumpRaise ~= nil, "raised when grey too")
		t.expectEqual(drop(true, 0).DropFill.colour[2], Config.dropColour[2])
		t.expectEqual(drop(false, 0).DropFill.colour[1], Config.freeColour[1])
		t.expectEqual(drop(false, 1).DropFill.colour[1], Config.refusedColour[1])
		t.expect(drop(false, 0).DropRaise ~= nil, "raised when grey too")
	end)

	t.test("attack panel: a button flashes when it gets a power up", function()
		local wasp = Rules.attack(PowerUps, "wasp", "bee", false)
		local function looks(flash: any): any
			return Rules.looks(
				Config,
				PowerUps,
				state({ attacks = { wasp, wasp }, shields = { "Venom" }, flash = flash })
			)
		end
		local calm, lit = looks({}), looks({ Slot1 = 1, Shield1 = 1 })
		for _, piece in { "Slot1Fill", "Slot1BoostFill", "Shield1Fill" } do
			t.expect(lit[piece].colour[2] > calm[piece].colour[2], `{piece} lights up`)
		end
		t.expect(lit.Slot1Glow ~= nil and calm.Slot1Glow == nil, "it glows")
		t.expectEqual(lit.Slot2Fill.colour[2], calm.Slot2Fill.colour[2])
	end)

	t.test("attack panel: coloured buttons are raised, grey ones are flat", function()
		local wasp = Rules.attack(PowerUps, "wasp", nil, false)
		local looks = Rules.looks(
			Config,
			PowerUps,
			state({ attacks = { wasp, {} }, shields = { "Venom", "" } })
		)
		t.expect(looks.Slot1Raise ~= nil and looks.Shield1Raise ~= nil, "coloured")
		t.expect(looks.Slot2Raise == nil and looks.Shield2Raise == nil, "grey")
	end)

	t.test("attack panel: the tree's panel and the Roots message have their pieces", function()
		local tree =
			Rules.treeLooks(Config, { drop = 1, dropReady = true, dropRefused = 0, keys = true })
		for piece in tree do
			t.expect(Art.pieces[piece] ~= nil, `no piece "{piece}"`)
		end
		t.expect(tree.RespawnKeyDigit ~= nil, "Respawn has its 1 with a keyboard")
		t.expectEqual(tree.RespawnFill.colour[1], Config.respawnColour[1])
		for piece in Rules.messageLooks(Config) do
			t.expect(Art.message.pieces[piece] ~= nil, `no piece "{piece}"`)
		end
		t.expect(Rules.layer("DropWord") > Rules.layer("DropLine"), "words on top")
	end)

	t.test("attack panel: presses find the right button", function()
		local function centre(name: string): (number, number)
			local x, y = 0, 0
			for _, p in Art.outlines[name] do
				x += p[1] / #Art.outlines[name]
				y += p[2] / #Art.outlines[name]
			end
			return x, y
		end
		for _, name in Rules.buttons do
			local x, y = centre(name)
			t.expectEqual(Rules.buttonAt(Config, Art, Rules.buttons, x, y), name)
		end
		local dropX, dropY = centre("Drop")
		t.expectEqual(Rules.buttonAt(Config, Art, Rules.treeButtons, dropX, dropY), "Drop")
		-- On the arc, half way along.
		t.expectEqual(Rules.buttonAt(Config, Art, Rules.treeButtons, 330, 330), "Respawn")
		for _, name in { "Shield1", "Shield2" } do
			local x, y = centre(name)
			t.expectEqual(Rules.buttonAt(Config, Art, Rules.buttons, x, y), nil)
		end
	end)

	t.test("attack panel: press strips cover the buttons and leave the corner free", function()
		local strips = Rules.strips(Config, Art)
		t.expectEqual(#strips, Config.strips)
		local function covered(x: number, y: number): boolean
			for _, s in strips do
				if x >= s.x and x <= s.x + s.width and y >= s.y and y <= s.y + s.height then
					return true
				end
			end
			return false
		end
		for name, outline in Art.outlines do
			if name ~= "Panel" then
				for _, p in outline do
					t.expect(covered(p[1], p[2]), `{name} at {p[1]}, {p[2]}`)
				end
			end
		end
		t.expect(not covered(100, 100), "the game shows in the top left corner")
	end)
end
