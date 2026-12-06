-- StageResults: what a finished run earns — personal best, medal, one-time Coin payouts and the daily diminishing
-- repeat reward (docs/GDD.md §4–5), plus a free egg for the first Gold (§7.2) and pet XP (§7.4). Coins are paid
-- through CoinRewards.
-- Server-only. Medals and best times are mirrored to player attributes (StageConfig.MedalAttribute / BestAttribute) for client
-- displays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local StageConfig = require(ReplicatedStorage.StageConfig)
local TimeFormat = require(ReplicatedStorage.TimeFormat)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local CoinRewards = require(ServerScriptService.CoinRewards)
local PetService = require(ServerScriptService.PetService)
local StarBoard = require(ServerScriptService.StarBoard)
local PetConfig = require(ReplicatedStorage.PetConfig)
local GardenField = require(ServerScriptService.GardenField)

local GOLD = StageConfig.MedalIndex.Gold
local GOLD_EGG = "Basic" -- free egg for the first Gold on each stage (GDD §7.2)

local StageResults = {}

local finishedAt = {} -- [player] = { [stageKey] = os.clock() of the last finish } (FinishedWithin)

-- medals and best times (the world gate stage panel reads Best_)
local function publishMedals(player: Player, profile)
	for _, stage in StageConfig.Stages do
		player:SetAttribute(StageConfig.MedalAttribute(stage), profile.Medals[stage.key] or 0)
		player:SetAttribute(StageConfig.BestAttribute(stage), profile.BestTimes[stage.key])
	end
end

-- The profile's finish counts for the current UTC day, started afresh when the day changed.
local function runsToday(profile)
	local today = TimeFormat.UtcDay(os.time())
	if profile.RunsToday.Day ~= today then
		profile.RunsToday = { Day = today }
	end
	return profile.RunsToday
end

-- Records a finished run that covered `studs` horizontal studs (RunDistance) and returns the result for the results
-- popup, or nil if the profile is not loaded:
-- { stageKey, displayName, time, best, newBest, medal (this run), newMedal (beat the stored tier), bestMedal, coins (medal payout), finishCoins
--   (first-finish payout), runCoins (repeat reward), runsToday (medal finishes of this stage today, this one included),
--   freeEgg? (egg id granted for the first Gold), petXp (the run's pet XP before the pets' rules: medal or finish + movement),
--   moveXp, petsLeveled (pets that gained care XP; 0 = none equipped or all maxed), petGains ({ { uid, xp } } in equip order: the
--   XP each pet really took, care XP after ObbyAboveLimit plus Scouting's medal-finish XP, one decimal; pets that took none are left
--   out), nextMedal?, nextThreshold?, obbySeeds? (E2a: GardenField.ObbyFinish, the rare seeds
--   and the stage's meter; only with the field), firstSeeds? (EV3b: { crop, count } of the first clear's seed pack) }
function StageResults.RecordFinish(player: Player, stageKey: string, elapsed: number, studs: number?)
	local profile = PlayerProfile.Get(player)
	local stage = StageConfig.ByKey[stageKey]
	if not (profile and stage) then
		return nil
	end

	finishedAt[player] = finishedAt[player] or {}
	finishedAt[player][stageKey] = os.clock()

	local previousBest = profile.BestTimes[stageKey]
	local firstFinish = previousBest == nil
	local newBest = firstFinish or elapsed < previousBest
	if newBest then
		profile.BestTimes[stageKey] = elapsed
		player:SetAttribute(StageConfig.BestAttribute(stage), elapsed)
	end

	-- the first finish pays once, medal or not (a stored best time = finished before)
	local finishCoins = 0
	local firstSeeds = nil
	if firstFinish then
		finishCoins = CoinRewards.Grant(player, StageConfig.FinishPayout(stage), "finish") or 0
		firstSeeds = GardenField.FirstClearSeeds(player, stage) -- EV3b: a seed pack for the Tutorial's and World 1's first clears
	end

	-- each tier pays once: only tiers above the best medal so far are paid
	local medal = StageConfig.EvaluateMedal(stage, elapsed)
	local previousMedal = profile.Medals[stageKey] or 0
	local newMedal = medal > previousMedal
	local coins = 0
	if newMedal then
		profile.Medals[stageKey] = medal
		player:SetAttribute(StageConfig.MedalAttribute(stage), medal)
		coins = CoinRewards.Grant(player, StageConfig.Payout(stage, previousMedal, medal), "medal") or 0
	end
	-- medals are never revoked (except by the admin reset), so the first Gold happens once per stage
	local freeEgg = nil
	if newMedal and medal == GOLD and PetService.GrantFreeEgg(player, GOLD_EGG) then
		freeEgg = GOLD_EGG
	end

	-- only finishes with a medal pay the repeat reward and count towards its daily decay
	local runs = runsToday(profile)
	local earlierFinishes = runs[stageKey] or 0
	if medal > 0 then
		runs[stageKey] = earlierFinishes + 1
	end
	local runCoins = CoinRewards.Grant(player, StageConfig.RunReward(stage, medal, earlierFinishes), "run") or 0
	local obbySeeds = GardenField.ObbyFinish(player, stage, medal, previousMedal, earlierFinishes == 0)
	-- pet XP: the run's medal (not only a new one; FinishXp without one) plus movement during the run
	local moveXp = PetConfig.MoveXp(studs or 0)
	local petXp = (PetConfig.MedalXp[medal] or PetConfig.FinishXp) + moveXp
	local petsLeveled, careGains = PetService.AddXP(player, petXp, "obby")
	-- what each equipped pet really took from this run, per trait (care XP after ObbyAboveLimit, plus Scouting's medal-finish XP), in
	-- the pet page's units: the results popup shows one line per pet, its traits in PetConfig.Aptitudes order
	local scoutXp = if obbySeeds then obbySeeds.scoutXp else nil
	if obbySeeds then
		obbySeeds.scoutXp = nil
	end
	local petGains = {}
	for _, uid in profile.EquippedPets do
		local took = table.clone(careGains[uid] or {})
		if scoutXp and scoutXp[uid] then
			took.Scouting = (took.Scouting or 0) + scoutXp[uid]
		end
		local traits = {}
		for _, id in PetConfig.Aptitudes do
			local xp = math.round((took[id] or 0) * 10) / 10
			if xp > 0 then
				table.insert(traits, { id = id, xp = xp })
			end
		end
		if #traits > 0 then
			table.insert(petGains, { uid = uid, traits = traits })
		end
	end

	if newMedal or firstFinish then
		-- a new medal (and its free egg) or the first-finish payout is saved at once; run counts follow later
		task.spawn(PlayerProfile.Save, player)
	end
	if newMedal then
		task.spawn(StarBoard.Sync, player) -- the hub "most stars" ranking follows the medals
	end

	local bestMedal = math.max(previousMedal, medal)
	local nextMedal = if StageConfig.Medals[bestMedal + 1] then bestMedal + 1 else nil
	return {
		stageKey = stageKey,
		displayName = stage.displayName,
		time = elapsed,
		best = profile.BestTimes[stageKey],
		newBest = newBest,
		medal = medal,
		newMedal = newMedal,
		bestMedal = bestMedal,
		coins = coins,
		finishCoins = finishCoins,
		firstSeeds = firstSeeds,
		runCoins = runCoins,
		runsToday = runs[stageKey] or 0,
		freeEgg = freeEgg,
		petXp = petXp,
		moveXp = moveXp,
		petsLeveled = petsLeveled,
		petGains = petGains,
		nextMedal = nextMedal,
		nextThreshold = nextMedal and StageConfig.Threshold(stage, nextMedal),
		obbySeeds = obbySeeds,
	}
end

-- Whether `player` finished `stageKey` within the last `seconds` (FeedbackService: the results popup's rating, FB2).
function StageResults.FinishedWithin(player: Player, stageKey: string, seconds: number): boolean
	local at = finishedAt[player] and finishedAt[player][stageKey]
	return at ~= nil and os.clock() - at <= seconds
end

Players.PlayerRemoving:Connect(function(player)
	finishedAt[player] = nil
end)

-- the medal attributes on join and after an admin reset
PlayerProfile.OnReady(publishMedals)

return StageResults
