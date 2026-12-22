--[[
	Animates the sleeping bats' models (tagged SleepingBatModel.tag, build
	27D): each rocks a little from its feet every few seconds and stretches
	its wings out a little once a loop, its closed eyes peeking open a
	crack meanwhile (Config/SleepingBatMoves), on its own
	clock (`SleepingBatPhase` on the root). The bats don't move: the server
	puts each root under its branch or the cave's roof.

	Moves are in model space; `SleepingBatOrigin`, `SleepingBatSigns` and
	`SleepingBatScale` on the root turn them into the root's space. The
	eyes open by stretching, so the client also sets their Size (from
	`RestSize`), and they and the closed eye lines fade in and out.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local SleepingBatModel = require(ReplicatedStorage.Shared.Config.SleepingBatModel)
local SleepingBatMoves = require(ReplicatedStorage.Shared.Config.SleepingBatMoves)

local SleepingBats = {}

type PartState = {
	part: BasePart,
	-- Indexes into SleepingBatMoves.groups, inner groups first.
	groups: { number },
	size: Vector3,
	transparency: number,
}

type State = {
	parts: { PartState },
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local states: { [BasePart]: State } = {}

local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }

-- Which groups move each part, by name ("all" groups move every part).
local groupsFor: { [string]: { number } } = {}
local allGroups: { number } = {}
for index = #SleepingBatMoves.groups, 1, -1 do
	local group = SleepingBatMoves.groups[index]
	if group.all then
		table.insert(allGroups, index)
	else
		for _, name in group.parts do
			groupsFor[name] = groupsFor[name] or {}
			table.insert(groupsFor[name], index)
		end
	end
end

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
			table.insert(state.parts, {
				part = part,
				groups = groups,
				size = part.Size,
				transparency = part.Transparency,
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

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(SleepingBatModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("SleepingBatOrigin")
		local signs = root:GetAttribute("SleepingBatSigns")
		local scale = root:GetAttribute("SleepingBatScale")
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
		local phase = root:GetAttribute("SleepingBatPhase")
		local clock = now + (if type(phase) == "number" then phase else 0)
		local share = (clock / SleepingBatMoves.loopSeconds) % 1

		-- Each group's pose now, in the root's space. An import that
		-- mirrored one axis turns the other way round.
		local mirror = signs.X * signs.Y * signs.Z
		local turns = {}
		for index, group in SleepingBatMoves.groups do
			local offset, size, q, opacity = Motion.pose(group.loop, share, true)
			local stretch = Vector3.new(size[1], size[2], size[3])
			turns[index] = {
				hinge = origin
					+ Vector3.new(group.hinge[1], group.hinge[2], group.hinge[3])
						* signs
						* scale,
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
				opacity = if #group.loop[1] >= 12 then opacity else nil,
			}
		end

		for _, item in state.parts do
			local part = item.part
			local cf = part:GetAttribute("RestOffset") :: CFrame
			local grow = Vector3.one
			local transparency = 0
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
			table.insert(parts, item.part)
			table.insert(frames, root.CFrame * cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function SleepingBats.start()
	CollectionService:GetInstanceRemovedSignal(SleepingBatModel.tag):Connect(function(root)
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

return SleepingBats
