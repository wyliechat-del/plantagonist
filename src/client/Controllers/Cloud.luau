--[[
	Plays the rain cloud model's moves (Config/RainCloudModel) on this
	player's screen: the puffs fly in and join during the warning, then
	shrink and fade when the rain stops. The server says which event is
	playing and when it started (attributes on the tagged cloud); each
	part's rest place comes from its `RestOffset` and `RestSize`.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Environment = require(ReplicatedStorage.Shared.Config.Environment)
local RainCloudModel = require(ReplicatedStorage.Shared.Config.RainCloudModel)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Cloud = {}

-- The move for each part in each event.
local movesFor: { [string]: { [string]: any } } = {}
for _, move in RainCloudModel.moves do
	movesFor[move.event] = movesFor[move.event] or {}
	for _, name in move.parts do
		movesFor[move.event][name] = move
	end
end

-- The model's ring of puffs is tipped. When RainCloudModel.flatten is on,
-- the whole cloud turns so the ring lies flat, all through the fly in, the
-- rain and the fade. Worked out once per cloud from where its puffs rest
-- (build 22: here on the client instead of an attribute from the server,
-- which left the cloud tipped).
local flattens: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local puffParts = 0
for _ in RainCloudModel.colours do
	puffParts += 1
end

local function flattenOf(root: Instance): CFrame
	local known = flattens[root]
	if known then
		return known
	end
	local flatten = CFrame.identity
	if RainCloudModel.flatten then
		local points = {}
		for _, part in root:GetDescendants() do
			local rest = part:GetAttribute("RestOffset")
			if typeof(rest) == "CFrame" then
				table.insert(points, { rest.X, rest.Y, rest.Z })
			end
		end
		if #points < puffParts then
			-- Not all here yet: look again next frame.
			return flatten
		end
		local up, middle = Motion.flatTilt(points)
		local axis = Vector3.new(up[1], up[2], up[3]):Cross(Vector3.yAxis)
		if axis.Magnitude > 1e-6 then
			local centre = Vector3.new(middle[1], middle[2], middle[3])
			local turn = CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(up[2], -1, 1)))
			flatten = CFrame.new(centre) * turn * CFrame.new(-centre)
		end
	end
	flattens[root] = flatten
	return flatten
end

-- The moves' hinges and offsets are in the model's own space (the JSON),
-- but the import may have turned the model round (build 23: the fading
-- puffs shrank towards hinges on the wrong side, so the cloud tipped as it
-- went). This is the map from the model's own space to where the puffs
-- rest: as is, or turned 180 degrees about the body's middle, whichever
-- puts each hinge nearer its puff.
local imports: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function importOf(root: Instance): CFrame
	local known = imports[root]
	if known then
		return known
	end
	local rests: { [string]: Vector3 } = {}
	local count = 0
	for _, part in root:GetDescendants() do
		local rest = part:GetAttribute("RestOffset")
		if typeof(rest) == "CFrame" then
			rests[part.Name] = rest.Position
			count += 1
		end
	end
	if count < puffParts then
		return CFrame.identity
	end
	local c = RainCloudModel.bodyCentre
	local body = Vector3.new(c[1], c[2], c[3])
	local turned = CFrame.new(body) * CFrame.Angles(0, math.pi, 0) * CFrame.new(-body)
	local asIs, round = 0, 0
	for _, move in RainCloudModel.moves do
		local rest = rests[move.parts[1]]
		if rest then
			local hinge = Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3])
			asIs += (rest - hinge).Magnitude
			round += (rest - turned * hinge).Magnitude
		end
	end
	local fix = if round < asIs then turned else CFrame.identity
	imports[root] = fix
	return fix
end

local function step(now: number)
	for _, root in CollectionService:GetTagged(RainCloudModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local event = root:GetAttribute("CloudEvent")
		local started = root:GetAttribute("CloudEventStart")
		local seconds = root:GetAttribute("CloudEventSeconds")
		if type(event) ~= "string" or type(started) ~= "number" or type(seconds) ~= "number" then
			continue
		end
		local moves = movesFor[event] or {}
		local share = math.clamp((now - started) / seconds, 0, 1)
		-- The whole cloud grows from its own size while the puffs join,
		-- and stays grown after.
		local growth = Environment.Rain.cloudGrowth
		local grow = if event == "rainWarning" then 1 + (growth - 1) * share else growth
		local origin = root.CFrame
		local flatten = flattenOf(root)
		local unflat = flatten.Rotation:Inverse()
		local fromModel = importOf(root)
		local function place(own: CFrame): CFrame
			local flat = flatten * own
			return origin * (CFrame.new(flat.Position * grow) * flat.Rotation)
		end
		for _, part in root:GetDescendants() do
			local rest = part:GetAttribute("RestOffset")
			local size = part:GetAttribute("RestSize")
			if
				not part:IsA("BasePart")
				or typeof(rest) ~= "CFrame"
				or typeof(size) ~= "Vector3"
			then
				continue
			end
			local move = moves[part.Name]
			if move == nil then
				part.CFrame = place(rest)
				part.Size = size * grow
				part.Transparency = 0
				continue
			end
			local offset, scale, turn, opacity = Motion.keys(move.keys, share)
			local hinge = fromModel * Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3])
			local scaleVector = Vector3.new(scale[1], scale[2], scale[3])
			-- Turned about up and scaled about the hinge, which moves by
			-- `offset`. The flight in and the turn stay level with the
			-- world once the cloud is turned flat.
			local spin = unflat * CFrame.Angles(0, math.rad(turn), 0) * flatten.Rotation
			local fromHinge = (rest.Position - hinge) * scaleVector
			local position = hinge
				+ unflat * (fromModel.Rotation * Vector3.new(offset[1], offset[2], offset[3]))
				+ spin * fromHinge
			part.CFrame = place(CFrame.new(position) * spin * rest.Rotation)
			-- A part can't be 0 across.
			part.Size = (size * scaleVector * grow):Max(Vector3.one * 0.05)
			part.Transparency = if scale[1] <= 0 then 1 else 1 - opacity
		end
	end
end

function Cloud.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return Cloud
