--[[
	Moves and animates the wasps' models (tagged WaspModel.tag): every frame
	each model part goes to its place from the wasp's root part (which the
	server moves, and lifts while the wasp flees). The wings, the outer
	antennae and the legs move all the time. When it gets a fright (the
	server sets `FleeStart` and `FleeSeconds` on the root) the wasp tips
	nose up, its legs reach forward and its tail swings back and down.

	Moves come from Config/WaspModel in model space; `WaspOrigin`,
	`WaspSigns` and `WaspScale` on the root turn them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local WaspModel = require(ReplicatedStorage.Shared.Config.WaspModel)

local Wasps = {}

type State = {
	parts: { BasePart },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local states: { [BasePart]: State } = {}

-- Moves in the order they turn a part: inner moves first (the preview
-- nests later moves inside earlier ones), then those for the whole wasp.
local order = {}
for i = #WaspModel.moves, 1, -1 do
	if WaspModel.moves[i].parts ~= "all" then
		table.insert(order, WaspModel.moves[i])
	end
end
for _, move in WaspModel.moves do
	if move.parts == "all" then
		table.insert(order, move)
	end
end

-- Parts can reach the client a few at a time (streaming), so this runs
-- again whenever one arrives; a part missed here would stay behind.
local function collect(state: State, root: BasePart)
	state.dirty = false
	state.parts = {}
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and typeof(part:GetAttribute("RestOffset")) == "CFrame" then
			table.insert(state.parts, part)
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

local function vec(v: { number }): Vector3
	return Vector3.new(v[1], v[2], v[3])
end

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(WaspModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("WaspOrigin")
		local signs = root:GetAttribute("WaspSigns")
		local scale = root:GetAttribute("WaspScale")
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
		local phase = root:GetAttribute("WaspPhase")
		local clock = now + (if type(phase) == "number" then phase else 0)

		-- The flee, as a share of its length (nil when not fleeing).
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local flee: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			local elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				flee = elapsed / seconds
			end
		end

		-- Each move's turn now, as a turn about a hinge in the root's space.
		-- An import that mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Z
		local turns: { [any]: CFrame } = {}
		for _, move in order do
			local degrees = 0
			if move.event then
				if flee then
					local _, _, turn = Motion.keys(move.keys, flee)
					degrees = turn
				end
			else
				degrees =
					Motion.flap(clock, WaspModel.loopSeconds / move.cycles, move.from, move.to)
			end
			if degrees ~= 0 then
				local hinge = origin + vec(move.hinge) * signs * scale
				local axis = vec(move.axis) * signs
				turns[move] = CFrame.new(hinge)
					* CFrame.fromAxisAngle(axis, math.rad(degrees * mirror))
					* CFrame.new(-hinge)
			end
		end

		for _, part in state.parts do
			local cf = part:GetAttribute("RestOffset") :: CFrame
			for _, move in order do
				local turn = turns[move]
				if turn and (move.parts == "all" or table.find(move.parts, part.Name)) then
					cf = turn * cf
				end
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Wasps.start()
	CollectionService:GetInstanceRemovedSignal(WaspModel.tag):Connect(function(root)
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

return Wasps
