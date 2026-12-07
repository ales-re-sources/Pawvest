-- TR2: the Golden apple tree, 8 fruit slots (CropConfig tree.Cap) on a 2 x 2 block (TR4). Behind the GoldenBonsai switch it is the
-- Cloud bonsai (BonsaiTree, the user's choice): golden apples under flat olive leaf pads with gold highlights; without it, the
-- Apple's round crown in gold (FruitTree).
local ReleaseConfig = require(script.Parent.ReleaseConfig)
local C = Color3.fromRGB

if ReleaseConfig.On("GoldenBonsai") then
	return require(script.Parent.BonsaiTree).make("GoldenApple", {
		bark = C(98, 70, 50), limb = C(114, 82, 58), stalk = C(110, 80, 44), fruitLeaf = C(120, 176, 70),
		leaves = { C(84, 124, 58), C(112, 150, 62), C(176, 174, 62) },
		fruit = C(239, 178, 40), facet = C(255, 214, 88), shine = C(255, 240, 170), unripe = C(170, 192, 92),
		unripeFacet = C(198, 214, 124), d = 0.64, petal = C(255, 228, 234), petalTint = C(246, 158, 186), blossomCentre = C(240, 192, 64),
		glint = C(255, 226, 120),
	})
end

return require(script.Parent.FruitTree).make("GoldenApple", {
	bark = C(124, 94, 66), limb = C(140, 106, 72), stalk = C(110, 80, 44), fruitLeaf = C(120, 176, 70),
	leaves = { C(92, 148, 62), C(120, 168, 70), C(78, 132, 66) },
	fruit = C(239, 178, 40), facet = C(255, 214, 88), unripe = C(170, 192, 92), unripeFacet = C(198, 214, 124), d = 0.64,
})
