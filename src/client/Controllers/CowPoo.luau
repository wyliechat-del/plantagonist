--[[
	Plays the cow poo splat (CowPooModel.moves) when a plant runs over a
	poo: the server sets `PooEvent` (server time) on the poo's root, tagged
	CowPooModel.tag. The coil squashes flat and the hidden blobs fly out and
	splat around it. Each part's rest place from the base comes from its
	`RestOffset` and `RestSize`, its move from `PooMove`.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CowPooModel = require(ReplicatedStorage.Shared.Config.CowPooModel)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local CowPoo = {}

-- The splat each poo last played its squelch for (build 26R), and its
-- squelch Sound, made and loaded when the poo is first seen so it plays at
-- once (build 26S).
local squelched: { [Instance]: number } = {}
local squelches: { [Instance]: Sound } = {}

local function squelchFor(root: Instance): Sound?
	local existing = squelches[root]
	if existing then
		return existing
	end
	local id = Sounds.ids.squelch
	if id == nil or id == "" or not root:IsA("BasePart") then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "Squelch"
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy.squelch or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMaxDistance = CowPooModel.squelchHearing
	sound.Parent = root
	squelches[root] = sound
	task.spawn(function()
		ContentProvider:PreloadAsync({ sound })
	end)
	return sound
end

local function number(root: Instance, name: string, default: number): number
	local value = root:GetAttribute(name)
	return if type(value) == "number" then value else default
end

-- A scale given on the model's axes, as seen along a part's own axes
-- (Studio's import tilts each part's frame to fit its mesh).
local function alongPart(rotation: CFrame, scale: Vector3): Vector3
	local function along(axis: Vector3): number
		return axis.X * axis.X * scale.X + axis.Y * axis.Y * scale.Y + axis.Z * axis.Z * scale.Z
	end
	return Vector3.new(
		along(rotation.RightVector),
		along(rotation.UpVector),
		along(rotation.LookVector)
	)
end

local function step(now: number)
	for _, root in CollectionService:GetTagged(CowPooModel.tag) do
		local start = root:GetAttribute("PooEvent")
		if start == nil then
			squelchFor(root)
		end
		local base = root:GetAttribute("PooBase")
		if type(start) ~= "number" or typeof(base) ~= "CFrame" then
			continue
		end
		-- The squelch, in time with the splat (build 26R, Wylie).
		local into = now - start
		if squelched[root] ~= start and into >= CowPooModel.squelchAt then
			squelched[root] = start
			local sound = squelchFor(root)
			if
				sound
				and root:IsA("BasePart")
				and into < CowPooModel.squelchAt + CowPooModel.lateSoundSeconds
			then
				-- The poo goes after the splat, so the sound moves to a spot
				-- of its own on the ground (loaded already) and goes when done.
				local spot = Instance.new("Attachment")
				spot.WorldPosition = root.Position
				spot.Parent = workspace.Terrain
				sound.Parent = spot
				squelches[root] = nil
				sound.Ended:Once(function()
					spot:Destroy()
				end)
				task.delay(CowPooModel.squelchCleanupSeconds, function()
					if spot.Parent then
						spot:Destroy()
					end
				end)
				sound.TimePosition = CowPooModel.squelchStart
				sound:Play()
			end
		end
		local share = math.clamp((now - start) / CowPooModel.eventSeconds, 0, 1)
		local scale = number(root, "PooScale", 1)
		local signs = Vector3.new(number(root, "PooSignX", 1), 1, number(root, "PooSignZ", 1))
		for _, part in root:GetDescendants() do
			local rest = part:GetAttribute("RestOffset")
			local size = part:GetAttribute("RestSize")
			local index = part:GetAttribute("PooMove")
			local move = if type(index) == "number" then CowPooModel.moves[index] else nil
			if
				not part:IsA("BasePart")
				or typeof(rest) ~= "CFrame"
				or typeof(size) ~= "Vector3"
				or move == nil
			then
				continue
			end
			local offset, grow = Motion.keys(move.keys, share)
			local growVector = Vector3.new(grow[1], grow[2], grow[3])
			local hinge = Vector3.new(move.hinge[1], move.hinge[2], move.hinge[3]) * signs * scale
			local shift = Vector3.new(offset[1], offset[2], offset[3]) * signs * scale
			local position = hinge + (rest.Position - hinge) * growVector + shift
			part.CFrame = base * CFrame.new(position) * rest.Rotation
			part.Size = (size * alongPart(rest.Rotation, growVector)):Max(Vector3.one * 0.05)
			part.Transparency = if grow[1] <= 0.01 then 1 else 0
		end
	end
end

function CowPoo.start()
	CollectionService:GetInstanceRemovedSignal(CowPooModel.tag):Connect(function(root)
		squelched[root] = nil
		squelches[root] = nil
	end)
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return CowPoo
