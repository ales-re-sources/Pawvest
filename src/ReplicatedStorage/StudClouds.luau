-- Blocky stud clouds around the islands (GDD §12). Client-only scenery: SkyCloudsClient builds them locally and turns the
-- whole field slowly around the play area, so there is nothing to stream, collide with or hit with a ray.
-- A cloud is a few overlapping puffs on a voxel grid with a flat, shaded bottom; each layer's row runs are merged into one
-- part, so a cloud costs ~10-30 parts. The layout comes from a fixed seed and the angle from the server clock: every player
-- sees the same sky.

local StudClouds = {}

StudClouds.Center = Vector3.new(-370, 0, -282) -- middle of the play area (islands, worlds, garden; ~1460 studs to its corners)
StudClouds.Seed = 7
StudClouds.Period = 2400 -- seconds for one full turn of the field (≈ 3-6 studs/s on the ring)

-- ring clouds stay outside the play area; high clouds float above everything built (tallest part ≈ 256)
local RING = { count = 26, radius = { 1650, 2400 }, height = { 160, 340 }, cell = { 16, 24 } }
local HIGH = { count = 7, radius = { 0, 1300 }, height = { 360, 430 }, cell = { 14, 18 } }

local TOP_COLOR = Color3.fromRGB(252, 253, 255)
local BOTTOM_COLOR = Color3.fromRGB(224, 231, 244)
local LAYER = 0.75 -- layer height as a share of the cell
local MATERIAL_VARIANT = "Studs" -- the scene's stud MaterialVariant (as on the islands)

local function between(rng: Random, range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

-- column heights (in layers) of one cloud on a w × d grid
local function heights(rng: Random): ({ { number } }, number, number)
	local w, d = rng:NextInteger(7, 13), rng:NextInteger(4, 7)
	local puffs = {}
	for _ = 1, rng:NextInteger(2, 4) do
		table.insert(puffs, {
			x = rng:NextNumber(w * 0.2, w * 0.8),
			z = rng:NextNumber(d * 0.3, d * 0.7),
			rx = rng:NextNumber(2, w * 0.45),
			rz = rng:NextNumber(1.5, d * 0.55),
			h = rng:NextInteger(2, 4),
		})
	end
	local grid = {}
	for i = 1, w do
		grid[i] = {}
		for k = 1, d do
			local best = 0
			for _, p in ipairs(puffs) do
				local q = ((i - 0.5 - p.x) / p.rx) ^ 2 + ((k - 0.5 - p.z) / p.rz) ^ 2
				if q < 1 then
					best = math.max(best, math.max(1, math.floor(p.h * math.sqrt(1 - q) + 0.5)))
				end
			end
			grid[i][k] = best
		end
	end
	return grid, w, d
end

-- the parts of one cloud as { offset (from the cloud's centre, bottom), size, color }
local function cloudParts(rng: Random, cell: number)
	local grid, w, d = heights(rng)
	local layerHeight = cell * LAYER
	local parts = {}
	for y = 1, 4 do
		for k = 1, d do
			local i = 1
			while i <= w do
				if grid[i][k] >= y then
					local first = i
					while i + 1 <= w and grid[i + 1][k] >= y do
						i += 1
					end
					local length = i - first + 1
					local x = ((first - 1) + length / 2 - w / 2) * cell
					local z = ((k - 0.5) - d / 2) * cell
					table.insert(parts, {
						offset = Vector3.new(x, (y - 0.5) * layerHeight, z),
						size = Vector3.new(length * cell, layerHeight, cell),
						color = if y == 1 then BOTTOM_COLOR else TOP_COLOR,
					})
				end
				i += 1
			end
		end
	end
	return parts
end

-- Builds the field into `parent`. Returns the parts and their CFrames relative to Center (for StudClouds.Place).
function StudClouds.Build(parent: Instance): ({ BasePart }, { CFrame })
	local rng = Random.new(StudClouds.Seed)
	local parts, offsets = {}, {}
	local function spawnCloud(spec, index)
		local angle = if spec == RING
			then (index / spec.count) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
			else rng:NextNumber(0, math.pi * 2)
		local radius = if spec == RING then between(rng, spec.radius) else math.sqrt(rng:NextNumber()) * spec.radius[2]
		local base = CFrame.new(math.cos(angle) * radius, between(rng, spec.height), math.sin(angle) * radius)
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		for _, p in ipairs(cloudParts(rng, between(rng, spec.cell))) do
			local part = Instance.new("Part")
			part.Name = "Cloud"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.Plastic
			part.MaterialVariant = MATERIAL_VARIANT
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.Color = p.color
			part.Size = p.size
			local offset = base * CFrame.new(p.offset)
			part.CFrame = CFrame.new(StudClouds.Center) * offset
			part.Parent = parent
			table.insert(parts, part)
			table.insert(offsets, offset)
		end
	end
	for index = 1, RING.count do
		spawnCloud(RING, index)
	end
	for index = 1, HIGH.count do
		spawnCloud(HIGH, index)
	end
	return parts, offsets
end

-- the field's turn (radians) at a server time
function StudClouds.Angle(serverTime: number): number
	return (serverTime % StudClouds.Period) / StudClouds.Period * math.pi * 2
end

-- moves the parts to the field turned by `angle`
function StudClouds.Place(parts: { BasePart }, offsets: { CFrame }, angle: number)
	local turn = CFrame.new(StudClouds.Center) * CFrame.Angles(0, angle, 0)
	local cframes = table.create(#offsets)
	for i, offset in ipairs(offsets) do
		cframes[i] = turn * offset
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return StudClouds
