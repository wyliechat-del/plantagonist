local Map = require("../src/shared/Config/Map")
local Plants = require("../src/shared/Config/Plants")
local LogFit = require("../src/shared/Rules/LogFit")
local Motion = require("../src/shared/Rules/SeedlingMotion")

local v3 = vector.create
local DT = 1 / 60
local forest = Map.Forest
local fit = forest.logFit
local log = LogFit.sizes(forest, forest.logs[1])

local LOOKS = {
	{
		name = "Seedling",
		config = require("../src/shared/Config/Seedling"),
		model = require("../src/shared/Config/SeedlingModel"),
	},
	{
		name = "Budteryx",
		config = require("../src/shared/Config/Budteryx"),
		model = require("../src/shared/Config/BudteryxModel"),
		rules = require("../src/shared/Rules/BudteryxMotion"),
	},
	{
		name = "Saplodocus",
		config = require("../src/shared/Config/Saplodocus"),
		model = require("../src/shared/Config/SaplodocusModel"),
		rules = require("../src/shared/Rules/SaplodocusMotion"),
	},
} :: { any }

-- The bones of a look after a second of standing, running or being in the air.
local function pose(look: any, speed: number, inAir: boolean)
	local rules, state, poses = look.rules, Motion.newState(), nil
	local sim = if rules then rules.new(Motion, look.config, look.model) else Motion.new(look.model)
	for _ = 1, 90 do
		if rules then
			local c = rules.game(
				Motion,
				look.config,
				state,
				DT,
				speed,
				1,
				inAir,
				0,
				nil,
				if inAir then 3 else 0
			)
			poses = rules.step(sim, c, DT, true, nil)
		else
			local c = Motion.game(look.config, state, DT, speed, 1, inAir, 0, nil)
			poses = Motion.step(sim, c, DT, true, nil)
		end
	end
	return poses
end

-- Fits a look at `feet` (along, up, across), turned `turn` degrees, and
-- returns where each of its bones is in the log.
local function fitted(look: any, level: number, poses: any, feet: vector, turn: number)
	local scale = Plants.scaleByLevel[level]
	local units = scale * look.config.studsPerUnit
	local a = math.rad(turn)
	local x = v3(math.cos(a), 0, math.sin(a)) * units
	local z = v3(-math.sin(a), 0, math.cos(a)) * units
	local y = v3(0, units, 0)
	LogFit.fit(
		log,
		poses,
		feet,
		x,
		y,
		z,
		fit.headGap * scale,
		fit.leafGap * scale,
		look.model.count.neck
	)
	local places = {}
	for name, p in poses do
		places[name] = feet + x * p.p.x + y * p.p.y + z * p.p.z
	end
	return places
end

local function isLoose(name: string): boolean
	for _, prefix in { "Head", "Petal", "Bud", "Leaf", "Arm", "Tail", "Chest", "Hand" } do
		if string.sub(name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

return function(t)
	t.test("the log's roof is as round as LogFit takes it to be", function()
		t.expectEqual(forest.logClearance - forest.logWallHeight, forest.logInnerWidth / 2)
	end)

	t.test("in a log, heads, petals, arms and tails stay in the hollow", function()
		for level, look in LOOKS do
			for _, how in { { 0, false }, { 14, false }, { 6, true } } do
				for _, across in { 0, 1.5, -2.8 } do
					for _, turn in { 0, 90, 200 } do
						local up = if how[2] then 6 else 0
						local poses = pose(look, how[1] :: number, how[2] :: boolean)
						local places = fitted(look, level, poses, v3(2, up, across), turn)
						for name, p in places do
							if isLoose(name) then
								local gone = vector.magnitude(LogFit.clear(log, p, 0, true) - p)
								t.expect(gone < 0.01, `{look.name} {name} is {gone} in the wood`)
							end
						end
					end
				end
			end
		end
	end)

	t.test("beside a log, nothing goes into its side", function()
		local side = log.half + log.thickness
		for level, look in LOOKS do
			local poses = pose(look, 0, false)
			-- Facing it, as close as its body gets.
			local feet = v3(0, 0, side + Plants.scaleByLevel[level])
			for name, p in fitted(look, level, poses, feet, 0) do
				if isLoose(name) then
					local gone = vector.magnitude(LogFit.clear(log, p, 0, false) - p)
					t.expect(gone < 0.01, `{look.name} {name} is {gone} in the wood`)
				end
			end
		end
	end)

	t.test("in the open middle of a log a small plant isn't changed", function()
		local look = LOOKS[1]
		local before, after = pose(look, 0, false), pose(look, 0, false)
		fitted(look, 1, after, v3(0, 0, 0), 0)
		for name, p in before do
			t.expect(vector.magnitude(p.p - after[name].p) < 1e-6, name)
		end
	end)

	t.test("no two bones share a frame, so none is moved twice", function()
		for _, look in LOOKS do
			local seen = {}
			for name, p in pose(look, 0, false) do
				t.expect(seen[p] == nil, `{look.name} {name} is also {seen[p]}`)
				seen[p] = name
			end
		end
	end)

	t.test("going out of the end is smooth", function()
		local last
		for along = log.length - 2, log.length + 6, 0.05 do
			local q = LogFit.clear(log, v3(along, 11, 1), 1, true)
			if last then
				t.expect(vector.magnitude(q - last) < 0.2, `a jump at {along}`)
			end
			last = q
		end
		t.expect((last :: vector).y == 11, "free once outside")
	end)
end
