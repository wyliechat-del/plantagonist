--[[
	Rules of the power up test arena (Config/TestArena): where its plants
	stand, what they hold and what is written above them.
]]

local TestArena = {}

export type Kit = { attack: { string }, defence: { string } }

-- Where a plant or fruit of the arena stands (x, z), and the way it looks: straight out
-- from the middle of the map.
function TestArena.spot(map: any, post: any): (number, number, number, number)
	local angle = math.rad(post.angle)
	local lookX, lookZ = math.cos(angle), math.sin(angle)
	local distance = map.Field.radius + post.out
	return lookX * distance, lookZ * distance, lookX, lookZ
end

-- Whether (x, z) is clear of every plant's spot (`config.clear` studs) and
-- every fruit's (`config.fruitClear`), with `reach` more for a thing that is that far across from its middle.
function TestArena.isClear(map: any, config: any, x: number, z: number, reach: number): boolean
	if not config.on then
		return true
	end
	for _, group in { { config.posts, config.clear }, { config.fruit, config.fruitClear } } do
		for _, post in group[1] do
			local px, pz = TestArena.spot(map, post)
			if math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) < group[2] + reach then
				return false
			end
		end
	end
	return true
end

-- `count` different ones of `list`, picked with `random` (0 to 1).
local function pickSome(list: { string }, count: number, random: () -> number): { string }
	local left = table.clone(list)
	local picked = {}
	for _ = 1, math.min(count, #left) do
		local index = math.min(#left, math.floor(random() * #left) + 1)
		table.insert(picked, table.remove(left, index) :: string)
	end
	return picked
end

-- A random set for a level (from Config/Levels): different melee and ranged
-- attacks, and different defences, one for every slot.
function TestArena.kit(powerUps: any, level: any, random: () -> number): Kit
	local attacks, defences = {}, {}
	for id, creature in powerUps.creatures do
		if creature.kind == "melee" or creature.kind == "range" then
			table.insert(attacks, id)
		elseif creature.kind == "defence" then
			table.insert(defences, id)
		end
	end
	table.sort(attacks)
	table.sort(defences)
	return {
		attack = pickSome(attacks, level.attackSlots, random),
		defence = pickSome(defences, level.defenceSlots, random),
	}
end

-- The rings a plant of `level` holds: the middle of its level.
function TestArena.rings(levels: any, level: number): number
	local next = levels.list[level + 1]
	local top = if next then next.minRings else levels.rootRings
	return math.floor((levels.list[level].minRings + top) / 2)
end

-- What is written above a plant with `attackSlots` and `defenceSlots` slots:
-- one line of attacks and one of defences.
function TestArena.note(powerUps: any, kit: Kit, attackSlots: number, defenceSlots: number): string
	local attacks, defences = {}, {}
	for index = 1, math.min(attackSlots, #kit.attack) do
		local creature = powerUps.creatures[kit.attack[index]]
		local kind = if creature.kind == "range" then "ranged" else "melee"
		table.insert(attacks, `{powerUps.families[creature.family].name} {kind}`)
	end
	for index = 1, math.min(defenceSlots, #kit.defence) do
		local creature = powerUps.creatures[kit.defence[index]]
		table.insert(defences, powerUps.families[creature.family].name)
	end
	local function line(list: { string }): string
		return if #list > 0 then table.concat(list, ", ") else "none"
	end
	return `Attack: {line(attacks)}\nDefense: {line(defences)}`
end

return table.freeze(TestArena)
