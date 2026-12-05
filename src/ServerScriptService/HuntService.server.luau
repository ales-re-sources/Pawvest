-- HuntService (FM4, docs/BUSH_HUNT.md): the Bush Hunt's server side. Server-only.
-- Remotes (ReplicatedStorage.Hunt; the protocol table is docs/PROTOCOL.md):
--   Search(bushId)   client → server: the player searches bush "<Landmark>/<Bush>" (prompt (E) at the bush)
--   Press()          client → server: the player presses the switch revealed in the run's bush
--   Open()           client → server: the player opens the chest
--   Run(state | nil) server → client: the player's run on every change (start, wrong count, phase); nil = no run any more
--                    state = { hunt, bush, started = workspace:GetServerTimeNow(), wrong, phase = "search" | "found" | "open" | "done" }
--   Result           server → client (key, ok, detail / reason), Remotes.Results:
--                    "search" { bush, right } | "press" nil | "open" { kind = "first" | "daily" | "none", coins, seeds? = { crop, count } };
--                    reasons: "far" (too far from the bush / switch / chest), "state" (no run, wrong phase, profile not loaded),
--                    "unknown" (not a bush of the hunt)
-- A run starts at the hub portal (HuntPortal.Portal, via StageScripts.Portal): the character lands on BushHunt.Arrival and the
-- server rolls the switch's bush (never the previous run's). It ends with a reason for telemetry (Telemetry.HuntRun):
--   "found" the chest was opened (the run stays as phase "done" while the player is on the island, so the gate stays open)
--   "exit"  the ExitPortal (behind the chest) or the LeavePortal (behind the arrival) took the player back to the hub    "home" the character is outside HuntConfig.InArea (Home button,
--   respawn, a fall) for a 1 s sample    "quit" the player left the game
-- Rewards: profile Hunts[huntId] = { Clears, LastDay (UTC day) }: the first clear pays HuntConfig firstClear (Coins + seeds), the first
-- clear of each later UTC day pays dailyCoins, any other opening pays nothing. Every request is checked on the server (phase, the
-- character's distance to the part); the client sends no position, time or reward.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local HuntConfig = require(ReplicatedStorage.HuntConfig)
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

type Run = {
	hunt: any,
	bush: string, -- the switch's bush id
	started: number, -- workspace:GetServerTimeNow() at the start (sent to the client)
	startClock: number, -- os.clock() at the start
	wrong: number, -- wrong bushes searched (each counted once)
	wrongSet: { [string]: boolean },
	phase: string, -- "search" | "found" | "open" | "done"
	hint: number?, -- hint level and guide level at the moment the right bush was searched
	guide: number?,
	endClock: number?, -- when the chest was opened
	reported: boolean, -- HuntRun was sent
	missingSince: number?,
}

local runs: { [Player]: Run } = {}
local previousBush: { [Player]: string } = {} -- the last run's bush: never rolled twice in a row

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
			bush = run.bush,
			started = run.started,
			wrong = run.wrong,
			phase = run.phase,
		})
	else
		remotes.Run:FireClient(player, nil)
	end
end

-- Logs the run's HuntRun once. The hint level / guide level are those of the moment the right bush was searched, else of now.
local function report(player: Player, run: Run, reason: string)
	if run.reported then
		return
	end
	run.reported = true
	local seconds = (run.endClock or os.clock()) - run.startClock
	local guide = run.guide or guideLevel(player)
	local hint = run.hint or HuntConfig.HintLevel(seconds, run.wrong, guide)
	Telemetry.HuntRun(player, run.hunt.id, seconds, reason, run.wrong, hint, guide)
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

local function startRun(player: Player, hunt)
	finish(player, "exit") -- a run still going on is replaced
	local ids = HuntConfig.BushIds(hunt)
	if #ids == 0 then
		warn("HuntService: no bushes in Workspace." .. hunt.folder)
		return
	end
	local choices = {}
	for _, id in ids do
		if id ~= previousBush[player] then
			table.insert(choices, id)
		end
	end
	if #choices == 0 then
		choices = ids
	end
	local bush = choices[math.random(1, #choices)]
	previousBush[player] = bush
	local run: Run = {
		hunt = hunt,
		bush = bush,
		started = workspace:GetServerTimeNow(),
		startClock = os.clock(),
		wrong = 0,
		wrongSet = {},
		phase = "search",
		reported = false,
	}
	runs[player] = run
	sendRun(player, run)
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
	local bush = HuntConfig.FindBush(run.hunt, bushId)
	if not (bush and string.match(bush.Name, "^Bush%d+$")) then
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

	local right = bushId == run.bush
	if right then
		local guide = guideLevel(player)
		run.guide = guide
		run.hint = HuntConfig.HintLevel(os.clock() - run.startClock, run.wrong, guide)
		run.phase = "found"
		sendRun(player, run)
	elseif not run.wrongSet[bushId] then
		run.wrongSet[bushId] = true
		run.wrong += 1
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
	local core = coreOf(HuntConfig.FindBush(run.hunt, run.bush))
	if not core then
		reject(player, "press", "state")
		return
	end
	if not near(player, core) then -- the switch sits in the bush
		reject(player, "press", "far")
		return
	end
	run.phase = "open"
	sendRun(player, run)
	succeed(player, "press", nil)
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

-- Once a second: a player whose character is outside the island's Area (Home button, respawn, a fall) or has been gone for a few
-- seconds has left; the run ends "home".
task.spawn(function()
	while true do
		task.wait(SAMPLE_INTERVAL)
		for player, run in runs do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local left = false
			if root and root:IsA("BasePart") then
				run.missingSince = nil
				left = not HuntConfig.InArea(run.hunt, root.Position)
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

Players.PlayerRemoving:Connect(function(player)
	quit(player)
	previousBush[player] = nil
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
		writeSign(waitPath(workspace, { hunt.folder, "Sign", "Board", "Gui" }), "hunt.name", "hunt.difficulty.easy")
	end)
	task.spawn(function()
		local start = workspace:WaitForChild("StartLocation", SCENE_WAIT)
		if not start then
			return
		end
		writeSign(waitPath(start, { hunt.hubPortal, "Portal", "Gui" }), "hunt.name", "hunt.difficulty.easy")
		writeSign(waitPath(start, { "ObbySign", "Board", "Gui" }), "hunt.obby", "hunt.difficulty.hard")
	end)
end

-- The hub portal starts the run (the character lands on Arrival); the ExitPortal ends it and returns to the hub.
local function setUpPortals(hunt)
	local start = workspace:WaitForChild("StartLocation", SCENE_WAIT)
	local hubPortal = start and waitPath(start, { hunt.hubPortal, "Portal" })
	if not (hubPortal and hubPortal:IsA("BasePart")) then
		return
	end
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
			TimerHandler.ResetTimer(player) -- a running stage timer is cancelled, like leaving a stage
			startRun(player, hunt)
			TimerHandler.UpdateScorePanel(player, PANEL_KEY)
		end,
	})

	-- ExitPortal behind the chest, LeavePortal behind the arrival (gives up a run that is still going)
	for _, name in { "ExitPortal", "LeavePortal" } do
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
