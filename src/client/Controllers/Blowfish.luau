--[[
	Moves and animates the blowfish models (tagged BlowfishModel.tag):
	every frame each model part goes to its place from the fish's root part
	(which the server moves, up and down too). The tail sweeps and the side
	fins paddle. When it gets a fright (the server sets `FleeStart` and
	`FleeSeconds` on the root) it puffs into the spiky ball, its eyes, fins
	and pout riding out to the ball's skin, and shrinks back at the end.
	Out of the water (`Stranded` on the root) it wriggles: the whole fish
	turns side to side and the tail and fins go faster.

	Moves come from Config/BlowfishMoves in model space, outermost first;
	`BlowfishOrigin`, `BlowfishSigns` and `BlowfishScale` on the root turn
	them into the root's space.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlowfishModel = require(ReplicatedStorage.Shared.Config.BlowfishModel)
local BlowfishMoves = require(ReplicatedStorage.Shared.Config.BlowfishMoves)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Blowfish = {}

type State = {
	parts: { BasePart },
	dirty: boolean,
	connections: { RBXScriptConnection },
	-- The tail and fins' own clock (seconds), so they can go faster on
	-- land without jumping.
	clock: number,
	-- The wriggle's own clock (seconds on land).
	wriggle: number,
}

type Pose = { cf: CFrame, size: Vector3, opacity: number }

local states: { [BasePart]: State } = {}

-- Which moves turn each part, by name, inner moves first (the preview
-- nests later moves inside earlier ones, so they move the part first).
local movesFor: { [string]: { number } } = {}
for index = #BlowfishMoves.moves, 1, -1 do
	for _, name in BlowfishMoves.moves[index].parts do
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
	local state: State =
		{ parts = {}, dirty = true, connections = {}, clock = math.random() * 10, wriggle = 0 }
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

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(BlowfishModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local origin = root:GetAttribute("BlowfishOrigin")
		local signs = root:GetAttribute("BlowfishSigns")
		local scale = root:GetAttribute("BlowfishScale")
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

		local stranded = root:GetAttribute("Stranded") == true
		state.clock += dt * (if stranded then BlowfishModel.wriggleFlapRate else 1)
		state.wriggle = if stranded then state.wriggle + dt else 0
		local loop = (state.clock % BlowfishMoves.loopSeconds) / BlowfishMoves.loopSeconds
		local start = root:GetAttribute("FleeStart")
		local seconds = root:GetAttribute("FleeSeconds")
		local flee: number? = nil
		if type(start) == "number" and type(seconds) == "number" and seconds > 0 then
			local elapsed = now - start
			if elapsed >= 0 and elapsed < seconds then
				flee = elapsed / seconds
			end
		end
		-- On land the whole fish turns side to side about its middle.
		local wriggleTurn = if stranded
			then BlowfishModel.wriggleTurn * math.sin(
				2 * math.pi * BlowfishModel.wriggleRate * state.wriggle
			)
			else 0
		local m = BlowfishMoves.middle
		local middle = origin + vec(m) * signs * scale

		for _, part in state.parts do
			local pose: Pose = {
				cf = part:GetAttribute("RestOffset") :: CFrame,
				size = part:GetAttribute("RestSize") :: Vector3,
				opacity = if BlowfishMoves.hiddenAtRest[part.Name] then 0 else 1,
			}
			for _, index in movesFor[part.Name] or {} do
				local mv = BlowfishMoves.moves[index]
				local share = if mv.event == "flee" then flee else loop
				if share then
					local offset, sc, turn, opacity = Motion.keys(mv.keys, share, mv.linear)
					-- A turn about a model axis turns the other way when the
					-- import flipped one of the other two axes.
					local a = vec(mv.axis)
					local flips = (if a.X ~= 0 then signs.Y * signs.Z else 1)
						* (if a.Y ~= 0 then signs.X * signs.Z else 1)
						* (if a.Z ~= 0 then signs.X * signs.Y else 1)
					move(
						pose,
						origin + vec(mv.hinge) * signs * scale,
						vec(offset) * signs * scale,
						vec(sc),
						a,
						turn * flips
					)
					if #mv.keys[1] > 4 then
						pose.opacity = opacity
					end
				end
			end
			if wriggleTurn ~= 0 then
				move(pose, middle, Vector3.zero, Vector3.one, Vector3.yAxis, wriggleTurn)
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

function Blowfish.start()
	CollectionService:GetInstanceRemovedSignal(BlowfishModel.tag):Connect(function(root)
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

return Blowfish
