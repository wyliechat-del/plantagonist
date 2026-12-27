--[[
	Plant sounds (build 26C). Any plant near yours (your own, other
	players', bots) loops a step sound while it walks, at the creature
	distances (Config/Sounds). The sound goes by the ground it is on
	(MapRules.stepGround, build 27H). Sounds in Sounds.footfalls don't loop:
	Controllers/Seedlings calls `footstep` as each foot lands (builds 35 and 47),
	and each plays one step out of the recording (Rules/Footsteps.find).
	Stepping into the river plays a
	splash once, and there are no steps in the river. The start sound is the
	pot breaking in the starting animation (Controllers/Seedlings, build 28).
	Off the ground the steps stop, a flight flaps like the bat and landing
	from a flight or a toss thuds (Rules/AirSounds, build 29).
	The laugh (Sounds.ids.laugh) waits for its
	animation; nothing plays it yet.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Footsteps = require(ReplicatedStorage.Shared.Config.Footsteps)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local AirSounds = require(ReplicatedStorage.Shared.Rules.AirSounds)
local FootstepRules = require(ReplicatedStorage.Shared.Rules.Footsteps)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local PlantSounds = {}

local player = Players.LocalPlayer

type State = {
	last: Vector3,
	-- The step loop playing, and which sound it is.
	step: Sound?,
	stepName: string?,
	near: boolean,
	-- Whether it is in the river or about to be; nil until seen near, so a
	-- plant already wading when you come near doesn't splash.
	wet: boolean?,
	-- Its splash, made ahead so it is loaded when it is needed.
	splash: Sound?,
	splashedAt: number,
	air: AirSounds.State,
	quiet: boolean,
	-- Its flaps while it flies, and its landing.
	flaps: Sound?,
	thud: Sound?,
	-- Its steps, foot by foot: a few sounds for each ground, played in turn.
	voices: { [string]: { Voice } },
	turn: number,
}
-- `played` counts its plays, so an old fade doesn't cut off a new step.
type Voice = { sound: Sound, played: number, fade: Tween? }
local states: { [BasePart]: State } = {}

-- Down onto the map only: not plants, creatures, water or anything plants
-- walk through.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.IgnoreWater = true
groundParams.RespectCanCollide = true

-- What is under `position` (MapRules.stepGround).
local function groundUnder(position: Vector3): string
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

-- Whether the plant is in the river, or will be `lead` seconds from now at
-- its speed: over the river with its feet under the surface (not over it
-- mid jump).
local function inWater(root: BasePart, lead: number): boolean
	local position = root.Position + root.AssemblyLinearVelocity * lead
	if not MapRules.inRiver(Map, position.X, position.Z) then
		return false
	end
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 0
	local feet = position.Y - root.Size.Y / 2 - hip
	if feet > Map.groundY + Map.River.depth then
		return false
	end
	-- From the plant's height now, so a fall can't start the ray underground.
	local from = Vector3.new(position.X, math.max(position.Y, root.Position.Y), position.Z)
	return groundUnder(from) == "river"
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

-- Whether there is something to stand on just under the plant's feet.
local function onGround(root: BasePart): boolean
	local level = root.Parent and root.Parent:GetAttribute("PlantLevel")
	local scale = PlantsConfig.scaleByLevel[if type(level) == "number" then level else 1]
	local depth = PlantsConfig.rootHeight * scale + Sounds.air.gap
	return workspace:Raycast(root.Position, Vector3.new(0, -depth, 0), groundParams) ~= nil
end

local function stepVolume(state: State): number
	local name = state.stepName
	return if state.quiet or name == nil then 0 else Sounds.volume * (Sounds.volumeBy[name] or 1)
end

-- Every frame: near plants' steps go quiet off the ground, flights flap, and
-- landing from a flight or a toss thuds.
local function checkAir()
	local time = workspace:GetServerTimeNow()
	for root, state in states do
		local model = root.Parent
		if model == nil then
			continue
		end
		if not state.near then
			-- Too far to hear. What it did there is forgotten.
			if state.flaps then
				state.flaps:Destroy()
				state.flaps = nil
			end
			state.air = AirSounds.new()
			continue
		end
		if state.thud == nil then
			state.thud = newSound("land", root, false)
		end
		local flewAt, tossedAt = model:GetAttribute("FlewAt"), model:GetAttribute("TossedAt")
		local quiet, flaps, landed = AirSounds.step(Sounds.air, state.air, {
			time = time,
			grounded = onGround(root),
			rise = root.AssemblyLinearVelocity.Y,
			flewAt = if type(flewAt) == "number" then flewAt else nil,
			tossedAt = if type(tossedAt) == "number" then tossedAt else nil,
		})
		if quiet ~= state.quiet then
			state.quiet = quiet
			if state.step then
				state.step.Volume = stepVolume(state)
			end
		end
		if flaps and state.flaps == nil then
			state.flaps = newSound("bat", root, true)
			if state.flaps then
				state.flaps:Play()
			end
		elseif not flaps and state.flaps then
			state.flaps:Destroy()
			state.flaps = nil
		end
		-- The river has its own splash.
		if landed and state.thud and groundUnder(root.Position) ~= "river" then
			state.thud:Play()
		end
	end
end

-- Every frame: a splash as a near plant goes into the river.
local function checkSplashes()
	local now = os.clock()
	for root, state in states do
		if not state.near or root.Parent == nil then
			state.wet = nil
			continue
		end
		if state.splash == nil then
			state.splash = newSound("riverEnter", root, false)
		end
		if inWater(root, Sounds.riverEnterLead) then
			if state.wet == false and now - state.splashedAt >= Sounds.riverEnterCooldown then
				state.splashedAt = now
				if state.splash then
					state.splash:Play()
				end
			end
			state.wet = true
		elseif state.wet == nil then
			state.wet = groundUnder(root.Position) == "river"
		elseif groundUnder(root.Position) ~= "river" then
			state.wet = false
		end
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
	local seen: { [BasePart]: boolean } = {}
	for _, root in plantRoots() do
		seen[root] = true
		muteRoblox(root)
		local state = states[root]
		local position = root.Position
		if state == nil then
			states[root] = {
				last = position,
				near = false,
				splashedAt = -math.huge,
				air = AirSounds.new(),
				quiet = false,
				voices = {},
				turn = 0,
			}
			continue
		end
		local moved = Vector3.new(position.X - state.last.X, 0, position.Z - state.last.Z).Magnitude
		state.last = position
		local near = here ~= nil and (position - here).Magnitude <= Sounds.creatureStartWithin
		local walking = near and moved / dt >= Sounds.stepMinSpeed
		state.near = near
		local surface = if near then groundUnder(root.Position) else "step"
		-- Played foot by foot instead (`footstep`).
		local footfall = Sounds.footfalls[surface] ~= nil
			and root.Parent ~= nil
			and CollectionService:HasTag(root.Parent, Seedling.tag)
		local wanted = if walking and surface ~= "river" and not footfall then surface else nil
		if wanted ~= state.stepName then
			if state.step then
				state.step:Destroy()
			end
			state.step = if wanted then newSound(wanted, root, true) else nil
			state.stepName = wanted
			if state.step then
				state.step.Volume = stepVolume(state)
				state.step:Play()
			end
		end
	end
	for root, state in states do
		if not seen[root] then
			if state.step then
				state.step:Destroy()
			end
			if state.flaps then
				state.flaps:Destroy()
			end
			for _, voices in state.voices do
				for _, voice in voices do
					voice.sound:Destroy()
				end
			end
			states[root] = nil
		end
	end
end

-- Plays a sound of your own plant's once, at the same loudness wherever the
-- camera is.
local function playOwn(name: string): Sound?
	local id = Sounds.ids[name]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.Parent = workspace.CurrentCamera or workspace
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	return sound
end

-- Plays a plant's sound once (`name` is in Sounds.ids). With `seconds`, only
-- that much of it plays, and the last `fade` seconds of that fade out.
local function playOnce(root: BasePart, name: string, seconds: number?, fade: number?): Sound?
	local sound = newSound(name, root, false)
	if sound then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
		if seconds then
			local out = fade or 0
			task.delay(math.max(0, seconds - out), function()
				if sound.Parent == nil then
					return
				end
				local tween = TweenService:Create(sound, TweenInfo.new(out), { Volume = 0 })
				tween.Completed:Once(function()
					sound:Destroy()
				end)
				tween:Play()
			end)
		end
	end
	return sound
end

-- What a bored plant does: smack its lips, yawn, growl or snap.
function PlantSounds.bored(root: BasePart, name: string, seconds: number?, fade: number?): Sound?
	return playOnce(root, name, seconds, fade)
end

-- A sleeping plant's snore, over and over until `hush`.
function PlantSounds.snore(root: BasePart, name: string): Sound?
	local sound = newSound(name, root, true)
	if sound then
		sound:Play()
	end
	return sound
end

-- Fades a sound out over `fade` seconds and removes it.
function PlantSounds.hush(sound: Sound, fade: number)
	local tween = TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 })
	tween.Completed:Once(function()
		sound:Destroy()
	end)
	tween:Play()
end

-- Where the steps start in each recording, once it has been listened to.
local stepStarts: { [string]: { number } } = {}

-- Plays a step recording once, unheard, to find its steps. A recording that
-- can't be measured keeps the start in Sounds.footfalls.
local function listen(name: string)
	local sound = Instance.new("Sound")
	sound.SoundId = Sounds.ids[name]
	sound.Volume = 0
	sound.Parent = SoundService
	ContentProvider:PreloadAsync({ sound })
	local samples = {}
	sound:Play()
	local started = os.clock()
	while
		sound.IsLoaded
		and os.clock() - started < Footsteps.find.listenSeconds
		and (sound.IsPlaying or #samples == 0)
	do
		RunService.Heartbeat:Wait()
		table.insert(samples, { at = sound.TimePosition, loud = sound.PlaybackLoudness })
	end
	sound:Destroy()
	local starts = FootstepRules.find(Footsteps.find, samples)
	if #starts > 0 then
		stepStarts[name] = starts
	end
	print(`[PlantSounds] {name}: {#starts} steps found in the recording`)
end

-- A foot of a plant lands (Controllers/Seedlings): one step of the ground's
-- sound (Sounds.footfalls), each time another one of the recording's.
function PlantSounds.footstep(root: BasePart)
	local state = states[root]
	if state == nil or not state.near or state.quiet then
		return
	end
	local name = groundUnder(root.Position)
	local slice = Sounds.footfalls[name]
	if slice == nil then
		return
	end
	local voices = state.voices[name]
	if voices == nil then
		voices = {}
		state.voices[name] = voices
		for i = 1, Footsteps.voices do
			local sound = newSound(name, root, false)
			if sound then
				voices[i] = { sound = sound, played = 0 }
			end
		end
	end
	if #voices == 0 then
		return
	end
	state.turn += 1
	local voice = voices[state.turn % #voices + 1]
	local sound = voice.sound
	voice.played += 1
	local played = voice.played
	if voice.fade then
		voice.fade:Cancel()
		voice.fade = nil
	end
	local from, seconds = slice.from, slice.seconds
	local starts = stepStarts[name]
	if starts then
		local i = state.turn % #starts + 1
		from, seconds = starts[i], FootstepRules.length(starts, i, seconds)
	end
	sound:Stop()
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.TimePosition = from
	sound:Play()
	task.delay(math.max(0, seconds - slice.fade), function()
		if voice.played ~= played or sound.Parent == nil then
			return
		end
		local tween = TweenService:Create(sound, TweenInfo.new(slice.fade), { Volume = 0 })
		voice.fade = tween
		tween.Completed:Once(function(result)
			if result == Enum.PlaybackState.Completed and voice.played == played then
				sound:Stop()
			end
		end)
		tween:Play()
	end)
end

-- The pottery smash of your own plant's pot.
function PlantSounds.playStart()
	playOwn("start")
end

-- Your own Seedling's roar. Call what it returns to fade it out over `fade`
-- seconds.
function PlantSounds.playRoar(fade: number): () -> ()
	local sound = playOwn("seedlingRoar")
	return function()
		if sound == nil or sound.Parent == nil then
			return
		end
		local tween = TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 })
		tween.Completed:Once(function()
			sound:Destroy()
		end)
		tween:Play()
	end
end

function PlantSounds.start()
	for name in Sounds.footfalls :: any do
		task.spawn(listen, name)
	end
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		checkSplashes()
		checkAir()
		waited += dt
		if waited < Sounds.creatureCheckSeconds then
			return
		end
		check(waited)
		waited = 0
	end)
end

return PlantSounds
