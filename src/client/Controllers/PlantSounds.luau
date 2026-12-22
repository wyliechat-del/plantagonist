--[[
	Plant sounds (build 26C). Any plant near yours (your own, other
	players', bots) loops a step sound while it walks, at the creature
	distances (Config/Sounds). The sound goes by the ground it is on
	(MapRules.stepGround, build 27H); stepping into the river plays a
	splash once, and there are no steps in the river. The start sound plays once when you first
	spawn into the game. The laugh (Sounds.ids.laugh) waits for its
	animation; nothing plays it yet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local PlantSounds = {}

local player = Players.LocalPlayer

type State = {
	last: Vector3,
	-- The step loop playing, and which sound it is.
	step: Sound?,
	stepName: string?,
	-- Whether it is in the river; nil until seen near, so a plant already
	-- wading when you come near doesn't splash.
	wet: boolean?,
	splashedAt: number,
}
local states: { [BasePart]: State } = {}

-- Down onto the map only: not plants, creatures, water or anything plants
-- walk through.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.IgnoreWater = true
groundParams.RespectCanCollide = true

-- What `root` is over (MapRules.stepGround).
local function groundUnder(root: BasePart): string
	local position = root.Position
	local hit = workspace:Raycast(position, Vector3.new(0, -Sounds.stepRayDepth, 0), groundParams)
	local under = "other"
	if hit then
		local part = hit.Instance
		if part:GetAttribute("LilyPad") == true then
			under = "lilyPad"
		elseif part:IsA("Terrain") or part:GetAttribute("StepGround") == true then
			under = "ground"
		end
	end
	return MapRules.stepGround(Map, position.X, position.Z, under)
end

-- Whether the plant's feet are under the river's surface (not mid jump).
local function feetInWater(root: BasePart): boolean
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 0
	return root.Position.Y - root.Size.Y / 2 - hip <= Map.groundY + Map.River.depth
end

local function newSound(name: string, parent: BasePart, looped: boolean): Sound?
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Looped = looped
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = Sounds.creatureFull
	sound.RollOffMaxDistance = Sounds.creatureSilent
	sound.Parent = parent
	return sound
end

local function plantRoots(): { BasePart }
	local roots = {}
	local function add(model: Instance?)
		local root = model and model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(roots, root)
		end
	end
	for _, other in Players:GetPlayers() do
		add(other.Character)
	end
	local bots = workspace:FindFirstChild("NPCs")
	if bots then
		for _, bot in bots:GetChildren() do
			add(bot)
		end
	end
	return roots
end

-- Mutes the walking and swimming sounds Roblox puts on a player's root
-- (Sounds and, in its newer sound system, AudioPlayers).
local function muteRoblox(root: BasePart)
	for _, name in Sounds.mutedRoblox do
		local sound = root:FindFirstChild(name)
		if sound and (sound:IsA("Sound") or sound:IsA("AudioPlayer")) then
			local playing = sound :: any
			if playing.Volume ~= 0 then
				playing.Volume = 0
			end
		end
	end
end

local function splash(root: BasePart)
	local sound = newSound("riverEnter", root, false)
	if sound then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
	end
end

local function check(dt: number)
	local character = player.Character
	local mine = character and character:FindFirstChild("HumanoidRootPart")
	local here = if mine and mine:IsA("BasePart")
		then mine.Position
		else workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	local map = workspace:FindFirstChild("Map")
	groundParams.FilterDescendantsInstances = if map
		then { workspace.Terrain, map }
		else { workspace.Terrain }
	local now = os.clock()
	local seen: { [BasePart]: boolean } = {}
	for _, root in plantRoots() do
		seen[root] = true
		muteRoblox(root)
		local state = states[root]
		local position = root.Position
		if state == nil then
			states[root] = { last = position, splashedAt = -math.huge }
			continue
		end
		local moved = Vector3.new(position.X - state.last.X, 0, position.Z - state.last.Z).Magnitude
		state.last = position
		local near = here ~= nil and (position - here).Magnitude <= Sounds.creatureStartWithin
		local walking = near and moved / dt >= Sounds.stepMinSpeed
		local surface = "step"
		if near then
			surface = groundUnder(root)
			if surface ~= "river" then
				state.wet = false
			elseif state.wet ~= true and feetInWater(root) then
				if state.wet == false and now - state.splashedAt >= Sounds.riverEnterCooldown then
					state.splashedAt = now
					splash(root)
				end
				state.wet = true
			end
		else
			state.wet = nil
		end
		local wanted = if walking and surface ~= "river" then surface else nil
		if wanted ~= state.stepName then
			if state.step then
				state.step:Destroy()
			end
			state.step = if wanted then newSound(wanted, root, true) else nil
			state.stepName = wanted
			if state.step then
				state.step:Play()
			end
		end
	end
	for root, state in states do
		if not seen[root] then
			if state.step then
				state.step:Destroy()
			end
			states[root] = nil
		end
	end
end

local function playStart()
	local id = Sounds.ids.start
	if id == nil or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy.start or 1)
	sound.Parent = workspace.CurrentCamera or workspace
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

function PlantSounds.start()
	-- Once, on the first spawn into this game.
	if player.Character then
		playStart()
	else
		player.CharacterAdded:Once(playStart)
	end
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < Sounds.creatureCheckSeconds then
			return
		end
		check(waited)
		waited = 0
	end)
end

return PlantSounds
