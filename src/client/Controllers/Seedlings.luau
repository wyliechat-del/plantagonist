--[[
	Moves every plant that wears the Seedling model (tagged Seedling.tag):
	yours, other players' and bots'. Each frame Rules/SeedlingMotion says
	where the bones go for what the plant is doing (standing, walking,
	running, in the air, biting or in its starting animation) and this lays
	the model's bones there.

	The server stands the model on the ground and marks its feet with the
	attachment SeedlingFrame. Bones are moved from that and from where each
	one rests (Config/SeedlingModel), so it doesn't matter which mesh part the
	import put them in or how it turned them.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local SeedlingModel = require(ReplicatedStorage.Shared.Config.SeedlingModel)
local Aim = require(ReplicatedStorage.Shared.Rules.Aim)
local BiteRules = require(ReplicatedStorage.Shared.Rules.Bite)
local SeedlingMotion = require(ReplicatedStorage.Shared.Rules.SeedlingMotion)

local PlantSounds = require(script.Parent.PlantSounds)

local Seedlings = {}

local player = Players.LocalPlayer
local WAKE = Seedling.wake
local GAIT = Seedling.gait
local BORED = Seedling.bored
-- A longer move than this in one frame (units) is a teleport, not a step.
local TELEPORT = 12

type BoneRow = { bone: Bone, name: string, before: CFrame, after: CFrame, isShard: boolean }
type Wake = {
	start: number,
	from: number,
	stop: number,
	-- When it began to give way to the normal movements.
	easeFrom: number?,
	smashed: boolean,
	roared: boolean,
	-- Fades the roar out, while it plays.
	hush: (() -> ())?,
	-- Where the plant stood when the pot broke: the pieces stay there.
	brokeAt: CFrame?,
}
type State = {
	character: Model,
	root: BasePart?,
	humanoid: Humanoid?,
	frame: Attachment?,
	bones: { BoneRow },
	meshes: { [string]: { BasePart } },
	anchors: { { weld: Weld, bone: string } },
	-- Two bones that tell the model's size, and that size (see measure).
	head: Bone?,
	leg: Bone?,
	units: number,
	sim: any,
	motion: any,
	-- Waiting for its starting animation: held in the first pose.
	waiting: boolean,
	wake: Wake?,
	bite: { start: number, target: Instance?, point: Vector3, radius: number }?,
	last: CFrame?,
	speed: Vector3,
	airUntil: number,
	wakeSeen: number,
	-- Seconds since it last moved or attacked, and its lip smack sound.
	still: number,
	-- How far its feet are under its root, in studs (0 until worked out).
	legs: number,
	smack: Sound?,
	shown: string,
	dirty: boolean,
	skipped: number,
	owed: number,
	params: RaycastParams,
	connections: { RBXScriptConnection },
}

local states: { [Model]: State } = {}
-- Characters of yours that have started their starting animation.
local begun: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local loaded = false

local restOf: { [string]: CFrame } = {}
for name, r in SeedlingModel.rest :: any do
	restOf[name] = CFrame.fromMatrix(
		Vector3.new(r[1], r[2], r[3]),
		Vector3.new(r[4], r[5], r[6]),
		Vector3.new(r[7], r[8], r[9]),
		Vector3.new(r[10], r[11], r[12])
	)
end

local function scaled(frame: CFrame, scale: number): CFrame
	return frame.Rotation + frame.Position * scale
end

-- Where a bone rests in the world, moved bones or not.
local function boneWorld(bone: Bone): CFrame
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return boneWorld(parent) * bone.CFrame
	end
	return if parent and parent:IsA("BasePart") then parent.CFrame * bone.CFrame else bone.CFrame
end

-- Studs per unit of the model as it is now, measured between two of its
-- bones: it changes with the plant's scale.
local HEAD_OVER_LEG = (restOf.Head.Position - restOf.LegR1.Position).Magnitude
local function measure(state: State): number
	local head, leg = state.head, state.leg
	if head == nil or leg == nil or head.Parent == nil or leg.Parent == nil then
		return 0
	end
	return (boneWorld(head).Position - boneWorld(leg).Position).Magnitude / HEAD_OVER_LEG
end

-- Lists the model's bones, meshes and anchors. They can arrive a few at a
-- time, so this runs again whenever one does.
local function relist(state: State)
	state.dirty = false
	state.bones, state.meshes, state.anchors = {}, {}, {}
	state.frame = nil
	state.shown = ""
	state.root = state.character:FindFirstChild("HumanoidRootPart") :: BasePart?
	state.humanoid = state.character:FindFirstChildOfClass("Humanoid")
	state.units = 0
	local visual = state.character:FindFirstChild("PlantVisual")
	if visual == nil then
		return
	end
	local found = visual:FindFirstChild("SeedlingFrame", true)
	if found == nil or not found:IsA("Attachment") then
		return
	end
	state.frame = found
	state.head = visual:FindFirstChild(Seedling.bonePrefix .. "Head", true) :: Bone?
	state.leg = visual:FindFirstChild(Seedling.bonePrefix .. "LegR1", true) :: Bone?
	local units = measure(state)
	state.units = units
	if units == 0 then
		return
	end
	local toFrame = found.WorldCFrame:Inverse()
	local prefix = #Seedling.bonePrefix
	for _, item in visual:GetDescendants() do
		if item:IsA("Bone") then
			local name = string.sub(item.Name, prefix + 1)
			local rest = restOf[name]
			if rest then
				-- With the bone resting at `at` from the feet, moving the
				-- model's own frame from rest to new turns it by
				-- at^-1 * new * rest^-1 * at.
				local at = toFrame * boneWorld(item)
				table.insert(state.bones, {
					bone = item,
					name = name,
					before = at:Inverse(),
					after = scaled(rest, units):Inverse() * at,
					isShard = string.sub(name, 1, 5) == "Shard",
				})
			end
		elseif item:IsA("MeshPart") then
			local base = item.Name
			if string.sub(base, -#Seedling.lineEnding) == Seedling.lineEnding then
				base = string.sub(base, 1, -#Seedling.lineEnding - 1)
			end
			state.meshes[base] = state.meshes[base] or {}
			table.insert(state.meshes[base], item)
		elseif item:IsA("Weld") and item.Name == "AnchorWeld" then
			local bone = item.Parent and item.Parent:GetAttribute("AnchorBone")
			if type(bone) == "string" then
				table.insert(state.anchors, { weld = item, bone = bone })
			end
		end
	end
end

local function newState(character: Model): State
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local state: State = {
		character = character,
		root = nil,
		humanoid = nil,
		frame = nil,
		bones = {},
		meshes = {},
		anchors = {},
		head = nil,
		leg = nil,
		units = 0,
		sim = SeedlingMotion.new(SeedlingModel),
		motion = SeedlingMotion.newState(),
		waiting = false,
		wake = nil,
		bite = nil,
		last = nil,
		speed = Vector3.zero,
		airUntil = 0,
		wakeSeen = 0,
		still = 0,
		legs = 0,
		smack = nil,
		shown = "",
		dirty = true,
		skipped = 0,
		owed = 0,
		params = params,
		connections = {},
	}
	-- So plants don't all blink and sway together.
	local id = character:GetAttribute("PlantId")
	local offset = if type(id) == "number" then id * 1.37 else 0
	state.motion.t = offset
	state.sim.t = offset
	local function mark(item: Instance)
		if
			item:IsA("Bone")
			or item:IsA("MeshPart")
			or item:IsA("Attachment")
			or item:IsA("Weld")
		then
			state.dirty = true
		end
	end
	table.insert(state.connections, character.DescendantAdded:Connect(mark))
	table.insert(state.connections, character.DescendantRemoving:Connect(mark))
	return state
end

local function stateOf(character: Model): State
	local state = states[character]
	if state == nil then
		state = newState(character)
		states[character] = state
	end
	return state
end

-- Shows and hides the pot's whole and broken parts. `fade` is how see-through
-- the broken pieces are.
local function show(state: State, parts: { [string]: boolean }, fade: number)
	local key = `{parts.PotWhole}{parts.Shards}{math.floor(fade * 20)}`
	if key == state.shown then
		return
	end
	state.shown = key
	-- Parts that always show say how see-through the plant is now.
	local body = state.meshes.Pot and state.meshes.Pot[1]
	local normal = if body then body.Transparency else 0
	for name, on in parts do
		local list: { BasePart } = state.meshes[name] or {}
		for _, part in list do
			local amount = if on then normal else 1
			if on and name == "Shards" then
				amount = math.max(normal, fade)
			end
			part.Transparency = amount
		end
	end
end

local AWAKE = table.freeze({ PotWhole = false, PotBroken = true, Cracks = true, Shards = false })

local function newWake(full: boolean, late: number): Wake
	return {
		start = os.clock() - late,
		from = if full then 0 else WAKE.shortFrom,
		stop = if full then WAKE.stop else WAKE.shortStop,
		easeFrom = nil,
		smashed = false,
		roared = false,
		hush = nil,
		brokeAt = nil,
	}
end

-- Whether the plant's feet are off the ground. Also finds the surface under
-- it (grass, deck, bridge, rock) and puts the feet on that. On a flight, also
-- returns how far the feet are over the ground, in units.
local function offGround(
	state: State,
	root: BasePart,
	units: number,
	dt: number
): (boolean, number?)
	local now = os.clock()
	local usual = PlantsConfig.rootHeight * units / Seedling.studsPerUnit
	local flewAt = state.character:GetAttribute("FlewAt")
	local look = math.max(
		GAIT.airGap,
		Seedling.footSearch,
		if state.motion.flying then Seedling.flight.runHeight else 0
	)
	local depth = usual + look * units
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -depth, 0), state.params)
	local near = hit ~= nil and hit.Distance < usual + GAIT.airGap * units
	local flying = SeedlingMotion.flying(
		Seedling.flight,
		state.motion,
		if type(flewAt) == "number" then flewAt else nil,
		workspace:GetServerTimeNow(),
		near
	)
	local under = nil
	if hit and hit.Distance <= usual + Seedling.footSearch * units then
		under = hit.Distance - (if hit.Instance:IsA("Terrain") then Seedling.terrainLift else 0)
	end
	state.legs = SeedlingMotion.legs(
		Seedling,
		if state.legs > 0 then state.legs else usual,
		usual,
		under,
		state.speed.Y > GAIT.airGap * 4 or (flying and not near),
		units,
		dt
	)
	if near then
		state.airUntil = 0
	elseif flying or math.abs(state.speed.Y) > GAIT.airGap * 4 then
		-- Stays in the air through the still moment at the top of a jump.
		state.airUntil = now + 0.25
	end
	local height = if hit then (hit.Distance - usual) / units else math.huge
	return now < state.airUntil, if flying then height else nil
end

-- Turns your plant to face the camera, `share` of the way there.
local function faceCamera(root: BasePart, share: number)
	local camera = workspace.CurrentCamera
	-- With the camera locked behind the plant (or watching a new tree),
	-- Roblox does the turning.
	if
		camera == nil
		or camera.CameraType == Enum.CameraType.Scriptable
		or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		or root.Anchored
	then
		return
	end
	local to = camera.CFrame.Position - root.Position
	local look = root.CFrame.LookVector
	local turn = math.atan2(-to.X, -to.Z) - math.atan2(-look.X, -look.Z)
	turn = (turn + math.pi) % (2 * math.pi) - math.pi
	root.CFrame = CFrame.new(root.Position)
		* CFrame.Angles(0, turn * share, 0)
		* root.CFrame.Rotation
end

-- Counts how long the plant has stood still and returns how far it is into
-- being bored, if it is.
local function boredom(
	state: State,
	root: BasePart,
	dt: number,
	busy: boolean,
	isMine: boolean
): number?
	local before = state.still - BORED.after
	state.still = if busy or state.character:GetAttribute("Invisible") == true
		then 0
		else state.still + dt
	local t = state.still - BORED.after
	if t < 0 or t >= BORED.stop then
		if state.smack and state.still == 0 then
			state.smack:Destroy()
			state.smack = nil
		end
		if t >= BORED.stop then
			state.still = 0
		end
		return nil
	end
	if isMine and t < BORED.turnSeconds then
		faceCamera(root, math.min(1, dt / (BORED.turnSeconds - t)))
	end
	if before < BORED.soundAt and t >= BORED.soundAt then
		-- A plant hiding in the grass isn't given away.
		if isMine or state.character:GetAttribute("InGrass") ~= true then
			state.smack = PlantSounds.lipSmack(root)
		end
	end
	return t
end

local function animate(state: State, dt: number, isMine: boolean)
	local root, frameAt = state.root, state.frame
	if root == nil or frameAt == nil or #state.bones == 0 then
		return
	end
	local units = state.units
	local inAir, height = offGround(state, root, units, dt)
	-- The feet, and how far the ground is from where the model was stood.
	local feet = root.CFrame * CFrame.new(0, -state.legs, 0)
	local raise = frameAt.WorldCFrame:PointToObjectSpace(feet.Position) / units

	-- How it moved since the last frame, in its own space.
	local last = state.last or feet
	state.last = feet
	local moved = feet:VectorToObjectSpace(feet.Position - last.Position) / units
	local turned = 0
	if moved.Magnitude > TELEPORT then
		moved = Vector3.zero
		state.speed = Vector3.zero
	else
		local was = feet:VectorToObjectSpace(last.LookVector)
		turned = -math.deg(math.atan2(-was.X, -was.Z))
	end
	state.speed = state.speed:Lerp(moved / dt, math.min(1, dt * 14))
	local flat = Vector3.new(state.speed.X, 0, state.speed.Z)
	local speed = flat.Magnitude

	-- What it does now.
	local steps = math.max(1, math.ceil(dt / Seedling.springStep))
	local part = dt / steps
	local controls = SeedlingMotion.game(
		Seedling,
		state.motion,
		dt,
		speed,
		if speed > 0.01 then -flat.Z / speed else 1,
		inAir,
		state.speed.Y,
		height
	)
	local wake = state.wake
	local busy = speed > GAIT.still
		or inAir
		or wake ~= nil
		or state.waiting
		or state.bite ~= nil
		or root.Anchored
	local bored = boredom(state, root, dt, busy, isMine)
	if bored then
		controls = SeedlingMotion.bored(BORED, controls, bored)
	end
	local at = nil
	if state.waiting then
		local shown
		controls, shown = SeedlingMotion.wake(WAKE, Seedling.stand, 0)
		show(state, shown, 0)
		at = 0
	elseif wake then
		local now = os.clock()
		at = wake.from + now - wake.start
		if not wake.smashed and at >= WAKE.shatter - WAKE.smashLead then
			wake.smashed = true
			if isMine then
				PlantSounds.playStart()
			end
		end
		if wake.brokeAt == nil and at >= WAKE.shatter then
			wake.brokeAt = feet
		end
		-- Moving or biting once the legs are down ends it.
		local moving = at >= WAKE.free and (speed > GAIT.walkSpeed or inAir or state.bite ~= nil)
		if wake.easeFrom == nil and (moving or at >= wake.stop) then
			wake.easeFrom = now
		end
		if not wake.roared and wake.easeFrom == nil and at >= WAKE.roar - WAKE.roarLead then
			wake.roared = true
			if isMine then
				wake.hush = PlantSounds.playRoar(WAKE.roarFade)
			end
		end
		if wake.hush and (wake.easeFrom or at >= WAKE.snap) then
			wake.hush()
			wake.hush = nil
		end
		local asleep, shown = SeedlingMotion.wake(WAKE, Seedling.stand, at)
		local ease = if wake.easeFrom
			then math.min((now - wake.easeFrom) / WAKE.easeSeconds, 1)
			else 0
		controls = SeedlingMotion.blend(asleep, controls, ease)
		local broken = at - WAKE.shatter
		show(state, shown, 1 - math.clamp((WAKE.shardSeconds - broken) / WAKE.shardFade, 0, 1))
		if ease >= 1 and broken > WAKE.shardSeconds then
			state.wake = nil
			show(state, AWAKE, 0)
		end
	end

	-- The loose parts feel some of its own movement.
	local felt = moved
	local most = GAIT.dragMax * dt
	if felt.Magnitude > most then
		felt = felt.Unit * most
	end
	felt *= GAIT.drag

	local bite = nil
	local biting = state.bite
	if biting then
		local target = biting.target
		if target and target:IsDescendantOf(workspace) then
			local body = if target:IsA("Model")
				then target:FindFirstChild("HumanoidRootPart")
				else target
			if body and body:IsA("BasePart") then
				biting.point = body.Position
			end
		end
		bite = SeedlingMotion.bite(
			Seedling.bite,
			vector.create(0, Seedling.stand + SeedlingModel.size.soilY, 0),
			(feet:PointToObjectSpace(biting.point) / units) :: any,
			biting.radius / units,
			os.clock() - biting.start
		)
		if bite == nil then
			state.bite = nil
		end
	end

	local poses
	for step = 1, steps do
		SeedlingMotion.drag(state.sim, (felt / steps) :: any, turned / steps)
		poses = SeedlingMotion.step(state.sim, controls, part, step == steps, bite)
	end
	if poses == nil then
		return
	end
	local adrift: CFrame? = nil
	if at and at < WAKE.shatter + WAKE.shardSeconds then
		SeedlingMotion.shards(SeedlingModel, at - WAKE.shatter, poses)
		if wake and wake.brokeAt then
			adrift = feet:ToObjectSpace(wake.brokeAt)
		end
	end
	local lift = Vector3.new(0, raise.Y * units, 0)
	for _, row in state.bones do
		local pose = poses[row.name]
		if pose == nil then
			continue
		end
		local new = CFrame.fromMatrix(
			(pose.p :: any) * units + lift,
			pose.x :: any,
			pose.y :: any,
			pose.z :: any
		)
		if adrift and row.isShard then
			new = adrift * new
		end
		row.bone.Transform = row.before * new * row.after
	end
	local toFeet = root.CFrame:ToObjectSpace(feet)
	for _, anchor in state.anchors do
		local pose = poses[anchor.bone]
		if pose then
			anchor.weld.C0 = toFeet
				* CFrame.fromMatrix(
					(pose.p :: any) * units,
					pose.x :: any,
					pose.y :: any,
					pose.z :: any
				)
		end
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, character in CollectionService:GetTagged(Seedling.tag) do
		if not character:IsA("Model") then
			continue
		end
		local state = stateOf(character)
		local isMine = character == player.Character
		if state.dirty or math.abs(measure(state) - state.units) > 1e-3 then
			relist(state)
		end
		-- Your own animation is started by Seedlings.wake; others' by the
		-- server's time, so a late joiner sees the rest of it.
		if isMine then
			state.waiting = not begun[character]
		else
			local wakeAt = character:GetAttribute("WakeAt")
			if type(wakeAt) == "number" and wakeAt ~= state.wakeSeen then
				state.wakeSeen = wakeAt
				local late = workspace:GetServerTimeNow() - wakeAt
				local full = character:GetAttribute("WakeFull") == true
				local new = newWake(full, late)
				if new.from + late < new.stop then
					state.wake = new
				end
			end
		end
		local root = state.root
		local far = if root then (root.Position - eye).Magnitude else 0
		state.owed += dt
		if far > Seedling.freezeBeyond then
			state.owed = 0
			state.last = nil
			continue
		end
		state.skipped += 1
		if far > Seedling.fullWithin and state.skipped < Seedling.farEvery then
			continue
		end
		state.skipped = 0
		local elapsed = math.min(state.owed, 0.1)
		state.owed = 0
		if elapsed > 0 then
			animate(state, elapsed, isMine)
		end
	end
end

-- Holds your plant still until `state` has its legs down.
local function hold()
	local character = player.Character
	local state = character and states[character]
	local held = false
	if state and CollectionService:HasTag(state.character, Seedling.tag) then
		local wake = state.wake
		held = state.waiting or (wake ~= nil and wake.from + os.clock() - wake.start < WAKE.free)
	end
	if (player:GetAttribute("HeldLocal") == true) ~= held then
		player:SetAttribute("HeldLocal", held)
	end
	local humanoid = state and state.humanoid
	if held and humanoid then
		humanoid:Move(Vector3.zero)
		humanoid.Jump = false
	end
end

-- Plays your plant's starting animation, all of it or the short one, once
-- its model has loaded. `begin` is called as it starts.
function Seedlings.wake(character: Model, full: boolean, begin: () -> ())
	local state = stateOf(character)
	begun[character] = nil
	if state.wake and state.wake.hush then
		state.wake.hush()
	end
	state.wake, state.bite = nil, nil
	local patience = os.clock() + WAKE.loadSeconds
	while #state.bones == 0 and os.clock() < patience and character.Parent do
		task.wait()
	end
	local visual = character:FindFirstChild("PlantVisual")
	if not loaded and visual then
		loaded = true
		local done = false
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ visual })
			end)
			done = true
		end)
		while not done and os.clock() < patience and character.Parent do
			task.wait()
		end
	end
	if character ~= player.Character then
		return
	end
	state.wake = newWake(full, 0)
	begun[character] = true
	begin()
end

--[[
	A plant bites: its neck shoots out to `target` (a creature part, a cow or
	a plant), or for a snap at the air to `point`, pulled in to its reach.
	Does nothing for plants without this look. Returns whether it bit.
]]
function Seedlings.bite(model: Instance?, target: Instance?, point: Vector3?): boolean
	if
		model == nil
		or not model:IsA("Model")
		or not CollectionService:HasTag(model, Seedling.tag)
	then
		return false
	end
	local state = stateOf(model)
	local root = state.root
	local now = os.clock()
	if root == nil or (state.bite and now - state.bite.start < Seedling.bite.stop) then
		return false
	end
	local radius = 0
	local at = point or (root.Position + root.CFrame.LookVector * 100)
	if target and target:IsA("Model") then
		local level = target:GetAttribute("PlantLevel")
		local size = PlantsConfig.scaleByLevel[if type(level) == "number" then level else 1]
		radius = PlantsConfig.radiusAtScale1 * size
	elseif target and target:IsA("BasePart") then
		radius = math.max(target.Size.X, target.Size.Z) / 2
		at = target.Position
	else
		local level = model:GetAttribute("PlantLevel")
		local mine = if type(level) == "number" then level else 1
		local reach = BiteRules.reachStuds(Combat, mine)
			+ PlantsConfig.radiusAtScale1 * PlantsConfig.scaleByLevel[mine]
		local from = root.Position
		local spot = Aim.missPoint(
			{ x = from.X, y = from.Y, z = from.Z },
			{ x = at.X, y = from.Y + PlantsConfig.scaleByLevel[mine], z = at.Z },
			reach
		)
		at = Vector3.new(spot.x, spot.y, spot.z)
	end
	state.bite = { start = now, target = target, point = at, radius = radius }
	return true
end

-- The plant did something else (used a power up), so it isn't bored.
function Seedlings.stir(model: Instance?)
	local state = model and states[model :: Model]
	if state then
		state.still = 0
	end
end

function Seedlings.start()
	CollectionService:GetInstanceRemovedSignal(Seedling.tag):Connect(function(character)
		local state = states[character :: Model]
		if state then
			for _, connection in state.connections do
				connection:Disconnect()
			end
		end
		states[character :: Model] = nil
	end)
	-- Just after Roblox's own controls have moved the plant.
	RunService:BindToRenderStep("SeedlingHold", Enum.RenderPriority.Input.Value + 1, hold)
	RunService.RenderStepped:Connect(step)
end

return Seedlings
