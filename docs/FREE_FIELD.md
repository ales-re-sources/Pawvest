# Pawvest — Free field (FF)

*Status: scoped, nothing built. Milestone row: ROADMAP → FF (high priority: right after FM5, the Bush Hunt's wild garden). The current field: GDD §7.9.*

## 1. Why and the decisions
Today every plant takes one 5.5-stud square of the 78-square grid (a tree a 2 × 2 block), and a field pet stands on a square with a
stepped reach for each working aptitude: its own square (Lv 1–7), the plus (8–13), the 3 × 3 block (14–20). In the **free field**, a plant takes a **small circle at a
free position** on open soil, and a pet has a **circular radius that grows with level**. The player still **buys squares** to grow the
field. The free field ships as an **A/B test** against the grid.

**Why try free placement?** In FM campaign 1, 8 of 138 hatchers reached planting and 86% of newcomers used touch. That leaves open
whether players understood what to do when they saw the field. FF tests whether choosing where crops grow around a pet gives players
a reason to plant, harvest and come back. [First-minute baseline](ROADMAP.md#fm--first-minute-and-tutorial-from-ad-campaign-1-2026-11-2829)

- Both layouts have Roblox precedents. Two garden games let players choose spots within beds. Three farming games document
  planting by tile or block. These five examples illustrate the range of designs. No market-wide count or public Roblox
  retention comparison by placement rule was found. [Grow a Garden](https://gamertweak.com/cant-place-seeds-in-grow-a-garden/) ·
  [Garden Horizons](https://beebom.com/how-to-get-trowel-in-garden-horizons/amp/) · [Farmstead](https://farmstead-roblox.fandom.com/wiki/Wheat_Seeds) ·
  [Islands](https://robloxislands.fandom.com/wiki/Plow) · [Welcome to Farmtown](https://welcome-to-farmtown-2.fandom.com/wiki/Seeds)
- Players describe pride in a garden they arranged, frustration with touch placement, and difficulty picking a crop in dense foliage.
  One Alchemy Garden player uses freehand for flower clusters and the grid for crops they harvest. These accounts motivate checking
  both the first seed and a mature patch on a phone. [Garden showcase](https://www.reddit.com/r/growagarden/comments/1mernhd/) ·
  [Touch placement](https://www.reddit.com/r/gardenhorizons/comments/1ri34sq/) · [Crowding](https://www.reddit.com/r/growagarden/comments/1lnc9n3/) ·
  [Grid and freehand in one garden](https://steamcommunity.com/sharedfiles/filedetails/?id=3454851483)

Decided (the user, 2026-12-08):
- **Density: a footprint per crop.** Small crops pack several to a square (Potato, Lettuce), big ones about one (Melon, Pumpkin), and
  trees stay big. Income is balanced **per area**: a field is worth about what it is now, and packing well is the skill.
- **Placement: free, no overlap.** A ghost circle (green / red) and an optional soft snap. The server refuses a circle that overlaps
  another plant or leaves the open squares.
- **A/B: new profiles only.** Existing players stay on the grid. If the free field loses, the free fields are **converted back** to one
  plant per square, and the extra plants are refunded (§6 FF2).
- **Pet radius** grows with every level of the relevant working aptitude through level 20.
- **Dev account:** `Lekzdrh` (and every admin) can switch their own field between the two modes, both ways, live and in Studio, at
  any time (§5).
- **Barn and mastery count plants**, as now: each plant is still one manual harvest, the work players feel, so a dense crop fills the
  barn and earns its stars faster.
- **Crows stay as they are** (at most 1 crop per absence). Crows and pests get rethought in their own milestone (EV2f).
- **On a win, everyone is converted:** existing players get a popup explaining the new field and are switched; the grid rules are then
  removed, so only one field is maintained.
- **Priority: high,** beside the Bush Hunt work and just below it: FF follows FM5 (the wild garden). Only findings of the ongoing ad
  campaign go before it.

## 2. What it touches
There is no scene work: the client builds the whole field in code (`PlotView`). The square model is built into these parts:
- **Storage** (PROTOCOL → Garden; cleanup and migration in `GardenField.fieldOf`): `Field.Squares["n"]`; `FieldPets[uid].Square`; a
  tree stored on its anchor square. The keys are square numbers.
- **Server** `GardenField.luau`:
  - Plant / Harvest / Uproot / PlacePet each take a square;
  - `tendingStrength`, `guardStrength`, `coverOf` and `blockBest` find the strongest pet per square;
  - `settle` runs tending and crows per square; `tendOnline` keys its ripe-since timers by square;
  - `PlotField` / `State.field` send a 78 × 2-char crops string and maps keyed by square.
- **Geometry:** `CropConfig` (`Cell`, `SquareAt`, `TreeBlock`, `TreeAnchors`, `TreeCover`, `Reach`), `PetConfig.ReachShape`,
  `GardenConfig.FieldPitch`.
- **Client:**
  - `PlotView`: the pieces `sq1..78` / `grow1..78`, `squareSpot`, `SquareAt`, the borders, corner brackets and select outline, a pet at
    its square's corner;
  - `FieldHand`: the square card, the hand bar, picking (`squareUnder`), the (E) prompt and pet placement;
  - `FieldRings`: one ring per square, plus its own copy of the border rule;
  - `FieldPetIdle` / `PetRoutine`: the shuffle along the square's edges; the harvest hop is already position-based;
  - other readers: `GardenSummary`, `SeedStallClient`, `GardenView` (test field), `PetDetail` ("1 / 5 / 9 squares"), `OnboardService`.
- **Tools:**
  - `economy.py` and `economy_ev.py` price everything in net Coins per **square-hour** and count reach in squares;
  - about 25 `tools/*` scripts (integration checks, photo sets, the perf probe) use `SquareCFrame`, `Reach` or the crops string.
- **Splits:** the only one is the FM3 arrow split (`HuntConfig.ArrowGroup`, `UserId % 2`). UserId parity is taken, so this split gets
  its own salted hash: otherwise its groups would line up with the arrow split's.

## 3. Architecture: one placement engine, two rule sets
Every field is stored as positions. `Field.Mode = "grid" | "free"` chooses the rules. There are no two storage formats to keep alive
through the test.
- **Storage:**
  - `Field.Plants[N] = { Crop, Grown, X, Z, … }`, keyed by the planting number `N`, which is already unique and already seeds the rolls;
  - X and Z are field-local coordinates;
  - a tree keeps `Fruit / Next / Picks`;
  - `FieldPets[uid] = { X, Z, Job }`.
- **Grid mode** is exactly today's game:
  - every position is a square centre, one plant per square, a tree on its block's centre;
  - a pet can work a planted square. A tree is in reach if the pet reaches any square in its 2 × 2 block.
- **Free mode:**
  - each crop has a footprint radius `r_c` (CropConfig), measured from its art (`radiusOf`, as in `TomatoPlant`);
  - a plant is valid if its circle lies inside the union of the open squares and overlaps no plant and no pet's body circle; its
    centre therefore always lies in an open square;
  - a pet covers the plants whose centre lies within `R(level)`;
  - per plant, the strongest Tending pet and the strongest guard count (ties to the lower uid), as today.
- **`FieldGeometry`** (ReplicatedStorage), shared by the server and every client: circle inside the open area, overlap, nearest free
  spot (soft snap), plants within a radius, square ↔ point, the strongest pet per plant. It replaces `FieldRings`' copy of the border rule.
- **Converters:**
  - grid → free keeps the plants. A pet sharing a crop's square gets a valid spot nearby. If the field has no room, the pet returns
    to the player's collection;
  - free → grid: §6 FF2. The admin switch and a lost test both use it.

## 4. Economy
- **Sale ∝ footprint area**, calibrated at an assumed packing efficiency η ≈ 0.75 (the share of open soil a player's plants cover). A
  field's Coins per hour stay about today's. FF5 telemetry measures the real η.
- **Pet radius** uses the Tending level for harvest reach and the Pest Control level for guard reach. FF0 sets the curve against
  today's 1 / 5 / 9-square coverage and checks that each level through 20 increases reach.
- **Knock-ons:**
  - **Barn and mastery** keep counting plants (decided, §1). Small crops give more, cheaper units, so the barn fills faster and a dense
    crop earns its stars up to about 4× faster. FF0 checks that against the economy targets (`economy.py check`) without changing the rule.
  - **Harvest taps:** more plants mean more taps. Free mode gets a drag-to-harvest stroke; the Wheelbarrow (D2) stays the paid
    harvest-all.
  - **Requests** are sized from the sale and adapt by themselves.
  - **Crows:** unchanged, at most 1 crop per absence, so a dense field loses relatively less. Accepted until crows and pests are
    rethought (EV2f).
- **Tools:** `economy.py` / `economy_ev.py` move to area units, with η as a parameter.

## 5. Dev account and admin switch
- **Admin panel button "Field: Grid / Free"** (`AdminPanel`). The server checks `AdminConfig.IsAdmin`, then converts **the caller's own
  profile** in either direction with the §3 converters. It works live and in Studio, so `Lekzdrh` can compare the modes at any time.
- **Studio:** the Workspace attribute `FieldMode` forces the mode of new profiles in a playtest (like `ArrowGroup`).
- **Field test:** `AdminFieldTest` already fills plots, also live. It gets a dense free-mode fill for the performance runs.
- A switched profile is outside the experiment. The dev account is already excluded from telemetry.

## 6. Milestones
Each milestone follows the workflow: design check → hard acceptance checks → implement → Studio validation → status and commit. Free
mode stays behind `ReleaseConfig` `FreeField` until FF5.

**FF0 — Numbers and feel** (≈ 1–2 sessions)
- Measure every crop's footprint and settle §4 (`R(L)`, η, the area prices).
- Compare what selling the four starter potatoes buys in each mode, including how many seeds the player can buy to replant.
- A throwaway Studio prototype on one plot, not committed:
  - On a real phone, give each first-time tester either grid or free for their first look. Match the camera, prompt, four potato seeds
    and pet, with room in reach in both modes. Before explaining the controls, ask “What would you do here?” Record what they expect.
  - Let them plant unaided. Ask them to put the second potato close to the first and inside the pet's reach. In a mature patch,
    have them point out the potato they want, then harvest it. For each task record first-tap success, time, refusals, wrong targets
    and any help needed. Watch where they tap versus where the free-mode preview appears at their feet. Also check mouse placement.
  - Repeat the phone check after fixing any recurring free-mode difficulty. Proceed when newcomers can plant unaided as readily as
    on the grid, deliberately place the second crop and pick the intended ripe one.
  - the Part count of the densest field on all 8 plots (plants are 60–134 Parts each).
- Done when the user approves the numbers and the feel.

**FF1 — Positions in storage, grid mode only, nothing visible changes** (≈ 3–4 sessions; **the riskiest milestone: it rewrites every
live field**)
- A profile `Version` migration: `Squares` → `Plants`, pet squares → positions.
- The handlers take a position or a plant id. The plot feed and `State` carry a plant list. Every reader and tool helper is updated.
  PROTOCOL is updated.
- Checks:
  - a migrated live snapshot keeps ripe times, pet coverage and borders. Check a pet sharing a planted square and a pet reaching
    just one corner of a tree's block;
  - the integration check tools pass;
  - a fresh profile and the old-field conversion still work.

**FF2 — Free mode on the server, converters, admin switch** (≈ 2–3 sessions)
- `FieldGeometry` validation, the pet radius, and the refusals `overlap` and `outside`.
- Economy in area units, then `economy.py check` and `pin`.
- **Free → grid converter:**
  - in each open square, keep the plant whose centre lies in it: the ripest, then the most valuable;
  - every other plant goes to the barn if ripe (past the limit), otherwise its seed comes back;
  - a tree that does not fit becomes a sapling again (as `fieldOf` already does);
  - a pet goes to the nearest free square, otherwise off the field;
  - a line in the join notice tells the player.
- The admin switch (§5).
- Take a snapshot first. Switch fixtures both ways, including a full field with a pet sharing a crop's square. Account for each
  plant and pet after each switch, and verify that each displaced plant yields its crop or seed refund exactly once.

**FF3 — Free mode on the client** (≈ 3–5 sessions)
- **Placing:** a ghost circle under the pointer (on touch, at the spot the player stands on), with a soft snap of up to about 1 stud.
- **Picking:** the plant whose circle holds the point, with a margin on touch.
- **Plant card:** a plant card replaces the square card; locked squares keep the Buy card.
- **Hand bar and prompt:** Seeds, Basket, drag-harvest and the (E) prompt.
- **Rings:** sized to the footprint; only the ripe ones plus the 4 nearest growing.
- **Pet reach:** rarity-coloured circle outlines; a held pet shows its circle.
- **Pet idle:** stays inside its circle.
- **`PetDetail`:** the radius replaces the square count.
- **Texts:** cs / en, then `loc.py` build / check / lint.
- Check: every control through the real UI, on desktop and in the phone emulator.

**FF4 — Density performance** (≈ 1–2 sessions)
- 8 dense plots on desktop and the phone: Parts and frame time.
- If needed: proxies or a shorter full-art distance for small crops, and art scaled to its footprint.

**FF5 — A/B launch** (≈ 1 session, then calendar time)
- **Assignment:** `FieldConfig.Mode` is decided once at profile creation (stored, sticky) from `hash(UserId, "field1") % 2`. Existing
  profiles are always `grid`.
- **Telemetry,** following the `ArrowSplit` pattern:
  - `FieldSplit`: session minutes per group, new / returning;
  - the group as a custom field on the `GardenStart` funnel and on `Return`;
  - `FieldPlace`: placements and refusals;
  - η, sampled on leave.
- **Metrics:**
  - **Primary outcome.** In each group, what share of all assigned newcomers plant and then harvest during their first session?
    Count each newcomer once, including those who never visit the garden.
  - **Secondary measures.** Session length (including the shares still playing at 5 and 15 minutes), garden minutes, day-1 and day-7
    return, and field Coins per hour. Also track squares bought by day 3 and refusals per placement, with touch and desktop breakdowns.
- **Before launch**, use the post-FM grid baseline to set the smallest worthwhile plant-then-harvest and D1 lifts (percentage points),
  the acceptable D7 decline and touch/economy guardrails. Size the cohorts for both lifts and fix the enrollment target before looking
  at results. If the budget only supports the primary outcome, report the return estimates as exploratory.
- **Measuring return.** Record mode and first-join UTC date at assignment, plant and harvest within that first session, and whether
  each newcomer plays on UTC day +1 or +7 from first join. Count each account once per day. Use every assigned newcomer whose window
  has closed as the denominator, including those who never planted. The existing `GardenStart` funnel spans sessions and `Return`
  measures time since last quit, so neither event alone supplies these cohort rates. [Telemetry definitions](TELEMETRY.md)
- **Retention decision for FF6.** After both windows close, report free minus grid in percentage points with 95% confidence intervals.
  Call D1 improved if the test was sized for it, the estimated lift meets the agreed minimum and its interval excludes zero on the
  positive side. Check that the D7 interval rules out the agreed decline and that the touch and economy guardrails pass before rollout.
  A better first-session harvest rate or more garden minutes alone establishes no return lift. If retention is inconclusive, keep
  existing players on grid and decide whether a follow-up is worth running. Any measured lift applies to the whole free-field design,
  including density and pet reach.
- **Other splits:** the FM5 wild-garden split needs an independent salt; log both, or run them one after the other.

**FF6 — Decide** (≈ 1 session)
- **Win:** every profile goes to free mode. Existing players are switched at their next join using the §3 conversion rules and get
  a one-time popup explaining the new field. The grid rules, the converter's grid side and `FieldSplit` are then removed (≈ 1 more
  session), so only one field is maintained.
- **Lose:** every free-mode profile is converted at its next join (FF2 converter); new profiles get the grid.

## 7. Cost
- **Work:** ≈ 11–18 sessions before the test runs, plus 1 to decide. FF1 and FF3 carry most of the size and risk.
- **Ads:** provisional budget ≈ $150–250. FF5 checks which first-session and D1 lifts that budget can detect.
- **During the test:** every field feature (D2 Wheelbarrow, EV2f guards, hybrids) must work in both modes. Keep a **field feature
  freeze** for the test window.
- **Economy:** η comes from real play. A wrong guess moves field Coins per hour by roughly ± 15–25 % until the η telemetry corrects it.
- **Data:** FF1 rewrites every live field, and a lost test rewrites every free field. Both follow TESTING.md (snapshot / fixture).
