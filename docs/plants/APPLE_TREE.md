# Apple tree growth art (Apple, Golden apple)

[Shared authoring and Studio player](../PLANT_GROWTH.md) · [Status](../PLANT_GROWTH.md#crops-and-status) · gameplay: [EXPANSION §5.4](../EXPANSION.md)

## Selected design

**A round crown** (chosen by Ales from three static studies, [Apple](../art/apple/ripe-studies.jpg) /
[Golden](../art/apple/ripe-studies-golden.jpg), `apple_ripe_studies.luau`): a straight trunk with three root flares, three short limbs
and a leader under a ball of 14 stud leaf clumps (a core, a lower ring of six, an upper ring of five, two on top); the apples hang on
short stalks under the crown's lower ring. **On a 2 × 2 block (TR4):** the layout is authored at the old 1 × 1 size and every Part is
scaled × 1.6 when emitted (apples × 1.3, the crown spread × 1.1): about 11–12 studs tall beside a 5.2-stud avatar, every Part inside a
5.1-stud radius of the block's middle (the block's edge is 5.5).
Rejected: **B open vase** (apples in the open middle, easiest to count) and **C tiered** (storybook stacked tiers).

The **Golden apple** is the same tree in another palette (Ales's choice): gold apples, warmer leaves and bark; both trees hold 8 fruit. One recipe, [`FruitTree`](../../src/ReplicatedStorage/FruitTree.luau); `ApplePlant` / `GoldenApplePlant` only pass the palette. Both are redrawn (below): the round crown stays only behind the switches.

## Redraw: orchard Apple, bonsai Golden apple, bloom (approved)

Both trees get a new shape (approved by the user, 2026-12-07; `ReleaseConfig` `AppleOrchard` and `GoldenBonsai` on). With a switch
off the tree is the round crown above (`FruitTree`, unchanged). Both new builders keep `FruitTree`'s interface
(`SetTree`, `SetGrowth`, `fruitSlots`, `BuildProxy` with fruit) and share the fruit slots and the bloom,
[`TreeFruit`](../../src/ReplicatedStorage/TreeFruit.luau).

**Bloom** (the user, after the apple life cycle: mature tree → tree in flower → tree with fruit). **Rule: the flower is part of the
fruit**, never of the tree: each slot's blossom opens at the spot where its apple will hang and turns into it. A bare mature tree's
next apple starts the bloom: every slot opens a blossom (white-pink petal plates, a gold centre; palette `petal`, `petalTint`,
`blossomCentre`) a moment apart over the first 12% of that apple's growth, facing out and up. From 30% the petals drop and fall, the
centre turns green and swells into the fruitlet (30% of an apple) at the same spot, and slot 1 grows into the apple. While apples
hang the empty slots keep their fruitlets; a pick back to bare blooms again. Slots hang where the canopy does not cover them, so the
blossoms show from the side and from above. Reviewer life (`TreeFruit.setGrowth`): mature by 45%, bloom and first apple to 65%, the
other seven to 100% (the 50% still is in full bloom). 8 Parts per slot (stalk, apple, facet, shine, leaf, two petal plates, centre).

### Apple: orchard tree (behind `AppleOrchard`)

The user's pick (study "Apple v2", [still](../art/apple/reshape-apple-v2.jpg)), after a photo of a real young apple tree: a thin
trunk tied to a full-height stake, seven thin scaffold branches fanning up and out (one low limb) plus a leader, each with a side twig;
small leaf clusters along every branch leave the crown open. Recipe [`OrchardTree`](../../src/ReplicatedStorage/OrchardTree.luau).
- **Structure:** the tree grows from about a third of its size (the stake is rigid); each branch grows out to its middle, then to
  its tip while the twig sprouts, leaves opening as the growing end passes them (branches 10–50% to 32–76%; the leader from the
  sapling, with its tuft).
- **Fruit:** each apple hangs on a short spur 0.42 (authored) to the side of its branch, out from under the leaves (slots 1–6 on six
  branches, 7–8 near the tips of the low limb and branch 2).
- **Seeds:** three crown tendencies, a mirror, branch mid / tip offsets, leaf offsets, blossom timing and turn; the leaves' own
  scatter is authored (the same for every planting).
- **Geometry:** 154 Parts (trunk, 3 roots, stake, tie, 7 × (3 rods + 9 leaf clusters), 8 × 8 fruit); 19 trees = 2 926. Max radius
  5.11 over six seeds × three masses × 101 ages. Proxy 25 / 58 / 74 Parts. Fixed ring height 13.4, review framing 12.2.
  [Five stills](../art/apple/orchard-growth.jpg) (0 / 20 / 50 / 75 / 100%, seed 1), [bloom](../art/apple/orchard-bloom.jpg).

### Golden apple: Cloud bonsai (behind `GoldenBonsai`)

Chosen by Ales from three richer static studies ([row](../art/apple/reshape-row.jpg), `golden_apple_ripe_studies.luau`): a thick
S-curved trunk with five exposed roots and five elbowed branches, each ending in a flat cloud pad (three wide flat base clumps, three
smaller on top, one gold highlight) at its own height; olive leaves, gold apples hanging at the rims of the four lower pads (slots 1–4
at one end of each, 5–8 at the other), the lowest at chest height. Rejected: **A flame crown** (twisted trunk, teardrop crown turning
gold at the tip) and **B lantern parasol** (silver trunk, flat dark dome, apples in a ring from the rim). Recipe
[`BonsaiTree`](../../src/ReplicatedStorage/BonsaiTree.luau).
- **Structure:** the whole tree grows from about a third of its size; the trunk's S deepens as it grows; the crown pad is a tuft on
  the sapling; the lower pads' branches grow out to their elbow, then up, and the pad opens at the tip (base, top layer, highlight in
  turn; pads 1–4 from 12–50% to 36–78%).
- **Seeds:** three crown tendencies (height, width), a mirror, trunk-bend, pad and clump offsets, blossom timing and turn.
- **Golden shine** (user request; palette `glint`): each ripe apple's skin gets Reflectance 0.12 and a `GoldGlint` ParticleEmitter
  (sparkle stars up to 0.6 studs on its block faces, ZOffset 0.5 so the face does not hide them; 0.8/s, 0.5–0.8 s, LightEmission
  0.85), off and cleared while the slot is not ripe; a full tree ≈ 6 glints/s. The mid proxy keeps the sheen, no emitters. A
  confirmed harvest bursts 16 gold flecks from the crown (`PlayHarvest`).
- **Geometry:** 121 Parts (4 trunk, 3 knots, 5 roots, 5 × (2 branch rods + 7 clumps), 8 × 8 fruit); 19 trees = 2 299. Max radius
  5.15 over six seeds × three masses × 101 ages. Proxy 36 / 52 / 68 Parts (no roots, stalks, shines, fruit leaves or blossoms).
  Fixed ring height 12.2, review framing 10.9. [Five stills](../art/apple/golden-bonsai-growth.jpg) (0 / 20 / 50 / 75 / 100%,
  seed 1), [bloom](../art/apple/golden-bonsai-bloom.jpg).

## Two growths

A tree is perennial: a pick takes the fruit and leaves the tree as it was.
- **Structure** 0..1: the whole tree grows from about a third of its size (`u`), the sapling's leaf tuft starts larger so a young
  tree reads; limbs extend, the leaf rings open in turn (lower ring 12–65%, upper 32–88%, top 50–90%). The leader always runs from the
  trunk into the core tuft (its top moves from the tuft's middle to the mature leader top between 40 and 80%), so the tuft never floats
  above the trunk while the tree grows.
- **Fruit slots** 1..`tree.Cap` (8 on both trees: slots 1–4 low around the crown, 5–8 between them and higher), one apple each: slots 1..`fruit` ripe, slot `fruit + 1` growing (small
  and green, swelling and turning red / gold over its second half), the rest empty. Every slot has a stable id, a seeded mature
  stalk `attachment` and its `parts` (`plant.fruitSlots`); Parts carry `PlantRole` and `FruitSlot`.

`SetTree(structure, fruit, nextGrowth)` poses both. `SetGrowth(g)` is the reviewer's whole life: mature and bare at 60%, then the slots
fill one by one to the cap at 100% ([five stills](../art/apple/growth-stills.jpg): sapling / young tree / mature / one ripe and one
growing / full; [pick and regrowth](../art/apple/pick-regrow.jpg)).

**In the field** (`PlotView:treePose`, from the plot feed's `plants[sq]` = window + `fruit` / `young`): young → the window runs from
planting to the first fruit (structure to `tree.First`, then the first apple); bare → the window is the next apple; with fruit hanging
the window is closed, so the next apple shows only once the tree is bare. A synthetic feed without `fruit` reads the stage digit
(1 young, 2 bare, 3 all slots ripe). Mid-detail proxy: stage 1 young tree, 2 bare, 3 with the ripe apples (no root flares, stalks or
fruit leaves).

## Geometry

Parts: 8 wood + 14 clumps + 4 per slot (stalk, apple, 45°-turned facet, leaf) = **54** on both trees (a field of 78 holds at most 19
trees: 1 026). Seeds vary lean, crown yaw, clump offsets and sizes, limb and apple yaws, and cycle three crown tendencies (round, taller,
wider). The harvested mass scales the apples (cube root), not the tree. Max radius 4.65 over six seeds × three masses × 101 ages and
every fruit pose; ripe height 11.0–11.8 studs. Fixed ring height 12.8, review framing 11.8, free-standing (seeded rotation). The field
draws the block as one patch of planted soil (PlotView `buildSquare`, by the anchor). Checks: `apple_growth_checks.luau` (Edit; radius, seeks, pick and
regrowth restore the same tree).
[In the field](../art/apple/in-field.jpg): young, bare, picked and full Apples and a full Golden apple on one plot.
