--[[
	Moves and animates the chameleons' models (tagged ChameleonModel.tag):
	every frame each model part goes to its place from the chameleon's root
	part (which sits on a perch; the server turns it to face a plant). The
	normal loop rocks it side to side, then forward and back, on the
	server's clock plus the root's `ChameleonPhase`. When it gets a fright
	(the server sets `FleeStart` and `FleeSeconds` on the root) the rocking
	stops, it turns orange with red bands (ChameleonMoves.fleeColours), its
	jaw drops and the tongue shoots out once and back, then it fades back
	to green. The tongue (`hidden` moves) only shows during the flee.

	Moves come from Config/ChameleonMoves in model space, outermost first;
	`ChameleonOrigin`, `ChameleonSigns` and `ChameleonScale` on the root
	turn them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local ChameleonModel = require(ReplicatedStorage.Shared.Config.ChameleonModel)
local ChameleonMoves = require(ReplicatedStorage.Shared.Config.ChameleonMoves)

local Chameleons = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

local states: { [BasePart]: State } = {}

-- Each part's normal colour, and its flee colour (if it changes).
local function colour(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end
local normalColour: { [string]: Color3 } = {}
for name, c in ChameleonModel.colours do
	normalColour[name] = colour(c)
end
local fleeColour: { [string]: Color3 } = {}
for name, c in ChameleonMoves.fleeColours do
	fleeColour[name] = colour(c)
end

-- Share of the flee colours at `share` of the flee (eased between keys).
local function fleeColourShare(share: number): number
	local keys = ChameleonMoves.fleeColourKeys
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if share <= b[1] then
			local f = if b[1] > a[1] then math.clamp((share - a[1]) / (b[1] - a[1]), 0, 1) else 1
			f = f * f * (3 - 2 * f)
			return a[2] + (b[2] - a[2]) * f
		end
	end
	return keys[#keys][2]
end

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #ChameleonMoves.moves, 1, -1 do
	for _, name in ChameleonMoves.moves[index].parts do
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
	for _, root in CollectionService:GetTagged(ChameleonModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("ChameleonOrigin")
		local signs = root:GetAttribute("ChameleonSigns")
		local scale = root:GetAttribute("ChameleonScale")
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
		local phase = root:GetAttribute("ChameleonPhase")
		local loop = (
			(now + (if type(phase) == "number" then phase else 0)) % ChameleonMoves.loopSeconds
		) / ChameleonMoves.loopSeconds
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
				opacity = 1,
			}
			for _, index in movesFor[part.Name] or {} do
				local m = ChameleonMoves.moves[index]
				local share
				if m.event == "flee" then
					share = flee
					if flee == nil and m.hidden then
						-- The tongue: only out during the flee.
						pose.opacity = 0
					end
				elseif not (flee and m.still) then
					share = loop
				end
				if share then
					local offset, sc, turn = Motion.keys(m.keys, share, m.linear)
					-- The axis goes over to the root's space like a point;
					-- a mirrored import (an odd number of flipped axes)
					-- turns the other way.
					move(
						pose,
						origin + vec(m.hinge) * signs * scale,
						vec(offset) * signs * scale,
						vec(sc),
						vec(m.axis) * signs,
						turn * signs.X * signs.Y * signs.Z
					)
				end
			end
			if part.Size ~= pose.size then
				part.Size = pose.size
			end
			local transparency = 1 - pose.opacity
			if part.Transparency ~= transparency then
				part.Transparency = transparency
			end
			local to = fleeColour[part.Name]
			local base = normalColour[part.Name]
			if to and base then
				local tint = if flee then base:Lerp(to, fleeColourShare(flee)) else base
				if part.Color ~= tint then
					part.Color = tint
				end
			end
			table.insert(parts, part)
			table.insert(frames, root.CFrame * pose.cf)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Chameleons.start()
	CollectionService:GetInstanceRemovedSignal(ChameleonModel.tag):Connect(function(root)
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

return Chameleons
