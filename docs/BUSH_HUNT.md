# Pawvest — Bush Hunt (FM4)

*Status: Implemented, Studio-validated on desktop, the phone and two clients (the Water Garden's water / bridge per player not checked with two). Milestone row:
ROADMAP → FM4. Released with the pre-FM3 publish (the user, 2026-12-06), with the FM3 arrow split (ROADMAP → FM3). As built: GDD §3 (Bush Hunt), LAYOUT (HuntConfig,
HuntService, HuntClient, PetGuide, the BushHunt scene). Next: the wild garden (§11, ROADMAP → FM5); the ladder (§12) waits for it.*

## 1. Why
The obby is the only road to progression (world stars, rare crops: EXPANSION §8.1). Ad campaign 1 showed new players stopping at the
obby (the Tutorial finished by 25 %, nobody reached World 2), and every skill wall became a call to ease it. The Bush Hunt is a second
kind of adventure: low-stress, completion-gated (EXPANSION §8.3), phone first, leading to the same kind of rewards, so the obby can stay
the skill path. On the hub its portal is signed **Bush Hunt · Easy** and the obby's route **Obby · Hard**: the rating names the obby,
while the Tutorial portal keeps its own name, so nobody reads the (gentle) Tutorial as hard. A **Medium** game waits for the wild
garden (§11, §12).

**The question the prototype answers:** "How did you know which bush to try?" If players find the switch because the pet showed them,
the idea works. If they search every bush, even a 100 % finish rate says: fix the pet cue before building another hunt. Telemetry
answers it for every player (§8).

## 2. The first run (the feel to build for)
1. **The prize is visible from the entrance.** Beyond a closed wooden gate lies a small walled garden with a treasure chest. In front of
   the player: a garden of hedges and paths with recognisable landmarks, each with a few bushes; every landmark reads from across the
   garden, also on a phone.
2. **The pet teaches the search.** On entry the guiding pet comes alongside, lifts its head and sniffs. Walking towards the right
   landmark, it trots a few steps ahead and looks back; walking away, it stops and looks back towards the scent. Turning around
   visibly changes what it does: that is the part to play with.
3. **The player makes the discovery.** Near the right bush the pet noses the leaves; they rustle and show the edge of a big brass paw
   switch. The player searches the bush (prompt), uncovers the switch and presses it; the switch sinks, the gate swings open (in that
   player's view) and the pet dashes through first. A wrong bush only shakes a few leaves.
4. **The end is worth entering.** The player follows the pet into the walled garden, opens the chest and gets the reward. The next run
   hides the switch somewhere else.

Target length **1–2 minutes** for a first run (the user, 2026-12-05); an observant player may finish faster. Nothing in it kills,
times or restarts the player.

## 3. Layout (one garden, one switch)
- **One garden, one switch per run.** One discovery teaches the trick and opens the gate at once; a second garden can bring a
  genuinely different puzzle later (§10, §12).
- **Size for 1–2 minutes** without making it a walk: about 150 × 110 studs (WalkSpeed 16: ~10 s to cross), the paths winding between
  hedges so the chest is seen early but reached only round the garden. Length comes from places to look, not distance.
- **Five landmarks**, 30–40 studs apart, each with 3–4 bushes (about 18 bushes): a crooked apple tree, an overturned wheelbarrow, a
  frog pond, a beehive, an old well. Each has its own silhouette and colour (readable on a phone from across the garden); blocky Stud
  style like the rest of the island.
- **As built:** 128 × 208 studs (garden 116 × 136 inside the hedges, the walled garden on a terrace behind), centre (-885, -915); the
  chest on a stepped dais under a light beam, seen over the gate from the entrance. The dais is walked up without a jump: six tiers of
  1.2 studs with 1.5-stud treads (a 2.5-stud step needed a jump; four low tiers would hide the chest behind the front wall). Invisible
  walls above the walled garden's walls and gate reach 72 studs over the ground (no way in from the apple tree with triple jump + dash);
  the `Area` box is 200 tall so a high jump never counts as leaving. Hedges, walls and paths are offset by hundredths of a stud where
  they meet (no z-fighting: `tools/kit_coplanar_audit.luau` with `STATIC_ROOT = "BushHunt"` says clean, bottoms on the ground aside).
- **Entrance:** arrival pad, a sign with the name and **Easy**, the view across the garden to the walled garden's gate and the chest
  behind it. **Exit:** a portal back to the hub inside the walled garden, and a leave portal behind the arrival pad (gives up the run); the hub
  return lands in front of the Bush Hunt portal.
- Its own small island away from the hub (like the Tutorial), reached by a new hub portal next to the Tutorial portal. Scene parts are
  Studio-only; scripts start as files on disk (AGENTS → How code gets here).

## 4. Rules
- **A run** starts at the arrival pad and ends at the chest (found), through the exit portal behind the chest or the leave portal behind the arrival pad, or Home (left), or on leave (quit). A run that ends while the player is still on the island leaves the gate and chest as they were (no one is shut in); the next run resets them.
- **The switch's bush** is rolled by the server for each player and run, among all bushes (never the same bush twice in a row).
- **Search:** every bush has an (E) **Search** prompt (a tap button on touch), as at the stalls and the field. No tapping bushes in the
  world (the input that needed the FM1 tap fix). A wrong bush shakes and drops a few leaves; the right one shows the switch, which
  gets an (E) **Press** prompt. Pressing it opens the gate for that player only (the Key Vault pattern: ArenaClient fades a gate in the
  local view); the chest gets an (E) **Open** prompt.
- Other players in the garden have their own runs and switches; one player's open gate stays shut for the others.

## 5. The guiding pet
- **One guide:** the player's highest-level equipped pet (pet level, GDD §7.4; a tie goes to the first equipped) leaves its
  float-behind spot (GDD §7.5) while its owner is in the hunt garden; other equipped pets follow as usual. A guide mode in PetFollow, using PetRoutine reactions (turn, hop) plus new poses: sniff (head up),
  trot ahead and look back, stop and look back, nose a bush. Only the owner sees the guide (other clients do not know the switch).
- **Readable with the sound off:** movement and stops, not glows (a glow on a pet behind the camera goes unnoticed); sound and
  sparkles only reinforce.
- **Seen on a small screen:** the guide never signals off-screen (the walking-away stop happens behind the camera, where a phone
  player is least likely to see it):
  - *Walking away:* once the guide has been out of view 0.3 s, it dashes into view and holds a spot ~11 studs in front of its owner
    (along the camera's look), backing up as they walk, facing back towards the scent, nose up, hopping now and then. In view, or
    once the owner stops, it behaves as before.
  - *Edge marker:* while the guide shows a place (levels 2 / 3, the dash to the chest) and is off screen, the orange Hints arrow with
    the pet's name (or its kind's) sits at the screen edge on its side (`Hints.SetMarker`, edge only). The 🐾 above the pet does not
    help there. Not a 🐾 on the arrow: Roblox draws that emoji small and dark brown, lost against the hedges.
  - Never turn the camera for the player.
  - Check: on the phone, walking away from the right landmark, the player sees the guide's signal without turning the camera.
- **Hint levels** (a run starts at 1; never a step back within a run):
  1. *Scent:* head turns and trots ahead / stops towards the right landmark, as the player moves.
  2. *Show the place* — after 40 s or 3 wrong searches: the pet goes to the right landmark and waits there, looking at the player.
  3. *Show the bush* — after 70 s or 5 wrong searches: the pet rustles the right bush itself (the switch's edge shows). The player
     still searches and presses.
- **A better nose with a higher level:** the guide's pet level brings levels 2 and 3 sooner, linearly from 40 s / 70 s at level 1 to
  15 s / 35 s at level 20 (the wrong-search counts stay 3 / 5). The base times are built for a newcomer's level-1 pet, so a level only
  speeds the hunt up, never gates it. No new trait: Scouting stays the obby's (GDD §7.9), keeping the start simple.
- **Seen from afar:** at level 1 the guide stays within 45 studs of its owner; at levels 2 and 3 it goes to the place however far, and
  while it waits more than 14 studs from its owner a 🐾 on a white round badge floats above it, drawn through hedges (the pet itself
  is hidden by them).
- **No pet:** the same levels and level-1 times without the pet: at level 2 the right landmark's bushes rustle now and then, at level 3 the right bush
  shakes and sparkles. Nobody gets stuck.
- The client of the owner learns the switch's bush (the guide needs it). An exploiter could read it, which skips a short search for a
  once-a-day reward: accepted. The server still rolls the bush, checks every search by distance and pays.

## 6. Rewards
- **First clear:** like Stage 1's first clear (600 Coins and 4 seeds of the newest unlocked common crop up to Tomato), through
  `CoinRewards.Grant` and the seed path of `GardenField.ObbyFinish`'s first clear.
- **Repeat:** a small reward for the first clear of each UTC day (about a repeat run's reward); later clears that day pay nothing.
- Final numbers through `tools/economy.py check` when built. The prototype unlocks nothing; if it works, hunts own rare crops like the
  farm stages (EXPANSION §8.2).

## 7. Server and client (to build)
- **Server** `HuntService`: run start (the arrival trigger), the switch roll, the `Search` / `Press` / `Open` checks (the character
  within prompt distance of that bush / switch / chest, the run's state), rewards, the run end; answers on its `Result` remote
  (AGENTS → Networking). Remotes through `Remotes`, cooldowns through `RateLimit`.
- **Profile:** `Hunts = { Hunt1 = { Clears = n, LastDay = <UTC day> } }` through `PlayerProfile` (PROTOCOL). The id `Hunt1` is stored
  and never renamed.
- **Client** `HuntClient`: prompts, bush shake and switch reveal, the local gate, the chest; the guide in PetFollow; hint levels from
  the run's time and wrong searches (the server counts them too, for telemetry).
- **Hub:** the new portal signed **Bush Hunt · Easy**; an **Obby · Hard** route sign on the way to the obby, the Tutorial portal keeping
  its own name; strings through `localization/strings.csv`.
  Hints (GDD §11): no new marker; the next-stage marker is unchanged.

## 8. Telemetry
- `HuntRun` (`LogCustomEvent`, value = run seconds): CF01 hunt id and player (`Hunt1/new`, `Hunt1/returning`) · CF02 end (`found` / `exit` / `home` / `quit`) · CF03
  how it was found: `w<wrong searches, capped 5>h<hint level 1-3>p<guide's pet level, 0 = no pet>` (`w0h1p3` = a level-3 pet's
  scent was enough).
- `Quit` area `hunt` (Telemetry `idleArea`); `RunEnd` is for stages only.
- Read against the Tutorial for new players: share who enter, who find, time, wrong searches, still playing at 5 / 15 min, day-1
  return.

## 9. Acceptance checks (Studio, fresh test profile; desktop and the phone emulator)
- From the hub portal to the chest in 1–2 min on a first run without knowing the bush; the chest visible from the entrance.
- With a pet: walking towards the right landmark the guide trots ahead, walking away it stops and looks back; levels 2 and 3 trigger
  at their times / wrong searches (40 / 70 s with a level-1 pet, 15 / 35 s with level 20); the highest-level equipped pet guides.
  Without a pet: the bush fallback at level-1 times.
- A wrong search shakes only; the right one reveals the switch; Press opens the gate for this player only (a second client sees it
  shut); the chest pays the first clear once, then the daily repeat once per UTC day.
- The server refuses a search away from the bush and a Press / Open out of order. Leaving mid-run and rejoining starts a new run.
- `HuntRun` and `Quit` (`hunt`) logged with the right fields (`TelemetryDebug`); no errors or warnings; economy and strings checks pass.

## 10. The Water Garden (`Hunt2`, prototype built; a later encounter of the wild garden, §11)
*Prototype: Implemented, Studio-validated on desktop (2026-12-05), the walk-on entry through Level 1's back gate included; the phone
emulator, the three questions with players and a second client not yet checked.*
Level 1 teaches *my pet can find something*. Level 2 gives the player a discovery of their own: *I know where to look next*. It is
still playable by someone who has just learned to move and tap Search.

**The run.** The player enters beside a dry stream. Across it: the chest, a small wooden footbridge folded upright, a waterwheel. The
pet sniffs its way to the first bush exactly as in Level 1; the player uncovers the brass switch and presses it. Water rushes down
**one of two channels**, spins the wheel and lowers that channel's footbridge; just beyond the bridge a patch of reeds shakes. A player
who notices gets there ahead of the pet. A beginner who missed it all can follow the water at walking pace. If they wander, the pet
crosses the bridge, looks back and in the end noses the right reeds. The second discovery opens the chest garden.

**The moment to prototype** is the one after the first press: does a kid see the water move, turn the camera and say "over there!"?
If so, Level 2 has earned its second discovery.

**Rules (beyond Level 1's):**
- The server rolls the channel per run (one run sends the water towards the frog pond, another towards the willow). Each channel has
  its own crossing and its own reeds; the second hiding spot is rolled among that channel's reeds.
- **The water stays flowing** after the splash: looking the wrong way never costs the clue. The switch stands where the head of
  both channels is in view, so the change reads with the sound off.
- **Hints per discovery:** the hint levels restart at the second discovery, and the guide holds back for the first ~8–10 s after the
  press, so the player can lead. Then the same escalation as Level 1 (crossing → reeds).
- **Private to each player,** like the switch and gate now: one player lowers their bridge while another still solves the first
  clue. The water and the bridge are client-local parts (a scrolling texture and splash particles, not Terrain water, which cannot
  differ per player). Known artefact, as at the Key Vault gate: others may see a player cross on a bridge that is up in their view.
- **Reached by walking on from Level 1's chest.** Opening the chest pays at once and swings Level 1's **back gate** open (in this
  player's view only, like the front gate), straight behind the chest, so the player faces it when the lid opens. Beyond it a
  wooden bridge runs down over the sea to the Water Garden's entrance; walking in starts the Water Garden run. A portal on a side wall
  was easy to miss; a gate that opens in front of you is not, and it never needs a refusal (it opens only with the clear). Home stays
  one tap away (the exit portal beside the dais, the Home button). The same back-gate step can later chain more hunts (the ladder, §12).
- Its own stored id `Hunt2` and profile entry; rewards and the daily repeat like Level 1's, a little higher (economy check when built).

**Prototype scope:** one switch, two channels, one crossing per channel, the reeds; no hazards. Watch on a phone with the sound off:
1. After the first press, does the player spot the route before the pet leads?
2. Does a player who missed the splash still find it?
3. On a replay, do they notice that the other bridge came down?

**Telemetry:** `HuntRun` for `Hunt2`, plus for the second discovery whether the player reached the crossing before its second hint
(answers question 1 for every player).

**Build (prototype scope):**
- *Scene:* its own island `Workspace.WaterGarden` north of the Bush Hunt island, started as a copy of it (perimeter, entrance, sign,
  walled garden, gate, chest, exit portal; no arrival pad or leave portal: the bridge lands at its entrance) with a new middle: a meadow
  with three landmarks (copies of Level 1's, 3 bushes each) along a dry main stream; the stream runs to a fork with a waterwheel; from
  the fork a dry moat runs west and east across the island, one channel each way, each with a folded footbridge and, beyond it, a reed
  bed (4 reed clumps) in front of the walled garden. The water, the bridges and the wheel are authored wet / lowered (so Studio shows
  them); every client shows them dry / raised until its own run sends the water.
- *Entry:* Level 1's **back gate** (`BushHunt.NextGate`, in the walled garden's north wall behind the chest, the board over it signed
  **Water Garden · Easy**) and a bridge (`BushHunt.NextBridge`, from the terrace down to the Water Garden's entrance plaza; Level 1's
  `Area` reaches over it, so the walk is still in Level 1). The client swings the back gate open with the chest, like the front gate
  with the last switch. The server hands the run over when the character enters the Water Garden's `Area`: a Level 1 run that has opened
  its chest (already logged `found`) is replaced by a new Water Garden run; a player there without a run who has cleared Level 1 (walked
  back and in again) also gets one. No hub portal in the prototype.
- *Code:* a hunt is a chain of steps (Level 1 = one step): the server rolls one hiding spot per step at the start (Level 2's second step:
  a channel first, then one of its reeds); pressing a switch that is not the last starts the next step. Hints restart per step; the
  second step holds the guide back `hold` seconds.
- *Checks (Studio, desktop and the phone emulator):* Level 1 plays as before (one step, the gate opens, the chest pays). Opening Level
  1's chest swings its back gate open for this player only; walking over the bridge into the Water Garden starts its run (the guide
  follows). First switch: the water runs from the sluice down the main stream, spins the wheel and fills one channel; that channel's
  bridge lowers; the other stays dry and up; the water keeps flowing. The guide holds back ~9 s, then leads over the bridge; level 2
  waits beyond the bridge, level 3 noses the right reeds. The second switch opens the gate for this player only; the chest pays Hunt2's
  first clear once, then the daily repeat. Both channels seen over a few runs. `HuntRun` for Hunt2 with the second step's fields. No
  errors or warnings; `loc.py` checks pass.
- *As built:* the north bank is hedges with an invisible wall above them (`Barrier.BankWall`), so the only way to the reeds is a lowered
  bridge (a raised one stands in its hedge gap). The moat is shallow (bed 1.6 below the ground): the guide finds its ground with a ray from
  1.5 studs above its own, so it cannot climb out of anything deeper.

## 11. Next: the wild garden (FM5)
*Design (the user, 2026-12-06); not built. Milestone row: ROADMAP → FM5. Comes after FM4's publish, which answers §1's question (can a
new phone player read their pet?); the ladder (§12) waits for it.*

**Why.** As built, a hunt teaches the player to read their pet once. A repeat run only moves the bush: nothing to decide, and Coins the
field pays better. It is reached only from the hub, while a new player spends the first minutes in their own garden. **The question FM5
answers:** can something that happens in the wild make a player curious about their next harvest? Not by filling waiting time: a
Potato ripens in ~10 s online, so a new player's field is ready before any hunt; the hunt gives the next harvest something to look
forward to. Later, with slower crops, an outing can serve a goal the player already has (a personal best, seeds to replant).

**The first outing (the feel to build for).**
1. After the first planting a bumblebee lifts off the patch and the pet watches it fly away. An optional (E) **Follow the bee** prompt
   by the field (the Tutorial arrow stays) takes the player to the hunt garden's entrance; the hub portal still leads there too.
2. At the hive a bee rests on a branch, heavy with yellow pollen. The player shakes the branch; the pet sneezes and comes away with a
   yellow nose.
3. Right there, if crops are ripe at home: "Your potatoes are ready" with a **Home** button, landing at the own field. The note comes
   at a find, never mid-chase.
4. The player plants; the pet pats pollen onto the mound. The crop comes up **Big** (now and then Giant) and its weight goes onto the
   crop's record: the player grew the result of the hunt themselves.
5. A **bee house** appears beside the field (on no planting square): the souvenir of the first pollen trip.

**The moment to watch:** what the player does once the first Big potato is out: sells it, feeds it, plants again, opens the record or
heads back out. All of these are good. A player who forages and never works the field means we built a foraging game, not FM5.

**Encounters, not bushes.** The garden holds a few encounters that each play differently and read from afar; the player walks towards
the one they noticed (no board, no menu). Six bushes with one Search prompt would teach a fixed lap.
- **The pet helps with the player's choice.** Walking towards an encounter, the guide investigates it with them; it leads (the hint
  levels of §5, per encounter) only when the player stands still or wanders. A beginner can follow the pet all the way; a returning
  player spots the clue first. No timer, no fail state.
- **The bee: pollen.** Bees round the hive; one rests heavy with pollen on a branch, a different branch each time. Shaking it gives
  **pollen**, carried by the pet (its yellow nose) until used: the owner's next **hand** planting of a common crop rolls its size inside
  the Big band (the top 20 % of the size roll, GDD §7.9; about 1 in 7 of those Giant). One planting per pollen; a Tending pet's replant
  leaves it. Every pet can carry it; without a pet the player carries it (a yellow puff on the hand).
- **The rabbit: next-crop seeds.** A rabbit carries a seed pouch towards its burrow, past a decoy burrow; fresh earth and dropped husks
  show the way. Digging at the right burrow finds its stash: 2 seeds of the next common crop the player has not unlocked (seeds held can
  always be planted, GDD §7.9), or of the newest crop once all are open. The decoy only gives up loose earth.
- **The switch, gate and chest** (§2–§4) stay as an optional daily discovery; the chest pays §6's first clear and daily Coins. A player
  who came for pollen can leave the moment the pet's nose turns yellow.
- Later encounters come from §12's settings: the Water Garden's water (press, see where it flows, get there before the pet), a frog …

**Coming back.**
- Each encounter refills on server time, per player (faster online, capped away). The two refill apart, so a second outing straight
  after the first always has a worthwhile encounter left: never two empty landmarks and a countdown.
- The bee house is also a clue: a bee resting on its roof means the hive has pollen again.

**Rewards are garden items whose value shows when planting or harvesting:** a Big crop, next-crop seeds. Not the obby's rare-seed meter:
the hunt has its own identity. Coins stay with the chest. The refill time bounds the income, not the barn (finds are sold or planted);
`economy.py` models pollinated plantings and rabbit seeds per hour before the numbers are set.

**Stored:** the carried pollen, each encounter's refill time and the bee house, in the profile's `Hunts` entry (PROTOCOL when built).
Encounter ids (`Bee`, `Rabbit`) are stored and never renamed. The server picks the branch and the burrow, checks every action by distance
and refill, applies the pollen at planting and pays the seeds; the owner's client learns the branch and burrow (the guide needs them;
accepted as in §5).

**Prototype scope:** the prompt from the plot after planting, the two encounters in the Bush Hunt garden (at its hive and well
landmarks), pollen on one planting, the bee house, Home at the find. Art and motion: the bee and the pollen branch; the pet's sneeze,
yellow nose and pat on the mound (PetRoutine poses); the rabbit with its path, the decoy burrow. Behind the `BushHunt` release switch.

**Measure.** Split new players by UserId: half get the garden prompt and the bee, half do not (the hub portal stays for both); compare
the share still playing at 5 and 15 min and day-1 return. Not hunters against players who stay home: they choose themselves. Within
the prompted half: first planting → bee followed; pollen → the Big crop harvested; then another garden action (sell, feed, plant,
record opened) or a second outing without a prompt. A $10 cohort (~130 new players, ~65 a half) shows only large differences: run the
split over more than one campaign.

**Acceptance checks** (Studio, fresh test profile; desktop and the phone emulator):
- After the first planting the bee lifts off and the prompt shows; it takes the player to the hunt entrance. Walking to the hive, the
  guide investigates with the player; standing still or wandering, it leads to the pollen branch.
- The right branch gives pollen (the yellow nose; still carried after a rejoin); another branch only shakes. The ripe note with Home
  shows at the find, not before. The next hand planting gets the pat and rolls in the Big band (server test over many plantings: every
  factor in the band; plantings without pollen keep the normal roll); a Tending replant leaves the pollen.
- The rabbit walks past the decoy; the decoy gives nothing; the right burrow gives 2 next-crop seeds (a full barn refuses and the stash
  stays).
- A second outing straight after the first finds the other encounter ready; a used one refills on time, also across a rejoin; the bee
  on the bee house roof shows exactly while the hive has pollen.
- The switch stays optional; the chest pays the first clear once, then the daily Coins.
- Only the prompted half sees the prompt; telemetry logs the half. The server refuses an action out of reach or on an empty encounter.
- `economy.py check` and `loc.py` checks pass; no errors or warnings.

## 12. Later: growing the hunt
*On hold (the user, 2026-12-06) until the wild garden (§11) shows players coming back: the Medium game (Shifting Hedges), the Daily
Trail, hazards and new worlds. New encounters of the wild garden come from here.*

**Five settings.** Each new hunt changes one or two, so each adds one new idea; the pet's hint escalation stays in every hunt (the
daily included), so a first pet can finish all of them.

| Setting | Gentle | Middle | Hardest |
|---|---|---|---|
| **Map**: how you reach places | fixed | one change the player causes (water, a bridge) | several hand-built options combined; the daily combination |
| **Help**: the pet | leads | holds back so the player can lead | sniffs on request (a button with a cooldown, shorter with pet level) |
| **Goal** | one switch | a chain of two | a chain of three or four with a fork |
| **Hazards** | none | visible, easy to avoid | moving, needing timing |
| **World** | the garden | water, orchard, snow, night… | |

**Changing map, fixed landmarks.** The landmarks never move, because knowing where the frog pond is makes a returning player feel
clever. What changes is how they are reached: hand-built alternatives (water channel A / B, hedge arrangement 1–3, which bridge comes
down) combined per run. No generator: every variant is built and checked once.

**The ladder:**
1. **Bush Hunt · Easy** (built): learn to read the pet. Always available. Repeat runs could start with fainter hints (head turns only).
2. **Water Garden** (§10; its water a later wild-garden encounter): follow a change you caused.
3. **Shifting Hedges · Medium:** read the garden from a lookout, then choose a route. Pressing a switch opens a gap in a hedge (the player
   can watch it move first), showing a familiar landmark from a new side. A few hand-built arrangements, one rolled per run. The first
   hazard can come here, on a side path that can be avoided.
4. **The Daily Trail:** an optional shared puzzle combining a water fork and a hedge crossing, the same layout and clues for everyone
   that UTC day, so friends compare routes. Opening the chest is a clear; no wrong searches earns an extra distinction (never a gate).
5. **Other worlds** with the same settings, mostly new art.

**Hazards** cost seconds, never progress: each reads from afar (seen and heard, its path visible), nothing undoes a discovery, and
none appear in levels 1–2.
- **Bees** patrol a visible loop by the hive and buzz louder up close; a touch makes the player dizzy for ~2 s while the pet shoos
  them. A pet of a higher level could keep them away (a second reason to level pets).
- **A goose** chases the player a few studs back off its path. **Sprinklers** on a timer push back (a timing puzzle).
- **A magpie** snatches a shiny find and drops it in a bush nearby while the player watches.
- **A sleeping dog** wakes if the player hurries past; they go round (light sneaking, for the night world).

**Worlds:** each brings its own hiding spot, its own way to change the map and a free clue.

| World | Hide in | What the player changes | The free clue |
|---|---|---|---|
| Garden | bushes | the gate | the pet |
| Water | reeds | channels, bridges, the waterwheel | the flowing water |
| Orchard (autumn) | leaf piles | an apple cart rolling downhill | leaves in the wind |
| Snow | snowdrifts | an ice bridge that freezes | footprints in the snow (for a runaway critter) |
| Night | pots, lanterns | lanterns lighting a path | fireflies |

**Other:** a paw rating per run (3 paws = found on the first hint) as a bonus on top of the clear; a rare crop owned by a hunt from
Level 3 (EXPANSION §8.2); co-op hunts (two pets together) once hunts
have private routes.
