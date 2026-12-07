-- Tree reshape studies (Golden apple variants + a richer basic Apple): disposable static mature trees next to today's Apple and
-- Golden apple (FruitTree), Studio Edit context. No scripts, remotes or profile writes. Authored at the 1 x 1 size and scaled
-- x SCALE like FruitTree (2 x 2 block, every corner inside a 5.1-stud radius). Richer than FruitTree's 54 Parts: a tree stands on
-- four tiles and a field holds at most 19, so ~100 Parts per tree stays far under the Sunflower's tested load.
-- Run with execute_luau, capture, then destroy workspace.GoldenAppleStudies.
assert(game:GetService("RunService"):IsStudio(), "Studio only")
assert(not workspace:FindFirstChild("GoldenAppleStudies"), "Remove previous study first")
local RS = game:GetService("ReplicatedStorage")
local V, C = Vector3.new, Color3.fromRGB
local TAU = 2 * math.pi
local SCALE, APPLE = 1.6, 1.3
local LIMIT = 5.1 / SCALE -- authored ground radius every corner keeps
local folder = Instance.new("Folder")
folder.Name = "GoldenAppleStudies"

local GOLD = { fruit = C(239, 178, 40), facet = C(255, 214, 88), shine = C(255, 240, 170), stalk = C(110, 80, 44),
	fruitLeaf = C(120, 176, 70), d = 0.64 * APPLE / SCALE }
local RED = { fruit = C(206, 48, 44), facet = C(232, 96, 72), shine = C(250, 160, 140), stalk = C(92, 66, 42),
	fruitLeaf = C(98, 168, 72), d = 0.62 * APPLE / SCALE }

local function pt(t, r, y)
	return V(math.sin(t) * r, y, math.cos(t) * r)
end
-- deterministic jitter: h(i) in 0..1, j(i, a) in -a..a
local seq = 0
local function h(): number
	seq += 1
	local x = math.sin(seq * 12.9898 + 78.233) * 43758.5453
	return x - math.floor(x)
end
local function j(a: number): number
	return (h() * 2 - 1) * a
end
local function reach(cf: CFrame, size: Vector3): number
	local r = 0
	for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
		local a = cf:PointToWorldSpace(size * V(x, y, z) / 2)
		r = math.max(r, V(a.X, 0, a.Z).Magnitude)
	end end end
	return r
end

-- Every Part of a study goes through `block` (authored soil space, scaled on emit).
local function block(m, b, name, size, cf, color, role, slot, variant)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Color = name, size * SCALE, color
	p.CFrame = b * CFrame.new(cf.Position * SCALE) * cf.Rotation
	p.Material, p.MaterialVariant = Enum.Material.Plastic, variant or "StudsSmall"
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	if role then p:SetAttribute("PlantRole", role) end
	if slot then p:SetAttribute("FruitSlot", slot) end
	p.Parent = m
	return p
end
local function rod(m, b, a, z, w, color, role, slot)
	local d = z - a
	local up = if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	return block(m, b, "Stem", V(w, w, d.Magnitude + 0.025), CFrame.lookAt((a + z) / 2, a, up), color, role or "Structure", slot)
end
-- a knot hides the gap where two rods of a bent trunk meet
local function knot(m, b, at, w, color)
	return block(m, b, "Knot", V(w, w, w), CFrame.new(at) * CFrame.Angles(0, 0.4, 0), color, "Structure")
end
-- a trunk through points p with widths w (one fewer), knots at the bends
local function trunk(m, b, p, w, color)
	for i = 1, #p - 1 do rod(m, b, p[i], p[i + 1], w[i], color) end
	for i = 2, #p - 1 do knot(m, b, p[i], w[i] * 0.98, color) end
end
local function roots(m, b, n, phase, len, w, color)
	for k = 0, n - 1 do
		local t = phase + k * TAU / n + j(0.2)
		rod(m, b, pt(t, 0.12, 0.3), pt(t, len, 0), w, color)
	end
end
local function clump(m, b, color, center, size, yaw, tip)
	local cf = CFrame.new(center) * CFrame.Angles(0, yaw or 0, 0) * CFrame.Angles(tip or 0, 0, (tip or 0) * 0.6)
	local over = reach(cf, size) - LIMIT
	if over > 0 then
		local flat = V(center.X, 0, center.Z)
		if flat.Magnitude > 0.01 then
			cf -= flat.Unit * math.min(over + 0.01, flat.Magnitude)
		end
	end
	block(m, b, "Leaves", size, cf, color, "Foliage")
end
-- n clumps round a ring at height y, radius r, jittered
local function ring(m, b, y, r, n, size, colors, phase, tip)
	for k = 0, n - 1 do
		local t = phase + k * TAU / n + j(0.15)
		local s = size * (1 + j(0.14))
		clump(m, b, colors[1 + math.floor(h() * #colors)], pt(t, r * (1 + j(0.07)), y + j(0.1)), s, h() * TAU, tip + j(0.1))
	end
end
-- a limb from `from` out to (t, r, y), then twigs { dt, r, y } from its end
local function limb(m, b, from, t, r, y, w, color, twigs)
	local e = pt(t, r, y)
	rod(m, b, from, e, w, color)
	for _, tw in twigs do rod(m, b, e, pt(t + tw[1], tw[2], tw[3]), w * 0.62, color) end
	return e
end
-- An apple hanging `stalk` under `top` (the stalk's top): stalk, octagonal body, shine, leaf. Fruit slot `slot`.
local function apple(m, b, pal, top, slot, stalk)
	local d = pal.d
	local flat = V(top.X, 0, top.Z)
	local most = LIMIT - d * 0.72
	if flat.Magnitude > most then top = V(0, top.Y, 0) + flat.Unit * most end
	local at = top - V(0, stalk + d * 0.45, 0)
	rod(m, b, at + V(0, d * 0.45, 0), top, 0.07, pal.stalk, "Fruit", slot)
	local cf = CFrame.new(at) * CFrame.Angles(0, slot * 0.5, 0)
	block(m, b, "Fruit", V(d, d * 0.9, d), cf, pal.fruit, "Fruit", slot)
	block(m, b, "FruitFacet", V(d * 0.86, d * 0.8, d * 0.86), cf * CFrame.Angles(0, math.pi / 4, 0), pal.facet, "Fruit", slot)
	block(m, b, "FruitShine", V(d * 0.26, d * 0.1, d * 0.26), cf * CFrame.new(-d * 0.18, d * 0.43, d * 0.18), pal.shine, "Fruit", slot,
		"Studs")
	block(m, b, "FruitLeaf", V(0.22, 0.05, 0.36), cf * CFrame.new(0.1, d * 0.5 + 0.1, 0.12) * CFrame.Angles(0.5, 0.6, 0),
		pal.fruitLeaf, "Fruit", slot, "Studs")
end

local studies = {
	-- Apple v2 (the basic tree, after a real young orchard tree): a thin trunk tied to a stake, seven thin scaffold branches fanning
	-- up and out (one hangs low with fruit) plus a leader, each with a side twig; small leaf clusters along every branch leave the
	-- crown open, and the apples hang all through it.
	{ name = "Apple_v2", build = function(m, b)
		local bark, wood, stakeWood = C(104, 76, 56), C(122, 92, 66), C(178, 142, 94)
		local top = V(0.05, 2.2, 0)
		rod(m, b, V(0, 0, 0), top, 0.34, bark)
		roots(m, b, 3, 0.4, 0.5, 0.2, bark)
		block(m, b, "Stake", V(0.14, 3.0, 0.14), CFrame.new(0.38, 1.4, 0.12), stakeWood, "Structure")
		block(m, b, "StakeTie", V(0.46, 0.09, 0.2), CFrame.new(0.2, 1.75, 0.06) * CFrame.Angles(0, -0.3, 0), C(60, 130, 70),
			"Structure", nil, "Studs")
		local dark, mid, light, sun = C(62, 126, 58), C(80, 146, 62), C(104, 166, 70), C(128, 182, 76)
		local leaves = { dark, mid, mid, light, sun }
		local function along(a, z, n, size)
			for k = 1, n do
				local p = a:Lerp(z, (k - 0.35) / n) + V(j(0.2), 0.12 + j(0.1), j(0.2))
				clump(m, b, leaves[1 + math.floor(h() * #leaves)], p, size * (1 + j(0.2)), h() * TAU, j(0.35))
			end
		end
		local branches = {
			{ from = V(0.04, 1.85, 0), mid = pt(4.4, 1.3, 2.75), tip = pt(4.5, 2.75, 2.3) }, -- the low limb, bent by its fruit
			{ from = V(0.05, 2.05, 0), mid = pt(1.3, 1.15, 3.4), tip = pt(1.4, 2.6, 4.9) },
			{ from = top, mid = pt(2.6, 1.0, 3.9), tip = pt(2.75, 2.45, 5.9) },
			{ from = top, mid = pt(5.6, 0.95, 4.0), tip = pt(5.45, 2.35, 6.3) },
			{ from = top, mid = V(0.12, 4.6, 0.1), tip = V(-0.1, 7.2, 0.05) }, -- the leader
			{ from = V(0.05, 2.15, 0), mid = pt(0.2, 1.05, 3.6), tip = pt(0.1, 2.5, 5.5) },
			{ from = top, mid = pt(3.6, 0.9, 4.2), tip = pt(3.7, 2.0, 6.9) },
		}
		for _, br in branches do
			rod(m, b, br.from, br.mid, 0.17, wood)
			rod(m, b, br.mid, br.tip, 0.12, wood)
			local twig = br.mid:Lerp(br.tip, 0.4) + V(j(0.55), 0.65, j(0.55))
			rod(m, b, br.mid, twig, 0.08, wood)
			along(br.from, br.mid, 2, V(0.6, 0.42, 0.6))
			along(br.mid, br.tip, 4, V(0.66, 0.45, 0.66))
			along(br.mid, twig, 2, V(0.55, 0.4, 0.55))
			clump(m, b, light, br.tip + V(0, 0.15, 0), V(0.8, 0.55, 0.8), h() * TAU, j(0.2))
		end
		local hang = { { 1, 0.6 }, { 1, 0.95 }, { 2, 0.5 }, { 3, 0.4 }, { 4, 0.55 }, { 6, 0.45 }, { 7, 0.35 }, { 2, 0.9 } }
		for slot, at in hang do
			local br = branches[at[1]]
			apple(m, b, RED, br.mid:Lerp(br.tip, at[2]) - V(0, 0.05, 0), slot, 0.18)
		end
	end },
	-- A Flame crown: a trunk that twists as it climbs into a tall teardrop crown pointed up, its rings turning round the trunk;
	-- the leaves go from green at the bottom through lime to gold at the tip, so the tree itself reads golden. The apples hang
	-- like ornaments under the wide lower rings.
	{ name = "A_FlameCrown", build = function(m, b)
		local bark, wood = C(122, 88, 58), C(138, 100, 66)
		local p = {}
		for i = 0, 5 do p[i + 1] = pt(i * 1.3, if i == 0 or i == 5 then 0.05 else 0.26, i * 0.68) end
		trunk(m, b, p, { 0.58, 0.54, 0.5, 0.45, 0.4 }, bark)
		roots(m, b, 4, 0.2, 0.7, 0.25, bark)
		for k = 0, 2 do
			local t = 0.6 + k * TAU / 3
			limb(m, b, p[6], t, 0.9, 4.2, 0.26, wood, { { -0.4, 1.4, 4.6 }, { 0.4, 0.7, 5.4 } })
		end
		rod(m, b, p[6], V(0, 6.3, 0), 0.28, wood)
		local green, mid, lime, gold, tip = C(78, 134, 60), C(100, 152, 62), C(146, 176, 58), C(202, 188, 62), C(240, 206, 78)
		clump(m, b, mid, V(0, 4.9, 0), V(2.3, 2.0, 2.3), 0.3)
		clump(m, b, lime, V(0, 6.0, 0), V(1.6, 1.6, 1.6), 0.9)
		ring(m, b, 4.05, 1.35, 8, V(1.0, 0.85, 1.0), { green }, 0.0, 0.18)
		ring(m, b, 4.6, 1.8, 10, V(1.05, 0.95, 1.05), { green, mid }, 0.35, 0.06)
		ring(m, b, 5.25, 1.7, 9, V(1.0, 0.95, 1.0), { mid, lime }, 0.7, 0)
		ring(m, b, 5.9, 1.35, 8, V(0.95, 0.9, 0.95), { lime, lime, gold }, 1.05, -0.06)
		ring(m, b, 6.45, 0.95, 6, V(0.85, 0.85, 0.85), { lime, gold, gold }, 1.4, -0.1)
		ring(m, b, 6.95, 0.55, 4, V(0.75, 0.75, 0.75), { gold }, 1.75, -0.1)
		clump(m, b, tip, V(0.03, 7.4, 0), V(0.6, 0.8, 0.6), 0.785)
		for slot = 1, 8 do
			local odd = slot % 2 == 1
			apple(m, b, GOLD, pt(slot * TAU / 8 + (if odd then 0 else 0.25), if odd then 1.45 else 1.8, if odd then 3.65 else 3.95), slot,
				0.45)
		end
	end },
	-- B Lantern parasol: a tall, slightly bent silver-barked trunk with dark birch marks, six ribs and a flat wide dome of deep
	-- blue-green leaves drooping at the rim; the eight apples hang in a ring from the rim on long stalks, like lanterns round a
	-- parasol (easy to count, golden against dark green).
	{ name = "B_LanternParasol", build = function(m, b)
		local bark, wood, mark = C(214, 208, 194), C(190, 184, 170), C(70, 64, 60)
		local p = { V(0, 0, 0), V(0.15, 2.4, 0.05), V(0, 4.7, 0) }
		trunk(m, b, p, { 0.48, 0.4 }, bark)
		for i = 1, 8 do
			local y = 0.4 + i * 0.5
			local seg = if y < 2.4 then p[1]:Lerp(p[2], y / 2.4) else p[2]:Lerp(p[3], (y - 2.4) / 2.3)
			local w = if y < 2.4 then 0.48 else 0.4
			local t = i * 2.1
			block(m, b, "BarkMark", V(0.26, 0.07, 0.06), CFrame.new(seg + pt(t, w / 2, 0)) * CFrame.Angles(0, t, 0), mark, "Structure")
		end
		roots(m, b, 3, 0.2, 0.6, 0.22, bark)
		for k = 0, 5 do
			local t = 0.3 + k * TAU / 6
			local e = pt(t, 1.25, 5.05)
			rod(m, b, V(0, 4.5, 0), e, 0.18, wood)
			rod(m, b, e, pt(t + 0.05, 2.05, 4.95), 0.13, wood)
		end
		local deep, mid, dark, under = C(50, 116, 84), C(66, 136, 92), C(42, 100, 78), C(34, 82, 66)
		clump(m, b, mid, V(0, 5.85, 0), V(2.2, 0.8, 2.2), 0.2)
		ring(m, b, 5.65, 1.0, 6, V(1.3, 0.7, 1.3), { mid }, 0.2, 0.08)
		ring(m, b, 5.35, 1.75, 10, V(1.25, 0.65, 1.25), { deep, mid }, 0.0, 0.2)
		ring(m, b, 5.0, 2.35, 12, V(1.0, 0.55, 1.0), { dark, deep }, 0.25, 0.35)
		ring(m, b, 4.95, 1.2, 6, V(1.3, 0.4, 1.3), { under }, 0.5, 0)
		for slot = 1, 8 do
			apple(m, b, GOLD, pt(0.2 + slot * TAU / 8, 2.15, 4.85), slot, 0.8)
		end
	end },
	-- C Cloud bonsai: a thick S-curved trunk with exposed roots and five elbowed branches, each ending in a flat cloud pad of
	-- leaves at its own height (a wide flat base, a smaller layer on top, a gold highlight); the apples hang in pairs under the
	-- four lower pads, the lowest at chest height.
	{ name = "C_CloudBonsai", build = function(m, b)
		local bark, wood = C(98, 70, 50), C(114, 82, 58)
		local p = { V(0, 0, 0), V(0.6, 1.2, 0.1), V(-0.35, 2.55, 0), V(0.3, 3.8, -0.1), V(0.05, 4.9, 0) }
		trunk(m, b, p, { 0.66, 0.56, 0.46, 0.36 }, bark)
		roots(m, b, 5, 0.6, 0.85, 0.3, bark)
		local olive, gold, dark = C(112, 150, 62), C(176, 174, 62), C(84, 124, 58)
		local pads = {
			{ from = p[2], at = V(1.85, 2.85, 0.4), s = 1 },
			{ from = p[3], at = V(-1.85, 3.75, 0.3), s = 1 },
			{ from = p[3], at = V(0.4, 4.15, -1.75), s = 0.95 },
			{ from = p[4], at = V(1.2, 5.0, 1.0), s = 0.85 },
			{ from = p[5], at = V(-0.1, 5.85, -0.1), s = 1.2 },
		}
		local slot = 0
		for i, pad in pads do
			local elbow = V(pad.from.X * 0.4 + pad.at.X * 0.6, pad.from.Y + (pad.at.Y - pad.from.Y) * 0.25, pad.from.Z * 0.4 + pad.at.Z * 0.6)
			rod(m, b, pad.from, elbow, 0.26, wood)
			rod(m, b, elbow, pad.at - V(0, 0.1, 0), 0.2, wood)
			local s, yaw = pad.s, i * 1.3
			local r = CFrame.Angles(0, yaw, 0)
			for k = -1, 1 do
				clump(m, b, dark, pad.at + r * V(k * 0.65 * s, j(0.06), j(0.2) * s), V(1.2, 0.55, 1.5) * s * (1 + j(0.1)), yaw + j(0.2))
			end
			for k = -1, 1 do
				clump(m, b, olive, pad.at + r * V(k * 0.5 * s, 0.42, j(0.15) * s), V(0.85, 0.5, 1.0) * s * (1 + j(0.1)), yaw + j(0.3))
			end
			clump(m, b, gold, pad.at + r * V(0.15 * s, 0.75, -0.1 * s), V(0.75, 0.42, 0.75) * s, yaw + 0.4)
			if i <= 4 then
				for k = -1, 1, 2 do
					slot += 1
					apple(m, b, GOLD, pad.at + r * V(k * 0.6 * s, -0.3, 0.25 * s), slot, 0.22)
				end
			end
		end
	end },
}

local y0 = 500
local SPACING = 13
local counts = {}
local slots = { "Apple", "GoldenApple" }
for _, s in studies do table.insert(slots, s.name) end
block(folder, CFrame.new(), "GrassContext", V((#slots * SPACING + 6) / SCALE, 0.5 / SCALE, 14 / SCALE),
	CFrame.new((#slots - 1) * SPACING / 2 / SCALE - 0.5, (y0 - 0.45) / SCALE, 0), C(103, 149, 75))
for i, name in slots do
	local base = CFrame.new((i - 1) * SPACING, y0, 0)
	block(folder, base, "Soil_" .. name, V(11 / SCALE, 0.3 / SCALE, 11 / SCALE), CFrame.new(0, -0.15 / SCALE, 0),
		C(88, 66, 48), nil, nil, "Studs")
	local m = Instance.new("Model")
	m.Name = name
	local study
	for _, s in studies do if s.name == name then study = s end end
	if study then
		study.build(m, base)
	else
		local plant = require(RS:FindFirstChild(name .. "Plant")).new(m, base, 1)
		plant:SetGrowth(1)
	end
	local radius, top, bottom, n = 0, 0, math.huge, 0
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			n += 1
			local l = base:ToObjectSpace(p.CFrame)
			radius = math.max(radius, reach(l, p.Size))
			for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
				local a = l:PointToWorldSpace(p.Size * V(x, y, z) / 2)
				top = math.max(top, a.Y)
				if p.Name == "Fruit" then bottom = math.min(bottom, a.Y) end
			end end end
		end
	end
	counts[name] = { parts = n, height = math.floor(top * 10) / 10, radius = math.floor(radius * 100) / 100,
		lowestApple = math.floor(bottom * 10) / 10 }
	m.Parent = folder
end
local ok, avatar = pcall(function()
	return game.Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
end)
if ok then
	avatar.Name = "ReferenceAvatar"
	avatar.Parent = folder
	avatar:PivotTo(CFrame.new(-7.5, y0 + 3, 3) * CFrame.Angles(0, math.pi, 0))
	local minY = math.huge
	for _, p in avatar:GetDescendants() do
		if p:IsA("BasePart") then minY = math.min(minY, p.Position.Y - p.Size.Y / 2); p.Anchored = true; p.CanCollide = false end
	end
	avatar:PivotTo(avatar:GetPivot() + V(0, y0 - minY, 0))
	avatar.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
end
folder.Parent = workspace
return game.HttpService:JSONEncode(counts)
