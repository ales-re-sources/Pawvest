-- Telemetry (T1a / T1b, docs/TELEMETRY.md): the only caller of AnalyticsService. Server-only.
--   * run funnel "StageRun" (one funnel for every stage, CF01 = stage): step 1 start, k + 1 = cp<k>, FINISH_STEP = finish;
--   * stage progression start / complete / fail (path = world name or "Hub", level = position in the world);
--   * custom events Fail (aggregated per player and (stage, segment, cause), flushed every minute and on leave), RunEnd,
--     Quit, Return and Session, HuntRun (the Bush Hunt, HuntService; area "hunt" for an idle quit);
--   * skills (T1b): the loadout (talent levels at the run's start, "RS3 DJ1 JH3 QR2") on the progression events, an economy
--     event + TalentBought per talent purchase (TalentService), TalentGranted per world reward (TalentService, K1),
--     ArrivalWithoutTalent (PlayerTimerHandler's arrival check);
--   * SessionTime: minutes per area (garden / stage / tutorial / hunt / hub), sampled every AREA_INTERVAL, sent on leave;
--     ArrowSplit: the session's minutes per FM3 arrow split group (HuntConfig.ArrowGroup), also on the GardenStart funnel steps;
--   * Coin economy events per item (CoinFlow: CoinRewards.Grant's source, PlayerProfile.TrySpend's item, pet sales), summed
--     per player and item and flushed with the fails (talent purchases keep their own unsummed event).
-- Hooks: PlayerTimerHandler calls RunStarted / RunEnded, CheckpointTouchHandler calls Checkpoint, the kill scripts call
-- MarkKill; deaths (Humanoid.Died), joins, leaves (PlayerProfile.OnLeaving) and the client reports are watched here.
-- Debug: with the ServerScriptService attribute TelemetryDebug = true every event is printed as "[Telemetry] …".

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local HuntConfig = require(ReplicatedStorage.HuntConfig)
local Locale = require(ReplicatedStorage.Locale)
local StageConfig = require(ReplicatedStorage.StageConfig)
local TalentConfig = require(ReplicatedStorage.TalentConfig)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local Remotes = require(ServerScriptService.Remotes)

local FUNNEL = "StageRun"
local MAX_CP = 20 -- funnel steps cp1..cp20 (step k + 1); a later checkpoint counts as cp20
local FINISH_STEP = MAX_CP + 2
local FLUSH_INTERVAL = 60 -- seconds between Fail / economy flushes
local CLASSIFY_DELAY = 1 -- seconds after a death before its cause is decided, so a client report can still arrive
local CLIENT_KILL_WINDOW = 3 -- seconds between a client kill report and the death it explains
local REPORT_COOLDOWN = 1 -- seconds; a second kill / fall report within it is dropped
-- seconds a run's first events are held back: walking out through a gate touches TimerStart again just after GateExit
-- cancelled the run, which starts a ghost run that GateExit ends a moment later; such a run ending by "exit" sends nothing
local GHOST_TIME = 2
local SESSION_WAIT = 15 -- seconds to wait for the client's platform before Session logs "unknown"
local AREA_INTERVAL = 1 -- seconds between samples of who stands on the garden island (idleArea) and of SessionTime
local RATE_BASE, RATE_PER_PLAYER = 100, 15 -- events per minute and server (the API allows 120 + 20 × CCU per experience)
local PLATFORMS = { touch = true, gamepad = true, keyboard = true }
-- accounts whose events never reach AnalyticsService (the developer's own play would skew every dashboard); the debug print stays
local EXCLUDED_USERS = { [9892673032] = true } -- Lekzdrh
local DEATH_BUCKETS = { { 0, "0" }, { 2, "1-2" }, { 5, "3-5" }, { 10, "6-10" } } -- above the last: "11+"
local STAR_BUCKETS = { { 0, "0" }, { 5, "1-5" }, { 15, "6-15" }, { 30, "16-30" } } -- above the last: "31+"
local TIME_AREAS = { "garden", "stage", "tutorial", "hunt", "hub" } -- SessionTime's CF01, in send order
local SHOP_SOURCES = { crop = true, petSale = true } -- Coin sources that are sales (transaction type Shop, not Gameplay)

local CF = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

local Telemetry = {}

-- [Player] = {
--   run = { id, stage, startClock, cp (position of the current checkpoint, 0 before the first), maxStep, deaths, loadout,
--     queue (events held back while the run is younger than GHOST_TIME) } or nil, lastStage (key of the last run's stage),
--   lastActivity (os.clock of the last checkpoint / run start / run end / join), lastReport, clientKill = { part, at },
--   platform, area (score panel key, SetArea), onGarden (last sample), fails = { [key] = { stage, segment, cause, count } },
--   reached = { [stage key] = furthest checkpoint position this session (0 = a run started, none reached) } (FB2 progress),
--   time = { [TIME_AREAS entry] = seconds this session }, coins = { [flow .. ":" .. item] = { source, item, amount } },
--   isNew (Session's new / returning, set once the profile loaded)
-- }
local states = {}
local marks = {} -- [character] = { part = the server kill part that killed it (first mark wins), at = os.clock() }
local positions = {} -- [stage key] = { [checkpoint C part] = position in course order }

local function debugOn(): boolean
	return ServerScriptService:GetAttribute("TelemetryDebug") == true
end

local function debugPrint(...)
	if debugOn() then
		print("[Telemetry]", ...)
	end
end

local function fields(...)
	local list = {}
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if value ~= nil then
			list[CF[i]] = tostring(value)
		end
	end
	return list
end

local function describe(value): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for key, item in value do
		table.insert(parts, (string.gsub(tostring(key), "CustomField", "CF")) .. "=" .. tostring(item))
	end
	table.sort(parts)
	return "{" .. table.concat(parts, " ") .. "}"
end

-- per-server rate guard over a one-minute window
local windowStart, windowCount, windowWarned = os.clock(), 0, false

local function allow(): boolean
	local now = os.clock()
	if now - windowStart >= 60 then
		windowStart, windowCount, windowWarned = now, 0, false
	end
	if windowCount >= RATE_BASE + RATE_PER_PLAYER * #Players:GetPlayers() then
		if not windowWarned then
			windowWarned = true
			warn("Telemetry: rate guard dropped events this minute")
		end
		return false
	end
	windowCount += 1
	return true
end

local function send(method: string, player: Player, ...)
	if not allow() then
		return
	end
	local args = table.pack(...)
	if debugOn() then
		local shown = {}
		for i = 1, args.n do
			shown[i] = describe(args[i])
		end
		print("[Telemetry]", method, player.Name, table.concat(shown, " "))
	end
	if EXCLUDED_USERS[player.UserId] then
		return
	end
	local ok, err = pcall(function()
		(AnalyticsService :: any)[method](AnalyticsService, player, table.unpack(args, 1, args.n))
	end)
	if not ok and debugOn() then
		warn("[Telemetry] " .. method .. " failed: " .. tostring(err))
	end
end

local function state(player: Player)
	local s = states[player]
	if not s then
		s = { lastActivity = os.clock(), lastReport = 0, fails = {}, reached = {}, time = {}, coins = {} }
		states[player] = s
	end
	return s
end

local function round(value: number, step: number): number
	return math.floor(value / step + 0.5) * step
end

local function bucketOf(buckets, value: number, above: string): string
	for _, bucket in buckets do
		if value <= bucket[1] then
			return bucket[2]
		end
	end
	return above
end

local function deathsBucket(deaths: number): string
	return bucketOf(DEATH_BUCKETS, deaths, "11+")
end

-- Talent level -> the level that stands for its bucket, so the loadouts stay within the custom-field combinations
-- (docs/TELEMETRY.md, T1b bound): Run Speed 0 / 1-3 / 4-5 (S7), Jump Height 0 / 1-2 / 3 (S8.2, Long Dash made Dash 0-2)
local BUCKETS = {
	RunSpeed = { [0] = 0, 2, 2, 2, 5, 5 },
	JumpHeight = { [0] = 0, 2, 2, 3 },
}

-- Talent levels from the Talent_<id> attributes, e.g. "RS2 DJ1 JH3 QR2 D0" (code = the capitals of the talent id; Run Speed
-- and Jump Height bucketed)
local function loadout(player: Player): string
	local parts = {}
	for _, talent in TalentConfig.List do
		local level = TalentConfig.ClampLevel(talent.id, player:GetAttribute(TalentConfig.AttributeName(talent.id)))
		local bucket = BUCKETS[talent.id]
		if bucket then
			level = bucket[level] or level
		end
		table.insert(parts, (string.gsub(talent.id, "%l", "")) .. level)
	end
	return table.concat(parts, " ")
end

local function segment(run): string
	return run.stage.key .. "#" .. run.cp
end

-- progression path (world name, "Hub" for the Tutorial) and level (1-based position in the world)
local function progression(stage)
	local world = StageConfig.Worlds[stage.world]
	local level = table.find(StageConfig.StagesOfWorld(stage.world), stage) or 1
	return if world then world.name else "Hub", level
end

-- Position of checkpoint part `part` in the course order of `stage` (folder `folder`): the checkpoint folders sorted by
-- `stage.checkpointOrder`, else numerically. Rebuilt when an unknown part shows up (parts added later in Studio).
local function positionOf(stage, folder: Instance, part: BasePart): number?
	local map = positions[stage.key]
	if map and map[part] then
		return map[part]
	end
	local list = {}
	for _, d in folder:GetDescendants() do
		if d.Name == "C" and d:IsA("BasePart") and d.Parent and tonumber(d.Parent.Name) then
			table.insert(list, d)
		end
	end
	local rank = {}
	for i, name in stage.checkpointOrder or {} do
		rank[name] = i
	end
	local function key(p)
		return rank[p.Parent.Name] or 1e6 + tonumber(p.Parent.Name)
	end
	table.sort(list, function(a, b)
		return key(a) < key(b)
	end)
	map = {}
	for i, p in list do
		map[p] = i
	end
	positions[stage.key] = map
	return map[part]
end

-- The cause of a death by `part` and the stage it lies in: "fall" for the sea, else "kill:<path>" with the path below the
-- stage folder (or below the top-level Workspace folder, whose name is then the stage) cut to two levels.
local function causeOf(part: Instance): (string?, string)
	if part == workspace:FindFirstChild("DebugBaseplate") then
		return nil, "fall"
	end
	local root, stage = StageConfig.AreaOf(part)
	if not stage and root.Parent ~= workspace then
		return nil, "other"
	end
	local names = {}
	local node = part
	while node and node ~= root do
		table.insert(names, 1, node.Name)
		node = node.Parent
	end
	if #names == 0 then
		names = { root.Name }
	end
	return if stage then stage.key else root.Name, "kill:" .. table.concat(names, "/", 1, math.min(2, #names))
end

local function countFail(player: Player, stageName: string, seg: string, cause: string)
	local s = state(player)
	local key = stageName .. "|" .. seg .. "|" .. cause
	local entry = s.fails[key]
	if entry then
		entry.count += 1
	else
		s.fails[key] = { stage = stageName, segment = seg, cause = cause, count = 1 }
	end
	debugPrint("fail counted", player.Name, stageName, seg, cause)
end

local function flush(player: Player)
	local s = states[player]
	if not s then
		return
	end
	if next(s.coins) ~= nil then
		local profile = PlayerProfile.Get(player)
		local coins = s.coins
		s.coins = {}
		for _, entry in coins do
			send(
				"LogEconomyEvent",
				player,
				if entry.source then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
				"Coins",
				entry.amount,
				if profile then profile.Coins else 0,
				if not entry.source or SHOP_SOURCES[entry.item]
					then Enum.AnalyticsEconomyTransactionType.Shop.Name
					else Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
				entry.item
			)
		end
	end
	if next(s.fails) ~= nil then
		local fails = s.fails
		s.fails = {}
		for _, entry in fails do
			send("LogCustomEvent", player, "Fail", entry.count, fields(entry.stage, entry.segment, entry.cause))
		end
	end
end

-- Coins moved for `item`: source = true for Coins paid to the player (CoinRewards.Grant's source, "petSale"), false for a
-- purchase (PlayerProfile.TrySpend's item). Summed per player and item until the next flush (one event per item a minute).
function Telemetry.CoinFlow(player: Player, source: boolean, item: string, amount: number)
	if amount <= 0 or not player.Parent then
		return
	end
	local s = state(player)
	local key = (if source then "+" else "-") .. item
	local entry = s.coins[key]
	if entry then
		entry.amount += amount
	else
		s.coins[key] = { source = source, item = item, amount = amount }
	end
end

PlayerProfile.OnSpend(function(player: Player, price: number, item: string)
	Telemetry.CoinFlow(player, false, item, price)
end)

-- PlayerTimerHandler: the score panel now shows `key` (a stage key, a world name or StageConfig.HubName); kept here because
-- the handler forgets it in its own PlayerRemoving, possibly before the leave callback below runs
function Telemetry.SetArea(player: Player, key: string)
	state(player).area = key
end

-- Sends a run event, or queues it while the run is younger than GHOST_TIME
local function runSend(player: Player, run, method: string, ...)
	if run.queue then
		table.insert(run.queue, table.pack(method, ...))
	else
		send(method, player, ...)
	end
end

local function releaseQueue(player: Player, run)
	local queue = run.queue
	run.queue = nil
	for _, item in queue or {} do
		send(item[1], player, table.unpack(item, 2, item.n))
	end
end

-- A run of `stageKey` started (PlayerTimerHandler.StartTimer); a run still going on another stage ends with "switch"
function Telemetry.RunStarted(player: Player, stageKey: string)
	local stage = StageConfig.ByKey[stageKey]
	if not stage then
		return
	end
	local s = state(player)
	if s.run then
		Telemetry.RunEnded(player, "switch")
	end
	local run = {
		id = HttpService:GenerateGUID(false),
		stage = stage,
		startClock = os.clock(),
		cp = 0,
		maxStep = 1,
		deaths = 0,
		loadout = loadout(player),
		queue = {},
	}
	s.run = run
	s.lastStage = stage.key
	s.reached[stage.key] = s.reached[stage.key] or 0
	s.lastActivity = os.clock()
	runSend(player, run, "LogFunnelStepEvent", FUNNEL, run.id, 1, "start", fields(stage.key))
	local path, level = progression(stage)
	runSend(player, run, "LogProgressionStartEvent", path, level, stage.key, fields(nil, nil, run.loadout))
	task.delay(GHOST_TIME, function()
		if s.run == run then
			releaseQueue(player, run)
		end
	end)
end

-- The run ended: reason "finish" (with StageResults' `result`), "exit", "home", "reset", "quit" or "switch"
function Telemetry.RunEnded(player: Player, reason: string, result: { medal: number }?)
	local s = states[player]
	local run = s and s.run
	if not run then
		return
	end
	s.run = nil
	s.lastActivity = os.clock()
	if run.queue and reason == "exit" then
		debugPrint("ghost run dropped", player.Name, run.stage.key)
		return
	end
	releaseQueue(player, run)
	local stage = run.stage
	local seg = segment(run)
	local bucket = deathsBucket(run.deaths)
	local path, level = progression(stage)
	if reason == "finish" then
		send("LogFunnelStepEvent", player, FUNNEL, run.id, FINISH_STEP, "finish", fields(stage.key))
		local medal = result and StageConfig.Medals[result.medal]
		send("LogProgressionCompleteEvent", player, path, level, stage.key, fields(if medal then medal.name else "none", bucket, run.loadout))
	else
		-- the segment stays in RunEnd: with the loadout it would exceed the custom fields' combination limit
		send("LogProgressionFailEvent", player, path, level, stage.key, fields(reason, bucket, run.loadout))
	end
	send("LogCustomEvent", player, "RunEnd", round(os.clock() - run.startClock, 0.1), fields(stage.key, seg, reason))
end

-- HuntService (FM4): a Bush Hunt run ended after `seconds` with `endReason` ("found" / "exit" / "home" / "quit"); `wrong` wrong
-- searches (capped at 5 in the field), the hint level 1-3 reached and the guide pet's level (0 = no pet). CF01 is
-- "<huntId>/new" or "<huntId>/returning" (BUSH_HUNT §8 reads the hunt for new players).
function Telemetry.HuntRun(
	player: Player,
	huntId: string,
	seconds: number,
	endReason: string,
	wrong: number,
	hintLevel: number,
	petLevel: number,
	later: string? -- the later steps' "/w<wrong>h<hint>x<crossed>" (Hunt2), "" or nil for one step
)
	local how = string.format("w%dh%dp%d", math.min(wrong, 5), hintLevel, petLevel) .. (later or "")
	local who = if PlayerProfile.IsNew(player) then "new" else "returning"
	send("LogCustomEvent", player, "HuntRun", round(seconds, 0.1), fields(huntId .. "/" .. who, endReason, how))
end

-- TalentService bought level `level` of talent `talentId` for `cost` Coins, leaving `balance`
function Telemetry.TalentBought(player: Player, talentId: string, level: number, cost: number, balance: number)
	send(
		"LogEconomyEvent",
		player,
		Enum.AnalyticsEconomyFlowType.Sink,
		"Coins",
		cost,
		balance,
		Enum.AnalyticsEconomyTransactionType.Shop.Name,
		talentId .. "_" .. level
	)
	local profile = PlayerProfile.Get(player)
	local stars = if profile then StageConfig.TotalStars(profile.Medals) else 0
	local s = state(player)
	send("LogCustomEvent", player, "TalentBought", level, fields(talentId, bucketOf(STAR_BUCKETS, stars, "31+"), s.lastStage or "none"))
end

-- TalentService: a world reward was granted (K1; no Coins move, so no economy event)
function Telemetry.TalentGranted(player: Player, talentId: string, level: number)
	local profile = PlayerProfile.Get(player)
	local stars = if profile then StageConfig.TotalStars(profile.Medals) else 0
	local s = state(player)
	send("LogCustomEvent", player, "TalentGranted", level, fields(talentId, bucketOf(STAR_BUCKETS, stars, "31+"), s.lastStage or "none"))
end

-- GardenField (EV3b crop mastery): crop `cropId` opened (`how` = "count" | "quest"); the value is the crop's place in the unlock order
function Telemetry.CropUnlocked(player: Player, cropId: string, order: number, how: string)
	send("LogCustomEvent", player, "CropUnlock", order, fields(cropId, how))
end

-- GardenField (EV3b): crop `cropId` reached mastery level `level` (1-3)
function Telemetry.CropLevel(player: Player, cropId: string, level: number)
	send("LogCustomEvent", player, "CropLevel", level, fields(cropId))
end

-- GardenRequests (E5a): request slot `slot` (1-3) for crop `cropId` finished `minutes` after it was filled (capped at a day); it paid
-- `coins`, leaving `balance` (an economy source event, transaction type Gameplay, SKU "request")
-- E5c: step `step` of the GardenStart funnel (OnboardConfig.Funnel; OnboardService logs them in order, once each). One funnel
-- session per player ("u" .. UserId): the funnel spans sessions.
-- CF01 = the FM3 arrow split group (HuntConfig.ArrowGroup; none while the Bush Hunt is not released).
function Telemetry.GardenStep(player: Player, step: number, name: string)
	send("LogFunnelStepEvent", player, "GardenStart", "u" .. player.UserId, step, name, fields(HuntConfig.ArrowGroup(player)))
end

-- (its Coins are an economy event through CoinRewards.Grant → CoinFlow, item "request")
function Telemetry.RequestDone(player: Player, cropId: string, slot: number, minutes: number)
	send("LogCustomEvent", player, "RequestDone", math.clamp(math.floor(minutes), 0, 1440), fields(cropId, tostring(slot)))
end

-- GardenField (EV3c): a point of crop `cropId` spent on `line` (Value, Size, Speed), which now has `points` (1-3)
function Telemetry.CropPoint(player: Player, cropId: string, line: string, points: number)
	send("LogCustomEvent", player, "CropPoint", points, fields(cropId, line))
end

-- HarvestHall (SH): a harvest of `cropId` got onto the week's board at place `rank` (1-3)
function Telemetry.HallEntry(player: Player, cropId: string, rank: number)
	send("LogCustomEvent", player, "HallEntry", rank, fields(cropId))
end

-- GardenLikes (SH): the player liked another player's plot; `total` = the owner's likes after it
function Telemetry.PlotLike(player: Player, total: number)
	send("LogCustomEvent", player, "PlotLike", total)
end

-- FB2: how far the player got on `stageKey`: the best medal ("gold" / "silver" / "bronze"), "finished" (a best time without one),
-- "cp<k>" (the furthest checkpoint this session; "cp0" = a run started, none reached) or "none"
function Telemetry.StageProgress(player: Player, stageKey: string): string
	local profile = PlayerProfile.Get(player)
	local medal = profile and type(profile.Medals) == "table" and profile.Medals[stageKey] or 0
	if StageConfig.Medals[medal] then
		return string.lower(StageConfig.Medals[medal].name)
	end
	if profile and type(profile.BestTimes) == "table" and profile.BestTimes[stageKey] ~= nil then
		return "finished"
	end
	local reached = states[player] and states[player].reached[stageKey]
	return if reached then "cp" .. reached else "none"
end

-- FB2: a stage rating (value 1 = 👍, -1 = 👎); `progress` = StageProgress, `change` = "new" or "change"
function Telemetry.StageRating(player: Player, stageKey: string, rating: number, progress: string, change: string)
	send("LogCustomEvent", player, "StageRating", rating, fields(stageKey, progress, change))
end

-- FB: a feedback message was stored (the text itself goes only to the PlayerFeedback DataStore)
function Telemetry.Feedback(player: Player, category: string, area: string)
	send("LogCustomEvent", player, "Feedback", 1, fields(category, area))
end

-- PlayerTimerHandler: the player arrived on stage `stageKey` without the talents in `missing` ({ { id, level }, … })
function Telemetry.ArrivalWithoutTalent(player: Player, stageKey: string, missing)
	local names = {}
	for _, need in missing do
		table.insert(names, need.id .. need.level)
	end
	local args = fields(stageKey, table.concat(names, "+"))
	local run = states[player] and states[player].run
	if run and run.stage.key == stageKey then
		runSend(player, run, "LogCustomEvent", "ArrivalWithoutTalent", 1, args) -- the gate entry of this run: dropped with a ghost run
	else
		send("LogCustomEvent", player, "ArrivalWithoutTalent", 1, args)
	end
end

-- The player's respawn point moved to checkpoint part `part` (CheckpointTouchHandler); a checkpoint of the running stage
-- further on than any before in this run logs its funnel step
function Telemetry.Checkpoint(player: Player, part: BasePart)
	local s = state(player)
	s.lastActivity = os.clock()
	local run = s.run
	if not run then
		return
	end
	local stage, folder = StageConfig.TryForInstance(part)
	if not stage or stage ~= run.stage then
		return
	end
	local k = positionOf(stage, folder, part)
	if not k then
		return
	end
	run.cp = k
	s.reached[stage.key] = math.max(s.reached[stage.key] or 0, k)
	local step = math.min(k, MAX_CP) + 1
	if step > run.maxStep then
		run.maxStep = step
		runSend(player, run, "LogFunnelStepEvent", FUNNEL, run.id, step, "cp" .. (step - 1), fields(stage.key))
	end
end

-- A server kill part killed `character` (the kill-script copies, the sea, the arena spikes); the first mark counts
function Telemetry.MarkKill(character: Instance?, part: Instance)
	if character and marks[character] == nil then
		marks[character] = { part = part, at = os.clock() }
	end
end

local function onDied(player: Player, character: Model)
	local s = state(player)
	local run = s.run
	local runStage = run and run.stage.key
	local seg = if run then segment(run) else "#-"
	if run then
		run.deaths += 1
	end
	local diedAt = os.clock()
	task.delay(CLASSIFY_DELAY, function()
		local partStage, cause = nil, "other"
		local mark = marks[character]
		local clientKill = s.clientKill
		if mark then
			partStage, cause = causeOf(mark.part)
		elseif clientKill and math.abs(clientKill.at - diedAt) <= CLIENT_KILL_WINDOW and clientKill.part.Parent then
			partStage, cause = causeOf(clientKill.part)
		end
		s.clientKill = nil
		countFail(player, runStage or partStage or "none", seg, cause)
	end)
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Once(function()
			onDied(player, character)
		end)
	end
end

-- client -> server reports (telemetry only, never trusted for gameplay):
--   ("platform", "touch" | "gamepad" | "keyboard") once on join (TelemetryClient)
--   ("kill", part) the kit killed the character on the client (ObstacleKit); part must lie in a stage folder
--   ("fall") a Quick Respawn fall reset put the character back on its plate without a death (QuickRespawnClient)
local _, remotes = Remotes.Folder("TelemetryRemotes", { "Report" })
local report = remotes.Report

report.OnServerEvent:Connect(function(player, kind, arg)
	local s = state(player)
	if kind == "platform" then
		if s.platform == nil and type(arg) == "string" and PLATFORMS[arg] then
			s.platform = arg
		end
		return
	end
	if kind ~= "kill" and kind ~= "fall" then
		return
	end
	local now = os.clock()
	if now - s.lastReport < REPORT_COOLDOWN then
		debugPrint("report dropped (cooldown)", player.Name, kind)
		return
	end
	s.lastReport = now
	if kind == "kill" then
		if typeof(arg) ~= "Instance" or not arg:IsA("BasePart") or not StageConfig.TryForInstance(arg) then
			debugPrint("report dropped (not a stage part)", player.Name, describe(arg))
			return
		end
		s.clientKill = { part = arg, at = now }
		return
	end
	local run = s.run
	if run then
		run.deaths += 1
	end
	countFail(player, if run then run.stage.key else "none", if run then segment(run) else "#-", "fall")
end)

-- Whether the character stands on the garden island; nil without a character
local function onIsland(player: Player): boolean?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local garden = workspace:FindFirstChild("Garden")
	local island = garden and garden:FindFirstChild("Island")
	if not (root and island and island:IsA("BasePart")) then
		return nil
	end
	local offset = root.Position - island.Position
	-- inside the island's disc (a cylinder along X: its diameter is Size.Y)
	return Vector3.new(offset.X, 0, offset.Z).Magnitude < island.Size.Y / 2
end

-- Where an idle player is: the garden island, else the score panel's place ("hub" or a world name / stage key).
-- A leaving player's character is gone before the leave callbacks run: the last sample (onGarden) answers then.
local function idleArea(player: Player): string
	local s = states[player]
	local garden = onIsland(player)
	if garden == nil then
		garden = s and s.onGarden
	end
	if garden then
		return "garden"
	end
	local key = s and s.area
	return if key == nil or key == StageConfig.HubName then "hub" else key
end

-- Where the player is now (FB feedback): the stage key of a run going on, else idleArea's answer
function Telemetry.AreaOf(player: Player): string
	local run = states[player] and states[player].run
	return if run then run.stage.key else idleArea(player)
end

-- SessionTime's area (a TIME_AREAS entry) of the player now: a stage key or world name counts as "stage", with or without a run
local function timeArea(player: Player): string
	local area = Telemetry.AreaOf(player)
	if area == "garden" or area == "hunt" or area == "hub" then
		return area
	end
	return if area == "Tutorial" then "tutorial" else "stage"
end

local function onJoin(player: Player)
	local s = state(player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end

	local profile = PlayerProfile.WaitFor(player)
	if not profile then
		return
	end
	local lastQuit = profile.LastQuit
	if type(lastQuit) == "table" and lastQuit.Stage then
		local days = math.max(0, os.time() - (tonumber(lastQuit.At) or os.time())) / 86400
		send("LogCustomEvent", player, "Return", round(days, 0.01), fields(lastQuit.Stage, lastQuit.Segment))
		profile.LastQuit = {}
	end
	local isNew = PlayerProfile.IsNew(player)
	s.isNew = isNew
	local deadline = os.clock() + SESSION_WAIT
	while s.platform == nil and player.Parent and os.clock() < deadline do
		task.wait(0.5)
	end
	if player.Parent then
		send("LogCustomEvent", player, "Session", 1, fields(player.LocaleId .. "/" .. tostring(player:GetAttribute(Locale.SystemAttribute) or "?"), s.platform or "unknown", if isNew then "new" else "returning"))
	end
end

-- Leaving (also a server shutdown): a running run ends with "quit", Quit is logged, fails are flushed and LastQuit is
-- written into the profile before PlayerProfile saves it
PlayerProfile.OnLeaving(function(player: Player, profile)
	local s = states[player]
	if not s then
		return
	end
	local idle = round(os.clock() - s.lastActivity, 0.1)
	local area, seg, kind
	if s.run then
		area, seg, kind = s.run.stage.key, segment(s.run), "run"
		Telemetry.RunEnded(player, "quit")
	else
		area, seg, kind = idleArea(player), "#-", "idle"
	end
	send("LogCustomEvent", player, "Quit", idle, fields(area, seg, kind))
	local isNew = s.isNew
	if isNew == nil then
		isNew = PlayerProfile.IsNew(player)
	end
	for _, name in TIME_AREAS do
		local seconds = s.time[name]
		if seconds and seconds > 0 then
			local platform = s.platform or "unknown"
			send("LogCustomEvent", player, "SessionTime", round(seconds / 60, 0.1), fields(name, if isNew then "new" else "returning", platform))
		end
	end
	-- FM3 arrow split: the session's minutes (all areas) per group, new / returning, whether a hunt run was ever started
	local group = HuntConfig.ArrowGroup(player)
	if group then
		local total = 0
		for _, seconds in s.time do
			total += seconds
		end
		local tried = if player:GetAttribute(HuntConfig.TriedAttribute) == true then "tried" else "untried"
		send("LogCustomEvent", player, "ArrowSplit", round(total / 60, 0.1), fields(group, if isNew then "new" else "returning", tried))
	end
	flush(player)
	if profile then
		profile.LastQuit = { Stage = area, Segment = seg, At = os.time() }
	end
	states[player] = nil
end)

Players.PlayerAdded:Connect(onJoin)
for _, player in Players:GetPlayers() do
	task.spawn(onJoin, player)
end
Players.PlayerRemoving:Connect(function(player)
	task.delay(CLASSIFY_DELAY + 1, function() -- after a death classified during the leave
		states[player] = nil
	end)
end)

task.spawn(function()
	while true do
		task.wait(AREA_INTERVAL)
		for player, s in states do
			local garden = onIsland(player)
			if garden ~= nil then
				s.onGarden = garden
			end
			if player.Parent then
				local area = timeArea(player)
				s.time[area] = (s.time[area] or 0) + AREA_INTERVAL
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(FLUSH_INTERVAL)
		for player in states do
			flush(player)
		end
		local now = os.clock()
		for character, mark in marks do -- marks are read 1 s after a death; later touches of a dead body only leave stale ones
			if now - mark.at > FLUSH_INTERVAL then
				marks[character] = nil
			end
		end
	end
end)

return Telemetry
