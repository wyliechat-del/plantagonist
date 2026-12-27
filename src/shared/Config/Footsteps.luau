--[[
	Step sounds in time with the feet (build 47): Rules/Footsteps works out from
	a plant's pose when a foot comes down, and Controllers/PlantSounds plays one
	step of the ground's sound (Sounds.footfalls).
]]

local Footsteps = {}

-- A foot is down once its lowest bone is this low over the ground, and up once
-- it is this high, in the units of the plant's model.
Footsteps.down = 0.11
Footsteps.up = 0.25
-- The sound starts this many seconds before the foot is down. Higher if steps
-- are heard late, lower if early.
Footsteps.lead = 0.04

-- The step recordings are loops of many steps. Each player's game listens to
-- each one once, unheard, for up to `listenSeconds` to find where its steps
-- start (Rules/Footsteps.find): a step gets to `loudShare` of the loudest after
-- less than `quietShare`, at least `apart` seconds after the last, and plays
-- from up to `before` seconds sooner. If none are found, `from` in
-- Sounds.footfalls is used.
Footsteps.find = table.freeze({
	listenSeconds = 5,
	loudShare = 0.45,
	quietShare = 0.25,
	apart = 0.15,
	before = 0.03,
})

-- How many steps of one plant can sound at once.
Footsteps.voices = 4

-- The bones `name``first` to `name``last` of a leg.
local function leg(name: string, first: number, last: number): { string }
	local bones = {}
	for i = first, last do
		table.insert(bones, `{name}{i}`)
	end
	return table.freeze(bones) :: any
end

-- Each leg's bones near the ground, for the looks of levels 1 to 6.
Footsteps.legs = table.freeze({
	table.freeze({ leg("LegR", 9, 14), leg("LegL", 9, 14) }),
	table.freeze({ leg("LegR", 7, 12), leg("LegL", 7, 12) }),
	table.freeze({ leg("LegR", 7, 12), leg("LegL", 7, 12) }),
	table.freeze({
		leg("LegR", 6, 11),
		leg("LegL", 6, 11),
		leg("HindR", 6, 11),
		leg("HindL", 6, 11),
	}),
	table.freeze({ { "FootR", "ToesR" }, { "FootL", "ToesL" } }),
	table.freeze({ { "FootR", "ToesR" }, { "FootL", "ToesL" } }),
})

return table.freeze(Footsteps)
