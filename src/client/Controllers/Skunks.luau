--[[
	Moves and animates the skunks' models (tagged SkunkModel.tag): every
	frame each model part goes to its place from the skunk's root part
	(which the server moves). The normal loop is the trot, on the server's
	clock plus the root's `SkunkPhase`. When it gets a fright (the server
	sets `FleeStart` and `FleeSeconds` on the root and keeps it still with
	its tail to the plant) the tail lifts, the spray squirts and the tail
	lowers.

	The model turns to the way the root faces at SkunkModel.turnSpeed, so
	the server's sudden turn to put the tail to the plant shows as a quick
	spin. The orange puffs are made here (SkunkMoves.puffs): a trail
	behind the tail while it walks, and the spray stream in the flee,
	which plays SkunkModel.spraySound and fartSound as it starts.

	Moves come from Config/SkunkMoves in model space; `SkunkOrigin`,
	`SkunkSigns` and `SkunkScale` on the root turn them into the root's
	space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local SkunkModel = require(ReplicatedStorage.Shared.Config.SkunkModel)
local SkunkMoves = require(ReplicatedStorage.Shared.Config.SkunkMoves)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local Skunks = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The way the model faces now (radians about up).
	yaw: number?,
	lastPosition: Vector3?,
	-- When the next trail puff is due (server time).
	nextTrail: number,
	-- The flee whose spray is playing (its FleeStart), and the flee time
	-- of its next spray puff.
	fleeStart: number?,
	nextSpray: number,
	sprayed: boolean,
}

type Pose = { cf: CFrame, size: Vector3 }

type Puff = {
	part: BasePart,
	born: number,
	at: Vector3,
	velocity: Vector3,
	stopAt: number,
	size: number,
	sizeEnd: number,
	grow: number,
	life: number,
	fade: number,
}

local states: { [BasePart]: State } = {}
local puffs: { Puff } = {}
local puffFolder: Folder
local random = Random.new()
local puffColour = Color3.fromRGB(
	SkunkMoves.puffs.colour[1],
	SkunkMoves.puffs.colour[2],
	SkunkMoves.puffs.colour[3]
)
local see = 1 - SkunkMoves.puffs.transparency

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #SkunkMoves.moves, 1, -1 do
	for _, name in SkunkMoves.moves[index].parts do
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
		nextTrail = 0,
		nextSpray = 0,
		sprayed = false,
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

local function play(root: BasePart, name: string)
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = Sounds.creatureFull
	sound.RollOffMaxDistance = Sounds.creatureSilent
	sound.Parent = root
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
end

-- The spray sound and the fart (Wylie, build 26P) as the spray starts.
local function spray(root: BasePart)
	play(root, SkunkModel.spraySound)
	play(root, SkunkModel.fartSound)
end

local function newPuff(
	now: number,
	at: Vector3,
	velocity: Vector3,
	kind: any,
	stopAt: number,
	grow: number
)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = puffColour
	part.Transparency = 1 - see
	part.Size = Vector3.one * kind.size
	part.Position = at
	part.Parent = puffFolder
	table.insert(puffs, {
		part = part,
		born = now,
		at = at,
		velocity = velocity,
		stopAt = stopAt,
		size = kind.size,
		sizeEnd = kind.sizeEnd,
		grow = grow,
		life = kind.life,
		fade = kind.fade,
	})
end

local function jitter(spread: number, upShare: number): Vector3
	return Vector3.new(
		random:NextNumber(-spread, spread),
		random:NextNumber(-spread, spread) * upShare,
		random:NextNumber(-spread, spread)
	)
end

local function stepPuffs(now: number)
	for index = #puffs, 1, -1 do
		local puff = puffs[index]
		local flown, size, opacity = Motion.puff(now - puff.born, puff, see)
		if flown == nil then
			puff.part:Destroy()
			table.remove(puffs, index)
			continue
		end
		puff.part.Size = Vector3.one * size
		puff.part.Position = puff.at + puff.velocity * flown
		puff.part.Transparency = 1 - opacity
	end
end

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	local camera = workspace.CurrentCamera
	local parts, frames = {}, {}
	local P = SkunkMoves.puffs
	for _, root in CollectionService:GetTagged(SkunkModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("SkunkOrigin")
		local signs = root:GetAttribute("SkunkSigns")
		local scale = root:GetAttribute("SkunkScale")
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

		-- Turn the model towards the way the root faces (a quick spin when
		-- the server turns it tail to the plant).
		local look = root.CFrame.LookVector
		local target = math.atan2(-look.X, -look.Z)
		local yaw =
			Motion.turnToward(state.yaw or target, target, math.rad(SkunkModel.turnSpeed) * dt)
		state.yaw = yaw
		local frame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)

		-- Where in the normal loop it is, and in the flee (nil when not fleeing).
		local phase = root:GetAttribute("SkunkPhase")
		local loop = (
			(now + (if type(phase) == "number" then phase else 0)) % SkunkMoves.loopSeconds
		) / SkunkMoves.loopSeconds
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local flee: number? = nil
		local elapsed = 0
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				flee = elapsed / seconds
			end
		end

		-- A model-space point (studs) in the world.
		local function world(point: { number }): Vector3
			return frame:PointToWorldSpace(origin + vec(point) * signs * scale)
		end
		local near = camera ~= nil
			and (camera.CFrame.Position - root.Position).Magnitude < SkunkModel.puffDistance
		local position = root.Position
		local speed = if state.lastPosition and dt > 0
			then Vector3.new(
				position.X - state.lastPosition.X,
				0,
				position.Z - state.lastPosition.Z
			).Magnitude / dt
			else 0
		state.lastPosition = position

		-- The trail while it walks.
		if flee == nil and near and speed > SkunkModel.trailMinSpeed then
			if now >= state.nextTrail then
				state.nextTrail = now + P.trail.every
				newPuff(
					now,
					world(P.trail.from) + jitter(P.trail.spread * scale, P.trail.upShare),
					Vector3.new(0, P.trail.rise, 0),
					P.trail,
					P.trail.life,
					P.trail.life
				)
			end
		end

		-- The spray in the flee: puffs flying backwards (model +z) from
		-- under the tail, and the spray sound as it starts.
		if flee and start ~= state.fleeStart then
			state.fleeStart = start
			state.nextSpray = P.spray.start
			-- Joining part way through a flee: no sound for a spray already going.
			state.sprayed = elapsed > P.spray.start + SkunkModel.lateSoundSeconds
		end
		if flee and near and elapsed >= P.spray.start then
			if not state.sprayed then
				state.sprayed = true
				spray(root)
			end
			local back = frame:VectorToWorldSpace(Vector3.zAxis * signs)
			local side = frame:VectorToWorldSpace(Vector3.xAxis)
			local flight = P.spray.reach / P.spray.speed
			while state.nextSpray < math.min(elapsed, P.spray.start + P.spray.seconds) do
				state.nextSpray += P.spray.every
				local spreadSide = random:NextNumber(-P.spray.spread, P.spray.spread)
					* P.spray.sideSpread
				local spreadUp = random:NextNumber(-P.spray.spread, P.spray.spread)
					* P.spray.upSpread
				newPuff(
					now,
					world(P.spray.from),
					(
						back * P.spray.speed
						+ side * spreadSide
						+ Vector3.yAxis * (P.spray.up + spreadUp)
					) * scale,
					P.spray,
					flight,
					flight
				)
			end
		end

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = SkunkMoves.moves[index]
				local share
				if m.event == "flee" then
					share = flee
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
			table.insert(parts, part)
			table.insert(frames, frame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	stepPuffs(now)
end

function Skunks.start()
	puffFolder = Instance.new("Folder")
	puffFolder.Name = "SkunkPuffs"
	puffFolder.Parent = workspace
	CollectionService:GetInstanceRemovedSignal(SkunkModel.tag):Connect(function(root)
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

return Skunks
