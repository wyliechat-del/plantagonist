--[[
	Moves and animates the bees' models (tagged BeeModel.tag): every frame
	each model part goes to its place from the bee's root part (which the
	server moves and turns to face the way it flies). The wings flap all
	the time. While the bee moves it rocks side to side. When it gets a
	fright (the server sets `FleeStart` and `FleeSeconds` on the root) the
	legs tuck in during the hop and the angry face shows until the flee
	ends, then the happy face comes back.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeeModel = require(ReplicatedStorage.Shared.Config.BeeModel)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Bees = {}

type State = {
	parts: { BasePart },
	happy: { BasePart },
	angry: { BasePart },
	last: Vector3,
	speed: number,
	clock: number,
	blend: number,
	isAngry: boolean?,
	-- Set when model parts arrive or leave, so the part list is rebuilt.
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local states: { [BasePart]: State } = {}

-- Collects the model parts that have arrived so far. Parts can reach the
-- client a few at a time (streaming), so this runs again whenever one
-- arrives; a part missed here would stay behind where the bee spawned.
local function collect(state: State, root: BasePart)
	state.parts, state.happy, state.angry = {}, {}, {}
	state.isAngry = nil
	state.dirty = false
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and typeof(part:GetAttribute("RestOffset")) == "CFrame" then
			table.insert(state.parts, part)
			if part.Name == BeeModel.happyFace then
				table.insert(state.happy, part)
			elseif part.Name == BeeModel.angryFace then
				table.insert(state.angry, part)
			end
		end
	end
end

local function newState(root: BasePart): State
	local state: State = {
		parts = {},
		happy = {},
		angry = {},
		last = root.Position,
		speed = 0,
		clock = 0,
		blend = 0,
		isAngry = nil,
		dirty = true,
		connections = {},
	}
	local function mark()
		state.dirty = true
	end
	table.insert(state.connections, root.DescendantAdded:Connect(mark))
	table.insert(state.connections, root.DescendantRemoving:Connect(mark))
	return state
end

local function showFace(state: State, angry: boolean)
	if state.isAngry == angry then
		return
	end
	state.isAngry = angry
	for _, part in state.happy do
		part.Transparency = if angry then 1 else 0
	end
	for _, part in state.angry do
		part.Transparency = if angry then 0 else 1
	end
end

-- A turn of `degrees` about the bee's length (+z) round `hinge`.
local function turnAbout(hinge: Vector3, degrees: number): CFrame
	return CFrame.new(hinge) * CFrame.Angles(0, 0, math.rad(degrees)) * CFrame.new(-hinge)
end

local function step(dt: number)
	if dt <= 0 then
		return
	end
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(BeeModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local state = states[root]
		if state == nil then
			state = newState(root)
			states[root] = state
		end
		if state.dirty then
			collect(state, root)
		end
		state.clock += dt
		-- Rock side to side while moving, easing in and out.
		local moved = root.Position - state.last
		state.last = root.Position
		local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / dt
		state.speed += (speed - state.speed) * math.min(1, dt * 8)
		local towards = if state.speed > BeeModel.moveSpeed then 1 else 0
		local change = dt / BeeModel.blendSeconds
		state.blend = if state.blend < towards
			then math.min(towards, state.blend + change)
			else math.max(towards, state.blend - change)
		local turnSign = root:GetAttribute("BeeTurn")
		turnSign = if type(turnSign) == "number" then turnSign else 1
		local phase = root:GetAttribute("BeePhase")
		local t = state.clock + (if type(phase) == "number" then phase else 0)
		local loop = BeeModel.loopSeconds
		local rockHinge = root:GetAttribute("BeeRockHinge")
		local origin = root.CFrame
		if typeof(rockHinge) == "Vector3" and state.blend > 0 then
			local rock = BeeModel.rock * math.sin(2 * math.pi * t / loop) * state.blend
			origin *= turnAbout(rockHinge, rock * turnSign)
		end
		-- The fright: legs tuck in over the hop, angry face until it ends.
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local elapsed = if type(start) == "number" then now - start else math.huge
		local fleeing = type(seconds) == "number" and elapsed >= 0 and elapsed < seconds
		showFace(state, fleeing)
		local hopShare = elapsed / CreaturesConfig.frightHopSeconds
		local flapAngle = Motion.flap(t, loop / BeeModel.flaps, 0, 1)
		for _, part in state.parts do
			local rest = part:GetAttribute("RestOffset") :: CFrame
			local hinge = part:GetAttribute("BeeHinge")
			local frame = origin * rest
			if typeof(hinge) == "Vector3" then
				local wing = BeeModel.wings[part.Name]
				local leg = BeeModel.legs[part.Name]
				local turn = 0
				if wing then
					turn = wing.from + (wing.to - wing.from) * flapAngle
				elseif leg and hopShare >= 0 and hopShare < 1 then
					local _, _, legTurn = Motion.keys(leg.keys, hopShare)
					turn = legTurn
				end
				if turn ~= 0 then
					frame = origin * turnAbout(hinge, turn * turnSign) * rest
				end
			end
			table.insert(parts, part)
			table.insert(frames, frame)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Bees.start()
	CollectionService:GetInstanceRemovedSignal(BeeModel.tag):Connect(function(root)
		local state = states[root :: BasePart]
		if state then
			for _, connection in state.connections do
				connection:Disconnect()
			end
		end
		states[root :: BasePart] = nil
	end)
	RunService.RenderStepped:Connect(step)
end

return Bees
