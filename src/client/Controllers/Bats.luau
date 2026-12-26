--[[
	Flies and animates the flying bats' models (tagged BatModel.tag, build
	27A). Each bat flies its loop from Config/BatPaths: the client finds
	where it is on the loop from the server's clock (`BatPath`, `BatStart`,
	`BatFrom` on the root), so it moves smoothly between the server's
	updates, and follows the server's height (which rises over low things
	and in a fright). It leans into turns.

	The wings play the stroke and glide loop (Config/BatMoves). In a
	fright (`FleeStart`, `FleeSeconds` on the root) they play the flee's
	quick strokes and glide, blended in and out over
	BatModel.fleeBlendSeconds. At each potting shed door the wings hold
	the stroke's narrowest pose (BatModel.tuckStroke) to fit through, the
	bat glides between the doors, and the stroke carries on from the
	narrow pose after it.

	While the wings aren't flapping the client sets `Gliding` on the root
	(locally), so Controllers/CreatureSounds only plays the flap sound
	while they flap. Moves are in model space; `BatOrigin`, `BatSigns` and
	`BatScale` on the root turn them into the root's space. The wings fold
	by stretching, so the client also sets their Size (from `RestSize`).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BatFlight = require(ReplicatedStorage.Shared.Rules.BatFlight)
local BatModel = require(ReplicatedStorage.Shared.Config.BatModel)
local BatMoves = require(ReplicatedStorage.Shared.Config.BatMoves)
local BatPaths = require(ReplicatedStorage.Shared.Config.BatPaths)
local Deciduodocus = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local HillsShape = require(ReplicatedStorage.Shared.Config.HillsShape)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Bats = {}

type PartState = {
	part: BasePart,
	-- Indexes into BatMoves.groups, inner groups first (the preview nests
	-- later moves inside earlier ones, so they turn the part first).
	groups: { number },
	size: Vector3,
}

type State = {
	parts: { PartState },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- Its own stroke clock (seconds), the height it is drawn at, its
	-- lean (degrees) and whether it was gliding last frame.
	clock: number,
	y: number?,
	-- The height the server last put the root at, and where this client
	-- last put the root (to tell the server's updates from its own).
	serverY: number?,
	placed: Vector3?,
	bank: number,
	gliding: boolean?,
}

type Pose = { offset: Vector3, scale: Vector3, q: { number } }

local states: { [BasePart]: State } = {}
local paths: { BatFlight.Path } = {}
-- The loops as they are in Config, and the ones they are changing over from
-- since a player's tree came or went (server time), as the server does it.
local basePaths: { BatFlight.Path } = {}
local oldPaths: { BatFlight.Path } = {}
local changedAt = -math.huge
local treeSum = 0

local function bendPaths(now: number)
	local spots, sum = MapRules.treeSpots(CollectionService:GetTagged(Deciduodocus.tag))
	if sum == treeSum then
		return
	end
	treeSum = sum
	local layout = MapRules.forestLayout(Map)
	local function blocked(x: number, z: number): boolean
		return MapRules.batBlocked(Map, HillsShape, layout, BatModel.wingReach, x, z)
	end
	local over = BatFlight.over(now - changedAt, BatModel.treeSeconds)
	for index, base in basePaths do
		local old = oldPaths[index]
		oldPaths[index] = if old == paths[index]
			then old
			else BatFlight.mix(old, paths[index], over)
		paths[index] = BatFlight.bend(
			base,
			spots,
			BatModel.treeClear,
			BatModel.treeBlends,
			BatModel.treeSteepest,
			blocked
		)
	end
	changedAt = now
end

local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local REST: Pose = { offset = Vector3.zero, scale = Vector3.one, q = { 0, 0, 0, 1 } }

-- Which groups move each part, by name ("all" groups move every part).
local groupsFor: { [string]: { number } } = {}
local allGroups: { number } = {}
for index = #BatMoves.groups, 1, -1 do
	local group = BatMoves.groups[index]
	if group.all then
		table.insert(allGroups, index)
	else
		for _, name in group.parts do
			groupsFor[name] = groupsFor[name] or {}
			table.insert(groupsFor[name], index)
		end
	end
end

-- The loop's share where the wings are narrowest (the shed tuck), and
-- where the stroke ends and the glide begins.
local tuckShare = BatModel.tuckStroke * BatMoves.strokeSeconds / BatMoves.loopSeconds
local strokeShare = BatMoves.strokes * BatMoves.strokeSeconds / BatMoves.loopSeconds
-- The glide's middle: the wings' pose inside the shed.
local glideShare = (strokeShare + 1) / 2

-- Parts can reach the client a few at a time (streaming), so this runs
-- again whenever one arrives; a part missed here would stay behind.
local function collect(state: State, root: BasePart)
	state.dirty = false
	state.parts = {}
	for _, part in root:GetDescendants() do
		if
			part:IsA("BasePart")
			and typeof(part:GetAttribute("RestOffset")) == "CFrame"
			and typeof(part:GetAttribute("RestSize")) == "Vector3"
		then
			local groups = table.clone(groupsFor[part.Name] or {})
			for _, index in allGroups do
				table.insert(groups, index)
			end
			table.insert(state.parts, { part = part, groups = groups, size = part.Size })
		end
	end
end

local function newState(root: BasePart): State
	local phase = root:GetAttribute("BatPhase")
	local state: State = {
		parts = {},
		dirty = true,
		connections = {},
		clock = if type(phase) == "number" then phase else 0,
		bank = 0,
	}
	local function mark()
		state.dirty = true
	end
	table.insert(state.connections, root.DescendantAdded:Connect(mark))
	table.insert(state.connections, root.DescendantRemoving:Connect(mark))
	return state
end

local function pose(keys: { { number } }, share: number): Pose
	local offset, scale, q = Motion.pose(keys, share, true)
	return {
		offset = Vector3.new(offset[1], offset[2], offset[3]),
		scale = Vector3.new(scale[1], scale[2], scale[3]),
		q = q,
	}
end

-- `a` blended towards `b` by `f` (0 is `a`).
local function blend(a: Pose, b: Pose, f: number): Pose
	if f <= 0 then
		return a
	elseif f >= 1 then
		return b
	end
	return {
		offset = a.offset:Lerp(b.offset, f),
		scale = a.scale:Lerp(b.scale, f),
		q = Motion.slerp(a.q, b.q, f),
	}
end

-- Where the bat is drawn: on its loop by the server's clock, at the
-- height the server last gave (followed smoothly), leaning into turns.
-- Returns its frame without the lean, with it, and how far round it is.
local function flightFrame(
	root: BasePart,
	state: State,
	now: number,
	dt: number
): (CFrame?, CFrame?, number)
	local index = root:GetAttribute("BatPath")
	local start = root:GetAttribute("BatStart")
	local from = root:GetAttribute("BatFrom")
	local path = if type(index) == "number" then paths[index] else nil
	if path == nil or type(start) ~= "number" or type(from) ~= "number" then
		return nil, nil, 0
	end
	local distance = (now - start) * BatModel.speed + from
	local over = BatFlight.over(now - changedAt, BatModel.treeSeconds)
	local x, z, dx, dz = BatFlight.between(oldPaths[index :: number], path, over, distance)
	-- The root is also moved here each frame: a position that isn't the
	-- one put there last frame is the server's.
	if state.placed == nil or not root.Position:FuzzyEq(state.placed :: Vector3, 1e-3) then
		state.serverY = root.Position.Y
	end
	local serverY = state.serverY :: number
	if state.y == nil then
		state.y = serverY
	end
	state.y = (state.y :: number)
		+ (serverY - (state.y :: number)) * (1 - math.exp(-BatModel.heightFollow * dt))
	local turn = BatFlight.turn(path, distance, BatModel.bankStuds)
	local bank = BatFlight.bank(turn, BatModel.bankPerTurn, BatModel.bankMax)
	state.bank += (bank - state.bank) * (1 - math.exp(-BatModel.bankFollow * dt))
	local position = Vector3.new(x, state.y :: number, z)
	local level = CFrame.lookAt(position, position + Vector3.new(dx, 0, dz))
	-- A right turn (+x towards +z) dips the right wing.
	return level, level * CFrame.Angles(0, 0, -math.rad(state.bank)), distance
end

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	bendPaths(now)
	local parts, frames = {}, {}
	local shed = Map.Grassland.shed
	for _, root in CollectionService:GetTagged(BatModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("BatOrigin")
		local signs = root:GetAttribute("BatSigns")
		local scale = root:GetAttribute("BatScale")
		if typeof(origin) ~= "Vector3" or typeof(signs) ~= "Vector3" or type(scale) ~= "number" then
			continue
		end
		local state = states[root]
		if state == nil then
			state = newState(root)
			states[root] = state
		end
		if state.dirty then
			collect(state, root)
		end
		local level, frame = flightFrame(root, state, now, dt)
		if level == nil or frame == nil then
			continue
		end

		-- The fright, seconds in (nil when not frightened).
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local elapsed: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			if now - start >= 0 and now - start < seconds then
				elapsed = now - start
			end
		end
		local fleeWeight = 0
		if elapsed then
			fleeWeight = math.clamp(
				math.min(elapsed, (seconds :: number) - elapsed) / BatModel.fleeBlendSeconds,
				0,
				1
			)
		end

		-- At each shed door the wings hold their narrowest pose, and
		-- between the doors the bat glides (build 27G, Wylie); the stroke
		-- goes on from the narrow pose once it is out.
		local position = level.Position
		local tuck =
			BatFlight.doorTuck(shed, BatModel.tuckMargin, BatModel.tuckEase, position.X, position.Z)
		local inside = BatFlight.inBox(shed, position.X, position.Z)
		if tuck >= 0.999 or inside then
			state.clock = tuckShare * BatMoves.loopSeconds
		else
			state.clock += dt
		end
		local share = (state.clock / BatMoves.loopSeconds) % 1

		local flapping = if elapsed
			then elapsed < BatMoves.fleeClimbSeconds
			else share < strokeShare and tuck < 0.5 and not inside
		if state.gliding ~= not flapping then
			state.gliding = not flapping
			root:SetAttribute("Gliding", not flapping)
		end

		-- Each group's pose now, in the root's space. An import that
		-- mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Y * signs.Z
		local turns = {}
		for index, group in BatMoves.groups do
			local current = pose(group.loop, if inside then glideShare else share)
			if tuck > 0 then
				current = blend(current, pose(group.loop, tuckShare), tuck)
			end
			if elapsed and fleeWeight > 0 then
				local flee = if group.flee
					then pose(group.flee, elapsed / (seconds :: number))
					else REST
				current = blend(current, flee, fleeWeight)
			end
			local q = current.q
			turns[index] = {
				hinge = origin
					+ Vector3.new(group.hinge[1], group.hinge[2], group.hinge[3])
						* signs
						* scale,
				move = current.offset * signs * scale,
				rotation = CFrame.new(
					0,
					0,
					0,
					q[1] * mirror * signs.X,
					q[2] * mirror * signs.Y,
					q[3] * mirror * signs.Z,
					q[4]
				),
				scale = if current.scale:FuzzyEq(Vector3.one, 1e-4) then nil else current.scale,
			}
		end

		for _, item in state.parts do
			local part = item.part
			local cf = part:GetAttribute("RestOffset") :: CFrame
			local grow = Vector3.one
			for _, index in item.groups do
				local turn = turns[index]
				local offset = cf.Position - turn.hinge
				local stretch = turn.scale
				if stretch then
					-- Stretch along the root's axes: the part's own axes
					-- grow by how far each now lies along them.
					local factors = {}
					for a, axis in AXES do
						factors[a] = (cf:VectorToWorldSpace(axis) * stretch).Magnitude
					end
					grow *= Vector3.new(factors[1], factors[2], factors[3])
					offset *= stretch
				end
				local placed = turn.hinge + turn.move + turn.rotation:VectorToWorldSpace(offset)
				cf = CFrame.new(placed) * turn.rotation * cf.Rotation
			end
			local size = (part:GetAttribute("RestSize") :: Vector3) * grow
			if not size:FuzzyEq(item.size, 1e-3) then
				item.size = size
				part.Size = size
			end
			table.insert(parts, part)
			table.insert(frames, frame * cf)
		end
		-- The root (the hit block, with the label) moves smoothly here too;
		-- the server's next update puts it back where the server has it.
		state.placed = level.Position
		table.insert(parts, root)
		table.insert(frames, level)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Bats.start()
	for index, info in BatPaths.paths do
		local path = BatFlight.sample(info.points, BatPaths.step)
		basePaths[index], oldPaths[index], paths[index] = path, path, path
	end
	CollectionService:GetInstanceRemovedSignal(BatModel.tag):Connect(function(root)
		local state = states[root :: BasePart]
		if state then
			for _, connection in state.connections do
				connection:Disconnect()
			end
		end
		states[root :: BasePart] = nil
	end)
	RunService.RenderStepped:Connect(step)
end

return Bats
