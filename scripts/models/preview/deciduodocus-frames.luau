--[[
	Prints the Deciduodocus's own motion (Rules/DeciduodocusMotion) as JSON for
	tree-game.py.

	Usage: lune run scripts/models/preview/deciduodocus-frames.luau change|vanish TIME,TIME,...
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Config = require("../../../src/shared/Config/Deciduodocus")
local Model = require("../../../src/shared/Config/DeciduodocusModel")
local Old = require("../../../src/shared/Config/SnaposaurusModel")
local Deciduodocus = require("../../../src/shared/Rules/DeciduodocusMotion")
local Motion = require("../../../src/shared/Rules/SeedlingMotion")

local film = process.args[1] or "change"
local sim = Deciduodocus.new(Motion, Config, Model, Old)

local function round(v: number): number
	return math.round(v * 10000) / 10000
end

local function list(v: vector): { number }
	return { round(v.x), round(v.y), round(v.z) }
end

local function flat(bones: any): any
	if bones == nil then
		return nil
	end
	local out = {}
	for name, f in bones do
		local row = {}
		for _, v in { f.p, f.x, f.y, f.z } do
			for _, n in list(v) do
				table.insert(row, n)
			end
		end
		out[name] = row
	end
	return out
end

local frames = {}
for word in string.gmatch(process.args[2] or "0", "[^,]+") do
	local t = assert(tonumber(word), "times are numbers")
	local s = if film == "change" then Deciduodocus.change(sim, t) else Deciduodocus.vanish(sim, t)
	local eye, aim = vector.create(0, 12, -52), vector.create(0, 9.4, 0)
	if film == "change" then
		eye, aim = Deciduodocus.camera(sim, t, s.face)
	end
	s.tree, s.was = flat(s.tree), flat(s.was)
	s.heart.at = list(s.heart.at)
	s.eyes.at = { list(s.eyes.at[1]), list(s.eyes.at[2]) }
	s.face = nil
	s.eye, s.aim = list(eye), list(aim)
	table.insert(frames, s)
end
stdio.write(serde.encode("json", frames))
