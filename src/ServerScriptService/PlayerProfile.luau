-- PlayerProfile: one DataStore record per player holding all persistent progress. Server-only.
-- Loaded on join, saved on leave, every AUTOSAVE_INTERVAL seconds and on shutdown, and after purchases / rewards.
-- Roblox allows one write per key every 6 s and queues (and warns about) closer ones, so Save only marks the profile
-- dirty and one loop writes dirty profiles at most every MIN_WRITE_GAP seconds; leaving / shutdown write once directly.
-- A missing record is built from the legacy PlayerCoins / PlayerScoresStore data (left untouched).
-- If loading fails the player plays on a default profile that is never saved, so stored data is never overwritten.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local DataStoreUtil = require(script.Parent:WaitForChild("DataStoreUtil"))
local PetConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("PetConfig"))
local CropConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("CropConfig"))

local PROFILE_VERSION = 7 -- 2: pets (P1a); 3: Coin scale ×10 (R2); 4: pet traits, Cuteness for every older pet (P4);
-- 5: Renown points onto the EV2a curve, every player keeps the level; 6: trait levels 1..10 → 1..20, same XP (2026-11-12);
-- 7: crop mastery replaces Renown (EV3b): Garden.Unlocked from the old Renown gates and the crops held or grown
local COIN_SCALE = 10 -- R2: Coins stored before version 3 (and legacy PlayerCoins) are multiplied once
local AUTOSAVE_INTERVAL = 60
local SHUTDOWN_TIMEOUT = 25
local MIN_WRITE_GAP = 7 -- seconds between loop writes of one key; the limit is 6 s, closer writes sit in the request queue

local profileStore = DataStoreService:GetDataStore("PlayerProfiles")
local studio = game:GetService("RunService"):IsStudio()
local ServerStorage = game:GetService("ServerStorage")
local legacyCoinStore = DataStoreService:GetDataStore("PlayerCoins")
local legacyScoreStore = DataStoreService:GetDataStore("PlayerScoresStore")

local profiles = {} -- [Player] = profile
local saveBlocked = {} -- [Player] = true when the load failed
local fresh = {} -- [Player] = true when neither a stored record nor legacy data existed (a new player)
local testKeys = {} -- [Player] = the Studio test key the profile was loaded under (testKey), kept for its saves
local left = {} -- [Player] = true once the OnLeaving callbacks ran
local leavingCallbacks = {}
local spendCallbacks = {} -- fn(player, price, item, balance) after every TrySpend that paid (Telemetry's economy events)
local activeSaves = 0
local dirty = {} -- [Player] = true when a save was requested and not yet written
local lastWrite = {} -- [Player] = os.clock() when the last write started
local closing = {} -- [Player] = true once the leave / shutdown save started

local coinsChanged = Instance.new("BindableEvent")
local profileReset = Instance.new("BindableEvent")

local PlayerProfile = {}

-- Fires (player, coins) whenever Coins change through AddCoins.
PlayerProfile.CoinsChanged = coinsChanged.Event

-- Fires (player) after Reset replaced the profile, so systems mirroring it (talents) can refresh.
PlayerProfile.ProfileReset = profileReset.Event

local function newProfile()
	return {
		Version = PROFILE_VERSION,
		Coins = 0,
		BestTimes = {}, -- [stageKey] = seconds (tenths)
		Medals = {}, -- [stageKey] = highest medal earned (M1)
		UnlockedStages = {}, -- [stageKey] = true (M3)
		CollectedCoins = {}, -- [coinId] = true (M4)
		Talents = {}, -- [talentId] = level (M2)
		RunsToday = {}, -- { Day = UTC day number, [stageKey] = finishes that day } (R1)
		Pets = {}, -- [uid string] = { Kind, Apt, Spec, Name, Renamed } (P1a; Level / XP only on pets from before P4, frozen)
		EquippedPets = {}, -- { uid, … } in equip order, at most PetSlots (P1a)
		PetSlots = 1, -- equip slots owned (P1a)
		NextPetUid = 1, -- next uid to hand out, never reused (P1a)
		FreeEggs = {}, -- [eggId] = free eggs waiting to be opened (P1a)
		LaunchEgg = false, -- true once the pets-launch free egg was granted (P1a)
		SeenKinds = {}, -- [kind] = true for every pet kind the player has owned (EG; PetService backfills it from Pets on join)
		-- Pet garden (P2b1 / EV2e): Incubators["1".."3"] = { Id, Egg, Kind, StartedAt, ReadyAt } (server os.time()), IncubatorCount = incubators
		-- owned; the field and field pets are added by GardenField on the first join (the P2 pens are gone since FA)
		Garden = { Incubators = {}, IncubatorCount = 1 },
		LastQuit = {}, -- { Stage, Segment, At = os.time() } of the last leave, cleared on the next join (Telemetry, T1a)
		Language = "", -- chosen language code ("en", "cs"), "" = automatic from the player's locale (LanguageService, L1)
		StageRatings = {}, -- [stageKey] = { R = 1 (👍) or -1 (👎), F = finished when rated } from the stage's rating sign (FeedbackService, FB2)
		FeedbackToday = {}, -- { Day = UTC day number, Count = feedback messages sent that day } (FeedbackService, FB)
		Hunts = {}, -- [huntId] = { Clears, LastDay = UTC day } (FM4 Bush Hunt, HuntService)
	}
end

-- Fills fields added after the record was written and upgrades older versions (each step runs once:
-- the record is stamped with PROFILE_VERSION afterwards).
local function reconcile(data, userId: number)
	local version = type(data.Version) == "number" and data.Version or 1
	if version < 3 and type(data.Coins) == "number" then
		data.Coins *= COIN_SCALE
	end
	if version < 4 and type(data.Pets) == "table" then
		-- P4: every pet from before the traits rework gets Cuteness (the Coin bonus) at its old level, scaled to 1..10
		for uid, pet in data.Pets do
			PetConfig.MigrateLegacyPet(pet, userId .. "/" .. tostring(uid))
		end
	end
	if version < 6 and type(data.Pets) == "table" then
		-- 20 levels: every trait of every pet moves from the 10-level scale to 1..20 (PetConfig.RescaleAptitudes, runs once)
		for _, pet in data.Pets do
			PetConfig.RescaleAptitudes(pet)
		end
	end
	if version < 5 and type(data.Garden) == "table" and type(data.Garden.Renown) == "number" then
		-- EV2a: the Renown curve changed (3 x L ^ 1.6 -> 0.4 x L ^ 3); the stored points rise to the new curve's points for the old level
		local level = CropConfig.Legacy.RenownLevelV4(data.Garden.Renown)
		data.Garden.Renown = math.max(data.Garden.Renown, CropConfig.Legacy.PointsFor(level))
	end
	if version < 7 and type(data.Garden) == "table" then
		-- EV3b: no player loses a crop. Unlocked = every common crop whose old Renown gate the stored Renown reached, plus every crop the
		-- profile holds (seeds, barn) or has grown (a size record), e.g. from a cart taste. Plant counts start at 0 (no per-crop history
		-- was kept); Garden.Renown stays, unused. GardenField opens the quest of the next crop on the first join.
		local garden = data.Garden
		local level = CropConfig.Legacy.RenownLevel(if type(garden.Renown) == "number" then garden.Renown else 0)
		local unlocked = if type(garden.Unlocked) == "table" then garden.Unlocked else {}
		for id, gate in CropConfig.Legacy.Gates do
			if gate <= level then
				unlocked[id] = true
			end
		end
		for _, store in { garden.Seeds, garden.Items, garden.BestSize } do
			if type(store) == "table" then
				for id in store do
					local crop = CropConfig.ById[id]
					if crop and not crop.rare then
						unlocked[id] = true
					end
				end
			end
		end
		garden.Unlocked = unlocked
	end
	for field, default in newProfile() do
		if data[field] == nil then
			data[field] = default
		end
	end
	data.Version = PROFILE_VERSION
	return data
end

local withRetries = DataStoreUtil.WithRetries

-- Studio only: the ServerStorage attribute TestProfileKey (a string, e.g. "test_e5c") loads and saves the profiles of the players who
-- join while it is set under that key instead of user_<UserId>; a missing record starts as a new player's (no legacy import).
-- Fresh-profile playtests (E5c) without touching a real account's record. Ignored outside Studio.
local function testKey(): string?
	local key = if studio then ServerStorage:GetAttribute("TestProfileKey") else nil
	return if type(key) == "string" and key ~= "" then key else nil
end

local function profileKey(player: Player): string
	return testKeys[player] or "user_" .. player.UserId
end

-- Returns a profile built from the pre-M0 stores, or nil + error if either read fails.
local function migrateLegacy(userId)
	local okCoins, coins = withRetries(function()
		return legacyCoinStore:GetAsync(userId) -- legacy key is the numeric UserId
	end)
	if not okCoins then
		return nil, coins
	end
	local okScores, scores = withRetries(function()
		return legacyScoreStore:GetAsync("player_" .. userId)
	end)
	if not okScores then
		return nil, scores
	end

	local profile = newProfile()
	if type(coins) == "number" then
		profile.Coins = math.max(0, math.floor(coins)) * COIN_SCALE
	end
	if type(scores) == "table" then
		for _, entry in scores do
			if type(entry) == "table" and type(entry.StageName) == "string" and type(entry.Elapsed) == "number" then
				local best = profile.BestTimes[entry.StageName]
				if not best or entry.Elapsed < best then
					profile.BestTimes[entry.StageName] = entry.Elapsed
				end
			end
		end
	end
	return profile
end

local function write(player)
	local profile = profiles[player]
	if not profile or saveBlocked[player] then
		return false
	end
	dirty[player] = nil
	lastWrite[player] = os.clock()
	activeSaves += 1
	local ok, err = withRetries(function()
		profileStore:SetAsync(profileKey(player), profile, { player.UserId })
	end)
	activeSaves -= 1
	if not ok then
		dirty[player] = true -- the loop tries again
		warn("PlayerProfile: save failed for " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

-- Requests a save; the loop below writes it within MIN_WRITE_GAP seconds, merged with any other request until then.
local function save(player)
	if profiles[player] and not saveBlocked[player] then
		dirty[player] = true
	end
end

local function load(player)
	testKeys[player] = testKey()
	if testKeys[player] then
		warn("PlayerProfile: Studio test profile " .. testKeys[player] .. " for " .. player.Name) -- loc: ignore (log message)
	end
	local ok, data = withRetries(function()
		return profileStore:GetAsync(profileKey(player))
	end)

	local profile, migrated = nil, false
	if ok and data == nil and testKeys[player] then
		profile, migrated = newProfile(), true -- a Studio test key: a new player, no legacy import
		fresh[player] = true
	elseif ok and data == nil then
		profile, data = migrateLegacy(player.UserId)
		ok = profile ~= nil
		migrated = ok
		fresh[player] = ok and profile.Coins == 0 and next(profile.BestTimes) == nil or nil
	elseif ok and type(data) == "table" then
		profile = reconcile(data, player.UserId)
	elseif ok then
		ok, data = false, "record is not a table" -- loc: ignore (log message)
	end

	if not player.Parent then
		return -- left while loading
	end
	if not ok then
		warn("PlayerProfile: load failed for " .. player.Name .. ", progress will not be saved: " .. tostring(data))
		saveBlocked[player] = true
		profile = newProfile()
	end
	profiles[player] = profile
	if migrated then
		write(player)
	end
end

-- True while the player plays on a Studio test profile (TestProfileKey): global boards keyed by UserId leave them out.
function PlayerProfile.IsTest(player: Player): boolean
	return testKeys[player] ~= nil
end

-- True for a player who had neither a stored profile nor legacy data when they joined (telemetry Session).
function PlayerProfile.IsNew(player: Player): boolean
	return fresh[player] == true
end

-- Registers fn(player, profile or nil), run once per leaving player right before the leave save, also when the server
-- shuts down (BindToClose), so it may still change the profile (Telemetry writes LastQuit).
function PlayerProfile.OnLeaving(fn)
	table.insert(leavingCallbacks, fn)
end

local function runLeaving(player)
	if left[player] then
		return
	end
	left[player] = true
	for _, fn in leavingCallbacks do
		local ok, err = pcall(fn, player, profiles[player])
		if not ok then
			warn("PlayerProfile: OnLeaving callback failed: " .. tostring(err))
		end
	end
end

-- Returns the loaded profile, or nil while it is still loading.
function PlayerProfile.Get(player: Player)
	return profiles[player]
end

-- True when the profile is loaded from the store and will be saved (false while loading or after a failed load).
-- Systems that mirror profile data into other stores must check it, so a default profile never overwrites real data.
function PlayerProfile.CanSave(player: Player): boolean
	return profiles[player] ~= nil and not saveBlocked[player]
end

-- Yields until the profile is loaded; returns nil if the player left first.
function PlayerProfile.WaitFor(player: Player)
	while not profiles[player] and player.Parent do
		task.wait()
	end
	return profiles[player]
end

-- Returns the new Coins total, or nil if the profile is not loaded.
function PlayerProfile.AddCoins(player: Player, amount: number)
	local profile = profiles[player]
	if not profile then
		return nil
	end
	profile.Coins += amount
	coinsChanged:Fire(player, profile.Coins)
	return profile.Coins
end

-- Deducts `price` Coins when the player has them (a purchase): true when paid, false when too few or not loaded.
-- `item` names what was bought for the economy telemetry (an item SKU, docs/TELEMETRY.md → Garden; never renamed).
-- The caller rejects with "coins" on false; never deduct by hand after a balance check.
function PlayerProfile.TrySpend(player: Player, price: number, item: string): boolean
	local profile = profiles[player]
	if not profile or profile.Coins < price then
		return false
	end
	PlayerProfile.AddCoins(player, -price)
	if type(item) ~= "string" then
		warn("PlayerProfile.TrySpend: no item name for a purchase of " .. tostring(price))
		item = "other"
	end
	for _, fn in spendCallbacks do
		task.spawn(fn, player, price, item, profile.Coins)
	end
	return true
end

-- Registers fn(player, price, item, balance after), run after every purchase paid through TrySpend (Telemetry)
function PlayerProfile.OnSpend(fn)
	table.insert(spendCallbacks, fn)
end

-- Calls fn(player, profile) whenever a player's profile is ready to mirror: once it loaded on join (also for players
-- already in the server) and again after Reset replaced it. Each call runs in its own thread.
function PlayerProfile.OnReady(fn: (Player, any) -> ())
	local function joined(player: Player)
		local profile = PlayerProfile.WaitFor(player)
		if profile then
			fn(player, profile)
		end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
	profileReset.Event:Connect(function(player)
		local profile = profiles[player]
		if profile then
			fn(player, profile)
		end
	end)
end

-- Replaces the player's progress with a fresh profile and saves it (admin self-reset). False if not loaded.
function PlayerProfile.Reset(player: Player): boolean
	if not profiles[player] then
		return false
	end
	profiles[player] = newProfile()
	coinsChanged:Fire(player, 0)
	profileReset:Fire(player)
	task.spawn(save, player)
	return true
end

PlayerProfile.Save = save

Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do
	task.spawn(load, player)
end

Players.PlayerRemoving:Connect(function(player)
	runLeaving(player)
	if not closing[player] then
		closing[player] = true
		write(player)
	end
	profiles[player] = nil
	saveBlocked[player] = nil
	dirty[player] = nil
	lastWrite[player] = nil
	closing[player] = nil
	fresh[player] = nil
	testKeys[player] = nil
	left[player] = nil
end)

task.spawn(function()
	local nextAutosave = os.clock() + AUTOSAVE_INTERVAL
	while true do
		task.wait(1)
		local autosave = os.clock() >= nextAutosave
		if autosave then
			nextAutosave += AUTOSAVE_INTERVAL
		end
		for _, player in Players:GetPlayers() do
			if autosave then
				save(player)
			end
			if dirty[player] and not closing[player] and os.clock() - (lastWrite[player] or -math.huge) >= MIN_WRITE_GAP then
				task.spawn(write, player)
			end
		end
	end
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		runLeaving(player)
		if not closing[player] then
			closing[player] = true
			task.spawn(write, player)
		end
	end
	local deadline = os.clock() + SHUTDOWN_TIMEOUT
	while activeSaves > 0 and os.clock() < deadline do
		task.wait()
	end
end)

return PlayerProfile
