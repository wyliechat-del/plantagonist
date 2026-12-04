--[[
	Moves and walks the spiders' models (tagged SpiderModel.tag): every
	frame each model part goes to its place from the spider's root part
	(which the server moves and turns to face the way it walks). While the
	spider moves, its legs play the walk cycle from the preview (two leg
	sets taking turns, each leg lifting and swinging round its hinge) with
	a small body bob; when it stops they ease back to rest.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SpiderModel = require(ReplicatedStorage.Shared.Config.SpiderModel)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Spiders = {}

type State = {
	parts: { BasePart },
	last: Vector3,
	speed: number,
	clock: number,
	blend: number,
	-- Set when model parts arrive or leave, so the part list is rebuilt
	-- (parts can reach the client a few at a time).
	dirty: boolean,
	connections: { RBXScriptConnection },
}

local states: { [BasePart]: State } = {}

local function partsOf(root: BasePart): { BasePart }
	local parts = {}
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and typeof(part:GetAttribute("RestOffset")) == "CFrame" then
			table.insert(parts, part)
		end
	end
	return parts
end

local function step(dt: number)
	if dt <= 0 then
		return
	end
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(SpiderModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local scale = root:GetAttribute("SpiderScale")
		if type(scale) ~= "number" then
			continue
		end
		local state = states[root]
		if state == nil then
			local new: State = {
				parts = {},
				last = root.Position,
				speed = 0,
				clock = 0,
				blend = 0,
				dirty = true,
				connections = {},
			}
			local function mark()
				new.dirty = true
			end
			table.insert(new.connections, root.DescendantAdded:Connect(mark))
			table.insert(new.connections, root.DescendantRemoving:Connect(mark))
			states[root] = new
			state = new
		end
		if state.dirty then
			state.dirty = false
			state.parts = partsOf(root)
		end
		local moved = root.Position - state.last
		state.last = root.Position
		local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / dt
		state.speed += (speed - state.speed) * math.min(1, dt * 8)
		local walking = state.speed > SpiderModel.moveSpeed
		local towards = if walking then 1 else 0
		local change = dt / SpiderModel.blendSeconds
		state.blend = if state.blend < towards
			then math.min(towards, state.blend + change)
			else math.max(towards, state.blend - change)
		if state.blend > 0 then
			local pace = math.clamp(state.speed / SpiderModel.walkSpeed, 1, SpiderModel.maxPace)
			state.clock += dt * pace
		end
		local phase = root:GetAttribute("SpiderPhase")
		local loop = SpiderModel.loopSeconds
		local share = ((state.clock + (if type(phase) == "number" then phase else 0)) % loop) / loop
		local turnSign = root:GetAttribute("SpiderTurn")
		turnSign = if type(turnSign) == "number" then turnSign else 1
		local blend = state.blend
		local bobOffset = Motion.keys(SpiderModel.bob, share)
		local origin = root.CFrame * CFrame.new(0, bobOffset[2] * scale * blend, 0)
		for _, part in state.parts do
			local rest = part:GetAttribute("RestOffset") :: CFrame
			local hinge = part:GetAttribute("SpiderHinge")
			local leg = SpiderModel.legs[part.Name]
			local frame = origin * rest
			if leg and typeof(hinge) == "Vector3" and blend > 0 then
				local offset, _, turn = Motion.keys(leg.keys, share)
				local lift = Vector3.new(offset[1], offset[2], offset[3]) * scale * blend
				frame = origin
					* CFrame.new(hinge + lift)
					* CFrame.Angles(0, math.rad(turn * blend * turnSign), 0)
					* CFrame.new(-hinge)
					* rest
			end
			table.insert(parts, part)
			table.insert(frames, frame)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Spiders.start()
	CollectionService:GetInstanceRemovedSignal(SpiderModel.tag):Connect(function(root)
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

return Spiders
