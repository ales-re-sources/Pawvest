-- The Golden apple's Cloud bonsai (docs/plants/APPLE_TREE.md → Golden apple): a thick S-curved trunk with exposed roots and
-- five elbowed branches, each ending in a flat cloud pad of leaves at its own height (a wide flat base, a smaller layer on top,
-- a gold highlight); the apples hang in pairs under the four lower pads. Same interface as OrchardTree (PlotView, PlantGrowth
-- and the reviewer use either): two growths, the structure (sapling -> mature; a pick never resets it) and the fruit slots
-- (CropConfig tree.Cap, at most 8): `fruit` ripe apples on slots 1..fruit and the next one growing on slot fruit + 1.
-- The slots bloom and fruit through TreeFruit: each apple starts as a blossom at its own spot.
-- Parts: 4 trunk + 3 knots + 5 roots + 5 pads x (2 branch rods + 7 leaf clumps) + TreeFruit.PARTS per fruit slot.
-- Authored at the 1 x 1 size and scaled by SCALE when emitted (a 2 x 2 block), like OrchardTree.
local PlantKit = require(script.Parent.PlantKit)
local CropConfig = require(script.Parent.CropConfig)
local TreeFruit = require(script.Parent.TreeFruit)
local phase, axis = PlantKit.phase, PlantKit.axis
local V = Vector3.new
local TAU = 2 * math.pi

local BonsaiTree = {}

local SCALE = 1.6 -- the authored 1 x 1 tree drawn on a 2 x 2 block
local APPLE = 1.3 -- the apples grow less than the tree
local LIMIT = 5.1 / SCALE -- ground radius every Part corner keeps, authored size (the block's 5.5 half-width less a margin)
local STALK = 0.22

local function pt(t: number, r: number, y: number): Vector3
	return V(math.sin(t) * r, y, math.cos(t) * r)
end

-- Largest ground radius of a box's corners (soil space).
local function reach(cf: CFrame, size: Vector3): number
	local r = 0
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local a = cf:PointToWorldSpace(size * V(x, y, z) / 2)
				r = math.max(r, V(a.X, 0, a.Z).Magnitude)
			end
		end
	end
	return r
end

-- Seed 1's mature tree: the trunk's bends, its rod widths, and the pads: the trunk point the branch leaves from, the pad's
-- centre and size, when it opens in structure growth (pad 5 is the crown tuft, there from the sapling).
local TRUNK = { V(0, 0, 0), V(0.6, 1.2, 0.1), V(-0.35, 2.55, 0), V(0.3, 3.8, -0.1), V(0.05, 4.9, 0) }
local TRUNK_W = { 0.66, 0.56, 0.46, 0.36 }
local PADS = {
	{ from = 2, at = V(1.85, 2.85, 0.4), s = 1, first = 0.12, last = 0.5 },
	{ from = 3, at = V(-1.85, 3.75, 0.3), s = 1, first = 0.2, last = 0.6 },
	{ from = 3, at = V(0.4, 4.15, -1.75), s = 0.95, first = 0.28, last = 0.68 },
	{ from = 4, at = V(1.2, 5.0, 1.0), s = 0.85, first = 0.36, last = 0.78 },
	{ from = 5, at = V(-0.1, 5.85, -0.1), s = 1.2, first = 0, last = 0.45 },
}
local FRUIT_PADS = 4 -- slots 1-4 hang at one end of each lower pad's rim, slots 5-8 at the other
local ROOTS = 5
-- Crown tendencies (height, width) a planting cycles through.
local CROWNS = { { 1, 1 }, { 1.08, 0.92 }, { 0.92, 1.08 } }

-- A planting's mature layout. Keep the draws in this order (PLANT_GROWTH: a new draw goes last).
local function shape(seed: number?, sizeFactor: number?, palette, cap: number)
	local vary = PlantKit.seeded(seed)
	local crown = PlantKit.tendency(CROWNS, seed)
	local mirror = if vary(1) < 0 then -1 else 1
	local function place(p: Vector3): Vector3
		return V(p.X * mirror * crown[2], p.Y * crown[1], p.Z * crown[2])
	end
	local s = { palette = palette, cap = cap, d = palette.d * PlantKit.dimension(sizeFactor) * APPLE / SCALE, trunk = {}, roots = {},
		pads = {}, nodes = {} }
	for i, p in TRUNK do
		s.trunk[i] = if i == 1 then p else place(p) + V(vary(0.1), 0, vary(0.1))
	end
	for k = 1, ROOTS do
		s.roots[k] = 0.6 + (k - 1) * TAU / ROOTS + vary(0.2)
	end
	for i, pad in PADS do
		local at = place(pad.at) + V(vary(0.15), vary(0.12), vary(0.15))
		local size = pad.s * (1 + vary(0.08))
		local yaw = i * 1.3 * mirror + vary(0.35)
		local r = CFrame.Angles(0, yaw, 0)
		local clumps = {}
		for k = -1, 1 do -- the wide flat base
			table.insert(clumps, { off = r * V(k * 0.65 * size, vary(0.06), vary(0.2) * size),
				size = V(1.2, 0.55, 1.5) * size * (1 + vary(0.1)), yaw = yaw + vary(0.2), color = 1, layer = 0 })
		end
		for k = -1, 1 do -- the smaller layer on top
			table.insert(clumps, { off = r * V(k * 0.5 * size, 0.42, vary(0.15) * size),
				size = V(0.85, 0.5, 1.0) * size * (1 + vary(0.1)), yaw = yaw + vary(0.3), color = 2, layer = 1 })
		end
		table.insert(clumps, { off = r * V(0.15 * size, 0.75, -0.1 * size), size = V(0.75, 0.42, 0.75) * size, yaw = yaw + 0.4,
			color = 3, layer = 2 }) -- the gold highlight
		local from = s.trunk[pad.from]
		s.pads[i] = { from = pad.from, at = at, r = r, size = size, first = pad.first, last = pad.last, clumps = clumps,
			elbow = V(from.X * 0.4 + at.X * 0.6, from.Y + (at.Y - from.Y) * 0.25, from.Z * 0.4 + at.Z * 0.6) }
	end
	for slot = 1, cap do
		local pad = s.pads[(slot - 1) % FRUIT_PADS + 1]
		local side = if slot <= FRUIT_PADS then -1 else 1
		local top = pad.at + pad.r * V(side * 1.2 * pad.size, -0.3, 0.2 * pad.size) -- at the rim, so its blossom shows
		local flat = V(top.X, 0, top.Z)
		local most = LIMIT - s.d * 0.72
		if flat.Magnitude > most then
			top = V(0, top.Y, 0) + flat.Unit * most
		end
		s.nodes[slot] = top -- the stalk's top: fixed, whatever the apple's size
	end
	s.blossoms, s.limit = TreeFruit.blossoms(vary, cap), LIMIT
	return s
end

-- Emits every Part in a fixed order: emit(name, size, cf (soil space), color, opacity, role, slot?, variant?).
-- proxy = true leaves out the roots and the stalks, shines, leaves and blossoms of the apples.
local function geometry(s, structure: number, fruit: number, nextGrowth: number, emit, proxy: boolean)
	local pal = s.palette
	local u = 0.35 + 0.65 * phase(structure, 0, 0.9) -- the whole tree grows from about a third of its size
	local bend = 0.25 + 0.75 * phase(structure, 0.05, 0.7) -- the trunk's S deepens as it grows
	local thick = math.max(u, 0.45)
	local function rod(name: string, a: Vector3, b: Vector3, width: number, color: Color3, opacity: number, role: string?, slot: number?)
		emit(name, V(width, width, (b - a).Magnitude + 0.025), axis(a, b), color, opacity, role or "Structure", slot)
	end
	local function trunkPoint(i: number): Vector3
		local p = s.trunk[i]
		return V(p.X * bend, p.Y, p.Z * bend) * u
	end
	for i = 1, #TRUNK - 1 do
		rod("Trunk", trunkPoint(i), trunkPoint(i + 1), TRUNK_W[i] * thick, pal.bark, 1)
	end
	for i = 2, #TRUNK - 1 do -- knots hide the gaps where the trunk bends
		local w = TRUNK_W[i] * thick * 0.98
		emit("Knot", V(w, w, w), CFrame.new(trunkPoint(i)) * CFrame.Angles(0, 0.4, 0), pal.bark, 1, "Structure")
	end
	if not proxy then
		local q = phase(structure, 0.3, 0.6)
		for _, t in s.roots do
			rod("Root", pt(t, 0.12, 0.3) * u, pt(t, 0.85, 0) * u, 0.3 * u, pal.bark, phase(q, 0, 0.08))
		end
	end
	for i, pad in s.pads do
		local q = if i == #s.pads then 0.35 + 0.65 * phase(structure, pad.first, pad.last) else phase(structure, pad.first, pad.last)
		-- the branch grows out along its two rods (to the elbow, then up to the pad); the pad opens at its tip
		local from, elbow, at = trunkPoint(pad.from), pad.elbow * u, pad.at * u
		local near = from:Lerp(elbow, math.min(1, q * 2))
		local far = elbow:Lerp(at, math.max(0, q * 2 - 1))
		rod("Branch", from, near, 0.26 * thick, pal.limb, phase(q, 0, 0.08))
		rod("Branch", elbow, far, 0.2 * thick, pal.limb, phase(q, 0.5, 0.58))
		local tip = if q < 0.5 then near else far
		for _, c in pad.clumps do
			local lq = phase(q, c.layer * 0.2, c.layer * 0.2 + 0.6)
			local size = c.size * (if i == #s.pads then math.max(u, 0.55) else u) * (0.35 + 0.65 * lq)
			local cf = CFrame.new(tip + c.off * u * (0.45 + 0.55 * lq)) * CFrame.Angles(0, c.yaw, 0)
			local over = reach(cf, size) - LIMIT
			if over > 0 then
				local flat = V(cf.X, 0, cf.Z)
				if flat.Magnitude > 0.01 then
					cf -= flat.Unit * math.min(over + 0.01, flat.Magnitude)
				end
			end
			local opacity = if i == #s.pads and c.layer == 0 then 1 else phase(lq, 0, 0.08)
			emit("Leaves", size, cf, pal.leaves[c.color], opacity, "Foliage")
		end
	end
	TreeFruit.emit(s, structure, fruit, nextGrowth, u, STALK, emit, proxy)
end

-- `emit` with every Part scaled from the authored 1 x 1 size to the block (about the soil centre).
local function scaled(emit)
	return function(name, size, cf, ...)
		return emit(name, size * SCALE, CFrame.new(cf.Position * SCALE) * cf.Rotation, ...)
	end
end

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local GLINT_SHEEN = 0.12 -- a ripe glinting apple's Reflectance

-- A ripe apple's occasional star glints over its skin (palette.glint): one emitter on the apple Part, off until the apple ripens.
local function addGlint(part: BasePart, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name, e.Texture = "GoldGlint", SPARKLE
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission, e.LightInfluence = 0.85, 0
	e.Rate, e.Lifetime, e.Speed = 0.8, NumberRange.new(0.5, 0.8), NumberRange.new(0.02, 0.06)
	-- on the block apple's faces, drawn a little toward the camera so the face does not hide half of each star
	e.Shape, e.ShapeStyle, e.ZOffset = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Surface, 0.5
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.35, 0.6), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Rotation, e.RotSpeed = NumberRange.new(0, 90), NumberRange.new(-15, 15)
	e.LockedToPart = true
	e.Enabled = false
	e.Parent = part
	return e
end

-- The recipe module of tree crop `cropId` drawn with `palette`: { bark, limb, stalk, fruitLeaf, leaves = { base, top layer,
-- highlight }, fruit, facet, shine, unripe, unripeFacet, d (apple size at the standard mass), petal, petalTint, blossomCentre,
-- glint? (the colour of a ripe apple's star glints and harvest flecks; no glints without it) }.
function BonsaiTree.make(cropId: string, palette)
	local crop = assert(CropConfig.ById[cropId], "Unknown tree " .. cropId)
	local cap = assert(crop.tree, "Not a tree: " .. cropId).Cap
	assert(cap <= 2 * FRUIT_PADS, "More fruit than slots: " .. cropId)
	local parts = 2 * #TRUNK - 3 + ROOTS + #PADS * 9 + TreeFruit.PARTS * cap

	local Plant = {}
	Plant.__index = Plant
	Plant.RingHeight = 7.6 * SCALE
	Plant.FixedRingHeight = true
	Plant.ReviewHeight = 6.8 * SCALE
	Plant.Block = 2 -- drawn on the middle of a 2 x 2 block
	Plant.Tree = true

	function Plant.new(parent: Instance, soilCFrame: CFrame, seed: number, sizeFactor: number?)
		local self = setmetatable(shape(seed, sizeFactor, palette, cap), Plant)
		local rig = PlantKit.newRig(cropId .. "Tree", soilCFrame)
		self.rig, self.model, self.fruitSlots = rig, rig.model, {}
		for i = 1, cap do
			self.fruitSlots[i] = { id = i, attachment = soilCFrame * CFrame.new(self.nodes[i] * SCALE), parts = {} }
		end
		geometry(self, 1, cap, 0, scaled(function(name, _, _, _, _, role, slot, variant)
			local part = rig:add(name, variant, role, slot)
			if slot then
				table.insert(self.fruitSlots[slot].parts, part)
			end
		end), false)
		assert(#rig.parts == parts, cropId .. " tree topology changed")
		if palette.glint then
			self.glints = {}
			for i, slot in self.fruitSlots do
				local skin = {}
				for _, part in slot.parts do
					if part.Name == "Fruit" or part.Name == "FruitFacet" then
						table.insert(skin, part)
					end
				end
				self.glints[i] = { skin = skin, emitter = addGlint(skin[1], palette.glint), ripe = false }
			end
		end
		self:SetTree(0, 0, 0)
		self.model.Parent = parent
		return self
	end

	-- structure 0..1 (sapling -> mature), fruit = ripe apples (0..cap), nextGrowth 0..1 = the apple growing on slot fruit + 1.
	function Plant:SetTree(structure: number, fruit: number, nextGrowth: number?)
		local rig = self.rig
		assert(not rig.destroyed, "Plant has been destroyed")
		local s = math.clamp(structure, 0, 1)
		local count = math.clamp(math.floor(fruit), 0, cap)
		local grow = if count >= cap then 0 else math.clamp(nextGrowth or 0, 0, 1)
		local pose = self.pose
		if pose and pose[1] == s and pose[2] == count and pose[3] == grow then
			return
		end
		self.pose = { s, count, grow }
		rig.cursor = 0
		geometry(self, s, count, grow, scaled(function(_, size, cf, color, opacity)
			rig:block(size, cf, color, opacity)
		end), false)
		rig:finish()
		-- ripe apples shine and glint; a pick or a backward seek clears the glints already showing
		for i, glint in self.glints or {} do
			local ripe = s >= 1 and i <= count
			if glint.ripe ~= ripe then
				glint.ripe = ripe
				for _, part in glint.skin do
					part.Reflectance = if ripe then GLINT_SHEEN else 0
				end
				glint.emitter.Enabled = ripe
				if not ripe then
					glint.emitter:Clear()
				end
			end
		end
	end

	-- The reviewer's whole life of a tree (TreeFruit.setGrowth: sapling, mature, bloom and first apple, every slot ripe).
	function Plant:SetGrowth(normalized: number)
		TreeFruit.setGrowth(self, normalized, cap)
	end

	function Plant:Destroy()
		self.rig:destroy()
	end

	-- Mid detail: stage 1 a young tree, 2 mature and bare, 3 with `fruit` apples (all slots when not given).
	function Plant.BuildProxy(parent: Instance, soilCFrame: CFrame, stage: number, seed: number?, sizeFactor: number?, fruit: number?)
		local s = shape(seed, sizeFactor, palette, cap)
		local count = if stage >= 3 then math.clamp(fruit or cap, 1, cap) else 0
		geometry(s, if stage <= 1 then 0.35 else 1, count, 0, scaled(function(name, size, cf, color, opacity, role, slot, variant)
			if opacity <= 0.01 then
				return
			end
			local part = PlantKit.proxyPart(parent, name, size, soilCFrame * cf, color, variant, role, slot)
			part.Transparency = 1 - opacity
			if palette.glint and slot and slot <= count and (name == "Fruit" or name == "FruitFacet") then
				part.Reflectance = GLINT_SHEEN
			end
		end), true)
	end

	-- A burst of flecks from the crown at a confirmed harvest (palette.glint only), independent of the tree the plot may redraw.
	if palette.glint then
		function Plant.PlayHarvest(parent: Instance, soilCFrame: CFrame, _sizeFactor: number?)
			local anchor = PlantKit.proxyPart(parent, cropId .. "Harvest", V(0.1, 0.1, 0.1), soilCFrame * CFrame.new(0, 4.2 * SCALE, 0),
				palette.glint, nil, "Effect")
			anchor.Transparency = 1
			local e = addGlint(anchor, palette.glint)
			e.Shape = Enum.ParticleEmitterShape.Box
			e.Lifetime, e.Speed = NumberRange.new(0.6, 1), NumberRange.new(2, 4)
			e.Acceleration, e.SpreadAngle = V(0, -5, 0), Vector2.new(70, 70)
			e.EmissionDirection, e.LockedToPart = Enum.NormalId.Top, false
			e:Emit(16)
			game:GetService("Debris"):AddItem(anchor, 1.2)
			return anchor
		end
	end

	return Plant
end

return BonsaiTree
