# Pawvest — Roadmap

Status and order; "What next?" is answered from here. Design lives in [GDD.md](GDD.md) (the game as built), [STAGES.md](STAGES.md),
[EXPANSION.md](EXPANSION.md) (pet-garden direction, drops), [ECONOMY.md](ECONOMY.md) (numbers),
[PLANT_GROWTH.md](PLANT_GROWTH.md) (crop art, **per-crop status**), [HYBRIDS.md](HYBRIDS.md), [THUMBNAILS.md](THUMBNAILS.md). Old scopes and
validation logs are in git only: `git show 87b1d3c:docs/ROADMAP.md` (up to S8, E1), `git show 44431fe:docs/ROADMAP.md` (P4, U1–U5, FA, EV2, E0, CG).

## Workflow
Per AGENTS.md (design check → scope with hard acceptance checks → implement → Studio validation → status + commit). A design change found
while building goes docs → ROADMAP → code. Finished milestones shrink to one line in "Done"; as-built design goes to GDD / STAGES.
Status levels: **Implemented** (code in `src/`, committed), **Studio-validated** (every check passed in an MCP playtest), **Live-validated**
(checked on a published server with real DataStores; nothing is yet).

## Status

| # | Milestone | Impl. | Studio | Live |
|---|---|---|---|---|
| M0–M5, R | Foundations, medals, talents, economy, unlocks, challenge coins, boards | ✔ | ✔ | – |
| H1, H2, S1–S8 | Hub, stud checkpoints, stage framework, Quick Respawn, obstacle kit, Worlds 1–3 (15 stages), Triple Jump + Dash | ✔ | ✔ | – |
| P1–P4 | Pets, growth looks, pet page and names, traits (multi-client look open) | ✔ | ✔ | – |
| P2, E1.0–E1d, FA, FX | Pet garden, client-drawn plots, crop field (every player's), field pets, 8 plots × 78 squares | ✔ | ✔ | – |
| E2, E4-thin | Obby seeds, crows and Pest-control guards | ✔ | ✔ | – |
| T1a, T1b, L1–L3 | Telemetry; localization (English + Czech) | ✔ | ✔ | – |
| G1 | Player guidance hints (awaits the user's check in play) | ✔ | ✔ | – |
| U1–U5, MU1 | Garden / pet UI, responsive HUD (physical touch and multi-client open) | ✔ | ✔ | – |
| EV | Engagement-first economy: EV1 model, EV2a numbers, EV2b talent bundles, EV2e egg timing; EV2c, EV2d, EV2f after 1.0 | ✔ | ✔ | – |
| EV3 | Crop mastery (crop levels replace Renown, quests, crop upgrades, first-hour payouts) | ✔ | ✔ | – |
| OG, OG2, OG2b | Crop timing: offline ×1, online ×2, 24 h cap | ✔ | ✔ | – |
| ST, SH | Rotating seed stall; Harvest Hall and plot likes | ✔ | ✔ | – |
| FB, FB2, FB3 | Stage rating (signboards + popup), feedback box | ✔ | ✔ | filter check open |
| E5 | Request board, ledger on join, onboarding, garden telemetry | ✔ | ✔ | – |
| EG, FL, FD | Egg ladder (gems), flatter crop ladder, food trains a pet to half its max | ✔ | ✔ | – |
| CG1–CG21 | Plant growth art, 19 crops, all in the field ([per crop](PLANT_GROWTH.md#crops-and-status)) | ✔ | geometry + PlotView pass, all stills approved; phone performance and second client open | – |
| CP | Crop page redesign | ✔ | ✔ | – |
| HX0 | Hybrid plants: look prototype (Studio reviewer only) | ✔ | ✔ | – |
| TR | Fruit trees: perennials on a 2 × 2 block, a stall tree and a rare obby tree ([EXPANSION §5.4](EXPANSION.md)); the first update after 1.0 | TR0–TR4 | ✔ (phone, Czech review open) | – |
| PL | Field pet life: idle motion (PL1), eyes: blink + shut in a nap (PL2), owner reactions (PL3a), jobs (PL3b), followers (PL4) | PL1–PL3a, PL4 | PL1 (2 pets; full field and phone open), PL2, PL3a, PL4 (the user's look in play open) | – |
| TD | Online tending: Tending pets also harvest and replant while the owner is online | steps 1–5 | server rules, messages, hop and pop (also from a second client), texts (Czech review open) | – |
| HX1 | Hybrid breeding mechanic ([HYBRIDS.md](HYBRIDS.md)): main rules decided, numbers open | design only | – | – |
| FF | Free field: circle placement, pet radius, A/B against the grid ([FREE_FIELD.md](FREE_FIELD.md)) | scoped | – | – |
| K1 | First-hour fixes (kid playtest 2026-11-01): Stage 5, G1 fallback, Double Jump world reward, hatch panel done; the rest is measured in M6a | partial | partial | – |
| TH | Store thumbnails ([THUMBNAILS.md](THUMBNAILS.md) §8–9): logo, release candidates A1–A3, C1–C3; stud sign decision, grid tile test, kid test open | partial | – | – |
| M6a | Soft launch + World 1 balancing (balanced by feel 2026-10-30; live test open) | – | – | – |
| MU | Mobile UX check | – | – | – |
| SP | World gate stage panel (GDD §3): sliding panel, 5 stage rows with thumbnails and a goal line; SPT1–SPT15 curated thumbnails | SP0 | SP0 (desktop, iPhone landscape emulator) | – |
| S9, S10, M6b, S11, M7, trading | Wall Jump + Glide, World 4, final balancing, bonus stages, monetization, trading (after 1.0) | – | – | – |

## Next
**1.0 = a long engagement loop + basic social competition; then the game goes public** (decided 2026-11-17, the user). All of it is built
(EV3, ST, E5, SH, FB, EG, FL, FD). **Not in 1.0:** obby time calibration (M6b; the obby stays as built), the comfort shop (D2: 1.0 ships
without monetization), Sunshine (EV2c), World 4, the HX1 build.

**Start here:** FM3 (ad test; FM1, FM2 and the arrow split are Studio-validated and wait for its new players; the FM4 Bush Hunt ships with it, the Water Garden's per-player water and bridge not checked with two clients); then **FM5 the wild garden** (BUSH_HUNT §11: the bee and rabbit prototype, split-tested on the next new-player cohorts); then **FF the free field** (FREE_FIELD.md; beside the Bush Hunt work, just below it in priority; only ad-campaign findings go before it); then the release gates below, MU first.
*Update this line whenever a milestone finishes.*

**Road to 1.0** (in order):
0. **Alongside, now: M6a soft launch** (friends, then unlisted; unlisted needs no TH) on the current build: real finish times, T1a / T1b on
   the Creator Dashboard, a first retention baseline, the live checks tagged [1.0] under "Open items".
1. **Release gates, then public:** MU (adds the Hall and a full field on a real phone), TH1 + THU, the Czech review of every new text, the M6a
   live checks, "Before Max Players 8" under "Open items", then Max Players → 8 (a place setting).

**After 1.0** (a drop every 1–2 weeks, EXPANSION §14; order provisional): **TR Fruit trees first** (the user, 2026-11-27), D2 Comfort shop (M7) with EV2c Sunshine, then M6b obby time
calibration, D1 Critters, D3 Weekly, D4 Variants, D5 Kitchen, D6 Neighbours, D7 Pet depth, D8 World 4 (S9 / S10), D9 Estate, D10 Season 1;
EV2d, EV2f and the HX1 build when they fit. FF (free field) is not in this list: it comes before, after FM5 (Start here);
other field features freeze while its A/B test runs. **Accepted risk until EV2c:** the Tutorial repeat loop pays ~1 400 Coins / h (watch it in M6a
telemetry).

**Alongside, any time:** plant growth art (open crops and checks: PLANT_GROWTH; review = five snapshots, no animation capture), HX1 (design
only), TH, PL (field pet life; client only, started 2026-11-27), SP (world gate stage panel; SPT thumbnail curation one stage at a time).

### Release switches
`ReleaseConfig.Live` (ReplicatedStorage) keeps built content out of the published game, so the place can be published while it waits;
in Studio every switch is on (Workspace attribute `ReleasePreview` = true previews the published game). Release = set it to `true` and
publish. Studio-validated (2026-12-05: both states in a playtest, no errors or warnings).

| Switch | Off in the published game | Release |
|---|---|---|
| `BushHunt` | `BushHunt` and `WaterGarden` folders, the hub's `HuntPortal` and `ObbySign` go to ServerStorage on boot (HuntService); no `Hunt` remotes; HuntClient does not run; no FM3 arrow split | **on** (the user, 2026-12-06: ships with the pre-FM3 publish, with the arrow split) |

### FM — First minute and Tutorial (from ad campaign 1, 2026-11-28/29)
**Measured** (Sponsored Ads, $20, 260 new players, ages 16+ only; profiles + Creator Dashboard): 86 % of new players on touch (tablets
the largest group); half left within ~20 s without hatching the ready starter egg; 11 % still playing at 5 min; day-1 retention 0 %;
`GardenStart` hatch 138 → plant 8; Tutorial finished by 25 %, a world stage by 11 %. The Tutorial causes the most deaths (233, all falls,
most at checkpoint 2), then Stage 1 checkpoint 2, Stage 2's laser strip and `LavaFloorStage/Part_3`. Falls per session are about the same
on tablet, phone and computer: a skill gap of the average new player more than a touch gap (skilled 10–12-year-olds reached Stage 5 on a
phone without talents). Players who joined with another new player online stayed no longer than those who joined alone.
**Decided (the user, 2026-11-30):** the garden is the core and the obby leads to the best crops; no split into two games and no separate
platformer game. The store category (now Obby & Platformer; Simulator possible after 2026-12-05) waits for FM3.
- **FM1 First minute:** on a phone, a new player sees what the game is and has a first thing to do within ~20 s. **Studio-validated**
  (desktop and the phone emulator, fresh test profiles: egg + "Ready!" on screen at spawn, no notice; hatch = E + "Great!"; 4 Plant
  presses plant the 4 squares; field taps land under the finger; the Tutorial arrow after planting; no errors). Next: live-validate
  with the next new players (`GardenStart` hatch → plant rate; was 138 → 8). The spawn view already faces the hatchery with the ready
  egg in view; no camera change made.
  Found by playing it as a new player: a "Pens are gone" migration notice greets new players, the ready-egg marker hides within 25 studs
  (so on spawn), the egg toast says "go to your garden" while standing in it, hatching takes 4 taps, the Tutorial arrow shows during the
  plant step, and the incubator and field take only direct taps (no (E) prompt as at the stalls). Scope:
  - a new profile gets no pens notice (a pre-field profile still gets it once);
  - an (E) **Hatch** prompt on the own incubator while an egg is ready (hatches it and opens the reveal); the panel button and pod taps stay;
  - an (E) prompt on the own field for every player (first onboarding-only, made always available for consistency with Hatch):
    Harvest on the nearest ripe square, else Plant on the nearest empty one (the first version only switched the hand to Seeds,
    which on the phone looked like nothing happened);
  - field taps on touch aim where the finger is (TouchTapInWorld counts the top bar in: taps landed the top-bar height lower);
  - the next-stage (Tutorial) arrow waits until the plant step is done; during it the onboarding marker points at the own field;
  - "Great!" on the hatch reveal closes the Hatchery panel (unless another egg is ready); the egg-ready toast only away from the garden.
  Acceptance (Studio, fresh test profile; then the phone emulator): within 3 s the egg and a pointer are on screen, no notice; hatch in
  ≤ 3 taps; after the hatch only the field pointer / prompt leads on, and planting works through the prompt; the Tutorial arrow appears
  after planting; a veteran pre-field profile still gets the notice (code review); boot without errors or warnings.
- **FM2 Tutorial:** nearly impossible to fail (wider, lower jumps, closer checkpoints), Stage 1 gentle; later stages and medals stay the
  skill reward. **Studio-validated** (no-talent bot: the whole Tutorial with no fall, checkpoints in order, ~17 s; a step off a plate is back
  on it in ~1 s without the talent; Stage 1's pillar field and end pillars; coplanar audit clean; no errors). Built: Tutorial gaps 3, wider
  beams and zigzag pillars, checkpoint `27` before the beams, fall reset for everyone in the Tutorial; Stage 1's pillar field 1.5 studs wider,
  tops level, gaps ≤ 4.3 (STAGES §7.6). `tBase` kept (same length; the run is walking-speed bound). Next: live-validate with FM3's players
  (Tutorial deaths per run, finish rate; was 25 %).
- **T2 Garden telemetry (Studio-validated; live: the dashboard after FM3):** `SessionTime` (minutes per area: garden / stage / tutorial / hunt / hub, new / returning,
  platform) and an economy event for every Coin source and purchase (summed per SKU and minute); TELEMETRY.md. For FM3's garden-or-obby
  question; publish with FM1 / FM2. Checked: purchases, a refused one (nothing), a crop sale, the area split through the real Tutorial
  portal and Home / Garden buttons; session runs and requests go through the same `Grant` path (not played).
- **FM3 Ad test:** two small campaigns, garden images only vs obby images only; compare the share playing at 5 min, the plant rate and D1;
  decide the category, the thumbnail lead and the next ad images from it. **Scheduled:** $10 each, one after the other (in-game data
  cannot be split by campaign; compare by join date), both on weekdays: 2026-12-07/08 and 2026-12-09/10, three images each. Publish
  FM1 / FM2 before the first; **publish nothing player-facing from then until the second ends** (both must see the same game). Campaign 1
  ran on a weekend: day-1 return and session length compare to it only loosely.
  **Arrow split (the user, 2026-12-06; Studio-validated):** the Bush Hunt ships before the campaigns, so new players are split by UserId
  (`HuntConfig.ArrowGroup`): odd = after planting the hub / garden marker points at the Bush Hunt's portal until the first started hunt run
  (`HuntTried`), then as before; even = as before (the FM1 / FM2 baseline). Measured by `ArrowSplit` and the `GardenStart` funnel's CF01
  (TELEMETRY.md); ~130 new players per half show only a large difference. The Tutorial's display name is now **Obby Intro** (Czech "Obby
  rozcvička", the user); the stage key stays `Tutorial`.
- **FM4 Bush Hunt (Implemented, Studio-validated on desktop, the phone and two clients 2026-12-06 (the off-screen guide fix included; the Water Garden's water / bridge per player not checked with two); design: [BUSH_HUNT.md](BUSH_HUNT.md)):** a second, low-stress adventure next to the
  obby, completion-gated (EXPANSION §8.3), so the obby can stay the skill path; no more obby easing past FM2 meanwhile. One garden
  (~150 × 110 studs, five landmarks, ~18 bushes, 1–2 min), one paw switch per run rolled by the server; (E) Search / Press / Open
  prompts; the highest-level equipped pet guides (trots ahead, stops, looks back) with hint levels that grow if the player wanders,
  sooner with a higher pet level (no new trait); first clear
  pays like Stage 1, then a small daily repeat. Measured by `HuntRun` (wrong searches, hint level) against the Tutorial (finished by
  25 %). Built and Studio-validated; **released with the pre-FM3 publish** (the user, 2026-12-06), with the FM3 arrow split. Acceptance: BUSH_HUNT §9.
  **Difficulty labels on the hub (the user, 2026-12-02):** each game's portal says how hard it is: **Obby · Hard** as the obby's
  route sign (the Tutorial portal keeps its own name, so the gentle Tutorial does not read as hard), **Bush Hunt · Easy**; the **Medium** game (Hunt 3, Shifting Hedges, BUSH_HUNT §12) is on hold until FM5 shows players coming back
  (the user, 2026-12-06). The Water Garden
  (`Hunt2`, BUSH_HUNT §10) prototype is built (one switch, two water channels, one crossing each; walked into through Level 1's back gate, which opens with its chest) and
  desktop-validated; its water becomes a later FM5 encounter. **Next:** the phone emulator. A later FM3-style ad test may add a hunt image.
- **FM5 Wild garden (design: [BUSH_HUNT §11](BUSH_HUNT.md); the user, 2026-12-06; not built):** FM4 teaches reading the pet once, then
  leaves nothing to decide or bring home, and is reached only from the hub. FM5 asks whether something in the wild makes a player curious
  about their next harvest. After the first planting a bee lifts off the patch (optional prompt: Follow the bee). In the hunt garden,
  encounters that play differently, chosen by walking towards them, the pet helping with the choice (leading only when the player is
  lost): **the bee** (shake its branch: pollen on the pet's nose; the next hand planting rolls in the Big size band) and **the rabbit**
  (track it past a decoy burrow: 2 seeds of the next locked crop). Home from the find when crops are ripe; a **bee house** at the field
  (souvenir, and a bee on its roof when the hive has pollen again); encounters refill on server time, a second outing never finds both
  empty; the switch and chest stay an optional daily discovery. Garden items, not Coins. Measured by a UserId split (prompt or not: 5 / 15
  min, D1) and, within it, planting → bee → Big crop → another garden action or a second outing. Acceptance: BUSH_HUNT §11.
- **Ad lessons:** an ad image must show what a new player reaches in the first minutes. A2 (Stage 14 at night) got the most clicks but
  the fewest plays per impression (click → play 3.8 % against 10–13 % for the garden images); high contrast wins clicks. Ads Manager
  credits fewer plays (88) than Analytics → Acquisition counts new users from Sponsored Ads (260).
- **Under-16 gate** (Manage audience): 100 highly engaged players needed (1 on 2026-11-30); the page does not say how a player qualifies.
- **Next languages** by share: Portuguese 8 %, Spanish 5.7 %.

### SP — World gate stage panel (the user, 2026-12-05; design: GDD §3 "World gate stage panel")
Shows what a world holds and what each stage still offers the player, so it is not only promotion. Released with the
pre-FM3 publish (the user, 2026-12-05: `ReleaseConfig` `StagePanel` on).
- **SP0 First version (Implemented; Studio-validated on desktop and the iPhone landscape emulator 2026-12-05):** on a phone the
  summary line is left out (the gate face shows it) and a UIScale fits the panel to the screen height (750×323: scale 0.98, all five
  rows visible; never below 0.6). Checked in play: slides in at each
  World 1–3 gate and out past 18 studs, switches world between gates; every goal-line rule shown (live data: record, below Gold, not
  finished, locked; client-only attribute fakes for #10 gap, free place, next place up, never written); Czech wraps; no errors or
  warnings. The new-best path (`StageResults` sets `Best_` with the profile) is code-reviewed, not played (a finish writes the live
  profile). `Best_<stage>` player attributes (mirrored from `BestTimes`), every stage's Top-10 times replicated from the
  server's cached boards (no new DataStore reads), the client panel, and auto-pilot thumbnails (one computed camera per stage, the live
  Lighting) uploaded and named in `StageConfig.Thumbs`. Acceptance: the panel slides in within the gate radius and out past it, on desktop
  and the phone emulator; each goal-line rule shown at least once (fixture or a live profile with those states, snapshot first); a new
  best time shows the next time the panel opens; Czech fits (wraps, no clipping); boot without errors.
- **SP1 Row click travels (Implemented; Studio-validated on desktop and the iPhone 17 Pro landscape emulator 2026-12-05):** remote
  `GoStage`. Desktop: real clicks on an unlocked and a locked stage; every stage lands on its `Arrival` facing the door; a shut world
  (client-only attribute fake) neither highlights nor moves; far and malformed requests do nothing (the server's shut-world refusal
  is code-reviewed). Phone: a tap travels, the panel stays left of the jump button, every world fits the screen without warnings
  (the fit scale only shrinks until the next open: growing back looped on World 3's wrapped lock lines).
- **SPT1–SPT15 Thumbnail curation**, one stage each, gone through with the user: three options per stage, the chosen one built and
  reviewed at the panel's real size on desktop and phone, then uploaded and swapped in `StageConfig.Thumbs`. State per stage: auto
  (SP0) → curated. **Rules (the user, 2026-12-05):** the dominant subject is the stage's new obstacle or its defining element (lava,
  the sea…); no other stage in the frame; no player characters (five rows of avatars is too much; this is not an ad); little empty
  sea; Stage 9 (maze) and Stage 14 (Laser Lab) are shown through their own fixed game camera (iso / side view) so the panel shows their difference.
  **Pipeline:** `tools/stage_thumbs.luau` (MCP `execute_luau`, Edit) returns each stage's camera and crop (auto, or its `CURATED`
  entry); `("hide", "<key>")` shows only that stage (other stages hidden unsaved, sea extended past its edge, dev GUI off; a stage in its `STAGING` gets
  stand-ins for what only the client draws, e.g. lit laser curtains) and
  `("show")` undoes it: run it right after the shot, before any save or playtest. MCP `screen_capture` with the camera (a ~1589×1080
  JPG under the session's tool-results; while the user playtests it captures the game view instead);
  `tools/thumb_art.ps1 -Mode compose -Frame <jpg> [-Crop x,y,w,h] -Out docs/art/stages/stage<n>.jpg -Size 640x360` (shooting from
  further back and cropping is a zoom: a close wide-angle camera cuts the nearest part off). That 640×360 file is the master; the
  upload is a 320×180 copy (`compose -Frame docs/art/stages/stage<n>.jpg -Size 320x180`, about 15 KB instead of 54: the panel draws
  120×68 on desktop, so it stays sharp up to about 2.6× display scale): serve the copies' folder on localhost
  (`python -m http.server`) and MCP `upload_image` the URLs. SP0 hand-set Stage 10, 11 and 14 (the auto camera saw a blank wall or
  stood too close). Done: Stage 1 (the conveyors, the course climbing to the Finish behind), Stage 2 (the three choice bays), Stage 3 (the red kill-tile path, the bounce pads dropping beside it), Stage 4 (the laser curtains, lit every other one by staged props), Stage 5 (the wrap-around walls, the tightrope and the Finish behind), Stage 6 (the sliding stones caught mid-swing by staged props), Stage 7 (the crumbling plates, a seesaw tipped by staged props), Stage 8 (the flipper row mid-wave, posed as the kit draws it), Stage 9 (the shifting maze through its own iso camera, one second before a shift, lava burning), Stage 10 (the clock tower against the sky, second hands and pendulums posed by staged props), Stage 11 (the crusher wave along the ridge, posed by staged props), Stage 12 (the ice plates stepping on to the ice track), Stage 13 (the rolling balls coming down the ramp, posed by staged props), Stage 14 (the whole Key Vault through its own side view), Stage 15 (the crusher press with the lava tide raised nearly over the ice ridge, both posed by staged props).

| Stage | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Thumb | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated | curated |

### PL — Field pet life (client only; started 2026-11-27, the user)
Target: a pet placed on the field looks alive instead of a static model, and later shows what its job is doing. Constraints: field pets
are PetLook models of 40–65 anchored, unwelded parts with no rig (PET_GROWTH), so motion is client CFrame work: a pose of the whole model
(`PivotTo`, as PetFollow does) or of named part groups. No server, profile, remote or economy change; every viewer animates on their
own (not in sync between clients, which is fine for a cosmetic). Cut into:
- **PL1 Idle (whole model):** a client module `FieldPetIdle` (StarterPlayerScripts) that PlotView hands each full-detail field pet to.
  Per pet a small state machine seeded by its uid (pets never move in step): **breathe** (a slow rock, always), **look** (turn up to ±60°,
  hold, turn back), **hop** (1–3 small hops), **sit** (tilt up on its back edge, hold), **shuffle** (a few steps inside its own square
  and back; never onto another square or into the crop's middle), **nap** after a quiet while (lies low, a 💤 that floats up). Higher
  look tiers are livelier (more hops, shorter waits). The label stays still (it moves to a fixed anchor, so it never bobs); tier-3
  motes orbit (PetLook.UpdateFx, as for followers). LOD: animated only within a camera distance (rest pose beyond it, emitters off past
  PetLook's LOD distance); mid-detail block pets stay static. **Studio-validated with the own 2 pets** (2026-11-27): no errors, the
  pivot never leaves the soil, hops ≤ 0.4 studs, the nap sinks ≤ 0.25 into the soil, the label anchor never moves, a destroyed piece
  leaves nothing behind. Cost: a 54-part pet's `PivotTo` ≈ 0.07 ms on the dev desktop (40 pets ≈ 2.7 ms/frame), so only pets within
  50 studs move every frame, the rest at 15 Hz. **Open:** the user's look in play (feel, nap share), a full own field of 5 pets at
  Lv 20 (clipping into big plants while shuffling), frame time on a phone (MU).
- **PL2 Eyes** (scoped by the user, 2026-11-27: eyes only): eyes shut while the pet naps, and it blinks (every 2.5–6 s, sometimes
  twice; only within 45 studs of the camera). A shut eye hides the open-eye parts on this client and shows a "‿" line built from the
  model's own eye size, light on a dark patch or coat, dark otherwise (no squash: patches, brows and lids are also `Eye`). Rule of which
  parts hide: PET_GROWTH → Attributes. Checks: each of the 8 kinds shut and open at Lv 1 and Lv 20 (line on the eye, nothing left
  open, Panda / Dog patch and Owl disc right), a blink seen in play, no errors. **Studio-validated** (2026-11-27): 18 test pets
  (8 kinds + a dark Bunny, Lv 1 / 20) shut and open through `FieldPetIdle.Hold`, both eyes' lines alike, every hidden part back on
  open; in motion blinks every ~3–4 s of 0.13 s, eyes shut through each nap; no errors. Open: the user's look in play.
- **PL4 Followers** (the user, 2026-11-27): the pets with a player get the field pets' life. The routine and the eyes move from
  `FieldPetIdle` into a shared client module `PetRoutine` (FieldPetIdle keeps the field registry, label anchor and LOD); PetFollow uses
  it per pet. Followers blink everywhere (near the camera, every player's pets). When the owner stands still ~3 s, or their pets are
  parked at the field entrance, each pet settles onto the ground under its formation spot (no ground within reach: it keeps floating)
  and runs the routine without the shuffle; naps only after the owner has been still ~20 s. The owner moving again wakes the pets (eyes
  open, 💤 gone) and they float and follow as before. Eyes and PetFollow's camera / run / level-up fade share the parts'
  `LocalTransparencyModifier`: a shut eye's parts stay hidden at any fade. Checks: no errors; blink on own and (second client) other
  players' followers; settle, routine, nap and wake on the hub and parked at the field; jumping, running a stage, a level-up and
  re-equipping while settled leave no stuck pose, 💤 or shut eyes; field pets unchanged. **Partly Studio-validated** (2026-11-27,
  the own 3 followers on the garden island): no errors; blinks (4–5 per 20 s, 0.13 s); settled 3 s after stopping (gap to the ground
  ≈ 0), floating while walking, settled again after stopping; parked at the path's end on the path's top (the ground is re-checked
  while sinking and every 0.5 s: a check only at the start left them 0.3 studs in the path) and still resting while the owner walks on
  the field; naps with the eyes shut; field pets still move and blink. Checked in code only: stage run, level-up and re-equip while
  resting (they wake / build a fresh routine). **Second client** (F7, 2026-11-28): another player's 3 followers seen from a visitor
  rest on the ground (gap −0.2…0.1) and nap after the owner stood still, wake (💤 gone, eyes open) when the owner walks, settle ~3 s
  after the stop, blink 7–9 times in 30 s; no errors on the server or 3 clients. **Open:** the user's look in play.
- **Later, unscoped:** tail wag (`Tail*` around the first segment's base); head turn and ear twitch (need `Head*` / `Ear` attributes on
  every model).
- **PL3a Owner reactions** (scoped by the user, 2026-11-27; field pets only). **Greet:** a field pet whose plot owner's character comes
  within 8 studs (flat, from its rest spot) turns to face them, hops twice under a ❤️ that floats up and fades, and turns back; once per
  approach (re-armed beyond 14 studs) and at most every 30 s per pet (kept across piece rebuilds); every viewer sees it. **Cheer:** a tap
  on the own pet itself (the tap ray hits its parts) gives three higher hops towards the camera under a ❤️, in any hand mode and besides
  what the tap does; this client only, 2 s apart. A reaction wakes a napping pet (eyes open, 💤 gone) and blends from the interrupted
  pose (no snap); a shuffle first walks back. Checks: no errors; walking up to the own pet greets (turns to the player, hops ≤ 0.8,
  heart), not again before walking away and 30 s; a napping pet wakes for it; a tap on the pet cheers, a tap on its soil does not;
  picking it up in Pets mode and dropping it leaves no heart, stuck pose or anchor; a second client sees the owner greeted.
  **Partly Studio-validated** (2026-11-28, the own 2 pets): no errors; walking up greets at 7.3 studs (hops ≤ 0.75 + breath, the ❤️
  gone after), no second greet when back within 30 s, greets again later; a greet during a nap (PetRoutine on a clock-stepped clone)
  drops the 💤, opens the eyes and blends in (first frame 0.12 studs, the breath change); a reaction during a shuffle waits for the
  walk back; a click on the pet cheers (3 of 3 on the pet's current spot), a click on its soil does not; Pets-mode pick-up and Cancel
  leave no ❤️, 💤, extra anchor or faded part. The pet templates' parts are not queryable: PlotView turns `CanQuery` on for the own
  plot's pets (the tap ray). Not done: a drop on another square (a live profile write; the piece rebuild path is PL1's), a real nap
  woken in play (none came in 4 min). **Second client** (F7, 2026-11-28): a visitor 22 studs away saw another player's cat greet its
  owner; the visitor walking up to that player's panda got no greet. **Open:** the user's look in play.
- **PL3b Jobs (not scoped):** a Tending pet turns to
  and sniffs ripe crops in its reach (it must not look like the harvest hop of TD); a guard pet is alert in a
  crow block (sits up, watches the sky, walks its reach) and dozes outside one; how lively by aptitudes (needs the feed to carry them).
- **Checks per step:** one playtest boot without client errors; a look at 1, 3 and 5 pets on the own field at Lv 1 / 10 / 20 (sizes, no
  clipping into soil, plants or the neighbour square, label steady); a full own field plus visitor plots stays within the frame budget
  (GardenView's slow-frame step-down must not trigger more often than before); the pet still drops / moves / leaves its square through
  the real UI (FieldHand) with no leftover anchor, 💤 or model.

### TD — Online tending (scoped 2026-11-29, the user; steps 1–5 done, Czech review open; order against 1.0 not set)
Target: a Tending pet also harvests and replants while its owner is online. *Decided (user):* auto-harvest, not growth speed (EV2f loses
that part); a ripe crop waits **60 s** for the owner; toasts only for milestones; the pet visibly acts. Rejected: telling every harvest.

**Rules**
- Online, a pet takes a crop that has been ripe in its reach for `CropConfig.TendOnlineDelaySeconds` (60) real seconds. Everything else is
  as in an absence: the same per-planting roll (a lost one marks `Tried`; the crop waits for the owner), barn room, replant from the seeds
  held (rare crops too), Shears, mastery, requests, Hall, trees picked once per pick count. Aptitude XP and crows do not change.
- Only the periodic server pass tends. The settle before a field action and the leave settle never do, so a tap never loses its crop to a
  pet. The pass runs every few seconds (Potato ripens in 10 s online), also when no growth elapsed since the last settle.
- "Ripe since" is server memory per square (no new stored field; a rejoin restarts the 60 s, and the join settle takes ripe crops as
  today). A tree counts from the first pass that finds fruit on it.

**Work**
1. **Done:** `economy_ev.py` models harvest-and-replant, absences and online (ECONOMY → Decisions (TD)). Base checks 15 / 15; EV 20 / 22
   before (G1, G8) and after (G4, G9). *Accepted (the user, 2026-11-29):* G4 and G9, which fail from dropping the growth speed;
   re-balance later with play data.
2. **Done, Studio-validated** (2026-11-29, test profiles, Studio playtests): the server rules (`GardenField` `tendOnline`, `petHarvest`,
   `petPick`; `CropConfig.TendOnlineDelaySeconds` / `TendPassSeconds`). A level-10 tender took a Potato 62 s after it ripened and a tree's
   fruit after 60 s, one seed used, the square empty without one; a hand harvest within the 60 s worked; a full barn took nothing until
   a sale; a lost roll stored `Tried` and the join settle left that crop; outside the reach nothing happened; the join settle harvested
   as before (4 Potatoes, 8 Apples). Checked in code only: field actions never tend. Not run: Shears, a rare crop.
3. **Done, Studio-validated** (2026-11-29, test profile): `Result("Tended", …)` for a crop level-up or a crop unlocked (a finished
   request already has its toast). No harvest or barn-full toast. A pet's Potato gave ★1 and finished a request in one toast, its
   Lettuce opened Onion in another, a plain harvest showed none. Not run: a level-up from a tree pick.
4. **Done, Studio-validated** (2026-11-29, test profiles): the pet hops towards the square and the crop pops, seen by
   every viewer within the idle distance (`GardenRemotes.PetHarvest`; `PlotView:PetHarvest` / `:Pop`, `FieldPetIdle.Work`,
   `PetRoutine` "work"). A pass with a Potato, a tree pick (which also gave Apple ★1, step 3's open path) and a second pet's own square
   showed three pops, and the first pet hopped to its first square and back. A pet whose own square emptied finished its hop on the
   rebuilt model; a hand harvest through the UI popped as before; from 144 studs nothing played. A second client (three-player
   test) saw another owner's pass: three pops, and both pets hopped and settled back.
5. **Done, Studio-validated** (2026-11-29, test profile): the Tending description on the pet page and hatch summary
   (`petDetail.aptDesc.Tending`; the 60 s wait is not told to the player, the user), GDD, EXPANSION and PROTOCOL;
   `loc.py check` 0 errors, `lint` 0. Seen in Czech on both screens. **Open:** the user's review of the Czech text.

**Acceptance** (fixture profile, snapshot first)
- A level-10 tender takes a ripe crop in reach no earlier than 60 s and no later than 70 s after it ripens; one seed is used, the barn
  gains the crop (two with Shears). Outside its reach nothing happens.
- A tap on a ripe crop within the 60 s harvests it by hand; planting, harvesting or moving a pet never triggers a pet harvest.
- A lost roll leaves the crop, and neither a later pass nor a rejoin rolls that planting again.
- Barn full: nothing is taken. No seed left: the square is empty afterwards. A tree is picked once per pick count, up to the barn's room.
- A level-up and an unlock caused by a pet each show one toast; a pet's harvest counts for a request; other harvests show none.
- The hop and pop show for the owner and a second client; the join ledger, crows and offline results are unchanged.
- Boot without server or client errors; `economy.py check` as agreed in step 1; `loc.py check` 0 errors, `lint` within the baseline.

### K1 — First-hour fixes, open part (kid playtest 2026-11-01)
Target: a new player who does not pay always has a next step for the first hour; World 1 and the garden are tuned for 8–10 year olds on a
phone. Signs and banners are not read (GDD §11: "without reading anything").
- **World 2's star bar** stays at 10 of 15 until the wider test (user decision); a checkpoint inside Stage 5's tightrope: not now (telemetry first).
- **Key talents as world rewards:** Double Jump is World 2's reward (GDD §6). *Decided (the user, 2026-11-17):* World 3 gives no talent; Triple
  Jump, Dash and Long Dash stay bought (with crops), so from World 3 on the farm feeds the obby. Open (the user): whether Double Jump stops
  being World 2's reward.
- **Measure in M6a:** T1a fails per segment on Stage 5, quits per stage, session length of new players; whether the 20-level pet level-ups feel right.

### EV — Engagement-first economy, open parts
Rules and targets: ECONOMY.md → EV. Decided (the user, 2026-11-07): repeat obby runs pay **drops** (Sunshine, rare seeds) instead of Coins;
a 7-day streak with an Epic+ pet on day 7; perennials; free play scarce enough that comfort products are worth buying (headroom 1.2–1.5×);
Rebirth is evaluated by the model, not decided. Long term (recorded only): gifts, a pet auction, quests.
After 1.0, each scoped when it starts: **EV2c** Sunshine (repeat-run Coins → 0), **EV2d** Scouting XP (15 min of XP per medal finish against
10 h for level 2), **EV2f** field pets (guards make their squares safe, crows scale with the field: a mechanics change the model assumes;
Tending as growth speed was dropped for TD). Open (the user, EV3): the quest's seed pack (4 seeds of the new crop, a first guess); the cart taste of a locked
crop stays (tasted plants count toward its ★ but do not unlock it); a "farm book" review of crops / barn / quests (timing open); no free
point reset (a paid comfort in D2 or an event item, EXPANSION §13).

### TR — Fruit trees (the first update after 1.0; design: EXPANSION §5.4)
Target: a player plants a tree once and comes back to pick its fruit for good; the perennial lifecycle that hybrids build on later
(HYBRIDS §8). Decided (the user, 2026-11-27): one square per tree (2026-11-28: a 2 × 2 block, TR4), digging up loses it, saplings from the stall (max 3 per kind) and the
obby (rare tree per world), two kinds in the first update: one stall tree and one rare obby tree. Cut into:
- **TR0 Numbers and rules: done** (2026-11-27; EXPANSION §5.4, ECONOMY → TR0). Left for TR1 as proposals: "3 per kind" counts held +
  planted with the price by that count; the stall tree's star counts in the quick class.
- **TR1 Lifecycle (server): Studio-validated** (2026-11-27). Trees are `Apple` 🍎 (stall, with Pepper) and `GoldenApple` 🍏 (World 1),
  the user's names (stored ids). `CropConfig.Trees` joins `Crops` / `ById`, not the `Ladder`; a sapling is a seed of the tree, fruit is its
  crop; storage and remotes: PROTOCOL (Field squares, `MeterSeeds`, Harvest `count`, BuySeeds `maxed`, plot stage 1-3, `fruit` / `young`).
  A hand pick takes all fruit (the barn limits only pets, as for crops); saplings cost 4 000 / 5 500 / 8 000 by the number owned (held +
  planted, at most 3). Validated with a fixture profile: offline growth, Tending picks, a crow eating one fruit, Harvest / `notripe`,
  Uproot, BuySeeds `maxed` / `obby`, online fruit, a Stage 1 Gold finish turning the 3rd meter seed into a Golden apple sapling, reload
  unchanged, no client or server errors.
- **TR2 Art: Studio-validated** (2026-11-27; [APPLE_TREE.md](plants/APPLE_TREE.md)). The A round crown (Ales's pick of three), the
  Golden apple as the same tree in gold; one recipe `FruitTree` with a structure growth and one fruit slot per fruit (`SetTree`), a pick
  keeps the tree; `PlotView:treePose` from the plot feed, proxies with their apples. 38 / 46 Parts (field of 78: 2 964 / 3 588). Studio
  playtest: six fixture trees drawn with the right fruit, a pick kept the same tree with the next apple growing, proxies right, no
  errors. Second client (F7, 2026-11-28): owner and visitor draw the same tree (`grow33`, 38 Parts) with the same visible fruit.
  Open: frame rate on a real phone (a background Studio window caps at 15 FPS for every crop).
- **TR3 UI: Studio-validated** (2026-11-27; as built: GDD §7.9 → Fruit trees). The sapling is named as the tree (`crop.tree.<id>`,
  `Locale.TreeName`, `GardenUi.SeedTitle`), the fruit keeps the crop name; a grown tree's state square adds `nextAt`. Studio playtest on a
  fixture profile through the real UI: the card young / bare / bearing / full (a pick keeps the card in place), Pick all on both trees
  (pop, toast, barn), the two-tap dig-up, rings with counts at the tree's height, picker and hand-bar planting, a stall buy to "Max 3",
  barn rows; logs clean. Reviewed in code only: the Basket pick (same Harvest path), the results popup sapling line. Open: Czech review.
- **TR4 2 × 2 trees: Studio-validated** (2026-11-28; the user: a tree takes 4 squares, the Apple is the cheapest tree in the ladder's
  first third). A tree is stored on its block's anchor (`CropConfig.TreeBlock` / `TreeAnchors` / `TreeCover`); Plant `treeRoom`, any
  square of the block acts as the tree, Tending / guards reach it through any square, a tree that does not fit on load goes back to the
  barn. Art: the approved tree × 1.6 with 8 fruit slots (54 Parts), the leader always joins trunk and tuft, a soil bed under the block.
  Economy (proposal, user review open): Apple from the Cucumber unlock, one per player, 2 800, a fruit every 5 min (720), 8 held; Golden
  apple 8 held, a fruit every 45 min (16 777) (ECONOMY → TR4). Studio: geometry checks; a fixture on a test profile key: the old 1 × 1
  tree went back to the barn, hover brackets on the free block, planting through the hand, `occupied` / `treeRoom` / Harvest and Uproot
  through a covered square, the card and outline of the block, a Tending pick through a block square; logs clean. Open: Czech review
  (`field.reason.treeRoom`, `field.seed.treeInfo`), a phone look at a full field of trees.
- **TR5 rare, single, uncapped saplings: Studio-validated** (2026-11-28; the user: rarer in the stall, one at a time, expensive is fine, no
  cap). `Stall.TreeChance` 0.1 / `TreePity` 24 / `TreeCount` 1, Apple sapling 9 000 (`seed`), no `tree.Max` / `Prices` on a stall tree
  (the rare tree keeps `Max` for its meter drops), stall row "You have n" (ECONOMY → TR5). Studio (test profile key, the stall forced
  in stock): the row "1 left" / "You have 0" / +1 at 9 000, a buy through the button (−9 000, "You have 1", "Back soon"); logs clean.
  Open: the pin after the user's review, Czech review (`field.seed.owned`).
- **Validation:** one playtest boot without errors; a tree aged by a fixture (snapshot first) shows the cap, a pick, regrowth, a Tending
  pick and a crow raid of one fruit; each new control through the real UI; a second client sees the tree and its fruit.

### FF — Free field (high priority, right after FM5 the wild garden; design and scope: [FREE_FIELD.md](FREE_FIELD.md))
Target: a plant takes a small circle at a free spot on the open soil instead of a whole square, and a field pet covers a circle whose
radius grows with its level. Squares stay what the player buys. The change ships as an A/B test against the grid. Why: players ignore
the field, and a grid of squares may read as one of many similar garden games.

Decided (the user, 2026-12-08):
- each crop has its own footprint, and income is balanced per area;
- free placement, no overlap;
- only new profiles are split; if the free field loses, those fields convert back to one plant per square;
- Tending and Pest Control reach each grow with every level of that aptitude through level 20;
- admins (`Lekzdrh`) can switch their own field both ways, live or in Studio;
- the barn and mastery keep counting plants (each plant is still one manual harvest);
- crows stay as they are until crows and pests are rethought (EV2f);
- on a win, every existing player is converted, with a one-time popup, and the grid rules are removed.

Estimated at 11–18 sessions before the test, with a provisional ad budget of $150–250.
- **FF0 Numbers and feel:**
  - settle footprints, packing efficiency η and the pet radius curve against today's grid reach (own square at levels 1–7, plus at
    8–13, 3 × 3 at 14–20);
  - on a phone, a newcomer with the four starter seeds can plant two potatoes close together, tell them apart and harvest the
    intended one. Compare what selling all four buys in each mode. Also check mouse placement and dense-field Part counts.
  - Done when the user approves.
- **FF1 Positions in storage, grid mode only:**
  - a profile migration, squares → positions;
  - the server, the plot feed and the readers switch to the shared `FieldGeometry`;
  - nothing visible changes.
  - Done when a migrated live snapshot behaves identically, including a pet sharing a crop's square and reach through one corner of a tree.
- **FF2 Free-mode server:**
  - validation, the pet radius, area economy (`economy.py` pinned);
  - admins switch their own field both ways using the normal conversion rules. On grid → free, keep the crop and move a pet
    sharing its square nearby, or return it to the collection if the field is full.
  - Check both directions on fixtures, including a full field. Account for every plant and pet and grant each refund exactly once.
- **FF3 Free-mode client:** ghost placement with soft snap, picking, the plant card, drag-harvest, rings, circle reach outlines, pet
  idle, texts. Done when every control has passed through the real UI on desktop and the phone.
- **FF4 Density performance:** 8 dense plots on desktop and the phone, with proxies and art scaled to footprints if needed.
- **FF5 A/B launch:**
  - primary outcome is the share of all assigned newcomers in each group who plant and then harvest during their first session.
    Include players who never reach the garden. Session length, return and field Coins per hour are secondary;
  - a sticky salted-hash group stored at profile creation;
  - `FieldSplit` / `FieldPlace` / η telemetry;
  - independent of the FM5 split.
- **FF6 Decide:**
  - win: every profile switches to free mode at its next join with a one-time popup, then the grid rules are removed;
  - lose: free fields convert at their next join.

### HX1 — Hybrid plants: the breeding mechanic (design only; the build comes after 1.0)
Notes, decisions and open points: HYBRIDS.md. **Decided (Ales, 2026-11-16):** price = measured kg × inherited value per kg; grow time from
plant mass; strains (not single fruits) are the unit of breeding; a hybrid can have two harvests or none; perennials; big plants take a 2×2
block. To settle: (1) numbers (mass → grow time, value-per-kg range and cap, cross cost, strain slots; check in `economy_ev.py`);
(2) rules for the second harvest and sterility; (3) perennial lifecycle and 2×2 field rules; (4) the term (hybrid / strain vs mutation) and
the EXPANSION §1.1 line. Prerequisites (HYBRIDS §8, none scoped): perennials on catalogue crops, bigger field and 2×2 blocks, plot-feed
codec, phone performance of plant art, catalogue UI at scale, crop definitions outside `CropConfig`, strain storage. Done when HYBRIDS.md
has no "Open" point that blocks a build scope and the build is cut into scoped milestones.

### TH — Store thumbnails ([THUMBNAILS.md](THUMBNAILS.md))
Three themes (Action, Pets on guard, Harvest) × three variants, a logo and an icon, built as Studio-only photo sets and tested in rounds with
Roblox thumbnail personalization. TH0 shared pieces → TH1 A3 + C1 + icon (grid tile test and kid test; theme B waits for D1) → THU upload,
round 1 → TH2 the other six → THR round 2; THD crow shots with D1. TH1 and THU before going public. State: THUMBNAILS.md §9.

### MU — Mobile UX check (scope when it starts)
Pawvest is **mobile-first** (decided 2026-10-24). A checklist on a real phone and the Studio device emulator, a 1.0 gate (before M7): touch
layout of every panel and popup at phone sizes, tap targets, safe areas, Czech text length, touch controls for the kit and talents (the Dash
button was never tried on a phone), performance on a mid-range phone (pets, a full garden, plant art; no number yet), the first minutes, the
T1a platform split; add the Hall, the rotating stall and the feedback box. Collected: the field's tap-select and two-tap pet drop on touch
(U3), whether squares are easy to hit from the default camera (decides the field camera button, GDD §7.10), hatchery pods, pet
picker and dialogs on a physical phone, the Goals line, the barn's crop rows in Czech (the ★ brick wraps the text column to 5 lines).

### Later milestones (scope when they start)
- **M6b — Final balancing:** measured `T_base` per stage from telemetry, tuned numbers in GDD and the configs; GDD §6 table still all ✔.
  Known items: the repeat-reward floor (until EV2c), pet bonus values, slot prices, rarity-based hatch time. Shared hatch tiers flag EV
  forecast G7 / G9 (ECONOMY → EV2e); review at balancing.
- **S9 / S10 — Wall Jump + Glide, World 4** (STAGES §8), drop D8; re-check World 4's star bar (World 3's tighter Silver / Gold make 10 of 15
  stars harder).
- **S11 — Bonus stages** (STAGES §5.3); the farm stages (EXPANSION §8.2) may use this slot.
- **Trading:** first profile session locking (`UpdateAsync` with a `{ JobId, Time }` lock), then an atomic two-sided swap with confirmation,
  immediate saves and a trade log (GDD §7.7). Open whether to do it at all (EXPANSION §16).
- **M7 — Monetization:** comfort only (no paid random items, luck and weather never sold; EXPANSION §13), drop D2.

## Open items from finished work
Tagged **[1.0]** (needed before going public) or **[later]**.
- **[1.0] For the live test (M6a):** several real players at once (others' plots, pets, coins; checkpoint pads only for their own player); two
  servers at once (boards, `MostStars`, the Harvest Hall, the stall draw); gate prompts on a locked stage; a real 1-hour Golden egg and the
  inventory cap with free eggs waiting; every telemetry event type on the Creator Dashboard (only then T1 is live-validated); a pet name the
  filter changes shows as `####` (Studio does not filter text); the checkpoint respawn fix, garden arrival and the OG2 / OG2b crop timers on
  the published game.
- **[1.0] Before Max Players 8 (FX):** Max Players → 8 in Game Settings (a place setting) and publish the reshaped island; 8 plots with full
  78-square fields at once (the budget was checked with synthetic plots only; plant art adds up to ~13 200 Parts per full field); a second
  client watching a square purchase; the Field test's step distances (PLANT_GROWTH) re-measured on the 8-plot ring.
- **[1.0] The user's checks:** G1 hints in play; a multi-client test (F7): each client sees the other's pets with their level look (P4 / U1),
  rings only over the own field and no selection on a neighbour's (U3); plot likes with two clients.
- **[1.0] Checked in code only** (check in the M6a playtests): the crow part of the summary bubble (`🐦 now` / `🐦 0:45`, U4); the first-harvest
  toast and the young-field pulse; the pet page's Feed card with held crops and its Czech width; E5's `request` funnel step, the ledger
  waiting for a run to end and its ribbons line, a Tending pet's join-settle harvests counting for a request; the level-up toast's point
  line (EV3c); look tiers at Lv 5 / 10 / 15 / 20.
- **[1.0] Localization:** Czech overflow screenshots of the panels (font BuilderSansBold: re-check widths in Czech and the pseudo-language),
  the Stage 9 exit-door label, the food stand's prompt ("Buy food" is a Studio literal: set its texts from `FoodShopClient` as
  `SeedStallClient` does), the pseudo-language pass on SH's texts.
- **[1.0] FB live check:** a feedback message with a name or a phone number is stored filtered (`PlayerFeedback`); `StageRating` / `Feedback`
  on the Creator Dashboard.
- **[1.0] E5 leftovers (not built):** one-time markers for the mastery ★, the stall rotation and the Hall.
- **[1.0] Not built:** the own shelf of record crops in their grown art (left SH: phone performance; revisit after MU).
- **[later] Not built:** the pet page's "hatched on … from a Basic egg" line (`Born` / `Egg`); "Show on field" on the pet page (U3b); a
  "barn full" cue in the world.
- **[1.0] Housekeeping (Studio):** delete `ReplicatedStorage.StageTimerStopped` (no script in `src/` uses it).

## Done
One line per milestone, newest first; the as-built design is in the doc named after "As built".

**Stage names** — every world stage has its own name next to its number ("Stage 4 · Blink"; new: Funfair, Bounce House, Fine Line). Studio-validated (gate sign, Top 10 board, world overview, finish results, score panel; English and Czech). Open: Czech name review. As built in GDD §3.

**Hatch reveal** — one short perk per trait and direct access to optional naming on the pet page. Studio-validated on desktop and a simulated phone. As built in GDD §7.6.

**Garden hand controls** — Seeds and Basket share one row. The seed picker puts seeds away, and the square card places or moves pets. Studio-validated on a simulated phone and with keys 1–4. As built in GDD §7.9.

**PK1 — Moss Golem, a second Epic** (2026-12-01): kind `Golem` (Epic: Dragon drops halve), model built by `tools/pet_golem_model.luau`, Pest control against moles. Studio-validated (looks Lv 1 / 10 / 18 in garden light, accessories, shut eyes, playtest boot). Open: Czech name review, the user's look in play. As built: GDD §7.5, PET_GROWTH.

**CP — Crop page redesign** (2026-11-24): star track, icon-tile cards, stat tiles (new `Garden.Earned`, counted from now on). As built: GDD §7.9.

**FX / FXP — 8-player garden, double field** (2026-11-22): ring of 8 plots (radius 112), island 390 studs, 78 squares (37–78 a flat 40 M); `GardenConfig.StripFront`, `SignZ`. As built: GDD §7.6 / §7.9, ECONOMY → FXP.

**FD — food bootstraps, activity maxes** (2026-11-21): food trains only to half the rarity cap, past it Cuteness grows from obby XP × 0.12 and time with you. As built: GDD §7.4 / §7.9, ECONOMY → FD.

**FL — flatter crop ladder** (2026-11-21): a price tier sets Coins per square-hour, grow time a choice inside it, longest crop 14 h. As built: GDD §7.9, ECONOMY.

**EG — egg ladder** (2026-11-21): gem eggs Pearl, Topaz, Ruby (Pumpkin), Diamond (Giant melon), `eggLocked`, `SeenKinds` silhouettes. As built: GDD §7, ECONOMY → EG.

**OG / OG2 / OG2b — crop timers** (2026-11-20): offline ×1, online ×2, 24 h cap; base durations doubled to keep the pre-OG2 pace. As built: GDD §7.9, ECONOMY → Crop timing update.

**E5 — the online loop** (2026-11-20): three daily crop requests, "While you were away" ledger, first-ten-minutes onboarding, `GardenStart` funnel. As built: GDD §7.9 / §11, TELEMETRY.

**FB / FB2 / FB3 — player feedback** (2026-11-18 / 19): stage rating on courtyard `RatingSign`s and the popup row, feedback box; counts merged with `UpdateAsync`, no admin list (stores read via MCP / Open Cloud), no sign in the Tutorial. As built: GDD §10, LAYOUT.

**SH — Harvest Hall and plot likes** (2026-11-18): weekly and all-time top 3 per crop on two DataStore keys (`UpdateAsync` merge), ribbons, likes. As built: GDD §7.9.

**ST — rotating seed stall** (2026-11-18): hourly UTC restock, staples and newest crop always in stock, the market cart stays apart. As built: GDD §7.9, ECONOMY → ST.

**EV3 — crop mastery** (2026-11-14 → 17; replaces Renown): ★ at 25 / 75 / 200 plants, quests, rested mastery, first-clear payouts (`Version = 7`), tracker line and Goals panel, crop upgrade points (up to 3 per line). As built: GDD §7.9, ECONOMY → EV3.

**Hatch reveal, EV2e, hatchery and incubator polish** (2026-11-16 → 17): reveal with trait chips; pet fixed at purchase, shared rarity timers, cancel without refund; owned pods only, tap any pod. As built: GDD §7.2 / §7.6.

**HX0 — hybrid plants: look prototype** (2026-11-16): `PlantGenome`, `GenePlant`, reviewer; nothing saved. *Decided (Ales):* fully parametric, big plants take 2×2. As built: HYBRID_PROTOTYPE.md.

**Dialog / HUD polish, MU1** (2026-11-12 → 17): compact dialogs (44 px targets), textured headers, panels closed on join, responsive phone HUD. As built: GDD §7.9 / §11.

**Respawn fix, garden arrival, Home farm button** (2026-11-13 / 14): checkpoint restored after `LoadCharacter`; every join arrives at the own field (`GardenPlots.ArrivalCFrame`). As built: GDD §3 / §7.6.

**Pet levels 1..20** (2026-11-12): curves unchanged, profile `Version = 6` rescales pets once. As built: GDD §7.4 / §7.8.

**Barn stock display removed** (2026-11-12): no sacks / crates on the barn. As built: GDD §7.9.

**Plant reviewer, CG1–CG21 plant growth art** (2026-11-08 → 18): shared recipe dispatch, per-crop art designed with Ales, all 19 crops in the field. As built: PLANT_GROWTH → Crops and status.

**Playtest fixes** (2026-11-08): rare crops 50 000 / 150 000 / 300 000, Blink is Stage 4, selling from anywhere. As built: GDD §6 / §7.9.

**EV2a / EV2b / EV1 — engagement economy** (2026-11-07 / 08): `economy_ev.py` model, 10 s → 24 h crop ladder, talent bundles (Coins + crops, reject `crops`). As built: GDD §6 / §7.9, ECONOMY → EV.

**U1–U5 — garden and pet UI** (2026-11-06 / 07): pet rows, badge and bubble, field rings / square card / hand bar, panel split, plot layout, hatchery panel. As built: GDD §7.5–7.10.

**FA — the field for everyone** (2026-11-06): pens removed; a profile from before converts once on join. As built: GDD §7.9.

**P4 — pet traits** (2026-11-05): *Decided (user):* Cuteness is the Coin bonus (cap +50 %); every trait has its own level; look follows the highest (`Version = 4`). As built: GDD §7.4 / §7.8.

**Stud food stand, plot signs, stud conveyors** (2026-11-05): stud kiosk, hub-palette plot sign, `KitConveyorsClient`. Stud art style is final (user). As built: GDD §7.6, STAGES §2.5.

**E4-thin — crows and Pest-control guards** (2026-11-04): UTC crow blocks, a raid in the join settle (at most one crop), guards chase. As built: GDD §7.9, ECONOMY "Crow run".

**E2 — obby seeds** (2026-11-04): three rare crops, rare seeds for first World 2 / 3 Gold (earlier Golds give nothing, user), meters, pouch, Scouting. As built: GDD §7.9.

**E1a–E1d — crop field, field pets, size roll, tools, cart** (2026-10-30 → 11-04): plots drawn by clients from `GardenRemotes.Plot` (positions from `GardenConfig.PlotCFrame`), Tending pets work during absences, crops as pet food, lognormal size roll. *Decided (user):* farming is the main game. Rejected: separate garden islands (may return with the estate). As built: GDD §7.6 / §7.9.

**P3a / P3b — pet page and names** (2026-11-02): `PetDetail`; names filtered with `TextService`, `PetNames`. As built: GDD §7.8.

**K1 (part)** (2026-11-01): Stage 5 tightrope clearable without talents, G1 stuck fallback, Double Jump as World 2 reward. Open: "Next" → K1.

**G1 — guidance hints** (2026-10-27): arrow to the next stage, dots on Skills / ready eggs; display only. As built: GDD §11.

**S1–S8 — stages and worlds** (2026-10-21 → 28): framework (unlock by 10 of 15 stars or a price), Quick Respawn, obstacle kit (other clients see a rider ~0.2 s late: movers stay slow), Worlds 1–3 (World 3 signed off 2026-11-07), worlds hub, Triple Jump + Dash. As built: STAGES.

**L1–L3, T1a / T1b — localization, telemetry** (2026-10-23 / 24): English + Czech, `tools/loc.py`; one AnalyticsService user. As built: LOCALIZATION.md, TELEMETRY.md.

**E0 — economy model** (to 2026-11-07): `tools/economy.py` pins and simulation; repricing replaced by EV. As built: ECONOMY.md.

**H1, H2, P1, P2 — hub, checkpoints, pets, garden** (2026-10): stud hub joined to the garden by a bridge, per-player checkpoint glow, 8 pet kinds in 5 rarities (bonus cap +50 %). As built: GDD §3 / §7.

**M0–M5, R — foundations** (2026-10): `StageConfig` stubs, `PlayerProfiles`, medals, talents, `CoinRewards.Grant`, unlocks, challenge coins (ids never renamed), boards, Tutorial; `Version = 3` scaled Coins ×10. As built: GDD.

## Ideas (unscheduled)
- **Kind-pool eggs** (the user, 2026-11-20): an egg that hatches only a set of ~5 kinds, dearer eggs with rarer kinds. Needs many more
  than today's 9 kinds (2 / 2 / 2 / 2 / 1 by rarity) and fits with the pet catalog / field guide (EXPANSION §11, D7).
- **More UI sounds:** click, tab, field hover and toast notify are in (`UiSounds`, AmbientSorcery `ui-simple-*`). Same creator also has
  `-menu-open` / `-menu-close`, `-inventory-open` / `-close`, `-positive-confirmation`, `-negative-error`, `-reward-collect`, `-equip` /
  `-unequip` (search `ui-simple`, Audio, Creator Store): candidates for panel open / close, buy result, error toasts, pet equip.
- **Blink music:** a real track with its BPM instead of the metronome (S4).
- **Sky and ambience** (the user, 2026-12-07; as built: GDD §12): a sky / ambience per world (client preset
  switch on area change, fixed during a run; tested moods: warm "golden afternoon", lilac "pastel storybook"), night with the pack's
  Midnight Aurora when weather comes (EXPANSION §9.1), stud clouds on a phone (MU).
