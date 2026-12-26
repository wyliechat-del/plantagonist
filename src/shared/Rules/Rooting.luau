--[[
	How long a rooted tree stands and where its fruit lands (Config/Deciduodocus
	`game`). Pure, so it can be tested.
]]

local Rooting = {}

--[[
	When a tree starts to go: never while its player is with it (nil), then
	`game.standSeconds` after they left (`leftAt`), but not before its change is
	over (`grownAt`).
]]
function Rooting.goesAt(game: any, grownAt: number, leftAt: number?): number?
	if leftAt == nil then
		return nil
	end
	return math.max(leftAt, grownAt) + game.standSeconds
end

-- Whether the Drop Fruit button works: the change is over, the player is still
-- with the tree and it is long enough since the last press.
function Rooting.canDrop(
	game: any,
	now: number,
	grownAt: number,
	lastAt: number?,
	watching: boolean
): boolean
	return watching and now >= grownAt and (lastAt == nil or now - lastAt >= game.buttonSeconds)
end

-- How many of `wanted` fruit may still fall with `lying` of them about.
function Rooting.fruitLeft(game: any, wanted: number, lying: number): number
	return math.clamp(game.fruitMost - lying, 0, wanted)
end

--[[
	Where a fruit lands, from the tree's middle: somewhere in the ring
	`game.fruitReach` that `ok(dx, dz)` likes. Any side of the tree is as
	likely. Nil if none of `game.fruitTries` spots will do.
]]
function Rooting.fruitSpot(
	game: any,
	random: () -> number,
	ok: (number, number) -> boolean
): (number?, number?)
	local near, far = game.fruitReach[1], game.fruitReach[2]
	for _ = 1, game.fruitTries do
		local angle = random() * math.pi * 2
		local distance = near + (far - near) * random()
		local dx, dz = math.cos(angle) * distance, math.sin(angle) * distance
		if ok(dx, dz) then
			return dx, dz
		end
	end
	return nil, nil
end

return table.freeze(Rooting)
