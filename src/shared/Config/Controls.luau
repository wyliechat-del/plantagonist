--[[
	Controls and HUD sizes. Sizes are in pixels for a phone-sized screen and
	scale up on bigger screens.
]]

local Controls = {}

-- Bites go where you click (desktop) or tap (phone). A target counts as
-- clicked when it is within this many studs of the line under the pointer.
-- Fingers are less exact than a mouse, so taps get more room.
Controls.clickSlackStuds = 1.5
Controls.tapSlackStuds = 3

-- The HUD scales with the screen's short side; this many pixels is 1x.
Controls.referenceShortSide = 400
Controls.maxUiScale = 1.6

-- Pop-up messages stay on screen this long.
Controls.messageSeconds = 2.5

-- Outline colours: in bite reach, and in reach of a primed power up.
Controls.reachColour = table.freeze({ 255, 255, 120 })
Controls.primedColour = table.freeze({ 255, 90, 90 })

-- How long the snap-at-the-air effect lasts, and its size in studs.
Controls.missSeconds = 0.3
Controls.missSize = 2.5

-- Keyboard keys for desktop playtests. E bites where the mouse points.
Controls.biteKey = "E"
Controls.slotKeys = table.freeze({ "One", "Two", "Three" })
Controls.rootKey = "R"
-- Shakes fruit out of the tree you have become.
Controls.fruitKey = "F"

-- The Drop Fruit button, ready and waiting.
Controls.fruitColour = table.freeze({ 214, 70, 60 })
Controls.waitColour = table.freeze({ 110, 110, 110 })

return table.freeze(Controls)
