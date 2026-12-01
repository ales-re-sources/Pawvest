-- Builds ReplicatedStorage.PetModels.Golem (the Moss Golem, Epic) from parts. The model is Studio-only like every pet model; this
-- script is its source, so the look can be rebuilt or tweaked: run it whole through the Studio MCP execute_luau (Edit) or the command
-- bar. It replaces an existing Golem model. Authoring rules: docs/PET_GROWTH.md -> Authoring a pet model.
-- Stone colour: a warm grey with saturation >= 0.2 on purpose. PetLook tints near-grey parts (s < 0.2) toward a random hue per pet
-- (plain grey stone came out purple or brown); above it only the small hue / saturation / value jitter applies. Compared on the
-- garden plaza: slate read vivid blue, green-grey read as green bricks.
local PM = game:GetService("ReplicatedStorage").PetModels
if PM:FindFirstChild("Golem") then
	PM.Golem:Destroy()
end
local studVariant = PM.Dragon.Body.MaterialVariant
local model = Instance.new("Model")
model.Name = "Golem"
local rad = math.rad
local C = Color3.fromRGB
local STONE, STONE_DARK = C(168, 152, 128), C(128, 114, 96)
local MOSS, MOSS_LIGHT = C(70, 170, 50), C(140, 200, 92)
local CRYSTAL = C(165, 225, 255) -- accent: drifts to the Epic purple with the level
local INK = C(55, 58, 68)
local count = 0
local function P(name, class, shape, size, cf, color, opts)
	opts = opts or {}
	local p = Instance.new(class)
	p.Name = name
	if shape and p:IsA("Part") then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts.studs then
		p.Material = Enum.Material.Plastic
		p.MaterialVariant = studVariant
	else
		p.Material = Enum.Material.SmoothPlastic
	end
	if opts.accent then
		p:SetAttribute("Accent", true)
	end
	if opts.eye then
		p:SetAttribute("Eye", true)
	end
	p.Parent = model
	count += 1
	return p
end
local B = "Part"
local CYL = Enum.PartType.Cylinder
local face = CFrame.Angles(0, rad(90), 0) -- cylinder axis along Z: a disc facing the front (-Z)

local root = P("Root", B, nil, Vector3.new(1, 1, 1), CFrame.new(), STONE)
root.Transparency = 1
model.PrimaryPart = root

P("Body", B, nil, Vector3.new(1.3, 1.1, 1.1), CFrame.new(0, -0.6, 0.15), STONE, { studs = true })
P("Head", B, nil, Vector3.new(1.45, 1.2, 1.2), CFrame.new(0, 0.55, -0.15), STONE, { studs = true })
-- chest heart-stone
P("ChestGemRim", B, nil, Vector3.new(0.34, 0.34, 0.04), CFrame.new(0, -0.55, -0.41) * CFrame.Angles(0, 0, rad(45)), STONE_DARK)
P("ChestGem", B, nil, Vector3.new(0.24, 0.24, 0.06), CFrame.new(0, -0.55, -0.42) * CFrame.Angles(0, 0, rad(45)), CRYSTAL, { accent = true })

for i, s in { -1, 1 } do
	-- boulder shoulders above the body top, long arms, big fists on the ground
	P("Shoulder" .. i, B, nil, Vector3.new(0.6, 0.6, 0.66), CFrame.new(s * 0.92, -0.2, 0.12), STONE, { studs = true })
	P("MossShoulder" .. i, B, nil, Vector3.new(0.64, 0.1, 0.7), CFrame.new(s * 0.92, 0.13, 0.12), MOSS)
	P("MossDrip" .. i, B, nil, Vector3.new(0.24, 0.22, 0.06), CFrame.new(s * 0.99, 0.0, -0.23), MOSS)
	P("Arm" .. i, B, nil, Vector3.new(0.4, 0.42, 0.4), CFrame.new(s * 1.0, -0.68, 0.08), STONE_DARK)
	P("Fist" .. i, B, nil, Vector3.new(0.62, 0.46, 0.6), CFrame.new(s * 1.02, -1.07, 0.0), STONE, { studs = true })
	P("Knuckle" .. i, B, nil, Vector3.new(0.5, 0.05, 0.04), CFrame.new(s * 1.02, -0.97, -0.31), STONE_DARK)
	P("Leg" .. i, B, nil, Vector3.new(0.42, 0.2, 0.44), CFrame.new(s * 0.33, -1.2, 0.25), STONE_DARK)
	P("Foot" .. i, B, nil, Vector3.new(0.48, 0.12, 0.54), CFrame.new(s * 0.33, -1.24, 0.18), STONE_DARK)
	-- face: big round amber eyes with a big pupil and two catchlights, flat brows (never drooping), blush, small smile
	local ex, ey = s * 0.34, 0.58
	P("EyeRim" .. i, B, CYL, Vector3.new(0.04, 0.46, 0.46), CFrame.new(ex, ey, -0.76) * face, INK, { eye = true })
	P("Eye" .. i, B, CYL, Vector3.new(0.04, 0.40, 0.40), CFrame.new(ex, ey, -0.77) * face, C(255, 196, 80), { eye = true })
	P("EyeInner" .. i, B, CYL, Vector3.new(0.02, 0.28, 0.28), CFrame.new(ex, ey, -0.79) * face, C(235, 135, 45), { eye = true })
	P("Pupil" .. i, B, CYL, Vector3.new(0.02, 0.2, 0.2), CFrame.new(ex, ey, -0.80) * face, C(22, 22, 28), { eye = true })
	P("EyeShine" .. i, B, CYL, Vector3.new(0.02, 0.11, 0.11), CFrame.new(ex + s * 0.07, ey + 0.07, -0.81) * face, C(255, 255, 255), { eye = true })
	P("EyeShineSmall" .. i, B, CYL, Vector3.new(0.02, 0.05, 0.05), CFrame.new(ex - s * 0.06, ey - 0.07, -0.81) * face, C(255, 255, 255), { eye = true })
	P("Brow" .. i, B, nil, Vector3.new(0.34, 0.08, 0.08), CFrame.new(ex, 0.88, -0.77), STONE_DARK, { eye = true })
	P("Blush" .. i, B, CYL, Vector3.new(0.02, 0.16, 0.16), CFrame.new(s * 0.57, 0.32, -0.76) * face, C(240, 150, 160))
	P("MouthSide" .. i, B, nil, Vector3.new(0.08, 0.04, 0.02), CFrame.new(s * 0.11, 0.29, -0.76) * CFrame.Angles(0, 0, rad(s * 30)), INK)
end
P("Mouth", B, nil, Vector3.new(0.16, 0.04, 0.02), CFrame.new(0, 0.27, -0.76), INK)
-- cracks
P("Crack1", B, nil, Vector3.new(0.03, 0.22, 0.02), CFrame.new(-0.55, 0.92, -0.755) * CFrame.Angles(0, 0, rad(25)), STONE_DARK)
P("Crack2", B, nil, Vector3.new(0.03, 0.14, 0.02), CFrame.new(-0.6, 0.78, -0.755) * CFrame.Angles(0, 0, rad(-20)), STONE_DARK)
P("Crack3", B, nil, Vector3.new(0.03, 0.25, 0.02), CFrame.new(0.4, -0.85, -0.405) * CFrame.Angles(0, 0, rad(20)), STONE_DARK)
-- moss and a sprout on the head, off centre and behind where the Crown accessory sits (head centre, 0.46 wide)
P("MossTuft", B, nil, Vector3.new(0.5, 0.08, 0.45), CFrame.new(0.38, 1.19, 0.25), MOSS)
P("MossSide", B, nil, Vector3.new(0.06, 0.34, 0.45), CFrame.new(0.74, 1.0, 0.25), MOSS)
P("SproutStem", B, nil, Vector3.new(0.06, 0.32, 0.06), CFrame.new(0.38, 1.39, 0.25), C(90, 160, 60))
P("SproutLeaf1", B, nil, Vector3.new(0.22, 0.04, 0.12), CFrame.new(0.27, 1.5, 0.25) * CFrame.Angles(0, 0, rad(-25)), MOSS_LIGHT)
P("SproutLeaf2", B, nil, Vector3.new(0.22, 0.04, 0.12), CFrame.new(0.49, 1.5, 0.25) * CFrame.Angles(0, 0, rad(25)), MOSS_LIGHT)
P("SproutBud", B, Enum.PartType.Ball, Vector3.new(0.17, 0.17, 0.17), CFrame.new(0.38, 1.58, 0.25), C(255, 160, 200), { accent = true })

-- crystals (accent): a diamond shaft and a ridge tip of two wedges
local function crystal(name, base, w, h)
	local frame = base * CFrame.Angles(0, rad(45), 0)
	local tip = w * 0.8
	P(name, B, nil, Vector3.new(w, h, w), frame * CFrame.new(0, h / 2, 0), CRYSTAL, { accent = true })
	P(name .. "TipA", "WedgePart", nil, Vector3.new(w, tip, w / 2), frame * CFrame.new(0, h + tip / 2, -w / 4), CRYSTAL, { accent = true })
	P(name .. "TipB", "WedgePart", nil, Vector3.new(w, tip, w / 2), frame * CFrame.new(0, h + tip / 2, w / 4) * CFrame.Angles(0, rad(180), 0), CRYSTAL, { accent = true })
end
crystal("Crystal1", CFrame.new(0, -0.15, 0.6) * CFrame.Angles(rad(20), 0, 0), 0.3, 0.75)
crystal("Crystal2", CFrame.new(-0.36, -0.25, 0.6) * CFrame.Angles(rad(25), 0, rad(28)), 0.22, 0.5)
crystal("Crystal3", CFrame.new(0.38, -0.3, 0.6) * CFrame.Angles(rad(25), 0, rad(-30)), 0.2, 0.42)
crystal("Crystal4", CFrame.new(-0.98, 0.05, 0.22) * CFrame.Angles(rad(5), 0, rad(20)), 0.18, 0.36)
crystal("Crystal5", CFrame.new(-0.8, 0.05, 0.32) * CFrame.Angles(rad(10), 0, rad(-8)), 0.13, 0.24)

model.WorldPivot = CFrame.new()
model.Parent = PM
local _, size = model:GetBoundingBox()
return string.format("parts=%d box=%.2f x %.2f x %.2f", count, size.X, size.Y, size.Z)
