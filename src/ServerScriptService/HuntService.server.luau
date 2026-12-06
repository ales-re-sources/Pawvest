-- HuntService (FM4, docs/BUSH_HUNT.md): the hunts' server side (Hunt1 the Bush Hunt, Hunt2 the Water Garden). Server-only.
-- Remotes (ReplicatedStorage.Hunt; the protocol table is docs/PROTOCOL.md):
--   Search(spotId)   client → server: the player searches spot "<Group>/<Spot>" of the run's step (prompt (E) at the bush / reeds)
--   Press()          client → server: the player presses the switch revealed in the step's spot
--   Open()           client → server: the player opens the chest
--   Run(state | nil) server → client: the player's run on every change (start, wrong count, phase, step); nil = no run any more
--                    state = { hunt, step, steps, trail = { spot of step 1 .. this step }, bush = this step's spot,
--                    started / stepStarted = workspace:GetServerTimeNow() of the run's / step's start, wrong (this step's),
--                    phase = "search" | "found" | "open" | "done" } ("open" / "done" only after the last step's press)
--   Result           server → client (key, ok, detail / reason), Remotes.Results:
--                    "search" { bush, right } | "press" { step } | "open" { kind = "first" | "daily" | "none", coins, seeds? = { crop, count } };
--                    reasons: "far" (too far from the bush / switch / chest), "state" (no run, wrong phase, profile not loaded),
--                    "unknown" (not a bush of the hunt)
-- A run starts at the hunt's hub portal (Hunt1: HuntPortal.Portal, via StageScripts.Portal; the character lands on the Arrival) or, for
-- a hunt with `after` (Hunt2), when the character walks into its Area: from the earlier hunt's back gate once that run's chest is open
-- (the run is handed over), or without a run after a clear of the earlier hunt. The server rolls one spot per step (never the previous
-- run's spot of that step; a `byGroup` step rolls its group first). It ends with a reason for telemetry (Telemetry.HuntRun):
--   "found" the chest was opened (the run stays as phase "done" while the player is on the island, so the gates stay open; walking
--           on into the next hunt replaces it, already logged)
--   "exit"  the ExitPortal (behind the chest) or the LeavePortal (behind the arrival) took the player back to the hub    "home" the character is outside HuntConfig.InArea (Home button,
--   respawn, a fall) for a 1 s sample    "quit" the player left the game
-- Rewards: profile Hunts[huntId] = { Clears, LastDay (UTC day) }: the first clear pays HuntConfig firstClear (Coins + seeds), the first
-- clear of each later UTC day pays dailyCoins, any other opening pays nothing. Every request is checked on the server (phase, the
-- character's distance to the part); the client sends no position, time or reward.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local HuntConfig = require(ReplicatedStorage.HuntConfig)
local ReleaseConfig = require(ReplicatedStorage.ReleaseConfig)

-- Not released (ReleaseConfig.BushHunt): the hunts' scene and the hub signs go to ServerStorage, so no player sees or reaches them,
-- and no remotes are made (HuntClient stops by the same switch).
if not ReleaseConfig.On("BushHunt") then
	local function hide(parent: Instance?, name: string?)
		local instance = parent and name and parent:FindFirstChild(name)
		if instance then
			instance.Parent = ServerStorage
		end
	end
	local start = workspace:FindFirstChild("StartLocation")
	hide(start, "ObbySign")
	for _, hunt in HuntConfig.Hunts do
		hide(workspace, hunt.folder)
		hide(start, hunt.hubPortal)
	end
	return
end

local Locale = require(ReplicatedStorage.Locale)
local Num = require(ReplicatedStorage.Num)
local PetConfig = require(ReplicatedStorage.PetConfig)
local StageConfig = require(ReplicatedStorage.StageConfig)
local TimeFormat = require(ReplicatedStorage.TimeFormat)
local CharacterUtil = require(ServerScriptService.CharacterUtil)
local CoinRewards = require(ServerScriptService.CoinRewards)
local GardenField = require(ServerScriptService.GardenField)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local RateLimit = require(ServerScriptService.RateLimit)
local Remotes = require(ServerScriptService.Remotes)
local Telemetry = require(ServerScriptService.Telemetry)

local SEARCH_COOLDOWN = 0.3 -- seconds per player
local ACT_COOLDOWN = 0.5 -- Press and Open
local VERTICAL_REACH = 20 -- studs: the vertical part of the distance checks (the horizontal one is the prompt distance + slack)
local SAMPLE_INTERVAL = 1 -- seconds between samples of who is still on the island
local MISSING_GRACE = 3 -- seconds without a character before the run counts as left
local SCENE_WAIT = 30 -- seconds to wait for a scene part (the scene is Studio-only and may not exist in every place)
local PANEL_KEY = "hunt" -- the score panel / telemetry area while on the island (not a stage key: the panel shows no run view)
local MAX_ID_LENGTH = 40

local handlers = workspace:WaitForChild("Handlers")
local StageScripts = require(handlers:WaitForChild("StageScripts"))
local TimerHandler = require(handlers:WaitForChild("PlayerTimerHandler"))

local _, remotes = Remotes.Folder("Hunt", { "Search", "Press", "Open", "Run", "Result" })
local reject, succeed = Remotes.Results(remotes.Result)
local allowSearch = RateLimit.new(SEARCH_COOLDOWN)
local allowPress = RateLimit.new(ACT_COOLDOWN)
local allowOpen = RateLimit.new(ACT_COOLDOWN)

type StepLog = { wrong: number, hint: number?, guide: number?, crossed: boolean? }

type Run = {
	hunt: any,
	spots: { string }, -- the switch's spot id per step
	step: number, -- the step being played (1..#spots)
	started: number, -- workspace:GetServerTimeNow() at the start (sent to the client)
	startClock: number, -- os.clock() at the start
	stepStarted: number, -- the same for the current step
	stepClock: number,
	wrongSet: { [string]: boolean }, -- the current step's wrong spots (each counted once)
	log: { StepLog }, -- per step: wrong searches; hint / guide level when its right spot was searched; crossed (step 2+)
	phase: string, -- "search" | "found" | "open" | "done"
	endClock: number?, -- when the chest was opened
	reported: boolean, -- HuntRun was sent
	missingSince: number?,
}

local runs: { [Player]: Run } = {}
local previousSpots: { [Player]: { [string]: string } } = {} -- "<hunt>:<step>" → the last run's spot: never twice in a row

-- The guide pet's level (the highest equipped), 0 without a pet.
local function guideLevel(player: Player): number
	local _, level = HuntConfig.Guide(PetConfig.DecodeEquipped(player:GetAttribute(PetConfig.AttributeName)))
	return level
end

local function sendRun(player: Player, run: Run?)
	if not player.Parent then
		return
	end
	if run then
		remotes.Run:FireClient(player, {
			hunt = run.hunt.id,
			step = run.step,
			steps = #run.spots,
			trail = table.move(run.spots, 1, run.step, 1, {}),
			bush = run.spots[run.step],
			started = run.started,
			stepStarted = run.stepStarted,
			wrong = run.log[run.step].wrong,
			phase = run.phase,
		})
	else
		remotes.Run:FireClient(player, nil)
	end
end

-- The current step's hint level now.
local function stepHint(run: Run, guide: number): number
	return HuntConfig.StepHintLevel(run.hunt, run.step, os.clock() - run.stepClock, run.log[run.step].wrong, guide)
end

-- Logs the run's HuntRun once. Each step's hint level / guide level are those of the moment its right spot was searched, else of
-- now (the step being played); steps not reached are left out. Step 2+ add whether the player crossed before the step's hint 2.
local function report(player: Player, run: Run, reason: string)
	if run.reported then
		return
	end
	run.reported = true
	local seconds = (run.endClock or os.clock()) - run.startClock
	local now = guideLevel(player)
	local first = run.log[1]
	local guide = first.guide or now
	local hint = first.hint or (if run.step == 1 then stepHint(run, guide) else 1)
	local extra = ""
	for index = 2, run.step do
		local entry = run.log[index]
		local stepHintLevel = entry.hint or (if index == run.step then stepHint(run, entry.guide or now) else 1)
		extra ..= string.format("/w%dh%dx%d", math.min(entry.wrong, 5), stepHintLevel, if entry.crossed then 1 else 0)
	end
	Telemetry.HuntRun(player, run.hunt.id, seconds, reason, first.wrong, hint, guide, extra)
end

-- The run is over for good (left the island): logs it unless the chest did, forgets it and tells the client.
local function finish(player: Player, reason: string)
	local run = runs[player]
	if not run then
		return
	end
	report(player, run, reason)
	runs[player] = nil
	sendRun(player, nil)
end

-- One spot of step `step` (a `byGroup` step: a group first, each equally often), never the player's previous one there.
local function rollSpot(player: Player, hunt, step: number): string?
	local previous = previousSpots[player] or {}
	previousSpots[player] = previous
	local key = hunt.id .. ":" .. step
	local only: string? = nil
	if hunt.steps[step].byGroup then
		local groups = HuntConfig.Groups(hunt, step)
		if #groups == 0 then
			return nil
		end
		only = groups[math.random(1, #groups)]
	end
	local ids = HuntConfig.SpotIds(hunt, step, only)
	local choices = {}
	for _, id in ids do
		if id ~= previous[key] then
			table.insert(choices, id)
		end
	end
	if #choices == 0 then
		choices = ids
	end
	if #choices == 0 then
		return nil
	end
	local spot = choices[math.random(1, #choices)]
	previous[key] = spot
	return spot
end

local function startRun(player: Player, hunt)
	finish(player, "exit") -- a run still going on is replaced
	local spots, log = {}, {}
	for step = 1, #hunt.steps do
		local spot = rollSpot(player, hunt, step)
		if not spot then
			warn("HuntService: no hiding spots for step " .. step .. " in Workspace." .. hunt.folder)
			return
		end
		spots[step] = spot
		log[step] = { wrong = 0 }
	end
	local now, clock = workspace:GetServerTimeNow(), os.clock()
	local run: Run = {
		hunt = hunt,
		spots = spots,
		step = 1,
		started = now,
		startClock = clock,
		stepStarted = now,
		stepClock = clock,
		wrongSet = {},
		log = log,
		phase = "search",
		reported = false,
	}
	runs[player] = run
	sendRun(player, run)
	-- Hunts[id].Runs: runs started (the FM3 arrow split's "tried" mirror; payOut keeps the field)
	local profile = PlayerProfile.Get(player)
	if profile then
		if type(profile.Hunts) ~= "table" then
			profile.Hunts = {}
		end
		local entry = profile.Hunts[hunt.id]
		if type(entry) ~= "table" then
			entry = {}
			profile.Hunts[hunt.id] = entry
		end
		entry.Runs = (if Num.Whole(entry.Runs, 1e9) then entry.Runs else 0) + 1
		PlayerProfile.Save(player)
	end
	player:SetAttribute(HuntConfig.TriedAttribute, true)
end

-- The character is alive and within prompt distance (+ slack) of `part`, horizontally, and a sane vertical distance.
local function near(player: Player, part: BasePart?): boolean
	local _, root = CharacterUtil.Live(player)
	if not (root and part) then
		return false
	end
	local offset = root.Position - part.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return horizontal <= HuntConfig.PromptDistance + HuntConfig.ReachSlack and math.abs(offset.Y) <= VERTICAL_REACH
end

-- The bush's `Core` (its PrimaryPart).
local function coreOf(bush: Model?): BasePart?
	local core = bush and (bush.PrimaryPart or bush:FindFirstChild("Core"))
	return if core and core:IsA("BasePart") then core else nil
end

local function chestBase(hunt): BasePart?
	local folder = workspace:FindFirstChild(hunt.folder)
	local chest = folder and folder:FindFirstChild("Chest")
	local base = chest and (chest:IsA("Model") and chest.PrimaryPart or chest:FindFirstChild("Base"))
	return if base and base:IsA("BasePart") then base else nil
end

-- Whether the player has cleared hunt `huntId` at least once (the profile is loaded).
local function hasCleared(player: Player, huntId: string): boolean
	local profile = PlayerProfile.Get(player)
	local entry = profile and type(profile.Hunts) == "table" and profile.Hunts[huntId]
	return type(entry) == "table" and Num.Whole(entry.Clears, 1e9) and entry.Clears > 0
end

-- A run starts on the island: a running stage timer is cancelled (like leaving a stage), the score panel shows the hunt
local function enterHunt(player: Player, hunt)
	TimerHandler.ResetTimer(player)
	startRun(player, hunt)
	TimerHandler.UpdateScorePanel(player, PANEL_KEY)
end

-- Remotes ---------------------------------------------------------------------------------------------------------------------

remotes.Search.OnServerEvent:Connect(function(player: Player, bushId: any)
	if not allowSearch(player) then
		return
	end
	local run = runs[player]
	if not run or run.phase ~= "search" then
		reject(player, "search", "state")
		return
	end
	if type(bushId) ~= "string" or #bushId > MAX_ID_LENGTH then
		reject(player, "search", "unknown")
		return
	end
	local bush = HuntConfig.FindSpot(run.hunt, run.step, bushId) -- only the current step's spots
	if not bush then
		reject(player, "search", "unknown")
		return
	end
	local core = coreOf(bush)
	if not core then
		reject(player, "search", "unknown")
		return
	end
	if not near(player, core) then
		reject(player, "search", "far")
		return
	end

	local right = bushId == run.spots[run.step]
	local entry = run.log[run.step]
	if right then
		local guide = guideLevel(player)
		entry.guide = guide
		entry.hint = stepHint(run, guide)
		run.phase = "found"
		sendRun(player, run)
	elseif not run.wrongSet[bushId] then
		run.wrongSet[bushId] = true
		entry.wrong += 1
		sendRun(player, run)
	end
	succeed(player, "search", { bush = bushId, right = right })
end)

remotes.Press.OnServerEvent:Connect(function(player: Player)
	if not allowPress(player) then
		return
	end
	local run = runs[player]
	if not run or run.phase ~= "found" then
		reject(player, "press", "state")
		return
	end
	local step = run.step
	local core = coreOf(HuntConfig.FindSpot(run.hunt, step, run.spots[step]))
	if not core then
		reject(player, "press", "state")
		return
	end
	if not near(player, core) then -- the switch sits in the bush
		reject(player, "press", "far")
		return
	end
	if step < #run.spots then
		-- the next step: its search starts now (hints restart)
		run.step = step + 1
		run.stepStarted = workspace:GetServerTimeNow()
		run.stepClock = os.clock()
		run.wrongSet = {}
		run.phase = "search"
	else
		run.phase = "open"
	end
	sendRun(player, run)
	succeed(player, "press", { step = step })
end)

-- Pays the opening and updates Hunts[hunt.id]: the first clear (Coins + seeds), else the first of a UTC day, else nothing.
-- Returns the Open answer: { kind, coins, seeds? }.
local function payOut(player: Player, profile, hunt)
	if type(profile.Hunts) ~= "table" then
		profile.Hunts = {}
	end
	local entry = profile.Hunts[hunt.id]
	if type(entry) ~= "table" then
		entry = {}
		profile.Hunts[hunt.id] = entry
	end
	local clears = if Num.Whole(entry.Clears, 1e9) and entry.Clears > 0 then entry.Clears else 0
	local lastDay = if Num.Finite(entry.LastDay) then entry.LastDay else 0
	local today = TimeFormat.UtcDay(os.time())

	local result: { [string]: any } = { kind = "none", coins = 0 }
	if clears == 0 then
		result.kind = "first"
		result.coins = CoinRewards.Grant(player, hunt.firstClear.coins, "hunt") or 0
		result.seeds = GardenField.FirstClearSeeds(player, { firstClear = hunt.firstClear })
	elseif lastDay ~= today then
		result.kind = "daily"
		result.coins = CoinRewards.Grant(player, hunt.dailyCoins, "hunt") or 0
	end
	entry.Clears = clears + 1
	entry.LastDay = today
	PlayerProfile.Save(player)
	return result
end

remotes.Open.OnServerEvent:Connect(function(player: Player)
	if not allowOpen(player) then
		return
	end
	local run = runs[player]
	local profile = PlayerProfile.Get(player)
	if not run or run.phase ~= "open" or not profile then
		reject(player, "open", "state")
		return
	end
	if not near(player, chestBase(run.hunt)) then
		reject(player, "open", "far")
		return
	end
	run.phase = "done" -- before anything is paid: a repeated request finds no open chest
	run.endClock = os.clock()
	local result = payOut(player, profile, run.hunt)
	report(player, run, "found")
	sendRun(player, run)
	succeed(player, "open", result)
end)

-- Leaving the island --------------------------------------------------------------------------------------------------------

-- The score panel (and so the telemetry area) goes back to the hub unless something else (Home button) already moved it.
local function panelToHub(player: Player)
	if TimerHandler.GetPanelKey(player) == PANEL_KEY then
		TimerHandler.UpdateScorePanel(player, StageConfig.HubName)
	end
end

-- Step 2+: the player crossed to the step's group (its Center, within CrossRadius) while its hint was still level 1 (telemetry).
local function checkCrossed(player: Player, run: Run, root: BasePart)
	local entry = run.log[run.step]
	if run.step < 2 or run.phase ~= "search" or entry.crossed ~= nil then
		return
	end
	local group = HuntConfig.FindGroup(run.hunt, run.step, run.spots[run.step])
	local center = group and group:FindFirstChild("Center")
	if not (center and center:IsA("BasePart")) then
		return
	end
	local offset = root.Position - center.Position
	if Vector3.new(offset.X, 0, offset.Z).Magnitude <= HuntConfig.CrossRadius then
		entry.crossed = stepHint(run, guideLevel(player)) <= 1
	end
end

-- The hunt with `after` whose Area the character has walked into, if that starts its run: a run of the earlier hunt whose chest is
-- open (came through the back gate), or no run and a clear of the earlier hunt (walked back and in again).
local function walkedInto(player: Player, run: Run?, position: Vector3): any?
	for _, hunt in HuntConfig.Hunts do
		if hunt.after and not (run and run.hunt == hunt) and HuntConfig.InArea(hunt, position) then
			if run then
				if run.hunt.id == hunt.after.hunt and run.phase == "done" then
					return hunt
				end
			elseif hasCleared(player, hunt.after.hunt) then
				return hunt
			end
		end
	end
	return nil
end

-- Once a second: a character that walked into a hunt with `after` starts its run; a player whose character is outside the run's
-- island Area (Home button, respawn, a fall) or has been gone for a few seconds has left: the run ends "home".
task.spawn(function()
	while true do
		task.wait(SAMPLE_INTERVAL)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local walked = root and root:IsA("BasePart") and walkedInto(player, runs[player], root.Position)
			if walked then
				enterHunt(player, walked)
			end
		end
		for player, run in runs do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local left = false
			if root and root:IsA("BasePart") then
				run.missingSince = nil
				left = not HuntConfig.InArea(run.hunt, root.Position)
				if not left then
					checkCrossed(player, run, root)
				end
			else
				run.missingSince = run.missingSince or os.clock()
				left = os.clock() - run.missingSince > MISSING_GRACE
			end
			if left then
				finish(player, "home")
				panelToHub(player)
			end
		end
	end
end)

-- A leaving player's run ends "quit" (once: report ignores a second call). PlayerProfile.OnLeaving also runs when the server shuts
-- down (BindToClose); PlayerRemoving covers a leave whose callbacks have not run yet.
local function quit(player: Player)
	local run = runs[player]
	if run then
		report(player, run, "quit")
		runs[player] = nil
	end
end

PlayerProfile.OnLeaving(quit)

-- HuntTried (FM3 arrow split): any hunt entry in the profile = a run was started (or a chest opened before Runs was counted)
PlayerProfile.OnReady(function(player: Player, profile)
	local tried = false
	if type(profile.Hunts) == "table" then
		for _, entry in profile.Hunts do
			tried = tried or type(entry) == "table"
		end
	end
	player:SetAttribute(HuntConfig.TriedAttribute, tried)
end)

Players.PlayerRemoving:Connect(function(player)
	quit(player)
	previousSpots[player] = nil
end)

-- Scene ---------------------------------------------------------------------------------------------------------------------------

-- Waits for the instance at `names` below `root`; nil (with a warning) if one is missing after SCENE_WAIT.
local function waitPath(root: Instance, names: { string }): Instance?
	local node: Instance = root
	for _, name in names do
		local child = node:WaitForChild(name, SCENE_WAIT)
		if not child then
			warn("HuntService: " .. node:GetFullName() .. "." .. name .. " is missing (scene not built here?), skipped")
			return nil
		end
		node = child
	end
	return node
end

-- Title and difficulty texts on a sign's SurfaceGui (`Gui` with TextLabels Title and Difficulty).
local function writeSign(gui: Instance?, titleKey: string, difficultyKey: string)
	local title = gui and gui:FindFirstChild("Title")
	local difficulty = gui and gui:FindFirstChild("Difficulty")
	if title and title:IsA("TextLabel") then
		Locale.SetKey(title, titleKey)
	end
	if difficulty and difficulty:IsA("TextLabel") then
		Locale.SetKey(difficulty, difficultyKey)
	end
end

local function setUpSigns(hunt)
	task.spawn(function()
		writeSign(waitPath(workspace, { hunt.folder, "Sign", "Board", "Gui" }), hunt.titleKey, hunt.difficultyKey)
	end)
	if hunt.after then
		-- the board over the back gate in the earlier hunt's walled garden
		local earlier = HuntConfig.Hunts[hunt.after.hunt]
		task.spawn(function()
			writeSign(waitPath(workspace, { earlier.folder, hunt.after.gate, "Board", "Gui" }), hunt.titleKey, hunt.difficultyKey)
		end)
	end
	if not hunt.hubPortal then
		return
	end
	task.spawn(function()
		local start = workspace:WaitForChild("StartLocation", SCENE_WAIT)
		if not start then
			return
		end
		writeSign(waitPath(start, { hunt.hubPortal, "Portal", "Gui" }), hunt.titleKey, hunt.difficultyKey)
		writeSign(waitPath(start, { "ObbySign", "Board", "Gui" }), "hunt.obby", "hunt.difficulty.hard")
	end)
end

-- The hub portal starts a run of a hunt without `after` (the character lands on Arrival; a hunt with `after` is walked into);
-- the ExitPortal / LeavePortal (the latter only where there is an Arrival) end it and return to the hub (in front of the Bush Hunt's
-- hub portal).
local function setUpPortals(hunt)
	local start = workspace:WaitForChild("StartLocation", SCENE_WAIT)
	local hubPortal = start and waitPath(start, { HuntConfig.Default.hubPortal, "Portal" })
	if not (hubPortal and hubPortal:IsA("BasePart")) then
		return
	end
	if not hunt.after then
		StageScripts.Portal(hubPortal, {
			destination = function()
				local folder = workspace:FindFirstChild(hunt.folder)
				local arrival = folder and folder:FindFirstChild("Arrival")
				if not (arrival and arrival:IsA("BasePart")) then
					warn("HuntService: Workspace." .. hunt.folder .. ".Arrival is missing")
					return nil
				end
				return arrival.CFrame + Vector3.new(0, 4, 0)
			end,
			onTeleport = function(player)
				enterHunt(player, hunt)
			end,
		})
	end

	-- ExitPortal beside the chest, LeavePortal behind the arrival (gives up a run that is still going)
	for _, name in if hunt.after then { "ExitPortal" } else { "ExitPortal", "LeavePortal" } do
		task.spawn(function()
			local exitPortal = waitPath(workspace, { hunt.folder, name })
			if not (exitPortal and exitPortal:IsA("BasePart")) then
				return
			end
			StageScripts.Portal(exitPortal, {
				destination = function()
					return StageConfig.HubExitCFrame(hubPortal)
				end,
				onTeleport = function(player)
					finish(player, "exit")
					TimerHandler.UpdateScorePanel(player, StageConfig.HubName)
				end,
			})
		end)
	end
end

for _, hunt in HuntConfig.Hunts do
	setUpSigns(hunt)
	task.spawn(setUpPortals, hunt)
end
