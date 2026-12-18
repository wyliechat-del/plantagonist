--[[
	Moves and animates the bombardier beetles' models (tagged
	BombardierBeetleModel.tag): every frame each model part goes to its
	place from the beetle's root part (which the server moves). The normal
	loop is the walk (the wing cases crack open a little each step), on the
	server's clock plus the root's `BombardierBeetlePhase`; the googly
	pupils and the antennae run on their own clocks. When it gets a fright
	(the server sets `FleeStart` and `FleeSeconds` on the root, turns its
	rear to the plant, and later flies it up and away) the rear lifts, the
	squirt of liquid fire drops flies at the plant with
	BombardierBeetleModel.squirtSound, it frowns, and the wing cases open
	for the wings to flap until it lands.

	The model turns to the way the root faces at
	BombardierBeetleModel.turnSpeed, so the server's sudden turn shows as a
	quick spin. Moves come from Config/BombardierBeetleMoves in model
	space; `BombardierBeetleOrigin`, `BombardierBeetleSigns` and
	`BombardierBeetleScale` on the root turn them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local BombardierBeetleModel = require(ReplicatedStorage.Shared.Config.BombardierBeetleModel)
local BombardierBeetleMoves = require(ReplicatedStorage.Shared.Config.BombardierBeetleMoves)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local BombardierBeetles = {}
local Moves = BombardierBeetleMoves
local Model = BombardierBeetleModel

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The way the model faces now (radians about up).
	yaw: number?,
	-- The flee whose squirt is playing (its FleeStart), the flee time of
	-- its next drop, and how many drops so far (they take turns at colours).
	fleeStart: number?,
	nextDrop: number,
	drops: number,
	squirted: boolean,
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

type Drop = {
	part: BasePart,
	born: number,
	at: Vector3,
	velocity: Vector3,
}

local states: { [BasePart]: State } = {}
local drops: { Drop } = {}
local dropFolder: Folder
local random = Random.new()
local dropColours = {}
for _, c in Moves.squirt.colours do
	table.insert(dropColours, Color3.fromRGB(c[1], c[2], c[3]))
end

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #Moves.moves, 1, -1 do
	for _, name in Moves.moves[index].parts do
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
		nextDrop = 0,
		drops = 0,
		squirted = false,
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

local function newDrop(now: number, at: Vector3, velocity: Vector3, colour: Color3)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	-- Glowing, like fire.
	part.Material = Enum.Material.Neon
	part.Color = colour
	part.Size = Vector3.one * Moves.squirt.size
	part.Position = at
	part.Parent = dropFolder
	table.insert(drops, { part = part, born = now, at = at, velocity = velocity })
end

local function stepDrops(now: number)
	for index = #drops, 1, -1 do
		local drop = drops[index]
		local age = now - drop.born
		local fall, size, opacity = Motion.drop(age, Moves.squirt)
		if fall == nil then
			drop.part:Destroy()
			table.remove(drops, index)
			continue
		end
		drop.part.Size = Vector3.one * size
		drop.part.Position = drop.at + drop.velocity * age - Vector3.yAxis * fall
		drop.part.Transparency = 1 - opacity
	end
end

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	local camera = workspace.CurrentCamera
	local parts, frames = {}, {}
	local Q = Moves.squirt
	for _, root in CollectionService:GetTagged(Model.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("BombardierBeetleOrigin")
		local signs = root:GetAttribute("BombardierBeetleSigns")
		local scale = root:GetAttribute("BombardierBeetleScale")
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
		-- the server turns it rear to the plant).
		local look = root.CFrame.LookVector
		local target = math.atan2(-look.X, -look.Z)
		local yaw = Motion.turnToward(state.yaw or target, target, math.rad(Model.turnSpeed) * dt)
		state.yaw = yaw
		local frame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)

		-- Where in the normal loop it is, and in the flee (nil when not fleeing).
		local phase = root:GetAttribute("BombardierBeetlePhase")
		local clock = now + (if type(phase) == "number" then phase else 0)
		local loop = (clock % Moves.loopSeconds) / Moves.loopSeconds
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

		-- The squirt in the flee: drops flying backwards (model +z) from the
		-- tip of the abdomen, falling as they go, and the sound as it starts.
		if flee and start ~= state.fleeStart then
			state.fleeStart = start
			state.nextDrop = Q.start
			-- Joining part way through a flee: no sound for a squirt already going.
			state.squirted = elapsed > Q.start + Model.lateSoundSeconds
		end
		local near = camera ~= nil
			and (camera.CFrame.Position - root.Position).Magnitude < Model.dropDistance
		if flee and near and elapsed >= Q.start then
			if not state.squirted then
				state.squirted = true
				play(root, Model.squirtSound)
			end
			local back = frame:VectorToWorldSpace(Vector3.zAxis * signs)
			local side = frame:VectorToWorldSpace(Vector3.xAxis)
			local from = frame:PointToWorldSpace(origin + vec(Q.from) * signs * scale)
			while state.nextDrop < math.min(elapsed, Q.start + Q.seconds) do
				state.nextDrop += Q.every
				state.drops += 1
				local velocity = back * Q.speed
					+ side * random:NextNumber(-Q.spread, Q.spread)
					+ Vector3.yAxis * (Q.up + random:NextNumber(-Q.spread, Q.spread))
				newDrop(now, from, velocity * scale, dropColours[state.drops % #dropColours + 1])
			end
		end

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
				-- The flying wings and the frown only show in the flee.
				opacity = if Moves.hiddenAtRest[part.Name] and flee == nil then 0 else 1,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = Moves.moves[index]
				local share
				if m.event == "flee" then
					share = flee
				elseif m.seconds then
					-- The pupils and antennae: their own clocks, in the flee too.
					share = (clock % m.seconds) / m.seconds
				elseif not (flee and m.still) then
					share = loop
				end
				if share then
					local offset, sc, turn, opacity = Motion.keys(m.keys, share, m.linear)
					pose.opacity *= opacity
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
			local see = 1 - (Moves.transparency[part.Name] or 0)
			local transparency = 1 - see * pose.opacity
			if part.Transparency ~= transparency then
				part.Transparency = transparency
			end
			table.insert(parts, part)
			table.insert(frames, frame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	stepDrops(now)
end

function BombardierBeetles.start()
	dropFolder = Instance.new("Folder")
	dropFolder.Name = "BombardierBeetleDrops"
	dropFolder.Parent = workspace
	CollectionService:GetInstanceRemovedSignal(Model.tag):Connect(function(root)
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

return BombardierBeetles
