--[[
	Moves and animates the centipedes' models (tagged CentipedeModel.tag):
	every frame each model part goes to its place from the centipede's root
	part (which the server moves). The legs step in a wave from the head
	to the tail, the body sways in a slight S and the antennae wave. When
	it gets a fright (the server sets `FleeStart` and `FleeSeconds` on the
	root) it runs off with a bigger S, the head jumping first; the walk
	eases out and back in around it. Its crawler loop is in
	Controllers/CreatureSounds.

	Moves come from Config/CentipedeMoves in model space; `CentipedeOrigin`,
	`CentipedeSigns` and `CentipedeScale` on the root turn them into the
	root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CentipedeModel = require(ReplicatedStorage.Shared.Config.CentipedeModel)
local CentipedeMoves = require(ReplicatedStorage.Shared.Config.CentipedeMoves)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Centipedes = {}

type PartState = {
	part: BasePart,
	-- Indexes into the moves, inner moves first (the preview nests later
	-- moves inside earlier ones, so they turn the part first).
	moves: { number },
}

type State = {
	parts: { PartState },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local states: { [BasePart]: State } = {}

-- The moves with their keys in Motion.pose's form: the short keys
-- { share, offset x, y, z, quaternion x, y, z, w } get the scale 1, 1, 1.
type Move = {
	parts: { string },
	hinge: { number },
	event: string?,
	still: boolean?,
	keys: { { number } },
}
local moves: { Move } = {}
for _, move in CentipedeMoves.moves do
	local keys = {}
	for _, k in move.keys do
		table.insert(keys, { k[1], k[2], k[3], k[4], 1, 1, 1, k[5], k[6], k[7], k[8] })
	end
	table.insert(moves, {
		parts = move.parts,
		hinge = move.hinge,
		event = move.event,
		still = move.still,
		keys = keys,
	})
end

-- Which moves turn each part, by name.
local movesFor: { [string]: { number } } = {}
for index = #moves, 1, -1 do
	for _, name in moves[index].parts do
		movesFor[name] = movesFor[name] or {}
		table.insert(movesFor[name], index)
	end
end

-- Parts can reach the client a few at a time (streaming), so this runs
-- again whenever one arrives; a part missed here would stay behind.
local function collect(state: State, root: BasePart)
	state.dirty = false
	state.parts = {}
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and typeof(part:GetAttribute("RestOffset")) == "CFrame" then
			table.insert(state.parts, { part = part, moves = movesFor[part.Name] or {} })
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

type Turn = { hinge: Vector3, move: Vector3, rotation: CFrame }

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(CentipedeModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("CentipedeOrigin")
		local signs = root:GetAttribute("CentipedeSigns")
		local scale = root:GetAttribute("CentipedeScale")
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
		local phase = root:GetAttribute("CentipedePhase")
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
		-- The flee is drawn for CentipedeMoves.fleeSeconds; one cut short
		-- (the way was blocked) stops where it was cut.
		local flee = if elapsed then elapsed / CentipedeMoves.fleeSeconds else nil
		local walk = if elapsed
			then Motion.stillBlend(elapsed, seconds :: number, CentipedeModel.blendSeconds)
			else 1

		-- Each move's pose now, in the root's space. An import that
		-- mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Y * signs.Z
		local turns: { [number]: Turn } = {}
		for index, move in moves do
			local share, blend = nil, 1
			if move.event then
				share = flee
			else
				share = (clock / CentipedeMoves.loopSeconds) % 1
				if move.still then
					blend = walk
				end
			end
			if share == nil or blend <= 0 then
				continue
			end
			local offset, _, q = Motion.pose(move.keys, share, true, blend)
			turns[index] = {
				hinge = origin
					+ Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3]) * signs * scale,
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
			}
		end

		for _, item in state.parts do
			local part = item.part
			local cf = part:GetAttribute("RestOffset") :: CFrame
			for _, index in item.moves do
				local turn = turns[index]
				if turn == nil then
					continue
				end
				local position = turn.hinge
					+ turn.move
					+ turn.rotation:VectorToWorldSpace(cf.Position - turn.hinge)
				cf = CFrame.new(position) * turn.rotation * cf.Rotation
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Centipedes.start()
	CollectionService:GetInstanceRemovedSignal(CentipedeModel.tag):Connect(function(root)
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

return Centipedes
