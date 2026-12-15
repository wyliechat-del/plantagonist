--[[
	Moves and animates the bull ants' models (tagged BullAntModel.tag):
	every frame each model part goes to its place from the ant's root part
	(which the server moves). The normal loop is the tripod walk, on the
	server's clock plus the root's `BullAntPhase`; the antennae punch
	forward all the time on their own clock. When it gets a fright (the
	server sets `FleeStart` and `FleeSeconds` on the root and keeps it
	still, facing the plant) angry lids drop over its eyes, the tail rises,
	the head drops and the mandibles snap; each snap plays
	BullAntModel.snapSound from the ant.

	Moves come from Config/BullAntMoves in model space, outermost first;
	`BullAntOrigin`, `BullAntSigns` and `BullAntScale` on the root turn
	them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local BullAntModel = require(ReplicatedStorage.Shared.Config.BullAntModel)
local BullAntMoves = require(ReplicatedStorage.Shared.Config.BullAntMoves)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local BullAnts = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The flee (its FleeStart) and how many of its snaps have played.
	fleeStart: number?,
	snapsPlayed: number,
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #BullAntMoves.moves, 1, -1 do
	for _, name in BullAntMoves.moves[index].parts do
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
		if
			part:IsA("BasePart")
			and typeof(part:GetAttribute("RestOffset")) == "CFrame"
			and typeof(part:GetAttribute("RestSize")) == "Vector3"
		then
			table.insert(state.parts, part)
		end
	end
end

local function newState(root: BasePart): State
	local state: State = { parts = {}, dirty = true, connections = {}, snapsPlayed = 0 }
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

-- Moves a part's pose as a preview pivot does: stretches it by `scale`
-- (per root axis) about `hinge`, turns it `turn` degrees about `axis`
-- through `hinge`, then moves it by `offset`. All in the root's space.
local function move(
	pose: Pose,
	hinge: Vector3,
	offset: Vector3,
	scale: Vector3,
	axis: Vector3,
	turn: number
)
	local cf = pose.cf
	if scale ~= Vector3.one then
		local position = hinge + (cf.Position - hinge) * scale
		local function along(a: Vector3): number
			return (cf:VectorToWorldSpace(a) * scale).Magnitude
		end
		pose.size *= Vector3.new(along(Vector3.xAxis), along(Vector3.yAxis), along(Vector3.zAxis))
		cf = cf.Rotation + position
	end
	if turn ~= 0 then
		cf = CFrame.new(hinge)
			* CFrame.fromAxisAngle(axis, math.rad(turn))
			* CFrame.new(-hinge)
			* cf
	end
	pose.cf = cf + offset
end

-- Plays the snap sound once, from the ant (heard like the creature
-- sounds: full near, gone by Sounds.creatureSilent).
local function snap(root: BasePart)
	local id = Sounds.ids[BullAntModel.snapSound]
	if id == nil or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy[BullAntModel.snapSound] or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = Sounds.creatureFull
	sound.RollOffMaxDistance = Sounds.creatureSilent
	sound.Parent = root
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
end

-- Plays each snap's sound once, as the flee passes its time.
local function playSnaps(state: State, root: BasePart, start: any, flee: number?)
	if flee == nil then
		state.fleeStart = nil
		return
	end
	if state.fleeStart ~= start then
		state.fleeStart = start
		state.snapsPlayed = 0
		-- Joining part way through a flee: only the snaps still to come.
		for _, at in BullAntMoves.snaps do
			if flee >= at then
				state.snapsPlayed += 1
			end
		end
	end
	local nextSnap = BullAntMoves.snaps[state.snapsPlayed + 1]
	if nextSnap and flee >= nextSnap then
		state.snapsPlayed += 1
		snap(root)
	end
end

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(BullAntModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("BullAntOrigin")
		local signs = root:GetAttribute("BullAntSigns")
		local scale = root:GetAttribute("BullAntScale")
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

		-- Where in the normal loop it is, and in the flee (nil when not fleeing).
		local phase = root:GetAttribute("BullAntPhase")
		local loop = (
			(now + (if type(phase) == "number" then phase else 0)) % BullAntMoves.loopSeconds
		) / BullAntMoves.loopSeconds
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local flee: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			local elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				flee = elapsed / seconds
			end
		end

		playSnaps(state, root, start, flee)

		local clock = now + (if type(phase) == "number" then phase else 0)
		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
				-- The angry lids only show in the flee.
				opacity = if BullAntMoves.hiddenAtRest[part.Name] and flee == nil then 0 else 1,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = BullAntMoves.moves[index]
				local share
				if m.event == "flee" then
					share = flee
				elseif m.seconds then
					-- The antennae: their own clock, in the flee too.
					share = (clock % m.seconds) / m.seconds
				elseif not (flee and m.still) then
					share = loop
				end
				if share then
					local offset, sc, turn = Motion.keys(m.keys, share, m.linear)
					-- The axis goes over to the root's space like a point;
					-- a mirrored import (an odd number of flipped axes)
					-- turns the other way.
					move(
						pose,
						origin + vec(m.hinge) * signs * scale,
						vec(offset) * signs * scale,
						vec(sc),
						vec(m.axis) * signs,
						turn * signs.X * signs.Y * signs.Z
					)
				end
			end
			if part.Size ~= pose.size then
				part.Size = pose.size
			end
			local transparency = 1 - pose.opacity
			if part.Transparency ~= transparency then
				part.Transparency = transparency
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function BullAnts.start()
	CollectionService:GetInstanceRemovedSignal(BullAntModel.tag):Connect(function(root)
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

return BullAnts
