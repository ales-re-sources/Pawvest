-- StageConfig: single source of truth for stages (docs/GDD.md §3–5). Shared by server and client.
-- `key` is the DataStore key (best times, leaderboards, medals) and must never change for an existing stage.

local TimeFormat = require(script.Parent.TimeFormat)

local StageConfig = {}

StageConfig.HubName = "Central Island" -- loc: ignore (English source and fallback; players see Locale)
StageConfig.TopRows = 10 -- rows of a stage's Top-10 board and of the hub's star board

-- Medal tiers in ascending order (GDD §4–5). A medal is stored as its index here; 0 = no medal.
-- runMultiplier scales the repeat reward of a run with that medal.
StageConfig.Medals = {
	{ name = "Bronze", basePayout = 200, runMultiplier = 1 },
	{ name = "Silver", basePayout = 400, runMultiplier = 1.5 },
	{ name = "Gold", basePayout = 800, runMultiplier = 2 },
}

-- Medal index by tier name ("Silver" → 2).
StageConfig.MedalIndex = {}
for index, medal in StageConfig.Medals do
	StageConfig.MedalIndex[medal.name] = index
end

-- Repeat reward (GDD §5): max(RunRewardFloor, round(RunRewardBase × factor × medal multiplier × RunRewardDecay^n))
StageConfig.RunRewardBase = 50
StageConfig.RunRewardDecay = 0.8
StageConfig.RunRewardFloor = 10

-- One-time payout for the first finish of a stage, medal or not (GDD §5): round(FinishPayoutBase × factor)
StageConfig.FinishPayoutBase = 100
-- EV3b (rule 6, docs/ECONOMY.md → EV3): a stage with `firstClear = { coins, seeds, upTo }` pays `coins` for its first finish and all its
-- medals together (each payout its share of FinishPayoutBase + the medals' basePayouts) and, on the first finish, `seeds` seeds of the
-- newest unlocked common crop up to `upTo` (GardenField.ObbyFinish). Repeat runs keep `rewardFactor`.

-- Medal thresholds as multiples of tBase (GDD §4); a stage may point `tiers` at its own table.
-- Bronze unlocks the next stage, so it stays generous for first runs with deaths: 2.5 x tBase since 2026-10-30 (was 1.6).
StageConfig.DefaultTiers = { Bronze = 2.5, Silver = 1.1, Gold = 0.8 }

-- Per stage: `world` (1–4, GDD §3) and `requires` = { { id = <talent id>, level = <n> }, … } (talents the course needs;
-- shown as a hint and warning, never enforced). `order` is the position in the game. Since 2026-10-22 the key and the folder of
-- a world stage are its position ("Stage1" … "Stage5", docs/STAGES.md §7.4); the stage folders live in the world's folder
-- (Workspace.World1.Stage1 …), the Tutorial's in Workspace. `unlock` is { stage = <key>, medal = <tier> } or
-- { world = <n>, stars = <n> } (stars summed over that world's stages, GDD §3). `checkpointOrder` (optional) lists the
-- checkpoint folder names in course order where it differs from the numeric order (telemetry segments, docs/TELEMETRY.md).
StageConfig.Stages = {
	{
		key = "Tutorial", -- DataStore key of times, medals and the board: never changes again without migrating the stored profiles
		displayName = "Tutorial",
		folder = "Tutorial", -- stage folder in Workspace
		hubPortal = "TeleportToTutorial",
		order = 0,
		world = 0, -- a hub stage: the Tutorial belongs to no world
		requires = {},
		tBase = 30, -- seconds; provisional until measured in M6
		tiers = StageConfig.DefaultTiers,
		checkpointOrder = { "23", "24", "27", "25" }, -- 27 (before the beams) was added in FM2
		unlock = nil, -- nil = always open; otherwise { stage = <key>, medal = <tier> }
		unlockPrice = nil,
		rewardFactor = 0.5,
		firstClear = { coins = 250, seeds = 4, upTo = "Garlic" }, -- EV3b: first finish + its medals together, and a seed pack
	},
	{
		key = "Stage1", -- Island Hop
		displayName = "Stage 1",
		folder = "Stage1",
		order = 1,
		world = 1,
		requires = {},
		tBase = 52, -- seconds; provisional until measured in M6a
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Tutorial", medal = "Bronze" },
		unlockPrice = 200, -- a small price on purpose: Coins cannot be earned without a medal (a finish without one pays nothing), so this is a shortcut for later purchases (e.g. Coin packs), not a path for new players
		rewardFactor = 0.75, -- curve 0.5 + 0.25 × order (GDD §5)
		firstClear = { coins = 600, seeds = 4, upTo = "Tomato" }, -- EV3b: first finish + its medals together, and a seed pack
	},
	{
		key = "Stage2", -- Funfair, the variety stage (lasers, spinners, lava, choice steps)
		displayName = "Stage 2",
		folder = "Stage2",
		order = 2,
		world = 1,
		requires = {},
		tBase = 70,
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage1", medal = "Bronze" },
		unlockPrice = 1000,
		rewardFactor = 1.0,
		firstClear = { coins = 800, seeds = 4, upTo = "Tomato" }, -- EV3b: first finish + its medals together, and a seed pack
	},
	{
		key = "Stage3", -- Bounce House, bounce corridors (swapped with Blink 2026-11-08: the easier course comes first)
		displayName = "Stage 3",
		folder = "Stage3",
		order = 3,
		world = 1,
		requires = {},
		tBase = 100,
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage2", medal = "Bronze" },
		unlockPrice = 1500,
		rewardFactor = 1.25, -- curve 0.5 + 0.25 × order (GDD §5)
		firstClear = { coins = 1000, seeds = 4, upTo = "Tomato" }, -- EV3b: first finish + its medals together, and a seed pack
	},
	{
		key = "Stage4", -- Blink, the rhythm special (docs/STAGES.md §5.2, §7.7)
		displayName = "Stage 4",
		folder = "Stage4",
		order = 4,
		world = 1,
		requires = {},
		tBase = 60, -- seconds; provisional until measured in M6a (a perfect run takes about 40 s)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage3", medal = "Bronze" },
		unlockPrice = 2000,
		rewardFactor = 1.5,
		firstClear = { coins = 1250, seeds = 4, upTo = "Tomato" }, -- EV3b: first finish + its medals together, and a seed pack
	},
	{
		key = "Stage5", -- Fine Line, the precision finale
		displayName = "Stage 5",
		folder = "Stage5",
		order = 5,
		world = 1,
		requires = {},
		tBase = 120,
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage4", medal = "Bronze" },
		unlockPrice = 2000,
		rewardFactor = 1.75, -- curve 0.5 + 0.25 × order (GDD §5)
		firstClear = { coins = 1500, seeds = 4, upTo = "Tomato" }, -- EV3b: first finish + its medals together, and a seed pack
		checkpointOrder = { "20", "26", "21" }, -- level.2/26 lies between 20 and 21; 22 (7 studs before the finish) was deleted 2026-11-07
	},
	{
		key = "Stage6", -- Double Up (World 2, docs/STAGES.md §7.9): Double Jump gaps and ledges, lifts, slide movers
		displayName = "Stage 6",
		folder = "Stage6",
		order = 6,
		world = 2,
		requires = { { id = "DoubleJump", level = 1 } },
		tBase = 90, -- seconds; provisional until measured in M6b
		tiers = StageConfig.DefaultTiers,
		unlock = { world = 1, stars = 10 }, -- the world opener: 10 of the 15 stars of World 1
		unlockPrice = 2500,
		rewardFactor = 2.0, -- curve 0.5 + 0.25 × order (GDD §5)
		checkpointOrder = { "401", "402", "403", "404", "405", "407", "408" }, -- 407 / 408 were added later; 406 was deleted (S6 end staircase closed up, 2026-10-26)
	},
	{
		key = "Stage7", -- Seesaw: kit-local tilt plates, crosswind, crumbling rests
		displayName = "Stage 7",
		folder = "Stage7",
		order = 7,
		world = 2,
		requires = { { id = "DoubleJump", level = 1 } },
		tBase = 80, -- 100 until the user's first run took Gold / Silver with every coin collected (Gold < 64 s now)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage6", medal = "Bronze" },
		unlockPrice = 3000,
		rewardFactor = 2.25,
		checkpointOrder = { "501", "502", "503", "504", "505", "507", "508" }, -- 507 / 508 were added later; 506 (6 studs before the finish) was deleted 2026-10-29
	},
	{
		key = "Stage8", -- Turntable: turntables, sweeper bars, flippers, flat windmills
		displayName = "Stage 8",
		folder = "Stage8",
		order = 8,
		world = 2,
		requires = { { id = "DoubleJump", level = 1 } },
		tBase = 75, -- 105 until the user's first run took Gold / Silver with every coin collected (Gold < 60 s now)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage7", medal = "Bronze" },
		unlockPrice = 3000,
		rewardFactor = 2.5,
	},
	{
		key = "Stage9", -- Labyrinth (special): two shifting mazes under an iso camera, Double Jump hedge shortcuts
		displayName = "Stage 9",
		folder = "Stage9",
		order = 9,
		world = 2,
		requires = { { id = "DoubleJump", level = 1 } },
		tBase = 100, -- 105 in S6.2, 140 when the big maze grew to 15 x 15 (switch, guards, lava), 100 after the user's first run on it (106 s got Gold; Gold < 80 s now)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage8", medal = "Bronze" },
		unlockPrice = 3500,
		rewardFactor = 2.75,
		checkpointOrder = { "701", "702", "703", "705", "704" }, -- 705 = the switch room inside the big maze
	},
	{
		key = "Stage10", -- Clocktower (World 2 finale): a three-lap climb round a tower, everything on a 1 s clock tick
		displayName = "Stage 10",
		folder = "Stage10",
		order = 10,
		world = 2,
		requires = { { id = "DoubleJump", level = 1 } },
		tBase = 75, -- 135 in S6.3, 90 after the first runs, 75 when the user asked for more (Gold < 60 s; AhojRupert's best 65.9 s is Silver)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage9", medal = "Bronze" },
		unlockPrice = 4000,
		rewardFactor = 3.0,
	},
	{
		key = "Stage11", -- Triple Peaks (World 3, docs/STAGES.md §7.11): Triple Jump ledges, a lift, a crusher ridge
		displayName = "Stage 11",
		folder = "Stage11",
		order = 11,
		world = 3,
		requires = { { id = "DoubleJump", level = 2 } }, -- Triple Jump
		tBase = 55, -- 110 provisional, 85 when the user asked for more aggressive timing, 55 on 2026-10-30 (user's best 35.4 s; Gold < 44 s)
		tiers = StageConfig.DefaultTiers,
		unlock = { world = 2, stars = 10 }, -- the world opener: 10 of the 15 stars of World 2
		unlockPrice = 4000,
		rewardFactor = 3.25,
	},
	{
		key = "Stage12", -- Ice Rink: kit ice (KitIce), a crosswind on ice, a pressure door, Triple ledges onto ice
		displayName = "Stage 12",
		folder = "Stage12",
		order = 12,
		world = 3,
		requires = { { id = "DoubleJump", level = 2 } },
		tBase = 50, -- 120 provisional, 90 when the user asked for more aggressive timing, 50 on 2026-10-30 (user's best 31.7 s; Gold < 40 s)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage11", medal = "Bronze" },
		unlockPrice = 4500,
		rewardFactor = 3.5,
	},
	{
		key = "Stage13", -- Dash Bridge (docs/STAGES.md §7.12): 34-stud Long Dash gaps, swinging axes, rolling balls (kit Roll)
		displayName = "Stage 13",
		folder = "Stage13",
		order = 13,
		world = 3,
		requires = { { id = "DoubleJump", level = 2 }, { id = "Dash", level = 2 } }, -- Triple Jump, Long Dash
		tBase = 45, -- 120 provisional, 90 when the user asked for more aggressive timing, 45 on 2026-10-30 (user's best 27.9 s; Gold < 36 s)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage12", medal = "Bronze" },
		unlockPrice = 5000,
		rewardFactor = 3.75,
	},
	{
		key = "Stage14", -- Laser Lab (docs/STAGES.md §7.12): side view (Side camera), the Key Vault, laser grid, sweepers, colour climb, Long Dash gaps
		displayName = "Stage 14",
		folder = "Stage14",
		order = 14,
		world = 3,
		requires = { { id = "DoubleJump", level = 2 }, { id = "Dash", level = 2 } }, -- Triple Jump, Long Dash
		tBase = 95, -- 135 provisional, 95 on 2026-10-30 (user's best 60.4 s; Gold < 76 s)
		tiers = StageConfig.DefaultTiers,
		unlock = { stage = "Stage13", medal = "Bronze" },
		unlockPrice = 5500,
		rewardFactor = 4.0,
	},
	{
		key = "Stage15", -- Rising Tide (docs/STAGES.md §7.13): World 3 finale, a lava tide (KitTide) under World 3's signatures
		displayName = "Stage 15",
		folder = "Stage15",
		order = 15,
		world = 3,
		requires = { { id = "DoubleJump", level = 2 }, { id = "Dash", level = 2 } }, -- Triple Jump, Long Dash
		tBase = 55, -- 100 provisional, 55 on 2026-10-30 (user's best 34.8 s; Gold < 44 s)
		tiers = { Bronze = 2.5, Silver = 1.1, Gold = 46 / 55 }, -- Gold 46 s: +2 s on 2026-11-07 (the chimney's stamper gate, docs/STAGES.md §7.13)
		unlock = { stage = "Stage14", medal = "Bronze" },
		unlockPrice = 5500,
		rewardFactor = 4.25,
	},
}

-- Worlds (docs/STAGES.md §7.1): `stage.world` 1..n; a world is a courtyard in Workspace.<folder> (plaza, wall, return portal)
-- with a `spawn` part, the stage pads stand on it, and a gate model <gate> in Workspace.StartLocation (the hub) leads there.
-- The Tutorial is world 0 (the hub).
-- `soon = true` (S5): the world's stages are not built yet (not in StageConfig.Stages): its gate stays shut for everyone but admins,
-- the face reads "Coming soon" and the future requirement (`unlock` / `unlockPrice`, informational until S6 copies them onto the world's
-- first stage), `stageCount` = planned stages (5 per world, so the score panel and the gate show x / 15).
StageConfig.Worlds = {
	[1] = { name = "World 1", gate = "GateWorld1", folder = "World1", spawn = "Spawn" },
	[2] = { name = "World 2", gate = "GateWorld2", folder = "World2", spawn = "Spawn", stageCount = 5 },
	[3] = { name = "World 3", gate = "GateWorld3", folder = "World3", spawn = "Spawn", stageCount = 5 },
	[4] = { name = "World 4", gate = "GateWorld4", folder = "World4", spawn = "Spawn", soon = true, stageCount = 5,
		unlock = { world = 3, stars = 10 }, unlockPrice = 6000 },
}
StageConfig.WorldByGate = {}
StageConfig.WorldByName = {}
StageConfig.WorldByFolder = {}
for index, world in StageConfig.Worlds do
	world.index = index
	StageConfig.WorldByGate[world.gate] = world
	StageConfig.WorldByName[world.name] = world
	StageConfig.WorldByFolder[world.folder] = world
end

table.sort(StageConfig.Stages, function(a, b)
	return a.order < b.order
end)

StageConfig.ByKey = {}
StageConfig.ByFolder = {}
StageConfig.ByHubPortal = {}
for _, stage in StageConfig.Stages do
	StageConfig.ByKey[stage.key] = stage
	StageConfig.ByFolder[stage.folder] = stage
	if stage.hubPortal then
		StageConfig.ByHubPortal[stage.hubPortal] = stage
	end
end

-- Returns the stage whose folder contains `instance` (e.g. a script inside Workspace.World1.Stage2), and that folder. A stage
-- folder is the nearest ancestor named like a stage's `folder` whose parent is Workspace (hub stage) or a world folder.
function StageConfig.ForInstance(instance: Instance)
	local node = instance
	while node and node ~= workspace do
		local stage = StageConfig.ByFolder[node.Name]
		local parent = node.Parent
		if stage and parent and (parent == workspace or StageConfig.WorldByFolder[parent.Name]) then
			return stage, node
		end
		node = parent
	end
	error("StageConfig: no stage folder above " .. instance:GetFullName())
end

-- ForInstance without the error: (stage, folder), or nil when `instance` lies in no stage folder.
function StageConfig.TryForInstance(instance: Instance)
	local found, stage, folder = pcall(StageConfig.ForInstance, instance)
	if found then
		return stage, folder
	end
	return nil, nil
end

-- The area `instance` lies in: its stage folder (and the stage), or outside every stage the top-level Workspace child
-- that holds it (the hub's StartLocation, the Garden …; the instance itself when it is one) and nil.
function StageConfig.AreaOf(instance: Instance): (Instance, any)
	local stage, folder = StageConfig.TryForInstance(instance)
	if stage then
		return folder, stage
	end
	local root = instance
	while root.Parent and root.Parent ~= workspace do
		root = root.Parent
	end
	return root, nil
end

-- The folder of `stage` in the scene: Workspace.<world folder>.<stage folder> for a world stage, Workspace.<folder> for the hub
-- stage. StageFolder waits for the scene to load; FindStageFolder returns nil when it is not there (yet).
function StageConfig.StageFolder(stage): Instance
	local world = StageConfig.Worlds[stage.world]
	if world then
		return workspace:WaitForChild(world.folder):WaitForChild(stage.folder)
	end
	return workspace:WaitForChild(stage.folder)
end

function StageConfig.FindStageFolder(stage): Instance?
	local world = StageConfig.Worlds[stage.world]
	local parent = if world then workspace:FindFirstChild(world.folder) else workspace
	return parent and parent:FindFirstChild(stage.folder)
end

-- The part whose face shows a stage's stars, coins and lock lines: the Door of its start gate for a world stage (S4.0: the
-- stage lies physically behind the gate), the hub portal for a hub stage (the Tutorial). Waits for the scene to load.
function StageConfig.FaceTarget(stage): BasePart
	if StageConfig.Worlds[stage.world] then
		return StageConfig.StageFolder(stage):WaitForChild("Gate"):WaitForChild("Door")
	end
	return workspace:WaitForChild("StartLocation"):WaitForChild(stage.hubPortal):WaitForChild("Portal")
end

-- The stages of world `index`, in game order. A world's hub gate is open for a player when any of them is open (the first one
-- opens with the Tutorial medal or its price), so a player is never sent to a courtyard whose gates are all shut.
function StageConfig.StagesOfWorld(index: number)
	local list = {}
	for _, stage in StageConfig.Stages do
		if stage.world == index then
			table.insert(list, stage)
		end
	end
	return list
end

-- The gate part (the Portal of the world's hub gate model) a player touches to travel to the world.
function StageConfig.WorldGatePortal(world): BasePart
	return workspace:WaitForChild("StartLocation"):WaitForChild(world.gate):WaitForChild("Portal")
end

-- Score-panel key of the place a stage returns to: its world's name, or StageConfig.HubName for a hub stage.
function StageConfig.LocationKey(stage): string
	local world = StageConfig.Worlds[stage.world]
	return if world then world.name else StageConfig.HubName
end

-- Where a player lands on a stage's courtyard: on its Arrival marker (in front of the gate, the marker looks at the gate), turned
-- round to look away from the gate, over the island.
function StageConfig.ArrivalCFrame(arrival: BasePart): CFrame
	return arrival.CFrame * CFrame.Angles(0, math.pi, 0) + Vector3.new(0, 5, 0)
end

-- Where a player lands when they come back through a hub portal (a world's return gate, the Tutorial's return portal): in front
-- of the portal that sent them there, looking away from it, like stepping out of a door. The hub portals' LookVector points
-- away from the hub centre, so the hub side is behind them.
local HUB_EXIT_DISTANCE = 9 -- studs from the portal's centre, along the hub side
function StageConfig.HubExitCFrame(portal: BasePart): CFrame
	local look = portal.CFrame.LookVector
	local out = Vector3.new(-look.X, 0, -look.Z).Unit
	local feet = portal.Position.Y - portal.Size.Y / 2
	local position = Vector3.new(portal.Position.X, feet + 5, portal.Position.Z) + out * HUB_EXIT_DISTANCE
	return CFrame.lookAt(position, position + out)
end

-- Where a player is teleported when leaving `stage` (finish, Home button): the plaza in front of the stage's own gate for a world
-- stage, in front of the stage's hub portal for a hub stage (the Tutorial). Waits for the scene.
function StageConfig.ReturnCFrame(stage): CFrame
	if StageConfig.Worlds[stage.world] then
		return StageConfig.ArrivalCFrame(StageConfig.StageFolder(stage):WaitForChild("Arrival"))
	end
	local start = workspace:WaitForChild("StartLocation")
	return StageConfig.HubExitCFrame(start:WaitForChild(stage.hubPortal):WaitForChild("Portal"))
end

-- Time limit (seconds, tenths) for medal index `medal` on `stage`, or nil while the stage has no tBase.
function StageConfig.Threshold(stage, medal: number): number?
	if not stage.tBase then
		return nil
	end
	return TimeFormat.Tenths(stage.tBase * stage.tiers[StageConfig.Medals[medal].name])
end

-- Highest medal index whose threshold `elapsed` meets; 0 = none.
function StageConfig.EvaluateMedal(stage, elapsed: number): number
	local earned = 0
	for medal in StageConfig.Medals do
		local limit = StageConfig.Threshold(stage, medal)
		if limit and elapsed <= limit then
			earned = medal
		end
	end
	return earned
end

-- Coins for reaching `toMedal` when `fromMedal` is already earned; skipped lower tiers are paid too.
function StageConfig.Payout(stage, fromMedal: number, toMedal: number): number
	local coins = 0
	for medal = fromMedal + 1, toMedal do
		coins += StageConfig.Medals[medal].basePayout * StageConfig.OneTimeFactor(stage)
	end
	return math.floor(coins + 0.5)
end

-- One-time Coins for the first finish of `stage`, paid on top of any medal payout.
function StageConfig.FinishPayout(stage): number
	return math.floor(StageConfig.FinishPayoutBase * StageConfig.OneTimeFactor(stage) + 0.5)
end

-- The factor of a stage's one-time payouts (finish, medals): `firstClear.coins` spread over FinishPayoutBase + the medals' basePayouts, else
-- the stage's rewardFactor.
function StageConfig.OneTimeFactor(stage): number
	local first = stage.firstClear
	if not first then
		return stage.rewardFactor
	end
	local total = StageConfig.FinishPayoutBase
	for _, medal in StageConfig.Medals do
		total += medal.basePayout
	end
	return first.coins / total
end

-- Repeat reward for a run with medal index `medal` after `finishesToday` earlier finishes of `stage` today; 0 without a medal.
function StageConfig.RunReward(stage, medal: number, finishesToday: number): number
	if medal <= 0 then
		return 0
	end
	local raw = StageConfig.RunRewardBase * stage.rewardFactor * StageConfig.Medals[medal].runMultiplier
		* StageConfig.RunRewardDecay ^ finishesToday
	-- the epsilon keeps exact halves (37.5, 112.5) rounding up despite float error in 0.8^n
	return math.max(StageConfig.RunRewardFloor, math.floor(raw + 0.5 + 1e-9))
end

-- Player attribute that replicates the player's medal on `stage` to clients.
function StageConfig.MedalAttribute(stage): string
	return "Medal_" .. stage.folder
end

-- [stageKey] = medal index of `player` read from the mirrored Medal_ attributes, for `stages` (default: every stage).
function StageConfig.MedalsFromAttributes(player: Player, stages: { any }?): { [string]: number }
	local medals = {}
	for _, stage in stages or StageConfig.Stages do
		medals[stage.key] = player:GetAttribute(StageConfig.MedalAttribute(stage)) or 0
	end
	return medals
end

-- True when `medals` ([stageKey] = medal index) meet the stage's unlock bar, or the stage has no unlock rule (GDD §3).
function StageConfig.MeetsUnlockBar(stage, medals): boolean
	local rule = stage.unlock
	if not rule then
		return true
	end
	if rule.world then
		return StageConfig.WorldStars(medals, rule.world) >= rule.stars
	end
	return (medals[rule.stage] or 0) >= StageConfig.MedalIndex[rule.medal]
end

-- The `requires` entries of `stage` that the player does not meet; `levelOf(talentId)` is the player's talent level.
function StageConfig.MissingTalents(stage, levelOf: (string) -> number)
	local missing = {}
	for _, need in stage.requires do
		if levelOf(need.id) < need.level then
			table.insert(missing, need)
		end
	end
	return missing
end

-- Stars (medal indices) summed over the stages of `world` for `medals` ([stageKey] = medal index).
function StageConfig.WorldStars(medals, world: number): number
	local stars = 0
	for _, stage in StageConfig.Stages do
		if stage.world == world then
			stars += math.clamp(medals[stage.key] or 0, 0, #StageConfig.Medals)
		end
	end
	return stars
end

-- Most stars a world can give (3 per stage; a world whose stages are not built yet counts its planned stages).
function StageConfig.MaxWorldStars(world: number): number
	local count = 0
	for _, stage in StageConfig.Stages do
		if stage.world == world then
			count += 1
		end
	end
	local planned = StageConfig.Worlds[world] and StageConfig.Worlds[world].stageCount or 0
	return math.max(count, planned) * #StageConfig.Medals
end

-- Stars (medal indices) summed over all stages for `medals` ([stageKey] = medal index); the hub score panel and the
-- hub "most stars" board both use it.
function StageConfig.TotalStars(medals): number
	local stars = 0
	for _, stage in StageConfig.Stages do
		stars += math.clamp(medals[stage.key] or 0, 0, #StageConfig.Medals)
	end
	return stars
end

-- Most stars a player can have (3 per stage).
function StageConfig.MaxStars(): number
	return #StageConfig.Stages * #StageConfig.Medals
end

-- Player attribute that replicates the player's best time on `stage` (seconds, tenths; nil before the first finish).
function StageConfig.BestAttribute(stage): string
	return "Best_" .. stage.folder
end

-- ReplicatedStorage attribute that carries a stage's Top-10 (PlayerTimerHandler, whenever this server reads or writes the
-- board): JSON { t = { seconds, … }, u = { userId or 0, … }, n = name of #1 or "" }, fastest first.
function StageConfig.BoardAttribute(stage): string
	return "Board_" .. stage.folder
end

-- Thumbnail (image asset) of each world stage for the world gate stage panel (GDD §3; ROADMAP → SP). SP0 shots are auto-pilot
-- (tools/stage_thumbs.luau); SPT<n> replaces one with its curated shot. Sources: docs/art/stages/ (640×360 masters);
-- uploaded at 320×180 (the panel draws 120×68 on desktop, so this stays sharp up to about 2.6× display scale).
StageConfig.Thumbs = {
	Stage1 = "rbxassetid://115267766192884",
	Stage2 = "rbxassetid://110171284420249",
	Stage3 = "rbxassetid://76523152133684",
	Stage4 = "rbxassetid://77188328745108",
	Stage5 = "rbxassetid://114552544694014",
	Stage6 = "rbxassetid://116593305796257",
	Stage7 = "rbxassetid://139783066501408",
	Stage8 = "rbxassetid://121672003565486",
	Stage9 = "rbxassetid://120216409849331",
	Stage10 = "rbxassetid://87116108552625",
	Stage11 = "rbxassetid://90401524527307",
	Stage12 = "rbxassetid://88258488995092",
	Stage13 = "rbxassetid://82687041673218",
	Stage14 = "rbxassetid://85073530602303",
	Stage15 = "rbxassetid://122228160626492",
}

-- Player attribute that replicates whether the player may enter `stage` (bar met or bought).
function StageConfig.UnlockedAttribute(stage): string
	return "Unlocked_" .. stage.folder
end

-- True when the mirrored Unlocked_ attribute of `player` is set for any of `stages` (a world's hub gate is open when
-- any of its stages is).
function StageConfig.AnyUnlocked(player: Player, stages: { any }): boolean
	for _, stage in stages do
		if player:GetAttribute(StageConfig.UnlockedAttribute(stage)) == true then
			return true
		end
	end
	return false
end

return StageConfig
