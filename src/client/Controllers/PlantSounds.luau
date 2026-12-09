--[[
	Plant sounds (build 26C). Any plant near yours (your own, other
	players', bots) loops the step sound while it walks, at the creature
	distances (Config/Sounds). The start sound plays once when you first
	spawn into the game. The laugh (Sounds.ids.laugh) waits for its
	animation; nothing plays it yet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local PlantSounds = {}

local player = Players.LocalPlayer

type State = { last: Vector3, step: Sound? }
local states: { [BasePart]: State } = {}

local function newLoop(name: string, parent: BasePart): Sound?
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Looped = true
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

local function check(dt: number)
	local character = player.Character
	local mine = character and character:FindFirstChild("HumanoidRootPart")
	local here = if mine and mine:IsA("BasePart")
		then mine.Position
		else workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	local seen: { [BasePart]: boolean } = {}
	for _, root in plantRoots() do
		seen[root] = true
		local state = states[root]
		local position = root.Position
		if state == nil then
			states[root] = { last = position }
			continue
		end
		local moved = Vector3.new(position.X - state.last.X, 0, position.Z - state.last.Z).Magnitude
		state.last = position
		local near = here ~= nil and (position - here).Magnitude <= Sounds.creatureStartWithin
		local walking = near and moved / dt >= Sounds.stepMinSpeed
		if walking and state.step == nil then
			state.step = newLoop("step", root)
			if state.step then
				state.step:Play()
			end
		elseif not walking and state.step then
			state.step:Destroy()
			state.step = nil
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
