--[[
	Moves and animates the snails' models (tagged SnailModel.tag): every
	frame each model part goes to its place from the snail's root part
	(which the server moves). While the snail moves its body stretches and
	its stalks shorten and grow (the crawl). When it gets a fright (the
	server sets `FleeStart` and `FleeSeconds` on the root) the body pulls
	into the shell, which drops onto the ground and shakes, with the eyes
	in a black hole, then the body comes back out.

	Moves come from Config/SnailModel in model space; `SnailOrigin`,
	`SnailSigns` and `SnailScale` on the root turn them into the root's
	space. Stretching a part changes its Size along its own axes, so it
	works when the import left part frames turned by quarter turns.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SnailModel = require(ReplicatedStorage.Shared.Config.SnailModel)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Snails = {}

type State = {
	parts: { BasePart },
	last: Vector3,
	speed: number,
	clock: number,
	blend: number,
	dirty: boolean,
	connections: { RBXScriptConnection },
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

local states: { [BasePart]: State } = {}

local function collect(state: State, root: BasePart)
	state.dirty = false
	state.parts = {}
	for _, part in root:GetDescendants() do
		if
			part:IsA("BasePart")
			and typeof(part:GetAttribute("RestOffset")) == "CFrame"
			and typeof(part:GetAttribute("RestSize")) == "Vector3"
		then
			table.insert(state.parts, part)
		end
	end
end

local function newState(root: BasePart): State
	local state: State = {
		parts = {},
		last = root.Position,
		speed = 0,
		clock = 0,
		blend = 0,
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

local function vec(v: { number }): Vector3
	return Vector3.new(v[1], v[2], v[3])
end

-- Stretches, moves and turns a part's pose: `scale` (per root axis) about
-- `hinge`, then `turn` degrees about the root's z axis through `hinge`,
-- then `offset`. All in the root's space.
local function move(pose: Pose, hinge: Vector3, offset: Vector3, scale: Vector3, turn: number)
	local cf = pose.cf
	if scale ~= Vector3.one then
		local position = hinge + (cf.Position - hinge) * scale
		local function along(axis: Vector3): number
			return (cf:VectorToWorldSpace(axis) * scale).Magnitude
		end
		pose.size *= Vector3.new(along(Vector3.xAxis), along(Vector3.yAxis), along(Vector3.zAxis))
		cf = cf.Rotation + position
	end
	if turn ~= 0 then
		cf = CFrame.new(hinge) * CFrame.Angles(0, 0, math.rad(turn)) * CFrame.new(-hinge) * cf
	end
	pose.cf = cf + offset
end

local function step(dt: number)
	if dt <= 0 then
		return
	end
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(SnailModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("SnailOrigin")
		local signs = root:GetAttribute("SnailSigns")
		local scale = root:GetAttribute("SnailScale")
		if typeof(origin) ~= "Vector3" or typeof(signs) ~= "Vector3" or type(scale) ~= "number" then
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
		local function point(v: { number }): Vector3
			return origin + vec(v) * signs * scale
		end
		local function shift(v: { number }): Vector3
			return vec(v) * signs * scale
		end
		local turnSign = signs.X * signs.Z

		-- Crawl while moving, easing in and out.
		local moved = root.Position - state.last
		state.last = root.Position
		local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / dt
		state.speed += (speed - state.speed) * math.min(1, dt * 8)
		local towards = if state.speed > SnailModel.moveSpeed then 1 else 0
		local change = dt / SnailModel.blendSeconds
		state.blend = if state.blend < towards
			then math.min(towards, state.blend + change)
			else math.max(towards, state.blend - change)
		if state.blend > 0 then
			state.clock += dt
		end
		local phase = root:GetAttribute("SnailPhase")
		local loop = SnailModel.loopSeconds
		local crawlShare = ((state.clock + (if type(phase) == "number" then phase else 0)) % loop)
			/ loop

		-- The fright, as a share of its length (nil when not frightened).
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local fright: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			local elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				fright = elapsed / seconds
			end
		end

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
				opacity = if SnailModel.hiddenAtRest[part.Name] then 0 else 1,
			}
			if fright then
				if SnailModel.pullParts[part.Name] then
					local _, sc, _, opacity = Motion.keys(SnailModel.pull, fright)
					move(pose, point(SnailModel.pullHinge), Vector3.zero, vec(sc), 0)
					pose.opacity = opacity
				elseif SnailModel.hiddenAtRest[part.Name] then
					local _, _, _, opacity = Motion.keys(SnailModel.hole, fright)
					pose.opacity = opacity
				end
				local _, _, turn = Motion.keys(SnailModel.shake, fright)
				move(pose, point(SnailModel.shakeHinge), Vector3.zero, Vector3.one, turn * turnSign)
				local offset = Motion.keys(SnailModel.drop, fright)
				move(pose, Vector3.zero, shift(offset), Vector3.one, 0)
			end
			if state.blend > 0 then
				-- Inner moves first, as the preview nests them.
				for i = #SnailModel.crawl, 1, -1 do
					local crawl = SnailModel.crawl[i]
					if table.find(crawl.parts, part.Name) then
						local offset, sc = Motion.keys(crawl.keys, crawlShare)
						local b = state.blend
						local blended = Vector3.one + (vec(sc) - Vector3.one) * b
						move(pose, point(crawl.hinge), shift(offset) * b, blended, 0)
					end
				end
			end
			if part.Size ~= pose.size then
				part.Size = pose.size
			end
			local transparency = 1 - pose.opacity
			if part.Transparency ~= transparency then
				part.Transparency = transparency
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Snails.start()
	CollectionService:GetInstanceRemovedSignal(SnailModel.tag):Connect(function(root)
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

return Snails
