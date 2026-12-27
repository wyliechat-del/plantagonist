--[[
	Creatures (power up carriers) by territory, flies in the field, and cows
	that drop cow poo in the Grassland.

	Creatures are single anchored parts moved by code: they wander, and run
	from plants that come close. A plant eats one by biting it (Combat).

	Sleeping bats hang under the forest big trees' branches. They don't
	move, don't count toward the forest's creatures, and a new one hangs in
	the same spot a few seconds after one is eaten.

	Flying bats (build 27A) each fly their own loop (Config/BatPaths), one
	a loop, and don't count toward any quarter's creatures either. An eaten
	one is back at its loop's start a few seconds later.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BatModel = require(ReplicatedStorage.Shared.Config.BatModel)
local BatMoves = require(ReplicatedStorage.Shared.Config.BatMoves)
local BatPaths = require(ReplicatedStorage.Shared.Config.BatPaths)
local BeeModel = require(ReplicatedStorage.Shared.Config.BeeModel)
local BlowfishModel = require(ReplicatedStorage.Shared.Config.BlowfishModel)
local BlowfishMoves = require(ReplicatedStorage.Shared.Config.BlowfishMoves)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Deciduodocus = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local EelModel = require(ReplicatedStorage.Shared.Config.EelModel)
local EelMoves = require(ReplicatedStorage.Shared.Config.EelMoves)
local FlyModel = require(ReplicatedStorage.Shared.Config.FlyModel)
local HillsShape = require(ReplicatedStorage.Shared.Config.HillsShape)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local SleepingBatModel = require(ReplicatedStorage.Shared.Config.SleepingBatModel)
local SleepingBatMoves = require(ReplicatedStorage.Shared.Config.SleepingBatMoves)
local SnailModel = require(ReplicatedStorage.Shared.Config.SnailModel)
local SnakeModel = require(ReplicatedStorage.Shared.Config.SnakeModel)
local ToadModel = require(ReplicatedStorage.Shared.Config.ToadModel)
local ToadMoves = require(ReplicatedStorage.Shared.Config.ToadMoves)
local MantisModel = require(ReplicatedStorage.Shared.Config.MantisModel)
local MantisMoves = require(ReplicatedStorage.Shared.Config.MantisMoves)
local StickInsectModel = require(ReplicatedStorage.Shared.Config.StickInsectModel)
local StickInsectMoves = require(ReplicatedStorage.Shared.Config.StickInsectMoves)
local BullAntModel = require(ReplicatedStorage.Shared.Config.BullAntModel)
local BullAntMoves = require(ReplicatedStorage.Shared.Config.BullAntMoves)
local BombardierBeetleModel = require(ReplicatedStorage.Shared.Config.BombardierBeetleModel)
local BombardierBeetleMoves = require(ReplicatedStorage.Shared.Config.BombardierBeetleMoves)
local SkunkModel = require(ReplicatedStorage.Shared.Config.SkunkModel)
local SkunkMoves = require(ReplicatedStorage.Shared.Config.SkunkMoves)
local CentipedeModel = require(ReplicatedStorage.Shared.Config.CentipedeModel)
local CowModel = require(ReplicatedStorage.Shared.Config.CowModel)
local CowMoves = require(ReplicatedStorage.Shared.Config.CowMoves)
local ChameleonModel = require(ReplicatedStorage.Shared.Config.ChameleonModel)
local ChameleonMoves = require(ReplicatedStorage.Shared.Config.ChameleonMoves)
local CentipedeMoves = require(ReplicatedStorage.Shared.Config.CentipedeMoves)
local SpiderModel = require(ReplicatedStorage.Shared.Config.SpiderModel)
local WaspModel = require(ReplicatedStorage.Shared.Config.WaspModel)
local BatFlight = require(ReplicatedStorage.Shared.Rules.BatFlight)
local CowRules = require(ReplicatedStorage.Shared.Rules.Cows)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local Steering = require(ReplicatedStorage.Shared.Rules.Steering)

local Effects = require(script.Parent.Effects)
local MapBuilder = require(script.Parent.MapBuilder)
local Pickups = require(script.Parent.Pickups)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local Creatures = {}

export type Creature = {
	id: string, -- creature id from Config/PowerUps, or "fly"
	part: BasePart,
	territory: string, -- territory name, or "Field" for flies
	area: string, -- from MapRules.creatureArea: where it may go
	x: number,
	z: number,
	targetX: number,
	targetZ: number,
	phase: number,
	radius: number,
	alive: boolean,
	dodgeStart: number,
	dodgeUntil: number,
	dodgeReadyAt: number,
	-- Which way round it flies when its dodge is a circle (fleeCircle).
	dodgeSide: number,
	dodgeX: number,
	dodgeZ: number,
	-- The plant it is fleeing from (for creatures that face it, fleeRise).
	fleeFrom: BasePart?,
	-- Set on a sleeping bat: where it hangs.
	roost: any?,
	-- Set on a creature that hops (Creatures.hopper): where in its hop
	-- loop it is (seconds added to the server clock), as the client draws it.
	hopPhase: number?,
	walkPhase: number?,
	-- Eels (build 26G): out of the water after a flee and wriggling back,
	-- and the height its body's bottom sits at now (eased between the
	-- water's surface and the ground).
	stranded: boolean?,
	baseY: number?,
	-- Blowfish (build 26I): its swim clock's start (seconds added to the
	-- server clock, so the client's ball and the server agree) and the
	-- dive it is on (a new heading at each dive).
	swimPhase: number?,
	dive: number?,
	-- Chameleons (build 26N): the perch it sits on (MapBuilder.chameleonPerches),
	-- its label, where it sits now, and its turn to face a plant (from, to).
	perch: any?,
	perchLabel: string?,
	perchFrame: CFrame?,
	turnFrom: CFrame?,
	turnTo: CFrame?,
	-- Flying bats (build 27A): which loop of BatPaths it flies, and the
	-- server time it was `flightFrom` studs round it (it flies on at
	-- BatModel.speed from there).
	flightPath: number?,
	flightStart: number?,
	flightFrom: number?,
}

-- A flying bat's loop, cut into points a step apart, with the height to
-- fly at by each point and the highest a fright may take it there.
type BatLoop = {
	path: BatFlight.Path,
	cruise: { number },
	top: { number },
	-- What the rays found by each point, before easing.
	raw: { heights: { number }, roofs: { number } },
	-- Bent round the players' trees (build 38): the loop it is changing over
	-- from, and since when (server time).
	from: BatLoop?,
	since: number?,
}

type Cow = {
	part: BasePart,
	-- Which cow it is (1 on), for its place in the walk and stop cycle.
	index: number,
	-- The pen it lives in, or nil while it walks home after a toss.
	field: any,
	-- The pen it walks home to (the last pen it lived in).
	home: any,
	-- Facing (radians: (cos, sin) in x, z), and how it walks in its pen
	-- (Rules/Cows: "walk", "turn" or "pause", seconds into it, turn end).
	heading: number,
	mode: string,
	timer: number,
	late: number,
	-- When it landed on its backside after a toss, until it stands.
	satAt: number?,
	turnTo: number,
	-- Walking home: the points to walk through (MapRules.cowHomePath),
	-- the next one, and whether it is pushing through its pen's gate.
	path: { { number } }?,
	pathIndex: number,
	inGate: boolean,
	-- The look the client shows (CowModel attributes) and when it began.
	look: string,
	-- Held by a plant until `heldUntil`, then tossed.
	holder: BasePart?,
	holderScale: number,
	heldUntil: number,
	-- While flying after a toss.
	flying: boolean,
	y: number,
	velocity: Vector3,
	x: number,
	z: number,
	nextPoo: number,
}

local TICK = 1 / 15
local folder: Folder
local creatures: { Creature } = {}
local byPart: { [BasePart]: Creature } = {}
local cows: { Cow } = {}
local idsByTerritory: { [string]: { string } } = {}
local batLoops: { BatLoop } = {}

function Creatures.fromInstance(instance: Instance?): Creature?
	if instance == nil or not instance:IsA("BasePart") then
		return nil
	end
	local creature = byPart[instance]
	return if creature and creature.alive then creature else nil
end

local setCowLook: (cow: Cow, look: string) -> ()
local useGate: (cow: Cow, using: boolean) -> ()

-- The cow for a part, if it is one and nobody is holding or tossing it.
local function freeCow(instance: Instance?): Cow?
	for _, cow in cows do
		if cow.part == instance then
			return if cow.holder == nil and not cow.flying then cow else nil
		end
	end
	return nil
end

function Creatures.isCow(instance: Instance?): boolean
	for _, cow in cows do
		if cow.part == instance then
			return true
		end
	end
	return false
end

-- A plant picks up a cow: it is held over `holder` for a moment, then tossed
-- the way the holder faces. Returns false if the cow is busy.
function Creatures.pickUpCow(instance: Instance?, holder: BasePart, scale: number): boolean
	local cow = freeCow(instance)
	if cow == nil then
		return false
	end
	cow.holder = holder
	cow.satAt = nil
	cow.holderScale = scale
	cow.heldUntil = os.clock() + CreaturesConfig.cows.holdSeconds
	useGate(cow, false)
	setCowLook(cow, "held")
	return true
end

function Creatures.all(): { Creature }
	return creatures
end

local spawnRoosting: (roost: any) -> ()
local spawnPerched: (perch: any, label: string, territory: string?) -> ()
local spawnFlying: (index: number) -> ()
local turnAtDive: (creature: Creature) -> ()
local blowfishMiddle: (
	creature: Creature,
	x: number,
	z: number,
	ground: number,
	now: number,
	dt: number
) -> number

-- Removes an eaten creature and returns it.
function Creatures.eat(creature: Creature)
	if creature.roost and creature.alive then
		task.delay(
			creature.roost.respawnSeconds or Map.Forest.batRespawnSeconds,
			spawnRoosting,
			creature.roost
		)
	end
	if creature.perch and creature.alive and CreaturesConfig.chameleon.everyPerch then
		task.delay(
			CreaturesConfig.chameleon.respawnSeconds,
			spawnPerched,
			creature.perch,
			creature.perchLabel
		)
	end
	if creature.flightPath and creature.alive then
		task.delay(BatModel.respawnSeconds, spawnFlying, creature.flightPath)
	end
	creature.alive = false
	byPart[creature.part] = nil
	local index = table.find(creatures, creature)
	if index then
		table.remove(creatures, index)
	end
	creature.part:Destroy()
end

local function randomFieldPoint(): (number, number)
	local angle = Util.random() * math.pi * 2
	local distance = Util.random() * (Map.Field.radius - 6)
	return math.cos(angle) * distance, math.sin(angle) * distance
end

-- Ground under a creature. In a tunnel it is under the rock, so the ray
-- (which stops on top of the rock) would put it on the roof. Swimmers
-- (eels, blowfish) look through the river's bridges, so a leap or bounce
-- across one comes down in the water, not on the deck (Wylie, build 27D).
local function groundFor(area: string, x: number, z: number, swimmer: boolean?): number
	if area == "Tunnel" and MapRules.inTunnel(Map, HillsShape, x, z) then
		return Map.groundY
	end
	if swimmer then
		return MapBuilder.groundUnderBridgesY(x, z, false)
	end
	return MapBuilder.groundY(x, z)
end

-- Whether a creature swims (and so looks through the bridges).
local function swims(id: string): boolean
	return CreaturesConfig.leapSwim[id] ~= nil or CreaturesConfig.puffer[id] ~= nil
end

local flyWarned = false

-- Dresses a fly's root part (the invisible ball that is caught and eaten)
-- with a copy of the Fly model from ServerStorage, scaled to
-- FlyModel.height. Each model part keeps its place from the root
-- (`RestOffset`) and which move it belongs to (`FlyMove`); the client
-- animates it. Returns false (with one warning) without the model.
local function dressFly(root: BasePart): boolean
	local source = ServerStorage:FindFirstChild(FlyModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not flyWarned then
			flyWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {FlyModel.model}; flies stay plain balls. Import models/creatures/{FlyModel.model}.glb.`
			)
		end
		return false
	end
	local model = source:Clone()
	model.Name = "FlyModel"
	local scale = FlyModel.height / FlyModel.modelHeight
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(FlyModel.body, true)
	-- World axes from the body's middle (Studio's import tilts part frames).
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin = CFrame.new(centre) * CFrame.Angles(0, math.rad(FlyModel.importTurn), 0)
	local moveOf = {}
	for index, move in FlyModel.moves do
		for _, name in move.parts do
			moveOf[name] = index
		end
	end
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = FlyModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = FlyModel.transparency[item.Name] or 0
			item:SetAttribute("RestOffset", origin:ToObjectSpace(item.CFrame))
			if moveOf[item.Name] then
				item:SetAttribute("FlyMove", moveOf[item.Name])
			end
			item.CFrame = root.CFrame * origin:ToObjectSpace(item.CFrame)
		end
	end
	root:SetAttribute("FlyScale", scale)
	root:SetAttribute("FlyPhase", Util.random() * FlyModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, FlyModel.tag)
	return true
end

-- The frame a model was imported in, from its body's middle `centre`,
-- and which way the import left the model's right (+x) and front (-z) in
-- it (1 or -1), so hinges and turns match the preview. `info` is a model
-- config with importTurn, bodyCentre, frontPart and (unless the model is
-- the same on both sides) rightPart.
local function importFrame(model: Model, centre: Vector3, info: any): (CFrame, number, number)
	local origin = CFrame.new(centre) * CFrame.Angles(0, math.rad(info.importTurn), 0)
	local function sideSign(check: any, axis: string, index: number): number
		if check == nil then
			return 1
		end
		local part = model:FindFirstChild(check.name, true)
		if not part or not part:IsA("BasePart") then
			return 1
		end
		local placed = (origin:PointToObjectSpace(part.Position) :: any)[axis]
		local expected = check.centre[index] - info.bodyCentre[index]
		return if placed * expected < 0 then -1 else 1
	end
	if sideSign(info.frontPart, "Z", 3) < 0 then
		-- Its face would trail: turn it round so it leads.
		origin *= CFrame.Angles(0, math.pi, 0)
	end
	return origin, sideSign(info.rightPart, "X", 1), sideSign(info.frontPart, "Z", 3)
end

local spiderWarned = false

-- Dresses a spider's root part (the block that is caught and eaten) with a
-- copy of the Spider model from ServerStorage, SpiderModel.height tall
-- with its feet at the bottom of the block. Each part keeps its place from
-- the root (`RestOffset`); each leg also keeps its hinge from the root
-- (`SpiderHinge`). The client walks it. Returns the model's top above the
-- root's middle, or nil (with one warning) without the model.
local function dressSpider(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(SpiderModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not spiderWarned then
			spiderWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {SpiderModel.model}; spiders stay plain blocks.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "SpiderModel"
	local scale = SpiderModel.height / SpiderModel.modelHeight
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(SpiderModel.body, true)
	-- World axes from the body's middle (Studio's import tilts part frames).
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin, signX, signZ = importFrame(model, centre, SpiderModel)
	local bodyCentre = SpiderModel.bodyCentre
	local half = root.Size.Y / 2
	local lift = CFrame.new(0, SpiderModel.feetBelowCentre * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = SpiderModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			local leg = SpiderModel.legs[item.Name]
			if leg then
				local hinge = leg.hinge
				item:SetAttribute(
					"SpiderHinge",
					lift.Position
						+ Vector3.new(
								signX * (hinge[1] - bodyCentre[1]),
								hinge[2] - bodyCentre[2],
								signZ * (hinge[3] - bodyCentre[3])
							)
							* scale
				)
			end
			item.CFrame = root.CFrame * rest
		end
	end
	-- A mirrored import turns the legs the other way.
	root:SetAttribute("SpiderTurn", signX * signZ)
	root:SetAttribute("SpiderScale", scale)
	root:SetAttribute("SpiderPhase", Util.random() * SpiderModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, SpiderModel.tag)
	return SpiderModel.height - half
end

local beeWarned = false

-- Dresses a bee's root part (the block that is caught and eaten) with a
-- copy of the Bee model from ServerStorage, BeeModel.length long with its
-- feet at the bottom of the block. Each part keeps its place from the
-- root (`RestOffset`); wings and legs also keep their hinge from the root
-- (`BeeHinge`). The client flaps, rocks and swaps faces. Returns the
-- model's top above the root's middle, or nil (with one warning) without
-- the model.
local function dressBee(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(BeeModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not beeWarned then
			beeWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {BeeModel.model}; bees stay plain blocks. Import models/creatures/{BeeModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "BeeModel"
	local scale = BeeModel.length / BeeModel.modelLength
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(BeeModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin, signX, signZ = importFrame(model, centre, BeeModel)
	local bodyCentre = BeeModel.bodyCentre
	local half = root.Size.Y / 2
	local lift = CFrame.new(0, BeeModel.feetBelowCentre * scale - half, 0)
	local function hingeOf(hinge: { number }): Vector3
		return lift.Position
			+ Vector3.new(
					signX * (hinge[1] - bodyCentre[1]),
					hinge[2] - bodyCentre[2],
					signZ * (hinge[3] - bodyCentre[3])
				)
				* scale
	end
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = BeeModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = if item.Name == BeeModel.angryFace
				then 1
				else BeeModel.transparency[item.Name] or 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			local moving = BeeModel.wings[item.Name] or BeeModel.legs[item.Name]
			if moving then
				item:SetAttribute("BeeHinge", hingeOf(moving.hinge))
			end
			item.CFrame = root.CFrame * rest
		end
	end
	root:SetAttribute("BeeRockHinge", hingeOf(BeeModel.rockHinge))
	-- A mirrored import turns the wings and legs the other way.
	root:SetAttribute("BeeTurn", signX * signZ)
	root:SetAttribute("BeePhase", Util.random() * BeeModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, BeeModel.tag)
	return BeeModel.modelHeight * scale - half
end

local snailWarned = false

-- Dresses a snail's root part (the block that is caught and eaten) with a
-- copy of the Snail model from ServerStorage, SnailModel.length long with
-- its foot on the bottom of the block. Each part keeps its place from the
-- root (`RestOffset`) and its size (`RestSize`); the hole parts start
-- hidden. The client crawls it and plays the fright. Returns the model's
-- top above the root's middle, or nil (with one warning) without the model.
local function dressSnail(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(SnailModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not snailWarned then
			snailWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {SnailModel.model}; snails stay plain blocks. Import models/creatures/{SnailModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "SnailModel"
	for _, item in model:GetDescendants() do
		if SnailModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = SnailModel.length / SnailModel.modelLength
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(SnailModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin, signX, signZ = importFrame(model, centre, SnailModel)
	local half = root.Size.Y / 2
	local lift = CFrame.new(0, SnailModel.feetBelowCentre * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = SnailModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = if SnailModel.hiddenAtRest[item.Name] then 1 else 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, shell's middle at the origin) sits in the
	-- root's space, and which way the import left its axes.
	local c = SnailModel.bodyCentre
	root:SetAttribute(
		"SnailOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("SnailSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("SnailScale", scale)
	root:SetAttribute("SnailPhase", Util.random() * SnailModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, SnailModel.tag)
	return SnailModel.modelTop * scale - half
end

local waspWarned = false

-- Dresses a wasp's root part (the block that is caught and eaten) with a
-- copy of the Wasp model from ServerStorage, WaspModel.length long with
-- its feet at the bottom of the block. Each part keeps its place from the
-- root (`RestOffset`). The client flaps the wings, antennae and legs and
-- plays the flee. Returns the model's top above the root's middle, or nil
-- (with one warning) without the model.
local function dressWasp(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(WaspModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not waspWarned then
			waspWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {WaspModel.model}; wasps stay plain blocks. Import models/creatures/{WaspModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "WaspModel"
	local scale = WaspModel.length / WaspModel.modelLength
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(WaspModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin, signX, signZ = importFrame(model, centre, WaspModel)
	local half = root.Size.Y / 2
	local lift = CFrame.new(0, WaspModel.feetBelowCentre * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = WaspModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = WaspModel.transparency[item.Name] or 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, thorax's middle at bodyCentre) sits in the
	-- root's space, and which way the import left its axes.
	local c = WaspModel.bodyCentre
	root:SetAttribute(
		"WaspOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("WaspSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("WaspScale", scale)
	root:SetAttribute("WaspPhase", Util.random() * WaspModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, WaspModel.tag)
	return WaspModel.height * scale - half
end

local snakeWarned = false

-- Dresses a snake's root part (the block that is caught and eaten) with a
-- copy of the Snake model from ServerStorage, SnakeModel.length long,
-- lying on the ground at the bottom of the block with the middle of its S
-- over the block. Each part keeps its place from the root (`RestOffset`).
-- The client slithers it, flicks the tongue and plays the coil. Returns
-- the model's top above the root's middle, or nil (with one warning)
-- without the model.
local function dressSnake(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(SnakeModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not snakeWarned then
			snakeWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {SnakeModel.model}; snakes stay plain blocks. Import models/creatures/{SnakeModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "SnakeModel"
	local scale = SnakeModel.length / SnakeModel.modelLength
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(SnakeModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local origin, signX, signZ = importFrame(model, centre, SnakeModel)
	local signs = Vector3.new(signX, 1, signZ)
	local c, b = SnakeModel.bodyCentre, SnakeModel.blockCentre
	local half = root.Size.Y / 2
	-- Moves the head's middle so that the model point blockCentre lands at
	-- the bottom middle of the block (the body's bottom on the ground).
	local liftPosition = Vector3.new(0, -half, 0)
		- Vector3.new(b[1] - c[1], b[2] - c[2], b[3] - c[3]) * signs * scale
	local lift = CFrame.new(liftPosition)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			-- Body pieces keep their texture (the pattern), so no colour.
			local colour = SnakeModel.colours[item.Name]
			for prefix, prefixColour in SnakeModel.colourPrefixes do
				if string.sub(item.Name, 1, #prefix) == prefix then
					colour = prefixColour
				end
			end
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space sits in the root's space, and which way the import
	-- left its axes.
	root:SetAttribute("SnakeOrigin", liftPosition - Vector3.new(c[1], c[2], c[3]) * signs * scale)
	root:SetAttribute("SnakeSigns", signs)
	root:SetAttribute("SnakeScale", scale)
	root:SetAttribute("SnakePhase", Util.random() * SnakeModel.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, SnakeModel.tag)
	return SnakeModel.height * scale - half
end

local eelWarned = false

-- Dresses an eel's root part (the block that is caught and eaten) with a
-- copy of the Eel model from ServerStorage, its body's bottom at the
-- bottom of the block and the model point EelModel.blockCentre over the
-- block. Each part keeps its place from the root (`RestOffset`) and its
-- size (`RestSize`). The client draws the swim, the jaw, the fins and the
-- flee leap. Returns the model's top above the root's middle, or nil
-- (with one warning) without the model.
local function dressEel(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(EelModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not eelWarned then
			eelWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {EelModel.model}; eels stay plain blocks. Import models/creatures/{EelModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "EelModel"
	for _, item in model:GetDescendants() do
		if EelModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = EelModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(EelModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = EelModel.importTurn,
		frontPart = EelModel.frontPart,
		bodyCentre = EelMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local signs = Vector3.new(signX, 1, signZ)
	local c, b = EelMoves.bodyCentre, EelModel.blockCentre
	local half = root.Size.Y / 2
	-- Moves the head's middle so that the model point blockCentre lands at
	-- the bottom middle of the block.
	local liftPosition = Vector3.new(0, -half, 0)
		- Vector3.new(b[1] - c[1], b[2] - c[2], b[3] - c[3]) * signs * scale
	local lift = CFrame.new(liftPosition)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = EelMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space sits in the root's space, and which way the import
	-- left its axes.
	root:SetAttribute("EelOrigin", liftPosition - Vector3.new(c[1], c[2], c[3]) * signs * scale)
	root:SetAttribute("EelSigns", signs)
	root:SetAttribute("EelScale", scale)
	root:SetAttribute("EelPhase", Util.random() * EelMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, EelModel.tag)
	return EelMoves.modelTop * scale - half
end

local blowfishWarned = false

-- Dresses a blowfish's root part (the block that is caught and eaten) with
-- a copy of the Blowfish model from ServerStorage, the body's middle
-- (BlowfishMoves.middle) at the middle of the block. Each part keeps its
-- place from the root (`RestOffset`) and its size (`RestSize`); the ball,
-- spikes and pout start hidden. The client draws the tail and fins, the
-- puff and the wriggle; the server moves it up and down. Returns the
-- model's top above the root's middle, or nil (with one warning) without
-- the model.
local function dressBlowfish(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(BlowfishModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not blowfishWarned then
			blowfishWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {BlowfishModel.model}; blowfish stay plain blocks. Import models/creatures/{BlowfishModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "BlowfishModel"
	local scale = BlowfishModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(BlowfishModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = BlowfishModel.importTurn,
		frontPart = BlowfishModel.frontPart,
		bodyCentre = BlowfishMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local c, m = BlowfishMoves.bodyCentre, BlowfishMoves.middle
	-- The Body part's middle sits a little above the body's middle.
	local lift = CFrame.new(0, (c[2] - m[2]) * scale, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = BlowfishMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = if BlowfishMoves.hiddenAtRest[item.Name] then 1 else 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space sits in the root's space, and which way the import
	-- left its axes.
	root:SetAttribute(
		"BlowfishOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("BlowfishSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("BlowfishScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, BlowfishModel.tag)
	return (BlowfishMoves.modelTop - m[2]) * scale
end

local toadWarned = false

-- Dresses a toad's root part (the block that is caught and eaten) with a
-- copy of the Toad model from ServerStorage, its feet at the bottom of the
-- block and its body's middle over the block. Each part keeps its place
-- from the root (`RestOffset`) and its size (`RestSize`); the tongue and
-- the pout start hidden. The client draws the hops, the tongue and the
-- flee leaps. Returns the model's top above the root's middle, or nil
-- (with one warning) without the model.
local function dressToad(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(ToadModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not toadWarned then
			toadWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {ToadModel.model}; toads stay plain blocks. Import models/creatures/{ToadModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "ToadModel"
	for _, item in model:GetDescendants() do
		if ToadModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = ToadModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(ToadModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = ToadModel.importTurn,
		frontPart = ToadModel.frontPart,
		bodyCentre = ToadMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = ToadMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = ToadModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			item.Transparency = if ToadModel.hiddenAtRest[item.Name] then 1 else 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"ToadOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("ToadSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("ToadScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, ToadModel.tag)
	return ToadMoves.modelTop * scale - half
end

-- Each clockwork walker's moves (Config/Creatures.clockwork) and the
-- attribute its client controller reads its walk phase from.
local clockworkFor = {
	mantis = { moves = MantisMoves, phase = "MantisPhase" },
	stickInsect = { moves = StickInsectMoves, phase = "StickInsectPhase" },
}

local mantisWarned = false

-- Dresses a mantis's root part (the block that is caught and eaten) with a
-- copy of the Mantis model from ServerStorage, its feet at the bottom of
-- the block and its chest over the block. Each part keeps its place from
-- the root (`RestOffset`) and its size (`RestSize`). The client draws the
-- walk, the waving antennae and the praying flee. Returns the model's top
-- above the root's middle, or nil (with one warning) without the model.
local function dressMantis(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(MantisModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not mantisWarned then
			mantisWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {MantisModel.model}; mantises stay plain blocks. Import models/creatures/{MantisModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "MantisModel"
	for _, item in model:GetDescendants() do
		if MantisModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = MantisModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(MantisModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = MantisModel.importTurn,
		frontPart = MantisModel.frontPart,
		rightPart = MantisModel.rightPart,
		bodyCentre = MantisMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = MantisMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = MantisModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"MantisOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("MantisSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("MantisScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, MantisModel.tag)
	return MantisMoves.modelTop * scale - half
end

local stickInsectWarned = false

-- Dresses a stick insect's root part (the block that is caught and eaten)
-- with a copy of the StickInsect model from ServerStorage, its feet at the
-- bottom of the block and its thorax over the block. Each part keeps its place from
-- the root (`RestOffset`) and its size (`RestSize`). The client draws the
-- walk, the look about, the waving antennae and the flee. Returns the model's top
-- above the root's middle, or nil (with one warning) without the model.
local function dressStickInsect(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(StickInsectModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not stickInsectWarned then
			stickInsectWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {StickInsectModel.model}; stick insects stay plain blocks. Import models/creatures/{StickInsectModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "StickInsectModel"
	for _, item in model:GetDescendants() do
		if StickInsectModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = StickInsectModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(StickInsectModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = StickInsectModel.importTurn,
		frontPart = StickInsectModel.frontPart,
		rightPart = StickInsectModel.rightPart,
		bodyCentre = StickInsectMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = StickInsectMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = StickInsectModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"StickInsectOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("StickInsectSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("StickInsectScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, StickInsectModel.tag)
	return StickInsectMoves.modelTop * scale - half
end

local bullAntWarned = false

-- Dresses a bull ant's root part (the block that is caught and eaten) with a
-- copy of the BullAnt model from ServerStorage, its feet at the bottom of
-- the block and its thorax over the block. Each part keeps its place from
-- the root (`RestOffset`) and its size (`RestSize`). The client draws the
-- walk, the antennae and the snapping flee (angry lids hidden until then). Returns the model's top
-- above the root's middle, or nil (with one warning) without the model.
local function dressBullAnt(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(BullAntModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not bullAntWarned then
			bullAntWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {BullAntModel.model}; bull ants stay plain blocks. Import models/creatures/{BullAntModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "BullAntModel"
	for _, item in model:GetDescendants() do
		if BullAntModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = BullAntModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(BullAntModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = BullAntModel.importTurn,
		frontPart = BullAntModel.frontPart,
		rightPart = BullAntModel.rightPart,
		bodyCentre = BullAntMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = BullAntMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = BullAntModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			if BullAntMoves.hiddenAtRest[item.Name] then
				item.Transparency = 1
			end
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"BullAntOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("BullAntSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("BullAntScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, BullAntModel.tag)
	return BullAntMoves.modelTop * scale - half
end

local skunkWarned = false

-- Dresses a skunk's root part (the block that is caught and eaten) with a
-- copy of the Skunk model from ServerStorage, its feet at the bottom of
-- the block and its body over the block. Each part keeps its place from
-- the root (`RestOffset`) and its size (`RestSize`). The client draws the
-- trot, the tail and the spray, and the orange puffs. Returns the model's top
-- above the root's middle, or nil (with one warning) without the model.
local function dressSkunk(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(SkunkModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not skunkWarned then
			skunkWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {SkunkModel.model}; skunks stay plain blocks. Import models/creatures/{SkunkModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "SkunkModel"
	local scale = SkunkModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(SkunkModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = SkunkModel.importTurn,
		frontPart = SkunkModel.frontPart,
		rightPart = SkunkModel.rightPart,
		bodyCentre = SkunkMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = SkunkMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = SkunkMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"SkunkOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("SkunkSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("SkunkScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, SkunkModel.tag)
	return SkunkMoves.modelTop * scale - half
end

local beetleWarned = false

-- Dresses a bombardier beetle's root part (the block that is caught and
-- eaten) with a copy of the BombardierBeetle model from ServerStorage, its
-- feet at the bottom of the block and its body over the block. Each part
-- keeps its place from the root (`RestOffset`) and its size (`RestSize`).
-- The client draws the walk, the squirt and the wings. Returns the
-- model's top above the root's middle, or nil (with one warning) without
-- the model.
local function dressBombardierBeetle(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(BombardierBeetleModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not beetleWarned then
			beetleWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {BombardierBeetleModel.model}; bombardier beetles stay plain blocks. Import models/creatures/{BombardierBeetleModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "BombardierBeetleModel"
	local scale = BombardierBeetleModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(BombardierBeetleModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = BombardierBeetleModel.importTurn,
		frontPart = BombardierBeetleModel.frontPart,
		rightPart = BombardierBeetleModel.rightPart,
		bodyCentre = BombardierBeetleMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = BombardierBeetleMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = BombardierBeetleMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			-- See-through wings; the wings and the frown start hidden (the
			-- client shows them in the flee).
			item.Transparency = if BombardierBeetleMoves.hiddenAtRest[item.Name]
				then 1
				else BombardierBeetleMoves.transparency[item.Name] or 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"BombardierBeetleOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("BombardierBeetleSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("BombardierBeetleScale", scale)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, BombardierBeetleModel.tag)
	return BombardierBeetleMoves.modelTop * scale - half
end

local centipedeWarned = false

-- Dresses a centipede's root part (the block that is caught and eaten)
-- with a copy of the Centipede model from ServerStorage, its feet at the
-- bottom of the block and its middle plate over the block. Each part
-- keeps its place from the root (`RestOffset`). The client draws the
-- walk, the antennae and the jumping run away. Returns the model's top
-- above the root's middle, or nil (with one warning) without the model.
local function dressCentipede(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(CentipedeModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not centipedeWarned then
			centipedeWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {CentipedeModel.model}; centipedes stay plain blocks. Import models/creatures/{CentipedeModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "CentipedeModel"
	for _, item in model:GetDescendants() do
		if CentipedeModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = CentipedeModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(CentipedeModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = CentipedeModel.importTurn,
		frontPart = CentipedeModel.frontPart,
		rightPart = CentipedeModel.rightPart,
		bodyCentre = CentipedeMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = CentipedeMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			for _, entry in CentipedeModel.colourPrefixes do
				if string.sub(item.Name, 1, #entry.prefix) == entry.prefix then
					item.Color = Util.colour(entry.colour)
					break
				end
			end
			item.Transparency = 0
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item.CFrame = root.CFrame * rest
		end
	end
	-- Where model space (studs, ground at y 0) sits in the root's space,
	-- and which way the import left its axes.
	root:SetAttribute(
		"CentipedeOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("CentipedeSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("CentipedeScale", scale)
	-- Its own walk phase, so centipedes don't all step together.
	root:SetAttribute("CentipedePhase", Util.random() * CentipedeMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, CentipedeModel.tag)
	return CentipedeMoves.modelTop * scale - half
end

local chameleonWarned = false

-- Dresses a chameleon's root part (the block that is caught and eaten)
-- with a copy of the Chameleon model from ServerStorage, its feet at the
-- bottom of the block. Each part keeps its place from the root
-- (`RestOffset`) and its size (`RestSize`). The client draws the rocking,
-- the colour change, the jaw and the tongue. Returns the model's top above
-- the root's middle, or nil (with one warning) without the model.
local function dressChameleon(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(ChameleonModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not chameleonWarned then
			chameleonWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {ChameleonModel.model}; chameleons stay plain blocks. Import models/creatures/{ChameleonModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "ChameleonModel"
	for _, item in model:GetDescendants() do
		if ChameleonModel.previewOnly[item.Name] then
			item:Destroy()
		end
	end
	local scale = ChameleonModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(ChameleonModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = ChameleonModel.importTurn,
		frontPart = ChameleonModel.frontPart,
		rightPart = ChameleonModel.rightPart,
		bodyCentre = ChameleonMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = ChameleonMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = ChameleonModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	root:SetAttribute(
		"ChameleonOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("ChameleonSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("ChameleonScale", scale)
	-- Its own rocking phase, so chameleons don't all rock together.
	root:SetAttribute("ChameleonPhase", Util.random() * ChameleonMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, ChameleonModel.tag)
	return ChameleonMoves.modelTop * scale - half
end

local batWarned = false

-- Dresses a flying bat's root part (the block that is caught and eaten)
-- with a copy of the Bat model from ServerStorage (build 27A), its body's
-- middle at the block's middle. Each part keeps its place from the root
-- (`RestOffset`) and its size (`RestSize`); the client flies the model
-- along the bat's loop and draws the wing strokes. Returns the model's
-- top above the root's middle, or nil (with one warning) without the model.
local function dressBat(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(BatModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not batWarned then
			batWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {BatModel.model}; flying bats stay plain blocks. Import models/creatures/{BatModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "BatModel"
	local scale = BatModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(BatModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = BatModel.importTurn,
		frontPart = BatModel.frontPart,
		rightPart = BatModel.rightPart,
		bodyCentre = BatMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = BatMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	local c = BatMoves.bodyCentre
	root:SetAttribute("BatOrigin", -Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale)
	root:SetAttribute("BatSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("BatScale", scale)
	-- Its own stroke clock, so the bats don't all flap together.
	root:SetAttribute("BatPhase", Util.random() * BatMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, BatModel.tag)
	return (BatMoves.modelTop - c[2]) * scale
end

local sleepingBatWarned = false

-- Dresses a sleeping bat's root part (the block that is caught and eaten)
-- with a copy of the SleepingBat model from ServerStorage (build 27D), its
-- feet at the top of the block (against the branch or roof it hangs from).
-- Each part keeps its place from the root (`RestOffset`) and its size
-- (`RestSize`); the client draws the rocking and the wing stretch. Returns
-- the model's lowest point below the root's middle, or nil (with one
-- warning) without the model.
local function dressSleepingBat(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(SleepingBatModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not sleepingBatWarned then
			sleepingBatWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {SleepingBatModel.model}; sleeping bats stay plain blocks. Import models/creatures/{SleepingBatModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "SleepingBatModel"
	local scale = SleepingBatModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(SleepingBatModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = SleepingBatModel.importTurn,
		frontPart = SleepingBatModel.frontPart,
		rightPart = SleepingBatModel.rightPart,
		bodyCentre = SleepingBatMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = SleepingBatMoves.bodyCentre
	-- The body's middle sits this far from the root's middle, so the feet
	-- (the model's origin) are at the block's top.
	local lift = CFrame.new(0, c[2] * scale + half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = SleepingBatMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	root:SetAttribute(
		"SleepingBatOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("SleepingBatSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("SleepingBatScale", scale)
	-- Its own clock, so the sleeping bats don't all rock together.
	root:SetAttribute("SleepingBatPhase", Util.random() * SleepingBatMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, SleepingBatModel.tag)
	return -SleepingBatMoves.modelBottom * scale - half
end

-- Where a perched creature's block sits: its bottom on the perch, its top
-- along the perch's `up`, facing `forward`.
local function perchCFrame(position: Vector3, up: Vector3, forward: Vector3, half: number): CFrame
	return CFrame.fromMatrix(position + up * half, forward:Cross(up), up)
end

local function spawnCreature(id: string, territory: string, native: boolean)
	if id == "chameleon" then
		-- Chameleons sit on a free perch in the quarter (build 26O).
		local taken = {}
		for _, creature in creatures do
			if creature.perch and creature.alive then
				taken[creature.perch] = true
			end
		end
		local free = MapRules.freePerches(Map, MapBuilder.chameleonPerches(), taken, territory)
		if #free > 0 then
			spawnPerched(Util.pick(free), PowerUpsConfig.creatures.chameleon.name, territory)
		end
		return
	end
	local x, z
	local area = MapRules.creatureArea(Map, id, native)
	local size, colour, label
	if id == "fly" then
		x, z = randomFieldPoint()
		size = CreaturesConfig.flies.size
		colour = Color3.fromRGB(30, 30, 30)
		label = "Fly"
	else
		-- Snakes at home start in their quarter's grass patches if they can.
		local grass = CreaturesConfig.grassSpawn[id]
		if grass and native then
			x, z = MapRules.randomPointInGrass(
				Map,
				territory,
				area,
				grass.edgeMargin,
				grass.tries,
				Util.random,
				HillsShape
			)
		end
		if x == nil or z == nil then
			x, z = MapRules.randomPointInArea(Map, territory, area, Util.random, HillsShape)
		end
		local info = PowerUpsConfig.creatures[id]
		size = CreaturesConfig.bodySize[info.size]
		colour = Util.colour(PowerUpsConfig.families[info.family].colour)
		label = info.name
	end
	local part = Util.part({
		Name = id,
		Shape = if id == "fly" then Enum.PartType.Ball else Enum.PartType.Block,
		Size = Vector3.one * size,
		Position = Vector3.new(x, groundFor(area, x, z, swims(id)) + size / 2, z),
		Color = colour,
		CanCollide = false,
		CanTouch = false,
		Parent = folder,
	})
	part:SetAttribute("CreatureId", id)
	if id == "fly" then
		dressFly(part)
	else
		local top, gap = nil, 0
		if id == "spider" then
			top, gap = dressSpider(part), SpiderModel.labelGap
		elseif id == "bee" then
			top, gap = dressBee(part), BeeModel.labelGap
		elseif id == "snail" then
			top, gap = dressSnail(part), SnailModel.labelGap
		elseif id == "wasp" then
			top, gap = dressWasp(part), WaspModel.labelGap
		elseif id == "snake" then
			top, gap = dressSnake(part), SnakeModel.labelGap
		elseif id == "toad" then
			top, gap = dressToad(part), ToadModel.labelGap
		elseif id == "mantis" then
			top, gap = dressMantis(part), MantisModel.labelGap
		elseif id == "stickInsect" then
			top, gap = dressStickInsect(part), StickInsectModel.labelGap
		elseif id == "bullAnt" then
			top, gap = dressBullAnt(part), BullAntModel.labelGap
			-- Its own walk phase, so the ants don't all step together.
			part:SetAttribute("BullAntPhase", Util.random() * BullAntMoves.loopSeconds)
		elseif id == "skunk" then
			top, gap = dressSkunk(part), SkunkModel.labelGap
			-- Its own trot phase, so the skunks don't all step together.
			part:SetAttribute("SkunkPhase", Util.random() * SkunkMoves.loopSeconds)
		elseif id == "bombardierBeetle" then
			top, gap = dressBombardierBeetle(part), BombardierBeetleModel.labelGap
			-- Its own walk phase, so the beetles don't all step together.
			part:SetAttribute(
				"BombardierBeetlePhase",
				Util.random() * BombardierBeetleMoves.loopSeconds
			)
		elseif id == "centipede" then
			top, gap = dressCentipede(part), CentipedeModel.labelGap
		elseif id == "eel" then
			top, gap = dressEel(part), EelModel.labelGap
		elseif id == "blowfish" then
			top, gap = dressBlowfish(part), BlowfishModel.labelGap
		end
		Util.label(part, label, if top then top + gap else size / 2 + 1)
	end
	local creature: Creature = {
		id = id,
		part = part,
		territory = territory,
		area = area,
		x = x,
		z = z,
		targetX = x,
		targetZ = z,
		phase = Util.random() * math.pi * 2,
		radius = size / 2,
		alive = true,
		dodgeStart = -math.huge,
		dodgeUntil = 0,
		dodgeReadyAt = 0,
		dodgeSide = 1,
		dodgeX = 0,
		dodgeZ = 0,
	}
	if CreaturesConfig.hopper[id] then
		-- The client reads the same phase, so its hops match the moves here.
		creature.hopPhase = Util.random() * ToadMoves.loopSeconds
		part:SetAttribute("HopPhase", creature.hopPhase)
	end
	if CreaturesConfig.puffer[id] then
		-- The swim clock (under, then at the top); the client's tail and
		-- fins don't need it, but its start is random so they don't all dive
		-- together.
		creature.swimPhase = Util.random() * (BlowfishModel.underSeconds + BlowfishModel.topSeconds)
	end
	if CreaturesConfig.clockwork[id] then
		-- The client walks its legs on the same phase, so the body moves
		-- here only while a leg steps.
		local clock = clockworkFor[id]
		creature.walkPhase = Util.random() * clock.moves.loopSeconds
		part:SetAttribute(clock.phase, creature.walkPhase)
	end
	table.insert(creatures, creature)
	byPart[part] = creature
end

-- A sleeping bat hanging upside down under a branch (a roost from
-- MapRules.forestRoosts). Its label hangs below it.
function spawnRoosting(roost: any)
	local id = "bat"
	local info = PowerUpsConfig.creatures[id]
	local size = CreaturesConfig.bodySize[info.size]
	local position = Vector3.new(roost.x, roost.y, roost.z)
	local facing = position + Vector3.new(roost.out[1], 0, roost.out[2])
	local part = Util.part({
		Name = id,
		Size = Vector3.one * size,
		-- Upright, facing out: the model hangs from the block's top
		-- (build 27D; a plain block turned upside down before).
		CFrame = CFrame.lookAt(position, facing),
		Color = Util.colour(PowerUpsConfig.families[info.family].colour),
		CanCollide = false,
		CanTouch = false,
		Parent = folder,
	})
	part:SetAttribute("CreatureId", id)
	part:SetAttribute("Sleeping", true)
	-- Where it can be bitten from (MapRules.batInReach).
	part:SetAttribute("RoostTree", roost.tree)
	part:SetAttribute("RoostDeck", roost.fromDeck)
	local bottom = dressSleepingBat(part)
	Util.label(part, info.name, -((bottom or size / 2) + SleepingBatModel.labelGap))
	local creature: Creature = {
		id = id,
		part = part,
		territory = "Roost",
		area = "Roost",
		x = roost.x,
		z = roost.z,
		targetX = roost.x,
		targetZ = roost.z,
		phase = 0,
		radius = size / 2,
		alive = true,
		dodgeStart = -math.huge,
		dodgeUntil = 0,
		dodgeReadyAt = 0,
		dodgeSide = 1,
		dodgeX = 0,
		dodgeZ = 0,
		roost = roost,
	}
	table.insert(creatures, creature)
	byPart[part] = creature
end

-- A chameleon on its perch (build 26N). It never moves. In the test mode
-- its label says which spot of the series it is (Wylie: "Chameleon 1/15")
-- and it counts in no quarter ("Perch"); otherwise it counts in the
-- quarter it was spawned for.
function spawnPerched(perch: any, label: string, territory: string?)
	local id = "chameleon"
	local info = PowerUpsConfig.creatures[id]
	local size = CreaturesConfig.bodySize[info.size]
	local frame = perchCFrame(perch.position, perch.up, perch.forward, size / 2)
	local part = Util.part({
		Name = label,
		Size = Vector3.one * size,
		CFrame = frame,
		Color = Util.colour(PowerUpsConfig.families[info.family].colour),
		CanCollide = false,
		CanTouch = false,
		Parent = folder,
	})
	part:SetAttribute("CreatureId", id)
	local top = dressChameleon(part)
	Util.label(part, label, if top then top + ChameleonModel.labelGap else size / 2 + 1)
	local creature: Creature = {
		id = id,
		part = part,
		territory = territory or "Perch",
		area = "Perch",
		x = frame.Position.X,
		z = frame.Position.Z,
		targetX = frame.Position.X,
		targetZ = frame.Position.Z,
		phase = 0,
		radius = size / 2,
		alive = true,
		dodgeStart = -math.huge,
		dodgeUntil = 0,
		dodgeReadyAt = 0,
		dodgeSide = 1,
		dodgeX = 0,
		dodgeZ = 0,
		perch = perch,
		perchLabel = label,
		perchFrame = frame,
	}
	table.insert(creatures, creature)
	byPart[part] = creature
end

-- Things a flying bat's height rays look past: the creatures, players'
-- plants, and see-through parts the rays have met (invisible walls).
local batRayParams = RaycastParams.new()
batRayParams.FilterType = Enum.RaycastFilterType.Exclude
batRayParams.IgnoreWater = true

-- The hollow logs, which a flying bat goes over (build 27G).
local batLogParams = RaycastParams.new()
batLogParams.FilterType = Enum.RaycastFilterType.Include

-- The first solid thing a ray from `from` along `direction` meets, looking
-- past see-through parts. Returns where, or nil.
local function batRay(from: Vector3, direction: Vector3): Vector3?
	for _ = 1, 8 do
		local result = workspace:Raycast(from, direction, batRayParams)
		if result == nil then
			return nil
		end
		local hit = result.Instance
		if hit:IsA("BasePart") and hit.Transparency >= 0.9 then
			batRayParams:AddToFilter(hit)
			continue
		end
		return result.Position
	end
	return nil
end

-- A flying bat's loop (build 27A): its points, and by each point the
-- height to fly at (BatModel.height above the ground, or over anything
-- low on the way) and the highest a fright may take it (BatModel.fleeHeight
-- above the ground). Both stay `ceilingGap` under anything over it: a
-- tunnel's roof or mouth, the moon bridge's arch, a deck, the shed's door
-- frame (build 27F: it flew up into a tunnel mouth's rock, and over the
-- moon bridge). The ground in a tunnel is its floor, not the rock over
-- it; over the river it is the water (under the bridges, not their
-- decks); ground much higher than the map's floor where the loop passes
-- close to a cliff is the cliff top, not ground, so it is the floor too.
-- A hollow log under any part of the wings is flown over (build 27G: the
-- height ray started inside the log, so the bat went through it).
-- Where the loop is the same as `known`, that one's heights are used again.
local function batLoop(path: BatFlight.Path, known: BatLoop?): BatLoop
	local cruise, roofs = {}, {}
	local reach = BatModel.obstacleReach
	for n = 1, path.count do
		local x, z = path.x[n], path.z[n]
		if known and known.path.x[n] == x and known.path.z[n] == z then
			cruise[n], roofs[n] = known.raw.heights[n], known.raw.roofs[n]
			continue
		end
		local ahead, behind = n % path.count + 1, (n - 2) % path.count + 1
		local across =
			Vector3.new(-(path.z[ahead] - path.z[behind]), 0, path.x[ahead] - path.x[behind])
		across = if across.Magnitude > 0 then across.Unit else Vector3.xAxis
		local ground = if MapRules.inTunnel(Map, HillsShape, x, z)
			then Map.groundY
			else MapBuilder.groundUnderBridgesY(x, z, true)
		if ground > Map.groundY + reach then
			ground = Map.groundY
		end
		local height = ground + BatModel.height
		local clear = ground + 1
		local low = batRay(Vector3.new(x, ground + reach, z), Vector3.new(0, -reach - 0.5, 0))
		if low then
			height = math.max(height, low.Y + BatModel.obstacleGap)
			clear = math.max(clear, low.Y + 0.1)
		end
		local logReach = BatModel.logRayHeight
		for _, side in { -1, 0, 1 } do
			local from = Vector3.new(x, ground + logReach, z) + across * (side * BatModel.wingReach)
			local log = workspace:Raycast(from, Vector3.new(0, -logReach - 0.5, 0), batLogParams)
			if log then
				height = math.max(height, log.Position.Y + BatModel.obstacleGap)
				clear = math.max(clear, log.Position.Y + 0.1)
			end
		end
		cruise[n] = height
		-- The lowest it may go under anything over it (with nothing over
		-- it, the map's wall height: open sky).
		local hit = batRay(Vector3.new(x, clear, z), Vector3.new(0, BatModel.fleeHeight + reach, 0))
		local roof = if hit then hit.Y - BatModel.ceilingGap else ground + Map.wallHeight
		-- Kept negative so easing takes the lowest nearby: the bat is under
		-- a roof's edge before it gets there.
		roofs[n] = -roof
	end
	local raw = { heights = cruise, roofs = roofs }
	local smooth = math.max(1, math.round(BatModel.smoothStuds / path.step))
	cruise = BatFlight.ease(cruise, smooth)
	roofs = BatFlight.ease(roofs, smooth)
	local tops = {}
	-- A fright climbs `fleeHeight` over the ground, or over what it is
	-- flying over (a log), up to the roof.
	local climb = BatModel.fleeHeight - BatModel.height
	for n = 1, path.count do
		local roof = -roofs[n]
		local height = cruise[n]
		cruise[n] = math.min(height, roof)
		tops[n] = math.max(cruise[n], math.min(height + climb, roof))
	end
	return { path = path, cruise = cruise, top = tops, raw = raw }
end

-- The loops round the players' trees: bent again when a tree comes or goes
-- (each client does the same in Controllers/Bats).
local batBase: { BatLoop } = {}
local batTrees = 0
local function bendBatLoops(now: number)
	local models = CollectionService:GetTagged(Deciduodocus.tag)
	local spots, sum = MapRules.treeSpots(models)
	if sum == batTrees then
		return
	end
	batTrees = sum
	local layout = MapRules.forestLayout(Map)
	local function blocked(x: number, z: number): boolean
		return MapRules.batBlocked(Map, HillsShape, layout, BatModel.wingReach, x, z)
	end
	for index, base in batBase do
		local path = BatFlight.bend(
			base.path,
			spots,
			BatModel.treeClear,
			BatModel.treeBlends,
			BatModel.treeSteepest,
			blocked
		)
		local old = batLoops[index]
		if path == base.path and old == base then
			continue
		end
		local from = old
		if old.from and old.since then
			local share = BatFlight.over(now - old.since, BatModel.treeSeconds)
			from = table.clone(old)
			from.path = BatFlight.mix(old.from.path, old.path, share)
			from.cruise = BatFlight.blend(old.from.cruise, old.cruise, share)
			from.top = BatFlight.blend(old.from.top, old.top, share)
		end
		from = table.clone(from)
		from.from, from.since = nil, nil
		local loop = batLoop(path, base)
		loop.from, loop.since = from, now
		batLoops[index] = loop
	end
end

-- Where a flying bat is at server time `now`: its block's frame, and how
-- far round its loop it is.
local function batFrame(creature: Creature, now: number): (CFrame, number)
	local loop = batLoops[creature.flightPath :: number]
	local distance = (now - (creature.flightStart :: number)) * BatModel.speed
		+ creature.flightFrom :: number
	local from = loop.from or loop
	local over = if loop.since then BatFlight.over(now - loop.since, BatModel.treeSeconds) else 1
	local function height(old: { number }, new: { number }): number
		local a = BatFlight.valueAt(loop.path, old, distance)
		return a + (BatFlight.valueAt(loop.path, new, distance) - a) * over
	end
	local x, z, dx, dz = BatFlight.between(from.path, loop.path, over, distance)
	local y = height(from.cruise, loop.cruise)
	local start = creature.part:GetAttribute("FleeStart")
	if type(start) == "number" then
		local lift = BatFlight.lift(
			now - start,
			BatMoves.fleeClimbSeconds,
			BatMoves.fleeSeconds - BatMoves.fleeClimbSeconds
		)
		if lift > 0 then
			local top = height(from.top, loop.top)
			y += (top - y) * lift
		end
	end
	local position = Vector3.new(x, y, z)
	return CFrame.lookAt(position, position + Vector3.new(dx, 0, dz)), distance
end

-- A flying bat at the start of loop `index` of BatPaths (build 27A).
function spawnFlying(index: number)
	local loop = batLoops[index]
	if loop == nil then
		return
	end
	local id = "bat"
	local info = PowerUpsConfig.creatures[id]
	local size = CreaturesConfig.bodySize[info.size]
	local part = Util.part({
		Name = id,
		Size = Vector3.one * size,
		Color = Util.colour(PowerUpsConfig.families[info.family].colour),
		CanCollide = false,
		CanTouch = false,
		Parent = folder,
	})
	part:SetAttribute("CreatureId", id)
	local now = workspace:GetServerTimeNow()
	local creature: Creature = {
		id = id,
		part = part,
		territory = "Flight",
		area = "Flight",
		x = 0,
		z = 0,
		targetX = 0,
		targetZ = 0,
		phase = 0,
		radius = size / 2,
		alive = true,
		dodgeStart = -math.huge,
		dodgeUntil = 0,
		dodgeReadyAt = 0,
		dodgeSide = 1,
		dodgeX = 0,
		dodgeZ = 0,
		flightPath = index,
		flightStart = now,
		flightFrom = 0,
	}
	local frame = batFrame(creature, now)
	part.CFrame = frame
	creature.x, creature.z = frame.Position.X, frame.Position.Z
	part:SetAttribute("BatPath", index)
	part:SetAttribute("BatStart", now)
	part:SetAttribute("BatFrom", 0)
	local top = dressBat(part)
	Util.label(part, info.name, if top then top + BatModel.labelGap else size / 2 + 1)
	table.insert(creatures, creature)
	byPart[part] = creature
end

-- A perched chameleon's tick: when a plant comes close it gets a fright
-- (the client turns it orange and spits the tongue), turning on its perch
-- to face the plant over `turnSeconds`.
local function perchTick(
	creature: Creature,
	threats: { any },
	now: number,
	parts: { BasePart },
	frames: { CFrame }
)
	local config = CreaturesConfig.chameleon
	local frame = creature.perchFrame :: CFrame
	if now >= creature.dodgeUntil and now >= creature.dodgeReadyAt then
		local nearest, nearestDistance = nil, CreaturesConfig.dodgeDistance
		for _, threat in threats do
			local distance = math.sqrt((threat.x - creature.x) ^ 2 + (threat.z - creature.z) ^ 2)
			if distance < nearestDistance then
				nearest, nearestDistance = threat, distance
			end
		end
		if nearest then
			local seconds = ChameleonMoves.fleeSeconds
			creature.fleeFrom = nearest.root
			creature.dodgeStart = now
			creature.dodgeUntil = now + seconds
			creature.dodgeReadyAt = creature.dodgeUntil + CreaturesConfig.dodgeCooldown
			creature.part:SetAttribute("FleeStart", workspace:GetServerTimeNow())
			creature.part:SetAttribute("FleeSeconds", seconds)
			local up = frame.UpVector
			local toward = nearest.root.Position - frame.Position
			toward -= up * toward:Dot(up)
			if toward.Magnitude > 0.1 then
				creature.turnFrom = frame
				creature.turnTo = CFrame.fromMatrix(frame.Position, toward.Unit:Cross(up), up)
			end
		end
	end
	local from, to = creature.turnFrom, creature.turnTo
	if from and to then
		local share = math.clamp((now - creature.dodgeStart) / config.turnSeconds, 0, 1)
		share = share * share * (3 - 2 * share)
		frame = from:Lerp(to, share)
		creature.perchFrame = frame
		if share >= 1 then
			creature.turnFrom, creature.turnTo = nil, nil
		end
		table.insert(parts, creature.part)
		table.insert(frames, frame)
	end
end

-- A flying bat's tick (build 27A): on round its loop at BatModel.speed.
-- When a plant comes close it screeches and climbs (the client draws the
-- quick strokes; the height is in batFrame), carrying on round the loop.
local function flightTick(
	creature: Creature,
	threats: { any },
	now: number,
	parts: { BasePart },
	frames: { CFrame }
)
	local serverNow = workspace:GetServerTimeNow()
	if now >= creature.dodgeUntil and now >= creature.dodgeReadyAt then
		for _, threat in threats do
			local distance = math.sqrt((threat.x - creature.x) ^ 2 + (threat.z - creature.z) ^ 2)
			if distance < CreaturesConfig.dodgeDistance then
				local seconds = BatMoves.fleeSeconds
				creature.fleeFrom = threat.root
				creature.dodgeStart = now
				creature.dodgeUntil = now + seconds
				creature.dodgeReadyAt = creature.dodgeUntil + CreaturesConfig.dodgeCooldown
				creature.part:SetAttribute("FleeStart", serverNow)
				creature.part:SetAttribute("FleeSeconds", seconds)
				break
			end
		end
	end
	local frame = batFrame(creature, serverNow)
	creature.x, creature.z = frame.Position.X, frame.Position.Z
	table.insert(parts, creature.part)
	table.insert(frames, frame)
end

-- At least one of each of a territory's own creatures (Wylie, build 26I):
-- spawns any that has none there, first removing one of the territory's
-- most common creature when it is full. Returns how many it spawned.
local function spawnMissing(territory: string, ids: { string }, count: number): number
	local byId: { [string]: number } = {}
	for _, creature in creatures do
		if creature.territory == territory and creature.alive then
			byId[creature.id] = (byId[creature.id] or 0) + 1
		end
	end
	local spawned = 0
	for _, id in MapRules.missingIds(ids, byId) do
		if count + spawned >= CreaturesConfig.capPerTerritory then
			local common = MapRules.mostCommonId(ids, byId)
			if common == nil then
				break
			end
			for _, creature in creatures do
				if creature.territory == territory and creature.id == common then
					Creatures.eat(creature)
					byId[common] -= 1
					spawned -= 1
					break
				end
			end
		end
		spawnCreature(id, territory, true)
		byId[id] = 1
		spawned += 1
	end
	return spawned
end

local function spawnTick()
	local counts: { [string]: number } = {}
	for _, creature in creatures do
		counts[creature.territory] = (counts[creature.territory] or 0) + 1
	end
	for territory, ids in idsByTerritory do
		if CreaturesConfig.atLeastOneEach then
			counts[territory] = (counts[territory] or 0)
				+ spawnMissing(territory, ids, counts[territory] or 0)
		end
		if (counts[territory] or 0) < CreaturesConfig.capPerTerritory then
			-- Mostly native creatures, some from next door, a few from across the map.
			local source =
				MapRules.spawnSource(Map, territory, CreaturesConfig.spawnMix, Util.random)
			local choices = idsByTerritory[source] or ids
			if source ~= territory then
				-- Blowfish and eels never visit (build 26C).
				choices = MapRules.visitorIds(choices, CreaturesConfig.stayHome)
			end
			if #choices > 0 then
				spawnCreature(Util.pick(choices), territory, source == territory)
			end
		end
	end
	if (counts.Field or 0) < CreaturesConfig.flies.cap then
		spawnCreature("fly", "Field", true)
	end
end

local function newTarget(creature: Creature)
	if creature.stranded then
		-- Out of the water: back to the nearest water or swamp.
		local wx, wz = MapRules.nearestAllowedSpot(
			Map,
			creature.area,
			creature.x,
			creature.z,
			EelModel.searchStep,
			EelModel.searchRadius,
			EelModel.searchDirections,
			HillsShape
		)
		if wx and wz then
			creature.targetX, creature.targetZ = wx, wz
			return
		end
	end
	local tx, tz =
		Steering.wanderTarget(creature.x, creature.z, CreaturesConfig.wanderRadius, Util.random)
	-- Prefer a spot in the creature's own area (river, marsh, tunnel...).
	for _ = 1, CreaturesConfig.areaTargetTries do
		if
			creature.territory == "Field"
			or MapRules.creatureAllowed(creature.area, MapRules.areaAt(Map, tx, tz, HillsShape))
		then
			break
		end
		tx, tz =
			Steering.wanderTarget(creature.x, creature.z, CreaturesConfig.wanderRadius, Util.random)
	end
	if creature.territory == "Field" then
		local distance = MapRules.distanceFromCentre(tx, tz)
		local limit = Map.Field.radius - 6
		if distance > limit then
			tx, tz = tx / distance * limit, tz / distance * limit
		end
	else
		tx, tz = MapRules.clampToTerritory(Map, creature.territory, tx, tz)
	end
	creature.targetX, creature.targetZ = tx, tz
end

-- Where a cow walks next: anywhere in its pen, or, if it was tossed out of
-- the pens, somewhere nearby outside them.
-- Shows `look` on a cow's model (CowModel attributes) if it changed.
function setCowLook(cow: Cow, look: string)
	if cow.look ~= look then
		cow.look = look
		cow.part:SetAttribute("CowMode", look)
		cow.part:SetAttribute("CowModeStart", workspace:GetServerTimeNow())
	end
end

-- Cows pushing through each pen's gate (build 26Q). The gate opens for the
-- first and shuts when the last is through.
local gateUsers: { [any]: { [Cow]: boolean } } = {}

function useGate(cow: Cow, using: boolean)
	local field = cow.home
	if field == nil or cow.inGate == using then
		return
	end
	cow.inGate = using
	local users = gateUsers[field] or {}
	gateUsers[field] = users
	local before = next(users) ~= nil
	users[cow] = if using then true else nil
	local after = next(users) ~= nil
	local gate = MapBuilder.penGate(field)
	if gate and before ~= after then
		gate:SetAttribute(if after then "OpenAt" else "ShutAt", workspace:GetServerTimeNow())
	end
end

-- A cow lands (or starts) in pen `field`: it walks there from now on.
local function settleCow(cow: Cow, field: any)
	local config = CreaturesConfig.cows
	cow.field, cow.home = field, field
	cow.path = nil
	cow.mode, cow.late = "walk", 0
	cow.timer = CowRules.startTimer(cow.index, config.count, os.clock(), config)
	setCowLook(cow, "walk")
end

-- Where a cow tipped back by `pitch` radians goes to rest on the ground at
-- height `ground` (Rules/Cows.sitOffset).
local function sitFrame(cow: Cow, facing: CFrame, pitch: number, ground: number): CFrame
	local forward, up = CowRules.sitOffset(pitch, CreaturesConfig.cows)
	return CFrame.new(cow.x, ground + up, cow.z)
		* facing
		* CFrame.new(0, 0, -forward)
		* CFrame.Angles(pitch, 0, 0)
end

-- A cow landed outside the pens: it walks home round what's in the way.
local function sendCowHome(cow: Cow)
	local config = CreaturesConfig.cows
	cow.field = nil
	cow.path = MapRules.cowHomePath(
		MapRules.cowObstacles(Map, config.avoidMargin),
		cow.x,
		cow.z,
		cow.home,
		config.gateApproach,
		config.gateInside,
		config.cornerGap
	)
	cow.pathIndex = 1
	setCowLook(cow, "walk")
end

-- Walks a cow home (no stops, Wylie): through its path, opening its pen's
-- gate as its nose nears it and shutting it once its back end is through.
local function walkCowHome(cow: Cow, dt: number)
	local config = CreaturesConfig.cows
	local path = cow.path :: { { number } }
	local gate, out = MapRules.penGate(cow.home)
	-- How far into the pen past the gate its middle is (out of the pen < 0).
	local depth = -((cow.x - gate[1]) * out[1] + (cow.z - gate[2]) * out[2])
	local nearGate = (cow.x - gate[1]) ^ 2 + (cow.z - gate[2]) ^ 2
		< (config.halfLength + config.gateTouch) ^ 2
	if cow.pathIndex >= #path - 1 and nearGate and depth < config.halfLength + config.gateClear then
		useGate(cow, true)
	elseif depth >= config.halfLength + config.gateClear then
		useGate(cow, false)
	end
	if CowRules.walkTo(cow, path[cow.pathIndex], config.speed * dt) then
		cow.pathIndex += 1
		if cow.pathIndex > #path then
			useGate(cow, false)
			settleCow(cow, cow.home)
		end
	end
end

-- Stops a dodge early (the way is blocked), and the bee's angry face with it.
-- A creature that flies up (fleeRise) stops running but finishes its flee,
-- and so does one that coils up (frightCoil).
local function endDodge(creature: Creature, now: number)
	if
		CreaturesConfig.fleeRise[creature.id]
		or CreaturesConfig.frightCoil[creature.id]
		or CreaturesConfig.frightFly[creature.id]
		or CreaturesConfig.backAway[creature.id]
		or CreaturesConfig.hopper[creature.id]
		or CreaturesConfig.leapSwim[creature.id]
		or CreaturesConfig.puffer[creature.id]
	then
		creature.dodgeX, creature.dodgeZ = 0, 0
		return
	end
	if now < creature.dodgeUntil then
		creature.part:SetAttribute("FleeSeconds", now - creature.dodgeStart)
	end
	creature.dodgeUntil = 0
end

-- At a blowfish's dive (and when it reaches where it was heading): turn
-- BlowfishModel.turnMin to turnMax degrees either way from its heading and
-- go on that way, staying in its own area; after turnTries misses, a
-- wander spot as usual.
function turnAtDive(creature: Creature)
	local dx, dz = creature.targetX - creature.x, creature.targetZ - creature.z
	if dx * dx + dz * dz < 0.01 then
		local look = creature.part.CFrame.LookVector
		dx, dz = look.X, look.Z
	end
	for _ = 1, BlowfishModel.turnTries do
		local side = if Util.random() < 0.5 then 1 else -1
		local degrees = side
			* (
				BlowfishModel.turnMin
				+ Util.random() * (BlowfishModel.turnMax - BlowfishModel.turnMin)
			)
		local tx, tz = Steering.turnedTarget(
			creature.x,
			creature.z,
			dx,
			dz,
			degrees,
			BlowfishModel.headingDistance
		)
		local cx, cz = MapRules.clampToTerritory(Map, creature.territory, tx, tz)
		if
			cx == tx
			and cz == tz
			and MapRules.creatureAllowed(creature.area, MapRules.areaAt(Map, tx, tz, HillsShape))
		then
			creature.targetX, creature.targetZ = tx, tz
			return
		end
	end
	newTarget(creature)
end

-- The height of a blowfish's body's middle at (x, z) now (Wylie, build
-- 26I): under the water or at its top by its swim clock; on land on the
-- ground (on top of grass blades, as the eel); while fleeing, lifted to
-- float the ball just clear of what is under it, bouncing. Out of a flee
-- it eases between heights at BlowfishModel.settleSpeed.
function blowfishMiddle(
	creature: Creature,
	x: number,
	z: number,
	ground: number,
	now: number,
	dt: number
): number
	local scale = BlowfishModel.scale
	local water = MapBuilder.groundUnderBridgesY(x, z, true)
	local onGrass = MapBuilder.groundMaterial(x, z)
		== (Enum.Material :: any)[EelModel.grassMaterial]
	local land = ground + (if onGrass then EelModel.grassLift else 0)
	local inWater = water > ground + 0.01
	local top = if inWater then water else land
	local rest
	if inWater then
		local up = Steering.diveCycle(
			workspace:GetServerTimeNow() + (creature.swimPhase or 0),
			BlowfishModel.underSeconds,
			BlowfishModel.topSeconds,
			BlowfishModel.depthEaseSeconds
		)
		rest = water - BlowfishModel.underDepth * scale * (1 - up)
		rest = math.max(rest, ground + BlowfishMoves.halfHeight * scale)
	else
		rest = land + BlowfishMoves.halfHeight * scale
	end
	local y
	if now < creature.dodgeUntil then
		local share, bounce = Steering.puffLift(
			now - creature.dodgeStart,
			BlowfishMoves.fleeSeconds,
			BlowfishMoves.puffSeconds,
			BlowfishModel.bounces,
			BlowfishModel.bounceHeight
		)
		local float = top + (BlowfishMoves.ballRadius + BlowfishModel.floatGap) * scale
		-- Up from where it was swimming; back down to where it is now
		-- (water or bank), which is where it carries on from.
		local elapsed = now - creature.dodgeStart
		local base = if elapsed < BlowfishMoves.fleeSeconds / 2
			then creature.baseY or rest
			else rest
		y = base + (float - base) * share + bounce
		if elapsed >= BlowfishMoves.fleeSeconds / 2 then
			creature.baseY = rest
		end
	else
		local base = creature.baseY or rest
		local most = BlowfishModel.settleSpeed * dt
		y = base + math.clamp(rest - base, -most, most)
		creature.baseY = y
	end
	return y
end

-- A frightened bombardier beetle's flight, `elapsed` seconds into its
-- flee: the share of its way away from the plant, and its height (studs).
local function flightShares(elapsed: number): (number, number)
	local f = BombardierBeetleMoves.flight
	return Steering.flight(
		elapsed / BombardierBeetleMoves.fleeSeconds,
		f.start,
		f.up,
		f.down,
		f.land
	)
end

local function flightAlong(elapsed: number): number
	return (flightShares(elapsed))
end

local function flightHeight(elapsed: number): number
	local _, height = flightShares(elapsed)
	return height * BombardierBeetleMoves.flight.height
end

local function moveTick(dt: number)
	local now = os.clock()
	local threats = {}
	for _, plant in Plants.all() do
		local position = plant.root.Position
		table.insert(threats, { x = position.X, z = position.Z, root = plant.root })
	end
	bendBatLoops(workspace:GetServerTimeNow())
	local parts, frames = {}, {}
	for _, creature in creatures do
		if creature.roost then
			-- Asleep: stays where it hangs.
			continue
		end
		if creature.perch then
			perchTick(creature, threats, now, parts, frames)
			continue
		end
		if creature.flightPath then
			flightTick(creature, threats, now, parts, frames)
			continue
		end
		local isFly = creature.id == "fly"
		local oldX, oldZ = creature.x, creature.z
		local swimsHere = swims(creature.id)
		local oldGround = groundFor(creature.area, oldX, oldZ, swimsHere)
		local leapSwim = CreaturesConfig.leapSwim[creature.id]
		local puffer = CreaturesConfig.puffer[creature.id]
		-- Swimmers whose flee can carry them out of the water.
		local swimmer = leapSwim or puffer
		if swimmer and now >= creature.dodgeUntil then
			-- A flee can carry an eel out of the water (Wylie, build 26G),
			-- or a blowfish's bounce (build 26I): on land it wriggles back
			-- to the nearest water or swamp.
			local onLand = not MapRules.creatureAllowed(
				creature.area,
				MapRules.areaAt(Map, oldX, oldZ, HillsShape)
			)
			if onLand ~= (creature.stranded == true) then
				creature.stranded = onLand
				creature.part:SetAttribute("Stranded", onLand)
				newTarget(creature)
			end
		end
		if not isFly and now >= creature.dodgeUntil and now >= creature.dodgeReadyAt then
			-- Dodge only at the last moment, then carry on.
			local nearest, nearestDistance = nil, CreaturesConfig.dodgeDistance
			for _, threat in threats do
				local distance = math.sqrt((threat.x - oldX) ^ 2 + (threat.z - oldZ) ^ 2)
				if distance < nearestDistance then
					nearest, nearestDistance = threat, distance
				end
			end
			if nearest then
				local side = if Util.random() < 0.5 then 1 else -1
				creature.dodgeX, creature.dodgeZ =
					Steering.dodgeDirection(oldX, oldZ, nearest.x, nearest.z, side)
				creature.dodgeSide = side
				creature.fleeFrom = nearest.root
				-- A creature that circles flies its circle after the hop.
				local circle = CreaturesConfig.fleeCircle[creature.id]
				local hide = CreaturesConfig.frightHide[creature.id]
				local rise = CreaturesConfig.fleeRise[creature.id]
				local coil = CreaturesConfig.frightCoil[creature.id]
				local hopper = CreaturesConfig.hopper[creature.id]
				local runAway = CreaturesConfig.runAway[creature.id]
				local backAway = CreaturesConfig.backAway[creature.id]
				local frightFly = CreaturesConfig.frightFly[creature.id]
				if hopper or leapSwim or puffer or runAway or backAway or frightFly then
					-- Leaps straight away from the plant (Wylie: the toad,
					-- the eel's arch, the blowfish's bounces, the
					-- centipede's run and the stick insect backing off).
					local ax, az = oldX - nearest.x, oldZ - nearest.z
					local length = math.sqrt(ax * ax + az * az)
					if length > 0.001 then
						creature.dodgeX, creature.dodgeZ = ax / length, az / length
					end
				end
				local seconds = if hopper
					then ToadMoves.fleeSeconds
					elseif leapSwim then EelMoves.fleeSeconds
					elseif puffer then BlowfishMoves.fleeSeconds
					elseif runAway then CentipedeMoves.fleeSeconds
					elseif backAway then StickInsectMoves.fleeSeconds
					elseif frightFly then BombardierBeetleMoves.fleeSeconds
					elseif circle then CreaturesConfig.frightHopSeconds + circle.seconds
					elseif hide then CreaturesConfig.frightHopSeconds + hide.seconds
					elseif rise then rise.seconds
					elseif coil then coil.seconds
					else CreaturesConfig.dodgeSeconds
				creature.dodgeStart = now
				creature.dodgeUntil = now + seconds
				creature.dodgeReadyAt = creature.dodgeUntil + CreaturesConfig.dodgeCooldown
				-- For the client: when the fright started (server time) and
				-- how long it lasts (the bee looks angry until it ends).
				creature.part:SetAttribute("FleeStart", workspace:GetServerTimeNow())
				creature.part:SetAttribute("FleeSeconds", seconds)
			end
		end
		local nx, nz
		if now < creature.dodgeUntil then
			local step = if CreaturesConfig.hopper[creature.id]
				then Steering.hopSpeed(
					now - creature.dodgeStart,
					ToadMoves.leapSeconds,
					ToadMoves.leaps,
					ToadMoves.leapForward,
					ToadMoves.airFrom,
					ToadMoves.airTo
				) * dt
				elseif CreaturesConfig.leapSwim[creature.id] then Steering.leapSwimSpeed(
					now - creature.dodgeStart,
					EelMoves.leapSeconds,
					EelMoves.leapSpeed,
					EelMoves.swimSpeed
				) * dt
				elseif CreaturesConfig.backAway[creature.id] then (Steering.alongTrack(
					StickInsectMoves.fleeTravel,
					(now - creature.dodgeStart) / StickInsectMoves.fleeSeconds
				) - Steering.alongTrack(
					StickInsectMoves.fleeTravel,
					(now - creature.dodgeStart - dt) / StickInsectMoves.fleeSeconds
				))
				elseif CreaturesConfig.frightFly[creature.id] then (flightAlong(
					now - creature.dodgeStart
				) - flightAlong(now - creature.dodgeStart - dt)) * BombardierBeetleMoves.flight.distance
				elseif puffer then Steering.puffSpeed(
					now - creature.dodgeStart,
					BlowfishMoves.fleeSeconds,
					BlowfishMoves.puffSeconds,
					BlowfishModel.puffSpeed,
					BlowfishModel.bounceSpeed
				) * dt
				else CreaturesConfig.dodgeSpeed * dt
			local dx, dz = creature.dodgeX, creature.dodgeZ
			local circle = CreaturesConfig.fleeCircle[creature.id]
			if circle then
				dx, dz = Steering.circleDirection(
					dx,
					dz,
					now - creature.dodgeStart - CreaturesConfig.frightHopSeconds,
					circle.seconds,
					creature.dodgeSide
				)
			end
			nx, nz = creature.x + dx * step, creature.z + dz * step
			if
				CreaturesConfig.frightHide[creature.id] or CreaturesConfig.frightCoil[creature.id]
			then
				-- Hiding in its shell or coiled up: stays where it is.
				nx, nz = creature.x, creature.z
			end
			nx, nz = MapRules.clampToTerritory(Map, creature.territory, nx, nz)
		else
			local speed = if isFly
				then CreaturesConfig.flies.speed
				elseif creature.stranded and puffer then BlowfishModel.wriggleSpeed
				elseif creature.stranded then EelModel.wriggleSpeed
				else CreaturesConfig.wanderSpeed
					* (CreaturesConfig.wanderSpeedShare[creature.id] or 1)
			local hopPhase = creature.hopPhase
			if hopPhase then
				-- Hops: forward only in the air, then a sit (the same clock
				-- as the client's drawing).
				local loop = (workspace:GetServerTimeNow() + hopPhase) % ToadMoves.loopSeconds
				speed = Steering.hopSpeed(
					loop,
					ToadMoves.hopSeconds,
					ToadMoves.hops,
					ToadMoves.hopForward,
					ToadMoves.airFrom,
					ToadMoves.airTo
				)
			end
			local walkPhase = creature.walkPhase
			if walkPhase then
				-- Clockwork walk: forward only while a leg steps.
				local moves: any = clockworkFor[creature.id].moves
				speed = Steering.stepSpeed(
					workspace:GetServerTimeNow() + walkPhase,
					dt,
					moves.loopSeconds,
					moves.steps,
					moves.stepForward,
					moves.linearSteps
				)
			end
			local swimPhase = creature.swimPhase
			if swimPhase and not creature.stranded then
				-- A new heading at each dive (Wylie, build 26I).
				local _, dive = Steering.diveCycle(
					workspace:GetServerTimeNow() + swimPhase,
					BlowfishModel.underSeconds,
					BlowfishModel.topSeconds,
					BlowfishModel.depthEaseSeconds
				)
				if dive ~= creature.dive then
					if creature.dive ~= nil then
						turnAtDive(creature)
					end
					creature.dive = dive
				end
			end
			local arrived
			nx, nz, arrived = Steering.moveTowards(
				creature.x,
				creature.z,
				creature.targetX,
				creature.targetZ,
				speed * dt
			)
			if arrived then
				if swimPhase and not creature.stranded then
					turnAtDive(creature)
				else
					newTarget(creature)
				end
			end
		end
		if
			not isFly
			-- A fleeing eel or blowfish may leave the water, and a stranded
			-- one crosses land on its way back.
			and not (swimmer and (now < creature.dodgeUntil or creature.stranded))
			and not MapRules.creatureAllowed(
				creature.area,
				MapRules.areaAt(Map, nx, nz, HillsShape)
			)
		then
			-- Blowfish stay in the river, toads in the marsh, bats in the
			-- tunnels, the rest on land.
			nx, nz = oldX, oldZ
			endDodge(creature, now)
			newTarget(creature)
		end
		local ground = groundFor(creature.area, nx, nz, swimsHere)
		if not isFly and ground - oldGround > CreaturesConfig.maxClimb then
			-- Too steep (a hill or wall): stay put and head somewhere else.
			nx, nz, ground = oldX, oldZ, oldGround
			endDodge(creature, now)
			newTarget(creature)
		end
		if not isFly and MapRules.crossesLogWall(Map, oldX, oldZ, nx, nz, creature.radius) then
			-- Hollow logs are entered and left only through their ends.
			nx, nz, ground = oldX, oldZ, oldGround
			endDodge(creature, now)
			newTarget(creature)
		end
		creature.x, creature.z = nx, nz
		local rise = CreaturesConfig.fleeRise[creature.id]
		local coil = CreaturesConfig.frightCoil[creature.id]
		local frightFly = CreaturesConfig.frightFly[creature.id]
		local height = if isFly
			then CreaturesConfig.flies.hoverHeight + Steering.bob(now, creature.phase, 1)
			else creature.radius + (if CreaturesConfig.grounded[creature.id]
				then 0
				else Steering.bob(now, creature.phase, creature.radius * 0.6)) + (if rise
				then Steering.rise(
					now - creature.dodgeStart,
					rise.seconds,
					rise.height,
					rise.upShare,
					rise.downShare
				)
				elseif frightFly then flightHeight(now - creature.dodgeStart)
				elseif
					coil
					or CreaturesConfig.hopper[creature.id]
					or CreaturesConfig.runAway[creature.id]
					or CreaturesConfig.backAway[creature.id]
					or swimmer
				then 0
				else Steering.hop(
					now - creature.dodgeStart,
					CreaturesConfig.frightHopSeconds,
					CreaturesConfig.frightHopHeight
				))
		if leapSwim then
			-- Swims at the surface (its back out of the water), lies on the
			-- ground on land, and eases between the two.
			local surface = MapBuilder.groundUnderBridgesY(nx, nz, true)
				- EelModel.waterline * EelModel.scale
			local onGrass = MapBuilder.groundMaterial(nx, nz)
				== (Enum.Material :: any)[EelModel.grassMaterial]
			local land = ground + (if onGrass then EelModel.grassLift else 0)
			local target = math.max(land, surface)
			local base = creature.baseY or target
			local most = EelModel.settleSpeed * dt
			creature.baseY = base + math.clamp(target - base, -most, most)
			ground = creature.baseY :: number
		elseif puffer then
			ground = blowfishMiddle(creature, nx, nz, ground, now, dt) - creature.radius
		end
		local position = Vector3.new(creature.x, ground + height, creature.z)
		local facing = Vector3.new(creature.x - oldX, 0, creature.z - oldZ)
		local from = creature.fleeFrom
		local faceThreat = (rise and rise.faceThreat)
			or (coil and coil.faceThreat)
			or frightFly
			or CreaturesConfig.backAway[creature.id]
		if faceThreat and now < creature.dodgeUntil and from and from.Parent then
			-- The wasp faces the plant that scared it, flying away backwards;
			-- the coiled snake faces it where it is.
			facing = Vector3.new(from.Position.X - creature.x, 0, from.Position.Z - creature.z)
			if (coil and coil.faceAway) or frightFly then
				-- The skunk turns its tail to the plant to spray it, and the
				-- bombardier beetle its rear to squirt it, then flies off
				-- that way.
				facing = -facing
			end
		end
		local frame = if facing.Magnitude > 0.01
			then CFrame.lookAt(position, position + facing)
			else creature.part.CFrame.Rotation + position
		table.insert(parts, creature.part)
		table.insert(frames, frame)
	end
	local cowConfig = CreaturesConfig.cows
	for _, cow in cows do
		local holder = cow.holder
		if holder and holder.Parent == nil then
			cow.holder = nil
			holder = nil
			cow.flying, cow.velocity = true, Vector3.zero
			cow.y = cow.part.Position.Y
		end
		-- Facing its heading, upright or (held and tossed, Wylie) upside down.
		local facing =
			CFrame.Angles(0, math.atan2(-math.cos(cow.heading), -math.sin(cow.heading)), 0)
		local upsideDown = CFrame.Angles(0, 0, math.pi)
		if holder then
			-- Held up in the plant's jaws, then tossed the way it faces.
			local held = holder.Position + Vector3.new(0, cowConfig.holdHeight * cow.holderScale, 0)
			cow.x, cow.y, cow.z = held.X, held.Y, held.Z
			if now >= cow.heldUntil then
				local look = holder.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
				cow.holder = nil
				cow.flying = true
				cow.velocity = flat * cowConfig.tossSpeed + Vector3.yAxis * cowConfig.tossUpSpeed
				Effects.sound("toss", held)
			end
			table.insert(parts, cow.part)
			table.insert(frames, CFrame.new(held) * facing * upsideDown)
			continue
		end
		if cow.flying then
			cow.velocity -= Vector3.yAxis * cowConfig.tossGravity * dt
			cow.x += cow.velocity.X * dt
			cow.z += cow.velocity.Z * dt
			cow.y += cow.velocity.Y * dt
			local ground = MapBuilder.groundY(cow.x, cow.z) + cowConfig.standHeight
			if cow.y <= ground and cow.velocity.Y < 0 then
				cow.flying = false
				cow.y = ground
				cow.satAt = now
				setCowLook(cow, "sit")
			else
				table.insert(parts, cow.part)
				-- Tumbling over and over as it flies, starting upside down,
				-- and turning to the sit it lands in just before the ground.
				local tumble = CFrame.new(cow.x, cow.y, cow.z)
					* facing
					* upsideDown
					* CFrame.Angles(0, 0, now * 8)
				local left = if cow.velocity.Y < 0
					then (cow.y - ground) / -cow.velocity.Y
					else math.huge
				if left < cowConfig.sitBlend then
					local sit = sitFrame(
						cow,
						facing,
						math.rad(cowConfig.sitDegrees),
						cow.y - cowConfig.standHeight
					)
					tumble = tumble:Lerp(sit, 1 - left / cowConfig.sitBlend)
				end
				table.insert(frames, tumble)
				continue
			end
		end
		if cow.satAt then
			local pitch = CowRules.sitPitch(now - cow.satAt, cowConfig)
			if pitch then
				table.insert(parts, cow.part)
				table.insert(frames, sitFrame(cow, facing, pitch, MapBuilder.groundY(cow.x, cow.z)))
				continue
			end
			cow.satAt = nil
			-- Landed in a pen: lives there now. Landed outside: walks home.
			local field = MapRules.cowPenAt(Map, cow.x, cow.z)
			if field or cow.home == nil then
				settleCow(cow, field or Map.Grassland.cowFields[1])
			else
				sendCowHome(cow)
			end
		end
		if cow.field then
			CowRules.step(cow, dt, cow.field, cowConfig, Util.random)
			setCowLook(cow, if cow.mode == "pause" then "pause" else "walk")
		else
			walkCowHome(cow, dt)
		end
		if now >= cow.nextPoo then
			cow.nextPoo = now + CreaturesConfig.cows.pooEverySeconds * (0.5 + Util.random())
			-- Behind its back end (Wylie, build 26T).
			local back = cowConfig.halfLength + cowConfig.pooBehind
			Pickups.dropPoo(
				Vector3.new(
					cow.x - math.cos(cow.heading) * back,
					0,
					cow.z - math.sin(cow.heading) * back
				)
			)
		end
		local position =
			Vector3.new(cow.x, MapBuilder.groundY(cow.x, cow.z) + cowConfig.standHeight, cow.z)
		table.insert(parts, cow.part)
		table.insert(frames, CFrame.new(position) * facing)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local cowWarned = false

-- Dresses a cow's root part (the block that is bitten and tossed) with a
-- copy of the Cow model from ServerStorage (build 26Q), its hooves at the
-- bottom of the block. Each part keeps its place from the root
-- (`RestOffset`) and its size (`RestSize`); the client draws the walk,
-- the pause and the held legs. Returns the model's top above the root's
-- middle, or nil (with one warning) without the model.
local function dressCow(root: BasePart): number?
	local source = ServerStorage:FindFirstChild(CowModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not cowWarned then
			cowWarned = true
			warn(
				`[Creatures] ServerStorage has no model named {CowModel.model}; cows stay plain blocks. Import models/creatures/{CowModel.model}.glb.`
			)
		end
		return nil
	end
	local model = source:Clone()
	model.Name = "CowModel"
	local scale = CowModel.scale
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(CowModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	local info = {
		importTurn = CowModel.importTurn,
		frontPart = CowModel.frontPart,
		rightPart = CowModel.rightPart,
		bodyCentre = CowMoves.bodyCentre,
	}
	local origin, signX, signZ = importFrame(model, centre, info)
	local half = root.Size.Y / 2
	local c = CowMoves.bodyCentre
	local lift = CFrame.new(0, c[2] * scale - half, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = CowMoves.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = lift * origin:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = root.CFrame * rest
		end
	end
	root:SetAttribute(
		"CowOrigin",
		lift.Position - Vector3.new(signX * c[1], c[2], signZ * c[3]) * scale
	)
	root:SetAttribute("CowSigns", Vector3.new(signX, 1, signZ))
	root:SetAttribute("CowScale", scale)
	-- Its own walk phase, so the cows don't all step together.
	root:SetAttribute("CowPhase", Util.random() * CowMoves.loopSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, CowModel.tag)
	return CowMoves.modelTop * scale - half
end

local function spawnCows()
	local fields = Map.Grassland.cowFields
	for index = 1, CreaturesConfig.cows.count do
		local field = fields[(index - 1) % #fields + 1]
		local part = Util.part({
			Name = "Cow",
			Size = Vector3.new(
				CreaturesConfig.cows.blockSize[1],
				CreaturesConfig.cows.blockSize[2],
				CreaturesConfig.cows.blockSize[3]
			),
			Position = Vector3.new(field.x, CreaturesConfig.cows.standHeight, field.z),
			Color = Color3.fromRGB(240, 240, 240),
			CanCollide = false,
			Parent = folder,
		})
		local top = dressCow(part)
		Util.label(part, "Cow", if top then top + CowModel.labelGap else 3)
		local cow: Cow = {
			part = part,
			index = index,
			field = field,
			home = field,
			heading = Util.random() * math.pi * 2,
			mode = "walk",
			timer = 0,
			late = 0,
			turnTo = 0,
			path = nil,
			pathIndex = 1,
			inGate = false,
			look = "",
			x = field.x,
			z = field.z,
			nextPoo = os.clock() + CreaturesConfig.cows.pooEverySeconds * Util.random(),
			holder = nil,
			holderScale = 1,
			heldUntil = 0,
			flying = false,
			y = 0,
			velocity = Vector3.zero,
		}
		settleCow(cow, field)
		table.insert(cows, cow)
	end
end

function Creatures.start()
	folder = Util.folder("Creatures")
	for id, info in PowerUpsConfig.creatures do
		idsByTerritory[info.territory] = idsByTerritory[info.territory] or {}
		table.insert(idsByTerritory[info.territory], id)
	end
	local chameleons = CreaturesConfig.chameleon
	if chameleons.everyPerch then
		-- Test build (Wylie, build 26N): chameleons only on their perches.
		for _, ids in idsByTerritory do
			local index = table.find(ids, "chameleon")
			if index then
				table.remove(ids, index)
			end
		end
	end
	-- Bats fly their own loops instead (build 27A), not from the quarters'
	-- spawning.
	for _, ids in idsByTerritory do
		local index = table.find(ids, "bat")
		if index then
			table.remove(ids, index)
		end
	end
	for _, ids in idsByTerritory do
		table.sort(ids)
	end
	spawnCows()
	local layout = MapRules.forestLayout(Map)
	local batSize = CreaturesConfig.bodySize[PowerUpsConfig.creatures.bat.size]
	for _, roost in MapRules.forestRoosts(Map, layout, batSize) do
		spawnRoosting(roost)
	end
	batRayParams.FilterDescendantsInstances = { folder }
	batLogParams.FilterDescendantsInstances = { MapBuilder.hollowLogs() :: Instance }
	for _, plant in Plants.all() do
		if plant.root.Parent then
			batRayParams:AddToFilter(plant.root.Parent)
		end
	end
	for index, info in BatPaths.paths do
		batBase[index] = batLoop(BatFlight.sample(info.points, BatPaths.step))
		batLoops[index] = batBase[index]
		spawnFlying(index)
	end
	-- Sleeping bats under the Hills cave's roof (build 27D): the block's
	-- top against the roof over each spot.
	local hills = Map.Hills
	for _, spot in hills.caveBats do
		local x, z = spot[1], spot[2]
		local roof =
			batRay(Vector3.new(x, Map.groundY + 2, z), Vector3.new(0, hills.caveRockTop, 0))
		if roof == nil then
			warn(`[Creatures] no cave roof found over ({x}, {z}); no sleeping bat there`)
			continue
		end
		local face = hills.caveBatsFace
		local out = Vector3.new(face[1] - x, 0, face[2] - z).Unit
		spawnRoosting({
			x = x,
			y = roof.Y - batSize / 2,
			z = z,
			out = { out.X, out.Z },
			respawnSeconds = hills.caveBatRespawnSeconds,
		})
	end
	if chameleons.everyPerch then
		local perches = MapBuilder.chameleonPerches()
		local byKind = {}
		for _, perch in perches do
			byKind[perch.kind] = (byKind[perch.kind] or 0) + 1
		end
		local kinds = {}
		for kind, count in byKind do
			table.insert(kinds, `{kind} {count}`)
		end
		print(
			`[Creatures] chameleon perches found: {table.concat(kinds, ", ")}; one chameleon on each of {#perches}`
		)
		for index, perch in perches do
			spawnPerched(perch, `Chameleon {index}/{#perches}`)
			print(
				`[Creatures] Chameleon {index}/{#perches} ({perch.kind}) at x {math.round(
					perch.position.X
				)}, z {math.round(perch.position.Z)}, height {math.round(perch.position.Y)}`
			)
		end
	end
	-- Fill the map at the start, then top up over time.
	for _ = 1, CreaturesConfig.capPerTerritory do
		spawnTick()
	end
	task.spawn(function()
		while true do
			task.wait(CreaturesConfig.spawnEverySeconds)
			spawnTick()
		end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= TICK then
			moveTick(elapsed)
			elapsed = 0
		end
	end)
end

return Creatures
