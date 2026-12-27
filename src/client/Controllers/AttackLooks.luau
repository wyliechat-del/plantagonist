--[[
	Draws the Venom, Slash and Strangle families, every defence's shield, the
	Blowfish's ball and the Centipede's lightning (Rules/VenomLook, SlashLook,
	StrangleLook and DashLook, the same code that films the
	previews), on every player's own screen.

	- The server flies an unseen shot with its family's `tag` (PowerUpLooks),
	  and the plant that fired it in its `Owner` value. The stream leaves that
	  plant's mouth, the blades its right arm or the vines its left, as this
	  screen shows it. Venom and blades end in a splash where the shot ended.
	  The blades of a shot whose attribute `Returns` is set then fly back to the
	  arm. `Boosted` vines are orange.
	- What sits on a plant (clouds, splash, sting, vines, shield, ball, dash) comes
	  from the attributes of its model: `CloudAt`, `CloudFor` and so on (server
	  PlantModel.startLook).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local PowerUps = require(ReplicatedStorage.Shared.Config.PowerUps)
local Aim = require(ReplicatedStorage.Shared.Rules.Aim)
local DashLook = require(ReplicatedStorage.Shared.Rules.DashLook)
local SlashLook = require(ReplicatedStorage.Shared.Rules.SlashLook)
local StrangleLook = require(ReplicatedStorage.Shared.Rules.StrangleLook)
local VenomLook = require(ReplicatedStorage.Shared.Rules.VenomLook)

local Seedlings = require(script.Parent.Seedlings)

local AttackLooks = {}

local LOOK = PowerUpLooks.venom
local SLASH = PowerUpLooks.slash
local STRANGLE = PowerUpLooks.strangle
local SHIELD = PowerUpLooks.shield
local DASH = PowerUpLooks.dash
local player = Players.LocalPlayer

type Kind = "venom" | "blades" | "vines"
-- A stream of venom, the blades of a slash or the vines of a strangle.
type Stream = {
	owner: Model,
	kind: Kind,
	returns: boolean,
	boosted: boolean,
	scale: number,
	start: number,
	-- Where it leaves from, and how far ahead of the shot that was.
	from: Vector3,
	lead: number,
	along: Vector3,
	-- Where the shot was last seen; once it ended, how far the stream had flown
	-- and how far it goes.
	last: Vector3,
	endedAt: number?,
	flown: number,
	reach: number,
}

local streams: { [Instance]: Stream } = {}

-- Parts to draw with, kept from frame to frame: a list for each kind, and how
-- many of it are in use this frame and were in the last.
type Pool = { parts: { BasePart }, used: number, shown: number }
local pools: { [string]: Pool } = {}

local function newPart(kind: string): BasePart
	local part = Instance.new("Part")
	part.Name = "AttackLook"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if kind == "shield" then
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.ForceField
	else
		part.Material = if kind == "bolt" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		-- Meshes, as a ball part can't be flat.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = if kind == "rod" or kind == "bolt"
			then Enum.MeshType.Cylinder
			else Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = workspace.CurrentCamera
	return part
end

-- `piece` is a Piece of VenomLook, SlashLook or StrangleLook.
local function draw(piece: any)
	local kind = piece.kind
	local pool = pools[kind]
	if pool == nil then
		pool = { parts = {}, used = 0, shown = 0 }
		pools[kind] = pool
	end
	pool.used += 1
	local part = pool.parts[pool.used]
	if part == nil or part.Parent == nil then
		part = newPart(kind)
		pool.parts[pool.used] = part
	end
	local size = piece.size
	local at = piece.p :: any
	local along = piece.along :: any
	local frame = CFrame.new(at)
	if along then
		local up = if math.abs(along.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
		frame = CFrame.lookAt(at, at + along, piece.up or up)
	end
	if kind == "rod" or kind == "bolt" then
		-- A cylinder lies along its x.
		part.Size = Vector3.new(size.z, size.y, size.x)
		part.CFrame = frame * CFrame.Angles(0, math.rad(90), 0)
	else
		part.Size = if kind == "shield" then Vector3.one * size.y else size :: any
		part.CFrame = frame
	end
	part.Color = Color3.fromRGB(piece.colour[1], piece.colour[2], piece.colour[3])
	part.Transparency = piece.see
end

local function drawAll(pieces: { any })
	for _, piece in pieces do
		draw(piece)
	end
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The middle of a plant's main head, as this screen shows it.
local function headOf(model: Model): BasePart?
	local head = model:FindFirstChild("PlantHead", true)
	return if head and head:IsA("BasePart") then head else nil
end

local function mouthOf(model: Model): Vector3?
	local head = headOf(model)
	local jaw = head and head:FindFirstChild("Jaw")
	if jaw and jaw:IsA("Attachment") then
		return jaw.WorldPosition
	end
	local root = rootOf(model)
	return if head
		then head.Position
		elseif root then root.Position + Vector3.new(0, 2 * model:GetScale(), 0)
		else nil
end

local function levelOf(model: Model): number
	local level = model:GetAttribute("PlantLevel")
	return if type(level) == "number" then level else 1
end

-- Seconds into a look of a plant, and how long it lasts; nil if it isn't on.
local function timesOf(model: Model, name: string, now: number): (number?, number)
	local start, lasts = model:GetAttribute(`{name}At`), model:GetAttribute(`{name}For`)
	if type(start) ~= "number" or type(lasts) ~= "number" then
		return nil, 0
	end
	local t = now - start
	return if t >= 0 and t < lasts then t else nil, lasts
end

-- The shield ball round a plant: its middle, and how far across it is.
local function shieldOf(root: BasePart, level: number): (vector, number)
	local tall = PlantsConfig.heightAtScale1 * PlantsConfig.scaleByLevel[level]
	return VenomLook.round(Seedlings.body(root, level), SHIELD.margin, tall * SHIELD.least)
end

local function plantModels(): { Model }
	local list = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	local folder = workspace:FindFirstChild("NPCs")
	for _, model in if folder then folder:GetChildren() else {} do
		if model:IsA("Model") then
			table.insert(list, model)
		end
	end
	return list
end

-- Where each dashing plant went, for its trail.
local trails: { [Model]: { DashLook.Spot } } = setmetatable({}, { __mode = "k" }) :: any

-- The lightning of a dash: at the feet while it lasts, and the trail behind.
local function drawDash(model: Model, scale: number, now: number)
	local dash, dashFor = timesOf(model, "Dash", now)
	local spots = trails[model]
	if dash == nil and spots == nil then
		return
	end
	local feet, ground = Seedlings.feet(model)
	if ground == nil then
		return
	end
	if spots == nil then
		spots = {}
		trails[model] = spots
	end
	DashLook.follow(DASH, scale, spots, ground :: any, now, dash ~= nil)
	drawAll(DashLook.trail(DASH, scale, spots, now))
	if dash then
		drawAll(DashLook.sparks(DASH, scale, feet :: any, ground.Y, dash, dashFor))
	elseif #spots == 0 then
		trails[model] = nil
	end
end

-- What sits on one plant.
local function drawPlant(model: Model, now: number)
	local root = rootOf(model)
	if root == nil then
		return
	end
	-- It would give an unseen plant away.
	local unseen = model:GetAttribute("Invisible") == true or model:GetAttribute("InGrass") == true
	if unseen and model ~= player.Character then
		return
	end
	local level = levelOf(model)
	local scale = model:GetScale()
	local cloud, cloudFor = timesOf(model, "Cloud", now)
	local sting, stingFor = timesOf(model, "Sting", now)
	local red, redFor = timesOf(model, "RedCloud", now)
	local head = if cloud or sting or red then headOf(model) else nil
	if head and cloud then
		drawAll(VenomLook.cloud(LOOK, scale, head.Position :: any, cloud, cloudFor))
	end
	if head and red then
		drawAll(VenomLook.cloud(SLASH, scale, head.Position :: any, red, redFor))
	end
	if head and sting then
		-- Out of the back of the head, clear of the face.
		local back = -root.CFrame.LookVector
		back = Vector3.new(back.X, 0, back.Z)
		back = if back.Magnitude > 0.01 then back.Unit else Vector3.zAxis
		local at = head.Position + (back + Vector3.yAxis) * (LOOK.sting.fromHead * scale)
		drawAll(VenomLook.sting(LOOK, scale, at :: any, back :: any, sting, stingFor))
	end
	local splash, splashFor = timesOf(model, "Splash", now)
	local place = model:GetAttribute("SplashValue")
	if splash and typeof(place) == "Vector3" then
		local hit = root.CFrame:PointToWorldSpace(place)
		local ball =
			Aim.nearestBall(Seedlings.body(root, level), { x = hit.X, y = hit.Y, z = hit.Z })
		local middle = Vector3.new(ball.x, ball.y, ball.z)
		local out = hit - middle
		out = if out.Magnitude > 0.01 then out.Unit else root.CFrame.LookVector
		drawAll(
			VenomLook.stuck(LOOK, scale, middle :: any, ball.radius, out :: any, splash, splashFor)
		)
	end
	local vines, vinesFor = timesOf(model, "Vines", now)
	if vines then
		local main, unit, look = Seedlings.head(model)
		if main then
			local frame =
				{ p = main.Position, x = main.XVector, y = main.YVector, z = main.ZVector }
			local boosted = model:GetAttribute("VinesValue") == true
			local shape = STRANGLE.heads[look]
			drawAll(StrangleLook.wrap(STRANGLE, frame, shape, unit, vines, vinesFor, boosted))
		end
	end
	local shield, shieldFor = timesOf(model, "Shield", now)
	local family = PowerUps.families[model:GetAttribute("ShieldValue") :: any]
	if shield and family then
		local middle, size = shieldOf(root, level)
		drawAll(VenomLook.shield(SHIELD, family.colour, middle, size, shield, shieldFor))
	end
	local ball, ballFor = timesOf(model, "Ball", now)
	if ball then
		local colour = PowerUps.families.SpecialMove.colour
		local middle, size = shieldOf(root, level)
		drawAll(VenomLook.shield(SHIELD, colour, middle, size, ball, ballFor))
	end
	drawDash(model, scale, now)
end

local function startStream(shot: Instance, kind: Kind)
	if streams[shot] or not shot:IsA("BasePart") then
		return
	end
	local value = shot:FindFirstChild("Owner")
	local owner = if value and value:IsA("ObjectValue") then value.Value else nil
	if owner == nil or not owner:IsA("Model") then
		return
	end
	local arm = if kind == "venom"
		then nil
		else Seedlings.hand(owner, if kind == "vines" then "L" else "R")
	local from = arm or mouthOf(owner)
	if from == nil then
		return
	end
	local along = shot.CFrame.LookVector
	streams[shot] = {
		owner = owner,
		kind = kind,
		returns = shot:GetAttribute("Returns") == true,
		boosted = shot:GetAttribute("Boosted") == true,
		scale = owner:GetScale(),
		start = os.clock(),
		from = from,
		lead = math.max(0, (from - shot.Position):Dot(along)),
		along = along,
		last = shot.Position,
		endedAt = nil,
		flown = 0,
		reach = 0,
	}
end

-- How far along a stream a shield or a Blowfish's ball is, if one is in its way.
local function shieldInWay(stream: Stream, models: { Model }, now: number): number?
	for _, model in models do
		local root = rootOf(model)
		local round = timesOf(model, "Shield", now) or timesOf(model, "Ball", now)
		if model == stream.owner or root == nil or round == nil then
			continue
		end
		local middle, size = shieldOf(root, levelOf(model))
		local reach = VenomLook.meets(stream.from :: any, stream.along :: any, middle, size / 2)
		if reach and reach < stream.reach then
			return reach
		end
	end
	return nil
end

-- Moves a stream on after its shot, and returns how far it has flown.
local function follow(shot: Instance, stream: Stream): number
	local speed = CombatConfig.projectileStudsPerSecond
	if stream.endedAt then
		return stream.flown + (os.clock() - stream.endedAt) * speed
	end
	local t = os.clock() - stream.start
	local gone = shot.Parent == nil
	if not gone then
		stream.last = (shot :: BasePart).Position
		if stream.kind == "venom" and t < LOOK.spit.openSeconds then
			stream.from = mouthOf(stream.owner) or stream.from
		end
	end
	-- A big plant's mouth is far ahead of its middle, where the shot starts: it
	-- only shows the way once it is past the mouth.
	local way = stream.last - stream.from
	if way:Dot(stream.along) > LOOK.stream.blob then
		stream.along = way.Unit
	end
	-- Shots fired in flight go faster: no further back than the shot is.
	local flown = math.max(0, t * speed - stream.lead, way:Dot(stream.along))
	if gone then
		stream.endedAt = os.clock()
		stream.flown = flown
		stream.reach = math.max(0, way:Dot(stream.along))
	end
	return flown
end

local function drawStream(shot: Instance, stream: Stream, models: { Model }, now: number)
	local flown = follow(shot, stream)
	local from, along = stream.from :: any, stream.along :: any
	local pieces = VenomLook.stream(LOOK, stream.scale, from, along, flown)
	if stream.endedAt == nil then
		drawAll(pieces)
		return
	end
	-- The tail runs on into the splash.
	local reach = shieldInWay(stream, models, now) or stream.reach
	for _, piece in pieces do
		if vector.dot(piece.p - from, along) < reach then
			draw(piece)
		end
	end
	local late = os.clock() - stream.endedAt
	drawAll(VenomLook.splash(LOOK, stream.scale, from + along * reach, along, late))
	local tail = LOOK.stream.tailLength * math.max(stream.scale, LOOK.leastScale)
	if late > LOOK.splash.seconds and flown > reach + tail then
		streams[shot] = nil
	end
end

local function drawBlades(shot: Instance, stream: Stream, models: { Model }, now: number)
	local flown = follow(shot, stream)
	local from, along = stream.from :: any, stream.along :: any
	local scale = stream.scale
	if stream.endedAt == nil then
		drawAll(SlashLook.blades(SLASH, scale, from, along, flown))
		return
	end
	local reach = shieldInWay(stream, models, now) or stream.reach
	drawAll(SlashLook.blades(SLASH, scale, from, along, flown, reach))
	local late = os.clock() - stream.endedAt
	local hit = from + along * reach
	drawAll(VenomLook.splash(SLASH, scale, hit, along, late))
	-- The last blade is this far behind the first.
	local tail = SlashLook.tail(SLASH, scale)
	local home = if stream.returns then Seedlings.hand(stream.owner, "R") else nil
	local isBack = true
	if home then
		local way = (home :: any) - hit
		local far = vector.magnitude(way)
		local back = late * CombatConfig.projectileStudsPerSecond * SLASH.backSpeed
		isBack = back > far + tail
		if not isBack and far > 0.01 then
			drawAll(SlashLook.blades(SLASH, scale, hit, way / far, back, far, true))
		end
	end
	if late > SLASH.splash.seconds and flown > reach + tail and isBack then
		streams[shot] = nil
	end
end

local function drawVines(shot: Instance, stream: Stream, models: { Model }, now: number)
	local flown = follow(shot, stream)
	local reach = if stream.endedAt then shieldInWay(stream, models, now) or stream.reach else nil
	local from, along = stream.from :: any, stream.along :: any
	drawAll(StrangleLook.flight(STRANGLE, stream.scale, from, along, flown, stream.boosted, reach))
	-- The last of them has gone in round the victim, or into what they hit.
	if reach and flown > reach + StrangleLook.length(STRANGLE, stream.scale) then
		streams[shot] = nil
	end
end

local DRAW: { [Kind]: (Instance, Stream, { Model }, number) -> () } = {
	venom = drawStream,
	blades = drawBlades,
	vines = drawVines,
}
local TAGS: { [Kind]: string } = { venom = LOOK.tag, blades = SLASH.tag, vines = STRANGLE.tag }

local function step()
	for kind, tag in TAGS do
		for _, shot in CollectionService:GetTagged(tag) do
			startStream(shot, kind)
		end
	end
	for _, pool in pools do
		pool.used = 0
	end
	local now = workspace:GetServerTimeNow()
	local models = plantModels()
	for shot, stream in streams do
		DRAW[stream.kind](shot, stream, models, now)
	end
	for _, model in models do
		drawPlant(model, now)
	end
	for _, pool in pools do
		for index = pool.used + 1, pool.shown do
			pool.parts[index].Transparency = 1
		end
		pool.shown = pool.used
	end
end

function AttackLooks.start()
	RunService.RenderStepped:Connect(step)
end

return AttackLooks
