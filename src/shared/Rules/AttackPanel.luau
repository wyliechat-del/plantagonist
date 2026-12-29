--[[
	The attack panel (Config/AttackPanel): which pieces of the drawing show and
	in which colour, and which button a press is on. The client's
	Controllers/AttackPanel puts them on the screen.
]]

local AttackPanel = {}

export type Colour = { number }
export type Attack = {
	-- What is in the slot; nil when it is free.
	family: string?,
	word: string?,
	kind: string?,
	boosted: boolean?,
	blocked: boolean?,
}
export type State = {
	-- One for each slot the plant has.
	attacks: { Attack },
	-- The family of each shield, or "" for a free slot.
	shields: { string },
	chosen: number?,
	-- 0 to 1: how far the chosen button's pulse is, and jump's glow.
	pulse: number,
	jump: number,
	-- 0 to 1: how red the jump button is, while you can't jump.
	jumpOff: number,
	-- Whether Venom blocks the attacks, which puts the splash over them.
	splash: boolean,
	-- Whether to show the 1, 2, 3 dots.
	keys: boolean,
}
export type Look = { colour: Colour, transparency: number }
export type Strip = { x: number, y: number, width: number, height: number }

local function mix(from: Colour, to: Colour, share: number): Colour
	return {
		from[1] + (to[1] - from[1]) * share,
		from[2] + (to[2] - from[2]) * share,
		from[3] + (to[3] - from[3]) * share,
	}
end

-- What to show for the power up `id` in an attack slot ("" or nil for none).
function AttackPanel.attack(powerUps: any, id: string?, boost: string?, blocked: boolean): Attack
	local creature = if id then powerUps.creatures[id] else nil
	if creature == nil then
		return {}
	end
	return {
		family = creature.family,
		word = creature.moveName or powerUps.families[creature.family].name,
		kind = creature.kind,
		boosted = boost ~= nil and boost ~= "",
		blocked = blocked,
	}
end

-- 0 to 1 and back once every `seconds`, starting at its brightest.
function AttackPanel.pulse(seconds: number, since: number): number
	return 0.5 + 0.5 * math.cos(2 * math.pi * since / seconds)
end

local function glow(config: any, share: number): number
	local range = config.glowTransparency
	return range.most + (range.least - range.most) * share
end

-- The pieces to show, by their names in Config/AttackPanelArt. A slot the
-- plant doesn't have shows nothing at all; a free one is a grey button.
function AttackPanel.looks(config: any, powerUps: any, state: State): { [string]: Look }
	local looks: { [string]: Look } = {}
	local white = { 255, 255, 255 }
	looks.Panel = { colour = config.backColour, transparency = config.backTransparency }

	for index, attack in state.attacks do
		local at = `Slot{index}`
		local chosen = state.chosen == index and not attack.blocked
		local dark = attack.blocked or (state.chosen ~= nil and not chosen)
		local dim = if dark then config.dim else 1
		local function show(piece: string, colour: Colour, transparency: number?)
			looks[at .. piece] =
				{ colour = mix({ 0, 0, 0 }, colour, dim), transparency = transparency or 0 }
		end
		local family = attack.family
		local colour = if family then config.familyColours[family] else config.freeColour
		if chosen then
			looks[`{at}Glow`] = { colour = white, transparency = glow(config, state.pulse) }
		end
		show("Fill", if chosen then mix(colour, white, config.brighten * state.pulse) else colour)
		show("Line", config.lineColour)
		if family and attack.word then
			show(attack.word, config.wordColour)
			local icon = if attack.kind == "special" then attack.word else attack.kind
			show(`{icon}Icon`, config.wordColour, config.iconTransparency)
			if attack.boosted then
				show("BoostFill", colour)
				show("BoostLine", config.lineColour)
				show("BoostWord", config.wordColour)
			end
			if state.keys then
				show("KeyFill", config.keyColour)
				show("KeyLine", config.lineColour)
				show("KeyDigit", config.wordColour)
			end
		end
	end

	for index, family in state.shields do
		local at = `Shield{index}`
		local held = family ~= ""
		looks[`{at}Fill`] = {
			colour = if held then config.familyColours[family] else config.freeColour,
			transparency = 0,
		}
		looks[`{at}Line`] = { colour = config.lineColour, transparency = 0 }
		if held then
			looks[at .. powerUps.families[family].name] =
				{ colour = config.wordColour, transparency = 0 }
		end
	end

	if state.jump > 0 then
		local faint = 1 - (1 - config.glowTransparency.least) * state.jump
		looks.JumpGlow = { colour = white, transparency = faint }
	end
	looks.JumpFill = {
		colour = mix(
			mix(config.jumpColour, white, config.brighten * state.jump),
			config.jumpOffColour,
			state.jumpOff
		),
		transparency = 0,
	}
	looks.JumpLine = { colour = config.lineColour, transparency = 0 }
	looks.JumpIcon = { colour = config.wordColour, transparency = config.iconTransparency }
	if state.splash then
		-- It has its own colours.
		looks.Splash = { colour = white, transparency = 0 }
	end
	return looks
end

-- How far up the pile a piece lies: glows under all buttons, words on top.
function AttackPanel.layer(piece: string): number
	if piece == "Panel" then
		return 1
	end
	local rest = string.gsub(piece, "^%a+%d", "")
	rest = string.gsub(rest, "^Jump", "")
	local layers = {
		Glow = 2,
		Fill = 3,
		Line = 4,
		BoostFill = 6,
		BoostLine = 7,
		BoostWord = 8,
		KeyFill = 9,
		KeyLine = 10,
		KeyDigit = 10,
		Splash = 11,
	}
	return layers[rest] or 5
end

-- Whether a point is inside an outline, and how far it is from its edge.
local function inside(outline: { { number } }, x: number, y: number): (boolean, number)
	local within = false
	local nearest = math.huge
	for index, a in outline do
		local b = outline[index % #outline + 1]
		if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then
			within = not within
		end
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local length = math.max(dx * dx + dy * dy, 1e-6)
		local along = math.clamp(((x - a[1]) * dx + (y - a[2]) * dy) / length, 0, 1)
		local ex, ey = a[1] + dx * along - x, a[2] + dy * along - y
		nearest = math.min(nearest, math.sqrt(ex * ex + ey * ey))
	end
	return within, nearest
end

-- The button at a point on the panel (drawing units): "Jump", "Slot1" to
-- "Slot3", or nil. Shields aren't buttons.
function AttackPanel.buttonAt(config: any, art: any, x: number, y: number): string?
	local best: string? = nil
	local bestGap = config.pressSlack
	for _, name in { "Jump", "Slot1", "Slot2", "Slot3" } do
		local within, gap = inside(art.outlines[name], x, y)
		if within then
			return name
		end
		if gap <= bestGap then
			best, bestGap = name, gap
		end
	end
	return best
end

-- Strips across the panel that together follow its outline (drawing units).
function AttackPanel.strips(config: any, art: any): { Strip }
	local outline = art.outlines.Panel
	local height = art.size[2] / config.strips
	local strips = {}
	for row = 1, config.strips do
		local top, bottom = (row - 1) * height, row * height
		local left, right = math.huge, -math.huge
		for index, a in outline do
			local b = outline[index % #outline + 1]
			local low, high = math.min(a[2], b[2]), math.max(a[2], b[2])
			if high >= top and low <= bottom then
				for _, y in { math.max(top, low), math.min(bottom, high) } do
					local share = if high > low then (y - a[2]) / (b[2] - a[2]) else 0
					local x = a[1] + (b[1] - a[1]) * share
					left, right = math.min(left, x), math.max(right, x)
				end
			end
		end
		if right > left then
			table.insert(strips, { x = left, y = top, width = right - left, height = height })
		end
	end
	return strips
end

return table.freeze(AttackPanel)
