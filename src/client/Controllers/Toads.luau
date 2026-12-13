--[[
	Moves and animates the toads' models (tagged ToadModel.tag): every frame
	each model part goes to its place from the toad's root part (which the
	server moves, forward only while a hop is in the air). The normal loop
	is three little hops, then a sit with a tongue flick (the mouth turns
	into a pout while the tongue is out), on the server's clock plus the
	root's `HopPhase`, so the hops line up with the server's moves. When it
	gets a fright (the server sets `FleeStart` and `FleeSeconds` on the
	root) it does its two big leaps instead, then goes back to the loop.

	Moves come from Config/ToadMoves in model space, outermost first;
	`ToadOrigin`, `ToadSigns` and `ToadScale` on the root turn them into
	the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local ToadModel = require(ReplicatedStorage.Shared.Config.ToadModel)
local ToadMoves = require(ReplicatedStorage.Shared.Config.ToadMoves)

local Toads = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #ToadMoves.moves, 1, -1 do
	for _, name in ToadMoves.moves[index].parts do
		movesFor[name] = movesFor[name] or {}
		table.insert(movesFor[name], index)
	end
end

-- Parts can reach the client a few at a time (streaming), so this runs
-- again whenever one arrives; a part missed here would stay behind.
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
	local state: State = { parts = {}, dirty = true, connections = {} }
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

-- Moves a part's pose as a preview pivot does: stretches it by `scale`
-- (per root axis) about `hinge`, turns it `turn` degrees about `axis`
-- through `hinge`, then moves it by `offset`. All in the root's space.
local function move(
	pose: Pose,
	hinge: Vector3,
	offset: Vector3,
	scale: Vector3,
	axis: Vector3,
	turn: number
)
	local cf = pose.cf
	if scale ~= Vector3.one then
		local position = hinge + (cf.Position - hinge) * scale
		local function along(a: Vector3): number
			return (cf:VectorToWorldSpace(a) * scale).Magnitude
		end
		pose.size *= Vector3.new(along(Vector3.xAxis), along(Vector3.yAxis), along(Vector3.zAxis))
		cf = cf.Rotation + position
	end
	if turn ~= 0 then
		cf = CFrame.new(hinge)
			* CFrame.fromAxisAngle(axis, math.rad(turn))
			* CFrame.new(-hinge)
			* cf
	end
	pose.cf = cf + offset
end

local function step()
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(ToadModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("ToadOrigin")
		local signs = root:GetAttribute("ToadSigns")
		local scale = root:GetAttribute("ToadScale")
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

		-- Where in the normal loop it is, and in the flee (nil when not fleeing).
		local phase = root:GetAttribute("HopPhase")
		local loop = (
			(now + (if type(phase) == "number" then phase else 0)) % ToadMoves.loopSeconds
		) / ToadMoves.loopSeconds
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local flee: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			local elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				flee = elapsed / seconds
			end
		end

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
				opacity = if ToadModel.hiddenAtRest[part.Name] then 0 else 1,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = ToadMoves.moves[index]
				local share
				if m.event == "flee" then
					share = flee
				elseif not (flee and m.still) then
					share = loop
				end
				if share then
					local offset, sc, turn, opacity = Motion.keys(m.keys, share)
					-- A turn about a model axis turns the other way when the
					-- import flipped one of the other two axes.
					local a = vec(m.axis)
					local flips = (if a.X ~= 0 then signs.Y * signs.Z else 1)
						* (if a.Y ~= 0 then signs.X * signs.Z else 1)
						* (if a.Z ~= 0 then signs.X * signs.Y else 1)
					move(
						pose,
						origin + vec(m.hinge) * signs * scale,
						vec(offset) * signs * scale,
						vec(sc),
						a,
						turn * flips
					)
					if #m.keys[1] > 4 then
						pose.opacity = opacity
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

function Toads.start()
	CollectionService:GetInstanceRemovedSignal(ToadModel.tag):Connect(function(root)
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

return Toads
