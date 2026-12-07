-- The fruit slots of a blooming fruit tree (BonsaiTree, OrchardTree; docs/plants/APPLE_TREE.md → Bloom). The flower is part of
-- the fruit: each slot's blossom opens exactly where its apple will hang, drops its petals, and its centre swells into the
-- fruitlet, then the apple. A bare mature tree blooms on every slot at once (the next apple's growth times it); once the petals
-- fall every slot holds a fruitlet and slot 1 grows into the apple. While apples hang, the empty slots keep their fruitlets.
local PlantKit = require(script.Parent.PlantKit)
local phase, axis = PlantKit.phase, PlantKit.axis
local V = Vector3.new

local TreeFruit = {}

TreeFruit.PARTS = 8 -- per slot: stalk, apple, facet, shine, leaf, two petal plates, the blossom centre
TreeFruit.STRUCTURE_END = 0.45 -- the reviewer's life: the tree matures by here,
TreeFruit.FIRST_END = 0.65 -- blooms and grows its first apple by here, then the other slots fill up to the cap at 1
local SET = 0.3 -- in the first apple's growth: the petals start to fall and the fruitlets set
local FRUITLET = 0.3 -- a fruitlet's size, of a ripe apple's
local PETAL = 0.75 -- a blossom's width (authored size)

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

-- Each slot's seeded blossom details. A recipe draws them last in its shape (new draws go last).
function TreeFruit.blossoms(vary: (number) -> number, cap: number)
	local list = {}
	for i = 1, cap do
		list[i] = { open = 0.02 + math.abs(vary(0.05)), turn = vary(0.8) }
	end
	return list
end

-- Emits every slot's Parts in a fixed order: emit(name, size, cf (soil space), color, opacity, role, slot?, variant?).
-- s = { palette = { stalk, fruitLeaf, fruit, facet, shine, unripe, unripeFacet, petal, petalTint, blossomCentre }, cap,
-- d (a ripe apple's size), nodes (each slot's hanging point, mature: the apple hangs `stalk` below it), spurs? (where each stalk
-- meets the wood, when not at its node), blossoms (TreeFruit.blossoms), limit (ground radius) }.
-- u = the tree's current scale; stalk = the stalk's length; proxy = true leaves out stalks, shines, leaves and blossoms.
function TreeFruit.emit(s, structure: number, fruit: number, nextGrowth: number, u: number, stalk: number, emit, proxy: boolean)
	local pal = s.palette
	local bare = fruit == 0
	local blooming = bare and structure >= 1
	local set = if not bare then 1 elseif blooming then phase(nextGrowth, SET, SET + 0.1) else 0
	for i = 1, s.cap do
		local q, opacity
		if i <= fruit then
			q, opacity = 1, 1
		elseif i == fruit + 1 and bare then
			q, opacity = math.max(0, nextGrowth - SET) / (1 - SET), set
		elseif i == fruit + 1 then
			q, opacity = nextGrowth, 1
		else
			q, opacity = 0, set
		end
		local b = s.blossoms[i]
		local open = if blooming then phase(nextGrowth, b.open, b.open + 0.1) else 0
		local fall = if blooming then phase(nextGrowth, SET - 0.05 + b.open, SET + 0.07 + b.open) else 0
		local petals = open * (1 - fall)
		local ripe = phase(q, 0.45, 1)
		local d = s.d * (FRUITLET + (1 - FRUITLET) * q)
		local node = s.nodes[i] * u
		local spur = if s.spurs then s.spurs[i] * u else node
		local cf = CFrame.new(node - V(0, stalk + d * 0.45, 0)) * CFrame.Angles(0, i * 0.5, 0)
		if not proxy then
			local hang = node - V(0, stalk, 0)
			emit("FruitStalk", V(0.07, 0.07, (spur - hang).Magnitude + 0.025), axis(hang, spur), pal.stalk,
				math.max(opacity, open * (1 - set)), "Fruit", i)
		end
		emit("Fruit", V(d, d * 0.9, d), cf, pal.unripe:Lerp(pal.fruit, ripe), opacity, "Fruit", i)
		emit("FruitFacet", V(d * 0.86, d * 0.8, d * 0.86), cf * CFrame.Angles(0, math.pi / 4, 0), pal.unripeFacet:Lerp(pal.facet, ripe),
			opacity, "Fruit", i)
		if not proxy then
			emit("FruitShine", V(d * 0.26, d * 0.1, d * 0.26), cf * CFrame.new(-d * 0.18, d * 0.43, d * 0.18), pal.unripeFacet:Lerp(pal.shine, ripe),
				opacity, "Fruit", i, "Studs")
			emit("FruitLeaf", V(0.22, 0.05, 0.36), cf * CFrame.new(0.1, d * 0.5 + 0.1, 0.12) * CFrame.Angles(0.5, 0.6, 0), pal.fruitLeaf,
				opacity, "Fruit", i, "Studs")
			-- the blossom sits where the fruitlet will be, facing out and up; as its petals fall its centre turns green and grows
			-- into the fruitlet, which takes its place
			local seat = node - V(0, stalk + s.d * FRUITLET * 0.45, 0)
			local flat = V(node.X, 0, node.Z)
			local out = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
			local face = CFrame.lookAt(seat, seat + (out * 0.55 + Vector3.yAxis * 0.85).Unit) * CFrame.Angles(-math.pi / 2, 0, 0)
				* CFrame.Angles(0, b.turn, 0)
			local k = (0.35 + 0.65 * open) * (1 - 0.4 * fall)
			local petal = V(PETAL, 0.12, PETAL) * k
			local over = reach(face, petal) - s.limit
			if over > 0 then
				local sideways = V(face.X, 0, face.Z)
				if sideways.Magnitude > 0.01 then
					face -= sideways.Unit * math.min(over + 0.01, sideways.Magnitude)
				end
			end
			local drop = V(0, 0.2 * fall, 0)
			emit("Blossom", petal, face - drop, pal.petal, petals, "Fruit", i)
			emit("Blossom", V(PETAL * 0.82, 0.13, PETAL * 0.82) * k, (face - drop) * CFrame.new(0, 0.012, 0) * CFrame.Angles(0, math.pi / 4, 0),
				pal.petalTint, petals, "Fruit", i)
			local core = 0.17 + (s.d * FRUITLET - 0.17) * fall
			emit("BlossomCentre", V(core, core * 0.7, core), face * CFrame.new(0, 0.08, 0), pal.blossomCentre:Lerp(pal.unripe, fall),
				open * (1 - set), "Fruit", i)
		end
	end
end

-- The reviewer's whole life of a tree: sapling -> mature by STRUCTURE_END, the bloom and the first apple by FIRST_END, then the
-- other slots up to `cap` at 1.
function TreeFruit.setGrowth(plant, normalized: number, cap: number)
	local g = math.clamp(normalized, 0, 1)
	if g < TreeFruit.STRUCTURE_END then
		plant:SetTree(g / TreeFruit.STRUCTURE_END, 0, 0)
	elseif g < TreeFruit.FIRST_END then
		plant:SetTree(1, 0, (g - TreeFruit.STRUCTURE_END) / (TreeFruit.FIRST_END - TreeFruit.STRUCTURE_END))
	else
		local t = (g - TreeFruit.FIRST_END) / (1 - TreeFruit.FIRST_END) * (cap - 1)
		plant:SetTree(1, math.min(cap, 1 + math.floor(t)), t - math.floor(t))
	end
end

return TreeFruit
