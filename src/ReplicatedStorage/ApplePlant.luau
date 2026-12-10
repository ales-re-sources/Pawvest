-- TR2: the Apple tree, red apples, 8 fruit slots (CropConfig tree.Cap) on a 2 x 2 block (TR4): the open staked orchard tree
-- (OrchardTree, the user's choice), whose apples start as blossoms at their own spots.
local C = Color3.fromRGB

return require(script.Parent.OrchardTree).make("Apple", {
	bark = C(104, 76, 56), limb = C(122, 92, 66), stake = C(178, 142, 94), tie = C(60, 130, 70), stalk = C(92, 66, 42),
	fruitLeaf = C(98, 168, 72), leaves = { C(62, 126, 58), C(80, 146, 62), C(80, 146, 62), C(104, 166, 70), C(128, 182, 76) },
	fruit = C(206, 48, 44), facet = C(232, 96, 72), shine = C(250, 160, 140), unripe = C(146, 184, 76),
	unripeFacet = C(176, 204, 108), d = 0.62, petal = C(255, 228, 234), petalTint = C(246, 158, 186),
	blossomCentre = C(240, 192, 64),
})
