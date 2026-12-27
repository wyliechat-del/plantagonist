--[[
	Moves every plant that wears a model with bones (tagged Seedling.tag):
	yours, other players' and bots'. `LOOKS` lists them: the Seedling (level
	1), Budteryx (level 2, build 30), Saplodocus (level 3, build 32),
	Shrubosaurus (level 4, build 33), Bushiraptor (level 5, build 34) and
	Snaposaurus (level 6, build 36). Each frame the look's own motion
	(Rules/SeedlingMotion, Rules/BudteryxMotion, Rules/SaplodocusMotion,
	Rules/ShrubosaurusMotion, Rules/BushiraptorMotion,
	Rules/SnaposaurusMotion) says where the bones go for what the plant is
	doing (standing, walking, running, in the air, biting or in its starting
	animation) and this lays the model's bones there.

	The server stands the model on the ground and marks its feet with the
	attachment SeedlingFrame. Bones are moved from that and from where each
	one rests (Config/SeedlingModel, Config/BudteryxModel,
	Config/SaplodocusModel, Config/ShrubosaurusModel, Config/BushiraptorModel,
	Config/SnaposaurusModel), so it
	doesn't matter which mesh part the import put them in or how it turned them.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Bushiraptor = require(ReplicatedStorage.Shared.Config.Bushiraptor)
local BushiraptorModel = require(ReplicatedStorage.Shared.Config.BushiraptorModel)
local Budteryx = require(ReplicatedStorage.Shared.Config.Budteryx)
local BudteryxModel = require(ReplicatedStorage.Shared.Config.BudteryxModel)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Evolution = require(ReplicatedStorage.Shared.Config.Evolution)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Footsteps = require(ReplicatedStorage.Shared.Config.Footsteps)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local Saplodocus = require(ReplicatedStorage.Shared.Config.Saplodocus)
local SaplodocusModel = require(ReplicatedStorage.Shared.Config.SaplodocusModel)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local SeedlingModel = require(ReplicatedStorage.Shared.Config.SeedlingModel)
local Shrubosaurus = require(ReplicatedStorage.Shared.Config.Shrubosaurus)
local ShrubosaurusModel = require(ReplicatedStorage.Shared.Config.ShrubosaurusModel)
local Snaposaurus = require(ReplicatedStorage.Shared.Config.Snaposaurus)
local SnaposaurusModel = require(ReplicatedStorage.Shared.Config.SnaposaurusModel)
local Aim = require(ReplicatedStorage.Shared.Rules.Aim)
local BiteRules = require(ReplicatedStorage.Shared.Rules.Bite)
local BudteryxMotion = require(ReplicatedStorage.Shared.Rules.BudteryxMotion)
local BushiraptorMotion = require(ReplicatedStorage.Shared.Rules.BushiraptorMotion)
local EvolutionRules = require(ReplicatedStorage.Shared.Rules.Evolution)
local LogFit = require(ReplicatedStorage.Shared.Rules.LogFit)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local SaplodocusMotion = require(ReplicatedStorage.Shared.Rules.SaplodocusMotion)
local FootstepRules = require(ReplicatedStorage.Shared.Rules.Footsteps)
local SeedlingMotion = require(ReplicatedStorage.Shared.Rules.SeedlingMotion)
local ShrubosaurusMotion = require(ReplicatedStorage.Shared.Rules.ShrubosaurusMotion)
local SlashLook = require(ReplicatedStorage.Shared.Rules.SlashLook)
local SnaposaurusMotion = require(ReplicatedStorage.Shared.Rules.SnaposaurusMotion)
local VenomLook = require(ReplicatedStorage.Shared.Rules.VenomLook)

local PlantSounds = require(script.Parent.PlantSounds)

local Seedlings = {}

local player = Players.LocalPlayer
local WAKE = Seedling.wake
local SPIT = PowerUpLooks.venom.spit
local SLASH = PowerUpLooks.slash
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
-- Which meshes show: yes, no, or how much (0 to 1) of one that fades.
type Shown = { [string]: boolean | number }
-- What differs between the looks. `step` returns the bones and which meshes
-- show (nil for always the same ones); `grow` is only for looks that grow
-- out of the one before, and `leave` for one that gets ready to be grown out
-- of (seconds in, and when the next look takes over), up to level `leaveFor`.
-- `sleep` is for one that lies down when bored until it does something (its
-- state, controls, seconds asleep and, if waking, seconds since then); it
-- returns nil once it is up.
-- `closest` is for one with several mouths: which of them is nearest to a place.
-- `jawSpits` is for one that spits with the jaw of its main head.
type Look = {
	name: string,
	config: any,
	model: any,
	restOf: { [string]: CFrame },
	new: () -> any,
	drag: (any, any, number) -> (),
	game: (any, number, number, number, boolean, number, number?, number?) -> any,
	bored: ((any, number) -> any)?,
	sleep: ((any, any, number, number, number?) -> any)?,
	bite: (any, any, any, number, number) -> any,
	step: (any, any, number, boolean, any) -> (any, Shown?),
	grow: ((any, number) -> any)?,
	leave: ((any, number, number) -> any)?,
	leaveFor: number?,
	closest: ((any, any) -> number)?,
	jawSpits: boolean?,
}
type Side = "R" | "L"
type State = {
	character: Model,
	look: Look,
	-- When this look was first drawn while growing up.
	grewAt: number?,
	root: BasePart?,
	humanoid: Humanoid?,
	frame: Attachment?,
	bones: { BoneRow },
	meshes: { [string]: { BasePart } },
	anchors: { { weld: Weld, bone: string } },
	-- Two bones that tell the model's size, and that size (see measure).
	top: Bone?,
	leg: Bone?,
	units: number,
	sim: any,
	motion: any,
	-- When a throw began (os.clock), and with which arm.
	throwAt: number?,
	throwSide: Side,
	-- Where the arms that throw and the main head are, from the root part.
	hands: { [Side]: Vector3 },
	-- Where its feet are now, and the ground under it, from its root part.
	feet: { Vector3 },
	-- What its feet did last (Rules/Footsteps).
	steps: { FootstepRules.Foot },
	ground: Vector3,
	head: CFrame?,
	-- Waiting for its starting animation: held in the first pose.
	waiting: boolean,
	wake: Wake?,
	bite: {
		start: number,
		target: Instance?,
		point: Vector3,
		radius: number,
		mouth: number?,
		spit: boolean?,
	}?,
	last: CFrame?,
	speed: Vector3,
	airUntil: number,
	wakeSeen: number,
	-- Seconds since it last moved or attacked, and the sound it makes when
	-- bored.
	still: number,
	-- How long it has been asleep, and waking up.
	slept: number?,
	woke: number?,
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

-- The balls over a plant's body that can be aimed at (Config/Plants.bodies).
local function facing(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

function Seedlings.body(root: BasePart, level: number): { Aim.Ball }
	local at, look = root.Position, facing(root)
	return Aim.bodyAt(
		PlantsConfig.bodies[level],
		PlantsConfig.scaleByLevel[level],
		PlantsConfig.rootHeight,
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z
	)
end

-- Where its bites reach (Config/Combat.biteAreas), or its melee power ups.
function Seedlings.biteArea(root: BasePart, level: number, isMelee: boolean?): Aim.Area
	local at, look = root.Position, facing(root)
	local scale = PlantsConfig.scaleByLevel[level]
	return Aim.areaAt(
		if isMelee then BiteRules.meleeArea(Combat, level) else Combat.biteAreas[level],
		scale,
		Combat.biteHeightStuds + PlantsConfig.radiusAtScale1 * scale,
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z
	)
end

-- Where its shots reach from the ground (Config/Combat.teardrop).
function Seedlings.shotDrop(root: BasePart, level: number): Aim.Drop
	local at, look = root.Position, facing(root)
	return Aim.dropAt(
		Combat.teardrop,
		BiteRules.rangeStuds(Combat, level),
		Combat.biteAreas[level].ahead,
		PlantsConfig.scaleByLevel[level],
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z
	)
end

-- Your character, once it has started its starting animation. (Kept here, not
-- in a weak table, which can forget it while it wears a placeholder.)
local begun: Model? = nil
local loaded = false

-- Plants growing up a level: when each began (os.clock), and to which level.
local evolving: { [Model]: { at: number, level: number, times: any } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any
-- Your own plant is held still until this time while it grows up.
local heldUntil = 0

local function restFrames(model: any): { [string]: CFrame }
	local restOf = {}
	for name, r in model.rest do
		restOf[name] = CFrame.fromMatrix(
			Vector3.new(r[1], r[2], r[3]),
			Vector3.new(r[4], r[5], r[6]),
			Vector3.new(r[7], r[8], r[9]),
			Vector3.new(r[10], r[11], r[12])
		)
	end
	return restOf
end

local LOOKS: { [string]: Look } = {
	Seedling = {
		name = "Seedling",
		config = Seedling,
		model = SeedlingModel,
		restOf = restFrames(SeedlingModel),
		new = function()
			return SeedlingMotion.new(SeedlingModel)
		end,
		drag = SeedlingMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, _over)
			return SeedlingMotion.game(Seedling, motion, dt, speed, ahead, inAir, rise, height)
		end,
		bored = function(controls, t)
			return SeedlingMotion.bored(Seedling.bored, controls, t)
		end,
		bite = SeedlingMotion.bite,
		step = function(sim, controls, dt, draw, bite)
			return SeedlingMotion.step(sim, controls, dt, draw, bite), nil
		end,
		grow = nil,
	},
	Budteryx = {
		name = "Budteryx",
		config = Budteryx,
		model = BudteryxModel,
		restOf = restFrames(BudteryxModel),
		new = function()
			return BudteryxMotion.new(SeedlingMotion, Budteryx, BudteryxModel)
		end,
		drag = BudteryxMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, over)
			return BudteryxMotion.game(
				SeedlingMotion,
				Budteryx,
				motion,
				dt,
				speed,
				ahead,
				inAir,
				rise,
				height,
				over
			)
		end,
		bored = function(controls, t)
			return BudteryxMotion.bored(SeedlingMotion, Budteryx.bored, controls, t)
		end,
		bite = function(config, soil, target, radius, t)
			return BudteryxMotion.bite(SeedlingMotion, config, soil, target, radius, t)
		end,
		step = BudteryxMotion.step,
		grow = function(controls, t)
			return BudteryxMotion.grow(SeedlingMotion, Budteryx, BudteryxModel, controls, t)
		end,
	},
	Saplodocus = {
		name = "Saplodocus",
		config = Saplodocus,
		model = SaplodocusModel,
		restOf = restFrames(SaplodocusModel),
		new = function()
			return SaplodocusMotion.new(SeedlingMotion, Saplodocus, SaplodocusModel)
		end,
		drag = SaplodocusMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, over)
			return SaplodocusMotion.game(
				SeedlingMotion,
				Saplodocus,
				motion,
				dt,
				speed,
				ahead,
				inAir,
				rise,
				height,
				over
			)
		end,
		bored = function(controls, t)
			return SaplodocusMotion.bored(SeedlingMotion, Saplodocus.bored, controls, t)
		end,
		bite = function(config, soil, target, radius, t)
			return SaplodocusMotion.bite(SeedlingMotion, config, soil, target, radius, t)
		end,
		step = SaplodocusMotion.step,
		grow = function(controls, t)
			return SaplodocusMotion.grow(SeedlingMotion, Saplodocus, SaplodocusModel, controls, t)
		end,
		leave = function(controls, t, stop)
			return SaplodocusMotion.leave(SeedlingMotion, Saplodocus.leave, controls, t, stop)
		end,
		leaveFor = Shrubosaurus.levels[1],
	},
	Shrubosaurus = {
		name = "Shrubosaurus",
		config = Shrubosaurus,
		model = ShrubosaurusModel,
		restOf = restFrames(ShrubosaurusModel),
		new = function()
			return ShrubosaurusMotion.new(SeedlingMotion, Shrubosaurus, ShrubosaurusModel)
		end,
		drag = ShrubosaurusMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, over)
			return ShrubosaurusMotion.game(
				SeedlingMotion,
				Shrubosaurus,
				motion,
				dt,
				speed,
				ahead,
				inAir,
				rise,
				height,
				over
			)
		end,
		bored = function(controls, t)
			return ShrubosaurusMotion.bored(SeedlingMotion, Shrubosaurus.bored, controls, t)
		end,
		bite = function(config, soil, target, radius, t)
			return ShrubosaurusMotion.bite(SeedlingMotion, config, soil, target, radius, t)
		end,
		step = function(sim, controls, dt, draw, bite)
			-- The old flower's colours fade out as it grows.
			return ShrubosaurusMotion.step(sim, controls, dt, draw, bite),
				{ Young = controls.young or 0 }
		end,
		grow = function(controls, t)
			return ShrubosaurusMotion.grow(SeedlingMotion, Shrubosaurus.grow, controls, t)
		end,
		leave = function(controls, t, stop)
			return ShrubosaurusMotion.leave(SeedlingMotion, Shrubosaurus.leave, controls, t, stop)
		end,
		leaveFor = Bushiraptor.levels[1],
	},
	Bushiraptor = {
		name = "Bushiraptor",
		config = Bushiraptor,
		model = BushiraptorModel,
		restOf = restFrames(BushiraptorModel),
		new = function()
			return BushiraptorMotion.new(SeedlingMotion, Bushiraptor, BushiraptorModel)
		end,
		drag = BushiraptorMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, _over)
			return BushiraptorMotion.game(
				SeedlingMotion,
				Bushiraptor,
				motion,
				dt,
				speed,
				ahead,
				inAir,
				rise,
				height
			)
		end,
		bored = function(controls, t)
			return BushiraptorMotion.bored(SeedlingMotion, Bushiraptor.bored, controls, t)
		end,
		bite = function(config, _soil, target, radius, t)
			return BushiraptorMotion.bite(SeedlingMotion, config, target, radius, t)
		end,
		step = function(sim, controls, dt, draw, bite)
			-- The old green legs fade out as it grows.
			return BushiraptorMotion.step(sim, controls, dt, draw, bite),
				{ Young = controls.young or 0 }
		end,
		grow = function(controls, t)
			return BushiraptorMotion.grow(SeedlingMotion, Bushiraptor.grow, controls, t)
		end,
		leave = function(controls, t, stop)
			return BushiraptorMotion.leave(SeedlingMotion, Bushiraptor.leave, controls, t, stop)
		end,
		leaveFor = Snaposaurus.levels[1],
		closest = BushiraptorMotion.closest,
		jawSpits = true,
	},
	Snaposaurus = {
		name = "Snaposaurus",
		config = Snaposaurus,
		model = SnaposaurusModel,
		restOf = restFrames(SnaposaurusModel),
		new = function()
			return SnaposaurusMotion.new(SeedlingMotion, Snaposaurus, SnaposaurusModel)
		end,
		drag = SnaposaurusMotion.drag,
		game = function(motion, dt, speed, ahead, inAir, rise, height, _over)
			return SnaposaurusMotion.game(
				SeedlingMotion,
				Snaposaurus,
				motion,
				dt,
				speed,
				ahead,
				inAir,
				rise,
				height
			)
		end,
		sleep = function(motion, controls, dt, t, woke)
			return SnaposaurusMotion.sleep(
				SeedlingMotion,
				Snaposaurus,
				motion,
				controls,
				dt,
				t,
				woke
			)
		end,
		bite = function(config, _soil, target, radius, t)
			return SnaposaurusMotion.bite(SeedlingMotion, config, target, radius, t)
		end,
		step = function(sim, controls, dt, draw, bite)
			return SnaposaurusMotion.step(sim, controls, dt, draw, bite), nil
		end,
		grow = function(controls, t)
			return SnaposaurusMotion.grow(SeedlingMotion, Snaposaurus.grow, controls, t)
		end,
		jawSpits = true,
	},
}

local function lookOf(character: Model): Look
	return LOOKS[character:GetAttribute("Look") :: any] or LOOKS.Seedling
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
local function measure(state: State): number
	local top, leg = state.top, state.leg
	if top == nil or leg == nil or top.Parent == nil or leg.Parent == nil then
		return 0
	end
	local restOf = state.look.restOf
	return (boneWorld(top).Position - boneWorld(leg).Position).Magnitude
		/ (restOf[state.look.config.topBone].Position - restOf.LegR1.Position).Magnitude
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
	local topName = Seedling.bonePrefix .. state.look.config.topBone
	state.top = visual:FindFirstChild(topName, true) :: Bone?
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
			local rest = state.look.restOf[name]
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
	local look = lookOf(character)
	local state: State = {
		character = character,
		look = look,
		grewAt = nil,
		root = nil,
		humanoid = nil,
		frame = nil,
		bones = {},
		meshes = {},
		anchors = {},
		top = nil,
		leg = nil,
		units = 0,
		sim = look.new(),
		motion = SeedlingMotion.newState(),
		waiting = false,
		wake = nil,
		bite = nil,
		throwAt = nil,
		throwSide = "R",
		hands = {},
		feet = {},
		steps = {},
		ground = Vector3.zero,
		head = nil,
		last = nil,
		speed = Vector3.zero,
		airUntil = 0,
		wakeSeen = 0,
		still = 0,
		slept = nil,
		woke = nil,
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
	-- (The other looks' clock is in the Seedling's motion inside it.)
	local clock = state.sim.body or state.sim
	clock.t = offset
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

-- Shows and hides the parts that come and go (the pot's whole and broken
-- parts, eyes, and what is inside a mouth). `fade` is how see-through
-- the broken pieces are.
local function show(state: State, parts: Shown, fade: number)
	-- Parts that always show say how see-through the plant is now.
	local whole = state.meshes.Pot or state.meshes.Plant
	local body = whole and whole[1]
	local normal = if body then body.Transparency else 0
	local key = `{math.floor(fade * 20)}{normal}`
	for name, on in parts do
		key ..= `{name}{if type(on) == "number" then math.floor(on * 100) else on}`
	end
	if key == state.shown then
		return
	end
	state.shown = key
	for name, on in parts do
		local list: { BasePart } = state.meshes[name] or {}
		for _, part in list do
			local amount = if on then normal else 1
			if type(on) == "number" then
				amount = math.max(normal, 1 - on)
			elseif on and name == "Shards" then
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
-- returns how far the feet are over the ground, in units. The last number is
-- how far over it the model stands, if there is ground near.
local function offGround(
	state: State,
	root: BasePart,
	units: number,
	dt: number
): (boolean, number?, number?)
	local config = state.look.config
	local gait = config.gait
	local now = os.clock()
	local usual = PlantsConfig.rootHeight * units / config.studsPerUnit
	local flewAt = state.character:GetAttribute("FlewAt")
	local look = math.max(
		gait.airGap,
		config.footSearch,
		if state.motion.flying then config.flight.runHeight else 0
	)
	local depth = usual + look * units
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -depth, 0), state.params)
	local near = hit ~= nil and hit.Distance < usual + gait.airGap * units
	local flying = SeedlingMotion.flying(
		config.flight,
		state.motion,
		if type(flewAt) == "number" then flewAt else nil,
		workspace:GetServerTimeNow(),
		near
	)
	local under = nil
	if hit and hit.Distance <= usual + config.footSearch * units then
		under = hit.Distance - (if hit.Instance:IsA("Terrain") then config.terrainLift else 0)
	end
	state.legs = SeedlingMotion.legs(
		config,
		if state.legs > 0 then state.legs else usual,
		usual,
		under,
		state.speed.Y > gait.airGap * 4 or (flying and not near),
		units,
		dt
	)
	if near then
		state.airUntil = 0
	elseif flying or math.abs(state.speed.Y) > gait.airGap * 4 then
		-- Stays in the air through the still moment at the top of a jump.
		state.airUntil = now + 0.25
	end
	local height = if hit then (hit.Distance - usual) / units else math.huge
	local over = if hit then math.max(0, (hit.Distance - state.legs) / units) else nil
	return now < state.airUntil, if flying then height else nil, over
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
	local bored = state.look.config.bored
	local before = state.still - bored.after
	state.still = if busy or state.character:GetAttribute("Invisible") == true
		then 0
		else state.still + dt
	local t = state.still - bored.after
	if t < 0 or t >= bored.stop then
		if state.smack and state.still == 0 then
			if bored.soundLoops then
				PlantSounds.hush(state.smack, bored.soundFade)
			else
				state.smack:Destroy()
			end
			state.smack = nil
		end
		if t >= bored.stop then
			state.still = 0
		end
		return nil
	end
	if isMine and t < bored.turnSeconds then
		faceCamera(root, math.min(1, dt / (bored.turnSeconds - t)))
	end
	-- A plant hiding in the grass isn't given away.
	local heard = isMine or state.character:GetAttribute("InGrass") ~= true
	for _, snap in if bored.snapSound and heard then bored.snaps else {} do
		if before < snap[1] and t >= snap[1] then
			PlantSounds.bored(root, bored.snapSound)
		end
	end
	if bored.soundLoops then
		if t >= bored.soundAt and heard then
			state.smack = state.smack or PlantSounds.snore(root, bored.sound)
		elseif state.smack then
			PlantSounds.hush(state.smack, bored.soundFade)
			state.smack = nil
		end
		return t
	end
	-- One sound, or one for each of its mouths.
	for _, at in if bored.sound then bored.soundsAt or { bored.soundAt } else {} do
		if before < at and t >= at and heard then
			if state.smack then
				state.smack:Destroy()
			end
			state.smack = PlantSounds.bored(root, bored.sound, bored.soundSeconds, bored.soundFade)
		end
	end
	return t
end

-- Keeps the look out of the wood of a hollow log it is in or beside.
local function fitLog(state: State, poses: any, feet: CFrame, units: number)
	local forest = Map.Forest
	local fit, config = forest.logFit, state.look.config
	if config.levels[#config.levels] > forest.logMaxLevel then
		return
	end
	local at = feet.Position
	for _, log in forest.logs do
		local along, across = MapRules.logLocal(log, at.X, at.Z)
		if
			math.abs(along) > log.length / 2 + fit.near
			or math.abs(across) > forest.logInnerWidth / 2 + forest.logThickness + fit.near
		then
			continue
		end
		local function turned(way: Vector3): vector
			way *= units
			return if log.alongZ
				then vector.create(way.Z, way.Y, way.X)
				else vector.create(way.X, way.Y, way.Z)
		end
		local scale = units / config.studsPerUnit
		LogFit.fit(
			LogFit.sizes(forest, log),
			poses,
			vector.create(along, at.Y - Map.groundY, across),
			turned(feet.RightVector),
			turned(feet.UpVector),
			turned(-feet.LookVector),
			fit.headGap * scale,
			fit.leafGap * scale,
			state.look.model.count.neck
		)
		return
	end
end

-- The foot of a look's neck.
local function soilOf(look: Look): vector
	local soil = if look.model.size then look.model.size.soilY or 0 else 0
	return vector.create(0, look.config.stand + soil, 0)
end

local function animate(state: State, dt: number, isMine: boolean)
	local root, frameAt = state.root, state.frame
	if root == nil or frameAt == nil or #state.bones == 0 then
		return
	end
	local units = state.units
	local look = state.look
	local config = look.config
	local gait = config.gait
	local inAir, height, over = offGround(state, root, units, dt)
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
	local controls = look.game(
		state.motion,
		dt,
		speed,
		if speed > 0.01 then -flat.Z / speed else 1,
		inAir,
		state.speed.Y,
		height,
		over
	)
	local wake = state.wake
	local evolve = evolving[state.character]
	local busy = evolve ~= nil
		or speed > gait.still
		or inAir
		or wake ~= nil
		or state.waiting
		or state.bite ~= nil
		or state.throwAt ~= nil
		or root.Anchored
	local bored = boredom(state, root, dt, busy, isMine)
	if look.sleep then
		if bored then
			state.slept, state.woke = bored, nil
		elseif state.slept then
			state.woke = (state.woke or 0) + dt
		end
		if state.slept then
			local lying = look.sleep(state.motion, controls, dt, state.slept, state.woke)
			if lying then
				controls = lying
			else
				state.slept, state.woke = nil, nil
			end
		end
	elseif bored and look.bored then
		controls = look.bored(controls, bored)
	end
	if evolve then
		-- The old look shakes until it changes (or has its own way to go);
		-- the new one grows.
		local times = evolve.times
		local since = os.clock() - evolve.at
		local isNew = table.find(config.levels, evolve.level) ~= nil
		if look.grow and isNew and state.grewAt == nil then
			state.grewAt = os.clock()
		end
		local grown = if state.grewAt and look.grow
			then look.grow(controls, os.clock() - state.grewAt)
			else nil
		if grown then
			controls = grown
		elseif not isNew then
			local gone = math.min(since, times.swapAt)
			if look.leave and look.leaveFor == evolve.level then
				controls = look.leave(controls, gone, times.swapAt)
			else
				controls.tremble = times.tremble * gone / times.swapAt
			end
		end
		if since > times.safe then
			evolving[state.character] = nil
			state.grewAt = nil
		end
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
		local moving = at >= WAKE.free and (speed > gait.walkSpeed or inAir or state.bite ~= nil)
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
	local most = gait.dragMax * dt
	if felt.Magnitude > most then
		felt = felt.Unit * most
	end
	felt *= gait.drag

	local bite = nil
	local biting = state.bite
	if biting and biting.spit then
		local spat = os.clock() - biting.start
		if look.jawSpits then
			if spat < SPIT.openSeconds + SPIT.hold then
				controls.jaw = SPIT.jaw
			else
				state.bite = nil
			end
		else
			local head = look.model.rest.Head
			local to = SPIT.toward
			bite = look.bite(
				config.bite,
				soilOf(look),
				vector.create(head[1] + to[1], head[2] + to[2], head[3] + to[3]),
				0,
				VenomLook.spitTime(spat, config.bite.out, SPIT.hold)
			)
			if bite == nil then
				state.bite = nil
			end
		end
	elseif biting then
		local target = biting.target
		if target and target:IsDescendantOf(workspace) then
			local body = if target:IsA("Model")
				then target:FindFirstChild("HumanoidRootPart")
				else target
			if body and body:IsA("BasePart") then
				biting.point = body.Position
				local level = target:GetAttribute("PlantLevel")
				if body ~= target and type(level) == "number" then
					-- A plant is bitten on the nearest part of its body.
					local from = root.Position
					local ball = Aim.nearestBall(
						Seedlings.body(body, level),
						{ x = from.X, y = from.Y, z = from.Z }
					)
					biting.point = Vector3.new(ball.x, ball.y, ball.z)
					biting.radius = ball.radius
				end
			end
		end
		local place = (feet:PointToObjectSpace(biting.point) / units) :: any
		bite = look.bite(
			config.bite,
			soilOf(look),
			place,
			biting.radius / units,
			os.clock() - biting.start
		)
		if bite == nil then
			state.bite = nil
		elseif look.closest then
			-- The mouth that was closest as it began does all of the bite.
			biting.mouth = biting.mouth or look.closest(state.sim, place)
			bite.mouth = biting.mouth
		end
	end

	local level = config.levels[1]
	if state.throwAt then
		local t = os.clock() - state.throwAt
		local side = state.throwSide
		controls[`throw{side}`], controls[`throwOpen{side}`] = SlashLook.throw(SLASH, level, t)
		if t >= SLASH.throw.stop then
			state.throwAt = nil
		end
	end

	local poses, parts
	for step = 1, steps do
		look.drag(state.sim, (felt / steps) :: any, turned / steps)
		poses, parts = look.step(state.sim, controls, part, step == steps, bite)
	end
	if poses == nil then
		return
	end
	if parts then
		show(state, parts, 0)
	end
	local adrift: CFrame? = nil
	if at and at < WAKE.shatter + WAKE.shardSeconds then
		SeedlingMotion.shards(SeedlingModel, at - WAKE.shatter, poses)
		if wake and wake.brokeAt then
			adrift = feet:ToObjectSpace(wake.brokeAt)
		end
	end
	if state.wake == nil and not state.waiting then
		fitLog(state, poses, feet, units)
	end
	local lift = Vector3.new(0, raise.Y * units, 0)
	local arm = SLASH.throw.arms[level]
	local fromRoot = root.CFrame:ToObjectSpace(feet)
	for side: Side, name in { R = arm.from, L = arm.left } :: any do
		local hand = poses[name]
		if hand then
			state.hands[side] = fromRoot * ((hand.p :: any) * units + lift)
		end
	end
	if wake == nil and not inAir and state.motion.move > 0 then
		-- One sound, also for two feet at once.
		local heights = FootstepRules.heights(Footsteps.legs[level], poses)
		if FootstepRules.landed(Footsteps, state.steps, heights, dt) > 0 then
			PlantSounds.footstep(root)
		end
	else
		table.clear(state.steps)
	end
	table.clear(state.feet)
	for _, name in PowerUpLooks.dash.feet[level] or {} do
		local foot = poses[name]
		if foot then
			table.insert(state.feet, fromRoot * ((foot.p :: any) * units + lift))
		end
	end
	state.ground = fromRoot * lift
	local main = poses.Head
	if main then
		state.head = fromRoot
			* CFrame.fromMatrix(
				(main.p :: any) * units + lift,
				main.x :: any,
				main.y :: any,
				main.z :: any
			)
	end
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

local function forget(character: Model)
	local state = states[character]
	if state then
		for _, connection in state.connections do
			connection:Disconnect()
		end
		-- A snore would go on for ever.
		if state.smack then
			state.smack:Destroy()
		end
	end
	states[character] = nil
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, character in CollectionService:GetTagged(Seedling.tag) do
		if not character:IsA("Model") then
			continue
		end
		local state = stateOf(character)
		if state.look ~= lookOf(character) then
			-- It has grown (or shrunk) into another look.
			forget(character)
			state = stateOf(character)
		end
		local isMine = character == player.Character
		if state.dirty or math.abs(measure(state) - state.units) > 1e-3 then
			relist(state)
		end
		-- Your own animation is started by Seedlings.wake; others' by the
		-- server's time, so a late joiner sees the rest of it.
		if isMine then
			state.waiting = state.look.name == "Seedling" and begun ~= character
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
	local held = os.clock() < heldUntil
	if state and not held and CollectionService:HasTag(state.character, Seedling.tag) then
		local wake = state.wake
		held = state.waiting or (wake ~= nil and wake.from + os.clock() - wake.start < WAKE.free)
	end
	if (player:GetAttribute("HeldLocal") == true) ~= held then
		player:SetAttribute("HeldLocal", held)
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if held and humanoid then
		humanoid:Move(Vector3.zero)
		humanoid.Jump = false
	end
end

-- Plays your plant's starting animation, all of it or the short one, once
-- its model has loaded. `begin` is called as it starts.
function Seedlings.wake(character: Model, full: boolean, begin: () -> ())
	-- Growing up is over, if it was, and so is any other look once the
	-- server's change arrives.
	evolving[character] = nil
	heldUntil = 0
	local patience = os.clock() + WAKE.loadSeconds
	while
		character:GetAttribute("Look") ~= "Seedling"
		and os.clock() < patience
		and character.Parent
	do
		task.wait()
	end
	if states[character] and states[character].look ~= lookOf(character) then
		forget(character)
	end
	local state = stateOf(character)
	begun = nil
	if state.wake and state.wake.hush then
		state.wake.hush()
	end
	state.wake, state.bite = nil, nil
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
	begun = character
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
	if
		root == nil
		or (
			state.bite
			and not state.bite.spit
			and now - state.bite.start < state.look.config.bite.stop
		)
	then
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
		local spot = Aim.missPoint(
			Seedlings.biteArea(root, mine),
			{ x = at.X, y = root.Position.Y + PlantsConfig.scaleByLevel[mine], z = at.Z }
		)
		at = Vector3.new(spot.x, spot.y, spot.z)
	end
	state.bite = { start = now, target = target, point = at, radius = radius }
	return true
end

-- A plant spits: its main mouth opens and stays open while the stream leaves.
function Seedlings.spit(model: Instance?)
	if
		model == nil
		or not model:IsA("Model")
		or not CollectionService:HasTag(model, Seedling.tag)
	then
		return
	end
	local state = stateOf(model)
	state.still = 0
	state.bite = {
		start = os.clock(),
		target = nil,
		point = Vector3.zero,
		radius = 0,
		mouth = nil,
		spit = true,
	}
end

-- A plant throws with its right or left arm, or lower mouth on that side
-- (Rules/SlashLook).
function Seedlings.throw(model: Instance?, side: Side)
	if
		model == nil
		or not model:IsA("Model")
		or not CollectionService:HasTag(model, Seedling.tag)
	then
		return
	end
	local state = stateOf(model)
	state.still = 0
	state.throwAt, state.throwSide = os.clock(), side
end

-- Where that arm or mouth is now; nil for plants without this look.
function Seedlings.hand(model: Model, side: Side): Vector3?
	local state = states[model]
	if state == nil or state.root == nil or state.hands[side] == nil then
		return nil
	end
	return state.root.CFrame:PointToWorldSpace(state.hands[side])
end

-- Where its feet are now, and the ground under its middle.
function Seedlings.feet(model: Model): ({ Vector3 }, Vector3?)
	local state = states[model]
	if state == nil or state.root == nil then
		return {}, nil
	end
	local at = state.root.CFrame
	local feet = {}
	for _, foot in state.feet do
		table.insert(feet, at:PointToWorldSpace(foot))
	end
	return feet, at:PointToWorldSpace(state.ground)
end

-- Its main head now, how many studs one of its model's units is, and the level
-- whose look it wears.
function Seedlings.head(model: Model): (CFrame?, number, number)
	local state = states[model]
	if state == nil or state.root == nil or state.head == nil then
		return nil, 0, 0
	end
	return state.root.CFrame * state.head, state.units, state.look.config.levels[1]
end

-- The plant starts to grow up a level (Controllers/Evolutions).
function Seedlings.evolve(model: Model, level: number, isMine: boolean)
	local now = os.clock()
	local times = EvolutionRules.forLevel(Evolution, level)
	evolving[model] = { at = now, level = level, times = times }
	local state = states[model]
	if state then
		state.bite, state.grewAt = nil, nil
	end
	if isMine then
		heldUntil = now + times.free
	end
end

-- Growing up is cut short: the plant dropped a level.
function Seedlings.stopEvolving(model: Model, isMine: boolean)
	evolving[model] = nil
	local state = states[model]
	if state then
		state.grewAt = nil
	end
	if isMine then
		heldUntil = 0
	end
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
		forget(character :: Model)
	end)
	-- Just after Roblox's own controls have moved the plant.
	RunService:BindToRenderStep("SeedlingHold", Enum.RenderPriority.Input.Value + 1, hold)
	RunService.RenderStepped:Connect(step)
end

return Seedlings
