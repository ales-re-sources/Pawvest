# Pawvest — Bush Hunt (FM4)

*Status: Implemented, Studio-validated on desktop (2026-12-05); phone emulator and a second client not yet checked. Milestone row:
ROADMAP → FM4. Do not publish it before the FM3 campaigns end (2026-12-10). As built: GDD §3 (Bush Hunt), LAYOUT (HuntConfig,
HuntService, HuntClient, PetGuide, the BushHunt scene).*

## 1. Why
The obby is the only road to progression (world stars, rare crops: EXPANSION §8.1). Ad campaign 1 showed new players stopping at the
obby (the Tutorial finished by 25 %, nobody reached World 2), and every skill wall became a call to ease it. The Bush Hunt is a second
kind of adventure: low-stress, completion-gated (EXPANSION §8.3), phone first, leading to the same kind of rewards, so the obby can stay
the skill path. On the hub its portal is signed **Bush Hunt · Easy** and the obby's route **Obby · Hard**: the rating names the obby,
while the Tutorial portal keeps its own name, so nobody reads the (gentle) Tutorial as hard. A **Medium** game is still to choose
(ROADMAP → FM4).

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
  genuinely different puzzle later (§10).
- **Size for 1–2 minutes** without making it a walk: about 150 × 110 studs (WalkSpeed 16: ~10 s to cross), the paths winding between
  hedges so the chest is seen early but reached only round the garden. Length comes from places to look, not distance.
- **Five landmarks**, 30–40 studs apart, each with 3–4 bushes (about 18 bushes): a crooked apple tree, an overturned wheelbarrow, a
  frog pond, a beehive, an old well. Each has its own silhouette and colour (readable on a phone from across the garden); blocky Stud
  style like the rest of the island.
- **As built:** 128 × 208 studs (garden 116 × 136 inside the hedges, the walled garden on a terrace behind), centre (-885, -915);
  the chest on a stepped dais under a light beam, seen over the gate from the entrance. Invisible walls above the walled garden's
  walls and gate reach 72 studs over the ground (no way in from the apple tree with triple jump + dash); the `Area` box is 200 tall
  so a high jump never counts as leaving. Hedges, walls and paths are offset by hundredths of a stud where they meet (no z-fighting:
  `tools/kit_coplanar_audit.luau` with `STATIC_ROOT = "BushHunt"` says clean, bottoms on the ground aside).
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
- **Hint levels** (a run starts at 1; never a step back within a run):
  1. *Scent:* head turns and trots ahead / stops towards the right landmark, as the player moves.
  2. *Show the place* — after 40 s or 3 wrong searches: the pet goes to the right landmark and waits there, looking at the player.
  3. *Show the bush* — after 70 s or 5 wrong searches: the pet rustles the right bush itself (the switch's edge shows). The player
     still searches and presses.
- **A better nose with a higher level:** the guide's pet level brings levels 2 and 3 sooner, linearly from 40 s / 70 s at level 1 to
  15 s / 35 s at level 20 (the wrong-search counts stay 3 / 5). The base times are built for a newcomer's level-1 pet, so a level only
  speeds the hunt up, never gates it. No new trait: Scouting stays the obby's (GDD §7.9), keeping the start simple.
- **Seen from afar:** at level 1 the guide stays within 45 studs of its owner; at levels 2 and 3 it goes to the place however far, and
  while it waits more than 14 studs from its owner a 🐾 floats above it, drawn through hedges (the pet itself is hidden by them).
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
- `HuntRun` (`LogCustomEvent`, value = run seconds): CF01 hunt id (`Hunt1`) · CF02 end (`found` / `exit` / `home` / `quit`) · CF03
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

## 10. Later
- Repeat runs start with fainter hints (head turns only) so the pet is not a walk-through.
- More gardens with a different twist each (two switches in order, a switch that moves the gate, a hedge maze as the **Medium** game).
- A rare crop owned by the hunt; the hunt in onboarding as an alternative to the stage step.
