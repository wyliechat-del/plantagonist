--[[
	The attack panel in the bottom right corner (Wylie's drawing,
	models/ui/AttackPanel.svg): three attack buttons, two shield arcs and
	jump on a see-through grey quarter circle. Where each piece is comes from
	Config/AttackPanelArt, which scripts/ui/build-attack-panel.mjs writes.
]]

local AttackPanel = {}

-- The uploaded pictures models/ui/attack-panel-1.png and so on, in that
-- order. Upload them again (and change these) when the drawing changes.
AttackPanel.sheets = table.freeze({
	"rbxassetid://135212593304329",
	"rbxassetid://90189691463011",
	"rbxassetid://128289929812558",
})

-- Width and height at 1x (a phone; bigger screens scale it), and the gap to
-- the edges of the screen.
AttackPanel.size = 230
AttackPanel.margin = 10

-- The grey "multiply" behind it all. Multiplying by the grey 132 is the same
-- as laying black over the game at this transparency (132 / 255).
AttackPanel.backColour = table.freeze({ 0, 0, 0 })
AttackPanel.backTransparency = 132 / 255

-- Wylie's colours, by power up family.
AttackPanel.familyColours = table.freeze({
	Strangle = table.freeze({ 213, 108, 42 }),
	Venom = table.freeze({ 111, 44, 145 }),
	SpecialMove = table.freeze({ 197, 168, 48 }),
	BiteAndSlash = table.freeze({ 202, 33, 40 }),
})
AttackPanel.jumpColour = table.freeze({ 92, 164, 70 })
-- A slot your plant has, with nothing in it yet.
AttackPanel.freeColour = table.freeze({ 132, 132, 132 })
AttackPanel.lineColour = table.freeze({ 255, 255, 255 })
AttackPanel.wordColour = table.freeze({ 232, 232, 232 })
AttackPanel.keyColour = table.freeze({ 94, 94, 94 })
AttackPanel.iconTransparency = 0.4

-- The chosen attack: a glow that comes and goes once every `pulseSeconds`,
-- the button turning this share of the way to white with it, and the other
-- attacks at this share of their brightness. Attacks are as dark while Venom
-- blocks them (under the splash), or while a boosted Slash gets ready again.
AttackPanel.pulseSeconds = 1
AttackPanel.glowTransparency = table.freeze({ least = 0.1, most = 0.45 })
AttackPanel.brighten = 0.24
AttackPanel.dim = 0.42

-- Jump glows while it is pressed and fades out over this long.
AttackPanel.jumpFadeSeconds = 0.25

-- While you can't jump, the button goes to this red and back once every
-- `jumpFlashSeconds`, starting red.
AttackPanel.jumpOffColour = table.freeze({ 202, 33, 40 })
AttackPanel.jumpFlashSeconds = 0.4

-- A press this close to a button counts as on it (drawing units; the panel is
-- 838 across).
AttackPanel.pressSlack = 12
-- Presses are caught by this many invisible strips that follow the curve, so
-- that the game outside the quarter circle can still be tapped.
AttackPanel.strips = 24

return table.freeze(AttackPanel)
