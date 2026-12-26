--[[
	Studio's import leaves out bones that move no part of the mesh (build 30:
	Budteryx's head bone went missing, so level 2 kept the placeholder). This
	reads each plant's .glb and checks that the game doesn't need such a bone.
]]

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Budteryx = require("../src/shared/Config/Budteryx")
local BudteryxModel = require("../src/shared/Config/BudteryxModel")
local Bushiraptor = require("../src/shared/Config/Bushiraptor")
local BushiraptorModel = require("../src/shared/Config/BushiraptorModel")
local Deciduodocus = require("../src/shared/Config/Deciduodocus")
local DeciduodocusModel = require("../src/shared/Config/DeciduodocusModel")
local Rig = require("../src/shared/Rules/Rig")
local Seedling = require("../src/shared/Config/Seedling")
local Saplodocus = require("../src/shared/Config/Saplodocus")
local SaplodocusModel = require("../src/shared/Config/SaplodocusModel")
local Shrubosaurus = require("../src/shared/Config/Shrubosaurus")
local ShrubosaurusModel = require("../src/shared/Config/ShrubosaurusModel")
local Snaposaurus = require("../src/shared/Config/Snaposaurus")
local SnaposaurusModel = require("../src/shared/Config/SnaposaurusModel")
local SeedlingModel = require("../src/shared/Config/SeedlingModel")

local U16 = 5123

-- The names of the bones that Studio keeps: those that move some vertex.
local function keptBones(path: string): { [string]: boolean }
	local file = buffer.fromstring(fs.readFile(path))
	local length = buffer.readu32(file, 12)
	local info = serde.decode("json", buffer.readstring(file, 20, length))
	local data = 20 + length + 8
	-- Where an accessor starts and how far apart its rows are.
	local function rows(index: number, size: number): (number, number)
		local accessor = info.accessors[index + 1]
		local view = info.bufferViews[accessor.bufferView + 1]
		return data + (view.byteOffset or 0) + (accessor.byteOffset or 0), view.byteStride or size
	end
	local kept = {}
	local joints = info.skins[1].joints
	for _, mesh in info.meshes do
		for _, primitive in mesh.primitives do
			local at = primitive.attributes
			local accessor = info.accessors[at.JOINTS_0 + 1]
			assert(accessor.componentType == U16, "bones are numbered in 16 bits")
			local jointAt, jointStep = rows(at.JOINTS_0, 8)
			local weightAt, weightStep = rows(at.WEIGHTS_0, 16)
			for i = 0, accessor.count - 1 do
				for k = 0, 3 do
					if buffer.readf32(file, weightAt + i * weightStep + k * 4) > 0 then
						local joint = buffer.readu16(file, jointAt + i * jointStep + k * 2)
						kept[info.nodes[joints[joint + 1] + 1].name] = true
					end
				end
			end
		end
	end
	return kept
end

return function(t)
	for _, look in
		{
			{ config = Seedling, model = SeedlingModel },
			{ config = Budteryx, model = BudteryxModel },
			{ config = Saplodocus, model = SaplodocusModel },
			{ config = Shrubosaurus, model = ShrubosaurusModel },
			{ config = Bushiraptor, model = BushiraptorModel },
			{ config = Snaposaurus, model = SnaposaurusModel },
			{ config = Deciduodocus, model = DeciduodocusModel },
		}
	do
		local config, rest = look.config, look.model.rest
		t.test(`{config.model}: Studio keeps the bones the game measures it by`, function()
			local kept = keptBones(`models/plants/{config.model}.glb`)
			for _, name in { "LegR1", "LegL1", config.topBone } do
				t.expect(kept[config.bonePrefix .. name], `Studio leaves out {name}`)
			end
			-- "Root" holds the others, so it stays.
			for name in rest do
				local out = kept[config.bonePrefix .. name] == nil and name ~= "Root"
				t.expectEqual(table.find(config.unskinned, name) ~= nil, out)
			end
		end)

		t.test(`{config.model}: it stands straight, measured by those bones`, function()
			local function place(name)
				local r = rest[name]
				return vector.create(r[1], r[2], r[3])
			end
			local found = Rig.solve(
				place("LegR1"),
				place("LegL1"),
				place(config.topBone),
				rest.LegR1[1],
				rest.LegR1[2],
				rest[config.topBone][2],
				rest.LegR1[3],
				rest[config.topBone][3]
			)
			assert(found, "the bones don't fit")
			t.expect(math.abs(found.scale - 1) < 1e-4)
			t.expect(vector.magnitude(found.origin) < 1e-4)
			t.expect(vector.magnitude(found.y - vector.create(0, 1, 0)) < 1e-4)
			t.expect(vector.magnitude(found.x - vector.create(1, 0, 0)) < 1e-4)
		end)
	end

	t.test(
		"Rig: finds a model again that was scaled, turned and moved, from a bone that leans back",
		function()
			local x, y = vector.create(0.6, 0, 0.8), vector.create(0.48, 0.8, -0.36)
			local z = vector.cross(x, y)
			local at, size = vector.create(5, -3, 9), 2.5
			local function place(p: { number })
				return at + (x * p[1] + y * p[2] + z * p[3]) * size
			end
			local found = Rig.solve(
				place({ 1, 6.9, 0.6 }),
				place({ -1, 6.9, 0.6 }),
				place({ 0, 12.6, 6.4 }),
				1,
				6.9,
				12.6,
				0.6,
				6.4
			)
			assert(found, "the bones don't fit")
			t.expect(math.abs(found.scale - size) < 1e-4)
			t.expect(vector.magnitude(found.origin - at) < 1e-3)
			t.expect(vector.magnitude(found.y - y) < 1e-4)
			t.expect(vector.magnitude(found.z - z) < 1e-4)
		end
	)
end
