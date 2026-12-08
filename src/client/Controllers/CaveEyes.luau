--[[
	The eyes in the Hills cliff cave (Map.Hills.cave): of the eye pairs on
	its back wall (tagged cave.eyeTag), `eyesLit` are lit at any time. Each
	lit pair goes dark after `eyeLitSeconds` and a random dark pair lights
	instead (MapRules.nextCaveEye), so the pairs come and go on their own
	timings. Each player sees their own random eyes.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local CaveEyes = {}

local cave = Map.Hills.cave
local random = Random.new()
local function roll(): number
	return random:NextNumber()
end

-- The eye pairs, and when each lit one goes dark (by index).
local pairs_: { Instance } = {}
local litUntil: { [number]: number } = {}

local function show(model: Instance, lit: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == "Glow" or part.Name == "Pupil") then
			part.Transparency = if lit then 0 else 1
		end
	end
end

-- Pairs can reach the client late (streaming), so look again whenever the
-- tagged list changes; the lit ones start over with random timings.
local function relist(now: number)
	local tagged = CollectionService:GetTagged(cave.eyeTag)
	if #tagged == #pairs_ then
		return
	end
	pairs_ = tagged
	litUntil = {}
	for _, model in pairs_ do
		show(model, false)
	end
	for _ = 1, math.min(cave.eyesLit, #pairs_) do
		local index = MapRules.nextCaveEye(#pairs_, litUntil, nil, roll)
		if index then
			litUntil[index] = now + roll() * cave.eyeLitSeconds
			show(pairs_[index], true)
		end
	end
end

local lastLook = -math.huge

local function step()
	local now = os.clock()
	if now - lastLook >= 1 then
		lastLook = now
		relist(now)
	end
	local done = {}
	for index, untilTime in litUntil do
		if now >= untilTime then
			table.insert(done, index)
		end
	end
	for _, index in done do
		litUntil[index] = nil
		show(pairs_[index], false)
		local nextIndex = MapRules.nextCaveEye(#pairs_, litUntil, index, roll) or index
		litUntil[nextIndex] = now + cave.eyeLitSeconds
		show(pairs_[nextIndex], true)
	end
end

function CaveEyes.start()
	RunService.Heartbeat:Connect(step)
end

return CaveEyes
