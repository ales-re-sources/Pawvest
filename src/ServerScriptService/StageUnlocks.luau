-- StageUnlocks: which stages a player may enter through the hub portals (docs/GDD.md §3). Server-only.
-- A stage with an unlock rule is open when the player has the required medal on the previous stage (the bar, derived
-- from PlayerProfile.Medals every time, never stored) or bought it once for Coins (PlayerProfile.UnlockedStages).
-- Times or medals recorded on the locked stage itself do not open it (no grandfathering); admins follow the same rules.
-- The state is mirrored to Unlocked_<folder> player attributes for the portal faces and the unlock popup.
-- Remotes are created here in ReplicatedStorage.UnlockRemotes: Buy (client → server: stageKey; the price is never sent),
-- Result (server → client: stageKey, ok, reason?) and Locked (server → client: stageKey; a locked portal was touched).
-- StageUnlocks.Changed (player) fires after every re-check of a player's unlocks (TalentService grants world rewards on it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local StageConfig = require(ReplicatedStorage.StageConfig)
local AdminConfig = require(ReplicatedStorage.AdminConfig)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local Remotes = require(ServerScriptService.Remotes)
local RateLimit = require(ServerScriptService.RateLimit)

local _, remotes = Remotes.Folder("UnlockRemotes", { "Buy", "Result", "Locked" })
local buyEvent, lockedEvent = remotes.Buy, remotes.Locked
local reject, succeed = Remotes.Results(remotes.Result)
local allow = RateLimit.new(0.25) -- seconds between requests per player

local changed = Instance.new("BindableEvent")

local StageUnlocks = {}
StageUnlocks.Changed = changed.Event

local function isOpen(profile, stage): boolean
	return StageConfig.MeetsUnlockBar(stage, profile.Medals) or profile.UnlockedStages[stage.key] == true
end

-- True if the player may enter `stage`, false if it is locked, nil while the profile is still loading.
function StageUnlocks.IsUnlocked(player: Player, stage): boolean?
	if not stage.unlock then
		return true
	end
	local profile = PlayerProfile.Get(player)
	if not profile then
		return nil
	end
	return isOpen(profile, stage)
end

-- True if the hub gate of `world` is open for the player (any of its stages is open), false if all are locked, nil while the
-- profile is still loading. A world whose stages are not built yet (`soon`, S5) is open for admins only, so its island can be tested.
function StageUnlocks.IsWorldOpen(player: Player, world): boolean?
	if world.soon then
		return AdminConfig.IsAdmin(player.UserId)
	end
	local loading = false
	for _, stage in StageConfig.StagesOfWorld(world.index) do
		local open = StageUnlocks.IsUnlocked(player, stage)
		if open == true then
			return true
		elseif open == nil then
			loading = true
		end
	end
	return if loading then nil else false
end

-- Opens the unlock popup on the player's client.
function StageUnlocks.ShowLocked(player: Player, stage)
	lockedEvent:FireClient(player, stage.key)
end

local function publish(player: Player)
	local profile = PlayerProfile.Get(player)
	if not profile then
		return
	end
	for _, stage in StageConfig.Stages do
		player:SetAttribute(StageConfig.UnlockedAttribute(stage), isOpen(profile, stage))
	end
	changed:Fire(player)
end

-- the bar depends on the previous stage's medal: re-check whenever StageResults publishes a new one
local function watchMedals(player: Player)
	for _, stage in StageConfig.Stages do
		local rule = stage.unlock
		if rule then
			for _, watched in StageConfig.Stages do
				if watched.key == rule.stage or watched.world == rule.world then
					player:GetAttributeChangedSignal(StageConfig.MedalAttribute(watched)):Connect(function()
						publish(player)
					end)
				end
			end
		end
	end
end

buyEvent.OnServerEvent:Connect(function(player, stageKey)
	if type(stageKey) ~= "string" then
		return
	end
	local stage = StageConfig.ByKey[stageKey]
	if not (stage and stage.unlock and stage.unlockPrice) then
		return
	end
	if not allow(player) then
		return
	end

	local profile = PlayerProfile.Get(player)
	if not profile then
		return reject(player, stageKey, "loading")
	end
	if isOpen(profile, stage) then
		return reject(player, stageKey, "owned") -- bought before or the bar is met: never charged twice
	end
	if not PlayerProfile.TrySpend(player, stage.unlockPrice, "stageUnlock") then
		return reject(player, stageKey, "coins")
	end
	profile.UnlockedStages[stageKey] = true
	publish(player)
	succeed(player, stageKey)
	task.spawn(PlayerProfile.Save, player) -- spent Coins and the unlock are saved together
end)

Players.PlayerAdded:Connect(watchMedals)
for _, player in Players:GetPlayers() do
	watchMedals(player)
end
PlayerProfile.OnReady(publish)

return StageUnlocks
