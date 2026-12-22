local FishSchool = require("../src/shared/Rules/FishSchool")
local RiverFish = require("../src/shared/Config/RiverFish")
local Map = require("../src/shared/Config/Map")

local function seeded(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

local function newSchool(index: number, seed: number)
	local line = FishSchool.line(Map.River.centreLine)
	local stretch = RiverFish.schools[index]
	local halfWidth = Map.River.width / 2 - RiverFish.bankMargin
	return FishSchool.new(RiverFish, line, stretch.from, stretch.to, halfWidth, seeded(seed)), line
end

return function(t)
	t.test("angles wrap the short way round", function()
		t.expect(math.abs(FishSchool.angleTo(math.rad(170), math.rad(-170)) - math.rad(20)) < 1e-9)
		t.expect(math.abs(FishSchool.turnTowards(0, 1, 0.25) - 0.25) < 1e-9)
	end)

	t.test("project undoes pointAt", function()
		local line = FishSchool.line(Map.River.centreLine)
		for _, case in { { 50, 5 }, { 200, -9 }, { 400, 12 } } do
			local x, z = FishSchool.pointAt(line, case[1], case[2])
			local along, across = FishSchool.project(line, x, z)
			t.expect(math.abs(along - case[1]) < 1e-6, `along {along} for {case[1]}`)
			t.expect(math.abs(across - case[2]) < 1e-6, `across {across} for {case[2]}`)
		end
	end)

	t.test("the fish shape splits into right triangles that cover it", function()
		for _, corners in RiverFish.triangles do
			local p = RiverFish.points[corners[1]]
			local q = RiverFish.points[corners[2]]
			local r = RiverFish.points[corners[3]]
			local whole = math.abs((q[1] - p[1]) * (r[2] - p[2]) - (r[1] - p[1]) * (q[2] - p[2]))
				/ 2
			local sum = 0
			for _, tri in FishSchool.rightTriangles(p, q, r) do
				local a, b, c = tri[1], tri[2], tri[3]
				local dot = (b[1] - a[1]) * (c[1] - a[1]) + (b[2] - a[2]) * (c[2] - a[2])
				t.expect(math.abs(dot) < 1e-9, "right angle at the first corner")
				sum += math.abs((b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2])) / 2
			end
			t.expect(math.abs(sum - whole) < 1e-9, "halves add up to the triangle")
		end
	end)

	t.test("schools stay in the water, on their stretch, and together", function()
		for index = 1, #RiverFish.schools do
			local school, line = newSchool(index, 7 + index)
			local random = seeded(99 + index)
			local stretch = RiverFish.schools[index]
			local worstAcross, worstSpread, closeCount, samples = 0, 0, 0, 0
			for frame = 1, 60 * 180 do
				FishSchool.step(school, RiverFish, 1 / 60, random)
				if frame % 30 == 0 then
					local lead = school.fish[1]
					for i, fish in school.fish do
						local along, across = FishSchool.project(line, fish.x, fish.z)
						worstAcross = math.max(worstAcross, math.abs(across))
						t.expect(
							along > stretch.from - 8 and along < stretch.to + 8,
							`fish {i} left its stretch at {along}`
						)
						worstSpread = math.max(
							worstSpread,
							math.sqrt((fish.x - lead.x) ^ 2 + (fish.z - lead.z) ^ 2)
						)
						for j = i + 1, #school.fish do
							local other = school.fish[j]
							samples += 1
							if math.sqrt((fish.x - other.x) ^ 2 + (fish.z - other.z) ^ 2) < 0.3 then
								closeCount += 1
							end
						end
					end
				end
			end
			t.expect(
				worstAcross < Map.River.width / 2 - 2,
				`a fish came within 2 of the bank ({worstAcross})`
			)
			t.expect(worstSpread < 15 * 1.5, `school spread to {worstSpread}`)
			t.expect(closeCount / samples < 0.02, `fish too close {closeCount} of {samples}`)
		end
	end)

	t.test("followers turn after the lead, not all at once", function()
		local school = newSchool(1, 3)
		local random = seeded(5)
		-- Swim until the whole school faces the lead's way.
		local function aligned(): boolean
			for _, fish in school.fish do
				if
					math.abs(FishSchool.angleTo(school.fish[1].heading, fish.heading))
					> math.rad(30)
				then
					return false
				end
			end
			return true
		end
		local frames = 0
		repeat
			FishSchool.step(school, RiverFish, 1 / 60, random)
			frames += 1
		until frames >= 60 * 5 and aligned() or frames > 60 * 60
		t.expect(aligned(), "the school lined up")
		-- Force a sharp turn: put the target behind the lead.
		local lead = school.fish[1]
		school.targetX = lead.x - math.cos(lead.heading) * 20
		school.targetZ = lead.z - math.sin(lead.heading) * 20
		school.retarget = 5
		-- A fish has turned once it faces within 60 degrees of the way back.
		local back = lead.heading + math.pi
		local turnedAt = {}
		-- (3 s: the school is 1.5 times wider at the same speed since 27H.)
		for frame = 1, 60 * 3 do
			FishSchool.step(school, RiverFish, 1 / 60, random)
			for i, fish in school.fish do
				if
					not turnedAt[i]
					and math.abs(FishSchool.angleTo(back, fish.heading)) < math.rad(60)
				then
					turnedAt[i] = frame
				end
			end
		end
		t.expect(turnedAt[1] ~= nil, "the lead turned")
		-- Followers turn faster than the lead, so one may finish just
		-- before it, but the school as a whole turns after it.
		local first, last, sum = math.huge, 0, 0
		for i = 2, #school.fish do
			t.expect(turnedAt[i] ~= nil, `follower {i} turned`)
			t.expect(
				(turnedAt[i] or 0) > turnedAt[1] - 6,
				`follower {i} turned well before the lead`
			)
			first = math.min(first, turnedAt[i] or 0)
			last = math.max(last, turnedAt[i] or 0)
			sum += turnedAt[i] or 0
		end
		t.expect(sum / (#school.fish - 1) > turnedAt[1], "on average followers turn after the lead")
		t.expect(last - first >= 6, "turns spread over at least a tenth of a second")
	end)

	t.test("outer fish swim further from the school's middle than the rest", function()
		local school = newSchool(1, 21)
		local random = seeded(22)
		local outerSum, outerCount, innerSum, innerCount = 0, 0, 0, 0
		for frame = 1, 60 * 120 do
			FishSchool.step(school, RiverFish, 1 / 60, random)
			if frame % 30 == 0 then
				local mx, mz = 0, 0
				for _, fish in school.fish do
					mx += fish.x / #school.fish
					mz += fish.z / #school.fish
				end
				for i = 2, #school.fish do
					local fish = school.fish[i]
					local d = math.sqrt((fish.x - mx) ^ 2 + (fish.z - mz) ^ 2)
					if fish.outer then
						outerSum += d
						outerCount += 1
					else
						innerSum += d
						innerCount += 1
					end
				end
			end
		end
		t.expectEqual(
			outerCount / (outerCount + innerCount),
			RiverFish.outerFish / (RiverFish.perSchool - 1)
		)
		t.expect(outerSum / outerCount > 1.3 * innerSum / innerCount, "outer fish are further out")
	end)
end
