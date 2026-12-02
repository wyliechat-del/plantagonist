--[[
	The rain cloud model (scripts/models/build_cloud.py, imported by Wylie
	into ServerStorage as `model`). Copied from models/creatures/RainCloud.json:
	each part's colour, the part whose middle (`bodyCentre`, in the model's
	own space) places it, and its moves. Each move belongs to an event
	(`rainWarning`: the puffs fly in and join while the shadow shrinks;
	`rainEnd`: they shrink and fade) lasting `eventSeconds`, and moves
	`parts` about `hinge` by keyframes: { share of the event, offset
	{ x, y, z }, scale { x, y, z }, turn (degrees about up), opacity? }.
]]

local RainCloudModel = {}

RainCloudModel.model = "RainCloud"
RainCloudModel.body = "Blob1"
RainCloudModel.bodyCentre = table.freeze({ -2.401, -0.463, -4.5 })
-- The model's ring of puffs is tipped up (about 45 degrees, back to
-- front). When `flatten` is on the game turns the whole cloud so the ring
-- lies flat (build 19).
RainCloudModel.flatten = true
-- Parts only for the preview pictures; the game removes them.
RainCloudModel.previewOnly = table.freeze({ "PreviewShadow" })
RainCloudModel.colours = table.freeze({
	Blob1 = table.freeze({ 167, 171, 174 }),
	BlobRim1 = table.freeze({ 0, 0, 0 }),
	Blob2 = table.freeze({ 111, 112, 111 }),
	BlobRim2 = table.freeze({ 0, 0, 0 }),
	Blob3 = table.freeze({ 167, 171, 174 }),
	BlobRim3 = table.freeze({ 0, 0, 0 }),
	Blob4 = table.freeze({ 111, 112, 111 }),
	BlobRim4 = table.freeze({ 0, 0, 0 }),
	Blob5 = table.freeze({ 167, 171, 174 }),
	BlobRim5 = table.freeze({ 0, 0, 0 }),
	Blob6 = table.freeze({ 111, 112, 111 }),
	BlobRim6 = table.freeze({ 0, 0, 0 }),
})
RainCloudModel.eventSeconds = table.freeze({ rainWarning = 10, rainEnd = 1 })
RainCloudModel.moves = table.freeze({
	table.freeze({
		parts = table.freeze({ "Blob1", "BlobRim1" }),
		event = "rainWarning",
		hinge = table.freeze({ -2.5, -1.2, -4.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 2.5, -1.36, -31.5 }), table.freeze({ 0, 0, 0 }), 55 }),
			table.freeze({
				0.08,
				table.freeze({ 2.5, -1.36, -31.5 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				55,
			}),
			table.freeze({
				0.12,
				table.freeze({ 2.5, -1.36, -31.5 }),
				table.freeze({ 1, 1, 1 }),
				55,
			}),
			table.freeze({
				0.4,
				table.freeze({ 1.5, -0.81, -18.9 }),
				table.freeze({ 1, 1, 1 }),
				33,
			}),
			table.freeze({ 0.6, table.freeze({ 1, -0.54, -12.6 }), table.freeze({ 1, 1, 1 }), 22 }),
			table.freeze({ 0.8, table.freeze({ 0.5, -0.27, -6.3 }), table.freeze({ 1, 1, 1 }), 11 }),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob1", "BlobRim1" }),
		event = "rainEnd",
		hinge = table.freeze({ -2.5, -1.2, -4.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.45,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob2", "BlobRim2" }),
		event = "rainWarning",
		hinge = table.freeze({ 7, 0.6, -1.5 }),
		keys = table.freeze({
			table.freeze({
				0,
				table.freeze({ 24.18, -0.75, -16.5 }),
				table.freeze({ 0, 0, 0 }),
				-70,
			}),
			table.freeze({
				0.1,
				table.freeze({ 24.18, -0.75, -16.5 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				-70,
			}),
			table.freeze({
				0.14,
				table.freeze({ 24.18, -0.75, -16.5 }),
				table.freeze({ 1, 1, 1 }),
				-70,
			}),
			table.freeze({
				0.4,
				table.freeze({ 14.51, -0.45, -9.9 }),
				table.freeze({ 1, 1, 1 }),
				-42,
			}),
			table.freeze({
				0.6,
				table.freeze({ 9.67, -0.3, -6.6 }),
				table.freeze({ 1, 1, 1 }),
				-28,
			}),
			table.freeze({
				0.8,
				table.freeze({ 4.84, -0.15, -3.3 }),
				table.freeze({ 1, 1, 1 }),
				-14,
			}),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob2", "BlobRim2" }),
		event = "rainEnd",
		hinge = table.freeze({ 7, 0.6, -1.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0.04, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.49,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob3", "BlobRim3" }),
		event = "rainWarning",
		hinge = table.freeze({ 6.8, 4.2, 1.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 24.38, 2.32, 16.5 }), table.freeze({ 0, 0, 0 }), 40 }),
			table.freeze({
				0.12,
				table.freeze({ 24.38, 2.32, 16.5 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				40,
			}),
			table.freeze({
				0.16,
				table.freeze({ 24.38, 2.32, 16.5 }),
				table.freeze({ 1, 1, 1 }),
				40,
			}),
			table.freeze({ 0.4, table.freeze({ 14.63, 1.39, 9.9 }), table.freeze({ 1, 1, 1 }), 24 }),
			table.freeze({ 0.6, table.freeze({ 9.75, 0.93, 6.6 }), table.freeze({ 1, 1, 1 }), 16 }),
			table.freeze({ 0.8, table.freeze({ 4.88, 0.46, 3.3 }), table.freeze({ 1, 1, 1 }), 8 }),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob3", "BlobRim3" }),
		event = "rainEnd",
		hinge = table.freeze({ 6.8, 4.2, 1.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0.08, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.53,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob4", "BlobRim4" }),
		event = "rainWarning",
		hinge = table.freeze({ 1.5, 7.2, 4.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ -1.5, 2.15, 31.5 }), table.freeze({ 0, 0, 0 }), -50 }),
			table.freeze({
				0.14,
				table.freeze({ -1.5, 2.15, 31.5 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				-50,
			}),
			table.freeze({
				0.18,
				table.freeze({ -1.5, 2.15, 31.5 }),
				table.freeze({ 1, 1, 1 }),
				-50,
			}),
			table.freeze({
				0.4,
				table.freeze({ -0.9, 1.29, 18.9 }),
				table.freeze({ 1, 1, 1 }),
				-30,
			}),
			table.freeze({
				0.6,
				table.freeze({ -0.6, 0.86, 12.6 }),
				table.freeze({ 1, 1, 1 }),
				-20,
			}),
			table.freeze({ 0.8, table.freeze({ -0.3, 0.43, 6.3 }), table.freeze({ 1, 1, 1 }), -10 }),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob4", "BlobRim4" }),
		event = "rainEnd",
		hinge = table.freeze({ 1.5, 7.2, 4.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0.12, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.57,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob5", "BlobRim5" }),
		event = "rainWarning",
		hinge = table.freeze({ -6.2, 4.6, 1.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ -24.98, 1.46, 16.5 }), table.freeze({ 0, 0, 0 }), 75 }),
			table.freeze({
				0.16,
				table.freeze({ -24.98, 1.46, 16.5 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				75,
			}),
			table.freeze({
				0.2,
				table.freeze({ -24.98, 1.46, 16.5 }),
				table.freeze({ 1, 1, 1 }),
				75,
			}),
			table.freeze({
				0.4,
				table.freeze({ -14.99, 0.88, 9.9 }),
				table.freeze({ 1, 1, 1 }),
				45,
			}),
			table.freeze({ 0.6, table.freeze({ -9.99, 0.59, 6.6 }), table.freeze({ 1, 1, 1 }), 30 }),
			table.freeze({ 0.8, table.freeze({ -5, 0.29, 3.3 }), table.freeze({ 1, 1, 1 }), 15 }),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob5", "BlobRim5" }),
		event = "rainEnd",
		hinge = table.freeze({ -6.2, 4.6, 1.5 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0.16, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.61,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob6", "BlobRim6" }),
		event = "rainWarning",
		hinge = table.freeze({ -8, 0.8, -1 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ -23.18, 0.83, -17 }), table.freeze({ 0, 0, 0 }), -35 }),
			table.freeze({
				0.18,
				table.freeze({ -23.18, 0.83, -17 }),
				table.freeze({ 1.15, 1.15, 1.15 }),
				-35,
			}),
			table.freeze({
				0.22,
				table.freeze({ -23.18, 0.83, -17 }),
				table.freeze({ 1, 1, 1 }),
				-35,
			}),
			table.freeze({
				0.4,
				table.freeze({ -13.91, 0.5, -10.2 }),
				table.freeze({ 1, 1, 1 }),
				-21,
			}),
			table.freeze({
				0.6,
				table.freeze({ -9.27, 0.33, -6.8 }),
				table.freeze({ 1, 1, 1 }),
				-14,
			}),
			table.freeze({
				0.8,
				table.freeze({ -4.64, 0.17, -3.4 }),
				table.freeze({ 1, 1, 1 }),
				-7,
			}),
			table.freeze({ 0.92, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0 }),
		}),
	}),
	table.freeze({
		parts = table.freeze({ "Blob6", "BlobRim6" }),
		event = "rainEnd",
		hinge = table.freeze({ -8, 0.8, -1 }),
		keys = table.freeze({
			table.freeze({ 0, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({ 0.2, table.freeze({ 0, 0, 0 }), table.freeze({ 1, 1, 1 }), 0, 1 }),
			table.freeze({
				0.65,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.75, 0.75, 0.75 }),
				0,
				0.25,
			}),
			table.freeze({
				0.85,
				table.freeze({ 0, 0, 0 }),
				table.freeze({ 0.55, 0.55, 0.55 }),
				0,
				0,
			}),
			table.freeze({ 1, table.freeze({ 0, 0, 0 }), table.freeze({ 0.5, 0.5, 0.5 }), 0, 0 }),
		}),
	}),
})

-- Rain cloud roots the client animates carry this tag.
RainCloudModel.tag = "RainCloudModel"

return table.freeze(RainCloudModel)
