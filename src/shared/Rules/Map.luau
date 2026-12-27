--[[
	Where things are on the map. Positions are plain X and Z numbers (studs).
	Takes `Config/Map.luau` as `map`.
]]

local MapRules = {}

function MapRules.distanceFromCentre(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end

function MapRules.inField(map: any, x: number, z: number): boolean
	return MapRules.distanceFromCentre(x, z) <= map.Field.radius
end

-- Which territory a point is in: "Grassland", "Forest", "River", "Hills", or
-- "Field" inside the safe field.
function MapRules.territoryAt(map: any, x: number, z: number): string
	if MapRules.inField(map, x, z) then
		return "Field"
	end
	for name, territory in map.territories do
		if math.sign(x) == territory.signX and math.sign(z) == territory.signZ then
			return name
		end
	end
	-- Exactly on an axis: lean towards positive values.
	if x >= 0 then
		return if z >= 0 then "Grassland" else "Hills"
	end
	return if z >= 0 then "Forest" else "River"
end

function MapRules.canBeInField(map: any, level: number): boolean
	return level <= map.Field.maxLevel
end

-- Where a plant inside the field ends up when pushed out: straight outwards,
-- just past the edge.
function MapRules.pushOut(map: any, x: number, z: number): (number, number)
	local distance = MapRules.distanceFromCentre(x, z)
	local target = map.Field.radius + map.Field.pushOutMargin
	if distance < 0.001 then
		return target, 0
	end
	return x / distance * target, z / distance * target
end

-- The angles (degrees, 0 = +X, counter-clockwise towards +Z) of the 12 exits.
function MapRules.exitAngles(map: any): { number }
	local angles = {}
	for quarter = 0, 3 do
		for _, offset in map.Field.exitAnglesInQuarter do
			table.insert(angles, quarter * 90 + offset)
		end
	end
	return angles
end

-- Is `angle` (degrees) inside one of the exit gaps?
function MapRules.isExitAngle(map: any, angle: number): boolean
	local half = map.Field.exitWidthDegrees / 2
	for _, exit in MapRules.exitAngles(map) do
		local difference = math.abs(((angle - exit + 180) % 360) - 180)
		if difference <= half then
			return true
		end
	end
	return false
end

-- Closest point on a line through `points` ({ x, z } pairs) to (x, z).
-- Returns the distance to it, and the line's direction there (a unit
-- vector `dx`, `dz`).
function MapRules.closestOnLine(
	points: { { number } },
	x: number,
	z: number
): (number, number, number)
	local best, bestDx, bestDz = math.huge, 1, 0
	for i = 1, #points - 1 do
		local ax, az = points[i][1], points[i][2]
		local bx, bz = points[i + 1][1], points[i + 1][2]
		local sx, sz = bx - ax, bz - az
		local lengthSquared = sx * sx + sz * sz
		if lengthSquared > 0 then
			local t = math.clamp(((x - ax) * sx + (z - az) * sz) / lengthSquared, 0, 1)
			local px, pz = ax + sx * t, az + sz * t
			local distance = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
			if distance < best then
				local length = math.sqrt(lengthSquared)
				best, bestDx, bestDz = distance, sx / length, sz / length
			end
		end
	end
	return best, bestDx, bestDz
end

-- Is (x, z) inside the polygon `outline` ({ x, z } corners)?
function MapRules.inPolygon(outline: { { number } }, x: number, z: number): boolean
	local inside = false
	local j = #outline
	for i = 1, #outline do
		local xi, zi = outline[i][1], outline[i][2]
		local xj, zj = outline[j][1], outline[j][2]
		if (zi > z) ~= (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi then
			inside = not inside
		end
		j = i
	end
	return inside
end

-- Evenly spaced points along a line, `step` studs apart, starting
-- `startOffset` in. Each is { x, z, dx, dz } with the line's direction.
function MapRules.pointsAlong(
	points: { { number } },
	step: number,
	startOffset: number
): { { number } }
	local result = {}
	local carry = startOffset
	for i = 1, #points - 1 do
		local ax, az = points[i][1], points[i][2]
		local bx, bz = points[i + 1][1], points[i + 1][2]
		local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		if length > 0 then
			local dx, dz = (bx - ax) / length, (bz - az) / length
			local along = carry
			while along <= length do
				table.insert(result, { ax + dx * along, az + dz * along, dx, dz })
				along += step
			end
			carry = along - length
		end
	end
	return result
end

function MapRules.inRiver(map: any, x: number, z: number): boolean
	local distance = MapRules.closestOnLine(map.River.centreLine, x, z)
	return distance <= map.River.width / 2
end

function MapRules.onPath(map: any, x: number, z: number): boolean
	local distance = MapRules.closestOnLine(map.Path.centreLine, x, z)
	return distance <= map.Path.width / 2
end

function MapRules.inMarsh(map: any, x: number, z: number): boolean
	return MapRules.inPolygon(map.Marsh.outline, x, z)
		and not MapRules.inRiver(map, x, z)
		and not MapRules.onPath(map, x, z)
end

-- "Water", "Marsh" or "Land": what kind of ground (x, z) is.
-- Hills ----------------------------------------------------------------
-- These take `hills`, the traced outlines from `Config/HillsShape.luau`.

-- Which rise (0 for the ground, 1 to 3) a point is on, from the outlines
-- alone (ramps and the bottom left hill aren't rises).
function MapRules.hillsLayer(hills: any, x: number, z: number): number
	for layer = #hills.rises, 1, -1 do
		for _, outline in hills.rises[layer] do
			if MapRules.inPolygon(outline, x, z) then
				return layer
			end
		end
	end
	return 0
end

-- Height of a rise's top at a point: the tall pillar has its own heights.
function MapRules.riseHeight(map: any, layer: number, x: number, z: number): number
	local config = map.Hills
	local pillar = config.pillar
	if (x - pillar.x) ^ 2 + (z - pillar.z) ^ 2 <= pillar.radius ^ 2 then
		return pillar.heights[layer]
	end
	return config.riseHeights[layer]
end

-- A point's place on the bottom left hill: distance along its length and
-- across it from the middle, and whether it is on the hill.
function MapRules.ridgeOffset(hills: any, x: number, z: number): (boolean, number, number)
	local ridge = hills.ridge
	local rx, rz = x - ridge.x, z - ridge.z
	local along = rx * ridge.dx + rz * ridge.dz
	local across = -rx * ridge.dz + rz * ridge.dx
	local inside = math.abs(along) <= ridge.length / 2 and math.abs(across) <= ridge.width / 2
	return inside, along, across
end

-- Half the width of the bottom left hill's tunnel with its side walls
-- (the parts down the middle of the hill).
function MapRules.ridgeBandHalf(map: any): number
	return map.Hills.ridgeTunnelWidth / 2 + map.Hills.ridgeWallWidth
end

-- Is a point on the bottom left hill: inside its outline, or on its
-- tunnel and walls?
function MapRules.onFirstHill(map: any, hills: any, x: number, z: number): boolean
	if MapRules.inPolygon(map.Hills.firstHill.outline, x, z) then
		return true
	end
	local _, along, across = MapRules.ridgeOffset(hills, x, z)
	return math.abs(along) <= hills.ridge.length / 2
		and math.abs(across) <= MapRules.ridgeBandHalf(map)
end

-- The pieces of each ramp up to the First Rise: a lower slope, a flat
-- ledge and an upper slope, each turned a little from the others. The
-- ramp runs `rampExtend` studs further out into the ground than drawn
-- (`firstHill.rampExtend` for the bottom left hill's ramps).
-- Each piece: middle (x, z), uphill direction (ax, az), length, width,
-- and its height at the low and high ends.
local sectionCache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

function MapRules.rampSections(map: any, hills: any): { { [string]: number } }
	local cached = sectionCache[hills]
	if cached and cached.map == map then
		return cached.sections
	end
	local config = map.Hills
	local rise = config.riseHeights[1]
	local ledge = config.rampLedgeHeight
	local split = config.rampSplit
	local sections = {}
	local ramps = {}
	for _, ramp in hills.ramps do
		table.insert(ramps, { ramp = ramp, firstHill = 0, extend = config.rampExtend })
	end
	for _, ramp in config.firstHill.ramps do
		table.insert(ramps, { ramp = ramp, firstHill = 1, extend = config.firstHill.rampExtend })
	end
	for index, entry in ramps do
		local ramp = entry.ramp
		local h1, h2 = ramp.high[1], ramp.high[2]
		local l1, l2 = ramp.low[1], ramp.low[2]
		local hx, hz = (h1[1] + h2[1]) / 2, (h1[2] + h2[2]) / 2
		local lx, lz = (l1[1] + l2[1]) / 2, (l1[2] + l2[2]) / 2
		local drawn = math.sqrt((hx - lx) ^ 2 + (hz - lz) ^ 2)
		local ux, uz = (hx - lx) / drawn, (hz - lz) / drawn
		local width = math.sqrt((h2[1] - h1[1]) ^ 2 + (h2[2] - h1[2]) ^ 2)
		local total = drawn + entry.extend
		local startX, startZ = hx - ux * total, hz - uz * total
		local pieces = {
			{
				from = 0,
				to = split[1],
				low = 0,
				high = ledge,
				turn = 1,
				scale = 0.92,
				shift = 0.03,
			},
			{
				from = split[1],
				to = split[2],
				low = ledge,
				high = ledge,
				turn = 0,
				scale = 0.96,
				shift = 0,
			},
			{ from = split[2], to = 1, low = ledge, high = rise, turn = -1, scale = 1, shift = 0 },
		}
		for _, piece in pieces do
			local angle = math.rad(config.rampTurnDegrees * piece.turn)
			local ax = ux * math.cos(angle) - uz * math.sin(angle)
			local az = ux * math.sin(angle) + uz * math.cos(angle)
			local middle = total * (piece.from + piece.to) / 2
			local side = width * piece.shift
			table.insert(sections, {
				x = startX + ux * middle - uz * side,
				z = startZ + uz * middle + ux * side,
				ax = ax,
				az = az,
				-- A little longer, so the pieces overlap with no gap.
				length = total * (piece.to - piece.from) + 1,
				width = width * piece.scale,
				low = piece.low,
				high = piece.high,
				ramp = index,
				firstHill = entry.firstHill,
			})
		end
	end
	sectionCache[hills] = { map = map, sections = sections }
	return sections
end

-- Height of the ramps at a point (the highest piece there), or nil when
-- the point isn't on a ramp.
function MapRules.rampAt(map: any, hills: any, x: number, z: number): number?
	local best = nil
	for _, section in MapRules.rampSections(map, hills) do
		local rx, rz = x - section.x, z - section.z
		local along = rx * section.ax + rz * section.az
		local across = -rx * section.az + rz * section.ax
		if math.abs(along) <= section.length / 2 and math.abs(across) <= section.width / 2 then
			local share = along / section.length + 0.5
			local height = section.low + (section.high - section.low) * share
			best = if best then math.max(best, height) else height
		end
	end
	return best
end

function MapRules.inCave(hills: any, x: number, z: number): boolean
	for _, outline in hills.caveRooms do
		if MapRules.inPolygon(outline, x, z) then
			return true
		end
	end
	return false
end

-- Is a point in a tunnel (or the cave, or the tunnel through the bottom
-- left hill)? Tunnel mouths outside the rock count too.
function MapRules.inTunnel(map: any, hills: any, x: number, z: number): boolean
	for _, outline in hills.tunnels do
		if MapRules.inPolygon(outline, x, z) then
			return true
		end
	end
	if MapRules.inCave(hills, x, z) then
		return true
	end
	local onRidge, _, across = MapRules.ridgeOffset(hills, x, z)
	return onRidge and math.abs(across) <= map.Hills.ridgeTunnelWidth / 2
end

-- The invisible walls across the tunnel mouths: the middle of each, the way
-- it runs (dx, dz) and how wide it is.
function MapRules.tunnelWalls(
	map: any,
	hills: any
): { { x: number, z: number, dx: number, dz: number, width: number } }
	local walls = {}
	for _, mouth in map.Hills.tunnelMouths do
		local a, b = mouth[1], mouth[2]
		local x, z = b[1] - a[1], b[2] - a[2]
		local width = math.sqrt(x * x + z * z)
		table.insert(walls, {
			x = (a[1] + b[1]) / 2,
			z = (a[2] + b[2]) / 2,
			dx = x / width,
			dz = z / width,
			width = width,
		})
	end
	-- Just inside both ends of the straight tunnel.
	local ridge = hills.ridge
	local along = (ridge.length - map.Hills.tunnelWallThickness) / 2
	for _, side in { -1, 1 } do
		table.insert(walls, {
			x = ridge.x + side * along * ridge.dx,
			z = ridge.z + side * along * ridge.dz,
			dx = -ridge.dz,
			dz = ridge.dx,
			width = map.Hills.ridgeTunnelWidth,
		})
	end
	return walls
end

-- Where a plant at (x, z) in a tunnel or the cave gets out: walks the
-- tunnel outward in a grid of `tunnelExitStep` squares to the nearest
-- open ground (not tunnel, no rock or ramp, not river), then goes
-- `tunnelExitMargin` further the same way if that is open too. Returns
-- nil when (x, z) isn't in a tunnel or no way out is found.
function MapRules.tunnelExit(map: any, hills: any, x: number, z: number): (number?, number?)
	if not MapRules.inTunnel(map, hills, x, z) then
		return nil, nil
	end
	local config = map.Hills
	local step = config.tunnelExitStep
	local limit = math.ceil(config.tunnelExitReach / step)
	local function open(px: number, pz: number): boolean
		return not MapRules.inTunnel(map, hills, px, pz)
			and MapRules.hillsHeight(map, hills, px, pz) == 0
			and not MapRules.inRiver(map, px, pz)
	end
	local seen = { ["0,0"] = true }
	local queue = { { 0, 0 } }
	local head = 1
	while head <= #queue do
		local i, j = queue[head][1], queue[head][2]
		head += 1
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local ni, nj = i + d[1], j + d[2]
			local key = `{ni},{nj}`
			if not seen[key] and math.abs(ni) <= limit and math.abs(nj) <= limit then
				seen[key] = true
				local px, pz = x + ni * step, z + nj * step
				if open(px, pz) then
					local fx = px + d[1] * config.tunnelExitMargin
					local fz = pz + d[2] * config.tunnelExitMargin
					if open(fx, fz) then
						return fx, fz
					end
					return px, pz
				elseif MapRules.inTunnel(map, hills, px, pz) then
					table.insert(queue, { ni, nj })
				end
			end
		end
	end
	return nil, nil
end

-- The terrain rock at a point on a rise: from `bottom` to `top` above the
-- ground, and the rise. Over a tunnel or the cave the rock starts above
-- the arched roof (bottom > 0), and may be empty when the roof parts reach
-- the top. Ramps are parts, so no rock there. The bottom left hill is
-- First Rise rock, except near its tunnel, which is parts: no terrain cell
-- (`terrainCell` square, middle at x, z) reaches into the tunnel, and the
-- walls cover up to the nearest rock.
function MapRules.hillsRock(map: any, hills: any, x: number, z: number): (number, number, number)
	if MapRules.rampAt(map, hills, x, z) ~= nil then
		return 0, 0, 0
	end
	local config = map.Hills
	local ridge = hills.ridge
	local _, along, across = MapRules.ridgeOffset(hills, x, z)
	local cellReach = config.terrainCell / 2 * (math.abs(ridge.dx) + math.abs(ridge.dz))
	if
		math.abs(along) <= ridge.length / 2 + cellReach
		and math.abs(across) < MapRules.ridgeBandHalf(map) - cellReach
	then
		return 0, 0, 0
	end
	if MapRules.inPolygon(config.firstHill.outline, x, z) then
		return 0, config.riseHeights[1], 1
	end
	local layer = MapRules.hillsLayer(hills, x, z)
	if layer == 0 then
		return 0, 0, 0
	end
	local top = MapRules.riseHeight(map, layer, x, z)
	if MapRules.inCave(hills, x, z) then
		return config.caveRockBottom, math.max(top, config.caveRockTop), layer
	end
	for _, outline in hills.tunnels do
		if MapRules.inPolygon(outline, x, z) then
			return config.tunnelRockBottom, math.max(top, config.tunnelRockBottom), layer
		end
	end
	return 0, top, layer
end

-- The Hills on a grid of terrain cells (`terrainCell` studs): cells[j][i]
-- is { bottom, top, layer } (from `hillsRock`) for the cell whose middle
-- is x = (i - 0.5) * cell, z = -(j - 0.5) * cell.
function MapRules.hillsGrid(map: any, hills: any): { { { number } } }
	local cell = map.Hills.terrainCell
	local count = math.ceil(map.halfSize / cell)
	local rows = {}
	for j = 1, count do
		local row = {}
		for i = 1, count do
			local bottom, top, layer =
				MapRules.hillsRock(map, hills, (i - 0.5) * cell, -(j - 0.5) * cell)
			row[i] = { bottom, top, layer }
		end
		rows[j] = row
	end
	return rows
end

-- Distance from a point to the nearest cell of the grid that passes
-- `isSolid(entry)`, looking no further than `reach` (returns `reach` when
-- none is closer). Off the grid counts as solid when `edgeSolid`.
function MapRules.distanceToCells(
	map: any,
	grid: { { { number } } },
	x: number,
	z: number,
	reach: number,
	isSolid: ({ number }) -> boolean,
	edgeSolid: boolean
): number
	local cell = map.Hills.terrainCell
	local count = #grid
	local ci, cj = math.floor(x / cell) + 1, math.floor(-z / cell) + 1
	local span = math.ceil(reach / cell) + 1
	local best = reach
	for j = cj - span, cj + span do
		for i = ci - span, ci + span do
			local solid
			if i < 1 or j < 1 or i > count or j > count then
				solid = edgeSolid
			else
				solid = isSolid(grid[j][i])
			end
			if solid then
				-- Distance to the cell's square.
				local x0, x1 = (i - 1) * cell, i * cell
				local z0, z1 = -j * cell, -(j - 1) * cell
				local dx = math.max(x0 - x, 0, x - x1)
				local dz = math.max(z0 - z, 0, z - z1)
				best = math.min(best, math.sqrt(dx * dx + dz * dz))
			end
		end
	end
	return best
end

-- A cell of solid rock from the ground up (a tunnel or cave wall).
function MapRules.isWallCell(entry: { number }): boolean
	return entry[2] > 0 and entry[1] == 0
end

-- Height of an arched roof `distance` studs from the nearest wall: `wall`
-- at the wall, rising in a quarter circle to `clearance` at `reach`.
function MapRules.archHeight(
	wall: number,
	clearance: number,
	reach: number,
	distance: number
): number
	local share = math.clamp(distance / reach, 0, 1)
	return wall + (clearance - wall) * math.sqrt(1 - (1 - share) ^ 2)
end

-- Height of the walkable surface above the ground at a point.
function MapRules.hillsHeight(map: any, hills: any, x: number, z: number): number
	local ramp = MapRules.rampAt(map, hills, x, z)
	if ramp then
		return ramp
	end
	if MapRules.onFirstHill(map, hills, x, z) then
		return map.Hills.riseHeights[1]
	end
	local _, top = MapRules.hillsRock(map, hills, x, z)
	return top
end

-- Width of the sand at the foot of the cliffs near a point: wanders
-- between the min and max width so it isn't an even strip.
function MapRules.cliffSandWidth(map: any, x: number, z: number): number
	local config = map.Hills
	local wave = math.sin(x * 0.11 + z * 0.05) * math.sin(z * 0.13 - x * 0.04 + 1.7)
	local share = 0.5 + 0.5 * wave
	return config.cliffSandMinWidth + (config.cliffSandMaxWidth - config.cliffSandMinWidth) * share
end

-- Where the eye pairs go on the Hills cliff cave's back wall
-- (Map.Hills.cave): `eyePairs` spots { along, up, width }, `along` across
-- the opening from its middle and `up` above the floor, inside the opening
-- by `eyeMargin`, not overlapping (each pair is `width` across and a third
-- of that tall, kept `eyeGap` apart). Fewer if they don't fit.
function MapRules.caveEyeSpots(cave: any, random: () -> number): { { number } }
	local spots = {}
	local tries = 0
	while #spots < cave.eyePairs and tries < cave.eyePairs * 200 do
		tries += 1
		local width = cave.eyeMinWidth + random() * (cave.eyeMaxWidth - cave.eyeMinWidth)
		local height = width / 3
		local halfAcross = cave.mouthWidth / 2 - cave.eyeMargin - width / 2
		local low = cave.eyeMargin + height / 2
		local high = cave.mouthHeight - cave.eyeMargin - height / 2
		local along = (random() * 2 - 1) * halfAcross
		local up = low + random() * (high - low)
		local clear = true
		for _, other in spots do
			local apartX = math.abs(along - other[1]) - (width + other[3]) / 2
			local apartY = math.abs(up - other[2]) - (height + other[3] / 3) / 2
			if apartX < cave.eyeGap and apartY < cave.eyeGap then
				clear = false
				break
			end
		end
		if clear then
			table.insert(spots, { along, up, width })
		end
	end
	return spots
end

-- The cave's eye pair that lights next: a random one of `count` that is
-- neither lit (`lit[index]` set) nor `last` (the one that just went
-- dark), or nil if there is none.
function MapRules.nextCaveEye(
	count: number,
	lit: { [number]: any },
	last: number?,
	random: () -> number
): number?
	local dark = {}
	for index = 1, count do
		if lit[index] == nil and index ~= last then
			table.insert(dark, index)
		end
	end
	if #dark == 0 then
		return nil
	end
	return dark[math.min(#dark, 1 + math.floor(random() * #dark))]
end

-- Where the cave lanterns go: `caveLanternsPerWall` on each of the
-- cave's two long walls, spread along its length. Each spot is the face of
-- the wall (the edge of the first solid terrain cell, from `grid`) and the
-- direction facing into the cave: { x, z, nx, nz }.
function MapRules.caveLanternSpots(map: any, hills: any, grid: { { { number } } }): { { number } }
	local config = map.Hills
	local cell = config.terrainCell
	local count = #grid
	local spots = {}
	local function wallAt(x: number, z: number): boolean
		local i, j = math.floor(x / cell) + 1, math.floor(-z / cell) + 1
		if i < 1 or j < 1 or i > count or j > count then
			return true
		end
		return MapRules.isWallCell(grid[j][i])
	end
	for _, room in hills.caveRooms do
		-- Middle and long direction of the cave (from its corners).
		local cx, cz = 0, 0
		for _, corner in room do
			cx += corner[1] / #room
			cz += corner[2] / #room
		end
		local sxx, sxz, szz = 0, 0, 0
		for _, corner in room do
			local dx, dz = corner[1] - cx, corner[2] - cz
			sxx += dx * dx
			sxz += dx * dz
			szz += dz * dz
		end
		local angle = 0.5 * math.atan2(2 * sxz, sxx - szz)
		local ax, az = math.cos(angle), math.sin(angle)
		local low, high = math.huge, -math.huge
		for _, corner in room do
			local along = (corner[1] - cx) * ax + (corner[2] - cz) * az
			low, high = math.min(low, along), math.max(high, along)
		end
		local perWall = config.caveLanternsPerWall
		for _, side in { -1, 1 } do
			-- Across the cave: (-az, ax) one way, (az, -ax) the other.
			local px, pz = -az * side, ax * side
			for n = 1, perWall do
				local along = low + (high - low) * n / (perWall + 1)
				local x, z = cx + ax * along, cz + az * along
				local travelled = 0
				while travelled < 60 and not wallAt(x + px * 0.25, z + pz * 0.25) do
					x, z = x + px * 0.25, z + pz * 0.25
					travelled += 0.25
				end
				if travelled < 60 then
					table.insert(spots, { x, z, -px, -pz })
				end
			end
		end
	end
	return spots
end

-- Which area a point is in, for creatures: "Water", "Marsh", "Tunnel",
-- "FirstRise", "ThirdRise" or "Land". Without `hills`, the Hills count as
-- land.
function MapRules.areaAt(map: any, x: number, z: number, hills: any?): string
	if MapRules.inRiver(map, x, z) then
		return "Water"
	end
	if MapRules.inMarsh(map, x, z) then
		return "Marsh"
	end
	if hills and x > 0 and z < 0 then
		if MapRules.inTunnel(map, hills, x, z) then
			return "Tunnel"
		end
		if
			MapRules.rampAt(map, hills, x, z) == nil and not MapRules.onFirstHill(map, hills, x, z)
		then
			local layer = MapRules.hillsLayer(hills, x, z)
			if layer == 1 then
				return "FirstRise"
			elseif layer == 3 then
				return "ThirdRise"
			end
		end
	end
	return "Land"
end

-- May a creature spawn in `area` when it belongs in `home` (from
-- `creatureArea`)? Land creatures may also spawn on the First Rise.
function MapRules.spawnAllowed(home: string, area: string): boolean
	if home == "Wet" then
		return area == "Water" or area == "Marsh"
	end
	return area == home or (home == "Land" and area == "FirstRise")
end

-- The creatures from `ids` that may visit another quarter: all but those
-- in `stayHome` (build 26C).
function MapRules.visitorIds(ids: { string }, stayHome: { [string]: boolean }): { string }
	local out = {}
	for _, id in ids do
		if not stayHome[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- Spawning with at least one of each (Wylie, build 26I): the ids in
-- `ids` (a quarter's own creatures) with none in `counts` (by id), in
-- the order of `ids`.
function MapRules.missingIds(ids: { string }, counts: { [string]: number }): { string }
	local out = {}
	for _, id in ids do
		if (counts[id] or 0) == 0 and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

-- The id with the most in `counts` (the first in `ids` order on a tie),
-- or nil when there are none.
function MapRules.mostCommonId(ids: { string }, counts: { [string]: number }): string?
	local best, most = nil, 0
	for _, id in ids do
		if (counts[id] or 0) > most then
			best, most = id, counts[id]
		end
	end
	for id, count in counts do
		if count > most then
			best, most = id, count
		end
	end
	return best
end

-- May a creature that belongs in `home` wander into `area`? As for
-- spawning, except tunnel creatures (bats) may wander out of the tunnels
-- onto the land and the First Rise.
function MapRules.creatureAllowed(home: string, area: string): boolean
	if home == "Tunnel" and (area == "Land" or area == "FirstRise") then
		return true
	end
	return MapRules.spawnAllowed(home, area)
end

-- The nearest spot to `x`, `z` where a creature that belongs in `home`
-- may be (see `creatureAllowed`): looked for in rings `step` studs apart,
-- out to `radius`, at `directions` spots a ring. Returns `x`, `z` when it
-- is allowed there already, and nil when nothing is found (build 26G: an
-- eel that a flee carried out of the water wriggles back to it).
function MapRules.nearestAllowedSpot(
	map: any,
	home: string,
	x: number,
	z: number,
	step: number,
	radius: number,
	directions: number,
	hills: any?
): (number?, number?)
	if MapRules.creatureAllowed(home, MapRules.areaAt(map, x, z, hills)) then
		return x, z
	end
	local distance = step
	while distance <= radius do
		for index = 0, directions - 1 do
			local angle = index / directions * math.pi * 2
			local sx, sz = x + math.cos(angle) * distance, z + math.sin(angle) * distance
			if MapRules.creatureAllowed(home, MapRules.areaAt(map, sx, sz, hills)) then
				return sx, sz
			end
		end
		distance += step
	end
	return nil, nil
end

-- Where the grass clumps stand in a hiding grass `circle` ({ x, z,
-- radius }): a staggered grid `clumpSpacing` apart, each spot moved up to
-- `clumpSpread` by `random` (0 to 1), none closer than `clumpEdgeMargin` to
-- the edge. Returns a list of { x, z }.
function MapRules.grassClumpSpots(map: any, circle: any, random: () -> number): { { number } }
	local grass = map.HidingGrass
	local spacing = grass.clumpSpacing
	local spread = grass.clumpSpread
	local limit = circle.radius - grass.clumpEdgeMargin
	local spots = {}
	local row = 0
	local across = -circle.radius
	while across <= circle.radius do
		local along = -circle.radius + (if row % 2 == 0 then 0 else spacing / 2)
		while along <= circle.radius do
			local dx = along + (random() * 2 - 1) * spread
			local dz = across + (random() * 2 - 1) * spread
			if dx * dx + dz * dz <= limit * limit then
				table.insert(spots, { circle.x + dx, circle.z + dz })
			end
			along += spacing
		end
		across += spacing * 0.87
		row += 1
	end
	return spots
end

-- Whether the Grassland's terrain grass may cover (x, z): everywhere but
-- the cow pens (the safe field is the builder's to skip).
function MapRules.grasslandGrassGround(map: any, x: number, z: number): boolean
	local land = map.Grassland
	for _, field in land.cowFields do
		local half = field.size / 2 + land.groundPenMargin
		if math.abs(x - field.x) <= half and math.abs(z - field.z) <= half then
			return false
		end
	end
	return true
end

-- Which side of cow pen `field` ({ x, z, size }) faces the middle of the
-- map: "x" or "z" (the axis the side is across) and -1 or 1 (which end).
function MapRules.penGateSide(field: any): (string, number)
	if math.abs(field.x) >= math.abs(field.z) then
		return "x", if field.x > 0 then -1 else 1
	end
	return "z", if field.z > 0 then -1 else 1
end

-- The straight fence runs round cow pen `field`, leaving a `gateWidth` gap
-- in the middle of the side facing the map's middle. Each run is
-- { x0, z0, x1, z1 }. Also returns the gate's middle { x, z } and whether
-- the gate runs along the x axis.
function MapRules.penFenceRuns(field: any, gateWidth: number): ({ { number } }, { number }, boolean)
	local half = field.size / 2
	local x0, x1, z0, z1 = field.x - half, field.x + half, field.z - half, field.z + half
	local axis, sign = MapRules.penGateSide(field)
	local runs = {}
	local gate, alongX
	-- Sides at z = z0 and z = z1 run along x; sides at x = x0 and x1 along z.
	for _, side in { { "z", z0, -1 }, { "z", z1, 1 }, { "x", x0, -1 }, { "x", x1, 1 } } do
		local across, at, end_ = side[1], side[2], side[3]
		local gap = across == axis and end_ == sign
		if across == "z" then
			if gap then
				local g0, g1 = field.x - gateWidth / 2, field.x + gateWidth / 2
				table.insert(runs, { x0, at, g0, at })
				table.insert(runs, { g1, at, x1, at })
				gate, alongX = { field.x, at }, true
			else
				table.insert(runs, { x0, at, x1, at })
			end
		else
			if gap then
				local g0, g1 = field.z - gateWidth / 2, field.z + gateWidth / 2
				table.insert(runs, { at, z0, at, g0 })
				table.insert(runs, { at, g1, at, z1 })
				gate, alongX = { at, field.z }, false
			else
				table.insert(runs, { at, z0, at, z1 })
			end
		end
	end
	return runs, gate, alongX
end

-- Fence `runs` ({ x0, z0, x1, z1 } each) with a gap `halfGap` each way
-- along the run from (x, z), for any run that (x, z) lies on (within
-- `near` studs). Other runs come back as they are.
function MapRules.fenceRunsWithGap(
	runs: { { number } },
	x: number,
	z: number,
	halfGap: number,
	near: number
): { { number } }
	local out = {}
	for _, run in runs do
		local x0, z0, x1, z1 = run[1], run[2], run[3], run[4]
		local dx, dz = x1 - x0, z1 - z0
		local length = math.sqrt(dx * dx + dz * dz)
		local along = if length > 0 then ((x - x0) * dx + (z - z0) * dz) / length else 0
		local off = if length > 0
			then math.abs((x - x0) * dz - (z - z0) * dx) / length
			else math.huge
		if off > near or along < -near or along > length + near then
			table.insert(out, run)
		else
			local ux, uz = dx / length, dz / length
			local a, b = along - halfGap, along + halfGap
			if a > 0 then
				table.insert(out, { x0, z0, x0 + ux * a, z0 + uz * a })
			end
			if b < length then
				table.insert(out, { x0 + ux * b, z0 + uz * b, x1, z1 })
			end
		end
	end
	return out
end

-- The pen fence height scale that puts the top of its top rail `top`
-- studs above the flat ground. In MapBuilder's penFenceRun, at scale u a
-- rail at model height h sits at h*u + (groundShow + postHeight*u)/2 -
-- beamMiddle*u, and is railThick*u tall.
function MapRules.fenceScaleForTop(
	top: number,
	groundShow: number,
	postHeight: number,
	beamMiddle: number,
	topRail: number,
	railThick: number
): number
	return (top - groundShow / 2) / (topRail + postHeight / 2 - beamMiddle + railThick / 2)
end

-- Strips that fill a half oval `depth` deep and `halfWidth` each way:
-- `count` strips side by side, each { middle along, length out }.
function MapRules.halfOvalStrips(depth: number, halfWidth: number, count: number): { { number } }
	local strips = {}
	local width = 2 * halfWidth / count
	for i = 1, count do
		local along = -halfWidth + (i - 0.5) * width
		local u = along / halfWidth
		table.insert(strips, { along, depth * math.sqrt(math.max(0, 1 - u * u)) })
	end
	return strips
end

-- The cow pen (from `map.Grassland.cowFields`) that (x, z) is in, grown by
-- `margin` studs, or nil.
function MapRules.cowPenAt(map: any, x: number, z: number, margin: number?): any
	local grow = margin or 0
	for _, field in map.Grassland.cowFields do
		local half = field.size / 2 + grow
		if math.abs(x - field.x) <= half and math.abs(z - field.z) <= half then
			return field
		end
	end
	return nil
end

-- The gate of cow pen `field`: the middle of its gap { x, z }, the way out
-- of the pen through it (a unit { x, z }, across the fence) and the way
-- along the fence { x, z } (see MapRules.penGateSide).
function MapRules.penGate(field: any): ({ number }, { number }, { number })
	local axis, sign = MapRules.penGateSide(field)
	local half = field.size / 2
	if axis == "x" then
		return { field.x + sign * half, field.z }, { sign, 0 }, { 0, 1 }
	end
	return { field.x, field.z + sign * half }, { 0, sign }, { 1, 0 }
end

-- Which way (1 or -1) a pen gate hinged at its `along` end turns about
-- up (Roblox's CFrame.Angles(0, angle, 0), which takes +x towards -z) to
-- swing into the pen, away from `out` (MapRules.penGate).
function MapRules.gateSwingSign(along: { number }, out: { number }): number
	-- The free end, a quarter turn on: (x, z) becomes (z, -x).
	local x, z = along[2], -along[1]
	return if x * -out[1] + z * -out[2] > 0 then 1 else -1
end

-- How far (degrees, 0 shut) a pen gate is swung into its pen at server
-- time `now`, from the times a cow opened it (`openAt`) and it was let
-- go (`shutAt`), either nil if never (build 26Q). Opening eases in and out
-- over `fence.gateOpenSeconds` to `gateOpenDegrees`; shutting speeds up
-- (like a spring) over `gateShutSeconds`, then bounces `gateBounceDegrees`
-- back out over `gateBounceSeconds`.
function MapRules.gateSwing(now: number, openAt: any, shutAt: any, fence: any): number
	local full = fence.gateOpenDegrees
	local function opened(t: number): number
		local f = math.clamp(t / fence.gateOpenSeconds, 0, 1)
		return full * f * f * (3 - 2 * f)
	end
	if type(openAt) == "number" and (type(shutAt) ~= "number" or shutAt < openAt) then
		return opened(now - openAt)
	end
	if type(shutAt) ~= "number" then
		return 0
	end
	local from = if type(openAt) == "number" then opened(shutAt - openAt) else full
	local t = now - shutAt
	if t < 0 then
		return from
	end
	if t < fence.gateShutSeconds then
		return from * (1 - (t / fence.gateShutSeconds) ^ 2)
	end
	t -= fence.gateShutSeconds
	if t < fence.gateBounceSeconds then
		return fence.gateBounceDegrees * math.sin(math.pi * t / fence.gateBounceSeconds)
	end
	return 0
end

-- What a cow walking home goes round (build 26Q, Wylie: avoid the hay
-- bales): each hay bale row, the potting shed, both pens and the safe
-- field, as boxes { x, z, half along, half across, along x, along z }
-- grown by `margin` studs.
function MapRules.cowObstacles(map: any, margin: number): { { number } }
	local land = map.Grassland
	local boxes = {}
	for _, row in land.hayBales.rows do
		local turn = math.rad(row.angle)
		table.insert(boxes, {
			row.x,
			row.z,
			row.length / 2 + margin,
			row.width / 2 + margin,
			math.cos(turn),
			math.sin(turn),
		})
	end
	local shed = land.shed
	table.insert(boxes, {
		(shed.x0 + shed.x1) / 2,
		(shed.z0 + shed.z1) / 2,
		(shed.x1 - shed.x0) / 2 + margin,
		(shed.z1 - shed.z0) / 2 + margin,
		1,
		0,
	})
	for _, field in land.cowFields do
		local half = field.size / 2 + margin
		table.insert(boxes, { field.x, field.z, half, half, 1, 0 })
	end
	local radius = map.Field.radius + margin
	table.insert(boxes, { 0, 0, radius, radius, 1, 0 })
	return boxes
end

-- (x, z) in `box` (MapRules.cowObstacles) as { along, across } from its middle.
local function inBox(box: { number }, x: number, z: number): (number, number)
	local dx, dz = x - box[1], z - box[2]
	return dx * box[5] + dz * box[6], -dx * box[6] + dz * box[5]
end

-- Whether the straight walk from (x0, z0) to (x1, z1) goes through the
-- inside of `box` (touching its edge is fine).
function MapRules.crossesBox(
	box: { number },
	x0: number,
	z0: number,
	x1: number,
	z1: number
): boolean
	local a0, c0 = inBox(box, x0, z0)
	local a1, c1 = inBox(box, x1, z1)
	local lo, hi = 0, 1
	for _, pair in { { a0, a1 - a0, box[3] }, { c0, c1 - c0, box[4] } } do
		local start, change, half = pair[1], pair[2], pair[3] - 1e-6
		if math.abs(change) < 1e-9 then
			if math.abs(start) >= half then
				return false
			end
		else
			local t0, t1 = (-half - start) / change, (half - start) / change
			if t0 > t1 then
				t0, t1 = t1, t0
			end
			lo, hi = math.max(lo, t0), math.min(hi, t1)
			if lo >= hi then
				return false
			end
		end
	end
	return true
end

-- Whether (x, z) is inside `box`.
function MapRules.inBox(box: { number }, x: number, z: number): boolean
	local a, c = inBox(box, x, z)
	return math.abs(a) < box[3] and math.abs(c) < box[4]
end

-- The way home for a cow tossed out of pen `field` (build 26Q, Wylie):
-- from (x, z) the shortest way round `boxes` (MapRules.cowObstacles) to
-- `approach` studs outside the gate, then through the gate to `inside`
-- studs into the pen. Returns the points to walk to, in order ({ x, z }
-- each, not counting the start). A start inside a box (a cow landed next
-- to its pen, inside the margin) first steps straight out of it the
-- shortest way (build 26R, Wylie: round the pen, not through it); a gate
-- spot inside a box doesn't count that box for walks to it.
function MapRules.cowHomePath(
	boxes: { { number } },
	x: number,
	z: number,
	field: any,
	approach: number,
	inside: number,
	cornerGap: number
): { { number } }
	local gate, out = MapRules.penGate(field)
	local goal = { gate[1] + out[1] * approach, gate[2] + out[2] * approach }
	-- Step out of any box the start is in (a few times, for overlaps).
	local escape = {}
	for _ = 1, 4 do
		local within = nil
		for _, box in boxes do
			if MapRules.inBox(box, x, z) then
				within = box
				break
			end
		end
		if within == nil then
			break
		end
		local a, c = inBox(within, x, z)
		if within[3] - math.abs(a) <= within[4] - math.abs(c) then
			a = (if a >= 0 then 1 else -1) * (within[3] + cornerGap)
		else
			c = (if c >= 0 then 1 else -1) * (within[4] + cornerGap)
		end
		x = within[1] + a * within[5] - c * within[6]
		z = within[2] + a * within[6] + c * within[5]
		table.insert(escape, { x, z })
	end
	-- Points: the start, the goal and every box corner (just outside it).
	local points = { { x, z }, goal }
	for _, box in boxes do
		for _, s in { { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } } do
			local a, c = s[1] * (box[3] + cornerGap), s[2] * (box[4] + cornerGap)
			table.insert(
				points,
				{ box[1] + a * box[5] - c * box[6], box[2] + a * box[6] + c * box[5] }
			)
		end
	end
	local function clear(i: number, j: number): boolean
		local p, q = points[i], points[j]
		for _, box in boxes do
			local skip = (i == 2 and MapRules.inBox(box, p[1], p[2]))
				or (j == 2 and MapRules.inBox(box, q[1], q[2]))
			if not skip and MapRules.crossesBox(box, p[1], p[2], q[1], q[2]) then
				return false
			end
		end
		return true
	end
	-- Shortest way from the start (1) to the goal (2) through clear walks.
	local count = #points
	local best, from, done = {}, {}, {}
	for i = 1, count do
		best[i] = math.huge
	end
	best[1] = 0
	while true do
		local i, low = nil, math.huge
		for k = 1, count do
			if not done[k] and best[k] < low then
				i, low = k, best[k]
			end
		end
		if i == nil or i == 2 then
			break
		end
		done[i] = true
		for k = 1, count do
			if not done[k] then
				local length =
					math.sqrt((points[k][1] - points[i][1]) ^ 2 + (points[k][2] - points[i][2]) ^ 2)
				if low + length < best[k] and clear(i, k) then
					best[k], from[k] = low + length, i
				end
			end
		end
	end
	local path = escape
	if best[2] < math.huge then
		local k = 2
		local way = {}
		while k ~= 1 do
			table.insert(way, 1, points[k])
			k = from[k]
		end
		for _, point in way do
			table.insert(path, point)
		end
	else
		-- No clear way: straight to the gate.
		table.insert(path, goal)
	end
	table.insert(path, { gate[1], gate[2] })
	table.insert(path, { gate[1] - out[1] * inside, gate[2] - out[2] * inside })
	return path
end

-- Where each hay bale goes: for every row rectangle in `hay`, its
-- `stacksPerRow` stacks spread along the length, each laid out as
-- `hay.stack`. Returns a list of { x, y, z, angle } (y is the bale's
-- middle above the ground; angle in degrees like the row's, the way the
-- bale's long side points).
function MapRules.hayBaleSpots(hay: any): { { number } }
	local spots = {}
	local high = hay.baleSize[3]
	for _, row in hay.rows do
		local turn = math.rad(row.angle)
		local ax, az = math.cos(turn), math.sin(turn)
		-- Across the row: the length direction turned a quarter.
		local cx, cz = -az, ax
		local gap = row.length / hay.stacksPerRow
		for stack = 1, hay.stacksPerRow do
			local along = -row.length / 2 + gap * (stack - 0.5)
			local pile = hay.piles[(stack - 1) % #hay.piles + 1]
			local spin = math.rad(pile.spin)
			-- Forward: out of line, on the side of the row nearer the middle.
			local towardsMiddle = if cx * -row.x + cz * -row.z >= 0 then 1 else -1
			local forward = (pile.forward or 0) * towardsMiddle
			for _, bale in hay.stack do
				local a, c, baleTurn = bale.along, bale.across, bale.turn
				if pile.flip then
					c, baleTurn = -c, -baleTurn
				end
				-- Clockwise from above: along turns towards across.
				a, c =
					a * math.cos(spin) - c * math.sin(spin), a * math.sin(spin) + c * math.cos(spin)
				a += along
				c += forward
				table.insert(spots, {
					row.x + ax * a + cx * c,
					high * (bale.layer + 0.5),
					row.z + az * a + cz * c,
					row.angle + pile.spin - baleTurn,
				})
			end
		end
	end
	return spots
end

-- Whether (x, z) is inside the potting shed's walls.
function MapRules.inShed(map: any, x: number, z: number): boolean
	local shed = map.Grassland.shed
	return x > shed.x0 and x < shed.x1 and z > shed.z0 and z < shed.z1
end

-- Where a plant inside the shed is put out: `exitMargin` studs outside the
-- nearer end doorway. nil when (x, z) isn't in the shed.
function MapRules.shedExit(map: any, x: number, z: number): (number?, number?)
	if not MapRules.inShed(map, x, z) then
		return nil, nil
	end
	local shed = map.Grassland.shed
	local middleZ = (shed.z0 + shed.z1) / 2
	if x - shed.x0 <= shed.x1 - x then
		return shed.x0 - shed.exitMargin, middleZ
	end
	return shed.x1 + shed.exitMargin, middleZ
end

function MapRules.inHidingGrass(map: any, x: number, z: number): boolean
	for _, list in { map.HidingGrass.circles, map.Grassland.grassCircles } do
		for _, circle in list do
			if (x - circle.x) ^ 2 + (z - circle.z) ^ 2 <= circle.radius ^ 2 then
				return true
			end
		end
	end
	return false
end

-- Whether terrain grass stays off (x, z): in or near the river, or in or
-- near a hiding grass patch, so it doesn't cover either.
function MapRules.keepGrassGroundOff(map: any, x: number, z: number): boolean
	local river = map.River
	local distance = MapRules.closestOnLine(river.centreLine, x, z)
	if distance <= river.width / 2 + river.groundRiverMargin then
		return true
	end
	if MapRules.inPolygon(map.Marsh.outline, x, z) then
		return true
	end
	local outline = map.Marsh.outline
	local closed = table.clone(outline)
	table.insert(closed, outline[1])
	if MapRules.closestOnLine(closed, x, z) <= river.groundMarshMargin then
		return true
	end
	return false
end

-- Where the water lily for pad `index` of `layout` grows: beside the pad
-- (radius `padRadius`), out of eight directions the one furthest from the
-- other pads, keeping to the marsh where it can.
function MapRules.lilyFlowerSpot(
	map: any,
	layout: { { number } },
	index: number,
	padRadius: number
): (number, number)
	local pads = map.LilyPads
	local pad = layout[index]
	local reach = padRadius + pads.flowerOffset
	local bestX, bestZ, bestScore = pad[1] + reach, pad[2], -math.huge
	for step = 0, 7 do
		local angle = step * math.pi / 4
		local x = pad[1] + math.cos(angle) * reach
		local z = pad[2] + math.sin(angle) * reach
		local clearance = math.huge
		for other, spot in layout do
			if other ~= index then
				clearance = math.min(clearance, math.sqrt((spot[1] - x) ^ 2 + (spot[2] - z) ^ 2))
			end
		end
		local score = clearance + (MapRules.inMarsh(map, x, z) and 1000 or 0)
		if score > bestScore then
			bestX, bestZ, bestScore = x, z, score
		end
	end
	return bestX, bestZ
end

-- Where the reeds go along the river banks: a list of { x, z, count },
-- count 0 for a clump (the builder picks its size) and 1 for a single
-- reed. The same every time.
function MapRules.riverReedSpots(map: any): { { number } }
	local reeds = map.RiverReeds
	local river = map.River
	local line = river.centreLine
	local seed = reeds.layoutSeed
	local function random(): number
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local limit = map.halfSize - map.edgeMargin
	local crossings = {
		{ map.MoonBridge.x, map.MoonBridge.z, map.MoonBridge.width / 2 },
		{ map.RopeBridge.x, map.RopeBridge.z, map.RopeBridge.width / 2 },
		{ map.Ford.x, map.Ford.z, map.Ford.rows * map.Ford.spacing },
	}
	local function clear(x: number, z: number): boolean
		if math.abs(x) > limit or math.abs(z) > limit then
			return false
		end
		-- The far banks are the Hills' and the Forest's edges.
		if MapRules.territoryAt(map, x, z) == "Field" then
			return false
		end
		local pathDistance = MapRules.closestOnLine(map.Path.centreLine, x, z)
		if pathDistance <= map.Path.width / 2 + reeds.crossingClear then
			return false
		end
		for _, crossing in crossings do
			-- Distance along the river from the crossing's middle line.
			local _, dx, dz = MapRules.closestOnLine(line, crossing[1], crossing[2])
			local along = math.abs((x - crossing[1]) * dx + (z - crossing[2]) * dz)
			local across = math.abs((x - crossing[1]) * dz - (z - crossing[2]) * dx)
			if along <= crossing[3] + reeds.crossingClear and across <= river.width then
				return false
			end
		end
		return true
	end
	local spots = {}
	local function place(distance: number, side: number, count: number)
		-- Walk `distance` along the line to find the point and direction.
		local left = distance
		for i = 1, #line - 1 do
			local ax, az = line[i][1], line[i][2]
			local sx, sz = line[i + 1][1] - ax, line[i + 1][2] - az
			local length = math.sqrt(sx * sx + sz * sz)
			if left <= length then
				local dx, dz = sx / length, sz / length
				local out = river.width / 2
					+ reeds.bankOffset[1]
					+ random() * (reeds.bankOffset[2] - reeds.bankOffset[1])
				local x = ax + dx * left - dz * side * out
				local z = az + dz * left + dx * side * out
				-- At a bend the far side of the line may be closer.
				local nearest = MapRules.closestOnLine(line, x, z)
				if nearest > river.width / 2 and clear(x, z) then
					table.insert(spots, { x, z, count })
				end
				return
			end
			left -= length
		end
	end
	local total = 0
	for i = 1, #line - 1 do
		total += math.sqrt((line[i + 1][1] - line[i][1]) ^ 2 + (line[i + 1][2] - line[i][2]) ^ 2)
	end
	for _, side in { -1, 1 } do
		local distance = reeds.clumpSpacing / 2
		while distance < total do
			place(distance + (random() * 2 - 1) * reeds.clumpJitter, side, 0)
			for _ = 1, reeds.singlesBetween do
				place(distance + random() * reeds.clumpSpacing, side, 1)
			end
			distance += reeds.clumpSpacing
		end
	end
	return spots
end

-- Where the path lights stand: `count` spots evenly spaced along the path
-- with one gap in from each end, on the side away from the marsh. Returns
-- a list of { x, z }.
function MapRules.pathLightSpots(map: any): { { number } }
	local lights = map.PathLights
	local line = map.Path.centreLine
	local total = 0
	for i = 1, #line - 1 do
		total += math.sqrt((line[i + 1][1] - line[i][1]) ^ 2 + (line[i + 1][2] - line[i][2]) ^ 2)
	end
	local out = map.Path.width / 2 + lights.edgeOffset
	local marsh = table.clone(map.Marsh.outline)
	table.insert(marsh, map.Marsh.outline[1])
	local spots = {}
	for n = 1, lights.count do
		local left = total * n / (lights.count + 1)
		for i = 1, #line - 1 do
			local ax, az = line[i][1], line[i][2]
			local sx, sz = line[i + 1][1] - ax, line[i + 1][2] - az
			local length = math.sqrt(sx * sx + sz * sz)
			if left <= length then
				local dx, dz = sx / length, sz / length
				local px, pz = ax + dx * left, az + dz * left
				local best, bestScore = nil, -math.huge
				for _, side in { -1, 1 } do
					local x, z = px - dz * side * out, pz + dx * side * out
					local score = MapRules.closestOnLine(marsh, x, z)
					if MapRules.inPolygon(map.Marsh.outline, x, z) then
						score = -score
					end
					if score > bestScore then
						best, bestScore = { x, z }, score
					end
				end
				table.insert(spots, best)
				break
			end
			left -= length
		end
	end
	return spots
end

-- How far a grass blade at (x, z) leans at time `now` (radians): a
-- gentle sway that moves across the grass like wind.
function MapRules.grassWave(map: any, now: number, x: number, z: number): number
	local grass = map.HidingGrass
	local turn = now / grass.waveSeconds + (x + z * 0.6) * grass.waveSpread
	return math.rad(grass.waveDegrees) * math.sin(turn * math.pi * 2)
end

-- Is a plant hidden from other players? Only small plants hide, and not
-- while revealed by their own attack.
function MapRules.hiddenInGrass(
	map: any,
	level: number,
	x: number,
	z: number,
	now: number,
	revealedUntil: number
): boolean
	return level <= map.HidingGrass.hideMaxLevel
		and now >= revealedUntil
		and MapRules.inHidingGrass(map, x, z)
end

-- Height of the moon bridge deck above the ground at `offset` studs from its
-- middle (along the bridge): a parabola, 0 at the banks.
function MapRules.moonBridgeHeight(map: any, offset: number): number
	local bridge = map.MoonBridge
	local share = offset / (bridge.span / 2)
	return math.max(0, bridge.rise * (1 - share * share))
end

-- Height of the rope bridge deck above the ground at `offset` studs from its
-- middle: sags in the middle.
function MapRules.ropeBridgeHeight(map: any, offset: number): number
	local bridge = map.RopeBridge
	return MapRules.sagHeight(bridge.endHeight, bridge.sag, bridge.length, offset)
end

-- Height of a sagging deck `length` long at `offset` from its middle:
-- `endHeight` at the ends, `sag` lower in the middle.
function MapRules.sagHeight(endHeight: number, sag: number, length: number, offset: number): number
	local share = math.clamp(offset / (length / 2), -1, 1)
	return endHeight - sag * (1 - share * share)
end

-- How much of the full sway a piece of a rope bridge `length` long,
-- `offset` studs along it from its middle, gets: 1 at the middle, 0 at the
-- ends (tied to the posts), on a smooth curve.
function MapRules.ropeBridgeSwayShare(length: number, offset: number): number
	local share = math.clamp(offset / (length / 2), -1, 1)
	return math.cos(share * math.pi / 2)
end

-- The rope bridge's swing each way at the middle, in degrees, so the deck
-- there moves `swayStuds` sideways.
function MapRules.ropeBridgeSwayDegrees(map: any): number
	local bridge = map.RopeBridge
	return math.deg(math.atan(bridge.swayStuds / bridge.swayPivotHeight))
end

-- Forest big trees ------------------------------------------------------

-- Whether (x, z) is on an octagon `size` across (flat side to flat side)
-- centred on (cx, cz), with a flat side facing along (ux, uz) (a unit
-- vector). `margin` shrinks it.
function MapRules.inOctagon(
	cx: number,
	cz: number,
	ux: number,
	uz: number,
	size: number,
	x: number,
	z: number,
	margin: number?
): boolean
	local half = size / 2 - (margin or 0)
	local dx, dz = x - cx, z - cz
	local along = dx * ux + dz * uz
	local side = dx * -uz + dz * ux
	local diagonal = half * math.sqrt(2)
	return math.abs(along) <= half
		and math.abs(side) <= half
		and math.abs(along + side) <= diagonal
		and math.abs(along - side) <= diagonal
end

local function unit(x: number, z: number): (number, number)
	local length = math.sqrt(x * x + z * z)
	return x / length, z / length
end

-- Where the forest's big trees, decks, rock piles and bridges go (from
-- map.Forest). Returns `trees` (each with `trunk` { x, z }, `decks` (low,
-- middle, high: { x, z, top, out }, `out` the unit { x, z } from the trunk
-- to the deck's middle, the way its flat side faces) and `rocks` (the
-- pile: `x`, `z` where it starts beside the low deck and `out`, the unit
-- way it runs)), and `bridges` (each with `level`, `from` and `to` { x, z }
-- where its planks start and end inside the decks, `clearFrom` and
-- `clearTo` where they leave the decks and `top` (deck height at the
-- ends)).
function MapRules.forestLayout(map: any): any
	local forest = map.Forest
	local rope = map.RopeBridge
	local trees = {}
	for _, info in forest.bigTrees do
		local trunkX, trunkZ = info.trunk[1], info.trunk[2]
		local decks = {}
		for level, offset in info.decks do
			local ux, uz = unit(offset[1], offset[2])
			decks[level] = {
				x = trunkX + offset[1],
				z = trunkZ + offset[2],
				top = map.groundY + forest.deckTops[level],
				out = { ux, uz },
			}
		end
		table.insert(trees, {
			trunk = { trunkX, trunkZ },
			decks = decks,
			rocksAwayFromBridges = info.rocksAwayFromBridges == true,
		})
	end

	local function onDeck(deck: any, x: number, z: number, margin: number?): boolean
		return MapRules.inOctagon(
			deck.x,
			deck.z,
			deck.out[1],
			deck.out[2],
			forest.deckSize,
			x,
			z,
			margin
		)
	end
	local bridges = {}
	local step = 0.1
	for _, link in forest.bridges do
		local level = link.level
		local deckA = trees[link.from].decks[level]
		local deckB = trees[link.to].decks[level]
		local dx, dz = unit(deckB.x - deckA.x, deckB.z - deckA.z)
		local total = math.sqrt((deckB.x - deckA.x) ^ 2 + (deckB.z - deckA.z) ^ 2)
		local function at(distance: number): (number, number)
			return deckA.x + dx * distance, deckA.z + dz * distance
		end
		-- How far along the line it leaves deck A and reaches deck B.
		local leave, reach = 0, total
		while leave < total and onDeck(deckA, at(leave)) do
			leave += step
		end
		while reach > 0 and onDeck(deckB, at(reach)) do
			reach -= step
		end
		local clearFromX, clearFromZ = at(leave)
		local clearToX, clearToZ = at(reach)
		local fromX, fromZ = at(leave - forest.bridgeOverlap)
		local toX, toZ = at(reach + forest.bridgeOverlap)
		table.insert(bridges, {
			level = level,
			from = { fromX, fromZ },
			to = { toX, toZ },
			clearFrom = { clearFromX, clearFromZ },
			clearTo = { clearToX, clearToZ },
			top = deckA.top - forest.bridgeSink,
		})
	end

	-- Rock piles: beside each low deck, on the side nearest straight out
	-- from the trunk where the whole pile is clear of the other decks, the
	-- trunk and the bridges.
	local pileReach = MapRules.rockPileReach(map)
	local edge = forest.deckSize / 2 / math.cos(math.pi / 8) + forest.rockGap
	for _, tree in trees do
		local low = tree.decks[1]
		local baseAngle = math.atan2(low.out[2], low.out[1])
		local function clear(ux: number, uz: number): boolean
			local sx, sz = low.x + ux * edge, low.z + uz * edge
			for out = 0, pileReach, 1 do
				local sideReach = forest.looseRockMaxSide + forest.looseRockMaxSize
				for side = -sideReach, sideReach, 3 do
					local x = sx + ux * out - uz * side
					local z = sz + uz * out + ux * side
					for level = 2, 3 do
						if onDeck(tree.decks[level], x, z, -2) then
							return false
						end
					end
					for _, bridge in bridges do
						if
							MapRules.distanceToSegment(x, z, bridge.from, bridge.to)
							< rope.width / 2 + 2
						then
							return false
						end
					end
				end
			end
			return true
		end
		-- How far the middle line of a pile running (ux, uz) keeps from the
		-- nearest bridge.
		local function bridgeGap(ux: number, uz: number): number
			local sx, sz = low.x + ux * edge, low.z + uz * edge
			local gap = math.huge
			for out = 0, pileReach, 1 do
				for _, bridge in bridges do
					gap = math.min(
						gap,
						MapRules.distanceToSegment(
							sx + ux * out,
							sz + uz * out,
							bridge.from,
							bridge.to
						)
					)
				end
			end
			return gap
		end
		-- Whether the main rocks (not the loose ones) running (ux, uz) stay
		-- out from under the higher decks.
		local function underDeckClear(ux: number, uz: number): boolean
			local sx, sz = low.x + ux * edge, low.z + uz * edge
			local halfWidth = forest.rockPile[1].width / 2
			for out = 0, pileReach, 1 do
				for side = -halfWidth, halfWidth, halfWidth do
					local x = sx + ux * out - uz * side
					local z = sz + uz * out + ux * side
					for level = 2, 3 do
						if onDeck(tree.decks[level], x, z, -2) then
							return false
						end
					end
				end
			end
			return true
		end
		local chosenX, chosenZ = low.out[1], low.out[2]
		local found = false
		if tree.rocksAwayFromBridges then
			-- The side furthest from the bridges with the main rocks out
			-- from under the higher decks.
			local best = -1
			for turn = 0, 350, 10 do
				local angle = baseAngle + math.rad(turn)
				local ux, uz = math.cos(angle), math.sin(angle)
				if underDeckClear(ux, uz) then
					local gap = bridgeGap(ux, uz)
					if gap > best then
						best, chosenX, chosenZ, found = gap, ux, uz, true
					end
				end
			end
		end
		for turn = 0, 180, 10 do
			for _, sign in { 1, -1 } do
				local angle = baseAngle + math.rad(turn * sign)
				local ux, uz = math.cos(angle), math.sin(angle)
				if not found and clear(ux, uz) then
					chosenX, chosenZ = ux, uz
					found = true
				end
			end
			if found then
				break
			end
		end
		tree.rocks =
			{ x = low.x + chosenX * edge, z = low.z + chosenZ * edge, out = { chosenX, chosenZ } }
	end
	-- Branches and leaf puffs: the first branch points away from the high
	-- deck, each next one turned further round.
	local ground = map.groundY
	for _, tree in trees do
		local trunkX, trunkZ = tree.trunk[1], tree.trunk[2]
		local high = tree.decks[3]
		local firstAngle = math.atan2(-high.out[2], -high.out[1])
		local topOfTrunk = ground + forest.trunkTop + forest.upperTrunkLength
		tree.branches = {}
		tree.puffs = {
			{ x = trunkX, y = ground + forest.trunkTop, z = trunkZ, size = forest.crownSize },
			{
				x = trunkX,
				y = topOfTrunk + forest.topCrownLift,
				z = trunkZ,
				size = forest.topCrownSize,
			},
		}
		for i, branch in forest.branches do
			local angle = firstAngle + math.rad(forest.branchTurnDegrees) * (i - 1)
			local ux, uz = math.cos(angle), math.sin(angle)
			local baseY = ground + branch.height
			local tip = {
				trunkX + ux * branch.reach,
				baseY + branch.reach * math.tan(math.rad(branch.riseDegrees)),
				trunkZ + uz * branch.reach,
			}
			table.insert(tree.branches, {
				base = { trunkX, baseY, trunkZ },
				tip = tip,
				out = { ux, uz },
				thickness = branch.thickness,
			})
			table.insert(tree.puffs, { x = tip[1], y = tip[2], z = tip[3], size = branch.puff })
		end
	end
	-- The tall tree (build 26Y): its extra trunk piece, branch, tuft,
	-- fourth deck and round platform, in `tree.tall`.
	local tallInfo = forest.tallTree
	local tallTree = trees[tallInfo.tree]
	if tallTree then
		local trunkX, trunkZ = tallTree.trunk[1], tallTree.trunk[2]
		local base = ground + forest.trunkTop + forest.upperTrunkLength
		local top = base + forest.upperTrunkLength
		local first = tallTree.branches[1]
		local firstAngle = math.atan2(first.out[2], first.out[1])
		local angle = firstAngle + math.rad(tallInfo.branchTurnDegrees)
		local ux, uz = math.cos(angle), math.sin(angle)
		local branch = tallInfo.branch
		local baseY = ground + branch.height
		local tip = {
			trunkX + ux * branch.reach,
			baseY + branch.reach * math.tan(math.rad(branch.riseDegrees)),
			trunkZ + uz * branch.reach,
		}
		local tuft =
			{ x = trunkX, y = top + tallInfo.tuftLift, z = trunkZ, size = tallInfo.tuftSize }
		table.insert(tallTree.puffs, { x = tip[1], y = tip[2], z = tip[3], size = branch.puff })
		table.insert(tallTree.puffs, tuft)
		local dx, dz = unit(tallInfo.deck[1], tallInfo.deck[2])
		tallTree.tall = {
			base = base,
			top = top,
			branch = {
				base = { trunkX, baseY, trunkZ },
				tip = tip,
				out = { ux, uz },
				thickness = branch.thickness,
				puff = branch.puff,
			},
			tuft = tuft,
			deck = {
				x = trunkX + tallInfo.deck[1],
				z = trunkZ + tallInfo.deck[2],
				top = ground + tallInfo.deckTop,
				out = { dx, dz },
			},
			ringTop = ground + tallInfo.ringTop,
			ringRadius = tallInfo.ringDiameter / 2,
		}
	end
	return { trees = trees, bridges = bridges }
end

-- Whether (x, z) is on the tall tree's fourth deck (`tall` from
-- forestLayout's tree.tall). `margin` shrinks the deck (negative grows it).
function MapRules.onTallDeck(map: any, tall: any, x: number, z: number, margin: number?): boolean
	local deck = tall.deck
	return MapRules.inOctagon(
		deck.x,
		deck.z,
		deck.out[1],
		deck.out[2],
		map.Forest.deckSize,
		x,
		z,
		margin
	)
end

-- Whether (x, y, z) (a plant's root) is on or just above the tall tree's
-- round platform (build 26Z).
function MapRules.onTopPlatform(map: any, tree: any, x: number, y: number, z: number): boolean
	local info = map.Forest.tallTree
	local tall = tree.tall
	if tall == nil then
		return false
	end
	local out = math.sqrt((x - tree.trunk[1]) ^ 2 + (z - tree.trunk[2]) ^ 2)
	return out <= tall.ringRadius + info.platformMargin
		and y >= tall.ringTop - info.platformMargin
		and y <= tall.ringTop + info.platformCheckHeight
end

-- Whether a plant at (x, z), its feet at `feetY`, can bite a sleeping bat
-- however big it is (builds 38 and 49, Wylie): it stands on the deck under
-- the bat or on a higher one of the same tree. The bat hangs at height
-- `batY` in tree `treeIndex` (its place in layout.trees) over deck `fromDeck`,
-- or over the tall tree's round top platform if that is 0 (see forestRoosts).
function MapRules.batInReach(
	map: any,
	layout: any,
	treeIndex: number,
	fromDeck: number,
	batY: number,
	x: number,
	feetY: number,
	z: number
): boolean
	local tree = layout.trees[treeIndex]
	if tree == nil then
		return false
	end
	if fromDeck == 0 then
		return MapRules.onTopPlatform(map, tree, x, feetY, z)
	end
	if feetY >= batY then
		return false
	end
	local forest = map.Forest
	local margin = forest.tallTree.platformMargin
	local decks = table.clone(tree.decks)
	if tree.tall then
		table.insert(decks, tree.tall.deck)
	end
	for level = fromDeck, #decks do
		local deck = decks[level]
		local ux, uz = deck.out[1], deck.out[2]
		if
			feetY >= deck.top - margin
			and MapRules.inOctagon(deck.x, deck.z, ux, uz, forest.deckSize, x, z, -margin)
		then
			return true
		end
	end
	return false
end

--[[
	The next deck up for a plant that jumps at (x, z), its feet at `feetY`,
	facing (lookX, lookZ) (a unit direction): the spot { x, y, z } on that deck
	where its feet land, or nil if none is near enough or it faces away.
	`bodyRadius` keeps it clear of the trunk and of the decks over that one.
	From a deck that is the next one up, and from the climbing rocks the low one.
	From the ground it is a spot on the rocks' big block instead.
]]
function MapRules.deckHop(
	map: any,
	layout: any,
	x: number,
	feetY: number,
	z: number,
	lookX: number,
	lookZ: number,
	bodyRadius: number
): { number }?
	local forest = map.Forest
	local hop = forest.deckHop
	local function on(deck: any, px: number, pz: number, margin: number): boolean
		local ux, uz = deck.out[1], deck.out[2]
		return MapRules.inOctagon(deck.x, deck.z, ux, uz, forest.deckSize, px, pz, margin)
	end
	local function facing(toX: number, toZ: number): boolean
		local wayX, wayZ = toX - x, toZ - z
		local way = math.sqrt(wayX * wayX + wayZ * wayZ)
		local ahead = if way < 0.5 then 1 else (wayX * lookX + wayZ * lookZ) / way
		return ahead >= math.cos(math.rad(hop.faceDegrees))
	end
	for _, tree in layout.trees do
		local decks = table.clone(tree.decks)
		if tree.tall then
			table.insert(decks, tree.tall.deck)
		end
		local level = nil
		local rockX, rockZ = nil, nil
		for index, deck in decks do
			if math.abs(feetY - deck.top) <= hop.snap and on(deck, x, z, -bodyRadius) then
				level = index
			end
		end
		if level == nil and feetY < decks[1].top + hop.snap then
			local rocks = tree.rocks
			local far = MapRules.rockPileReach(map)
			local foot = { rocks.x + rocks.out[1] * far, rocks.z + rocks.out[2] * far }
			if MapRules.distanceToSegment(x, z, { rocks.x, rocks.z }, foot) <= hop.rockReach then
				level = 0
				if feetY < map.groundY + hop.rockFeet then
					-- On the big block, clear of the deck over its back.
					local block = forest.rockPile[1]
					local out = math.min(
						bodyRadius - forest.rockGap,
						block.out + block.depth / 2 - hop.rockInset
					)
					rockX, rockZ = rocks.x + rocks.out[1] * out, rocks.z + rocks.out[2] * out
				end
			end
		end
		if rockX then
			if facing(rockX, rockZ) then
				local top = map.groundY + forest.rockLift + forest.rockPile[1].height
				return { rockX, top, rockZ }
			end
			continue
		end
		local deck = level and decks[level + 1]
		if not deck or (level ~= 0 and not on(deck, x, z, -hop.reach)) then
			continue
		end
		-- The nearest spot with room for the plant.
		local best, bestX, bestZ = math.huge, deck.x, deck.z
		local half = math.floor(forest.deckSize / 2)
		for dx = -half, half do
			for dz = -half, half do
				local px, pz = deck.x + dx, deck.z + dz
				if not on(deck, px, pz, hop.inset) then
					continue
				end
				local trunk = math.sqrt((px - tree.trunk[1]) ^ 2 + (pz - tree.trunk[2]) ^ 2)
				local score = math.sqrt((px - x) ^ 2 + (pz - z) ^ 2)
				-- How far into the trunk or under a higher deck it would be
				-- counts for much more than the way there.
				score += 100 * math.max(0, forest.trunkDiameter / 2 + bodyRadius - trunk)
				for above = level + 2, #decks do
					for deep = 0, bodyRadius do
						if on(decks[above], px, pz, deep - bodyRadius) then
							score += 100
						end
					end
				end
				if score < best then
					best, bestX, bestZ = score, px, pz
				end
			end
		end
		if facing(bestX, bestZ) then
			return { bestX, deck.top, bestZ }
		end
	end
	return nil
end

-- Where a plant is `share` (0 to 1) of the way from `start` to `landing`
-- ({ x, y, z }) of a deck hop: up over the edge first, then across.
function MapRules.deckHopAt(
	start: { number },
	landing: { number },
	lift: number,
	share: number
): (number, number, number)
	local t = math.clamp(share, 0, 1)
	local over = t * t * (3 - 2 * t)
	local up = 1 - (1 - t) ^ 2
	return start[1] + (landing[1] - start[1]) * over,
		start[2] + (landing[2] - start[2]) * up + lift * 4 * t * (1 - t),
		start[3] + (landing[3] - start[3]) * over
end

-- The vine pull from (x, z) (the plant's root, `rootLift` above the deck
-- it stands on) up to the tall tree's round platform: returns the landing
-- spot { x, y, z } for the root (`landOut` from the trunk on the plant's
-- side) and the vine's anchor { x, y, z } under the tuft on that side.
function MapRules.vinePullEnds(
	map: any,
	tree: any,
	x: number,
	z: number,
	rootLift: number
): ({ number }, { number })
	local info = map.Forest.tallTree
	local tall = tree.tall
	local trunkX, trunkZ = tree.trunk[1], tree.trunk[2]
	local dx, dz = x - trunkX, z - trunkZ
	if dx * dx + dz * dz < 0.01 then
		dx, dz = tall.deck.out[1], tall.deck.out[2]
	end
	local ux, uz = unit(dx, dz)
	local landing =
		{ trunkX + ux * info.landOut, tall.ringTop + rootLift, trunkZ + uz * info.landOut }
	local tuft = tall.tuft
	local radius = tuft.size / 2
	local out = math.min(info.anchorOut, radius * 0.9)
	local anchor = {
		trunkX + ux * out,
		tuft.y - math.sqrt(radius * radius - out * out),
		trunkZ + uz * out,
	}
	return landing, anchor
end

-- Where the pulled plant's root is `share` (0 to 1) of the way through the
-- pull from `start` to `landing` ({ x, y, z }): eased, up past the trunk
-- and dropping onto the platform from `overshoot` above it.
function MapRules.vinePullAt(
	start: { number },
	landing: { number },
	overshoot: number,
	share: number
): (number, number, number)
	local t = math.clamp(share, 0, 1)
	t = t * t * (3 - 2 * t)
	local rise = landing[2] - start[2]
	-- A cubic curve: straight up from the start, then down onto the landing.
	local p0 = start
	local p1 = { start[1], start[2] + rise * 0.6, start[3] }
	local p2 = { landing[1], landing[2] + overshoot * 2, landing[3] }
	local p3 = landing
	local a, b, c, d = (1 - t) ^ 3, 3 * (1 - t) ^ 2 * t, 3 * (1 - t) * t * t, t ^ 3
	return a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1],
		a * p0[2] + b * p1[2] + c * p2[2] + d * p3[2],
		a * p0[3] + b * p1[3] + c * p2[3] + d * p3[3]
end

-- Where the sleeping bats hang (map.Forest.roosts on every big tree): the
-- middle of a bat `batSize` across, just under its branch or the big leaf
-- puff. Each has `x`, `y`, `z`, `tree` (its place in layout.trees), `out`
-- (the unit { x, z } it faces, away from the trunk) and `fromDeck` (the
-- highest deck under it, or 0 for the tall tree's top platform; see
-- batInReach).
function MapRules.forestRoosts(map: any, layout: any, batSize: number): { any }
	local roosts = {}
	for index, tree in layout.trees do
		for _, roost in map.Forest.roosts do
			if roost.branch == nil then
				local high = tree.decks[3]
				local angle = math.atan2(high.out[2], high.out[1]) + math.rad(roost.turnDegrees)
				local ux, uz = math.cos(angle), math.sin(angle)
				local crown = tree.puffs[1]
				local radius = crown.size / 2
				table.insert(roosts, {
					tree = index,
					x = crown.x + ux * roost.out,
					y = crown.y - math.sqrt(radius * radius - roost.out * roost.out) - batSize / 2,
					z = crown.z + uz * roost.out,
					out = { ux, uz },
				})
				continue
			end
			local branch = tree.branches[roost.branch]
			local base, tip = branch.base, branch.tip
			local share = roost.along
			table.insert(roosts, {
				tree = index,
				x = base[1] + (tip[1] - base[1]) * share,
				y = base[2] + (tip[2] - base[2]) * share - branch.thickness / 2 - batSize / 2,
				z = base[3] + (tip[3] - base[3]) * share,
				out = branch.out,
			})
		end
	end
	for _, roost in roosts do
		roost.fromDeck = MapRules.forestDeckAt(map, layout.trees[roost.tree], roost.x, roost.z)
	end
	-- The tall tree's bat under its tuft (build 26Y), with its own
	-- respawn time, after all the others.
	for index, tree in layout.trees do
		local tall = tree.tall
		if tall then
			local info = map.Forest.tallTree
			local deckAngle = math.atan2(tall.deck.out[2], tall.deck.out[1])
			local angle = deckAngle + math.rad(info.batTurnDegrees)
			local ux, uz = math.cos(angle), math.sin(angle)
			local tuft = tall.tuft
			local radius = tuft.size / 2
			local out = math.min(info.batOut, radius * 0.9)
			table.insert(roosts, {
				tree = index,
				x = tree.trunk[1] + ux * out,
				y = tuft.y - math.sqrt(radius * radius - out * out) - batSize / 2,
				z = tree.trunk[2] + uz * out,
				out = { ux, uz },
				respawnSeconds = info.batRespawnSeconds,
				fromDeck = 0,
			})
		end
	end
	return roosts
end

-- Whether (x, z) is on one of a big tree's decks: returns that deck's
-- level, or nil. `margin` shrinks the decks.
function MapRules.forestDeckAt(map: any, tree: any, x: number, z: number, margin: number?): number?
	for level = #tree.decks, 1, -1 do
		local deck = tree.decks[level]
		if
			MapRules.inOctagon(
				deck.x,
				deck.z,
				deck.out[1],
				deck.out[2],
				map.Forest.deckSize,
				x,
				z,
				margin
			)
		then
			return level
		end
	end
	return nil
end

-- A spot for a big tree's fruit to land: on one of its decks, in from the
-- edge, clear of the trunk and not under a higher deck. `random` returns
-- [0, 1). Returns x, top of the deck, z (nil if no spot was found).
function MapRules.forestFruitSpot(
	map: any,
	tree: any,
	random: () -> number
): (number?, number?, number?)
	local forest = map.Forest
	local trunkClear = forest.trunkDiameter / 2 + forest.fruitTrunkGap
	local half = forest.deckSize / 2
	for _ = 1, forest.fruitSpotTries do
		local level = math.clamp(math.floor(random() * #tree.decks) + 1, 1, #tree.decks)
		local deck = tree.decks[level]
		local x = deck.x + (random() * 2 - 1) * half
		local z = deck.z + (random() * 2 - 1) * half
		local onDeck = MapRules.inOctagon(
			deck.x,
			deck.z,
			deck.out[1],
			deck.out[2],
			forest.deckSize,
			x,
			z,
			forest.fruitDeckInset
		)
		local trunkDistance = math.sqrt((x - tree.trunk[1]) ^ 2 + (z - tree.trunk[2]) ^ 2)
		-- Any deck above it within reach (a small negative margin) covers it.
		local covered = false
		for upper = level + 1, #tree.decks do
			local above = tree.decks[upper]
			if
				MapRules.inOctagon(
					above.x,
					above.z,
					above.out[1],
					above.out[2],
					forest.deckSize,
					x,
					z,
					-forest.fruitDeckInset
				)
			then
				covered = true
			end
		end
		-- The tall tree's fourth deck (build 26Y) covers the decks under it.
		if tree.tall and MapRules.onTallDeck(map, tree.tall, x, z, -forest.fruitDeckInset) then
			covered = true
		end
		if onDeck and trunkDistance > trunkClear and not covered then
			return x, deck.top, z
		end
	end
	return nil, nil, nil
end

-- Where a fruit landing at (x, top, z) pops out of the leaves: the
-- underside of the lowest leaf puff of `tree` over the spot, or
-- `fruitDropHeight` straight above it if no puff covers it.
function MapRules.forestFruitStart(map: any, tree: any, x: number, top: number, z: number): number
	local best = nil
	for _, puff in tree.puffs do
		local radius = puff.size / 2
		local distance = math.sqrt((x - puff.x) ^ 2 + (z - puff.z) ^ 2)
		if distance < radius then
			local underside = puff.y - math.sqrt(radius * radius - distance * distance)
			if underside > top and (best == nil or underside < best) then
				best = underside
			end
		end
	end
	return best or top + map.Forest.fruitDropHeight
end

-- Height of a falling fruit at `share` (0 to 1) of its fall from `fromY`
-- to `toY`: for the first `popShare` it pops `pop` up out of the leaves,
-- then drops faster and faster.
function MapRules.fruitFallHeight(
	fromY: number,
	toY: number,
	pop: number,
	popShare: number,
	share: number
): number
	local t = math.clamp(share, 0, 1)
	if t < popShare then
		return fromY + pop * math.sin(t / popShare * math.pi / 2)
	end
	local u = (t - popShare) / (1 - popShare)
	return fromY + pop + (toY - fromY - pop) * u * u
end

-- Whether a plant whose middle is at `rootY` and is `plantHeight` tall can
-- touch a pickup at `y` (pickups up on decks; see Pickups.raisedTouchShare).
function MapRules.canTouchRaised(
	rootY: number,
	plantHeight: number,
	y: number,
	share: number
): boolean
	return math.abs(rootY - y) <= plantHeight * share
end

-- Whether a plant's feet are down at something lying at `y`: its root part is
-- at `rootY`, `rootHeight` over its feet (Plants.rootHeight times its scale),
-- and the feet may be up to `allowed` studs higher.
function MapRules.feetDownAt(rootY: number, rootHeight: number, y: number, allowed: number): boolean
	return rootY - rootHeight - y <= allowed
end

-- How far a rock pile runs out from its start.
function MapRules.rockPileReach(map: any): number
	local reach = 0
	for _, piece in map.Forest.rockPile do
		reach = math.max(reach, piece.out + piece.depth / 2)
	end
	return reach
end

-- Shortest distance from (x, z) to the segment from a to b ({ x, z }).
function MapRules.distanceToSegment(x: number, z: number, a: { number }, b: { number }): number
	local dx, dz = b[1] - a[1], b[2] - a[2]
	local lengthSquared = dx * dx + dz * dz
	local share = if lengthSquared == 0
		then 0
		else math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / lengthSquared, 0, 1)
	return math.sqrt((x - a[1] - share * dx) ^ 2 + (z - a[2] - share * dz) ^ 2)
end

-- Whether a small forest tree with a crown `crown` across can stand at
-- (x, z): clear of the big trees (decks, trunks, rocks), the bridges and
-- the hollow logs.
function MapRules.forestTreeClear(
	map: any,
	layout: any,
	x: number,
	z: number,
	crown: number
): boolean
	local forest = map.Forest
	local reach = crown / 2 + forest.treeClearance
	for _, tree in layout.trees do
		local decks = table.clone(tree.decks)
		if tree.tall then
			table.insert(decks, tree.tall.deck)
		end
		for _, deck in decks do
			if math.sqrt((x - deck.x) ^ 2 + (z - deck.z) ^ 2) < reach + forest.deckSize * 0.55 then
				return false
			end
		end
		local rocks = tree.rocks
		local half = MapRules.rockPileReach(map) / 2
		local pileX, pileZ = rocks.x + rocks.out[1] * half, rocks.z + rocks.out[2] * half
		if math.sqrt((x - pileX) ^ 2 + (z - pileZ) ^ 2) < reach + half + forest.treeClearance then
			return false
		end
	end
	for _, bridge in layout.bridges do
		if
			MapRules.distanceToSegment(x, z, bridge.from, bridge.to)
			< reach + map.RopeBridge.width / 2
		then
			return false
		end
	end
	local logHalf = forest.logInnerWidth / 2 + forest.logThickness
	for _, log in forest.logs do
		local along, across = MapRules.logLocal(log, x, z)
		if math.abs(along) < log.length / 2 + reach and math.abs(across) < logHalf + reach then
			return false
		end
		local topBase, topTip = MapRules.logTopPiece(map, log)
		if
			MapRules.distanceToSegment(x, z, topBase, topTip)
			< reach + forest.logTopDiameter / 2
		then
			return false
		end
	end
	return true
end

-- The two ends { x, z } of a bridge `length` long over the river, its middle at
-- `bridge` (x, z): it lies straight across.
function MapRules.riverBridgeEnds(map: any, bridge: any, length: number): ({ number }, { number })
	local _, dx, dz = MapRules.closestOnLine(map.River.centreLine, bridge.x, bridge.z)
	local ox, oz = -dz * length / 2, dx * length / 2
	return { bridge.x - ox, bridge.z - oz }, { bridge.x + ox, bridge.z + oz }
end

-- The gates and ways out that a tree must not block: { x, z } each.
function MapRules.gateways(map: any): { { number } }
	local edge = map.halfSize
	local spots = {
		{ map.Forest.gate.x, edge },
		{ map.Grassland.gate.line, map.Grassland.gate.z },
		{ edge, map.Hills.cave.z },
	}
	for share = -0.5, 0.5, 0.25 do
		table.insert(spots, { map.Gate.x + map.Gate.width * share, -edge })
	end
	for _, field in map.Grassland.cowFields do
		table.insert(spots, (MapRules.penGate(field)))
	end
	for _, degrees in MapRules.exitAngles(map) do
		local angle = math.rad(degrees)
		local radius = map.Field.radius
		table.insert(spots, { math.cos(angle) * radius, math.sin(angle) * radius })
	end
	return spots
end

--[[
	Whether a player's tree may stand at (x, z): clear of bridges and their
	ends, the forest's platforms, rocks and hollow logs, the river, tunnels, the
	cave, ramps, the potting shed and gateways. `room` is Config/Deciduodocus
	`game.room`, `layout` from forestLayout.
]]
function MapRules.treeRoom(
	map: any,
	hills: any,
	layout: any,
	room: any,
	x: number,
	z: number
): boolean
	local margin = room.margin
	local fromRiver = MapRules.closestOnLine(map.River.centreLine, x, z)
	if fromRiver < map.River.width / 2 + margin then
		return false
	end
	local moon, rope, ford = map.MoonBridge, map.RopeBridge, map.Ford
	for _, bridge in
		{
			{ at = moon, length = moon.span, width = moon.width },
			{ at = rope, length = rope.length + rope.rampLength * 2, width = rope.width },
			{
				at = ford,
				length = ford.rocksAcross * ford.spacing,
				width = ford.rows * ford.spacing,
			},
		}
	do
		local a, b = MapRules.riverBridgeEnds(map, bridge.at, bridge.length + room.bridgeEnds * 2)
		if MapRules.distanceToSegment(x, z, a, b) < bridge.width / 2 + margin then
			return false
		end
	end
	if not MapRules.forestTreeClear(map, layout, x, z, margin * 2) then
		return false
	end
	for _, gate in MapRules.gateways(map) do
		if math.sqrt((x - gate[1]) ^ 2 + (z - gate[2]) ^ 2) < room.gateway then
			return false
		end
	end
	-- The rest are shapes: look at the spot and round it.
	for ring = 0, 2 do
		for turn = 0, if ring == 0 then 0 else 330, 30 do
			local angle = math.rad(turn)
			local px = x + math.cos(angle) * margin * ring / 2
			local pz = z + math.sin(angle) * margin * ring / 2
			if
				MapRules.inShed(map, px, pz)
				or MapRules.inTunnel(map, hills, px, pz)
				or MapRules.rampAt(map, hills, px, pz)
			then
				return false
			end
		end
	end
	return true
end

-- Where the players' trees stand ({ x, z } each, oldest first), from their models
-- (`GrowAt` and `Frame` attributes), and a number that changes when one comes or
-- goes. The server and every client bend the bats' loops by this same list.
function MapRules.treeSpots(models: { any }): ({ { number } }, number)
	local found = {}
	local sum = 0
	for _, model in models do
		local grow, frame = model:GetAttribute("GrowAt"), model:GetAttribute("Frame")
		if grow and frame then
			local place = frame.Position
			table.insert(found, { place.X, place.Z, grow })
			sum += grow
		end
	end
	table.sort(found, function(a, b)
		return a[3] < b[3]
	end)
	return found, sum
end

-- Whether a flying bat's middle can't be at (x, z), its wings `wing` out: in a
-- rise of the Hills, a big forest tree's trunk or the potting shed, or off the
-- map.
function MapRules.batBlocked(
	map: any,
	hills: any,
	layout: any,
	wing: number,
	x: number,
	z: number
): boolean
	if math.max(math.abs(x), math.abs(z)) > map.halfSize - map.edgeMargin then
		return true
	end
	for _, tree in layout.trees do
		local dx, dz = x - tree.trunk[1], z - tree.trunk[2]
		if math.sqrt(dx * dx + dz * dz) < map.Forest.trunkDiameter / 2 + wing then
			return true
		end
	end
	for _, side in { { 0, 0 }, { wing, 0 }, { -wing, 0 }, { 0, wing }, { 0, -wing } } do
		local px, pz = x + side[1], z + side[2]
		if
			MapRules.inShed(map, px, pz)
			or (px > 0 and pz < 0 and MapRules.hillsHeight(map, hills, px, pz) > 1)
		then
			return true
		end
	end
	return false
end

-- A point in a hollow log's own frame: how far along the log from its
-- middle, and how far across.
function MapRules.logLocal(log: any, x: number, z: number): (number, number)
	if log.alongZ then
		return z - log.z, x - log.x
	end
	return x - log.x, z - log.z
end

-- The hollow log (from map.Forest.logs) whose inside holds the point
-- (x, z) at `height` studs above the ground, or nil.
function MapRules.hollowLogAt(map: any, x: number, height: number, z: number): any
	local forest = map.Forest
	for _, log in forest.logs do
		local along, across = MapRules.logLocal(log, x, z)
		if
			math.abs(along) <= log.length / 2
			and math.abs(across) <= forest.logInnerWidth / 2
			and height < forest.logClearance
		then
			return log
		end
	end
	return nil
end

-- Whether a creature `radius` across moving from (x0, z0) to (x1, z1)
-- would go through a hollow log's side wall (build 25F: creatures only go
-- in and out through the open ends). The wall counts as `radius` thicker
-- each side. A creature already in a wall can move anywhere, to get out.
function MapRules.crossesLogWall(
	map: any,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	radius: number
): boolean
	local forest = map.Forest
	local inner = forest.logInnerWidth / 2
	local wallFrom, wallTo = inner - radius, inner + forest.logThickness + radius
	for _, log in forest.logs do
		local along0, across0 = MapRules.logLocal(log, x0, z0)
		local along1, across1 = MapRules.logLocal(log, x1, z1)
		local half = log.length / 2
		local function inWall(along: number, across: number): boolean
			return math.abs(along) <= half
				and math.abs(across) >= wallFrom
				and math.abs(across) <= wallTo
		end
		if inWall(along0, across0) then
			continue
		end
		if inWall(along1, across1) then
			return true
		end
		-- A step that jumps the wall in one go: inside to outside (or back)
		-- alongside the log.
		if
			math.abs(along0) <= half
			and math.abs(along1) <= half
			and (math.abs(across0) < wallFrom) ~= (math.abs(across1) < wallFrom)
		then
			return true
		end
	end
	return false
end

-- Where a plant inside a hollow log is put out when it grows too big:
-- `logExitMargin` beyond the nearer end. Nil when not in a log.
function MapRules.hollowLogExit(map: any, x: number, height: number, z: number): (number?, number?)
	local log = MapRules.hollowLogAt(map, x, height, z)
	if log == nil then
		return nil, nil
	end
	local along = MapRules.logLocal(log, x, z)
	local out = (log.length / 2 + map.Forest.logExitMargin) * (if along < 0 then -1 else 1)
	if log.alongZ then
		return log.x, log.z + out
	end
	return log.x + out, log.z
end

-- A hollow log's along and across directions on the ground ({ x, z }).
local function logAxes(log: any): ({ number }, { number })
	if log.alongZ then
		return { 0, 1 }, { 1, 0 }
	end
	return { 1, 0 }, { 0, 1 }
end

-- Where a hollow log's branch (from map.Forest.logBranches) leaves the
-- bark and where its tip is, as { x, y, z }. The branch sticks out of the
-- round outside of the arch, leaning towards the log's top end.
function MapRules.logBranch(
	map: any,
	log: any,
	branch: any,
	aroundDegrees: number?
): ({ number }, { number })
	local forest = map.Forest
	local axis, across = logAxes(log)
	local radius = forest.logInnerWidth / 2 + forest.logThickness
	local around = math.rad(aroundDegrees or branch.around)
	-- Straight out from the arch's middle line.
	local outAcross, outUp = math.sin(around), math.cos(around)
	local lean = math.rad(forest.logBranchLeanDegrees)
	local along = branch.along * log.length / 2
	local sink = branch.thickness / 2
	-- A low branch leaves the side wall near the ground, level.
	local middleHeight = forest.logWallHeight
	if branch.low then
		outAcross, outUp = if around < 0 then -1 else 1, 0
		middleHeight = forest.logLowBranchHeight
	end
	local function at(distance: number, outShare: number, alongShare: number): { number }
		local a = along + alongShare * distance
		local c = outAcross * (radius + outShare * distance)
		return {
			log.x + axis[1] * a + across[1] * c,
			map.groundY + middleHeight + outUp * (radius + outShare * distance),
			log.z + axis[2] * a + across[2] * c,
		}
	end
	-- Sunk into the bark by its own radius; the tip leans along the log.
	return at(-sink, 1, 0), at(branch.length, math.cos(lean), math.sin(lean))
end

-- Whether a branch from `base` to `tip` ({ x, y, z }), `thickness`
-- across, keeps map.Forest.logBridgeClearance from every rope bridge in
-- `layout` (its planks, sag and rope rails).
function MapRules.branchClearOfBridges(
	map: any,
	layout: any,
	base: { number },
	tip: { number },
	thickness: number
): boolean
	local forest = map.Forest
	local rope = map.RopeBridge
	local clearance = forest.logBridgeClearance + thickness / 2
	local steps = 20
	for i = 0, steps do
		local t = i / steps
		local x = base[1] + (tip[1] - base[1]) * t
		local y = base[2] + (tip[2] - base[2]) * t
		local z = base[3] + (tip[3] - base[3]) * t
		for _, bridge in layout.bridges do
			local near = MapRules.distanceToSegment(x, z, bridge.from, bridge.to)
				< rope.width / 2 + clearance
			local low = bridge.top - forest.bridgeSag - forest.deckThickness - clearance
			local high = bridge.top + rope.ropeHeight + clearance
			if near and y > low and y < high then
				return false
			end
		end
	end
	return true
end

-- How far round a hollow log (degrees from straight up) a branch from
-- map.Forest.logBranches goes: its own `around`, or, if that touches a rope
-- bridge, turned towards its side (then the other way) in
-- `logBranchTurnStep` steps until clear, no further than level.
function MapRules.logBranchAround(map: any, layout: any, log: any, branch: any): number
	local forest = map.Forest
	local function clear(around: number): boolean
		local base, tip = MapRules.logBranch(map, log, branch, around)
		return MapRules.branchClearOfBridges(map, layout, base, tip, branch.thickness)
	end
	if branch.low or clear(branch.around) then
		return branch.around
	end
	local sign = if branch.around < 0 then -1 else 1
	for _, way in { sign, -sign } do
		local around = branch.around
		while math.abs(around) <= 90 do
			if clear(around) then
				return around
			end
			around += way * forest.logBranchTurnStep
		end
	end
	return branch.around
end

-- Whether the forest's terrain grass goes at (x, z): everywhere but inside
-- the hollow logs (with map.Forest.grassLogMargin to spare).
function MapRules.forestGrassGround(map: any, x: number, z: number): boolean
	local forest = map.Forest
	local margin = forest.grassLogMargin
	for _, log in forest.logs do
		local along, across = MapRules.logLocal(log, x, z)
		if
			math.abs(along) <= log.length / 2 + margin
			and math.abs(across) <= forest.logInnerWidth / 2 + margin
		then
			return false
		end
	end
	return true
end

-- The solid broken off top lying past a hollow log's top end: its wide end
-- and narrow end on the ground ({ x, z }, the middle line).
function MapRules.logTopPiece(map: any, log: any): ({ number }, { number })
	local forest = map.Forest
	local axis, across = logAxes(log)
	local along = log.length / 2 + forest.logTopGap
	local side = forest.logTopSide
	local base = {
		log.x + axis[1] * along + across[1] * side,
		log.z + axis[2] * along + across[2] * side,
	}
	local turn = math.rad(forest.logTopTurnDegrees)
	-- Turned away from the log's line, out to the same side.
	local dx = axis[1] * math.cos(turn) + across[1] * math.sin(turn)
	local dz = axis[2] * math.cos(turn) + across[2] * math.sin(turn)
	local tip = { base[1] + dx * forest.logTopLength, base[2] + dz * forest.logTopLength }
	return base, tip
end

-- The hollow log's cross section (from the floor's middle: x across, y up)
-- as matching inner and outer points round the arch, from one wall's foot
-- over the top to the other's. `inset` moves the inner line inwards
-- (positive) from the log's inside.
function MapRules.hollowLogSection(map: any, inset: number): ({ { number } }, { { number } })
	local forest = map.Forest
	local half = forest.logInnerWidth / 2 - inset
	local wall = forest.logWallHeight
	local rise = forest.logClearance - inset - wall
	local thickness = forest.logThickness + inset
	local inner, outer = {}, {}
	table.insert(inner, { half, 0 })
	table.insert(outer, { half + thickness, 0 })
	local pieces = forest.logArchPieces * 2
	for i = 0, pieces do
		local angle = math.pi * i / pieces
		local c, s = math.cos(angle), math.sin(angle)
		table.insert(inner, { half * c, wall + rise * s })
		table.insert(outer, { (half + thickness) * c, wall + (rise + thickness) * s })
	end
	table.insert(inner, { -half, 0 })
	table.insert(outer, { -half - thickness, 0 })
	return inner, outer
end

-- Upward speed that lifts a frog hop `height` studs under `gravity`
-- (studs per second squared).
function MapRules.hopLaunchSpeed(gravity: number, height: number): number
	return math.sqrt(2 * gravity * height)
end

-- All lily pads: the guide positions from the map, plus `extraPadsPer` more
-- round each one, on the marsh, clear of the edge and of other pads. Uses
-- its own fixed-seed random numbers, so every server builds the same marsh.
function MapRules.lilyPadLayout(map: any): { { number } }
	local pads = map.LilyPads
	local seed = pads.layoutSeed
	local function random(): number
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local placed = {}
	for _, position in pads.positions do
		table.insert(placed, { position[1], position[2] })
	end
	local limit = map.halfSize - map.edgeMargin
	local minGap = pads.size * (1 + pads.sizeVariation) + 0.5
	local function clear(x: number, z: number): boolean
		if math.abs(x) > limit or math.abs(z) > limit or not MapRules.inMarsh(map, x, z) then
			return false
		end
		for _, other in placed do
			if (other[1] - x) ^ 2 + (other[2] - z) ^ 2 < minGap * minGap then
				return false
			end
		end
		return true
	end
	for _, position in pads.positions do
		local added, tries = 0, 0
		while added < pads.extraPadsPer and tries < 40 do
			tries += 1
			local angle = random() * math.pi * 2
			local distance = pads.extraMinDistance
				+ random() * (pads.extraMaxDistance - pads.extraMinDistance)
			local x = position[1] + math.cos(angle) * distance
			local z = position[2] + math.sin(angle) * distance
			if clear(x, z) then
				table.insert(placed, { x, z })
				added += 1
			end
		end
	end
	return placed
end

-- Share of normal speed for a plant at (x, z), given its level and whether
-- it is standing on something above the ground (a bridge, rock or lily pad).
function MapRules.speedFactor(
	map: any,
	level: number,
	x: number,
	z: number,
	raised: boolean
): number
	if raised then
		return 1
	end
	if MapRules.inRiver(map, x, z) then
		return map.River.speedFactor
	end
	if level >= map.Marsh.slowFromLevel and MapRules.inMarsh(map, x, z) then
		return map.Marsh.speedFactor
	end
	return 1
end

-- Where the puddles go under a rain cloud at (x, z) (`rain` is
-- Environment.Rain): up to `puddles.count` big ovals, then up to
-- `puddles.small.count` small ones between them, each { x, z, radius,
-- narrow (its width as a share of its length), turn (radians), start
-- (seconds into the rain it appears) }, inside the rain and clear of each
-- other, biggest first. `fits(x, z, radius)` says whether the ground there
-- is level enough.
function MapRules.puddleSpots(
	rain: any,
	x: number,
	z: number,
	random: () -> number,
	fits: (number, number, number) -> boolean
): { { number } }
	local puddles = rain.puddles
	local spots = {}
	local function add(set: any, lastStart: number)
		local before = #spots
		for _ = 1, set.tries do
			local placed = #spots - before
			if placed >= set.count then
				break
			end
			local share = if set.count > 1 then placed / (set.count - 1) else 0
			local radius = set.maxRadius + (set.minRadius - set.maxRadius) * share
			local angle = random() * 2 * math.pi
			local out = math.sqrt(random()) * (rain.cloudRadius - radius)
			local px, pz = x + math.cos(angle) * out, z + math.sin(angle) * out
			local clear = true
			for _, other in spots do
				local distance = math.sqrt((px - other[1]) ^ 2 + (pz - other[2]) ^ 2)
				if distance < radius + other[3] + set.gap then
					clear = false
					break
				end
			end
			if clear and fits(px, pz, radius) then
				local narrow = puddles.minNarrow + (1 - puddles.minNarrow) * random()
				local start = lastStart * random()
				table.insert(spots, { px, pz, radius, narrow, random() * math.pi, start })
			end
		end
	end
	add(puddles, 0)
	add(puddles.small, rain.rainSeconds * puddles.small.overShare)
	return spots
end

-- Whether (x, z) is on the mud patch in front of the farm gate.
function MapRules.onGateMud(map: any, x: number, z: number): boolean
	local gate = map.Grassland.gate
	local out, along = (gate.line - x) / gate.mudOut, (z - gate.z) / gate.leafWidth
	return out >= 0 and out * out + along * along <= 1
end

-- What a plant at (x, z) walks on, for its step sound (build 27H, Wylie):
-- "river" (no step), or a sound in Config/Sounds: "stepMarsh", "stepGrass"
-- or "step" (everything else: the desert, the marsh path, bridges, decks,
-- rocks and logs). `under` is what is right under it:
-- "ground" (the terrain or the flat ground), "lilyPad" or "other".
function MapRules.stepGround(map: any, x: number, z: number, under: string): string
	if under == "lilyPad" then
		return "stepMarsh"
	end
	if MapRules.inShed(map, x, z) then
		return "stepMarsh"
	end
	local house = map.Conservatory.halfSize
	if math.abs(x) <= house and math.abs(z) <= house then
		return "stepGrass"
	end
	if under ~= "ground" then
		return "step"
	end
	if MapRules.inField(map, x, z) then
		return "stepGrass"
	end
	if MapRules.inRiver(map, x, z) then
		return "river"
	end
	if
		MapRules.inMarsh(map, x, z)
		or MapRules.cowPenAt(map, x, z) ~= nil
		or MapRules.onGateMud(map, x, z)
	then
		return "stepMarsh"
	end
	if
		MapRules.territoryAt(map, x, z) == "Hills"
		or MapRules.onPath(map, x, z)
		or MapRules.hollowLogAt(map, x, 0, z) ~= nil
	then
		return "step"
	end
	return "stepGrass"
end

-- Which area a creature spawns and wanders in: its own area from
-- `map.CreatureAreas` when it is native to the territory, otherwise "Land".
function MapRules.creatureArea(map: any, id: string, native: boolean): string
	local area = map.CreatureAreas[id]
	if native and area then
		return area
	end
	return "Land"
end

-- A random point in a territory where a creature from `home` may spawn
-- (see `spawnAllowed`). Falls back to any point in the territory if none is
-- found.
function MapRules.randomPointInArea(
	map: any,
	territory: string,
	home: string,
	random: () -> number,
	hills: any?
): (number, number)
	local x, z = MapRules.randomPointIn(map, territory, random)
	for _ = 1, map.areaPointTries do
		if MapRules.spawnAllowed(home, MapRules.areaAt(map, x, z, hills)) then
			return x, z
		end
		x, z = MapRules.randomPointIn(map, territory, random)
	end
	return x, z
end

-- A random point in or near (up to `edgeMargin` studs outside) one of the
-- hiding grass circles in `territory`, where a creature from `home` may
-- spawn. Returns nil after `tries` misses, or when the territory has no
-- grass.
function MapRules.randomPointInGrass(
	map: any,
	territory: string,
	home: string,
	edgeMargin: number,
	tries: number,
	random: () -> number,
	hills: any?
): (number?, number?)
	local circles = {}
	for _, circle in map.HidingGrass.circles do
		if MapRules.territoryAt(map, circle.x, circle.z) == territory then
			table.insert(circles, circle)
		end
	end
	if #circles == 0 then
		return nil, nil
	end
	for _ = 1, tries do
		local circle = circles[math.min(#circles, 1 + math.floor(random() * #circles))]
		-- Even over the disc's area (square root of the distance share).
		local distance = math.sqrt(random()) * (circle.radius + edgeMargin)
		local angle = random() * 2 * math.pi
		local x = circle.x + distance * math.cos(angle)
		local z = circle.z + distance * math.sin(angle)
		if
			MapRules.territoryAt(map, x, z) == territory
			and MapRules.spawnAllowed(home, MapRules.areaAt(map, x, z, hills))
		then
			return x, z
		end
	end
	return nil, nil
end

function MapRules.randomPointIn(map: any, territory: string, random: () -> number): (number, number)
	local info = map.territories[territory]
	assert(info, `unknown territory "{territory}"`)
	local low = map.edgeMargin
	local high = map.halfSize - map.edgeMargin
	local x, z = high, high
	for _ = 1, 20 do
		x = low + random() * (high - low)
		z = low + random() * (high - low)
		if MapRules.distanceFromCentre(x, z) > map.Field.radius + map.edgeMargin then
			break
		end
	end
	return x * info.signX, z * info.signZ
end

-- Where something dropped at (x, z) lands: a random spot within `radius`,
-- inside the arena's edges, on the same side of any pen fence, and that
-- `reachable(x, z)` (walls, height) says yes to. After `tries` tries, right
-- where it dropped, moved inside the edges.
function MapRules.dropSpot(
	map: any,
	x: number,
	z: number,
	radius: number,
	tries: number,
	random: () -> number,
	reachable: (number, number) -> boolean,
	nearest: number?
): (number, number)
	local limit = map.halfSize - map.edgeMargin
	local pen = MapRules.cowPenAt(map, x, z)
	for try = 1, tries do
		local angle = random() * math.pi * 2
		local from = if nearest and try * 3 <= tries * 2 then nearest else 0
		local distance = from + random() * (radius - from)
		local sx = math.clamp(x + math.cos(angle) * distance, -limit, limit)
		local sz = math.clamp(z + math.sin(angle) * distance, -limit, limit)
		if MapRules.cowPenAt(map, sx, sz) == pen and reachable(sx, sz) then
			return sx, sz
		end
	end
	return math.clamp(x, -limit, limit), math.clamp(z, -limit, limit)
end

-- The perches (MapBuilder.chameleonPerches: { position: Vector3-like with
-- X and Z }) in `territory` that no one sits on (`taken[perch]`).
function MapRules.freePerches(
	map: any,
	perches: { any },
	taken: { [any]: boolean },
	territory: string
): { any }
	local free = {}
	for _, perch in perches do
		if
			not taken[perch]
			and MapRules.territoryAt(map, perch.position.X, perch.position.Z) == territory
		then
			table.insert(free, perch)
		end
	end
	return free
end

-- Neighbouring and opposite territories of `territory` (by quarter).
function MapRules.relatives(map: any, territory: string): ({ string }, string?)
	local info = map.territories[territory]
	local neighbours, opposite = {}, nil
	for name, other in map.territories do
		if other.signX == -info.signX and other.signZ == -info.signZ then
			opposite = name
		elseif name ~= territory then
			table.insert(neighbours, name)
		end
	end
	table.sort(neighbours)
	return neighbours, opposite
end

-- Which territory's creatures spawn in `territory` this time, using `mix`
-- ({ native, neighbour, opposite } shares). `random()` returns [0, 1).
function MapRules.spawnSource(map: any, territory: string, mix: any, random: () -> number): string
	local roll = random()
	if roll < mix.native then
		return territory
	end
	local neighbours, opposite = MapRules.relatives(map, territory)
	if roll < mix.native + mix.neighbour and #neighbours > 0 then
		return neighbours[math.floor(random() * #neighbours) + 1]
	end
	return opposite or territory
end

-- Keeps a point inside a territory's quarter (and outside the field).
function MapRules.clampToTerritory(
	map: any,
	territory: string,
	x: number,
	z: number
): (number, number)
	local info = map.territories[territory]
	local low = map.edgeMargin
	local high = map.halfSize - map.edgeMargin
	local ax = math.clamp(x * info.signX, low, high)
	local az = math.clamp(z * info.signZ, low, high)
	local distance = MapRules.distanceFromCentre(ax, az)
	local minimum = map.Field.radius + map.edgeMargin
	if distance < minimum then
		ax, az = ax / distance * minimum, az / distance * minimum
	end
	return ax * info.signX, az * info.signZ
end

-- Conservatory inside (build 17A) -------------------------------------------

-- Where a conservatory statue's middle stands (x, z), outside its door,
-- and the way it faces (away from the building) as a flat direction.
function MapRules.statueSpot(map: any, statue: any): (number, number, number, number)
	local c = map.Conservatory
	local sx, sz = statue.side[1], statue.side[2]
	local distance = c.halfSize + c.statueOutside
	return sx * distance, sz * distance, sx, sz
end

-- A spawn spot in the corner with signs (signX, signZ): in front of the
-- corner bush, moved `offset` (-1 to 1) of the spread to one side.
-- Returns x, z and the facing direction (towards the middle).
function MapRules.conservatorySpawn(
	map: any,
	signX: number,
	signZ: number,
	offset: number
): (number, number, number, number)
	local spawn = map.Conservatory.spawn
	local root = math.sqrt(0.5)
	local side = offset * spawn.spread * root
	local x = signX * spawn.corner + side * signZ
	local z = signZ * spawn.corner - side * signX
	return x, z, -signX * root, -signZ * root
end

-- The corner plants: in each corner a bush in the corner, and along each
-- wall a flower pot then a bush. Each entry is { kind = "bush" or
-- "flower", x, z, colour (flowers) }.
function MapRules.cornerPlants(map: any): { any }
	local c = map.Conservatory
	local list = {}
	for _, corner in c.cornerColours do
		local sx, sz = corner.signX, corner.signZ
		local far = c.corner
		table.insert(list, { kind = "bush", x = sx * far, z = sz * far })
		for _, along in { { c.cornerFlower, "flower" }, { c.cornerBush, "bush" } } do
			local d, kind = along[1], along[2]
			local colour = if kind == "flower" then corner.colour else nil
			-- Along the north or south wall, then along the east or west.
			table.insert(list, { kind = kind, x = sx * d, z = sz * far, colour = colour })
			table.insert(list, { kind = kind, x = sx * far, z = sz * d, colour = colour })
		end
	end
	return list
end

-- The fountain's outer radius (its plinth or widest basin).
function MapRules.fountainRadius(map: any): number
	local widest = map.Conservatory.fountain.plinthWidth
	for _, tier in map.Conservatory.fountain.tiers do
		widest = math.max(widest, tier.diameter)
	end
	return widest / 2
end

-- The forest palisade (map.Forest.palisade): the line it stands on (studs
-- in from the map edge to the logs' middle), the gap the gate needs, and
-- each section as { x, z, alongX, length }: its middle, whether it runs
-- along x (the bottom edge) or z (the left edge), and its length. Each run
-- is cut into whole sections close to `sectionLength`.
function MapRules.palisadeSections(map: any): { { any } }
	local palisade = map.Forest.palisade
	local gate = map.Forest.gate
	local line = map.halfSize - palisade.inset
	local gapHalf = gate.leafWidth + gate.postDiameter
	local sections = {}
	local function run(from: number, to: number, alongX: boolean)
		local length = to - from
		if length <= 0 then
			return
		end
		local count = math.max(1, math.round(length / palisade.sectionLength))
		local each = length / count
		for i = 1, count do
			local along = from + (i - 0.5) * each
			if alongX then
				table.insert(sections, { along, line, true, each })
			else
				table.insert(sections, { -line, along, false, each })
			end
		end
	end
	-- Left edge stops short of the corner the bottom edge fills.
	run(palisade.left[1], math.min(palisade.left[2], line - palisade.inset), false)
	run(palisade.bottom[1], gate.x - gapHalf, true)
	run(gate.x + gapHalf, palisade.bottom[2], true)
	return sections
end

-- The chameleons' series of perches (build 26N): for each kind in `order`,
-- `counts[kind]` of the `perches` of that kind (each a table with a
-- `kind`), spread evenly through them in the order they were found. A
-- kind with fewer perches than its count gives all it has.
function MapRules.pickPerches(
	perches: { any },
	counts: { [string]: number },
	order: { string }
): { any }
	local picked = {}
	for _, kind in order do
		local ofKind = {}
		for _, perch in perches do
			if perch.kind == kind then
				table.insert(ofKind, perch)
			end
		end
		local want = math.min(counts[kind] or 0, #ofKind)
		for n = 1, want do
			local index = math.clamp(math.floor((n - 0.5) * #ofKind / want) + 1, 1, #ofKind)
			table.insert(picked, ofKind[index])
		end
	end
	return picked
end

-- `count` of `points` ({ x, z } each) spread as far apart as they can be
-- (build 26N: the chameleons' cacti round the desert). Starts with the
-- point farthest from the points' middle, then each time takes the point
-- farthest from all taken so far. Returns them in that order.
function MapRules.spreadPoints(points: { { number } }, count: number): { { number } }
	local picked = {}
	if #points == 0 then
		return picked
	end
	local mx, mz = 0, 0
	for _, p in points do
		mx += p[1] / #points
		mz += p[2] / #points
	end
	local nearest = {}
	for i, p in points do
		nearest[i] = (p[1] - mx) ^ 2 + (p[2] - mz) ^ 2
	end
	while #picked < math.min(count, #points) do
		local best, bestDistance = nil, -1
		for i, distance in nearest do
			if distance > bestDistance then
				best, bestDistance = i, distance
			end
		end
		local chosen = points[best :: number]
		table.insert(picked, chosen)
		for i, p in points do
			local distance = (p[1] - chosen[1]) ^ 2 + (p[2] - chosen[2]) ^ 2
			if #picked == 1 or distance < nearest[i] then
				nearest[i] = distance
			end
		end
	end
	return picked
end

return table.freeze(MapRules)
