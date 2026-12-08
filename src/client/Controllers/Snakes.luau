--[[
	Moves and animates the snakes' models (tagged SnakeModel.tag): every
	frame each model part goes to its place from the snake's root part
	(which the server moves). The body slithers from a tight S to a loose
	one and back, and the tongue flicks in and out on its own clock. When
	it gets a fright (the server sets `FleeStart` and `FleeSeconds` on the
	root) the snake jumps into its coils, squints, rattles its raised tail
	and uncoils; the slither eases out and back in around it. The hiss and
	the rattle play on the snake while it is coiled.

	Moves come from Config/SnakeMoves in model space; `SnakeOrigin`,
	`SnakeSigns` and `SnakeScale` on the root turn them into the root's
	space. Body pieces stretch along the coil, so the client also sets
	their Size (from `RestSize`).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local SnakeModel = require(ReplicatedStorage.Shared.Config.SnakeModel)
local SnakeMoves = require(ReplicatedStorage.Shared.Config.SnakeMoves)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local Snakes = {}

type PartState = {
	part: BasePart,
	-- Indexes into SnakeMoves, inner moves first (the preview nests later
	-- moves inside earlier ones, so they turn the part first).
	moves: { number },
	transparency: number,
	size: Vector3,
}

type State = {
	parts: { PartState },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
	hissFor: number?,
	rattle: Sound?,
}

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name.
local movesFor: { [string]: { number } } = {}
for index = #SnakeMoves, 1, -1 do
	for _, name in SnakeMoves[index].parts do
		movesFor[name] = movesFor[name] or {}
		table.insert(movesFor[name], index)
	end
end

local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }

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
			table.insert(state.parts, {
				part = part,
				moves = movesFor[part.Name] or {},
				transparency = part.Transparency,
				size = part.Size,
			})
		end
	end
end

local function newState(root: BasePart): State
	local state: State = { parts = {}, dirty = true, connections = {} }
	local function mark()
		state.dirty = true
	end
	table.insert(state.connections, root.DescendantAdded:Connect(mark))
	table.insert(state.connections, root.DescendantRemoving:Connect(mark))
	return state
end

local function newSound(name: string, root: BasePart): Sound?
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume
	sound.RollOffMaxDistance = SnakeModel.soundDistance
	sound.Parent = root
	return sound
end

-- The hiss as the coil starts, then the rattle looped until it uncoils.
local function playSounds(
	state: State,
	root: BasePart,
	start: number,
	elapsed: number?,
	seconds: number
)
	if elapsed and state.hissFor ~= start then
		state.hissFor = start
		local hiss = newSound(SnakeModel.hissSound, root)
		if hiss then
			hiss.Ended:Once(function()
				hiss:Destroy()
			end)
			hiss:Play()
		end
	end
	local rattling = elapsed ~= nil
		and elapsed >= SnakeModel.rattleFrom
		and elapsed < SnakeModel.rattleUntil * seconds
	if rattling and state.rattle == nil then
		local rattle = newSound(SnakeModel.rattleSound, root)
		if rattle then
			rattle.Looped = true
			rattle:Play()
			state.rattle = rattle
		end
	elseif not rattling and state.rattle then
		state.rattle:Destroy()
		state.rattle = nil
	end
end

type Turn = { hinge: Vector3, move: Vector3, rotation: CFrame, scale: Vector3?, opacity: number? }

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(SnakeModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("SnakeOrigin")
		local signs = root:GetAttribute("SnakeSigns")
		local scale = root:GetAttribute("SnakeScale")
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
		local phase = root:GetAttribute("SnakePhase")
		local clock = now + (if type(phase) == "number" then phase else 0)

		-- The flee, as a share of its length (nil when not fleeing).
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local elapsed: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			if now - start >= 0 and now - start < seconds then
				elapsed = now - start
			end
		end
		playSounds(
			state,
			root,
			if type(start) == "number" then start else 0,
			elapsed,
			if type(seconds) == "number" then seconds else 0
		)
		local flee = if elapsed then elapsed / (seconds :: number) else nil
		local slither = if elapsed
			then Motion.stillBlend(elapsed, seconds :: number, SnakeModel.blendSeconds)
			else 1

		-- Each move's pose now, in the root's space. An import that
		-- mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Y * signs.Z
		local turns: { [number]: Turn } = {}
		for index, move in SnakeMoves do
			local share, blend = nil, 1
			if move.event then
				share = flee
			elseif move.seconds then
				share = (clock / move.seconds) % 1
			else
				share = (clock / SnakeModel.loopSeconds) % 1
				if move.still then
					blend = slither
				end
			end
			if share == nil or blend <= 0 then
				continue
			end
			local offset, size, q, opacity = Motion.pose(move.keys, share, move.linear, blend)
			local hinge = origin
				+ Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3]) * signs * scale
			local stretch = Vector3.new(size[1], size[2], size[3])
			turns[index] = {
				hinge = hinge,
				move = Vector3.new(offset[1], offset[2], offset[3]) * signs * scale,
				rotation = CFrame.new(
					0,
					0,
					0,
					q[1] * mirror * signs.X,
					q[2] * mirror * signs.Y,
					q[3] * mirror * signs.Z,
					q[4]
				),
				scale = if stretch:FuzzyEq(Vector3.one, 1e-4) then nil else stretch,
				opacity = if #move.keys[1] >= 12 then opacity else nil,
			}
		end

		for _, item in state.parts do
			local part = item.part
			local cf = part:GetAttribute("RestOffset") :: CFrame
			local grow = Vector3.one
			local transparency = 0
			for _, index in item.moves do
				local move = SnakeMoves[index]
				local turn = turns[index]
				if turn == nil then
					if move.hiddenAtRest then
						transparency = 1
					end
					continue
				end
				local position = cf.Position - turn.hinge
				local stretch = turn.scale
				if stretch then
					-- Stretch along the root's axes: the part's own axes
					-- grow by how far each now lies along them.
					local factors = {}
					for a, axis in AXES do
						factors[a] = (cf:VectorToWorldSpace(axis) * stretch).Magnitude
					end
					grow *= Vector3.new(factors[1], factors[2], factors[3])
					position *= stretch
				end
				position = turn.hinge + turn.move + turn.rotation:VectorToWorldSpace(position)
				cf = CFrame.new(position) * turn.rotation * cf.Rotation
				if turn.opacity then
					transparency = 1 - turn.opacity
				end
			end
			if transparency ~= item.transparency then
				item.transparency = transparency
				part.Transparency = transparency
			end
			local size = (part:GetAttribute("RestSize") :: Vector3) * grow
			if not size:FuzzyEq(item.size, 1e-3) then
				item.size = size
				part.Size = size
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Snakes.start()
	CollectionService:GetInstanceRemovedSignal(SnakeModel.tag):Connect(function(root)
		local state = states[root :: BasePart]
		if state then
			for _, connection in state.connections do
				connection:Disconnect()
			end
			if state.rattle then
				state.rattle:Destroy()
			end
		end
		states[root :: BasePart] = nil
	end)
	RunService.RenderStepped:Connect(step)
end

return Snakes
