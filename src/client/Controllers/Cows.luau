--[[
	Moves and animates the cows' models (tagged CowModel.tag, build 26Q):
	every frame each model part goes to its place from the cow's root part
	(which the server moves). The root's `CowMode` says what plays, from
	`CowModeStart`: "walk" (the walk loop on the server's clock plus the
	root's `CowPhase`), "pause" (the stop: tail swoosh and ears wiggle),
	"sit" (landed on its backside after a toss, legs still) or "held"
	(upside down in a plant's jaws and tumbling after the toss: legs waving
	and the tail flopped over, looping).

	Upright, the model turns to the way the root faces at
	CowModel.turnSpeed, so a turn on the way home isn't a snap; held, it
	follows the root's turn exactly (the server turns it upside down).

	Moves come from Config/CowMoves in model space; `CowOrigin`,
	`CowSigns` and `CowScale` on the root turn them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CowModel = require(ReplicatedStorage.Shared.Config.CowModel)
local CowMoves = require(ReplicatedStorage.Shared.Config.CowMoves)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Effects = require(script.Parent.Effects)

local Cows = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The way the model faces now (radians about up).
	yaw: number?,
	-- The stop it last mooed for (its CowModeStart).
	mooedFor: number?,
}

type Pose = { cf: CFrame, size: Vector3 }

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #CowMoves.moves, 1, -1 do
	for _, name in CowMoves.moves[index].parts do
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
	local state: State = {
		parts = {},
		dirty = true,
		connections = {},
	}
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

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(CowModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("CowOrigin")
		local signs = root:GetAttribute("CowSigns")
		local scale = root:GetAttribute("CowScale")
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

		local mode = root:GetAttribute("CowMode")
		local start = root:GetAttribute("CowModeStart")
		local since = if type(start) == "number" then math.max(0, now - start) else 0
		-- One moo as each stop starts (build 26R, Wylie), not for a stop
		-- already going when this player first sees the cow.
		if mode == "pause" and type(start) == "number" and state.mooedFor ~= start then
			state.mooedFor = start
			if since < CowModel.lateMooSeconds then
				Effects.playSound(CowModel.moo, root.Position)
			end
		end
		local look = root.CFrame.LookVector
		local target = math.atan2(-look.X, -look.Z)
		local frame
		if mode == "held" or mode == "sit" then
			-- Upside down, tumbling or sitting: exactly as the server turns it.
			frame = root.CFrame
			state.yaw = target
		else
			local yaw =
				Motion.turnToward(state.yaw or target, target, math.rad(CowModel.turnSpeed) * dt)
			state.yaw = yaw
			frame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
		end

		-- The event playing (and how far into it), else the walk loop.
		local event: string? = nil
		local share = 0
		if mode == "pause" and since < CowMoves.pauseSeconds then
			event, share = "pause", since / CowMoves.pauseSeconds
		elseif mode == "held" then
			event, share = "held", (since % CowMoves.heldSeconds) / CowMoves.heldSeconds
		elseif mode == "sit" then
			-- No moves of its own: it only stops the walk loop's legs.
			event = "sit"
		end
		local phase = root:GetAttribute("CowPhase")
		-- The walk was drawn at scale 1 for CowMoves.walkSpeed; a bigger cow
		-- takes longer steps, so each loop takes longer at the game's speed
		-- and the hooves don't slide.
		local loopSeconds = CowMoves.loopSeconds * scale * CowMoves.walkSpeed / Creatures.cows.speed
		local loop = ((now + (if type(phase) == "number" then phase else 0)) % loopSeconds)
			/ loopSeconds

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = CowMoves.moves[index]
				local at
				if m.event then
					at = if m.event == event then share else nil
				elseif not (event and m.still) then
					at = loop
				end
				if at then
					local offset, sc, turn = Motion.keys(m.keys, at, m.linear)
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
			table.insert(parts, part)
			table.insert(frames, frame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Cows.start()
	CollectionService:GetInstanceRemovedSignal(CowModel.tag):Connect(function(root)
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

return Cows
