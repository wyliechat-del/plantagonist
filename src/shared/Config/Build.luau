--[[
	The build shown on the flag in the middle of the spawn area, so playtesters
	can tell which build they are on. Bump `number` with every playtest build.
]]

local Build = {}

Build.number = "26N-2"
Build.date = "2026-12-17"

-- Flag size in studs (plain numbers so this file loads in Lune too). Where
-- it stands is in Map.Conservatory (flagStatue, flagSide, flagBack).
Build.poleHeight = 14
Build.flagWidth = 8
Build.flagHeight = 4.5

return table.freeze(Build)
