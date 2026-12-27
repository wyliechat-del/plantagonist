--[[
	Creature sounds (build 26). Each creature near the player's plant plays
	its loop (Config/Sounds creatureLoops), and a fright plays its fright
	sound once (creatureFright), some stopping the loop until the fright
	ends. The plant is the sound listener, so Roblox's distance roll off
	fades each sound in as a creature comes near melee reach and out as it
	leaves (Sounds.creatureFull / creatureSilent). Loops only run for
	creatures within `creatureStartWithin`, so far away ones cost nothing.
	Every creature, place and drop sound is preloaded when the player joins.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)

local CreatureSounds = {}

local player = Players.LocalPlayer

type State = {
	loop: Sound?,
	-- The fright last heard (its `FleeStart`), and when its quiet ends.
	fleeStart: number?,
	quietUntil: number,
}

local states: { [BasePart]: State } = {}
local listenerPart: BasePart? = nil

local function newSound(name: string, parent: BasePart): Sound?
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = Sounds.creatureFull
	sound.RollOffMaxDistance = Sounds.creatureSilent
	sound.Parent = parent
	return sound
end

local function stopLoop(state: State)
	if state.loop then
		state.loop:Destroy()
		state.loop = nil
	end
end

-- The player's plant is the listener; without one, the camera is.
local function listen(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		if listenerPart ~= root then
			listenerPart = root
			SoundService:SetListener(Enum.ListenerType.ObjectPosition, root)
		end
		return root.Position
	end
	if listenerPart ~= nil then
		listenerPart = nil
		SoundService:SetListener(Enum.ListenerType.Camera)
	end
	local camera = workspace.CurrentCamera
	return camera and camera.CFrame.Position
end

local function check()
	local here = listen()
	local folder = workspace:FindFirstChild("Creatures")
	local now = workspace:GetServerTimeNow()
	local seen: { [BasePart]: boolean } = {}
	if here and folder then
		for _, part in folder:GetChildren() do
			local id = part:GetAttribute("CreatureId")
			if type(id) ~= "string" and part.Name == Sounds.cowPartName then
				id = "cow"
			end
			if not part:IsA("BasePart") or type(id) ~= "string" then
				continue
			end
			seen[part] = true
			local state = states[part]
			if state == nil then
				state = { quietUntil = 0 }
				states[part] = state
			end
			-- A new fright: its sound once, and maybe quiet the loop.
			local fleeStart = part:GetAttribute("FleeStart")
			if type(fleeStart) == "number" and state.fleeStart ~= fleeStart then
				-- The first look at a creature doesn't replay an old fright.
				local old = state.fleeStart == nil and now - fleeStart > 0.5
				state.fleeStart = fleeStart
				local fright = Sounds.creatureFright[id]
				if fright and not old then
					local seconds = part:GetAttribute("FleeSeconds")
					if fright.replaces and type(seconds) == "number" then
						state.quietUntil = fleeStart + seconds
						stopLoop(state)
					end
					local near = (part.Position - here).Magnitude < Sounds.creatureSilent
					local sound = if fright.sound and near
						then newSound(fright.sound, part)
						else nil
					if sound then
						sound.Ended:Once(function()
							sound:Destroy()
						end)
						sound:Play()
						-- Some stop when the fright ends.
						local lasts = part:GetAttribute("FleeSeconds")
						if fright.stopAtEnd and type(lasts) == "number" then
							task.delay(math.max(0, fleeStart + lasts - now), function()
								if sound.Parent then
									sound:Destroy()
								end
							end)
						end
					end
				end
			end
			local loopName = Sounds.creatureLoops[id]
			local distance = (part.Position - here).Magnitude
			local wanted = loopName ~= nil
				and part:GetAttribute("Sleeping") ~= true
				-- Flying bats only make the flap sound while they flap
				-- (Wylie, build 27A; Controllers/Bats sets Gliding).
				and part:GetAttribute("Gliding") ~= true
				and now >= state.quietUntil
				and distance
					<= (if state.loop then Sounds.creatureStopBeyond else Sounds.creatureStartWithin)
			if wanted and state.loop == nil then
				local loop = newSound(loopName :: string, part)
				if loop then
					loop.Looped = true
					loop:Play()
					-- Start somewhere in the clip so creatures don't sound in step.
					task.delay(0.05, function()
						if loop.Parent and loop.TimeLength > 0 then
							loop.TimePosition = math.random() * loop.TimeLength
						end
					end)
					state.loop = loop
				end
			elseif not wanted then
				stopLoop(state)
			end
		end
	end
	for part, state in states do
		if not seen[part] then
			stopLoop(state)
			states[part] = nil
		end
	end
end

-- Loads the sounds before they are needed. They go in as Sound instances:
-- given the id strings, Roblox asks for the wrong kind of asset and writes
-- an error in Output for each one (Known traps, CLAUDE.md).
local function preload()
	local sounds = {}
	local names = {}
	for _, name in Sounds.creatureLoops do
		names[name] = true
	end
	for _, fright in Sounds.creatureFright do
		if fright.sound then
			names[fright.sound] = true
		end
	end
	for _, place in Sounds.places do
		names[place.sound] = true
	end
	for _, name in
		{
			"plantDrop",
			"snakeRattle",
			"cow",
			"step",
			"stepGrass",
			"stepMarsh",
			"riverEnter",
			"start",
			"laugh",
			"miss",
			"munch",
			"land",
			"fruitLand",
			"lipSmack",
			"yawn",
			"seedlingRoar",
			"squelch",
		}
	do
		names[name] = true
	end
	for name in names do
		local id = Sounds.ids[name]
		if id and id ~= "" then
			local sound = Instance.new("Sound")
			sound.SoundId = id
			table.insert(sounds, sound)
		end
	end
	ContentProvider:PreloadAsync(sounds)
	for _, sound in sounds do
		sound:Destroy()
	end
end

function CreatureSounds.start()
	task.spawn(preload)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < Sounds.creatureCheckSeconds then
			return
		end
		waited = 0
		check()
	end)
end

return CreatureSounds
