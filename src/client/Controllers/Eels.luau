--[[
	Moves and animates the eels' models (tagged EelModel.tag): every frame
	each model part goes to its place from the eel's root part (which the
	server moves). The body swims in an S wave, the jaw opens and shuts on
	its own clock and the side fins paddle. When it gets a fright (the
	server sets `FleeStart` and `FleeSeconds` on the root) it leaps up in
	an arch and swims away fast; the normal swim eases out and back in
	around it. Out of the water (`Stranded` on the root) it wriggles: the
	S wave runs EelModel.wriggleWaveRate times as fast.

	Moves come from Config/EelMoves in model space; `EelOrigin`,
	`EelSigns` and `EelScale` on the root turn them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EelModel = require(ReplicatedStorage.Shared.Config.EelModel)
local EelMoves = require(ReplicatedStorage.Shared.Config.EelMoves)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Eels = {}

type PartState = {
	part: BasePart,
	-- Indexes into EelMoves.moves, inner moves first (the preview nests
	-- later moves inside earlier ones, so they turn the part first).
	moves: { number },
}

type State = {
	parts: { PartState },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The swim's own clock (seconds), so it can run faster on land
	-- without jumping.
	clock: number,
}

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name.
local movesFor: { [string]: { number } } = {}
for index = #EelMoves.moves, 1, -1 do
	for _, name in EelMoves.moves[index].parts do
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
			table.insert(state.parts, {
				part = part,
				moves = movesFor[part.Name] or {},
			})
		end
	end
end

local function newState(root: BasePart): State
	local phase = root:GetAttribute("EelPhase")
	local state: State = {
		parts = {},
		dirty = true,
		connections = {},
		clock = if type(phase) == "number" then phase else 0,
	}
	local function mark()
		state.dirty = true
	end
	table.insert(state.connections, root.DescendantAdded:Connect(mark))
	table.insert(state.connections, root.DescendantRemoving:Connect(mark))
	return state
end

type Turn = { hinge: Vector3, move: Vector3, rotation: CFrame }

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(EelModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("EelOrigin")
		local signs = root:GetAttribute("EelSigns")
		local scale = root:GetAttribute("EelScale")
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
		local rate = if root:GetAttribute("Stranded") == true then EelModel.wriggleWaveRate else 1
		state.clock += dt * rate
		local phase = root:GetAttribute("EelPhase")
		local ownClock = now + (if type(phase) == "number" then phase else 0)

		-- The flee, as a share of its length (nil when not fleeing).
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local elapsed: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			if now - start >= 0 and now - start < seconds then
				elapsed = now - start
			end
		end
		local flee = if elapsed then elapsed / (seconds :: number) else nil
		local swim = if elapsed
			then Motion.stillBlend(elapsed, seconds :: number, EelModel.blendSeconds)
			else 1

		-- Each move's pose now, in the root's space. An import that
		-- mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Y * signs.Z
		local turns: { [number]: Turn } = {}
		for index, move in EelMoves.moves do
			local share, blend = nil, 1
			if move.event then
				share = flee
			elseif move.seconds then
				-- The jaw, on its own clock.
				share = (ownClock / move.seconds) % 1
			else
				share = (state.clock / EelMoves.loopSeconds) % 1
				if move.still then
					blend = swim
				end
			end
			if share == nil or blend <= 0 then
				continue
			end
			local offset, _, q = Motion.pose(move.keys, share, move.linear, blend)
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
			local cf = item.part:GetAttribute("RestOffset") :: CFrame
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
			table.insert(parts, item.part)
			table.insert(frames, root.CFrame * cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Eels.start()
	CollectionService:GetInstanceRemovedSignal(EelModel.tag):Connect(function(root)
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

return Eels
