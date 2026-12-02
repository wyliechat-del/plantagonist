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
		-- Turns the tipped ring of puffs flat (set by the server).
		local model = root:FindFirstChildWhichIsA("Model")
		local flatten = if model then model:GetAttribute("Flatten") else nil
		if typeof(flatten) ~= "CFrame" then
			flatten = CFrame.identity
		end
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
			local hinge = Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3])
			local scaleVector = Vector3.new(scale[1], scale[2], scale[3])
			-- Turned about up and scaled about the hinge, which moves by
			-- `offset`.
			local spin = CFrame.Angles(0, math.rad(turn), 0)
			local fromHinge = (rest.Position - hinge) * scaleVector
			local position = hinge + Vector3.new(offset[1], offset[2], offset[3]) + spin * fromHinge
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
