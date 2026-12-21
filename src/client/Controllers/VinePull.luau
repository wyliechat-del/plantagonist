--[[
	The tall tree's vine pull (build 26Y, Map.Forest.tallTree). When this
	player's plant lands on the fourth deck, a vine reaches down from the
	tuft, wraps the plant and pulls it up through the tree onto the round
	platform, with the camera watching from the side. Green leaves burst out
	as the plant passes through the leaf puffs. Other players see the vine
	and the leaves too (the server passes the pull on as a "vinePull"
	effect); the pulled player's own client moves the plant.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local VinePull = {}

local player = Players.LocalPlayer
local info = Map.Forest.tallTree

local function vec(point: { number }): Vector3
	return Vector3.new(point[1], point[2], point[3])
end

local function colour(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function looseFolder(): Folder
	local folder = workspace:FindFirstChild("VinePullEffects")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "VinePullEffects"
		folder.Parent = workspace
	end
	return folder :: Folder
end

local function piece(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- Lays a cylinder part from a to b.
local function stretch(part: Part, a: Vector3, b: Vector3, thickness: number)
	local length = math.max((b - a).Magnitude, 0.05)
	part.Size = Vector3.new(length, thickness, thickness)
	if length > 0.05 then
		part.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	else
		part.CFrame = CFrame.new(a)
	end
end

-- A few plain green leaves flying out from `at`, falling and fading.
local function leafBurst(at: Vector3)
	local folder = looseFolder()
	local leaves = {}
	for _ = 1, info.burstLeaves do
		local leaf = piece("BurstLeaf")
		local length = info.burstLeafLength
			* (1 - info.burstLeafSpread + math.random() * 2 * info.burstLeafSpread)
		leaf.Size = Vector3.new(0.1, length, length * Map.Forest.leafWidthShare)
		leaf.Color = colour(info.burstLeafColours[math.random(1, #info.burstLeafColours)])
		leaf.Material = Enum.Material.SmoothPlastic
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Cylinder
		mesh.Parent = leaf
		local angle = math.random() * math.pi * 2
		local speed = info.burstMinSpeed + math.random() * (info.burstMaxSpeed - info.burstMinSpeed)
		local spinAxis = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		table.insert(leaves, {
			part = leaf,
			position = at,
			velocity = Vector3.new(
				math.cos(angle) * speed,
				info.burstUpSpeed,
				math.sin(angle) * speed
			),
			turn = CFrame.fromAxisAngle(
				if spinAxis.Magnitude > 0.01 then spinAxis.Unit else Vector3.xAxis,
				math.random() * math.pi * 2
			),
			spin = (math.random() * 2 - 1) * 8,
		})
		leaf.CFrame = CFrame.new(at)
		leaf.Parent = folder
	end
	local age = 0
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		age += dt
		local share = age / info.burstSeconds
		for _, leaf in leaves do
			leaf.velocity -= Vector3.new(0, info.burstGravity * dt, 0)
			-- Air slows the sideways fly-out, so they flutter down.
			leaf.velocity = Vector3.new(
				leaf.velocity.X * (1 - info.burstDrag * dt),
				math.max(leaf.velocity.Y, -info.burstFallSpeed),
				leaf.velocity.Z * (1 - info.burstDrag * dt)
			)
			leaf.position += leaf.velocity * dt
			leaf.turn *= CFrame.Angles(leaf.spin * dt, 0, leaf.spin * 0.5 * dt)
			leaf.part.CFrame = CFrame.new(leaf.position) * leaf.turn
			leaf.part.Transparency =
				math.clamp((share - (1 - info.burstFadeShare)) / info.burstFadeShare, 0, 1)
		end
		if share >= 1 then
			connection:Disconnect()
			for _, leaf in leaves do
				leaf.part:Destroy()
			end
		end
	end)
end

-- The vine and its wrap, following `model` for one pull. `anchor` is where
-- it holds on under the tuft; `puffs` are the tree's leaf puffs. Returns a
-- function to call each frame with the time since the pull began (false
-- when it's over).
local function vineFor(model: Model, anchor: Vector3, puffs: { any }): (number) -> boolean
	local folder = looseFolder()
	local vine = piece("Vine")
	vine.Shape = Enum.PartType.Cylinder
	vine.Color = colour(info.vineColour)
	vine.Material = Enum.Material.Grass
	vine.Parent = folder
	local wrap = {}
	for i = 1, info.wrapSegments do
		local segment = piece("VineWrap")
		segment.Shape = Enum.PartType.Cylinder
		segment.Color = vine.Color
		segment.Material = vine.Material
		segment.Transparency = 1
		segment.Parent = folder
		wrap[i] = segment
	end
	local inside = {}
	local reachEnd = info.reachSeconds
	local pullEnd = reachEnd + info.pullSeconds
	local total = pullEnd + info.letGoSeconds
	return function(t: number): boolean
		if t >= total or model.Parent == nil then
			vine:Destroy()
			for _, segment in wrap do
				segment:Destroy()
			end
			return false
		end
		local frame, size = model:GetBoundingBox()
		local middle = frame.Position
		local top = middle + Vector3.new(0, size.Y / 2, 0)
		local tip
		if t < reachEnd then
			tip = anchor:Lerp(top, t / reachEnd)
		elseif t < pullEnd then
			tip = top
		else
			tip = top:Lerp(anchor, (t - pullEnd) / info.letGoSeconds)
		end
		stretch(vine, anchor, tip, info.vineThickness)
		-- The wrap round the plant's middle while it holds on.
		local holding = t >= reachEnd and t < pullEnd
		local radius = math.max(size.X, size.Z) * info.wrapShare + info.vineThickness
		local count = #wrap
		for i, segment in wrap do
			segment.Transparency = if holding then 0 else 1
			if holding then
				local a = (i - 1) / count * math.pi * 2
				local b = i / count * math.pi * 2
				local from = middle + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
				local to = middle + Vector3.new(math.cos(b) * radius, 0, math.sin(b) * radius)
				stretch(segment, from, to + (to - from) * 0.1, info.vineThickness)
			end
		end
		-- Leaves burst out on going into each leaf puff.
		for index, puff in puffs do
			local into = (middle - Vector3.new(puff.x, puff.y, puff.z)).Magnitude < puff.size / 2
			if into and not inside[index] and holding then
				leafBurst(middle)
			end
			inside[index] = into
		end
		return true
	end
end

local pulling = false

-- This player's own pull: moves the plant along the path, watches it from
-- the side, then hands the camera back.
local function pullMe(
	tree: any,
	character: Model,
	part: BasePart,
	humanoid: Humanoid,
	deckTop: number
)
	pulling = true
	local start = part.Position
	local rootLift = start.Y - deckTop
	local landingPoint, anchorPoint = MapRules.vinePullEnds(Map, tree, start.X, start.Z, rootLift)
	local landing, anchor = vec(landingPoint), vec(anchorPoint)
	local startPoint = { start.X, start.Y, start.Z }
	local step = vineFor(character, anchor, tree.puffs)
	Remotes.event("VinePull"):FireServer()

	-- Pass through everything while pulled.
	local groups = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") then
			groups[item] = item.CollisionGroup
			item.CollisionGroup = info.pullGroup
		end
	end
	local attachment = part:FindFirstChild("VineAttachment") or Instance.new("Attachment")
	attachment.Name = "VineAttachment"
	attachment.Parent = part
	local mover = Instance.new("LinearVelocity")
	mover.Name = "VinePull"
	mover.Attachment0 = attachment :: Attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.MaxForce = math.huge
	mover.VectorVelocity = Vector3.zero
	mover.Parent = part
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	-- The camera: out to the side of the tree, following the plant up.
	local camera = workspace.CurrentCamera
	local from = camera and camera.CFrame
	local outward = Vector3.new(start.X - tree.trunk[1], 0, start.Z - tree.trunk[2])
	outward = if outward.Magnitude > 0.01 then outward.Unit else Vector3.xAxis
	local side = CFrame.Angles(0, math.rad(info.cameraTurnDegrees), 0):VectorToWorldSpace(outward)
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	local began = os.clock()
	local reachEnd = info.reachSeconds
	local pullEnd = reachEnd + info.pullSeconds
	local finished = false
	local connection
	local function finish()
		if finished then
			return
		end
		finished = true
		mover:Destroy()
		for item, group in groups do
			if item.Parent then
				item.CollisionGroup = group
			end
		end
		if part.Parent then
			part.AssemblyLinearVelocity = Vector3.zero
		end
		if camera and camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - began
		local going = step(t)
		if part.Parent == nil or humanoid.Health <= 0 then
			finish()
		end
		if not finished then
			local target
			if t < reachEnd then
				target = start
			else
				local share = (t - reachEnd) / info.pullSeconds
				local x, y, z = MapRules.vinePullAt(startPoint, landingPoint, info.overshoot, share)
				target = Vector3.new(x, y, z)
				local ahead = math.min(share + dt / info.pullSeconds, 1)
				local nx, ny, nz =
					MapRules.vinePullAt(startPoint, landingPoint, info.overshoot, ahead)
				local follow = (Vector3.new(nx, ny, nz) - target) / math.max(dt, 1 / 240)
				mover.VectorVelocity = follow + (target - part.Position) * info.followGain
			end
			if t < reachEnd then
				mover.VectorVelocity = (target - part.Position) * info.followGain
			end
			if camera then
				local at = part.Position
					+ side * info.cameraDistance
					+ Vector3.new(0, info.cameraLift, 0)
				local wanted = CFrame.lookAt(at, part.Position)
				local ease = math.clamp(t / info.cameraEaseSeconds, 0, 1)
				camera.CFrame = if from
					then from:Lerp(wanted, ease * ease * (3 - 2 * ease))
					else wanted
			end
			if t >= pullEnd then
				if part.Parent then
					character:PivotTo(character:GetPivot() + (landing - part.Position))
				end
				finish()
			end
		end
		if finished and not going then
			connection:Disconnect()
			pulling = false
		end
	end)
end

-- Another player's pull, passed on by the server: the vine and leaves only.
local function showOther(model: Model, start: Vector3, tree: any)
	local _, anchorPoint = MapRules.vinePullEnds(Map, tree, start.X, start.Z, 0)
	local step = vineFor(model, vec(anchorPoint), tree.puffs)
	local began = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		if not step(os.clock() - began) then
			connection:Disconnect()
		end
	end)
end

function VinePull.start()
	local layout = MapRules.forestLayout(Map)
	local tree = layout.trees[info.tree]
	if tree == nil or tree.tall == nil then
		return
	end
	local deck = tree.tall.deck
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	RunService.Heartbeat:Connect(function()
		if pulling or player:GetAttribute("FlyingLocal") then
			return
		end
		local character = player.Character
		local part = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if part == nil or humanoid == nil or humanoid.Health <= 0 then
			return
		end
		local position = part.Position
		if
			humanoid.FloorMaterial == Enum.Material.Air
			or not MapRules.onTallDeck(Map, tree.tall, position.X, position.Z, 0)
			or position.Y < deck.top
			or position.Y
				> deck.top + info.checkMargin + (character :: Model):GetExtentsSize().Y
		then
			return
		end
		-- Standing on the fourth deck itself (not on a deck below it).
		params.FilterDescendantsInstances = { character :: Instance }
		local below =
			workspace:Raycast(position, Vector3.new(0, -(position.Y - deck.top) - 1, 0), params)
		if below == nil or math.abs(below.Position.Y - deck.top) > info.deckSnap then
			return
		end
		pullMe(tree, character :: Model, part, humanoid, deck.top)
	end)
	Remotes.event("Effect").OnClientEvent:Connect(function(kind, data)
		if kind ~= "vinePull" or type(data) ~= "table" then
			return
		end
		if
			typeof(data.model) == "Instance"
			and data.model:IsA("Model")
			and typeof(data.start) == "Vector3"
		then
			showOther(data.model, data.start, tree)
		end
	end)
end

return VinePull
