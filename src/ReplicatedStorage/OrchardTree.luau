-- The Apple's open orchard tree (docs/plants/APPLE_TREE.md → Apple: orchard tree), after a real young apple tree: a thin trunk
-- tied to a stake, seven thin scaffold branches fanning up and out (one hangs low with fruit) plus a leader, each with a side
-- twig; small leaf clusters along every branch leave the crown open, and the apples hang all through it. Same interface as
-- BonsaiTree (PlotView, PlantGrowth and the reviewer use either): the structure (sapling -> mature; a pick never resets it) and
-- the fruit slots (CropConfig tree.Cap, at most 8), which bloom and fruit through TreeFruit (each apple starts as a blossom at
-- its own spot).
-- Parts: trunk, 3 roots, stake, tie + 7 branches x (3 rods + 9 leaf clusters) + TreeFruit.PARTS per fruit slot.
-- Authored at the 1 x 1 size and scaled by SCALE when emitted (a 2 x 2 block), like BonsaiTree. The stake is rigid: full size
-- from planting.
local PlantKit = require(script.Parent.PlantKit)
local CropConfig = require(script.Parent.CropConfig)
local TreeFruit = require(script.Parent.TreeFruit)
local phase, axis = PlantKit.phase, PlantKit.axis
local V = Vector3.new
local TAU = 2 * math.pi

local OrchardTree = {}

local SCALE = 1.6 -- the authored 1 x 1 tree drawn on a 2 x 2 block
local APPLE = 1.3 -- the apples grow less than the tree
local LIMIT = 5.1 / SCALE -- ground radius every Part corner keeps, authored size (the block's 5.5 half-width less a margin)
local STALK = 0.18
local SPUR = 0.42 -- how far an apple hangs to the side of its branch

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

-- Pulls a box towards the trunk until its corners keep LIMIT.
local function inside(cf: CFrame, size: Vector3): CFrame
	local over = reach(cf, size) - LIMIT
	if over > 0 then
		local flat = V(cf.X, 0, cf.Z)
		if flat.Magnitude > 0.01 then
			cf -= flat.Unit * math.min(over + 0.01, flat.Magnitude)
		end
	end
	return cf
end

-- Seed 1's mature tree. A branch runs from `from` to `mid`, then to `tip`, with a twig off `mid`; it grows over first..last
-- of the structure (the leader is there from the sapling).
local TOP = V(0.05, 2.2, 0) -- the trunk's top
local BRANCHES = {
	{ from = V(0.04, 1.85, 0), mid = pt(4.4, 1.3, 2.75), tip = pt(4.5, 2.75, 2.3), first = 0.1, last = 0.5 }, -- the low limb
	{ from = V(0.05, 2.05, 0), mid = pt(1.3, 1.15, 3.4), tip = pt(1.4, 2.6, 4.9), first = 0.14, last = 0.56 },
	{ from = TOP, mid = pt(2.6, 1.0, 3.9), tip = pt(2.75, 2.45, 5.9), first = 0.24, last = 0.66 },
	{ from = TOP, mid = pt(5.6, 0.95, 4.0), tip = pt(5.45, 2.35, 6.3), first = 0.28, last = 0.7 },
	{ from = TOP, mid = V(0.12, 4.6, 0.1), tip = V(-0.1, 7.2, 0.05), first = 0, last = 0.75, leader = true },
	{ from = V(0.05, 2.15, 0), mid = pt(0.2, 1.05, 3.6), tip = pt(0.1, 2.5, 5.5), first = 0.18, last = 0.6 },
	{ from = TOP, mid = pt(3.6, 0.9, 4.2), tip = pt(3.7, 2.0, 6.9), first = 0.32, last = 0.76 },
}
-- Leaf clusters per branch: { segment (1 from -> mid, 2 mid -> tip, 3 the twig), count, size }; the tip cluster rides the
-- growing end.
local LEAVES = { { 1, 2, V(0.6, 0.42, 0.6) }, { 2, 4, V(0.66, 0.45, 0.66) }, { 3, 2, V(0.55, 0.4, 0.55) } }
local LEAF_COUNT = 9
-- Where the apples of slots 1..8 hang: { branch, fraction from mid to tip }.
local HANG = { { 1, 0.6 }, { 2, 0.5 }, { 3, 0.4 }, { 4, 0.55 }, { 6, 0.45 }, { 7, 0.35 }, { 1, 0.95 }, { 2, 0.9 } }
-- Crown tendencies (height, width) a planting cycles through.
local CROWNS = { { 1, 1 }, { 1.08, 0.94 }, { 0.94, 1.06 } }

-- The authored scatter of the leaf clusters (the same for every planting; seeds add their own on top).
local count = 0
local function hash(): number
	count += 1
	local x = math.sin(count * 12.9898 + 78.233) * 43758.5453
	return x - math.floor(x)
end
local function spread(a: number): number
	return (hash() * 2 - 1) * a
end
local SCATTER = {}
for b = 1, #BRANCHES do
	SCATTER[b] = { twig = V(spread(0.55), 0.65, spread(0.55)), leaves = {} }
	for _, group in LEAVES do
		for _ = 1, group[2] do
			table.insert(SCATTER[b].leaves, { off = V(spread(0.2), 0.12 + spread(0.1), spread(0.2)), size = 1 + spread(0.2),
				yaw = hash() * TAU, tip = spread(0.35), color = 1 + math.floor(hash() * 5) })
		end
	end
	SCATTER[b].tipYaw, SCATTER[b].tipTilt = hash() * TAU, spread(0.2)
end

-- A planting's mature layout. Keep the draws in this order (PLANT_GROWTH: a new draw goes last).
local function shape(seed: number?, sizeFactor: number?, palette, cap: number)
	local vary = PlantKit.seeded(seed)
	local crown = PlantKit.tendency(CROWNS, seed)
	local mirror = if vary(1) < 0 then -1 else 1
	local function place(p: Vector3): Vector3
		local y = if p.Y > TOP.Y then TOP.Y + (p.Y - TOP.Y) * crown[1] else p.Y
		return V(p.X * mirror * crown[2], y, p.Z * crown[2])
	end
	local s = { palette = palette, cap = cap, d = palette.d * PlantKit.dimension(sizeFactor) * APPLE / SCALE, branches = {},
		nodes = {}, limit = LIMIT }
	for b, branch in BRANCHES do
		local mid = place(branch.mid) + V(vary(0.15), vary(0.12), vary(0.15))
		local tip = place(branch.tip) + V(vary(0.2), vary(0.15), vary(0.2))
		local scatter = SCATTER[b]
		local leaves = {}
		local k = 0
		for _, group in LEAVES do
			for n = 1, group[2] do
				k += 1
				local l = scatter.leaves[k]
				table.insert(leaves, { segment = group[1], f = (n - 0.35) / group[2], size = group[3] * l.size,
					off = l.off + V(vary(0.08), vary(0.05), vary(0.08)), yaw = l.yaw, tip = l.tip, color = l.color })
			end
		end
		s.branches[b] = { from = place(branch.from), mid = mid, tip = tip, first = branch.first, last = branch.last,
			leader = branch.leader, twig = mid:Lerp(tip, 0.4) + scatter.twig * V(mirror, 1, 1) + V(vary(0.2), 0, vary(0.2)),
			leaves = leaves, tipYaw = scatter.tipYaw, tipTilt = scatter.tipTilt }
	end
	s.spurs = {}
	for slot = 1, cap do
		-- the apple hangs on a short spur off the branch's side, out from under the leaves, so its blossom shows
		local branch = s.branches[HANG[slot][1]]
		local spur = branch.mid:Lerp(branch.tip, HANG[slot][2]) - V(0, 0.04, 0)
		local run = V(branch.tip.X - branch.mid.X, 0, branch.tip.Z - branch.mid.Z)
		local side = if run.Magnitude > 0.01 then V(-run.Z, 0, run.X).Unit else Vector3.xAxis
		local top = spur + side * SPUR * (if slot % 2 == 1 then 1 else -1) - V(0, 0.1, 0)
		local flat = V(top.X, 0, top.Z)
		local most = LIMIT - s.d * 0.72
		if flat.Magnitude > most then
			top = V(0, top.Y, 0) + flat.Unit * most
		end
		s.nodes[slot], s.spurs[slot] = top, spur -- fixed, whatever the apple's size
	end
	s.blossoms = TreeFruit.blossoms(vary, cap)
	return s
end

-- Emits every Part in a fixed order: emit(name, size, cf (soil space), color, opacity, role, slot?, variant?).
-- proxy = true leaves out the roots, the tie, the leaves along the first segments and twigs, and the apples' stalks, shines,
-- leaves and blossoms.
local function geometry(s, structure: number, fruit: number, nextGrowth: number, emit, proxy: boolean)
	local pal = s.palette
	local u = 0.35 + 0.65 * phase(structure, 0, 0.9) -- the whole tree grows from about a third of its size
	local thick = math.max(u, 0.45)
	local function rod(name: string, a: Vector3, b: Vector3, width: number, color: Color3, opacity: number)
		emit(name, V(width, width, (b - a).Magnitude + 0.025), axis(a, b), color, opacity, "Structure")
	end
	rod("Trunk", V(0, 0, 0), TOP * u, 0.34 * thick, pal.bark, 1)
	emit("Stake", V(0.14, 3.0, 0.14), CFrame.new(0.38, 1.4, 0.12), pal.stake, 1, "Structure") -- rigid: full size from planting
	if not proxy then
		local q = phase(structure, 0.3, 0.6)
		for k = 0, 2 do
			local t = 0.4 + k * TAU / 3
			rod("Root", pt(t, 0.12, 0.3) * u, pt(t, 0.5, 0) * u, 0.2 * u, pal.bark, phase(q, 0, 0.08))
		end
		local y = math.min(1.75, TOP.Y * u * 0.8)
		emit("StakeTie", V(0.46, 0.09, 0.2), CFrame.new(0.2, y, 0.06) * CFrame.Angles(0, -0.3, 0), pal.tie, 1, "Structure", nil, "Studs")
	end
	for _, b in s.branches do
		local q = if b.leader then 0.35 + 0.65 * phase(structure, b.first, b.last) else phase(structure, b.first, b.last)
		-- the branch grows out to `mid`, then on to its tip while the twig sprouts; leaves open as the growing end passes them
		local from, mid, tip, twig = b.from * u, b.mid * u, b.tip * u, b.twig * u
		local near = from:Lerp(mid, math.min(1, q * 2))
		local far = mid:Lerp(tip, math.max(0, q * 2 - 1))
		local twigEnd = mid:Lerp(twig, phase(q, 0.6, 1))
		rod("Branch", from, near, 0.17 * thick, pal.limb, phase(q, 0, 0.08))
		rod("Branch", mid, far, 0.12 * thick, pal.limb, phase(q, 0.5, 0.58))
		rod("Twig", mid, twigEnd, 0.08 * thick, pal.limb, phase(q, 0.6, 0.68))
		local grow = if b.leader then math.max(u, 0.55) else u
		for _, l in b.leaves do
			if proxy and l.segment ~= 2 then
				continue
			end
			local at = if l.segment == 1 then 0.5 * l.f elseif l.segment == 2 then 0.5 + 0.5 * l.f else 0.6 + 0.4 * l.f
			local lq = phase(q, at - 0.1, at + 0.15)
			local a = if l.segment == 1 then from else mid
			local z = if l.segment == 1 then mid elseif l.segment == 2 then tip else twig
			local size = l.size * grow * (0.35 + 0.65 * lq)
			local cf = inside(CFrame.new(a:Lerp(z, l.f) + l.off * u) * CFrame.Angles(0, l.yaw, 0) * CFrame.Angles(l.tip, 0, l.tip * 0.6), size)
			emit("Leaves", size, cf, pal.leaves[l.color], phase(lq, 0, 0.08), "Foliage")
		end
		-- the tip cluster rides the growing end (the sapling's tuft on the leader)
		local size = V(0.8, 0.55, 0.8) * grow * (0.45 + 0.55 * q)
		local cf = inside(CFrame.new((if q < 0.5 then near else far) + V(0, 0.15, 0) * u) * CFrame.Angles(0, b.tipYaw, 0)
			* CFrame.Angles(b.tipTilt, 0, 0), size)
		emit("Leaves", size, cf, pal.leaves[4], if b.leader then 1 else phase(q, 0, 0.08), "Foliage")
	end
	TreeFruit.emit(s, structure, fruit, nextGrowth, u, STALK, emit, proxy)
end

-- `emit` with every Part scaled from the authored 1 x 1 size to the block (about the soil centre).
local function scaled(emit)
	return function(name, size, cf, ...)
		return emit(name, size * SCALE, CFrame.new(cf.Position * SCALE) * cf.Rotation, ...)
	end
end

-- The recipe module of tree crop `cropId` drawn with `palette`: { bark, limb, stake, tie, stalk, fruitLeaf, leaves = { 5 },
-- fruit, facet, shine, unripe, unripeFacet, d (apple size at the standard mass), petal, petalTint, blossomCentre }.
function OrchardTree.make(cropId: string, palette)
	local crop = assert(CropConfig.ById[cropId], "Unknown tree " .. cropId)
	local cap = assert(crop.tree, "Not a tree: " .. cropId).Cap
	assert(cap <= #HANG, "More fruit than slots: " .. cropId)
	local parts = 6 + #BRANCHES * (3 + LEAF_COUNT) + TreeFruit.PARTS * cap

	local Plant = {}
	Plant.__index = Plant
	Plant.RingHeight = 8.4 * SCALE
	Plant.FixedRingHeight = true
	Plant.ReviewHeight = 7.6 * SCALE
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
		self:SetTree(0, 0, 0)
		self.model.Parent = parent
		return self
	end

	-- structure 0..1 (sapling -> mature), fruit = ripe apples (0..cap), nextGrowth 0..1 = the apple growing on slot fruit + 1.
	function Plant:SetTree(structure: number, fruit: number, nextGrowth: number?)
		local rig = self.rig
		assert(not rig.destroyed, "Plant has been destroyed")
		local s = math.clamp(structure, 0, 1)
		local n = math.clamp(math.floor(fruit), 0, cap)
		local grow = if n >= cap then 0 else math.clamp(nextGrowth or 0, 0, 1)
		local pose = self.pose
		if pose and pose[1] == s and pose[2] == n and pose[3] == grow then
			return
		end
		self.pose = { s, n, grow }
		rig.cursor = 0
		geometry(self, s, n, grow, scaled(function(_, size, cf, color, opacity)
			rig:block(size, cf, color, opacity)
		end), false)
		rig:finish()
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
		local n = if stage >= 3 then math.clamp(fruit or cap, 1, cap) else 0
		geometry(s, if stage <= 1 then 0.35 else 1, n, 0, scaled(function(name, size, cf, color, opacity, role, slot, variant)
			if opacity <= 0.01 then
				return
			end
			local part = PlantKit.proxyPart(parent, name, size, soilCFrame * cf, color, variant, role, slot)
			part.Transparency = 1 - opacity
		end), true)
	end

	return Plant
end

return OrchardTree
